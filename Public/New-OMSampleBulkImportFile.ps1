Function New-OMSampleBulkImportFile {
    <#
    .SYNOPSIS
        Generates a header file to create a new CSV file for bulk importing printers
    .DESCRIPTION
        Generates a header file to create a new CSV file for bulk importing printers
    .EXAMPLE
        PS C:\> $BIFSplat = @{
            FilePath            = 'c:\temp\bulkimport.csv'
            delimiter           = '|'
            PortType            = 'TCPPort'
            OptionalParameter   = 'Comment','Notes','SupportNotes','DoNotValidate','IsTesting'
            IncludeComments     = $true
        }
        PS C:\> New-OMSampleBulkImportFile @BIFSplat
        Explanation of what the example does
    .PARAMETER FilePath
        The output location for the sample file
    .PARAMETER Delimiter
        The delimiter used for the CSV file, it defaults to a comma (,)
    .PARAMETER PortType
        This differentiates between TCP and LPR type printing, the default is TCPPort
    .PARAMETER OptionalParameter
        This is a list of the optional parameters usable for the New-OMPrinter and New-OMBulkImport.
            'Comment', 'Notes', 'SupportNotes', 'DoNotValidate', 'PurgeTime', 'PageLimit',
            'WriteTimeout', 'TranslationTable', 'Model', 'Mode', 'PCAPPath', 'UserFilterPath',
            'Filter2', 'Filter3', 'CPSMetering', 'InsertMissingFF', 'FormType', 'LFtoCRLF',
            'CopyBreak', 'FileBreak', 'Banner', 'HasInternalWebServer', 'UseHTTPSforIntWebSrv', 'CustomURL',
            'LandingZone', 'CardAddress', 'RX', 'UseEpicFormat', 'AllowMixedCase', 'IsTesting'
    .PARAMETER IncludeComments
        This switch causes the function to include another column that includes comments about the optional parameters
 
    .INPUTS
        Inputs (if any)
    .OUTPUTS
        Output (if any)
    .NOTES
        General notes
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [ValidateNotNullOrEmpty()]
        [string]$FilePath,
 
        [Parameter(ValueFromPipelineByPropertyName)]
        [char]$Delimiter = ',',
 
        # One port column per file: a printer is either TCP or LPR
        [Parameter(ValueFromPipelineByPropertyName)]
        [ValidateSet('TCPPort', 'LPRPort')]
        [string]$PortType = 'TCPPort',
 
        # Column names must match New-OMPrinter's parameter names, or Import-Csv | New-OMPrinter ignores them
        [Parameter()]
        [ValidateSet('Comment', 'Notes', 'SupportNotes', 'DoNotValidate', 'PurgeTime', 'PageLimit',
                     'WriteTimeout', 'TranslationTable', 'Model', 'Mode', 'PCAPPath', 'UserFilterPath',
                     'Filter2', 'Filter3', 'CPSMetering', 'InsertMissingFF', 'FormType', 'LFtoCRLF',
                     'CopyBreak', 'FileBreak', 'Banner', 'HasInternalWebServer', 'UseHTTPSforIntWebSrv', 'CustomURL',
                     'LandingZone', 'CardAddress', 'RX', 'UseEpicFormat', 'AllowMixedCase', 'IsTesting'
        )]
        [string[]]$OptionalParameter,
 
        [Parameter()]
        [switch]$IncludeComments
    )
 
    $CommentsTable = @{
        'Printer'               = '#Mandatory parameter; Name used to create the actual printer; spaces are not allowed'
        'IPAddress'             = '#Mandatory parameter; IP address for the printer, or LPR/LPD print server'
        'TCPPort'               = '#Mandatory parameter: The TCP port used for network communication, between 1 and 65535; the default is 9100'
        'LPRPort'               = '#Mandatory parameter: This is the name of the queue on the LPR/LPD server; the name is generally case-sensitive'
        'Comment'               = '#Optional parameter; Comment for the printer'
        'Notes'                 = '#Optional parameter; Notes field for the printer'
        'SupportNotes'          = '#Optional parameter; Support field for the printer'
        'DoNotValidate'         = '#Optional parameter; Tells lpadmin not to verify the printer before creating it (-z)'
        'PurgeTime'             = '#Optional parameter; The amount of time in seconds before a print job is purged after changing status to prntd or can'
        'PageLimit'             = '#Optional parameter; The maximum number of pages per job that can be printed out on this printer'
        'WriteTimeout'          = '#Optional parameter; How long a print job can take to print before being cancelled (in seconds)'
        'TranslationTable'      = '#Optional parameter; Alternate translation table that needs to be used'
        'Model'                 = '#Optional parameter; The driver model file for the printer (e.g. omstandard.js); must be one of the files in the OMPlus model folder'
        'Mode'                  = '#Optional parameter; The print mode; most printers use termserv (LPR printers always use netprint)'
        'PCAPPath'              = '#Optional parameter; if this is included, it indicates the file location for a network pcap to be taken for the printer, and that the pcap should be taken'
        'UserFilterPath'        = '#Optional parameter; User supplied filter for the print jobs'
        'Filter2'               = '#Optional parameter; Secondary user supplied filter for the print jobs'
        'Filter3'               = '#Optional parameter; Tertiary user supplied filter for the print jobs'
        'CPSMetering'           = '#Optional parameter; Characters per second limit for the printer'
        'InsertMissingFF'       = '#Optional parameter; Inserts a form feed at the end of a file if one is not already present'
        'FormType'              = '#Optional parameter; Sets the form type for the printer'
        'LFtoCRLF'              = '#Optional parameter; Converts line feeds to Carriage Return/Line Feeds'
        'CopyBreak'             = '#Optional parameter; Inserts a form feed between each copy of a multi-copy print job'
        'FileBreak'             = '#Optional parameter; Inserts a form feed between print job files'
        'Banner'                = '#Optional parameter; Inserts a print banner for each print job'
        'HasInternalWebServer'  = '#Optional parameter; Indicates that the printer has a built in web server; if a CustomURL is not supplied the URL is set to http://<ipaddress> (or https:// with UseHTTPSforIntWebSrv)'
        'UseHTTPSforIntWebSrv'  = '#Optional parameter; With HasInternalWebServer, uses https://<ipaddress> instead of http://<ipaddress>'
        'CustomURL'             = "#Optional parameter; Indicates that the printer's web server has a custom URL that needs to be used"
        'LandingZone'           = '#Optional parameter; The landing zone for the printer; requires CardAddress; leave blank for none'
        'CardAddress'           = '#Optional parameter; The card address for the landing zone: usually the printer IP, or the IP of the card reader'
        'RX'                    = '#Optional parameter; Prescription overlay: y, n (default) or s (selective, for plain-paper prescriptions)'
        'UseEpicFormat'         = '#Optional parameter; Converts the printer name to upper case and replaces spaces with hyphens'
        'AllowMixedCase'        = '#Optional parameter; Keeps the printer name in the case supplied instead of converting it to upper case'
        'IsTesting'             = '#Optional parameter; Causes the script to return the generated command line rather than execute it'
    }
 
    $ParameterSet = [System.Collections.Generic.List[string]]::new()
    $ParameterSet.Add('Printer')
    $ParameterSet.Add('IPAddress')
    $ParameterSet.Add($PortType)
    foreach ($Name in $OptionalParameter) {
        if (-not $ParameterSet.Contains($Name)) { $ParameterSet.Add($Name) }
    }
    if (-not $OptionalParameter) {
        Write-Verbose -Message 'No optional parameters selected'
    }
 
    if (-not $PSCmdlet.ShouldProcess($FilePath, 'Create sample bulk import file')) {
        return
    }
 
    # Same encoding either way, so Excel and Import-Csv read both versions the same
    # (Out-File in Windows PowerShell 5.1 writes UTF-16 by default)
    if ($IncludeComments) {
        $OutputHash = [ordered]@{}
        foreach ($Name in $ParameterSet) {
            $OutputHash[$Name] = $CommentsTable[$Name]
        }
        [pscustomobject]$OutputHash |
            Export-Csv -LiteralPath $FilePath -Delimiter $Delimiter -NoTypeInformation -Encoding UTF8
    }
    else {
        # The header row uses the chosen delimiter too (it was always a comma)
        $ParameterSet -join $Delimiter | Out-File -LiteralPath $FilePath -Encoding UTF8
    }
 
    Get-Item -LiteralPath $FilePath
}
 