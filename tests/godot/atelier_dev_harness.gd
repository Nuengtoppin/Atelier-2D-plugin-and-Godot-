@tool
extends RefCounted
## Optional project-local development harness. Do not copy into an artist's
## recipient project. Normal EditorPlugin never imports this as a dependency.
const Art=preload("res://addons/atelier/runtime/art.gd")
const LegacyCanvas = preload("legacy_canvas_fixture.gd")
const CHECKS={
	"--window-parameter-check":"res://tests/godot/window_parameter_check.gd",
	"--window-mesh-check":"res://tests/godot/window_mesh_check.gd",
	"--workspace-actions-check":"res://tests/godot/workspace_actions_check.gd",
	"--atelier-window-artist-check":"res://tests/godot/window_artist_check.gd",
	"--atelier-profile-check":"res://tests/godot/profile_editor.gd",
	"--atelier-play-check":"res://tests/godot/play_shortcuts_check.gd",
	"--native-2d-isolation-check":"res://tests/godot/native_2d_isolation_check.gd",
	"--pose-correction-check":"res://tests/godot/pose_correction_check.gd",
	"--butler-input-bench-check":"res://tests/godot/butler_input_bench.gd",
	"--butler-canvas-check":"res://tests/godot/butler_canvas_check.gd",
	"--whole-path-check":"res://tests/godot/whole_path_check.gd",
	"--artwork-entry-check":"res://tests/godot/artwork_entry_check.gd",
	"--q09-editor-check":"res://tests/godot/q09_editor_check.gd",
	"--q12-library-check":"res://tests/godot/q12_library_check.gd",
	"--q12-editor-check":"res://tests/godot/q12_editor_check.gd",
	"--q02-editor-check":"res://tests/godot/q02_editor_check.gd",
	"--q05-editor-check":"res://tests/godot/q05_editor_check.gd",
	"--q07-editor-check":"res://tests/godot/q07_editor_check.gd",
	"--c01-editor-check":"res://tests/godot/c01_editor_check.gd",
	"--c02-editor-check":"res://tests/godot/c02_editor_check.gd",
	"--c03-editor-check":"res://tests/godot/c03_editor_check.gd",
	"--c04-material-check":"res://tests/godot/c04_material_check.gd",
	"--c03-travel-bench-check":"res://tests/godot/c03_travel_bench.gd",
	"--live-ink-check":"res://tests/godot/live_ink_check.gd",
	"--c06-svg-check":"res://tests/godot/c06_svg_check.gd",
	"--gradient-falloff-check":"res://tests/godot/gradient_falloff_check.gd",
	"--live-reopen-check":"res://tests/godot/live_reopen_check.gd",
	"--common-tools-check":"res://tests/godot/common_tools_check.gd",
	"--pencil-check":"res://tests/godot/pencil_check.gd",
	"--timeline-group-clipboard-check":"res://tests/godot/timeline_group_clipboard_check.gd",
	"--behavior-preset-editor-check":"res://tests/godot/behavior_preset_editor_check.gd",
	"--timeline-finish-check":"res://tests/godot/timeline_finish_check.gd",
	"--timeline-multi-track-check":"res://tests/godot/timeline_multi_track_check.gd",
	"--xy-auto-key-editor-check":"res://tests/godot/xy_auto_key_editor_check.gd",
	"--temperature-b2-check":"res://tests/godot/temperature_b2_check.gd",
	"--revision-c-import-report-check":"res://tests/godot/revision_c_import_report_check.gd",
	"--revision-b-check":"res://tests/godot/revision_b_check.gd",
	"--bezier-warp-check":"res://tests/godot/bezier_warp_check.gd",
	"--surface-xy-fill-check":"res://tests/godot/surface_xy_fill_check.gd",
	"--revision-c-motion-report-check":"res://tests/godot/revision_c_motion_report_check.gd",
	"--revision-qa-workspace-check":"res://tests/godot/revision_qa_workspace_check.gd",
	"--deform-ux-check":"res://tests/godot/deform_ux_check.gd",
	"--rig-workflow-check":"res://tests/godot/rig_workflow_check.gd",
	"--window-gesture-check":"res://tests/godot/window_gesture_check.gd",
	"--edit-input-check":"res://tests/godot/edit_input_check.gd",
	"--canvas-navigation-check":"res://tests/godot/canvas_navigation_check.gd",
	"--ruler-mode-check":"res://tests/godot/ruler_mode_check.gd",
	"--drawing-hierarchy-check":"res://tests/godot/drawing_hierarchy_check.gd",
	"--curve-ux-check":"res://tests/godot/curve_ux_check.gd",
	"--rotation-ux-check":"res://tests/godot/rotation_ux_check.gd",
	"--turn-variants-check":"res://tests/godot/turn_variants_check.gd",
	"--publish-check":"res://tests/godot/publish_check.gd",
	"--clip-library-check":"res://tests/godot/clip_library_check.gd",
	"--keyforms-check":"res://tests/godot/keyforms_check.gd",
	"--motion-exit-check":"res://tests/godot/motion_exit_check.gd",
	"--authoring-workspace-check":"res://tests/godot/authoring_workspace_check.gd",
	"--canvas-dock-check":"res://tests/godot/canvas_dock_check.gd",
	"--layer-opacity-check":"res://tests/godot/layer_opacity_check.gd",
	"--add-file-check":"res://tests/godot/add_file_check.gd",
	"--open-file-check":"res://tests/godot/open_file_check.gd",
	"--daisy-check":"res://tests/godot/daisy_check.gd",
	"--figure-xy-check":"res://tests/godot/figure_xy_check.gd",
	"--xy-multi-check":"res://tests/godot/xy_multi_check.gd",
	"--xy-pin-check":"res://tests/godot/xy_pin_check.gd",
	"--layer-rig-check":"res://tests/godot/layer_rig_check.gd",
	"--layer-draw-order-demo-check":"res://tests/godot/layer_draw_order_demo_check.gd",
	"--layer-stack-check":"res://tests/godot/layer_stack_check.gd",
	"--block-a-focus-check":"res://tests/godot/block_a_focus_check.gd",
	"--block-a-selection-check":"res://tests/godot/block_a_selection_check.gd",
	"--block-a-drawing-target-check":"res://tests/godot/block_a_drawing_target_check.gd",
	"--artist-region-check":"res://tests/godot/artist_region_check.gd",
	"--localization-check":"res://tests/godot/localization_check.gd",
	"--stability-editor-check":"res://tests/godot/stability_editor_check.gd",
	"--layout-review-check":"res://tests/godot/workspace_review.gd",
	"--game-panel-check":"res://tests/godot/game_panel_check.gd",
	"--frames-editor-check":"res://tests/godot/animate_frames_editor_check.gd",
	"--edit23-scene-lifecycle-check": "res://tests/godot/edit23_scene_lifecycle_check.gd",
	"--animate-bridge-check": "res://tests/godot/animate_bridge_editor_check.gd",
	"--contact-check": "res://tests/godot/contact_check.gd",
	"--import06-check": "res://tests/godot/import06_check.gd",
	"--tie-workflow-integrated": "res://tests/godot/tie_workflow_integrated_check.gd",
	"--links-check": "res://tests/godot/links_check.gd",
	"--effects-check": "res://tests/godot/effect_context_check.gd",
	"--parameter-ranges-check":"res://tests/godot/parameter_ranges_check.gd",
	"--shared-parameter-check": "res://tests/godot/shared_parameter_check.gd",
	"--rig-selection-check": "res://tests/godot/rig_selection_check.gd",
	"--group-keys-check": "res://tests/godot/group_keys_check.gd",
	"--mesh-anchor-check": "res://tests/godot/mesh_anchor_check.gd",
	"--mesh-cage-check": "res://tests/godot/mesh_cage_check.gd",
	"--tie-input-check": "res://tests/godot/tie_input_check.gd",
	"--workshop-drawing": "res://tests/godot/workshop_drawing_check.gd",
	"--workshop-polish": "res://tests/godot/workshop_polish_check.gd",
	"--workshop-check": "res://tests/godot/workshop_check.gd",
	"--motors-check": "res://tests/godot/motors_check.gd",
	"--curve-check": "res://tests/godot/curve_check.gd",
	"--xy-check": "res://tests/godot/xy_check.gd",
	"--sheet-check": "res://tests/godot/sheet_check.gd",
	"--bake-editor": "res://tests/godot/bake_editor_check.gd",
	"--surface-check": "res://tests/godot/surface_check.gd",
	"--join-check": "res://tests/godot/joins_check.gd",
	"--clips-check": "res://tests/godot/clips_check.gd",
	"--channels-check": "res://tests/godot/channels_check.gd",
	"--demo20": "res://tests/godot/demo20_check.gd",
	"--source-test": "res://tests/godot/source_check.gd",
	"--pin-test": "res://tests/godot/pin_check.gd",
	"--warp-test": "res://tests/godot/warp_check.gd",
	"--pick-test": "res://tests/godot/pick_check.gd",
	"--symbol-test": "res://tests/godot/symbol_check.gd",
	"--workspace-test": "res://tests/godot/workspace_check.gd",
	"--sleeve07-check": "res://tests/godot/sleeve07_check.gd",
	"--overlap-check": "res://tests/godot/overlap_check.gd",
	"--artist-ux-check": "res://tests/godot/artist_ux_check.gd",
	"--combined07-check": "res://tests/godot/combined07_check.gd",
	"--edit09-check": "res://tests/godot/edit09_check.gd",
	"--edit10-rig-check": "res://tests/godot/edit10_rig_check.gd",
	"--edit11-curve-check": "res://tests/godot/edit11_curve_check.gd",
	"--edit12-deform-check": "res://tests/godot/edit12_deform_check.gd",
	"--edit13-links-check": "res://tests/godot/edit13_links_check.gd",
	"--edit14-surface-check": "res://tests/godot/edit14_surface_check.gd",
	"--edit14-globe-check": "res://tests/godot/edit14_globe_check.gd",
	"--edit15-keys-check": "res://tests/godot/edit15_keys_check.gd",
	"--edit16-motion-check": "res://tests/godot/edit16_motion_check.gd",
	"--edit17-library-check": "res://tests/godot/edit17_library_check.gd",
	"--edit18-polish-check": "res://tests/godot/edit18_polish_check.gd",
	"--edit19-layout-check": "res://tests/godot/edit19_layout_check.gd",
	"--scissors-check": "res://tests/godot/scissors_check.gd",
	"--edit20-palette-check": "res://tests/godot/edit20_palette_check.gd",
	"--edit21-inspector-check": "res://tests/godot/edit21_inspector_check.gd",
	"--atelier-gizmos-check": "res://tests/godot/atelier_gizmos_check.gd",
	"--atelier-pose-check": "res://tests/godot/atelier_pose_check.gd",
	"--edit22-library-check": "res://tests/godot/edit22_library_check.gd",
	"--edit23-linked-check": "res://tests/godot/edit23_linked_check.gd",
	"--edit23-linked-reopen-check": "res://tests/godot/edit23_linked_check.gd",
	"--edit22-startup-check": "res://tests/godot/edit22_startup_check.gd",
	"--edit19-activation-check": "res://tests/godot/edit19_activation_check.gd",
	"--selection08-check": "res://tests/godot/selection08_check.gd",
}
# Compatibility/unit coverage for retired native-working implementations, not
# production 2D UX. This harness is absent from the recipient plugin.
const LEGACY_NATIVE_CHECKS=[
 "--artist-ux-check","--combined07-check","--contact-check","--design",
 "--effects-check","--group-keys-check","--import06-check","--links-check",
 "--localization-check","--mesh-anchor-check","--mesh-cage-check","--overlap-check",
 "--rig-selection-check","--selection08-check","--sleeve07-check","--shared-parameter-check",
 "--tie-input-check","--tie-workflow-integrated","--workshop-check","--workshop-drawing",
 "--workshop-polish","--layer-draw-order-demo-check","--layer-stack-check",
 "--soft-test","--heat-test","--slide-test","--patch-check","--keys-test","--skin-test",
 "--atelier-test","--mix-test","--ball-test","--workspace-test","--symbol-test",
 "--pick-test","--warp-test","--pin-test","--source-test","--document-test",
 "--motors-check","--curve-check","--xy-check","--sheet-check","--surface-check",
 "--join-check","--clips-check","--channels-check","--demo20","--bake-editor"
]
func legacy_canvas_enabled()->bool:
	for arg in OS.get_cmdline_user_args():
		if arg in LEGACY_NATIVE_CHECKS:return true
	return false

