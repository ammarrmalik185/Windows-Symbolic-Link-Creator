Option Explicit
Dim appShell, environmentShell, fso, scriptPath, ps1Path, destination, powershellPath, arguments
Set appShell = CreateObject("Shell.Application")
Set environmentShell = CreateObject("WScript.Shell")
Set fso = CreateObject("Scripting.FileSystemObject")
scriptPath = fso.GetParentFolderName(WScript.ScriptFullName)
ps1Path = scriptPath & "\Directory.ps1"
destination = scriptPath
If WScript.Arguments.Count > 0 Then destination = WScript.Arguments(0)
powershellPath = environmentShell.ExpandEnvironmentStrings("%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe")
arguments = "-NoProfile -STA -ExecutionPolicy Bypass -File """ & ps1Path & """ """ & destination & """"
' Request elevation before opening the app; hide the PowerShell console.
' Cancelling the Windows approval prompt simply cancels startup.
On Error Resume Next
appShell.ShellExecute powershellPath, arguments, scriptPath, "runas", 0
If Err.Number <> 0 Then WScript.Quit 1
