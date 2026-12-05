# Shared palette resources let the open WPF window update without rebuilding controls.
function Get-SystemAppTheme {
    try {
        $setting = Get-ItemPropertyValue -LiteralPath 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize' -Name AppsUseLightTheme -ErrorAction Stop
        if ($setting -eq 0) { return 'Dark' }
    } catch { } # Windows defaults to light when no preference has been saved.
    return 'Light'
}
function Set-AppTheme {
    param([Windows.Window]$Window, [ValidateSet('Light','Dark')][string]$Theme)
    $palette = if ($Theme -eq 'Dark') {
        @{
            WindowBackground = '#181C22'; SurfaceBackground = '#222830'; InputBackground = '#191F26'
            Text = '#EDF2F7'; MutedText = '#ADBCCD'; Border = '#455363'; SurfaceBorder = '#36414F'
            AccentText = '#70DCCE'; AccentFill = '#0B8178'; AccentForeground = '#FFFFFF'
            Focus = '#70DCCE'; PreviewBackground = '#1B3636'; ErrorText = '#FFAAAA'
        }
    } else {
        @{
            WindowBackground = '#F3F6FA'; SurfaceBackground = '#FFFFFF'; InputBackground = '#F8FAFC'
            Text = '#182B40'; MutedText = '#63758A'; Border = '#CDD8E3'; SurfaceBorder = '#E0E7EF'
            AccentText = '#0B8178'; AccentFill = '#0B8178'; AccentForeground = '#FFFFFF'
            Focus = '#0B8B80'; PreviewBackground = '#EFF7F6'; ErrorText = '#B22222'
        }
    }
    foreach ($key in $palette.Keys) {
        $brush = [Windows.Media.BrushConverter]::new().ConvertFromString($palette[$key])
        $brush.Freeze()
        $Window.Resources[$key] = $brush
    }
    $Window.Resources['ThemeName'] = $Theme
    Set-AppTitleBarTheme $Window ($Theme -eq 'Dark')
}
function Set-AppTitleBarTheme {
    param([Windows.Window]$Window, [bool]$Dark)
    $handle = [Windows.Interop.WindowInteropHelper]::new($Window).Handle
    if ($handle -eq [IntPtr]::Zero) { return }
    if (-not ('LinkStudio.NativeTheme' -as [type])) {
        Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
namespace LinkStudio {
    public static class NativeTheme {
        [DllImport("dwmapi.dll")]
        public static extern int DwmSetWindowAttribute(IntPtr window, int attribute, ref int value, int size);
    }
}
"@
    }
    $value = [int]$Dark
    # Older Windows 10 builds use attribute 19; Windows 11 and newer builds use 20.
    $result = [LinkStudio.NativeTheme]::DwmSetWindowAttribute($handle, 20, [ref]$value, 4)
    if ($result -ne 0) { $null = [LinkStudio.NativeTheme]::DwmSetWindowAttribute($handle, 19, [ref]$value, 4) }
}
function Sync-SystemAppTheme {
    param([Windows.Window]$Window)
    $theme = Get-SystemAppTheme
    if ($Window.Resources['ThemeName'] -ne $theme) { Set-AppTheme $Window $theme }
}
