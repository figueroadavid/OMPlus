 function Sync-OMSecondaryPrinter {
    <#
    .SYNOPSIS
        Synchronizes printer definitions between the primary and secondary MPS.
    .DESCRIPTION
        Uses the native dmdestsync.exe command.  On the primary MPS the printers are pushed to the
        secondary MPS (-d); on the secondary MPS they are pulled from the primary (-r).
    .PARAMETER Printer
        The name of the printer(s) to synchronize.  Use 'All' to synchronize every printer (this can take
        some time).
    .PARAMETER ShowProgress
        Shows a progress bar while synchronizing a list of printers.  Not used with 'All'.
    .EXAMPLE
        PS C:\> Sync-OMSecondaryPrinter -Printer Printer01, Printer02

        Synchronizes two printers.
    .EXAMPLE
        PS C:\> Sync-OMSecondaryPrinter -Printer All

        Synchronizes every printer.
    .EXAMPLE
        PS C:\> Get-Content .\changed.txt | Sync-OMSecondaryPrinter -ShowProgress

        Synchronizes the printers listed in a file, with a progress bar.
    .INPUTS
        [string[]]
    .OUTPUTS
        [string] The output of dmdestsync.exe
    #>
    [cmdletbinding()]
    [OutputType([string])]
    param(
        [parameter(Mandatory, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [ValidateNotNullOrEmpty()]
        [Alias('PrinterName')]
        [string[]]$Printer,

        [parameter()]
        [switch]$ShowProgress
    )

    begin {
        $MPS         = Get-OMMPSServer
        $DMDestSync  = [System.IO.Path]::Combine($MPS.BinPath, 'dmdestsync.exe')
        # -d pushes from the primary to the secondary; -r pulls from the primary onto the secondary
        $SyncSwitch  = if ($MPS.IsPrimary) { '-d' } else { '-r' }
        $Activity    = if ($MPS.IsPrimary) { 'Pushing printers from primary MPS to secondary MPS' } else { 'Pulling printers from primary MPS to secondary MPS' }

        $InvokeSync = {
            param([string]$Target)
            $psi = [System.Diagnostics.ProcessStartInfo]@{
                FileName               = $DMDestSync
                Arguments              = '{0} "{1}"' -f $SyncSwitch, $Target
                WorkingDirectory       = $MPS.SystemPath
                CreateNoWindow         = $true
                UseShellExecute        = $false
                RedirectStandardOutput = $true
                RedirectStandardError  = $true
            }
            $proc = [System.Diagnostics.Process]::Start($psi)
            try {
                # Read both streams before waiting, so a full output buffer cannot hang the process
                $errTask = $proc.StandardError.ReadToEndAsync()
                $stdout  = $proc.StandardOutput.ReadToEnd()
                $proc.WaitForExit()
                $stderr  = $errTask.GetAwaiter().GetResult()
                if ($stderr) { $stderr.TrimEnd() }
                if ($stdout) { $stdout.TrimEnd() }
                if ($proc.ExitCode -ne 0) {
                    Write-Error -Message ('dmdestsync failed for {0} (exit code {1})' -f $Target, $proc.ExitCode)
                }
            }
            finally { $proc.Dispose() }
        }

        $AllPrinters = [System.Collections.Generic.List[string]]::new()
    }

    process {
        # Collect everything first, so 'All' and the progress total work with piped input too
        foreach ($Name in $Printer) { $AllPrinters.Add($Name) }
    }

    end {
        if ($AllPrinters -contains 'All') {
            Write-Warning -Message 'The Printer list contains "All", this will take some time'
            & $InvokeSync 'all'
            return
        }

        $CurrentCount = 0
        foreach ($Name in $AllPrinters) {
            $CurrentCount++
            if ($ShowProgress) {
                $ProgressSplat = @{
                    Activity         = $Activity
                    CurrentOperation = $Name
                    Status           = '{0} of {1}' -f $CurrentCount, $AllPrinters.Count
                    PercentComplete  = [int][math]::Round($CurrentCount / $AllPrinters.Count * 100, [System.MidpointRounding]::AwayFromZero)
                }
                Write-Progress @ProgressSplat
            }
            & $InvokeSync $Name
        }
        if ($ShowProgress) {
            Write-Progress -Activity $Activity -Completed
        }
    }
}
