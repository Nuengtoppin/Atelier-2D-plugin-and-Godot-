# Edit tools and shortcuts

[Artist guide](README.md) · [Test scenes](beta-tests.md) · [Limits](limitations.md)

Focus the canvas before pressing a shortcut. Hover over the left toolbar for tool names. Finish a draft or click **Exit preview** to leave a motion preview. Apply or reset a temporary FK pose before switching tools.

## Main tools

| Tool | Where | Use | Constraint |
| --- | --- | --- | --- |
| Select, Box select, Lasso | Top bar | Pick a drawing, path, fill, stroke or folder | Check the target selector first. Hidden or locked parents affect their children. |
| Transform | Top bar | Move, turn or scale the selection around a pivot | Selection must be editable. |
| Fit, zoom and pan | Top bar or canvas | Zoom around the pointer, even during a drag. Pan with Space + left drag or the middle button | Fit again if a large panel opens. |
| Nodes | Draw | Move anchors and Bézier handles, bend segments, insert points, adjust local width | Topology changes can be blocked by shape keys or links. |
| Pen | Draw | Enter ends an open stroke. Click the first anchor to close a path. | Choose an open path in the list to resume it. |
| Rectangle, Ellipse | Draw | Drag out an editable path | Tiny drag boxes are rejected. |
| Snap and Result | Draw → Nodes | Snap a base point or compare the final edge | Snap creates no persistent binding. |
| In pose · Base / Key | Draw → Nodes | Adjust all poses or a single corrective key | A key needs a nonzero source value and a solvable edit. |
| Layers | Top bar | Filter, hide, lock and reorder art | A change that disturbs other drawing order can be rejected. |
| Inspector | Top bar or Godot dock | Numeric point edits, fill, stroke and links | Options depend on the selected object and mode. |
| [Open File and Open as Project](open-artwork.md) | File | Open artwork in a separate tab or create a portable Godot project | SVG and Animate support covers the features listed in the import report. |
| Export PNG and Flatten to One Layer | File | Render the visible frame on a transparent background | Maximum 8192 px on one side and 16,777,216 pixels overall. |
| [Add File](add-file.md) and Update SVG | Layers or File | Insert editable SVG, image layers or Animate artwork and compare revised SVGs | Preserve source IDs and review conversion warnings. |
| Fit Selection | Layers or Shift+F over the canvas | Center the view on selected artwork | F frames the entire scene. |
| Library | Top bar | Reuse artwork, save a Figure, insert a linked or independent copy | Edit linked content in the original or make it independent. |
| Document | Top bar | Check links, inspect IDs and move artwork | Test reparenting on a copy. |
| Create Figure with skeleton | Rig | Add an art group and native Skeleton2D | Start in a 2D scene. |
| Bone chain, Joints · rest | Rig | Create bones and set their rest positions | Changing rest affects rig setup. |
| Bind, FK · pose | Rig | Attach art and preview bone rotation | Apply the preview to persist it. |
| Warp · lattice | Deform | Bend several layers with a shared grid | Edits that fold cells can be limited or rejected. |
| Mesh / weights | Deform | Assign a silhouette mesh and paint bone weights | Bone weight painting requires multiple bones. |
| Links / heat | Deform | Set anchors, seams or local influence | The source and guide must be valid in the same Figure. |
| Stitches | Deform | Match sections of two outlines | Check direction, endpoints and the result warning. |
| AutoPatch | Deform | Control stroke overlaps with a fill | Use separate drawings for the stroke and closed fill. |
| Surface | Deform | Paint height and attach overlays | Requires a valid closed support. Rebind after topology changes. |
| Shape key, Group key | Motion | Record one correction or a shared change across drawings | Finish or discard the group draft before switching modes. |
| Motors | Motion | Drive a parameter automatically | A preview can override manual input. |
| XY field | Motion | Interpolate recorded poses over two axes | The time-clip baker does not cover this field. |
| Time clips | Motion | Scrub, record keys, swap drawing variants, preview events and audio | Check the selected track and current frame before inserting a key. |
| Game… | Motion → Time clips | Assign track ranges to game actions | One owner per track. |
| Bake… | Motion → Time clips | Bake supported motion into a Godot animation | Limited to supported time-driven deformation. Check [limitations](limitations.md). |

## Keyboard and pointer

| Input | Effect |
| --- | --- |
| **F** | Fit artwork in Edit |
| **Alt+V**, **Alt+R**, **Alt+L** | Select, rectangular selection, lasso |
| **Alt+↑** | Select the parent |
| **Alt+G**, **Alt+N** | Transform, Nodes |
| **Alt+M** | Toggle snapping in Pen or Nodes |
| **Enter**, **Esc** | Finish a path or bone chain, cancel a gesture |
| **Ctrl+Z**, **Ctrl+Shift+Z** or **Ctrl+Y** | Undo, redo in the scene history |
| **Shift** / **Ctrl** with box select | Add to / subtract from the selection |
| **Alt** / **Ctrl+Alt** and drag from an anchor | Create the outgoing / incoming handle |
| Double-click a segment, right-click a node | Insert a point, open the context menu |
| **Ctrl+click** on a Warp node | Pin or release a lattice node |
| Left / right button, **Shift** in the weights brush | Add, erase or smooth weights |
| **Ctrl+S**, **F6**, **F5**, **F8** | Godot defaults for save, run current scene, run project and stop |
| **Space** in the running test project | Blink the left Mole instance |
