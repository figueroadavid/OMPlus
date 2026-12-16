function Get-OMEPR {
    <#
    .SYNOPSIS
        Retrieve EPR's matching a specific name (queue or printer)
    .DESCRIPTION
        Uses the Get-OMEPSMap function to retrieve the OMPlus eps_map records and
        returns the records based on the the queue name (EPR Record), or the printer (OMPlus queue).
    .PARAMETER Printer
        This is the name of the printer.  It refers to the device as opposed to the individual tray.
        A printer can have multiple trays (queues).
 
    .PARAMETER Queue
        This is the name of the OMPlus queue.  It refers to the individual queue name/tray name as defined in Epic.
        Each physical tray in a printer can have its own queue name.
 
    .PARAMETER RetrieveNames
        This switch will cause the script to search the types.conf information and convert the numerical ID's for
        the trays, paper sizes, and media types to their names as presented in the driver.  The duplex settings are
        converted from Horizontal/Vertical to Short Edge/Long Edge.  This causes the outputted record data to look
        the same as it does in the java client interface.
 
    .PARAMETER UseRegex
        Matches the Printer or Queue value as a regular expression (anywhere in the name) instead of
        exactly.  Without this switch, the name must match exactly (ignoring case).
 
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
        ------                    -----           ---------   ------      ----    ------  -----   --  -----
        servername.domain.local   PRINTER01-RX    PRINTER01   LexUPDv2    !2              !1      n
 
    .EXAMPLE
        PS C:\> Get-OMEPR -Queue PRINTER01-RX  -RetrieveNames | format-Table -AutoSize
        Server                    Queue           Printer     Driver      Tray    Duplex  Paper   RX  Media
        ------                    -----           ---------   ------      ----    ------  -----   --  -----
        servername.domain.local   PRINTER01-RX    PRINTER01   LexUPDv2    Tray 2  none    Letter  n   none
 
    .INPUTS
        [string]
 
    .OUTPUTS
        [pscustomboject]
 
    .NOTES
        The script uses powershell Regular Expression matching, so all records that look the same
        as the inputted values will be retrieved.  This also means that the matching is done in a
        case-insensitive fashion (since we are running on Windows).
        This applies when -UseRegex is used; by default the name must match exactly (ignoring case).
 
        There are 2 basic modes of operation.  The first one is to get the specific EPR's based on the
        name of the EPR Queue name.  A single physical printer might have multiple EPR's (one per tray, or
        for mutually exclusive options - like duplexing/non-duplexing).
        The second mode is to pull EPRs based on the Printer - the physical printer definition.
 
        If the script is run on a transform server, the names will not be retrieved, because Types.conf does not
        exist on the Transform servers.
 
    #>
    [CmdletBinding(DefaultParameterSetName = 'byPrinter')]
    param(
        [Parameter(Mandatory, ValueFromPipelineByPropertyName, ParameterSetName = 'byPrinter')]
        [Alias('Destination', 'OMQueue')]
        [ValidateNotNullOrEmpty()]
        [string]$Printer,
 
        [Parameter(Mandatory, ValueFromPipelineByPropertyName, ParameterSetName = 'byQueue')]
        [Alias('EPR')]
        [ValidateNotNullOrEmpty()]
        [string]$Queue,
 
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
 
        # Load types.conf once, only when names are wanted
        $TypesConf  = $null
        $DriverList = @()
        if ($RetrieveNames) {
            if (Test-Path -LiteralPath $TypesConfPath -PathType Leaf) {
                $TypesConf = New-Object -TypeName xml
                $TypesConf.Load($TypesConfPath)
                $DriverList = @($TypesConf.SelectNodes('/OMPLUS/PTYPE') | ForEach-Object { $_.GetAttribute('name') })
            }
            else {
                Write-Warning -Message ('types.conf was not found at {0}; the tray, paper and media IDs are shown instead of names' -f $TypesConfPath)
            }
        }
 
        # Looks up the display name for one ID ('!260') under one driver. Returns 'none' for an empty field,
        # and the raw value (with a warning) when the ID is not defined for the driver.
    }
 
    process {
        switch ($PSCmdlet.ParameterSetName) {
            'byPrinter' { $Property = 'Destination'; $Term = $Printer.Trim() }
            'byQueue'   { $Property = 'EPR';         $Term = $Queue.Trim() }
        }
 
        # Exact by default. Names can contain regex characters (hidden queues end in '$'), so they are not
        # used as patterns unless -UseRegex is given.
        $Records = if ($UseRegex) {
            $EPSMap | Where-Object { $_.$Property -match $Term }
        }
        else {
            $EPSMap | Where-Object { $_.$Property -eq $Term }
        }
 
        foreach ($Record in $Records) {
            if (-not $RetrieveNames -or -not $TypesConf) {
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
 
            # XPath is case-sensitive: use the driver's exact spelling from types.conf
            $Driver = $DriverList | Where-Object { $_ -eq $Record.Driver } | Select-Object -First 1
 
            if (-not $Driver) {
                Write-Verbose -Message ('This driver ({0}) does not have any types.conf definition' -f $Record.Driver)
                $TrayName   = $Record.Tray
                $DuplexName = $Record.Duplex
                $PaperName  = $Record.Paper
                $MediaName  = $Record.Media
            }
            else {
                $TrayName   = Resolve-OMTypeName -TypesConf $TypesConf -Driver $Driver -ElementPath 'TRAYS/TRAY'  -Value $Record.Tray  -Label 'Tray'
                $PaperName  = Resolve-OMTypeName -TypesConf $TypesConf -Driver $Driver -ElementPath 'PSIZE/PAPER' -Value $Record.Paper -Label 'Paper size'
                $MediaName  = Resolve-OMTypeName -TypesConf $TypesConf -Driver $Driver -ElementPath 'MTYPE/MEDIA' -Value $Record.Media -Label 'Media type'
                $DuplexName = switch ($Record.Duplex) {
                    { [string]::IsNullOrWhiteSpace($_) } { 'none'; break }
                    'Horizontal' { 'Short Edge'; break }
                    'Vertical'   { 'Long Edge'; break }
                    default      { $Record.Duplex }
                }
            }
 
            $RxSetting = if ([string]::IsNullOrWhiteSpace($Record.RX)) { 'none' } else { $Record.RX }
 
            [pscustomobject]@{
                Server  = $Record.Server
                Queue   = $Record.EPR
                Printer = $Record.Destination
                Driver  = $Record.Driver
                Tray    = $TrayName
                Duplex  = $DuplexName
                Paper   = $PaperName
                RX      = $RxSetting
                Media   = $MediaName
            }
        }
    }
}
 