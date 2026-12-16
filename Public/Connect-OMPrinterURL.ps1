Function Connect-OMPrinterURL {
    <#
        .SYNOPSIS
            Starts the printer web page
        .DESCRIPTION
            Retrieves the printer configuration and launches the web page with the default browser.
        .EXAMPLE
            PS C:\> Connect-OMPrinterURL -Printer Printer1,Printer2
 
            Launches the web page for Printer1, waits for 500ms, and launches the web page for Printer2
        .EXAMPLE 
            PS C:\> Connect-OMPrinterURL -Printer PRINTER01 -UseThisBrowser Chrome
 
            Launches the web page for Printer1 using Chrome in incognito mode.
        .PARAMETER Printer
            The script opens the web pages from this list of printers
        .PARAMETER DelayBetweenPrintersInMS
            This is the amount of delay between launching the printer web pages.  This gives the browser
            some time to establish the connection
        .PARAMETER SafetyThreshold
            This is the maximum number of pages the function will attempt to open.  This is a safety measure
            to prevent the browser and the system from being overwhelmed with requests to open web pages.
        .PARAMETER UseThisBrowser
            Lets the user select the browser to use to connect.  It will use the normal default browser
            if nothing is selected. 
            Currently, it has support for Edge, Chrome, and FireFox.
            Specifying the browser will cause it to be launched in its privacy mode.  
            Using the 'default' setting will not trigger the privacy mode.
 
        .INPUTS
            [string]
            [int]
        .OUTPUTS
            [none]
        .NOTES
            This reads in the configuration for the printers and gets the URL, and then uses
            Start-Process to launch the web page, with a configurable delay between each printer.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [Alias('PrinterName')]
        [ValidateNotNullOrEmpty()]
        [string[]]$Printer,
 
        [Parameter()]
        [ValidateRange(0, 60000)]
        [int]$DelayBetweenPrintersInMS = 500,
 
        [Parameter()]
        [ValidateRange(1, 100)]
        [int]$SafetyThreshold = 10,
 
        [Parameter()]
        [ValidateSet('MSEdge', 'Chrome', 'FireFox', 'default')]
        [string]$UseThisBrowser = 'default'
    )
 
    begin {
        $ServerRole = Get-OMServerRole
        if ($ServerRole -notin 'MPS', 'BKP') {
            throw 'The server is not an OMPlus Master Print Server'
        }
 
        Write-Verbose -Message 'Confirming if the selected browser is installed'
        # Exe name and private-mode argument for each browser. {0} is replaced with the quoted URL.
        $Browsers = @{
            'MSEdge'  = @{ Exe = 'msedge.exe';   Arguments = '-inPrivate {0}' }
            'Chrome'  = @{ Exe = 'chrome.exe';   Arguments = '-incognito {0}' }
            'FireFox' = @{ Exe = 'firefox.exe';  Arguments = '-private-window {0}' }
        }
 
        $ExeToUse = $null
        if ($UseThisBrowser -ne 'default') {
            $Browser = $Browsers[$UseThisBrowser]
            # Installed browsers register their full path under App Paths; this is also what lets
            # Start-Process find them by exe name, so it is the most reliable "is it installed" check
            $AppPathKeys = @(
                ('registry::HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\{0}' -f $Browser.Exe),
                ('registry::HKEY_LOCAL_MACHINE\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\App Paths\{0}' -f $Browser.Exe),
                ('registry::HKEY_CURRENT_USER\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\{0}' -f $Browser.Exe)
            )
            foreach ($Key in $AppPathKeys) {
                $Path = (Get-ItemProperty -LiteralPath $Key -ErrorAction SilentlyContinue).'(default)'
                if ($Path -and (Test-Path -LiteralPath $Path.Trim('"'))) {
                    $ExeToUse = $Path.Trim('"')
                    break
                }
            }
            if (-not $ExeToUse) {
                throw ('{0} does not appear to be installed, please try a different browser' -f $UseThisBrowser)
            }
            Write-Verbose -Message ('Using {0}' -f $ExeToUse)
        }
        else {
            Write-Verbose -Message 'No browser selected - using the registered default browser'
        }
 
        # Counted across the whole run (including piped input), not reset for each item
        $Launched     = 0
        $WarnedLimit  = $false
    }
 
    process {
        foreach ($Device in $Printer) {
            if ($Launched -ge $SafetyThreshold) {
                if (-not $WarnedLimit) {
                    Write-Warning -Message ('Only the first {0} pages will be launched; this is a measure to prevent the system from being overwhelmed' -f $SafetyThreshold)
                    $WarnedLimit = $true
                }
                return
            }
 
            # Exact names only (no wildcards), in the case OMPlus stored them
            if ($Device -match '[\*\?]') {
                Write-Warning -Message ('Wildcards are not allowed; supply the exact printer name ({0})' -f $Device)
                continue
            }
            $ThisPrinter = @(Get-OMCaseSensitivePrinterName -Printer $Device.Trim()) |
                Where-Object { $_ -eq $Device.Trim() } | Select-Object -First 1
            if (-not $ThisPrinter) {
                Write-Warning -Message ('Unable to locate printer ({0}); skipping' -f $Device)
                continue
            }
 
            $thisConfig = Get-OMPrinterConfiguration -Printer $ThisPrinter -Property URL
            $URL = if ($thisConfig) { [string]$thisConfig.URL } else { '' }
 
            if ([string]::IsNullOrWhiteSpace($URL) -or $URL.Trim() -eq 'none') {
                Write-Warning -Message ('This printer ({0}) does not appear to have a web page defined' -f $ThisPrinter)
                continue
            }
 
            # Only open real web addresses: Start-Process would also run a program or open a file path
            $ParsedURL = $null
            if (-not ([uri]::TryCreate($URL.Trim(), [System.UriKind]::Absolute, [ref]$ParsedURL) -and
                      $ParsedURL.Scheme -in 'http', 'https')) {
                Write-Warning -Message ('The URL for {0} ({1}) is not an http or https address; skipping' -f $ThisPrinter, $URL)
                continue
            }
 
            if ($Launched -gt 0) {
                Start-Sleep -Milliseconds $DelayBetweenPrintersInMS
            }
 
            try {
                if ($ExeToUse) {
                    # Build the argument from the template each time (the old code overwrote the template,
                    # so every printer after the first opened the first printer's page)
                    $Arguments = $Browsers[$UseThisBrowser].Arguments -f ('"{0}"' -f $ParsedURL.AbsoluteUri)
                    Start-Process -FilePath $ExeToUse -ArgumentList $Arguments -ErrorAction Stop
                }
                else {
                    Start-Process -FilePath $ParsedURL.AbsoluteUri -ErrorAction Stop
                }
                $Launched++
                Write-Verbose -Message ('Opened {0} for {1}' -f $ParsedURL.AbsoluteUri, $ThisPrinter)
            }
            catch {
                Write-Warning -Message ('Unable to open the web page for {0} ({1}): {2}' -f $ThisPrinter, $ParsedURL.AbsoluteUri, $_.Exception.Message)
            }
        }
    }
}
 
