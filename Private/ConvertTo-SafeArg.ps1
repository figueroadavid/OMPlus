function ConvertTo-SafeArg {
    <#
    .SYNOPSIS
        Removes double quotes from a value that will be placed inside a quoted command-line argument.
    .DESCRIPTION
        Private helper.  Replaces double quotes so they cannot break out of a quoted lpadmin argument,
        and writes a warning when a replacement is made.
    .PARAMETER Value
        The text to make safe.
    .PARAMETER Name
        The parameter name the value came from; used in the warning message.
    .PARAMETER Replacement
        The text that replaces each double quote.  Defaults to a single quote; use '' to remove them.
    .EXAMPLE
        PS C:\> '-ocmnt="{0}"' -f (ConvertTo-SafeArg -Value 'Lab "B" printer' -Name 'Comment')
        WARNING: The Comment value contains a double quote; replacing it
        -ocmnt="Lab 'B' printer"
    .OUTPUTS
        [string]
    #>
    param(
        [string]$Value, 
        [string]$Name, 
        [Parameter()]
        [AllowEmptyString()]
        [string]$Replacement = "'"
    )
    if ($Value.Contains('"')) {
        Write-Warning -Message ('The {0} value contains a double quote; replacing it' -f $Name)
        return $Value.Replace('"', $Replacement)
    }
    $Value
}