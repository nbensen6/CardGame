@echo off
title Card Lab - titan-slayer
cd /d "%~dp0"

where node >nul 2>nul
if errorlevel 1 if exist "C:\Program Files\nodejs\node.exe" set "PATH=C:\Program Files\nodejs;%PATH%"
where node >nul 2>nul
if errorlevel 1 (
  echo Node.js was not found on PATH.
  echo The Card Lab is a small Node script - install Node and run this again.
  echo.
  pause
  exit /b 1
)

rem A Card Lab left running (another window, or one Claude started) holds port
rem 5180, and then this one can't start and you keep seeing the OLD server.
rem Stop whatever is listening there first, so the shortcut always opens the
rem newest version.
for /f "tokens=5" %%p in ('netstat -ano ^| findstr /r /c:":5180 .*LISTENING"') do (
  echo Restarting the Card Lab that was already running...
  taskkill /PID %%p /F >nul 2>nul
)

echo Starting the Card Lab...
echo It rebuilds from game/data every time you refresh the page.
echo.
node serve.js --open
echo.
echo Card Lab stopped.
pause
