function Remove-OMDuplicateEPR {
    <#
    .SYNOPSIS
        Removes duplicate records from the eps_map file
 
    .DESCRIPTION
        Reads the eps_map one line at a time and keeps only the first copy of each record line.  Every record
        line is added to a HashSet; a line that is already in the HashSet is an exact duplicate and is dropped.
        Comment lines (including the #Server|PrinterPath|... header) and blank lines are kept exactly where
        they are, and the remaining records stay in their original order.
 
        Only exact duplicates are removed.  If the same EPR (PrinterPath) appears on two lines that are not
        identical (for example, different trays or drivers), both lines are kept and a warning lists them,
        since the script cannot tell which one is correct.
 
        The eps_map is backed up first, and the new file is swapped in with a rename so OMPlus never reads a
        half-written file.  If the eps_map is locked, the script retries for up to 30 seconds.
 
    .EXAMPLE
        PS C:\> Remove-OMDuplicateEPR -WhatIf
        Shows how many duplicate records would be removed from the live eps_map, without changing it.
 
    .EXAMPLE
        PS C:\> Remove-OMDuplicateEPR -Verbose
        Removes the duplicate records from the live eps_map on the primary MPS, lists each removed line,
        and runs Update-OMTransformServer.
 
    .EXAMPLE
        PS C:\> Remove-OMDuplicateEPR -FilePath D:\Temp\eps_map.copy
        Removes the duplicate records from a copy of the eps_map.  The server role check and
        Update-OMTransformServer are skipped.
 
    .PARAMETER FilePath
        The path to an eps_map file to clean up instead of the live one.  When this is used, the server role
        check is skipped, a backup copy is made next to the file, and Update-OMTransformServer is not run.
    .PARAMETER MaxAttempts
        The maximum number of times to attempt to lock the eps_map file before giving up.
    .PARAMETER RetryDelayMs
        The delay in milliseconds between attempts to replace the locked eps_map file.
    .INPUTS
        [string]
 
    .OUTPUTS
        [pscustomobject] with the original and final record counts, the removed lines, the EPRs that still
        appear more than once, and whether the file was replaced.
 
    .NOTES
        Lines are compared exactly (case-sensitive), ignoring only trailing spaces.
        The live eps_map is backed up with New-OMEPSMapBackup (eps_map.yyyyMMdd_HHmm in the same folder).
        The file's line endings (CRLF or LF), byte order mark, and final line break are preserved.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(ValueFromPipelineByPropertyName, DontShow)]
        [ValidateScript({
            if (Test-Path -Path $_ -PathType Leaf) { return $true }
            throw ('The file "{0}" does not exist' -f $_)
        })]
        [string]$FilePath,

        [parameter(ValueFromPipelineByPropertyName)]
        [ValidateRange(1, 100)]
        [int]$MaxAttempts  = 20,

        [parameter(ValueFromPipelineByPropertyName)]
        [ValidateRange(100, 10000)]
        [int]$RetryDelayMs = 1500
    )
 
    # ---- Which file, and are we allowed to change it? Use throw (not return) so nothing runs on the wrong server. ----
    $IsLiveMap = -not $FilePath
    if ($IsLiveMap) {
        $ServerRole = Get-OMServerRole
        switch ($ServerRole) {
            'MPS' {
                Write-Verbose -Message 'On primary MPS, proceeding'
            }
            'TRN' {
                $PrimaryMPS = Get-Content -Path ([System.IO.Path]::Combine($env:OMHOME, 'system', 'receiveHosts'))
                throw ('On a transform server; the eps_map should only be updated on the primary MPS: {0}' -f ($PrimaryMPS -join ', '))
            }
            'BKP' {
                $PrimaryMPS = Get-Content -Path ([System.IO.Path]::Combine($env:OMHOME, 'system', 'pingMaster'))
                throw ('On the secondary MPS; the eps_map can only be updated on the primary MPS: {0}' -f ($PrimaryMPS -join ', '))
            }
            default {
                throw 'Not on an OMPlus server'
            }
        }
        $MapPath = [System.IO.Path]::Combine($env:OMHOME, 'system', 'eps_map')
    }
    else {
        Write-Verbose -Message 'Using the file path provided'
        $MapPath = (Resolve-Path -LiteralPath $FilePath).ProviderPath
    }
 
    # How long to keep retrying when the eps_map is locked (20 x 1.5s = 30s)
    
 
    # ---- Read the file and remember its format and state ----
    $MapAtRead = Get-Item -LiteralPath $MapPath
    # Windows PowerShell 5.1 reads the size and time only when first used, so read them now, before the map can change
    $null               = $MapAtRead.Length
    $Bytes              = [System.IO.File]::ReadAllBytes($MapPath)
    $HasBOM             = $Bytes.Length -ge 3 -and $Bytes[0] -eq 0xEF -and $Bytes[1] -eq 0xBB -and $Bytes[2] -eq 0xBF
    $Text               = [System.IO.File]::ReadAllText($MapPath)   # strips the BOM if there is one
    $NewLine            = if ($Text.Contains("`r`n")) { "`r`n" } else { "`n" }
    $EndsWithNewLine    = $Text.EndsWith("`n")
 
    $Lines = $Text -split "`r?`n"
    if ($EndsWithNewLine) {
        # Splitting text that ends with a line break leaves an empty last element; it is not a real line
        # (Select-Object, not $Lines[0..($Count - 2)], which wraps to the last element when there is only one line)
        $Lines = @($Lines | Select-Object -First ($Lines.Count - 1))
    }
 
    # ---- Keep the first copy of each record line ----
    $SeenRecords = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
    $KeptLines   = [System.Collections.Generic.List[string]]::new()
    $Removed     = [System.Collections.Generic.List[string]]::new()
    $RecordCount = 0
 
    foreach ($Line in $Lines) {
        # Comments (including the header) and blank lines are kept as they are
        if ([string]::IsNullOrWhiteSpace($Line) -or $Line.TrimStart().StartsWith('#')) {
            $KeptLines.Add($Line)
            continue
        }
 
        $RecordCount++
        if ($SeenRecords.Add($Line.TrimEnd())) {
            $KeptLines.Add($Line)
        }
        else {
            $Removed.Add($Line)
            Write-Verbose -Message ('Duplicate: {0}' -f $Line)
        }
    }
 
    # ---- EPRs that still appear more than once (different lines), for the admin to sort out ----
    # Field 2 is PrinterPath (the EPR): #Server|PrinterPath|Queue|CType|Tray|Duplex|Size|RX|Media
    $Conflicts = @($SeenRecords |
        Group-Object -Property { ($_ -split '\|')[1] } |
        Where-Object Count -gt 1)
 
    foreach ($Conflict in $Conflicts) {
        Write-Warning -Message ('EPR {0} appears on {1} different lines; not removed:{2}{3}' -f
            $Conflict.Name, $Conflict.Count, [Environment]::NewLine, ($Conflict.Group -join [Environment]::NewLine))
    }
 
    $Summary = [pscustomobject]@{
        FilePath         = $MapPath
        BeginningRecords = $RecordCount
        EndRecords       = $RecordCount - $Removed.Count
        RemovedRecords   = $Removed.Count
        Removed          = $Removed
        ConflictingEPRs  = @($Conflicts | ForEach-Object Name)
        Replaced         = $false
    }
 
    if ($Removed.Count -eq 0) {
        Write-Verbose -Message 'No duplicate records found; the file was not changed'
        return $Summary
    }
 
    if (-not $PSCmdlet.ShouldProcess($MapPath, ('Remove {0} duplicate record(s)' -f $Removed.Count))) {
        return $Summary
    }
 
    # ---- Back up first; the backup is always required ----
    if ($IsLiveMap) {
        if (-not (New-OMEPSMapBackup)) {
            throw 'The eps_map could not be backed up; not continuing'
        }
    }
    else {
        $BackupPath = '{0}.{1}' -f $MapPath, (Get-Date -Format 'yyyyMMdd_HHmm')
        Copy-Item -LiteralPath $MapPath -Destination $BackupPath -ErrorAction Stop
        Write-Verbose -Message ('Backed up to {0}' -f $BackupPath)
    }
 
    # ---- Write the cleaned file next to the original, in the same format ----
    $TempPath = '{0}.new_{1}' -f $MapPath, (Get-Date -Format 'yyyyMMdd_HHmmss')
    $NewText  = $KeptLines -join $NewLine
    if ($EndsWithNewLine) { $NewText += $NewLine }
    [System.IO.File]::WriteAllText($TempPath, $NewText, [System.Text.UTF8Encoding]::new($HasBOM))
 
    # ---- Swap it in, retrying while the file is locked ----
    $Attempt  = 0
    $Replaced = $false
    while (-not $Replaced -and $Attempt -lt $MaxAttempts) {
        $Attempt++
 
        # Abort if something else changed the file since it was read; replacing would lose that change
        $MapNow = Get-Item -LiteralPath $MapPath
        if ($MapNow.LastWriteTimeUtc -ne $MapAtRead.LastWriteTimeUtc -or $MapNow.Length -ne $MapAtRead.Length) {
            Write-Error -Message ('{0} changed while this command was running; not replacing it. Re-run the command. Cleaned file kept at {1}' -f $MapPath, $TempPath)
            return $Summary
        }
 
        try {
            # Rename-based replace: OMPlus sees either the old file or the new one, never a half-written one
            [System.IO.File]::Replace($TempPath, $MapPath, [NullString]::Value)   # [NullString]: PowerShell passes $null to a .NET string parameter as ""
            $Replaced = $true
        }
        catch {
            # PowerShell wraps .NET exceptions in MethodInvocationException; the real error is the inner one
            $Ex = $_.Exception
            while ($Ex -is [System.Management.Automation.MethodInvocationException] -and $Ex.InnerException) {
                $Ex = $Ex.InnerException
            }
            # Sharing violation (32) or lock violation (33): the file is in use, so wait and retry
            if ($Ex -is [System.IO.IOException] -and ($Ex.HResult -band 0xFFFF) -in 32, 33) {
                Write-Verbose -Message ('{0} is locked (attempt {1} of {2}); retrying in {3} ms' -f $MapPath, $Attempt, $MaxAttempts, $RetryDelayMs)
                Start-Sleep -Milliseconds $RetryDelayMs
            }
            else {
                Write-Error -Message ('Could not replace {0}: {1}. Cleaned file kept at {2}' -f $MapPath, $Ex.Message, $TempPath)
                return $Summary
            }
        }
    }
 
    if (-not $Replaced) {
        Write-Error -Message ('{0} stayed locked for {1} seconds; not replaced. Cleaned file kept at {2}' -f
            $MapPath, ($MaxAttempts * $RetryDelayMs / 1000), $TempPath)
        return $Summary
    }
 
    $Summary.Replaced = $true
    Write-Verbose -Message ('Removed {0} duplicate record(s); {1} records remain' -f $Removed.Count, $Summary.EndRecords)
 
    if ($IsLiveMap) {
        Update-OMTransformServer
    }
 
    $Summary
}
 