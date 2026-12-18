function ConvertTo-OMEPSLine {
    <#
    .SYNOPSIS
        Converts eps_map field values into an eps_map line.
    .DESCRIPTION
        Private helper; the only place eps_map lines are built, so every writer produces the same format:
            Server|EPR|Destination|Driver|Tray|Duplex|Paper|RX|Media
        Each field is its own named parameter, so the values are always written in eps_map order no matter
        what order they are given in.  Every parameter also binds from the pipeline by property name, so a
        record from Get-OMEPSMap can be piped in directly.
    .PARAMETER Server
        The server field (the EPIC print server name).
    .PARAMETER EPR
        The EPIC print queue (EPR) name.
    .PARAMETER Destination
        The OMPlus destination (printer) name.
    .PARAMETER Driver
        The driver type, as named in types.conf.
    .PARAMETER Tray
        The tray field, usually a '!<id>' reference into types.conf.  Empty by default.
    .PARAMETER Duplex
        The duplex field.  Empty by default.
    .PARAMETER Paper
        The paper size field, usually a '!<id>' reference into types.conf.  Empty by default.
    .PARAMETER RX
        The RX (prescription) flag field.  Empty by default.
    .PARAMETER Media
        The media type field, usually a '!<id>' reference into types.conf.  Empty by default.
    .EXAMPLE
        PS C:\> (Get-OMEPSMap).EPSMap[0] | ConvertTo-OMEPSLine
        mps01.contoso.com|EPR01|Printer01|DellOPDPCL5|!260||!1|n|

        Pipes a record from Get-OMEPSMap; its properties bind to the parameters by name.
    .EXAMPLE
        PS C:\> ConvertTo-OMEPSLine -Server 'mps01.contoso.com' -EPR 'EPR01' -Destination 'Printer01' -Driver 'DellOPDPCL5' -Tray '!260' -Paper '!1' -RX 'n'
        mps01.contoso.com|EPR01|Printer01|DellOPDPCL5|!260||!1|n|
    .INPUTS
        [pscustomobject] with Server, EPR, Destination, Driver, Tray, Duplex, Paper, RX and Media properties
    .OUTPUTS
        [string]
    .NOTES
        Server, EPR, Destination and Driver are mandatory but accept an empty value, so that an existing
        record with an empty field can still be written back unchanged.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [AllowEmptyString()]
        [AllowNull()]
        [string]$Server,

        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [AllowEmptyString()]
        [AllowNull()]
        [string]$EPR,

        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [AllowEmptyString()]
        [AllowNull()]
        [string]$Destination,

        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [AllowEmptyString()]
        [AllowNull()]
        [string]$Driver,

        [Parameter(ValueFromPipelineByPropertyName)]
        [AllowEmptyString()]
        [AllowNull()]
        [string]$Tray = '',

        [Parameter(ValueFromPipelineByPropertyName)]
        [AllowEmptyString()]
        [AllowNull()]
        [string]$Duplex = '',

        [Parameter(ValueFromPipelineByPropertyName)]
        [AllowEmptyString()]
        [AllowNull()]
        [string]$Paper = '',

        [Parameter(ValueFromPipelineByPropertyName)]
        [AllowEmptyString()]
        [AllowNull()]
        [string]$RX = '',

        [Parameter(ValueFromPipelineByPropertyName)]
        [AllowEmptyString()]
        [AllowNull()]
        [string]$Media = ''
    )

    process {
        # The output order comes from $Script:EPSHeader, not from the order the parameters were given in
        $Values = foreach ($Name in $Script:EPSHeader) {
            [string](Get-Variable -Name $Name -ValueOnly -Scope Local)
        }
        $Values -join '|'
    }
}
