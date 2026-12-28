@echo off
rem KarasuWorld - launch the Inari shrine night map (real assets + painted ground).
setlocal
chcp 65001 >nul

set "ROOT=%~dp0"
if "%ROOT:~-1%"=="\" set "ROOT=%ROOT:~0,-1%"
set "GODOT="
for %%F in ("%ROOT%\..\godot\Godot_v4.7.2-stable_win64_console.exe") do set "GODOT=%%~fF"
if not exist "%GODOT%" (
  echo [ERROR] Godot not found: %GODOT%
  pause
  exit /b 1
)

echo [1/2] importing project (refreshes generated ground/prop png)...
"%GODOT%" --headless --import --path "%ROOT%" >nul 2>&1

echo [2/2] launching: res://scenes/shrine_map_real.tscn
"%GODOT%" --path "%ROOT%" "res://scenes/shrine_map_real.tscn"
if errorlevel 1 pause