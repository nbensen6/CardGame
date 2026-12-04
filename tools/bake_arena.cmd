@echo off
REM Write a fight's hand-editable arena scene (see design\guide\arenas.md).
REM
REM     tools\bake_arena.cmd                 -> the Cinder Jackal
REM     tools\bake_arena.cmd bog_leech       -> any other beast
REM
REM Always refreshes game\arenas\<beast>_ghost.scn, the frozen copy of the
REM fight you arrange around. Creates game\arenas\<beast>.tscn only if it is
REM missing, so re-baking never touches what you placed.
setlocal
set "BEAST=%~1"
if "%BEAST%"=="" set "BEAST=cinder_jackal"
call "%~dp0shot.cmd" out=%TEMP%\bake_arena_%BEAST%.png state=3d beast=%BEAST% bake_arena
