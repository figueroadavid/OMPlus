# Shared setup for the OMPlus Pester 5 tests.
# Dot-source it at the top of each test file's BeforeAll:   . (Join-Path $PSScriptRoot 'TestHelpers.ps1')
#
# Nothing here, and nothing in the tests, runs a real OMPlus tool or touches a real OMPlus server:
#  - Start-Process, the service cmdlets and Get-CimInstance are replaced by stubs that throw if a test
#    forgets to mock them, so a missing mock fails the test instead of running anything.
#  - The module helpers that have no source in the tests folder (Get-OMPrinterList, Get-OMEPSMap,
#    New-OMEPSMapBackup, Update-OMTransformServer, Test-Port) are stubs that throw unless mocked.
#  - $env:OMHOME points at a fake OMPlus tree under $TestDrive, built by New-OMTestHome.
#  - The elevation check ([Security.Principal.WindowsPrincipal]...) is swapped for Get-OMTestPrincipal
#    when the source is loaded, so the tests run without an elevated prompt and on any OS, and can test
#    both the elevated and the not-elevated paths. The module files on disk are not changed.

$script:OMSourceRoot = [System.IO.Path]::GetFullPath([System.IO.Path]::Combine($PSScriptRoot, '..'))
$script:OnWindows    = ($PSVersionTable.PSEdition -eq 'Desktop') -or ($IsWindows -eq $true)

# The module sets this constant in OMPlus.psm1, which the tests do not load; ConvertTo-OMEPSLine needs it
$script:EPSHeader = 'Server','EPR','Destination','Driver','Tray','Duplex','Paper','RX','Media'

# Returns ONE script block with the requested source files, for the caller to dot-source:
#   . (Get-OMSource 'New-OMPrinter', 'ConvertTo-OMBoolean')
# Dot-sourcing the result defines the functions in the test's own scope, where Pester can mock what they call.
function Get-OMSource {
    param([Parameter(Mandatory)][string[]]$Name)

    $Parts = foreach ($Item in $Name) {
        $Candidates = @(
            [System.IO.Path]::Combine($script:OMSourceRoot, 'Public', ('{0}.ps1' -f $Item)),
            [System.IO.Path]::Combine($script:OMSourceRoot, 'Private', ('{0}.ps1' -f $Item))
        )
        $File = $Candidates | Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } | Select-Object -First 1
        if (-not $File) {
            throw ('Source file for {0} not found under {1}' -f $Item, $script:OMSourceRoot)
        }
        $Text = [System.IO.File]::ReadAllText($File)
        # Swap the elevation check for a function the tests can mock (see the notes at the top)
        $Text = $Text.Replace('[Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()', '(Get-OMTestPrincipal)')
        $Text
    }
    [scriptblock]::Create(($Parts -join [Environment]::NewLine))
}

# Stand-in for the current Windows principal. Mock it to test the not-elevated path:
#   Mock Get-OMTestPrincipal { New-OMTestPrincipal -IsAdmin $false }
function New-OMTestPrincipal {
    param([bool]$IsAdmin = $true)
    $Principal = [pscustomobject]@{ IsAdmin = $IsAdmin }
    $Principal | Add-Member -MemberType ScriptMethod -Name IsInRole -Value { param($Role) $this.IsAdmin }
    $Principal
}
function Get-OMTestPrincipal { New-OMTestPrincipal -IsAdmin $true }

# ---- Stubs: these throw unless a test mocks them, so nothing real can run by accident ----
function Get-OMPrinterList        { param([string]$Filter) throw 'Get-OMPrinterList was called without a mock' }
function Get-OMEPSMap             { param() throw 'Get-OMEPSMap was called without a mock' }
function New-OMEPSMapBackup       { param() throw 'New-OMEPSMapBackup was called without a mock' }
function Update-OMTransformServer { param() throw 'Update-OMTransformServer was called without a mock' }
function Test-Port                { param([string]$ComputerName, [int]$TCPPort, [int]$TimeoutInMs) throw 'Test-Port was called without a mock' }

