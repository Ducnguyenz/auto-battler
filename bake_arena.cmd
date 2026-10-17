@echo off
REM ============================================================
REM  Bake toan bo TileMapLayer cua arena thanh 1 anh + scene runtime.
REM  -> luc chay game khong nap TileSet/atlas, chi 1 Sprite2D.
REM  Chay lai moi khi sua map (them/bot tile) roi F5.
REM ============================================================
setlocal
cd /d "%~dp0"

set GODOT="D:\scoop\apps\godot\current\godot.console.exe"

echo === 1/2 Bake arena -> anh + scene runtime ===
%GODOT% --headless --path godot --script res://tools/bake_arena.gd
if errorlevel 1 (
  echo.
  echo *** BAKE LOI - xem thong bao phia tren ***
  pause
  exit /b 1
)

echo.
echo === 2/2 Import anh moi ===
%GODOT% --headless --path godot --import

echo.
echo Done. Mo godot/project.godot roi F5.
pause
