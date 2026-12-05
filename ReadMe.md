# Symbolic Link Creator

A small Windows app for creating symbolic links to files and folders, with optional File Explorer context-menu integration. The window follows the Windows app color mode (light or dark), including its title bar, and updates within two seconds when that preference changes.

![Link Studio window](assets/ui-preview.png)

![Link Studio in dark mode](assets/ui-preview-dark.png)


## Microsoft Store build

The Store edition is a compiled native WPF app with a native Explorer context-menu extension. It preserves administrator startup, system themes, file/folder links, and clipboard selection, without requiring the PowerShell/VBScript launchers. The legacy scripts below remain available for standalone use.

Build and test the local-preview MSIX:

```powershell
powershell -NoProfile -STA -ExecutionPolicy Bypass -File .\tools\Build-Store.ps1
powershell -NoProfile -STA -ExecutionPolicy Bypass -File .\tools\Test-Store.ps1
```

See [Store submission preparation](store/SUBMISSION.md) for prerequisites, Partner Center identity configuration, required elevation approval, release tests, and listing materials. The reserved identity is configured for Symbolic Link Creator by ParadoXSoftware. Use `-Store` to build the unsigned submission candidate; installed-package certification and elevation approval remain pending. See `store/product-identity.json` for the reservation record.
## Use the legacy script app

Double-click **RunHardlink - Directory.vbs** and approve the Windows administrator prompt. Both VBS launchers, including the Explorer context-menu commands, request elevation before opening the window and hide the PowerShell console. Cancelling the prompt cancels startup. No reinstall is needed when updating the scripts in the same folder.

To open without requesting elevation (for example, with Developer Mode enabled), run the PowerShell entry script directly:

```powershell
powershell -NoProfile -STA -ExecutionPolicy Bypass -File .\Directory.ps1 "C:\Destination"
```

1. Choose a source file or folder, paste its path, or use **Use clipboard** after copying an item in File Explorer.
2. Choose the destination folder and edit the link name if needed.
3. Review the full link path and select **Create link**. The window reports success or explains the error in a reserved feedback area, without scrolling the form.
4. If Windows requires permission, select **Restart as administrator**, approve the Windows prompt, and select **Create link** again. Your source, destination, and custom link name are preserved. Cancelling the prompt keeps the original window and inputs.

The paste launcher opens the same window with the first copied file or folder prefilled. Multiple clipboard items are handled one at a time.

A symbolic link points to the original item; keep that original in its location. Both files and folders use symbolic links. These utilities previously called them hard links, although the commands created symbolic links.

## Requirements and installation

- Windows with Windows PowerShell 5.1, WPF, and Windows Forms (included with Windows).
- The VBS launchers request administrator access at startup. Direct PowerShell launches can create symbolic links without elevation when **Developer Mode** is enabled or Windows has granted the account the required privilege. The **Restart as administrator** action remains available for direct launches.
- Keep all repository files together. The entry scripts share `LinkWindow.ps1`, `LinkCore.ps1`, and `Theme.ps1`; `link.ico` supplies the app and Explorer icon.
- Run **Install.bat** as administrator to register the File Explorer commands. On Windows 11, look under **Show more options**. Run **UnInstall.bat** as administrator to remove them.
- If already installed in this folder, the scripts and icon update in place. Run the installer again to update the menu labels. Explorer may cache the previous icon.

## Design assets and verification

- `assets/link.svg`: editable vector icon.
- `assets/link.png`: 256 px transparent PNG.
- `link.ico`: Windows icon with 16, 24, 32, 48, 64, 128, and 256 px sizes.
- `tools/New-Icon.ps1`: rebuilds the icon with WPF, without additional dependencies.
- `tools/Preview-Window.ps1`: renders the actual window layout to `assets/ui-preview.png`. Use `-Theme Light` or `-Theme Dark` with `-OutputName` to preview a palette without changing Windows settings.
- `tools/Test-App.ps1`: checks the window, input validation, and real file/folder symbolic-link creation in a temporary test folder.

Run the tools using Windows PowerShell with `-NoProfile -STA -ExecutionPolicy Bypass -File`. The link-creation tests need the same Windows permissions as the app.

Use `-ValidationOnly` with the test script to check the window and validation without creating symbolic links.
