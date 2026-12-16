BeforeAll {
    . (Join-Path $PSScriptRoot 'TestHelpers.ps1')
    . (Get-OMSource 'Get-OMTypeTable')
    $script:SavedOMHOME = $env:OMHOME
    $env:OMHOME = New-OMTestHome -Root $TestDrive -Role MPS
    New-OMTestTypesConf -Path ([System.IO.Path]::Combine($env:OMHOME, 'system', 'types.conf'))

    $script:Drivers = [ordered]@{ LexUPDv2 = 'Lexmark Universal v2'; HPUPD6 = 'HP Universal Printing PCL 6'; ZebraZPL = 'ZDesigner' }
    Mock Get-OMServerRole { 'MPS' }
    Mock Get-OMDriverNames { $script:Drivers }
}

AfterAll {
    $env:OMHOME = $script:SavedOMHOME
}

Describe 'Get-OMTypeTable' {
    Context 'trays (the default)' {
        It 'returns TrayName and TrayID for the driver, sorted by name' {
            $Result = @(Get-OMTypeTable -DriverType 'HPUPD6')
            $Result | Should -HaveCount 1
            $Result[0].TrayName | Should -Be 'Tray 1'
            $Result[0].TrayID | Should -Be 259
            $Result[0].TrayID | Should -BeOfType ([int])
        }

        It 'trims tray names' {
            (Get-OMTypeTable -DriverType 'LexUPDv2' -WarningAction SilentlyContinue).TrayName | Should -Contain 'Tray 2'
        }

        It 'sorts by name by default' {
            @((Get-OMTypeTable -DriverType 'LexUPDv2' -WarningAction SilentlyContinue).TrayName) | Should -Be @('Tray 1', 'Tray 2', 'Tray 4')
        }

        It 'sorts by ID with -SortBy ID' {
            @((Get-OMTypeTable -DriverType 'LexUPDv2' -SortBy ID -WarningAction SilentlyContinue).TrayID) | Should -Be @(1, 2, 257)
        }

        It 'skips an entry whose id is not a number, with a warning' {
            # The warning is written inside a pipeline, so it is captured with 3>&1 rather than -WarningVariable
            $Output = @(Get-OMTypeTable -DriverType 'LexUPDv2' 3>&1)
            $Warn = @($Output | Where-Object { $_ -is [System.Management.Automation.WarningRecord] })
            @($Output | Where-Object { $_ -isnot [System.Management.Automation.WarningRecord] }).TrayName | Should -Not -Contain 'Broken Tray'
            "$Warn" | Should -Match 'Broken Tray'
        }

        It 'only returns the trays of the driver asked for' {
            (Get-OMTypeTable -DriverType 'LexUPDv2' -WarningAction SilentlyContinue).TrayID | Should -Not -Contain 259
        }
    }

    Context 'paper sizes and media types' {
        It 'returns PaperSizeName and PaperSizeID with -Display PaperSizes' {
            $Result = @(Get-OMTypeTable -DriverType 'LexUPDv2' -Display PaperSizes)
            @($Result[0].PSObject.Properties.Name) | Should -Be @('PaperSizeName', 'PaperSizeID')
            @($Result.PaperSizeName) | Should -Be @('Legal', 'Letter')
        }

        It 'returns MediaTypeName and MediaTypeID with -DisplayType MediaTypes (alias)' {
            $Result = @(Get-OMTypeTable -DriverName 'LexUPDv2' -DisplayType MediaTypes)
            ($Result | Where-Object MediaTypeName -eq 'Plain').MediaTypeID | Should -Be 257
            ($Result | Where-Object MediaTypeName -eq 'Labels').MediaTypeID | Should -Be 260
        }

        It 'rejects a display type that is not in the list' {
            { Get-OMTypeTable -DriverType 'LexUPDv2' -Display Colours } | Should -Throw
        }
    }

    Context 'driver names' {
        It 'uses the types.conf spelling when the case differs' {
            @(Get-OMTypeTable -DriverType 'hpupd6').TrayID | Should -Be @(259)
        }

        It 'throws for a driver that is not in the driver list, and lists the valid ones' {
            { Get-OMTypeTable -DriverType 'NoSuchDriver' } | Should -Throw '*not valid*LexUPDv2*'
        }

        It 'warns and returns nothing for a driver with no types.conf entry (Zebra)' {
            $Result = Get-OMTypeTable -DriverType 'ZebraZPL' -WarningVariable Warn -WarningAction SilentlyContinue
            $Result | Should -BeNullOrEmpty
            "$Warn" | Should -Match 'no configuration information'
        }
    }

    Context 'server role' {
        It 'throws on a transform server' {
            Mock Get-OMServerRole { 'TRN' }
            { Get-OMTypeTable -DriverType 'HPUPD6' } | Should -Throw '*Transform server*'
        }

        It 'throws on the secondary MPS' {
            Mock Get-OMServerRole { 'BKP' }
            { Get-OMTypeTable -DriverType 'HPUPD6' } | Should -Throw '*secondary MPS*'
        }

        It 'throws when not on an OMPlus server' {
            Mock Get-OMServerRole { 'NOT' }
            { Get-OMTypeTable -DriverType 'HPUPD6' } | Should -Throw '*Not on an OMPlus server*'
        }
    }
}
