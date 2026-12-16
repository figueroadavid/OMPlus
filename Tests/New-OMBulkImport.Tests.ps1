BeforeAll {
    . (Join-Path $PSScriptRoot 'TestHelpers.ps1')
    # The real New-OMPrinter is loaded so New-OMBulkImport sees its real parameters and types; it is then
    # mocked, so no printer is created and lpadmin never runs.
    . (Get-OMSource 'New-OMPrinter', 'ConvertTo-OMBoolean', 'New-OMBulkImport')

    function New-TestCsv {
        param([string[]]$Lines, [string]$Name = ('import_{0}.csv' -f [guid]::NewGuid().ToString('N')))
        $Path = [System.IO.Path]::Combine($TestDrive, $Name)
        Set-Content -LiteralPath $Path -Value $Lines
        $Path
    }
}

Describe 'New-OMBulkImport' {
    BeforeEach {
        # -RemoveParameterValidation: the IPAddress check would look up any text that is not an IP address in DNS
        Mock New-OMPrinter { } -RemoveParameterValidation IPAddress
    }

    It 'sends each row to New-OMPrinter with the values from its columns' {
        $Csv = New-TestCsv -Lines @(
            'PrinterName,IPAddress,TCPPort,Comment',
            'LAB-9-240,10.1.2.3,9100,Front desk',
            'LAB-9-241,10.1.2.4,9101,Back office'
        )
        New-OMBulkImport -FilePath $Csv
        Should -Invoke -CommandName New-OMPrinter -Times 2 -Exactly
        Should -Invoke -CommandName New-OMPrinter -Times 1 -Exactly -ParameterFilter {
            $Printer -eq 'LAB-9-240' -and $IPAddress -eq '10.1.2.3' -and $TCPPort -eq 9100 -and $Comment -eq 'Front desk'
        }
        Should -Invoke -CommandName New-OMPrinter -Times 1 -Exactly -ParameterFilter {
            $Printer -eq 'LAB-9-241' -and $TCPPort -eq 9101 -and $Comment -eq 'Back office'
        }
    }

    It 'reads a file with another delimiter' {
        $Csv = New-TestCsv -Lines @('PrinterName|IPAddress|Comment', 'LAB-9-240|10.1.2.3|Front, desk')
        New-OMBulkImport -FilePath $Csv -Delimiter '|'
        Should -Invoke -CommandName New-OMPrinter -Times 1 -Exactly -ParameterFilter { $Printer -eq 'LAB-9-240' -and $Comment -eq 'Front, desk' }
    }

    It 'trims the values' {
        $Csv = New-TestCsv -Lines @('PrinterName,IPAddress,Comment', ' LAB-9-240 , 10.1.2.3 ,  Front desk  ')
        New-OMBulkImport -FilePath $Csv
        Should -Invoke -CommandName New-OMPrinter -Times 1 -Exactly -ParameterFilter { $Printer -eq 'LAB-9-240' -and $IPAddress -eq '10.1.2.3' -and $Comment -eq 'Front desk' }
    }

    It 'leaves blank cells out, so New-OMPrinter uses its own defaults' {
        $Csv = New-TestCsv -Lines @('PrinterName,IPAddress,TCPPort,Comment,Banner', 'LAB-9-240,10.1.2.3,,,')
        New-OMBulkImport -FilePath $Csv
        Should -Invoke -CommandName New-OMPrinter -Times 1 -Exactly -ParameterFilter {
            $Printer -eq 'LAB-9-240' -and
            -not $PesterBoundParameters.ContainsKey('TCPPort') -and
            -not $PesterBoundParameters.ContainsKey('Comment') -and
            -not $PesterBoundParameters.ContainsKey('Banner')
        }
    }

    It 'turns "<Text>" in a yes/no column into <Expected>' -TestCases @(
        @{ Text = 'TRUE'; Expected = $true }, @{ Text = 'yes'; Expected = $true }, @{ Text = 'Y'; Expected = $true }, @{ Text = '1'; Expected = $true },
        @{ Text = 'false'; Expected = $false }, @{ Text = 'No'; Expected = $false }, @{ Text = 'n'; Expected = $false }, @{ Text = '0'; Expected = $false }
    ) {
        $Csv = New-TestCsv -Lines @('PrinterName,IPAddress,Banner', ('LAB-9-240,10.1.2.3,{0}' -f $Text))
        New-OMBulkImport -FilePath $Csv
        Should -Invoke -CommandName New-OMPrinter -Times 1 -Exactly -ParameterFilter { $PesterBoundParameters.ContainsKey('Banner') -and $Banner -eq $Expected }
    }

    It 'turns a yes/no value into a switch for a [switch] parameter' {
        $Csv = New-TestCsv -Lines @('PrinterName,IPAddress,DoNotValidate,IsTesting', 'LAB-9-240,10.1.2.3,yes,TRUE', 'LAB-9-241,10.1.2.4,no,false')
        New-OMBulkImport -FilePath $Csv
        Should -Invoke -CommandName New-OMPrinter -Times 1 -Exactly -ParameterFilter { $Printer -eq 'LAB-9-240' -and $DoNotValidate -and $IsTesting }
        Should -Invoke -CommandName New-OMPrinter -Times 1 -Exactly -ParameterFilter { $Printer -eq 'LAB-9-241' -and -not $DoNotValidate -and -not $IsTesting }
    }

    It 'skips a row with a value that is not yes/no, with an error, and carries on with the others' {
        $Csv = New-TestCsv -Lines @('PrinterName,IPAddress,Banner', 'LAB-9-240,10.1.2.3,maybe', 'LAB-9-241,10.1.2.4,yes')
        # The error is written inside the pipeline that feeds New-OMPrinter, so -ErrorVariable does not see it; 2>&1 does
        $Err = @(New-OMBulkImport -FilePath $Csv 2>&1 | Where-Object { $_ -is [System.Management.Automation.ErrorRecord] })
        $Err | Should -HaveCount 1
        "$Err" | Should -Match 'Row 2 \(LAB-9-240\).*maybe.*Banner'
        Should -Invoke -CommandName New-OMPrinter -Times 1 -Exactly
        Should -Invoke -CommandName New-OMPrinter -Times 1 -Exactly -ParameterFilter { $Printer -eq 'LAB-9-241' }
    }

    It 'warns once about columns that are not New-OMPrinter parameters, and does not pass them on' {
        $Csv = New-TestCsv -Lines @('PrinterName,IPAddress,Building,Floor', 'LAB-9-240,10.1.2.3,Main,2', 'LAB-9-241,10.1.2.4,Main,3')
        New-OMBulkImport -FilePath $Csv -WarningVariable Warn -WarningAction SilentlyContinue
        $Warn | Should -HaveCount 1
        "$Warn" | Should -Match 'Building, Floor'
        Should -Invoke -CommandName New-OMPrinter -Times 2 -Exactly
    }

    It 'skips the comment row written by New-OMSampleBulkImportFile -IncludeComments' {
        $Csv = New-TestCsv -Lines @(
            'PrinterName,IPAddress,TCPPort',
            '"Mandatory parameter; Name used to create the actual printer","Mandatory parameter; IP address","Mandatory parameter: The TCP port"',
            'LAB-9-240,10.1.2.3,9100'
        )
        New-OMBulkImport -FilePath $Csv
        Should -Invoke -CommandName New-OMPrinter -Times 1 -Exactly
        Should -Invoke -CommandName New-OMPrinter -Times 1 -Exactly -ParameterFilter { $Printer -eq 'LAB-9-240' }
    }

    It 'skips a row whose first column starts with #' {
        $Csv = New-TestCsv -Lines @(
            'PrinterName,IPAddress,Comment',
            '# Name of the printer,# IP address,# Comment for the printer',
            'LAB-9-240,10.1.2.3,Front desk'
        )
        New-OMBulkImport -FilePath $Csv
        Should -Invoke -CommandName New-OMPrinter -Times 1 -Exactly
        Should -Invoke -CommandName New-OMPrinter -Times 0 -Exactly -ParameterFilter { $Printer -like '#*' }
    }

    It 'warns when the file has no records' {
        $Csv = New-TestCsv -Lines @('PrinterName,IPAddress')
        New-OMBulkImport -FilePath $Csv -WarningVariable Warn -WarningAction SilentlyContinue
        "$Warn" | Should -Match 'no records'
        Should -Invoke -CommandName New-OMPrinter -Times 0 -Exactly
    }

    It 'throws when the file does not exist' {
        { New-OMBulkImport -FilePath ([System.IO.Path]::Combine($TestDrive, 'missing.csv')) } | Should -Throw -ExpectedMessage '*does not exist*'
    }

    It 'sends every row down one pipeline to New-OMPrinter' {
        $Lines = @('PrinterName,IPAddress') + (1..12 | ForEach-Object { 'LAB-{0},10.1.2.{0}' -f $_ })
        $Csv = New-TestCsv -Lines $Lines
        New-OMBulkImport -FilePath $Csv
        Should -Invoke -CommandName New-OMPrinter -Times 12 -Exactly
    }
}
