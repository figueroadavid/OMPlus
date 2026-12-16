BeforeAll {
    . (Join-Path $PSScriptRoot 'TestHelpers.ps1')
    . (Get-OMSource 'Resolve-OMNumber')
    $script:Defaults = @{ OpenTime = 5; PurgeTime = 100 }
}

Describe 'Resolve-OMNumber' {
    It 'returns $null when the parameter was not supplied' {
        Resolve-OMNumber -ParamName 'OpenTime' -Bound @{ IPAddress = '10.0.0.1' } -Defaults $script:Defaults | Should -BeNullOrEmpty
    }

    It 'returns the default when the cell is blank' {
        Resolve-OMNumber -ParamName 'OpenTime' -Bound @{ OpenTime = '' } -Defaults $script:Defaults | Should -Be 5
        Resolve-OMNumber -ParamName 'OpenTime' -Bound @{ OpenTime = '   ' } -Defaults $script:Defaults | Should -Be 5
    }

    It 'returns $null when the cell is blank and there is no default' {
        Resolve-OMNumber -ParamName 'PageLimit' -Bound @{ PageLimit = '' } -Defaults $script:Defaults | Should -BeNullOrEmpty
    }

    It 'returns the number as an [int], trimmed' {
        $Result = Resolve-OMNumber -ParamName 'PurgeTime' -Bound @{ PurgeTime = ' 300 ' } -Defaults $script:Defaults
        $Result | Should -Be 300
        $Result | Should -BeOfType ([int])
    }

    It 'returns 0 for "0" (0 is a real value, not blank)' {
        Resolve-OMNumber -ParamName 'PurgeTime' -Bound @{ PurgeTime = '0' } -Defaults $script:Defaults | Should -Be 0
    }

    It 'throws for "<Raw>"' -TestCases @(@{ Raw = 'abc' }, @{ Raw = '1.5' }, @{ Raw = '99999999999' }) {
        { Resolve-OMNumber -ParamName 'PurgeTime' -Bound @{ PurgeTime = $Raw } -Defaults $script:Defaults } |
            Should -Throw -ExpectedMessage ('PurgeTime value "{0}" is not a whole number*' -f $Raw)
    }

    It 'works with a real $PSBoundParameters dictionary' {
        function Test-Caller { param([string]$OpenTime) Resolve-OMNumber -ParamName 'OpenTime' -Bound $PSBoundParameters -Defaults $script:Defaults }
        Test-Caller -OpenTime '12' | Should -Be 12
        Test-Caller | Should -BeNullOrEmpty
    }
}
