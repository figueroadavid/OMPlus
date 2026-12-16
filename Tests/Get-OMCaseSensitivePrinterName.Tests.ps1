BeforeDiscovery {
    $script:OnWindows = [System.Environment]::OSVersion.Platform -eq 'Win32NT'
}

BeforeAll {
    . (Join-Path $PSScriptRoot 'TestHelpers.ps1')
    . (Get-OMSource 'Get-OMCaseSensitivePrinterName')
    $script:SavedOMHOME = $env:OMHOME
    $env:OMHOME = New-OMTestHome -Root $TestDrive -Printers 'LAB-9-240', 'PRINTER01', 'Printer02', 'PRINTER05', 'PRINTER15'
}

AfterAll {
    $env:OMHOME = $script:SavedOMHOME
}

Describe 'Get-OMCaseSensitivePrinterName' {
    It 'returns the name of an existing printer' {
        Get-OMCaseSensitivePrinterName -Printer 'LAB-9-240' | Should -Be 'LAB-9-240'
    }

    It 'returns the folder name in its real case when given another case' -Skip:(-not $script:OnWindows) {
        Get-OMCaseSensitivePrinterName -Printer 'lab-9-240' | Should -BeExactly 'LAB-9-240'
    }

    It 'trims spaces around the name' {
        Get-OMCaseSensitivePrinterName -Printer '  LAB-9-240 ' | Should -Be 'LAB-9-240'
    }

    It 'accepts the -PrinterName alias' {
        Get-OMCaseSensitivePrinterName -PrinterName 'LAB-9-240' | Should -Be 'LAB-9-240'
    }

    It 'returns nothing for a printer that does not exist' {
        Get-OMCaseSensitivePrinterName -Printer 'NOPE-1' | Should -BeNullOrEmpty
    }

    It 'expands a ? wildcard to every match' {
        @(Get-OMCaseSensitivePrinterName -Printer 'PRINTER?5' | Sort-Object) | Should -Be @('PRINTER05', 'PRINTER15')
    }

    It 'expands a * wildcard to every match' {
        @(Get-OMCaseSensitivePrinterName -Printer 'PRINTER*' | Sort-Object) | Should -Be @('PRINTER01', 'Printer02', 'PRINTER05', 'PRINTER15')
    }

    It 'looks up every name piped in' {
        @('LAB-9-240', 'PRINTER01' | Get-OMCaseSensitivePrinterName) | Should -Be @('LAB-9-240', 'PRINTER01')
    }

    It 'takes names from a PrinterName property on piped objects' {
        @([pscustomobject]@{ PrinterName = 'PRINTER05' } | Get-OMCaseSensitivePrinterName) | Should -Be 'PRINTER05'
    }

    It 'rejects an empty name' {
        { Get-OMCaseSensitivePrinterName -Printer '' } | Should -Throw
    }

    It 'throws when OMHOME is not set' {
        $Saved = $env:OMHOME
        try {
            $env:OMHOME = ''
            { Get-OMCaseSensitivePrinterName -Printer 'LAB-9-240' } | Should -Throw '*OMHOME is not set*'
        }
        finally { $env:OMHOME = $Saved }
    }

    It 'throws when the printers folder is missing' {
        $Saved = $env:OMHOME
        try {
            $env:OMHOME = [System.IO.Path]::Combine($TestDrive, 'no_such_home')
            { Get-OMCaseSensitivePrinterName -Printer 'LAB-9-240' } | Should -Throw '*printers folder was not found*'
        }
        finally { $env:OMHOME = $Saved }
    }
}
