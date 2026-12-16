BeforeAll {
    . (Join-Path $PSScriptRoot 'TestHelpers.ps1')
    . (Get-OMSource 'Remove-OMPrinter')
    $script:SavedOMHOME = $env:OMHOME
    $env:OMHOME = New-OMTestHome -Root $TestDrive -Role MPS
    $script:LPAdmin = [System.IO.Path]::Combine($env:OMHOME, 'bin', 'lpadmin.exe')
    $script:Existing = 'ZZ-108-37', 'LAB-9-240', 'PRN-3'
    $script:EPSMap = [pscustomobject]@{
        EPSMap = @(
            New-OMTestEPSRecord -EPR 'ZZ-108-37' -Destination 'ZZ-108-37'
            New-OMTestEPSRecord -EPR 'ZZ-108-37-RX$' -Destination 'ZZ-108-37'
            New-OMTestEPSRecord -EPR 'LAB-9-240' -Destination 'LAB-9-240'
        )
    }
}

AfterAll {
    $env:OMHOME = $script:SavedOMHOME
}

Describe 'Remove-OMPrinter' {
    BeforeEach {
        Mock Get-OMServerRole { 'MPS' }
        Mock Get-OMEPSMap { $script:EPSMap }
        # Returns the existing name for an exact match (any case), like the real helper
        Mock Get-OMCaseSensitivePrinterName { $script:Existing | Where-Object { $_ -eq $Printer } }
        Mock Start-Process { New-OMTestProcess -ExitCode 0 }
        Mock Start-Sleep { }
        Mock Remove-OMEPR { }
    }

    Context 'running lpadmin' {
        It 'runs bin\lpadmin.exe -x <name>, waiting and with output redirected' {
            $Result = Remove-OMPrinter -Printer 'PRN-3'
            Should -Invoke Start-Process -Times 1 -Exactly -ParameterFilter {
                $FilePath -eq $script:LPAdmin -and "$ArgumentList" -eq '-x PRN-3' -and $Wait -and $PassThru -and $NoNewWindow -and
                $RedirectStandardOutput -and $RedirectStandardError
            }
            $Result.PrinterName | Should -Be 'PRN-3'
            $Result.ExitCode | Should -Be 0
            $Result.Success | Should -BeTrue
        }

        It 'uses the printer name in its real case' {
            $null = Remove-OMPrinter -Printer 'prn-3'
            Should -Invoke Start-Process -Times 1 -Exactly -ParameterFilter { "$ArgumentList" -ceq '-x PRN-3' }
        }

        It 'reports a non-zero exit code as an error and Success false' {
            Mock Start-Process { New-OMTestProcess -ExitCode 2 }
            $Output = @(Remove-OMPrinter -Printer 'PRN-3' 2>&1)
            "$($Output | Where-Object { $_ -is [System.Management.Automation.ErrorRecord] })" | Should -Match 'failed to remove PRN-3 \(exit 2\)'
            ($Output | Where-Object { $_ -isnot [System.Management.Automation.ErrorRecord] }).Success | Should -BeFalse
        }

        It 'removes several printers, from the parameter or the pipeline' {
            $Result = @('PRN-3', 'LAB-9-240' | Remove-OMPrinter -WarningAction SilentlyContinue)
            $Result.PrinterName | Should -Be @('PRN-3', 'LAB-9-240')
            Should -Invoke Start-Process -Times 2 -Exactly
        }

        It 'takes a PrinterName property from piped objects' {
            $null = [pscustomobject]@{ PrinterName = 'PRN-3' } | Remove-OMPrinter
            Should -Invoke Start-Process -Times 1 -Exactly
        }
    }

    Context 'the delay between printers' {
        It 'does not wait before the first printer' {
            $null = Remove-OMPrinter -Printer 'PRN-3'
            Should -Invoke Start-Sleep -Times 0 -Exactly
        }

        It 'waits 3 seconds between removals by default' {
            $null = Remove-OMPrinter -Printer 'PRN-3', 'LAB-9-240', 'ZZ-108-37' -WarningAction SilentlyContinue
            Should -Invoke Start-Sleep -Times 2 -Exactly -ParameterFilter { $Seconds -eq 3 }
        }

        It 'uses the delay given' {
            $null = Remove-OMPrinter -Printer 'PRN-3', 'LAB-9-240' -DelayBetweenPrintersInSeconds 5 -WarningAction SilentlyContinue
            Should -Invoke Start-Sleep -Times 1 -Exactly -ParameterFilter { $Seconds -eq 5 }
        }

        It 'does not wait for a printer that was skipped' {
            $null = Remove-OMPrinter -Printer 'NOPE-1', 'PRN-3' -WarningAction SilentlyContinue
            Should -Invoke Start-Sleep -Times 0 -Exactly
        }

        It 'rejects a delay under 2 seconds' {
            { Remove-OMPrinter -Printer 'PRN-3' -DelayBetweenPrintersInSeconds 1 } | Should -Throw '*at least 2*'
        }
    }

    Context 'names that are skipped' {
        It 'rejects a name with * or ? and runs nothing' {
            $Output = @(Remove-OMPrinter -Printer 'PRN*', 'PRN-?' 2>&1)
            @($Output | Where-Object { $_ -is [System.Management.Automation.ErrorRecord] }) | Should -HaveCount 2
            Should -Invoke Start-Process -Times 0 -Exactly
            Should -Invoke Get-OMCaseSensitivePrinterName -Times 0 -Exactly
        }

        It 'warns and skips a printer that does not exist' {
            $Result = Remove-OMPrinter -Printer 'NOPE-1' -WarningVariable Warn -WarningAction SilentlyContinue
            $Result | Should -BeNullOrEmpty
            "$Warn" | Should -Match 'NOPE-1 does not exist'
            Should -Invoke Start-Process -Times 0 -Exactly
        }

        It 'runs nothing with -WhatIf' {
            $null = Remove-OMPrinter -Printer 'PRN-3' -WhatIf
            Should -Invoke Start-Process -Times 0 -Exactly
        }
    }

    Context 'EPRs of removed printers' {
        It 'warns about the EPRs left behind, without -RemoveEPRs' {
            $null = Remove-OMPrinter -Printer 'ZZ-108-37' -WarningVariable Warn -WarningAction SilentlyContinue
            "$Warn" | Should -Match 'remove the 2 EPR\(s\) associated with ZZ-108-37'
            "$Warn" | Should -Match ([regex]::Escape('ZZ-108-37-RX$'))
            Should -Invoke Remove-OMEPR -Times 0 -Exactly
        }

        It 'does not warn for a printer with no EPRs' {
            $null = Remove-OMPrinter -Printer 'PRN-3' -WarningVariable Warn -WarningAction SilentlyContinue
            $Warn | Should -BeNullOrEmpty
        }

        It 'calls Remove-OMEPR once at the end for every removed printer, with OverrideWarning' {
            $null = Remove-OMPrinter -Printer 'ZZ-108-37', 'PRN-3', 'LAB-9-240' -RemoveEPRs
            Should -Invoke Remove-OMEPR -Times 1 -Exactly -ParameterFilter {
                $LocateBy -eq 'Destination' -and "$SearchTerm" -eq 'ZZ-108-37 LAB-9-240' -and $OverrideWarning -and -not $SaveRemovedRecords
            }
        }

        It 'passes -SaveRemovedEPRs on as -SaveRemovedRecords' {
            $null = Remove-OMPrinter -Printer 'ZZ-108-37' -RemoveEPRs -SaveRemovedEPRs
            Should -Invoke Remove-OMEPR -Times 1 -Exactly -ParameterFilter { $SaveRemovedRecords }
        }

        It 'leaves the EPRs of a printer that lpadmin failed to remove' {
            Mock Start-Process { New-OMTestProcess -ExitCode 1 }
            $null = Remove-OMPrinter -Printer 'ZZ-108-37' -RemoveEPRs 2>$null
            Should -Invoke Remove-OMEPR -Times 0 -Exactly
        }

        It 'writes an error with the command to run when Remove-OMEPR fails' {
            Mock Remove-OMEPR { throw 'locked' }
            $Output = @(Remove-OMPrinter -Printer 'ZZ-108-37' -RemoveEPRs 2>&1)
            "$($Output | Where-Object { $_ -is [System.Management.Automation.ErrorRecord] })" | Should -Match '(?s)EPRs were not: .*locked.*Remove-OMEPR -LocateBy Destination -SearchTerm ZZ-108-37'
        }

        It 'warns that -SaveRemovedEPRs does nothing without -RemoveEPRs' {
            $null = Remove-OMPrinter -Printer 'PRN-3' -SaveRemovedEPRs -WarningVariable Warn -WarningAction SilentlyContinue
            "$Warn" | Should -Match 'SaveRemovedEPRs only applies'
        }
    }

    Context 'checks before anything runs' {
        It 'throws when not elevated' {
            Mock Get-OMTestPrincipal { New-OMTestPrincipal -IsAdmin $false }
            { Remove-OMPrinter -Printer 'PRN-3' } | Should -Throw '*elevated*'
            Should -Invoke Start-Process -Times 0 -Exactly
        }

        It 'throws when bin\lpadmin.exe is missing' {
            $Saved = $env:OMHOME
            try {
                $env:OMHOME = New-OMTestHome -Root $TestDrive -ToolFolders 'system'
                { Remove-OMPrinter -Printer 'PRN-3' } | Should -Throw '*lpadmin.exe not found*'
            }
            finally { $env:OMHOME = $Saved }
        }

        It 'throws on a transform server and names the primary MPS' {
            Mock Get-OMServerRole { 'TRN' }
            Set-Content -LiteralPath ([System.IO.Path]::Combine($env:OMHOME, 'system', 'receiveHosts')) -Value 'mps1.domain.local'
            { Remove-OMPrinter -Printer 'PRN-3' } | Should -Throw '*transform server*mps1.domain.local*'
        }

        It 'throws on the secondary MPS and names the primary MPS' {
            Mock Get-OMServerRole { 'BKP' }
            Set-Content -LiteralPath ([System.IO.Path]::Combine($env:OMHOME, 'system', 'pingMaster')) -Value 'mps1.domain.local'
            { Remove-OMPrinter -Printer 'PRN-3' } | Should -Throw '*secondary MPS*mps1.domain.local*'
        }

        It 'throws when not on an OMPlus server' {
            Mock Get-OMServerRole { 'NOT' }
            { Remove-OMPrinter -Printer 'PRN-3' } | Should -Throw '*Not on an OMPlus server*'
        }
    }
}