var host

func example_path(arg):
	var file=arg.get_slice("=",1).get_file()
	for folder in ["examples/Studies/","examples/Mole/","examples/Tie/","examples/Sleeve/",""]:
		var candidate="res://"+folder+file
		if FileAccess.file_exists(candidate):return candidate
	return "res://"+file


func bootstrap(plugin):
	host=plugin
	if "--mix-test" in OS.get_cmdline_user_args() and FileAccess.file_exists("res://mix/check.gd"):mix_test.call_deferred()
	if "--atelier-tie" in OS.get_cmdline_user_args():open_tie.call_deferred()
	if "--atelier-ball" in OS.get_cmdline_user_args():open_ball.call_deferred()
	if "--ball-test" in OS.get_cmdline_user_args():ball_check.call_deferred()

# The Windows editor can restore its own placement after parsing --position.
# Reapply the explicitly requested test position once the initial layout settles.
func place_test_window(arg: String):
	var xy := arg.get_slice("=", 1).split(",")
	if xy.size() != 2 or not xy[0].is_valid_int() or not xy[1].is_valid_int():
		return
	var tree = host.get_tree()
	for i in 4:
		await tree.process_frame
	tree.root.position = Vector2i(int(xy[0]), int(xy[1]))

func ready():
	var args=OS.get_cmdline_user_args()
	for arg in args:
		if arg.begins_with("--atelier-test-position=") and DisplayServer.get_name() != "headless":
			place_test_window(arg)
	for flag in CHECKS:
		var path=CHECKS[flag]
		if flag in args and FileAccess.file_exists(path):
			load(path).check(host)
	if "--design" in args:open_design.call_deferred()
	if "--atelier-workspace" in OS.get_cmdline_user_args() or "--atelier-symbols" in OS.get_cmdline_user_args():open_workspace.call_deferred()
	if "--atelier-document" in OS.get_cmdline_user_args():open_document.call_deferred()
	if "--document-test" in OS.get_cmdline_user_args() and FileAccess.file_exists("res://tests/godot/document_check.gd"):document_check.call_deferred()
	if "--soft-test" in OS.get_cmdline_user_args() and FileAccess.file_exists("res://tests/godot/soft_check.gd"):soft_check.call_deferred()
	if "--atelier-soft" in OS.get_cmdline_user_args():open_soft.call_deferred()
	if "--heat-test" in OS.get_cmdline_user_args() and FileAccess.file_exists("res://tests/godot/heat_check.gd"):heat_check.call_deferred()
	if "--atelier-heat" in OS.get_cmdline_user_args():open_heat.call_deferred()
	if "--slide-test" in OS.get_cmdline_user_args() and FileAccess.file_exists("res://tests/godot/slide_check.gd"):slide_check.call_deferred()
	if "--atelier-slide" in OS.get_cmdline_user_args():open_slide.call_deferred()
	if "--patch-check" in OS.get_cmdline_user_args() and FileAccess.file_exists("res://tests/godot/patch_check.gd"):patch_check.call_deferred()
	if "--atelier-patch" in OS.get_cmdline_user_args():open_patch.call_deferred()
	if "--keys-test" in OS.get_cmdline_user_args():key_test.call_deferred()
	if "--atelier-keys" in OS.get_cmdline_user_args():open_keys.call_deferred()
	if "--skin-test" in OS.get_cmdline_user_args() and FileAccess.file_exists("res://tests/godot/skin_check.gd"):skin_check.call_deferred()
	if "--atelier-weights" in OS.get_cmdline_user_args():open_weights.call_deferred()

