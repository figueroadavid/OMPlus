function Get-OMEPR {
    <#
    .SYNOPSIS
        Retrieves EPR records from the eps_map, searched by any of their fields.
    .DESCRIPTION
        Uses the Get-OMEPSMap function to read the OMPlus eps_map records and returns the ones that match
        every field given.  Each eps_map field has its own parameter: Server, Queue (the EPR), Printer
        (the OMPlus destination), Driver, Tray, Duplex, Paper, RX and Media.  With no field given, every
        record is returned.
    .PARAMETER Printer
        This is the name of the printer.  It refers to the device as opposed to the individual tray.
        A printer can have multiple trays (queues).
    .PARAMETER Queue
        This is the name of the OMPlus queue.  It refers to the individual queue name/tray name as defined in Epic.
        Each physical tray in a printer can have its own queue name.
    .PARAMETER Server
        The server field of the record (the server name written into the eps_map).
    .PARAMETER Driver
        The driver type, as named in types.conf (for example LexUPDv2).
    .PARAMETER Tray
        The tray.  Matches either the ID in the eps_map (for example !260) or the tray name from types.conf
        for the record's driver (for example 'Tray 2').
    .PARAMETER Duplex
        The duplex setting.  Matches either the value in the eps_map (Horizontal, Vertical) or its name in the
        Java client (Short Edge, Long Edge).
    .PARAMETER Paper
        The paper size.  Matches either the ID in the eps_map (for example !1) or the paper size name from
        types.conf for the record's driver (for example Letter).
    .PARAMETER RX
        The RX flag (y or n).
    .PARAMETER Media
        The media type.  Matches either the ID in the eps_map (for example !257) or the media type name from
        types.conf for the record's driver (for example Labels).
    .PARAMETER RetrieveNames
        This switch will cause the script to search the types.conf information and convert the numerical ID's for
        the trays, paper sizes, and media types to their names as presented in the driver.  The duplex settings are
        converted from Horizontal/Vertical to Short Edge/Long Edge.  This causes the outputted record data to look
        the same as it does in the java client interface.
    .PARAMETER UseRegex
        Matches every field value given as a regular expression (anywhere in the field) instead of exactly.
        Without this switch, each value must match exactly (ignoring case).
    .EXAMPLE
        PS C:\> Get-OMEPR -Printer PRINTER01 | format-Table -AutoSize
        Server                    Queue           Printer     Driver      Tray    Duplex  Paper   RX  Media
        ------                    -----           -------     ------      ----    ------  -----   --  -----
        servername.domain.local   PRINTER01       PRINTER01   LexUPDv2    !1              !1      n
        servername.domain.local   PRINTER01-RX    PRINTER01   LexUPDv2    !2              !1      n
    .EXAMPLE
        PS C:\> Get-OMEPR -Printer PRINTER01 -RetrieveNames | format-Table -AutoSize
        Server                    Queue           Printer     Driver      Tray    Duplex  Paper   RX  Media
        ------                    -----           -------     ------      ----    ------  -----   --  -----
        servername.domain.local   PRINTER01       PRINTER01   LexUPDv2    Tray 1  none    Letter  n   none
        servername.domain.local   PRINTER01-RX    PRINTER01   LexUPDv2    Tray 2  none    Letter  n   none
    .EXAMPLE
        PS C:\> Get-OMEPR -Queue PRINTER01-RX  | format-Table -AutoSize
        Server                    Queue           Printer     Driver      Tray    Duplex  Paper   RX  Media
        ------                    -----           -------     ------      ----    ------  -----   --  -----
        servername.domain.local   PRINTER01-RX    PRINTER01   LexUPDv2    !2              !1      n
    .EXAMPLE
        PS C:\> Get-OMEPR -Driver LexUPDv2 -Tray 'Tray 2' -RX y

        Returns every LexUPDv2 EPR that prints to Tray 2 and is marked RX.  'Tray 2' is matched against the
        tray names in types.conf; -Tray '!2' would match the ID instead.
    .EXAMPLE
        PS C:\> Get-OMEPR -Media none -Duplex 'Long Edge'

        Returns every EPR with no media type that prints duplex on the long edge (Vertical in the eps_map).
    .EXAMPLE
        PS C:\> Get-OMEPR -Server '^mps0[12]\.' -UseRegex

        Returns every EPR whose server field starts with mps01. or mps02.
    .INPUTS
        [pscustomobject] with a Printer (or Destination/OMQueue) and/or Queue (or EPR) property
    .OUTPUTS
        [pscustomobject]
    .NOTES
        Every field given must match (they are combined with AND).  By default a field must match exactly,
        ignoring case; with -UseRegex the value is used as a regular expression, also ignoring case.  Names
        can contain regex characters (hidden queues end in '$'), so they are only used as patterns with -UseRegex.

        Use 'none' to find records where a field is empty, for example -Media none.

        Tray, Paper and Media names are looked up in types.conf (system\types.conf on the primary MPS,
        constants\types.conf on a transform server).  If it is missing, a warning is shown and those fields
        are only matched by their IDs.  A driver with no types.conf entry is also only matched by its IDs.

        Printer and Queue are taken from piped objects by property name; the other fields are not, so piping
        a record from Get-OMEPSMap looks up that EPR by its queue and printer only.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(ValueFromPipelineByPropertyName)]
        [Alias('Destination', 'OMQueue')]
        [ValidateNotNullOrEmpty()]
        [string]$Printer,

        [Parameter(ValueFromPipelineByPropertyName)]
        [Alias('EPR')]
        [ValidateNotNullOrEmpty()]
        [string]$Queue,

        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [string]$Server,

        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [string]$Driver,

        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [string]$Tray,

        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [string]$Duplex,

        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [string]$Paper,

        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [string]$RX,

        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [string]$Media,

        [Parameter()]
        [switch]$RetrieveNames,

        [Parameter()]
        [switch]$UseRegex
    )

    begin {
        # Query function: throw rather than return nothing, so "wrong server" never looks like "no EPRs"
        $ServerRole = Get-OMServerRole
        switch ($ServerRole) {
            'MPS'   { $TypesConfPath = [System.IO.Path]::Combine($env:OMHOME, 'system', 'types.conf') }
            'TRN'   { $TypesConfPath = [System.IO.Path]::Combine($env:OMHOME, 'constants', 'types.conf') }
            'BKP'   { throw 'On the secondary MPS server, the eps_map is not available' }
            default { throw 'Not on an OMPlus server' }
        }

        # Read the eps_map once. Record properties: Server, EPR, Destination, Driver, Tray, Duplex, Paper, RX, Media
        $EPSMap = @((Get-OMEPSMap).EPSMap)

        # Search parameter -> eps_map record property.  Printer and Queue can change with each piped object,
        # so the search terms are collected in the process block.
        $FieldMap = [ordered]@{
            Server  = 'Server'
            Queue   = 'EPR'
            Printer = 'Destination'
            Driver  = 'Driver'
            Tray    = 'Tray'
            Duplex  = 'Duplex'
            Paper   = 'Paper'
            RX      = 'RX'
            Media   = 'Media'
        }

        # types.conf is needed to show names, and to match tray, paper or media by name
        $NamesNeeded = $RetrieveNames -or $PSBoundParameters.ContainsKey('Tray') -or
            $PSBoundParameters.ContainsKey('Paper') -or $PSBoundParameters.ContainsKey('Media')

        $TypesConf  = $null
        $DriverList = @()
        if ($NamesNeeded) {
            if (Test-Path -LiteralPath $TypesConfPath -PathType Leaf) {
                $TypesConf = New-Object -TypeName xml
                $TypesConf.Load($TypesConfPath)
                $DriverList = @($TypesConf.SelectNodes('/OMPLUS/PTYPE') | ForEach-Object { $_.GetAttribute('name') })
            }
            elseif ($RetrieveNames) {
                Write-Warning -Message ('types.conf was not found at {0}; the tray, paper and media IDs are shown instead of names' -f $TypesConfPath)
            }
            else {
                Write-Warning -Message ('types.conf was not found at {0}; tray, paper and media are only matched by their IDs' -f $TypesConfPath)
            }
        }

        # Returns the display names for one record's tray, duplex, paper and media, or $null when they
        # cannot be looked up (no types.conf, or a driver it does not define).  -Quiet hides the warnings for
        # IDs the driver does not define, so searching does not warn about records that are not returned.
        $GetNames = {
            param($Record, [switch]$Quiet)

            if (-not $TypesConf) { return $null }

            # XPath is case-sensitive: use the driver's exact spelling from types.conf
            $TypesDriver = $DriverList | Where-Object { $_ -eq $Record.Driver } | Select-Object -First 1
            if (-not $TypesDriver) {
                if (-not $Quiet) {
                    Write-Verbose -Message ('This driver ({0}) does not have any types.conf definition' -f $Record.Driver)
                }
                return $null
            }

            $Resolve = @{ TypesConf = $TypesConf; Driver = $TypesDriver; Quiet = [bool]$Quiet }

            @{
                Tray   = Resolve-OMTypeName @Resolve -ElementPath 'TRAYS/TRAY'  -Value $Record.Tray  -Label 'Tray'
                Paper  = Resolve-OMTypeName @Resolve -ElementPath 'PSIZE/PAPER' -Value $Record.Paper -Label 'Paper size'
                Media  = Resolve-OMTypeName @Resolve -ElementPath 'MTYPE/MEDIA' -Value $Record.Media -Label 'Media type'
                Duplex = switch ($Record.Duplex) {
                    { [string]::IsNullOrWhiteSpace($_) } { 'none'; break }
                    'Horizontal' { 'Short Edge'; break }
                    'Vertical'   { 'Long Edge'; break }
                    default      { $Record.Duplex }
                }
            }
        }
    }

    process {
        # The fields to search on for this call (or this piped object), with their terms.  The variables are
        # read rather than $PSBoundParameters, which keeps a piped value after the next object is bound
        # without it; every field rejects an empty value, so a non-empty variable means the field was given.
        $Terms = [ordered]@{}
        foreach ($Name in $FieldMap.Keys) {
            $Value = [string](Get-Variable -Name $Name -ValueOnly -Scope Local)
            if (-not [string]::IsNullOrEmpty($Value)) {
                $Terms[$Name] = $Value.Trim()
            }
        }

        foreach ($Record in $EPSMap) {
            $Names   = $null
            $Matched = $true

            foreach ($Name in $Terms.Keys) {
                $Raw = [string]$Record.($FieldMap[$Name])

                # Every value the field can be searched by: the eps_map value, 'none' for an empty field,
                # the types.conf name for tray/paper/media, and Short Edge/Long Edge for duplex
                $Candidates = [System.Collections.Generic.List[string]]::new()
                $Candidates.Add($Raw)
                if ([string]::IsNullOrWhiteSpace($Raw)) {
                    $Candidates.Add('none')
                }
                if ($Name -in 'Tray', 'Paper', 'Media') {
                    if ($null -eq $Names) { $Names = & $GetNames $Record -Quiet }
                    if ($Names) { $Candidates.Add($Names[$Name]) }
                }
                if ($Name -eq 'Duplex') {
                    switch ($Raw) {
                        'Horizontal' { $Candidates.Add('Short Edge') }
                        'Vertical'   { $Candidates.Add('Long Edge') }
                    }
                }

                $Term = $Terms[$Name]
                $FieldMatched = if ($UseRegex) {
                    @($Candidates | Where-Object { $_ -match $Term }).Count -gt 0
                }
                else {
                    $Candidates -contains $Term
                }

                if (-not $FieldMatched) {
                    $Matched = $false
                    break
                }
            }

            if (-not $Matched) { continue }

            $Shown = if ($RetrieveNames) { & $GetNames $Record } else { $null }

            if (-not $Shown) {
                [pscustomobject]@{
                    Server  = $Record.Server
                    Queue   = $Record.EPR
                    Printer = $Record.Destination
                    Driver  = $Record.Driver
                    Tray    = $Record.Tray
                    Duplex  = $Record.Duplex
                    Paper   = $Record.Paper
                    RX      = $Record.RX
                    Media   = $Record.Media
                }
                continue
            }

            $RxSetting = if ([string]::IsNullOrWhiteSpace($Record.RX)) { 'none' } else { $Record.RX }

            [pscustomobject]@{
                Server  = $Record.Server
                Queue   = $Record.EPR
                Printer = $Record.Destination
                Driver  = $Record.Driver
                Tray    = $Shown.Tray
                Duplex  = $Shown.Duplex
                Paper   = $Shown.Paper
                RX      = $RxSetting
                Media   = $Shown.Media
            }
        }
    }
}
