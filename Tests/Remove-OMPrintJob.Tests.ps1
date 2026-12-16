BeforeAll {
    . (Join-Path $PSScriptRoot 'TestHelpers.ps1')
    . (Get-OMSource 'Remove-OMPrintJob')
    $script:SavedOMHOME = $env:OMHOME
    $env:OMHOME = New-OMTestHome -Root $TestDrive -Role MPS
    $script:Bin = [System.IO.Path]::Combine($env:OMHOME, 'bin')
    $script:DccCancel = [System.IO.Path]::Combine($script:Bin, 'dcccancel.exe')
    $script:DccGrp = [System.IO.Path]::Combine($script:Bin, 'dccgrp.exe')
    $script:DccReset = [System.IO.Path]::Combine($script:Bin, 'dccreset.exe')
}

AfterAll {
    $env:OMHOME = $script:SavedOMHOME
}

Describe 'Remove-OMPrintJob' {
    BeforeEach {
        Mock Get-OMServerRole { 'MPS' }
        Mock Start-Process { New-OMTestProcess -ExitCode 0 }
    }

    Context 'by job number (dcccancel)' {
        It 'cancels job <Given> as <Expected>' -TestCases @(
            @{ Given = '81000'; Expected = 'RI081000' }
            @{ Given = '1'; Expected = 'RI000001' }
            @{ Given = '999999'; Expected = 'RI999999' }
            @{ Given = '081000'; Expected = 'RI081000' }
            @{ Given = 'RI081000'; Expected = 'RI081000' }
            @{ Given = 'ri081000'; Expected = 'RI081000' }
            @{ Given = ' Ri081000 '; Expected = 'RI081000' }
        ) {
            $Result = Remove-OMPrintJob -RIDNumber $Given
            Should -Invoke Start-Process -Times 1 -Exactly -ParameterFilter {
                $FilePath -eq $script:DccCancel -and "$ArgumentList" -ceq ('-i {0}' -f $Expected) -and $Wait -and $PassThru -and $NoNewWindow
            }
            $Result.Target | Should -BeExactly $Expected
            $Result.Command | Should -Be ('dcccancel.exe -i {0}' -f $Expected)
            $Result.Success | Should -BeTrue
        }

        It 'skips <Given>, which is not up to 6 digits or RI + 6 digits, with a warning' -TestCases @(
            @{ Given = '1234567' }
            @{ Given = 'RID81000' }
            @{ Given = 'RI81000' }
            @{ Given = 'RI0810000' }
            @{ Given = 'job1' }
        ) {
            $Result = Remove-OMPrintJob -RIDNumber $Given -WarningVariable Warn -WarningAction SilentlyContinue
            $Result | Should -BeNullOrEmpty
            "$Warn" | Should -Match 'does not match the correct format'
            Should -Invoke Start-Process -Times 0 -Exactly
        }

        It 'adds -k with -ImmediatePurge' {
            $null = Remove-OMPrintJob -RIDNumber 81000 -ImmediatePurge
            Should -Invoke Start-Process -Times 1 -Exactly -ParameterFilter { "$ArgumentList" -eq '-i RI081000 -k' }
        }

        It 'cancels each job given and skips only the bad ones' {
            $Result = @(Remove-OMPrintJob -RIDNumber 1, 'bad', 'RI000003' -WarningAction SilentlyContinue)
            $Result.Target | Should -Be @('RI000001', 'RI000003')
        }

        It 'does not check the server role' {
            $null = Remove-OMPrintJob -RIDNumber 1
            Should -Invoke Get-OMServerRole -Times 0 -Exactly
        }
    }

    Context 'by age (dccgrp)' {
        It 'runs dccgrp cancel time=<n>m' {
            $Result = Remove-OMPrintJob -JobAgeInMinutes 90
            Should -Invoke Start-Process -Times 1 -Exactly -ParameterFilter { $FilePath -eq $script:DccGrp -and "$ArgumentList" -eq 'cancel time=90m' }
            $Result.Target | Should -Be 'older than 90 minutes'
        }

        It 'rejects an age under 1 minute' {
            { Remove-OMPrintJob -JobAgeInMinutes 0 } | Should -Throw
        }
    }

    Context 'by status (dccgrp)' {
        It 'runs dccgrp cancel status=<Status>' -TestCases @(
            @{ Status = 'can' }, @{ Status = 'intrd' }, @{ Status = 'activ' }, @{ Status = 'ready' }
        ) {
            $null = Remove-OMPrintJob -Status $Status
            Should -Invoke Start-Process -Times 1 -Exactly -ParameterFilter { $FilePath -eq $script:DccGrp -and "$ArgumentList" -eq ('cancel status={0}' -f $Status) }
        }

        It 'rejects a status that is not in the list' {
            { Remove-OMPrintJob -Status 'prntd' } | Should -Throw
        }
    }

    Context 'by printer (dccreset)' {
        It 'runs dccreset -d <name> in upper case, with no flags' {
            $null = Remove-OMPrintJob -Printer ' lab-9-240 ' -WarningAction SilentlyContinue
            Should -Invoke Start-Process -Times 1 -Exactly -ParameterFilter { $FilePath -eq $script:DccReset -and "$ArgumentList" -ceq '-d LAB-9-240' }
        }

        It 'combines the reset switches into one flag: <Expected>' -TestCases @(
            @{ Switches = @{ ResetSNMP = $true }; Expected = '-d LAB-9-240 -s' }
            @{ Switches = @{ ResetLock = $true }; Expected = '-d LAB-9-240 -l' }
            @{ Switches = @{ ResetToInactive = $true }; Expected = '-d LAB-9-240 -a' }
            @{ Switches = @{ ResetActive = $true }; Expected = '-d LAB-9-240 -r' }
            @{ Switches = @{ ResetSNMP = $true; ResetToInactive = $true }; Expected = '-d LAB-9-240 -sa' }
            @{ Switches = @{ ResetSNMP = $true; ResetLock = $true; ResetToInactive = $true; ResetActive = $true }; Expected = '-d LAB-9-240 -slar' }
        ) {
            $null = Remove-OMPrintJob -Printer 'LAB-9-240' @Switches -WarningAction SilentlyContinue
            Should -Invoke Start-Process -Times 1 -Exactly -ParameterFilter { "$ArgumentList" -ceq $Expected }
        }

        It 'reminds you to re-enable the printer after a reset' {
            $null = Remove-OMPrintJob -Printer 'LAB-9-240' -WarningVariable Warn -WarningAction SilentlyContinue
            "$Warn" | Should -Match 're-enable this printer: LAB-9-240'
        }

        It 'does not remind you when the reset failed' {
            Mock Start-Process { New-OMTestProcess -ExitCode 1 }
            $null = Remove-OMPrintJob -Printer 'LAB-9-240' -WarningVariable Warn -WarningAction SilentlyContinue 2>$null
            $Warn | Should -BeNullOrEmpty
        }

        It 'resets each printer given' {
            $null = Remove-OMPrintJob -Printer 'A-1', 'B-2' -WarningAction SilentlyContinue
            Should -Invoke Start-Process -Times 2 -Exactly
        }

        It 'throws when not on the primary MPS' {
            Mock Get-OMServerRole { 'TRN' }
            { Remove-OMPrintJob -Printer 'LAB-9-240' } | Should -Throw '*only usable on the primary MPS*'
            Should -Invoke Start-Process -Times 0 -Exactly
        }
    }

    Context 'results and checks' {
        It 'writes an error for a non-zero exit code and returns Success false' {
            Mock Start-Process { New-OMTestProcess -ExitCode 4 }
            $Output = @(Remove-OMPrintJob -RIDNumber 1 2>&1)
            "$($Output | Where-Object { $_ -is [System.Management.Automation.ErrorRecord] })" | Should -Match 'dcccancel.exe failed for RI000001 \(exit 4\)'
            ($Output | Where-Object { $_ -isnot [System.Management.Automation.ErrorRecord] }).Success | Should -BeFalse
        }

        It 'runs nothing with -WhatIf (<Name>)' -TestCases @(
            @{ Name = 'job'; Splat = @{ RIDNumber = '1' } }
            @{ Name = 'age'; Splat = @{ JobAgeInMinutes = 5 } }
            @{ Name = 'status'; Splat = @{ Status = 'can' } }
            @{ Name = 'printer'; Splat = @{ PrinterName = 'LAB-9-240' } }
        ) {
            $null = Remove-OMPrintJob @Splat -WhatIf
            Should -Invoke Start-Process -Times 0 -Exactly
        }

        It 'throws when not elevated' {
            Mock Get-OMTestPrincipal { New-OMTestPrincipal -IsAdmin $false }
            { Remove-OMPrintJob -RIDNumber 1 } | Should -Throw '*elevated*'
            Should -Invoke Start-Process -Times 0 -Exactly
        }

        It 'throws when the tool is not in the bin folder' {
            $Saved = $env:OMHOME
            try {
                $env:OMHOME = New-OMTestHome -Root $TestDrive -ToolFolders 'system'
                { Remove-OMPrintJob -RIDNumber 1 } | Should -Throw '*dcccancel.exe not found*'
            }
            finally { $env:OMHOME = $Saved }
        }
    }
}
