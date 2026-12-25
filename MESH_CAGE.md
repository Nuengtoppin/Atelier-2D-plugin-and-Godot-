# Shared silhouette deformation

Select existing artistic group (or all visible Art groups that exactly cover a common parent) and open **Общая сетка по силуэту (треугольники)**. In the **Веса** panel click **Сетка**. The previously implemented silhouette algorithm builds connected/disconnected rings and triangulates them without flattening the separate Art resources.

**Точки** edits the bind topology. **Гнуть сетку** directly drags posed vertices on the canvas, without changing the bind vertices, triangle indices, authored curves, point IDs, or keys. Move any mint vertex with LMB; release commits one Undo action. Esc or right click cancels an active drag. **Сброс изгиба** removes only posed offsets and can be undone. Extreme gestures that invert triangles are rejected. After pose offsets exist, topology editing / retracing requires explicit reset first. Reassigning weights with the same topology preserves the offsets.

The offset is a saved static correction in mesh-owner coordinates after bone skin blend and before existing effects. This does not add parameter-driven cage animation, dynamics, automatic rebind of changed topology, or a duplicate renderer. Existing bone/line maps continue to work. A parent holding an older conflicting rigid/mesh binding is rejected according to existing rules. Arbitrary multi-selection that omits visible sibling Art is refused rather than silently affecting them; make a common Art group first. Existing silhouette construction rejects holes/invalid outlines; the input artwork remains untouched.

Regression from Workshop with the existing neutral tie:
```
godot --headless --editor --path . res://Workshop.tscn -- --mesh-cage-check
godot --headless --path . --script res://mesh_cage_runtime_check.gd
```
First test uses actual editor selection, library insert and mouse events; it saves disposable proof data. Second separately runs the saved scene and checks contours against the editor result. Neither edits the source SVG.
