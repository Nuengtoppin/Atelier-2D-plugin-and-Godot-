# Edit command map

The starting point for the workspace change is `5d6aa64`. The table records the entry points found there, including tools that used to require a specific tab. File names refer to the [Edit screen](../addons/atelier/editor/edit_screen.gd) and its sibling scripts. The scene format, runtime class names and serialized IDs do not depend on these captions.

| Operation | Original entry and requirement | Owner and effect |
| --- | --- | --- |
| Select, rectangle, lasso | Left strip, Alt+V / Alt+R / Alt+L. A Node2D scene suffices | `workspace.run` → `selection.gd`. Object roots and hit depth live here. Shift toggles a click or adds a region. Ctrl subtracts. Alt picks a parent. Alt+Up goes up. Right click resolves overlaps. |
| Transform | Alt+G or handles on an eligible selection. X/Y opens numerical bounds | `selection.frame_allowed` and `frame.gd`. Drag about the opposite handle, Alt about the pivot. Shift constrains a move, rotation or scale. |
| Pen and path intent | Pen, or Line / Outline / Form in Layers. A writable drawing or a destination for a new one | `pen.gd` owns the path, draft and finish. `begin_creation` chooses an open stroke, closed outline or filled path. The original Layers shortcuts call `workspace.run("new")` first. |
| Pencil and primitives | Left strip or Layers. Drag, right click for Pencil options | `artist_layers.begin_primitive` → `primitive_input`. Pencil can append to a local drawing. The original rectangle and ellipse create a drawing on release. |
| Nodes and width | N on canvas with a writable vector layer. Path picker, tangent mode, point and segment menus | `nodes.gd` owns anchors, handles, segments and node regions. On blank space drag for a box, Ctrl for lasso, Shift adds, Alt subtracts. Shift+Alt extends a range of segments. Node tangents and width taper are separate edits. `line_style.gd` owns the stroke profile. |
| Style and paint | Pen controls, swatches, bucket, eyedropper and gradient handles | `pen.style_owner` and `style_target` resolve one path or a line key sample. `pen.brush` stores defaults. `drawing_strip.gd` and `canvas_color_tools.gd` reuse this target. The bucket needs an existing paintable region. Imported images are not editable vector paths. |
| Erase path | A single eligible local contour, no active gesture | `artist_layers.erase_reason` guards linked, imported, compound or bound paths. `erase_path` removes the entire path in one transaction and keeps the layer. |
| Magnet and topology | Pen or Nodes, Alt+M. Right click an eligible endpoint in Nodes for a join | `snap.gd` temporarily attracts the pointer. `nodes.join_input` and `topology.gd` handle an explicit endpoint edit. A snap does not create a lasting connection. |
| Bone chain, branch, joint, bind, FK | Rig strip, unlocked Figure with a skeleton. Branch chooses an existing parent tip | `rig.select` and `rig.choose_branch`. Rest changes, binding and pose preview have separate lifetimes. Apply or Reset ends FK. There is no separate IK command in this catalog. |
| Warp, Mesh and weights | Deform strip, eligible drawing roots or weight owner | `warp_tool.open` can attach a lattice to drawings. `weights.prepare_selection` resolves a layer. `design.activate("mesh")` enters weight painting when available. Picking a contour alone does not establish a per-contour deformation scope. |
| Surface, Soft and temperature | Surface page or Influences on an editable vector drawing | `surface_tool.gd` handles surface and decal picks. `design.change_part` selects the Influences section. Heat targets existing assignments to a seam, warp, bones or physics. Soft owns its own grab. |
| Stitches, edges and forks | Joins on an eligible drawing | `joins.gd` has independent `pick`, `edge_pick` and `branch_pick` gestures. The four-anchor, two-edge and T/Y operations keep their own checks and previews. |
| Guide seam and AutoPatch | Influences or Patch with valid source and guide | `influences.bind_slide` records a guide constraint. `patch_tool.gd` controls coverage at the joint. Neither is an endpoint weld. |
| Shape and group keys | Motion strip, one editable Art or selected group roots | `keys.gd`, `group_keys.gd` and `workspace.gd` own editing, holding and releasing a key. The pose target in Nodes selects the destination of a write. |
| Parameter, XY, clip and motor | Parameters and Motion, available unlocked Figure | `design.gd` owns 1D and XY controls. `clips.open_timeline` starts explicit clip editing. Stop pauses playback. `edit_screen.leave_motion` restores the source pose. `motors.gd` owns its preview. |
| Pan, zoom, fit | Space+drag or middle mouse, wheel, F, Hand, Zoom | `edit_canvas.gd` owns the camera and local input. The wheel over another panel belongs to that panel. Fit requires an idle gesture. |
| Save, history and cancellation | Ctrl+S, Ctrl+Z, Ctrl+Shift+Z, Escape | `edit_screen.gesture_active`, `route` and `history` handle live previews. Godot owns committed history and the saved version. Avoid calling the underlying UndoRedo to implement a toolbar click. |
| File and docks | File, View, Layers, Library, Inspector, Parameters, Influences | `edit_screen.gd` routes to the existing import, export, reference and dock owners. Availability depends on the scene, current selection and protected edits. Opening a view has no reason to create a scene node. |

## Ownership checks for contributors

1. Resolve the current scene and selection again when executing a command. Visibility, locks, linked instances, held keys, FK and motion preview can change while a popup is open.
2. Keep the preset independent of the tool. A tool owns input until its normal release, cancel or explicit exit. Only an explicit editing action may open a protected preview.
3. Derive controls from the active owner. A button, menu item and shortcut should all reach the same operation. Keep local display preferences in editor metadata.
4. Retest both Edit and native 2D with [window events](windows-acceptance.md). Check anchors, incoming and outgoing handles, saved history version, redo, selection and camera separately.
