param([string]$currentPath = (Get-Location).Path)
& (Join-Path $PSScriptRoot 'LinkWindow.ps1') -Destination $currentPath
