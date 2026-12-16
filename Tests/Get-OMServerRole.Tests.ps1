BeforeAll {
    . (Join-Path $PSScriptRoot 'TestHelpers.ps1')
    . (Get-OMSource 'Get-OMServerRole')
    $script:SavedOMHOME = $env:OMHOME
}

AfterAll {
    $env:OMHOME = $script:SavedOMHOME
}

Describe 'Get-OMServerRole' {
    It 'returns NOT when OMHOME is not set' {
        $env:OMHOME = ''
        $Result = Get-OMServerRole
        $Result | Should -Be 'NOT'
    }

    It 'returns MPS when system\eps_map exists' {
        $env:OMHOME = New-OMTestHome -Root $TestDrive -Role MPS
        Get-OMServerRole | Should -Be 'MPS'
    }

    It 'returns TRN when constants\eps_map exists' {
        $env:OMHOME = New-OMTestHome -Root $TestDrive -Role TRN
        Get-OMServerRole | Should -Be 'TRN'
    }

    It 'returns TRN when both eps_map files exist (constants is checked first)' {
        $env:OMHOME = New-OMTestHome -Root $TestDrive -Role TRN
        Set-Content -LiteralPath ([System.IO.Path]::Combine($env:OMHOME, 'system', 'eps_map')) -Value '#header'
        Get-OMServerRole | Should -Be 'TRN'
    }

    It 'returns BKP when OMHOME is set but neither eps_map exists' {
        $env:OMHOME = New-OMTestHome -Root $TestDrive -Role BKP
        Get-OMServerRole | Should -Be 'BKP'
    }

    It 'does not count a folder named eps_map as the file' {
        $env:OMHOME = New-OMTestHome -Root $TestDrive -Role BKP
        $null = New-Item -ItemType Directory -Path ([System.IO.Path]::Combine($env:OMHOME, 'system', 'eps_map'))
        Get-OMServerRole | Should -Be 'BKP'
    }
}
