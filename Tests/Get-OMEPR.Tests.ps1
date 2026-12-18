BeforeAll {
    . (Join-Path $PSScriptRoot 'TestHelpers.ps1')
    . (Get-OMSource 'Get-OMEPR', 'Resolve-OMTypeName')
    $script:SavedOMHOME = $env:OMHOME
    $env:OMHOME = New-OMTestHome -Root $TestDrive -Role MPS
    New-OMTestTypesConf -Path ([System.IO.Path]::Combine($env:OMHOME, 'system', 'types.conf'))

    $script:Records = @(
        New-OMTestEPSRecord -EPR 'ZZ-108-37'     -Destination 'ZZ-108-37' -Tray '!1'   -Paper '!1' -Media '!257' -Duplex 'Horizontal'
        New-OMTestEPSRecord -EPR 'ZZ-108-37-RX$' -Destination 'ZZ-108-37' -Tray '!257' -Paper '!5' -RX 'y' -Duplex 'Vertical'
        New-OMTestEPSRecord -EPR 'ZZ-108-37-T2$' -Destination 'ZZ-108-37' -Tray '!2'   -Paper ''   -RX '' -Duplex 'Simplex'
        New-OMTestEPSRecord -EPR 'ZZ-108-370'    -Destination 'ZZ-108-370' -Tray '!999'
        New-OMTestEPSRecord -EPR 'HP-1'          -Destination 'HP-1' -Driver 'hpupd6' -Tray '!259'
        New-OMTestEPSRecord -EPR 'ZEB-1'         -Destination 'ZEB-1' -Driver 'ZebraZPL' -Tray '!1' -Duplex 'Horizontal'
    )
    Mock Get-OMServerRole { 'MPS' }
    Mock Get-OMEPSMap { [pscustomobject]@{ EPSMap = $script:Records; Preamble = @('#Server|PrinterPath|Queue|CType|Tray|Duplex|Size|RX|Media'); FilePath = 'eps_map' } }
}

AfterAll {
    $env:OMHOME = $script:SavedOMHOME
}

