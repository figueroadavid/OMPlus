function  Remove-OMPrinter {
    <#
    .SYNOPSIS
        Remove a printer from OMPlus
    .DESCRIPTION
        Uses lpadmin to remove a print destination
    .EXAMPLE
        PS C:\> Remove-OMPrinter -Printer Printer1

        Deletes the printer destination from OMPlus
    .EXAMPLE
        PS C:\> Remove-OMPrinter -Printer Printer2, Printer 3

        Deletes both printers from OMPlus
    .EXAMPLE
        PS C:\> Remove-OMPrinter -Printer Printer1 -RemoveEPRs

        Deletes the printer destination from OMPlus, then removes all of its EPRs from the eps_map
    .PARAMETER Printer
        This is the name of the printer(s) to remove

    .PARAMETER RemoveEPRs
        After the printers are removed, also removes their EPRs from the eps_map (using Remove-OMEPR with
        -LocateBy Destination) and updates the transform servers.  Without this switch, the EPRs are left
        in place and a warning lists them.
        The 1% limit in Remove-OMEPR does not apply here: an EPR for a deleted printer must be deleted.

    .PARAMETER SaveRemovedEPRs
        With RemoveEPRs, also writes the removed EPR records to removed_epr.yyyyMMdd_HHmm in the OMPlus
        system directory.  Only the 20 most recent removed_epr files are kept.

    .PARAMETER DelayBetweenPrintersInSeconds
        This is an "invisible" parameter to delay the commands between removing printers

    .PARAMETER OnSecondaryMPS
        This is an "invisible" parameter used by Remove-OMSecondaryMPSPrinter to remove leftover printers from
        the secondary MPS.  It allows the command to run on the secondary MPS (including one that is also a
        transform server), and refuses to run on the primary.  It cannot be combined with RemoveEPRs.

    .INPUTS
        [string]
        [int]
    .OUTPUTS
        [string]
    .NOTES
        Uses the -x option of LPAdmin to remove the print destination.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory, ValueFromPipelineByPropertyName, ValueFromPipeline)]
        [ValidateNotNullOrEmpty()]
        [Alias('PrinterName')]
        [string[]]$Printer,

        # Applies to the whole run: the EPRs for every removed printer are removed together in end
        [Parameter()]
        [switch]$RemoveEPRs,

        [Parameter()]
        [switch]$SaveRemovedEPRs,

        [Parameter(ValueFromPipelineByPropertyName, DontShow)]
        [ValidateScript({
            if ($_ -ge 2) { return $true }
            throw 'DelayBetweenPrintersInSeconds must be at least 2'
        })]
        [int]$DelayBetweenPrintersInSeconds = 3,

        [Parameter(DontShow)]
        [switch]$OnSecondaryMPS
    )

    begin {
        # ---- One-time environment checks. Use throw (not return) so the whole command stops. ----
        if ($OnSecondaryMPS -and $RemoveEPRs) {
            throw 'RemoveEPRs cannot be used with OnSecondaryMPS; EPRs can only be removed on the primary MPS'
        }
        $ServerRole = Get-OMServerRole
        switch ($ServerRole) {
            'MPS' {
                if ($OnSecondaryMPS) {
                    throw 'OnSecondaryMPS was specified, but this is the primary MPS; not removing anything'
                }
                Write-Verbose -Message 'On primary MPS, proceeding'
            }
            { $OnSecondaryMPS -and $_ -in 'BKP', 'TRN' } {
                # A secondary MPS that is also a transform server has the TRN role
                Write-Verbose -Message 'OnSecondaryMPS specified; removing printers from the secondary MPS'
                break
            }
            'TRN' {
                $PrimaryMPS = Get-Content -Path ([System.IO.Path]::Combine($env:OMHOME, 'system', 'receiveHosts'))
                throw ('On a transform server; printers should only be removed on the primary MPS: {0}' -f ($PrimaryMPS -join ', '))
            }
            'BKP' {
                $PrimaryMPS = Get-Content -Path ([System.IO.Path]::Combine($env:OMHOME, 'system', 'pingMaster'))
                throw ('On the secondary MPS; printers should only be removed on the primary MPS: {0}' -f ($PrimaryMPS -join ', '))
            }
            default {
                throw 'Not on an OMPlus server'
            }
        }

        $LPAdmin = [System.IO.Path]::Combine($env:OMHOME, 'bin', 'lpadmin.exe')
        if (-not (Test-Path -Path $LPAdmin)) {
            throw ('lpadmin.exe not found at {0}' -f $LPAdmin)
        }

        # Elevation is checked once here instead of a UAC prompt per printer.
        $Principal = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
        if (-not $Principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
            throw 'lpadmin.exe must be run elevated; re-run PowerShell as Administrator'
        }

        # EPRs (eps_map records) whose Queue/Destination is a removed printer would be left pointing at nothing
        # (not checked on the secondary MPS, which has no eps_map)
        $EPSRecords = if ($OnSecondaryMPS) { @() } else { @((Get-OMEPSMap).EPSMap) }

        # Tracks whether a printer has been removed yet, so the delay only runs BETWEEN removals
        $RemovedAny = $false

        # Printers removed in this run that still have EPRs (removed in end when -RemoveEPRs is used)
        $PrintersWithEPRs = [System.Collections.Generic.List[string]]::new()
    }

    process {
        foreach ($Name in $Printer) {
            # Get the name in the case OMPlus stored it in; $null means it does not exist
            # Exact names only: Get-OMCaseSensitivePrinterName accepts wildcards and could return several printers
            if ($Name -match '[\*\?]') {
                Write-Error -Message ('Wildcards are not allowed; supply the exact printer name ({0})' -f $Name)
                continue
            }
            # Keep only a folder whose name is exactly the one supplied (ignoring case). This also rules out a
            # Windows 8.3 short name (e.g. PRINTE~1) matching a different printer.
            $ThisPrinter = @(Get-OMCaseSensitivePrinterName -Printer $Name.Trim()) |
                Where-Object { $_ -eq $Name.Trim() } | Select-Object -First 1
            if ($null -eq $ThisPrinter) {
                Write-Warning -Message ('Printer {0} does not exist; skipping it' -f $Name)
                continue
            }

            if (-not $PSCmdlet.ShouldProcess($ThisPrinter, 'Remove OMPlus printer')) {
                continue
            }

            if ($RemovedAny) {
                Start-Sleep -Seconds $DelayBetweenPrintersInSeconds
            }

            $Arguments = '-x {0}' -f $ThisPrinter
            Write-Verbose -Message ('Running: "{0}" {1}' -f $LPAdmin, $Arguments)

            $OutFile = [System.IO.Path]::GetTempFileName()
            $ErrFile = [System.IO.Path]::GetTempFileName()
            try {
                $StartProcArgs = @{
                    FilePath               = $LPAdmin
                    ArgumentList           = $Arguments
                    Wait                   = $true
                    PassThru               = $true
                    NoNewWindow            = $true
                    RedirectStandardOutput = $OutFile
                    RedirectStandardError  = $ErrFile
                }
                $Proc = Start-Process @StartProcArgs
                $RemovedAny = $true

                $StdOut = (Get-Content -Path $OutFile -Raw)
                $StdErr = (Get-Content -Path $ErrFile -Raw)

                if ($Proc.ExitCode -ne 0) {
                    Write-Error -Message ('lpadmin failed to remove {0} (exit {1}): {2}{3}' -f $ThisPrinter, $Proc.ExitCode, $StdErr, $StdOut)
                }
                else {
                    # Warn about the EPRs that still point at this printer (field 3, Queue/Destination)
                    $OrphanedEPRs = @($EPSRecords | Where-Object { $_.Destination -eq $ThisPrinter } | ForEach-Object EPR)
                    if ($OrphanedEPRs.Count -gt 0 -and $RemoveEPRs) {
                        Write-Verbose -Message ('{0} has {1} EPR(s); they will be removed at the end: {2}' -f
                            $ThisPrinter, $OrphanedEPRs.Count, ($OrphanedEPRs -join ', '))
                        $PrintersWithEPRs.Add($ThisPrinter)
                    }
                    elseif ($OrphanedEPRs.Count -gt 0) {
                        Write-Warning -Message ('Do not forget to remove the {0} EPR(s) associated with {1}: {2}{3}Remove-OMEPR -LocateBy Destination -SearchTerm {1}' -f
                            $OrphanedEPRs.Count, $ThisPrinter, ($OrphanedEPRs -join ', '), [Environment]::NewLine)
                    }
                }

                [pscustomobject]@{
                    PrinterName = $ThisPrinter
                    ExitCode    = $Proc.ExitCode
                    Success     = ($Proc.ExitCode -eq 0)
                }
            }
            finally {
                Remove-Item -Path $OutFile, $ErrFile -ErrorAction SilentlyContinue
            }
        }
    }

    end {
        if ($SaveRemovedEPRs -and -not $RemoveEPRs) {
            Write-Warning -Message 'SaveRemovedEPRs only applies with -RemoveEPRs; nothing was saved'
        }
        if (-not $RemoveEPRs -or $PrintersWithEPRs.Count -eq 0) {
            return
        }

        # One call for all removed printers: one backup, one eps_map rewrite, one transform server update.
        # -OverrideWarning: the 1% limit does not apply, because the EPRs of a deleted printer must be deleted.
        # Remove-OMEPR still requires its backup and honours -WhatIf/-Confirm.
        $EPRParams = @{
            LocateBy           = 'Destination'
            SearchTerm         = $PrintersWithEPRs.ToArray()
            OverrideWarning    = $true
            SaveRemovedRecords = $SaveRemovedEPRs
            ErrorAction        = 'Stop'
        }
        try {
            Remove-OMEPR @EPRParams
        }
        catch {
            Write-Error -Message ('The printers were removed, but their EPRs were not: {0}{1}To remove them, run:{1}Remove-OMEPR -LocateBy Destination -SearchTerm {2}' -f
                $_.Exception.Message, [Environment]::NewLine, ($PrintersWithEPRs -join ', '))
        }
    }
}
