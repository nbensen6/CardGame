@echo off
REM Put the online room server on fly.io (game\net\online.gd, room_server.gd).
REM
REM     tools\deploy_server.cmd      (double-click it, or run it in a terminal)
REM
REM Run it whenever the game's rules change, alongside tools\export.cmd: the
REM server only lets in copies of the game made from the same commit.
REM
REM Needs flyctl, signed in once with "flyctl auth login". The app itself is
REM named in tools\server\fly.toml.
REM
REM STAGE_ONLY=1 builds the folder fly.io is sent and stops there (for testing).
setlocal
if /i "%~1"=="nopause" set "NO_PAUSE=1"
set "ROOT=%~dp0.."
set "GAME=%ROOT%\game"
set "STAGE=%ROOT%\builds\server-stage"
set "FLY=flyctl"
where flyctl >nul 2>&1 || set "FLY=%USERPROFILE%\.fly\bin\flyctl.exe"

for /f %%d in ('powershell -NoProfile -Command "Get-Date -Format yyyy-MM-dd.HHmm"') do set "DATE=%%d"
for /f %%h in ('git -C "%ROOT%" rev-parse --short HEAD') do set "HASH=%%h"
set "DIRTY="
for /f %%s in ('git -C "%ROOT%" status --porcelain -- game') do set "DIRTY=-local"
set "STAMP=%DATE%-%HASH%%DIRTY%"

echo Staging the room server, build %STAMP%
if exist "%STAGE%" rmdir /s /q "%STAGE%"
mkdir "%STAGE%\game"
copy /y "%~dp0server\Dockerfile" "%STAGE%\" >nul
copy /y "%~dp0server\fly.toml" "%STAGE%\" >nul
for %%f in (Caddyfile start.sh publish.sh) do copy /y "%~dp0server\%%f" "%STAGE%\" >nul
copy /y "%~dp0server\project.godot" "%STAGE%\game\" >nul
REM Rules, sessions, networking and the card/beast data. Nothing that draws.
for %%f in (core session net data) do (
  robocopy "%GAME%\%%f" "%STAGE%\game\%%f" /e /xf *.import /njh /njs /nfl /ndl >nul
)
REM The host reads Dev.hand; the server gets a stand-in without the drawing code.
mkdir "%STAGE%\game\ui"
copy /y "%~dp0server\dev.gd" "%STAGE%\game\ui\" >nul
<nul set /p "=%STAMP%" > "%STAGE%\game\build.txt"
if defined STAGE_ONLY (
  echo Staged in builds\server-stage
  exit /b 0
)

echo Sending it to fly.io (builds there; a minute or two)...
pushd "%STAGE%"
"%FLY%" deploy --remote-only --ha=false
set "RC=%ERRORLEVEL%"
popd
if not "%RC%"=="0" (
  echo.
  echo The deploy failed. If it says you are not signed in, run: flyctl auth login
  if not defined NO_PAUSE pause
  exit /b 1
)
echo.
echo Done: the room server is running build %STAMP%.
echo Make a matching copy of the game with tools\export.cmd.
if not defined NO_PAUSE pause
