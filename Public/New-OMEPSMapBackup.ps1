function New-OMEPSMapBackup {
    <#
    .SYNOPSIS
        Creates backups of the current eps_map file
    .DESCRIPTION
        Creates copies of the current eps_map file;
        After a successful backup, older copies are deleted.  Every backup made today is kept, plus the 10 most
        recent from earlier days, so a busy day cannot push out all of the older backups.
    .EXAMPLE
        PS C:\> New-OMEPSBackup
        True
    .INPUTS
        [none]
    .OUTPUTS
        [bool]
    .NOTES
        The script returns a true or false if the backup succeeds, or does not.
        It also performs some self-management of backups.
    #>
    [cmdletbinding()]
    param()
    $ServerRole = Get-OMServerRole 
    switch ($ServerRole) {
        'MPS' {
            $Message = 'On the primary MPS server'
            write-verbose -message $Message
        }
        'TRN'  {
            $Message = 'On a transform server, this is the wrong place to create an eps_map backup'
            throw $Message
            return 
        }
        'BKP' {
            $Message = 'On the secondary MPS server, the eps_map is not available'
            throw $Message
            return 
        }
        default {
            $Message = 'Not on an OMPlus server'
            throw $Message
            return 
        }
    }

    $OMSystemPath = [system.io.path]::combine($env:OMHOME, 'system')

    $MaxOlderBackups = 10
    $EPSMap_Today   = 'eps_map.{0:yyyyMMdd}_' -f [datetime]::Today
    $EPSMapPath     = [io.path]::combine($env:OMHOME, 'system', 'eps_map')
    $BackupPath     = [io.path]::Combine($env:OMHOME, 'system', ('eps_map.{0:yyyyMMdd_HHmm}' -f [datetime]::Now))

    try {
        Copy-Item -Path $EPSMapPath -Destination $BackupPath -ErrorAction Stop
        Write-Verbose -Message ('eps_map file backed up to {0}' -f $BackupPath)

        # Only files named exactly like a backup are considered; the name sorts by date
        $OldBackups = @(Get-ChildItem -LiteralPath $OMSystemPath -File -Filter 'eps_map.*' |
            Where-Object { $_.Name -match '^eps_map\.\d{8}_\d{4}$' -and -not $_.Name.StartsWith($EPSMap_Today) } |
            Sort-Object -Property Name -Descending |
            Select-Object -Skip $MaxOlderBackups)
        foreach ($OldBackup in $OldBackups) {
            try {
                Remove-Item -LiteralPath $OldBackup.FullName -ErrorAction Stop
                Write-Verbose -Message ('Removed old backup {0}' -f $OldBackup.FullName)
            }
            catch {
                Write-Warning -Message ('Failed to remove old backup ({0}): {1}' -f $OldBackup.FullName, $_.Exception.Message)
            }
        }

        $true
    }
    catch {
        Write-Warning -Message 'Unable to backup eps_map file'
        $false
    }
}
