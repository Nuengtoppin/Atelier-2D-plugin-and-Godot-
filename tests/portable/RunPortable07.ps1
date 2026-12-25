[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][string]$Godot,
    [Parameter(Mandatory=$true)][string]$ScratchRoot,
    [switch]$IncludeSleeve,
    [string]$SleeveRoot = (Join-Path $PSScriptRoot '../..')
)
$ErrorActionPreference='Stop'
$root=(Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '../..')).Path
$Godot=(Resolve-Path -LiteralPath $Godot).Path
$scratch=[IO.Path]::GetFullPath($ScratchRoot)
if(Test-Path -LiteralPath $scratch){throw "Use a NEW scratch directory (nothing is overwritten): $scratch"}
if($scratch.StartsWith($root + [IO.Path]::DirectorySeparatorChar,[StringComparison]::OrdinalIgnoreCase)){
    throw 'Scratch must be outside the Atelier source project.'
}
$sourceAddon=Join-Path $root 'addons\atelier'
$editor=Join-Path $scratch 'Author'
$player=Join-Path $scratch 'Runtime'
$launch=Join-Path $scratch 'PackedLaunch'
$pack=Join-Path $scratch 'RuntimeOnly.pck'
New-Item -ItemType Directory -Path (Join-Path $editor 'addons'),(Join-Path $player 'addons\atelier'),$launch -Force | Out-Null
function Run-Godot {
    param([string]$Log,[string[]]$CommandArgs,[string[]]$Expect=@())
    & $Godot @CommandArgs *> $Log
    if($LASTEXITCODE -ne 0){throw "Godot exit $LASTEXITCODE : $Log"}
    $body=Get-Content -LiteralPath $Log -Raw
    if($body -match '(?m)^\s*(SCRIPT ERROR|ERROR|WARNING):'){throw "Error/warning in $Log"}
    foreach($part in $Expect){if(-not $body.Contains($part)){throw "Missing expected PASS in $Log : $part"}}
    Get-Content -LiteralPath $Log | Where-Object { $_ -match '^PASS ' }
}
# 1. No harness, demo scenes, sample library, test scripts or game data.
Copy-Item -LiteralPath $sourceAddon -Destination (Join-Path $editor 'addons\atelier') -Recurse
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'Badge.svg') -Destination (Join-Path $editor 'Badge.svg')
$cfg=@'
config_version=5
[application]
config/name="Atelier recipient QA"
run/main_scene="res://Empty.tscn"
config/features=PackedStringArray("4.7")
[editor_plugins]
enabled=PackedStringArray("res://addons/atelier/plugin.cfg")
[rendering]
renderer/rendering_method="gl_compatibility"
'@
$scene=@'
[gd_scene format=3]
[node name="Empty" type="Node2D"]
'@
[IO.File]::WriteAllText((Join-Path $editor 'project.godot'),$cfg)
[IO.File]::WriteAllText((Join-Path $editor 'Empty.tscn'),$scene)
Run-Godot -Log (Join-Path $editor 'InstallCheck.log') -CommandArgs @('--headless','--editor','--path',$editor,'res://Empty.tscn','--quit-after','180')
Write-Host 'PASS addon-only project startup, no development harness'
# 2. External, test-only driver simulates the same editor callbacks as the UI.
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'minimal_harness.gd') -Destination (Join-Path $editor 'atelier_dev_harness.gd')
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'editor_check.gd') -Destination (Join-Path $editor 'editor_check.gd')
Run-Godot -Log (Join-Path $editor 'AuthoringCheck.log') -CommandArgs @('--headless','--editor','--path',$editor,'res://Empty.tscn','--quit-after','700','--','--workshop','--portable-check') -Expect @('PASS portable editor: blank recipient imports','PASS portable editor: real canvas node drag','PASS portable editor: shared Warp created','PASS portable editor: real Save Scene As')
# 3. Fresh game project: only runtime folder and authored scene, without original SVG.
Copy-Item -LiteralPath (Join-Path $sourceAddon 'runtime') -Destination (Join-Path $player 'addons\atelier\runtime') -Recurse
Copy-Item -LiteralPath (Join-Path $editor 'BadgeAuthored.tscn'),(Join-Path $editor 'portable_expected.json'),(Join-Path $PSScriptRoot 'player_check.gd') -Destination $player
if($IncludeSleeve){
    $sleeve=(Resolve-Path -LiteralPath $SleeveRoot).Path
    New-Item -ItemType Directory -Path (Join-Path $player 'tests\proof') | Out-Null
    New-Item -ItemType Directory -Path (Join-Path $player 'examples\Sleeve') | Out-Null
    Copy-Item -LiteralPath (Join-Path $sleeve 'examples\Sleeve\SleeveStudio07.tscn') -Destination (Join-Path $player 'examples\Sleeve')
    Copy-Item -LiteralPath (Join-Path $sleeve 'tests\proof\Sleeve07Parity.bin') -Destination (Join-Path $player 'tests\proof')
    Copy-Item -LiteralPath (Join-Path $sleeve 'tests/godot/sleeve07_runtime_check.gd') -Destination $player
}
$playerCfg=@'
config_version=5
[application]
config/name="Atelier runtime-only recipient"
run/main_scene="res://BadgeAuthored.tscn"
config/features=PackedStringArray("4.7")
[rendering]
renderer/rendering_method="gl_compatibility"
'@
[IO.File]::WriteAllText((Join-Path $player 'project.godot'),$playerCfg)
# New project must scan script UIDs. It has no editor addon to load/enable.
Run-Godot -Log (Join-Path $player 'RuntimeImport.log') -CommandArgs @('--headless','--editor','--path',$player,'--import')
Run-Godot -Log (Join-Path $player 'GameStartup.log') -CommandArgs @('--headless','--path',$player,'--quit-after','120')
Run-Godot -Log (Join-Path $player 'GameParity.log') -CommandArgs @('--headless','--path',$player,'--script','res://player_check.gd','--quit-after','400') -Expect @('PASS portable game:')
if($IncludeSleeve){
    Run-Godot -Log (Join-Path $player 'SleeveParity.log') -CommandArgs @('--headless','--path',$player,'--script','res://sleeve07_runtime_check.gd','--quit-after','600') -Expect @('PASS S09 runtime at 0','PASS S09 runtime at 20','PASS S09 runtime at 40','PASS S10 runtime original')
}
# 4. Data-only export does not require installing a native executable template.
$include='portable_expected.json'
if($IncludeSleeve){$include+=',tests/proof/Sleeve07Parity.bin'}
$preset=@'
[preset.0]

