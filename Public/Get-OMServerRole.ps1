function Get-OMServerRole {
    <#
    .SYNOPSIS
        Returns the role of this server in the OMPlus ecosystem.
    .DESCRIPTION
        Determines the server role from where the eps_map file is found under $env:OMHOME:
            TRN - transform server       (eps_map in the 'constants' folder)
            MPS - primary Master Print Server (eps_map in the 'system' folder)
            BKP - secondary (backup) MPS (OMHOME is set, but neither eps_map file exists)
            NOT - not an OMPlus server   (OMHOME is not set)
    .EXAMPLE
        PS C:\> Get-OMServerRole
        MPS
    .EXAMPLE
        PS C:\> if ((Get-OMServerRole) -ne 'MPS') { throw 'Run this on the primary MPS' }

        Typical use inside other functions, which only apply to some roles.
    .INPUTS
        None
    .OUTPUTS
        [string] One of: MPS, TRN, BKP, NOT
    .NOTES
        This is primarily used by other functions in the module, since not all functions apply to all roles.
        It does not warn when the server is not an OMPlus server; callers should check for 'NOT'.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param()

    if ([string]::IsNullOrWhiteSpace($env:OMHOME)) {
        Write-Verbose 'OMHOME is not set; this is NOT an OMPlus server'
        return 'NOT'
    }

    $TransformEPSPath = [System.IO.Path]::Combine($env:OMHOME, 'constants', 'eps_map')
    $MPSEPSPath       = [System.IO.Path]::Combine($env:OMHOME, 'system', 'eps_map')

    if (Test-Path -LiteralPath $TransformEPSPath -PathType Leaf) { 'TRN' }
    elseif (Test-Path -LiteralPath $MPSEPSPath -PathType Leaf)   { 'MPS' }
    else                                                          { 'BKP' }
}