# Atelier artistic layers: reversible groups and stacking

Development slice based on development/edit. The authoring tree is the existing Godot node tree, presented as artistic layers; the draw order is independent of the scene hierarchy. No image baking, extra proprietary format, or duplicate layer model.

## Artist workflow

1. In Edit > Layers, click a row. Shift-click selects a range and Ctrl-click toggles individual rows. On the canvas, hold Shift when pressing the mouse button to add or remove a drawing. A click reveals its row inside folded folders. You can fold them again without clearing the selection. Canvas selection and the layer tree stay synchronized (thin blue single / yellow group or multiple selection, matching row/icon tint).
2. Drag selected sibling rows before or after another sibling to change their drawing order. Multiple nonadjacent selected rows travel together, keeping their internal order. Drop onto a folder to change parents while preserving world position, visual stacking and supported references.
3. Ctrl+G, or Layers > … > Group, puts selected siblings into a real editable folder. Ctrl+Shift+G ungroups an ordinary unreferenced folder. Expand the folder whenever you want to edit the separate artwork. Grouping by itself keeps interleaving: a face layer may remain between two hair layers in the global draw order.
4. Select a folder and turn on **Folder as a single layer** in the layer menu. The folder becomes a contiguous draw-order block and collapses; its drawings remain editable by expanding it. Drag the whole folder to move its block. Turn the option off to restore the previous order. If necessary the block initially moves to the nearest free Z range; the editor reports that. This is not a destructive merge. If external Z values were changed outside the tracked group operations, restoration refuses to overwrite the new placement.

## Guardrails

The plugin avoids guessing across Figures, protected layers, linked instances, special CanvasLayer/Y-sort/masks, inherited rig or skin changes, imported Animate cel hierarchies, referenced groups, and animation changes whose meaning depends on a different parent or coordinate basis. Ordinary node references survive a local move. Stored NodePaths, supported Atelier motion channels/action links and built-in native animation paths are retargeted in the same scene-history action. External/shared animation resources are not edited silently. Source SVG IDs are preserved; an imported source folder itself is not destructively ungrouped. Structural edits into/out of a single-layer block require disabling that mode first. Non-Godot custom script string paths are not generally discoverable; review custom dependencies.

Draw-order metadata is scoped to the folder and saved with the scene, using relative NodePaths to the affected entries. Standard group moves within the artistic layer tools update the restoration snapshot atomically. Direct Z edits outside those tools can require undoing the external change before restoring.

## Reference workflows

- Moho: [Layers Window](https://www.lostmarble.com/moho/manual/layerwnd.html), [Group Layers](https://www.lostmarble.com/moho/manual/group_layers.html)
- Live2D: [Parts palette](https://docs.live2d.com/en/cubism-editor-manual/partspalatte/), [Draw Order Group](https://docs.live2d.com/en/cubism-editor-manual/drawing-order-group/)
- Animate: [Timeline layers](https://helpx.adobe.com/be_en/animate/desktop/workspace-and-workflow/timeline-layers.html)
- Rive: [Selection and navigation](https://rive.app/docs/editor/interface-overview/selection-and-navigation), [keyboard shortcuts](https://rive.app/docs/editor/keyboard-shortcuts)

## Tests

Run `tools/RunChecks.ps1` on a disposable project. Added LayerStack, DrawOrderGroup, LayerRig and LayerRigRuntime suites. The demo scenes are generated in `tests/proof` inside that test copy, not distributed as private art or gameplay assets. For GPU proof (requires graphical Godot session) run `godot --path . --script res://tests/godot/layer_draw_order_gpu_check.gd --resolution 640x480` after DrawOrderGroup. It captures four real render states and checks original/restored pixel equality.

## Verified results
- 69/69 suites, 424 PASS, one expected SKIP and 10 Python tests, across the full Windows Godot 4.7.2 run and sequential targeted reruns. One simultaneous-editor settings-file warning in the full run was cleared by rerunning Group alone (9/9, zero errors).
- 28 new checks (LayerStack 15, DrawOrderGroup 5, LayerRig 5, runtime 3). The last safety/shortcut changes also passed targeted Artist07 and Edit20 checks.
- Native Shift/Ctrl click, focused Ctrl+G, Ctrl+Shift+G, Tree drop callbacks, native Undo/Redo, save/reopen, motion/native animation path remap and the protected cases were checked. A graphical GTX 1070 render compared four states: the initial and restored images were byte-identical; the mode and block move visibly changed the composition. The sleeve runtime matched original contour/anchor samples at 0, 20 and 40 degrees with maximum drift 0.0.
- This is not a guarantee of all possible custom script or mixed-renderer scenes; the explicit guardrails above remain.
