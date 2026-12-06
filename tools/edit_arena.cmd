@echo off
REM Open a fight's arena in the Godot editor, with its Ghost up to date.
REM
REM     tools\edit_arena.cmd                 -> the Cinder Jackal
REM     tools\edit_arena.cmd bog_leech       -> any other beast
REM
REM The Ghost (game\arenas\<beast>_ghost.scn) is the frozen fight the editor
REM shows around your markers: the beast, the stones, the hunters. It is only
REM a snapshot, so it went stale whenever the code or the models changed
REM (Nick, 2026-12-06: "the edit here isnt current"). This re-bakes it first
REM whenever anything it is made from is newer than it (ghost_stale.ps1).
REM Otherwise it opens straight away.
setlocal
set "BEAST=%~1"
if "%BEAST%"=="" set "BEAST=cinder_jackal"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0ghost_stale.ps1" %BEAST%
if errorlevel 1 (
  echo Re-baking the %BEAST% ghost first, about a minute...
  call "%~dp0bake_arena.cmd" %BEAST%
)
start "" "G:\Godot\Godot_v4.7.1-stable_win64.exe" --editor --path "%~dp0..\game" res://arenas/%BEAST%.tscn
