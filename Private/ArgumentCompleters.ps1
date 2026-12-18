# All argument completers for the module live here, registered with Register-ArgumentCompleter.
# Do not put [ArgumentCompleter()] attributes on parameters in the Public functions; add the command
# to the matching entry in $OMCompleterRegistrations at the bottom of this file instead.

function New-OMCompletionResult {
    <#
    .SYNOPSIS
        Builds tab-completion results from a list of values.
    .DESCRIPTION
        Private helper for the module's argument completers.  Filters the values by what has been typed so far,
        sorts them, removes duplicates, and quotes any value that contains a space or quote character.
    .PARAMETER Value
        The candidate values.
    .PARAMETER WordToComplete
        What the user has typed so far (the completer's $wordToComplete).
    .PARAMETER Label
        The label shown in the tooltip, e.g. 'Printer'.
    .EXAMPLE
        PS C:\> New-OMCompletionResult -Value (Get-OMPrinterList) -WordToComplete 'BT' -Label 'Printer'
    .OUTPUTS
        [System.Management.Automation.CompletionResult]
    #>
    [CmdletBinding()]
    [OutputType([System.Management.Automation.CompletionResult])]
    param(
        [AllowNull()] [AllowEmptyCollection()] [string[]]$Value,
        [AllowNull()] [AllowEmptyString()] [string]$WordToComplete,
        [string]$Label
    )

    $Typed = "$WordToComplete".Trim("'", '"')
    $Value |
        Where-Object { -not [string]::IsNullOrWhiteSpace($_) -and $_ -like "$Typed*" } |
        Sort-Object -Unique |
        ForEach-Object {
            $Text = if ($_ -match '[\s''"]') { "'{0}'" -f ($_ -replace "'", "''") } else { $_ }
            [System.Management.Automation.CompletionResult]::new(
                $Text,
                $_,
                [System.Management.Automation.CompletionResultType]::ParameterValue,
                ('{0}: {1}' -f $Label, $_)
            )
        }
}

# Each completer swallows errors: a failed lookup (e.g. not on an OMPlus server) must never print during Tab.

$OMCompleters = @{
    # Existing OMPlus printers
    Printer = {
        param($commandName, $parameterName, $wordToComplete, $commandAst, $fakeBoundParameters)
        $Values = try { @(Get-OMPrinterList) } catch { @() }
        New-OMCompletionResult -Value $Values -WordToComplete $wordToComplete -Label $parameterName
    }

    # Landing zone: an existing printer; Set-OMPrinter also accepts 'none' to clear it
    LandingZone = {
        param($commandName, $parameterName, $wordToComplete, $commandAst, $fakeBoundParameters)
        $Values = try { @(Get-OMPrinterList) } catch { @() }
        if ($commandName -eq 'Set-OMPrinter') { $Values = @('none') + $Values }
        New-OMCompletionResult -Value $Values -WordToComplete $wordToComplete -Label 'LandingZone'
    }

    # Driver types from OM_EPS_WIN_Queues.csv
    Driver = {
        param($commandName, $parameterName, $wordToComplete, $commandAst, $fakeBoundParameters)
        $Values = try { @((Get-OMDriverNames -WarningAction SilentlyContinue).Keys) } catch { @() }
        New-OMCompletionResult -Value $Values -WordToComplete $wordToComplete -Label 'Driver'
    }

    # Tray / paper size / media type names for the driver already typed in -DriverName
    TypeTable = {
        param($commandName, $parameterName, $wordToComplete, $commandAst, $fakeBoundParameters)
        $Driver = $fakeBoundParameters['DriverName']
        if (-not $Driver) { return }
        $Map = @{
            TrayName  = @{ DisplayType = 'Trays';      Property = 'TrayName' }
            PaperSize = @{ DisplayType = 'PaperSizes'; Property = 'PaperSizeName' }
            MediaType = @{ DisplayType = 'MediaTypes'; Property = 'MediaTypeName' }
        }[$parameterName]
        if (-not $Map) { return }
        $Values = try {
            @(Get-OMTypeTable -DriverType $Driver -DisplayType $Map.DisplayType -WarningAction SilentlyContinue |
                Select-Object -ExpandProperty $Map.Property)
        }
        catch { @() }
        New-OMCompletionResult -Value $Values -WordToComplete $wordToComplete -Label $parameterName
    }

    # Printer models (the model folder)
    Model = {
        param($commandName, $parameterName, $wordToComplete, $commandAst, $fakeBoundParameters)
        $Values = try {
            @(Get-ChildItem -LiteralPath ([System.IO.Path]::Combine($env:OMHOME, 'model')) -ErrorAction Stop |
                Select-Object -ExpandProperty Name)
        }
        catch { @() }
        New-OMCompletionResult -Value $Values -WordToComplete $wordToComplete -Label 'Model'
    }

    # Form types (the forms folder, without extensions)
    FormType = {
        param($commandName, $parameterName, $wordToComplete, $commandAst, $fakeBoundParameters)
        $Values = try {
            @(Get-ChildItem -LiteralPath ([System.IO.Path]::Combine($env:OMHOME, 'forms')) -ErrorAction Stop |
                Select-Object -ExpandProperty BaseName)
        }
        catch { @() }
        New-OMCompletionResult -Value $Values -WordToComplete $wordToComplete -Label 'FormType'
    }

    # Existing EPR (queue) names from the eps_map
    EPR = {
        param($commandName, $parameterName, $wordToComplete, $commandAst, $fakeBoundParameters)
        $Values = try { @((Get-OMEPSMap -WarningAction SilentlyContinue).EPSMap.EPR) } catch { @() }
        New-OMCompletionResult -Value $Values -WordToComplete $wordToComplete -Label 'EPR'
    }
}

# Completer name -> parameter name -> commands.  Use each command's real parameter name (not an alias).
$OMCompleterRegistrations = @(
    @{ Completer = 'Printer';     Parameter = 'Printer';     Commands = 'Connect-OMPrinterURL', 'Disable-OMPrinter', 'Enable-OMPrinter', 'Get-OMCaseSensitivePrinterName', 'Get-OMEPR', 'Get-OMPrinterConfiguration', 'New-OMEPR', 'Remove-OMPrinter', 'Remove-OMPrintJob', 'Send-OMTestPage', 'Set-OMPrinter', 'Set-OMPrinterRedirection', 'Sync-OMSecondaryPrinter' }
    @{ Completer = 'Printer';     Parameter = 'Destination'; Commands = 'Update-OMEPR' }
    @{ Completer = 'Printer';     Parameter = 'AltPrinter';  Commands = 'Set-OMPrinterRedirection' }
    @{ Completer = 'LandingZone'; Parameter = 'LandingZone'; Commands = 'New-OMPrinter', 'Set-OMPrinter' }
    @{ Completer = 'Driver';      Parameter = 'DriverName';  Commands = 'New-OMEPR', 'Update-OMEPR' }
    @{ Completer = 'Driver';      Parameter = 'Driver';      Commands = 'Get-OMEPR' }
    @{ Completer = 'Driver';      Parameter = 'DriverType';  Commands = 'Get-OMTypeTable' }
    @{ Completer = 'TypeTable';   Parameter = 'TrayName';    Commands = 'New-OMEPR', 'Update-OMEPR' }
    @{ Completer = 'TypeTable';   Parameter = 'PaperSize';   Commands = 'New-OMEPR', 'Update-OMEPR' }
    @{ Completer = 'TypeTable';   Parameter = 'MediaType';   Commands = 'New-OMEPR', 'Update-OMEPR' }
    @{ Completer = 'Model';       Parameter = 'Model';       Commands = 'New-OMPrinter', 'Set-OMPrinter' }
    @{ Completer = 'FormType';    Parameter = 'FormType';    Commands = 'New-OMPrinter', 'Set-OMPrinter' }
    @{ Completer = 'EPR';         Parameter = 'Queue';       Commands = 'Get-OMEPR', 'Update-OMEPR' }
)

foreach ($Registration in $OMCompleterRegistrations) {
    Register-ArgumentCompleter -CommandName $Registration.Commands -ParameterName $Registration.Parameter -ScriptBlock $OMCompleters[$Registration.Completer]
}
Remove-Variable -Name Registration, OMCompleterRegistrations -ErrorAction SilentlyContinue
