BeforeAll {
    . (Join-Path $PSScriptRoot 'TestHelpers.ps1')
    . (Get-OMSource 'Remove-OMDuplicateEPR')
    $script:SavedOMHOME = $env:OMHOME
    $script:Header = '#Server|PrinterPath|Queue|CType|Tray|Duplex|Size|RX|Media'
    $script:A = 'srv1.domain.local|ZZ-108-37|ZZ-108-37|LexUPDv2|!1||!1|n|'
    $script:B = 'srv1.domain.local|ZZ-108-37-RX$|ZZ-108-37|LexUPDv2|!257||!1|n|'
    $script:C = 'srv1.domain.local|LAB-9-240|LAB-9-240|LexUPDv2|!1||!1|n|'
    $script:C2 = 'srv1.domain.local|LAB-9-240|LAB-9-240|LexUPDv2|!2||!1|n|'

    function New-TestFile {
        param([string[]]$Lines, [string]$NewLine = "`r`n", [switch]$NoTrailingNewLine, [switch]$WithBOM)
        $Path = [System.IO.Path]::Combine($TestDrive, ('eps_map_{0}' -f [guid]::NewGuid().ToString('N')))
        $Text = $Lines -join $NewLine
        if (-not $NoTrailingNewLine) { $Text += $NewLine }
        [System.IO.File]::WriteAllText($Path, $Text, [System.Text.UTF8Encoding]::new([bool]$WithBOM))
        $Path
    }
}

AfterAll {
    $env:OMHOME = $script:SavedOMHOME
}

