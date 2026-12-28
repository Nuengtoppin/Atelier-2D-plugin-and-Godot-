# How Atelier edits and renders a scene

[Start contributing](../CONTRIBUTING.md) · [Layout](structure.md) · [Game API](runtime-actor.md) · [Artist guide](README.md)

A Godot scene is the document. The same saved Figure can be edited in **Edit**, viewed in native **2D** or instanced by a game with the editor plugin disabled. File names below are relative to [the plugin entry point](../addons/atelier/plugin.gd). Start with one of these paths.

| To change… | Start here | Check the result here |
| --- | --- | --- |
| Who receives a press or a shortcut | [Edit canvas](../addons/atelier/editor/edit_canvas.gd) → [Edit screen](../addons/atelier/editor/edit_screen.gd) | `WindowGestures`, `CanvasNavigation`, `Native2DIsolation` |
| Which drawing or anchor moves | [Selection](../addons/atelier/editor/selection.gd) → [Layers](../addons/atelier/editor/artist_layers.gd) or [Nodes](../addons/atelier/editor/nodes.gd) | `LayerStack`, `WindowGestures`, `Edit11Curves` |
| A slider, a pose key or a motor | [Parameters dock](../addons/atelier/editor/design.gd), [Keys](../addons/atelier/editor/keys.gd), [Group keys](../addons/atelier/editor/group_keys.gd), [Motors](../addons/atelier/editor/motors.gd) | `ParameterRangesRuntime`, `PoseCorrectionRuntime`, `Edit16Runtime` |
| A bend, seam or painted cut | [Layer](../addons/atelier/runtime/layer.gd) → [Art](../addons/atelier/runtime/art.gd) → [Effects](../addons/atelier/runtime/effects.gd) | `WindowArtistRuntime`, `ButlerPoseEffects`, `SeamSurfaceRuntime` |
| Visible width, caps or fill | [Line style](../addons/atelier/editor/line_style.gd) → [Stroke](../addons/atelier/runtime/variable_stroke.gd) → [Screen renderer](../addons/atelier/runtime/screen_renderer.gd) | `C02`, `LineStyle`, `LineGPU`, `QualityGPU` |
| An instance in a game | [Actor](../addons/atelier/runtime/actor.gd) → [Controller](../addons/atelier/runtime/motion/controller.gd) → `Art.drive` | `Q09Actors`, `GameRuntime`, `PlayWillow`, `PlayWave` |

## Follow one drag

1. **Enter Edit.** `plugin.gd` mounts the main screen. Visibility, scene changes and native selection are reconciled in `_reconcile_edit_visibility` and `sync`. The plugin owns references to tool instances. The [workspace](../addons/atelier/editor/workspace.gd) activates their panels. `EditScreen.choose` coordinates a tool change. Browsing a palette and committing a tool change are separate operations. [Tool palette](../addons/atelier/editor/tool_palette.gd) owns presentation.
2. **Capture.** `EditCanvas._gui_input` handles navigation first and stores the camera on left press. Wheel zoom stays anchored to the cursor. Middle or Space pan can suspend a held drag. After the camera moves, the canvas converts the event into press coordinates once. Tools use the matching `host.canvas_for(node)` transform. Reapplying zoom in a tool would move the handle twice.
3. **Dispatch.** `EditScreen.route` checks the strip and sampling tools, temporary history, key or motion editors and the active tool. It returns whether the event was consumed. A disabled deformation panel cannot silently switch the target to a different layer. Keyboard focus in text fields remains with Godot.
4. **Preview.** For a node, [Gesture.begin](../addons/atelier/editor/gesture.gd) retains the source document and copies the edited shape and curve. `Nodes.preview` computes all selected points from that same snapshot. Edit draws the preview and records the rendered view. Hidden native 2D can wait for release. A later scene change still invalidates the view.
5. **Commit once.** The release position counts even if there was no motion event. `Nodes.commit_drag` restores the original first and passes the edited shape to [Topology.commit](../addons/atelier/editor/topology.gd). Adjoining bindings, keys and material positions belong in the same editor history action. Simple properties use `plugin.change`. A first layer and its implicit Figure use `plugin.insert_layer`.
6. **Cancel.** The tool restores its draft. `EditScreen.cancel_gestures` coordinates interrupted captures, scene changes and save. `plugin._apply_changes` also stops transient playback and uncommitted FK. Check the original anchors **and both tangents** plus the history version and redo branch. `EditScreen.history` consumes temporary work. Committed Undo and Redo pass through Godot's editor shortcuts and its saved-version bookkeeping.

Native 2D has its own camera and shortcuts. `capture_native_view` observes a transform and navigation intent for [per-scene view state](../addons/atelier/editor/view_state.gd). It never writes the native viewport. Normal native canvas input returns `false`. A few explicit historical tests opt into [legacy forwarding](../tests/godot/legacy_canvas_fixture.gd) via the development harness. Use the window suites above to verify today's Edit route.

## Who owns the values

