@echo off
cd /d "%~dp0"
if "%~1"=="" (
  python commando_sound_player.py
) else (
  python commando_sound_player.py --roms "%~1"
)
if errorlevel 1 pause
