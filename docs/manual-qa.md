# Alpha.2 — manual QA and follow-up

29 December 2026 · Godot 4.7.2, Windows 11. Tested code candidate: 0dc1f568. This is a manual exploratory pass, not a full acceptance suite. Categories follow [CONTRIBUTING](../CONTRIBUTING.md): Bug, Incomplete, Usability, Observation; impact is separate.

| Area | Result / next step | Status |
| --- | --- | --- |
| Selection and layers | Individual path selection and F2 rename confirmed. Independent path transform is incomplete; group nesting drag needs review. Choosing content inside a selected group should be explicit and predictable. | PASS / Incomplete / Observation |
| Frame movement | New ordinary drawing layers sometimes show a transform frame but cannot be dragged; later the tester reported wider loss of drag input. Reproduce after tool transitions and Warp/Fill/Library actions. | Bug report, Major |
| Curves | Basic drawing and snapping passed. Reconsider default Line/Open Path before Pen/Pencil and whether Closed Path duplicates Pen. Make primitives easier to find. | PASS / Usability |
| Fill and outline | Self-intersecting figure-eight correctly produces an explicit unsupported-fill warning; future fill rules need stable triangulation without losing points or bindings. Fill on open paths reportedly removed the outline; selecting a new bucket color changed previous paint. Reproduce; separate committed bucket fill from live property editing. | Temporary limit / Observation |
| Width and joins | Global width/alpha profile useful; discuss local width points anywhere along a path (initial 0–200% range), independent from anchors, and optional per-side control. Examine angular/sliced stroke joins and spiky selection overlays at thick corners. | Observation |
| Bézier Warp | Basic deformation and retained result on Done/reentry confirmed. Some input delay; check transactional Done/Cancel/Exit/reset and editable old versus new cages, move/rotate handles. | PASS / Observation |
| Performance | A short system sampling session did not show machine-wide CPU, GPU or memory saturation; the actual hitch was not captured. Profile input, geometry, overlay and redraw separately, before/after Warp. | Observation, cause unconfirmed |
| Rig and workspace | Bone visuals generally looked reasonable; white rotation/bone highlights are hard to see on a light canvas. Review Joint Rest indicator, don't remove blindly. F5 runs main Mole example, F6 open scene. | Usability / Observation |
| Library | Copy/placement broadly works. Future: folder/reference import, drag assets onto layers, opening supported project structures (SVG or supported FLA/XFL subset); distinguish linked references, imports and copies. | Observation / META |
| Not manually tested | Seams, Surface, XY/1D controls and key editing; no manual PASS claimed. | NOT TESTED |

## По-русски

- **Баг, Major:** рамка обычных новых слоёв перестаёт принимать перетаскивание; воспроизвести после последовательности инструментов.
- **Недоработка:** независимое перемещение выбранного Path; вложенность групп проверить, не считать заранее багом.
- **Неудобства:** узнаваемость примитивов, порядок инструментов Open Path → Pen → Pencil, контраст подсветки костей и поворота.
- **Наблюдения:** временное ограничение самопересечений (восьмёрка), угловатость соединений обводки, локальные точки ширины/альфы, разрывы подсветки толстых линий, заливка без потери контура и с отдельным цветом следующего применения; сеанс Warp с подтверждением/отменой, движение и поворот решётки.
- **Производительность:** небольшие просадки после длительной ручной работы; перегрузку ПК при замере не зафиксировали, причина пока неизвестна.
- **META:** импорт папок референсов в библиотеку, перенос ресурсов на слои и раскрытие поддерживаемого содержимого импортированных проектов. Не обещание полной поддержки FLA или других форматов.
- **Не проверено вручную:** швы, Surface, параметры XY/1D и ключи. Магнит, базовые кривые и Warp проверены положительно.

For contributors: use the [feedback form](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/issues/new?template=feedback.yml). Reproduce on a copy, state version and gesture, and distinguish an observed problem from a proposed change.