func late():
	if "--atelier-test" in OS.get_cmdline_user_args() and FileAccess.file_exists("res://tests/godot/verify.gd") and FileAccess.file_exists("res://tests/godot/frame_check.gd"):check.call_deferred()

# Old demo-only input hooks, never run in a plain artist's project.
func input_before(e):
	var scene=EditorInterface.get_edited_scene_root()
	return scene and scene.has_method("atelier_demo_input") and not host.warp_tool.active and host.picking.mode=="" and scene.atelier_demo_input(e)

func has_after_input():
	var scene=EditorInterface.get_edited_scene_root()
	return scene and (scene.has_meta("atelier_ball") or scene.has_meta("atelier_tie")) and scene.has_method("pointer") and not host.move_tool.button_pressed and host.rig.mode.selected==host.rig.OFF

func input_after(e):
	return EditorInterface.get_edited_scene_root().pointer(e,host)

func open_workspace():
	for i in 45:await host.get_tree().process_frame
	var path="res://Symbols.tscn" if "--atelier-symbols" in OS.get_cmdline_user_args() else "res://Workspace.tscn"
	if "--atelier-warp" in OS.get_cmdline_user_args():path="res://examples/Studies/Warp.tscn"
	if "--atelier-source" in OS.get_cmdline_user_args():path="res://Source.tscn"
	if "--atelier-channels" in OS.get_cmdline_user_args():path="res://examples/Studies/Channels.tscn"
	if "--atelier-sail" in OS.get_cmdline_user_args():path="res://Sail.tscn"
	if "--atelier-motors" in OS.get_cmdline_user_args():path="res://examples/Studies/Motors.tscn"
	if "--atelier-bloom" in OS.get_cmdline_user_args():path="res://Bloom.tscn"
	if "--atelier-balloon" in OS.get_cmdline_user_args():path="res://Balloon.tscn"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--clip-example="):path=example_path(arg)
		if arg.begins_with("--warp-example="):path=example_path(arg)
	if not FileAccess.file_exists(path):return
	EditorInterface.open_scene_from_path(path)
	await host.get_tree().process_frame
	var scene=EditorInterface.get_edited_scene_root()
	if scene and scene.scene_file_path==path:
		EditorInterface.set_main_screen_editor("2D")
		host.workspace.library.dock.make_visible()
		host.focus(scene)
		if path in ["res://examples/Studies/Petals.tscn","res://Wind.tscn","res://Stretch.tscn","res://Globe.tscn","res://examples/Studies/GlobeXY.tscn"]:
			var group=scene.get_node_or_null("Figure")
			if group:
				host.focus(group)
				host.sync()
				host.workspace.run("clips")
				host.clips.sync()
				if path=="res://examples/Studies/GlobeXY.tscn":host.clips.open_pad()
				else:host.clips.play(1)
			return
		if path=="res://Balloon.tscn":
			host.workspace.run("select")
			return
		if path=="res://examples/Studies/Motors.tscn":
			host.focus(scene.get_node("Figure/Flower/Petal"))
			host.sync()
			host.workspace.run("motors")
			host.motors.command("play",-1)
			return
		if path=="res://Bloom.tscn":
			host.focus(scene.get_node("Figure/Flower/Petal"))
			host.sync()
			host.workspace.run("keys")
			return
		if path=="res://Sail.tscn":
			var sail=scene.get_node_or_null("Figure/Sail/Sail")
			if sail:
				host.focus(sail)
				host.sync()
				host.workspace.run("joins")
				if host.joins.rules.item_count>1:
					host.joins.rules.select(1)
					host.joins.choose(1)
			return
		if path=="res://examples/Studies/Channels.tscn":
			var art=scene.get_node_or_null("Figure/demo-tie/Tie/Blade/Silk")
			if art:
				host.focus(art)
				host.sync()
				host.workspace.run("fx")
				host.influences.sync(true)
				var brush=host.influences.heat
				if brush.target.item_count>3:
					brush.target.select(3)
					brush.choose(host.influences,3)
				brush.button.button_pressed=true
			return
		if path=="res://Source.tscn":
			var silk=scene.get_node_or_null("Figure/demo-tie/Tie/Blade/Silk")
			if silk:host.focus(silk)
			host.sync()
			host.workspace.run("keys")
			if host.keys.overview.item_count>1:host.keys.jump(1)
			return
		if path not in ["res://Workspace.tscn","res://Symbols.tscn","res://examples/Studies/Warp.tscn"]:
			for child in scene.find_children("*","Node2D",true,false):
				if child is Art and child.warp and is_instance_valid(child.warp_space):
					host.focus(child.warp_space)
					host.workspace.run("warp")
					return
		if scene.has_node("Figure/Flag"):
			host.focus(scene.get_node("Figure/Flag"))
			host.workspace.run("warp")
			if "--check-open" in OS.get_cmdline_user_args():
				await host.get_tree().process_frame
				assert(host.warp_tool.active and host.warp_tool.valid() and host.warp_tool.members.size()==7 and host.warp_tool.points().size()==25)
				print("PASS Warp restored in 2D")
		if scene.has_node("Figure/Flower/Petal"):
			host.focus(scene.get_node("Figure/Flower/Petal"))
			host.workspace.library.source.select(2)
			host.workspace.library.rebuild()
			host.workspace.run("pick" if "--atelier-pick" in OS.get_cmdline_user_args() else "nodes")
			if "--symbols-check-open" in OS.get_cmdline_user_args():
				await load("res://tests/godot/symbol_check.gd").verify_open(host)

