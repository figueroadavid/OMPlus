Function Get-OMTypeTable {
    <#
    .SYNOPSIS
        Retrieves the configuration type information from the types.conf XML file
    .DESCRIPTION
        Retrieves the configuration type information from the types.conf XML file for either
        Trays, Paper Size, or Media Type.  The names and ID numbers are retrieved from the XML file.
        If a specified driver does not exist in types.conf, then no information is returned.
        If an invalid driver name is attemped, then an error is thrown.
    .EXAMPLE
        PS C:\> Get-OMTypeTable -DriverName DellMulti -Display Trays
        TrayName                                               TrayID
        --------                                               ------
        Auto Select                                                15
        Manual Tray                                               257
        Tray 1                                                    259
        Tray 2                                                    260
        Tray 3                                                    261
        Tray 4                                                    262
        Tray 5                                                    263
    .EXAMPLE
        PS C:\> Get-OMTypeTable -DriverName DellMulti -Display PaperSizes
        PaperSizeName                                     PaperSizeID
        -------------                                     -----------
        A3                                                          8
        A4                                                          9
        A5                                                         11
        B4 (JIS)                                                   12
        B5 (JIS)                                                   13
        B6 (JIS)                                                   88
        11x17                                                      17
        Executive                                                   7
        Folio                                                      14
        Legal                                                       5
        Letter                                                      1
        Oficio                                                    265
        Statement                                                   6
        Envelope B5                                                34
        Envelope C4                                                30
        Envelope C5                                                28
        Envelope C6                                                31
        Envelope #9                                                19
        Envelope #10                                               20
        Envelope DL                                                27
        Envelope Monarch                                           37
        Postcard                                                  257
    .EXAMPLE
        PS C:\> Get-OMTypeTable -DriverName DellMulti -Display PaperSizes -SortBy ID
        PaperSizeName                                     PaperSizeID
        -------------                                     -----------
        Letter                                                      1
        Legal                                                       5
        Statement                                                   6
        Executive                                                   7
        A3                                                          8
        A4                                                          9
        A5                                                         11
        B4 (JIS)                                                   12
        B5 (JIS)                                                   13
        Folio                                                      14
        11x17                                                      17
        Envelope #9                                                19
        Envelope #10                                               20
        Envelope DL                                                27
        Envelope C5                                                28
        Envelope C4                                                30
        Envelope C6                                                31
        Envelope B5                                                34
        Envelope Monarch                                           37
        B6 (JIS)                                                   88
        Postcard                                                  257
        Oficio                                                    265
    .EXAMPLE
        PS C:\> Get-OMTypeTable -DriverName DellMulti -Display MediaTypes -SortBy ID
        MediaTypeName                                     MediaTypeID
        -------------                                     -----------
        Auto Select                                               256
        Plain                                                     257
        Recycled                                                  258
        Bond                                                      259
        Envelope                                                  260
        Letterhead                                                261
        Prgetprinted                                                262
        Prepunched                                                263
        Color                                                     264
        Glossy                                                    265
    .INPUTS
        [string]
    .OUTPUTS
        [Array]
    .NOTES
        The module loads the type.conf table into memory, and this function queries
        the XML to output the desired type.  The driver names are case-sensitive because
        they are used in XPath queries.  The function pre-populates driver names using
        powershell functions in order to help guarantee the driver name is spelled correctly.
 
        Some drivers such as the Zebra drivers do not have configurations in the types.conf file
        so nothing is returned for those.
    .PARAMETER DriverType
        This is the name of the driver configuration as defined in OMPlus.  The function reads
        the types.conf file which is an XML file.  So, the drivername provided is case-sensitive.
    .PARAMETER Display
        This determines which dataset should be returned:
            * Trays
            * Paper Sizes
            * Media Types
    .PARAMETER SortBy
        This determines if the returned data should be sorted by the name or the ID
 
    #>
    [CmdletBinding()]
    param(
        # Alias DriverName: the help examples use -DriverName
        [Parameter(Mandatory)]
        [Alias('DriverName')]
        [ValidateNotNullOrEmpty()]
        [string]$DriverType,
 
        # Alias DisplayType: New-OMEPR and its argument completers call -DisplayType
        [Parameter()]
        [Alias('DisplayType')]
        [ValidateSet('Trays', 'PaperSizes', 'MediaTypes')]
        [string]$Display = 'Trays',
 
        [Parameter()]
        [ValidateSet('Name', 'ID')]
        [string]$SortBy = 'Name'
    )
 
    # throw (not a warning and return): an empty result would look like "this driver has no trays",
    # and callers such as New-OMEPR would quietly write empty fields
    $ServerRole = Get-OMServerRole
    switch ($ServerRole) {
        'MPS' {
            $TypesConfPath = [System.IO.Path]::Combine($env:OMHOME, 'system', 'types.conf')
        }
        'TRN' {
            throw 'On Transform server, the types.conf list is not available'
        }
        'BKP' {
            throw 'On the secondary MPS server, this list is not available'
        }
        default {
            throw 'Not on an OMPlus server'
        }
    }
 
    $DriverNames = @((Get-OMDriverNames).Keys)
    # An invalid driver is an error (as the help says); a valid driver with no types.conf entry is not
    if ($DriverNames -notcontains $DriverType) {
        throw ('The supplied DriverType is not valid.  The available drivers are:{0}{1}' -f
            [Environment]::NewLine, (($DriverNames | Sort-Object) -join [Environment]::NewLine))
    }
 
    # Select-Xml -Xml expects a loaded XML document; a file path goes to -Path
    $DriversWithConfigInformation = @(Select-Xml -Path $TypesConfPath -XPath '/OMPLUS/PTYPE' |
        ForEach-Object { $_.Node.name })
 
    # XPath is case-sensitive, so use the exact spelling from types.conf. A case-insensitive check alone
    # would pass 'lexupdv2' and then silently return nothing.
    $ExactName = $DriversWithConfigInformation | Where-Object { $_ -eq $DriverType } | Select-Object -First 1
    if (-not $ExactName) {
        Write-Warning -Message 'DriverType is in the list of driver types recognized by the system, however there is no configuration information for it.  This is typical for printers like the Zebra models'
        return
    }
    if ($ExactName -cne $DriverType) {
        Write-Verbose -Message ('Using the types.conf spelling "{0}" for "{1}"' -f $ExactName, $DriverType)
    }
    Write-Verbose -Message 'DriverType is in the list of driver types recognized by the system'
 
    # Element path, name property and ID property for each dataset
    $Definition = switch ($Display) {
        'Trays'      { @{ Path = 'TRAYS/TRAY';  Name = 'TrayName';      ID = 'TrayID' } }
        'PaperSizes' { @{ Path = 'PSIZE/PAPER'; Name = 'PaperSizeName'; ID = 'PaperSizeID' } }
        'MediaTypes' { @{ Path = 'MTYPE/MEDIA'; Name = 'MediaTypeName'; ID = 'MediaTypeID' } }
    }
    # Single '/' between the driver and the element path (a doubled '//' searches all descendants)
    $XPath    = '/OMPLUS/PTYPE[@name="{0}"]/{1}' -f $ExactName, $Definition.Path
    $SortType = if ($SortBy -eq 'ID') { $Definition.ID } else { $Definition.Name }
 
    Select-Xml -Path $TypesConfPath -XPath $XPath |
        ForEach-Object {
            $Node = $_.Node
            $Id   = 0
            if (-not [int]::TryParse($Node.id, [ref]$Id)) {
                Write-Warning -Message ('Skipping "{0}": its id "{1}" is not a number' -f $Node.'#text', $Node.id)
                return   # inside ForEach-Object: skips this item only
            }
            [pscustomobject]@{
                $Definition.Name = ([string]$Node.'#text').Trim()
                $Definition.ID   = $Id
            }
        } |
        Sort-Object -Property $SortType
}
 
