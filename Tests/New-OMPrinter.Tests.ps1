BeforeAll {
    . (Join-Path $PSScriptRoot 'TestHelpers.ps1')
    . (Get-OMSource 'New-OMPrinter', 'ConvertTo-SafeArg')
    $script:SavedOMHOME = $env:OMHOME

    # lpadmin.exe is placed in both bin and system, so the begin block's path check passes whichever folder
    # the module uses; a separate test checks that bin is the one used.
    $env:OMHOME = New-OMTestHome -Root $TestDrive -Role MPS -Models 'omstandard.js', 'omlexmark.js', 'omplain' -ToolFolders 'bin', 'system'
    $script:LPAdminBin = [System.IO.Path]::Combine($env:OMHOME, 'bin', 'lpadmin.exe')

    # Runs New-OMPrinter with -IsTesting and returns the lpadmin arguments (the command line without the exe)
    function Get-TestArgs {
        $Line = New-OMPrinter @args -IsTesting
        if ($null -eq $Line) { return $null }
        ([string]$Line) -replace '^"[^"]*"\s*', ''
    }
}

AfterAll {
    $env:OMHOME = $script:SavedOMHOME
}

Describe 'New-OMPrinter' {
    BeforeAll {
        Mock Get-OMServerRole { 'MPS' }
        Mock Get-OMPrinterList { @('EXISTING-01') }
        Mock Test-Port { $false }
        Mock Start-Process { New-OMTestProcess -ExitCode 0 }
    }

    Context 'Parameter validation' {
        It 'requires Printer and IPAddress' {
            $Params = (Get-Command -Name New-OMPrinter).Parameters
            $Params['Printer'].Attributes.Where({ $_ -is [System.Management.Automation.ParameterAttribute] }).Mandatory | Should -Contain $true
            $Params['IPAddress'].Attributes.Where({ $_ -is [System.Management.Automation.ParameterAttribute] }).Mandatory | Should -Contain $true
        }

        It 'takes its parameters from the pipeline by property name (CSV import)' {
            $Params = (Get-Command -Name New-OMPrinter).Parameters
            foreach ($Name in 'Printer', 'IPAddress', 'TCPPort', 'LPRPort', 'Model', 'Comment', 'Banner') {
                $Params[$Name].Attributes.Where({ $_ -is [System.Management.Automation.ParameterAttribute] }).ValueFromPipelineByPropertyName |
                    Should -Contain $true -Because "$Name should bind from a CSV column"
            }
        }

        It 'rejects TCP port <Port>' -TestCases @(@{ Port = 0 }, @{ Port = 65536 }) {
            { New-OMPrinter -Printer 'P1' -IPAddress '10.1.2.3' -TCPPort $Port -IsTesting } | Should -Throw
        }

        It 'rejects a mode that is not in the list' {
            { New-OMPrinter -Printer 'P1' -IPAddress '10.1.2.3' -Mode 'bogus' -IsTesting } | Should -Throw
        }

        It 'rejects a negative <Name>' -TestCases @(@{ Name = 'PurgeTime' }, @{ Name = 'PageLimit' }, @{ Name = 'WriteTimeout' }, @{ Name = 'CPSMetering' }) {
            $Splat = @{ PrinterName = 'P1'; IPAddress = '10.1.2.3'; IsTesting = $true; $Name = -1 }
            { New-OMPrinter @Splat } | Should -Throw
        }

        It 'rejects a user filter path that does not exist' {
            { New-OMPrinter -Printer 'P1' -IPAddress '10.1.2.3' -UserFilterPath ([System.IO.Path]::Combine($TestDrive, 'missing.exe')) -IsTesting } | Should -Throw
        }
    }

    Context 'Server checks' {
        It 'throws on a transform server and names the primary MPS' {
            Mock Get-OMServerRole { 'TRN' }
            Mock Get-Content { 'mps01.domain.local' } -ParameterFilter { $Path -like '*receiveHosts' }
            { New-OMPrinter -Printer 'P1' -IPAddress '10.1.2.3' -IsTesting } | Should -Throw -ExpectedMessage '*transform server*mps01.domain.local*'
        }

        It 'throws on the secondary MPS and names the primary MPS' {
            Mock Get-OMServerRole { 'BKP' }
            Mock Get-Content { 'mps01.domain.local' } -ParameterFilter { $Path -like '*pingMaster' }
            { New-OMPrinter -Printer 'P1' -IPAddress '10.1.2.3' -IsTesting } | Should -Throw -ExpectedMessage '*secondary MPS*mps01.domain.local*'
        }

        It 'throws when OMPlus is not installed' {
            Mock Get-OMServerRole { 'NOT' }
            { New-OMPrinter -Printer 'P1' -IPAddress '10.1.2.3' -IsTesting } | Should -Throw -ExpectedMessage 'Not on an OMPlus server'
        }

        It 'uses lpadmin.exe from the OMPlus bin folder' {
            $Line = New-OMPrinter -Printer 'P1' -IPAddress '10.1.2.3' -IsTesting
            $Line | Should -BeLike ('"{0}" *' -f $script:LPAdminBin)
        }

        It 'throws when lpadmin.exe is missing' {
            $SavedHome = $env:OMHOME
            try {
                $env:OMHOME = New-OMTestHome -Root $TestDrive -Role MPS -ToolFolders @()
                { New-OMPrinter -Printer 'P1' -IPAddress '10.1.2.3' -IsTesting } | Should -Throw -ExpectedMessage '*lpadmin.exe not found*'
            }
            finally { $env:OMHOME = $SavedHome }
        }
    }

    Context 'Printer names' {
        It 'upper-cases the name' {
            Get-TestArgs -Printer 'lab-9-240' -IPAddress '10.1.2.3' | Should -BeLike '-pLAB-9-240 *'
        }

        It 'trims the name' {
            Get-TestArgs -Printer '  LAB-9-241  ' -IPAddress '10.1.2.3' | Should -BeLike '-pLAB-9-241 *'
        }

        It 'keeps the case with -AllowMixedCase' {
            Get-TestArgs -Printer 'Lab-9-242' -IPAddress '10.1.2.3' -AllowMixedCase | Should -BeLike '-pLab-9-242 *'
        }

        It 'puts the name in Epic format (upper case, spaces to hyphens) with -UseEpicFormat' {
            Get-TestArgs -Printer 'lab 9 243' -IPAddress '10.1.2.3' -UseEpicFormat | Should -BeLike '-pLAB-9-243 *'
        }

        It 'rejects "<Name>" with an error and builds no command' -TestCases @(
            @{ Name = 'KB 9 244' }, @{ Name = 'KB"9' }, @{ Name = 'KB!9' }
        ) {
            $Result = New-OMPrinter -Printer $Name -IPAddress '10.1.2.3' -IsTesting -ErrorVariable Err -ErrorAction SilentlyContinue
            $Result | Should -BeNullOrEmpty
            $Err | Should -HaveCount 1
        }

        It 'warns and skips a printer that already exists, in any case' {
            $Result = New-OMPrinter -Printer 'existing-01' -IPAddress '10.1.2.3' -IsTesting -WarningVariable Warn -WarningAction SilentlyContinue
            $Result | Should -BeNullOrEmpty
            "$Warn" | Should -Match 'already exists'
        }

        It 'warns about a name that is repeated in the same input' {
            $Rows = @(
                [pscustomobject]@{ PrinterName = 'DUP-01'; IPAddress = '10.1.2.3' },
                [pscustomobject]@{ PrinterName = 'dup-01'; IPAddress = '10.1.2.4' }
            )
            $Result = @($Rows | New-OMPrinter -IsTesting -WarningVariable Warn -WarningAction SilentlyContinue)
            $Result | Should -HaveCount 1
            "$Warn" | Should -Match 'DUP-01'
        }
    }

    Context 'Device, port and mode' {
        It 'builds -p, -v<ip>!9100 and termserv mode by default' {
            $Args_ = Get-TestArgs -Printer 'P1' -IPAddress '10.1.2.3'
            $Args_ | Should -BeLike '-pP1 -v10.1.2.3!9100 -omode="termserv"*'
        }

        It 'uses the TCP port supplied' {
            Get-TestArgs -Printer 'P1' -IPAddress '10.1.2.3' -TCPPort 9101 | Should -Match ([regex]::Escape('-v10.1.2.3!9101'))
        }

        It 'uses the LPR queue as the port, with netprint mode' {
            $Args_ = Get-TestArgs -Printer 'P1' -IPAddress '10.1.2.3' -LPRPort 'PRQ1'
            $Args_ | Should -Match ([regex]::Escape('-v10.1.2.3!PRQ1'))
            $Args_ | Should -Match ([regex]::Escape('-omode="netprint"'))
            $Args_ | Should -Not -Match '9100'
        }

        It 'warns when a mode other than netprint is given with an LPR queue' {
            $Args_ = New-OMPrinter -Printer 'P1' -IPAddress '10.1.2.3' -LPRPort 'PRQ1' -Mode 'termserv' -IsTesting -WarningVariable Warn -WarningAction SilentlyContinue
            "$Warn" | Should -Match 'netprint'
            $Args_ | Should -Match ([regex]::Escape('-omode="netprint"'))
        }

        It 'uses the mode supplied' {
            Get-TestArgs -Printer 'P1' -IPAddress '10.1.2.3' -Mode 'ipp' | Should -Match ([regex]::Escape('-omode="ipp"'))
        }

        It 'adds -z with -DoNotValidate' {
            Get-TestArgs -Printer 'P1' -IPAddress '10.1.2.3' -DoNotValidate | Should -Match '(^| )-z( |$)'
        }
    }

    Context 'Options' {
        It 'adds <Expected>' -TestCases @(
            @{ Splat = @{ Comment = 'Front desk' };          Expected = '-ocmnt="Front desk"' }
            @{ Splat = @{ Notes = 'Call first' };            Expected = '-onoteinfo="Call first"' }
            @{ Splat = @{ SupportNotes = 'Help desk' };      Expected = '-osupport="Help desk"' }
            @{ Splat = @{ TranslationTable = 'standard' };   Expected = '-otrantable="standard"' }
            @{ Splat = @{ FormType = 'stock' };              Expected = '-oform="stock"' }
            @{ Splat = @{ PCAPPath = 'c:\temp\p1.pcap' };    Expected = '-oPcap="c:\temp\p1.pcap"' }
            @{ Splat = @{ InsertMissingFF = $true };         Expected = '-ofilesometimes' }
            @{ Splat = @{ PurgeTime = 100 };                 Expected = '-opurgetime=100' }
            @{ Splat = @{ PageLimit = 50 };                  Expected = '-opagelimit=50' }
            @{ Splat = @{ WriteTimeout = 5399 };             Expected = '-owritetime=5399' }
            @{ Splat = @{ CPSMetering = 1200 };              Expected = '-ometering=1200' }
            @{ Splat = @{ Banner = $true };                  Expected = '-obanner' }
            @{ Splat = @{ Banner = $false };                 Expected = '-onobanner' }
            @{ Splat = @{ LFtoCRLF = $true };                Expected = '-olfc' }
            @{ Splat = @{ LFtoCRLF = $false };               Expected = '-onolfc' }
            @{ Splat = @{ CopyBreak = $true };               Expected = '-ocopybreak' }
            @{ Splat = @{ CopyBreak = $false };              Expected = '-onocopybreak' }
            @{ Splat = @{ FileBreak = $true };               Expected = '-ofilebreak' }
            @{ Splat = @{ FileBreak = $false };              Expected = '-onofilebreak' }
        ) {
            $Args_ = Get-TestArgs -Printer 'P1' -IPAddress '10.1.2.3' @Splat
            @($Args_ -split ' (?=-)') | Should -Contain $Expected
        }

        It 'sends 0 for a numeric option that is set to 0' {
            Get-TestArgs -Printer 'P1' -IPAddress '10.1.2.3' -PurgeTime 0 -PageLimit 0 |
                Should -Match '-opurgetime=0 .*-opagelimit=0|-opagelimit=0 .*-opurgetime=0'
        }

        It 'leaves out numeric and yes/no options that were not supplied' {
            $Args_ = Get-TestArgs -Printer 'P1' -IPAddress '10.1.2.3'
            $Args_ | Should -Not -Match 'purgetime|pagelimit|writetime|metering|banner|lfc|copybreak|filebreak'
        }

        It 'never uses the old -nolfc spelling' {
            Get-TestArgs -Printer 'P1' -IPAddress '10.1.2.3' -LFtoCRLF $false | Should -Not -Match '(^| )-nolfc'
        }

        It 'replaces a double quote in the comment with a single quote, and warns' {
            $Line = New-OMPrinter -Printer 'P1' -IPAddress '10.1.2.3' -Comment 'Front "desk"' -IsTesting -WarningVariable Warn -WarningAction SilentlyContinue
            $Line | Should -Match ([regex]::Escape("-ocmnt=""Front 'desk'"""))
            "$Warn" | Should -Match 'Comment'
        }

        It 'removes a double quote from the PCAP path' {
            $Line = New-OMPrinter -Printer 'P1' -IPAddress '10.1.2.3' -PCAPPath 'c:\temp\"p1.pcap' -IsTesting -WarningAction SilentlyContinue
            $Line | Should -Match ([regex]::Escape('-oPcap="c:\temp\p1.pcap"'))
        }

        It 'sends the full set of two-letter replication defaults for a new printer' {
            $Parts = @((Get-TestArgs -Printer 'P1' -IPAddress '10.1.2.3') -split ' (?=-)')
            foreach ($Default in '-oFO=n', '-oPD=n', '-oHD=n', '-oPG=y', '-oDC=default', '-oLG=0', '-oCP=y', '-oRT=30',
                                 '-oPT=none', '-oEM=none', '-oLZ=none', '-oCA=none', '-oOP=none', '-oRX=n') {
                $Parts | Should -Contain $Default -Because 'new printers need the two-letter keys to replicate to the secondary MPS'
            }
        }
    }

    Context 'Model' {
        It 'accepts a model by its file name, with the extension (omstandard.js)' {
            $Result = New-OMPrinter -Printer 'P1' -IPAddress '10.1.2.3' -Model 'omstandard.js' -IsTesting -ErrorVariable Err -ErrorAction SilentlyContinue
            $Err | Should -BeNullOrEmpty -Because 'omstandard.js is a file in the model folder'
            $Result | Should -Not -BeNullOrEmpty
        }

        # 'omplain' has no extension, so this test does not depend on how the model name is validated
        It 'sends the model as -m<model>, not -oPT=<model>' {
            $Parts = @((Get-TestArgs -Printer 'P1' -IPAddress '10.1.2.3' -Model 'omplain') -split ' (?=-)')
            $Parts | Should -Contain '-momplain'
            $Parts | Should -Not -Contain '-oPT=omplain'
        }

        It 'rejects a model that is not in the model folder' {
            $Result = New-OMPrinter -Printer 'P1' -IPAddress '10.1.2.3' -Model 'nosuch.js' -IsTesting -ErrorVariable Err -ErrorAction SilentlyContinue
            $Result | Should -BeNullOrEmpty
            "$Err" | Should -Match 'nosuch.js'
        }
    }

    Context 'Web server URL' {
        It 'uses the custom URL' {
            Get-TestArgs -Printer 'P1' -IPAddress '10.1.2.3' -HasInternalWebServer -CustomURL 'https://p1.domain.local/admin' |
                Should -Match ([regex]::Escape('-ourl="https://p1.domain.local/admin"'))
            Should -Invoke -CommandName Test-Port -Times 0 -Exactly
        }

        It 'uses http://<ip> without testing the port when -DoNotValidate is used' {
            Get-TestArgs -Printer 'P1' -IPAddress '10.1.2.3' -HasInternalWebServer -DoNotValidate |
                Should -Match ([regex]::Escape('-ourl="http://10.1.2.3"'))
            Should -Invoke -CommandName Test-Port -Times 0 -Exactly
        }

        It 'ignores -CustomURL, with a warning, without -HasInternalWebServer' {
            $Line = New-OMPrinter -Printer 'P1' -IPAddress '10.1.2.3' -CustomURL 'http://x' -IsTesting -WarningVariable Warn -WarningAction SilentlyContinue
            $Line | Should -Not -Match '-ourl'
            $Warn | Should -Not -BeNullOrEmpty
        }
    }

    Context 'Running lpadmin' {
        It 'runs lpadmin.exe with the arguments, and returns the result' {
            $Result = New-OMPrinter -Printer 'p1' -IPAddress '10.1.2.3' -Comment 'Front desk'
            $Result.PrinterName | Should -Be 'P1'
            $Result.ExitCode | Should -Be 0
            $Result.Success | Should -BeTrue
            Should -Invoke -CommandName Start-Process -Times 1 -Exactly -ParameterFilter {
                [System.IO.Path]::GetFileName($FilePath) -eq 'lpadmin.exe' -and
                ($ArgumentList -join ' ') -like '-pP1 -v10.1.2.3!9100 -omode="termserv"*-ocmnt="Front desk"*' -and
                $Wait -and $PassThru -and $NoNewWindow
            }
        }

        It 'reports a failure when lpadmin returns a non-zero exit code' {
            Mock Start-Process { New-OMTestProcess -ExitCode 3 }
            $Result = New-OMPrinter -Printer 'P2' -IPAddress '10.1.2.3' -ErrorVariable Err -ErrorAction SilentlyContinue
            $Result.Success | Should -BeFalse
            $Result.ExitCode | Should -Be 3
            "$Err" | Should -Match 'exit 3'
        }

        It 'does not run lpadmin with -WhatIf' {
            New-OMPrinter -Printer 'P3' -IPAddress '10.1.2.3' -WhatIf | Should -BeNullOrEmpty
            Should -Invoke -CommandName Start-Process -Times 0 -Exactly
        }

        It 'does not run lpadmin with -IsTesting' {
            $null = New-OMPrinter -Printer 'P4' -IPAddress '10.1.2.3' -IsTesting
            Should -Invoke -CommandName Start-Process -Times 0 -Exactly
        }

        It 'does not run lpadmin when PowerShell is not elevated' {
            Mock Get-OMTestPrincipal { New-OMTestPrincipal -IsAdmin $false }
            $Result = New-OMPrinter -Printer 'P5' -IPAddress '10.1.2.3' -ErrorVariable Err -ErrorAction SilentlyContinue
            $Result | Should -BeNullOrEmpty
            "$Err" | Should -Match 'elevated'
            Should -Invoke -CommandName Start-Process -Times 0 -Exactly
        }

        It 'creates every printer piped in, with one server check' {
            $Rows = 1..3 | ForEach-Object { [pscustomobject]@{ PrinterName = ('PIPE-{0}' -f $_); IPAddress = ('10.1.2.{0}' -f $_) } }
            $Results = @($Rows | New-OMPrinter)
            $Results | Should -HaveCount 3
            Should -Invoke -CommandName Start-Process -Times 3 -Exactly
            Should -Invoke -CommandName Get-OMServerRole -Times 1 -Exactly
        }
    }
}