Describe 'Get-OMEPR' {
    Context 'finding records' {
        It 'returns every EPR of a printer, matched exactly' {
            $Result = @(Get-OMEPR -Printer 'ZZ-108-37')
            @($Result.Queue) | Should -Be @('ZZ-108-37', 'ZZ-108-37-RX$', 'ZZ-108-37-T2$')
            $Result.Printer | Should -Not -Contain 'ZZ-108-370'
        }

        It 'accepts the -Destination alias' {
            @(Get-OMEPR -Destination 'HP-1').Queue | Should -Be @('HP-1')
        }

        It 'finds a hidden tray queue ending in $ by -Queue' {
            @(Get-OMEPR -Queue 'ZZ-108-37-RX$').Queue | Should -Be @('ZZ-108-37-RX$')
        }

        It 'accepts the -EPR alias and trims the name' {
            @(Get-OMEPR -EPR ' ZZ-108-37-T2$ ').Queue | Should -Be @('ZZ-108-37-T2$')
        }

        It 'treats the name as a pattern only with -UseRegex' {
            @(Get-OMEPR -Printer 'ZZ-108-3.' ).Count | Should -Be 0
            @(Get-OMEPR -Printer '^ZZ-108-37' -UseRegex).Count | Should -Be 4
        }

        It 'returns nothing for a printer with no EPRs' {
            Get-OMEPR -Printer 'NONE-1' | Should -BeNullOrEmpty
        }

        It 'takes Destination and EPR properties from piped records' {
            @($script:Records[4] | Get-OMEPR).Queue | Should -Contain 'HP-1'
        }

        It 'reads the eps_map once for many piped names' {
            $null = 'ZZ-108-37', 'HP-1' | ForEach-Object { [pscustomobject]@{ Printer = $_ } } | Get-OMEPR
            Should -Invoke Get-OMEPSMap -Times 1 -Exactly
        }
    }

    Context 'searching by field' {
        It 'returns every record when no field is given' {
            @(Get-OMEPR).Count | Should -Be 6
        }

        It 'finds records by server' {
            @(Get-OMEPR -Server 'srv1.domain.local').Count | Should -Be 6
            Get-OMEPR -Server 'srv2.domain.local' | Should -BeNullOrEmpty
        }

        It 'finds records by driver, ignoring case' {
            @(Get-OMEPR -Driver 'ZebraZPL').Queue | Should -Be @('ZEB-1')
            @(Get-OMEPR -Driver 'lexupdv2').Count | Should -Be 4
        }

        It 'finds a tray by its types.conf name or by its ID' {
            @(Get-OMEPR -Tray 'Tray 1').Queue | Should -Be @('ZZ-108-37', 'HP-1')
            @(Get-OMEPR -Tray '!1').Queue | Should -Be @('ZZ-108-37', 'ZEB-1')
        }

        It 'finds paper sizes and media types by name' {
            @(Get-OMEPR -Paper 'Legal').Queue | Should -Be @('ZZ-108-37-RX$')
            @(Get-OMEPR -Media 'Plain').Queue | Should -Be @('ZZ-108-37')
        }

        It 'does not warn about undefined IDs on records it is only searching' {
            $null = Get-OMEPR -Tray 'Tray 4' -WarningVariable Warn
            $Warn | Should -BeNullOrEmpty
        }

        It 'finds duplex by the eps_map value or the Java client name' {
            @(Get-OMEPR -Duplex 'Vertical').Queue | Should -Be @('ZZ-108-37-RX$')
            @(Get-OMEPR -Duplex 'Long Edge').Queue | Should -Be @('ZZ-108-37-RX$')
            @(Get-OMEPR -Duplex 'short edge').Queue | Should -Be @('ZZ-108-37', 'ZEB-1')
        }

        It 'finds records by RX' {
            @(Get-OMEPR -RX 'y').Queue | Should -Be @('ZZ-108-37-RX$')
        }

        It 'matches an empty field with none' {
            @(Get-OMEPR -RX 'none').Queue | Should -Be @('ZZ-108-37-T2$')
            @(Get-OMEPR -Media 'none').Count | Should -Be 5
        }

        It 'requires every field given to match' {
            @(Get-OMEPR -Printer 'ZZ-108-37' -RX 'n').Queue | Should -Be @('ZZ-108-37')
            Get-OMEPR -Printer 'ZZ-108-37' -Driver 'ZebraZPL' | Should -BeNullOrEmpty
        }

        It 'uses every field as a pattern with -UseRegex' {
            @(Get-OMEPR -Tray '^Tray [12]$' -UseRegex).Queue | Should -Be @('ZZ-108-37', 'ZZ-108-37-T2$', 'HP-1')
            @(Get-OMEPR -Driver '^hp' -UseRegex).Queue | Should -Be @('HP-1')
        }

        It 'searches each piped object only by the properties it has' {
            $Piped = [pscustomobject]@{ Queue = 'HP-1' }, [pscustomobject]@{ Printer = 'ZEB-1' }
            @($Piped | Get-OMEPR).Queue | Should -Be @('HP-1', 'ZEB-1')
        }

        It 'warns and matches tray, paper and media by ID only when types.conf is missing' {
            Remove-Item -LiteralPath ([System.IO.Path]::Combine($env:OMHOME, 'system', 'types.conf'))
            try {
                @(Get-OMEPR -Tray '!257' -WarningVariable Warn -WarningAction SilentlyContinue).Queue | Should -Be @('ZZ-108-37-RX$')
                "$Warn" | Should -Match 'only matched by their IDs'
                Get-OMEPR -Tray 'Tray 4' -WarningAction SilentlyContinue | Should -BeNullOrEmpty
            }
            finally { New-OMTestTypesConf -Path ([System.IO.Path]::Combine($env:OMHOME, 'system', 'types.conf')) }
        }
    }

    Context 'output without -RetrieveNames' {
        It 'outputs Server, Queue, Printer, Driver, Tray, Duplex, Paper, RX, Media with the raw values' {
            $Result = Get-OMEPR -Queue 'ZZ-108-37-RX$'
            @($Result.PSObject.Properties.Name) | Should -Be @('Server', 'Queue', 'Printer', 'Driver', 'Tray', 'Duplex', 'Paper', 'RX', 'Media')
            $Result.Printer | Should -Be 'ZZ-108-37'
            $Result.Tray | Should -Be '!257'
            $Result.Duplex | Should -Be 'Vertical'
        }
    }

    Context 'output with -RetrieveNames' {
        It 'turns tray, paper and media IDs into names' {
            $Result = Get-OMEPR -Queue 'ZZ-108-37' -RetrieveNames
            $Result.Tray | Should -Be 'Tray 1'
            $Result.Paper | Should -Be 'Letter'
            $Result.Media | Should -Be 'Plain'
        }

        It 'shows Horizontal as Short Edge and Vertical as Long Edge' {
            (Get-OMEPR -Queue 'ZZ-108-37' -RetrieveNames).Duplex | Should -Be 'Short Edge'
            (Get-OMEPR -Queue 'ZZ-108-37-RX$' -RetrieveNames).Duplex | Should -Be 'Long Edge'
        }

        It 'keeps any other duplex value as it is' {
            (Get-OMEPR -Queue 'ZZ-108-37-T2$' -RetrieveNames).Duplex | Should -Be 'Simplex'
        }

        It 'shows none for blank fields' {
            $Result = Get-OMEPR -Queue 'ZZ-108-37-T2$' -RetrieveNames
            $Result.Paper | Should -Be 'none'
            $Result.RX | Should -Be 'none'
            $Result.Media | Should -Be 'none'
            (Get-OMEPR -Queue 'ZZ-108-370' -RetrieveNames -WarningAction SilentlyContinue).Duplex | Should -Be 'none'
        }

        It 'trims names from types.conf' {
            (Get-OMEPR -Queue 'ZZ-108-37-T2$' -RetrieveNames).Tray | Should -Be 'Tray 2'
        }

        It 'shows the raw value, with a warning, for an ID the driver does not define' {
            $Result = Get-OMEPR -Queue 'ZZ-108-370' -RetrieveNames -WarningVariable Warn -WarningAction SilentlyContinue
            $Result.Tray | Should -Be '!999'
            "$Warn" | Should -Match '!999'
        }

        It 'uses the types.conf spelling of a driver whose case differs' {
            (Get-OMEPR -Queue 'HP-1' -RetrieveNames).Tray | Should -Be 'Tray 1'
        }

        It 'shows raw values for a driver with no types.conf entry (Zebra)' {
            $Result = Get-OMEPR -Queue 'ZEB-1' -RetrieveNames
            $Result.Tray | Should -Be '!1'
            $Result.Duplex | Should -Be 'Horizontal'
        }

        It 'warns and shows raw values when types.conf is missing' {
            Remove-Item -LiteralPath ([System.IO.Path]::Combine($env:OMHOME, 'system', 'types.conf'))
            try {
                $Result = Get-OMEPR -Queue 'ZZ-108-37' -RetrieveNames -WarningVariable Warn -WarningAction SilentlyContinue
                $Result.Tray | Should -Be '!1'
                "$Warn" | Should -Match 'types.conf was not found'
            }
            finally { New-OMTestTypesConf -Path ([System.IO.Path]::Combine($env:OMHOME, 'system', 'types.conf')) }
        }

        It 'reads constants\types.conf on a transform server' {
            Mock Get-OMServerRole { 'TRN' }
            $Path = [System.IO.Path]::Combine($env:OMHOME, 'constants', 'types.conf')
            New-OMTestTypesConf -Path $Path
            try { (Get-OMEPR -Queue 'ZZ-108-37' -RetrieveNames).Tray | Should -Be 'Tray 1' }
            finally { Remove-Item -LiteralPath $Path }
        }
    }

    Context 'server role' {
        It 'throws on the secondary MPS' {
            Mock Get-OMServerRole { 'BKP' }
            { Get-OMEPR -Printer 'ZZ-108-37' } | Should -Throw '*secondary MPS*'
        }

        It 'throws when not on an OMPlus server' {
            Mock Get-OMServerRole { 'NOT' }
            { Get-OMEPR -Printer 'ZZ-108-37' } | Should -Throw '*Not on an OMPlus server*'
        }
    }
}
