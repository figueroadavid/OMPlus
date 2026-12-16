BeforeAll {
    . (Join-Path $PSScriptRoot 'TestHelpers.ps1')
    . (Get-OMSource 'Get-OMDriverNames')
    $script:SavedOMHOME = $env:OMHOME

    function Set-TestDriverList {
        param([string]$Folder, [string[]]$Lines)
        Set-Content -LiteralPath ([System.IO.Path]::Combine($env:OMHOME, $Folder, 'OM_EPS_WIN_Queues.csv')) -Value $Lines
    }
    $script:Lines = @(
        '1711483834',
        'LexUPDv2,Lexmark Universal v2',
        'HPUPD6,HP Universal Printing PCL 6',
        '"DellOPDPCL5","Dell Open Print Driver (PCL 5)"',
        'Quoted,"Driver, with comma"',
        'HPUPD6,Second copy',
        ' ,blank name'
    )
}

AfterAll {
    $env:OMHOME = $script:SavedOMHOME
}

Describe 'Get-OMDriverNames' {
    BeforeEach {
        $env:OMHOME = New-OMTestHome -Root $TestDrive -Role MPS
        Mock Get-OMServerRole { 'MPS' }
    }

    It 'reads system\OM_EPS_WIN_Queues.csv on the primary MPS and returns one ordered hashtable' {
        Set-TestDriverList -Folder 'system' -Lines $script:Lines
        $Result = Get-OMDriverNames -WarningAction SilentlyContinue
        $Result | Should -BeOfType ([System.Collections.Specialized.OrderedDictionary])
        @($Result.Keys) | Should -Be @('LexUPDv2', 'HPUPD6', 'DellOPDPCL5', 'Quoted')
        $Result['LexUPDv2'] | Should -Be 'Lexmark Universal v2'
    }

    It 'reads constants\OM_EPS_WIN_Queues.csv on a transform server' {
        Mock Get-OMServerRole { 'TRN' }
        Set-TestDriverList -Folder 'constants' -Lines 'HPUPD6,HP Universal Printing PCL 6'
        @((Get-OMDriverNames).Keys) | Should -Be @('HPUPD6')
    }

    It 'handles quoted values and commas inside quotes' {
        Set-TestDriverList -Folder 'system' -Lines $script:Lines
        $Result = Get-OMDriverNames -WarningAction SilentlyContinue
        $Result['DellOPDPCL5'] | Should -Be 'Dell Open Print Driver (PCL 5)'
        $Result['Quoted'] | Should -Be 'Driver, with comma'
    }

    It 'keeps the first entry for a driver listed twice, with a warning' {
        Set-TestDriverList -Folder 'system' -Lines $script:Lines
        $Result = Get-OMDriverNames -WarningVariable Warn -WarningAction SilentlyContinue
        $Result['HPUPD6'] | Should -Be 'HP Universal Printing PCL 6'
        "$Warn" | Should -Match 'HPUPD6'
    }

    It 'does not include the timestamp line as a driver' {
        Set-TestDriverList -Folder 'system' -Lines $script:Lines
        (Get-OMDriverNames -WarningAction SilentlyContinue).Contains('1711483834') | Should -BeFalse
    }

    It 'sorts by name with -Sorted' {
        Set-TestDriverList -Folder 'system' -Lines $script:Lines
        @((Get-OMDriverNames -Sorted -WarningAction SilentlyContinue).Keys) | Should -Be @('DellOPDPCL5', 'HPUPD6', 'LexUPDv2', 'Quoted')
    }

    It 'shows the timestamp in the information stream, not in the output' {
        Set-TestDriverList -Folder 'system' -Lines $script:Lines
        $Result = Get-OMDriverNames -GetTimeStamp -WarningAction SilentlyContinue -InformationVariable Info 6>$null
        $Result | Should -BeOfType ([System.Collections.Specialized.OrderedDictionary])
        "$Info" | Should -Match 'The timestamp on the list is'
        "$Info" | Should -Match '2024'
    }

    It 'warns when -GetTimeStamp finds no timestamp line' {
        Set-TestDriverList -Folder 'system' -Lines 'HPUPD6,HP Universal Printing PCL 6'
        $null = Get-OMDriverNames -GetTimeStamp -WarningVariable Warn -WarningAction SilentlyContinue
        "$Warn" | Should -Match 'No timestamp line'
    }

    It 'throws on the secondary MPS' {
        Mock Get-OMServerRole { 'BKP' }
        { Get-OMDriverNames } | Should -Throw '*secondary MPS*'
    }

    It 'throws when not on an OMPlus server' {
        Mock Get-OMServerRole { 'NOT' }
        { Get-OMDriverNames } | Should -Throw '*Not on an OMPlus server*'
    }

    It 'throws when the file is missing' {
        { Get-OMDriverNames } | Should -Throw '*driver list was not found*'
    }
}
