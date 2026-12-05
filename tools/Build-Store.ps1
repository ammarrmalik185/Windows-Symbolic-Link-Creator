[CmdletBinding()]
param([string]$IdentityConfig, [switch]$Store)
$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path $PSScriptRoot -Parent
if (-not $IdentityConfig) {
    $IdentityConfig = Join-Path $projectRoot 'packaging/StoreIdentity.local.json'
    if (-not (Test-Path -LiteralPath $IdentityConfig)) { $IdentityConfig = Join-Path $projectRoot 'packaging/StoreIdentity.example.json' }
}
$config = Get-Content -LiteralPath $IdentityConfig -Raw | ConvertFrom-Json
foreach ($key in @('IdentityName','Publisher','PublisherDisplayName','DisplayName','Version')) {
    if ([string]::IsNullOrWhiteSpace($config.$key)) { throw "Missing identity setting: $key" }
}
if ($config.IdentityName -notmatch '^[A-Za-z0-9.-]{3,50}$') { throw 'IdentityName must match the Partner Center package name and MSIX naming rules.' }
if ($config.Publisher -notmatch '^CN=') { throw 'Publisher must match the Partner Center publisher identity.' }
$version = [version]$config.Version
if ($version.Major -lt 1 -or $version.Build -lt 0 -or $version.Revision -ne 0) { throw 'Use a four-part Store version such as 1.0.0.0 with revision 0.' }
if ($Store -and (-not $config.StoreIdentityConfirmed -or $config.IdentityName -eq 'LinkStudio.LocalPreview' -or $config.Publisher -eq 'CN=LinkStudioLocalPreview')) {
    throw 'Store build blocked: supply and confirm the real Partner Center identity in the local identity configuration. The example identity is for local preview only.'
}
$compiler = Join-Path $env:WINDIR 'Microsoft.NET/Framework64/v4.0.30319/csc.exe'
$framework = Split-Path $compiler -Parent
if (-not (Test-Path -LiteralPath $compiler)) { throw 'The .NET Framework C# compiler is required.' }
$kitsRoot = Join-Path ${env:ProgramFiles(x86)} 'Windows Kits/10/bin'
$makeappx = Get-ChildItem -LiteralPath $kitsRoot -Directory | Where-Object Name -Match '^10\.' | Sort-Object { [version]$_.Name } -Descending | ForEach-Object { Join-Path $_.FullName 'x64/makeappx.exe' } | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
if (-not $makeappx) { throw 'Install the Windows SDK including MakeAppx to build an MSIX.' }
$output = Join-Path $projectRoot ('artifacts/' + $config.Version + '/x64')
$stage = Join-Path $output ('stage-' + [guid]::NewGuid().ToString('N'))
$null = New-Item -ItemType Directory -Path $stage,(Join-Path $stage 'Assets') -Force
$assemblyInfo = Join-Path $output 'AssemblyInfo.cs'
$escapeCSharp = { param([string]$Value) $Value.Replace('\','\\').Replace('"','\"').Replace("`r",'\r').Replace("`n",'\n') }
$title = & $escapeCSharp $config.DisplayName
$company = & $escapeCSharp $config.PublisherDisplayName
$metadata = '[assembly: System.Reflection.AssemblyTitle("' + $title + '")]' + "`r`n" + '[assembly: System.Reflection.AssemblyCompany("' + $company + '")]' + "`r`n" + '[assembly: System.Reflection.AssemblyVersion("' + $config.Version + '")]' + "`r`n" + '[assembly: System.Reflection.AssemblyFileVersion("' + $config.Version + '")]'
[IO.File]::WriteAllText($assemblyInfo,$metadata,[Text.UTF8Encoding]::new($false))
$nativeManifest = Join-Path $output 'app.manifest'
[IO.File]::WriteAllText($nativeManifest,((Get-Content (Join-Path $projectRoot 'src/app.manifest') -Raw).Replace('version="1.0.0.0"',('version="' + $config.Version + '"'))),[Text.UTF8Encoding]::new($false))
$references = @('System.dll','System.Core.dll','System.Xaml.dll','System.Windows.Forms.dll','System.Drawing.dll','WPF/WindowsBase.dll','WPF/PresentationCore.dll','WPF/PresentationFramework.dll') | ForEach-Object { '/reference:' + (Join-Path $framework $_) }
$arguments = @('/nologo','/target:winexe','/platform:x64','/optimize+','/debug:pdbonly',('/out:' + (Join-Path $stage 'LinkStudio.exe')),('/win32manifest:' + $nativeManifest),('/win32icon:' + (Join-Path $projectRoot 'link.ico')),('/resource:' + (Join-Path $projectRoot 'src/MainWindow.xaml') + ',LinkStudio.MainWindow.xaml'),('/resource:' + (Join-Path $projectRoot 'link.ico') + ',LinkStudio.link.ico')) + $references + @((Join-Path $projectRoot 'src/App.cs'),$assemblyInfo)
& $compiler @arguments
if ($LASTEXITCODE -ne 0) { throw 'Native application compilation failed.' }
Copy-Item -LiteralPath (Join-Path $projectRoot 'src/LinkStudio.exe.config') -Destination $stage
$vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio/Installer/vswhere.exe'
if (-not (Test-Path -LiteralPath $vswhere)) { throw 'Install Visual Studio Build Tools with Desktop development with C++.' }
$visualStudio = & $vswhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
if (-not $visualStudio) { throw 'The x64 Visual C++ toolchain and Windows SDK are required.' }
$shellBuild = Join-Path $output ('shell-' + [guid]::NewGuid().ToString('N'))
$null = New-Item -ItemType Directory -Path $shellBuild
& (Join-Path $projectRoot 'tools/Build-ShellExtension.cmd') $visualStudio (Join-Path $projectRoot 'src/ShellExtension') $shellBuild
if ($LASTEXITCODE -ne 0) { throw 'Shell extension compilation failed.' }
Copy-Item -LiteralPath (Join-Path $shellBuild 'LinkStudio.ShellExtension.dll') -Destination $stage
Add-Type -AssemblyName PresentationCore, WindowsBase
$bitmap = [Windows.Media.Imaging.BitmapImage]::new()
$bitmap.BeginInit(); $bitmap.UriSource = [uri](Join-Path $projectRoot 'assets/link.png'); $bitmap.CacheOption = 'OnLoad'; $bitmap.EndInit(); $bitmap.Freeze()
foreach ($spec in @(@('Square44x44Logo.png',44,44,40),@('Square150x150Logo.png',150,150,132),@('Square310x310Logo.png',310,310,256),@('Wide310x150Logo.png',310,150,132),@('StoreLogo.png',50,50,46),@('StoreListingIcon.png',300,300,280))) {
    $visual = [Windows.Media.DrawingVisual]::new(); $drawing = $visual.RenderOpen()
    $drawing.DrawImage($bitmap,[Windows.Rect]::new(($spec[1]-$spec[3])/2.0,($spec[2]-$spec[3])/2.0,$spec[3],$spec[3])); $drawing.Close()
    $render = [Windows.Media.Imaging.RenderTargetBitmap]::new($spec[1],$spec[2],96,96,[Windows.Media.PixelFormats]::Pbgra32); $render.Render($visual)
    $encoder = [Windows.Media.Imaging.PngBitmapEncoder]::new(); $encoder.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($render))
    $stream = [IO.File]::Create((Join-Path (Join-Path $stage 'Assets') $spec[0])); try { $encoder.Save($stream) } finally { $stream.Dispose() }
}
$manifest = @"
<?xml version="1.0" encoding="utf-8"?>
<Package xmlns="http://schemas.microsoft.com/appx/manifest/foundation/windows10" xmlns:uap="http://schemas.microsoft.com/appx/manifest/uap/windows10" xmlns:rescap="http://schemas.microsoft.com/appx/manifest/foundation/windows10/restrictedcapabilities" xmlns:com="http://schemas.microsoft.com/appx/manifest/com/windows10" xmlns:desktop4="http://schemas.microsoft.com/appx/manifest/desktop/windows10/4" xmlns:desktop5="http://schemas.microsoft.com/appx/manifest/desktop/windows10/5" IgnorableNamespaces="uap rescap com desktop4 desktop5">
 <Identity Name="{{IdentityName}}" Publisher="{{Publisher}}" Version="{{Version}}" ProcessorArchitecture="x64"/>
 <Properties><DisplayName>{{DisplayName}}</DisplayName><PublisherDisplayName>{{PublisherDisplayName}}</PublisherDisplayName><Description>Create symbolic links to files and folders.</Description><Logo>Assets\StoreLogo.png</Logo></Properties>
 <Resources><Resource Language="en-us"/></Resources>
 <Dependencies><TargetDeviceFamily Name="Windows.Desktop" MinVersion="10.0.19041.0" MaxVersionTested="10.0.26100.0"/></Dependencies>
 <Applications><Application Id="LinkStudio" Executable="LinkStudio.exe" EntryPoint="Windows.FullTrustApplication">
  <uap:VisualElements DisplayName="{{DisplayName}}" Description="Create symbolic links to files and folders." BackgroundColor="transparent" Square44x44Logo="Assets\Square44x44Logo.png" Square150x150Logo="Assets\Square150x150Logo.png">
   <uap:DefaultTile Wide310x150Logo="Assets\Wide310x150Logo.png" Square310x310Logo="Assets\Square310x310Logo.png"/>
  </uap:VisualElements>
  <Extensions>
   <com:Extension Category="windows.comServer"><com:ComServer><com:SurrogateServer DisplayName="{{DisplayName}} Explorer commands">
    <com:Class Id="B6E31A5E-4BDB-49CF-9A7C-40A97F5076A1" Path="LinkStudio.ShellExtension.dll" ThreadingModel="STA"/>
    <com:Class Id="68CD217F-C634-4F32-B4AA-9E083B6FE712" Path="LinkStudio.ShellExtension.dll" ThreadingModel="STA"/>
   </com:SurrogateServer></com:ComServer></com:Extension>
   <desktop4:Extension Category="windows.fileExplorerContextMenus"><desktop4:FileExplorerContextMenus>
    <desktop5:ItemType Type="Directory"><desktop5:Verb Id="LinkStudioCreate" Clsid="B6E31A5E-4BDB-49CF-9A7C-40A97F5076A1"/><desktop5:Verb Id="LinkStudioPaste" Clsid="68CD217F-C634-4F32-B4AA-9E083B6FE712"/></desktop5:ItemType>
    <desktop5:ItemType Type="Directory\Background"><desktop5:Verb Id="LinkStudioCreateBackground" Clsid="B6E31A5E-4BDB-49CF-9A7C-40A97F5076A1"/><desktop5:Verb Id="LinkStudioPasteBackground" Clsid="68CD217F-C634-4F32-B4AA-9E083B6FE712"/></desktop5:ItemType>
   </desktop4:FileExplorerContextMenus></desktop4:Extension>
  </Extensions>
 </Application></Applications>
 <Capabilities><rescap:Capability Name="runFullTrust"/><rescap:Capability Name="allowElevation"/></Capabilities>
</Package>
"@
foreach ($key in @('IdentityName','Publisher','PublisherDisplayName','DisplayName','Version')) { $manifest = $manifest.Replace('{{' + $key + '}}',[Security.SecurityElement]::Escape([string]$config.$key)) }
[IO.File]::WriteAllText((Join-Path $stage 'AppxManifest.xml'),$manifest,[Text.UTF8Encoding]::new($false))
if (Test-Path -LiteralPath (Join-Path $stage 'LinkStudio.pdb')) { Move-Item -LiteralPath (Join-Path $stage 'LinkStudio.pdb') -Destination (Join-Path $output 'LinkStudio.pdb') -Force }
$suffix = if ($Store) { 'StoreCandidate' } else { 'LocalPreview-NOT-FOR-SUBMISSION' }
$package = Join-Path $output ($config.IdentityName + '_' + $config.Version + '_x64_' + $suffix + '.msix')
& $makeappx pack /d $stage /p $package /o
if ($LASTEXITCODE -ne 0) { throw 'MakeAppx package validation failed.' }
$listingAssets = Join-Path $output 'listing-assets'
$null = New-Item -ItemType Directory -Path $listingAssets -Force
Copy-Item -LiteralPath (Join-Path $stage 'Assets/StoreListingIcon.png') -Destination $listingAssets -Force
$hash = (Get-FileHash -LiteralPath $package -Algorithm SHA256).Hash
@{ Package=$package; SHA256=$hash; Identity=$config.IdentityName; Publisher=$config.Publisher; Version=$config.Version; Signed=$false; StoreCandidate=[bool]$Store; ElevationApprovalRequired=$true; ElevationApprovalConfirmed=[bool]$config.ElevationApprovalConfirmed; Stage=$stage; ListingAssets=$listingAssets; ShellTests=(Join-Path $shellBuild 'ShellExtension.Tests.exe') } | ConvertTo-Json | Set-Content (Join-Path $output 'build-report.json') -Encoding UTF8
Write-Host "Built: $package"
Write-Host "SHA256: $hash"
Write-Host 'Unsigned package: Store signs accepted submissions. Local installation requires separate test signing and trust setup.'
if (-not $Store) { Write-Warning 'Local preview identity. Do not submit this package to the Store.' }


if ($Store -and -not $config.ElevationApprovalConfirmed) { Write-Warning 'Microsoft allowElevation approval is pending. This package is a submission candidate, not an approved release.' }
