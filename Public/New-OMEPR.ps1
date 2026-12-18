Function New-OMEPR {
    <#
    .SYNOPSIS
        This will generate an OMPlus EPR record for the eps_map file
    .DESCRIPTION
        <work in progress>
    .EXAMPLE
        PS C:\> $EPRSplat = @{
            ServerName      = 'server01.domain.local'
            EPRQueue        = 'PRINTER01'
            OMQueue         = 'PRINTER01'
            DriverName      = 'DellOPDPCL5'
            TrayName        = 'Tray 1'
            DuplexOption    = 'Horizontal'
            PaperSize       = 'Letter'
            IsRX            = 'n'
            MediaType       = 'Bond'
            Append          = $true
            UpdateTransform = $true
        }
        PS C:\> New-OMEPR @EPRSplat
        server01.domain.local|PRINTER01|PRINTER01|DellOPDPCL5|!259|Horizontal|!1|n|!259
 
    .PARAMETER ServerName
        This is the fully qualified domain name of the server which will have the
        generated EPR record.  This parameter is hidden, since it will almost always
        be used on the primary MPS server.
 
    .PARAMETER Queue
        The name of the EPR Queue in OMPlus. 
        Each tray in a laser printer will typically get its own Queue name.
 
    .PARAMETER Printer
        The name of the OMPlus Queue name (i.e. the printer itself or the receiving server).
 
    .PARAMETER DriverName
        This is the name of the print driver in OMPlus to use for the EPR Record.
        The name must match one of the types listed in the Types menu in OMPlus Control Panel.
 
    .PARAMETER TrayName
        This is the display name of the Tray.  It must match exactly one entry for the Driver
        in the types.conf file.  When the EPR record is generated, the name here is replaced with
        the correct ID number from trays.conf.
        If no TrayName is provided, the generated EPR record will contain an empty field.
 
    .PARAMETER DuplexOption
        This is the option Duplexing parameter for the EPR Record.
        It can be set to None, Simplex, Horizontal, or Vertical.
        None implies that the field in the generated EPR record will be empty.
        In the GUI, Horizontal appears as 'Short Edge', and
        Vertical appears as 'Long Edge'.  However, 'Horizontal' and 'Vertical' are
        the terms actually used in the eps_map file.
 
    .PARAMETER PaperSize
        This is the displayname of the paper size to be chosen.
        If no PaperSize is provided, the generated EPR record will contain an empty field.
 
    .PARAMETER IsRX
        Determines if the RX field is present in the generated EPR record.  It defaults to 'n'
        which is unchecked in the GUI.  The other option is to put in 'y' which marks the checkbox
        in the GUI.
        
    .PARAMETER MediaType
        This is the displayname of the media type used in the EPR Record.
        If no MediaType is provided, the generated EPR record will contain an empty field.
 
    .PARAMETER Append
        This switch tells the script to automatically append the record to the eps_map.
        
    .PARAMETER UpdateTransform
        This switch tells the script to run Update-OMTransformServer at the end.  
 
    .PARAMETER AllowMixedCase
        By default, the script will force the Queue and Destination names to upper case.
        Using this switch allows the script to use the case as inserted into the parameter.
    
    .PARAMETER OverRide
        Allows the script to generate EPR's even without the printer exisitng ahead of time.
 
    .INPUTS
        [string]
 
    .OUTPUTS
        [string]
 
    .NOTES
        For the TrayName, PaperSize, and MediaType fields, the supplied names are matched against the
        available names in the types.conf file, and if more than one match is found, or if no matches
        are found, the record is not generated, and a warning is thrown. The text supplied is escaped
        to make sure the RegEx pattern is valid for the RegEx engine.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        # The EPR (the PrinterPath column of the eps_map)
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [Alias('EPRQueueName', 'EPRQueue', 'PrinterPath', 'EPR')]
        [ValidateNotNullOrEmpty()]
        [string]$Queue,
 
        # The OMPlus queue / physical printer (the Queue column of the eps_map)
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [Alias('OMQueueName', 'OMQueue', 'Destination')]
        [ValidateNotNullOrEmpty()]
        [string]$Printer,
 
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [ValidateNotNullOrEmpty()]
        [string]$DriverName,
 
        # Completers read the driver from $fakeBoundParameters: other parameters are not variables inside a completer
        [Parameter(ValueFromPipelineByPropertyName)]
        [string]$TrayName = 'None',
 
        [Parameter(ValueFromPipelineByPropertyName)]
        [AllowEmptyString()]
        [ValidateSet('', 'None', 'Simplex', 'Horizontal', 'Vertical')]   # blank = None
        [string]$DuplexOption = 'None',
 
        [Parameter(ValueFromPipelineByPropertyName)]
        [string]$PaperSize = 'None',
 
        [Parameter(ValueFromPipelineByPropertyName)]
        [AllowEmptyString()]
        [ValidateSet('', 'n', 'y')]   # blank = n
        [string]$IsRX = 'n',
 
        [Parameter(ValueFromPipelineByPropertyName)]
        [string]$MediaType = 'None',
 
        [Parameter(ValueFromPipelineByPropertyName, DontShow)]
        [ValidateScript({
            if ([string]::IsNullOrWhiteSpace($_)) {
                return $true   # blank = this server
            }
            # Host names may contain hyphens, which \w does not match
            if ($_ -match '^[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+$') {
                Write-Verbose -Message ('{0} appears to be a valid FQDN' -f $_)
                return $true
            }
            throw ('{0} appears to be an invalid FQDN' -f $_)
        })]
        [string]$ServerName = ([System.Net.Dns]::GetHostEntry($env:COMPUTERNAME).HostName),
 
        # Append and UpdateTransform apply to the whole run (the file is written once, in end),
        # so they are not taken from pipeline input
        [Parameter()]
        [switch]$Append,
 
        [Parameter()]
        [switch]$UpdateTransform,
 
        [Parameter(ValueFromPipelineByPropertyName)]
        [switch]$AllowMixedCase,
 
        [Parameter(ValueFromPipelineByPropertyName)]
        [switch]$OverRide
    )
 
    begin {
        # ---- One-time environment checks. Use throw (not return) so the whole command stops. ----
        $ServerRole = Get-OMServerRole
        switch ($ServerRole) {
            'MPS' {
                Write-Verbose -Message 'On primary MPS, proceeding'
            }
            'TRN' {
                $PrimaryMPS = Get-Content -Path ([System.IO.Path]::Combine($env:OMHOME, 'system', 'receiveHosts'))
                throw ('On a transform server; the eps_map cannot be modified here. Use the primary MPS: {0}' -f ($PrimaryMPS -join ', '))
            }
            'BKP' {
                $PrimaryMPS = Get-Content -Path ([System.IO.Path]::Combine($env:OMHOME, 'system', 'pingMaster'))
                throw ('On the secondary MPS; the eps_map is not available here. Use the primary MPS: {0}' -f ($PrimaryMPS -join ', '))
            }
            default {
                throw 'Not on an OMPlus server'
            }
        }
 
        $TypesConfPath = [System.IO.Path]::Combine($env:OMHOME, 'system', 'types.conf')
        $PrintersPath  = [System.IO.Path]::Combine($env:OMHOME, 'printers')
 
        # How long to keep retrying when the eps_map is locked (20 x 1.5s = 30s)
        $MaxAttempts  = 20
        $RetryDelayMs = 1500
 
        # ---- Cache lookups once rather than per pipeline item ----
        $EPSMap         = Get-OMEPSMap
        $EPSMapPath     = $EPSMap.FilePath
        $ExistingEPRs   = [System.Collections.Generic.HashSet[string]]::new(
            [string[]]@($EPSMap.EPSMap.EPR), [System.StringComparer]::OrdinalIgnoreCase)
        $DriverTypes    = [System.Collections.Generic.HashSet[string]]::new(
            [string[]]@(Select-Xml -Path $TypesConfPath -XPath '/OMPLUS/PTYPE' | ForEach-Object { $_.Node.name }),
            [System.StringComparer]::OrdinalIgnoreCase)
        $OMQueues       = [System.Collections.Generic.HashSet[string]]::new(
            [string[]]@(Get-ChildItem -Path $PrintersPath -Directory | Select-Object -ExpandProperty Name),
            [System.StringComparer]::OrdinalIgnoreCase)
        $TypeTableCache = @{}
 
        $NewRecords = [System.Collections.Generic.List[string]]::new()
 
        # Looks up the ID for a display name in the driver's type table. Exact (case-insensitive) match only.
        # Returns '' for None/blank or no match (with a warning), the '!<id>' string for one match,
        # or $null when the name matches more than one entry (the record is then skipped).
        function Resolve-OMTypeID {
            param([string]$Driver, [string]$Display, [string]$NameProperty, [string]$IdProperty, [string]$Value, [string]$Label)
 
            if ([string]::IsNullOrWhiteSpace($Value) -or $Value -eq 'None') { return '' }
 
            $CacheKey = '{0}|{1}' -f $Driver, $Display
            if (-not $TypeTableCache.ContainsKey($CacheKey)) {
                $TypeTableCache[$CacheKey] = @(Get-OMTypeTable -DriverType $Driver -DisplayType $Display)
            }
            $Table   = $TypeTableCache[$CacheKey]
            $Found = @($Table | Where-Object { $_.$NameProperty -eq $Value.Trim() })
 
            switch ($Found.Count) {
                0 {
                    Write-Warning -Message ('No {0} named "{1}" for driver {2}; putting in an empty field. Available:{3}{4}' -f
                        $Label, $Value, $Driver, [Environment]::NewLine, (($Table.$NameProperty | Sort-Object) -join [Environment]::NewLine))
                    return ''
                }
                1 {
                    return ('!{0}' -f $Found[0].$IdProperty)
                }
                default {
                    Write-Error -Message ('{0} "{1}" matches more than one entry for driver {2}: {3}' -f
                        $Label, $Value, $Driver, (($Found | ForEach-Object { '{0} ({1})' -f $_.$NameProperty, $_.$IdProperty }) -join ', '))
                    return $null
                }
            }
        }
    }
 
    process {
        # ---- Everything per record lives here, so pipeline input works. ----
        $EPRName   = $Queue.Trim()
        $QueueName = $Printer.Trim()
        if (-not $AllowMixedCase) {
            $EPRName   = $EPRName.ToUpper()
            $QueueName = $QueueName.ToUpper()
        }
 
        if ("$EPRName$QueueName$DriverName" -match '\|') {
            Write-Error -Message ('"|" is the eps_map field separator and cannot be used in names ({0})' -f $EPRName)
            return
        }
 
        # Duplicate EPR, either already in the eps_map or earlier in this run
        if ($ExistingEPRs.Contains($EPRName)) {
            $Existing = $EPSMap.EPSMap | Where-Object { $_.EPR -eq $EPRName } | ConvertTo-OMEPSLine
            Write-Warning -Message ('Duplicate EPR/Queue name {0}; not creating it.{1}Existing record:{1}{2}' -f
                $EPRName, [Environment]::NewLine, (($Existing | Out-String).Trim()))
            return
        }
 
        # The OMPlus queue (printer) must exist unless OverRide is used
        if (-not $OMQueues.Contains($QueueName)) {
            if ($OverRide) {
                Write-Warning -Message ('Destination (printer) {0} does not exist; creating the EPR anyway because OverRide was used' -f $QueueName)
            }
            else {
                Write-Error -Message ('Destination (printer) {0} does not exist; not creating EPR {1}' -f $QueueName, $EPRName)
                return
            }
        }
 
        # Tray, paper size and media IDs come from the driver's type table
        if ($DriverTypes.Contains($DriverName)) {
            $TrayField  = Resolve-OMTypeID -Driver $DriverName -Display Trays      -NameProperty TrayName      -IdProperty TrayID      -Value $TrayName  -Label 'tray'
            $SizeField  = Resolve-OMTypeID -Driver $DriverName -Display PaperSizes -NameProperty PaperSizeName -IdProperty PaperSizeID -Value $PaperSize -Label 'paper size'
            $MediaField = Resolve-OMTypeID -Driver $DriverName -Display MediaTypes -NameProperty MediaTypeName -IdProperty MediaTypeID -Value $MediaType -Label 'media type'
            if ($null -eq $TrayField -or $null -eq $SizeField -or $null -eq $MediaField) {
                return   # an ambiguous name was already reported
            }
        }
        else {
            Write-Warning -Message ('Driver type {0} is not in types.conf; tray, paper size and media will be empty for {1}' -f $DriverName, $EPRName)
            $TrayField = $SizeField = $MediaField = ''
        }
 
        # Duplex is a fixed value, not looked up in types.conf; None/blank = empty field
        $DuplexField = if ([string]::IsNullOrWhiteSpace($DuplexOption) -or $DuplexOption -eq 'None') { '' } else { $DuplexOption }
        $RXField     = if ([string]::IsNullOrWhiteSpace($IsRX)) { 'n' } else { $IsRX.ToLower() }
        $Server      = if ([string]::IsNullOrWhiteSpace($ServerName)) { [System.Net.Dns]::GetHostEntry($env:COMPUTERNAME).HostName } else { $ServerName.Trim() }
 
        # ConvertTo-OMEPSLine writes the fields in eps_map order, whatever order they are named in here
        $LineArgs = @{
            Server      = $Server
            EPR         = $EPRName
            Destination = $QueueName
            Driver      = $DriverName
            Tray        = $TrayField
            Duplex      = $DuplexField
            Paper       = $SizeField
            RX          = $RXField
            Media       = $MediaField
        }
        $Record = ConvertTo-OMEPSLine @LineArgs
 
        [void]$ExistingEPRs.Add($EPRName)
        $NewRecords.Add($Record)
 
        if (-not $Append) {
            $Record
        }
    }
 
    end {
        if (-not $Append -or $NewRecords.Count -eq 0) {
            return
        }
 
        if (-not $PSCmdlet.ShouldProcess($EPSMapPath, ('Append {0} record(s) to the eps_map' -f $NewRecords.Count))) {
            return
        }
 
        if (-not (New-OMEPSMapBackup)) {
            throw 'The eps_map could not be backed up; not appending'
        }
 
        # Start on a new line if the file does not already end with one
        $Bytes  = [System.IO.File]::ReadAllBytes($EPSMapPath)
        $Prefix = if ($Bytes.Length -gt 0 -and $Bytes[-1] -ne 10) { "`r`n" } else { '' }
        $Text   = $Prefix + (($NewRecords -join "`r`n") + "`r`n")
 
        # Appending adds to the end of the file without rewriting it; retry while the eps_map is locked
        $Encoding = [System.Text.UTF8Encoding]::new($false)   # no BOM; byte-identical to ASCII for plain text
        $Attempt  = 0
        $Appended = $false
        while (-not $Appended -and $Attempt -lt $MaxAttempts) {
            $Attempt++
            try {
                [System.IO.File]::AppendAllText($EPSMapPath, $Text, $Encoding)
                $Appended = $true
            }
            catch {
                # PowerShell wraps .NET exceptions in MethodInvocationException; the real error is the inner one
                $Ex = $_.Exception
                while ($Ex -is [System.Management.Automation.MethodInvocationException] -and $Ex.InnerException) {
                    $Ex = $Ex.InnerException
                }
                # Sharing violation (32) or lock violation (33): the file is in use, so wait and retry
                if ($Ex -is [System.IO.IOException] -and ($Ex.HResult -band 0xFFFF) -in 32, 33) {
                    Write-Verbose -Message ('eps_map is locked (attempt {0} of {1}); retrying in {2} ms' -f $Attempt, $MaxAttempts, $RetryDelayMs)
                    Start-Sleep -Milliseconds $RetryDelayMs
                }
                else {
                    throw ('Could not append to the eps_map: {0}' -f $Ex.Message)
                }
            }
        }
 
        if (-not $Appended) {
            Write-Error -Message ('The eps_map stayed locked for {0} seconds; these records were NOT added:{1}{2}' -f
                ($MaxAttempts * $RetryDelayMs / 1000), [Environment]::NewLine, ($NewRecords -join [Environment]::NewLine))
            return
        }
 
        Write-Verbose -Message ('Appended {0} record(s) to {1}' -f $NewRecords.Count, $EPSMapPath)
        $NewRecords
 
        if ($UpdateTransform) {
            Update-OMTransformServer
        }
        else {
            Write-Warning -Message 'Do not forget to run Update-OMTransformServer'
        }
    }
}
 