func open_document():
	for i in 45:await host.get_tree().process_frame
	EditorInterface.open_scene_from_path("res://Document.tscn")
	await host.get_tree().process_frame
	var n=EditorInterface.get_edited_scene_root().get_node_or_null("Figure/Fold/Flap")
	if n:
		host.focus(n)
		host.sync()
		host.workspace.show_page(host.tree_tools.panel)
		host.tree_tools.sync()
		if "--check-open" in OS.get_cmdline_user_args():
			assert(host.tree_tools.audit(host.rig.root).is_empty())
			host.tree_tools.points.pressed.emit()
			await host.get_tree().process_frame
			assert(host.nodes.usable())
			print("PASS document panel and contour editor")

func document_check():
	OS.low_processor_usage_mode=false
	for i in 45:await host.get_tree().process_frame
	EditorInterface.open_scene_from_path("res://examples/Studies/Slide.tscn")
	await host.get_tree().process_frame
	await load("res://tests/godot/document_check.gd").check(host,EditorInterface.get_edited_scene_root())
	host.get_tree().quit()

func open_soft():
	for i in 45:await host.get_tree().process_frame
	EditorInterface.open_scene_from_path("res://Soft.tscn")
	await host.get_tree().process_frame
	var n=EditorInterface.get_edited_scene_root().get_node_or_null("Figure/Rubber/Cord")
	if n:
		host.focus(n)
		host.sync()
		host.workspace.show_page(host.influences.panel)
		host.influences.sync(true)
		host.influences.soft.grab.button_pressed=true
		if "--check-open" in OS.get_cmdline_user_args():
			await host.get_tree().process_frame
			assert(host.influences.editing() and not host.influences.soft.grab.disabled and n.dynamic(host.influences.shape))
			print("PASS Soft 2D ready")

