# Printer name parameters are called -Printer, with PrinterName kept as an alias for existing scripts
BeforeDiscovery {
    $script:Commands = 'Connect-OMPrinterURL', 'Disable-OMPrinter', 'Enable-OMPrinter', 'Get-OMCaseSensitivePrinterName',
        'Get-OMInitialPrinterConfiguration', 'Get-OMPrinterConfiguration', 'New-OMPrinter', 'Remove-OMPrinter', 'Remove-OMPrintJob',
        'Send-OMTestPage', 'Set-OMPrinter', 'Set-OMPrinterRedirection' | ForEach-Object { @{ Command = $_; File = $_ } }
    $script:Commands += @{ Command = 'Sync-OMSecondaryPrinter'; File = 'Sync-OMSecondaryPrinter' }
}

BeforeAll {
    . (Join-Path $PSScriptRoot 'TestHelpers.ps1')
    $script:SavedOMHOME = $env:OMHOME
}

AfterAll { $env:OMHOME = $script:SavedOMHOME }

Describe '<Command> printer parameter' -ForEach $script:Commands {
    It 'is named Printer, with the alias PrinterName' {
        . (Get-OMSource $File)
        $Parameters = (Get-Command $Command).Parameters
        $Parameters.Keys | Should -Contain 'Printer'
        $Parameters.Keys | Should -Not -Contain 'PrinterName'
        $Parameters['Printer'].Aliases | Should -Contain 'PrinterName'
    }
}

Describe 'Set-OMPrinter with a piped configuration' {
    BeforeAll {
        . (Get-OMSource 'Set-OMPrinter', 'ConvertTo-OMBoolean', 'ConvertTo-SafeArg', 'Resolve-OMNumber', 'Get-OMServerRole', 'Get-OMCaseSensitivePrinterName', 'Get-OMPrinterConfiguration')
        $env:OMHOME = New-OMTestHome -Root $TestDrive -Role MPS -Printers 'TCP-1', 'LPR-1'
        Set-Content -LiteralPath "$env:OMHOME\printers\TCP-1\configuration" -Value 'Device: 10.1.2.3!9101'
        Set-Content -LiteralPath "$env:OMHOME\printers\LPR-1\configuration" -Value 'Device: 10.1.2.4!PRQ1'
    }

    It 'keeps a TCP printer on its TCP port (LPRPort none is not a queue name)' {
        $Line = Get-OMPrinterConfiguration -Printer 'TCP-1' | Set-OMPrinter -Notes 'x' -IsTesting
        $Line | Should -BeLike '*-pTCP-1 -v10.1.2.3!9101 -onoteinfo="x"'
    }

    It 'keeps the port when only LPRPort none is supplied' {
        Set-OMPrinter -Printer 'TCP-1' -LPRPort 'none' -Notes 'x' -IsTesting | Should -BeLike '*-v10.1.2.3!9101 *'
    }

    It 'keeps an LPR printer on its queue' {
        $Line = Get-OMPrinterConfiguration -Printer 'LPR-1' | Set-OMPrinter -Notes 'x' -IsTesting -WarningAction SilentlyContinue
        $Line | Should -BeLike '*-pLPR-1 -v10.1.2.4!PRQ1 -onoteinfo="x"'
    }
}

Describe 'New-OMBulkImport printer column' {
    BeforeAll {
        . (Get-OMSource 'New-OMBulkImport', 'New-OMSampleBulkImportFile', 'New-OMPrinter', 'ConvertTo-OMBoolean', 'ConvertTo-SafeArg', 'Get-OMServerRole', 'Get-OMPrinterList')
        $env:OMHOME = New-OMTestHome -Root $TestDrive -Role MPS
        $script:Csv = Join-Path $TestDrive 'printers.csv'
    }

    It 'accepts a <Column> column' -ForEach @{ Column = 'Printer' }, @{ Column = 'PrinterName' } {
        Set-Content -LiteralPath $Csv -Value "IPAddress,$Column,LPRPort,IsTesting", '10.1.2.3,LAB-1,none,yes', '10.1.2.4,LAB-2,none,yes'
        $Lines = @(New-OMBulkImport -FilePath $Csv)
        $Lines.Count | Should -Be 2
        $Lines[0] | Should -BeLike '*-pLAB-1 -v10.1.2.3!9100 -omode="termserv"*'
        $Lines[1] | Should -BeLike '*-pLAB-2 -v10.1.2.4!9100 *'
    }

    It 'stops when the file has both columns' {
        Set-Content -LiteralPath $Csv -Value 'Printer,PrinterName,IPAddress,IsTesting', 'A,B,10.1.2.3,yes'
        New-OMBulkImport -FilePath $Csv -ErrorVariable Err -ErrorAction SilentlyContinue | Should -BeNullOrEmpty
        "$Err" | Should -Match 'both a Printer and a PrinterName column'
    }

    It 'skips the comments row of a sample file' {
        $null = New-OMSampleBulkImportFile -FilePath $Csv -IncludeComments
        New-OMBulkImport -FilePath $Csv -ErrorVariable Err -ErrorAction SilentlyContinue | Should -BeNullOrEmpty
        "$Err" | Should -BeNullOrEmpty
    }
}
