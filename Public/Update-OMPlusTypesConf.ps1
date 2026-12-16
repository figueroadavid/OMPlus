function Update-OMPlusTypesConf {
    <#
    .SYNOPSIS
        Reloads the OMPlus types.conf file into the module's cache.
    .DESCRIPTION
        Loads $env:OMHOME\system\types.conf as XML into the module variable $Script:TypesConf, which other
        functions use to look up drivers, trays, paper sizes and media types.
        Does nothing on servers other than the primary MPS.
    .EXAMPLE
        PS C:\> Update-OMPlusTypesConf -Verbose
        VERBOSE: The OMPlus Types configuration file has been updated successfully

        Run this after types.conf has been changed, so the module sees the new values.
    .INPUTS
        None
    .OUTPUTS
        None
    .NOTES
        Throws if types.conf is not found.
    #>
    [cmdletbinding()]
    param()

    if ((Get-OMServerRole) -ne 'MPS') {
        Write-Verbose -Message 'This server is not the Master Print Server; skipping update of TypesConf'
        return
    }
    $TypesConfPath = [System.IO.Path]::Combine($env:OMHOME, 'system', 'types.conf')
    if (Test-Path -Path $TypesConfPath) {
        $XML = [xml]::new()
        $xml.Load( $TypesConfPath )        
        $Script:TypesConf = $xml 
        Remove-Variable -Name xml -Scope Local
        Write-Verbose -Message 'The OMPlus Types configuration file has been updated successfully'
    }
    else {
        Throw "The OMPlus Types configuration file was not found at path: $TypesConfPath"
    }
}