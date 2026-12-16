Function Disable-OMPrinter {
    <#
    .SYNOPSIS
        Disables a printer in OMPlus
    .DESCRIPTION
        Uses dccdisable.exe to disable printers in OMPlus
    .EXAMPLE
        PS C:\> Enable-OMPrinter -Printer PRINTER01,PRINTER02

        Disables PRINTER01, and PRINTER02
    .PARAMETER Printer
        The list of printers to disable
    .PARAMETER IntervalInMS
        The delay between disabling printers to keep the CPU usage reasonably low.
        It can range from 100ms up to 10000ms, and is defaulted to 500ms.
    .PARAMETER ShowProgress
        A switch to show the progress of the command
    .INPUTS
        [string]
    .OUTPUTS
        [none]
    .NOTES

    #>
    [cmdletbinding()]
    param(
        [parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [Alias('PrinterName')]
        [string[]]$Printer,

        [parameter(ValueFromPipelineByPropertyName)]
        [ValidateRange(100,10000)]
        [int]$IntervalInMS = 500,

        [parameter(ValueFromPipelineByPropertyName)]
        [switch]$ShowProgress
    )

    begin {
        $ServerRole = Get-OMServerRole
        if ($ServerRole -notmatch 'MPS|BKP') {
            throw 'The server is not an OMPlus Master Print Server'
        }

        $PrinterList = Get-OMPrinterList -Filter *
        if ($ShowProgress) {
            $PrinterCount = $Printer.Count
            $CurrentCount = 0
        }
        $DCCdisable = [io.path]::combine( $env:OMHOME, 'bin', 'dccdisable.exe' )
    }

    process {
        foreach ($Name in $Printer) {
            # dccdisable is case-sensitive, so use the name as OMPlus stored it (exact names only, no wildcards)
            $Device = $PrinterList | Where-Object { $_ -eq $Name.Trim() } | Select-Object -First 1
            if (-not $Device) { $Device = $Name }   # not found: reported and skipped below
            if ($ShowProgress) {
                $CurrentCount ++
                $ProgSplat = @{
                    Activity        = 'Disabling {0}' -f $Device
                    status          = '{0} of {1}' -f $CurrentCounter, $PrinterCount
                    PercentComplete = [math]::Round( $CurrentCount/$PrinterCount * 100, [MidpointRounding]::AwayFromZero)
                }
                Write-Progress @ProgSplat
            }
            if ($Device -in $PrinterList) {
                $ProcSplat = @{
                    FilePath        = $DCCDisable
                    ArgumentList    = '-d {0}' -f $Device
                    Wait            = $true
                    WindowStyle     = 'Hidden'
                }
                Start-Process @ProcSplat -Verb RunAs
            }
            else {
                $Message = 'Printer: {0} is not a valid printer for this system; skipping' -f $Device
                Write-Warning -Message $Message
                continue
            }
            $Message = 'Pausing the loop for ({0}) milliseconds' -f $IntervalInMS
            Write-Verbose -Message $Message
            Start-Sleep -Milliseconds $IntervalInMS
        }
    }
}
