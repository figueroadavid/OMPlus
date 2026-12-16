function Add-OMPlusLocation {
    <#
    .SYNOPSIS
        Removes a subnet or an entire location from a JSON file used by OMPlus.
    .DESCRIPTION
        This script removes a specified subnet from a location in a JSON file. If the location contains only the specified subnet, the entire location is removed.
        The script supports two modes of operation: removing by subnet or by prefix.
    .PARAMETER FilePath
        The path to the JSON file containing subnet locations.
    .PARAMETER Subnet
        The subnet(s) to be added to the entry.  If multiple subnets are provided, only the first one is used to derive the 
        location prefix.  All of the subnets are added as an array to the location.
    .PARAMETER AlphaPrefix
        The alpha prefix of the location where the subnet resides.  The rest of the prefix name is derived from the subnet.
        No validation is done to ensure the AlphaPrefix is valid.
    .PARAMETER IsWireless
        A switch indicating whether the location is for a wireless printer.  If set, '-W' is appended to the AlphaPrefix.
    .PARAMETER Use2Octets
        A switch indicating whether to use two octets from the subnet to derive the prefix instead of one.
        This is very rare, but could be used in special cases.
    .PARAMETER Description
        The script adds a new location to the JSON file provided with FilePath. The prefix is derived from the AlphaPrefix
        and the last octet of the subnet, inserting a -W if the IsWireless switch is set.
    .NOTES
        The script creates a backup of the original JSON file before making any changes, and if the backup fails,
        It also aborts if the subnet or prefix to be added already exists in the file.
        The provided subnets are added as an array to the location, and are confirmed to be in the correct format, 
        along with each octet being between 0 and 255.  It does not validate whether the derived prefix is valid.
        The format of the JSON file is as follows:
        [
            {
                "Prefix": "XX-100",
                "Subnets": [ "10.99.100" ],
                "Description": "Lab Site"
            },
            {
                "Prefix": "XX-109",
                "Subnets": [ "10.98.109", "10.99.109" ],
                "Description": "Lab Site"
            }
        ]
        The script ensures that no duplicate subnets or prefixes are added to the JSON file. 
        However, the script is designed to only add locations by the last prefix of the provided subnet. 
    .EXAMPLE
        PS C:\> Add-OMPlusLocation -FilePath c:\temp\SubNetLocations.json -Subnet 10.256.97 -AlphaPrefix DRF -Verbose -Description "David's Test location 0"
        Add-OMPlusLocation : Cannot validate argument on parameter 'Subnet'. Each octet in the subnet 10.256.97 must be between 0 and 255.
        At line:1 char:67
        + ... tion -FilePath c:\temp\SubNetLocations.json -Subnet 10.256.97 -AlphaP ...
        +                                                         ~~~~~~~~~
            + CategoryInfo          : InvalidData: (:) [Add-OMPlusLocation], ParameterBindingValidationException
            + FullyQualifiedErrorId : ParameterArgumentValidationError,Add-OMPlusLocation

        This example demonstrates the validation of the subnet parameter, where an invalid subnet with an octet greater than 255 is provided.
    .EXAMPLE 
        PS C:\> Add-OMPlusLocation -FilePath c:\temp\SubNetLocations.json -Subnet 10.255.94,10.255.95 -AlphaPrefix DRF -Verbose -Description "David's Test location 3"            
        VERBOSE: Backup of the original file created at c:\temp\SubNetLocations.json.20251223111011.bak
        VERBOSE: Performing the operation "Add-OMPlusLocation" on target "Updating JSON file at c:\temp\SubNetLocations.json".
        VERBOSE: Successfully updated the JSON file at c:\temp\SubNetLocations.json
        PS C:\> Get-OMPlusLocation -FilePath c:\temp\SubNetLocations.json -Prefix drf-94

        Prefix Description             Subnets
        ------ -----------             -------
        DRF-94 David's Test location 3 {10.255.94, 10.255.95}

        This example adds a new location with multiple subnets and retrieves it to verify the addition.
    .EXAMPLE
        PS C:\temp> Add-OMPlusLocation -FilePath c:\temp\SubNetLocations.json -Subnet 10.255.95 -AlphaPrefix DRF -Verbose -Description "David's Test location 2"          
        The subnet '10.255.95' already exists in the file. No changes made.
        At C:\Temp\Add-OMPlusLocation.ps1:95 char:13
        +    throw "The subnet '$Subnet' already exists in the file. N ...
        +                ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
            + CategoryInfo          : OperationStopped: (The subnet '10....o changes made.:String) [], RuntimeException
            + FullyQualifiedErrorId : The subnet '10.255.95' already exists in the file. No changes made.

        This example demonstrates the prevention of adding a duplicate subnet to the JSON file.
    .EXAMPLE 
        PS C:\> Add-OMPlusLocation -FilePath c:\temp\SubNetLocations.json -Subnet 10.255.94,10.255.93 -AlphaPrefix DRF -Verbose -Description "David's Test location 4" -IsWireless                      
            VERBOSE: Backup of the original file created at c:\temp\SubNetLocations.json.20251223110823.bak
            VERBOSE: Performing the operation "Add-OMPlusLocation" on target "Updating JSON file at c:\temp\SubNetLocations.json".
            VERBOSE: Successfully updated the JSON file at c:\temp\SubNetLocations.json
        PS C:\> Get-OMPlusLocation -FilePath c:\temp\SubNetLocations.json -Prefix drf-W-94    

        Prefix   Description             Subnets
        ------   -----------             -------
        DRF-W-94 David's Test location 4 {10.255.94, 10.255.93}

        This example adds a new wireless location with multiple subnets and retrieves it to verify the addition.
    .EXAMPLE
        PS C:\> Add-OMPlusLocation -FilePath c:\temp\SubNetLocations.json -Subnet 10.255.92,10.255.91,10.255.90 -AlphaPrefix DRF -Verbose -Description "David's Test location 5" -IsWireless -Use2Octets 
        VERBOSE: Backup of the original file created at c:\temp\SubNetLocations.json.20251223105830.bak
        VERBOSE: Performing the operation "Add-OMPlusLocation" on target "Updating JSON file at c:\temp\SubNetLocations.json".
        VERBOSE: Successfully updated the JSON file at c:\temp\SubNetLocations.json
        PS C:\temp> get-ompluslocation -FilePath c:\temp\SubNetLocations.json -Prefix drf-W-92
        PS C:\temp> get-ompluslocation -FilePath c:\temp\SubNetLocations.json -Prefix drf-W-255-92 

        Prefix       Description             Subnets
        ------       -----------             -------
        DRF-W-255-92 David's Test location 5 {10.255.92, 10.255.91, 10.255.90}

        This example adds a new wireless location using two octets from the subnet to derive the prefix, and retrieves it to verify the addition.

    .EXAMPLE
        PS C:\temp> Add-OMPlusLocation -FilePath c:\temp\SubNetLocations.json -Subnet 10.255 -AlphaPrefix DRF -Verbose -Description "David's Test location 6"   
        Add-OMPlusLocation : Cannot validate argument on parameter 'Subnet'. Subnet must be in the format 'X.X.X' where X is 0-255.
        At line:1 char:67
        + ... ocation -FilePath c:\temp\SubNetLocations.json -Subnet 10.255 -AlphaP ...
        +                                                            ~~~~~~
            + CategoryInfo          : InvalidData: (:) [Add-OMPlusLocation], ParameterBindingValidationException
            + FullyQualifiedErrorId : ParameterArgumentValidationError,Add-OMPlusLocation

        This example demonstrates the validation of the subnet parameter, where an invalid subnet format is provided (only 2 octets instead of 3).
    .EXAMPLE
        PS C:\Temp> Add-OMPlusLocation -FilePath c:\temp\SubNetLocations.json -Subnet 10.255.255.255 -AlphaPrefix DRF -Verbose -Description "David's Test location 7"
        Add-OMPlusLocation : Cannot validate argument on parameter 'Subnet'. Subnet must be in the format 'X.X.X' where X is 0-255.
        At line:1 char:67
        + ... -FilePath c:\temp\SubNetLocations.json -Subnet 10.255.255.255 -AlphaP ...
        +                                                    ~~~~~~~~~~~~~~
            + CategoryInfo          : InvalidData: (:) [Add-OMPlusLocation], ParameterBindingValidationException
            + FullyQualifiedErrorId : ParameterArgumentValidationError,Add-OMPlusLocation

        This example demonstrates the validation of the subnet parameter, where an invalid subnet format is provided (4 octets instead of 3).
    #>
    [cmdletbinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [ValidateScript({ Test-Path -Path $_ })]
        [string]$FilePath,

        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [ValidateScript( {
                $MyMatches = $_ -match '^(?<first>\d{1,3})\.(?<second>\d{1,3})\.(?<third>\d{1,3})$'
                if ($MyMatches) {
                    foreach ($key in 'first', 'second', 'third') {
                        if ([int]$Matches[$key] -lt 0 -or [int]$Matches[$key] -gt 255) {
                            throw "Each octet in the subnet $_ must be between 0 and 255."
                        }
                    }
                    $true
                }
                else {
                    throw "Subnet must be in the format 'X.X.X' where X is 0-255." 
                }
            })]
        [string[]]$Subnet,

        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [string]$AlphaPrefix,

        [Parameter(Mandatory)]
        [string]$Description,

        [parameter(ValueFromPipelineByPropertyName)]
        [switch]$IsWireless,

        [parameter(ValueFromPipelineByPropertyName)]
        [switch]$use2Octets
    )

    begin {
        $FilePath = $PSCmdlet.GetResolvedProviderPathFromPSPath($FilePath, [ref]$null)
        $Subnets = Get-Content -Path $FilePath -raw | ConvertFrom-Json
        if ($subnets.subnets -contains $Subnet) {
            throw "The subnet '$Subnet' already exists in the file. No changes made."
        }
    }

    process {
        if ($IsWireless) {
            $Prefix = "$AlphaPrefix-W"
        }
        else {
            $Prefix = "$AlphaPrefix"
        }
        
        if ($use2Octets) {
            $LastOctet = ($Subnet[0] -split '\.')[1..2] -join '-'
        }
        else {
            $LastOctet = ($Subnet[0] -split '\.')[2]
        }
        $Prefix = "$Prefix-$LastOctet"

        if ($Subnets.Prefix -contains $Prefix) {
            throw "The location with prefix '$Prefix' already exists in the file. No changes made."
        }
        else {
            if ($Subnet.Count -eq 1) {
                $Subnet = @($Subnet)
            }
            $NewLocation = [PSCustomObject]@{
                Prefix      = $Prefix
                Description = $Description
                Subnets     = $Subnet
            }
            $Subnets += $NewLocation
        }
    }

    end {
        try {
            $BackupPath = "$FilePath.$([datetime]::Now.ToString('yyyyMMddHHmmss')).bak"
            Copy-Item -Path $FilePath -Destination $BackupPath -Force -ErrorAction Stop
            Write-Verbose "Backup of the original file created at $BackupPath"
        }
        catch {
            throw "Failed to create backup: $_; aborting operation."
        }
        # Save the updated JSON back to the file
        try {
            if ($PSCmdlet.ShouldProcess("Updating JSON file at $FilePath. adding new location with prefix '$Prefix'.")) {
                $Subnets | Sort-Object -Property Prefix | ConvertTo-Json -Depth 3 | 
                Set-Content -Path $FilePath -Force -ErrorAction Stop
                Write-Verbose "Successfully updated the JSON file at $FilePath"
            }
        }
        catch {
            throw "Failed to save updated JSON: $_; aborting operation."
        }
    }
}