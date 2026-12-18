# OMPlus Delivery Manager PowerShell Module
<!-- markdownlint-disable MD024 -->
<!-- markdownlint-disable MD033 -->
<!-- markdownlint-disable MD060 -->

![OMPlusLogo](/Private/logo-plustechnologies.webp)

A PowerShell wrapper for [OMPlus Delivery Manager for Windows](https://www.plustechnologies.com).

The module gives PowerShell-friendly commands for the OMPlus command-line utilities (`lpadmin`, `dccgrp`,
`dccenable`, `dccdisable`, `dcccancel`, `dccreset`, `dccswitch`, `dmdestsync`, `pingmsg` and others). It also
adds features the utilities do not have, such as safe editing of the `eps_map` file, lookups in
`types.conf`, bulk printer creation and health checks.

- [Requirements](#requirements)
- [Getting started](#getting-started)
- [Server roles](#server-roles)
- [Function index](#function-index)
- [Functions](#functions)
- [Removed and renamed functions](#removed-and-renamed-functions)
- [Known issues](#known-issues)

## Requirements

- Windows PowerShell 5.1 or PowerShell 7+.
- An OMPlus server with the `OMHOME` environment variable set (for example `C:\Plus\OMPlus\server`).
  Most commands throw or warn when run anywhere else.
- An elevated (Run as Administrator) session for anything that changes printers, services or the `eps_map`.
- PowerShell remoting (WinRM) between OMPlus servers for `Update-OMTransformServer` (and the commands that run it:
  `Remove-OMEPR`, `Remove-OMDuplicateEPR`, `Remove-OMPrinter -RemoveEPRs`, and `New-OMEPR`/`Update-OMEPR` with their transform
  switches), `Remove-OMSecondaryMPSPrinter` and `Show-OMPlusHealthCheck`.

## Getting started

```powershell
Import-Module C:\Path\To\OMPlus\OMPlus.psd1
Get-Command -Module OMPlus
Get-Help New-OMPrinter -Full
```

Every function also has comment-based help (`Get-Help <command> -Full`). A few of the help examples are out of date;
if they differ from this README, check the parameters with `Get-Command <command> -Syntax`.

**Tab completion.** Printer names, EPR queue names, driver names, trays, paper sizes, media types, models,
form types and landing zones tab-complete from the live server. Tray, paper size and media type
completion is based on the `-DriverName` already typed.

**Safety.** Commands that change state support `-WhatIf` and `-Confirm` where noted. Every command
that writes the `eps_map` backs it up first (unless `Update-OMEPR -DoNotBackup` is used; see
[New-OMEPSMapBackup](#new-omepsmapbackup)). Commands that change or remove records swap in the new file with a rename, so
OMPlus never reads a half-written file. `New-OMEPR -Append` adds its records to the end of the live file instead.

## Server roles

Many commands only work on certain servers. `Get-OMServerRole` identifies the role of the local server:

| Role  | Meaning | Identified by |
| :---- | :------ | :------------ |
| `MPS` | Primary Master Print Server | `%OMHOME%\system\eps_map` exists |
| `TRN` | Transform server | `%OMHOME%\constants\eps_map` exists |
| `BKP` | Secondary (backup) MPS | `OMHOME` is set, but there is no `eps_map` |
| `NOT` | Not an OMPlus server | `OMHOME` is not set |

Changes to printers and EPR records are only made on the primary MPS. Afterwards, run
`Update-OMTransformServer` (or use the `-UpdateTransform`/`-UpdateTransformServer` switch) so the transform servers pick up the
new `eps_map`.

## Function index

| Area | Functions |
| :--- | :-------- |
| **Server** | [Disable-OMServer](#disable-omserver), [Enable-OMServer](#enable-omserver), [Get-OMServerRole](#get-omserverrole), [Get-OMServerRoleService](#get-omserverroleservice), [Show-OMPlusHealthCheck](#show-omplushealthcheck) |
| **Printers** | [Connect-OMPrinterURL](#connect-omprinterurl), [Disable-OMPrinter](#disable-omprinter), [Enable-OMPrinter](#enable-omprinter), [Get-OMCaseSensitivePrinterName](#get-omcasesensitiveprintername), [Get-OMDisabledDestination](#get-omdisableddestination), [Get-OMPrinterConfiguration](#get-omprinterconfiguration), [Get-OMPrinterList](#get-omprinterlist), [New-OMPrinter](#new-omprinter), [Remove-OMPrinter](#remove-omprinter), [Send-OMTestPage](#send-omtestpage), [Set-OMPrinter](#set-omprinter), [Set-OMPrinterRedirection](#set-omprinterredirection) |
| **Bulk import** | [New-OMBulkImport](#new-ombulkimport), [New-OMSampleBulkImportFile](#new-omsamplebulkimportfile) |
| **EPR records / eps_map** | [Get-OMEPR](#get-omepr), [Get-OMEPSMap](#get-omepsmap), [New-OMEPR](#new-omepr), [New-OMEPSMapBackup](#new-omepsmapbackup), [Remove-OMDuplicateEPR](#remove-omduplicateepr), [Remove-OMEPR](#remove-omepr), [Update-OMEPR](#update-omepr), [Update-OMTransformServer](#update-omtransformserver) |
| **Drivers / types.conf** | [Get-OMDriverNames](#get-omdrivernames), [Get-OMTypeTable](#get-omtypetable), [Update-OMPlusTypesConf](#update-omplustypesconf) |
| **Print jobs** | [Get-OMJobCountByStatus](#get-omjobcountbystatus), [Remove-OMPrintJob](#remove-omprintjob) |
| **Primary / secondary MPS** | [Remove-OMSecondaryMPSPrinter](#remove-omsecondarympsprinter), [Sync-OMSecondaryPrinter](#sync-omsecondaryprinter) |
| **Network testing** | [Send-OMTestZPLPage](#send-omtestzplpage), [Test-Port](#test-port), [Test-PrinterPorts](#test-printerports) |

## Functions

Functions are listed alphabetically. Required parameters are marked **(required)**.

Printer names are passed with `-Printer`. The old name, `-PrinterName`, still works as an alias on every command that used it.

---

### Connect-OMPrinterURL

Reads each printer's configured status URL and opens it in a web browser, with a delay between printers.

| Parameter | Description |
| :-------- | :---------- |
| `Printer` | **(required)** One or more printers. Accepts pipeline input. |
| `DelayBetweenPrintersInMS` | Delay between opening each page, 0–60000 ms. Default `500`. |
| `SafetyThreshold` | Maximum number of pages to open in one run, 1–100. Default `10`. |
| `UseThisBrowser` | `MSEdge`, `Chrome`, `FireFox` or `default` (the default). Naming a browser opens it in private/incognito mode. |

```powershell
PS C:\> Connect-OMPrinterURL -Printer Printer1, Printer2
PS C:\> Connect-OMPrinterURL -Printer PRINTER01 -UseThisBrowser Chrome
```

[Back to top](#function-index)

---

### Disable-OMPrinter

Disables printers with `dccdisable.exe`. Names are matched exactly (ignoring case). A printer that does not
exist is skipped with a warning.

| Parameter | Description |
| :-------- | :---------- |
| `Printer` | **(required)** One or more printer names. Accepts pipeline input by property name (`Printer` or `PrinterName`). |
| `IntervalInMS` | Delay between printers to keep CPU use low, 100–10000 ms. Default `500`. |
| `ShowProgress` | Shows a progress bar. |

```powershell
PS C:\> Disable-OMPrinter -Printer PRINTER01, PRINTER02
```

[Back to top](#function-index)

---

### Disable-OMServer

Takes the local OMPlus server offline. It detects the role and disables, then stops, the matching service:

- **MPS:** `ompServ`, so jobs route to the secondary MPS.
- **TRN:** `OMIppServ` and/or `OMSpoolServ`, whichever are installed.
- **BKP:** nothing is changed; the secondary is disabled automatically when the primary is enabled.

Supports `-WhatIf` and `-Confirm`, and must run elevated. It returns one object per service with `ComputerName`, `Role`,
`Service`, `StartType`, `Status` and `Success`. It replaces `Disable-OMPrimaryMPS` and `Disable-OMTransformServer`.

```powershell
PS C:\> Disable-OMServer -WhatIf
PS C:\> Disable-OMServer -Confirm:$false     # scripted maintenance
```

[Back to top](#function-index)

---

### Enable-OMPrinter

Enables previously disabled printers with `dccenable.exe`.

| Parameter | Description |
| :-------- | :---------- |
| `Printer` | **(required)** One or more printer names. Accepts pipeline input by property name (`Printer` or `PrinterName`). |
| `IntervalInMS` | Delay between printers, 100–10000 ms. Default `500`. |
| `ShowProgress` | Shows a progress bar. |

```powershell
PS C:\> Enable-OMPrinter -Printer PRINTER01
PS C:\> Enable-OMPrinter -Printer (Get-OMDisabledDestination) -ShowProgress
```

[Back to top](#function-index)

---

### Enable-OMServer

The reverse of `Disable-OMServer`. It sets the role's service(s) to the chosen startup type, starts them and waits for
the Running state. It does nothing on the secondary MPS. Supports `-WhatIf` and `-Confirm`, and must run elevated.
It replaces `Enable-OMPrimaryMPS` and `Enable-OMTransformServer`.

| Parameter | Description |
| :-------- | :---------- |
| `StartupType` | `Automatic` (the default) or `Manual`. |
| `TimeoutSeconds` | How long to wait for each service to reach Running, 5–600. Default `60`. |

```powershell
PS C:\> Enable-OMServer -Verbose
PS C:\> Enable-OMServer -StartupType Manual
```

[Back to top](#function-index)

---

### Get-OMCaseSensitivePrinterName

Returns a printer's name in the exact case it was created with; most OMPlus utilities are case-sensitive.
Wildcards are supported. An unknown name returns nothing.

| Parameter | Description |
| :-------- | :---------- |
| `Printer` | **(required)** The printer name or wildcard pattern (not case-sensitive). Alias: `PrinterName`. |

```powershell
PS C:\> Get-OMCaseSensitivePrinterName -Printer lab-9-240
LAB-9-240

PS C:\> Get-OMCaseSensitivePrinterName -Printer printer?5
PRINTER05
PRINTER15
```

[Back to top](#function-index)

---

### Get-OMDisabledDestination

Lists printers whose configuration shows them as disabled, and either displays the list or emails it.

| Parameter | Description |
| :-------- | :---------- |
| `Output` | `Display` (the default) or `Email`. |
| `SMTPFrom` | Sender address. Default `DisabledMonitor_<computer>@domain.tld`. |
| `SMTPTo` | One or more recipient addresses. |
| `SMTPSubject` | Subject line. Default `Disabled print queues on <computer>`. |
| `SMTPServer` | Mail server. |
| `SMTPPort` | SMTP port. Default `25`. |
| `SendEmailEvenIfNoDisabledPrinters` | Sends the email even when nothing is disabled (useful for scheduled tasks). |
| `ShowProgress` | Shows a progress bar while printers are checked. |

```powershell
PS C:\> Get-OMDisabledDestination
PRINTER01
PRINTER04

PS C:\> Get-OMDisabledDestination -Output Email -SMTPTo ops@contoso.com -SMTPServer smtp.contoso.com
```

[Back to top](#function-index)

---

### Get-OMDriverNames

Returns the OMPlus driver types from `OM_EPS_WIN_Queues.csv` as one ordered hashtable. Each key is the driver name used in the
`eps_map`, and the value is the Windows driver used on the transform servers. Use `(Get-OMDriverNames).Keys` to get just the
names, or `(Get-OMDriverNames)['HPUPD6']` to look one up.

If a driver is listed twice, the first entry is kept and a warning is shown. The command works on the primary MPS and on transform
servers. It throws on any other server, or if the file is missing.

| Parameter | Description |
| :-------- | :---------- |
| `Sorted` | Sorts by driver name. |
| `GetTimeStamp` | Also shows the timestamp of the driver list. It goes to the information stream, so it is never part of the output. |

```powershell
PS C:\> Get-OMDriverNames -Sorted
Name                           Value
----                           -----
DellOPDPCL5                    Dell Open Print Driver (PCL 5)
HPUPD5                         HP Universal Printing PCL 5
HPUPD6                         HP Universal Printing PCL 6
HPUPDPS7                       HP Universal Printing PS (v7.0.0)
LexUPDv2                       Lexmark Universal v2
```

[Back to top](#function-index)

---

### Get-OMEPR

Returns EPR (Epic Print Record) entries from the `eps_map`, searched by any of their fields. Every field given must
match, and by default each must match exactly (ignoring case). With no field given, every record is returned. Use `none`
to find records where a field is empty (for example `-Media none`).

| Parameter | Description |
| :-------- | :---------- |
| `Printer` | The OMPlus destination/printer; returns every queue for it. Taken from the pipeline by property name. Aliases: `Destination`, `OMQueue`. |
| `Queue` | The EPR queue name. Taken from the pipeline by property name. Alias: `EPR`. |
| `Server` | The server field of the record. |
| `Driver` | The driver type, as named in `types.conf`. |
| `Tray` | The tray, by its ID (`!260`) or by its `types.conf` name for the record's driver (`Tray 2`). |
| `Duplex` | The duplex setting, by its eps_map value (`Horizontal`, `Vertical`) or its Java client name (`Short Edge`, `Long Edge`). |
| `Paper` | The paper size, by its ID (`!1`) or by its `types.conf` name (`Letter`). |
| `RX` | The RX flag (`y` or `n`). |
| `Media` | The media type, by its ID (`!257`) or by its `types.conf` name (`Labels`). |
| `RetrieveNames` | Translates tray, paper size and media IDs into their `types.conf` names, and shows duplex as Short Edge/Long Edge, as in the Java client. Reads `system\types.conf` on the primary MPS and `constants\types.conf` on a transform server; if the file is missing, a warning is shown and the IDs are returned. |
| `UseRegex` | Matches every field given as a regular expression anywhere in the field. |

```powershell
PS C:\> Get-OMEPR -Printer PRINTER01 | Format-Table -AutoSize
Server                    Queue           Printer     Driver      Tray    Duplex  Paper   RX  Media
------                    -----           -------     ------      ----    ------  -----   --  -----
servername.domain.local   PRINTER01       PRINTER01   LexUPDv2    !1              !1      n
servername.domain.local   PRINTER01-RX    PRINTER01   LexUPDv2    !2              !1      n

PS C:\> Get-OMEPR -Queue PRINTER01-RX -RetrieveNames | Format-Table -AutoSize
Server                    Queue           Printer     Driver      Tray    Duplex  Paper   RX  Media
------                    -----           -------     ------      ----    ------  -----   --  -----
servername.domain.local   PRINTER01-RX    PRINTER01   LexUPDv2    Tray 2  none    Letter  n   none

PS C:\> Get-OMEPR -Driver LexUPDv2 -Tray 'Tray 2' -RX y      # LexUPDv2 EPRs on Tray 2 marked RX
PS C:\> Get-OMEPR -Media none -Duplex 'Long Edge'         # no media type, duplex on the long edge
```

Tray, paper and media names are looked up in `types.conf`. If it is missing, a warning is shown and those fields are
only matched by their IDs.

[Back to top](#function-index)

---

### Get-OMEPSMap

Reads the `eps_map` and returns a hashtable:

```powershell
@{
    Preamble  = <the comment lines of the file>
    EPSMap    = <list of records, one pscustomobject per line>
    FilePath  = <the path of the file read>
    TimeStamp = <the file's LastWriteTime when it was read>
}
```

Each record has the properties `Server`, `EPR`, `Destination`, `Driver`, `Tray`, `Duplex`, `Paper`, `RX`
and `Media`. In the file, a record is the nine fields joined with `|`. Media is last and is empty when no media type is set, so
such a line ends in `|`. A line with fewer than nine fields leaves the missing fields empty. By default the file is `system\eps_map` on the primary MPS or `constants\eps_map` on a
transform server. It throws on the secondary MPS.

| Parameter | Description |
| :-------- | :---------- |
| `FilePath` | Read a different `eps_map` file, such as a backup copy. |

```powershell
PS C:\> $Map = Get-OMEPSMap
PS C:\> $Map.EPSMap[0]
Server      : server.domain.local
EPR         : Printer01
Destination : Printer01
Driver      : DellOPDPCL5
Tray        : !260
Duplex      :
Paper       : !1
RX          : n
Media       :

PS C:\> (Get-OMEPSMap -FilePath D:\Backup\eps_map.20261209_0900).EPSMap.Count
```

[Back to top](#function-index)

---

### Get-OMJobCountByStatus

Uses `dccgrp.exe` to count the jobs in each status. Returns a hashtable.

| Parameter | Description |
| :-------- | :---------- |
| `Status` | One or more of `activ, busy, can, cmplt, faild, faxed, fpend, held, intrd, maild, partl, prntd, proc, purg, ready, retry, sent, spool, susp, timed, xfer, Change Password, 2big, 2dumb`, or `all`/`*`. Default `ready, can, intrd, prntd`. The old names `active` and `malid` are still accepted. |
| `Sorted` | Sorts the result alphabetically. |

```powershell
PS C:\> Get-OMJobCountByStatus -Status prntd, ready
Name                           Value
----                           -----
prntd                          133
ready                          17
```

[Back to top](#function-index)

---

### Get-OMPrinterConfiguration

Reads printer configuration files and returns one object per printer. The printer's name is always added
as `Printer`. By default the result shows `Printer`, `IPAddress`, `TCPPort` and `LPRPort`.

| Parameter | Description |
| :-------- | :---------- |
| `Printer` | **(required)** One or more printer names. Alias: `PrinterName`. Accepts pipeline input. |
| `Property` | One or more properties to return, or `All`/`*`. Available: `Mode, Device, IPAddress, TCPPort, LPRPort, Stty, Filter, User_Filter, Def_form, Form, Accept, Accepttime, Acceptreason, Enable, Enabletime, Enablereason, Metering, Model, Filebreak, Copybreak, Banner, Lf_crlf, Close_delay, Writetime, Opentime, Purgetime, Draintime, Terminfo, Pcap, URL, CMD1, Comments, Support, Xtable, Notify_flag, Notify_info, Two_way_protocol, Two_way_address, Alt_dest, Sw_dest, Page_limit, Data_types, FO, HD, PG, LG, DC, CP, RT, EM, PT, PD, LZ, CA, RX, OP`. |

```powershell
PS C:\> Get-OMPrinterConfiguration -Printer Printer01
Printer   IPAddress    TCPPort LPRPort
-------   ---------    ------- -------
Printer01 10.0.0.1     9100    none

PS C:\> Get-OMPrinterConfiguration -Printer Printer1, Printer2 -Property Mode, URL
Printer    Mode      URL
-------    ----      ---
Printer1   termserv  http://10.0.0.1
Printer2   termserv  http://10.0.0.2

PS C:\> Get-OMPrinterConfiguration -Printer Printer01 -Property All
```

[Back to top](#function-index)

---

### Get-OMPrinterList

Returns the names of all OMPlus printers (the folders under `%OMHOME%\printers`) with their actual case.

| Parameter | Description |
| :-------- | :---------- |
| `Filter` | Wildcard pattern (`*`, `?`). Default `*`. |

```powershell
PS C:\> Get-OMPrinterList -Filter printer*
Printer01
Printer02
```

[Back to top](#function-index)

---

### Get-OMServerRole

Returns the local server's role: `MPS`, `TRN`, `BKP` or `NOT` (see [Server roles](#server-roles)).

```powershell
PS C:\> Get-OMServerRole
MPS
PS C:\> if ((Get-OMServerRole) -ne 'MPS') { throw 'Run this on the primary MPS' }
```

[Back to top](#function-index)

---

### Get-OMServerRoleService

Returns the role and the installed service(s) that `Enable-OMServer`/`Disable-OMServer` act on: `ompServ` on the
MPS, and `OMIppServ`/`OMSpoolServ` on a transform server. `Services` is empty on the secondary MPS.

```powershell
PS C:\> Get-OMServerRoleService
Role Services
---- --------
MPS  {ompServ}
```

[Back to top](#function-index)

---

### Get-OMTypeTable

Lists the trays, paper sizes or media types defined for a driver in `types.conf`. Only available on the
primary MPS. Some drivers (for example Zebra) have no entries, and return nothing.

| Parameter | Description |
| :-------- | :---------- |
| `DriverType` | **(required)** The driver name, in any case. It must be one of the drivers listed by `Get-OMDriverNames`. Alias: `DriverName`. |
| `Display` | `Trays` (the default), `PaperSizes` or `MediaTypes`. Alias: `DisplayType`. |
| `SortBy` | `Name` (the default) or `ID`. |

```powershell
PS C:\> Get-OMTypeTable -DriverType DellMulti -Display Trays
TrayName      TrayID
--------      ------
Auto Select       15
Manual Tray      257
Tray 1           259
Tray 2           260

PS C:\> Get-OMTypeTable -DriverType DellMulti -Display PaperSizes -SortBy ID
PaperSizeName PaperSizeID
------------- -----------
Letter                  1
Legal                   5
Statement               6
...
```

[Back to top](#function-index)

---

### New-OMBulkImport

Imports a CSV file and pipes each row to `New-OMPrinter`. The printer name column is `Printer`; files that use the old
`PrinterName` column still work, but a file cannot have both. Column names must match `New-OMPrinter` parameters; other
columns are ignored with a warning, and blank cells use the parameter's default. `TRUE`/`FALSE`/`yes`/`no` text
values are converted to booleans. If a row has `IsTesting` set,
the `lpadmin` command line for that row is shown instead of being run. Supports `-WhatIf`.

| Parameter | Description |
| :-------- | :---------- |
| `FilePath` | **(required)** Path to the CSV file. |
| `Delimiter` | Field delimiter. Default `,`. |

```powershell
PS C:\> New-OMBulkImport -FilePath C:\Temp\omplusimport.csv -Delimiter '|'
```

[Back to top](#function-index)

---

### New-OMEPR

Builds an EPR record for the `eps_map`. Tray, paper size and media names are translated to their `types.conf`
IDs for the driver. The record is written to the output, and with `-Append` it is also added to the `eps_map` (after a
backup). Primary MPS only. Supports `-WhatIf`.

| Parameter | Description |
| :-------- | :---------- |
| `Queue` | **(required)** The EPR queue name. Aliases: `EPR`, `EPRQueue`, `EPRQueueName`, `PrinterPath`. |
| `Printer` | **(required)** The OMPlus destination printer. Aliases: `Destination`, `OMQueue`, `OMQueueName`. |
| `DriverName` | **(required)** The driver type (see `Get-OMDriverNames`). Any case is accepted, but the name is written to the record as typed, so use the exact spelling. |
| `TrayName` | Tray name from `types.conf`. Default `None` (empty field). |
| `DuplexOption` | `None` (the default), `Simplex`, `Horizontal` (short edge) or `Vertical` (long edge). |
| `PaperSize` | Paper size name from `types.conf`. Default `None`. |
| `IsRX` | `n` (the default) or `y`, which marks the queue as a prescription queue. |
| `MediaType` | Media type name from `types.conf`. Default `None`. |
| `ServerName` | The server FQDN written into the record. Default: the local server. |
| `Append` | Appends the record to the `eps_map`. |
| `UpdateTransform` | Runs `Update-OMTransformServer` afterwards. Only applies with `Append`. |
| `AllowMixedCase` | Keeps the queue and printer names as typed; by default they are converted to upper case. |
| `OverRide` | Creates the record even if the printer does not exist yet. |

```powershell
PS C:\> $EPR = @{
    Queue           = 'PRINTER01'
    Printer         = 'PRINTER01'
    DriverName      = 'DellOPDPCL5'
    TrayName        = 'Tray 1'
    DuplexOption    = 'Horizontal'
    PaperSize       = 'Letter'
    MediaType       = 'Bond'
    Append          = $true
    UpdateTransform = $true
}
PS C:\> New-OMEPR @EPR
server01.domain.local|PRINTER01|PRINTER01|DellOPDPCL5|!259|Horizontal|!1|n|!259|
```

[Back to top](#function-index)

---

### New-OMEPSMapBackup

Copies the `eps_map` to `eps_map.yyyyMMdd_HHmm` in the same folder. Older backups are then deleted: every
backup made today is kept, plus the 10 most recent from earlier days.
Returns `$true` or `$false`. Primary MPS only. The commands that write the `eps_map` call this
automatically.

```powershell
PS C:\> New-OMEPSMapBackup
True
```

[Back to top](#function-index)

---

### New-OMPrinter

Creates an OMPlus printer by building and running an `lpadmin.exe` command line. Primary MPS only, and it must run
elevated. Supports `-WhatIf`, or use `-IsTesting` to see the command line without running it.

| Parameter | Description |
| :-------- | :---------- |
| `Printer` | **(required)** Name of the new printer. Converted to upper case unless `AllowMixedCase` is used. |
| `IPAddress` | **(required)** IP address or resolvable host name. |
| `TCPPort` | TCP port, 1–65535. Default `9100`. Alias: `Port`. |
| `LPRPort` | LPR/LPD queue name. Used instead of the TCP port. `none` is the same as leaving it out. |
| `Model` | Printer model (from the `model` folder). |
| `Mode` | Print mode. Default `termserv`. Other values: `netprint, pipe, windows, ipp, telnet, alttelnet, ftp, web, pager, fax, email, system, omplus, lpplus, directory, reptdist, ecivprinter, Virtual, scsi, parallel, serial`. |
| `Comment` | Printer comment (`-ocmnt`). |
| `HasInternalWebServer` | Sets the printer's URL to `http://<IPAddress>` (`-ourl`). |
| `UseHTTPSforIntWebSrv` | Uses `https://` for the URL instead. |
| `CustomURL` | URL to use with `HasInternalWebServer` (not validated). |
| `DoNotValidate` | `lpadmin -z`: skips checking that the printer is reachable. Alias: `z`. |
| `PurgeTime` | Seconds to keep a finished job before it is purged (`-opurgetime`). |
| `PageLimit` | Maximum pages per job (`-opagelimit`). |
| `Notes` / `SupportNotes` | Notes fields (`-onoteinfo` / `-osupport`). Double quotes are removed. |
| `WriteTimeout` | Time a job has to finish (`-owritetime`). |
| `TranslationTable` | Translation table (`-otrantable`). |
| `FormType` | Form type (`-oform`). |
| `PCAPPath` | Turns on packet capture to this file (`-oPcap`). |
| `UserFilterPath`, `Filter2`, `Filter3` | User-defined filter scripts. |
| `CPSMetering` | Characters-per-second limit (`-ometering`). |
| `Banner`, `LFtoCRLF`, `CopyBreak`, `FileBreak` | `[bool]`: `$true` turns the option on, and `$false` explicitly turns it off. |
| `InsertMissingFF` | Adds a form feed at the end of a file if there is none (`-ofilesometimes`). |
| `LandingZone` / `CardAddress` | Landing zone printer and card reader address. `CardAddress` is required when a landing zone is set. Aliases: `LZ` / `CA`. |
| `RX` | Prescription overlay: `n` (the default), `y` or `s` (selective). |
| `UseEpicFormat` | Upper case, with spaces replaced by hyphens. |
| `AllowMixedCase` | Keeps the printer name's case. |
| `IsTesting` / `IsFullTesting` | Shows the command line (and, with `IsFullTesting`, all bound parameters) without running it. |

```powershell
PS C:\> $Printer = @{
    Printer              = 'TestPrinter'
    IPAddress            = '10.0.4.112'
    Comment              = 'Lab printer'
    HasInternalWebServer = $true
    PurgeTime            = 45
    Model                = 'omstandard.js'
    Banner               = $false
    IsTesting            = $true
}
PS C:\> New-OMPrinter @Printer
"D:\OMPlus\Server\bin\lpadmin.exe" -pTESTPRINTER -v10.0.4.112!9100 -omode="termserv" -oLZ=none -oCA=none -ocmnt="Lab printer" -momstandard.js -opurgetime=45 -onobanner -oFO=n -oHD=n -oPG=y -oLG=0 -oDC=default -oCP=y -oRT=30 -oEM=none -oPD=n -oOP=none -oRX=n -ourl="http://10.0.4.112"
```

[Back to top](#function-index)

---

### New-OMSampleBulkImportFile

Writes a CSV template for `New-OMBulkImport`, with the required columns plus any optional ones you choose.
Supports `-WhatIf`.

| Parameter | Description |
| :-------- | :---------- |
| `FilePath` | **(required)** Output file. |
| `Delimiter` | Field delimiter. Default `,`. |
| `PortType` | `TCPPort` (the default) or `LPRPort`. |
| `OptionalParameter` | Optional columns to include: `Comment, Notes, SupportNotes, DoNotValidate, PurgeTime, PageLimit, WriteTimeout, TranslationTable, Model, Mode, PCAPPath, UserFilterPath, Filter2, Filter3, CPSMetering, InsertMissingFF, FormType, LFtoCRLF, CopyBreak, FileBreak, Banner, HasInternalWebServer, UseHTTPSforIntWebSrv, CustomURL, LandingZone, CardAddress, RX, UseEpicFormat, AllowMixedCase, IsTesting`. |
| `IncludeComments` | Adds a second row explaining each column. |

```powershell
PS C:\> New-OMSampleBulkImportFile -FilePath C:\Temp\bulkimport.csv -OptionalParameter Comment, Notes, DoNotValidate, IsTesting

# Contents of the file
Printer,IPAddress,TCPPort,Comment,Notes,DoNotValidate,IsTesting
```

[Back to top](#function-index)

---

### Remove-OMDuplicateEPR

Removes **exact** duplicate lines from the `eps_map` and keeps the first copy. Comments, blank lines, record order,
line endings and BOM are preserved. If the same EPR appears on lines that are *not* identical, both lines are kept
and a warning lists them. The live file is backed up, swapped in with a rename (retrying while it is locked),
and pushed with `Update-OMTransformServer`. Primary MPS only. Supports `-WhatIf`.

Returns an object with the original and final record counts, the lines removed, the EPRs that still appear
more than once, and whether the file was replaced.

| Parameter | Description |
| :-------- | :---------- |
| `FilePath` | Clean a copy instead of the live file. The role check and the transform update are skipped. |
| `MaxAttempts` | Attempts to replace a locked file, 1–100. Default `20`. |
| `RetryDelayMs` | Delay between attempts, 100–10000 ms. Default `1500`. |

```powershell
PS C:\> Remove-OMDuplicateEPR -WhatIf
PS C:\> Remove-OMDuplicateEPR -Verbose
PS C:\> Remove-OMDuplicateEPR -FilePath D:\Temp\eps_map.copy
```

[Back to top](#function-index)

---

### Remove-OMEPR

Removes EPR records from the `eps_map` by EPR queue name or by destination printer, then updates the
transform servers. Matching is exact: wildcards are deliberately not supported. Primary MPS only. Supports
`-WhatIf` and `-Confirm`.

Built-in safety measures:

- The `eps_map` is always backed up first, and the command stops if the backup fails.
- The command refuses to remove more than 1% of the records unless `-OverrideWarning` is used.
- The command detects a change made to the `eps_map` while it is running.

| Parameter | Description |
| :-------- | :---------- |
| `LocateBy` | **(required)** `EPR` (one queue) or `Destination` (every queue for a printer). |
| `SearchTerm` | **(required)** One or more names to remove. |
| `DoNotAppend` | Builds the new file but does not replace the `eps_map`. The temp file is kept for review. |
| `SaveRemovedRecords` | Saves the removed lines to `removed_epr.yyyyMMdd_HHmm` in the system folder (the 20 most recent are kept). |
| `OverrideWarning` | Allows removing more than 1% of the records. **Use with extreme caution.** |

```powershell
PS C:\> Remove-OMEPR -LocateBy Destination -SearchTerm LAB-10-38     # every queue for LAB-10-38
PS C:\> Remove-OMEPR -LocateBy EPR -SearchTerm LAB-10-38-RX           # just that queue
PS C:\> Remove-OMEPR -LocateBy EPR -SearchTerm OLD-01, OLD-02 -WhatIf
```

[Back to top](#function-index)

---

### Remove-OMPrinter

Deletes printers with `lpadmin -x`. Primary MPS only. Supports `-WhatIf` and `-Confirm`. Without
`-RemoveEPRs`, the printer's EPRs are left in place and a warning lists them.

| Parameter | Description |
| :-------- | :---------- |
| `Printer` | **(required)** One or more printers. Accepts pipeline input. |
| `RemoveEPRs` | Also removes the printers' EPRs (`Remove-OMEPR -LocateBy Destination`) and updates the transform servers. The 1% limit does not apply here. |
| `SaveRemovedEPRs` | With `RemoveEPRs`, saves the removed lines to a `removed_epr.*` file. |
| `DelayBetweenPrintersInSeconds` | Delay between printers, at least 2. Default `3`. |
| `OnSecondaryMPS` | Used by `Remove-OMSecondaryMPSPrinter` to remove leftover printers on the secondary MPS. Refuses to run on the primary. Do not use it directly. |

```powershell
PS C:\> Remove-OMPrinter -Printer Printer1 -RemoveEPRs
PS C:\> Get-OMPrinterList -Filter Office1Prt_* | Remove-OMPrinter -WhatIf
```

[Back to top](#function-index)

---

### Remove-OMPrintJob

Cancels print jobs in one of four ways (parameter sets). Supports `-WhatIf`.

1. **byRID:** cancels specific jobs with `dcccancel`.
2. **byAge** (the default): cancels jobs older than N minutes with `dccgrp`.
3. **byPrinter:** resets the printer with `dccreset`, which cancels its jobs. Primary MPS only, and you are reminded to re-enable the printer afterwards.
4. **byStatus:** cancels every job in a status with `dccgrp`.

| Parameter | Description |
| :-------- | :---------- |
| `RIDNumber` | **(required, byRID)** Job numbers. `81000` becomes `RI081000`, and `RI023489` is used as given. |
| `ImmediatePurge` | (byRID) Purges the job immediately (`-k`). |
| `JobAgeInMinutes` | **(required, byAge)** Cancels jobs older than this. |
| `Printer` | **(required, byPrinter)** One or more printers to reset. |
| `ResetSNMP` / `ResetLock` | (byPrinter) Resets the SNMP (`-s`) or lock (`-l`) flags. |
| `ResetToInactive` | (byPrinter) Sets the printer to inactive and stops the active request (`-a`). |
| `ResetActive` | (byPrinter) Moves the active request to `intrd` (`-r`). |
| `Status` | **(required, byStatus)** `can`, `intrd`, `activ` or `ready`. |

```powershell
PS C:\> Remove-OMPrintJob -RIDNumber 81000, RI023489, 364
PS C:\> Remove-OMPrintJob -JobAgeInMinutes 30
PS C:\> Remove-OMPrintJob -Printer LAB-100-100, LAB-10-10
WARNING: Don't forget to re-enable this printer: LAB-100-100
WARNING: Don't forget to re-enable this printer: LAB-10-10
PS C:\> Remove-OMPrintJob -Status intrd
```

[Back to top](#function-index)

---

### Remove-OMSecondaryMPSPrinter

Removes printers that exist on the secondary MPS but no longer exist on the primary. A printer deleted on the primary
is not deleted on the secondary, which can push the secondary over its license count. When run on the primary MPS,
the removal is done on the secondary through PowerShell remoting, which needs the same version of the OMPlus module
installed there. If the secondary is also a transform server, run this from the primary.
Supports `-WhatIf` and `-Confirm`.

| Parameter | Description |
| :-------- | :---------- |
| `PrimaryMPSPrinterDirectory` / `SecondaryMPSPrinterDirectory` | (byDir, the default) The `printers` folders to compare. They default to the local and admin-share paths. |
| `PrimaryPrinterFile` / `SecondaryPrinterFile` | **(required, byFile)** Text files with one printer name per line. |
| `PrimaryList` / `SecondaryList` | **(required, byList)** Lists of printer names. |
| `SecondaryMPSIsTransform` | Keeps `pt_transform` printers on the secondary. |

```powershell
PS C:\> Remove-OMSecondaryMPSPrinter -WhatIf
PS C:\> Remove-OMSecondaryMPSPrinter -PrimaryPrinterFile .\primary.txt -SecondaryPrinterFile .\secondary.txt
PS C:\> Remove-OMSecondaryMPSPrinter -PrimaryList (Get-Content .\primary.txt) -SecondaryList (Get-OMPrinterList) -SecondaryMPSIsTransform
```

[Back to top](#function-index)

---

### Send-OMTestPage

Sends a printer's configuration to it as a test page, the same way the GUI does. Runs on the primary or
secondary MPS. Supports `-WhatIf` and `-Confirm`. Returns `PrinterName`, `Success`, `ExitCode`, `Output` and `Error` for
each printer.

| Parameter | Description |
| :-------- | :---------- |
| `Printer` | **(required)** One or more printers. Accepts pipeline input. |

```powershell
PS C:\> Send-OMTestPage -Printer Printer1, Printer2
PS C:\> Get-OMPrinterList -Filter 'LAB-9-*' | Send-OMTestPage -WhatIf
```

[Back to top](#function-index)

---

### Send-OMTestZPLPage

Sends a ZPL test label straight to a Zebra printer, either RAW on TCP 9100 (the default) or by LPR on TCP 515.

| Parameter | Description |
| :-------- | :---------- |
| `IPAddress` | **(required)** One or more printer IP addresses. |
| `LPR` | Sends by LPR instead of RAW. |
| `QueueName` | (LPR only) The LPR queue name. Default `ZPL`. |

```powershell
PS C:\> Send-OMTestZPLPage -IPAddress 192.0.2.10 -Verbose
PS C:\> Send-OMTestZPLPage -IPAddress 192.0.2.10 -LPR -QueueName ZPL
```

[Back to top](#function-index)

---

### Set-OMPrinter

Changes an existing printer with `lpadmin.exe`. Any setting you do not supply is left unchanged. The current IP address
and port are read from the printer, so a new printer is never created by mistake. Primary MPS only, and it must run
elevated. Supports `-WhatIf`, or use `-IsTesting` to see the command line.

Parameters are the same as for [New-OMPrinter](#new-omprinter), with these differences:

- Only `Printer` is required. `IPAddress` and `TCPPort` keep their current values when they are not supplied.
- Numeric and on/off parameters take text, so blank cells from a spreadsheet work: a blank `TCPPort` means `9100`,
  a blank `LPRPort` means port `515`, and a blank `OpenTime` means `5`. `LPRPort none` means no change.
- `OpenTime` is added: how long to keep trying to open the printer connection, 1–180.
- If `IPAddress` changes and the printer's current URL points to the old IP address, the URL is updated to the new one.
- `CustomURL` must be a valid absolute URL.
- `LandingZone 'none'` removes the landing zone.
- `HasInternalWebServer` has the alias `URL`.
- There is no `UseEpicFormat`, `AllowMixedCase` or `DoNotValidate` parameter.

```powershell
PS C:\> Set-OMPrinter -Printer TESTPRINTER -Notes 'Moved to room 12' -IsTesting
"D:\OMPlus\Server\bin\lpadmin.exe" -pTESTPRINTER -v10.0.4.112!9100 -onoteinfo="Moved to room 12"

PS C:\> Set-OMPrinter -Printer TESTPRINTER -IPAddress 10.0.4.120 -WhatIf
```

[Back to top](#function-index)

---

### Set-OMPrinterRedirection

Redirects a printer's incoming jobs to another printer with `dccswitch.exe` (for example, while the first printer is
broken), or removes the redirection. Primary MPS only. Supports `-WhatIf`. **Nothing is changed unless `-ReallyDoIt` is used.**

> The OMPlus user guide warns that this action can have unintended results, and says to contact support before using
> it because there may be safer ways to get the same effect.

| Parameter | Description |
| :-------- | :---------- |
| `Printer` | **(required)** The printer to redirect or reset. |
| `AltPrinter` | **(required, switch set)** The printer that should receive the jobs. |
| `Reset` | (reset set) Removes the redirection. |
| `ReallyDoIt` | Confirms that you want the change made. |
| `PrintDebugInfo` | Writes debugging output. |

```powershell
PS C:\> Set-OMPrinterRedirection -Printer Printer01 -AltPrinter Printer02 -ReallyDoIt
PS C:\> Set-OMPrinterRedirection -Printer Printer01 -Reset -ReallyDoIt
```

[Back to top](#function-index)

---

### Show-OMPlusHealthCheck

> **Work in progress.** It requires PowerShell remoting and the OMPlus module on every server, and it tries to
> restart itself elevated when it is not run as an administrator.

Runs selected checks against one or more OMPlus servers.

| Parameter | Description |
| :-------- | :---------- |
| `ComputerName` | **(required)** The servers to check. Remote servers are reached through PowerShell remoting. |
| `IncludeDCCInfo` | Includes `dccinfo` output. |
| `IncludeImportantJobCounts` | Includes job counts for `ready`, `prntd`, `can` and `intrd`. Not needed with `IncludeAllJobCounts`, which covers them. |
| `IncludeAllJobCounts` | Includes job counts for every status. |
| `IncludeServices` | Includes the state of the OMPlus services, with notes. |
| `IncludeDisabledQueues` | Includes the disabled queues (including `pt_transform` queues on transform servers). |
| `IncludeEPSSyncStatus` | Compares `eps_map` hashes between the MPS and the transform servers. |

```powershell
PS C:\> Show-OMPlusHealthCheck -ComputerName mps01 -IncludeServices -IncludeImportantJobCounts -IncludeEPSSyncStatus
```

[Back to top](#function-index)

---

### Sync-OMSecondaryPrinter

Synchronizes printer definitions between the MPS servers with `dmdestsync.exe`. On the primary it pushes printers to
the secondary (`-d`), and on the secondary it pulls them from the primary (`-r`). Returns the `dmdestsync` output.

| Parameter | Description |
| :-------- | :---------- |
| `Printer` | **(required)** One or more printers, or `All` (slow). Accepts pipeline input. |
| `ShowProgress` | Shows a progress bar (not used with `All`). |

```powershell
PS C:\> Sync-OMSecondaryPrinter -Printer Printer01, Printer02
PS C:\> Get-Content .\changed.txt | Sync-OMSecondaryPrinter -ShowProgress
```

[Back to top](#function-index)

---

### Test-Port

Tests whether a TCP port answers within a timeout. Returns `$true` or `$false`.

| Parameter | Description |
| :-------- | :---------- |
| `ComputerName` | **(required)** Host name or IP address. |
| `TCPPort` | Port, 0–65535. Default `9100`. |
| `TimeOutInSeconds` | Timeout. Default `3`. |

```powershell
PS C:\> Test-Port -ComputerName 10.10.10.10 -TCPPort 515
True
```

[Back to top](#function-index)

---

### Test-PrinterPorts

Tests several TCP ports on many printers in parallel (in a runspace pool), using Windows printer names, OMPlus printer names or
IP addresses.

| Parameter | Description |
| :-------- | :---------- |
| `WindowsPrinterName` | **(required, Windows)** Windows printer names. |
| `OMPlusPrinterName` | **(required, OMPlus)** OMPlus printer names. |
| `IPAddress` | **(required, IPaddress)** IP addresses. |
| `TCPPort` | Ports to test, 1–65535. Default `80, 443, 515, 9100`. |
| `SkipPorts` | Ports to leave out. |
| `TimeOutInMilliseconds` | Timeout for each test, 1–300000. Default `3000`. |
| `ThrottleLimit` | Maximum number of tests at once, 1–256. Default `32`. |

```powershell
PS C:\> Test-PrinterPorts -OMPlusPrinterName (Get-OMPrinterList -Filter lab-*) | Format-Table -AutoSize
PrinterName PrinterIPAddress TCP80 TCP443 TCP515 TCP9100
----------- ---------------- ----- ------ ------ -------
LAB-01      198.51.100.1      True  False   True    True
LAB-02      198.51.100.2      True   True   True    True
```

[Back to top](#function-index)

---

### Update-OMEPR

Changes the fields you supply on an existing EPR and leaves the rest as they are. Tray, paper size and media names are
translated using the record's driver, or the new driver if `DriverName` is supplied. The `eps_map` is backed up first.
Primary MPS only. Supports `-WhatIf` and `-Confirm`, and accepts pipeline input (all piped updates are written in one pass).

| Parameter | Description |
| :-------- | :---------- |
| `Queue` | **(required)** The EPR queue name (exact match). Alias: `EPR`. |
| `Destination` | New destination printer. Aliases: `OMQueueName`, `PrinterName`. |
| `DriverName` | New driver. |
| `TrayName` / `PaperSize` / `MediaType` | New names from `types.conf`. Use `None` to clear the field. |
| `DuplexOption` | `None`, `Simplex`, `Horizontal` or `Vertical`. |
| `IsRX` | `y` or `n`. |
| `ServerName` | New server FQDN for the record. |
| `DoNotBackup` | Skips the backup. |
| `Override` | Continues even if the backup fails. |
| `ShowRecords` | Shows each changed record on the verbose stream, even without `-Verbose`. |
| `UpdateTransformServer` | Runs `Update-OMTransformServer` afterwards. Without it, run that command yourself to make the change take effect. |

```powershell
PS C:\> Update-OMEPR -Queue EPR_PHARM01 -Destination Printer02 -UpdateTransformServer
PS C:\> Update-OMEPR -Queue EPR_PHARM01 -TrayName 'Tray 2' -PaperSize Letter -WhatIf
```

[Back to top](#function-index)

---

### Update-OMPlusTypesConf

Reloads `%OMHOME%\system\types.conf` into the module's cache (`$Script:TypesConf`). Run it after `types.conf` changes.
Does nothing on servers other than the primary MPS.

```powershell
PS C:\> Update-OMPlusTypesConf -Verbose
VERBOSE: The OMPlus Types configuration file has been updated successfully
```

[Back to top](#function-index)

---

### Update-OMTransformServer

Compares the `eps_map` hash on each transform server in the `sendHosts` file (through PowerShell remoting) with the one on
the MPS. Where they differ, it runs `pingmsg.exe` for that server, so it copies the `eps_map` from the MPS `system` folder to its
own `constants` folder. It then checks the hash again for up to 30 seconds, and writes a warning if the server still does not
match. Primary MPS only. Changes made to the
`eps_map` outside the OMPlus GUI are **not** replicated until this runs.

| Parameter | Description |
| :-------- | :---------- |
| `HashAlgorithm` | `SHA1`, `SHA256` (the default), `SHA384`, `SHA512` or `MD5`. Used on both the MPS and the transform servers. |

```powershell
PS C:\> Update-OMTransformServer -Verbose
VERBOSE: On PrimaryMPS, proceeding
VERBOSE: On the primary MPS, continuing
VERBOSE: The eps_map hashes are not the same; updating this host srvtran01
VERBOSE: Using pingmsg to update host: srvtran01
VERBOSE: The filehashes are identical; srvtran01 updated properly
VERBOSE: The filehashes are identical for srvtran02; not running the update
```

[Back to top](#function-index)

---

## Removed and renamed functions

| Old function | Use instead |
| :----------- | :---------- |
| `Disable-OMPrimaryMPS`, `Disable-OMTransformServer` | `Disable-OMServer` (detects the role) |
| `Enable-OMPrimaryMPS`, `Enable-OMTransformServer` | `Enable-OMServer` (detects the role) |
| `Set-OMPrinterConfiguration` | `Set-OMPrinter` |
| `Get-OMEPRRecord`, `New-OMEPRRecord`, `Remove-OMEPRRecord`, `Update-OMEPRRecord` | `Get-OMEPR`, `New-OMEPR`, `Remove-OMEPR`, `Update-OMEPR` |
| `New-OMEPRMulti` | Removed; run `New-OMEPR` once for each queue |
| `Get-OMPlusClientData` | Removed |
| `Remove-OMSecondaryMPSPrinters`, `Sync-OMSecondaryPrinters` | `Remove-OMSecondaryMPSPrinter`, `Sync-OMSecondaryPrinter` (singular) |
| `Add-OMPlusLocation`, `Get-OMPlusLocation`, `Remove-OMPlusLocation` | Moved to `Deprecated\` and no longer loaded |
| `Get-OMInitialPrinterConfiguration` | `Get-OMPrinterConfiguration` (use `-Property *` for every setting) |
| `Update-OMCurrentPrinterList` | Removed; the module no longer keeps a cached printer list. Use `Get-OMPrinterList -Filter * \| Get-OMPrinterConfiguration -Property *` |

Parameter changes since the previous README:

- Every printer name parameter is now `-Printer` instead of `-PrinterName` (or `-Destination` on `Get-OMEPR` and `New-OMEPR`).
  The old names still work as aliases. Two exceptions keep their names: `Update-OMEPR -Destination`, and
  `Test-PrinterPorts -WindowsPrinterName`/`-OMPlusPrinterName`.
- Result objects still have a `PrinterName` property.
- `New-OMSampleBulkImportFile` now writes a `Printer` column instead of `PrinterName`. `New-OMBulkImport` accepts either.
- Commands that take `-Printer` from the pipeline now also accept the output of `Get-OMPrinterConfiguration` and `Get-OMEPR`,
  so `Get-OMEPR ... | Remove-OMPrinter` removes the printers, not the EPRs. Use `-WhatIf` first.
- On `Get-OMEPR`, `-Queue` is the name for the EPR queue.
- `Remove-OMEPR` now takes `-LocateBy EPR|Destination -SearchTerm`. The `MatchField`, `MatchPattern`, `ReallyDoIt` and threshold
  parameters are gone; use `-WhatIf` and `-OverrideWarning`.
- `New-OMPrinter -DriverType` is now `-Model`, and `-IsForEpic` is now `-UseEpicFormat`. `-ForceWebServer` has been removed.
- `Remove-OMDuplicateEPR -ShowDuplicateRecords` has been removed. The command now returns a result object.

## Known issues

- `Remove-OMSecondaryMPSPrinter` and `Sync-OMSecondaryPrinter` are in files with plural names.
- `Show-OMPlusHealthCheck` is a work in progress.
