function Get-OMMPSServer {
    <#
    .SYNOPSIS
        Returns the primary and secondary Master Print Server names, and whether this server is the primary.
    .DESCRIPTION
        Private helper.  Replaces the $OMVariables / $IsOMPLusPrimaryMPS / $OMPrimaryMPS / $OMSecondaryMPS
        variables the module used to set when it was loaded.
            On the primary MPS:   pingMaster contains 'none'; the secondary comes from the 'Backup=' line in pingParms.
            On the secondary MPS: pingMaster contains the primary MPS name.
        Throws on any other kind of server (transform, or not OMPlus).
    .EXAMPLE
        PS C:\> Get-OMMPSServer

        IsPrimary PrimaryMPS          SecondaryMPS        PrinterPath
        --------- ----------          ------------        -----------
             True mps01.contoso.com   mps02.contoso.com   C:\Plus\OMPlus\server\printers
    .OUTPUTS
        [pscustomobject] with IsPrimary, PrimaryMPS, SecondaryMPS, PrinterPath, BinPath, SystemPath
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param()

    $Role = Get-OMServerRole
    if ($Role -notin 'MPS', 'BKP') {
        throw ('This must be run on the primary or secondary MPS; this server role is {0}' -f $Role)
    }

    $SystemPath = [System.IO.Path]::Combine($env:OMHOME, 'system')
    $LocalName  = [System.Net.Dns]::GetHostEntry($env:COMPUTERNAME).HostName

    $PingMasterPath = [System.IO.Path]::Combine($SystemPath, 'pingMaster')
    $PingMaster     = if (Test-Path -LiteralPath $PingMasterPath -PathType Leaf) {
        (Get-Content -LiteralPath $PingMasterPath -TotalCount 1).Trim()
    }

    if ([string]::IsNullOrWhiteSpace($PingMaster) -or $PingMaster -eq 'none') {
        $IsPrimary   = $true
        $PrimaryMPS  = $LocalName
        $PingParmsPath = [System.IO.Path]::Combine($SystemPath, 'pingParms')
        $BackupLine  = if (Test-Path -LiteralPath $PingParmsPath -PathType Leaf) {
            Get-Content -LiteralPath $PingParmsPath | Where-Object { $_ -match '^\s*Backup\s*=' } | Select-Object -First 1
        }
        $SecondaryMPS = if ($BackupLine) { ($BackupLine -split '=', 2)[1].Trim() }
        if ([string]::IsNullOrWhiteSpace($SecondaryMPS)) {
            Write-Warning -Message ('No secondary MPS is configured (no Backup= line in {0})' -f $PingParmsPath)
            $SecondaryMPS = $null
        }
    }
    else {
        $IsPrimary    = $false
        $PrimaryMPS   = $PingMaster
        $SecondaryMPS = $LocalName
    }

    [pscustomobject]@{
        IsPrimary    = $IsPrimary
        PrimaryMPS   = $PrimaryMPS
        SecondaryMPS = $SecondaryMPS
        PrinterPath  = [System.IO.Path]::Combine($env:OMHOME, 'printers')
        BinPath      = [System.IO.Path]::Combine($env:OMHOME, 'bin')
        SystemPath   = $SystemPath
    }
}
