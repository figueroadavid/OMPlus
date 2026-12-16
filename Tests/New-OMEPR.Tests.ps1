BeforeAll {
    . (Join-Path $PSScriptRoot 'TestHelpers.ps1')
    . (Get-OMSource 'New-OMEPR', 'ConvertTo-OMEPSLine')
    $script:SavedOMHOME = $env:OMHOME
    $script:Header = '#Server|PrinterPath|Queue|CType|Tray|Duplex|Size|RX|Media'
    $script:Srv = 'srv1.domain.local'

    # Get-OMTypeTable is tested in its own file; here it returns fixed tables
    $script:Tables = @{
        'LexUPDv2|Trays'      = @([pscustomobject]@{ TrayName = 'Tray 1'; TrayID = 1 }, [pscustomobject]@{ TrayName = 'Tray 4'; TrayID = 257 },
                                  [pscustomobject]@{ TrayName = 'Twin'; TrayID = 7 }, [pscustomobject]@{ TrayName = 'Twin'; TrayID = 8 })
        'LexUPDv2|PaperSizes' = @([pscustomobject]@{ PaperSizeName = 'Letter'; PaperSizeID = 1 }, [pscustomobject]@{ PaperSizeName = 'Legal'; PaperSizeID = 5 })
        'LexUPDv2|MediaTypes' = @([pscustomobject]@{ MediaTypeName = 'Plain'; MediaTypeID = 257 }, [pscustomobject]@{ MediaTypeName = 'Labels'; MediaTypeID = 260 })
    }
    function New-TestEnvironment {
        param([string[]]$Lines = @($script:Header), [switch]$NoTrailingNewLine)
        $env:OMHOME = New-OMTestHome -Root $TestDrive -Role MPS -Printers 'ZZ-108-37', 'LAB-9-240'
        New-OMTestTypesConf -Path ([System.IO.Path]::Combine($env:OMHOME, 'system', 'types.conf'))
        $script:EPSMapPath = [System.IO.Path]::Combine($env:OMHOME, 'system', 'eps_map')
        $Text = $Lines -join "`r`n"
        if (-not $NoTrailingNewLine) { $Text += "`r`n" }
        [System.IO.File]::WriteAllText($script:EPSMapPath, $Text)
    }
    function Get-TestEPSMapText { [System.IO.File]::ReadAllText($script:EPSMapPath) }
}

AfterAll {
    $env:OMHOME = $script:SavedOMHOME
}

