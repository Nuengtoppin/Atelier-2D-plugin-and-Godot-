@echo off
setlocal
if not defined GODOT set "GODOT=godot.exe"
start "" "%GODOT%" --editor --path "%~dp0." res://proof/TieIntegrated_Run_6987185.tscn -- --workshop
