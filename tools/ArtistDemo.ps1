[CmdletBinding()]
param(
    [string]$Godot=$env:GODOT,
    [ValidateSet('Look','Daisy','Keyforms','Sprout','Willow','Wave')][string]$Example='Look',
    [switch]$Headless
)
$ErrorActionPreference='Stop'
if(!$Godot){$Godot='godot.exe'}
$engine=(Get-Command $Godot -CommandType Application -ErrorAction Stop).Source
$root=Split-Path $PSScriptRoot
$demo=Join-Path ([IO.Path]::GetTempPath()) ('Atelier-Artist-'+[guid]::NewGuid().ToString('N'))
$main=switch($Example){
    'Daisy'  { 'Daisy/Pair.tscn' }
    'Wave'   { 'Wave/Pair.tscn' }
    'Sprout' { 'Sprout/Studio.tscn' }
    'Willow' { 'Willow/Studio.tscn' }
    default  { "$Example/Playground.tscn" }
}
$studio=if($Example -eq 'Wave'){'res://examples/Wave/Figure.tscn'}else{"res://examples/$Example/Studio.tscn"}
$config=[IO.File]::ReadAllText((Join-Path $root 'project.godot'))
if($config -notmatch '(?m)^run/main_scene='){throw 'Missing project main scene'}
New-Item -ItemType Directory -Path $demo | Out-Null
foreach($item in 'addons','examples','samples','Workshop.tscn','LICENSE'){
    Copy-Item -LiteralPath (Join-Path $root $item) -Destination $demo -Recurse
}
[IO.File]::WriteAllText("$demo/project.godot",($config -replace '(?m)^run/main_scene=.*$',('run/main_scene="res://examples/'+$main+'"')))
Write-Host "Practice project: $demo"
Write-Host "Editor: $studio   F5: res://examples/$main"
if($Headless){
    & $engine --headless --path $demo --import
    if($LASTEXITCODE -ne 0){throw 'Practice project import failed'}
    & $engine --headless --path $demo --fixed-fps 60 --quit-after 370
    if($LASTEXITCODE -ne 0){throw 'Practice project launch failed'}
} else {
    & $engine --editor --path $demo $studio
}
