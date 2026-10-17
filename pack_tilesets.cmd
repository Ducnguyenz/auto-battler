@echo off
REM ============================================================
REM  Pack tileset: giu lai CHI tile dang dung cua map, ghep thanh
REM  1 atlas nho -> giam VRAM, giam draw call.
REM  Chay lai moi khi sua map (them/bot tile) roi F5.
REM ============================================================
setlocal
cd /d "%~dp0"

set GODOT="D:\scoop\apps\godot\current\godot.console.exe"

echo === 1/2 Pack tileset (cat tile dung, ghep atlas) ===
%GODOT% --headless --path godot --script res://tools/pack_tilesets.gd
if errorlevel 1 (
  echo.
  echo *** PACK LOI - xem thong bao phia tren ***
  pause
  exit /b 1
)

echo.
echo === 2/2 Import file moi (de Godot nap atlas vua tao) ===
%GODOT% --headless --path godot --import

echo.
echo Done. Mo godot/project.godot roi F5 (main scene = arena_packed.tscn).
pause
