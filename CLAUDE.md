# CLAUDE.md

This file guides Claude Code (claude.ai/code) when it works in this repository.

## What this is

**OMPlus** is a PowerShell module (Windows PowerShell 5.1+, also runs on pwsh) for administering an
**OMPlus Delivery Manager** print environment from Plus Technologies. It wraps the vendor's own executables
(`lpadmin.exe`, `dccgrp`, `dccenable`/`dccdisable`, `dcccancel`, `dccreset`, `dcchealth`, `dccswitch`,
`dcctmserv`, `dmdestsync`, `pingmsg`) and edits OMPlus configuration files directly, mainly `eps_map`
and `types.conf`. Most commands only work on a real OMPlus server where `$env:OMHOME` is set
(for example `C:\Plus\OMPlus\server`), and many must run elevated.

There is no build step, no test suite and no CI. `README.md` is the user-facing reference for every Public
function (parameters, examples, and a table of removed/renamed functions). When you add, rename or remove a
Public function or parameter, update the README's function index, its section and, if needed, the
"Removed and renamed functions" table.

## Layout and loading

- `OMPlus.psd1`: the manifest. It has `FunctionsToExport = '*'`, so **every function defined in `Public\` and
  `Private\` is exported**. The Public/Private split is a convention, not something the module enforces.
- `OMPlus.psm1`: dot-sources `Private\*.ps1` and then `Public\*.ps1` (skipping `*.tests.ps1`), and defines the
  script-scope constants `$Script:CRLF`, `$Script:TAB` and `$Script:EPSHeader`.
- `Public\`: one user-facing function per file, with the file named after the function.
- `Private\`: helpers, plus `CSVForm.xaml` and a logo used by the WPF UI (`Show-XAML`).
- `Deprecated\`: old `*-OMPlusLocation` functions and `SubNetLocations.json`. **Not loaded** by the module.

To reload after editing: `Import-Module .\OMPlus.psd1 -Force`. The debugging tip in the `.psm1` comment
(`& (Get-Module OMPlus) { $Script:EPSHeader }`) shows how to inspect module-scope state.

## OMPlus domain concepts

- **Server roles** come from `Get-OMServerRole`, which checks where `eps_map` exists under `$env:OMHOME`:
  - `MPS`: primary Master Print Server (`system\eps_map`)
  - `TRN`: transform server (`constants\eps_map`)
  - `BKP`: secondary/backup MPS (`OMHOME` is set but there is no `eps_map`)
  - `NOT`: not an OMPlus server (`OMHOME` is unset)

  Functions start by checking the role and throw or warn when they run on the wrong kind of server.
- **Primary/secondary MPS** come from the private `Get-OMMPSServer`. It reads `system\pingMaster`
  (`none` means this server is the primary) and the `Backup=` line in `system\pingParms`. It replaced the old
  load-time globals (`$OMPrimaryMPS`, `$IsOMPLusPrimaryMPS`, and so on). Don't reintroduce module-load state.
- **eps_map**: a pipe-delimited file of EPIC print-queue (EPR) to OMPlus destination mappings. The field order
  is in `$Script:EPSHeader`:
  `Server|EPR|Destination|Driver|Tray|Duplex|Paper|RX|Media|`
  Tray, paper and media values are `!<id>` references into `types.conf`, which `Resolve-OMTypeName` translates.
- **types.conf**: XML (`/OMPLUS/PTYPE[@name=driver]/TRAYS/TRAY`, `PSIZE/PAPER`, `MTYPE/MEDIA`). XPath
  lookups are **case-sensitive** on the driver name.
- **Printers** are created and changed with `lpadmin.exe` (`New-OMPrinter`, `Set-OMPrinter`). The
  printer definitions are under `$env:OMHOME\printers`, models under `model\`, and forms under `forms\`.

## Rules to follow when editing

### eps_map handling (critical: production print routing depends on it)

- Read it only with `Get-OMEPSMap`. It returns `@{ Preamble; EPSMap; FilePath; TimeStamp }`.
- Build lines only with `ConvertTo-OMEPSLine`, passing each field by name (`-Server`, `-EPR`, `-Destination`, `-Driver`,
  `-Tray`, `-Duplex`, `-Paper`, `-RX`, `-Media`) or piping a record from `Get-OMEPSMap`. A record is exactly the nine
  fields joined with `|`, with no extra separator: `server01|printer01|printer01|HPUPD5|!1|Vertical|!1|n|` (Media is
  empty there, which is why the line ends in `|`). Never add or drop a field.
- Writers (`New-OMEPR`, `Update-OMEPR`, `Remove-OMEPR`) follow this pattern; copy it:
  1. Check the server role.
  2. Back up first with `New-OMEPSMapBackup` (it returns a bool, and the caller throws on failure).
  3. Read the map and remember its timestamp/`Get-Item` state, so a change made while the command runs is detected.
  4. Use `$PSCmdlet.ShouldProcess(...)` before writing.
  5. Write to a temp file in the **same folder** (UTF-8 **without BOM**), then swap it in with a rename.
- `Remove-OMEPR` refuses to remove more than 1% of records unless `-OverrideWarning` is given. Keep safety
  thresholds like this one.

### Argument completers

- All tab completion lives in `Private\ArgumentCompleters.ps1` and is registered with `Register-ArgumentCompleter`.
  **Do not add `[ArgumentCompleter()]` attributes to Public parameters.** Add the command and its *real*
  parameter name (not an alias) to `$OMCompleterRegistrations` instead.
- Completers must swallow errors (`try { } catch { @() }`) so that pressing Tab on a non-OMPlus machine never prints anything.

### General conventions

- Use `[CmdletBinding(SupportsShouldProcess)]` on anything that changes state. Many commands support `-WhatIf`.
- Build paths with `[System.IO.Path]::Combine($env:OMHOME, ...)` and test them with `-LiteralPath`.
- Every function has full comment-based help (SYNOPSIS, DESCRIPTION, PARAMETER, EXAMPLE, OUTPUTS, NOTES).
  Keep it accurate when behavior changes.
- Format messages with `-f` (for example `'... {0}' -f $x`). Use `Write-Verbose`, `Write-Warning` and
  `Write-Error`, not `Write-Host`.
- Put user-supplied text that goes inside a quoted `lpadmin` argument through `ConvertTo-SafeArg`
  (it strips `"`). Parse numeric text parameters with `Resolve-OMNumber` and yes/no text with `ConvertTo-OMBoolean`.
