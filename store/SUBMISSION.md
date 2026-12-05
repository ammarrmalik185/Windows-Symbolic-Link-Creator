# Microsoft Store submission preparation

The repository now has a native x64 WPF app, a native Explorer-command COM DLL, and a validated MSIX build. The Partner Center identity is configured for **Symbolic Link Creator**, published by **ParadoXSoftware**, Store ID **9NGH0K5PP17D**. The Store candidate is unsigned and has not been installed, certified, or approved by Microsoft. The default example configuration still produces a clearly marked local preview.

## Build locally

Build requirements: Windows PowerShell 5.1, .NET Framework 4.8/compiler, Windows SDK with MakeAppx, and Visual Studio / Build Tools with Desktop development with C++ (x64). No NuGet restore or script-runtime installation is needed for the app.

```powershell
powershell -NoProfile -STA -ExecutionPolicy Bypass -File .\tools\Build-Store.ps1
powershell -NoProfile -STA -ExecutionPolicy Bypass -File .\tools\Test-Store.ps1
```

Outputs are in `artifacts/1.0.0.0/x64/` (version changes follow the configuration):

- `ParadoXSoftware.SymbolicLinkCreator_1.0.0.0_x64_StoreCandidate.msix` (when built with `-Store`): unsigned Store submission candidate; capability approval and release verification are still pending.
- `build-report.json`: exact package path, SHA256, staging directory, publisher, identity, and shell-test executable.
- `test-report.json`: actual results, including skipped or outstanding checks.
- `listing-assets/StoreListingIcon.png`: 300 px listing icon; package-specific tile logos are in the staging directory.
- `native-preview-light.png` / `native-preview-dark.png`: rendered layout previews for review. These are **not** submission screenshots.

The MSIX contains the native executable, runtime configuration, Explorer DLL, and logos. PowerShell/VBScript, registry files, legacy batch installers, test programs, and private certificates are excluded.

## Set the Partner Center identity

After reserving the app in Partner Center, open its **Product identity** page. Copy `packaging/StoreIdentity.example.json` to `packaging/StoreIdentity.local.json`, then replace:

- `IdentityName`: exact Package/Identity/Name.
- `Publisher`: exact Package/Identity/Publisher, including `CN=`.
- `PublisherDisplayName`: exact publisher display name.
- `DisplayName`: reserved app name to show in the app and Store.
- `Version`: four-part version such as `1.0.0.0`; keep the final component zero for Store packages.
- `StoreIdentityConfirmed`: true only after verifying those values.
- `ElevationApprovalConfirmed`: false until Microsoft confirms capability approval. This records approval; it does not grant it.

```powershell
powershell -NoProfile -STA -ExecutionPolicy Bypass -File .\tools\Build-Store.ps1 -Store
powershell -NoProfile -STA -ExecutionPolicy Bypass -File .\tools\Test-Store.ps1
```

The resulting `StoreCandidate.msix` can be used in submission/capability review. It is not an approved release. The build refuses to label an example identity as a Store candidate. Store signing and certification are separate from MakeAppx schema validation.

## Administrator startup and restricted capabilities

