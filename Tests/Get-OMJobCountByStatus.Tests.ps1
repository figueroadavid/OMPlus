# dccgrp.exe is run by its full path (& $DCCGrpPath ...), which Pester's Mock cannot replace.
# Instead, an alias with the full path as its name points at a fake function. Aliases are looked up
# before files, so the real dccgrp.exe is never run. The fake records its arguments and sets
# $LASTEXITCODE the way a real program would.
BeforeAll {
    . (Join-Path $PSScriptRoot 'TestHelpers.ps1')
    . (Get-OMSource 'Get-OMJobCountByStatus')
    $script:SavedOMHOME = $env:OMHOME
    $env:OMHOME = New-OMTestHome -Root $TestDrive -Role MPS
    $script:DccGrpPath = [System.IO.Path]::Combine($env:OMHOME, 'bin', 'dccgrp.exe')

    $global:OMTestDccGrpCalls = [System.Collections.Generic.List[string]]::new()
    $global:OMTestDccGrpOutput = @{}
    $global:OMTestDccGrpExitCode = @{}
    function global:Invoke-OMTestDccGrp {
        $Line = $args -join ' '
        $global:OMTestDccGrpCalls.Add($Line)
        $State = ($args | Where-Object { $_ -like 'status=*' }) -replace '^status=', ''
        $global:LASTEXITCODE = if ($global:OMTestDccGrpExitCode.ContainsKey($State)) { $global:OMTestDccGrpExitCode[$State] } else { 0 }
        if ($global:OMTestDccGrpOutput.ContainsKey($State)) { $global:OMTestDccGrpOutput[$State] } else { 'No requests' }
    }
    Set-Alias -Name $script:DccGrpPath -Value Invoke-OMTestDccGrp -Scope Global
}

AfterAll {
    Remove-Item -LiteralPath ('Alias:{0}' -f $script:DccGrpPath) -Force -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath 'Function:Invoke-OMTestDccGrp' -Force -ErrorAction SilentlyContinue
    Remove-Variable -Name OMTestDccGrpCalls, OMTestDccGrpOutput, OMTestDccGrpExitCode -Scope Global -ErrorAction SilentlyContinue
    $env:OMHOME = $script:SavedOMHOME
}

Describe 'Get-OMJobCountByStatus' {
    BeforeEach {
        $global:OMTestDccGrpCalls.Clear()
        $global:OMTestDccGrpOutput.Clear()
        $global:OMTestDccGrpExitCode.Clear()
    }

    It 'runs dccgrp list once per default status: ready, can, intrd, prntd' {
        $null = Get-OMJobCountByStatus
        @($global:OMTestDccGrpCalls) | Should -Be @('list status=ready', 'list status=can', 'list status=intrd', 'list status=prntd')
    }

    It 'returns an ordered hashtable in the order asked for' {
        $Result = Get-OMJobCountByStatus -Status 'prntd', 'held'
        $Result | Should -BeOfType ([System.Collections.Specialized.OrderedDictionary])
        @($Result.Keys) | Should -Be @('prntd', 'held')
    }

    It 'counts distinct RI + 6 digit job numbers, not lines' {
        $global:OMTestDccGrpOutput['ready'] = @(
            'RID      Owner   Dest',
            'RI081000 epic    LAB-9-240',
            'RI081001 epic    LAB-9-240 (copy of RI081000)',
            '',
            'RI0810 too short, RID81000 old format, XRI081002 not a word boundary'
        )
        (Get-OMJobCountByStatus -Status 'ready')['ready'] | Should -Be 2
    }

    It 'returns 0 when dccgrp says there are no requests' {
        (Get-OMJobCountByStatus -Status 'held')['held'] | Should -Be 0
    }

    It 'translates the old spellings active and malid to activ and maild' {
        $Result = Get-OMJobCountByStatus -Status 'active', 'malid'
        @($Result.Keys) | Should -Be @('activ', 'maild')
        @($global:OMTestDccGrpCalls) | Should -Be @('list status=activ', 'list status=maild')
    }

    It 'asks for each status only once' {
        $null = Get-OMJobCountByStatus -Status 'held', 'held', 'active', 'activ'
        @($global:OMTestDccGrpCalls) | Should -Be @('list status=held', 'list status=activ')
    }

    It 'asks for every status with -Status all' {
        $Result = Get-OMJobCountByStatus -Status 'all'
        $Result.Count | Should -Be 24
        $global:OMTestDccGrpCalls | Should -Contain 'list status=xfer'
    }

    It 'treats * like all' {
        (Get-OMJobCountByStatus -Status '*').Count | Should -Be 24
    }

    It 'sorts the keys with -Sorted' {
        @((Get-OMJobCountByStatus -Status 'prntd', 'can', 'ready' -Sorted).Keys) | Should -Be @('can', 'prntd', 'ready')
    }

    It 'writes an error and returns $null for a status whose dccgrp call fails, and carries on' {
        $global:OMTestDccGrpExitCode['can'] = 3
        $global:OMTestDccGrpOutput['can'] = 'access denied'
        $global:OMTestDccGrpOutput['ready'] = 'RI000001 x'
        $Output = @(Get-OMJobCountByStatus -Status 'can', 'ready' 2>&1)
        $Errors = @($Output | Where-Object { $_ -is [System.Management.Automation.ErrorRecord] })
        $Errors | Should -HaveCount 1
        "$($Errors[0])" | Should -Match 'status can \(exit 3\): access denied'
        $Result = $Output | Where-Object { $_ -isnot [System.Management.Automation.ErrorRecord] }
        $Result['can'] | Should -BeNullOrEmpty
        $Result['ready'] | Should -Be 1
    }

    It 'rejects a status that is not in the list' {
        { Get-OMJobCountByStatus -Status 'lost' } | Should -Throw
    }

    It 'throws when OMHOME is not set' {
        $Saved = $env:OMHOME
        try {
            $env:OMHOME = ''
            { Get-OMJobCountByStatus } | Should -Throw '*Not on OMPlus server*'
        }
        finally { $env:OMHOME = $Saved }
        $global:OMTestDccGrpCalls | Should -BeNullOrEmpty
    }

    It 'throws when dccgrp.exe is not in the bin folder' {
        $Saved = $env:OMHOME
        try {
            $env:OMHOME = New-OMTestHome -Root $TestDrive -ToolFolders 'system'
            { Get-OMJobCountByStatus } | Should -Throw '*dccgrp.exe not found*'
        }
        finally { $env:OMHOME = $Saved }
    }
}
