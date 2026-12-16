function Remove-OMEPR {
    <#
    .SYNOPSIS
        Remove EPR records from the eps_map file
    .DESCRIPTION
        The script takes a search type (i.e. the EPR name or the destination/printer name) and
        removes those records from the eps_map and calls the function to update the transform
        servers.
    .EXAMPLE
        PS C:\> Remove-OMEPR -LocateBy Destination -SearchTerm LAB-10-38
        Removes any EPRs/Queue based on the Destination/OMQueue of LAB-10-38.
        If LAB-10-38 had 4 queues for it, all of them would be removed.
 
    .EXAMPLE
        PS C:\> Remove-OMEPR -LocateBy EPR -SearchTerm LAB-10-38-RX
        Removes the EPR/Queue for the record LAB-10-38-RX.  The other queues for
        LAB-10-38 would not be removed.
    .PARAMETER LocateBy
        This determines which record of the EPR will be searched.  It can be the
        EPR/Queue which represents the tray of the record, or it can be the
        Destination which is the physicl device itself.
 
        If we had these 5 records:
        server1.domain.local|ZZ-107-154|ZZ-107-154|RICOH|!1||!1|n|
        server1.domain.local|ZZ-108-37|ZZ-108-37|Lexmark|!1||!1|n|
        server1.domain.local|ZZ-108-37-RX$|ZZ-108-37|Lexmark|!257||!1|n|
        server1.domain.local|ZZ-108-37-T2$|ZZ-108-37|Lexmark|!2||!1|n|
        server1.domain.local|ZZ-108-37-T3$|ZZ-108-37|Lexmark|!3||!1|n|
 
        The printer ZZ-108-37 has 4 EPRS, and 1 destination.
        The printer ZZ-107-54 has 1 EPR and 1 destination.
    .PARAMETER SearchTerm
        This is the text to be searched for in the field selected by the LocateBy parameter.
 
        If we had these 5 records:
        server1.domain.local|ZZ-107-154|ZZ-107-154|RICOH|!1||!1|n|
        server1.domain.local|ZZ-108-37|ZZ-108-37|Lexmark|!1||!1|n|
        server1.domain.local|ZZ-108-37-RX$|ZZ-108-37|Lexmark|!257||!1|n|
        server1.domain.local|ZZ-108-37-T2$|ZZ-108-37|Lexmark|!2||!1|n|
        server1.domain.local|ZZ-108-37-T3$|ZZ-108-37|Lexmark|!3||!1|n|
 
        The record for ZZ-107-154 could be searched for in either the EPR or the Destination with the
        same term.  The record for ZZ-108-37-RX$ could be located using the EPR field.  If the
        admin were to select the destination ZZ-108-37, then all 4 EPRs for it would be deleted.
 
    .PARAMETER DoNotAppend
        The script builds a temporary eps_map file, and then copies it over the real eps_map.
        Using the DoNotAppend switch prevents this from happening, and the eps_map file is
        left untouched.  The temporary file is kept so it can be reviewed, and its path is shown.
 
    .PARAMETER SaveRemovedRecords
        Writes the removed records to a file in the OMPlus system directory, named removed_epr.yyyyMMdd_HHmm,
        after the eps_map has been updated.  The file starts with the eps_map header line.  Only the 20 most
        recent removed_epr files are kept; older ones are deleted.
 
    .PARAMETER OverrideWarning
        By default, the script will not allow more than 1% of the records to be removed at a time.
        Using the OverrideWarning forces the script to accept any amount of changes.  This is a
        very dangerous operation and should be used with extreme caution.
 
    .INPUTS
        [String]
    .OUTPUTS
        [None]
    .NOTES
        The existing eps_map is backed up for safety and will be in the same directory with a
        timestamp.  The naming format is eps_map.yyyyMMdd_HHmm
        The temporary eps_map file that gets created is deleted at the end of the script, unless DoNotAppend
        is used or the eps_map could not be replaced; then it is kept and its path is shown.
        The script explicitly does not support wildcards in order to prevent unintended removals.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [ValidateSet('EPR', 'Destination')]
        [string]$LocateBy,
 
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [ValidateNotNullOrEmpty()]
        [string[]]$SearchTerm,
 
        [Parameter(ValueFromPipelineByPropertyName)]
        [switch]$DoNotAppend,
 
        [Parameter()]
        [switch]$SaveRemovedRecords,
 
        [Parameter(ValueFromPipelineByPropertyName, DontShow)]
        [switch]$OverrideWarning
    )
 
    begin {
        # ---- One-time environment checks. Use throw (not return) so the whole command stops. ----
        $ServerRole = Get-OMServerRole
        switch ($ServerRole) {
            'MPS' {
                Write-Verbose -Message 'On primary MPS, proceeding'
            }
            'TRN' {
                $PrimaryMPS = Get-Content -Path ([System.IO.Path]::Combine($env:OMHOME, 'system', 'receiveHosts'))
                throw ('On a transform server; the eps_map should only be modified on the primary MPS: {0}' -f ($PrimaryMPS -join ', '))
            }
            'BKP' {
                $PrimaryMPS = Get-Content -Path ([System.IO.Path]::Combine($env:OMHOME, 'system', 'pingMaster'))
                throw ('On the secondary MPS; the eps_map cannot be modified on this server; it must be done on the primary MPS: {0}' -f ($PrimaryMPS -join ', '))
            }
            default {
                throw 'Not on an OMPlus server'
            }
        }
 
        # Number of removed_epr.yyyyMMdd_HHmm files to keep in the system directory
        $MaxRemovedFiles = 20
 
        # How long to keep retrying when the eps_map is locked (20 x 1.5s = 30s)
        $MaxAttempts  = 20
        $RetryDelayMs = 1500
 
        # Search terms are collected here and processed once in end, so piped input produces ONE new eps_map
        # (processing per item would rebuild the file from the original each time and lose earlier removals)
        $Targets = [System.Collections.Generic.List[object]]::new()
    }
 
    process {
        foreach ($Term in $SearchTerm) {
            if ($Term -match '[\*\?\[\]]') {
                Write-Warning -Message ('Wildcards are not supported; skipping "{0}"' -f $Term)
                continue
            }
            $Targets.Add([pscustomobject]@{ LocateBy = $LocateBy; Term = $Term.Trim() })
        }
    }
 
    end {
        if ($Targets.Count -eq 0) {
            Write-Warning -Message 'No search terms to process'
            return
        }
 
        # ---- Back up first; the backup is always required ----
        if (New-OMEPSMapBackup) {
            Write-Verbose -Message 'eps_map backed up'
        }
        else {
            throw 'The eps_map could not be backed up; not continuing'
        }
 
        # ---- Read the current map and remember its state, so changes made while we work are detected ----
        $EPSMap    = Get-OMEPSMap
        $MapPath   = $EPSMap.FilePath
        $MapAtRead = Get-Item -LiteralPath $MapPath
        # Windows PowerShell 5.1 reads the size and time only when first used, so read them now, before the map can change
        $null = $MapAtRead.Length
        $Records   = @($EPSMap.EPSMap)
        $TotalOriginalCount = $Records.Count
        if ($TotalOriginalCount -eq 0) {
            throw ('The eps_map at {0} has no records; not continuing' -f $MapPath)
        }
 
        # ---- Split into records to remove and records to keep ----
        $ToRemove = [System.Collections.Generic.List[object]]::new()
        $ToKeep   = [System.Collections.Generic.List[object]]::new()
        foreach ($Record in $Records) {
            $IsMatch = $false
            foreach ($Target in $Targets) {
                if ($Record.($Target.LocateBy) -eq $Target.Term) { $IsMatch = $true; break }
            }
            if ($IsMatch) { $ToRemove.Add($Record) } else { $ToKeep.Add($Record) }
        }
 
        foreach ($Target in $Targets) {
            if (-not ($ToRemove | Where-Object { $_.($Target.LocateBy) -eq $Target.Term })) {
                Write-Warning -Message ('No record found with {0} "{1}"' -f $Target.LocateBy, $Target.Term)
            }
        }
 
        if ($ToRemove.Count -eq 0) {
            Write-Warning -Message 'No matching records; the eps_map was not changed'
            return
        }
 
        Write-Verbose -Message ('Removing these EPS records:{0}{1}' -f [Environment]::NewLine,
            (($ToRemove | ConvertTo-OMEPSLine) -join [Environment]::NewLine)) -Verbose
 
        # ---- Safety threshold (checked before anything is written) ----
        $RemovedPercent = $ToRemove.Count / $TotalOriginalCount * 100
        if ($RemovedPercent -gt 1) {
            if ($OverrideWarning) {
                Write-Warning -Message ('OverrideWarning specified; removing {0} of {1} records ({2:N1}%)' -f $ToRemove.Count, $TotalOriginalCount, $RemovedPercent)
            }
            else {
                throw ('Too many records are being removed ({0} of {1}, {2:N1}%); not proceeding' -f $ToRemove.Count, $TotalOriginalCount, $RemovedPercent)
            }
        }
 
        if (-not $PSCmdlet.ShouldProcess($MapPath, ('Remove {0} record(s) from the eps_map' -f $ToRemove.Count))) {
            return
        }
 
        # ---- Write the new map to a temp file in the SAME folder, so it can be swapped in with a rename ----
        $TempPath = '{0}.new_{1}' -f $MapPath, (Get-Date -Format 'yyyyMMdd_HHmmss')
        $Encoding = [System.Text.UTF8Encoding]::new($false)   # no BOM; byte-identical to ASCII for plain text
        $Writer   = [System.IO.StreamWriter]::new($TempPath, $false, $Encoding)
        try {
            # Preamble lines first, then the records directly after them (no blank separator)
            foreach ($Line in $EPSMap.Preamble) {
                $Writer.WriteLine($Line)
            }
            foreach ($Record in $ToKeep) {
                $Writer.WriteLine(($Record | ConvertTo-OMEPSLine))
            }
        }
        finally {
            $Writer.Dispose()
        }
 
        $Summary = [pscustomobject]@{
            BeginningRecords = $TotalOriginalCount
            EndRecords       = $ToKeep.Count
            RemovedRecords   = $ToRemove.Count
            Removed          = $ToRemove
            Replaced         = $false
            TempFile         = $TempPath
        }
 
        if ($DoNotAppend) {
            Write-Verbose -Message 'DoNotAppend specified; the eps_map was not changed'
            Write-Warning -Message ('New eps_map written to {0} for review; the live eps_map was not changed' -f $TempPath)
            return $Summary
        }
 
        # ---- Swap it in, retrying while the eps_map is locked ----
        $Attempt = 0
        $Replaced = $false
        while (-not $Replaced -and $Attempt -lt $MaxAttempts) {
            $Attempt++
 
            # Abort if something else changed the eps_map since we read it; replacing would lose that change
            $MapNow = Get-Item -LiteralPath $MapPath
            if ($MapNow.LastWriteTimeUtc -ne $MapAtRead.LastWriteTimeUtc -or $MapNow.Length -ne $MapAtRead.Length) {
                Write-Error -Message ('The eps_map changed while this command was running; not replacing it. Re-run the command. New file kept at {0}' -f $TempPath)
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
                $Win32Error = $Ex.HResult -band 0xFFFF
                if ($Ex -is [System.IO.IOException] -and $Win32Error -in 32, 33) {
                    Write-Verbose -Message ('eps_map is locked (attempt {0} of {1}); retrying in {2} ms' -f $Attempt, $MaxAttempts, $RetryDelayMs)
                    Start-Sleep -Milliseconds $RetryDelayMs
                }
                else {
                    Write-Error -Message ('Could not replace the eps_map: {0}. New file kept at {1}' -f $Ex.Message, $TempPath)
                    return $Summary
                }
            }
        }
 
        if (-not $Replaced) {
            Write-Error -Message ('The eps_map stayed locked for {0} seconds; not replaced. New file kept at {1}' -f ($MaxAttempts * $RetryDelayMs / 1000), $TempPath)
            return $Summary
        }
 
        $Summary.Replaced = $true
 
        # ---- Save the removed records, keeping only the newest $MaxRemovedFiles files ----
        if ($SaveRemovedRecords) {
            $SystemDir   = [System.IO.Path]::GetDirectoryName($MapPath)
            $RemovedFile = [System.IO.Path]::Combine($SystemDir, ('removed_epr.{0}' -f (Get-Date -Format 'yyyyMMdd_HHmm')))
            # The header is the last comment line of the preamble (#Server|PrinterPath|Queue|...)
            $Header      = @($EPSMap.Preamble | Where-Object { $_ -match '^(\s*)?#' }) | Select-Object -Last 1
            $Lines       = @($ToRemove | ConvertTo-OMEPSLine)
            try {
                # A second run in the same minute adds to that minute's file instead of overwriting it
                if (-not (Test-Path -LiteralPath $RemovedFile) -and $Header) {
                    $Lines = @($Header) + $Lines
                }
                [System.IO.File]::AppendAllText($RemovedFile, (($Lines -join "`r`n") + "`r`n"), [System.Text.UTF8Encoding]::new($false))
                $Summary | Add-Member -NotePropertyName RemovedRecordsFile -NotePropertyValue $RemovedFile
                Write-Verbose -Message ('Removed records saved to {0}' -f $RemovedFile)
 
                Get-ChildItem -LiteralPath $SystemDir -File -Filter 'removed_epr.*' |
                    Where-Object { $_.Name -match '^removed_epr\.\d{8}_\d{4}$' } |
                    Sort-Object -Property Name -Descending |
                    Select-Object -Skip $MaxRemovedFiles |
                    Remove-Item -ErrorAction Continue
            }
            catch {
                Write-Error -Message ('The eps_map was updated, but the removed records could not be saved to {0}: {1}{2}Removed records:{2}{3}' -f
                    $RemovedFile, $_.Exception.Message, [Environment]::NewLine, ($Lines -join [Environment]::NewLine))
            }
        }
        $Summary.TempFile = $null
        Write-Verbose -Message ('Total Beginning Records: {0}; Total End Records: {1}; Total Filtered Count: {2}' -f
            $TotalOriginalCount, $ToKeep.Count, $ToRemove.Count)
 
        Update-OMTransformServer
        $Summary
    }
}
