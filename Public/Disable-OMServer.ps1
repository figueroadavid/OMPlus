function Disable-OMServer {
    <#
    .SYNOPSIS
        Takes this OMPlus server offline by stopping and disabling its OMPlus service.
    .DESCRIPTION
        Detects the server role and disables the matching service:
            Primary Master Print Server (MPS): ompServ
            Transform server (TRN):            OMIppServ and/or OMSpoolServ (whichever are installed)
        Each service is set to Disabled (so it does not start again after a reboot) and then stopped.
        Stop-Service -Force also stops any services that depend on it.
        On the secondary MPS nothing is changed: it is disabled automatically when the primary is enabled.
        Use Enable-OMServer to bring the server back online.
    .EXAMPLE
        PS C:\> Disable-OMServer -WhatIf
        Shows which service would be disabled and stopped on this server, without changing anything.
    .EXAMPLE
        PS C:\> Disable-OMServer -Verbose
        Detects the server role, then disables and stops its OMPlus service, after asking for confirmation.
    .EXAMPLE
        PS C:\> Disable-OMServer -Confirm:$false
        Disables and stops the service without asking for confirmation (for scripted maintenance).
    .OUTPUTS
        [pscustomobject] with ComputerName, Role, Service, StartType, Status and Success for each service
    .NOTES
        Must be run elevated.  Replaces Disable-OMPrimaryMPS and Disable-OMTransformServer.
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
    param()
 
    $Principal = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
    if (-not $Principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
        throw 'Disable-OMServer must be run elevated; re-run PowerShell as Administrator'
    }
 
    $RoleInfo = Get-OMServerRoleService
    if ($RoleInfo.Role -eq 'BKP') {
        Write-Warning -Message 'This is the secondary MPS; it is disabled automatically when the primary MPS is enabled. Nothing to do.'
        return
    }
 
    foreach ($Service in $RoleInfo.Services) {
        if (-not $PSCmdlet.ShouldProcess(('{0} on {1} server {2}' -f $Service.Name, $RoleInfo.Role, $env:COMPUTERNAME), 'Disable and stop service')) {
            continue
        }
 
        $Success = $true
        try {
            # Disabled first, so nothing (recovery actions, another admin) restarts it while it is stopping
            Set-Service -Name $Service.Name -StartupType Disabled -ErrorAction Stop
            if ($Service.Status -ne 'Stopped') {
                Stop-Service -Name $Service.Name -Force -ErrorAction Stop
            }
            Write-Verbose -Message ('Successfully disabled and stopped the service ({0})' -f $Service.Name)
        }
        catch {
            $Success = $false
            Write-Error -Message ('Unable to disable and stop the service ({0}); please verify: {1}' -f $Service.Name, $_.Exception.Message)
        }
 
        $Current = Get-CimInstance -ClassName Win32_Service -Filter ("Name='{0}'" -f $Service.Name)
        [pscustomobject]@{
            ComputerName = $env:COMPUTERNAME
            Role         = $RoleInfo.Role
            Service      = $Service.Name
            StartType    = $Current.StartMode
            Status       = $Current.State
            Success      = $Success -and $Current.State -eq 'Stopped' -and $Current.StartMode -eq 'Disabled'
        }
    }
}
