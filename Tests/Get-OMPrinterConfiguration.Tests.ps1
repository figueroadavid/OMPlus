BeforeAll {
    . (Join-Path $PSScriptRoot 'TestHelpers.ps1')
    . (Get-OMSource 'Get-OMPrinterConfiguration')
    $script:SavedOMHOME = $env:OMHOME
    $env:OMHOME = New-OMTestHome -Root $TestDrive -Printers 'TCP-1', 'LPR-1', 'ODD-1', 'NOCONFIG-1'

    function Set-TestConfig {
        param([string]$Printer, [string[]]$Lines)
        Set-Content -LiteralPath ([System.IO.Path]::Combine($env:OMHOME, 'printers', $Printer, 'configuration')) -Value $Lines
    }
    Set-TestConfig -Printer 'TCP-1' -Lines @(
        'Mode: termserv', 'Device: 10.30.99.99!9100', 'Model: omstandard.js', 'URL: http://10.30.99.99',
        'Accepttime: 001796417177', 'Enabletime: notanumber', 'Comments:  Front desk  ', 'FO: n', 'RX: n'
    )
    Set-TestConfig -Printer 'LPR-1' -Lines @('Mode: netprint', 'Device: 10.0.0.5!PASSTHRU', 'URL: none')
    Set-TestConfig -Printer 'ODD-1' -Lines @('Mode: termserv', 'this line has no key', 'Device: 10.0.0.6!9100')

    # The real helper is tested in its own file; here it returns the name as given, or nothing for MISSING-*
    Mock Get-OMCaseSensitivePrinterName { if ($Printer -notlike 'MISSING*') { $Printer } }
}

AfterAll {
    $env:OMHOME = $script:SavedOMHOME
}

Describe 'Get-OMPrinterConfiguration' {
    Context 'default property (Device)' {
        It 'splits a TCP device into IPAddress and TCPPort, with LPRPort none' {
            $Result = Get-OMPrinterConfiguration -Printer 'TCP-1'
            @($Result.PSObject.Properties.Name) | Should -Be @('Printer', 'IPAddress', 'TCPPort', 'LPRPort')
            $Result.Printer | Should -Be 'TCP-1'
            $Result.IPAddress | Should -Be '10.30.99.99'
            $Result.TCPPort | Should -Be 9100
            $Result.TCPPort | Should -BeOfType ([int])
            $Result.LPRPort | Should -Be 'none'
        }

        It 'gives an LPR device TCPPort 515 and the queue as LPRPort' {
            $Result = Get-OMPrinterConfiguration -Printer 'LPR-1'
            $Result.IPAddress | Should -Be '10.0.0.5'
            $Result.TCPPort | Should -Be 515
            $Result.LPRPort | Should -Be 'PASSTHRU'
        }
    }

    Context 'choosing properties' {
        It 'returns only the properties asked for, with Printer first' {
            $Result = Get-OMPrinterConfiguration -Printer 'TCP-1' -Property 'Mode', 'URL'
            @($Result.PSObject.Properties.Name) | Should -Be @('Printer', 'Mode', 'URL')
            $Result.URL | Should -Be 'http://10.30.99.99'
        }

        It 'reads the Device line when only IPAddress is asked for' {
            $Result = Get-OMPrinterConfiguration -Printer 'TCP-1' -Property 'IPAddress'
            $Result.IPAddress | Should -Be '10.30.99.99'
        }

        It 'returns every key with -Property All' {
            $Result = Get-OMPrinterConfiguration -Printer 'TCP-1' -Property 'All'
            foreach ($Name in 'Mode', 'IPAddress', 'TCPPort', 'LPRPort', 'Model', 'URL', 'Accepttime', 'Enabletime', 'Comments', 'FO', 'RX') {
                $Result.PSObject.Properties.Name | Should -Contain $Name
            }
        }

        It 'treats * like All' {
            (Get-OMPrinterConfiguration -Printer 'TCP-1' -Property '*').Model | Should -Be 'omstandard.js'
        }

        It 'matches property names in any case' {
            (Get-OMPrinterConfiguration -Printer 'TCP-1' -Property 'model').Model | Should -Be 'omstandard.js'
        }

        It 'trims values' {
            (Get-OMPrinterConfiguration -Printer 'TCP-1' -Property 'Comments').Comments | Should -Be 'Front desk'
        }

        It 'turns Accepttime into a DateTimeOffset from Unix seconds' {
            $Result = Get-OMPrinterConfiguration -Printer 'TCP-1' -Property 'Accepttime'
            $Result.Accepttime | Should -BeOfType ([System.DateTimeOffset])
            $Result.Accepttime.ToUnixTimeSeconds() | Should -Be 1796417177
        }

        It 'keeps a time that is not a number as text' {
            (Get-OMPrinterConfiguration -Printer 'TCP-1' -Property 'Enabletime').Enabletime | Should -Be 'notanumber'
        }

        It 'skips lines that are not Key: value' {
            $Result = Get-OMPrinterConfiguration -Printer 'ODD-1' -Property 'All'
            @($Result.PSObject.Properties.Name) | Should -Be @('Printer', 'Mode', 'IPAddress', 'TCPPort', 'LPRPort')
        }

        It 'rejects a property that is not in the list' {
            { Get-OMPrinterConfiguration -Printer 'TCP-1' -Property 'Colour' } | Should -Throw
        }
    }

    Context 'several printers' {
        It 'returns one object per printer, in order' {
            @(Get-OMPrinterConfiguration -Printer 'TCP-1', 'LPR-1').Printer | Should -Be @('TCP-1', 'LPR-1')
        }

        It 'takes printers from the pipeline' {
            @('TCP-1', 'LPR-1' | Get-OMPrinterConfiguration).Count | Should -Be 2
        }

        It 'takes a PrinterName property from piped objects' {
            ([pscustomobject]@{ PrinterName = 'LPR-1' } | Get-OMPrinterConfiguration).Printer | Should -Be 'LPR-1'
        }

        It 'warns and skips a printer that does not exist' {
            $Result = @(Get-OMPrinterConfiguration -Printer 'MISSING-1', 'TCP-1' -WarningVariable Warn -WarningAction SilentlyContinue)
            $Result.Printer | Should -Be @('TCP-1')
            "$Warn" | Should -Match 'MISSING-1'
        }

        It 'writes an error and carries on when a configuration file cannot be read' {
            $Output = @(Get-OMPrinterConfiguration -Printer 'NOCONFIG-1', 'TCP-1' 2>&1)
            $Errors = @($Output | Where-Object { $_ -is [System.Management.Automation.ErrorRecord] })
            $Errors | Should -HaveCount 1
            "$($Errors[0])" | Should -Match 'NOCONFIG-1'
            @($Output | Where-Object { $_ -isnot [System.Management.Automation.ErrorRecord] }).Printer | Should -Be @('TCP-1')
        }
    }

    It 'throws when OMHOME is not set' {
        $Saved = $env:OMHOME
        try {
            $env:OMHOME = ''
            { Get-OMPrinterConfiguration -Printer 'TCP-1' } | Should -Throw '*Not on an OMPlus server*'
        }
        finally { $env:OMHOME = $Saved }
    }
}
