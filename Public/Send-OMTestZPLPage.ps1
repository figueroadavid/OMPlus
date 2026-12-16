
function Send-OMTestZPLPage {
    <#
    .SYNOPSIS
        Sends a ZPL test label to a Zebra printer using RAW or LPR printing.

    .DESCRIPTION
        By default, the function sends ZPL directly to TCP port 9100 (RAW).
        Optionally, it can send the same ZPL using LPR with a specified queue name.

    .PARAMETER IPAddress
        The IP address of the printer(s) to send the test page to. 
        This is a mandatory parameter and can accept multiple addresses.

    .PARAMETER QueueName
        The LPR queue name (used only with -LPR). It defaults to 'ZPL' which is normally used by Zebra printers for 
        direct testing.  Printing through an LPD server does require the correct name.

    .PARAMETER LPR
        Switch to use LPR (TCP 515) instead of RAW 9100.

    .EXAMPLE
        Send-OMTestZPLPage -IPAddress 192.0.2.10 -Verbose

    .EXAMPLE
        Send-OMTestZPLPage -IPAddress 192.0.2.10 -QueueName ZPL -LPR -Verbose
    #>

    [CmdletBinding(DefaultParameterSetName = 'RAW')]
    param(
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [string[]]$IPAddress,

        [Parameter(ParameterSetName = 'LPR')]
        [string]$QueueName = 'ZPL',

        [Parameter(ParameterSetName = 'LPR')]
        [switch]$LPR
    )

    begin {
        $zpl = '^XA^FO50,50^ADN,36,20^FDTEST^FS^XZ'
        $bytes = [System.Text.Encoding]::ASCII.GetBytes($zpl)
    }

    process {
        foreach ($ip in $IPAddress) {
            switch ($PSCmdlet.ParameterSetName) {

                'RAW' {
                    try {
                        $client = [System.Net.Sockets.TcpClient]::new($ip, 9100)
                        $stream = $client.GetStream()

                        $stream.Write($bytes, 0, $bytes.Length)
                        $stream.Flush()

                        Write-Verbose -Message ('RAW: Sent {0} bytes to {1}:9100' -f $bytes.Length, $ip)
                    }
                    finally {
                        if ($stream) { $stream.Dispose() }
                        if ($client) { $client.Close() }
                    }
                }

                'LPR' {
                    try {
                        $client = [System.Net.Sockets.TcpClient]::new($ip, 515)
                        $stream = $client.GetStream()

                        # --- LPR protocol (RFC 1179, minimal implementation) ---

                        # Send "receive print job" command
                        $command = [byte[]](0x02) + [System.Text.Encoding]::ASCII.GetBytes("$QueueName`n")
                        $stream.Write($command, 0, $command.Length)
                        $null = $stream.ReadByte()

                        # Send control file (minimal)
                        $control = "Hlocalhost`nPpowershell`n"
                        $controlBytes = [System.Text.Encoding]::ASCII.GetBytes($control)

                        $ctrlHeader = [byte[]](0x02) + [System.Text.Encoding]::ASCII.GetBytes("$($controlBytes.Length) cfA001`n")
                        $stream.Write($ctrlHeader, 0, $ctrlHeader.Length)
                        $null = $stream.ReadByte()

                        $stream.Write($controlBytes, 0, $controlBytes.Length)
                        $stream.WriteByte(0x00)
                        $null = $stream.ReadByte()

                        # Send data file (ZPL)
                        $dataHeader = [byte[]](0x03) + [System.Text.Encoding]::ASCII.GetBytes("$($bytes.Length) dfA001`n")
                        $stream.Write($dataHeader, 0, $dataHeader.Length)
                        $null = $stream.ReadByte()

                        $stream.Write($bytes, 0, $bytes.Length)
                        $stream.WriteByte(0x00)
                        $Null = $stream.ReadByte()

                        Write-Verbose -Message ('LPR: Sent {0} bytes to {1} (queue: {2})' -f $bytes.Length, $ip, $QueueName)
                    }
                    finally {
                        if ($stream) { $stream.Dispose() }
                        if ($client) { $client.Close() }
                    }
                }
            }
        }
    }
}
