# Artist guide

**Willow and Wave** · [Запуск и изменения](willow.md) · [Quick start in English](willow.md#quick-start-in-english) · [Illustrated workflows / Наглядная инструкция](willow-workflows.md) · [Контуры и анимация](live-ink.md) · [Весь контур](temperature-b2.md) · [Проверки и ограничения](windows-acceptance.md) · [Поправка текущей позы](pose-correction.md)

**Earlier Edit preview** · [Sprout from a blank Workshop to playback](../examples/Sprout/README.md) · [Changes and known issues / Что работает и что осталось](edit-preview.md)

**Public alpha (0.27.0-alpha.9)** · Open the test project directly in Godot 4.7.2 Standard or .NET. The plugin is enabled. No Python installation is needed. [Scene locations and upgrades](structure.md)

[Overview](../README.md) · [Tools and keys](tools.md) · [Beta tests](beta-tests.md) · [Troubleshooting](limitations.md)

[Elastic path input / Захват эластичной линии](manual-qa.md#elastic-path-input) · [Library, Warp and Layers / Библиотека, Warp и слои](manual-qa.md#library-import-warp-keys-and-layers) · [Selection fixes / Исправления выделения](manual-qa.md#selection-fixes) · [Mesh brushes and keyforms](manual-qa.md#mesh-and-inspector) · [Кисть и ключ сетки](deform-gestures.md#кисть-и-ключ-сетки) · [Release notes](release-notes.md)

## From drawing to game

In this checkout the [tool groups](tools.md) stay on the left in every view. Use a group arrow to pick its tool. The [workspace walkthrough](workspace-checks.md) covers the menu, drag, key and playback checks. Earlier preview images show the previous layout.

[От холста до игровой сцены](canvas-artist.md) · Draw, Rig, Deform, Surface Ink, Motion and camera framing. [Отчёт проверки](canvas-qa.md)

Run `./tools/ArtistDemo.ps1 -Godot <path-to-Godot>` from the checkout for a practice project. Use [Look](../examples/Look/README.md) for independent head and gaze controls in one clip. Press F5 to see the linked Actor in motion.

Follow [Daisy](../examples/Daisy/README.md) to compare a rigged flower with its stationary copy, edit a smile and replay the same Godot animation. See the [acceptance plan](pipeline-acceptance.md) for automated and manual checks.

## Arrange controls in Edit

Use **Pin on canvas** from a parameter menu or the pin on an XY card.
Drag its title up or down to reorder, toward either edge to dock, or toward
the centre to float. Two adjacent compact XY cards share a 1D column; a
vertical drag from either slot stays in that column. Esc cancels the drag.
Scroll each column independently above the Timeline. In a very narrow
canvas both columns temporarily share one scrollable lane; widening restores
their original left/right membership.
Use **Hide pins** to hide all pinned controls without unpinning them; **×**
unpins one. The **Frame** percentage next to Hide pins also works when only
XY cards are pinned. It changes the card background, border and shadow, not
parameter values or the visibility of the handles.
A clip XY card opens the larger field editor on double-click; it is not a
second parameter. Layout belongs to the local editor per Figure in a saved scene.

## Open artwork

In **Edit → File** choose **[Open File…](open-artwork.md)** to start a new tab from SVG, FLA, XFL, PNG or JPEG. **Open as Project…** creates a separate project with the plugin enabled. Use **Add File…** to place artwork into a scene you are already editing.

## Start with a blank drawing

1. Open a copy of `Workshop.tscn` in the test project. In your own project, create and save a scene with a **Node2D** root. Enable Atelier in **Project Settings → Plugins**.
2. In **Edit**, click **+ Figure** in Layers to create an independent artwork group. A Figure groups layers and a native skeleton; it need not represent a person.
3. Choose **Drawing → Pen**. Place three anchors and drag as you place one to make a curve. Click the first anchor to close the path and enable fill if needed. To keep a stroke open, press **Enter**. Select an open path in the Pen list to continue it.
4. Focus the canvas and press **N**. Squares are anchors and circles are Bézier handles. Drag a segment to bend it or double-click to insert a point. Right-click a point to see its available operations.
5. Check the selected path above the canvas. Choose **Fill** or **Stroke** beside the swatches, then click a color. For a custom color click the matching well above the canvas, or use the HEX field in **More**. Drag to preview, close the picker and press **Ctrl+Z** once to undo the whole color change. Save the scene and reopen it.

## Draw and restyle

Choose **Shapes → Rectangle** or **Ellipse** and set the destination to **New layer**. Drag twice, then select the second shape to change its fill and width. The first keeps its colors. To start another path in the same layer, open the Drawing group and choose Line, Outline or Shape. Drag and release with Line for a separate straight segment. Click successive points with Line to draw a polyline and press Enter to finish. Use Pen for a multi-anchor Bézier path. Press **V** and drag the middle of a finished segment to bend it. In Select, press **I** to sample color and alpha, then click the destination. Shift-click applies directly. Esc removes the primitive selection frame without undoing the drawing. Use **More → Use for new paths** to copy the selected solid colors and width into the brush defaults.

Select a layer in **Layers**. With multiple layers selected the Inspector shows shared and differing properties. Choose one editable layer to change a shape. If it has several paths, click the path with the **Curve** target. For a separate fill between open strokes, see [area fill](artwork-layers.md).

For a gradient, choose the fill or stroke channel and change **Solid** to **Linear** or **Radial**. Choose a stop to adjust its color or percentage. Use **+** or **−** to add or remove a stop. Enable **Canvas handles** to drag the start and end or the center and radius. Hold **Alt** while dragging a centered radial focus. A plain swatch replaces the selected gradient with a solid color.

Beside the ruler, cycle **White → Checkerboard → Godot**. Godot shows the editor panel beneath the drawing. **More** retains gray, dark and custom colors. **Grid** shows guides. **Grid Snap** moves the selected frame by its pivot even with guides hidden. Set the interval in **More** with either switch on. At low zoom the effective interval doubles until lines are at least 10 px apart. The point and contour magnet has separate targets. View settings stay out of saved artwork, exports and playback.

With **Pencil** active, use **Library → Brushes** to recall a project-local preset for the next stroke. Use **+** to save and **−** to remove one. For cutting and openings, see [Scissors](scissors.md).

## Read the workspace

[Artwork layers, selection, fill and Library / Слои, выделение, заливка и библиотека](artwork-layers.md)

Use **Layers** to select a drawing by name or reveal a hidden parent. Use the Godot **Scene** tree for nodes and their hierarchy. Choose the selection target next to the top-left tools if a click selects a whole drawing when you need a single curve. A parent lock also protects its children. Double-click a layer name or press F2 to rename; right-click a group and choose Isolate, then Back to return. Add a new layer next to the selected drawing in its current folder. Select a group or layer to copy it; select a path to copy just that path.

Choose **Atelier Layers → + Add → [Add File…](add-file.md)** for SVG, PNG/JPEG or Animate artwork. Use **Reference…** for a drawing guide that stays out of the game. The **Library** also places scenes, saved drawings and SVGs. Keep SVG IDs stable across revisions and review **Update SVG…** before applying changes.

Select **Bones → Bone chain**, place the joints and press **Enter**. Use **Joints · rest** for the resting chain and **FK · pose** to preview a bend. Preview is temporary. **Apply FK** writes a change to the scene and **Reset pose** discards the preview. For a first weighted bend use the prepared [Tie test](beta-tests.md#tie--rig-and-deformation).

For a rigid binding, select one drawing, several drawings, a folder or a Figure. Choose **Bones → Bind**, check the target count and click the bone. Undo restores the selection’s previous bindings in one step. Apply or reset an FK preview before changing the selection. **Delete bone** in the rest tool checks references before removing a leaf bone.

For a sliding link, right-click the linked anchor in **Nodes** and choose **Link · properties…**. The **Seam** tab opens for that anchor. Adjust **Travel** there. If a parameter controls travel, use its slider in Parameters.

## Reuse artwork from the Library

To copy external SVG, PNG or JPEG files into the project, use **[Add files to Library…](add-file.md#add-files-to-library)**. The command skips occupied names. Direct desktop drops into Godot can overwrite files.

Use **Add File…** to insert artwork and **Open File…** for a separate tab.
In **Library**, choose a folder in Layers first and check **Into** before inserting.
Scene drawings and symbols live in the current scene. A drawing copy is independent.
To share vector shapes, select an original on the canvas, choose **⋯ → Create symbol**
and place an instance from Scene symbols. The same menu can detach an instance.

Project files stay in their existing folders. Search by name or choose a folder.
Insert a project image or editable curves explicitly. Use **Update SVG…** to review
changes to an existing import. Select a whole Figure and use **⋯** to save a new
scene. Open it separately, insert a linked instance, or insert an independent copy
at the scene root. Ordinary project scenes only open.

**Figure animations** opens an existing clip on the timeline. **Motion presets**
previews a curve on the selected Motors track. Use Assign in Motors to save it.

Select a PNG and a vector drawing (or its entire SVG folder) under the same parent
and press **Ctrl+G**. Expand the group to edit either element. Use **Move to parent**
on a child to take it out one level. Drop a nested layer on its Figure row or
in the empty list area to return it to the Figure root with draw order preserved.
Use **Ctrl+Shift+G** on an ordinary group to ungroup all its children.

## Choose where a curve edit goes

| Nodes mode | What changes | Use it for |
| --- | --- | --- |
| Base | The undeformed drawing | A correction shared by all poses |
| In pose · Base | The base while you see the posed result | A global correction judged at a bend |
| In pose · Key | One correction at the selected source value | A sleeve that pinches at 20° |

Choose a nonzero key value for a pose correction. Zero is protected. A small change is easier to solve near a seam. Check the neighboring keys after the edit. The preview can reject a change if several constraints compete for one anchor.

## From timeline to game

1. Select the Figure or one of its drawings and click **Timeline** at the bottom of Edit. Use **Track** to choose a target and **Key** to inspect values. The frame display starts at 1.
2. Click the ruler to preview a pose. Drawing tracks hold the current variant until the next key. **Exit preview** or **Exit** leaves the preview and restores the underlying drawing.
3. **Game… → + New action** lets you name a control, choose a frame range and assign free tracks. Click **Save action**. Each track belongs to one action at a time.
4. In the test project, run **F5**. The preconfigured actor uses `set_parameter("tilt", value)` and `play_action("blink")`. The sample code is in `examples/Mole/playground.gd`. The game uses the original Studio scene. Saving a practice copy leaves that reference unchanged.

## Language

Change **Editor → Editor Settings → Interface → Editor → Language** and restart Godot when prompted. The editor uses [Godot’s tool locale](https://docs.godotengine.org/en/4.7/classes/class_translationserver.html#class-translationserver-method-get-tool-locale). The running game uses the game locale. On a Russian system the game can therefore be in Russian while the editor is in English. Scene paths, imported IDs and authored track names keep their original spelling.
