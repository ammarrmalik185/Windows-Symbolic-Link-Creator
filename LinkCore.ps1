function New-AppSymbolicLink {
    [CmdletBinding()]
    param([string]$Source, [string]$Destination, [string]$Name)
    if ([string]::IsNullOrWhiteSpace($Source) -or -not (Test-Path -LiteralPath $Source)) {
        throw 'Choose an existing source file or folder.'
    }
    if (-not (Test-Path -LiteralPath $Destination -PathType Container)) {
        throw 'Choose an existing destination folder.'
    }
    if ([string]::IsNullOrWhiteSpace($Name) -or $Name -in @('.', '..') -or
        $Name.IndexOfAny([IO.Path]::GetInvalidFileNameChars()) -ge 0 -or
        $Name -match '[. ]$' -or $Name -match '^(CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])(\.|$)') {
        throw 'Enter a valid link name without slashes, reserved names, or a trailing dot or space.'
    }
    $sourcePath = (Get-Item -LiteralPath $Source -Force -ErrorAction Stop).FullName
    $destinationPath = (Get-Item -LiteralPath $Destination -Force -ErrorAction Stop).FullName
    $linkPath = Join-Path $destinationPath $Name
    if (Get-Item -LiteralPath $linkPath -Force -ErrorAction SilentlyContinue) {
        throw 'An item with this name already exists. Choose a different link name.'
    }
    try {
        if (-not ('LinkStudio.NativeLinks' -as [type])) {
            Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
namespace LinkStudio {
    public static class NativeLinks {
        [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        [return: MarshalAs(UnmanagedType.U1)]
        public static extern bool CreateSymbolicLink(string link, string target, int flags);
    }
}
"@
        }
        $flags = if (Test-Path -LiteralPath $sourcePath -PathType Container) { 1 } else { 0 }
        # Flag 2 supports Developer Mode without elevation, including Windows PowerShell 5.1.
        $created = [LinkStudio.NativeLinks]::CreateSymbolicLink($linkPath, $sourcePath, ($flags -bor 2))
        $errorCode = [Runtime.InteropServices.Marshal]::GetLastWin32Error()
        if (-not $created -and $errorCode -eq 87) {
            $created = [LinkStudio.NativeLinks]::CreateSymbolicLink($linkPath, $sourcePath, $flags)
            $errorCode = [Runtime.InteropServices.Marshal]::GetLastWin32Error()
        }
        if (-not $created) { throw [ComponentModel.Win32Exception]::new($errorCode) }
    } catch {
        if ($_.Exception -is [ComponentModel.Win32Exception] -and $_.Exception.NativeErrorCode -eq 1314) {
            $exception = [InvalidOperationException]::new('Windows needs administrator access to create this link. Restart as administrator, then select Create link again.')
            $record = [Management.Automation.ErrorRecord]::new($exception, 'LinkStudio.PermissionRequired', [Management.Automation.ErrorCategory]::PermissionDenied, $linkPath)
            $PSCmdlet.ThrowTerminatingError($record)
        }
        throw "Windows could not create the symbolic link. $($_.Exception.Message)"
    }
    return $linkPath
}


function Get-ElevatedWindowCommand {
    param([string]$ScriptPath, [string]$Destination, [string]$Source, [string]$Name)
    # Quote every value as a PowerShell literal before encoding the command.
    # Paths containing quotes, dollar signs, or other shell characters stay data.
    $values = @($ScriptPath, $Destination, $Source, $Name) | ForEach-Object { "'" + $_.Replace("'", "''") + "'" }
    $command = '& ' + $values[0] + ' -Destination ' + $values[1] + ' -InitialSource ' + $values[2] + ' -InitialLinkName ' + $values[3]
    return [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($command))
}
