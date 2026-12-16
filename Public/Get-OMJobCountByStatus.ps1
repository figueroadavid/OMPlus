function Get-OMJobCountByStatus {
    <#
    .SYNOPSIS
        Provides the current status counts for the current server
    .DESCRIPTION
        Uses dccgrp.exe to get the list of jobs in each requested status and presents the list of statuses.
    .EXAMPLE
        PS C:\> Get-OMJobCountByStatus -Status all
        Name                           Value
        ----                           -----
        2big                           0
        2dumb                          0
        activ                          0
        busy                           0
        can                            0
        Change Password                0
        cmplt                          0
        faild                          0
        faxed                          0
        fpend                          0
        held                           0
        intrd                          0
        maild                          0
        partl                          0
        prntd                          96
        proc                           0
        purg                           0
        ready                          15
        retry                          0
        sent                           0
        spool                          0
        susp                           0
        timed                          0
        xfer                           0
    .INPUTS
        [string]
    .OUTPUTS
        [hashtable]
    .NOTES
        The 'proc' category rarely has anything over 0 and jobs that appear hung in the GUI will not show up
        in the proc count here.
    .PARAMETER Status
        This is the list of statuses you can check.
            all,    activ,      busy,   can,    cmplt,  faild,
            faxed,  fpend,      held,   intrd,  maild,  partl,
            prntd,  proc,       purg,   ready,  retry,  sent,
            spool,  susp,       timed,  xfer,
            Change Password,    2big,   2dumb
        'active' and 'malid' are still accepted, and are counted as 'activ' and 'maild'.
    .PARAMETER Sorted
        Sorts the returned list alphabetically
    #>

    [CmdletBinding()]
    param(
        [Parameter(ValueFromPipelineByPropertyName)]
        [ValidateSet('all', 'activ', 'busy', 'can', 'cmplt', 'faild', 'faxed',
                     'fpend', 'held', 'intrd', 'maild', 'partl', 'prntd',
                     'proc', 'purg', 'ready', 'retry', 'sent', 'spool', 'susp', 'timed',
                     'Change Password', 'xfer', '2big', '2dumb', '*',
                     'active', 'malid'   # old spellings, translated below
                     )]
        [string[]]$Status = ('ready', 'can', 'intrd', 'prntd'),

        [Parameter(ValueFromPipelineByPropertyName)]
        [switch]$Sorted
    )

    if ([string]::IsNullOrWhiteSpace($env:OMHOME)) {
        throw 'Not on OMPlus server, unable to do anything'
    }
    Write-Verbose -Message 'On OMPlus server, continue'

    $DCCGrpPath = [System.IO.Path]::Combine($env:OMHOME, 'bin', 'dccgrp.exe')
    if (-not (Test-Path -LiteralPath $DCCGrpPath -PathType Leaf)) {
        throw ('dccgrp.exe not found at {0}' -f $DCCGrpPath)
    }

    $AllStatuses = 'activ', 'busy', 'can', 'cmplt', 'faild', 'faxed',
                   'fpend', 'held', 'intrd', 'maild', 'partl', 'prntd',
                   'proc', 'purg', 'ready', 'retry', 'sent', 'spool', 'susp', 'timed',
                   'Change Password', 'xfer', '2big', '2dumb'

    if ($Status -contains 'all' -or $Status -contains '*') {
        $Status = $AllStatuses
    }

    # The status names dccgrp uses are activ and maild; translate the old spellings, and drop repeats
    $Status = @($Status | ForEach-Object {
        switch ($_) {
            'active' { 'activ' }
            'malid'  { 'maild' }
            default  { $_ }
        }
    } | Select-Object -Unique)

    # Ordered, so the results come back in the order requested (a plain hashtable has no fixed order)
    $Return = [ordered]@{}

    foreach ($State in $Status) {
        Write-Verbose -Message ('Processing list for ({0})' -f $State)

        $Output = & $DCCGrpPath list ('status={0}' -f $State) 2>&1
        if ($LASTEXITCODE -ne 0) {
            Write-Error -Message ('dccgrp failed for status {0} (exit {1}): {2}' -f $State, $LASTEXITCODE, ($Output -join ' '))
            $Return[$State] = $null
            continue
        }

        # Count the distinct request IDs in the output (RI + 6 digits, e.g. RI081000), rather than every line
        # that is not "No requests", so headers or blank lines are not counted as jobs
        $RIDs = @($Output | ForEach-Object { [regex]::Matches([string]$_, '\bRI\d{6}\b') } |
            ForEach-Object Value | Select-Object -Unique)
        $Return[$State] = $RIDs.Count
    }

    if ($Sorted) {
        $SortedReturn = [ordered]@{}
        foreach ($Key in ($Return.Keys | Sort-Object)) {
            $SortedReturn[$Key] = $Return[$Key]
        }
        $SortedReturn
    }
    else {
        $Return
    }
}