# Stand-ins for module functions that a test does not load. A test that loads the real one with
# Get-OMSource (after dot-sourcing this file) replaces the stand-in.
function Get-OMServerRole               { param() throw 'Get-OMServerRole was called without a mock' }
function Get-OMCaseSensitivePrinterName { param([Alias('PrinterName')][string]$Printer) throw 'Get-OMCaseSensitivePrinterName was called without a mock' }
function Get-OMPrinterConfiguration     { param([Alias('PrinterName')][string[]]$Printer, [string[]]$Property) throw 'Get-OMPrinterConfiguration was called without a mock' }
function Get-OMDriverNames              { param([switch]$Sorted, [switch]$GetTimeStamp) throw 'Get-OMDriverNames was called without a mock' }
function Get-OMTypeTable                { param([Alias('DriverName')][string]$DriverType, [Alias('DisplayType')][string]$Display, [string]$SortBy) throw 'Get-OMTypeTable was called without a mock' }
function Get-OMServerRoleService        { param() throw 'Get-OMServerRoleService was called without a mock' }
function Remove-OMEPR {
    [CmdletBinding(SupportsShouldProcess)]
    param([string]$LocateBy, [string[]]$SearchTerm, [switch]$DoNotAppend, [switch]$SaveRemovedRecords, [switch]$OverrideWarning)
    throw 'Remove-OMEPR was called without a mock'
}

function Start-Process {
    [CmdletBinding()]
    param(
        [Parameter(Position = 0)][string]$FilePath,
        [Parameter(Position = 1)][string[]]$ArgumentList,
        [switch]$Wait, [switch]$PassThru, [switch]$NoNewWindow,
        [string]$RedirectStandardOutput, [string]$RedirectStandardError, [string]$Verb, [string]$WorkingDirectory
    )
    throw ('Start-Process was called without a mock: {0} {1}' -f $FilePath, ($ArgumentList -join ' '))
}
function Get-Service     { [CmdletBinding()] param([Parameter(Position = 0)][string[]]$Name) throw 'Get-Service was called without a mock' }
function Set-Service     { [CmdletBinding()] param([Parameter(Position = 0)][string]$Name, [string]$StartupType) throw 'Set-Service was called without a mock' }
function Stop-Service    { [CmdletBinding()] param([Parameter(Position = 0)][string[]]$Name, [switch]$Force) throw 'Stop-Service was called without a mock' }
function Start-Service   { [CmdletBinding()] param([Parameter(Position = 0)][string[]]$Name) throw 'Start-Service was called without a mock' }
function Get-CimInstance { [CmdletBinding()] param([string]$ClassName, [string]$Filter) throw 'Get-CimInstance was called without a mock' }

# A finished process as Start-Process -PassThru would return it
function New-OMTestProcess {
    param([int]$ExitCode = 0)
    [pscustomobject]@{ ExitCode = $ExitCode }
}

# Builds a fake OMPlus tree and returns its path. Tool files (lpadmin.exe and the dcc tools) are empty
# placeholders so Test-Path succeeds; they are never run, because Start-Process is always mocked.
function New-OMTestHome {
    param(
        [Parameter(Mandatory)][string]$Root,
        [ValidateSet('MPS', 'TRN', 'BKP')][string]$Role = 'MPS',
        [string[]]$Printers = @(),
        [string[]]$Models = @('omstandard.js'),
        [string[]]$ToolFolders = @('bin')
    )
    $Home_ = [System.IO.Path]::Combine($Root, ('OMPlus_{0}' -f [guid]::NewGuid().ToString('N')), 'Server')
    foreach ($Folder in 'system', 'constants', 'bin', 'printers', 'model', 'forms') {
        $null = New-Item -ItemType Directory -Path ([System.IO.Path]::Combine($Home_, $Folder)) -Force
    }
    foreach ($Folder in $ToolFolders) {
        foreach ($Tool in 'lpadmin.exe', 'dccgrp.exe', 'dcccancel.exe', 'dccreset.exe') {
            $null = New-Item -ItemType File -Path ([System.IO.Path]::Combine($Home_, $Folder, $Tool)) -Force
        }
    }
    foreach ($Model in $Models) {
        $null = New-Item -ItemType File -Path ([System.IO.Path]::Combine($Home_, 'model', $Model)) -Force
    }
    foreach ($Printer in $Printers) {
        $null = New-Item -ItemType Directory -Path ([System.IO.Path]::Combine($Home_, 'printers', $Printer)) -Force
    }
    switch ($Role) {
        'MPS' { Set-Content -LiteralPath ([System.IO.Path]::Combine($Home_, 'system', 'eps_map')) -Value '#Server|PrinterPath|Queue|CType|Tray|Duplex|Size|RX|Media' }
        'TRN' { Set-Content -LiteralPath ([System.IO.Path]::Combine($Home_, 'constants', 'eps_map')) -Value '#Server|PrinterPath|Queue|CType|Tray|Duplex|Size|RX|Media' }
    }
    $Home_
}

