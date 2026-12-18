function Resolve-OMTypeName {
    <#
    .SYNOPSIS
        Looks up the display name for a tray, paper size or media type ID in types.conf.
    .DESCRIPTION
        Private helper.  Translates one ID (for example '!260') for one driver into its name.
        Returns 'none' for an empty value, the value unchanged when it is not a numeric ID,
        and the raw value (with a warning) when the ID is not defined for the driver.
    .PARAMETER TypesConf
        The loaded types.conf XML.
    .PARAMETER Driver
        The driver name, spelled exactly as in types.conf (the XPath lookup is case-sensitive).
    .PARAMETER ElementPath
        Which kind of ID to look up: 'TRAYS/TRAY', 'PSIZE/PAPER' or 'MTYPE/MEDIA'.
    .PARAMETER Value
        The ID to translate, with or without the leading '!'.
    .PARAMETER Label
        The word used for the ID in the warning message, e.g. 'Tray'.  Defaults to 'ID'.
    .PARAMETER Quiet
        Returns the raw value for an undefined ID without the warning.  Used when searching, where the record
        may not be shown at all.
    .EXAMPLE
        PS C:\> Resolve-OMTypeName -TypesConf $Script:TypesConf -Driver 'HPLJ4' -ElementPath 'TRAYS/TRAY' -Value '!260' -Label 'Tray'
        Tray 2
    .OUTPUTS
        [string]
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)] [xml]$TypesConf,
        [Parameter(Mandatory)] [string]$Driver,        # exact types.conf spelling (XPath is case-sensitive)
        [Parameter(Mandatory)] [ValidateSet('TRAYS/TRAY', 'PSIZE/PAPER', 'MTYPE/MEDIA')] [string]$ElementPath,
        [AllowEmptyString()] [AllowNull()] [string]$Value,
        [string]$Label = 'ID',
        [switch]$Quiet
    )

    if ([string]::IsNullOrWhiteSpace($Value)) { return 'none' }

    $Id = $Value.Trim().TrimStart('!')
    if ($Id -notmatch '^\d+$') { return $Value }

    $XPath = '/OMPLUS/PTYPE[@name="{0}"]/{1}[@id="{2}"]' -f $Driver, $ElementPath, $Id
    $Node  = $TypesConf.SelectSingleNode($XPath)
    if ($Node) {
        return $Node.InnerText.Trim()
    }
    if (-not $Quiet) {
        Write-Warning -Message ('{0} ID {1} is not defined for driver {2}; showing the raw value' -f $Label, $Value, $Driver)
    }
    $Value
}