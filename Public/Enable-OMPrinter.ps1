Function Enable-OMPrinter {
    <#
    .SYNOPSIS
        Enables a previously disabled printer in OMPlus
    .DESCRIPTION
        Uses dccenable.exe to enable a previously disable printer in OMPlus
    .EXAMPLE
        PS C:\> Enable-OMPrinter -Printer PRINTER01

        Enables PRINTER01
    .PARAMETER Printer
        The list of printers to enable
    .PARAMETER IntervalInMS
        The delay between enabling printers to keep the CPU usage reasonably low.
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
            throw 'The server is not on OMPlus Master Print Server'
        }

        $PrinterList = Get-OMPrinterList
        if ($ShowProgress) {
            $PrinterCount = $Printer.Count
            $CurrentCount = 0
        }
        $DCCEnable = [io.path]::combine( $env:OMHOME, 'bin','dccenable.exe' )
    }

    process {
        foreach ($Device in $Printer) {
            if ($ShowProgress) {
                $CurrentCount ++
                $ProgSplat = @{
                    Activity        = 'Enabling {0}' -f $Device
                    status          = '{0} of {1}' -f $CurrentCounter, $PrinterCount
                    PercentComplete = [math]::Round( $CurrentCount/$PrinterCount * 100, [MidpointRounding]::AwayFromZero)
                }
                Write-Progress @ProgSplat
            }
            if ($Device -in $PrinterList) {
                $ProcSplat = @{
                    FilePath        = $DCCEnable
                    ArgumentList    = '-d {0}' -f $Device
                    Wait            = $true
                    WindowStyle     = 'Hidden'
                }
                Start-Process @ProcSplat -Verb RunAs
            }
            else {
                $Message = 'Printer: {0} is not a valid printer for this system; skipping' -f $Printer
                Write-Warning -Message $Message
                continue
            }
            $Message = 'Pausing the loop for ({0}) milliseconds' -f $IntervalInMS
            Write-Verbose -Message $Message
            Start-Sleep -Milliseconds $IntervalInMS
        }
    }
}
