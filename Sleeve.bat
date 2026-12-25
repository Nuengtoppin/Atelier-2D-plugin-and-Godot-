@echo off
setlocal
if not defined GODOT set "GODOT=godot.exe"
start "" "%GODOT%" --editor --path "%~dp0." res://proof/SleeveStudio07.tscn -- --workshop
