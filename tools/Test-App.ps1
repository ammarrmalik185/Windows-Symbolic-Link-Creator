param([switch]$ValidationOnly)
$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path $PSScriptRoot -Parent
. (Join-Path $projectRoot 'LinkCore.ps1')
function Assert([bool]$Condition, [string]$Message) { if (-not $Condition) { throw $Message } }
function Assert-Rejected([scriptblock]$Action) {
    $rejected = $false
    try { & $Action | Out-Null } catch { $rejected = $true }
    Assert $rejected 'Expected invalid operation to be rejected.'
}
foreach ($file in Get-ChildItem $projectRoot -Recurse -Filter *.ps1) {
    $parseErrors = $null
    $null = [Management.Automation.Language.Parser]::ParseFile($file.FullName, [ref]$null, [ref]$parseErrors)
    Assert ($parseErrors.Count -eq 0) "Parse errors in $($file.Name)"
}
$testRoot = Join-Path $projectRoot ('.link-studio-test-' + [guid]::NewGuid().ToString('N'))
$sourceFile = Join-Path $testRoot 'source & example.txt'
$sourceFolder = Join-Path $testRoot 'source folder'
$destination = Join-Path $testRoot 'destination'
try {
    $null = New-Item -ItemType Directory -Path $testRoot,$sourceFolder,$destination
    [IO.File]::WriteAllText($sourceFile, 'Link Studio smoke test')
    Assert-Rejected { New-AppSymbolicLink '' $destination 'empty' }
    Assert-Rejected { New-AppSymbolicLink $sourceFile (Join-Path $testRoot 'missing') 'missing' }
    foreach ($name in @('..','CON','a/b','bad.','bad ')) {
        Assert-Rejected { New-AppSymbolicLink $sourceFile $destination $name }
    }
    if (-not $ValidationOnly) {
    $fileLink = New-AppSymbolicLink $sourceFile $destination 'linked file.txt'
    Assert ((Get-Item -LiteralPath $fileLink).LinkType -eq 'SymbolicLink') 'File symbolic link missing.'
    Assert ((Get-Content -LiteralPath $fileLink -Raw) -eq 'Link Studio smoke test') 'Linked content differs.'
    Assert-Rejected { New-AppSymbolicLink $sourceFile $destination 'linked file.txt' }
    $folderLink = New-AppSymbolicLink $sourceFolder $destination 'linked folder'
    Assert ((Get-Item -LiteralPath $folderLink).LinkType -eq 'SymbolicLink') 'Folder symbolic link missing.'
    }
    $window = . (Join-Path $projectRoot 'LinkWindow.ps1') -Destination $destination -Preview
    Assert (-not $controls.Create.IsEnabled) 'Create should start disabled.'
    $controls.Source.Text = $sourceFile
    Assert ($controls.LinkName.Text -eq 'source & example.txt') 'Source selection must fill the link name.'
    Assert $controls.Create.IsEnabled 'Create should enable with complete inputs.'
    $controls.LinkName.Text = 'created from UI.txt'
    Assert ($controls.LinkPreview.Text -eq (Join-Path $destination 'created from UI.txt')) 'Preview must reflect name edits.'
    if (-not $ValidationOnly) {
    $controls.Create.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
    Assert ($controls.Status.Text -like 'Link created successfully:*') 'UI creation did not report success.'
    Assert ((Get-Item -LiteralPath (Join-Path $destination 'created from UI.txt')).LinkType -eq 'SymbolicLink') 'UI did not create a link.'
    $controls.Create.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
    Assert ($controls.Status.Text -like '*already exists*') 'UI must show duplicate error.'
    } else {
        $controls.LinkName.Text = 'CON'
        $controls.Create.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
        Assert ($controls.Status.Text -like '*valid link name*') 'UI must display validation errors.'
        $controls.Destination.Text = $testRoot
        $controls.LinkName.Text = 'source & example.txt'
        $controls.Create.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
        Assert ($controls.Status.Text -like '*already exists*') 'UI must display duplicate errors.'
    }
    $originalCreate = (Get-Item Function:\New-AppSymbolicLink).ScriptBlock
    try {
        function New-AppSymbolicLink {
            throw [Management.Automation.ErrorRecord]::new(
                [InvalidOperationException]::new('Windows needs administrator access to create this link. Restart as administrator, then select Create link again.'),
                'LinkStudio.PermissionRequired', [Management.Automation.ErrorCategory]::PermissionDenied, $null)
        }
        $controls.Create.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
        Assert ($controls.Elevate.Visibility -eq 'Visible') 'Permission errors must offer an administrator restart.'
        foreach ($size in @([Windows.Size]::new(724,770), [Windows.Size]::new(644,750))) {
            $window.Content.Measure($size)
            $window.Content.Arrange([Windows.Rect]::new([Windows.Point]::new(0,0),$size))
            $window.Content.UpdateLayout()
            $previewBottom = $controls.LinkPreview.TranslatePoint([Windows.Point]::new(0,$controls.LinkPreview.ActualHeight),$window.Content).Y
            $feedbackTop = $controls.Feedback.TranslatePoint([Windows.Point]::new(0,0),$window.Content).Y
            Assert ($previewBottom -lt $feedbackTop) 'Feedback must not overlap the form at default or minimum sizes.'
            Assert ($controls.Elevate.ActualWidth -gt 0 -and $controls.Status.ActualHeight -gt 0) 'Permission feedback and its action must remain visible.'
        }
    } finally { Set-Item Function:\New-AppSymbolicLink $originalCreate }
    # Inspect the restart command as syntax/data, never request elevation in a test.
    $samplePath = "C:\O'Brien\app.ps1"
    $sampleSource = 'C:\a & b\$data.txt'
    $encoded = Get-ElevatedWindowCommand $samplePath 'C:\destination folder' $sampleSource "it's a link.txt"
    $command = [Text.Encoding]::Unicode.GetString([Convert]::FromBase64String($encoded))
    $commandErrors = $null
    $ast = [Management.Automation.Language.Parser]::ParseInput($command,[ref]$null,[ref]$commandErrors)
    Assert ($commandErrors.Count -eq 0) 'Administrator restart command must parse.'
    $commands = @($ast.FindAll({param($node) $node -is [Management.Automation.Language.CommandAst]},$true))
    Assert ($commands.Count -eq 1) 'Restart values must not introduce additional commands.'
    Assert ($commands[0].CommandElements[0].Value -eq $samplePath) 'Restart must preserve quoted script paths.'
    Assert ($commands[0].CommandElements[4].Value -eq $sampleSource) 'Restart must preserve source paths as literal data.'
    Assert ($commands[0].CommandElements[6].Value -eq "it's a link.txt") 'Restart must preserve custom names.'
    $savedSource = $controls.Source.Text
    $savedStatus = $controls.Status.Text
    foreach ($theme in @('Dark', 'Light')) {
        Set-AppTheme $window $theme
        $window.Content.UpdateLayout()
        Assert ($controls.Source.Foreground.ToString() -eq $window.Resources['Text'].ToString()) 'Input text must follow the active palette.'
        Assert ($controls.Source.CaretBrush.ToString() -eq $window.Resources['Text'].ToString()) 'Input caret must remain visible.'
        Assert ($controls.Status.Foreground.ToString() -eq $window.Resources['ErrorText'].ToString()) 'Existing error messages must update with the theme.'
        Assert ($controls.Source.Text -eq $savedSource -and $controls.Status.Text -eq $savedStatus) 'Theme changes must preserve user input and feedback.'
    }
    $systemTheme = Get-SystemAppTheme
    Sync-SystemAppTheme $window
    Assert ($window.Resources['ThemeName'] -eq $systemTheme) 'The window must follow the Windows app theme.'
    $null = [Windows.Interop.WindowInteropHelper]::new($window).EnsureHandle()
    Assert $themeTimer.IsEnabled 'Theme monitoring must start with the native window.'
    $window.Close()
    Assert (-not $themeTimer.IsEnabled) 'Theme monitoring must stop when the window closes.'
    $window = . (Join-Path $projectRoot 'LinkWindow.ps1') -Destination $destination -InitialSource $sourceFile -InitialLinkName 'my custom link.txt' -Preview
    Assert ($controls.Source.Text -eq $sourceFile) 'Administrator restart must restore the source.'
    Assert ($controls.Destination.Text -eq $destination) 'Administrator restart must restore the destination.'
    Assert ($controls.LinkName.Text -eq 'my custom link.txt') 'Administrator restart must restore the custom link name.'
    $window.Close()
    if (-not $ValidationOnly) {
    # A dangling link must also be protected from replacement.
    Remove-Item -LiteralPath $sourceFile
    Assert-Rejected { New-AppSymbolicLink $sourceFolder $destination 'linked file.txt' }
    }
    $bytes = [IO.File]::ReadAllBytes((Join-Path $projectRoot 'link.ico'))
    Assert ([BitConverter]::ToUInt16($bytes,2) -eq 1 -and [BitConverter]::ToUInt16($bytes,4) -eq 7) 'Icon must contain seven Windows icon frames.'
    if ($ValidationOnly) { 'PASS: script parsing, path validation, UI source/name/preview events, validation and duplicate error messages, administrator restart state and quoting, stable error layout, light/dark themes, timer cleanup, and seven icon frames. Link creation requires Developer Mode or elevation.' }
    else { 'PASS: script parsing, file/folder creation, path validation, duplicate and dangling link protection, UI events, and icon frames.' }
} finally {
    # Delete only known test artifacts; never recurse through a symbolic link.
    foreach ($name in @('linked file.txt','linked folder','created from UI.txt')) {
        $path = Join-Path $destination $name
        if (Get-Item -LiteralPath $path -Force -ErrorAction SilentlyContinue) {
            $item = Get-Item -LiteralPath $path -Force
            if ($item.PSIsContainer) { [IO.Directory]::Delete($path) } else { [IO.File]::Delete($path) }
        }
    }
    if (Test-Path -LiteralPath $sourceFile) { [IO.File]::Delete($sourceFile) }
    foreach ($path in @($sourceFolder,$destination,$testRoot)) { if (Test-Path -LiteralPath $path) { [IO.Directory]::Delete($path) } }
}
