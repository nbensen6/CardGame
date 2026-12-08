@echo off
REM Open the frog in Blender to edit it by hand.
REM   Shape / paint: Sculpt or Texture Paint on the frog mesh.
REM   Animations:    Animation tab > Action Editor; clips are Idle, Attack, Hit,
REM                  Look, Shift, Gulp. Keep those names; the game plays them.
REM Save (Ctrl+S), close Blender, then run tools\blender\export_frog.cmd.
set "BLENDER=G:\Blender\Blender Foundation\Blender 4.1\blender.exe"
start "" "%BLENDER%" "%~dp0ai\frog.blend"
