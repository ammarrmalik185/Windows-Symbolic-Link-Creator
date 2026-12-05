param(
    [string]$Destination = (Get-Location).Path,
    [switch]$FromClipboard,
    [switch]$Preview,
    [string]$InitialSource,
    [string]$InitialLinkName
)
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Windows.Forms
. (Join-Path $PSScriptRoot 'LinkCore.ps1')
. (Join-Path $PSScriptRoot 'Theme.ps1')
[xml]$xaml = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
 xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" Title="Link Studio" Width="740" Height="810"
 MinWidth="660" MinHeight="790" WindowStartupLocation="CenterScreen" Background="{DynamicResource WindowBackground}"
 FontFamily="Segoe UI" FontSize="14" Foreground="{DynamicResource Text}" UseLayoutRounding="True">
 <Window.Resources>
  <Style TargetType="TextBox">
   <Setter Property="Foreground" Value="{DynamicResource Text}"/>
   <Setter Property="CaretBrush" Value="{DynamicResource Text}"/>
   <Setter Property="Padding" Value="12,9"/><Setter Property="Background" Value="{DynamicResource InputBackground}"/>
   <Setter Property="BorderBrush" Value="{DynamicResource Border}"/><Setter Property="BorderThickness" Value="1"/>
   <Setter Property="VerticalContentAlignment" Value="Center"/>
   <Style.Triggers><Trigger Property="IsKeyboardFocusWithin" Value="True"><Setter Property="BorderBrush" Value="{DynamicResource Focus}"/></Trigger></Style.Triggers>
  </Style>
  <Style TargetType="Button">
   <Setter Property="Padding" Value="16,10"/><Setter Property="Cursor" Value="Hand"/>
   <Setter Property="Background" Value="{DynamicResource SurfaceBackground}"/><Setter Property="Foreground" Value="{DynamicResource Text}"/>
   <Setter Property="BorderBrush" Value="{DynamicResource Border}"/><Setter Property="BorderThickness" Value="1"/>
   <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="Button">
    <Border x:Name="Surface" CornerRadius="7" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="{TemplateBinding BorderThickness}" Padding="{TemplateBinding Padding}">
     <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
    </Border><ControlTemplate.Triggers>
     <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Surface" Property="Opacity" Value="0.82"/></Trigger>
     <Trigger Property="IsKeyboardFocused" Value="True"><Setter TargetName="Surface" Property="BorderBrush" Value="{DynamicResource Focus}"/><Setter TargetName="Surface" Property="BorderThickness" Value="2"/></Trigger>
     <Trigger Property="IsEnabled" Value="False"><Setter TargetName="Surface" Property="Opacity" Value="0.45"/></Trigger>
    </ControlTemplate.Triggers>
   </ControlTemplate></Setter.Value></Setter>
  </Style>
 </Window.Resources>
 <Grid Margin="32,26">
  <Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="*"/><RowDefinition Height="Auto"/></Grid.RowDefinitions>
  <Grid Margin="0,0,0,24">
   <Grid.ColumnDefinitions><ColumnDefinition Width="64"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
   <Border Width="48" Height="48" Background="#0B8B80" CornerRadius="12" VerticalAlignment="Center">
    <Viewbox Margin="10"><Canvas Width="32" Height="32">
     <Path Stroke="White" StrokeThickness="3" StrokeStartLineCap="Round" StrokeEndLineCap="Round" Data="M 13,20 L 9,24 C 3,30 -3,21 3,16 L 10,9 C 14,5 19,7 20,11 M 19,12 L 23,8 C 29,2 35,11 29,16 L 22,23 C 18,27 13,25 12,21 M 11,21 L 21,11"/>
    </Canvas></Viewbox>
   </Border>
   <StackPanel Grid.Column="1"><TextBlock Text="Link Studio" FontSize="28" FontWeight="SemiBold"/>
    <TextBlock Text="Your files. Connected." Foreground="{DynamicResource MutedText}" Margin="0,3,0,0"/></StackPanel>
  </Grid>
  <Border Grid.Row="1" Background="{DynamicResource SurfaceBackground}" BorderBrush="{DynamicResource SurfaceBorder}" BorderThickness="1" CornerRadius="14" Padding="26,22">
   <Grid><Grid.RowDefinitions><RowDefinition Height="*"/><RowDefinition Height="Auto"/></Grid.RowDefinitions>
   <StackPanel VerticalAlignment="Top">
    <TextBlock Text="Create a symbolic link" FontSize="22" FontWeight="SemiBold"/>
    <TextBlock Text="Make a file or folder available from another location." Foreground="{DynamicResource MutedText}" Margin="0,5,0,14" TextWrapping="Wrap"/>
    <TextBlock Text="01   SOURCE" FontSize="11" FontWeight="Bold" Foreground="{DynamicResource AccentText}" Margin="0,0,0,8"/>
    <TextBox x:Name="Source" AutomationProperties.Name="Source path" ToolTip="Path to the original file or folder"/>
    <WrapPanel Margin="0,8,0,10">
     <Button x:Name="Folder" Content="Choose folder" Margin="0,0,8,4"/>
     <Button x:Name="File" Content="Choose file" Margin="0,0,8,4"/>
     <Button x:Name="Clipboard" Content="Use clipboard" Margin="0,0,0,4"/>
    </WrapPanel>
    <TextBlock Text="02   DESTINATION" FontSize="11" FontWeight="Bold" Foreground="{DynamicResource AccentText}" Margin="0,0,0,8"/>
    <Grid><Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
     <TextBox x:Name="Destination" AutomationProperties.Name="Destination folder"/>
     <Button x:Name="Browse" Grid.Column="1" Content="Browse" Margin="8,0,0,0"/>
    </Grid>
    <TextBlock Text="The new link will be placed in this folder." Foreground="{DynamicResource MutedText}" FontSize="12" Margin="0,6,0,12"/>
    <TextBlock Text="03   LINK NAME" FontSize="11" FontWeight="Bold" Foreground="{DynamicResource AccentText}" Margin="0,0,0,8"/>
    <TextBox x:Name="LinkName" AutomationProperties.Name="Link name"/>
    <Border Background="{DynamicResource PreviewBackground}" CornerRadius="8" Padding="12" Margin="0,12,0,0">
     <StackPanel><TextBlock Text="LINK PREVIEW" FontSize="10" FontWeight="Bold" Foreground="{DynamicResource AccentText}"/>
      <TextBlock x:Name="LinkPreview" TextTrimming="CharacterEllipsis" ToolTip="{Binding Text, RelativeSource={RelativeSource Self}}" Margin="0,5,0,0" FontSize="12"/>
     </StackPanel>
    </Border>
   </StackPanel>
   <Border x:Name="Feedback" Grid.Row="1" MinHeight="92" Margin="0,10,0,0" Padding="12" CornerRadius="8" Background="{DynamicResource InputBackground}">
    <Grid><Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
     <TextBlock x:Name="Status" Text="Ready when you are. Choose a source to get started." Foreground="{DynamicResource MutedText}" TextWrapping="Wrap" TextTrimming="CharacterEllipsis" MaxHeight="64" VerticalAlignment="Center" ToolTip="{Binding Text, RelativeSource={RelativeSource Self}}" AutomationProperties.LiveSetting="Polite"/>
     <Button x:Name="Elevate" Grid.Column="1" Content="Restart as administrator" Visibility="Collapsed" Margin="12,0,0,0" VerticalAlignment="Center" Padding="12,9"/>
    </Grid>
   </Border>
   </Grid>
  </Border>
  <Grid Grid.Row="2" Margin="0,20,0,0">
   <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
   <TextBlock Text="Symbolic links point to the original.&#10;Keep the original in its location." Foreground="{DynamicResource MutedText}" FontSize="11" VerticalAlignment="Center"/>
   <Button x:Name="Close" Grid.Column="1" Content="Close" Margin="8,0,10,0" IsCancel="True"/>
   <Button x:Name="Create" Grid.Column="2" Content="Create link" Background="{DynamicResource AccentFill}" Foreground="{DynamicResource AccentForeground}" BorderBrush="{DynamicResource AccentFill}" FontWeight="SemiBold" IsDefault="True"/>
  </Grid>
 </Grid>
