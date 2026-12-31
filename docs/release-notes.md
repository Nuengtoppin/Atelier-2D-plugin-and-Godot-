# Atelier 2D 0.27.0-alpha.9

Public development alpha for Godot 4.7.2. [Test results and remaining work](manual-qa.md)

### Alpha.9 · Elastic paths in resized game windows

Dragging a soft line now picks up its visible end when the game window is scaled or has margins. At 75% scale, clicking empty space could previously grab the line. The fix keeps the existing Edit controls, physics and saved scenes unchanged.

**По-русски.** После изменения размера окна игры эластичную линию снова можно взять за видимый конец. При масштабе 75% она больше не захватывается за пустое место. Настройки физики и формат сцен прежние.

[Targeted checks / Проверка захвата](manual-qa.md#elastic-path-input) · Automated input only. Ручная приёмка с мышью и пером впереди.

### Alpha.8 · Library import, Warp keys and Layers

- **Library → Assets → Project files → Add files to Library…** copies SVG, PNG or JPEG files into a project folder you choose. Existing names and files already in the project are skipped. A report lists omissions and errors. Inserting a drawing remains a separate scene action.
- **Remove Warp** and **Inspector → Influences…** now identify a member that still owns a strength channel. This protects shared grids even when another member is selected. In **Motion → Group key**, you can unlink a detached channel from its parameter with Undo and Redo.
- **Layers** search matches the visible editor translation and the original F2 name. Edit reuses a fill mesh only for identical posed rings and winding. Selection rejects distant mesh hits early. Moving a frame avoids a redundant redraw.

**По-русски.** В библиотеке появилась команда добавления SVG, PNG и JPEG в выбранную папку проекта. Занятые имена пропускаются. Снятие Warp учитывает ключи всех участников. Оставшееся без решётки свойство можно снять через параметры. Поиск понимает «Вверх» и исходное имя `Up`. В сценах со сложными заливками быстрее работают выбор и перенос рамки.

**Limits / Ограничения.** A raw desktop drop can still overwrite a project file through Godot. Use the [Library command](add-file.md#add-files-to-library). Перетаскивание из ОС в окно Godot по-прежнему может заменить файл. Ctrl+Z в сцене его не вернёт. Large scenes still show measurable input delay. [Targeted checks and timings / Проверки и замеры](manual-qa.md#library-import-warp-keys-and-layers) used simulated input. Ручная приёмка художником впереди.

### Alpha.7 · Selection fixes

- When several visible targets overlap inside a selected group frame, the right-click menu now offers **Under cursor**. Choosing a row checks the hit again in case a drawing has moved or become locked.
- Opening an existing shared Warp from **Inspector → Influences…** keeps the current selection when the selected drawings belong to that Warp. A selected path stays selected. Opening the assignment adds no Undo step.
- Updated the checks for Pen gestures, path selection, the Layers menu and saved XY cards. The linked-scene check now verifies the original Bézier controls and compares geometry at a consistent bone angle across platforms. Runtime geometry and the Library file format are unchanged.

**Review.** The alpha.7 smoke check recorded 24 passes in English and 24 in Russian on Windows with Godot Standard 4.7.2. Input was simulated. The [QA log](manual-qa.md#selection-fixes) separates these checks from the earlier Windows and Linux regression. Artist acceptance is pending. [Known limitations](limitations.md) still apply.

**По-русски.** Внутри рамки выделенной группы снова можно выбрать перекрывающиеся контуры через «Под курсором». При открытии общей сетки Warp из «Влияний» сохраняется выделение рисунков или отдельного контура. Проверки на русском и английском прошли с программным вводом. Художник ещё не проверял эту сборку вручную.

### Alpha.6 · Mesh brushes, Inspector and keyforms

- **Pose · bend** accepts a press inside a triangle. Drag, expand or contract from that point. The circle shows the falloff radius and grows to reach a vertex on a sparse mesh. Rotating the owner keeps the radius stable. Esc or right-click cancels. One completed change takes one Undo.
- **Inspector → Influences…** shows the current owner, members, sources and lock reasons. An inactive effect and a zero Warp mask have distinct states. Edit opens the existing assignment. Switching to 2D after removing a PNG from the mesh no longer follows a stale row.
- **Mesh keys** use one existing Figure parameter per mesh. Keys store vertex offsets relative to the base pose. Neutral adds zero. Playback shares the resulting mesh with the drawings and seam anchors, leaving the saved pose and triangulation intact. A missing or ambiguous source, mismatched topology or invalid sample falls back to the base pose.
- A triangle can turn inside out between two valid keys. Atelier checks the interval, identifies the face and limits the contribution before collapse. Moving bones trigger a new check. Distant parts can still overlap. Driving one mesh with multiple parameters remains a [concept](future-concepts.md#p3).

**QA tools.** Added the missing ruler test UID and updated the canvas profiler to measure the layer walk with hover setup in place.

**Review.** The focused regression recorded 169 PASS, 0 FAIL and 0 skips across 22 headless runs. Separate GPU checks used synthetic input in Edit, saved and reopened the scene and compared it with F6. On the GTX 1070 sleeve test with two bones, a seam and Warp, p95 from injected motion to frame completion was 34.09 ms in the initial run and 39.63 ms in the release smoke. Physical mouse, pen and live Cubism checks are pending. [Test conditions and limits](manual-qa.md#mesh-and-inspector)

**По-русски.** В режиме «Поза · изгиб» можно тянуть внутри грани, расширять и сжимать сетку. В Inspector видны реальные назначения и причины блокировки. Ключи сетки записываются на одном параметре Figure. Защита от складывания работает между ключами и при движении костей. [Инструкция](deform-gestures.md#кисть-и-ключ-сетки) · [QA и ограничения](manual-qa.md#mesh-and-inspector). Ручная приёмка впереди.

### Alpha.5 · Drawing, Rig and seams

- Move a shared Rest joint without losing Bone2D scale, skew, reflection or pose offsets. An outline keeps the selected bone visible against similar colors.
- Picking B now shows the actual seam endpoints. A Travel channel blocks detaching, retargeting and modes that would strand its keys. To discard it deliberately use **Parameters → Seam travel → Remove property**. Scissors explains the same guard. Attraction still moves A toward B.
- A static closed figure eight keeps one editable path and one shared fill. Rendering and picking use the same winding mesh, avoiding duplicate opacity on overlapping loops. **Shift+Bucket** still traces a bounded face between separate open strokes on one editable layer. [Examples](artwork-layers.md)
- Stroke cuts preserve width and opacity transitions at the tips. Rectangular and elliptical cutouts keep editable curves. Import recognizes unambiguous nested Animate Punch openings.

- Recall a Pencil or Brush fill preset from Library for the next gesture. The shelf is local to the project.
- Cycle White, Checkerboard and Godot beside the ruler. Toggle **Grid** and **Grid Snap** independently. The curve magnet keeps its own targets.
- Choose linear, smooth or Gaussian falloff independently for fill and stroke gradients. Adjust opacity at each color stop.
- Open **Select → Scissors** to split a stroke or cut a simple solid fill. [Supported targets and import limits](scissors.md) apply. Ambiguous Animate openings still need inspection.
- The Russian style target now reads **Выделено** beside **Выбор**. See the [combined review](manual-qa.md).

**Limits and review.** Cut a solid fill before assigning a gradient. Scissors still protects gradient, rigged and animated targets. Live Rig and Warp self-intersections remain outside static fill support. Edit redraw slowed at 40–100 layers in a synthetic workload. One concurrent QA run crashed with two scripts controlling Edit. A single active script did not reproduce it. Physical mouse and tablet review is pending. [Future concepts](future-concepts.md) are discussion topics.

### Published alpha.4 · First bend with Select

Press **V** and pull a straight segment. Atelier builds a quadratic arc and stores it as a cubic Bézier. A diagonal pull no longer creates a hook at the end. The Nodes label now shows **N**. Pen gestures are unchanged.

On a 336 px vertical line, the measured results were close to the saved Animate 2024 XFL reference. The diagonal case deliberately limits overshoot.

| Gesture | Atelier | Animate 2024 |
| --- | ---: | ---: |
| Center pull of 28 px, tangent angle from vertical | 18.43° | 18.28° |
| Center pull of 84 px, tangent angle from vertical | 45° | 44.75° |
| Pull of 56 px from 42 px below the top, peak deflection | 35 px | 34.18 px |

Simple translucent round strokes no longer darken where the stroke overlaps itself at a bend. An extreme pull of 150 px along and 40 px across left one darker edge pixel at 4 of 16 subpixel positions with antialiasing enabled. Dense folds remain a limitation.

### Warp

On a 3×3 base, a Bézier 2×2 anchor keeps moving its base node after the first tangent edit. The measured sample moved 15 units both before and after moving a tangent and returning it to rest. Reloading a saved nonzero anchor offset preserved the previous 12-unit result. See [Warp checks](bezier-warp.md). C1 smoothing across patch boundaries is deferred.

## Atelier 2D 0.27.0-alpha.3

Public development alpha for Godot 4.7.2. See the [focused regression and open checks](manual-qa.md).

- **Drawing** — Line drags produce independent two-point segments. V bends a segment without moving its endpoints. Pen supports a closing tangent and filters small release movements. Width and alpha can be adjusted locally.
- **Color** — I samples RGBA from fills, strokes and visible PNG pixels. Apply on the next click or Shift-click for direct transfer. Opening the Bucket color picker no longer applies brush stroke settings to a selected path.
- **Layers** — frame movement after path selection, scoped double-clicks, visibility and lock history, group selection and hover performance improved.
- **Deformation** — Layers shows deformer membership and opens existing controls. Warp grips respond at the fold limit. Seam checks cover ordered targets, cancellation, commit and reopening.

### Import limits and Library plans

Inspect holes and pivots after conversion. Tweened motion may differ, and a missing bitmap can leave gaps. SWF is unsupported. Automated import and linked-symbol checks cover shared source edits. Storing arbitrary external files and folders in Library and repeatedly placing independent copies is planned for a future patch. Manual verification is pending.

## Atelier 2D 0.27.0-alpha.2

**Public development alpha, 29 December 2026.** The source integrates drawing, rig, deformer, seam and workspace refinement. Godot 4.7.2; GDScript; Compatibility renderer. This is not a beta or a promise of production readiness.

- Draw: common Shape settings, direct curve and segment editing, adjustable width/opacity, region fill, brush/eraser improvements, artist layer scope and transform frame.
- Rig: explicit binding targets, bone-angle handling, corrective rest/pose visibility, clearer detach/refusal messages.
- Deform: Bézier Warp grips, cancellation/release handling and Surface projection/raster boundaries.
- Seams: ordered A/B targets, preview and explicit completion; AutoPatch remains a different operation.
- Workspace: Godot-style rulers and measurement, canvas mirror, 1D/XY docking, independent scrolling/opacity and narrow-layout handling.

Verification: integrated source code candidate 0dc1f568 passed 506 assertions across final joint and targeted reruns (298 EN, 208 RU), counting successful checks rather than claiming every initial run was green. Additional final EN rig check: 9 PASS. At 150% scaling the workspace smoke test showed pins within the drawable area; long Russian labels may elide. A real user confirmed magnet, basic curve editing and basic Warp. Several remaining issues were observed; seams, Surface and parameter keys were not manually accepted. Complex linked Warp cases had frame/input costs above simpler cases; no 60 FPS guarantee.

[Manual QA and unresolved work](manual-qa.md) · [Artist guide](README.md) · [Contributing](../CONTRIBUTING.md).

**По-русски:** альфа.2 объединяет доработки рисовалки, рига, деформеров, швов и рабочего пространства. Автотесты не заменяют ручную проверку. Приоритеты следующего патча и результаты ручной проверки приведены в [QA](manual-qa.md).

---
# Atelier 2D 0.27.0-alpha.1

**Public alpha.** The current source targets Godot 4.7.2 Standard or .NET. The development status is deliberately alpha: workflows, editing gestures and scene behavior are still being refined. Older beta releases remain available as historical snapshots; their stability labels do not imply that this development version is complete.

## Current work

- Straight-line creation and curve editing, selection across visible editable layers, layer context operations and multi-object transforms.
- Direct canvas stitch selection, Bézier Warp editing grids with internal controls, and a more explicit view of the existing deformation assignments.
- Compact XY and 1D pinned parameter layout with configurable frame opacity and scrolling above the timeline.
- Layers expose an independent Figure command, rename and explicit isolation. New layer placement follows the selected drawing's folder; clipboard operations respect the selected depth. Multi-selection keeps its transform frame's orientation and can move by its empty interior or handle; object flips and mirrored view are different commands.
- New Warp cages start in Bezier mode. The 2x2 and 3x3 control grids have shared internal edges; older saved cages keep their existing representation. Cancel and Undo remain separate operations.
- Point, span, sliding and elastic stitches use visible source/guide picking. AutoPatch remains a visibility operation; elastic stitch uses the existing runtime soft-path system. The Inspector reports assigned effects, parameters and animation tracks, not arbitrary future script writes.

## Verification and limits

The initial integrated source was exercised by 202 EN headless suites (1,053 passing assertions; three outdated gesture/menu expectations initially failed) and 29 targeted RU graphical suites (276 passing assertions, one input-harness failure and its blocked playback prerequisite). The affected scenarios were then repaired and rerun in EN and RU without skipping their assertions. The menu adjustment keeps common commands at the top level; legacy multi-anchor curve tests now use Pen, not Line. The graphical palette test now moves the pointer before selecting its real popup. Tests use disposable projects and the Windows Godot 4.7.2 Standard editor; the final candidate repeats the changed paths.

In the specific GTX 1070 Bezier-drag benchmark, median input handling was approximately 2.1 ms, and the measured frame median was 16.4 ms (p95 19 ms). This is not a guarantee for every document. Surface has a height/relief mesh and drawing projection; escaped triangles reported during exploration were not reproduced by the targeted checks. It is not a general 3D cloth solver. These changes do not claim complete parity with Animate or Live2D.

- Read the [current artist guide](README.md), [known limits](limitations.md) and [workspace checks](workspace-checks.md). F5 runs the project's main demonstration; F6 runs the open scene. Experimental authoring behavior is not a guarantee of production compatibility.

The current source is available from [main](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-). The separate plugin and example-project ZIPs must be built from the same tested commit. Never overwrite the assets of a historical release.

**По-русски:** это публичная альфа, версия 0.27.0-alpha.1. Основная задача — удобная повседневная рисовалка в Godot, устойчивые деформации и понятные параметры. Старые беты сохранены в истории. Остаются ограничения и необходима проверка художниками.

---


# Atelier 2D v0.26.0-beta.2

**Public beta for Godot 4.7.2.** Atelier adds an Edit workspace for drawing Bézier paths, rigging them with bones and correcting curves in a pose. Expect rough edges. Please test on a copy of your project.

**No Python or build tools required.** Both ZIPs use GDScript. Tested on Windows 11 with Godot 4.7.2 Standard and .NET using the Compatibility renderer. Choose Standard to run the plugin without the .NET SDK. The interface follows Godot’s editor language for English and Russian. Other languages fall back to English.

## Downloads

- **[Test project](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/releases/download/v0.26.0-beta.2/Atelier2D-0.26.0-beta.2-test-project.zip)** — extract into a new folder, import `project.godot` and open **Edit**. Start here to try the beta.
- **[Plugin only](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/releases/download/v0.26.0-beta.2/Atelier2D-0.26.0-beta.2-plugin.zip)** — copy `addons/atelier` into your project and enable Atelier 2D under **Project Settings → Plugins**.
- **[SHA256SUMS.txt](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/releases/download/v0.26.0-beta.2/SHA256SUMS.txt)** — checksums for both ZIPs.

## What changed in Beta 2

- The test project and the tagged source now use the same `examples/` paths. The project root in Godot shows `addons/`, `examples/`, `samples/`, `README.md` and `Workshop.tscn`.
- Both ZIPs exclude development checks, build scripts and local reports. The plugin ZIP keeps its existing `addons/atelier/` path.
- The editor features and known limitations carry over from Beta 1. This update focuses on project organization and installation.

**Upgrading?** Extract the test project into a fresh directory. Keep your edited scenes and artwork. See the [Beta 1 path map](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/blob/v0.26.0-beta.2/docs/structure.md#upgrading-from-beta-1) if you reference the old examples. For an existing game, back it up, close Godot and replace only the `addons/atelier/` folder.

## What to test

| Test scene | Try this |
| --- | --- |
| Tie · `examples/Tie/Tie.tscn` | Bend the second bone by 15°, reset the pose and move the center of the Warp grid. Check the stripe against the fabric. |
| Mole · `examples/Mole/Studio.tscn` | Compare frames 13 and 19 in Studio. Press F5 and check that the left character can blink while the right one is paused. |
| Sleeve · `examples/Sleeve/PoseSleeveDemo.tscn` | Adjust a Bézier handle at 20° and compare the result with the 0° and 40° poses. |

## Known issues

- The Tie stripe can report an invalid stitch and fall back to its original shape.
- Eye variants can overlap before choosing a frame in Studio. Click the ruler on frame 13.
- Copying Studio as a library template can fail. Use **Save Scene As…**.
- Reparenting animated nodes needs manual verification. SVG support is partial and Animate import is experimental.

[Step-by-step tests](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/blob/v0.26.0-beta.2/docs/beta-tests.md) · [Artist guide](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/blob/v0.26.0-beta.2/docs/README.md) · [Known limits](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/blob/v0.26.0-beta.2/docs/limitations.md)

[Report a bug](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/issues) with your Godot version, OS, scene, frame or angle, and steps to reproduce it.

**По-русски** · Для работы достаточно Godot 4.7.2 Standard. Python и .NET SDK устанавливать не нужно. Чтобы попробовать галстук, крота и рукав, скачайте [проект со стендами](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/releases/download/v0.26.0-beta.2/Atelier2D-0.26.0-beta.2-test-project.zip) и импортируйте `project.godot`. Все три сцены находятся в папке `examples/`.
