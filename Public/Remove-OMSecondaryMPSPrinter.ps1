Function Remove-OMSecondaryMPSPrinter {
    <#
    .SYNOPSIS
        Removes printers from the secondary MPS that no longer exist on the primary MPS.
    .DESCRIPTION
        Compares the printer list of the primary MPS with the printer list of the secondary MPS, and removes
        any printer that exists only on the secondary.  The lists can come from the printer directories
        (default), from text files, or be supplied directly.
        When run on the primary MPS, the removal is done on the secondary MPS through PowerShell remoting;
        otherwise it is done locally.
    .PARAMETER PrimaryPrinterFile
        Path to a text file listing the primary MPS printer names, one per line.
    .PARAMETER SecondaryPrinterFile
        Path to a text file listing the secondary MPS printer names, one per line.
    .PARAMETER PrimaryMPSPrinterDirectory
        Path to the primary MPS 'printers' directory.  Defaults to the local path on the primary,
        or the UNC admin-share path when run on the secondary.
    .PARAMETER SecondaryMPSPrinterDirectory
        Path to the secondary MPS 'printers' directory.  Defaults to the UNC admin-share path when run on
        the primary, or the local path when run on the secondary.
    .PARAMETER PrimaryList
        The list of primary MPS printer names.
    .PARAMETER SecondaryList
        The list of secondary MPS printer names.
    .PARAMETER SecondaryMPSIsTransform
        Keeps the pt_transform printers on the secondary.  Without this switch, pt_transform printers that
        are not on the primary are removed along with the rest.
    .EXAMPLE
        PS C:\> Remove-OMSecondaryMPSPrinter -WhatIf

        Compares the printer directories of both MPS servers and shows which printers would be removed.
    .EXAMPLE
        PS C:\> Remove-OMSecondaryMPSPrinter -PrimaryPrinterFile .\primary.txt -SecondaryPrinterFile .\secondary.txt

        Uses two exported printer lists to decide which printers to remove from the secondary MPS.
    .EXAMPLE
        PS C:\> Remove-OMSecondaryMPSPrinter -PrimaryList (Get-Content .\primary.txt) -SecondaryList (Get-OMPrinterList) -SecondaryMPSIsTransform

        Uses supplied lists, and keeps the pt_transform printers.
    .INPUTS
        [string] / [string[]] by property name
    .OUTPUTS
        None
    .NOTES
        Supports -WhatIf and -Confirm.  Remote removal requires WSMan (PSRemoting) access to the secondary MPS
        and the same version of the OMPlus module installed there (it uses Remove-OMPrinter -OnSecondaryMPS).
    #>
    [cmdletbinding(SupportsShouldProcess, DefaultParameterSetName = 'byDir')]
    param(
        [parameter(Mandatory, ValueFromPipelineByPropertyName, ParameterSetName = 'byFile')]
        [ValidateScript( {Test-Path -Path $_ } )]
        [string]$PrimaryPrinterFile,

        [parameter(Mandatory, ValueFromPipelineByPropertyName, ParameterSetName = 'byFile')]
        [ValidateScript( { Test-Path -Path $_ })]
        [string]$SecondaryPrinterFile,

        [parameter(ValueFromPipelineByPropertyName, ParameterSetName = 'byDir')]
        [string]$PrimaryMPSPrinterDirectory,

        [parameter(ValueFromPipelineByPropertyName, ParameterSetName = 'byDir')]
        [string]$SecondaryMPSPrinterDirectory,

        [parameter(Mandatory, ValueFromPipelineByPropertyName, ParameterSetName = 'byList')]
        [string[]]$PrimaryList,

        [parameter(Mandatory, ValueFromPipelineByPropertyName, ParameterSetName = 'byList')]
        [string[]]$SecondaryList,

        [parameter(ValueFromPipelineByPropertyName)]
        [switch]$SecondaryMPSIsTransform
    )

    begin {
        $MPS = Get-OMMPSServer
        if (-not $MPS.SecondaryMPS) {
            throw 'No secondary MPS is configured; nothing to compare against'
        }
        # Admin-share (UNC) path to the printers folder on another server, e.g. \\mps02\C$\Plus\OMPlus\server\printers
        $RemotePrinterPath = { param($Server) '\\{0}\{1}' -f $Server, $MPS.PrinterPath.Replace(':', '$') }
    }

    process {
        switch ($PSCmdlet.ParameterSetName) {
            'byDir' {
                if (-not $PrimaryMPSPrinterDirectory) {
                    $PrimaryMPSPrinterDirectory = if ($MPS.IsPrimary) { $MPS.PrinterPath } else { & $RemotePrinterPath $MPS.PrimaryMPS }
                }
                if (-not $SecondaryMPSPrinterDirectory) {
                    $SecondaryMPSPrinterDirectory = if ($MPS.IsPrimary) { & $RemotePrinterPath $MPS.SecondaryMPS } else { $MPS.PrinterPath }
                }
                try {
                    $PrimaryList   = Get-ChildItem -LiteralPath $PrimaryMPSPrinterDirectory -Directory -ErrorAction Stop | Select-Object -ExpandProperty Name
                    $SecondaryList = Get-ChildItem -LiteralPath $SecondaryMPSPrinterDirectory -Directory -ErrorAction Stop | Select-Object -ExpandProperty Name
                }
                catch {
                    $PSCmdlet.ThrowTerminatingError($_)
                }
                break
            }
            'byFile' {
                $PrimaryList   = Get-Content -LiteralPath $PrimaryPrinterFile
                $SecondaryList = Get-Content -LiteralPath $SecondaryPrinterFile
                break
            }
        }

        if ($SecondaryMPSIsTransform) {
            $MatchPattern = '\$_|pt_transform'
            Write-Verbose -Message 'SecondaryMPSIsTransform switch is present, not deleting transform printers'
        }
        else {
            $MatchPattern = '\$_'
            Write-Verbose -Message 'SecondaryMPSIsTransform switch is not present, any pt_transform printers will be deleted along with the rest'
        }

        $PrintersToRemove = @(Compare-Object -ReferenceObject @($PrimaryList) -DifferenceObject @($SecondaryList) |
            Where-Object { $_.SideIndicator -eq '=>' -and $_.InputObject -notmatch $MatchPattern } |
            Select-Object -ExpandProperty InputObject)

        if ($PrintersToRemove.Count -eq 0) {
            Write-Verbose -Message 'The secondary MPS has no printers that are missing from the primary; nothing to remove'
            return
        }

        if ($MPS.IsPrimary) {
            if (Test-WSMan -ComputerName $MPS.SecondaryMPS -ErrorAction SilentlyContinue) {
                $PSCmdMessage = 'Removing this printer list from {0}{1}{2}' -f $MPS.SecondaryMPS, $CRLF, ($PrintersToRemove -join ',')
                if ($PSCmdlet.ShouldProcess($PSCmdMessage, '', '')) {
                    Invoke-Command -ComputerName $MPS.SecondaryMPS -ScriptBlock {
                        Import-Module -Name OMPlus
                        Remove-OMPrinter -Printer $Using:PrintersToRemove -OnSecondaryMPS -Confirm:$false
                    }
                }
            }
            else {
                Write-Warning -Message ('Unable to reach {0} through WSMan (PSRemoting); please rerun this command on that server' -f $MPS.SecondaryMPS)
            }
        }
        else {
            $PSCmdMessage = 'Removing this printer list from {0}{1}{2}' -f $env:COMPUTERNAME, $CRLF, ($PrintersToRemove -join ',')
            if ($PSCmdlet.ShouldProcess($PSCmdMessage, '', '')) {
                Remove-OMPrinter -Printer $PrintersToRemove -OnSecondaryMPS -Confirm:$false
            }
        }
    }
}
