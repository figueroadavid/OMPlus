Function Update-OMEPR {
    <#
    .SYNOPSIS
        Updates an existing Epic Print Record (EPR) in the eps_map file.
    .DESCRIPTION
        Finds the record for the given queue in the eps_map file on the primary MPS and changes only the
        fields supplied.  Tray, paper size and media type names are translated into their IDs from
        types.conf, for the record's driver (or the new driver, if DriverName is supplied).
        A backup of eps_map is taken first, unless DoNotBackup is used.
    .PARAMETER Queue
        The EPR queue name of the record to update.  Alias: EPR.
    .PARAMETER Destination
        The new OMPlus destination printer.  Aliases: OMQueueName, PrinterName.
    .PARAMETER DriverName
        The new driver name.  Also used to look up the tray, paper size and media type IDs.
    .PARAMETER TrayName
        The new tray name, as listed for the driver in types.conf.
    .PARAMETER DuplexOption
        The new duplex setting: None, Simplex, Horizontal or Vertical.
    .PARAMETER PaperSize
        The new paper size name, as listed for the driver in types.conf.
    .PARAMETER IsRX
        Whether the record is for prescriptions: 'y' or 'n'.  Left unchanged when not supplied.
    .PARAMETER MediaType
        The new media type name, as listed for the driver in types.conf.
    .PARAMETER DoNotBackup
        Skips the backup of the eps_map file.
    .PARAMETER ShowRecords
        Writes every record to the verbose stream as it is written to the new file.
    .PARAMETER UpdateTransformServer
        Runs Update-OMTransformServer afterwards, so the change takes effect.
    .EXAMPLE
        PS C:\> Update-OMEPR -Queue EPR_PHARM01 -Destination Printer02 -UpdateTransformServer

        Points the EPR at a different printer, and pushes the change to the transform servers.
    .EXAMPLE
        PS C:\> Update-OMEPR -Queue EPR_PHARM01 -TrayName 'Tray 2' -PaperSize Letter -WhatIf

        Shows what would change for the tray and paper size, without saving.
    .INPUTS
        [string] / [switch] by property name
    .OUTPUTS
        None
    .NOTES
        Must be run on the primary MPS.  Supports -WhatIf and -Confirm.
        Only the fields supplied are changed.  Use 'None' for TrayName, PaperSize, MediaType or DuplexOption
        to clear that field.  The queue name must match exactly; piped updates are all written in one pass.
        A name that is not defined for the driver leaves that record unchanged (with an error).
        Every record is written with its trailing '|'.
        Without -UpdateTransformServer, run Update-OMTransformServer afterwards to make the change active.
    #>
    [cmdletbinding(SupportsShouldProcess)]
    param(
        [parameter(ValueFromPipelineByPropertyName, DontShow)]
        [string]$ServerName,

        [parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [Alias('EPR')]
        [string]$Queue,

        [parameter(ValueFromPipelineByPropertyName)]
        [Alias('OMQueueName', 'PrinterName')]
        [string]$Destination,

        [parameter(ValueFromPipelineByPropertyName)]
        [string]$DriverName,

        [parameter(ValueFromPipelineByPropertyName)]
        [string]$TrayName,

        [parameter(ValueFromPipelineByPropertyName)]
        [ValidateSet('None', 'Simplex', 'Horizontal', 'Vertical')]
        [string]$DuplexOption,

        [parameter(ValueFromPipelineByPropertyName)]
        [string]$PaperSize,

        [parameter(ValueFromPipelineByPropertyName)]
        [ValidateSet('n','y')]
        [string]$IsRX,

        [parameter(ValueFromPipelineByPropertyName)]
        [string]$MediaType,

        [parameter(ValueFromPipelineByPropertyName, DontShow)]
        [switch]$Override,

        [parameter(ValueFromPipelineByPropertyName)]
        [switch]$DoNotBackup,

        [parameter(ValueFromPipelineByPropertyName)]
        [switch]$ShowRecords,

        [parameter(ValueFromPipelineByPropertyName)]
        [switch]$UpdateTransformServer
    )

    Begin {
        # ---- One-time environment checks. Use throw (not return): a return here only ends Begin, and Process would still run. ----
        $ServerRole = Get-OMServerRole
        switch ($ServerRole) {
            'MPS' {
                Write-Verbose -Message 'On PrimaryMPS, proceeding'
            }
            'TRN'  {
                $PrimaryMPS  = Get-Content -Path ([system.io.path]::combine($env:OMHome, 'system', 'receiveHosts'))
                throw ('On a transform server; Epic Print Records should only be modified on the primary MPS: {0}' -f $PrimaryMPS)
            }
            'BKP' {
                $PrimaryMPS  = Get-Content -Path ([system.io.path]::combine($env:OMHome, 'system', 'pingMaster'))
                throw ('On the secondary MPS server, Epic Print Records should only be modified on the primary MPS: {0}' -f $PrimaryMPS)
            }
            default {
                throw 'Not on an OMPlus server'
            }
        }

        if ($DoNotBackup) {
            Write-Verbose -Message 'No backup taken intentionally'
        }
        elseif (New-OMEPSMapBackup) {
            Write-Verbose -Message 'Successful backup of eps_map taken'
        }
        elseif ($Override) {
            Write-Warning -Message 'Override specified; proceeding even without a good backup'
        }
        else {
            throw 'Unable to backup eps_map file; unable to continue'
        }

        # How long to keep retrying when the eps_map is locked (20 x 1.5s = 30s)
        $MaxAttempts  = 20
        $RetryDelayMs = 1500

        # Read once; every piped update changes these same record objects, and the file is written once in End
        $EPSMap    = Get-OMEPSMap
        $MapPath   = $EPSMap.FilePath
        $MapAtRead = Get-Item -LiteralPath $MapPath
        # Windows PowerShell 5.1 reads the size and time only when first used, so read them now, before the map can change
        $null = $MapAtRead.Length
        $Records   = $EPSMap.EPSMap
        $Changed   = 0
        $TypeTableCache = @{}

        $UpdateParameters = 'Destination', 'DriverName', 'TrayName', 'DuplexOption', 'PaperSize', 'IsRX', 'MediaType', 'ServerName'

        # Looks up '!<id>' for a tray / paper size / media type name.  'None' or blank clears the field.
        # Returns $null (after writing an error) when the name is not defined for the driver, or is ambiguous.
        function Resolve-OMUpdateTypeID {
            param([string]$Driver, [string]$Display, [string]$NameProperty, [string]$IdProperty, [string]$Value, [string]$Label)

            if ([string]::IsNullOrWhiteSpace($Value) -or $Value -eq 'None') { return '' }

            $CacheKey = '{0}|{1}' -f $Driver, $Display
            if (-not $TypeTableCache.ContainsKey($CacheKey)) {
                $TypeTableCache[$CacheKey] = @(Get-OMTypeTable -DriverType $Driver -DisplayType $Display)
            }
            $Table = $TypeTableCache[$CacheKey]
            $Found = @($Table | Where-Object { $_.$NameProperty -eq $Value.Trim() })

            switch ($Found.Count) {
                1       { return ('!{0}' -f $Found[0].$IdProperty) }
                0       {
                    Write-Error -Message ('No {0} named "{1}" for driver {2}. Available:{3}{4}' -f
                        $Label, $Value, $Driver, [Environment]::NewLine, (($Table.$NameProperty | Sort-Object) -join [Environment]::NewLine))
                    return $null
                }
                default {
                    Write-Error -Message ('{0} "{1}" matches more than one entry for driver {2}' -f $Label, $Value, $Driver)
                    return $null
                }
            }
        }
    }

    process {
        # Checked here, not in Begin: values piped in by property name are not bound until Process
        if (-not ($UpdateParameters | Where-Object { $PSBoundParameters.ContainsKey($_) })) {
            Write-Error -Message ('No update parameters provided for queue {0}; nothing to do' -f $Queue)
            return
        }

        # Exact (case-insensitive) match on the EPR name; never a partial or regex match
        $QueueName   = $Queue.Trim()
        $MatchingEPR = @($Records | Where-Object { $_.EPR -eq $QueueName })

        switch ($MatchingEPR.Count) {
            0 {
                Write-Error -Message ('No matching record for queue {0}' -f $QueueName)
                return
            }
            1 {
                Write-Verbose -Message ('Found record for queue {0}' -f $QueueName)
                $Record = $MatchingEPR[0]
            }
            default {
                Write-Error -Message ('Multiple records found for queue {0}; correct this (Remove-OMDuplicateEPR) and try again:{1}{2}' -f
                    $QueueName, [Environment]::NewLine, (($MatchingEPR | ConvertTo-OMEPSLine) -join [Environment]::NewLine))
                return
            }
        }

        $Before = $Record | ConvertTo-OMEPSLine
        $Driver = if ($PSBoundParameters.ContainsKey('DriverName')) { $DriverName.Trim() } else { $Record.Driver }

        # Resolve every name first, so a bad value leaves the record completely unchanged
        $NewValues = @{}
        if ($PSBoundParameters.ContainsKey('TrayName')) {
            $NewValues.Tray = Resolve-OMUpdateTypeID -Driver $Driver -Display Trays -NameProperty TrayName -IdProperty TrayID -Value $TrayName -Label 'tray'
        }
        if ($PSBoundParameters.ContainsKey('PaperSize')) {
            $NewValues.Paper = Resolve-OMUpdateTypeID -Driver $Driver -Display PaperSizes -NameProperty PaperSizeName -IdProperty PaperSizeID -Value $PaperSize -Label 'paper size'
        }
        if ($PSBoundParameters.ContainsKey('MediaType')) {
            $NewValues.Media = Resolve-OMUpdateTypeID -Driver $Driver -Display MediaTypes -NameProperty MediaTypeName -IdProperty MediaTypeID -Value $MediaType -Label 'media type'
        }
        if ($NewValues.Values -contains $null) {
            Write-Error -Message ('Queue {0} was not changed' -f $QueueName)
            return
        }

        if ($PSBoundParameters.ContainsKey('DriverName'))   { $NewValues.Driver      = $Driver }
        if ($PSBoundParameters.ContainsKey('Destination'))  { $NewValues.Destination = $Destination.Trim() }
        if ($PSBoundParameters.ContainsKey('DuplexOption')) { $NewValues.Duplex      = if ($DuplexOption -eq 'None') { '' } else { $DuplexOption } }
        if ($PSBoundParameters.ContainsKey('IsRX'))         { $NewValues.RX          = $IsRX.ToLower() }
        if ($PSBoundParameters.ContainsKey('ServerName'))   { $NewValues.Server      = $ServerName.Trim() }

        foreach ($Field in $NewValues.Keys) {
            $Record.$Field = $NewValues[$Field]
        }

        $After = $Record | ConvertTo-OMEPSLine
        if ($After -ceq $Before) {
            Write-Verbose -Message ('Queue {0} already has these values; nothing changed' -f $QueueName)
            return
        }
        $Changed++
        Write-Verbose -Message ('Queue {0}:{1}  before: {2}{1}  after:  {3}' -f $QueueName, [Environment]::NewLine, $Before, $After)
        if ($ShowRecords) {
            Write-Verbose -Message $After -Verbose
        }
    }

    end {
        if ($Changed -eq 0) {
            Write-Verbose -Message 'No records changed; the eps_map was not written'
            return
        }

        if (-not $PSCmdlet.ShouldProcess($MapPath, ('Update {0} EPR record(s)' -f $Changed))) {
            return
        }

        # ---- Write the new map to a temp file in the SAME folder, so it can be swapped in with a rename ----
        $TempPath = '{0}.new_{1}' -f $MapPath, (Get-Date -Format 'yyyyMMdd_HHmmss')
        $Encoding = [System.Text.UTF8Encoding]::new($false)   # no BOM; byte-identical to ASCII for plain text
        $Writer   = [System.IO.StreamWriter]::new($TempPath, $false, $Encoding)
        try {
            foreach ($Line in $EPSMap.Preamble) {
                $Writer.WriteLine($Line)
            }
            foreach ($Record in $Records) {
                # ConvertTo-OMEPSLine keeps the trailing '|' on every record
                $Writer.WriteLine(($Record | ConvertTo-OMEPSLine))
            }
        }
        finally {
            $Writer.Dispose()
        }

        # ---- Swap it in, retrying while the eps_map is locked ----
        $Attempt  = 0
        $Replaced = $false
        while (-not $Replaced -and $Attempt -lt $MaxAttempts) {
            $Attempt++

            # Abort if something else changed the eps_map since we read it; replacing would lose that change
            $MapNow = Get-Item -LiteralPath $MapPath
            if ($MapNow.LastWriteTimeUtc -ne $MapAtRead.LastWriteTimeUtc -or $MapNow.Length -ne $MapAtRead.Length) {
                Write-Error -Message ('The eps_map changed while this command was running; not replacing it. Re-run the command. New file kept at {0}' -f $TempPath)
                return
            }

            try {
                # Rename-based replace: OMPlus sees either the old file or the new one, never a half-written one
                [System.IO.File]::Replace($TempPath, $MapPath, [NullString]::Value)   # [NullString]: PowerShell passes $null to a .NET string parameter as ""
                $Replaced = $true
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
                    Write-Error -Message ('Could not replace the eps_map: {0}. New file kept at {1}' -f $Ex.Message, $TempPath)
                    return
                }
            }
        }

        if (-not $Replaced) {
            Write-Error -Message ('The eps_map stayed locked for {0} seconds; not replaced. New file kept at {1}' -f ($MaxAttempts * $RetryDelayMs / 1000), $TempPath)
            return
        }
        Write-Verbose -Message ('Updated {0} record(s) in {1}' -f $Changed, $MapPath)

        if ($UpdateTransformServer) {
            Update-OMTransformServer
        }
        else {
            Write-Warning -Message 'Do not forget to run Update-OMTransformServer to make the updated EPR active'
        }
    }
}
