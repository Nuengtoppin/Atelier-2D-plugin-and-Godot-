[CmdletBinding()]
param(
  [string]$Godot=$env:GODOT,
  [string]$ProjectDir=(Join-Path $PSScriptRoot '..'),
  [string]$ScratchDir,
  [ValidateSet("en","ru")][string]$Language="en",
  [switch]$InPlaceTestCopy,
  [switch]$SkipPerf,
  [switch]$SkipPython
)
$ErrorActionPreference='Stop'
$ProjectDir=(Resolve-Path -LiteralPath $ProjectDir).Path
foreach($required in 'project.godot','Workshop.tscn','tests/godot/atelier_dev_harness.gd'){
  if(!(Test-Path -LiteralPath (Join-Path $ProjectDir $required))){throw 'Pass the Atelier prototype/demo project, not an ordinary recipient game.'}
}
# Safe default: leave the original project and its editor state untouched.
if(!$InPlaceTestCopy){
  if(!$ScratchDir){$ScratchDir=Join-Path ([IO.Path]::GetTempPath()) ('Atelier-Checks-'+[Guid]::NewGuid().ToString('N'))}
  $ScratchDir=[IO.Path]::GetFullPath($ScratchDir)
  if(Test-Path -LiteralPath $ScratchDir){throw 'ScratchDir must not exist.'}
  if($ScratchDir.StartsWith($ProjectDir.TrimEnd('\')+'\',[StringComparison]::OrdinalIgnoreCase)){throw 'ScratchDir must be outside the source project.'}
  New-Item -ItemType Directory -Path $ScratchDir|Out-Null
  Get-ChildItem -LiteralPath $ProjectDir -Force|Where-Object {$_.Name -notin @('.git','.godot','dist','Documentation','docs','tools') -and $_.Name -ne '__pycache__'}|ForEach-Object {Copy-Item -LiteralPath $_.FullName -Destination $ScratchDir -Recurse}
  # Only the disposable project indexes fixtures in the Godot FileSystem.
  $ignore=Join-Path $ScratchDir 'tests\.gdignore'
  if(Test-Path -LiteralPath $ignore){
    Move-Item -LiteralPath $ignore -Destination (Join-Path $ScratchDir 'tests\.gdignore.scratch')
  }
  $ProjectDir=$ScratchDir
}
# Generate the synthetic XML import fixture only in a test copy.
$fixtureRoot=Join-Path $ProjectDir 'tests\animate'
if(!(Test-Path -LiteralPath (Join-Path $fixtureRoot 'MoleTest.fla'))){
  $fixturePython=Get-Command python -ErrorAction Stop
  & $fixturePython.Source -B (Join-Path $fixtureRoot 'mole_fixture.py')
  if($LASTEXITCODE -ne 0){throw 'Mole fixture generation failed'}
}
Write-Host "Disposable QA project: $ProjectDir"
if(!$Godot){$Godot='godot.exe'}
$Godot=(Get-Command $Godot -ErrorAction Stop).Source
$logDir=Join-Path $ProjectDir 'tests\proof\qa07'
New-Item -ItemType Directory -Path $logDir -Force | Out-Null
$results=[System.Collections.Generic.List[object]]::new()
. (Join-Path $PSScriptRoot 'AtelierQAProfile.ps1')
$qaProfile = Enter-AtelierQAProfile
try {
function Check([string]$Name,[string[]]$Arguments,[int]$Minimum=1,[int]$ExpectedSkips=0){
  $file=Join-Path $logDir ($Name+'.log')
  # The editor writes test scenes/fixtures to tests/proof/; run this on a test copy.
  # On Windows the console wrapper can wait on inherited pipes after Inkscape
  # and the actual engine have exited. Wait for the engine and read its log.
  $engine=$Godot -replace '_console\.exe$','.exe'
  if($Name -eq 'RasterSVG' -and $env:OS -eq 'Windows_NT' -and $engine -ne $Godot -and (Test-Path -LiteralPath $engine)){
    $options=@('--headless','--resolution','1920x1080','--language',$Language,'--path',('"'+$ProjectDir+'"'),'--log-file',('"'+$file+'"'))+$Arguments
    $process=Start-Process -FilePath $engine -ArgumentList $options -WindowStyle Hidden -PassThru
    if(!$process.WaitForExit(120000)){throw 'Timed out waiting for the SVG raster check.'}
    $code=$process.ExitCode
  } else {
    # Windows PowerShell 5 treats native stderr as a terminating error under Stop.
    # Capture the complete suite and let the existing error/exit/PASS checks decide.
    $savedPreference=$ErrorActionPreference
    try {
      $ErrorActionPreference='Continue'
      & $Godot --headless --resolution 1920x1080 --language $Language --path $ProjectDir @Arguments 2>&1 | ForEach-Object {"$_"} | Set-Content -LiteralPath $file -Encoding UTF8
      $code=$LASTEXITCODE
    } finally {$ErrorActionPreference=$savedPreference}
  }
  $lines=Get-Content -LiteralPath $file
  $pass=@($lines|Where-Object {$_ -match '\bPASS\b'}).Count
  $skip=@($lines|Where-Object {$_ -match '\bSKIP\b'}).Count
  $bad=@($lines|Where-Object {$_ -match '^\s*(?:SCRIPT ERROR|ERROR|WARNING|FAIL|Unicode parsing error|Assertion failed)\b'})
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
  Check $Name @('--script',('res://tests/godot/'+$Script),'--quit-after',"$Frames") $Minimum
}
# Complete initial import before an editor callback tries to access the scene.
Check 'WarmImport' @('--import') 0
if(!$results[0].OK){throw 'Initial editor import failed; see WarmImport.log'}
Runtime 'ShippedAssets' 'shipped_assets.gd' 2 300
Editor 'Localization' '--localization-check' 3 600 0 'res://examples/Mole/Studio.tscn' $false
Editor 'Core' '--workshop-check' 16
Editor 'Drawing' '--workshop-drawing' 10
Editor 'Polish' '--workshop-polish' 12 650 0
Editor 'Input' '--tie-input-check' 25
Editor 'Effects' '--effects-check' 14
Editor 'RigWorkflow' '--rig-workflow-check' 4 850 0 'res://examples/Look/Studio.tscn' $false
Editor 'RigBindings' '--rig-workflow-check' 9 1650 0 'res://Workshop.tscn' $false
Editor 'Rig' '--rig-selection-check' 2 650 0 'res://Workshop.tscn' $false
Editor 'Group' '--group-keys-check' 9
Runtime 'GroupRuntime' 'group_keys_runtime_check.gd' 1
Editor 'Shared' '--shared-parameter-check' 13 650 0 'res://Workshop.tscn' $false
Runtime 'SharedRuntime' 'shared_parameter_runtime_check.gd' 3
Editor 'FigureXY' '--figure-xy-check' 6 820 0 'res://examples/ParameterStudio.tscn' $false
Check 'FigureXYReopen' @('--editor','res://tests/proof/FigureXY.tscn','--quit-after','820','--','--figure-xy-check','--reopen') 2
Runtime 'FigureXYRuntime' 'figure_xy_runtime.gd' 2
Editor 'Look' '--figure-xy-check' 2 820 0 'res://examples/Look/Studio.tscn' $false
Runtime 'LookRuntime' 'look_runtime.gd' 2
Runtime 'SproutRuntime' 'sprout_runtime_check.gd' 3 240
Editor 'Publish' '--publish-check' 4 1100 0 'res://examples/Look/Studio.tscn' $false
Runtime 'PublishRuntime' 'publish_runtime.gd' 6
Editor 'PoseCorrection' '--pose-correction-check' 8 760 0 'res://examples/Look/Studio.tscn' $false
Editor 'PoseCorrectionReopen' '--pose-correction-check' 1 540 0 'res://tests/proof/PoseCorrections.tscn' $false
Runtime 'PoseCorrectionRuntime' 'pose_correction_runtime.gd' 6 180
Runtime 'ButlerPoseEffects' 'butler_pose_effects_runtime.gd' 6 900
Runtime 'ViewState' 'view_state_check.gd' 4 150
Editor 'Keyforms' '--keyforms-check' 9 1100 0 'res://examples/Look/Studio.tscn' $false
Editor 'KeyformsReopen' '--keyforms-check' 1 650 0 'res://tests/proof/Keyforms.tscn' $false
Runtime 'KeyformsRuntime' 'keyforms_runtime.gd' 6
Editor 'TurnVariants' '--turn-variants-check' 1 1100 0 'res://examples/Keyforms/Studio.tscn' $false
Runtime 'TurnVariantsRuntime' 'turn_variants_runtime.gd' 2
Editor 'KeyformsRig' '--keyforms-check' 1 820 0 'res://examples/Daisy/Studio.tscn' $false
Editor 'KeyformsSurface' '--keyforms-check' 1 650 0 'res://examples/Studies/GlobeXY.tscn' $false
Check 'KeyformsPlayground' @('--script','res://tests/godot/keyforms_runtime.gd','--quit-after','180','--','--example') 5
Editor 'MotionExit' '--motion-exit-check' 9 1100 0 'res://examples/Look/Studio.tscn' $false
Editor 'ClipLibrary' '--clip-library-check' 6 850 0 'res://examples/Look/Studio.tscn' $false
Runtime 'ClipLibraryRuntime' 'clip_library_runtime.gd' 2
Editor 'AuthoringWorkspace' '--authoring-workspace-check' 6 1100 0 'res://examples/Look/Studio.tscn' $false
Runtime 'AuthoringRuntime' 'authoring_runtime.gd' 1
Editor 'CanvasDock' '--canvas-dock-check' 7 1100 0 'res://examples/Look/Studio.tscn' $false
Check 'CanvasDockReopen' @('--editor','res://examples/Look/Studio.tscn','--quit-after','820','--','--canvas-dock-check','--reopen') 1
Check 'CanvasDockMixed' @('--editor','res://examples/Look/Studio.tscn','--quit-after','2000','--','--canvas-dock-check','--mixed-cards') 5
Check 'CanvasDockMixedReopen' @('--editor','res://examples/Look/Studio.tscn','--quit-after','820','--','--canvas-dock-check','--mixed-cards-reopen') 1
Editor 'XYMulti' '--xy-multi-check' 5 650 0 'res://examples/ParameterStudio.tscn' $false
# Preserve project metadata for this second editor process.
Check 'XYMultiReopen' @('--editor','res://examples/ParameterStudio.tscn','--quit-after','650','--','--xy-multi-check','--reopen') 1
Editor 'XYPin' '--xy-pin-check' 5 650 0 'res://examples/ParameterStudio.tscn' $false
# Preserve project metadata for this second editor process.
Check 'XYPinReopen' @('--editor','res://examples/ParameterStudio.tscn','--quit-after','650','--','--xy-pin-check','--reopen') 1
Editor 'ParameterRanges' '--parameter-ranges-check' 6 650 0 'res://examples/ParameterStudio.tscn' $false
Runtime 'ParameterRangesRuntime' 'parameter_ranges_runtime.gd' 3
Editor 'Links' '--links-check' 6
Runtime 'LinksRuntime' 'links_runtime_check.gd' 1
Editor 'Contact' '--contact-check' 11 650 0 'res://Workshop.tscn' $false
Runtime 'ContactRuntime' 'contact_runtime_check.gd' 2
Editor 'Mesh' '--mesh-cage-check' 15
Runtime 'MeshRuntime' 'mesh_cage_runtime_check.gd' 6
Editor 'MeshAnchor' '--mesh-anchor-check' 7
Runtime 'MeshAnchorRuntime' 'mesh_anchor_runtime_check.gd' 1
Editor 'Import' '--import06-check' 5
Runtime 'EditableSVG' 'svg_compound_check.gd' 35
Runtime 'RasterSVG' 'svg_raster_check.gd' 4
Editor 'OpenArtwork' '--artwork-entry-check' 3 900 0 'res://examples/Willow/Studio.tscn' $false
Editor 'OpenFile' '--open-file-check' 8 1500
Editor 'AddFile' '--add-file-check' 7 1200 0 'res://Workshop.tscn' $false
Editor 'LayerOpacity' '--layer-opacity-check' 5 1200 0 'res://Workshop.tscn' $false
Runtime 'BlockALayerTypes' 'block_a_layer_type_check.gd' 4 10
Runtime 'BlockARegionFill' 'block_a_region_fill_check.gd' 5 10
Editor 'Animate' '--animate-bridge-check' 3
Runtime 'AnimateRuntime' 'animate_bridge_check.gd' 2
Editor 'Tie' '--tie-workflow-integrated' 34 2500
Runtime 'CombinedRuntime' 'combined_runtime_check.gd' 2
Runtime 'TieRuntime' 'tie_workflow_integrated_runtime.gd' 11
# The fully integrated tie has already accepted the revised source. Supply an older
# pre-reimport rigged fixture for the separate positive-update regression instead.
$beforeReimport=Get-ChildItem -LiteralPath (Join-Path $ProjectDir 'tests\proof') -Filter 'TieIntegrated_Run_*.tscn' | Where-Object {Select-String -LiteralPath $_.FullName -SimpleMatch '"file": "res://samples/tie.svg"' -Quiet} | Sort-Object Name | Select-Object -First 1
if(!$beforeReimport){throw 'Missing a pre-reimport rigged fixture (source samples/tie.svg)'}
Editor 'ImportRigged' '--import06-check' 1 800 0 ('res://tests/proof/'+$beforeReimport.Name)
if(!$SkipPerf){
  Runtime 'Perf' 'perf_probe.gd' 2 3000
  Runtime 'FullPerf' 'perf_full_tie_probe.gd' 1 3000
  Runtime 'Seams' 'perf_seams_check.gd' 2 3000
}
Editor 'Overlap07' '--overlap-check' 6 800
Editor 'Artist07' '--artist-ux-check' 8 900
Editor 'Combined07' '--combined07-check' 3 1200
Editor 'Selection08' '--selection08-check' 6 650 0 'res://examples/Sleeve/SleeveStudio07.tscn'
Editor 'Sleeve07' '--sleeve07-check' 13 1200 0 'res://Workshop.tscn' $false
Runtime 'SleeveRuntime07' 'sleeve07_runtime_check.gd' 4 1000
Editor 'Edit09' '--edit09-check' 10 1400 0 'res://examples/Sleeve/SleeveStudio07.tscn' $false
Editor 'Edit10Rig' '--edit10-rig-check' 8 1400 0 'res://Workshop.tscn' $false
Editor 'RevisionEffectsRig' '--revision-b-check' 16 1400 0 'res://Workshop.tscn' $false
Runtime 'WarpLinksB2' 'warp_links_b2_runtime.gd' 1
Editor 'BezierWarp' '--bezier-warp-check' 15 1500 0 'res://Workshop.tscn' $false
Runtime 'BezierWarpRuntime' 'bezier_warp_runtime.gd' 4
Editor 'WholePath' '--whole-path-check' 9 1600 0 'res://examples/Willow/Studio.tscn' $false
Runtime 'WholePathRuntime' 'whole_path_runtime.gd' 4 600
Editor 'TemperatureB2' '--temperature-b2-check' 2 1400 0 'res://Workshop.tscn' $false
Runtime 'TemperatureB2Runtime' 'temperature_b2_runtime.gd' 4 600
Editor 'RevisionMotionReport' '--revision-c-motion-report-check' 5 1200 0 'res://examples/Look/Studio.tscn' $false
Editor 'BehaviorPresetEditor' '--behavior-preset-editor-check' 2 1400 0 'res://examples/Look/Studio.tscn' $false
Runtime 'BehaviorPresetRuntime' 'behavior_preset_runtime_check.gd' 10 1200
Editor 'TimelineFinish' '--timeline-finish-check' 4 1400 0 'res://examples/Look/Studio.tscn' $false
Runtime 'TimelineFinishRuntime' 'timeline_finish_runtime_check.gd' 2 300
Editor 'TimelineMultiTrack' '--timeline-multi-track-check' 1 1400 0 'res://examples/Look/Studio.tscn' $false
Editor 'TimelineGroupClipboard' '--timeline-group-clipboard-check' 4 1400 0 'res://examples/Look/Studio.tscn' $false
Runtime 'TimelineGroupClipboardRuntime' 'timeline_group_clipboard_runtime_check.gd' 1 300
Editor 'XYAutoKey' '--xy-auto-key-editor-check' 1 1200 0 'res://examples/Look/Studio.tscn' $false
Editor 'RevisionImportReport' '--revision-c-import-report-check' 5 1400 0 'res://Workshop.tscn' $false
Runtime 'RevisionMixedImportRuntime' 'revision_c_import_runtime_check.gd' 1 300
Editor 'RevisionWorkspace' '--revision-qa-workspace-check' 3 1200 0 'res://Workshop.tscn' $false
Editor 'ButlerCanvas' '--butler-canvas-check' 7 1200
Editor 'EditInput' '--edit-input-check' 13 1500 0 'res://Workshop.tscn' $false
Editor 'CanvasNavigation' '--canvas-navigation-check' 5 1200 0 'res://Workshop.tscn' $false
Editor 'RulerMode' '--ruler-mode-check' 10 1000 0 'res://Workshop.tscn' $false
Check 'RulerPins' @('--editor','res://examples/Look/Studio.tscn','--quit-after','1000','--','--ruler-mode-check','--ruler-pin-case') 3
Editor 'WindowGestures' '--window-gesture-check' 17 1900 0 'res://Workshop.tscn' $false
Editor 'WindowManual' '--window-parameter-check' 3 900 0 'res://examples/Studies/Petals.tscn' $false
Editor 'WindowBone' '--window-parameter-check' 3 900 0 'res://examples/Studies/Keys.tscn' $false
Editor 'WindowShared' '--window-parameter-check' 2 900 0 'res://examples/ParameterStudio.tscn' $false
Editor 'WindowMesh' '--window-mesh-check' 6 1100 0 'res://examples/Daisy/Studio.tscn' $false
Editor 'WorkspaceActions' '--workspace-actions-check' 18 3400 0 'res://Workshop.tscn' $false
Editor 'WindowArtist' '--atelier-window-artist-check' 11 1700 0 'res://Workshop.tscn' $false
Editor 'WindowArtistReopen' '--atelier-window-artist-check' 1 800 0 'res://tests/proof/WindowArtist.tscn' $false
Runtime 'WindowArtistRuntime' 'window_artist_runtime.gd' 2 900
Editor 'DrawingHierarchy' '--drawing-hierarchy-check' 6 1200 0 'res://Workshop.tscn' $false
Check 'DrawingPrefs' @('--editor','res://Workshop.tscn','--quit-after','650','--','--drawing-hierarchy-check','--reopen') 1
Editor 'CommonTools' '--common-tools-check' 13 2000 0 'res://Workshop.tscn' $false
Editor 'Pencil' '--pencil-check' 7 1200 0 'res://Workshop.tscn' $false
Runtime 'PencilRuntime' 'pencil_runtime.gd' 1
Editor 'CurveUX' '--curve-ux-check' 8 1000 0 'res://Workshop.tscn' $false
Runtime 'CurveUXRuntime' 'curve_ux_runtime.gd' 3
Editor 'Edit11Curves' '--edit11-curve-check' 7 1400 0 'res://Workshop.tscn'
Editor 'DeformUX' '--deform-ux-check' 5 930 0 'res://Workshop.tscn' $false
Runtime 'DeformUXRuntime' 'deform_ux_runtime.gd' 2
Editor 'Edit12Deform' '--edit12-deform-check' 6 1400 0 'res://Workshop.tscn'
Editor 'Edit13Links' '--edit13-links-check' 14 1400 0 'res://Workshop.tscn'
Editor 'Edit14Surface' '--edit14-surface-check' 15 1400 0 'res://Workshop.tscn'
Runtime 'SeamSurfaceRuntime' 'seam_surface_runtime.gd' 3
Editor 'SurfaceXYFill' '--surface-xy-fill-check' 3 350 0 'res://Workshop.tscn' $false
Runtime 'SurfaceXYFillRuntime' 'surface_xy_fill_runtime.gd' 1
Editor 'Edit14Globe' '--edit14-globe-check' 2 1400 0 'res://examples/Studies/GlobeXY.tscn'
Editor 'Edit15Keys' '--edit15-keys-check' 6 1600 0 'res://Workshop.tscn'
Runtime 'Edit15Runtime' 'edit15_keys_runtime_check.gd' 4
Editor 'Edit16Motion' '--edit16-motion-check' 8 1800 0 'res://Workshop.tscn'
Runtime 'Edit16Runtime' 'edit16_motion_runtime_check.gd' 4
Editor 'Edit17Library' '--edit17-library-check' 9 1800 0 'res://Workshop.tscn' $false
Editor 'RotationUX' '--rotation-ux-check' 6 920 0 'res://examples/Look/Studio.tscn' $false
Editor 'Edit18Polish' '--edit18-polish-check' 7 1100 0 'res://examples/Sleeve/SleeveStudio07.tscn' $false
Editor 'Edit19Layout' '--edit19-layout-check' 9 1400 0 'res://examples/Sleeve/SleeveStudio07.tscn' $false
Editor 'Edit19Activation' '--edit19-activation-check' 5 1400 0 'res://examples/Sleeve/SleeveStudio07.tscn' $false
Editor 'Edit20Palette' '--edit20-palette-check' 7 1800 0 'res://examples/Sleeve/SleeveStudio07.tscn' $false
Editor 'Native2DIsolation' '--native-2d-isolation-check' 4 1500 0 'res://examples/Sleeve/SleeveStudio07.tscn' $false
Editor 'Edit21Inspector' '--edit21-inspector-check' 5 1800 0 'res://examples/Sleeve/SleeveStudio07.tscn' $false
Editor 'LayerStack' '--layer-stack-check' 21 2000 0 'res://Workshop.tscn' $false
Editor 'BlockAFocus' '--block-a-focus-check' 4 1200 0 'res://Workshop.tscn' $false
Editor 'BlockASelection' '--block-a-selection-check' 5 1800 0 'res://Workshop.tscn' $false
Editor 'BlockADrawingTarget' '--block-a-drawing-target-check' 4 1200 0 'res://Workshop.tscn' $false
Editor 'ArtistRegion' '--artist-region-check' 4 3000 0 'res://Workshop.tscn' $false
Editor 'DrawOrderGroup' '--layer-draw-order-demo-check' 5 2000 0 'res://Workshop.tscn' $false
Editor 'LayerRig' '--layer-rig-check' 5 2000 0 'res://examples/Sleeve/SleeveTemplate07.tscn' $false
Runtime 'LayerRigRuntime' 'layer_rig_runtime_check.gd' 3
Editor 'Edit22Library' '--edit22-library-check' 5 1800 0 'res://examples/Sleeve/SleeveStudio07.tscn' $false
Runtime 'Edit22Runtime' 'edit22_library_runtime_check.gd' 3 1000
Editor 'Edit23SceneLifecycle' '--edit23-scene-lifecycle-check' 3 1800 0 'res://examples/Sleeve/SleeveStudio07.tscn' $false
Editor 'Edit23Linked' '--edit23-linked-check' 3 1800 0 'res://examples/Sleeve/SleeveStudio07.tscn' $false
Editor 'Edit23Reopen' '--edit23-linked-reopen-check' 3 1800 0 'res://tests/proof/_library23_host.tscn' $false
Runtime 'Edit23Runtime' 'edit23_linked_runtime_check.gd' 3 1000
Runtime 'Stability' 'stability_check.gd' 10
Runtime 'ActorTracks' 'actor_tracks_check.gd' 5
Runtime 'GameRuntime' 'game_runtime_check.gd' 3
Runtime 'StudioRuntime' 'animate_studio_check.gd' 2
Runtime 'PoseRuntime' 'atelier_pose_runtime_check.gd' 1
Runtime 'AnimateFrames' 'animate_frames_check.gd' 3
Runtime 'AnimateTemplates' 'animate_templates_check.gd' 5
Editor 'StabilityEditor' '--stability-editor-check' 3 800 0 'res://examples/Mole/Studio.tscn' $false
Editor 'C01' '--c01-editor-check' 8 1100
Editor 'C02' '--c02-editor-check' 12 1100
Runtime 'LineStyle' 'line_style_runtime.gd' 12
Runtime 'ProfileArcCache' 'profile_arc_cache_check.gd' 2 900
Runtime 'RenderSegmentCache' 'render_segment_cache_check.gd' 5 900
Runtime 'WarpSubdivision' 'warp_subdivision_check.gd' 2 900
Runtime 'LineHandles' 'line_handle_projection_check.gd' 2 900
Runtime 'FringeMesh' 'fringe_mesh_check.gd' 3 900
Editor 'C03' '--c03-editor-check' 11 1100 0 'res://examples/Sprout/Travel.tscn' $false
Runtime 'C03Runtime' 'c03_runtime_check.gd' 4
Editor 'C04Materials' '--c04-material-check' 3 1400 0 'res://Workshop.tscn' $false
Editor 'AtelierGizmos' '--atelier-gizmos-check' 10 1500 0 'res://examples/Sleeve/SleeveStudio07.tscn' $false
Editor 'Q02' '--q02-editor-check' 8 1500
Editor 'Q02Reopen' '--q02-editor-check' 1 1500 0 'res://tests/proof/Q02Aurora.tscn'
Runtime 'Q02Runtime' 'q02_runtime_check.gd' 1 400
Editor 'Q05' '--q05-editor-check' 6 1500 0 'res://Workshop.tscn'
Editor 'Q05Reopen' '--q05-editor-check' 2 900 0 'res://tests/proof/Q05Willow.tscn' $false
Runtime 'Q05Runtime' 'q05_runtime_check.gd' 3 400
Editor 'Q07Ribbon' '--q07-editor-check' 9 1500
Editor 'Q07Reopen' '--q07-editor-check' 3 1500 0 'res://tests/proof/Q07Ribbon.tscn'
Runtime 'Q07Runtime' 'q07_runtime_check.gd' 2 400
Runtime 'Q08Boundary' 'q08_boundary_check.gd' 5 400
Runtime 'FreeRope' 'free_rope_check.gd' 3 1500
Editor 'Q09Wave' '--q09-editor-check' 5 1300 0 'res://Workshop.tscn' $false
Editor 'Q09Reopen' '--q09-editor-check' 2 850 0 'res://tests/proof/Q09Wave.tscn' $false
Runtime 'Q09Actors' 'q09_runtime_check.gd' 2
Editor 'Q09Source' '--q09-editor-check' 1 800 0 'res://examples/Wave/Figure.tscn' $false
Runtime 'Q09Pair' 'q09_pair_runtime.gd' 2 400
Editor 'Q12Document' '--q12-editor-check' 3 1200 0 'res://Workshop.tscn' $false
Editor 'Q12Reopen' '--q12-editor-check' 1 800 0 'res://tests/proof/Q12Document.tscn' $false
Runtime 'Q12Runtime' 'q12_runtime_check.gd' 1
Editor 'Q12Library' '--q12-library-check' 2 1500 0 'res://Workshop.tscn' $false
Runtime 'Q12LibraryReopen' 'q12_library_runtime.gd' 1
Editor 'C06Svg' '--c06-svg-check' 4 1000
Editor 'GradientFalloff' '--gradient-falloff-check' 8 1800 0 'res://Workshop.tscn' $false
Editor 'LiveInk' '--live-ink-check' 4 1100 0 'res://Workshop.tscn' $false
Editor 'LiveReopen' '--live-reopen-check' 5 1000 0 'res://examples/Willow/Studio.tscn' $false
Runtime 'Willow' 'live_ink_runtime.gd' 5
$results | Format-Table -AutoSize
$results | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $logDir 'Summary.json') -Encoding UTF8
$passes=($results|Measure-Object -Property Pass -Sum).Sum
$skips=($results|Measure-Object -Property Skip -Sum).Sum
Write-Host "Godot: $passes PASS and $skips SKIP; logs: $logDir"
if(!$SkipPython){
  $python=Get-Command python -ErrorAction SilentlyContinue
  if($python -and (Test-Path -LiteralPath (Join-Path $ProjectDir 'tests\animate\test_xfl_static.py'))){
    Push-Location (Join-Path $ProjectDir 'tests\animate')
    try {$savedPreference=$ErrorActionPreference; $ErrorActionPreference='Continue'; & $python.Source -B -m unittest -v test_xfl_static.py 2>&1 | ForEach-Object {"$_"} | Set-Content -LiteralPath (Join-Path $logDir 'Python.log') -Encoding UTF8; $pyCode=$LASTEXITCODE} finally {$ErrorActionPreference=$savedPreference; Pop-Location}
    if($pyCode -ne 0){throw 'Python bridge tests failed — see Python.log'}
    Write-Host 'PASS Python bridge tests (see Python.log)'
  } else {Write-Host 'SKIP Python bridge tests (optional Python executable or tests missing)'}
}
if($results|Where-Object {!$_.OK}){throw 'One or more Godot suites failed — see Summary.json and suite logs.'}
} finally {
    Restore-AtelierQAProfile $qaProfile
}