- Check elevation with `Test-AdministratorRole` before calling `lpadmin.exe`. Run external tools with
  `Start-Process` or the call operator, capture the exit code and stderr, and report failures with `Write-Error`.
- Line endings are CRLF. `.gitattributes` enforces this, so keep new files CRLF.
- PowerShell 5.1 compatibility matters: avoid pwsh-only syntax (`??`, `?.`, ternary, `&&`, `-Parallel`).

## Known quirks and overlap

- `Enable-OMServer`/`Disable-OMServer` use `Get-OMServerRoleService` to pick the services. They replaced
  `Enable/Disable-OMPrimaryMPS`, `Enable/Disable-OMTransformServer` and `Enable/Disable-OMPlusServer`.
- `Update-OMPlusTypesConf` loads `$Script:TypesConf`, but most functions read `types.conf` from disk themselves.
- There is no cached printer list. `Get-OMInitialPrinterConfiguration` and `Update-OMCurrentPrinterList`, which kept
  `$Script:CurrentOMPrinterList`, were removed. Use `Get-OMPrinterConfiguration -Property *` to read a printer's full
  configuration.
- `Show-OMPlusHealthCheck` is a work in progress. It tries to restart itself elevated and needs remoting to every server.
- `Public\Test-Port.ps1`, `Test-PrinterPorts.ps1` and `Send-OMTestZPLPage.ps1` are generic network helpers, not
  OMPlus-specific.
- Printer parameters are named `-Printer`, with `PrinterName` kept as an alias for existing scripts. Result objects still
  have a `PrinterName` property.
- Some comment-based help examples are stale. For example, `Disable-OMPrinter`'s example calls `Enable-OMPrinter`. Trust
  the param blocks.