The executable uses `requireAdministrator`, matching the requested startup behavior. The package declares `runFullTrust` and `allowElevation`. Microsoft subjects `allowElevation` to strict approval criteria; this project cannot guarantee approval. See [Microsoft capability declarations](https://learn.microsoft.com/en-us/windows/apps/package-and-deploy/app-capability-declarations).

Suggested capability explanation (review before submitting):

> Symbolic Link Creator is a local file-management utility that creates user-requested file and directory symbolic links through the Windows CreateSymbolicLinkW API. Windows can require the symbolic-link privilege when Developer Mode is disabled. The app requests administrator access at startup so users can create these links without changing developer settings. It performs no background linking, networking, driver installation, or security-setting changes. Each link requires the user to review the source, destination, and link name and select Create link. The native Explorer commands only open the app with a destination and, for Paste symbolic link, the first copied item.

If Microsoft declines the restricted capability, the current always-elevated MSIX is not a viable Store release. Decide on a different privilege workflow or the separate signed MSI/EXE submission route; do not remove a required capability merely to bypass review. The MSI/EXE route has its own CA code-signing and hosting requirements: [Microsoft MSI/EXE requirements](https://learn.microsoft.com/en-us/windows/apps/publish/publish-your-app/msi/app-package-requirements).

## Explorer commands

`src/ShellExtension/ExplorerCommands.cpp` implements two `IExplorerCommand` COM classes, registered by the package for `Directory` and `Directory\Background`:

- **Create symbolic link here** opens the app with that folder as destination.
- **Paste symbolic link** opens it with that destination and loads the first copied file/folder.

Selected-folder destinations come from the selection. Folder-background destinations come from the Explorer folder-view site. Non-filesystem destinations and multiple selected folders are not supported. The package registers COM surrogates with STA threading; it does not call `regsvr32` or the old installer. Windows 11 may group the app's commands in a flyout. Test the actual menus after installation; direct COM tests do not prove installed Explorer integration. See [Microsoft packaged Explorer integration](https://learn.microsoft.com/en-us/windows/apps/desktop/modernize/integrate-packaged-app-with-file-explorer).

Keep the old script installation separate. If legacy menu entries are already installed, remove them using the legacy uninstaller before checking for duplicate Store commands.

## Required release verification

1. Sign a **test copy** of the MSIX using a certificate whose subject matches the package publisher and trust it on a disposable test PC/VM. Do not use the local-preview identity for Store upload. Follow [Microsoft package test guidance](https://learn.microsoft.com/en-us/windows/msix/desktop/desktop-to-uwp-debug).
2. Install and launch the package from Start. Approve UAC, then create a file link and a folder link. Verify source contents remain intact and the links resolve correctly. Test duplicate names, cancelled UAC, a standard user supplying administrator credentials, spaces/apostrophes/ampersands in paths, and Developer Mode off.
3. Run the native tests from an elevated Windows PowerShell session with `-RequireLinkCreation`. This makes unavailable symbolic-link privileges fail the test rather than recording a skip.
4. Test both commands on a selected folder and inside a folder background. Confirm the correct destination, first-item clipboard behavior, UAC cancellation, and no PowerShell window. Test install/update/uninstall registration cleanup. If needed, sign out and back in so Explorer reloads package registrations.
5. Test light/dark changes, keyboard navigation, high DPI, resizing, long paths/errors, and launch on supported Windows versions. The first build targets x64 Windows 10 2004+ and Windows 11; it does not include native ARM64 or x86 packages. Administrator startup is incompatible with an S-mode-only environment.
6. Run [Windows App Certification Kit](https://learn.microsoft.com/en-us/windows/uwp/debug-test-perf/windows-app-certification-kit) on the installed, signed candidate and resolve failures. MakeAppx success is not a WACK pass.
7. Capture real installed-app desktop screenshots at **1366 x 768 or larger**, using sample paths without personal information. Include light mode, dark mode, and the Explorer menu. The generated 724 x 770 previews are too small for Store desktop listings. See [Microsoft screenshot requirements](https://learn.microsoft.com/en-us/windows/apps/publish/publish-your-app/screenshots-and-images).

## Listing and privacy

`store/listing.en-us.json` contains draft copy, features, search terms, and release notes. Confirm its app name and provide support/privacy URLs. It discloses administrator startup and does not advertise hard links or unsupported platforms.

`store/privacy-policy.html` is a factual draft for this native build. Replace its publisher/contact placeholders, review it, remove the draft notice, and host it at a public HTTPS URL. No policy has been published by this build. No account credentials or certificates should be committed.

Finish pricing/availability, age ratings, property declarations, support contact, privacy URL, screenshots, restricted-capability justification, and certification notes in Partner Center. Review the completed submission before publishing.

## Certification notes draft

- Native .NET Framework 4.8 WPF desktop utility; no app account, network service, analytics, external download, PowerShell, or VBScript runtime required.
- Administrator startup is intentional and declared through allowElevation; see the capability explanation above.
- Create links using a disposable local source file/folder and a separate writable destination. Keep the source in place.
- Explorer commands are installed through the MSIX manifest; no separate installer is required.
- Start-menu destination defaults to Documents, not the protected package installation folder.
- This is a symbolic-link utility, not a hard-link tool. It never replaces an existing destination item.

## Current evidence and outstanding work

MakeAppx packaging and native UI/COM checks pass. Elevated native tests now pass for file and folder symbolic links, duplicate-name rejection, and protection of dangling links. The earlier non-elevated run correctly reported the Windows privilege restriction. Successful installed-package activation, UAC startup, actual Explorer invocation/background resolution, update/uninstall behavior, and WACK are not yet verified. The real Store identity and reserved app name are configured. Hosted support/privacy URLs, submission screenshots, and Microsoft elevation approval remain outstanding. Read `test-report.json` for the latest run; do not mark these checks complete based on the existence of an MSIX.

## Configured reservation

Public Product identity values are recorded in `store/product-identity.json`. `packaging/StoreIdentity.local.json` contains the active build configuration and is ignored by Git. To reproduce the reservation configuration on a fresh checkout, copy the corresponding name/publisher/display values from the identity record into a copy of the example configuration. Leave `ElevationApprovalConfirmed` false until Microsoft has actually approved it.
