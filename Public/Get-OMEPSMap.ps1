function Get-OMEPSMap {
    <#
    .SYNOPSIS
        Reads the OMPlus eps_map and returns its records as PSCustomObjects
    .DESCRIPTION
        Reads the eps_map file and splits it into the preamble (the comment lines) and the records.
        Each record is split on '|' into the fields named in $Script:EPSHeader:
            Server, EPR, Destination, Driver, Tray, Duplex, Paper, RX, Media
        Every eps_map record ends with a '|' after the media type field.  Use ConvertTo-OMEPSLine to turn a
        record back into its eps_map line; it adds the trailing '|' back.
        The lines are split directly rather than read as CSV, so a '"' in a field is kept as a normal character.

        Returns a hashtable:
        @{
            Preamble  = <the comment lines of the file>
            EPSMap    = <List of pscustomobjects, one per record>
            FilePath  = <the path of the file read>
            TimeStamp = <the file's LastWriteTime when it was read>
        }
    .PARAMETER FilePath
        The path to the eps_map file.  By default the server role decides: system\eps_map on the primary MPS,
        constants\eps_map on a transform server.
    .EXAMPLE
        PS C:\> $EPSCollection = Get-OMEPSMap
        PS C:\> $EPSCollection.EPSMap[0]
        Server      : server.domain.local
        EPR         : Printer01
        Destination : Printer01
        Driver      : DellOPDPCL5
        Tray        : !260
        Duplex      :
        Paper       : !1
        RX          : n
        Media       :
    .EXAMPLE
        PS C:\> Get-OMEPSMap -FilePath D:\Backup\eps_map.20261209 | ForEach-Object { $_.EPSMap.Count }

        Reads a copy of the eps_map instead of the live one.
    .INPUTS
        [string] FilePath, by property name
    .OUTPUTS
        [hashtable]
    .NOTES
        Comment lines are lines whose first non-space character is '#'; blank lines are skipped.
        Throws when not on the primary MPS or a transform server (the secondary MPS has no eps_map),
        or when the file does not exist.  A record with the wrong number of fields is skipped with a warning.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(ValueFromPipelineByPropertyName)]
        [ValidateNotNullOrEmpty()]
        [string]$FilePath
    )

    if ($FilePath) {
        $EPSMapPath = $FilePath
    }
    else {
        switch (Get-OMServerRole) {
            'MPS'   { $EPSMapPath = [System.IO.Path]::Combine($env:OMHOME, 'system', 'eps_map') }
            'TRN'   { $EPSMapPath = [System.IO.Path]::Combine($env:OMHOME, 'constants', 'eps_map') }
            'BKP'   { throw 'On the secondary MPS server; the eps_map is not available here' }
            default { throw 'Not on an OMPlus server' }
        }
    }

    if (-not (Test-Path -LiteralPath $EPSMapPath -PathType Leaf)) {
        throw ('The eps_map file was not found at {0}' -f $EPSMapPath)
    }

    # Take the timestamp before reading, so a change made while reading is still detected by callers
    $TimeStamp   = (Get-Item -LiteralPath $EPSMapPath).LastWriteTime
    $RawEPSMap   = [System.IO.File]::ReadAllLines($EPSMapPath)

    $FieldCount  = $Script:EPSHeader.Count
    $Preamble    = [System.Collections.Generic.List[string]]::new()
    $Records     = [System.Collections.Generic.List[pscustomobject]]::new()
    $LineNumber  = 0
    $MissingTrailing = [System.Collections.Generic.List[int]]::new()

    foreach ($Line in $RawEPSMap) {
        $LineNumber++
        if ($Line -match '^(\s*)?#') {
            $Preamble.Add($Line)
            continue
        }
        if ([string]::IsNullOrWhiteSpace($Line)) {
            continue
        }

        $Fields = $Line.Split('|')
        # A well-formed record has the trailing '|', which gives one extra (empty) element after Media
        if ($Fields.Count -eq ($FieldCount + 1) -and $Fields[-1] -eq '') {
            $Fields = $Fields[0..($FieldCount - 1)]
        }
        elseif ($Fields.Count -eq $FieldCount) {
            $MissingTrailing.Add($LineNumber)
        }
        else {
            Write-Warning -Message ('eps_map line {0} has {1} fields instead of {2}; skipping it: {3}' -f $LineNumber, ($Fields.Count - 1), $FieldCount, $Line)
            continue
        }

        $Record = [ordered]@{}
        for ($i = 0; $i -lt $FieldCount; $i++) {
            $Record[$Script:EPSHeader[$i]] = $Fields[$i]
        }
        $Records.Add([pscustomobject]$Record)
    }

    if ($MissingTrailing.Count -gt 0) {
        Write-Warning -Message ('{0} eps_map record(s) are missing the trailing "|" (first at line {1}); it is added back when the file is next written by this module' -f
            $MissingTrailing.Count, $MissingTrailing[0])
    }

    @{
        'Preamble'  = $Preamble.ToArray()
        'EPSMap'    = $Records
        'FilePath'  = $EPSMapPath
        'TimeStamp' = $TimeStamp
    }
}