func soft_check():
	OS.low_processor_usage_mode=false
	for i in 45:await host.get_tree().process_frame
	EditorInterface.open_scene_from_path("res://examples/Studies/LineHeat.tscn")
	await host.get_tree().process_frame
	await load("res://tests/godot/soft_check.gd").check(host,EditorInterface.get_edited_scene_root())
	host.get_tree().quit()

func open_heat():
	for i in 45:await host.get_tree().process_frame
	EditorInterface.open_scene_from_path("res://examples/Studies/LineHeat.tscn")
	await host.get_tree().process_frame
	var n=EditorInterface.get_edited_scene_root().get_node_or_null("Figure/Rubber/Cord")
	if n:
		host.focus(n)
		host.sync()
		host.workspace.show_page(host.influences.panel)
		host.influences.sync(true)
		host.influences.heat.button.button_pressed=true
		if "--check-open" in OS.get_cmdline_user_args():
			await host.get_tree().process_frame
			assert(host.influences.editing() and host.influences.has_slide() and host.influences.heat.button.button_pressed)
			print("PASS heat opened ",host.influences.trace.text)

func heat_check():
	OS.low_processor_usage_mode=false
	for i in 45:await host.get_tree().process_frame
	EditorInterface.open_scene_from_path("res://Studio.tscn")
	await host.get_tree().process_frame
	await load("res://tests/godot/heat_check.gd").check(host,EditorInterface.get_edited_scene_root())
	host.get_tree().quit()

