# Checks on the source files themselves, read with the PowerShell parser. Nothing is run.
BeforeDiscovery {
    $Root = [System.IO.Path]::Combine($PSScriptRoot, '..')
    $script:SourceFiles = @(Get-ChildItem -Path "$Root\Public", "$Root\Private" -Filter '*.ps1' -File | ForEach-Object {
        @{ Name = $_.Name; Path = $_.FullName; IsPrivate = $_.Directory.Name -eq 'Private' }
    })
    $script:PublicFiles = @($script:SourceFiles | Where-Object { -not $_.IsPrivate })
}

BeforeAll {
    function Get-TestAst {
        param([string]$Path)
        $Tokens = $null
        $Errors = $null
        $Ast = [System.Management.Automation.Language.Parser]::ParseFile($Path, [ref]$Tokens, [ref]$Errors)
        [pscustomobject]@{ Ast = $Ast; Tokens = $Tokens; Errors = $Errors }
    }
    function Find-TestAst {
        param($Ast, [scriptblock]$Predicate)
        @($Ast.FindAll($Predicate, $true))
    }
    $script:Helpers = 'ConvertTo-OMBoolean', 'Resolve-OMNumber', 'Resolve-OMTypeName', 'ConvertTo-SafeArg'
}

Describe 'Source file <Name>' -ForEach $script:SourceFiles {
    BeforeAll {
        $script:Parsed = Get-TestAst -Path $Path
    }

    It 'parses without errors' {
        @($script:Parsed.Errors) | Should -BeNullOrEmpty
    }

    It 'does not use the HKLM:, HKCU:, HKCR: or HKU: drives (use registry::HKEY_... paths)' {
        $Found = @($script:Parsed.Tokens | Where-Object {
            $_.Kind -ne [System.Management.Automation.Language.TokenKind]::Comment -and $_.Text -match '\bHK(LM|CU|CR|U|CC):'
        } | ForEach-Object { 'line {0}: {1}' -f $_.Extent.StartLineNumber, $_.Text })
        $Found | Should -BeNullOrEmpty
    }

    It 'uses nothing that Windows PowerShell 5.1 lacks' {
        $Found = Find-TestAst $script:Parsed.Ast {
            param($Node)
            ($Node -is [System.Management.Automation.Language.AttributeAst] -and $Node.TypeName.Name -eq 'ValidateNotNullOrWhiteSpace') -or
            $Node.GetType().Name -in 'TernaryExpressionAst', 'PipelineChainAst' -or
            ($Node -is [System.Management.Automation.Language.BinaryExpressionAst] -and $Node.Operator -eq 'QuestionQuestion') -or
            ($Node -is [System.Management.Automation.Language.AssignmentStatementAst] -and $Node.Operator -eq 'QuestionQuestionEquals') -or
            ($Node -is [System.Management.Automation.Language.MemberExpressionAst] -and $Node.NullConditional)
        }
        @($Found | ForEach-Object { 'line {0}: {1}' -f $_.Extent.StartLineNumber, $_.Extent.Text }) | Should -BeNullOrEmpty
    }

    It 'does not nest its own copy of a private helper (ConvertTo-OMBoolean, Resolve-OMNumber, Resolve-OMTypeName, ConvertTo-SafeArg)' {
        # Any helper defined anywhere inside another function (a nested copy wins over the module's own)
        $Found = @(Find-TestAst $script:Parsed.Ast {
            param($Node)
            if ($Node -isnot [System.Management.Automation.Language.FunctionDefinitionAst] -or $Node.Name -notin $script:Helpers) { return $false }
            $Up = $Node.Parent
            while ($Up) {
                if ($Up -is [System.Management.Automation.Language.FunctionDefinitionAst]) { return $true }
                $Up = $Up.Parent
            }
            $false
        })
        @($Found | Where-Object { $_ } | ForEach-Object { '{0} (line {1})' -f $_.Name, $_.Extent.StartLineNumber }) | Should -BeNullOrEmpty
    }

    It 'calls ShouldProcess inside its own parentheses (not "ShouldProcess(...), ..." which is always true)' {
        $Found = Find-TestAst $script:Parsed.Ast {
            param($Node)
            $Node -is [System.Management.Automation.Language.InvokeMemberExpressionAst] -and
            $Node.Member.Extent.Text -eq 'ShouldProcess' -and
            $Node.Parent -is [System.Management.Automation.Language.ArrayLiteralAst]
        }
        @($Found | ForEach-Object { 'line {0}' -f $_.Extent.StartLineNumber }) | Should -BeNullOrEmpty
    }

    It 'passes [NullString]::Value, not $null, as File.Replace''s backup name' {
        # PowerShell turns $null into an empty string for a .NET string argument, and File.Replace rejects ''
        $Found = Find-TestAst $script:Parsed.Ast {
            param($Node)
            $Node -is [System.Management.Automation.Language.InvokeMemberExpressionAst] -and
            $Node.Member.Extent.Text -eq 'Replace' -and $Node.Expression.Extent.Text -match 'IO\.File\]$' -and
            @($Node.Arguments).Count -eq 3 -and $Node.Arguments[2].Extent.Text -eq '$null'
        }
        @($Found | ForEach-Object { 'line {0}: {1}' -f $_.Extent.StartLineNumber, $_.Extent.Text }) | Should -BeNullOrEmpty
    }

    It 'builds the lpadmin.exe path in the bin folder' {
        $Found = Find-TestAst $script:Parsed.Ast {
            param($Node)
            $Node -is [System.Management.Automation.Language.InvokeMemberExpressionAst] -and
            $Node.Member.Extent.Text -eq 'Combine' -and
            @($Node.Arguments | Where-Object { $_.Extent.Text -match "^'lpadmin\.exe'$" }).Count -gt 0 -and
            @($Node.Arguments | Where-Object { $_.Extent.Text -eq "'bin'" }).Count -eq 0
        }
        @($Found | ForEach-Object { 'line {0}: {1}' -f $_.Extent.StartLineNumber, $_.Extent.Text }) | Should -BeNullOrEmpty
    }
}

Describe 'Public script <Name>' -ForEach $script:PublicFiles {
    BeforeAll {
        $script:Parsed = Get-TestAst -Path $Path
        $script:TopFunctions = @($script:Parsed.Ast.EndBlock.Statements | Where-Object { $_ -is [System.Management.Automation.Language.FunctionDefinitionAst] })
    }

    It 'defines the function its file is named after' {
        $script:TopFunctions.Name | Should -Contain ([System.IO.Path]::GetFileNameWithoutExtension($Name))
    }

    It 'has comment-based help with a synopsis for every function' {
        $Missing = @($script:TopFunctions | Where-Object { -not $_.GetHelpContent() -or -not $_.GetHelpContent().Synopsis } | ForEach-Object Name)
        $Missing | Should -BeNullOrEmpty
    }

    It 'uses [CmdletBinding()] on every function' {
        $Missing = @($script:TopFunctions | Where-Object {
            -not ($_.Body.ParamBlock -and @($_.Body.ParamBlock.Attributes | Where-Object { $_.TypeName.Name -eq 'CmdletBinding' }).Count)
        } | ForEach-Object Name)
        $Missing | Should -BeNullOrEmpty
    }
}
