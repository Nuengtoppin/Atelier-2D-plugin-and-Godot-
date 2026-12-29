# Edit command map

## Tools in this checkout

The [palette](../addons/atelier/editor/tool_palette.gd) owns one `Command` per ID. The group arrow opens its menu, including disabled reasons. The active tool takes precedence on the group button. After it exits the button shows the last explicit choice for that project. Godot editor metadata stores this preference.

| Group | Command IDs | What to expect |
| --- | --- | --- |
| select | `pick`, `frame`, `marquee`, `lasso`, `parent`, `outer` | Click a target, draw a box or a lasso at the current depth, or step up the hierarchy. Transform requires whole-layer scope. |
| pen | `line`, `pen`, `pencil`, `form`, `outline` | Drag in Line to draw a separate segment or click to extend a polyline until Enter. Pen and Closed path draw Bézier paths. Closed path uses the Fill switch to choose between `form` and `outline`. **+ Path** keeps the current preset on this layer. The Layers menu has separate commands to create a new layer. |
| nodes | `nodes`, `width`, `taper` | Tangent type affects handles. Taper zeroes width at an open stroke’s selected anchor. **Width · α** and **W** share the same profile. Its markers control the span of a width or opacity edit. |
| shapes | `rectangle`, `ellipse` | The destination field determines whether the drag adds a layer or appends a compatible path. |
| color | `bucket`, `dropper`, `fill`, `stroke`, `gradient` | Bucket works at the pointer. The fill toggle acts on the selected shape. Stroke selects a paint channel. The gradient command opens its existing type picker. |
| erase | `erase_path` | Arms the selected path. Drag across its centerline or click **Delete whole path**. |
| bones | `chain`, `branch`, `joint`, `bind`, `pose`, `bones`, `create_figure` | Chain, parent selection, rest joints, binding and FK share Rig. The eye controls bone visibility during selection. |
| deform | `warp`, `weights`, `surface`, `fx`, `soft`, `heat` | Warp and Mesh work on layers. The first Warp entry can create a cage. The Effects card can reveal an existing shared cage. Soft opens settings without enabling simulation. |
| connections | `joins`, `stitch_points`, `stitch_edges`, `stitch_fork`, `slide`, `patch`, `magnet`, `join` | Magnet attracts the pointer, Join changes topology, a stitch persists a relation, and AutoPatch changes visibility. Select the source and guide directly on canvas with Shift; point, span, slide and elastic connections are separate from AutoPatch. T/Y needs two open paths on one layer. |
| motion | `keys`, `group_keys`, `parameters`, `xy`, `motors`, `clips` | Choose the record target or start a preview explicitly. The Parameters action opens the dock. The footer Timeline button uses the same clips editor. |
| navigation | `hand`, `zoom`, `fit` | Temporary pan and wheel zoom leave the drawing tool in place. Fit requires an idle canvas. Ruler and mirrored view affect only the canvas; object flips are transform commands. |

**Presets.** Draw, Rig, Deform and Motion bring the corresponding families into view and highlight their arrows. Motion also highlights Timeline. A preset click never starts playback, assigns a deformation, switches tools or discards a pending edit. Use the group arrow from any preset. Use Done or Cancel for a draft, Exit for a clip and Apply or Reset for FK.

**Dispatch.** A button and its menu call `EditScreen.invoke`. Existing shortcuts use that same entry for palette commands. [Tool actions](../addons/atelier/editor/tool_actions.gd) adapt one-shot commands and sub-tools to existing handlers. `Workspace.path_scope_reason` participates in preflight before cancelling a gesture and guards the operation again at its owner. `EditScreen.choose` switches tools. `EditScreen.route` forwards canvas input only to the current owner.

**Control lifetime.** [WorkspaceToolbar](../addons/atelier/editor/workspace_toolbar.gd) borrows real controls for the top row, More, the exit area and the footer. It restores parent and index in reverse order when Edit closes. Right-side Inspector and Parameters remain Godot docks. In Edit, six existing panels own their primary controls in the upper row. More reveals their advanced controls. Its labels for Mesh and Warp are **Mesh…** and **Cage…**. The status bar shows the active panel’s own message. The lower panel remains available for motion editors such as Timeline. Leaving Edit returns each panel to Godot’s original tab container.

**Manual mesh.** [Weights](../addons/atelier/editor/weights.gd) owns the unfinished outline. Esc and the first Undo clear it without editing the layer. Enter and a click on the first vertex build through the same function as Done. Done leaves the tool only after a successful build. [WindowArtist](../tests/godot/window_artist_check.gd) verifies the incomplete outline, a preset change, both cancellation paths and a four-vertex commit with one Undo.

**Narrow windows.** Godot 4.7 uses the translated screen title to size the entire editor. [EditTab](../addons/atelier/editor/edit_tab.gd) checks the identity of Atelier’s own stock button. If its full caption would push the right dock offscreen, it keeps the icon visible and moves the caption into a tooltip. The button text must remain `Edit` because Godot looks up that text when switching screens by name. Widening the window or unloading Edit restores the original appearance. Unknown title bar layouts and customized buttons are left alone. Native 2D still has its own minimum width. The test in [Edit19](../tests/godot/edit19_layout_check.gd) checks the edge of the dock area as well as the drawing canvas.

**History.** [WorkspaceHistory](../addons/atelier/editor/workspace_history.gd) offers cancellation before native scene history. Godot 4.7 handles committed Undo and Redo through the discovered Scene menu shortcuts. If unavailable, the matching toolbar button stays disabled. A held key or preview keeps its own explicit exit. Test both a real Ctrl+Z and a toolbar click.