| Lifetime | Owner and invariant |
| --- | --- |
| Saved in the scene or a resource | `Layer.driver`, `skin_data`, `Art.document`, parameters, masks, seams and motion definitions. [Shape](../addons/atelier/runtime/shape.gd) stores a `Curve2D`, matrix, paint, `svg_id` and `point_ids`. Names can change without rewriting these IDs. Preserve old ink without a version, missing optional keys and older channel paths. |
| During editing | Godot owns the selected nodes. Selection derives actionable roots. Layers mirrors those nodes. Nodes owns the current contour and point selection. The canvas owns navigation. The active tool owns the reversible draft. `ToolAvailability` is recalculated for each refresh. |
| During playback | Each Figure has its own controller, local clocks, bindings and motor bank. Each Art owns its transient `driven` values, solver state and overlay. Resource references may be shared. Keep instance-specific poses off shared resources. |
| During a draw | Material marks follow the original segment and arc position through splits. Temporary vertices and hit overlays can be rebuilt. A change to a preview, camera or cache must never rewrite the saved curve. |

## From a parameter to a pixel

1. A game calls `Actor.set_parameter`, `play_action` or `play_behavior`. The controller resolves Figure-relative paths. `apply` evaluates behavior, local clocks, channels and drawing exposures. `drive_tracks` merges field, clip and motor channels per drawing before each `Art.drive` replacement. Releasing the last owner sends an empty state. A track with its own local clock keeps ownership over the corresponding managed motor. A native AnimationPlayer and an Atelier track should not both write the same property.
2. `Art.refresh_values` resolves sources through [Parameter.source_map](../addons/atelier/runtime/parameter.gd). A duplicate ID maps to no source. Scalar channels use sorted driver IDs for deterministic ties. `parameter_value` reads a transient driver, then preview, then sampled output, then the saved base. Shape samples use the contour ID. The positive and negative branches share a neutral pose.
3. `Art.offsets` sums ordinary sampled keys. With effects or contact, `Effects.solve` selects the highest contributing priority per anchor, applies mix or additive strength and adds the pose correction before linked constraints. `raw_posed_contour` samples the source curve, projects the skin, carries arc marks through cuts and applies the remaining displacements. Slide brushes can expand the marked line. Plain cubic keys may shift the curve earlier where there is no skin or effect solver.
4. `posed_contour` applies eligible smoothing. `before_warp` prepares and deforms a [soft body](../addons/atelier/runtime/soft_body.gd). `raw_planar` applies the local heat map and [Warp](../addons/atelier/runtime/warp.gd). `planar` handles eligible post-Warp correction. `free_contour` adds projection onto the target surface. `before_junction` solves [seams](../addons/atelier/runtime/seams.gd) against the guides' free contours. `contour` attaches a branch to its support. Each stage is conditional. Sampling the guide before the seam prevents feeding the seam back into itself.
5. `Art.render_to` is shared by the game's `Art._draw` and Edit's `EditCanvas._draw`. The sink provides the screen transform and tint. The renderer uses screen-space refinement only for eligible independent paths. Guides, constraints, masks and skin can require the original material sampling. [AutoPatch](../addons/atelier/runtime/autopatch.gd) cuts fills and strokes using the posed mask. Invalid fills keep editable outlines. [Profile mesh](../addons/atelier/runtime/profile_mesh.gd) builds varying strokes. The screen renderer queues the resulting polygons and triangles with Godot. Edit uses those rendered paths for overlays and picking.

## Invalidation rules

- The [Shape](../addons/atelier/runtime/shape.gd) segment cache compares cubic controls and the exact screen basis. Translation does not change subdivision. Two bases share a 32,768-point budget. Posed offsets remain live.
- [Profile cache](../addons/atelier/runtime/profile_cache.gd) compares points, material marks, arc lengths, IDs and style. A second editor subdivision is limited to 16,384 points across an Art. Document replacement clears it. Gradients and seam trim still run at draw time.
- Warp reuses splits of unchanged paths in grid space, with up to 64 entries and 65,536 points. Grid bounds and cell changes invalidate them. Pose and gain are reevaluated. Masked or marked paths keep their original evaluation.
- [Layer stack](../addons/atelier/editor/layer_stack.gd) snapshots paint depth for one traversal. A proposed move must also check parent-relative Z, clamping, ties, hidden and locked branches. Recompute on the next traversal so native Inspector changes are visible.

## Engine and compatibility boundary

`runtime/` uses Godot nodes, resources, transforms and rendering APIs. It must load without `EditorInterface`, plugin activation, test scripts, a compiled extension or .NET. `editor/` can call the runtime. [Layout checks](../tools/check_layout.py) verify literal dependencies and cycles. They cannot prove that a dynamic load succeeds. Instantiate old scenes in a fresh process, exercise F5 and F6 and compare independent instances.

The controller normalizes older channel NodePaths to Figure-relative strings in memory. Rename tests must cover both the target and its tracks. Moving to a different parent needs its own round trip. For a transform change, compare the affected component before the first key, between keys, across the loop boundary and after stop. Change an unrelated component during playback and verify that it survives. See [known limits](limitations.md).
