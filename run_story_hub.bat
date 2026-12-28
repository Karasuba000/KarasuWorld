@echo off
rem KarasuWorld - launch the main story page (chapter list, unlocks by reading order).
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

echo launching: res://scenes/story_hub.tscn
"%GODOT%" --path "%ROOT%" "res://scenes/story_hub.tscn"
if errorlevel 1 pause