BeforeAll {
    . (Join-Path $PSScriptRoot 'TestHelpers.ps1')
    . (Get-OMSource 'Connect-OMPrinterURL')

    # A file that stands in for the browser's exe; the registry lookups are mocked to point at it
    $script:ChromePath = [System.IO.Path]::Combine($TestDrive, 'chrome.exe')
    $null = New-Item -ItemType File -Path $script:ChromePath -Force
    $script:URLs = @{
        'PRN-1' = 'http://10.0.0.1'
        'PRN-2' = 'https://10.0.0.2:8443/web/index.html'
        'PRN-3' = 'http://10.0.0.3'
        'NOURL-1' = 'none'
        'BLANK-1' = ''
        'FTP-1' = 'ftp://10.0.0.9'
        'BAD-1' = 'not a url'
    }
}

Describe 'Connect-OMPrinterURL' {
    BeforeEach {
        Mock Get-OMServerRole { 'MPS' }
        Mock Get-OMCaseSensitivePrinterName { $script:URLs.Keys + 'PRN-4', 'PRN-5' | Where-Object { $_ -eq $Printer } }
        Mock Get-OMPrinterConfiguration {
            $Name = "$Printer"
            $URL = if ($script:URLs.ContainsKey($Name)) { $script:URLs[$Name] } else { ('http://{0}.local' -f $Name.ToLower()) }
            [pscustomobject]@{ Printer = $Name; URL = $URL }
        }
        Mock Start-Process { }
        Mock Start-Sleep { }
        # App Paths lookups: chrome.exe is found in any hive, other browsers are not installed
        Mock Get-ItemProperty { if ($LiteralPath -like '*\App Paths\chrome.exe') { [pscustomobject]@{ '(default)' = ('"{0}"' -f $script:ChromePath) } } }
    }

    Context 'opening pages in the default browser' {
        It 'opens the printer URL with Start-Process' {
            Connect-OMPrinterURL -Printer 'PRN-1'
            Should -Invoke Start-Process -Times 1 -Exactly -ParameterFilter { $FilePath -eq 'http://10.0.0.1/' -and -not $ArgumentList }
            Should -Invoke Get-OMPrinterConfiguration -Times 1 -Exactly -ParameterFilter { "$Printer" -eq 'PRN-1' -and "$Property" -eq 'URL' }
        }

        It 'keeps the scheme, port and path of the URL' {
            Connect-OMPrinterURL -Printer 'PRN-2'
            Should -Invoke Start-Process -Times 1 -Exactly -ParameterFilter { $FilePath -eq 'https://10.0.0.2:8443/web/index.html' }
        }

        It 'accepts the -Printer alias and pipeline input' {
            'PRN-1', 'PRN-2' | Connect-OMPrinterURL
            Connect-OMPrinterURL -Printer 'PRN-3'
            Should -Invoke Start-Process -Times 3 -Exactly
        }
    }

    Context 'choosing a browser' {
        It 'opens Chrome with -incognito and the quoted URL' {
            Connect-OMPrinterURL -Printer 'PRN-1' -UseThisBrowser Chrome
            Should -Invoke Start-Process -Times 1 -Exactly -ParameterFilter { $FilePath -eq $script:ChromePath -and "$ArgumentList" -eq '-incognito "http://10.0.0.1/"' }
        }

        It 'uses <Arguments> for <Browser>' -TestCases @(
            @{ Browser = 'MSEdge'; Exe = 'msedge.exe'; Arguments = '-inPrivate "http://10.0.0.1/"' }
            @{ Browser = 'FireFox'; Exe = 'firefox.exe'; Arguments = '-private-window "http://10.0.0.1/"' }
        ) {
            $script:TestExe = $Exe
            $script:TestExePath = [System.IO.Path]::Combine($TestDrive, $Exe)
            $null = New-Item -ItemType File -Path $script:TestExePath -Force
            Mock Get-ItemProperty { if ($LiteralPath -like ('*\App Paths\{0}' -f $script:TestExe)) { [pscustomobject]@{ '(default)' = $script:TestExePath } } }
            Connect-OMPrinterURL -Printer 'PRN-1' -UseThisBrowser $Browser
            Should -Invoke Start-Process -Times 1 -Exactly -ParameterFilter { $FilePath -eq $script:TestExePath -and "$ArgumentList" -eq $Arguments }
        }

        It 'throws when the browser is not installed' {
            { Connect-OMPrinterURL -Printer 'PRN-1' -UseThisBrowser FireFox } | Should -Throw '*FireFox does not appear to be installed*'
            Should -Invoke Start-Process -Times 0 -Exactly
        }

        It 'throws when the registered path does not exist' {
            Mock Get-ItemProperty { [pscustomobject]@{ '(default)' = [System.IO.Path]::Combine($TestDrive, 'gone.exe') } }
            { Connect-OMPrinterURL -Printer 'PRN-1' -UseThisBrowser Chrome } | Should -Throw '*does not appear to be installed*'
        }

        It 'looks the browser up with full registry provider paths, not HKLM: or HKCU:' {
            Connect-OMPrinterURL -Printer 'PRN-1' -UseThisBrowser Chrome
            Should -Invoke Get-ItemProperty -Times 1 -ParameterFilter {
                $LiteralPath -like 'registry::HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\chrome.exe'
            }
            Should -Invoke Get-ItemProperty -Times 0 -Exactly -ParameterFilter { $LiteralPath -match '^HK(LM|CU|CR|U):' }
        }

        It 'checks no registry key with the default browser' {
            Connect-OMPrinterURL -Printer 'PRN-1'
            Should -Invoke Get-ItemProperty -Times 0 -Exactly
        }

        It 'rejects a browser that is not in the list' {
            { Connect-OMPrinterURL -Printer 'PRN-1' -UseThisBrowser Opera } | Should -Throw
        }
    }

    Context 'printers that are skipped' {
        It 'warns and skips a name with a wildcard' {
            Connect-OMPrinterURL -Printer 'PRN-*' -WarningVariable Warn -WarningAction SilentlyContinue
            "$Warn" | Should -Match 'Wildcards are not allowed'
            Should -Invoke Get-OMCaseSensitivePrinterName -Times 0 -Exactly
            Should -Invoke Start-Process -Times 0 -Exactly
        }

        It 'warns and skips a printer that does not exist' {
            Connect-OMPrinterURL -Printer 'NOPE-1' -WarningVariable Warn -WarningAction SilentlyContinue
            "$Warn" | Should -Match 'Unable to locate printer \(NOPE-1\)'
            Should -Invoke Start-Process -Times 0 -Exactly
        }

        It 'warns and skips a printer whose URL is <Name>' -TestCases @(
            @{ Name = 'none'; Printer = 'NOURL-1'; Message = 'does not appear to have a web page' }
            @{ Name = 'blank'; Printer = 'BLANK-1'; Message = 'does not appear to have a web page' }
            @{ Name = 'not http or https'; Printer = 'FTP-1'; Message = 'not an http or https address' }
            @{ Name = 'not a URL'; Printer = 'BAD-1'; Message = 'not an http or https address' }
        ) {
            Connect-OMPrinterURL -Printer $Printer -WarningVariable Warn -WarningAction SilentlyContinue
            "$Warn" | Should -Match $Message
            Should -Invoke Start-Process -Times 0 -Exactly
        }

        It 'warns and carries on when a page cannot be opened' {
            Mock Start-Process { throw 'no handler' } -ParameterFilter { $FilePath -eq 'http://10.0.0.1/' }
            Connect-OMPrinterURL -Printer 'PRN-1', 'PRN-3' -WarningVariable Warn -WarningAction SilentlyContinue
            "$Warn" | Should -Match 'Unable to open the web page for PRN-1'
            Should -Invoke Start-Process -Times 1 -Exactly -ParameterFilter { $FilePath -eq 'http://10.0.0.3/' }
        }
    }

    Context 'pacing and the safety limit' {
        It 'waits 500 ms between pages, not before the first' {
            Connect-OMPrinterURL -Printer 'PRN-1', 'PRN-2', 'PRN-3'
            Should -Invoke Start-Sleep -Times 2 -Exactly -ParameterFilter { $Milliseconds -eq 500 }
        }

        It 'uses the delay given' {
            Connect-OMPrinterURL -Printer 'PRN-1', 'PRN-2' -DelayBetweenPrintersInMS 0
            Should -Invoke Start-Sleep -Times 1 -Exactly -ParameterFilter { $Milliseconds -eq 0 }
        }

        It 'does not wait for a printer that was skipped' {
            Connect-OMPrinterURL -Printer 'NOURL-1', 'PRN-1' -WarningAction SilentlyContinue
            Should -Invoke Start-Sleep -Times 0 -Exactly
        }

        It 'opens only the first 10 pages by default, and warns once' {
            $Names = @('PRN-1', 'PRN-2', 'PRN-3', 'PRN-4', 'PRN-5') + (1..8 | ForEach-Object { 'PRN-1' })
            $Names | Connect-OMPrinterURL -WarningVariable Warn -WarningAction SilentlyContinue
            Should -Invoke Start-Process -Times 10 -Exactly
            @($Warn | Where-Object { "$_" -match 'Only the first 10 pages' }) | Should -HaveCount 1
        }

        It 'uses the -SafetyThreshold given' {
            Connect-OMPrinterURL -Printer 'PRN-1', 'PRN-2', 'PRN-3' -SafetyThreshold 2 -WarningAction SilentlyContinue
            Should -Invoke Start-Process -Times 2 -Exactly
        }

        It 'rejects a SafetyThreshold over 100' {
            { Connect-OMPrinterURL -Printer 'PRN-1' -SafetyThreshold 101 } | Should -Throw
        }
    }

    Context 'server role' {
        It 'works on the secondary MPS' {
            Mock Get-OMServerRole { 'BKP' }
            Connect-OMPrinterURL -Printer 'PRN-1'
            Should -Invoke Start-Process -Times 1 -Exactly
        }

        It 'throws on a <Role> server' -TestCases @(@{ Role = 'TRN' }, @{ Role = 'NOT' }) {
            $script:Role = $Role
            Mock Get-OMServerRole { $script:Role }
            { Connect-OMPrinterURL -Printer 'PRN-1' } | Should -Throw '*not an OMPlus Master Print Server*'
        }
    }
}
