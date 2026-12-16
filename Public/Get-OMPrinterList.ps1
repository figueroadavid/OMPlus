Function Get-OMPrinterList {
    <#
    .SYNOPSIS
        Retrieves a list of printers from OMPlus
    .DESCRIPTION
        Reads the directory names in the 'printers' subdirectory of the OMPlus home path ($env:OMHOME),
        and returns just the names.  Each OMPlus printer has its own directory there.
    .PARAMETER Filter
        A wildcard pattern for the printer names to return.  Defaults to '*' (all printers).
        Supports the file system wildcards * and ?.
    .EXAMPLE
        PS C:\> Get-OMPrinterList
        Printer01
        Printer02
        MyPrint01
        MyPrint02

        Retrieves the list of all printers
    .EXAMPLE
        PS C:\> Get-OMPrinterList -Filter printer*
        Printer01
        Printer02

        Retrieves only the printers whose names start with 'printer'
    .INPUTS
        None
    .OUTPUTS
        [string]
    .NOTES
        Throws if OMHOME is not set (not an OMPlus server) or the printers directory is missing.
        The filter match is not case-sensitive, but OMPlus printer names are; the names are returned
        with their actual case.  This function is also used by the module's argument completers.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Position = 0)]
        [ValidateNotNullOrEmpty()]
        [string]$Filter = '*'
    )

    if ([string]::IsNullOrWhiteSpace($env:OMHOME)) {
        throw 'Not on an OMPlus server (OMHOME is not set)'
    }

    $OMPrinterPath = [System.IO.Path]::Combine($env:OMHOME, 'printers')
    if (-not [System.IO.Directory]::Exists($OMPrinterPath)) {
        throw "OMPlus printers directory not found: $OMPrinterPath"
    }

    foreach ($dir in [System.IO.Directory]::EnumerateDirectories($OMPrinterPath, $Filter)) {
        [System.IO.Path]::GetFileName($dir)
    }
}