BeforeAll {
    . (Join-Path $PSScriptRoot 'TestHelpers.ps1')
    . (Get-OMSource 'Remove-OMEPR', 'ConvertTo-OMEPSLine')
    $script:SavedOMHOME = $env:OMHOME
    $script:Header = '#Server|PrinterPath|Queue|CType|Tray|Duplex|Size|RX|Media'

    # 100 printers with one EPR each, plus a printer with three trays: 103 records, so 1 record is under 1%
    function New-TestEPSMap {
        $env:OMHOME = New-OMTestHome -Root $TestDrive -Role MPS
        $script:EPSMapPath = [System.IO.Path]::Combine($env:OMHOME, 'system', 'eps_map')
        $script:SystemDir = [System.IO.Path]::GetDirectoryName($script:EPSMapPath)
        $Lines = [System.Collections.Generic.List[string]]::new()
        $Lines.Add('# eps_map preamble')
        $Lines.Add($script:Header)
        foreach ($N in 1..100) { $Lines.Add(('srv1.domain.local|P-{0:000}|P-{0:000}|LexUPDv2|!1||!1|n||' -f $N)) }
        foreach ($EPR in 'ZZ-108-37', 'ZZ-108-37-RX$', 'ZZ-108-37-T2$') { $Lines.Add(('srv1.domain.local|{0}|ZZ-108-37|LexUPDv2|!1||!1|n||' -f $EPR)) }
        Set-Content -LiteralPath $script:EPSMapPath -Value $Lines
    }
    function Get-TestRecordLines { @(Get-Content -LiteralPath $script:EPSMapPath | Where-Object { $_ -and $_ -notmatch '^\s*#' }) }
}

AfterAll {
    $env:OMHOME = $script:SavedOMHOME
}