func open_slide():
	for i in 45:await host.get_tree().process_frame
	var contact="--contact" in OS.get_cmdline_user_args()
	EditorInterface.open_scene_from_path("res://Contact.tscn" if contact else "res://examples/Studies/Slide.tscn")
	await host.get_tree().process_frame
	var n=EditorInterface.get_edited_scene_root().get_node_or_null("Figure/Fold/Flap")
	if n:
		host.focus(n)
		host.sync()
		host.workspace.show_page(host.influences.panel)
		host.influences.sync(true)
		if "--check-open" in OS.get_cmdline_user_args():
			await host.get_tree().process_frame
			assert(host.influences.editing() and host.influences.has_slide())
			assert(host.influences.art.FX.solve(host.influences.art,host.influences.shape).has("path"))
			print("PASS slide opened ",host.influences.trace.text)

func slide_check():
	OS.low_processor_usage_mode=false
	for i in 45:await host.get_tree().process_frame
	EditorInterface.open_scene_from_path("res://Studio.tscn")
	await host.get_tree().process_frame
	await load("res://tests/godot/slide_check.gd").check(host,EditorInterface.get_edited_scene_root())
	host.get_tree().quit()

func open_patch():
	for i in 45:await host.get_tree().process_frame
	EditorInterface.open_scene_from_path("res://Patch.tscn")
	await host.get_tree().process_frame
	var n=EditorInterface.get_edited_scene_root().get_node_or_null("Figure/Joint/Arm")
	if n:
		host.focus(n)
		host.sync()
		host.workspace.show_page(host.patch_tool.panel)
		host.patch_tool.sync(true)
		host.patch_tool.brush.button_pressed=true
		if "--check-open" in OS.get_cmdline_user_args():
			await host.get_tree().process_frame
			assert(host.patch_tool.editing() and host.patch_tool.linked())
			print("PASS patch open")

func patch_check():
	OS.low_processor_usage_mode=false
	for i in 45:await host.get_tree().process_frame
	EditorInterface.open_scene_from_path("res://Studio.tscn")
	await host.get_tree().process_frame
	await load("res://tests/godot/patch_check.gd").check(host,EditorInterface.get_edited_scene_root())
	host.get_tree().quit()

func open_keys():
	for i in 45:await host.get_tree().process_frame
	EditorInterface.open_scene_from_path("res://examples/Studies/Keys.tscn")
	await host.get_tree().process_frame
	var n=EditorInterface.get_edited_scene_root().get_node_or_null("Figure/Bend/Ribbon")
	if n:
		host.focus(n)
		host.sync()
		host.workspace.show_page(host.keys.panel)
		host.keys.choose()
		if "--check-open" in OS.get_cmdline_user_args():
			await host.get_tree().process_frame
			assert(host.keys.editing() and host.keys.keys().has(90))
			print("PASS Keys 2D ",host.keys.title.text," ",host.keys.current(),"°")

func key_test():
	OS.low_processor_usage_mode=false
	for i in 45:await host.get_tree().process_frame
	EditorInterface.open_scene_from_path("res://Studio.tscn")
	await host.get_tree().process_frame
	await load("res://tests/godot/key_check.gd").check(host,EditorInterface.get_edited_scene_root())
	host.get_tree().quit()

func skin_check():
	OS.low_processor_usage_mode=false
	for i in 45:await host.get_tree().process_frame
	EditorInterface.open_scene_from_path("res://Studio.tscn")
	await host.get_tree().process_frame
	await load("res://tests/godot/skin_check.gd").check(host,EditorInterface.get_edited_scene_root())
	host.get_tree().quit()

