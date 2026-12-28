@echo off
rem KarasuWorld - launch the shrine test map (procedural tiles + pixel fox).
rem   run_shrine_map.bat        -> play
rem   run_shrine_map.bat edit   -> open in editor
setlocal
chcp 65001 >nul

set "ROOT=%~dp0"
if "%ROOT:~-1%"=="\" set "ROOT=%ROOT:~0,-1%"
set "GODOT=%~dp0..\godot\Godot_v4.7.2-stable_win64_console.exe"

if not exist "%GODOT%" (
  echo [ERROR] Godot console exe not found:
  echo         %GODOT%
  pause
  exit /b 1
)

if /i "%1"=="edit" goto edit

echo [1/2] importing project (builds global_script_class_cache)...
"%GODOT%" --headless --import --path "%ROOT%"

echo [2/2] launching: res://scenes/shrine_map_test.tscn
"%GODOT%" --path "%ROOT%" "res://scenes/shrine_map_test.tscn"
goto done

:edit
echo Opening in editor: res://scenes/shrine_map_test.tscn
"%GODOT%" -e --path "%ROOT%" "res://scenes/shrine_map_test.tscn"

:done
echo.
echo Exit code: %errorlevel%
pause