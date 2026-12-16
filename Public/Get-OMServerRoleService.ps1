function Get-OMServerRoleService {
    <#
    .SYNOPSIS
        Returns the OMPlus service(s) that take this server online or offline, based on its role.
    .DESCRIPTION
        Helper for Disable-OMServer and Enable-OMServer, so both always act on the same services.
            MPS (primary Master Print Server): ompServ
            TRN (transform server):            OMIppServ and/or OMSpoolServ (whichever are installed)
        The secondary MPS (BKP) needs no action: it is disabled automatically when the primary is enabled.
        For BKP, Services is empty.
    .EXAMPLE
        PS C:\> Get-OMServerRoleService

        Role Services
        ---- --------
        MPS  {ompServ}
    .EXAMPLE
        PS C:\> (Get-OMServerRoleService).Services | Stop-Service -WhatIf

        Shows which services would be stopped to take this server offline.
    .INPUTS
        None
    .OUTPUTS
        [pscustomobject] with Role and Services (System.ServiceProcess.ServiceController[])
    .NOTES
        Throws when not on an OMPlus server, or when none of the role's services are installed.
    #>
    [CmdletBinding()]
    param()
 
    $ServerRole = Get-OMServerRole
    $Candidates = switch ($ServerRole) {
        'MPS'   { @('ompServ') }
        'TRN'   { @('OMIppServ', 'OMSpoolServ') }
        'BKP'   { @() }
        default { throw 'Not on an OMPlus server' }
    }
 
    if ($ServerRole -eq 'BKP') {
        return [pscustomobject]@{ Role = $ServerRole; Services = @() }
    }
 
    # A transform server may have either service (or both); use every one that is installed
    $Services = @(foreach ($Name in $Candidates) {
        $Service = Get-Service -Name $Name -ErrorAction SilentlyContinue
        if ($Service) {
            Write-Verbose -Message ('Found the {0} service' -f $Service.Name)
            $Service
        }
        else {
            Write-Verbose -Message ('The {0} service is not installed on this server' -f $Name)
        }
    })
 
    if ($Services.Count -eq 0) {
        throw ('Cannot find any of these services on this {0} server: {1}; something is very wrong' -f $ServerRole, ($Candidates -join ', '))
    }
 
    [pscustomobject]@{
        Role     = $ServerRole
        Services = $Services
    }
}
