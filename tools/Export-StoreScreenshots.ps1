param([string]$BuildReport)
$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path $PSScriptRoot -Parent
if (-not $BuildReport) { $BuildReport = Join-Path $projectRoot 'artifacts/1.0.0.0/x64/build-report.json' }
$report = Get-Content -LiteralPath $BuildReport -Raw | ConvertFrom-Json
if ((Get-FileHash -LiteralPath $report.Package -Algorithm SHA256).Hash -ne $report.SHA256) { throw 'Rebuild or restore the matching candidate before exporting images.' }
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Windows.Forms
$null = [Reflection.Assembly]::LoadFrom((Join-Path $report.Stage 'LinkStudio.exe'))
$output = Join-Path $projectRoot 'store/screenshots'
$null = New-Item -ItemType Directory -Path $output -Force
$scenarios = @(
    @{ File='01-folder-link-light.png'; Theme='Light'; Source='D:\Projects\Website\assets'; Destination='D:\Workspaces\Client Portal'; Name='Website Assets'; Caption='Choose a folder, customize its link name, and preview the destination path.'; Error=$false },
    @{ File='02-folder-link-dark.png'; Theme='Dark'; Source='D:\Projects\Website\assets'; Destination='D:\Workspaces\Client Portal'; Name='Website Assets'; Caption='The interface follows your Windows light or dark app theme.'; Error=$false },
    @{ File='03-file-link-light.png'; Theme='Light'; Source='D:\Documents\Project Notes.txt'; Destination='D:\Workspaces\Client Portal'; Name='Project Notes.txt'; Caption='Create symbolic links to individual files as well as folders.'; Error=$false },
    @{ File='04-validation-dark.png'; Theme='Dark'; Source=(Join-Path $report.Stage 'LinkStudio.exe'); Destination='D:\Workspaces\Client Portal'; Name='Project Notes.txt'; Caption='Validation feedback stays in a dedicated area without scrolling the form.'; Error=$true }
)
# All screenshots are exports of the real compiled controls. No synthetic UI,
# title bars, success messages, marketing overlays, or Explorer menus are drawn.
# Example D: paths are typed demonstration inputs; no links are created.
$metadata = @()
foreach ($scenario in $scenarios) {
    $controller = [LinkStudio.MainWindowController]::new($scenario.Destination,$scenario.Source,$scenario.Name,$false)
    $window = $controller.Window
    try {
        $controller.ApplyTheme($scenario.Theme)
        if ($scenario.Error) {
            # Trigger a real validation error using a source known to exist and an
            # invalid destination. Afterwards restore only the typed source text;
            # the real error remains exactly as the app displayed it.
            $controller.Controls['Create'].RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
            if ($controller.Controls['Status'].Text -ne 'Choose an existing destination folder.') { throw 'Unexpected validation result during screenshot export.' }
            $controller.Controls['Source'].Text = 'D:\Documents\Project Notes.txt'
            $controller.Controls['LinkName'].Text = 'Project Notes.txt'
        }
        $content = $window.Content
        $content.Measure([Windows.Size]::new(1000,850))
        $content.Arrange([Windows.Rect]::new(0,0,1000,850))
        $content.UpdateLayout()
        $ui = [Windows.Media.Imaging.RenderTargetBitmap]::new(1000,850,96,96,[Windows.Media.PixelFormats]::Pbgra32)
        $ui.Render($content)
        $visual = [Windows.Media.DrawingVisual]::new()
        $drawing = $visual.RenderOpen()
        $drawing.DrawRectangle($window.Background,$null,[Windows.Rect]::new(0,0,1366,900))
        $drawing.DrawImage($ui,[Windows.Rect]::new(183,25,1000,850))
        $drawing.Close()
        $result = [Windows.Media.Imaging.RenderTargetBitmap]::new(1366,900,96,96,[Windows.Media.PixelFormats]::Pbgra32)
        $result.Render($visual)
        $encoder = [Windows.Media.Imaging.PngBitmapEncoder]::new()
        $encoder.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($result))
        $path = Join-Path $output $scenario.File
        $stream = [IO.File]::Create($path)
        try { $encoder.Save($stream) } finally { $stream.Dispose() }
        $metadata += @{ File=$scenario.File; Caption=$scenario.Caption; Width=1366; Height=900; Theme=$scenario.Theme; Provenance='Rendered from native Store-candidate WPF controls; not a desktop or installed-MSIX capture'; ExampleInputs=$true }
    } finally { $window.Close() }
}
$metadata | ConvertTo-Json -Depth 5 | Set-Content (Join-Path $output 'captions.json') -Encoding UTF8
Copy-Item -LiteralPath (Join-Path $report.ListingAssets 'StoreListingIcon.png') -Destination (Join-Path $projectRoot 'store/StoreListingIcon-300.png') -Force
Write-Output 'Exported four native UI captures at 1366 x 900, screenshot captions, and the 300 x 300 Store icon.'
