function Resolve-OMNumber {
    <#
    .SYNOPSIS
        Resolves a numeric parameter value supplied as text.
    .DESCRIPTION
        Private helper.  Returns the whole number for a numeric parameter, the default for a blank value,
        or $null when the parameter was not supplied at all.  Throws if the value is not a whole number.
    .PARAMETER ParamName
        The name of the parameter to resolve.
    .PARAMETER Bound
        The calling function's $PSBoundParameters.
    .PARAMETER Defaults
        A hashtable of default values by parameter name, used when the value is blank.
    .EXAMPLE
        PS C:\> $OpenTime = Resolve-OMNumber -ParamName 'OpenTime' -Bound $PSBoundParameters -Defaults @{ OpenTime = 5 }
    .OUTPUTS
        [int], the default value, or $null
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)] [string]$ParamName,
        [Parameter(Mandatory)] $Bound,       # $PSBoundParameters (untyped: it is not a [hashtable])
        [Parameter(Mandatory)] $Defaults     # e.g. @{ OpenTime = 5; PurgeTime = $null }
    )

    if (-not $Bound.ContainsKey($ParamName)) { return $null }

    $Raw = [string]$Bound[$ParamName]
    if ([string]::IsNullOrWhiteSpace($Raw)) { return $Defaults[$ParamName] }

    $Number = 0
    if ([int]::TryParse($Raw.Trim(), [ref]$Number)) { return $Number }
    throw ('{0} value "{1}" is not a whole number in the allowed range' -f $ParamName, $Raw)
}