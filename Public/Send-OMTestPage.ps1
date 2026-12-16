function Send-OMTestPage {
    <#
        .SYNOPSIS
        Script to send a test page to a specified printer
        
        .DESCRIPTION
        Script sends the configuration file to the specified printer to generate a test page
        
        .PARAMETER Printer
        The name of the printer(s) to send test pages.
        
        .EXAMPLE
        PS C:\> Send-OMTestPage -Printer 'Printer1', 'Printer2'

        Sends a test page to two printers, and returns one result object per printer.

        .EXAMPLE
        PS C:\> Get-OMPrinterList -Filter 'LAB-9-*' | Send-OMTestPage -WhatIf

        Shows which printers would receive a test page, without sending anything.

        .OUTPUTS
        [pscustomobject] with PrinterName, Success, ExitCode, Output and Error

        .NOTES
        This is the same methodology that the GUI uses to send test pages.
        Must be run on an MPS (primary or secondary).  Supports -WhatIf and -Confirm.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [ValidateNotNullOrEmpty()]
        [Alias('PrinterName')]
        [string[]]$Printer
    )

    begin {
        switch (Get-OMServerRole) {
            'MPS' { $DCCLPPath = [System.IO.Path]::Combine($env:OMHOME, 'bin', 'dcclp.exe') ; break}
            'BKP' { $DCCLPPath = [System.IO.Path]::Combine($env:OMHOME, 'bin', 'dcclp.exe') ; break}
            'TRN' {
                $Primary = Get-Content -LiteralPath ([System.IO.Path]::Combine($env:OMHOME, 'system', 'receiveHosts'))
                throw ('On a Transform server; send test pages from an MPS server: {0}' -f ($Primary -join ', '))
            }
            default { throw 'Not on an OMPlus server' }
        }
    }

    process {
        foreach ($Name in $Printer) {
            $Resolved = @(Get-OMCaseSensitivePrinterName -Printer $Name)
            if ($Resolved.Count -eq 0) {
                Write-Error -Message ('Printer ({0}) not found' -f $Name)
                continue
            }

            foreach ($ThisPrinter in $Resolved) {
                $ConfigPath = [System.IO.Path]::Combine($env:OMHOME, 'printers', $ThisPrinter, 'configuration')
                if (-not (Test-Path -LiteralPath $ConfigPath -PathType Leaf)) {
                    Write-Error -Message ('Configuration file missing for ({0}): {1}' -f $ThisPrinter, $ConfigPath)
                    continue
                }
                if (-not $PSCmdlet.ShouldProcess($ThisPrinter, 'Send test page')) { continue }

                $psi = [System.Diagnostics.ProcessStartInfo]@{
                    FileName               = $DCCLPPath
                    Arguments              = '-d "{0}" "{1}"' -f $ThisPrinter, $ConfigPath
                    CreateNoWindow         = $true
                    UseShellExecute        = $false
                    RedirectStandardOutput = $true
                    RedirectStandardError  = $true
                }
                $proc = [System.Diagnostics.Process]::Start($psi)
                try {
                    $errTask = $proc.StandardError.ReadToEndAsync()
                    $stdout  = $proc.StandardOutput.ReadToEnd()
                    $proc.WaitForExit()
                    $stderr  = $errTask.GetAwaiter().GetResult()

                    $Result = [pscustomobject]@{
                        PrinterName = $ThisPrinter
                        Success     = $proc.ExitCode -eq 0
                        ExitCode    = $proc.ExitCode
                        Output      = $stdout.Trim()
                        Error       = $stderr.Trim()
                    }
                    if (-not $Result.Success) {
                        Write-Error -Message ('Test page to ({0}) failed (exit {1}): {2}' -f $ThisPrinter, $proc.ExitCode, $Result.Error)
                    }
                    $Result
                }
                finally { $proc.Dispose() }
            }
        }
    }
}