Describe 'Remove-OMEPR' {
    BeforeEach {
        New-TestEPSMap
        Mock Get-OMServerRole { 'MPS' }
        Mock Get-OMEPSMap { Read-OMTestEPSMap -Path $script:EPSMapPath }
        Mock New-OMEPSMapBackup { $true }
        Mock Update-OMTransformServer { }
    }

    Context 'removing records' {
        It 'removes one EPR by name, matched exactly, and keeps the rest in order' {
            $Result = Remove-OMEPR -LocateBy EPR -SearchTerm 'ZZ-108-37-RX$' -Verbose:$false 4>$null
            $Lines = Get-TestRecordLines
            $Lines | Should -HaveCount 102
            $Lines | Should -Not -Contain 'srv1.domain.local|ZZ-108-37-RX$|ZZ-108-37|LexUPDv2|!1||!1|n||'
            $Lines[0] | Should -Be 'srv1.domain.local|P-001|P-001|LexUPDv2|!1||!1|n||'
            $Lines[-1] | Should -Be 'srv1.domain.local|ZZ-108-37-T2$|ZZ-108-37|LexUPDv2|!1||!1|n||'
            $Result.BeginningRecords | Should -Be 103
            $Result.EndRecords | Should -Be 102
            $Result.RemovedRecords | Should -Be 1
            $Result.Replaced | Should -BeTrue
        }

        It 'keeps the preamble and the header' {
            $null = Remove-OMEPR -LocateBy EPR -SearchTerm 'P-050' 4>$null
            $Comments = @(Get-Content -LiteralPath $script:EPSMapPath | Where-Object { $_ -match '^\s*#' })
            $Comments | Should -Be @('# eps_map preamble', $script:Header)
        }

        It 'backs up first and runs Update-OMTransformServer after' {
            $null = Remove-OMEPR -LocateBy EPR -SearchTerm 'P-050' 4>$null
            Should -Invoke New-OMEPSMapBackup -Times 1 -Exactly
            Should -Invoke Update-OMTransformServer -Times 1 -Exactly
        }

        It 'removes every record of a printer with -LocateBy Destination (with -OverrideWarning over 1%)' {
            $Result = Remove-OMEPR -LocateBy Destination -SearchTerm 'ZZ-108-37' -OverrideWarning -WarningAction SilentlyContinue 4>$null
            $Result.RemovedRecords | Should -Be 3
            Get-TestRecordLines | Should -HaveCount 100
        }

        It 'does not remove a printer whose name only starts the same' {
            $null = Remove-OMEPR -LocateBy EPR -SearchTerm 'P-05' -WarningAction SilentlyContinue 4>$null
            Get-TestRecordLines | Should -HaveCount 103
        }

        It 'takes several search terms and piped objects' {
            $Result = [pscustomobject]@{ LocateBy = 'EPR'; SearchTerm = 'P-001' }, [pscustomobject]@{ LocateBy = 'EPR'; SearchTerm = ' P-002 ' } |
                Remove-OMEPR -OverrideWarning -WarningAction SilentlyContinue 4>$null
            $Result.RemovedRecords | Should -Be 2
        }
    }

    Context 'the 1% limit' {
        It 'throws and changes nothing when more than 1% of the records would go' {
            $Before = Get-Content -LiteralPath $script:EPSMapPath -Raw
            { Remove-OMEPR -LocateBy EPR -SearchTerm 'P-001', 'P-002' 4>$null } | Should -Throw '*Too many records*'
            Get-Content -LiteralPath $script:EPSMapPath -Raw | Should -Be $Before
        }

        It 'removes them with -OverrideWarning, with a warning' {
            $null = Remove-OMEPR -LocateBy EPR -SearchTerm 'P-001', 'P-002' -OverrideWarning -WarningVariable Warn -WarningAction SilentlyContinue 4>$null
            "$Warn" | Should -Match 'OverrideWarning'
            Get-TestRecordLines | Should -HaveCount 101
        }

        It 'still backs up with -OverrideWarning' {
            $null = Remove-OMEPR -LocateBy EPR -SearchTerm 'P-001', 'P-002' -OverrideWarning -WarningAction SilentlyContinue 4>$null
            Should -Invoke New-OMEPSMapBackup -Times 1 -Exactly
        }
    }

    Context 'nothing to do' {
        It 'skips a wildcard search term with a warning' {
            $null = Remove-OMEPR -LocateBy EPR -SearchTerm 'P-*' -WarningVariable Warn -WarningAction SilentlyContinue 4>$null
            "$Warn" | Should -Match 'Wildcards are not supported'
            Get-TestRecordLines | Should -HaveCount 103
            Should -Invoke New-OMEPSMapBackup -Times 0 -Exactly
        }

        It 'warns and leaves the file alone when nothing matches' {
            $Before = Get-Content -LiteralPath $script:EPSMapPath -Raw
            $null = Remove-OMEPR -LocateBy EPR -SearchTerm 'NOPE-1' -WarningVariable Warn -WarningAction SilentlyContinue 4>$null
            "$Warn" | Should -Match 'No record found with EPR "NOPE-1"'
            Get-Content -LiteralPath $script:EPSMapPath -Raw | Should -Be $Before
            Should -Invoke Update-OMTransformServer -Times 0 -Exactly
        }

        It 'warns about a term that matched nothing while removing the others' {
            $null = Remove-OMEPR -LocateBy EPR -SearchTerm 'P-001', 'NOPE-1' -WarningVariable Warn -WarningAction SilentlyContinue 4>$null
            "$Warn" | Should -Match 'NOPE-1'
            Get-TestRecordLines | Should -HaveCount 102
        }

        It 'throws when the backup fails, before reading the eps_map' {
            Mock New-OMEPSMapBackup { $false }
            { Remove-OMEPR -LocateBy EPR -SearchTerm 'P-001' } | Should -Throw '*could not be backed up*'
            Should -Invoke Get-OMEPSMap -Times 0 -Exactly
        }

        It 'throws when the eps_map has no records' {
            Set-Content -LiteralPath $script:EPSMapPath -Value $script:Header
            { Remove-OMEPR -LocateBy EPR -SearchTerm 'P-001' } | Should -Throw '*has no records*'
        }

        It 'changes nothing with -WhatIf' {
            $Before = Get-Content -LiteralPath $script:EPSMapPath -Raw
            $null = Remove-OMEPR -LocateBy EPR -SearchTerm 'P-001' -WhatIf 4>$null
            Get-Content -LiteralPath $script:EPSMapPath -Raw | Should -Be $Before
            @(Get-ChildItem -LiteralPath $script:SystemDir -Filter 'eps_map.new_*') | Should -HaveCount 0
        }

        It 'rejects a LocateBy that is not EPR or Destination' {
            { Remove-OMEPR -LocateBy Queue -SearchTerm 'P-001' } | Should -Throw
        }
    }

    Context '-DoNotAppend' {
        It 'writes the new file for review and leaves the live eps_map alone' {
            $Before = Get-Content -LiteralPath $script:EPSMapPath -Raw
            $Result = Remove-OMEPR -LocateBy EPR -SearchTerm 'P-001' -DoNotAppend -WarningAction SilentlyContinue 4>$null
            Get-Content -LiteralPath $script:EPSMapPath -Raw | Should -Be $Before
            $Result.Replaced | Should -BeFalse
            Test-Path -LiteralPath $Result.TempFile | Should -BeTrue
            @(Get-Content -LiteralPath $Result.TempFile | Where-Object { $_ -and $_ -notmatch '^#' }) | Should -HaveCount 102
            Should -Invoke Update-OMTransformServer -Times 0 -Exactly
        }
    }

    Context 'when the eps_map changes while the command runs' {
        It 'does not replace it, writes an error and keeps the new file' {
            # Get-Date names the new file, after the eps_map was read and before it is replaced
            Mock Get-Date { Add-Content -LiteralPath $script:EPSMapPath -Value 'srv1.domain.local|LATE-1|LATE-1|LexUPDv2|!1||!1|n||'; '20261211_093000' } -ParameterFilter { $Format -eq 'yyyyMMdd_HHmmss' }
            $Output = @(Remove-OMEPR -LocateBy EPR -SearchTerm 'P-001' 2>&1 4>$null)
            "$($Output | Where-Object { $_ -is [System.Management.Automation.ErrorRecord] })" | Should -Match 'changed while this command was running'
            Get-TestRecordLines | Should -Contain 'srv1.domain.local|P-001|P-001|LexUPDv2|!1||!1|n||'
            Get-TestRecordLines | Should -Contain 'srv1.domain.local|LATE-1|LATE-1|LexUPDv2|!1||!1|n||'
            $Result = $Output | Where-Object { $_ -isnot [System.Management.Automation.ErrorRecord] }
            $Result.Replaced | Should -BeFalse
            Test-Path -LiteralPath $Result.TempFile | Should -BeTrue
        }
    }

    Context '-SaveRemovedRecords' {
        BeforeEach {
            Mock Get-Date { '20261211_0930' } -ParameterFilter { $Format -eq 'yyyyMMdd_HHmm' }
            $script:RemovedFile = [System.IO.Path]::Combine($script:SystemDir, 'removed_epr.20261211_0930')
        }

        It 'writes the removed records to removed_epr.yyyyMMdd_HHmm, starting with the header' {
            $Result = Remove-OMEPR -LocateBy EPR -SearchTerm 'P-001' -SaveRemovedRecords 4>$null
            $Result.RemovedRecordsFile | Should -Be $script:RemovedFile
            @(Get-Content -LiteralPath $script:RemovedFile) | Should -Be @($script:Header, 'srv1.domain.local|P-001|P-001|LexUPDv2|!1||!1|n||')
        }

        It 'appends a second run in the same minute without a second header' {
            $null = Remove-OMEPR -LocateBy EPR -SearchTerm 'P-001' -SaveRemovedRecords 4>$null
            $null = Remove-OMEPR -LocateBy EPR -SearchTerm 'P-002' -SaveRemovedRecords 4>$null
            @(Get-Content -LiteralPath $script:RemovedFile) | Should -Be @($script:Header,
                'srv1.domain.local|P-001|P-001|LexUPDv2|!1||!1|n||', 'srv1.domain.local|P-002|P-002|LexUPDv2|!1||!1|n||')
        }

        It 'keeps only the 20 newest removed_epr files' {
            foreach ($N in 1..21) {
                Set-Content -LiteralPath ([System.IO.Path]::Combine($script:SystemDir, ('removed_epr.202001{0:00}_0000' -f $N))) -Value 'old'
            }
            Set-Content -LiteralPath ([System.IO.Path]::Combine($script:SystemDir, 'removed_epr.keep_me')) -Value 'other'
            $null = Remove-OMEPR -LocateBy EPR -SearchTerm 'P-001' -SaveRemovedRecords 4>$null
            $Names = @(Get-ChildItem -LiteralPath $script:SystemDir -Filter 'removed_epr.*' | Where-Object Name -match '^removed_epr\.\d{8}_\d{4}$' | ForEach-Object Name)
            $Names | Should -HaveCount 20
            $Names | Should -Contain 'removed_epr.20261211_0930'
            $Names | Should -Not -Contain 'removed_epr.20200101_0000'
            $Names | Should -Not -Contain 'removed_epr.20200102_0000'
            Test-Path -LiteralPath ([System.IO.Path]::Combine($script:SystemDir, 'removed_epr.keep_me')) | Should -BeTrue
        }

        It 'writes no removed_epr file without the switch' {
            $null = Remove-OMEPR -LocateBy EPR -SearchTerm 'P-001' 4>$null
            Test-Path -LiteralPath $script:RemovedFile | Should -BeFalse
        }
    }

    Context 'server role' {
        It 'throws on a transform server and names the primary MPS' {
            Mock Get-OMServerRole { 'TRN' }
            Set-Content -LiteralPath ([System.IO.Path]::Combine($env:OMHOME, 'system', 'receiveHosts')) -Value 'mps1.domain.local'
            { Remove-OMEPR -LocateBy EPR -SearchTerm 'P-001' } | Should -Throw '*transform server*mps1.domain.local*'
        }

        It 'throws on the secondary MPS and names the primary MPS' {
            Mock Get-OMServerRole { 'BKP' }
            Set-Content -LiteralPath ([System.IO.Path]::Combine($env:OMHOME, 'system', 'pingMaster')) -Value 'mps1.domain.local'
            { Remove-OMEPR -LocateBy EPR -SearchTerm 'P-001' } | Should -Throw '*secondary MPS*mps1.domain.local*'
        }

        It 'throws when not on an OMPlus server' {
            Mock Get-OMServerRole { 'NOT' }
            { Remove-OMEPR -LocateBy EPR -SearchTerm 'P-001' } | Should -Throw '*Not on an OMPlus server*'
        }
    }
}
