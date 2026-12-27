param([string]$Godot=$env:GODOT)
$ErrorActionPreference='Stop'
if(!$Godot){$Godot='godot.exe'}
$Godot=(Get-Command $Godot -ErrorAction Stop).Source
$source=Split-Path $PSScriptRoot
$qa=Join-Path ([IO.Path]::GetTempPath()) ('Atelier-Daisy-'+[guid]::NewGuid().ToString('N'))
Write-Host "Daisy scratch project: $qa"
New-Item -ItemType Directory "$qa/examples/Daisy" | Out-Null
foreach($folder in 'addons','samples','tests'){
    Copy-Item (Join-Path $source $folder) $qa -Recurse
}
Rename-Item "$qa/tests/.gdignore" '.gdignore.scratch'
# Game panel builds from a saved root Figure. Keep both generated scenes
# out of the source tree, even when running from an installed example.
@"
[gd_scene format=3]

[node name="Figure" type="Node2D"]
metadata/atelier_group = true

[node name="Skeleton2D" type="Skeleton2D" parent="."]
"@ | Set-Content "$qa/Blank.tscn" -Encoding ASCII
$config=Get-Content "$source/project.godot" -Encoding UTF8 -Raw
function Set-DaisyMainScene([string]$scene){
    $updated=$config -replace '(?m)^run/main_scene=.*$',('run/main_scene="res://'+$scene+'"')
    [IO.File]::WriteAllText("$qa/project.godot",$updated)
}
function Test-DaisyStage([string]$name,[int]$minimum,[string[]]$flags){
    $log=Join-Path $qa "$name.log"
    & $Godot --headless --language en --path $qa @flags 2>&1 | ForEach-Object {"$_"} | Set-Content $log -Encoding UTF8
    $code=$LASTEXITCODE
    $output=Get-Content $log
    $output | Select-String 'PASS|ERROR|WARNING|Daisy peak'
    if($code -ne 0 -or ($output -match '^\s*(SCRIPT ERROR|WARNING|ERROR|FAIL)') -or @($output -match '^PASS').Count -lt $minimum){
        throw "Failed $name. Check $log"
    }
}
. (Join-Path $PSScriptRoot 'AtelierQAProfile.ps1')
$qaProfile = Enter-AtelierQAProfile
try {
Set-DaisyMainScene 'Blank.tscn'
Test-DaisyStage Import 0 @('--import')
Test-DaisyStage Author 4 @('--editor','res://Blank.tscn','--quit-after','650','--','--workshop','--daisy-check')
Copy-Item "$source/examples/Daisy/playground.gd","$source/examples/Daisy/playground.gd.uid","$source/examples/Daisy/Playground.tscn" "$qa/examples/Daisy"
Set-DaisyMainScene 'examples/Daisy/Playground.tscn'
Test-DaisyStage Reopen 1 @('--editor','res://examples/Daisy/Studio.tscn','--quit-after','650','--','--workshop','--daisy-check')
Test-DaisyStage Main 0 @('--fixed-fps','60','--quit-after','90')
Test-DaisyStage Runtime 3 @('--fixed-fps','60','--script','res://tests/godot/daisy_runtime.gd','--quit-after','100')

Copy-Item "$source/examples/Daisy/Pair.tscn" "$qa/examples/Daisy"
Set-DaisyMainScene 'examples/Daisy/Pair.tscn'
$linked = @("$qa/examples/Daisy/Actor.tscn","$qa/examples/Daisy/Pair.tscn")
$before = (Get-FileHash $linked).Hash
$editor = @('--editor','res://examples/Daisy/Studio.tscn','--quit-after','650','--','--workshop','--daisy-check')
$track = @('--fixed-fps','60','--script','res://tests/godot/daisy_runtime.gd','--quit-after','100','--','--pair')
Test-DaisyStage PairMain 0 @('--fixed-fps','60','--quit-after','130')
Test-DaisyStage Before 1 $track
Test-DaisyStage Revise 2 ($editor + '--revise')
Test-DaisyStage Verify 2 ($editor + '--revised')
Test-DaisyStage After 1 ($track + '--revised')
Test-DaisyStage RevisedMain 0 @('--fixed-fps','60','--quit-after','130')
if (Compare-Object $before (Get-FileHash $linked).Hash) { throw 'Actor or Pair changed during Studio revision' }
Write-Host 'PASS Actor and Pair unchanged across Studio revision'
} finally {
    Restore-AtelierQAProfile $qaProfile
}
