function Enable-OMServer {
    <#
    .SYNOPSIS
        Brings this OMPlus server back online by enabling and starting its OMPlus service.
    .DESCRIPTION
        The reverse of Disable-OMServer.  Detects the server role and enables the matching service:
            Primary Master Print Server (MPS): ompServ
            Transform server (TRN):            OMIppServ and/or OMSpoolServ (whichever are installed)
        Each service is set to the StartupType given (Automatic by default) and then started, and the
        command waits for it to reach the Running state.
        On the secondary MPS nothing is changed: it is disabled automatically when the primary is enabled,
        so it should not be enabled by hand.
    .EXAMPLE
        PS C:\> Enable-OMServer -WhatIf
        Shows which service would be enabled and started on this server, without changing anything.
    .EXAMPLE
        PS C:\> Enable-OMServer -Verbose
        Detects the server role, then sets its OMPlus service to Automatic and starts it.
    .EXAMPLE
        PS C:\> Enable-OMServer -StartupType Manual
        Starts the service but leaves it set to Manual, so it does not start by itself after a reboot.
    .PARAMETER StartupType
        The startup type to restore: Automatic (default) or Manual.
    .PARAMETER TimeoutSeconds
        How long to wait for each service to reach Running before reporting a failure.  Defaults to 60.
    .OUTPUTS
        [pscustomobject] with ComputerName, Role, Service, StartType, Status and Success for each service
    .NOTES
        Must be run elevated.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter()]
        [ValidateSet('Automatic', 'Manual')]
        [string]$StartupType = 'Automatic',
 
        [Parameter()]
        [ValidateRange(5, 600)]
        [int]$TimeoutSeconds = 60
    )
 
    $Principal = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
    if (-not $Principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
        throw 'Enable-OMServer must be run elevated; re-run PowerShell as Administrator'
    }
 
    $RoleInfo = Get-OMServerRoleService
    if ($RoleInfo.Role -eq 'BKP') {
        Write-Warning -Message 'This is the secondary MPS; it is disabled automatically when the primary MPS is enabled, so it is not enabled here. Nothing to do.'
        return
    }
 
    foreach ($Service in $RoleInfo.Services) {
        if (-not $PSCmdlet.ShouldProcess(('{0} on {1} server {2}' -f $Service.Name, $RoleInfo.Role, $env:COMPUTERNAME), ('Set to {0} and start service' -f $StartupType))) {
            continue
        }
 
        $Success = $true
        try {
            Set-Service -Name $Service.Name -StartupType $StartupType -ErrorAction Stop
            $Service.Refresh()
            if ($Service.Status -ne 'Running') {
                Start-Service -Name $Service.Name -ErrorAction Stop
                $Service.WaitForStatus('Running', [TimeSpan]::FromSeconds($TimeoutSeconds))
            }
            Write-Verbose -Message ('Successfully enabled and started the service ({0})' -f $Service.Name)
        }
        catch {
            $Success = $false
            Write-Error -Message ('Unable to enable and start the service ({0}); please verify: {1}' -f $Service.Name, $_.Exception.Message)
        }
 
        $Current = Get-CimInstance -ClassName Win32_Service -Filter ("Name='{0}'" -f $Service.Name)
        [pscustomobject]@{
            ComputerName = $env:COMPUTERNAME
            Role         = $RoleInfo.Role
            Service      = $Service.Name
            StartType    = $Current.StartMode
            Status       = $Current.State
            Success      = $Success -and $Current.State -eq 'Running'
        }
    }
}