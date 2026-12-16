Function Get-OMPHome {
    <#
    .SYNOPSIS
        Returns the OMPlus home path from the registry.
    .DESCRIPTION
        Private helper.  Reads OMHOMEPath from registry::HKEY_LOCAL_MACHINE\Software\PlusTechnologies\OMPlusServer.
        An alternative to $env:OMHOME, for when the environment variable is not available.
    .EXAMPLE
        PS C:\> Get-OMPHome
        C:\Plus\OMPlus\server
    .OUTPUTS
        [string]
    .NOTES
        Writes an error if the registry key or value does not exist.
    #>
    (Get-ItemProperty -Path 'registry::HKEY_LOCAL_MACHINE\Software\PlusTechnologies\OMPlusServer' -Name OMHOMEPath).OMHOMEPath
}
