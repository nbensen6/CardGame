@echo off
REM Put a built game on the update server, so every copy offers to update to it
REM (game\net\updater.gd). tools\export.cmd calls this; by hand:
REM
REM     tools\publish_update.cmd builds\TitanSlayers-<stamp> <stamp>
REM
REM Uploads TitanSlayers.pck under its own name, then a small description of it
REM (latest-<stamp>.json), then has the server switch "latest" over to it. In
REM that order, so nobody is ever told about a file that has not finished
REM uploading.
setlocal
set "OUT=%~1"
set "STAMP=%~2"
set "APP=titanslayers-rooms"
set "FLY=%USERPROFILE%\.fly\bin\flyctl.exe"
if "%STAMP%"=="" (
  echo usage: publish_update.cmd ^<build folder^> ^<stamp^>
  exit /b 1
)
set "PCK=%OUT%\TitanSlayers.pck"
if not exist "%PCK%" (
  echo no %PCK%
  exit /b 1
)
for %%A in ("%PCK%") do set "SIZE=%%~zA"
for /f %%h in ('powershell -NoProfile -Command "(Get-FileHash -Algorithm SHA256 -LiteralPath '%PCK%').Hash"') do set "SHA=%%h"
set "JSON=%OUT%\latest-%STAMP%.json"
> "%JSON%" echo {"stamp": "%STAMP%", "file": "files/TitanSlayers-%STAMP%.pck", "size": %SIZE%, "sha256": "%SHA%"}

echo   uploading the game file (%SIZE% bytes)...
"%FLY%" ssh sftp put "%PCK%" "/data/files/TitanSlayers-%STAMP%.pck" -a %APP%
if errorlevel 1 goto fail
"%FLY%" ssh sftp put "%JSON%" "/data/latest-%STAMP%.json" -a %APP%
if errorlevel 1 goto fail
"%FLY%" ssh console -a %APP% -C "/srv/publish.sh %STAMP%"
if errorlevel 1 goto fail
echo   published %STAMP%
exit /b 0

:fail
echo   publishing the update failed
exit /b 1
