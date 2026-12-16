function Get-OMPlusLocation {
    <#
    .SYNOPSIS
        Retrieves the subnet information for a given printer name, either by prefix name or ip subnet
    .DESCRIPTION
        The script reads in the JSON file containing the names, subnets, and descriptions of given 
        printer subnet, and then returns the one matching the appropriate filter.
    .PARAMETER FilePath
        The path to the JSON file containing the subnet information. 
    .PARAMETER Subnet
        It filters the results by a given subnet.
    .PARAMETER Prefix
        If filters the results by a given prefix name.
    .PARAMETER UsePreciseMatching
        If specified, the Prefix parameter will use exact matching instead of wildcard matching.
        This is only applicable when filtering by Prefix, and helps when the prefixes are similar.
    .NOTES
        Only a single filter can be applied at a time.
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
    .EXAMPLE
        PS C:\> get-ompluslocation -FilePath c:\temp\SubNetLocations.json -prefix xx-100

        prefix subnets     description
        ------ -------     -----------
        XX-100 {10.99.100} Lab Site

        This example retrieves the subnet information for the prefix "xx-100" from the specified JSON file.
    .EXAMPLE
        PS C:\> get-ompluslocation -FilePath c:\temp\SubNetLocations.json -subnet 10.99.109
        prefix subnets                description
        ------ -------                -----------
        XX-109 {10.98.109, 10.99.109} Lab Site

        This example retrieves the subnet information for the subnet "10.99.109" from the specified JSON file.
    .EXAMPLE
        PS C:\> Get-OMPlusLocation -FilePath ..\Private\SubNetLocations.json -Prefix xx-10

        prefix subnets                description
        ------ -------                -----------
        XX-100 {10.99.100}            Lab Site
        XX-101 {10.99.101}            Lab Site
        XX-102 {10.99.102}            Lab Site
        XX-103 {10.98.103}            Lab Site
        XX-104 {10.98.104, 10.99.104} Lab Site
        XX-105 {10.98.105, 10.99.105} Lab Site
        XX-106 {10.98.106, 10.99.106} Lab Site
        XX-107 {10.98.107, 10.99.107} Lab Site
        XX-108 {10.98.108, 10.99.108} Lab Site
        XX-109 {10.98.109, 10.99.109} Lab Site
        
        This example retrieves all subnet information for prefixes that include "xx-10" from the specified JSON file.
    .EXAMPLE
        PS C:\> Get-OMPlusLocation -FilePath ..\Private\SubNetLocations.json -Prefix xx-10 -UsePreciseMatching

        This example retrieves the subnet information for the exact prefix "xx-10" from the specified JSON file, using precise matching.
        Because there is no exact match for "xx-10", no results are returned.
    #>
    
    [cmdletbinding()]
    param (
        [parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [ValidateScript({ Test-Path -Path $_ })]
        [string]$FilePath,

        [parameter(Mandatory, ValueFromPipelineByPropertyName, ParameterSetName = 'bySubnet')]
        [string]$Subnet,

        [parameter(Mandatory, ValueFromPipelineByPropertyName, ParameterSetName = 'byPrefix')]
        [string]$Prefix,

        [parameter(ValueFromPipelineByPropertyName, ParameterSetName = 'byPrefix')]
        [switch]$UsePreciseMatching
    )

    begin {
        $FilePath = $PSCmdlet.GetResolvedProviderPathFromPSPath($FilePath, [ref]$null)
        $Subnets = Get-Content -Path $FilePath -raw | ConvertFrom-Json
    }

    process {
        switch ($PSCmdlet.ParameterSetName) {
            'bySubnet' {
                $Subnets | Where-Object Subnets -Contains $Subnet
            }
            'byPrefix' {
                if ($PSBoundParameters.ContainsKey('UsePreciseMatching')) {
                    $Subnets | Where-Object Prefix -EQ $Prefix
                }
                else {
                    $Subnets | Where-Object Prefix -Like "*$Prefix*"
                }
            }
        }
    }
}