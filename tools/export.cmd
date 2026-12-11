@echo off
REM Build a copy of the game to send to a friend (Nick, 2026-12-10: "make it
REM easy for me to export a new version to play with a friend").
REM
REM     tools\export.cmd        (double-click it, or run it in a terminal)
REM
REM Makes builds\TitanSlayers-<stamp>.zip. Send that zip; your friend unzips
REM it and double-clicks TitanSlayers.exe. Both of you must run the same zip:
REM the host turns away a different build (game\net\build.gd).
REM
REM It exports what is ON DISK in game\, including anything not committed,
REM and updates the online room server (tools\deploy_server.cmd) to match.
REM
REM No export templates needed: Godot writes the game as TitanSlayers.pck, and
REM Godot's own runtime, renamed TitanSlayers.exe, runs the .pck of the same
REM name sitting next to it.
setlocal
set "ROOT=%~dp0.."
set "GAME=%ROOT%\game"
set "GODOT=G:\Godot\Godot_v4.7.1-stable_win64_console.exe"
set "RUNTIME=G:\Godot\Godot_v4.7.1-stable_win64.exe"

for /f %%d in ('powershell -NoProfile -Command "Get-Date -Format yyyy-MM-dd.HHmm"') do set "DATE=%%d"
for /f %%h in ('git -C "%ROOT%" rev-parse --short HEAD') do set "HASH=%%h"
set "DIRTY="
for /f %%s in ('git -C "%ROOT%" status --porcelain -- game') do set "DIRTY=-local"
set "STAMP=%DATE%-%HASH%%DIRTY%"
set "NAME=TitanSlayers-%STAMP%"
set "OUT=%ROOT%\builds\%NAME%"
set "ZIP=%ROOT%\builds\%NAME%.zip"

echo Building %NAME%
if not exist "%OUT%" mkdir "%OUT%"
<nul set /p "=%STAMP%" > "%GAME%\build.txt"
echo   importing assets...
"%GODOT%" --headless --path "%GAME%" --import >nul 2>&1
echo   packing the game (a minute or two)...
"%GODOT%" --headless --path "%GAME%" --export-pack "Windows" "%OUT%\TitanSlayers.pck" >nul 2>&1
del "%GAME%\build.txt" 2>nul
if not exist "%OUT%\TitanSlayers.pck" (
  echo The pack was not written. Open the project in Godot to see the error.
  if not defined NO_PAUSE pause
  exit /b 1
)
copy /y "%RUNTIME%" "%OUT%\TitanSlayers.exe" >nul
copy /y "%~dp0export_readme.txt" "%OUT%\How to play.txt" >nul
>> "%OUT%\How to play.txt" echo.
>> "%OUT%\How to play.txt" echo Build: %STAMP%

echo   zipping...
if exist "%ZIP%" del "%ZIP%"
"%SystemRoot%\System32\tar.exe" -a -c -f "%ZIP%" -C "%OUT%" TitanSlayers.exe TitanSlayers.pck "How to play.txt"
REM The online room server must run the same commit as the zip, or it turns
REM the zip away. When flyctl is set up, bring it up to date too.
set "FLY=%USERPROFILE%\.fly\bin\flyctl.exe"
if exist "%FLY%" (
  echo   updating the online server to match ^(a minute or two^)...
  call "%~dp0deploy_server.cmd" nopause >"%ROOT%\builds\deploy_server.log" 2>&1
  if errorlevel 1 (echo   the server update failed: see builds\deploy_server.log) else (echo   online server updated.)
)
REM Then offer this build to every copy out there (game\net\updater.gd).
if exist "%FLY%" (
  echo   publishing it as the update ^(uploads the game file, a few minutes^)...
  call "%~dp0publish_update.cmd" "%OUT%" "%STAMP%" >"%ROOT%\builds\publish_update.log" 2>&1
  if errorlevel 1 (echo   publishing failed: see builds\publish_update.log) else (echo   published: every copy will offer to update.)
)
echo.
echo Done: builds\%NAME%.zip
echo Send it to your friend (Google Drive, Dropbox or WeTransfer handle files this size).
if not defined NO_PAUSE (
  explorer.exe /select,"%ZIP%"
  pause
)
