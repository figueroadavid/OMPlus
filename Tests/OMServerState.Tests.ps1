# Get-OMServerRoleService, Disable-OMServer and Enable-OMServer. Every service cmdlet is mocked against a
# small in-memory table ($script:State), so no real service is read, changed, stopped or started.
BeforeAll {
    . (Join-Path $PSScriptRoot 'TestHelpers.ps1')
    . (Get-OMSource 'Get-OMServerRoleService', 'Disable-OMServer', 'Enable-OMServer')

    function New-TestService {
        param([string]$Name)
        $Service = [pscustomobject]@{ Name = $Name; Status = $script:State[$Name].State }
        $Service | Add-Member -MemberType ScriptMethod -Name Refresh -Value { $this.Status = $script:State[$this.Name].State }
        $Service | Add-Member -MemberType ScriptMethod -Name WaitForStatus -Value {
            param($Status, $Timeout)
            $script:WaitedFor.Add(('{0}|{1}|{2}' -f $this.Name, $Status, $Timeout.TotalSeconds))
            if ($script:State[$this.Name].State -ne $Status) { throw 'Time out has expired and the operation has not been completed.' }
        }
        $Service
    }
    function Set-TestServices {
        param([hashtable]$Services)   # Name = 'Running' / 'Stopped'
        $script:State = @{}
        foreach ($Name in $Services.Keys) {
            $script:State[$Name] = @{ State = $Services[$Name]; StartMode = if ($Services[$Name] -eq 'Running') { 'Auto' } else { 'Disabled' } }
        }
    }
}