Describe 'Remove-OMDuplicateEPR' {
    BeforeEach {
        Mock New-OMEPSMapBackup { $true }
        Mock Update-OMTransformServer { }
        Mock Get-OMServerRole { 'MPS' }
    }

    Context 'with -FilePath' {
        It 'removes exact duplicate lines and keeps the first, in order' {
            $Path = New-TestFile -Lines $script:Header, $script:A, $script:B, $script:A, $script:C, $script:B
            $Result = Remove-OMDuplicateEPR -FilePath $Path
            @(Get-Content -LiteralPath $Path) | Should -Be @($script:Header, $script:A, $script:B, $script:C)
            $Result.BeginningRecords | Should -Be 5
            $Result.EndRecords | Should -Be 3
            $Result.RemovedRecords | Should -Be 2
            $Result.Replaced | Should -BeTrue
        }

        It 'treats a line with trailing spaces as a duplicate' {
            $Path = New-TestFile -Lines $script:A, ($script:A + '  ')
            $null = Remove-OMDuplicateEPR -FilePath $Path
            @(Get-Content -LiteralPath $Path) | Should -Be @($script:A)
        }

        It 'leaves comments and blank lines alone, even repeated ones' {
            $Path = New-TestFile -Lines '# one', $script:Header, '', $script:A, '', '# one', $script:A
            $null = Remove-OMDuplicateEPR -FilePath $Path
            @(Get-Content -LiteralPath $Path) | Should -Be @('# one', $script:Header, '', $script:A, '', '# one')
        }

        It 'only warns about an EPR that appears on two different lines' {
            $Path = New-TestFile -Lines $script:C, $script:C2, $script:A, $script:A
            $Result = Remove-OMDuplicateEPR -FilePath $Path -WarningVariable Warn -WarningAction SilentlyContinue
            "$Warn" | Should -Match 'LAB-9-240 appears on 2 different lines'
            @($Result.ConflictingEPRs) | Should -Be @('LAB-9-240')
            @(Get-Content -LiteralPath $Path) | Should -Be @($script:C, $script:C2, $script:A)
        }

        It 'does not change the file, or back it up, when there are no duplicates' {
            $Path = New-TestFile -Lines $script:Header, $script:A, $script:B
            $Before = [System.IO.File]::ReadAllBytes($Path)
            $Result = Remove-OMDuplicateEPR -FilePath $Path
            $Result.RemovedRecords | Should -Be 0
            $Result.Replaced | Should -BeFalse
            [System.IO.File]::ReadAllBytes($Path) | Should -Be $Before
            $Name = [System.IO.Path]::GetFileName($Path)
            @(Get-ChildItem -LiteralPath $TestDrive | Where-Object { $_.Name.StartsWith($Name + '.') }) | Should -HaveCount 0
        }

        It 'backs the file up to <path>.yyyyMMdd_HHmm, not with New-OMEPSMapBackup' {
            Mock Get-Date { '20261211_0930' } -ParameterFilter { $Format -eq 'yyyyMMdd_HHmm' }
            $Path = New-TestFile -Lines $script:A, $script:A
            $null = Remove-OMDuplicateEPR -FilePath $Path
            $Backup = '{0}.20261211_0930' -f $Path
            Test-Path -LiteralPath $Backup | Should -BeTrue
            @(Get-Content -LiteralPath $Backup) | Should -Be @($script:A, $script:A)
            Should -Invoke New-OMEPSMapBackup -Times 0 -Exactly
            Should -Invoke Update-OMTransformServer -Times 0 -Exactly
        }

        It 'keeps LF line endings in a file that uses them' {
            $Path = New-TestFile -Lines $script:A, $script:A, $script:B -NewLine "`n"
            $null = Remove-OMDuplicateEPR -FilePath $Path
            [System.IO.File]::ReadAllText($Path) | Should -BeExactly ($script:A + "`n" + $script:B + "`n")
        }

        It 'keeps CRLF line endings and a missing final line break' {
            $Path = New-TestFile -Lines $script:A, $script:A, $script:B -NoTrailingNewLine
            $null = Remove-OMDuplicateEPR -FilePath $Path
            [System.IO.File]::ReadAllText($Path) | Should -BeExactly ($script:A + "`r`n" + $script:B)
        }

        It 'keeps a byte order mark if the file had one' {
            $Path = New-TestFile -Lines $script:A, $script:A -WithBOM
            $null = Remove-OMDuplicateEPR -FilePath $Path
            [System.IO.File]::ReadAllBytes($Path)[0..2] | Should -Be @(0xEF, 0xBB, 0xBF)
        }

        It 'changes nothing with -WhatIf' {
            $Path = New-TestFile -Lines $script:A, $script:A
            $Result = Remove-OMDuplicateEPR -FilePath $Path -WhatIf
            @(Get-Content -LiteralPath $Path) | Should -Be @($script:A, $script:A)
            $Result.Replaced | Should -BeFalse
            $Result.RemovedRecords | Should -Be 1
        }

        It 'rejects a file that does not exist' {
            { Remove-OMDuplicateEPR -FilePath ([System.IO.Path]::Combine($TestDrive, 'missing')) } | Should -Throw '*does not exist*'
        }

        It 'does not check the server role' {
            $Path = New-TestFile -Lines $script:A
            $null = Remove-OMDuplicateEPR -FilePath $Path
            Should -Invoke Get-OMServerRole -Times 0 -Exactly
        }
    }

    Context 'on the live eps_map' {
        BeforeEach {
            $env:OMHOME = New-OMTestHome -Root $TestDrive -Role MPS
            $script:MapPath = [System.IO.Path]::Combine($env:OMHOME, 'system', 'eps_map')
            Set-Content -LiteralPath $script:MapPath -Value $script:Header, $script:A, $script:A
        }

        It 'uses system\eps_map, backs up with New-OMEPSMapBackup and runs Update-OMTransformServer' {
            $Result = Remove-OMDuplicateEPR
            $Result.FilePath | Should -Be $script:MapPath
            Should -Invoke New-OMEPSMapBackup -Times 1 -Exactly
            @(Get-Content -LiteralPath $script:MapPath) | Should -Be @($script:Header, $script:A)
            Should -Invoke Update-OMTransformServer -Times 1 -Exactly
        }

        It 'throws and changes nothing when the backup fails' {
            Mock New-OMEPSMapBackup { $false }
            { Remove-OMDuplicateEPR } | Should -Throw '*could not be backed up*'
            @(Get-Content -LiteralPath $script:MapPath) | Should -Be @($script:Header, $script:A, $script:A)
        }

        It 'throws on a transform server and names the primary MPS' {
            Mock Get-OMServerRole { 'TRN' }
            Set-Content -LiteralPath ([System.IO.Path]::Combine($env:OMHOME, 'system', 'receiveHosts')) -Value 'mps1.domain.local'
            { Remove-OMDuplicateEPR } | Should -Throw '*transform server*mps1.domain.local*'
        }

        It 'throws on the secondary MPS and names the primary MPS' {
            Mock Get-OMServerRole { 'BKP' }
            Set-Content -LiteralPath ([System.IO.Path]::Combine($env:OMHOME, 'system', 'pingMaster')) -Value 'mps1.domain.local'
            { Remove-OMDuplicateEPR } | Should -Throw '*secondary MPS*mps1.domain.local*'
        }

        It 'throws when not on an OMPlus server' {
            Mock Get-OMServerRole { 'NOT' }
            { Remove-OMDuplicateEPR } | Should -Throw '*Not on an OMPlus server*'
        }
    }
}
