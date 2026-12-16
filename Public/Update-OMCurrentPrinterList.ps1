function Update-OMCurrentPrinterList {
    <#
    .SYNOPSIS
        Updates the current list of OMPlus printers with their configurations.
    .DESCRIPTION
        The script gets the current list of printers from the printers directory, 
        retrieves their properties using Get-OMPrinterConfiguration, and updates the $Script:CurrentOMPrinterList variable.
    .EXAMPLE
        PS C:\> Update-OMCurrentPrinterList -verbose 
        VERBOSE: Updating the current OMPlus printer list from eps_map file
    .PARAMETER ShowProgress 
        A switch to show progress while updating the printer list.
    .PARAMETER ShowProgressThreshold
        The number of printers above which a progress bar is shown. Default is 50.
    .INPUTS
        [int]
    .OUTPUTS
        [pscustomobject], one per printer (the same list that is stored in $Script:CurrentOMPrinterList)
    .NOTES
        This function is used to refresh the internal printer list used by other functions in the module.
    #>

    [cmdletbinding()]
    param(
        [parameter()]
        [switch]$ShowProgress,

        [parameter(ValueFromPipelineByPropertyName)]
        [int]$ShowProgressThreshold = 50
    )

    $AllPrinters = Get-OMPrinterList -Filter *
    if ($ShowProgress -and $AllPrinters.Count -gt $ShowProgressThreshold) {
        Write-Verbose -Message ('Updating the current OMPlus printer list from eps_map file with progress bar')
        $CurrentCount = 0
        $TotalCount = $AllPrinters.Count
        
        $OMPrinterList = foreach ($printer in $AllPrinters) {
            $CurrentCount++
            $ProgSplat = @{
                Activity        = 'Updating printer configurations list'
                Status          = '{0} of {1}' -f $CurrentCount, $TotalCount
                PercentComplete = [math]::Round( $CurrentCount / $TotalCount * 100, [MidpointRounding]::AwayFromZero)
            }
            if ($CurrentCount % 10 -eq 0) { 
                Write-Progress @ProgSplat
            }
            Get-OMPrinterConfiguration -Printer $printer -Property * 
        }
    }
    else {
        Write-Verbose -Message ('Updating the current OMPlus printer list from eps_map file') -Verbose
        $OMPrinterList = foreach ($printer in $AllPrinters) {
            Get-OMPrinterConfiguration -Printer $printer -Property * 
        }
    }

    $Script:CurrentOMPrinterList = $OMPrinterList
    return $OMPrinterList
}