name="PortablePack"
platform="Windows Desktop"
runnable=true
advanced_options=false
export_filter="all_resources"
include_filter="__INCLUDE__"
exclude_filter="*.log"
export_path=""
encryption_include_filters=""
encryption_exclude_filters=""
encrypt_pck=false
encrypt_directory=false
script_export_mode=2

[preset.0.options]

binary_format/architecture="x86_64"
'@
[IO.File]::WriteAllText((Join-Path $player 'export_presets.cfg'),$preset.Replace('__INCLUDE__',$include))
Run-Godot -Log (Join-Path $player 'ExportPack.log') -CommandArgs @('--headless','--path',$player,'--export-pack','PortablePack',$pack)
if(!(Test-Path -LiteralPath $pack)){throw 'PCK export did not create a file.'}
$exported=Get-Content -LiteralPath (Join-Path $player 'ExportPack.log') -Raw
if($exported -match 'res://addons/atelier/editor/|res://addons/atelier/plugin\.|res://atelier_dev_harness\.'){throw 'Editor resource unexpectedly present in player export.'}
# Run from a directory containing no Godot project or source scene; only PCK supplies resources.
Run-Godot -Log (Join-Path $launch 'PackedStart.log') -CommandArgs @('--headless','--path',$launch,'--main-pack',$pack,'--quit-after','120')
Run-Godot -Log (Join-Path $launch 'PackedBadge.log') -CommandArgs @('--headless','--path',$launch,'--main-pack',$pack,'--script','res://player_check.gd','--quit-after','400') -Expect @('PASS portable game:')
if($IncludeSleeve){
    Run-Godot -Log (Join-Path $launch 'PackedSleeve.log') -CommandArgs @('--headless','--path',$launch,'--main-pack',$pack,'--script','res://sleeve07_runtime_check.gd','--quit-after','600') -Expect @('PASS S09 runtime at 0','PASS S09 runtime at 20','PASS S09 runtime at 40','PASS S10 runtime original')
}
$hash=(Get-FileHash -LiteralPath $pack -Algorithm SHA256).Hash
$summary="PASS exported data PCK standalone from empty folder (installed Godot engine, not .exe)\nPCK: $pack\nSHA256: $hash\nBytes: $((Get-Item -LiteralPath $pack).Length)"
$summary.Replace('\n',[Environment]::NewLine) | Set-Content -LiteralPath (Join-Path $scratch 'RunSummary.txt') -Encoding UTF8
Write-Host $summary.Replace('\n',[Environment]::NewLine)