func open_weights():
	for i in 45:await host.get_tree().process_frame
	var contour="--contour" in OS.get_cmdline_user_args()
	EditorInterface.open_scene_from_path("res://Contour.tscn" if contour else "res://Weights.tscn")
	await host.get_tree().process_frame
	var unit=EditorInterface.get_edited_scene_root().get_node_or_null("Figure/Glider")
	if unit:
		host.focus(unit)
		host.sync()
		host.workspace.show_page(host.weights.panel)
		if host.weights.channel.item_count>1:
			host.weights.channel.select(1)
			host.weights.active_id=host.weights.selected_id()
		if contour:host.weights.points.button.button_pressed=true
		else:host.weights.paint.button_pressed=true

func open_tie():
	for i in 45:await host.get_tree().process_frame
	EditorInterface.open_scene_from_path("res://Tie.tscn")

func mix_test():
	OS.low_processor_usage_mode=false
	await open_tie()
	await host.get_tree().process_frame
	await load("res://mix/check.gd").check(host,EditorInterface.get_edited_scene_root())
	host.get_tree().quit()

func open_ball():
	for i in 180:
		await host.get_tree().process_frame
		if i<40 or EditorInterface.get_edited_scene_root()==null:continue
		EditorInterface.open_scene_from_path("res://Ball.tscn")
		await host.get_tree().process_frame
		var demo=EditorInterface.get_edited_scene_root()
		if demo and demo.has_meta("atelier_ball"):host.focus(demo)
		return

func ball_check():
	OS.low_processor_usage_mode=false
	print("BALL test entered")
	for i in 400:
		await host.get_tree().process_frame
		var scene=EditorInterface.get_edited_scene_root()
		if i==40:EditorInterface.open_scene_from_path("res://Ball.tscn")
		if not scene or not scene.has_meta("atelier_ball"):continue
		print("BALL scene found")
		await load("res://ball/check.gd").check(scene,host)
		host.get_tree().quit()
		return

