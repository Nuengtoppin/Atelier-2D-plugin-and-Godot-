[CmdletBinding()]
param([string]$Godot=$env:GODOT, [ValidateSet("en","ru")][string]$Language="en")
$ErrorActionPreference='Stop'
Push-Location (Join-Path $PSScriptRoot '..')
try {
    python -B tools/check_layout.py
    if($LASTEXITCODE -ne 0){throw 'Invalid project layout'}
    & "$PSScriptRoot/RunChecks.ps1" -Godot $Godot -Language $Language
    & "$PSScriptRoot/CheckDaisy.ps1" -Godot $Godot
} finally {
    Pop-Location
}
