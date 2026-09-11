@echo off
setlocal
set "YCOPY_ROOT=%~dp0.."

where pwsh.exe >nul 2>nul
if not errorlevel 1 (
    pwsh.exe -NoLogo -NoExit -ExecutionPolicy Bypass -File "%YCOPY_ROOT%\lib\ycopy.ps1"
) else (
    powershell.exe -NoLogo -NoExit -ExecutionPolicy Bypass -File "%YCOPY_ROOT%\lib\ycopy.ps1"
)

exit /b %errorlevel%
