function ConvertTo-OMBoolean {
    <#
    .SYNOPSIS
        Converts a yes/no style text value to a boolean.
    .DESCRIPTION
        Private helper.  Accepts true/yes/y/1 and false/no/n/0 (not case-sensitive, surrounding spaces ignored).
    .PARAMETER Value
        The text to convert, e.g. a value from a bulk import file.
    .EXAMPLE
        PS C:\> ConvertTo-OMBoolean -Value 'Y'
        True
    .EXAMPLE
        PS C:\> ConvertTo-OMBoolean -Value 'maybe'

        Returns $null, because the value is not recognized.
    .OUTPUTS
        [bool], or $null for an unrecognized value
    #>
    param([string]$Value)
    switch -Regex ($Value.Trim()) {
        '^(?i)(true|yes|y|1)$'  { return $true }
        '^(?i)(false|no|n|0)$'  { return $false }
        default                 { return $null }
    }
}