Describe 'OMPlus service control' {
    BeforeEach {
        $script:WaitedFor = [System.Collections.Generic.List[string]]::new()
        Set-TestServices @{ ompServ = 'Running' }
        Mock Get-OMServerRole { 'MPS' }
        Mock Get-Service { if ($script:State.ContainsKey($Name[0])) { New-TestService -Name $Name[0] } }
        Mock Set-Service { $script:State[$Name].StartMode = @{ Disabled = 'Disabled'; Automatic = 'Auto'; Manual = 'Manual' }[$StartupType] }
        Mock Stop-Service { $script:State[$Name[0]].State = 'Stopped' }
        Mock Start-Service { $script:State[$Name[0]].State = 'Running' }
        Mock Get-CimInstance {
            $ServiceName = $Filter -replace "^Name='(.*)'$", '$1'
            [pscustomobject]@{ Name = $ServiceName; StartMode = $script:State[$ServiceName].StartMode; State = $script:State[$ServiceName].State }
        }
    }

    Context 'Get-OMServerRoleService' {
        It 'returns ompServ on the primary MPS' {
            $Result = Get-OMServerRoleService
            $Result.Role | Should -Be 'MPS'
            @($Result.Services.Name) | Should -Be @('ompServ')
        }

        It 'returns every installed transform service on a transform server' {
            Mock Get-OMServerRole { 'TRN' }
            Set-TestServices @{ OMIppServ = 'Running'; OMSpoolServ = 'Running' }
            @((Get-OMServerRoleService).Services.Name) | Should -Be @('OMIppServ', 'OMSpoolServ')
        }

        It 'returns only the transform services that are installed' {
            Mock Get-OMServerRole { 'TRN' }
            Set-TestServices @{ OMSpoolServ = 'Running' }
            @((Get-OMServerRoleService).Services.Name) | Should -Be @('OMSpoolServ')
        }

        It 'returns no services on the secondary MPS, without looking any up' {
            Mock Get-OMServerRole { 'BKP' }
            $Result = Get-OMServerRoleService
            $Result.Role | Should -Be 'BKP'
            @($Result.Services) | Should -HaveCount 0
            Should -Invoke Get-Service -Times 0 -Exactly
        }

        It 'throws when none of the services is installed' {
            Set-TestServices @{}
            { Get-OMServerRoleService } | Should -Throw '*Cannot find any of these services*ompServ*'
        }

        It 'throws when not on an OMPlus server' {
            Mock Get-OMServerRole { 'NOT' }
            { Get-OMServerRoleService } | Should -Throw '*Not on an OMPlus server*'
        }
    }

    Context 'Disable-OMServer' {
        It 'sets the service to Disabled, then stops it' {
            $Result = Disable-OMServer -Confirm:$false
            Should -Invoke Set-Service -Times 1 -Exactly -ParameterFilter { $Name -eq 'ompServ' -and $StartupType -eq 'Disabled' }
            Should -Invoke Stop-Service -Times 1 -Exactly -ParameterFilter { $Name -eq 'ompServ' -and $Force }
            $Result.Service | Should -Be 'ompServ'
            $Result.Role | Should -Be 'MPS'
            $Result.StartType | Should -Be 'Disabled'
            $Result.Status | Should -Be 'Stopped'
            $Result.Success | Should -BeTrue
        }

        It 'does not stop a service that is already stopped' {
            Set-TestServices @{ ompServ = 'Stopped' }
            (Disable-OMServer -Confirm:$false).Success | Should -BeTrue
            Should -Invoke Stop-Service -Times 0 -Exactly
        }

        It 'disables both transform services on a transform server' {
            Mock Get-OMServerRole { 'TRN' }
            Set-TestServices @{ OMIppServ = 'Running'; OMSpoolServ = 'Running' }
            @(Disable-OMServer -Confirm:$false).Service | Should -Be @('OMIppServ', 'OMSpoolServ')
            Should -Invoke Stop-Service -Times 2 -Exactly
        }

        It 'warns and does nothing on the secondary MPS' {
            Mock Get-OMServerRole { 'BKP' }
            $Result = Disable-OMServer -Confirm:$false -WarningVariable Warn -WarningAction SilentlyContinue
            $Result | Should -BeNullOrEmpty
            "$Warn" | Should -Match 'secondary MPS'
            Should -Invoke Set-Service -Times 0 -Exactly
        }

        It 'writes an error and returns Success false when the service will not stop' {
            Mock Stop-Service { throw 'Access is denied' }
            $Output = @(Disable-OMServer -Confirm:$false 2>&1)
            "$($Output | Where-Object { $_ -is [System.Management.Automation.ErrorRecord] })" | Should -Match 'Unable to disable and stop the service \(ompServ\)'
            ($Output | Where-Object { $_ -isnot [System.Management.Automation.ErrorRecord] }).Success | Should -BeFalse
        }

        It 'changes nothing with -WhatIf' {
            $null = Disable-OMServer -WhatIf
            Should -Invoke Set-Service -Times 0 -Exactly
            Should -Invoke Stop-Service -Times 0 -Exactly
        }

        It 'asks for confirmation by default (ConfirmImpact High)' {
            (Get-Command -Name Disable-OMServer).ScriptBlock.Attributes |
                Where-Object { $_ -is [System.Management.Automation.CmdletBindingAttribute] } |
                ForEach-Object ConfirmImpact | Should -Be 'High'
        }

        It 'throws when not elevated' {
            Mock Get-OMTestPrincipal { New-OMTestPrincipal -IsAdmin $false }
            { Disable-OMServer -Confirm:$false } | Should -Throw '*elevated*'
            Should -Invoke Set-Service -Times 0 -Exactly
        }
    }

    Context 'Enable-OMServer' {
        BeforeEach {
            Set-TestServices @{ ompServ = 'Stopped' }
        }

        It 'sets the service to Automatic, starts it and waits for Running' {
            $Result = Enable-OMServer -Confirm:$false
            Should -Invoke Set-Service -Times 1 -Exactly -ParameterFilter { $Name -eq 'ompServ' -and $StartupType -eq 'Automatic' }
            Should -Invoke Start-Service -Times 1 -Exactly -ParameterFilter { $Name -eq 'ompServ' }
            @($script:WaitedFor) | Should -Be @('ompServ|Running|60')
            $Result.StartType | Should -Be 'Auto'
            $Result.Status | Should -Be 'Running'
            $Result.Success | Should -BeTrue
        }

        It 'uses -StartupType Manual and -TimeoutSeconds' {
            $null = Enable-OMServer -StartupType Manual -TimeoutSeconds 15 -Confirm:$false
            Should -Invoke Set-Service -Times 1 -Exactly -ParameterFilter { $StartupType -eq 'Manual' }
            @($script:WaitedFor) | Should -Be @('ompServ|Running|15')
        }

        It 'rejects a delayed or other start type' {
            { Enable-OMServer -StartupType AutomaticDelayedStart -Confirm:$false } | Should -Throw
        }

        It 'does not start a service that is already running' {
            Set-TestServices @{ ompServ = 'Running' }
            (Enable-OMServer -Confirm:$false).Success | Should -BeTrue
            Should -Invoke Start-Service -Times 0 -Exactly
        }

        It 'writes an error and returns Success false when the service does not reach Running' {
            Mock Start-Service { }
            $Output = @(Enable-OMServer -TimeoutSeconds 5 -Confirm:$false 2>&1)
            "$($Output | Where-Object { $_ -is [System.Management.Automation.ErrorRecord] })" | Should -Match 'Unable to enable and start the service \(ompServ\)'
            ($Output | Where-Object { $_ -isnot [System.Management.Automation.ErrorRecord] }).Success | Should -BeFalse
        }

        It 'warns and does nothing on the secondary MPS' {
            Mock Get-OMServerRole { 'BKP' }
            $Result = Enable-OMServer -Confirm:$false -WarningVariable Warn -WarningAction SilentlyContinue
            $Result | Should -BeNullOrEmpty
            "$Warn" | Should -Match 'secondary MPS'
            Should -Invoke Start-Service -Times 0 -Exactly
        }

        It 'changes nothing with -WhatIf' {
            $null = Enable-OMServer -WhatIf
            Should -Invoke Set-Service -Times 0 -Exactly
            Should -Invoke Start-Service -Times 0 -Exactly
        }

        It 'throws when not elevated' {
            Mock Get-OMTestPrincipal { New-OMTestPrincipal -IsAdmin $false }
            { Enable-OMServer -Confirm:$false } | Should -Throw '*elevated*'
        }
    }
}
