@echo off
setlocal
call "%~1\Common7\Tools\VsDevCmd.bat" -arch=x64 -host_arch=x64 >nul
if errorlevel 1 exit /b 1
cl /nologo /std:c++17 /EHsc /MT /W4 /O2 /GS /guard:cf /LD /DUNICODE /D_UNICODE /Fo"%~3\ExplorerCommands.obj" "%~2\ExplorerCommands.cpp" /link /DEF:"%~2\ExplorerCommands.def" /OUT:"%~3\LinkStudio.ShellExtension.dll" /IMPLIB:"%~3\LinkStudio.ShellExtension.lib" /DYNAMICBASE /NXCOMPAT /guard:cf shell32.lib shlwapi.lib ole32.lib uuid.lib
if errorlevel 1 exit /b 1
cl /nologo /std:c++17 /EHsc /MT /W4 /O2 /GS /guard:cf /DUNICODE /D_UNICODE /Fo"%~3\ExplorerCommands.Tests.obj" "%~2\ExplorerCommands.Tests.cpp" /Fe"%~3\ShellExtension.Tests.exe" /link /DYNAMICBASE /NXCOMPAT /guard:cf shell32.lib ole32.lib uuid.lib
exit /b %errorlevel%
