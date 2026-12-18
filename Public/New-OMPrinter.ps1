Function New-OMPrinter {
    <#
    .SYNOPSIS
        Creates printers for OMPlus

    .DESCRIPTION
        Takes a set of parameters and generates a command line string for the OMPlus utility lpadmin.exe

    .EXAMPLE
        PS C:\> $PrintSplat = @{
            IsTesting 				= $true
            Printer 			    = 'TestPrinter'
            IPAddress 				= '10.0.4.112'
            TCPPort					= 9100
            Comment 				= 'Beaker'
            HasInternalWebServer 	= $true
            PurgeTime 				= 45
            PageLimit 				= 5
            Notes 					= 'Test Notes'
            SupportNotes 			= 'Support Notes'
            WriteTimeout 			= 60
            Model 				    = 'omstandard.js'
            Mode 					= 'termserv'
            FormType 				= 'Letter'
            PCAPPath 				= 'c:\temp\test.pcap'
            CPSMetering 			= 5000
            Banner 					= $true
            FileBreak 				= $true
            CopyBreak 				= $true
            DoNotValidate 			= $true
            LFtoCRLF 				= $true
            InsertMissingFF 		= $true
        }
        PS C:\> New-OMPrinter @PrintSplat
        D:\OMPlus\Server\bin\lpadmin.exe -pTESTPRINTER -v10.0.4.112!9100 -omode="termserv" -opurgetime=45
        -ourl="http://10.0.4.112" -ometering=5000 -oPcap="c:\temp\test.pcap" -opagelimit=5 -onoteinfo="Test Notes" -z
        -owritetime=60 -ocmnt="Beaker" -obanner -oform="Letter" -olfc -onocopybreak -osupport="Support Notes"
        -ofilesometimes -onofilebreak -momstandard.js

        This example inputs many different parameters and outputs the intended command line (because we are using
        the IsTesting parameter)
    .INPUTS
        [string]
        [int]
        [switch]
        [bool]

    .OUTPUTS
        [pscustomobject]
        [string]

    .NOTES
        This command assembles the command line string for the lpadmin.exe utility.  This is a very complex
        utility with numerous options.  This script simplifies the typing and allows for an easier
        bulk creation of printers.

        It creates the mandatory parameters in a collection, and then it adds the other subsequent parameters
        as supplied by the user.   The string is then output and the lpadmin.exe command line is either displayed
        or executed.

        This script was built referencing the OMPlus Delivery Manager PDF from PlusTechnologies

    .PARAMETER Printer
        This is the name of the printer to create

    .PARAMETER IPAddress
        This is the ip address of the printer that will be created.  The script was built around IPv4, but
        there is nothing in the script to prevent it from using IPv6 (if lpadmin.exe supports it)
        The script checks if the passed value is a legitimate IP Address.  If it is not, then it checks if the supplied
        value is a resolvable name, and it throws an error if it is a name and is not resolvable.

    .PARAMETER TCPPort
        This is the TCP Port to use for printing on the newly created printer.
        It defaults to standard TCP/IP printing on port 9100

    .PARAMETER LPRPort
        This is the queue name used for LPR/LPD printers

    .PARAMETER Comment
        This is the optional comment for the printer.

    .PARAMETER LandingZone
        This is the landing zone for the printer. It defaults to 'none'
        If LZ is specified then the CA must also be specified.

    .PARAMETER CardAddress
        This is the card address for the landing zone.  This is usually the ip address of the printer,
        but it could also be the IP address of the ethernet card reader attached to the printer that handles authentication.
        If CardAddress is specified, but LandingZone is not, it will be ignored.

    .PARAMETER HasInternalWebServer
        This is used to flag the printer as having a supporting web page.
        If a CustomURL is not supplied, the script will add it for port 80 (http://<ipaddress>) unless UseHTTPSforIntWebSrv is specified.
        If the UseHTTPSforIntWebSrv is specified, the script will use HTTPS instead of HTTP.

    .PARAMETER CustomURL
        If the HasInternalWebServer switch is used, and this parameter is provided, this will be inserted as
        the URL to use for accessing the print server.  No validation is done against this CustomURL
    
    .PARAMETER UseHTTPSforIntWebSrv
        This causes the switch for HasInternalWebServer to use HTTPS instead of HTTP.
    
    .PARAMETER UseEpicFormat
        This converts printer names to upper case and replaces any spaces with hyphens.  This helps the name
        to conform to Epic requirements.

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

    .PARAMETER DoNotValidate
        Turns on the -z switch so that OMPlus does not try to validate the existence of the printer
        before creating it.
        This is primarily for use with bulk creation of printers.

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

    .PARAMETER RX
        Applies an overlay for prescription printing
        The 3 options are
        y - Yes
        n - No (default)
        s - Selectively apply; this is primarily used for printing prescriptions on plain paper.

    .PARAMETER IsTesting
        Used to test the output of the script.  It will generate the command line and output it, but not
        actually execute it.

    .PARAMETER IsFullTesting
        This shows all the bound parameters during testing

    .PARAMETER AllowMixedCase
        Allows the user to supply a printername in mixed case, otherwise, the printername is automatically converted
        to all UPPERCASE
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [ValidateNotNullOrEmpty()]
        [Alias('PrinterName')]
        [string]$Printer,

        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [ValidateNotNullOrEmpty()]
        [ValidateScript({
            if ([string]::IsNullOrWhiteSpace($_)) {
                throw ('The IP address cannot be null or empty')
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

        [Parameter(ValueFromPipelineByPropertyName)]
        [Alias('Port')]
        [ValidateRange(1, 65535)]
        [int]$TCPPort = 9100,

        [Parameter(ValueFromPipelineByPropertyName)]
        [string]$LPRPort,

        [Parameter(ValueFromPipelineByPropertyName)]
        [string]$Model,

        [Parameter(ValueFromPipelineByPropertyName)]
        [string]$Comment,

        [Parameter(ValueFromPipelineByPropertyName)]
        [switch]$HasInternalWebServer,

        [Parameter(ValueFromPipelineByPropertyName)]
        [switch]$UseHTTPSforIntWebSrv,

        [Parameter(ValueFromPipelineByPropertyName)]
        [string]$CustomURL,

        [Parameter(ValueFromPipelineByPropertyName)]
        [ValidateSet('termserv', 'netprint', 'pipe', 'windows', 'ipp', 'telnet', 'alttelnet',
                     'ftp', 'web', 'pager', 'fax', 'email', 'system', 'omplus', 'lpplus', 'directory',
                     'reptdist', 'ecivprinter', 'Virtual', 'scsi', 'parallel', 'serial')]
        [string]$Mode = 'termserv',

        [Parameter(ValueFromPipelineByPropertyName)]
        [Alias('z')]
        [switch]$DoNotValidate,

        [Parameter(ValueFromPipelineByPropertyName)]
        [ValidateRange(0, [int]::MaxValue)]
        [int]$PurgeTime,

        [Parameter(ValueFromPipelineByPropertyName)]
        [ValidateRange(0, [int]::MaxValue)]
        [int]$PageLimit,

        [Parameter(ValueFromPipelineByPropertyName)]
        [string]$Notes,

        [Parameter(ValueFromPipelineByPropertyName)]
        [string]$SupportNotes,

        [Parameter(ValueFromPipelineByPropertyName)]
        [ValidateRange(0, [int]::MaxValue)]
        [int]$WriteTimeout,

        [Parameter(ValueFromPipelineByPropertyName)]
        [string]$TranslationTable,

        [Parameter(ValueFromPipelineByPropertyName)]
        [string]$FormType,

        [Parameter(ValueFromPipelineByPropertyName)]
        [string]$PCAPPath,

        [Parameter(ValueFromPipelineByPropertyName)]
        [ValidateScript({ Test-Path -Path $_ })]
        [string]$UserFilterPath,

        [Parameter(ValueFromPipelineByPropertyName)]
        [ValidateScript({ Test-Path -Path $_ })]
        [string]$Filter2,

        [Parameter(ValueFromPipelineByPropertyName)]
        [ValidateScript({ Test-Path -Path $_ })]
        [string]$Filter3,

        [Parameter(ValueFromPipelineByPropertyName)]
        [ValidateRange(0, [int]::MaxValue)]
        [int]$CPSMetering,

        [Parameter(ValueFromPipelineByPropertyName)]
        [bool]$Banner,

        [Parameter(ValueFromPipelineByPropertyName)]
        [Alias('lfc')]
        [bool]$LFtoCRLF,

        [Parameter(ValueFromPipelineByPropertyName)]
        [bool]$CopyBreak,

        [Parameter(ValueFromPipelineByPropertyName)]
        [bool]$FileBreak,

        [Parameter(ValueFromPipelineByPropertyName)]
        [Alias('LZ')]
        [string]$LandingZone = 'none',

        [parameter(ValueFromPipelineByPropertyName)]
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

        [Parameter(ValueFromPipelineByPropertyName)]
        [ValidateSet('n','y','s')]
        [string]$RX = 'n',

        [Parameter(ValueFromPipelineByPropertyName)]
        [switch]$IsTesting,

        [Parameter(ValueFromPipelineByPropertyName)]
        [switch]$IsFullTesting,

        [Parameter(ValueFromPipelineByPropertyName)]
        [switch]$UseEpicFormat,

        [Parameter(ValueFromPipelineByPropertyName)]
        [switch]$AllowMixedCase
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
                throw ('On a transform server; printers should only be created on the primary MPS: {0}' -f ($PrimaryMPS -join ', '))
            }
            'BKP' {
                $PrimaryMPS = Get-Content -Path ([System.IO.Path]::Combine($env:OMHOME, 'system', 'pingMaster'))
                throw ('On the secondary MPS; printers should only be created on the primary MPS: {0}' -f ($PrimaryMPS -join ', '))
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
        $ValidModels = (Get-ChildItem -Path ([System.IO.Path]::Combine($env:OMHOME, 'model'))).name
        $ExistingPrinters = [System.Collections.Generic.HashSet[string]]::new(
            [string[]]@(Get-OMPrinterList), [System.StringComparer]::OrdinalIgnoreCase)
    }

    process {
        # ---- Everything per printer lives here, so pipeline input works. ----
        if ($IsFullTesting) {
            $PSBoundParameters
        }

        # Name normalisation
        $Name = $Printer.Trim()
        if ($UseEpicFormat) {
            Write-Verbose -Message 'UseEpicFormat: upper-casing and replacing spaces with hyphens'
            $Name = $Name.ToUpper().Replace(' ', '-')
        }
        elseif (-not $AllowMixedCase) {
            $Name = $Name.ToUpper()
        }

        if ($Name -match '[\s"!]') {
            Write-Error -Message ('Printer name "{0}" contains a space, double quote or "!"; use -UseEpicFormat or rename it' -f $Name)
            return   # skips this item only
        }

        if (-not $ExistingPrinters.Add($Name)) {
            Write-Warning -Message ('Printer {0} already exists (or is duplicated in this input); use Set-OMPrinter to change it' -f $Name)
            return
        }

        if ($Model -and $Model -notin $ValidModels) {
            Write-Error -Message ('Model "{0}" is not a valid type. Valid types are:{1}{2}' -f
                $Model, [Environment]::NewLine, ($ValidModels -join [Environment]::NewLine))
            [void]$ExistingPrinters.Remove($Name)
            return
        }

        # ---- Build arguments ----
        $ArgString = [System.Collections.Generic.List[string]]::new()
        $ArgString.Add(('-p{0}' -f $Name))

        # 'none' is what Get-OMPrinterConfiguration returns for a printer that does not use LPR
        if ($LPRPort -and $LPRPort.Trim() -ne 'none') {
            if ($PSBoundParameters.ContainsKey('Mode') -and $Mode -ne 'netprint') {
                Write-Warning -Message ('LPRPort supplied; ignoring Mode "{0}" and using netprint' -f $Mode)
            }
            $ArgString.Add(('-v{0}!{1}' -f $IPAddress, $LPRPort))
            $ArgString.Add('-omode="netprint"')
        }
        else {
            $ArgString.Add(('-v{0}!{1}' -f $IPAddress, $TCPPort))
            $ArgString.Add(('-omode="{0}"' -f $Mode))
        }

        if ($LandingZone -and $LandingZone -ne 'none') {
            if ($CardAddress) {
                $ArgString.Add('-oLZ={0}' -f $LandingZone)
                $ArgString.Add('-oCA={0}' -f $CardAddress)
            }
            else {
                Write-Warning -Message ('LandingZone specified without CA; both are required; setting them both to none')
                $ArgString.Add('-oLZ=none')
                $ArgString.Add('-oCA=none')
            }
        }
        else {
            $ArgString.Add('-oLZ=none')
            $ArgString.Add('-oCA=none')
        }

        if ($DoNotValidate)    { $ArgString.Add('-z') }
        if ($Comment)          { $ArgString.Add(('-ocmnt="{0}"'      -f (ConvertTo-SafeArg -Value $Comment -Name'Comment'))) }
        if ($Notes)            { $ArgString.Add(('-onoteinfo="{0}"'  -f (ConvertTo-SafeArg -Value $Notes -Name 'Notes'))) }
        if ($SupportNotes)     { $ArgString.Add(('-osupport="{0}"'   -f (ConvertTo-SafeArg -Value $SupportNotes -Name'SupportNotes'))) }
        if ($TranslationTable) { $ArgString.Add(('-otrantable="{0}"' -f $TranslationTable)) }
        if ($Model)            { $ArgString.Add(('-m{0}'             -f $Model)) } else { $ArgString.Add('-oPT=none') }
        if ($PCAPPath)         { $ArgString.Add(('-oPcap="{0}"'      -f (ConvertTo-SafeArg -Value $PCAPPath -Name 'PCAPPath' -Replacement ''))) }
        if ($UserFilterPath)   { $ArgString.Add(('-ousrfilter="{0}"' -f $UserFilterPath)) }
        if ($Filter2)          { $ArgString.Add(('-ofilter2="{0}"'   -f $Filter2)) }
        if ($Filter3)          { $ArgString.Add(('-ofilter3="{0}"'   -f $Filter3)) }
        if ($FormType)         { $ArgString.Add(('-oform="{0}"'      -f $FormType)) }
        if ($InsertMissingFF)  { $ArgString.Add('-ofilesometimes') }

        # Numeric options: include when explicitly supplied (0 can be a meaningful value)
        if ($PSBoundParameters.ContainsKey('PurgeTime'))    { $ArgString.Add(('-opurgetime={0}' -f $PurgeTime)) }
        if ($PSBoundParameters.ContainsKey('PageLimit'))    { $ArgString.Add(('-opagelimit={0}' -f $PageLimit)) }
        if ($PSBoundParameters.ContainsKey('WriteTimeout')) { $ArgString.Add(('-owritetime={0}' -f $WriteTimeout)) }
        if ($PSBoundParameters.ContainsKey('CPSMetering'))  { $ArgString.Add(('-ometering={0}'  -f $CPSMetering)) }

        # Tri-state options: on, explicitly off, or not specified
        if ($PSBoundParameters.ContainsKey('Banner'))    { $ArgString.Add($(if ($Banner)    { '-obanner' }    else { '-onobanner' })) }
        if ($PSBoundParameters.ContainsKey('LFtoCRLF'))  { $ArgString.Add($(if ($LFtoCRLF)  { '-olfc' }       else { '-onolfc' })) }
        if ($PSBoundParameters.ContainsKey('CopyBreak')) { $ArgString.Add($(if ($CopyBreak) { '-ocopybreak' } else { '-onocopybreak' })) }
        if ($PSBoundParameters.ContainsKey('FileBreak')) { $ArgString.Add($(if ($FileBreak) { '-ofilebreak' } else { '-onofilebreak' })) }

        # Unknown parameters that seem to be mandatory for replication from Primary MPS to Secondary MPS
        $ArgString.Add('-oFO=n')
        $ArgString.Add('-oHD=n')
        $ArgString.Add('-oPG=y')
        $ArgString.Add('-oLG=0')
        $ArgString.Add('-oDC=default')
        $ArgString.Add('-oCP=y')
        $ArgString.Add('-oRT=30')
        $ArgString.Add('-oEM=none')
        $ArgString.Add('-oPD=n')
        $ArgString.Add('-oOP=none')
        $ArgString.Add(('-oRX={0}' -f $RX.ToLower()))

        # Web server URL
        if ($HasInternalWebServer) {
            if ($CustomURL) {
                $ArgString.Add(('-ourl="{0}"' -f $CustomURL))
            }
            else {
                $Scheme = if ($UseHTTPSforIntWebSrv) { 'https' } else { 'http' }
                $ArgString.Add(('-ourl="{0}://{1}"' -f $Scheme, $IPAddress))
            }
        }
        elseif ($CustomURL -or $UseHTTPSforIntWebSrv) {
            Write-Warning -Message 'CustomURL/UseHTTPSforIntWebSrv only apply with -HasInternalWebServer; ignoring'
        }

        $CommandLine = '"{0}" {1}' -f $LPAdmin, ($ArgString -join ' ')

        # ---- Output or execute ----
        if ($IsTesting -or $IsFullTesting) {
            $CommandLine
            return
        }

        if (-not $PSCmdlet.ShouldProcess($Name, 'Create OMPlus printer')) {
            return
        }

        if (-not $IsAdmin) {
            Write-Error -Message 'lpadmin.exe must be run elevated; re-run PowerShell as Administrator'
            [void]$ExistingPrinters.Remove($Name)
            return
        }

        Write-Verbose -Message ('Running: {0}' -f $CommandLine)
        $OutFile = [System.IO.Path]::GetTempFileName()
        $ErrFile = [System.IO.Path]::GetTempFileName()
        try {
            $StartProcArgs = @{
                FilePath                = $LPAdmin 
                ArgumentList            = ($ArgString -join ' ') 
                Wait                    = $true
                PassThru                = $true
                NoNewWindow             = $true
                RedirectStandardOutput  = $OutFile
                RedirectStandardError   = $ErrFile
            }
            $Proc = Start-Process @StartProcArgs

            $StdOut = (Get-Content -Path $OutFile -Raw)
            $StdErr = (Get-Content -Path $ErrFile -Raw)

            if ($Proc.ExitCode -ne 0) {
                Write-Error -Message ('lpadmin failed for {0} (exit {1}): {2}{3}' -f $Name, $Proc.ExitCode, $StdErr, $StdOut)
                [void]$ExistingPrinters.Remove($Name)
            }

            [pscustomobject]@{
                PrinterName = $Name
                ExitCode    = $Proc.ExitCode
                Success     = ($Proc.ExitCode -eq 0)
            }
        }
        finally {
            Remove-Item -Path $OutFile, $ErrFile -ErrorAction SilentlyContinue
        }
    }
}
