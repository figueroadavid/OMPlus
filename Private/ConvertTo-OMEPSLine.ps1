function ConvertTo-OMEPSLine {
    <#
    .SYNOPSIS
        Converts an eps_map record back into its eps_map line, including the trailing '|'.
    .DESCRIPTION
        Private helper; the only place eps_map lines are built, so every writer produces the same format:
            Server|EPR|Destination|Driver|Tray|Duplex|Paper|RX|Media|
        Every record ends with a '|' after the media type field; it must never be dropped.
        Throws if a field contains '|' or a line break, since that would corrupt the eps_map.
    .PARAMETER Record
        A record object from Get-OMEPSMap (properties named as in $Script:EPSHeader).
    .PARAMETER Field
        The field values, in eps_map order (Server, EPR, Destination, Driver, Tray, Duplex, Paper, RX, Media).
    .EXAMPLE
        PS C:\> (Get-OMEPSMap).EPSMap[0] | ConvertTo-OMEPSLine
        mps01.contoso.com|EPR01|Printer01|DellOPDPCL5|!260||!1|n||
    .EXAMPLE
        PS C:\> ConvertTo-OMEPSLine -Field 'mps01.contoso.com', 'EPR01', 'Printer01', 'DellOPDPCL5', '!260', '', '!1', 'n', ''
        mps01.contoso.com|EPR01|Printer01|DellOPDPCL5|!260||!1|n||
    .OUTPUTS
        [string]
    #>
    [CmdletBinding(DefaultParameterSetName = 'Record')]
    [OutputType([string])]
    param(
        [Parameter(Mandatory, ValueFromPipeline, ParameterSetName = 'Record')]
        [object]$Record,

        [Parameter(Mandatory, ParameterSetName = 'Field')]
        [AllowEmptyString()]
        [AllowNull()]
        [string[]]$Field
    )

    process {
        $Values = if ($PSCmdlet.ParameterSetName -eq 'Record') {
            foreach ($Name in $Script:EPSHeader) { [string]$Record.$Name }
        }
        else {
            if ($Field.Count -ne $Script:EPSHeader.Count) {
                throw ('An eps_map record needs {0} fields ({1}); got {2}' -f $Script:EPSHeader.Count, ($Script:EPSHeader -join ', '), $Field.Count)
            }
            foreach ($Value in $Field) { [string]$Value }
        }

        foreach ($Value in $Values) {
            if ($Value -match '[|\r\n]') {
                throw ('eps_map field value "{0}" contains a "|" or a line break; it cannot be written' -f $Value)
            }
        }

        ($Values -join '|') + '|'
    }
}