### Choosing a target

- Choose a layer in the tree to work on that layer. Choose Path, Fill or Stroke in the selection control to address a contour. Shift toggles one item or adds an area. Ctrl subtracts. Alt picks a parent. Right click to resolve an overlap. Double click a path for Nodes and use Alt+Up to step out.
- In Pen, click for a corner or drag at least 7 screen pixels to pull a handle. Double-click the growing end to finish an open path. Click its starting anchor to close it. Right-click while drawing to undo the most recent point added in this session.
- In Nodes, pull the middle of a straight segment at least 7 screen pixels to bend it. Double-click a segment to insert a node. A double-click within an existing node’s hit area selects it. Right-click a node and choose Delete node to remove it.
- In Nodes drag a box from empty space or hold Ctrl to draw a lasso. Shift adds, Alt subtracts. A point has a tangent type and a separate width. A corner preserves the stroke width. Taper preserves the tangents.
- Choose an editable path to change its style. Check the target above the canvas before painting. New paths use brush defaults. A shape key writes to its own sample. With multiple selected paths, the native Inspector reports common and differing fields.
- A selected contour cannot implicitly promote its layer to Warp, Mesh or Bind. Select the layer in the tree to perform those operations. Use the existing Warp card to see which drawings share its cage.
- PNG and JPEG layers hold images. The vector tools work on paths. Eraser cuts a section of a plain open stroke. Whole-path deletion requires a separate click. The Layers menu and the pen group have different destinations, shown above.
- Esc ends the live gesture before a scene Undo. Ctrl+S writes the scene. The palette and the editor layout stay in editor metadata. The four preset buttons have no effect on a saved document.

## Original entry points and owner contracts

The starting point for the workspace change is `5d6aa64`. The table records the entry points found there, including tools that used to require a specific tab. File names refer to the [Edit screen](../addons/atelier/editor/edit_screen.gd) and its sibling scripts. The scene format, runtime class names and serialized IDs do not depend on these captions.

| Operation | Original entry and requirement | Owner and effect |
| --- | --- | --- |
| Select, rectangle, lasso | Left strip, Alt+V / Alt+R / Alt+L. A Node2D scene suffices | `workspace.run` → `selection.gd`. Object roots and hit depth live here. Shift toggles a click or adds a region. Ctrl subtracts. Alt picks a parent. Alt+Up goes up. Right click resolves overlaps. |
| Transform | Alt+G or handles on an eligible selection. X/Y opens numerical bounds | `selection.frame_allowed` and `frame.gd`. Drag about the opposite handle, Alt about the pivot. Shift constrains a move, rotation or scale. |
| Pen and path intent | Pen, or Line / Outline / Form in Layers. A writable drawing or a destination for a new one | `pen.gd` owns the path, draft and finish. `begin_creation` chooses an open stroke, closed outline or filled path. The original Layers shortcuts call `workspace.run("new")` first. |
| Pencil and primitives | Left strip or Layers. Drag, right click for Pencil options | `artist_layers.begin_primitive` → `primitive_input`. Pencil can append a stroke or a separate round brush fill to a local drawing. The original rectangle and ellipse create a drawing on release. |
| Nodes and width | N on canvas with a writable vector layer. Path picker, tangent mode, point and segment menus | `nodes.gd` owns anchors, handles, segments and node regions. On blank space drag for a box, Ctrl for lasso, Shift adds, Alt subtracts. Shift+Alt extends a range of segments. Node tangents and width taper are separate edits. `line_style.gd` owns the stroke profile. |
| Style and paint | Pen controls, swatches, bucket, eyedropper and gradient handles | `pen.style_owner` and `style_target` resolve one path or a line key sample. `pen.brush` stores defaults. During Line or Closed path creation, stroke color and width affect the current path and brush. Caps and joins affect the next stroke. The editor accepts 0–1024 px in 0.01 px steps and preserves a path’s original width on color-only edits. `drawing_strip.gd` and `canvas_color_tools.gd` reuse this target. The bucket needs an existing paintable region. Imported images are not editable vector paths. |
| Erase path | A single eligible local contour, no active gesture | `artist_layers.erase_reason` guards linked, imported, compound or bound paths. Drag with a screen-space radius to split one plain open centerline. **Delete whole path** calls `erase_path` explicitly. Each action keeps the layer and takes one Undo. |
| Magnet and topology | Pen, Nodes in Base, Rectangle or Ellipse, Alt+M. Hidden paths are skipped. Right click an eligible endpoint in Nodes for a join | `snap.gd` temporarily attracts the pointer. `nodes.join_input` and `topology.gd` handle an explicit endpoint edit. A snap does not create a lasting connection. |
| Bone chain, branch, joint, bind, FK | Rig strip, unlocked Figure with a skeleton. Branch chooses an existing parent tip | `rig.select` and `rig.choose_branch`. Rest changes, binding and pose preview have separate lifetimes. Apply or Reset ends FK. There is no separate IK command in this catalog. |
| Warp, Mesh and weights | Deform strip, eligible drawing roots or weight owner | `warp_tool.open` can attach a lattice to drawings. `weights.prepare_selection` resolves a layer. `design.activate("mesh")` enters weight painting when available. Picking a contour alone does not establish a per-contour deformation scope. |
| Surface, Soft and temperature | Surface page or Influences on an editable vector drawing | `surface_tool.gd` handles surface and decal picks. `design.change_part` selects the Influences section. Heat targets existing assignments to a seam, warp, bones or physics. Soft owns the grab. Both tools keep their [whole path slider](../tests/godot/whole_path_check.gd) in the upper row. More holds material details such as stretch resistance. |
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
