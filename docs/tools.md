# Edit tools and shortcuts

[Artist guide](README.md) · [Test scenes](beta-tests.md) · [Limits](limitations.md)

In **Edit**, use the small arrow beside a tool to open its group. The face of each group shows the active tool or your last choice. Draw, Rig, Deform and Motion highlight related tools and keep the current selection. The controls above the canvas follow the tool. **More** also opens panels and extra settings.

Focus the canvas before pressing a shortcut. Hover over the left toolbar for tool names. Finish a draft or click **Exit preview** to leave a motion preview. Apply or reset a temporary FK pose before switching tools.

## Main tools

| Tool | Where | Use | Constraint |
| --- | --- | --- | --- |
| Select, Box select, Lasso | Select and transform | Pick a drawing, path, fill, stroke or folder | Check the target selector first. Hidden or locked parents affect their children. |
| Transform | Select and transform | Move with the handle above the frame or its empty interior. Drag a corner to scale, just outside it to rotate | The central cross sets the pivot. Click outside to deselect. **Restore selection** leaves document Undo intact. |
| Fit, zoom and pan | Navigation or canvas | Zoom around the pointer, even during a drag. Pan with Space + left drag or the middle button | Fit changes the camera. The four view buttons preserve the current zoom. |
| Nodes | Nodes and shape | Move anchors and Bézier handles, bend segments, insert points, adjust local width | Topology changes can be blocked by shape keys or links. |
| Width · α, Taper, Fade tip | Nodes → toolbar | Drag on the stroke to vary width or hold Shift to change opacity. **Actions → Taper** sets node width to 0% | **Fade tip** requires one endpoint of an open stroke. |
| Pen | Drawing | Enter or a double-click at the last anchor ends an open stroke. Click the first anchor to close | Click an endpoint to resume. Choose **+ Path** or Alt-click to start a new path after Finish. |
| Pencil, Line, Closed path | Drawing | Choose Stroke or Brush · fill in Pencil. Drag Line or place anchors with Closed path. Switch Fill on or off above the canvas | Click once in Brush · fill to stamp a dot. Shift constrains freehand strokes horizontally or vertically. |
| Shape | Shapes | Pick Rectangle or Ellipse above the canvas, then drag | Fill and Stroke use the current paint. Tiny drag boxes are rejected. |
| Bucket, Eyedropper, Fill, Stroke, Gradient | Color and paint | Sample a color, fill a region, or choose the target channel and style | Check the [area fill limits](artwork-layers.md) for boundaries made of multiple paths. |
| Eraser | Eraser | Sweep a section of one selected open stroke or explicitly delete the whole path | Radius measures screen pixels to the centerline. Bound paths are protected. |
| Snap and Result | Connections → Magnet or Nodes | Snap a base point or compare the final edge | Snap creates no persistent binding. |
| In pose · Base / Key | Nodes and shape → Nodes | Adjust all poses or a single corrective key | A key needs a nonzero source value and a solvable edit. |
| Layers | Layers dock or More | Filter, hide, lock and reorder art | A change that disturbs other drawing order can be rejected. |
| Inspector | Godot dock or More | Numeric point edits, fill, stroke and links | Options depend on the selected object and mode. |
| [Open File and Open as Project](open-artwork.md) | File | Open artwork in a separate tab or create a portable Godot project | SVG and Animate support covers the features listed in the import report. |
| Export PNG and Flatten to One Layer | File | Render the visible frame on a transparent background | Maximum 8192 px on one side and 16,777,216 pixels overall. |
| [Add File](add-file.md) and Update SVG | Layers or File | Insert editable SVG, image layers or Animate artwork and compare revised SVGs | Preserve source IDs and review conversion warnings. |
| Fit Selection | Layers or Shift+F over the canvas | Center the view on selected artwork | F frames the entire scene. |
| Library | Library dock or More | Reuse artwork, save a Figure, insert a linked or independent copy | Edit linked content in the original or make it independent. |
| Document | More | Check links, inspect IDs and move artwork | Test reparenting on a copy. |
| + Figure / Create Figure with skeleton | Layers / Bones | Add an independent art group and native Skeleton2D | Start in a 2D scene. |
| Bone chain, Joints · rest | Bones | Create bones and set their rest positions | Changing rest affects rig setup. |
| Bind, FK · pose | Bones | Attach art and preview bone rotation | Apply the preview to persist it. |
| Warp · lattice | Deform | Bend several layers with a shared grid | Edits that fold cells can be limited or rejected. |
| Mesh and weights | Deform | Assign a silhouette mesh and paint bone weights | Bone weight painting requires multiple bones. |
| Influences, Heat, Soft path | Deform | Set anchors, seams or local influence | The source and guide must be valid in the same Figure. |
| Stitches | Connections | Match sections of two outlines | Check direction, endpoints and the result warning. |
| T/Y fork, Sliding seam, Join endpoints | Connections | Attach a branch, slide along a guide or change the actual contour | Pick the source path first. A join changes the path topology. |
| AutoPatch | Connections | Control stroke overlaps with a fill | Use separate drawings for the stroke and closed fill. |
| Surface | Deform | Paint height and attach overlays | Requires a valid closed support. Rebind after topology changes. |
| Shape key, Group key | Motion | Record one correction or a shared change across drawings | Finish or discard the group draft before switching modes. |
| Parameters · 1D | Motion | Show parameter sliders in the dock | Editing protected poses may require leaving preview. |
| Motors | Motion | Drive a parameter automatically | A preview can override manual input. |
| XY field | Motion | Interpolate recorded poses over two axes | The time-clip baker does not cover this field. |
| Clips | Timeline button or Motion | Scrub, record keys, swap drawing variants, preview events and audio | Check the selected track and current frame before inserting a key. |
| Game… | Timeline | Assign track ranges to game actions | One owner per track. |
| Bake… | Timeline | Bake supported motion into a Godot animation | Limited to supported time-driven deformation. Check [limitations](limitations.md). |

