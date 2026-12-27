# Earlier development/edit checkpoint · vector rendering and import

[Current Edit preview and known issues](edit-preview.md) · [Sprout walkthrough](../examples/Sprout/README.md)

The following results describe the earlier rendering checkpoint. For current gradient and format support, see [Open artwork](open-artwork.md).

This is a development branch based on Beta 2. It contains only the Atelier addon plus neutral test code and documentation. No game-specific scenes, private artwork, or raw references.

## Changes
- Independent compound SVG paths with explicit IDs can be split when their filled/stroked bounds are demonstrably disjoint. Nested holes, uncertain overlaps, relative moves and unsupported paints are rejected explicitly; gradients can be loaded as a raster **Reference**, not editable gradient geometry.
- Raster/reference layers (PNG/JPEG, sequential frame images, SVG preview), position/scale/lock, opacity and eyedropper; visible default pen ink, color/opacity fields, layer rename/type icons.
- Thin selection overlays, smaller motion pane, active lane controls, repeated primitives and batch bone bind/unbind. Undo/redo is routed through Godot's native editor history and cancels drafts separately.
- Common screen-pixel coverage for Edit and runtime: bounded adaptive tessellation for unconstrained curves, fill and variable ink exterior AA, affine stroke AA respecting local width and transforms. Inspect **Edge Smoothing** on an Art node (Auto/Off) or Project Settings > Atelier > Rendering > Edge Smoothing.
- Constraint-linked/weighted/soft paths retain their existing solver sample topology; colored relief mesh shading is not modified. Complex intersections and large-scale performance merit further testing. No new file format or renderer dependency.

## Reproduce the neutral GPU checks
Run these from an imported disposable project using a real graphical Godot session, not the dummy headless renderer. Save/reopen files and screenshots are written under the test project's user data, not the repository.
- `godot --path . --script res://tests/godot/render_quality_gpu_check.gd --resolution 1000x500`
- `godot --path . --script res://tests/godot/affine_stroke_gpu_check.gd --resolution 1800x600`
- `godot --headless --path . --script res://tests/godot/svg_compound_check.gd`
The test scripts are under the existing tests directory, which the distributed project intentionally ignores by default. In a disposable copy remove/rename `tests/.gdignore` as `tools/RunChecks.ps1` does, then import.
GPU comparisons on Windows 11 / Godot 4.7.2 Compatibility / GTX 1070: 19–39 transition pixels at 800% in the old stroke versus 1–2 in the new stroke, with nominal opaque width retained on the affine path. Neutral native Art vs shared Edit adapter match to within one 8-bit channel level. Actual new editor and gameplay tested separately; results from an isolated build do not substitute for the public project's regression suite.

Implementation reference (native stroke semantics): https://github.com/godotengine/godot/blob/master/servers/rendering/renderer_canvas_cull.cpp

## Regression results (Windows, Godot 4.7.2)
- 65/65 existing suites, 396 PASS and one expected SKIP, measured across the full run and targeted reruns after correcting the layer menu and updating tests for Godot-native Undo/Redo and the focused N shortcut. Existing state/geometry assertions were retained. Ten Python bridge tests passed.
- 109 additional neutral checks: nine SVG compound cases, 28 GPU coverage cases and 72 GPU affine cases. Seven Edit18 checks also passed in Russian localization.
- This is a development branch, not a platform-wide release certification.
