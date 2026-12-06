@echo off
rem Play one fight straight away, skipping the menu. The desktop shortcut
rem "Test Jackal Fight" runs this.
rem   tools\test_fight.cmd                 the Cinder Jackal
rem   tools\test_fight.cmd bog_leech       any other beast
rem
rem game\override.cfg (the screenshot harness's no-focus window) is moved
rem aside while the game STARTS, or it ignores the keyboard. Godot reads it only
rem at startup, so it goes back a few seconds later: the game keeps focus and
rem sound, and the agents' captures stay on the second screen while you play
rem (Nick, 2026-12-06: "why do you need my game to close to check it?").
setlocal
set "BEAST=%~1"
if "%BEAST%"=="" set "BEAST=cinder_jackal"
set "GAME=%~dp0..\game"
rem G:\Godot is the copy Windows shows to everyone. The AppData one only
rem exists inside the Claude app (its installs land in a private AppData).
set "GODOT=G:\Godot\Godot_v4.7.1-stable_win64.exe"
if not exist "%GODOT%" set "GODOT=%LOCALAPPDATA%\Programs\Godot\Godot_v4.7.1-stable_win64.exe"
if not exist "%GODOT%" (
  echo Godot not found at %GODOT%
  pause
  exit /b 1
)
if exist "%GAME%\override.cfg" ren "%GAME%\override.cfg" override.cfg.off
start "" "%GODOT%" --path "%GAME%" -- fight=%BEAST%
rem Long enough for the game to have read its settings.
timeout /t 6 /nobreak >nul
if exist "%GAME%\override.cfg.off" (
  if exist "%GAME%\override.cfg" del "%GAME%\override.cfg.off"
  if exist "%GAME%\override.cfg.off" ren "%GAME%\override.cfg.off" override.cfg
)