# -ServerName is always given on the command line: its default runs a DNS lookup of this computer when
# the command starts, even when piped rows carry their own ServerName.
Describe 'New-OMEPR' {
    BeforeEach {
        New-TestEnvironment -Lines $script:Header, ('{0}|ZZ-108-37|ZZ-108-37|LexUPDv2|!1||!1|n||' -f $script:Srv)
        Mock Get-OMServerRole { 'MPS' }
        Mock Get-OMEPSMap { Read-OMTestEPSMap -Path $script:EPSMapPath }
        Mock Get-OMTypeTable { $script:Tables[('{0}|{1}' -f $DriverType, $Display)] }
        Mock New-OMEPSMapBackup { $true }
        Mock Update-OMTransformServer { }
    }

    Context 'building the record' {
        It 'builds a 9-field record, ending in |, with the IDs for the names given' {
            $Result = New-OMEPR -Queue 'ZZ-108-37-T4$' -Printer 'ZZ-108-37' -DriverName 'LexUPDv2' -TrayName 'Tray 4' -PaperSize 'Legal' -MediaType 'Labels' -DuplexOption 'Vertical' -IsRX 'y' -ServerName $script:Srv
            $Result | Should -Be ('{0}|ZZ-108-37-T4$|ZZ-108-37|LexUPDv2|!257|Vertical|!5|y|!260|' -f $script:Srv)
        }

        It 'leaves tray, duplex, paper and media empty and RX n by default' {
            New-OMEPR -Queue 'ZZ-108-37-B' -Printer 'ZZ-108-37' -DriverName 'LexUPDv2' -ServerName $script:Srv |
                Should -Be ('{0}|ZZ-108-37-B|ZZ-108-37|LexUPDv2||||n||' -f $script:Srv)
        }

        It 'treats blank DuplexOption and IsRX (CSV cells) as None and n' {
            New-OMEPR -Queue 'ZZ-108-37-B' -Printer 'ZZ-108-37' -DriverName 'LexUPDv2' -DuplexOption '' -IsRX '' -ServerName $script:Srv |
                Should -Be ('{0}|ZZ-108-37-B|ZZ-108-37|LexUPDv2||||n||' -f $script:Srv)
        }

        It 'writes RX in lower case' {
            (New-OMEPR -Queue 'ZZ-108-37-B' -Printer 'ZZ-108-37' -DriverName 'LexUPDv2' -IsRX 'Y' -ServerName $script:Srv).Split('|')[7] | Should -BeExactly 'y'
        }

        It 'upper-cases and trims the EPR and printer names' {
            (New-OMEPR -Queue ' zz-108-37-b ' -Printer ' zz-108-37 ' -DriverName 'LexUPDv2' -ServerName $script:Srv).Split('|')[1..2] | Should -BeExactly @('ZZ-108-37-B', 'ZZ-108-37')
        }

        It 'keeps the case with -AllowMixedCase' {
            (New-OMEPR -Queue 'Zz-Mixed' -Printer 'ZZ-108-37' -DriverName 'LexUPDv2' -AllowMixedCase -ServerName $script:Srv).Split('|')[1] | Should -BeExactly 'Zz-Mixed'
        }

        It 'accepts the EPR and Destination aliases' {
            New-OMEPR -EPR 'ZZ-108-37-C' -Destination 'ZZ-108-37' -DriverName 'LexUPDv2' -ServerName $script:Srv | Should -Not -BeNullOrEmpty
        }

        It 'rejects an invalid server name' {
            { New-OMEPR -Queue 'A' -Printer 'ZZ-108-37' -DriverName 'LexUPDv2' -ServerName 'not a host' } | Should -Throw '*invalid FQDN*'
        }

        It 'rejects a duplex option that is not in the list' {
            { New-OMEPR -Queue 'A' -Printer 'ZZ-108-37' -DriverName 'LexUPDv2' -DuplexOption 'Both' -ServerName $script:Srv } | Should -Throw
        }
    }

    Context 'type names' {
        It 'warns and leaves the field empty for a tray name the driver does not have' {
            $Result = New-OMEPR -Queue 'ZZ-108-37-B' -Printer 'ZZ-108-37' -DriverName 'LexUPDv2' -TrayName 'Tray 9' -ServerName $script:Srv -WarningVariable Warn -WarningAction SilentlyContinue
            $Result.Split('|')[4] | Should -Be ''
            "$Warn" | Should -Match 'No tray named "Tray 9"'
        }

        It 'writes an error and no record when a name matches more than one entry' {
            $Output = @(New-OMEPR -Queue 'ZZ-108-37-B' -Printer 'ZZ-108-37' -DriverName 'LexUPDv2' -TrayName 'Twin' -ServerName $script:Srv 2>&1)
            @($Output | Where-Object { $_ -is [System.Management.Automation.ErrorRecord] }) | Should -HaveCount 1
            @($Output | Where-Object { $_ -is [string] }) | Should -BeNullOrEmpty
        }

        It 'warns and leaves the type fields empty for a driver that is not in types.conf' {
            $Result = New-OMEPR -Queue 'ZEB-1' -Printer 'ZZ-108-37' -DriverName 'ZebraZPL' -TrayName 'Tray 1' -ServerName $script:Srv -WarningVariable Warn -WarningAction SilentlyContinue
            $Result | Should -Be ('{0}|ZEB-1|ZZ-108-37|ZebraZPL||||n||' -f $script:Srv)
            "$Warn" | Should -Match 'not in types.conf'
            Should -Invoke Get-OMTypeTable -Times 0 -Exactly
        }

        It 'reads each type table only once for many rows' {
            $Rows = 'A1', 'A2', 'A3' | ForEach-Object {
                [pscustomobject]@{ Queue = $_; Printer = 'ZZ-108-37'; DriverName = 'LexUPDv2'; TrayName = 'Tray 1'}
            }
            $null = $Rows | New-OMEPR -ServerName $script:Srv
            Should -Invoke Get-OMTypeTable -Times 1 -Exactly -ParameterFilter { $Display -eq 'Trays' }
        }
    }

    Context 'checks' {
        It 'warns and skips an EPR that is already in the eps_map (any case)' {
            $Result = New-OMEPR -Queue 'zz-108-37' -Printer 'ZZ-108-37' -DriverName 'LexUPDv2' -ServerName $script:Srv -WarningVariable Warn -WarningAction SilentlyContinue
            $Result | Should -BeNullOrEmpty
            "$Warn" | Should -Match 'Duplicate EPR'
        }

        It 'skips the second of two piped rows with the same EPR' {
            $Rows = 1..2 | ForEach-Object { [pscustomobject]@{ Queue = 'NEW-1'; Printer = 'ZZ-108-37'; DriverName = 'LexUPDv2'} }
            @($Rows | New-OMEPR -ServerName $script:Srv -WarningAction SilentlyContinue) | Should -HaveCount 1
        }

        It 'writes an error and skips an EPR whose printer does not exist' {
            $Output = @(New-OMEPR -Queue 'X-1' -Printer 'NOPE-1' -DriverName 'LexUPDv2' -ServerName $script:Srv 2>&1)
            "$($Output | Where-Object { $_ -is [System.Management.Automation.ErrorRecord] })" | Should -Match 'NOPE-1 does not exist'
            @($Output | Where-Object { $_ -is [string] }) | Should -BeNullOrEmpty
        }

        It 'creates it anyway, with a warning, with -OverRide' {
            $Result = New-OMEPR -Queue 'X-1' -Printer 'NOPE-1' -DriverName 'LexUPDv2' -OverRide -ServerName $script:Srv -WarningVariable Warn -WarningAction SilentlyContinue
            $Result | Should -Not -BeNullOrEmpty
            "$Warn" | Should -Match 'OverRide'
        }

        It 'rejects a | in a name' {
            $Output = @(New-OMEPR -Queue 'X|1' -Printer 'ZZ-108-37' -DriverName 'LexUPDv2' -ServerName $script:Srv 2>&1)
            "$($Output | Where-Object { $_ -is [System.Management.Automation.ErrorRecord] })" | Should -Match 'field separator'
        }
    }

    Context 'without -Append' {
        It 'returns the record and does not touch the eps_map' {
            $Before = Get-TestEPSMapText
            $null = New-OMEPR -Queue 'NEW-1' -Printer 'ZZ-108-37' -DriverName 'LexUPDv2' -ServerName $script:Srv
            Get-TestEPSMapText | Should -Be $Before
            Should -Invoke New-OMEPSMapBackup -Times 0 -Exactly
        }
    }

    Context 'with -Append' {
        It 'backs up, appends the records with CRLF and returns them' {
            $Rows = 'NEW-1', 'NEW-2' | ForEach-Object { [pscustomobject]@{ Queue = $_; Printer = 'LAB-9-240'; DriverName = 'LexUPDv2'} }
            $Result = @($Rows | New-OMEPR -ServerName $script:Srv -Append -WarningAction SilentlyContinue)
            $Result | Should -HaveCount 2
            Should -Invoke New-OMEPSMapBackup -Times 1 -Exactly
            $Expected = (@($script:Header, ('{0}|ZZ-108-37|ZZ-108-37|LexUPDv2|!1||!1|n||' -f $script:Srv), $Result[0], $Result[1]) -join "`r`n") + "`r`n"
            Get-TestEPSMapText | Should -BeExactly $Expected
        }

        It 'adds a line break first when the file does not end with one' {
            New-TestEnvironment -Lines $script:Header -NoTrailingNewLine
            $Result = New-OMEPR -Queue 'NEW-1' -Printer 'LAB-9-240' -DriverName 'LexUPDv2' -ServerName $script:Srv -Append -WarningAction SilentlyContinue
            Get-TestEPSMapText | Should -BeExactly ($script:Header + "`r`n" + $Result + "`r`n")
        }

        It 'warns to run Update-OMTransformServer when -UpdateTransform is not used' {
            $null = New-OMEPR -Queue 'NEW-1' -Printer 'LAB-9-240' -DriverName 'LexUPDv2' -ServerName $script:Srv -Append -WarningVariable Warn -WarningAction SilentlyContinue
            "$Warn" | Should -Match 'Update-OMTransformServer'
            Should -Invoke Update-OMTransformServer -Times 0 -Exactly
        }

        It 'runs Update-OMTransformServer once with -UpdateTransform' {
            $null = 'NEW-1', 'NEW-2' | ForEach-Object { [pscustomobject]@{ Queue = $_; Printer = 'LAB-9-240'; DriverName = 'LexUPDv2'} } |
                New-OMEPR -ServerName $script:Srv -Append -UpdateTransform
            Should -Invoke Update-OMTransformServer -Times 1 -Exactly
        }

        It 'throws and writes nothing when the backup fails' {
            Mock New-OMEPSMapBackup { $false }
            $Before = Get-TestEPSMapText
            { New-OMEPR -Queue 'NEW-1' -Printer 'LAB-9-240' -DriverName 'LexUPDv2' -ServerName $script:Srv -Append } | Should -Throw '*could not be backed up*'
            Get-TestEPSMapText | Should -Be $Before
        }

        It 'writes nothing with -WhatIf' {
            $Before = Get-TestEPSMapText
            $null = New-OMEPR -Queue 'NEW-1' -Printer 'LAB-9-240' -DriverName 'LexUPDv2' -ServerName $script:Srv -Append -WhatIf
            Get-TestEPSMapText | Should -Be $Before
            Should -Invoke New-OMEPSMapBackup -Times 0 -Exactly
        }

        It 'does nothing when every row was skipped' {
            $null = New-OMEPR -Queue 'ZZ-108-37' -Printer 'ZZ-108-37' -DriverName 'LexUPDv2' -ServerName $script:Srv -Append -WarningAction SilentlyContinue
            Should -Invoke New-OMEPSMapBackup -Times 0 -Exactly
        }
    }

    Context 'server role' {
        It 'throws on a transform server and names the primary MPS' {
            Mock Get-OMServerRole { 'TRN' }
            Set-Content -LiteralPath ([System.IO.Path]::Combine($env:OMHOME, 'system', 'receiveHosts')) -Value 'mps1.domain.local'
            { New-OMEPR -Queue 'A' -Printer 'ZZ-108-37' -DriverName 'LexUPDv2' -ServerName $script:Srv } | Should -Throw '*transform server*mps1.domain.local*'
        }

        It 'throws on the secondary MPS and names the primary MPS' {
            Mock Get-OMServerRole { 'BKP' }
            Set-Content -LiteralPath ([System.IO.Path]::Combine($env:OMHOME, 'system', 'pingMaster')) -Value 'mps1.domain.local'
            { New-OMEPR -Queue 'A' -Printer 'ZZ-108-37' -DriverName 'LexUPDv2' -ServerName $script:Srv } | Should -Throw '*secondary MPS*mps1.domain.local*'
        }

        It 'throws when not on an OMPlus server' {
            Mock Get-OMServerRole { 'NOT' }
            { New-OMEPR -Queue 'A' -Printer 'ZZ-108-37' -DriverName 'LexUPDv2' -ServerName $script:Srv } | Should -Throw '*Not on an OMPlus server*'
        }
    }
}