func check():
	OS.low_processor_usage_mode=false
	print("ATELIER test entered")
	for f in 500:
		await host.get_tree().process_frame
		var scene=EditorInterface.get_edited_scene_root()
		if f==40:
			print("ATELIER active ",scene)
			EditorInterface.open_scene_from_path("res://Studio.tscn")
		if not scene or scene.scene_file_path!="res://Studio.tscn":continue
		host.focus(scene.get_node("Figure"))
		host.target=host.rig.root
		host.import_svg("res://samples/tie.svg")
		var group=host.target
		var blade=group.get_node("tie/Tie/Blade")
		var silk=blade.get_node("Silk")
		var knot=group.get_node("tie/Tie/Knot")
		assert(blade.get_child_count()==3)
		host.focus(group)
		host.move_tool.button_pressed=true
		host.moving()
		var p:Vector2=group.position
		host.rig.mouse(Vector2.ZERO,1)
		host.rig.mouse(Vector2(32,18),0)
		host.rig.mouse(Vector2.ZERO,-1)
		assert(group.position.distance_to(p+Vector2(32,18))<0.01)
		host.move_tool.button_pressed=false
		host.rig.select(host.rig.CHAIN)
		var a=Vector2(210,45)
		var b=Vector2(210,84)
		var c=Vector2(210,360)
		host.rig.mouse(a,1)
		host.rig.mouse(b,-1)
		host.rig.mouse(c,1)
		host.rig.mouse(c,-1)
		var leaf=host.rig.chain
		assert(host.rig.bones().size()==2)
		var orig=silk.global_transform
		host.rig.select(host.rig.BIND)
		host.rig.layer.select(host.rig.targets.find(blade))
		host.rig.mouse((b+c)/2,1)
		assert(blade.driver==leaf and silk.global_transform.is_equal_approx(orig))
		var h=host.get_undo_redo()
		var history=h.get_history_undo_redo(h.get_object_history_id(group))
		assert(history.undo() and blade.driver==null)
		assert(history.redo() and blade.driver==leaf)
		host.rig.select(host.rig.JOINT)
		host.rig.mouse(b,1)
		host.rig.mouse(b+Vector2(4,0),0)
		host.rig.mouse(b,-1)
		assert(silk.global_transform.origin.distance_to(orig.origin)<0.001)
		var fixed=knot.global_transform
		host.rig.select(host.rig.POSE)
		host.rig.mouse((b+c)/2,1)
		host.rig.mouse(Vector2(290,200),0)
		host.rig.mouse(Vector2(290,200),-1)
		assert(silk.global_transform.origin.distance_to(orig.origin)>1 and knot.global_transform==fixed)
		var before=silk.global_transform
		host.rig.select(host.rig.BIND)
		host.rig.layer.select(host.rig.targets.find(blade))
		var upper=leaf.get_parent()
		host.rig.bind_layer(upper)
		assert(blade.driver==upper and silk.global_transform.is_equal_approx(before))
		host.rig.bind_layer(null)
		assert(blade.driver==null and silk.global_transform.is_equal_approx(before))
		assert(history.undo() and blade.driver==upper)
		assert(history.undo() and blade.driver==leaf)
		assert(group.get_node("tie/Tie/Blade")==blade and blade.get_index()==0 and knot.get_index()==1)
		assert(silk.z_index==0 and knot.get_child(0).z_index==0)
		print("PASS rebind detach history hierarchy order")
		host.rig.layer.select(host.rig.targets.find(silk))
		host.rig.bind_layer(upper)
		var angle=leaf.rotation
		leaf.rotation+=0.23
		host.rig.solve()
		assert(silk.global_transform.origin.distance_to(before.origin)<0.002)
		assert(blade.global_transform.origin.distance_to(before.origin)>1)
		leaf.rotation=angle
		host.rig.solve()
		assert(history.undo() and silk.driver==null)
		print("PASS child overrides parent")
		host.rig.select(host.rig.OFF)
		host.focus(blade)
		host.move_tool.button_pressed=true
		host.moving()
		host.rig.mouse(Vector2.ZERO,1)
		host.rig.mouse(Vector2(15,27),0)
		host.rig.mouse(Vector2.ZERO,-1)
		assert(silk.global_position.distance_to(before.origin+Vector2(15,27))<0.003)
		assert(knot.global_transform==fixed and history.undo())
		host.stop_move()
		assert(silk.global_position.distance_to(before.origin)<0.002)
		print("PASS bound folder move and undo")
		host.focus(group)
		host.move_tool.button_pressed=true
		host.moving()
		var before_move=leaf.global_position
		var shift=Vector2(41,-12)
		host.rig.mouse(Vector2.ZERO,1)
		host.rig.mouse(shift,0)
		host.rig.mouse(Vector2.ZERO,-1)
		assert(leaf.global_position.distance_to(before_move+shift)<0.002)
		assert(silk.global_position.distance_to(before.origin+shift)<0.003)
		assert(knot.global_position.distance_to(fixed.origin+shift)<0.003)
		assert(history.undo())
		host.stop_move()
		print("PASS full figure moved once")
		await load("res://tests/godot/frame_check.gd").run(host,scene,group,blade,silk,history)
		host.new_folder()
		var empty=host.chosen
		assert(empty.get_parent()==group)
		host.folder=empty
		host.import_svg("res://samples/kite.svg")
		assert(empty.get_child_count()==1 and empty.get_index()>group.get_node("tie").get_index())
		for art in group.find_children("*","Node2D",true,false):
			if art is Art:assert(art.z_index==0)
		host.focus(group)
		assert(history.undo() and history.undo())
		print("PASS nested import and common stacking order")
		var pack=PackedScene.new()
		assert(pack.pack(scene)==OK)
		assert(ResourceSaver.save(pack,"res://tests/proof/checked.tscn")==OK)
		await load("res://tests/godot/verify.gd").capture(scene,"editor")
		await load("res://tests/godot/frame_check.gd").preview(host,scene)
		await load("res://tests/godot/frame_check.gd").edited(host,scene,blade)
		for i in 3:assert(history.undo())
		print("PASS import move chain bind undo redo joint pose")
		for i in 7:history.undo()
		await host.get_tree().process_frame
		host.get_tree().quit()
		return

func open_design():
	for i in 45:
		if not is_instance_valid(host) or not host.workspace.desk.alive:return
		await host.get_tree().process_frame
	if not is_instance_valid(host) or not host.workspace.desk.alive:return
	for arg in OS.get_cmdline_user_args():
		if not arg.begins_with("--design-scene="):continue
		var path=example_path(arg)
		if not path.ends_with(".tscn") or not FileAccess.file_exists(path):return
		EditorInterface.open_scene_from_path(path)
		for i in 4:
			if not is_instance_valid(host) or not host.workspace.desk.alive:return
			await host.get_tree().process_frame
		if not is_instance_valid(host) or not host.workspace.desk.alive or not EditorInterface.get_edited_scene_root() or EditorInterface.get_edited_scene_root().scene_file_path!=path:return
	var scene=EditorInterface.get_edited_scene_root()
	if not scene:return
	EditorInterface.set_main_screen_editor("2D")
	var art=null
	for n in scene.find_children("*","Node2D",true,false):
		if n is Art and n.parameters:
			art=n
			break
	if art:
		host.focus(art)
		host.workspace.desk.show_dock()
		if "--influence" in OS.get_cmdline_user_args():host.workspace.desk.activate("fx")
	elif scene.has_node("Figure"):
		host.focus(scene.get_node("Figure"))
		if "--field" in OS.get_cmdline_user_args():host.workspace.desk.activate("xy")
	if "--design-check" in OS.get_cmdline_user_args() and FileAccess.file_exists("res://tests/godot/design_check.gd"):
		load("res://tests/godot/design_check.gd").check(host)