</Window>
"@
$window = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $xaml))
$controls = @{}
foreach ($name in @('Source','Destination','LinkName','Folder','File','Clipboard','Browse','LinkPreview','Status','Feedback','Elevate','Close','Create')) {
    $controls[$name] = $window.FindName($name)
}
$iconPath = Join-Path $PSScriptRoot 'link.ico'
if (Test-Path -LiteralPath $iconPath) { $window.Icon = [Windows.Media.Imaging.BitmapFrame]::Create([uri]$iconPath) }
Sync-SystemAppTheme $window
# Poll on the UI dispatcher: no cross-thread callbacks, and changes apply while open.
$themeTimer = [Windows.Threading.DispatcherTimer]::new()
$themeTimer.Interval = [TimeSpan]::FromSeconds(2)
$themeTimer.Add_Tick({ Sync-SystemAppTheme $window })
$window.Add_SourceInitialized({
    Set-AppTitleBarTheme $window ($window.Resources['ThemeName'] -eq 'Dark')
    $themeTimer.Start()
})
$window.Add_Closed({ $themeTimer.Stop() })
$controls.Destination.Text = $Destination
function Set-Status([string]$Message, [bool]$ErrorState = $false) {
    $controls.Status.Text = $Message
    $controls.Elevate.Visibility = 'Collapsed'
    $resource = if ($ErrorState) { 'ErrorText' } else { 'AccentText' }
    $controls.Status.SetResourceReference([Windows.Controls.TextBlock]::ForegroundProperty, $resource)
}
function Update-LinkPreview {
    $controls.LinkPreview.Text = $controls.Destination.Text.TrimEnd('\') + '\' + $controls.LinkName.Text
    $controls.Create.IsEnabled = -not [string]::IsNullOrWhiteSpace($controls.Source.Text) -and
        -not [string]::IsNullOrWhiteSpace($controls.Destination.Text) -and
        -not [string]::IsNullOrWhiteSpace($controls.LinkName.Text)
}
function Set-Source([string]$Path) { $controls.Source.Text = $Path }
function Select-Folder([string]$Description) {
    $dialog = New-Object System.Windows.Forms.FolderBrowserDialog
    $dialog.Description = $Description
    try { if ($dialog.ShowDialog() -eq 'OK') { return $dialog.SelectedPath } } finally { $dialog.Dispose() }
}
function Read-ClipboardSource {
    try {
        $paths = @(Get-Clipboard -Format FileDropList -ErrorAction Stop)
        if ($paths.Count -eq 0) { throw 'Copy a file or folder in File Explorer first, then choose Use clipboard.' }
        Set-Source ([string]$paths[0])
        if ($paths.Count -gt 1) { Set-Status 'Using the first copied item. Create additional links one at a time.' }
        else { Set-Status 'Clipboard source loaded. Review the destination and link name.' }
    } catch { Set-Status $_.Exception.Message $true }
}
$controls.Source.Add_TextChanged({
    $controls.LinkName.Text = Split-Path -Path $controls.Source.Text.TrimEnd('\') -Leaf -ErrorAction SilentlyContinue
    Update-LinkPreview
})
$controls.Destination.Add_TextChanged({ Update-LinkPreview })
$controls.LinkName.Add_TextChanged({ Update-LinkPreview })
$controls.Folder.Add_Click({ $path = Select-Folder 'Choose the original folder'; if ($path) { Set-Source $path } })
$controls.File.Add_Click({
    $dialog = New-Object Microsoft.Win32.OpenFileDialog
    $dialog.Title = 'Choose the original file'
    if ($dialog.ShowDialog($window)) { Set-Source $dialog.FileName }
})
$controls.Browse.Add_Click({ $path = Select-Folder 'Choose where to place the new link'; if ($path) { $controls.Destination.Text = $path } })
$controls.Clipboard.Add_Click({ Read-ClipboardSource })
$controls.Close.Add_Click({ $window.Close() })
$controls.Create.Add_Click({
    try {
        $path = New-AppSymbolicLink -Source $controls.Source.Text -Destination $controls.Destination.Text -Name $controls.LinkName.Text
        Set-Status "Link created successfully: $path"
    } catch {
        Set-Status $_.Exception.Message $true
        if ($_.FullyQualifiedErrorId -like 'LinkStudio.PermissionRequired*') {
            $controls.Elevate.Visibility = 'Visible'
        }
    }
})
$controls.Elevate.Add_Click({
    try {
        $arguments = @{
            ScriptPath = Join-Path $PSScriptRoot 'LinkWindow.ps1'
            Destination = $controls.Destination.Text
            Source = $controls.Source.Text
            Name = $controls.LinkName.Text
        }
        $encodedCommand = Get-ElevatedWindowCommand @arguments
        Start-Process -FilePath (Join-Path $PSHOME 'powershell.exe') -Verb RunAs -WindowStyle Hidden -ArgumentList @('-NoProfile','-STA','-ExecutionPolicy','Bypass','-EncodedCommand',$encodedCommand) -ErrorAction Stop | Out-Null
        $window.Close()
    } catch {
        Set-Status 'Administrator restart was cancelled or unavailable. Your inputs are preserved; you can try again.' $true
        $controls.Elevate.Visibility = 'Visible'
    }
})
if ($InitialSource) { Set-Source $InitialSource }
if ($InitialLinkName) { $controls.LinkName.Text = $InitialLinkName }
Update-LinkPreview
if ($FromClipboard) { Read-ClipboardSource }
if ($Preview) { return $window }
$null = $window.ShowDialog()