## Keyboard and pointer

| Input | Effect |
| --- | --- |
| **F** | Fit artwork in Edit |
| **Alt+V**, **Alt+R**, **Alt+L** | Select, rectangular selection, lasso |
| **Alt+↑** | Select the parent |
| **Alt+G**, **N** | Transform, Nodes |
| **Alt+M** | Toggle snapping in Pen, Nodes in Base, Rectangle or Ellipse |
| **W** in Nodes | Open or hide Line & shape. A pending join or point link keeps control until it completes or is cancelled. |
| **Delete** on the canvas | Remove the active width marker or a single selected anchor, or step back in Pen. A whole-layer selection keeps Godot’s confirmation. |
| **Enter**, **Esc** | Finish a path or bone chain, cancel a gesture. After cancelling a width drag, press Esc again to return to Nodes. |
| **Ctrl+Z**, **Ctrl+Shift+Z** or **Ctrl+Y** | Undo, redo in the scene history |
| **Shift** / **Ctrl** with box select | Add to / subtract from the selection |
| **Alt** / **Ctrl+Alt** and drag from an anchor | Create the outgoing / incoming handle |
| **Shift** in Line or Pen | Snap to the nearest 45° step, including horizontal and vertical |
| Drag a segment in Nodes, double-click a segment | Bend the curve, insert a point while keeping the curve intact |
| Right-click while adding anchors in Pen, right-click a node in Nodes | Remove the most recent new anchor, open the node menu |
| **Ctrl+click** on a Warp node | Pin or release a lattice node |
| Left / right button, **Shift** in the weights brush | Add, erase or smooth weights |
| **Ctrl+S**, **F6**, **F5**, **F8** | Godot defaults for save, run current scene, run project and stop |
| **Space** in the running test project | Blink the left Mole instance |
