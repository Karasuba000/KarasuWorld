@echo off
rem KarasuWorld - static check for the exploration framework scripts.
rem v2: uses res:// paths (Godot does not accept an absolute OS path for --script)
rem     and dumps the full output into explore_check.log.
setlocal enabledelayedexpansion
chcp 65001 >nul

set "ROOT=%~dp0"
if "%ROOT:~-1%"=="\" set "ROOT=%ROOT:~0,-1%"
set "GODOT=%~dp0..\godot\Godot_v4.7.2-stable_win64_console.exe"
set "LOG=%~dp0explore_check.log"

if not exist "%GODOT%" (
  echo [ERROR] Godot console exe not found:
  echo         %GODOT%
  pause
  exit /b 1
)

echo KarasuWorld exploration check > "%LOG%"
echo. >> "%LOG%"

echo ==== godot version ==== >> "%LOG%"
"%GODOT%" --version >> "%LOG%" 2>&1
echo. >> "%LOG%"

echo ==== project scan ==== >> "%LOG%"
"%GODOT%" --headless --import --path "%ROOT%" >> "%LOG%" 2>&1
echo EXITCODE=!errorlevel! >> "%LOG%"
echo. >> "%LOG%"

echo ==== per-file parse check ==== >> "%LOG%"
for %%F in (
  explore_input
  explore_actor
  explore_camera
  explore_scene
  explore_test
  interactable
  interact_probe
  touch_pad
) do (
  echo ---- %%F.gd >> "%LOG%"
  if exist "%ROOT%\scripts\%%F.gd" (
    "%GODOT%" --headless --path "%ROOT%" --check-only --script "res://scripts/%%F.gd" >> "%LOG%" 2>&1
    echo EXITCODE=!errorlevel! >> "%LOG%"
  ) else (
    echo MISSING FILE >> "%LOG%"
  )
  echo. >> "%LOG%"
)

echo Done. Log written to: %LOG%
echo.
type "%LOG%"
pause