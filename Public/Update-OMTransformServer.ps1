function Update-OMTransformServer {
    <#
    .SYNOPSIS
        It uses the pingmsg.exe utility to trigger updates on the Transform servers

    .DESCRIPTION
        It uses the sendHosts file which contains the FQDN's of all the transform servers to
        send the updates. The primary goal is to replicate the eps_map file from the .\system directory
        on the master print server to the .\constants folder on the transform servers.
        Servers whose eps_map already matches are skipped.  After an update, the hash on the transform server
        is checked again for up to 30 seconds, and a warning is written if it still does not match.
    .EXAMPLE
        PS C:\> Update-OMTransformServer -Verbose
        VERBOSE: On PrimaryMPS, proceeding
        VERBOSE: On the primary MPS, continuing
        VERBOSE: The eps_map hashes are not the same; updating this host srvtran01
        VERBOSE: Using pingmsg to update host: srvtran01
        VERBOSE: The filehashes are identical; srvtran01 updated properly
        VERBOSE: The filehashes are identical for srvtran02; not running the update
    .PARAMETER HashAlgorithm
        Lets the user specify an algorithm for the filehash checking. 
        It is set to a default of SHA256.  
        The options are 'SHA1','SHA256','SHA384','SHA512','MD5'
    .INPUTS
        [string]
    .OUTPUTS
        [none]
    .NOTES
        By default, external changes to the eps_map file do not get replicated to the Transforms servers,
        so this function is necessary to guarantee the changes made are replicated to them.
        Requires PowerShell remoting to the transform servers, to read the file hashes.
    #>

    [cmdletbinding()]
    param(
        [parameter(ValueFromPipelineByPropertyName)]
        [ValidateSet('SHA1','SHA256','SHA384','SHA512','MD5')]
        [String]$HashAlgorithm  = 'SHA256'
    )

    $ServerRole = Get-OMServerRole
    switch ($ServerRole) {
        'MPS' {
            Write-Verbose -Message 'On PrimaryMPS, proceeding'
        }
        'TRN'  {
            $PrimaryMPS  = Get-Content -Path ([system.io.path]::combine($env:OMHome, 'system', 'receiveHosts'))
            Write-Warning -Message ('On a transform server; the transform update process should only be triggered on the primary MPS: {0}' -f $PrimaryMPS)
            return 
        }
        'BKP' {
            $PrimaryMPS  = Get-Content -Path ([system.io.path]::combine($env:OMHome, 'system', 'pingMaster'))
            Write-Warning -Message ('On the secondary MPS server, the transform update process should only be triggered on the primary MPS: {0}' -f $PrimaryMPS)
            return 
        }
        default {
            Write-Warning -Message 'Not on an OMPlus server'
            return 
        }
    }

    $EPSMapPath     = [System.IO.Path]::Combine($env:OMHOME, 'system', 'eps_map')

    if (Test-Path -Path $EPSMapPath) {
        Write-Verbose -Message 'On the primary MPS, continuing'
        $EPSMapFileHash = Get-FileHash -Path $EPSMapPath -Algorithm $HashAlgorithm | 
                            Select-Object -ExpandProperty Hash
    }
    else {
        throw 'Not on the Primary MPS, unable to proceed'
    }

    $PingMsgPath        = [IO.Path]::Combine($env:OMHOME, 'bin', 'pingmsg.exe')
    $TransformServers   = Get-Content -Path ([System.IO.Path]::Combine($env:OMHOME, 'system', 'sendHosts'))

    $GetRemoteEPSHash = {
        $EPSMapPath     = [system.io.path]::Combine($env:OMHOME, 'constants', 'eps_map')
        Get-FileHash -Path $EPSMapPath -Algorithm $using:HashAlgorithm | Select-Object -ExpandProperty Hash
    }

    # How long to wait for a transform server to copy the eps_map after pingmsg (15 x 2s = 30s)
    $MaxChecks          = 15
    $CheckDelaySeconds  = 2

    $TransformServers | foreach-object {
        $thisHost       = $_
        $TransformHash  = Invoke-Command -ComputerName $thisHost -ScriptBlock $GetRemoteEPSHash
        if ($TransformHash -eq $EPSMapFileHash) {
            $Message    = 'The filehashes are identical for {0}; not running the update' -f $thisHost
            Write-Verbose -Message $Message
        }
        else {
            $Message    = 'The eps_map hashes are not the same; updating this host {0}' -f $thisHost
            Write-Verbose -Message $Message
            Write-Verbose -Message ('Using pingmsg to update host: {0}' -f $thisHost )
            $pingSplat = @{
                FilePath            = $PingMsgPath
                ArgumentList        = $thisHost
                Wait                = $true
                WindowStyle         = 'Hidden'
                WorkingDirectory    = [system.io.path]::Combine($env:OMHOME, 'bin')
            }
            Start-Process @pingSplat -Verb RunAs

            # pingmsg only asks the server to copy the file, so check that the copy really arrived
            $Updated = $false
            for ($Check = 1; $Check -le $MaxChecks -and -not $Updated; $Check++) {
                Start-Sleep -Seconds $CheckDelaySeconds
                # Errors are kept quiet while retrying; the last one is included in the warning below
                $TransformHash = Invoke-Command -ComputerName $thisHost -ScriptBlock $GetRemoteEPSHash -ErrorAction SilentlyContinue -ErrorVariable CheckError
                $Updated       = $TransformHash -eq $EPSMapFileHash
            }
            if ($Updated) {
                Write-Verbose -Message ('The filehashes are identical; {0} updated properly' -f $thisHost)
            }
            else {
                $Reason = if ($CheckError) { 'the hash could not be read: {0}' -f $CheckError[0] } else { 'the hashes still do not match' }
                Write-Warning -Message ('The eps_map update could not be confirmed on {0} after {1} seconds; {2}' -f
                    $thisHost, ($MaxChecks * $CheckDelaySeconds), $Reason)
            }
        }
    }
}
