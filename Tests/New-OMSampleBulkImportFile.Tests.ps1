BeforeAll {
    . (Join-Path $PSScriptRoot 'TestHelpers.ps1')
    # New-OMPrinter is loaded only to read its parameter names; it is never run
    . (Get-OMSource 'New-OMPrinter', 'New-OMSampleBulkImportFile')

    $script:AllOptional = (Get-Command -Name New-OMSampleBulkImportFile).Parameters['OptionalParameter'].Attributes |
        Where-Object { $_ -is [System.Management.Automation.ValidateSetAttribute] } |
        ForEach-Object ValidValues

    function New-TestPath { [System.IO.Path]::Combine($TestDrive, ('sample_{0}.csv' -f [guid]::NewGuid().ToString('N'))) }
}

Describe 'New-OMSampleBulkImportFile' {
    It 'writes a TCP header by default: Printer, IPAddress, TCPPort' {
        $Path = New-TestPath
        $null = New-OMSampleBulkImportFile -FilePath $Path
        @(Get-Content -LiteralPath $Path) | Select-Object -First 1 | Should -Be 'Printer,IPAddress,TCPPort'
    }

    It 'writes LPRPort instead of TCPPort for an LPR file' {
        $Path = New-TestPath
        $null = New-OMSampleBulkImportFile -FilePath $Path -PortType LPRPort
        @(Get-Content -LiteralPath $Path) | Select-Object -First 1 | Should -Be 'Printer,IPAddress,LPRPort'
    }

    It 'adds the optional columns in the order given, without repeats' {
        $Path = New-TestPath
        $null = New-OMSampleBulkImportFile -FilePath $Path -OptionalParameter 'Comment', 'Banner', 'Comment', 'IsTesting'
        @(Get-Content -LiteralPath $Path) | Select-Object -First 1 | Should -Be 'Printer,IPAddress,TCPPort,Comment,Banner,IsTesting'
    }

    It 'uses the delimiter given for the header' {
        $Path = New-TestPath
        $null = New-OMSampleBulkImportFile -FilePath $Path -Delimiter '|' -OptionalParameter 'Comment'
        @(Get-Content -LiteralPath $Path) | Select-Object -First 1 | Should -Be 'Printer|IPAddress|TCPPort|Comment'
    }

    It 'returns the file it wrote' {
        $Path = New-TestPath
        $Result = New-OMSampleBulkImportFile -FilePath $Path
        $Result | Should -BeOfType ([System.IO.FileInfo])
        $Result.FullName | Should -Be ([System.IO.Path]::GetFullPath($Path))
    }

    It 'writes a file that Import-Csv reads with the same columns, with -IncludeComments' {
        $Path = New-TestPath
        $null = New-OMSampleBulkImportFile -FilePath $Path -OptionalParameter 'Comment', 'Notes' -IncludeComments
        $Rows = @(Import-Csv -LiteralPath $Path)
        $Rows | Should -HaveCount 1
        @($Rows[0].PSObject.Properties.Name) | Should -Be @('Printer', 'IPAddress', 'TCPPort', 'Comment', 'Notes')
        $Rows[0].Comment | Should -Not -BeNullOrEmpty
    }

    It 'starts every value in the comment row with #' {
        $Path = New-TestPath
        $null = New-OMSampleBulkImportFile -FilePath $Path -OptionalParameter 'Comment', 'Banner' -IncludeComments
        $Row = @(Import-Csv -LiteralPath $Path)[0]
        foreach ($Property in $Row.PSObject.Properties) {
            $Property.Value | Should -BeLike '#*' -Because ('the {0} comment should be marked as a comment for New-OMBulkImport' -f $Property.Name)
        }
    }

    It 'has a comment for every column' {
        $Path = New-TestPath
        $null = New-OMSampleBulkImportFile -FilePath $Path -OptionalParameter $script:AllOptional -IncludeComments
        $Row = @(Import-Csv -LiteralPath $Path)[0]
        foreach ($Property in $Row.PSObject.Properties) {
            $Property.Value | Should -Not -BeNullOrEmpty -Because ('{0} needs a comment' -f $Property.Name)
        }
    }

    It 'only offers columns that are New-OMPrinter parameters' {
        $PrinterParams = (Get-Command -Name New-OMPrinter).Parameters.Keys
        $Missing = @($script:AllOptional + 'Printer', 'IPAddress', 'TCPPort', 'LPRPort' | Where-Object { $PrinterParams -notcontains $_ })
        $Missing | Should -BeNullOrEmpty -Because 'a column that is not a New-OMPrinter parameter is ignored by New-OMBulkImport'
    }

    It 'rejects an optional column that is not in the list' {
        { New-OMSampleBulkImportFile -FilePath (New-TestPath) -OptionalParameter 'Building' } | Should -Throw
    }

    It 'writes nothing with -WhatIf' {
        $Path = New-TestPath
        New-OMSampleBulkImportFile -FilePath $Path -WhatIf | Should -BeNullOrEmpty
        Test-Path -LiteralPath $Path | Should -BeFalse
    }
}
