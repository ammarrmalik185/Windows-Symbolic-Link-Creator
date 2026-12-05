param(
    [ValidateSet('System','Light','Dark')][string]$Theme = 'System',
    [string]$OutputName = 'ui-preview.png',
    [switch]$ErrorPreview
)
$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path $PSScriptRoot -Parent
$window = . (Join-Path $projectRoot 'LinkWindow.ps1') -Destination $projectRoot -Preview
if ($Theme -ne 'System') { Set-AppTheme $window $Theme }
if ($ErrorPreview) {
    Set-Status 'Windows needs administrator access to create this link. Restart as administrator, then select Create link again.' $true
    $controls.Elevate.Visibility = 'Visible'
}
$content = $window.Content
$content.Measure([Windows.Size]::new(724,770))
$content.Arrange([Windows.Rect]::new(0,0,724,770))
$content.UpdateLayout()
$bitmap = [Windows.Media.Imaging.RenderTargetBitmap]::new(724,770,96,96,[Windows.Media.PixelFormats]::Pbgra32)
$bitmap.Render($content)
$visual = New-Object Windows.Media.DrawingVisual
$context = $visual.RenderOpen()
$context.DrawRectangle($window.Background, $null, [Windows.Rect]::new(0,0,724,770))
$context.DrawImage($bitmap, [Windows.Rect]::new(0,0,724,770))
$context.Close()
$bitmap = [Windows.Media.Imaging.RenderTargetBitmap]::new(724,770,96,96,[Windows.Media.PixelFormats]::Pbgra32)
$bitmap.Render($visual)
$encoder = [Windows.Media.Imaging.PngBitmapEncoder]::new()
$encoder.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($bitmap))
$stream = [IO.File]::Create((Join-Path (Join-Path $projectRoot 'assets') $OutputName))
try { $encoder.Save($stream) } finally { $stream.Dispose(); $window.Close() }
'Window loaded and rendered successfully.'
