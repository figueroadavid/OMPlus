Function New-OMBulkImport {
    <#
    .SYNOPSIS
        Initiates a bulk import run of a CSV file into the New-OMPrinter command.
    .DESCRIPTION
        The script takes the FilePath, and imports the CSV File, and then sends each
        CSV Record into New-OMPrinter using powershell splatting of the available
        paramters.
    .EXAMPLE
        PS C:\> New-OMBulkImport -FilePath c:\temp\omplusimport.csv -delimiter '|'
 
        Imports the pipe delimited list into New-OMPrinter, thereby generating
        the correct lpadmin commands to add the printer. If the CSV record contains a populated column
        for IsTesting, then the lpadmin commands are displayed rather than issued.
    .INPUTS
        [string]
    .OUTPUTS
        none or [string]
    .NOTES
        This initiates a bulk import of the import CSV file set up for New-OMPrinter.
        If the given CSV contains 'TRUE' or 'FALSE', they are converted to true powershell
        boolen values ($true, $false).  New-OMPrinter expects boolean values in certain
        fields which to not translate properly to text.
    .PARAMETER FilePath
        The path to the CSV file
    .PARAMETER Delimiter
        This is the delimiter used by the file, the default is a comma ','
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [ValidateScript({
            if (Test-Path -LiteralPath $_ -PathType Leaf) { return $true }
            throw ('The file "{0}" does not exist' -f $_)
        })]
        [string]$FilePath,
 
        [Parameter()]
        [char]$Delimiter = ','
    )
 
    begin {
        # New-OMPrinter's parameters and their types, so each CSV value can be converted to what it expects
        $TargetParameters = (Get-Command -Name New-OMPrinter -ErrorAction Stop).Parameters
 
        # Converts true/false/yes/no/y/n/1/0 (any case) to a boolean; returns $null for anything else

    }
 
    process {
        # Read the file here, not in begin: pipeline values for FilePath are not bound until process
        $CSV = @(Import-Csv -LiteralPath $FilePath -Delimiter $Delimiter)
        if ($CSV.Count -eq 0) {
            Write-Warning -Message ('{0} has no records' -f $FilePath)
            return
        }
 
        # Columns New-OMPrinter does not have would make every row fail, so they are reported once and skipped
        $Columns = @($CSV[0].PSObject.Properties.Name)

        # The printer column is Printer; files made before the parameter was renamed use PrinterName
        if ($Columns -contains 'Printer' -and $Columns -contains 'PrinterName') {
            Write-Error -Message ('{0} has both a Printer and a PrinterName column; remove one of them' -f $FilePath)
            return
        }
        if ($Columns -contains 'PrinterName') {
            $CSV     = @($CSV | Select-Object -Property @{ Name = 'Printer'; Expression = { $_.PrinterName } }, * -ExcludeProperty PrinterName)
            $Columns = @($CSV[0].PSObject.Properties.Name)
        }

        $Unknown = @($Columns | Where-Object { -not $TargetParameters.ContainsKey($_) })
        if ($Unknown.Count -gt 0) {
            Write-Warning -Message ('These columns are not New-OMPrinter parameters and will be ignored: {0}' -f ($Unknown -join ', '))
        }
        $Known = @($Columns | Where-Object { $TargetParameters.ContainsKey($_) })
 
        $TotalCount     = $CSV.Count
        $ShowProgress   = $TotalCount -gt 10
        $CurrentCounter = 0
 
        # Each record becomes one object with properly typed values, streamed down ONE pipeline into
        # New-OMPrinter. Its begin block (server check, printer and model lists) then runs once, duplicate
        # names within the file are caught, and the progress bar follows the printers actually being created.
        # (Inside ForEach-Object, 'return' skips one record; 'continue' would stop the whole pipeline.)
        $CSV | ForEach-Object {
            $Record = $_
            $CurrentCounter++
            $RowNumber = $CurrentCounter + 1   # +1 for the header row, to match the line in Excel
 
            # Skip the comment row written by New-OMSampleBulkImportFile -IncludeComments
            if ([string]$Record.Printer -match '^\s*(#|Mandatory parameter)') {
                Write-Verbose -Message ('Row {0}: skipping the comments row' -f $RowNumber)
                return
            }
 
            $Values = [ordered]@{}
            $RowOK  = $true
            foreach ($Column in $Known) {
                $Raw = [string]$Record.$Column
 
                # A blank cell means "not supplied", so New-OMPrinter's own default is used
                if ([string]::IsNullOrWhiteSpace($Raw)) { continue }
 
                $Type = $TargetParameters[$Column].ParameterType
                if ($Type -eq [switch] -or $Type -eq [bool]) {
                    $Flag = ConvertTo-OMBoolean -Value $Raw
                    if ($null -eq $Flag) {
                        Write-Error -Message ('Row {0} ({1}): "{2}" is not a valid yes/no value for {3}; skipping this printer' -f
                            $RowNumber, $Record.Printer, $Raw, $Column)
                        $RowOK = $false
                        break
                    }
                    $Values[$Column] = $Flag
                }
                else {
                    # Text and numbers are passed as text; New-OMPrinter converts and validates them
                    $Values[$Column] = $Raw.Trim()
                }
            }
 
            if (-not $RowOK) { return }
 
            if ($ShowProgress) {
                $ProgSplat = @{
                    Activity         = 'Creating printer {0}' -f $Values['Printer']
                    CurrentOperation = '{0} of {1}' -f $CurrentCounter, $TotalCount
                    PercentComplete  = [math]::Round($CurrentCounter / $TotalCount * 100, [System.MidpointRounding]::AwayFromZero)
                }
                Write-Progress @ProgSplat
            }
 
            [pscustomobject]$Values
        } | New-OMPrinter   # -WhatIf/-Confirm given to New-OMBulkImport carry through to New-OMPrinter
 
        if ($ShowProgress) {
            Write-Progress -Activity 'Creating printers' -Completed
        }
    }
}
 