# Anchor a knot inside the silhouette mesh

Build the target's **Общая сетка по силуэту (треугольники)**. Select another artwork in the same Figure (outside that mesh owner), enter node editing, RMB on a knot → **Прикрепить к треугольнику сетки…**. The eligible cage triangles are highlighted. Drag/release or click a point inside a triangle. An outside miss never snaps to a nearest edge. Esc or right click cancels. The source ring indicates the saved connection; RMB **Свойства** opens its existing influence strength, radius, temperature and priority. **Снять шов** removes it.

This is a fixed material anchor. It stores the triangle offset and ordered vertex index triple, normalized barycentric weights, a persistent mesh identity assigned in the same Undo action, the scene-relative mesh owner path, and SHA-256 of rest vertices/faces/rings. It follows the existing posed triangle (bones, cage offsets and owner transform), before downstream drawing deformation. It does not merge Art or modify its curves. It is not a two-way contact, physics simulation, volume attachment, or Warp-following constraint. Same-owner self-attachment is disallowed. If there are overlapping cages, the highlighted candidate is the one named in the cursor hint. The visible representative target Art is kept as the existing safe scene link; target visibility and identity must remain valid.

Changing bind topology, replacing the mesh, moving/renaming the mesh owner, or losing its valid Bone source makes the link inactive with a warning instead of snapping to another triangle. Explicitly remove and reassign it. Undoing the invalidating edit restores the exact former attachment. Cage poses / same-topology weight changes retain it.

Regression:
```
godot --headless --editor --path . res://Workshop.tscn -- --mesh-anchor-check
godot --headless --path . --script res://mesh_anchor_runtime_check.gd
```
The imported tie, separate open line, actual node menu/drag, existing cage and bone tools, invalid topology/identity and save/reload are exercised; the runtime parity test loads the resulting proof scene in a separate game process.
