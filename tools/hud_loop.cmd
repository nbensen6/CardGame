@echo off
REM The HUD against its mockup, one pass (design\progress\hud-glass.md).
REM
REM     tools\hud_loop.cmd 03        -> design\files\renders\hud\03\
REM
REM 1. Edge, headless, draws the mockup's bare stage (hud-mockups.html?bare=A&e=1).
REM 2. The game, off screen, takes the same first-turn frame.
REM 3. hud_compare.gd writes side.png and regions.png there, and prints a
REM    rough difference per region.
REM Every path is quoted: the repo lives under "Co Op Game", and an unquoted
REM out= split at the first space and wrote a file called G:\Co.
setlocal
set "PASS=%~1"
if "%PASS%"=="" set "PASS=latest"
for %%I in ("%~dp0..") do set "ROOT=%%~fI"
set "OUT=%ROOT%\design\files\renders\hud\%PASS%"
if not exist "%OUT%" mkdir "%OUT%"
set "EDGE=C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe"
set "PROF=%TEMP%\hud_loop_edge"
set "PAGE=file:///%ROOT:\=/%/design/concepts/hud/hud-mockups.html?bare=A&e=1"
"%EDGE%" --headless=new --disable-gpu --hide-scrollbars --allow-file-access-from-files --user-data-dir="%PROF%" --window-size=1280,720 --virtual-time-budget=3000 "--screenshot=%OUT%\mock.png" "%PAGE%"
call "%~dp0shot.cmd" "out=%OUT%\game.png" state=3d beast=cinder_jackal
"G:\Godot\Godot_v4.7.1-stable_win64_console.exe" --headless --path "%ROOT%\game" --script res://tools/hud_compare.gd -- "mock=%OUT%\mock.png" "game=%OUT%\game.png" "out=%OUT%"
