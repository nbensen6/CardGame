@echo off
REM Put the saved tools\blender\ai\frog.blend into the game.
set "BLENDER=G:\Blender\Blender Foundation\Blender 4.1\blender.exe"
set "GODOT=G:\Godot\Godot_v4.7.1-stable_win64_console.exe"
set "ROOT=%~dp0..\.."
"%BLENDER%" --background "%~dp0ai\frog.blend" --python "%~dp0ai\export_frog.py" -- "%ROOT%\game\assets\3d\cast\frog_ai.glb" || exit /b 1
"%GODOT%" --headless --path "%ROOT%\game" --import >nul 2>&1
echo.
echo Frog exported. Run the game to see it.
