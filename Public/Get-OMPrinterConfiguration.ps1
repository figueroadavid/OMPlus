Function Get-OMPrinterConfiguration {
    <#
        .SYNOPSIS
            Retrieves the properties of one or more configurations in OMPlus
        .DESCRIPTION
            The utility reads the configuration file from the printer directory and converts the information
            into a PSCustomObject.
        .EXAMPLE 
            PS C:\> Get-OMPrinterConfiguration -Printer Printer01
            Printer   IPAddress    TCPPort LPRPort
            -------   ---------    ------- -------
            Printer01 10.0.0.1     9100    none
 
        .EXAMPLE
            PS C:\> Get-OMPrinterConfiguration -Printer Printer01 -Property all
 
            Printer          : Printer01
            Mode             : termserv
            IPAddress        : 10.0.0.1
            TCPPort          : 9100
            Stty             : none
            Filter           : dcctmserv
            User_Filter      : none
            Def_form         : stock
            Form             : stock
            Accept           : y
            Accepttime       : 001443446160
            Acceptreason     : New Printer
            Enable           : y
            Enabletime       : 001445452018
            Enablereason     : Unknown
            Metering         : 0
            Model            : omstandard.js
            Filebreak        : n
            Copybreak        : n
            Banner           : n
            Lf_crlf          : y
            Close_delay      : 10
            Writetime        : 5399
            Opentime         : 180
            Purgetime        : 100
            Draintime        : 5399
            Terminfo         : dumb
            Pcap             : none
            URL              : http://10.0.0.1
            CMD1             : none
            Comments         : none
            Support          : none
            Xtable           : standard
            Notify_flag      : 0
            Notify_info      : none
            Two_way_protocol : none
            Two_way_address  : none
            Alt_dest         : none
            Sw_dest          : none
            Page_limit       : 0
            Data_types       : all
            FO               : n
            HD               : n
            PG               : y
            LG               : 0
            DC               : default
            CP               : y
            RT               : 30
            EM               : none
            PT               : none
            PD               : n
 
        .EXAMPLE
            PS C:\>Get-OMPrinterConfiguration -Printer Printer1, Printer2 -Property Mode, URL
 
            Printer                         Mode                        URL
            -------                         ----                        ---
            Printer1                        termserv                    http://10.0.0.1
            Printer2                        termserv                    http://10.0.0.2
            Printer3                        netprint                    none
 
        .PARAMETER Printer
            The name of the printer(s) to retrieve the configuration from
 
        .PARAMETER Property
            The list of properties to return from the printer objects queried
 
        .INPUTS
            [string]
        .OUTPUTS
            [pscustomobject]
        .NOTES
            The script reads in the properties to create a hashtable and the converts it a PSCustomObject.
            The printer configuration file does not provide the printers actual name, so the 'printer' property is
            automatically added containing the printer name.
            The printer's name is always added as a property to the return object.
    #>
    [CmdletBinding()]
    param(
        # Pipeline-enabled, so output from other commands with a Printer or PrinterName property can be piped in
        [Parameter(Mandatory, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [Alias('PrinterName')]
        [ValidateNotNullOrEmpty()]
        [string[]]$Printer,
 
        # IPAddress, TCPPort and LPRPort are not keys in the file; they are read from Device
        [Parameter()]
        [ValidateSet('All', 'Mode','Device','IPAddress','TCPPort','LPRPort','Stty','Filter','User_Filter','Def_form','Form','Accept',
        'Accepttime','Acceptreason','Enable','Enabletime','Enablereason','Metering',
        'Model','Filebreak','Copybreak','Banner','Lf_crlf','Close_delay','Writetime',
        'Opentime','Purgetime','Draintime','Terminfo','Pcap','URL','CMD1','Comments',
        'Support','Xtable','Notify_flag','Notify_info','Two_way_protocol',
        'Two_way_address','Alt_dest','Sw_dest','Page_limit','Data_types','FO','HD',
        'PG','LG','DC','CP','RT','EM','PT','PD','LZ','CA','RX','OP', '*')]
        [string[]]$Property = 'Device'
    )
 
    begin {
        if (-not $env:OMHOME -or -not (Test-Path -Path ([System.IO.Path]::Combine($env:OMHOME, 'printers')))) {
            throw 'Not on an OMPlus server, unable to do anything'
        }
 
        # Initialised explicitly: an unset variable would be read from the caller's scope
        $AllProperties = $Property -contains 'All' -or $Property -contains '*'
 
        # Asking for IPAddress, TCPPort or LPRPort means reading the Device line
        $WantedKeys = [System.Collections.Generic.HashSet[string]]::new([string[]]$Property, [System.StringComparer]::OrdinalIgnoreCase)
        if ($WantedKeys.Contains('IPAddress') -or $WantedKeys.Contains('TCPPort') -or $WantedKeys.Contains('LPRPort')) {
            [void]$WantedKeys.Add('Device')
        }
    }
 
    process {
        foreach ($Device in $Printer) {
            $originalPrinter = $Device
            $Device          = Get-OMCaseSensitivePrinterName -Printer $Device.Trim()
 
            if ($null -eq $Device) {
                Write-Warning -Message ('The printer ({0}) does not exist; skipping this printer' -f $originalPrinter)
                continue
            }
 
            $ConfigPath = [System.IO.Path]::Combine($env:OMHOME, 'printers', $Device, 'configuration')
            try {
                $Config = Get-Content -LiteralPath $ConfigPath -ErrorAction Stop
            }
            catch {
                Write-Error -Message ('Could not read the configuration for {0} ({1}): {2}' -f $Device, $ConfigPath, $_.Exception.Message)
                continue   # one unreadable printer does not stop the others
            }
 
            # Ordered hashtable, turned into an object once at the end (faster than Add-Member per property)
            $Output = [ordered]@{ Printer = $Device }
 
            foreach ($Line in $Config) {
                # Lines that are not "Key: value" are skipped; without this check, $Matches would still hold the
                # previous line's match and that key would be added a second time
                if ($Line -notmatch '^(?<KeyName>\w+):\s?(?<ValueName>.*)$') {
                    continue
                }
                $Key   = $Matches.KeyName
                $Value = $Matches.ValueName.Trim()
 
                if (-not ($AllProperties -or $WantedKeys.Contains($Key))) {
                    continue
                }
 
                if ($Key -eq 'Device') {
                    # Device is <ip>!<port> for TCP printers and <ip>!<queue name> for LPR printers
                    $IPAddress, $Port = $Value.Split('!', 2)
                    $Output['IPAddress'] = $IPAddress
                    if ($Port -match '^\d+$') {
                        $Output['TCPPort'] = [int]$Port
                        $Output['LPRPort'] = 'none'
                    }
                    else {
                        $Output['TCPPort'] = 515     # LPR/LPD port
                        $Output['LPRPort'] = $Port
                    }
                }
                elseif ($Key -eq 'Accepttime' -or $Key -eq 'Enabletime') {
                    # Stored as Unix seconds (e.g. 001796417177); keep the raw text if it is not a number
                    $Seconds = 0L
                    if ([long]::TryParse($Value, [ref]$Seconds)) {
                        $Output[$Key] = [System.DateTimeOffset]::FromUnixTimeSeconds($Seconds)
                    }
                    else {
                        $Output[$Key] = $Value
                    }
                }
                else {
                    $Output[$Key] = $Value
                }
            }
 
            [pscustomobject]$Output
        }
    }
}
 