# One eps_map record with the property names Get-OMEPSMap uses (in field order)
function New-OMTestEPSRecord {
    param([string]$Server = 'srv1.domain.local', [string]$EPR, [string]$Destination, [string]$Driver = 'LexUPDv2',
          [string]$Tray = '!1', [string]$Duplex = '', [string]$Paper = '!1', [string]$RX = 'n', [string]$Media = '')
    [pscustomobject][ordered]@{
        Server = $Server; EPR = $EPR; Destination = $Destination; Driver = $Driver
        Tray = $Tray; Duplex = $Duplex; Paper = $Paper; RX = $RX; Media = $Media
    }
}

# Reads an eps_map file into the shape Get-OMEPSMap returns (.EPSMap records, .Preamble, .FilePath),
# so a mock of Get-OMEPSMap can serve a real file under $TestDrive
function Read-OMTestEPSMap {
    param([Parameter(Mandatory)][string]$Path)
    $Lines    = @(Get-Content -LiteralPath $Path)
    $Preamble = @($Lines | Where-Object { $_ -match '^\s*#' })
    $Records  = foreach ($Line in $Lines) {
        if ([string]::IsNullOrWhiteSpace($Line) -or $Line -match '^\s*#') { continue }
        $F = $Line.Split('|')
        New-OMTestEPSRecord -Server $F[0] -EPR $F[1] -Destination $F[2] -Driver $F[3] -Tray $F[4] -Duplex $F[5] -Paper $F[6] -RX $F[7] -Media $(if ($F.Count -gt 8) { $F[8] } else { '' })
    }
    [pscustomobject]@{ EPSMap = @($Records); Preamble = $Preamble; FilePath = $Path }
}

# A small types.conf with two drivers, for Get-OMTypeTable, Get-OMEPR and New-OMEPR
function New-OMTestTypesConf {
    param([Parameter(Mandatory)][string]$Path)
    $Xml = @'
<?xml version="1.0"?>
<OMPLUS>
  <PTYPE name="LexUPDv2">
    <TRAYS>
      <TRAY id="1">Tray 1</TRAY>
      <TRAY id="2"> Tray 2 </TRAY>
      <TRAY id="257">Tray 4</TRAY>
      <TRAY id="x9">Broken Tray</TRAY>
    </TRAYS>
    <PSIZE>
      <PAPER id="1">Letter</PAPER>
      <PAPER id="5">Legal</PAPER>
    </PSIZE>
    <MTYPE>
      <MEDIA id="257">Plain</MEDIA>
      <MEDIA id="260">Labels</MEDIA>
    </MTYPE>
  </PTYPE>
  <PTYPE name="HPUPD6">
    <TRAYS>
      <TRAY id="259">Tray 1</TRAY>
    </TRAYS>
    <PSIZE>
      <PAPER id="1">Letter</PAPER>
    </PSIZE>
    <MTYPE>
      <MEDIA id="1">Plain</MEDIA>
    </MTYPE>
  </PTYPE>
</OMPLUS>
'@
    Set-Content -LiteralPath $Path -Value $Xml
}
