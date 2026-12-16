function Get-OMDriverNames {
    <#
    .SYNOPSIS
        Returns the list of valid drivers for OMPlus
    .DESCRIPTION
        Reads OM_EPS_WIN_Queues.csv and returns one ordered hashtable of the valid OMPlus drivers.
        Quoted values, including values with commas in them, are supported.  If a driver is listed twice,
        the first entry is kept and a warning is shown.  Lines with no driver name are skipped.
    .EXAMPLE
        PS C:\> Get-OMDriverNames
        Name                           Value
        ----                           -----
        DellOPDPCL5                    Dell Open Print Driver (PCL 5)
        HPUPD5                         HP Universal Printing PCL 5
        HPUPD6                         HP Universal Printing PCL 6
        LexUPDv2                       Lexmark Universal v2
        HPUPDPS7                       HP Universal Printing PS (v7.0.0)
    
    .EXAMPLE
        PS C:\> Get-OMDriverNames -GetTimeStamp
        The timestamp on the list is 3/26/2024 8:10:34 PM +00:00

        Name                           Value
        ----                           -----
        DellOPDPCL5                    Dell Open Print Driver (PCL 5)
        HPUPD5                         HP Universal Printing PCL 5
        HPUPD6                         HP Universal Printing PCL 6
        LexUPDv2                       Lexmark Universal v2
        HPUPDPS7                       HP Universal Printing PS (v7.0.0)
    .EXAMPLE 
        PS C:\> Get-OMDriverNames -Sorted 
        Name                           Value
        ----                           -----
        DellOPDPCL5                    Dell Open Print Driver (PCL 5)
        HPUPD5                         HP Universal Printing PCL 5
        HPUPD6                         HP Universal Printing PCL 6
        HPUPDPS7                       HP Universal Printing PS (v7.0.0)
        LexUPDv2                       Lexmark Universal v2
    .EXAMPLE 
        PS C:\> Get-OMDriverNames -Sorted -GetTimeStamp
        The timestamp on the list is 3/26/2024 8:10:34 PM +00:00

        Name                           Value
        ----                           -----
        DellOPDPCL5                    Dell Open Print Driver (PCL 5)
        HPUPD5                         HP Universal Printing PCL 5
        HPUPD6                         HP Universal Printing PCL 6
        HPUPDPS7                       HP Universal Printing PS (v7.0.0)
        LexUPDv2                       Lexmark Universal v2
    .PARAMETER Sorted
        This causes the script to sort the drivernames by name
    .PARAMETER GetTimeStamp
        Also shows the timestamp of the list.  It goes to the information stream, so it is never part of
        the output.  Shows a warning if the file has no timestamp line.
    
    .INPUTS
        [none]
    .OUTPUTS
        [System.Collections.Specialized.OrderedDictionary]
    .NOTES
        Retrieves the list of drivernames from the system.  The name is the configuration used
        in the eps_map, and the value is the actual Windows driver used on the Transform servers.
        This function does not work on the Secondary MPS server; it only works on the Primary MPS
        or the Transform servers.  It throws on any other server, or if the file is missing.
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    param(
        [parameter(ValueFromPipelineByPropertyName)]
        [switch]$Sorted,

        [parameter(ValueFromPipelineByPropertyName)]
        [switch]$GetTimeStamp 
    )

    $ServerRole = Get-OMServerRole
    switch ($ServerRole) {
        'MPS'   { $OMQueueCSVPath = [System.IO.Path]::Combine($env:OMHOME, 'system', 'OM_EPS_WIN_Queues.csv') }
        'TRN'   { $OMQueueCSVPath = [System.IO.Path]::Combine($env:OMHOME, 'constants', 'OM_EPS_WIN_Queues.csv') }
        'BKP'   { throw 'On the secondary MPS server, the driver list is not available' }
        default { throw 'Not on an OMPlus server' }
    }

    if (-not (Test-Path -LiteralPath $OMQueueCSVPath -PathType Leaf)) {
        throw ('The driver list was not found at {0}' -f $OMQueueCSVPath)
    }
    $Contents = @(Get-Content -LiteralPath $OMQueueCSVPath -ErrorAction Stop)

    if ($GetTimeStamp) {
        # The timestamp is a line holding only a Unix time in seconds
        $UnixTimeStamp = $Contents | Where-Object { $_ -match '^\s*\d+\s*$' } | Select-Object -First 1
        if ($UnixTimeStamp) {
            $TimeStamp = [DateTimeOffset]::FromUnixTimeSeconds([long]$UnixTimeStamp)
            # Information stream, so the output is only ever the hashtable
            Write-Information -MessageData ('The timestamp on the list is {0}' -f $TimeStamp.ToString()) -InformationAction Continue
        }
        else {
            Write-Warning -Message ('No timestamp line was found in {0}' -f $OMQueueCSVPath)
        }
    }

    $Drivers = [ordered]@{}
    foreach ($Line in $Contents) {
        if ($Line -notmatch ',') { continue }

        # One line at a time, so an unbalanced quote cannot swallow the lines after it
        $Row  = $Line | ConvertFrom-Csv -Header 'Name', 'Driver'
        $Name = "$($Row.Name)".Trim()
        if (-not $Name) {
            Write-Verbose -Message ('Skipping a line with no driver name: {0}' -f $Line)
            continue
        }
        if ($Drivers.Contains($Name)) {
            Write-Warning -Message ('Driver {0} is listed more than once in {1}; keeping the first entry' -f $Name, $OMQueueCSVPath)
            continue
        }
        $Drivers.Add($Name, "$($Row.Driver)".Trim())
    }

    if ($Sorted) {
        $SortedDrivers = [ordered]@{}
        foreach ($Name in ($Drivers.Keys | Sort-Object)) { $SortedDrivers.Add($Name, $Drivers[$Name]) }
        $Drivers = $SortedDrivers
    }
    $Drivers
}
