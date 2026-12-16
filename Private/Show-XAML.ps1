function Show-XAML {
    <#
    .SYNOPSIS
        Displays a WPF window defined in a XAML file.
    .DESCRIPTION
        Private helper.  Loads the XAML file, removes the Visual Studio-only attributes (x:Class and
        mc:Ignorable) so PowerShell can load it, and shows the window as a modal dialog.
    .PARAMETER FilePath
        The path to the XAML file to display.
    .EXAMPLE
        PS C:\> Show-XAML -FilePath .\MainWindow.xaml
    .OUTPUTS
        None
    .NOTES
        Requires Windows (WPF) and an STA thread, which powershell.exe and pwsh.exe both use by default.
    #>
    [cmdletbinding()]
	param(
		[parameter(Mandatory = $true, ValueFromPipeLineByPropertyName = $true, HelpMessage = 'The path to the XAML file to run')]
		[ValidateScript({Test-Path -path $_})]
		[string]$FilePath
	)

	Add-Type -AssemblyName PresentationFramework -ErrorAction SilentlyContinue
	Add-Type -AssemblyName PresentationCore -ErrorAction SilentlyContinue
	Add-Type -AssemblyName WindowsBase -ErrorAction SilentlyContinue

	$xaml = New-Object -TypeName XML
	$xaml.Load($FilePath)
	$xaml.Window.RemoveAttribute('x:Class')
	$xaml.Window.RemoveAttribute('mc:Ignorable')

	$reader = [System.Xml.XmlNodeReader]::new($xaml)
	$Window = [Windows.Markup.XAMLReader]::Load($reader)

	<#
	$nodes = $xaml.SelectNodes("//*[@*[contains(translate(name(.),'n','N'),'Name')]]")

	foreach ($node in $nodes)
	{
		if (Test-Path Variable:\$($node.name))
		{
			Write-Verbose -Message "Variable $($node.name) exists"
		}
		else
		{
			New-Variable -Name $node.Name -Value ($Window.FindName($node.name))
		}
	}
	#>
    $null = $Window.ShowDialog()
}
