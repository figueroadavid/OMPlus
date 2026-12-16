function Get-OMCaseSensitivePrinterName {
    <#
    .SYNOPSIS
    Retrieves the printer name in its proper case
 
    .DESCRIPTION
    The command line utilities for OMPlus require case-sensitive printer names.
    This function retrieves the actual directory name of the printer and returns it as created,
    rather than as supplied.
 
    .PARAMETER Printer
    The name of the printer to retrieve
 
    .EXAMPLE
    PS C:\> Get-OMCaseSensitivePrinterName -Printer lab-9-240
    LAB-9-240
 
    .EXAMPLE
    PS C:\> Get-OMCaseSensitivePrinterName -Printer print*
    PRINTER01
    Printer02
    PRINTER03
    PRINTER04
    PRINTER05
    PRINTER15
 
    .EXAMPLE
    PS C:\> Get-OMCaseSensitivePrinterName -Printer *03
    PRINTER03
 
    .EXAMPLE
    PS C:\> Get-OMCaseSensitivePrinterName-Printer printer?5
    PRINTER05
    PRINTER15
 
    .NOTES
    This takes advantage of the fact that the EnumerateDirectories method of the [system.io.directoryinfo] object
    preserves the case of the subdirectory.  Because of htise, it can accept wildcards to retrieve the names.
 
    If an invalid Printer is supplied, nothing is returned.
 
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        # Alias PrinterName: the old name of this parameter, kept for existing scripts
        [Parameter(Mandatory, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [Alias('PrinterName')]
        [ValidateNotNullOrEmpty()]
        [string]$Printer
    )
 
    begin {
        # [System.IO.Path]::Combine throws "Value cannot be null" when OMHOME is not set
        if ([string]::IsNullOrWhiteSpace($env:OMHOME)) {
            throw 'Not on an OMPlus server (OMHOME is not set)'
        }
        $PrinterHomePath = [System.IO.Path]::Combine($env:OMHOME, 'printers')
        if (-not (Test-Path -LiteralPath $PrinterHomePath -PathType Container)) {
            throw ('The OMPlus printers folder was not found at {0}' -f $PrinterHomePath)
        }
        $PrinterHome = [System.IO.DirectoryInfo]::new($PrinterHomePath)
    }
 
    # process block, so every piped name is looked up (without it, only the last one would be)
    process {
        $PrinterHome.EnumerateDirectories($Printer.Trim()) | ForEach-Object Name
    }
}
 