BeforeAll {
    . (Join-Path $PSScriptRoot 'TestHelpers.ps1')
    . (Get-OMSource 'ConvertTo-OMBoolean')
}

Describe 'ConvertTo-OMBoolean' {
    It 'turns "<Value>" into $true' -TestCases @(
        @{ Value = 'true' }, @{ Value = 'TRUE' }, @{ Value = 'Yes' }, @{ Value = 'y' }, @{ Value = 'Y' }, @{ Value = '1' }, @{ Value = ' yes ' }
    ) {
        ConvertTo-OMBoolean -Value $Value | Should -BeTrue
        ConvertTo-OMBoolean -Value $Value | Should -BeOfType ([bool])
    }

    It 'turns "<Value>" into $false' -TestCases @(
        @{ Value = 'false' }, @{ Value = 'False' }, @{ Value = 'NO' }, @{ Value = 'n' }, @{ Value = '0' }, @{ Value = ' n ' }
    ) {
        $Result = ConvertTo-OMBoolean -Value $Value
        $Result | Should -BeOfType ([bool])
        $Result | Should -BeFalse
    }

    It 'returns $null for "<Value>"' -TestCases @(
        @{ Value = '' }, @{ Value = '   ' }, @{ Value = 'maybe' }, @{ Value = '2' }, @{ Value = 'yess' }, @{ Value = 'on' }
    ) {
        ConvertTo-OMBoolean -Value $Value | Should -BeNullOrEmpty
    }

    It 'accepts $null' {
        ConvertTo-OMBoolean -Value $null | Should -BeNullOrEmpty
    }

    It 'takes the value by position' {
        ConvertTo-OMBoolean 'yes' | Should -BeTrue
    }
}
