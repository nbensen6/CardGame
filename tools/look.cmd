@echo off
REM One sheet of the whole fight, every camera a player sees. See tools\look.py.
REM
REM     tools\look.cmd            -> design\shots\look-now.png
REM     tools\look.cmd before     -> design\shots\look-before.png
REM     tools\look.cmd after beast=bog_leech
python "%~dp0look.py" %*
