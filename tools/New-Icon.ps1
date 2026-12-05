# Rebuild the Windows icon and PNG from the code-native design (no external packages).
Add-Type -AssemblyName PresentationCore, WindowsBase
$projectRoot = Split-Path $PSScriptRoot -Parent
$frames = @()
foreach ($size in @(16, 24, 32, 48, 64, 128, 256)) {
    $visual = New-Object Windows.Media.DrawingVisual
    $context = $visual.RenderOpen()
    $context.PushTransform([Windows.Media.ScaleTransform]::new($size / 256.0, $size / 256.0))
    $brush = [Windows.Media.BrushConverter]::new().ConvertFromString('#0B8178')
    $context.DrawRoundedRectangle($brush, $null, [Windows.Rect]::new(8,8,240,240),56,56)
    $pen = [Windows.Media.Pen]::new([Windows.Media.Brushes]::White,19)
    $pen.StartLineCap = $pen.EndLineCap = [Windows.Media.PenLineCap]::Round
    $pen.LineJoin = [Windows.Media.PenLineJoin]::Round
    $geometry = [Windows.Media.Geometry]::Parse('M112 154L91 175C58 208 15 165 48 132L88 92C108 72 134 81 144 97 M144 102L165 81C198 48 241 91 208 124L168 164C148 184 122 175 112 159 M94 162L162 94')
    $context.DrawGeometry($null,$pen,$geometry)
    $context.Pop()
    $context.Close()
    $bitmap = [Windows.Media.Imaging.RenderTargetBitmap]::new($size,$size,96,96,[Windows.Media.PixelFormats]::Pbgra32)
    $bitmap.Render($visual)
    $encoder = [Windows.Media.Imaging.PngBitmapEncoder]::new()
    $encoder.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($bitmap))
    $stream = [IO.MemoryStream]::new()
    $encoder.Save($stream)
    $frames += ,@($size, $stream.ToArray())
    if ($size -eq 256) { [IO.File]::WriteAllBytes((Join-Path $projectRoot 'assets/link.png'),$stream.ToArray()) }
    $stream.Dispose()
}
$output = [IO.File]::Create((Join-Path $projectRoot 'link.ico'))
$writer = [IO.BinaryWriter]::new($output)
try {
    $writer.Write([uint16]0); $writer.Write([uint16]1); $writer.Write([uint16]$frames.Count)
    $offset = 6 + 16 * $frames.Count
    foreach ($frame in $frames) {
        $dimension = if ($frame[0] -eq 256) { 0 } else { $frame[0] }
        $writer.Write([byte]$dimension); $writer.Write([byte]$dimension)
        $writer.Write([byte]0); $writer.Write([byte]0)
        $writer.Write([uint16]1); $writer.Write([uint16]32)
        $writer.Write([uint32]$frame[1].Length); $writer.Write([uint32]$offset)
        $offset += $frame[1].Length
    }
    foreach ($frame in $frames) { $writer.Write([byte[]]$frame[1]) }
} finally { $writer.Dispose(); $output.Dispose() }
