param([string]$currentDirectory = (Get-Location).Path)
& (Join-Path $PSScriptRoot 'LinkWindow.ps1') -Destination $currentDirectory -FromClipboard
