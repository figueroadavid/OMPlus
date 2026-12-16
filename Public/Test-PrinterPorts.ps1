function Test-PrinterPorts {
    <#
    .SYNOPSIS
        Tests the connectivity of TCP ports on specified printers.
    .DESCRIPTION
        This function tests the connectivity of TCP ports on specified printers, either by name or IP address.
        The printers can be Windows printers, or OMPlus printers. The function uses a runspace pool to perform 
        the tests concurrently, with a configurable throttle limit.
    .PARAMETER WindowsPrinterName
        The names of the Windows printers to test.  
        This list is exclusive with the OMPlusPrinterName and IPAddress parameters.
    .PARAMETER OMPlusPrinterName
        The names of the OMPlus printers to test.
        This list is exclusive with the WindowsPrinterName and IPAddress parameters.
    .PARAMETER IPAddress
        The IP addresses of the printers to test.
        This list is exclusive with the WindowsPrinterName and OMPlusPrinterName parameters.
    .PARAMETER TCPPort
        The TCP ports to test.
    .PARAMETER TimeOutInMilliseconds
        The timeout in milliseconds for each port test.
    .PARAMETER ThrottleLimit
        The maximum number of concurrent tests to run.
    .PARAMETER SkipPorts
        The TCP ports to skip during testing. 
    .NOTES
        If there is a large number of printers input to test, it may take some time to complete.
    .EXAMPLE
        PS C:> Test-PrinterPorts -WindowsPrinterName ( (get-printer).name) | format-table -AutoSize

        PrinterName              PrinterIPAddress TCP80 TCP443 TCP515 TCP9100
        -----------              ---------------- ----- ------ ------ -------
        PRINTER01                192.0.2.1        False  False  False   False
        PRINTER02                192.0.2.2         True   True   True    True
        PRINTER03                192.0.2.3         True  False   True    True
        PRINTER04                192.0.2.4         True   True   True    True
        PRINTER05                192.0.2.5         True   True   True    True
        PRINTER06                192.0.2.6         True   True   True    True
        PRINTER07                192.0.2.7        False  False  False   False
        PRINTER08                192.0.2.8        False  False  False   False
        PRINTER09                192.0.2.9         True   True   True    True
        PRINTER10                192.0.2.10        True   True   True    True
        PRINTER11                192.0.2.11        True  False   True    True
        PRINTER12                192.0.2.12        True  False   True    True
        PRINTER13                192.0.2.13        True   True   True    True
        ...

        Shows a table of all the windows printers on a server, and their status for the standard printing ports.
    .EXAMPLE
        PS C:\Windows\System32> Test-PrinterPorts -OMPlusPrinterName (Get-OMPrinterList -Filter lab-*) -Verbose | format-table -AutoSize
        VERBOSE: Starting list of TCP ports is 80, 443, 515, 9100
        VERBOSE: No TCP ports were skipped.
        VERBOSE: Final list of TCP ports to test is 80, 443, 515, 9100

        PrinterName PrinterIPAddress TCP80 TCP443 TCP515 TCP9100
        ----------- ---------------- ----- ------ ------ -------
        LAB-01      198.51.100.1      True  False   True    True
        LAB-02      198.51.100.2      True   True   True    True
        LAB-03      198.51.100.3      True   True   True    True
        LAB-04      198.51.100.4      True   True   True    True
        LAB-05      198.51.100.5     False  False   True    True
        LAB-06      198.51.100.6     False  False   True    True
        LAB-07      198.51.100.7      True  False   True    True
        LAB-08      198.51.100.8      True  False   True    True
        LAB-09      198.51.100.9     False  False  False    True
        LAB-10      198.51.100.10     True  False   True    True
        LAB-11      198.51.100.11    False  False  False   False
        LAB-12      198.51.100.12     True   True   True    True
        ...
        
        Shows a table of all the OMPlus printers that begin with the name lab-*

    .EXAMPLE
        PS C:\Windows\system32> $iplist = '203.0.113.1','203.0.113.2','203.0.113.3','203.0.113.4','203.0.113.5','203.0.113.6','203.0.113.7','203.0.113.8','203.0.113.9','203.0.113.10','203.0.113.11'
        PS C:\Windows\system32> Test-PrinterPorts -IPAddress $iplist | format-table -AutoSize

        PrinterName PrinterIPAddress TCP80 TCP443 TCP515 TCP9100
        ----------- ---------------- ----- ------ ------ -------
                    203.0.113.1      False  False  False   False
                    203.0.113.2       True  False   True    True
                    203.0.113.3       True   True   True    True
                    203.0.113.4       True  False   True    True
                    203.0.113.5      False  False  False   False
                    203.0.113.6      False  False  False   False
                    203.0.113.7       True  False   True    True
                    203.0.113.8       True   True   True    True
                    203.0.113.9       True  False   True    True
                    203.0.113.10      True   True   True    True
                    203.0.113.11      True   True   True    True

        Shows an example of a set of tests against a series of ip addresses.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory, ValueFromPipelineByPropertyName, ParameterSetName = 'Windows')]
        [string[]]$WindowsPrinterName,

        [Parameter(Mandatory, ValueFromPipelineByPropertyName, ParameterSetName = 'OMPlus')]
        [string[]]$OMPlusPrinterName,

        [Parameter(Mandatory, ValueFromPipelineByPropertyName, ParameterSetName = 'IPaddress')]
        [ipaddress[]]$IPAddress,

        [Parameter(ValueFromPipelineByPropertyName = $true)]
        [ValidateRange(1, 65535)]
        [int[]]$TCPPort = @(80, 443, 515, 9100),

        [Parameter(ValueFromPipelineByPropertyName = $true)]
        [ValidateRange(1, 300000)]
        [int]$TimeOutInMilliseconds = 3000,

        [Parameter()]
        [ValidateRange(1, 256)]
        [int]$ThrottleLimit = 32,

        [Parameter()]
        [ValidateRange(1, 65535)]
        [int[]]$SkipPorts
    )

    begin {
        if ($PSCmdlet.ParameterSetName -eq 'OMPlus' -and $null -eq [System.Environment]::GetEnvironmentVariable('OMHome')) {
            throw 'The OMHome environment variable is not set. The OMPlus parameter set requires the OMHome environment variable to be set.'
        }

        if ($PSCmdlet.ParameterSetName -eq 'Windows') {
            try {
                Import-Module -Name 'PrintManagement' -ErrorAction Stop
            }
            catch {
                throw ('Unable to import PrintManagement module: {0}' -f $_.Exception.Message)
            }
        }

        Write-Verbose -Message ('Starting list of TCP ports is {0}' -f ($TCPPort -join ', '))

        if ($null -ne $SkipPorts -and $SkipPorts.Count -gt 0) {
            Write-Verbose -Message ('Skipping TCP ports {0}' -f ($SkipPorts -join ', '))
            $TCPPort = $TCPPort | Where-Object { $_ -notin $SkipPorts } | Select-Object -Unique
        }
        else {
            Write-Verbose -Message 'No TCP ports were skipped.'
            $TCPPort = $TCPPort | Select-Object -Unique
        }

        Write-Verbose -Message ('Final list of TCP ports to test is {0}' -f ($TCPPort -join ', '))

        if ($TCPPort.Count -eq 0) {
            throw 'No TCP ports were selected for testing.'
        }

        $PortTestScriptBlock = {
            param(
                [int]$TestId,
                [string]$PrinterName,
                [string]$PrinterIPAddress,
                [int]$TCPPort,
                [int]$TimeOutInMilliseconds
            )

            $TCPClient = $null
            $Connection = $null
            $ValidConnection = $false

            try {
                $TCPClient = [System.Net.Sockets.TcpClient]::new()
                $Connection = $TCPClient.BeginConnect($PrinterIPAddress, $TCPPort, $null, $null)
                $ConnectionWait = $Connection.AsyncWaitHandle.WaitOne($TimeOutInMilliseconds, $false)

                if ($true -eq $ConnectionWait) {
                    try {
                        $TCPClient.EndConnect($Connection)
                        $ValidConnection = $true
                    }
                    catch {
                        $ValidConnection = $false
                    }
                }
            }
            catch {
                $ValidConnection = $false
            }
            finally {
                if ($null -ne $Connection) {
                    $Connection.AsyncWaitHandle.Close()
                }

                if ($null -ne $TCPClient) {
                    $TCPClient.Close()
                    $TCPClient.Dispose()
                }
            }

            [pscustomobject]@{
                TestId           = $TestId
                PrinterName      = $PrinterName
                PrinterIPAddress = $PrinterIPAddress
                TCPPort          = $TCPPort
                Open             = $ValidConnection
            }
        }

        $GetWindowsPrinterIPAddress = {
            param(
                [Parameter()]
                [string]$PrinterName
            )

            try {
                $ThisPrinter = Get-Printer -Name $PrinterName -ErrorAction Stop
                $ThisPrinterPort = Get-PrinterPort -Name $ThisPrinter.PortName -ErrorAction Stop

                if ($null -eq $ThisPrinterPort) {
                    Write-Warning -Message ('[{0}] Unable to retrieve port information for printer {1}' -f [datetime]::Now, $PrinterName)
                    return $null
                }

                if ([string]::IsNullOrWhiteSpace($ThisPrinterPort.PrinterHostAddress)) {
                    Write-Warning -Message ('[{0}] Printer port does not have a PrinterHostAddress for printer {1}' -f [datetime]::Now, $PrinterName)
                    return $null
                }

                return $ThisPrinterPort.PrinterHostAddress
            }
            catch {
                Write-Warning -Message ('[{0}] Unable to retrieve IP address for printer {1}: {2}' -f [datetime]::Now, $PrinterName, $_.Exception.Message)
                return $null
            }
        }

        $GetOMPlusPrinterIPAddress = {
            param(
                [Parameter()]
                [string]$PrinterName
            )

            $PrinterConfigFile = [System.IO.Path]::Combine($env:OMHome, 'printers', $PrinterName, 'configuration')

            if ($false -eq [System.IO.File]::Exists($PrinterConfigFile)) {
                throw ('Unable to find configuration file for printer {0}: {1}' -f $PrinterName, $PrinterConfigFile)
            }

            $DeviceLine = Get-Content -Path $PrinterConfigFile -ErrorAction Stop |
            Where-Object { $_ -match '^Device:\s*(?<DeviceValue>.*)$' } |
            Select-Object -First 1

            if ($null -eq $DeviceLine) {
                throw ('Unable to retrieve device configuration for printer {0}' -f $PrinterName)
            }

            if ($DeviceLine -notmatch '^Device:\s*(?<DeviceValue>.*)$') {
                throw ('Unable to parse device configuration for printer {0}' -f $PrinterName)
            }

            $ResolvedIPAddress = $Matches['DeviceValue'].Split('!')[0].Trim()

            if ([string]::IsNullOrWhiteSpace($ResolvedIPAddress)) {
                throw ('Device configuration did not contain an IP address for printer {0}' -f $PrinterName)
            }

            return $ResolvedIPAddress
        }

        $PrinterObjectList = [System.Collections.Generic.List[object]]::new()
        $PrinterObjectId = 0
    }

    process {
        switch ($PSCmdlet.ParameterSetName) {
            'Windows' {
                foreach ($Printer in $WindowsPrinterName) {
                    $IP = & $GetWindowsPrinterIPAddress -PrinterName $Printer

                    if ($false -eq [string]::IsNullOrWhiteSpace($IP)) {
                        $PrinterObjectId++

                        $PrinterObjectList.Add(
                            [pscustomobject]@{
                                TestId           = $PrinterObjectId
                                PrinterName      = $Printer
                                PrinterIPAddress = $IP.ToString()
                            }
                        )
                    }
                }
            }

            'OMPlus' {
                foreach ($Printer in $OMPlusPrinterName) {
                    $IP = & $GetOMPlusPrinterIPAddress -PrinterName $Printer

                    if ($false -eq [string]::IsNullOrWhiteSpace($IP)) {
                        $PrinterObjectId++

                        $PrinterObjectList.Add(
                            [pscustomobject]@{
                                TestId           = $PrinterObjectId
                                PrinterName      = $Printer
                                PrinterIPAddress = $IP.ToString()
                            }
                        )
                    }
                }
            }

            'IPaddress' {
                foreach ($IP in $IPAddress) {
                    if ($null -ne $IP) {
                        $PrinterObjectId++

                        $PrinterObjectList.Add(
                            [pscustomobject]@{
                                TestId           = $PrinterObjectId
                                PrinterName      = $null
                                PrinterIPAddress = $IP.ToString()
                            }
                        )
                    }
                }
            }
        }
    }

    end {
        $TestList = @($PrinterObjectList)

        if ($TestList.Count -eq 0) {
            throw 'No valid printer names or IP addresses were provided.'
        }

        $RunspacePool = $null
        $ActiveJobs = [System.Collections.Generic.List[object]]::new()
        $TestQueue = [System.Collections.Queue]::new()
        $PortResults = @{}

        foreach ($Printer in $TestList) {
            foreach ($Port in $TCPPort) {
                $TestQueue.Enqueue(
                    [pscustomobject]@{
                        TestId           = $Printer.TestId
                        PrinterName      = $Printer.PrinterName
                        PrinterIPAddress = $Printer.PrinterIPAddress
                        TCPPort          = $Port
                    }
                )
            }
        }

        try {
            $RunspacePool = [System.Management.Automation.Runspaces.RunspaceFactory]::CreateRunspacePool(1, $ThrottleLimit)
            $RunspacePool.Open()

            while ($TestQueue.Count -gt 0 -or $ActiveJobs.Count -gt 0) {
                while ($TestQueue.Count -gt 0 -and $ActiveJobs.Count -lt $ThrottleLimit) {
                    $ThisTest = $TestQueue.Dequeue()

                    $PowerShell = [System.Management.Automation.PowerShell]::Create()
                    $PowerShell.RunspacePool = $RunspacePool

                    $null = $PowerShell.AddScript($PortTestScriptBlock.ToString())
                    $null = $PowerShell.AddArgument($ThisTest.TestId)
                    $null = $PowerShell.AddArgument($ThisTest.PrinterName)
                    $null = $PowerShell.AddArgument($ThisTest.PrinterIPAddress)
                    $null = $PowerShell.AddArgument($ThisTest.TCPPort)
                    $null = $PowerShell.AddArgument($TimeOutInMilliseconds)

                    $Handle = $PowerShell.BeginInvoke()

                    $ActiveJobs.Add(
                        [pscustomobject]@{
                            TestId           = $ThisTest.TestId
                            PrinterName      = $ThisTest.PrinterName
                            PrinterIPAddress = $ThisTest.PrinterIPAddress
                            TCPPort          = $ThisTest.TCPPort
                            PowerShell       = $PowerShell
                            Handle           = $Handle
                        }
                    )
                }

                $CompletedJobFound = $false

                for ($Index = $ActiveJobs.Count - 1; $Index -ge 0; $Index--) {
                    $Job = $ActiveJobs[$Index]

                    if ($false -eq $Job.Handle.IsCompleted) {
                        continue
                    }

                    $CompletedJobFound = $true

                    try {
                        $Results = $Job.PowerShell.EndInvoke($Job.Handle)

                        foreach ($Result in $Results) {
                            if ($false -eq $PortResults.ContainsKey($Result.TestId)) {
                                $PortResults[$Result.TestId] = @{}
                            }

                            $PortResults[$Result.TestId][$Result.TCPPort] = [bool]$Result.Open
                        }
                    }
                    catch {
                        if ($false -eq $PortResults.ContainsKey($Job.TestId)) {
                            $PortResults[$Job.TestId] = @{}
                        }

                        $PortResults[$Job.TestId][$Job.TCPPort] = $false
                    }
                    finally {
                        if ($null -ne $Job.PowerShell) {
                            $Job.PowerShell.Dispose()
                        }

                        $ActiveJobs.RemoveAt($Index)
                    }
                }

                if ($false -eq $CompletedJobFound -and $ActiveJobs.Count -gt 0) {
                    Start-Sleep -Milliseconds 50
                }
            }

            foreach ($Printer in $TestList) {
                $Output = [ordered]@{
                    PrinterName      = $Printer.PrinterName
                    PrinterIPAddress = $Printer.PrinterIPAddress
                }

                foreach ($Port in $TCPPort) {
                    $Output[('TCP{0}' -f $Port)] = $null
                }

                if ($PortResults.ContainsKey($Printer.TestId)) {
                    foreach ($Port in $PortResults[$Printer.TestId].Keys) {
                        $Output[('TCP{0}' -f $Port)] = $PortResults[$Printer.TestId][$Port]
                    }
                }

                [pscustomobject]$Output
            }
        }
        finally {
            foreach ($Job in $ActiveJobs) {
                if ($null -ne $Job.PowerShell) {
                    $Job.PowerShell.Dispose()
                }
            }

            if ($null -ne $RunspacePool) {
                $RunspacePool.Close()
                $RunspacePool.Dispose()
            }
        }
    }
}