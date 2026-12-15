param([string]$BuildReport, [switch]$RequireLinkCreation)
$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path $PSScriptRoot -Parent
if (-not $BuildReport) { $BuildReport = Join-Path $projectRoot 'artifacts/1.0.0.0/x64/build-report.json' }
$report = Get-Content -LiteralPath $BuildReport -Raw | ConvertFrom-Json
function Assert([bool]$Condition,[string]$Message) { if (-not $Condition) { throw $Message } }
function Assert-Rejected([scriptblock]$Action) { $failed=$false; try { & $Action | Out-Null } catch { $failed=$true }; Assert $failed 'Invalid operation was accepted.' }
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Windows.Forms, System.IO.Compression.FileSystem
$null = [Reflection.Assembly]::LoadFrom((Join-Path $report.Stage 'LinkStudio.exe'))
Assert ((Get-FileHash -LiteralPath $report.Package -Algorithm SHA256).Hash -eq $report.SHA256) 'Package hash mismatch.'
$zip = [IO.Compression.ZipFile]::OpenRead($report.Package)
try {
    $names = @($zip.Entries | ForEach-Object FullName)
    Assert ($names -contains 'LinkStudio.ShellExtension.dll') 'Explorer extension is absent.'
    Assert ($names -contains 'LinkStudio.exe') 'Native executable is absent.'
    Assert (-not ($names | Where-Object { $_ -match '\.(ps1|vbs|bat|reg|pfx|pdb)$' })) 'Package contains legacy installers, scripts, or private build artifacts.'
    $reader = [IO.StreamReader]::new($zip.GetEntry('AppxManifest.xml').Open())
    try { [xml]$manifest = $reader.ReadToEnd() } finally { $reader.Dispose() }
    Assert ($manifest.Package.Identity.Name -eq $report.Identity) 'Package identity mismatch.'
    Assert ($manifest.Package.Identity.Publisher -eq $report.Publisher) 'Publisher mismatch.'
    Assert ($manifest.Package.Identity.ProcessorArchitecture -eq 'x64') 'Unexpected package architecture.'
    $contexts = @($manifest.SelectNodes("//*[local-name()='ItemType']"))
    foreach ($context in @('Directory','Directory\Background')) {
        $entry = @($contexts | Where-Object { $_.GetAttribute('Type') -eq $context })
        Assert ($entry.Count -eq 1 -and $entry[0].ChildNodes.Count -eq 2) 'Both Explorer commands must be registered for selected folders and folder backgrounds.'
    }
    $classes = @($manifest.SelectNodes("//*[local-name()='Class']"))
    Assert ($classes.Count -eq 2) 'Both native COM classes must be registered.'
    foreach ($class in $classes) { Assert ($class.GetAttribute('Path') -eq 'LinkStudio.ShellExtension.dll' -and $class.GetAttribute('ThreadingModel') -eq 'STA') 'Shell COM registration mismatch.' }
    $capabilities = @($manifest.Package.Capabilities.ChildNodes | ForEach-Object { $_.GetAttribute('Name') })
    Assert ($capabilities -contains 'runFullTrust') 'runFullTrust capability missing.'
    Assert ($capabilities -notcontains 'allowElevation') 'allowElevation was denied by Microsoft and must not be declared.'
} finally { $zip.Dispose() }
$testRoot = Join-Path $projectRoot ('artifacts/native-test-' + [guid]::NewGuid().ToString('N'))
$source = Join-Path $testRoot "source & O'Brien.txt"
$sourceFolder = Join-Path $testRoot 'source folder'
$destination = Join-Path $testRoot 'destination'
$linkCreation = 'Not run'
$controller = $null
try {
    $null = New-Item -ItemType Directory -Path $testRoot,$sourceFolder,$destination
    [IO.File]::WriteAllText($source,'native smoke test')
    Assert-Rejected { [LinkStudio.Links]::Create('', $destination, 'blank') }
    foreach ($name in @('CON','..','bad/name','trailing.','bad ')) { Assert-Rejected { [LinkStudio.Links]::Create($source,$destination,$name) } }
    Assert-Rejected { [LinkStudio.Links]::Create($source,$testRoot,(Split-Path $source -Leaf)) }
    & $report.ShellTests (Join-Path $report.Stage 'LinkStudio.ShellExtension.dll') $destination $source
    if ($LASTEXITCODE -ne 0) { throw 'Native shell extension tests failed.' }
    $controller = [LinkStudio.MainWindowController]::new($destination,$source,'custom name.txt',$false)
    $window = $controller.Window
    Assert ($window.Title -eq $manifest.Package.Properties.DisplayName) 'Native app title must match the configured Store display name.'
    $controls = $controller.Controls
    Assert ($controls['LinkName'].Text -eq 'custom name.txt') 'Startup custom name was lost.'
    Assert $controls['Create'].IsEnabled 'Create should enable with valid inputs.'
    $controls['Source'].Text = $sourceFolder
    Assert ($controls['LinkName'].Text -eq 'source folder') 'Source change must fill the link name.'
    $controls['Source'].Text = $source
    $controls['LinkName'].Text = 'CON'
    $controls['Create'].RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
    Assert ($controls['Status'].Text -like '*valid link name*') 'Native UI must display validation errors.'
    foreach ($theme in @('Dark','Light')) {
        $controller.ApplyTheme($theme)
        $window.Content.Measure([Windows.Size]::new(644,750))
        $window.Content.Arrange([Windows.Rect]::new(0,0,644,750)); $window.Content.UpdateLayout()
        Assert ($controls['Source'].Foreground.ToString() -eq $window.Resources['Text'].ToString()) 'Native input text must follow the theme.'
        Assert ($controls['Status'].Foreground.ToString() -eq $window.Resources['ErrorText'].ToString()) 'Native error text must follow the theme.'
        $bottom = $controls['LinkPreview'].TranslatePoint([Windows.Point]::new(0,$controls['LinkPreview'].ActualHeight),$window.Content).Y
        $top = $controls['Feedback'].TranslatePoint([Windows.Point]::new(0,0),$window.Content).Y
        Assert ($bottom -lt $top) 'Native feedback overlaps the form at minimum size.'
    }
    $controller.ApplyTheme([LinkStudio.MainWindowController]::GetSystemTheme())
    $null = [Windows.Interop.WindowInteropHelper]::new($window).EnsureHandle()
    Assert $controller.MonitoringTheme 'Native theme monitoring did not start.'
    $window.Close()
    Assert (-not $controller.MonitoringTheme) 'Native theme monitoring did not stop.'
    try {
        $fileLink = [LinkStudio.Links]::Create($source,$destination,'linked file.txt')
        Assert ((Get-Content -LiteralPath $fileLink -Raw) -eq 'native smoke test') 'Native linked file has unexpected content.'
        $folderLink = [LinkStudio.Links]::Create($sourceFolder,$destination,'linked folder')
        Assert ((Get-Item -LiteralPath $folderLink).LinkType -eq 'SymbolicLink') 'Native folder symbolic link is missing.'
        Assert-Rejected { [LinkStudio.Links]::Create($source,$destination,'linked file.txt') }
        [IO.File]::Delete($source)
        Assert-Rejected { [LinkStudio.Links]::Create($sourceFolder,$destination,'linked file.txt') }
        $linkCreation = 'Passed: file, folder, duplicate, and dangling link checks'
    } catch {
        $errorException = $_.Exception
        while ($errorException.InnerException) { $errorException = $errorException.InnerException }
        if ($errorException -isnot [UnauthorizedAccessException]) { throw }
        if ($RequireLinkCreation) { throw }
        $linkCreation = 'Blocked by Windows privilege: rerun elevated with -RequireLinkCreation before release'
        Write-Warning $linkCreation
    }
    foreach ($theme in @('Dark','Light')) {
        $preview = [LinkStudio.MainWindowController]::new([Environment]::GetFolderPath('MyDocuments'),'','',$false)
        $preview.ApplyTheme($theme)
        $content = $preview.Window.Content
        $content.Measure([Windows.Size]::new(724,770)); $content.Arrange([Windows.Rect]::new(0,0,724,770)); $content.UpdateLayout()
        $transparent = [Windows.Media.Imaging.RenderTargetBitmap]::new(724,770,96,96,[Windows.Media.PixelFormats]::Pbgra32); $transparent.Render($content)
        $visual = [Windows.Media.DrawingVisual]::new(); $drawing = $visual.RenderOpen()
        $drawing.DrawRectangle($preview.Window.Background,$null,[Windows.Rect]::new(0,0,724,770)); $drawing.DrawImage($transparent,[Windows.Rect]::new(0,0,724,770)); $drawing.Close()
        $render = [Windows.Media.Imaging.RenderTargetBitmap]::new(724,770,96,96,[Windows.Media.PixelFormats]::Pbgra32); $render.Render($visual)
        $encoder = [Windows.Media.Imaging.PngBitmapEncoder]::new(); $encoder.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($render))
        $stream = [IO.File]::Create((Join-Path (Split-Path $BuildReport -Parent) ('native-preview-' + $theme.ToLowerInvariant() + '.png')))
        try { $encoder.Save($stream) } finally { $stream.Dispose(); $preview.Window.Close() }
    }
    @{ ShellExtensionCOM='Passed'; InstalledExplorerMenus='Not tested'; PackageIntegrity='Passed'; NativeUI='Passed'; Validation='Passed'; Themes='Passed'; LinkCreation=$linkCreation; InstalledPackageActivation='Not tested'; WACK='Not run'; UACStartup='Not tested'; } | ConvertTo-Json | Set-Content (Join-Path (Split-Path $BuildReport -Parent) 'test-report.json') -Encoding UTF8
    'PASS: native app loading, input events, validation, themes, minimum layout, lifecycle, and package payload integrity.'
} finally {
    if ($controller -and $controller.MonitoringTheme) { $controller.Window.Close() }
    foreach ($name in @('linked file.txt','linked folder')) {
        $path = Join-Path $destination $name
        if (Get-Item -LiteralPath $path -Force -ErrorAction SilentlyContinue) {
            if ((Get-Item -LiteralPath $path -Force).PSIsContainer) { [IO.Directory]::Delete($path) } else { [IO.File]::Delete($path) }
        }
    }
    if (Test-Path -LiteralPath $source) { [IO.File]::Delete($source) }
    foreach ($path in @($sourceFolder,$destination,$testRoot)) { if (Test-Path -LiteralPath $path) { [IO.Directory]::Delete($path) } }
}
