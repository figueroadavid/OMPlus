Function Set-OMPrinter {
    <#
    .SYNOPSIS
        Modifies the configuration of an existing printer
    .DESCRIPTION
        Takes a set of parameters and generates a command line string for the OMPlus utility lpadmin.exe;
        The script will pull the IP Address of the existing printer in order to prevent a new printer from
        being accidentally generated.
    .EXAMPLE
        PS C:\> $PrintSplat = @{
            IsTesting 				= $true
            Printer 			= 'TestPrinter'
            Notes 					= 'Test Notes; We added a update here'
        }
        PS C:\> Set-OMPrinter @PrintSplat
        D:\OMPlus\Server\bin\lpadmin.exe -pTESTPRINTER -v10.0.4.112!9100 -onoteinfo="Test Notes; We added an update here"

        This example inputs many different parameters and outputs the intended command line (because we are using
        the IsTesting parameter)
    .INPUTS
        [string]
        [IPAddress]
        [int]
        [switch]
        [bool]
    .OUTPUTS
        [pscustomobject]
        [string]
    .NOTES
        This command assembles the command line string for the lpadmin.exe utility.  This is a very complex
        utility with numerous options.  This is very similar to the New-OMPrinter command, however, it looks for
        the IP address out of the existing configuration.  This help prevents a new printer from being accidentally created.

        It creates the mandatory parameters in a collection, and then it adds the other subsequent parameters
        as supplied by the user.   The string is then output and the lpadmin.exe command line is either displayed
        or executed.

        This script was built referencing the OMPlus Delivery Manager PDF from PlusTechnologies
    .PARAMETER Printer
        This is the name of the printer to create
    .PARAMETER IPAddress
        The new IP address (or resolvable host name) for the printer.  If this is not supplied, or is blank,
        the printer's current IP address is kept.
    .PARAMETER TCPPort
        This is the TCP Port to use for printing on the printer.
        It defaults to standard TCP/IP printing on port 9100
        If TCPPort is not supplied, the printer's current port is kept.  If it is supplied but blank (for example,
        an empty cell in a spreadsheet), port 9100 is used.
    .PARAMETER LPRPort
        This is the queue name used for LPR/LPD printers
        If LPRPort is supplied but blank (for example, an empty cell in a spreadsheet), TCP port 515 is used.
    .PARAMETER Comment
        This is the optional comment for the printer.
    .PARAMETER HasInternalWebServer
        This will set the URL property for the printer.  If no custom URL is supplied, the printer's IP will 
        be set as a plain http://<ipaddress>, unless UseHTTPSforIntWebSrv is specified.
        Alias: URL
    .PARAMETER UseHTTPSforIntWebSrv
        This causes the switch for HasInternalWebServer to use HTTPS instead of HTTP.
    .PARAMETER CustomURL
        If the HasInternalWebServer switch is used, and this parameter is provided, this will be inserted as
        the URL to use for accessing the print server.  No validation is done against this CustomURL
    .PARAMETER PurgeTime
        This is the length of time (in seconds) a document is held before being purged.
    .PARAMETER PageLimit
        Specified the maximum number of pages that will be printed in a single job
    .PARAMETER Notes
        Adds text notes to the printer in the supported Notes field. If the value supplied to this parameter contains
        double quotes ("), they are stripped out automatically to prevent command line issues.
    .PARAMETER SupportNotes
        Adds text notes to the printer in the supported SupportNotes field. If the value supplied to this parameter contains
        double quotes ("), they are stripped out automatically to prevent command line issues.
    .PARAMETER OpenTime
        The amount of time the system will wait attempting to open a printer for sending a job.  
        If it is supplied but blank (for example, an empty cell in a spreadsheet), 5 seconds is used.
    .PARAMETER WriteTimeout
        Sets the amount of time that a print job must complete in before it is terminated
    .PARAMETER TranslationTable
        Sets a different translation table for the print jobs
    .PARAMETER Model
        Selects the correct type/model of driver for the printer.  The list of drivers can be obtained using the
        Get-OMDriverNames function.
    .PARAMETER Mode
        Selects the correct print mode for the printer. Most printers use the default value of 'termserv'
        The complete list is:
        'pipe','windows','termserv','netprint','ipp','telnet','alttelnet',
        'ftp','web','pager','fax','email','system','omplus','lpplus','directory',
        'reptdist','ecivprinter','Virtual','scsi','parallel','serial'
    .PARAMETER FormType
        Sets the printer to use a specific pre-defined form type.
    .PARAMETER PCAPPath
        If this is used, it defines the path where the PCAP capture will be outputted.
        This is primarily a troubleshooting function.
    .PARAMETER UserFilterPath
        Provides a path to a user-defined filter
    .PARAMETER Filter2
        Provides a path to a second user-defined filter
    .PARAMETER Filter3
        Provides a path to a third user-defined filter
    .PARAMETER CPSMetering
        Sets the maximum number of characters per second the printer will accept.
        Primarily for dot-matrix and band printers
    .PARAMETER Banner
        If this parameter is used with $true, a banner page is inserted
        If this parameter is used with $false, banner pages are turned off
    .PARAMETER LFtoCRLF
        If this parameter is used with $true, LineFeeds are converted to Carriage Return/LineFeed characters
        If this parameter is used with $false, the conversion of LineFeed to Carriage Return/LineFeed is explicitly turned off
    .PARAMETER CopyBreak
        If this parameter is used with $true, a form feed is output between copies of a print job
        If this parameter is used with $false, form feeds between copies of a print job are explicitly turned off
    .PARAMETER FileBreak
        If this parameter is used with $true, a form feed is output between print jobs
        If this parameter is used with $false, form feeds between print jobs are explicitly turned off
    .PARAMETER InsertMissingFF
        Inserts a form feed at the end of a file if there is not one there already
    .PARAMETER LandingZone
        This is the landing zone for the printer. Use 'none' to remove the landing zone.
        If LZ is specified (other than 'none') then the CA must also be specified.
    .PARAMETER CardAddress
        This is the card address for the landing zone.  This is usually the ip address of the printer,
        but it could also be the IP address of the ethernet card reader attached to the printer that handles authentication.
        If CardAddress is specified, but LandingZone is not, it will be ignored.
    .PARAMETER RX
        Applies an overlay for prescription printing
        The 3 options are
        y - Yes
        n - No
        s - Selectively apply; this is primarily used for printing prescriptions on plain paper.
    .PARAMETER IsTesting
        Used to test the output of the script.  It will generate the command line and output it, but not
        actually execute it.
    .PARAMETER IsFullTesting
        This shows all the bound parameters during testing
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [ValidateNotNullOrEmpty()]
        [Alias('PrinterName')]
        [string]$Printer,

        # Blank or not supplied = keep the current IP address
        [Parameter(ValueFromPipelineByPropertyName)]
        [ValidateScript({
            if ([string]::IsNullOrWhiteSpace($_)) {
                return $true
            }
            $parsed = $null
            if ([ipaddress]::TryParse($_, [ref]$parsed)) {
                return $true
            }
            try {
                $null = [System.Net.Dns]::GetHostEntry($_)
                return $true
            }
            catch {
                throw ('Could not resolve the IP address for "{0}"' -f $_)
            }
        })]
        [string]$IPAddress,

        # Not supplied = keep the current port; supplied but blank = 9100
        [Parameter(ValueFromPipelineByPropertyName)]
        [Alias('Port')]
        [ValidatePattern('^\s*\d*\s*$')]   # whole number, or blank (blank = see BlankDefaults)
        [string]$TCPPort,

        [Parameter(ValueFromPipelineByPropertyName)]
        [string]$LPRPort,

        [Parameter(ValueFromPipelineByPropertyName)]
        [string]$Model,

        [Parameter(ValueFromPipelineByPropertyName)]
        [string]$Comment,

        [Parameter(ValueFromPipelineByPropertyName)]
        [Alias('URL')]
        [switch]$HasInternalWebServer,

        [Parameter(ValueFromPipelineByPropertyName)]
        [switch]$UseHTTPSforIntWebSrv,

        [Parameter(ValueFromPipelineByPropertyName)]
        [ValidateScript({
            if ([string]::IsNullOrWhiteSpace($_)) {
                return $true   # blank = no change
            }
            $thisURI = [uri]"$_"
            if ($thisURI.IsUNC -or $thisURI.IsAbsoluteUri) {
                return $true
            }
            throw ('({0}) is not a valid URL' -f $thisURI)
        })]
        [string]$CustomURL,

        # No default: the mode is only changed when supplied, or when switching between LPR and TCP
        [Parameter(ValueFromPipelineByPropertyName)]
        [AllowEmptyString()]
        [ValidateSet('', 'termserv', 'netprint', 'pipe', 'windows', 'ipp', 'telnet', 'alttelnet',
                     'ftp', 'web', 'pager', 'fax', 'email', 'system', 'omplus', 'lpplus', 'directory',
                     'reptdist', 'ecivprinter', 'Virtual', 'scsi', 'parallel', 'serial')]
        [string]$Mode,

        [Parameter(ValueFromPipelineByPropertyName)]
        [ValidatePattern('^\s*\d*\s*$')]   # whole number, or blank (blank = see BlankDefaults)
        [string]$PurgeTime,

        [Parameter(ValueFromPipelineByPropertyName)]
        [ValidatePattern('^\s*\d*\s*$')]   # whole number, or blank (blank = see BlankDefaults)
        [string]$PageLimit,

        [Parameter(ValueFromPipelineByPropertyName)]
        [string]$Notes,

        [Parameter(ValueFromPipelineByPropertyName)]
        [string]$SupportNotes,

        [Parameter(ValueFromPipelineByPropertyName)]
        [ValidatePattern('^\s*\d*\s*$')]   # whole number, or blank (blank = see BlankDefaults)
        [string]$OpenTime,

        [Parameter(ValueFromPipelineByPropertyName)]
        [ValidatePattern('^\s*\d*\s*$')]   # whole number, or blank (blank = see BlankDefaults)
        [string]$WriteTimeout,

        [Parameter(ValueFromPipelineByPropertyName)]
        [string]$TranslationTable,

        [Parameter(ValueFromPipelineByPropertyName)]
        [string]$FormType,

        [Parameter(ValueFromPipelineByPropertyName)]
        [string]$PCAPPath,

        [Parameter(ValueFromPipelineByPropertyName)]
        [ValidateScript({ [string]::IsNullOrWhiteSpace($_) -or (Test-Path -Path $_) })]   # blank = no change
        [string]$UserFilterPath,

        [Parameter(ValueFromPipelineByPropertyName)]
        [ValidateScript({ [string]::IsNullOrWhiteSpace($_) -or (Test-Path -Path $_) })]   # blank = no change
        [string]$Filter2,

        [Parameter(ValueFromPipelineByPropertyName)]
        [ValidateScript({ [string]::IsNullOrWhiteSpace($_) -or (Test-Path -Path $_) })]   # blank = no change
        [string]$Filter3,

        [Parameter(ValueFromPipelineByPropertyName)]
        [ValidatePattern('^\s*\d*\s*$')]   # whole number, or blank (blank = see BlankDefaults)
        [string]$CPSMetering,

        [Parameter(ValueFromPipelineByPropertyName)]
        [ValidatePattern('^(?i)\s*(true|false|yes|no|y|n|1|0)?\s*$')]   # blank = no change
        [string]$Banner,

        [Parameter(ValueFromPipelineByPropertyName)]
        [Alias('lfc')]
        [ValidatePattern('^(?i)\s*(true|false|yes|no|y|n|1|0)?\s*$')]   # blank = no change
        [string]$LFtoCRLF,

        [Parameter(ValueFromPipelineByPropertyName)]
        [ValidatePattern('^(?i)\s*(true|false|yes|no|y|n|1|0)?\s*$')]   # blank = no change
        [string]$CopyBreak,

        [Parameter(ValueFromPipelineByPropertyName)]
        [ValidatePattern('^(?i)\s*(true|false|yes|no|y|n|1|0)?\s*$')]   # blank = no change
        [string]$FileBreak,

        # No default: the landing zone is only changed when LandingZone is supplied
        [Parameter(ValueFromPipelineByPropertyName)]
        [Alias('LZ')]
        [string]$LandingZone,

        [Parameter(ValueFromPipelineByPropertyName)]
        [ValidateScript({
            if ([string]::IsNullOrWhiteSpace($_)) {
                return $true
            }
            $parsed = $null
            if ([ipaddress]::TryParse($_, [ref]$parsed)) {
                return $true
            }
            try {
                $null = [System.Net.Dns]::GetHostEntry($_)
                return $true
            }
            catch {
                throw ('Could not resolve the IP address for "{0}"' -f $_)
            }
        })]
        [Alias('CA')]
        [string]$CardAddress,

        [Parameter(ValueFromPipelineByPropertyName)]
        [Alias('filesometimes')]
        [switch]$InsertMissingFF,

        # No default: RX is only changed when supplied
        [Parameter(ValueFromPipelineByPropertyName)]
        [AllowEmptyString()]
        [ValidateSet('', 'n', 'y', 's')]   # blank = no change
        [string]$RX,

        [Parameter(ValueFromPipelineByPropertyName)]
        [switch]$IsTesting,

        [Parameter(ValueFromPipelineByPropertyName)]
        [switch]$IsFullTesting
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
                throw ('On a transform server; printers should only be modified on the primary MPS: {0}' -f ($PrimaryMPS -join ', '))
            }
            'BKP' {
                $PrimaryMPS = Get-Content -Path ([System.IO.Path]::Combine($env:OMHOME, 'system', 'pingMaster'))
                throw ('On the secondary MPS; printers should only be modified on the primary MPS: {0}' -f ($PrimaryMPS -join ', '))
            }
            default {
                throw 'Not on an OMPlus server'
            }
        }

        $LPAdmin = [System.IO.Path]::Combine($env:OMHOME, 'bin', 'lpadmin.exe')
        if (-not (Test-Path -Path $LPAdmin)) {
            throw ('lpadmin.exe not found at {0}' -f $LPAdmin)
        }

        # Elevation is checked once here instead of a UAC prompt per printer.
        $Principal = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
        $IsAdmin = $Principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)

        # Cache lookups once rather than per pipeline item.
        # Same source as the Model ArgumentCompleter, so completion and validation always agree.
        $ValidModels = (Get-ChildItem -Path ([System.IO.Path]::Combine($env:OMHOME, 'model'))).Name

        # Values used when a column is present but the cell is blank.
        # $null = blank means "leave the current setting unchanged".
        $BlankDefaults = @{
            TCPPort      = 9100    # TCPPort column blank (and no LPRPort column)
            LPRPortAsTCP = 515     # LPRPort column blank (and no TCPPort column)
            OpenTime     = 5
            WriteTimeout = $null   # <-- CONFIRM: 5 would terminate any job that takes over 5s to send (current printers use 5399)
            PurgeTime    = $null
            PageLimit    = $null
            CPSMetering  = $null
        }

        # Returns the whole number for a numeric column, the BlankDefaults value when blank,
        # or $null when the parameter was not supplied at all

    }

    process {
        # ---- Everything per printer lives here, so pipeline input works. ----
        if ($IsFullTesting) {
            $PSBoundParameters
        }

        # The printer must already exist; this also gets the name in the case OMPlus stored it in
        # Exact names only: Get-OMCaseSensitivePrinterName accepts wildcards and could return several printers
        if ($Printer -match '[\*\?]') {
            Write-Error -Message ('Wildcards are not allowed; supply the exact printer name ({0})' -f $Printer)
            return
        }
        # Keep only a folder whose name is exactly the one supplied (ignoring case). This also rules out a
        # Windows 8.3 short name (e.g. PRINTE~1) matching a different printer.
        $thisPrinterName = @(Get-OMCaseSensitivePrinterName -Printer $Printer.Trim()) |
            Where-Object { $_ -eq $Printer.Trim() } | Select-Object -First 1
        if ($null -eq $thisPrinterName) {
            Write-Warning -Message ('This printer ({0}) does not exist; either correct the spelling of the printer name or use the New-OMPrinter command' -f $Printer)
            return   # skips this item only
        }

        if ($Model -and $Model -notin $ValidModels) {
            Write-Error -Message ('Model "{0}" is not a valid type. Valid types are:{1}{2}' -f
                $Model, [Environment]::NewLine, ($ValidModels -join [Environment]::NewLine))
            return
        }

        # ---- Resolve spreadsheet-friendly values ----
        $Bound = $PSBoundParameters
        $NewTCPPort      = if ([string]::IsNullOrWhiteSpace($TCPPort)) { $null } else { [int]$TCPPort.Trim() }
        $NewPurgeTime    = Resolve-OMNumber -ParamName 'PurgeTime'    -Bound $Bound -Defaults $BlankDefaults
        $NewPageLimit    = Resolve-OMNumber -ParamName 'PageLimit'    -Bound $Bound -Defaults $BlankDefaults
        $NewOpenTime     = Resolve-OMNumber -ParamName 'OpenTime'     -Bound $Bound -Defaults $BlankDefaults
        $NewWriteTimeout = Resolve-OMNumber -ParamName 'WriteTimeout' -Bound $Bound -Defaults $BlankDefaults
        $NewCPSMetering  = Resolve-OMNumber -ParamName 'CPSMetering'  -Bound $Bound -Defaults $BlankDefaults

        if ($null -ne $NewTCPPort -and ($NewTCPPort -lt 1 -or $NewTCPPort -gt 65535)) {
            Write-Error -Message ('TCPPort {0} for {1} is outside 1-65535; skipping it' -f $NewTCPPort, $thisPrinterName)
            return
        }
        if ($null -ne $NewOpenTime -and ($NewOpenTime -lt 1 -or $NewOpenTime -gt 180)) {
            Write-Error -Message ('OpenTime {0} for {1} is outside 1-180; skipping it' -f $NewOpenTime, $thisPrinterName)
            return
        }

        $NewBanner    = ConvertTo-OMBoolean -Value $Banner
        $NewLFtoCRLF  = ConvertTo-OMBoolean -Value $LFtoCRLF
        $NewCopyBreak = ConvertTo-OMBoolean -Value $CopyBreak
        $NewFileBreak = ConvertTo-OMBoolean -Value $FileBreak

        # lpadmin always requires -v<IP>!<port>, so the existing IP and port are read for every printer.
        # They are only replaced when TCPPort or LPRPort is supplied.
        $PrinterConfiguration = Get-OMPrinterConfiguration -Printer $thisPrinterName -Property all
        $ExistingIP = $PrinterConfiguration.IPAddress
        # LPR printers keep their queue name in LPRPort; for everything else LPRPort is 'none' and TCPPort holds the port
        $ExistingIsLPR = $PrinterConfiguration.LPRPort -and $PrinterConfiguration.LPRPort -ne 'none'
        $ExistingPort  = if ($ExistingIsLPR) { $PrinterConfiguration.LPRPort } else { $PrinterConfiguration.TCPPort }
        $IPChanged = -not [string]::IsNullOrWhiteSpace($IPAddress)
        $TargetIP  = if ($IPChanged) { $IPAddress.Trim() } else { $ExistingIP }
        if (-not $TargetIP) {
            Write-Error -Message ('Could not read the IP address of {0}; supply -IPAddress' -f $thisPrinterName)
            return
        }

        # ---- Build arguments: apart from -p and -v, only options that were explicitly supplied are changed ----
        $ArgString = [System.Collections.Generic.List[string]]::new()
        $ArgString.Add(('-p{0}' -f $thisPrinterName))

        # ---- Device (-v) and mode ----
        # Not supplied = keep the current port. Supplied but blank: TCPPort -> 9100, LPRPort -> TCP port 515.
        # When both columns are supplied, whichever has a value wins; both blank = keep the current port.
        $TCPBound = $PSBoundParameters.ContainsKey('TCPPort')
        # LPRPort 'none' is what Get-OMPrinterConfiguration returns for a printer that does not use LPR, so it
        # counts as not supplied; otherwise piping a configuration in would create an LPR queue named "none"
        $LPRIsNone = "$LPRPort".Trim() -eq 'none'
        $LPRBound = $PSBoundParameters.ContainsKey('LPRPort') -and -not $LPRIsNone
        $TCPValue = -not [string]::IsNullOrWhiteSpace($TCPPort)
        $LPRValue = -not [string]::IsNullOrWhiteSpace($LPRPort) -and -not $LPRIsNone

        if ($LPRValue) {
            if ($TCPValue) {
                Write-Warning -Message ('Both TCPPort and LPRPort supplied for {0}; using LPRPort "{1}"' -f $thisPrinterName, $LPRPort)
            }
            $NewIsLPR = $true
            $NewPort  = $LPRPort.Trim()
        }
        elseif ($TCPValue) {
            $NewIsLPR = $false
            $NewPort  = $NewTCPPort
        }
        elseif ($LPRBound -and -not $TCPBound) {
            $NewIsLPR = $false
            $NewPort  = $BlankDefaults.LPRPortAsTCP
        }
        elseif ($TCPBound -and -not $LPRBound) {
            $NewIsLPR = $false
            $NewPort  = $BlankDefaults.TCPPort
        }
        else {
            # Neither supplied, or both blank: keep the current device
            $NewIsLPR = $ExistingIsLPR
            $NewPort  = $ExistingPort
        }

        if (-not $NewPort) {
            Write-Error -Message ('Could not read the current port of {0}; supply -TCPPort or -LPRPort' -f $thisPrinterName)
            return
        }
        $ArgString.Add(('-v{0}!{1}' -f $TargetIP, $NewPort))
        $DeviceChanged = $IPChanged -or ([string]$NewPort -ne [string]$ExistingPort)

        # Mode is only sent when supplied, or when the printer switches between LPR and TCP
        if ($PSBoundParameters.ContainsKey('Mode') -and -not [string]::IsNullOrWhiteSpace($Mode)) {
            if ($NewIsLPR -and $Mode -ne 'netprint') {
                Write-Warning -Message ('LPR queue supplied for {0}; ignoring Mode "{1}" and using netprint' -f $thisPrinterName, $Mode)
                $ArgString.Add('-omode="netprint"')
            }
            else {
                $ArgString.Add(('-omode="{0}"' -f $Mode))
            }
        }
        elseif ($NewIsLPR -ne $ExistingIsLPR) {
            $ArgString.Add($(if ($NewIsLPR) { '-omode="netprint"' } else { '-omode="termserv"' }))
        }

        # A blank LandingZone (e.g. an empty CSV cell) means "no change"; only an explicit 'none' removes it
        if (-not [string]::IsNullOrWhiteSpace($LandingZone)) {
            if ($LandingZone -eq 'none') {
                $ArgString.Add('-oLZ=none')
                $ArgString.Add('-oCA=none')
            }
            elseif ($CardAddress) {
                $ArgString.Add(('-oLZ={0}' -f $LandingZone))
                $ArgString.Add(('-oCA={0}' -f $CardAddress))
            }
            else {
                # Unlike New-OMPrinter, do not set them to none here: that would remove an existing landing zone
                Write-Warning -Message 'LandingZone specified without CA; both are required; leaving the LZ & CA settings unchanged'
            }
        }
        elseif ($CardAddress) {
            Write-Warning -Message 'CardAddress only applies when LandingZone is also specified; ignoring'
        }

        if ($Comment)          { $ArgString.Add(('-ocmnt="{0}"'      -f (ConvertTo-SafeArg -Value $Comment -Name 'Comment'))) }
        if ($Notes)            { $ArgString.Add(('-onoteinfo="{0}"'  -f (ConvertTo-SafeArg -Value $Notes -Name 'Notes'))) }
        if ($SupportNotes)     { $ArgString.Add(('-osupport="{0}"'   -f (ConvertTo-SafeArg -Value $SupportNotes -Name 'SupportNotes'))) }
        if ($TranslationTable) { $ArgString.Add(('-otrantable="{0}"' -f $TranslationTable)) }
        # PT is a dcchealth key, not the model. -m (same as -i, "interface") is the System V model option;
        # confirm on a test printer that it updates "Model:" in the config file.
        if ($Model)            { $ArgString.Add(('-m{0}'             -f $Model)) }
        if ($PCAPPath)         { $ArgString.Add(('-oPcap="{0}"'      -f (ConvertTo-SafeArg -Value $PCAPPath -Name 'PCAPPath' -Replacement ''))) }
        if ($UserFilterPath)   { $ArgString.Add(('-ousrfilter="{0}"' -f $UserFilterPath)) }
        if ($Filter2)          { $ArgString.Add(('-ofilter2="{0}"'   -f $Filter2)) }
        if ($Filter3)          { $ArgString.Add(('-ofilter3="{0}"'   -f $Filter3)) }
        if ($FormType)         { $ArgString.Add(('-oform="{0}"'      -f $FormType)) }
        if ($InsertMissingFF)  { $ArgString.Add('-ofilesometimes') }
        if ($RX)               { $ArgString.Add(('-oRX={0}'          -f $RX.ToLower())) }

        # Numeric options: include when explicitly supplied (0 can be a meaningful value)
        if ($null -ne $NewPurgeTime)    { $ArgString.Add(('-opurgetime={0}' -f $NewPurgeTime)) }
        if ($null -ne $NewPageLimit)    { $ArgString.Add(('-opagelimit={0}' -f $NewPageLimit)) }
        if ($null -ne $NewOpenTime)     { $ArgString.Add(('-oopentime={0}'  -f $NewOpenTime)) }
        if ($null -ne $NewWriteTimeout) { $ArgString.Add(('-owritetime={0}' -f $NewWriteTimeout)) }
        if ($null -ne $NewCPSMetering)  { $ArgString.Add(('-ometering={0}'  -f $NewCPSMetering)) }

        # Tri-state options: on, explicitly off, or blank/not specified (no change)
        if ($null -ne $NewBanner)    { $ArgString.Add($(if ($NewBanner)    { '-obanner' }    else { '-onobanner' })) }
        if ($null -ne $NewLFtoCRLF)  { $ArgString.Add($(if ($NewLFtoCRLF)  { '-olfc' }       else { '-onolfc' })) }
        if ($null -ne $NewCopyBreak) { $ArgString.Add($(if ($NewCopyBreak) { '-ocopybreak' } else { '-onocopybreak' })) }
        if ($null -ne $NewFileBreak) { $ArgString.Add($(if ($NewFileBreak) { '-ofilebreak' } else { '-onofilebreak' })) }

        # Web server URL
        if ($HasInternalWebServer) {
            if ($CustomURL) {
                $ArgString.Add(('-ourl="{0}"' -f $CustomURL))
            }
            else {
                $Scheme = if ($UseHTTPSforIntWebSrv) { 'https' } else { 'http' }
                $ArgString.Add(('-ourl="{0}://{1}"' -f $Scheme, $TargetIP))
            }
        }
        elseif ($CustomURL -or $UseHTTPSforIntWebSrv) {
            Write-Warning -Message 'CustomURL/UseHTTPSforIntWebSrv only apply with -HasInternalWebServer; ignoring'
        }
        elseif ($IPChanged -and $PrinterConfiguration.URL -and $PrinterConfiguration.URL -ne 'none') {
            # The IP changed and no URL was supplied: if the current URL points at the old IP, repoint it at the
            # new one, keeping the scheme, port and path. URLs that use a host name or another address are left alone.
            $CurrentURL = $null
            if ([uri]::TryCreate($PrinterConfiguration.URL, [System.UriKind]::Absolute, [ref]$CurrentURL) -and
                $CurrentURL.Host -eq $ExistingIP) {
                $UpdatedURL = [System.UriBuilder]::new($CurrentURL)
                $UpdatedURL.Host = $TargetIP
                # UriBuilder adds ':80'/':443' only when the original had a non-default port, so default URLs stay clean
                $NewURL = $UpdatedURL.Uri.AbsoluteUri
                # [uri] adds a trailing '/' to bare addresses; keep the original form (http://10.30.99.99)
                if (-not $PrinterConfiguration.URL.EndsWith('/')) { $NewURL = $NewURL.TrimEnd('/') }
                $ArgString.Add(('-ourl="{0}"' -f $NewURL))
                Write-Verbose -Message ('Updating URL {0} -> {1}' -f $PrinterConfiguration.URL, $UpdatedURL.Uri.AbsoluteUri)
            }
        }

        # Only -p and an unchanged -v means nothing was asked to change
        if ($ArgString.Count -eq 2 -and -not $DeviceChanged) {
            Write-Warning -Message ('No settings were supplied to change for {0}' -f $thisPrinterName)
            return
        }

        $CommandLine = '"{0}" {1}' -f $LPAdmin, ($ArgString -join ' ')

        # ---- Output or execute ----
        if ($IsTesting -or $IsFullTesting) {
            $CommandLine
            return
        }

        if (-not $PSCmdlet.ShouldProcess($thisPrinterName, 'Modify OMPlus printer')) {
            return
        }

        if (-not $IsAdmin) {
            Write-Error -Message 'lpadmin.exe must be run elevated; re-run PowerShell as Administrator'
            return
        }

        Write-Verbose -Message ('Running: {0}' -f $CommandLine)
        $OutFile = [System.IO.Path]::GetTempFileName()
        $ErrFile = [System.IO.Path]::GetTempFileName()
        try {
            $StartProcArgs = @{
                FilePath               = $LPAdmin
                ArgumentList           = ($ArgString -join ' ')
                Wait                   = $true
                PassThru               = $true
                NoNewWindow            = $true
                RedirectStandardOutput = $OutFile
                RedirectStandardError  = $ErrFile
            }
            $Proc = Start-Process @StartProcArgs

            $StdOut = (Get-Content -Path $OutFile -Raw)
            $StdErr = (Get-Content -Path $ErrFile -Raw)

            if ($Proc.ExitCode -ne 0) {
                Write-Error -Message ('lpadmin failed for {0} (exit {1}): {2}{3}' -f $thisPrinterName, $Proc.ExitCode, $StdErr, $StdOut)
            }

            [pscustomobject]@{
                PrinterName = $thisPrinterName
                ExitCode    = $Proc.ExitCode
                Success     = ($Proc.ExitCode -eq 0)
            }
        }
        finally {
            Remove-Item -Path $OutFile, $ErrFile -ErrorAction SilentlyContinue
        }
    }
}
