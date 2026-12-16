function Test-AdministratorRole
{
    <#
    .SYNOPSIS
        Tests whether the current session is running as an administrator.
    .DESCRIPTION
        Private helper.  Returns $true when the current Windows identity is in the built-in
        Administrators role (that is, the session is elevated).
    .EXAMPLE
        PS C:\> if (-not (Test-AdministratorRole)) { throw 'Run this from an elevated session' }
    .OUTPUTS
        [bool]
    #>
    ([security.principal.windowsprincipal][security.principal.windowsidentity]::GetCurrent()).IsInRole([security.principal.windowsbuiltinrole]"Administrator")
}
