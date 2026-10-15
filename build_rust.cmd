@echo off
cd /d "%~dp0\rust"
echo === Building debug (godot/bin/debug)...
cargo build
echo.
echo === Building release (godot/bin/release)...
cargo build --release
echo.
echo === DLLs ===
dir /b ..\godot\bin\debug\*.dll ..\godot\bin\release\*.dll 2>nul
echo.
echo Done. Mo godot/project.godot roi F5.
