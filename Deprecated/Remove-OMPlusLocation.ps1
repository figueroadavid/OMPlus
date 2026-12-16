function Remove-OMPlusLocation {
    <#
    .SYNOPSIS
        Removes a given subnet location from the supplied JSON file
    .DESCRIPTION
        The script takes the file path to a JSON file containing subnet locations and removes the entry
        that matches either the specified subnet or prefix.
    .PARAMETER FilePath
        The path to the JSON file containing the subnet information.
    .PARAMETER Subnet
        The subnet to be removed from the JSON file.
    .PARAMETER Prefix
        The prefix to be removed from the JSON file.
    .NOTES
        If a particular subnet is part of a larger list of subnets under a single prefix, only that subnet
        will be removed, and the rest will remain intact. 
        If the prefix is specified, the entire entry for that prefix will be removed.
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
            
        The script creates a backup of the original JSON file before making any changes, and if the backup fails, 
        the operation is aborted to prevent data loss. 
        If the script can't update the file, the operation is aborted, and the original file remains unchanged.
    .EXAMPLE
        PS C:\> Remove-OMPlusLocation -FilePath c:\temp\SubNetLocations.json -Subnet 10.99.104 -Verbose
        VERBOSE: Performing the operation "Remove-OMPlusLocation" on target "Removed subnet '10.99.104' from location 'XX-104'.".
        VERBOSE: Backup of the original file created at c:\temp\SubNetLocations.json.20251223091646.bak
        VERBOSE: Successfully updated the JSON file at c:\temp\SubNetLocations.json
    .EXAMPLE
        PS C:\> Remove-OMPlusLocation -FilePath c:\temp\SubNetLocations.json -Subnet 10.98.104 -Verbose
        VERBOSE: Performing the operation "Remove-OMPlusLocation" on target "Removed entire location 'XX-104' as it only contained the subnet '10.98.104'.".
        VERBOSE: Backup of the original file created at c:\temp\SubNetLocations.json.20251223091827.bak
        VERBOSE: Successfully updated the JSON file at c:\temp\SubNetLocations.json
    .EXAMPLE
        PS C:\> Remove-OmplusLocation -FilePath c:\temp\SubNetLocations.json -Prefix XX-103 -Verbose   
        VERBOSE: Removed location with prefix 'XX-103' from the file.
        VERBOSE: Performing the operation "Remove-OMPlusLocation" on target "Removed entire location for prefix 'XX-103'.".
        VERBOSE: Backup of the original file created at c:\temp\SubNetLocations.json.20251223091935.bak
        VERBOSE: Successfully updated the JSON file at c:\temp\SubNetLocations.json
    .EXAMPLE
        PS C:\> Remove-OMPlusLocation -FilePath c:\temp\SubNetLocations.json -Prefix ZZ-99 -Verbose
        The specified prefix 'ZZ-99' was not found in the file.
        At C:\Temp\Remove-OMPlusLocation.ps1:98 char:21
        + ...             throw "The specified prefix '$Prefix' was not found in th ...
        +                 ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
            + CategoryInfo          : OperationStopped: (The specified p...nd in the file.:String) [], RuntimeException
            + FullyQualifiedErrorId : The specified prefix 'ZZ-99' was not found in the file.
    .EXAMPLE
        PS C:\> Remove-OMPlusLocation -FilePath c:\temp\SubNetLocations.json -Subnet 10.97.200 -Verbose
        The specified subnet '10.97.200' was not found in the file.
        At C:\Temp\Remove-OMPlusLocation.ps1:64 char:21
        + ...             throw "The specified subnet '$Subnet' was not found in t ...
        +                 ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
            + CategoryInfo          : OperationStopped: (The specified s...nd in the file.:String) [], RuntimeException
            + FullyQualifiedErrorId : The specified subnet '10.97.200' was not found in the file.
    #>
    [cmdletbinding(SupportsShouldProcess)]
    param (
        [parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [ValidateScript({ Test-Path -Path $_ })]
        [string]$FilePath,

        [parameter(Mandatory, ValueFromPipelineByPropertyName, ParameterSetName = 'bySubnet')]
        [string]$Subnet,

        [parameter(Mandatory, ValueFromPipelineByPropertyName, ParameterSetName = 'byPrefix')]
        [string]$Prefix
    )

    begin {
        $FilePath = $PSCmdlet.GetResolvedProviderPathFromPSPath($FilePath, [ref]$null)
        $Subnets = Get-Content -Path $FilePath -raw | ConvertFrom-Json
    }

    process {
        switch ($PSCmdlet.ParameterSetName) {
            'bySubnet' {
                $Location = $Subnets | Where-Object Subnets -Contains $Subnet
                if (!$Location) {
                    throw "The specified subnet '$Subnet' was not found in the file."
                }

                if ($Location.Subnets.Count -gt 1) {
                    $NewLocation = $Location.PSObject.Copy()
                    $NewSubnet = $Location.Subnets | Where-Object { $_ -notmatch $Subnet }
                    if ($NewSubnet.Count -gt 1) {
                        $NewSubnet = $NewSubnet | Sort-Object
                    }
                    else {
                        $NewSubnet = @($NewSubnet)
                    }
                    $NewLocation.Subnets = @($NewSubnet)
                    $Subnets = $Subnets | Where-Object Subnets -NotContains $subnet
                    $Subnets += $NewLocation
                }   
                else {
                    $subnets = $Subnets | Where-Object Subnets -NotContains $Subnet 
                }
                $return = $Subnets
            }
            'byPrefix' {
                $Location = $Subnets | Where-Object Prefix -EQ $Prefix
                if (!$Location) {
                    throw "The specified prefix '$Prefix' was not found in the file."
                }
                else {
                    $return = $Subnets | Where-Object Prefix -NE $Prefix
                    Write-Verbose "Removed location with prefix '$Prefix' from the file."
                }
                
            }
        }
    }

    end {
        switch ($PSCmdlet.ParameterSetName) {
            'bySubnet' {
                if ($Location.Subnets.Count -gt 1) {
                    $Message = "Removed subnet '$Subnet' from location '$($Location.Prefix)'."
                }
                else {
                    $Message = "Removed entire location '$($Location.Prefix)' as it only contained the subnet '$Subnet'."
                }
            }
            'byPrefix' {
                $Message = "Removed entire location for prefix '$Prefix'."
            }
        }
        if ($PSCmdlet.ShouldProcess($Message)) {
            try {
                $backupPath = '{0}.{1}.bak' -f $FilePath, [datetime]::Now.ToString("yyyyMMddHHmmss")
                Copy-Item -Path $FilePath -Destination $backupPath -ErrorAction Stop
                Write-Verbose "Backup of the original file created at $backupPath"
            }
            catch {
                Write-Warning "Failed to create a backup of the original file. Aborting operation."
                return 
            }

            try {
                $return | Sort-Object -Property Prefix | ConvertTo-Json -Depth 3 | 
                Set-Content -Path $FilePath -ErrorAction Stop
                Write-Verbose "Successfully updated the JSON file at $FilePath"
            }
            catch {
                Write-Warning "Failed to update the JSON file, no changes made"
            }
        }
    }
}