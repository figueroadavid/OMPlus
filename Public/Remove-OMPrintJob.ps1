Function Remove-OMPrintJob {
    <#
    .SYNOPSIS
        Removes print jobs from the OMPlus queues
    .DESCRIPTION
        This script has 4 modes of operation
        1. Cancel the job using teh Using the RID number(s) of the job(s)
        2. Cancel jobs using a 'dccgrp cancel time=__m' to  cancel the jobs older than a specified amount of time
        3. Cancel jobs by resetting the specified printer, and the user is warned that the printer will need to be re-enabled
        4. Cancel jobs based on their status; it is restricted to 'can','intrd','activ' jobs

    .EXAMPLE
        PS C:\> Remove-OMPrintJob -RIDNumber 81000,RI023489,23765,RI081652,364

        This cancels the jobs with the RID numbers of RI081000, RI023489, RI023765, RI081652, RI000364.  If the job supplied is a number of up to 6 digits, then
        the characters 'RI' are automatically prepended, along with enough 0's to pad the number out to 6 characters.
    .EXAMPLE
        PS C:\> Remove-OMPrintJob -JobAgeInMinutes 30

        This cancels any jobs older than 30 minutes

    .EXAMPLE
        PS C:\> Remove-OMPrintJob -Printer LAB-100-100,LAB-10-10
        Don't forget to re-enable this printer: LAB-100-100
        Don't forget to re-enable this printer: LAB-10-10

        This resets both printers (LAB-100-100 & LAB-10-10) and prints the warning to remember to re-enable it.
        This command is only usable on the Master Print Server.

    .EXAMPLE
        PS C:\> Remove-OMPrintJob -Status intrd

        This cancels all the jobs in an 'intrd' status

    .PARAMETER RIDNumber
        This is the RID number(s) of the print job(s) to cancel; the tag 'RI' can be included or skipped.
        If the RI tag is used, the number must be 6 digits long.  If it is not 6 digits, and the 'RI' tag
        is not used, then the number is padded with leading 0's and RI

    .PARAMETER JobAgeInMinutes
        Print jobs older than this amount of time are cancelled.

    .PARAMETER Printer
        This is the name of the printer(s) to cancel jobs on.
        The user is warned to re-enable the printer.  If the user accidentally supplies lower case letters,
        the name is converted to upper case.

    .PARAMETER Status
        This is the status names to cancel jobs for.  It accepts 'can', 'intrd', and 'activ' as valid statuses to
        cancel.

    .PARAMETER ResetSNMP
        (Usable with Printer only)
        This switch is used to reset the SNMP flags for a printer (-s)

    .PARAMETER ResetLock
        (Usable with Printer only)
        This switch is used to reset the lock flags for a printer (-l)

    .PARAMETER ResetToInactive
        (Usable with Printer only)
        This switch is used to reset the printer to an Inactive state and stop any active request (-a)

    .PARAMETER ResetActive
        (Usable with Printer only)
        This switch causes the currently active request on a printer to go to an intrd state (-r)

    .PARAMETER ImmediatePurge
        (Usable with RIDNumber only)
        Tells the system to cancel the job, and then purge it immediately without waiting (-k)
    .INPUTS
        [string]
        [int]
    .OUTPUTS
        [none]
    .NOTES
        This is a general wrapper script that invokes the correct command to cancel the job based on parameter chosen.
        It uses dccgrp to cancel by time or by status, and it uses dccreset to cancel jobs by RID, and lastly it uses
        dcccancel to reset jobs by printer name.

    #>

    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium', DefaultParameterSetName = 'byAge')]
    param(
        [Parameter(Mandatory, ParameterSetName = 'byRID')]
        [ValidateNotNullOrEmpty()]
        [string[]]$RIDNumber,

        # At least 1 minute: time=0m would match every job in the system
        [Parameter(Mandatory, ParameterSetName = 'byAge')]
        [ValidateRange(1, [int]::MaxValue)]
        [int]$JobAgeInMinutes,

        [Parameter(Mandatory, ParameterSetName = 'byPrinter')]
        [ValidateNotNullOrEmpty()]
        [Alias('PrinterName')]
        [string[]]$Printer,

        [Parameter(Mandatory, ParameterSetName = 'byStatus')]
        [ValidateSet('can', 'intrd', 'activ', 'ready')]
        [string]$Status,

        [Parameter(ParameterSetName = 'byPrinter')]
        [switch]$ResetSNMP,

        [Parameter(ParameterSetName = 'byPrinter')]
        [switch]$ResetLock,

        [Parameter(ParameterSetName = 'byPrinter')]
        [switch]$ResetToInactive,

        [Parameter(ParameterSetName = 'byPrinter')]
        [switch]$ResetActive,

        [Parameter(ParameterSetName = 'byRID')]
        [switch]$ImmediatePurge
    )

    begin {
        # ---- One-time environment checks. Use throw (not return) so nothing runs when they fail. ----
        $BinPath        = [System.IO.Path]::Combine($env:OMHOME, 'bin')
        $dccResetPath   = [System.IO.Path]::Combine($BinPath, 'dccreset.exe')
        $dccCancelPath  = [System.IO.Path]::Combine($BinPath, 'dcccancel.exe')
        $dccGrpPath     = [System.IO.Path]::Combine($BinPath, 'dccgrp.exe')

        $ToolPath = switch ($PSCmdlet.ParameterSetName) {
            'byRID'     { $dccCancelPath }
            'byPrinter' { $dccResetPath }
            default     { $dccGrpPath }
        }
        if (-not (Test-Path -Path $ToolPath)) {
            throw ('{0} not found' -f $ToolPath)
        }

        # Resetting printers is only usable on the primary MPS (see the ByPrinter example)
        if ($PSCmdlet.ParameterSetName -eq 'byPrinter' -and (Get-OMServerRole) -ne 'MPS') {
            throw 'Resetting printers is only usable on the primary MPS'
        }

        # Elevation is checked once here instead of a UAC prompt per command.
        $Principal = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
        if (-not $Principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
            throw 'The OMPlus commands must be run elevated; re-run PowerShell as Administrator'
        }

        # Runs one OMPlus command, checks its exit code and returns a result object
        function Invoke-OMCommand {
            param([string]$FilePath, [string]$Arguments, [string]$Target)

            Write-Verbose -Message ('Running: "{0}" {1}' -f $FilePath, $Arguments)
            $OutFile = [System.IO.Path]::GetTempFileName()
            $ErrFile = [System.IO.Path]::GetTempFileName()
            try {
                $StartProcArgs = @{
                    FilePath               = $FilePath
                    ArgumentList           = $Arguments
                    Wait                   = $true
                    PassThru               = $true
                    NoNewWindow            = $true
                    RedirectStandardOutput = $OutFile
                    RedirectStandardError  = $ErrFile
                }
                $Proc   = Start-Process @StartProcArgs
                $StdOut = (Get-Content -Path $OutFile -Raw)
                $StdErr = (Get-Content -Path $ErrFile -Raw)

                if ($Proc.ExitCode -ne 0) {
                    Write-Error -Message ('{0} failed for {1} (exit {2}): {3}{4}' -f
                        [System.IO.Path]::GetFileName($FilePath), $Target, $Proc.ExitCode, $StdErr, $StdOut)
                }

                [pscustomobject]@{
                    Target   = $Target
                    Command  = ('{0} {1}' -f [System.IO.Path]::GetFileName($FilePath), $Arguments)
                    ExitCode = $Proc.ExitCode
                    Success  = ($Proc.ExitCode -eq 0)
                    Output   = if ($StdOut) { $StdOut.Trim() } else { $null }
                }
            }
            finally {
                Remove-Item -Path $OutFile, $ErrFile -ErrorAction SilentlyContinue
            }
        }
    }

    process {
        switch ($PSCmdlet.ParameterSetName) {
            'byRID' {
                foreach ($Job in $RIDNumber) {
                    # Current OMPlus job IDs are RI + 6 digits (RI081000), not the old RID + 5 digits (RID81000).
                    # Accept 1-6 digits (padded to RInnnnnn) or RInnnnnn in any case.
                    $Job = $Job.Trim()
                    if ($Job -match '^\d{1,6}$') {
                        $thisJob = 'RI{0:000000}' -f [int]$Job    # [int]: a numeric format string does nothing to a string
                    }
                    elseif ($Job -match '^ri\d{6}$') {            # -match is case-insensitive, so RI/ri/Ri all match
                        $thisJob = $Job.ToUpper()
                    }
                    else {
                        Write-Warning -Message ('The supplied job name ({0}) does not match the correct format of up to 6 digits, or RIxxxxxx; skipping this job' -f $Job)
                        continue
                    }

                    if ($PSCmdlet.ShouldProcess($thisJob, 'Cancel print job')) {
                        $Arguments = if ($ImmediatePurge) { '-i {0} -k' -f $thisJob } else { '-i {0}' -f $thisJob }
                        Invoke-OMCommand -FilePath $dccCancelPath -Arguments $Arguments -Target $thisJob
                    }
                }
                break
            }

            'byAge' {
                if ($PSCmdlet.ShouldProcess(('Jobs older than {0} minutes' -f $JobAgeInMinutes), 'Cancel print jobs')) {
                    Invoke-OMCommand -FilePath $dccGrpPath -Arguments ('cancel time={0}m' -f $JobAgeInMinutes) `
                        -Target ('older than {0} minutes' -f $JobAgeInMinutes)
                }
                break
            }

            'byPrinter' {
                # Build the reset flags once; they are the same for every printer
                $Flags = ''
                if ($ResetSNMP)       { $Flags += 's' }
                if ($ResetLock)       { $Flags += 'l' }
                if ($ResetToInactive) { $Flags += 'a' }
                if ($ResetActive)     { $Flags += 'r' }

                foreach ($Name in $Printer) {
                    $thisPrinter = $Name.Trim().ToUpper()
                    if ($PSCmdlet.ShouldProcess($thisPrinter, 'Reset printer')) {
                        $Arguments = if ($Flags) { '-d {0} -{1}' -f $thisPrinter, $Flags } else { '-d {0}' -f $thisPrinter }
                        $Result = Invoke-OMCommand -FilePath $dccResetPath -Arguments $Arguments -Target $thisPrinter
                        $Result
                        if ($Result.Success) {
                            Write-Warning -Message ("Don't forget to re-enable this printer: {0}" -f $thisPrinter)
                        }
                    }
                }
                break
            }

            'byStatus' {
                if ($PSCmdlet.ShouldProcess(('Jobs with status {0}' -f $Status), 'Cancel print jobs')) {
                    Invoke-OMCommand -FilePath $dccGrpPath -Arguments ('cancel status={0}' -f $Status) `
                        -Target ('status {0}' -f $Status)
                }
                break
            }
        }
    }
}
