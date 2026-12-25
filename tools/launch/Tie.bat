@echo off
setlocal
if not defined GODOT set "GODOT=godot.exe"
start "" "%GODOT%" --editor --path "%~dp0..\.." res://examples/Tie/Tie.tscn -- --workshop
