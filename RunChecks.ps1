[CmdletBinding()]
param(
  [string]$Godot=$env:GODOT,
  [string]$ProjectDir=$PSScriptRoot,
  [string]$ScratchDir,
  [switch]$InPlaceTestCopy,
  [switch]$SkipPerf,
  [switch]$SkipPython
)
$ErrorActionPreference='Stop'
$ProjectDir=(Resolve-Path -LiteralPath $ProjectDir).Path
foreach($required in 'project.godot','Workshop.tscn','atelier_dev_harness.gd'){
  if(!(Test-Path -LiteralPath (Join-Path $ProjectDir $required))){throw 'Pass the Atelier prototype/demo project, not an ordinary recipient game.'}
}
# Safe default: leave the original project and its editor state untouched.
if(!$InPlaceTestCopy){
  if(!$ScratchDir){$ScratchDir=Join-Path ([IO.Path]::GetTempPath()) ('Atelier-Checks-'+[Guid]::NewGuid().ToString('N'))}
  $ScratchDir=[IO.Path]::GetFullPath($ScratchDir)
  if(Test-Path -LiteralPath $ScratchDir){throw 'ScratchDir must not exist.'}
  if($ScratchDir.StartsWith($ProjectDir.TrimEnd('\')+'\',[StringComparison]::OrdinalIgnoreCase)){throw 'ScratchDir must be outside the source project.'}
  New-Item -ItemType Directory -Path $ScratchDir|Out-Null
  Get-ChildItem -LiteralPath $ProjectDir -Force|Where-Object {$_.Name -notin @('.git','.godot') -and $_.Name -ne '__pycache__'}|ForEach-Object {Copy-Item -LiteralPath $_.FullName -Destination $ScratchDir -Recurse}
  $ProjectDir=$ScratchDir
}
Write-Host "Disposable QA project: $ProjectDir"
if(!$Godot){$Godot='godot.exe'}
$Godot=(Get-Command $Godot -ErrorAction Stop).Source
$logDir=Join-Path $ProjectDir 'proof\qa07'
New-Item -ItemType Directory -Path $logDir -Force | Out-Null
$results=[System.Collections.Generic.List[object]]::new()
function Check([string]$Name,[string[]]$Arguments,[int]$Minimum=1,[int]$ExpectedSkips=0){
  $file=Join-Path $logDir ($Name+'.log')
  # The editor writes test scenes/fixtures to proof/; run this on a test copy.
  & $Godot --headless --path $ProjectDir @Arguments 2>&1 | ForEach-Object {"$_"} | Set-Content -LiteralPath $file -Encoding UTF8
  $code=$LASTEXITCODE
  $lines=Get-Content -LiteralPath $file
  $pass=@($lines|Where-Object {$_ -match '\bPASS\b'}).Count
  $skip=@($lines|Where-Object {$_ -match '\bSKIP\b'}).Count
  $bad=@($lines|Where-Object {$_ -match '^\s*(?:SCRIPT ERROR|ERROR|WARNING|FAIL)\b'})
  $ok=$code -eq 0 -and $pass -ge $Minimum -and $skip -eq $ExpectedSkips -and !$bad
  $results.Add([pscustomobject]@{Suite=$Name;Pass=$pass;Skip=$skip;Exit=$code;Issues=$bad.Count;OK=$ok})
  if(!$ok){Write-Host "FAIL $Name — $pass PASS, $skip SKIP, exit $code; see $file" -ForegroundColor Red; $bad|Select-Object -First 4|Write-Host}
  else{Write-Host "PASS $Name — $pass PASS, $skip SKIP"}
}
# Retain a warm asset cache but do not inherit selected dock/scene layout from another suite.
# Only two generated editor-state files are moved within this disposable project.
function ResetLayout([string]$Name){
  $editorDir=Join-Path $ProjectDir '.godot\editor'
  if(!(Test-Path -LiteralPath $editorDir)){return}
  $cache=(Resolve-Path -LiteralPath $editorDir).Path
  $expected=[IO.Path]::GetFullPath($editorDir)
  if($cache -ne $expected){throw 'Unexpected disposable editor cache path.'}
  $stamp=[Guid]::NewGuid().ToString('N')
  $backup=Join-Path $logDir ('layout-state\'+$Name+'-'+$stamp)
  New-Item -ItemType Directory -Path $backup -Force|Out-Null
  foreach($name in 'editor_layout.cfg','project_metadata.cfg'){
    $file=Join-Path $cache $name
    if(Test-Path -LiteralPath $file){Move-Item -LiteralPath $file -Destination (Join-Path $backup $name)}
  }
}
function Editor([string]$Name,[string]$Flag,[int]$Minimum,[int]$Frames=650,[int]$Skips=0,[string]$Scene='res://Workshop.tscn',[bool]$Workshop=$true){
  ResetLayout $Name
  $flags=@($Flag)
  if($Workshop){$flags=@('--workshop',$Flag)}
  Check $Name (@('--editor',$Scene,'--quit-after',"$Frames",'--')+$flags) $Minimum $Skips
}
function Runtime([string]$Name,[string]$Script,[int]$Minimum,[int]$Frames=1000){
  Check $Name @('--script',('res://'+$Script),'--quit-after',"$Frames") $Minimum
}
# Complete initial import before an editor callback tries to access the scene.
Check 'WarmImport' @('--editor','res://Workshop.tscn','--quit-after','300') 0
if(!$results[0].OK){throw 'Initial editor import failed; see WarmImport.log'}
Editor 'Core' '--workshop-check' 16
Editor 'Drawing' '--workshop-drawing' 10
Editor 'Polish' '--workshop-polish' 11 650 1
Editor 'Input' '--tie-input-check' 25
Editor 'Effects' '--effects-check' 13
Editor 'Rig' '--rig-selection-check' 2 650 0 'res://Workshop.tscn' $false
Editor 'Group' '--group-keys-check' 9
Runtime 'GroupRuntime' 'group_keys_runtime_check.gd' 1
Editor 'Shared' '--shared-parameter-check' 13 650 0 'res://Workshop.tscn' $false
Runtime 'SharedRuntime' 'shared_parameter_runtime_check.gd' 3
Editor 'Links' '--links-check' 6
Runtime 'LinksRuntime' 'links_runtime_check.gd' 1
Editor 'Contact' '--contact-check' 11 650 0 'res://Workshop.tscn' $false
Runtime 'ContactRuntime' 'contact_runtime_check.gd' 2
Editor 'Mesh' '--mesh-cage-check' 5
Runtime 'MeshRuntime' 'mesh_cage_runtime_check.gd' 1
Editor 'MeshAnchor' '--mesh-anchor-check' 7
Runtime 'MeshAnchorRuntime' 'mesh_anchor_runtime_check.gd' 1
Editor 'Import' '--import06-check' 4
Editor 'Animate' '--animate-bridge-check' 3
Runtime 'AnimateRuntime' 'animate_bridge_check.gd' 2
Editor 'Tie' '--tie-workflow-integrated' 34 2500
Runtime 'CombinedRuntime' 'combined_runtime_check.gd' 2
Runtime 'TieRuntime' 'tie_workflow_integrated_runtime.gd' 11
# The fully integrated tie has already accepted the revised source. Supply an older
# pre-reimport rigged fixture for the separate positive-update regression instead.
$beforeReimport=Get-ChildItem -LiteralPath (Join-Path $ProjectDir 'proof') -Filter 'TieIntegrated_Run_*.tscn' | Where-Object {Select-String -LiteralPath $_.FullName -SimpleMatch '"file": "res://samples/tie.svg"' -Quiet} | Sort-Object Name | Select-Object -First 1
if(!$beforeReimport){throw 'Missing a pre-reimport rigged fixture (source samples/tie.svg)'}
Editor 'ImportRigged' '--import06-check' 1 800 0 ('res://proof/'+$beforeReimport.Name)
if(!$SkipPerf){
  Runtime 'Perf' 'perf_probe.gd' 2 3000
  Runtime 'FullPerf' 'perf_full_tie_probe.gd' 1 3000
  Runtime 'Seams' 'perf_seams_check.gd' 2 3000
}
Editor 'Overlap07' '--overlap-check' 6 800
Editor 'Artist07' '--artist-ux-check' 8 900
Editor 'Combined07' '--combined07-check' 3 1200
Editor 'Sleeve07' '--sleeve07-check' 13 1200 0 'res://Workshop.tscn' $false
Runtime 'SleeveRuntime07' 'sleeve07_runtime_check.gd' 4 1000
$results | Format-Table -AutoSize
$results | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $logDir 'Summary.json') -Encoding UTF8
$passes=($results|Measure-Object -Property Pass -Sum).Sum
$skips=($results|Measure-Object -Property Skip -Sum).Sum
Write-Host "Godot: $passes PASS and $skips SKIP; logs: $logDir"
if(!$SkipPython){
  $python=Get-Command python -ErrorAction SilentlyContinue
  if($python -and (Test-Path -LiteralPath (Join-Path $ProjectDir 'animate-proof\test_xfl_static.py'))){
    Push-Location (Join-Path $ProjectDir 'animate-proof')
    try {& $python.Source -B -m unittest -v test_xfl_static.py 2>&1 | ForEach-Object {"$_"} | Set-Content -LiteralPath (Join-Path $logDir 'Python.log') -Encoding UTF8; $pyCode=$LASTEXITCODE} finally {Pop-Location}
    if($pyCode -ne 0){throw 'Python bridge tests failed — see Python.log'}
    Write-Host 'PASS Python bridge tests (see Python.log)'
  } else {Write-Host 'SKIP Python bridge tests (optional Python executable or tests missing)'}
}
if($results|Where-Object {!$_.OK}){throw 'One or more Godot suites failed — see Summary.json and suite logs.'}