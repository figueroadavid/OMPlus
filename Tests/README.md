# Pester tests for the OMPlus module

Most files test one function or private helper. `OMServerState.Tests.ps1` covers the three service functions, and `PrinterParameter.Tests.ps1` covers `-Printer` and its `PrinterName` alias across the module. Not every function has tests. They all share `TestHelpers.ps1`.
`Conventions.Tests.ps1` reads the source files with the PowerShell parser and checks the module's own rules: no `HKLM:` or `HKCU:` drives, no nested copies of helpers, Windows PowerShell 5.1 syntax only, and so on.

## Running them

You need Pester 5. The Pester 3.4 that comes with Windows can't run these files.

```powershell
Install-Module -Name Pester -MinimumVersion 5.5 -Scope CurrentUser -Force -SkipPublisherCheck
Invoke-Pester -Path .\Tests -Output Detailed
```

Use `powershell -NonInteractive` (or `pwsh -NonInteractive`) for the full set. Then a missing mandatory parameter fails its test instead of stopping the run at a prompt.

To run one file:

```powershell
Invoke-Pester -Path .\Tests\New-OMPrinter.Tests.ps1 -Output Detailed
```

The tests load the module's own files from `..\Public` and `..\Private`, so they always test the current code. The location is set by `$script:OMSourceRoot` near the top of `TestHelpers.ps1`. If a function starts calling another helper, add that helper to the `Get-OMSource` line in its test file.

The tests don't need an OMPlus server, and they don't need an elevated prompt.

## Nothing touches a real OMPlus system

- **OMHOME:** each file points `$env:OMHOME` at a fake OMPlus folder under Pester's `$TestDrive` and sets it back afterwards. The fake folder has system, constants, bin, printers, model and forms folders, empty `.exe` files, an eps_map and a small types.conf.
- **Programs and services:** `Start-Process` is always mocked, so lpadmin, dcccancel and dccreset never run. `TestHelpers.ps1` also replaces these with versions that throw, so a missing mock fails the test instead of doing anything:
  - `Start-Process`, `Get-Service`, `Set-Service`, `Stop-Service`, `Start-Service`, `Get-CimInstance`
  - module functions: `Get-OMPrinterList`, `Get-OMEPSMap`, `New-OMEPSMapBackup`, `Update-OMTransformServer`, `Test-Port`
- **dccgrp.exe:** `Get-OMJobCountByStatus` runs it by its full path with `&`, and `Mock` can't catch that. So the test makes an alias whose name is the full path to the fake dccgrp.exe. The alias points at a fake function that records the arguments and sets `$LASTEXITCODE`. PowerShell looks up aliases before files, so the real program never runs.
- **Registry:** `Get-ItemProperty` is mocked for `Connect-OMPrinterURL`.
- **DNS:**
  - `New-OMPrinter` tests use IP addresses, because its IPAddress check does a DNS lookup for names.
  - `New-OMEPR` tests always pass `-ServerName`, because its default looks up this computer's DNS name.
- **Elevation:** when each source file is loaded, the elevation check is swapped for `Get-OMTestPrincipal`, so a test can run as admin or as not admin. Only the loaded copy changes. Your files on disk stay as they are.

## Last run

All 889 tests pass with Pester 5.7.1, in both Windows PowerShell 5.1 and PowerShell 7.
