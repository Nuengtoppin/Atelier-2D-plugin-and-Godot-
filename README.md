# Atelier 2D for Godot

**Public alpha (0.27.0-alpha.9)** · Editable 2D artwork, rigging and animation inside Godot.
Atelier adds an artist workspace called **Edit** without replacing Godot's native 2D editor. It is an independent plugin under active development, not a finished replacement for a full animation suite.

[Download current development source (ZIP)](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/archive/refs/heads/main.zip) · [Earlier releases](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/releases) · [Artist guide](docs/README.md) · [Русский](#русский)

## Current workspace

![Willow in the Edit workspace during interface acceptance](docs/screenshots/workspace-willow.png)


- **Draw:** editable Bézier paths, independent strokes and fills, gradients, width and transparency, raster references, grouped artwork and reusable assets.
- **Rig:** native `Skeleton2D` / `Bone2D`, binding, pose preview, mesh weights and corrective keys.
- **Deform:** shared Warp, mesh and surface controls, seams, local/whole-path temperature, AutoPatch and elastic contours.
- **Motion:** timeline, adjustable parameters, XY controls, actions and animation resources for game playback.

The left toolbar is available in all four view presets. Its arrows open related commands. The top contextual strip shows the current tool and destination, while Layers, Library, Inspector and Timeline retain their separate responsibilities. Opening a view does not automatically start a tool or change the artwork.

Choose the artwork scope deliberately (group, layer or curve). Existing whole-layer effects such as Mesh and Warp require a layer or group. A simple area formed by separate open strokes can be filled independently; that new fill is not a live constraint that follows later boundary edits.

[Commands and gestures](docs/workspace-commands.md) · [Layers and scope](docs/artwork-layers.md) · [Workspace practice](docs/workspace-checks.md) · [Four-stroke region-fill proof](docs/screenshots/region-fill.png)

## Start here

**Godot 4.7.2 Standard or .NET.** Atelier uses GDScript. No Python is required for ordinary drawing and playback.

1. Extract the current source ZIP and import `project.godot` in Godot.
2. Open [Workshop](Workshop.tscn) for a blank drawing, or choose an example below. Use a copy of an example scene for your own edits.
3. Click **Edit** beside Godot's main editor tabs. Select a tool from the left toolbar; hover for its name and shortcuts.
4. **F6** runs the current open scene; **F5** runs the sample project's main Mole game. **F8** stops playback.

| Example | What to try |
| --- | --- |
| [Willow](examples/Willow/Studio.tscn) | Pull the red elastic thread or leaf edge; explore width, opacity, seams and Wind. |
| [Wave](examples/Wave/Pair.tscn) | In F6, play surge and change X/Y for two independent instances. |
| [Daisy](examples/Daisy/README.md) | Compare a rigged flower and a stationary copy; try bones, mesh and correction. |
| [Mole](examples/Mole/Studio.tscn) | Compare held drawings, parameters and game actions on the Timeline. |
| [Sprout](examples/Sprout/README.md) | Follow a flower from drawing to animation. |

[Install into your own Godot project](docs/INSTALL.md) · [Illustrated Willow guide](docs/willow-workflows.md) · [Import artwork](docs/open-artwork.md) · [Runtime API](docs/runtime-actor.md)

Editable SVG imports cover supported shapes, groups, compound paths and gradients. ZIP-based FLA / XFL support covers a subset of symbols, layers and held frames. ActionScript is never executed. Read the conversion report; not every source effect is editable. PNG/JPEG can be placed as image layers.

## Status and contribution

This public alpha is newer than the Beta 2 release ZIPs. Expect workflow changes, unfinished tools and bugs. The old beta tags are historical snapshots, not a maturity guarantee. Windows checks use Godot 4.7.2 Standard and .NET. The alpha.6 Mesh review used .NET with the Compatibility renderer. Automated results do not guarantee that the tools are intuitive for every artist, work on all devices, or hold 60 FPS in every scene.

- [Workspace checks](docs/workspace-checks.md)
- [Engineering checks and performance](docs/engineering-checks.md)
- [Known limits and workarounds](docs/limitations.md)
- [Contribution guide](CONTRIBUTING.md) · [Report an issue](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/issues)

### Alpha.9 — drag elastic lines in a resized game window

Grab the visible end of a soft line after resizing the game window, including when the image has margins. [Automated checks and steps to try](docs/manual-qa.md#elastic-path-input) · [Release notes](docs/release-notes.md). Physical mouse and tablet review is pending.

### Alpha.8 — import files and protect Warp keys

Choose **Library → Assets → Project files → Add files to Library…** for SVG, PNG or JPEG. Select a destination folder. Occupied names are skipped. **Avoid dragging from the desktop into Godot.** A raw drop can still replace a file, and scene Undo cannot recover it.

Both removal commands protect Warp strength keys on every member. Layers search accepts both F2 names and translated labels. Selecting and moving drawings with holes is faster in the [measured scenes](docs/manual-qa.md#edit-timings), though large stacks still lag. [Targeted QA and steps to try](docs/manual-qa.md#library-import-warp-keys-and-layers) · [Release notes](docs/release-notes.md). Artist review is pending.

### Alpha.7 — keep your selection

- In **Edit**, select a group, set the selection target to **Curve** and right-click overlapping curves inside its frame. **Under cursor** lists the visible choices. The group stays selected until you choose one.
- Reopening a shared Warp in **Inspector → Influences…** keeps your selection, whether you picked several drawings or one path.

[Automated checks and two steps to try](docs/manual-qa.md#selection-fixes) · [Release notes](docs/release-notes.md). Artist review with a mouse or pen is still pending.

### Alpha.6 — shape a shared mesh

- In **Deform → Mesh and weights → Pose · bend**, drag inside a triangle to bend a sleeve. Try **Expand** or **Contract**. The brush radius stays the same when you rotate the mesh owner.
- Open **Inspector → Influences…** to see which drawings share the mesh, what drives them and why a control is locked.
- Choose **Key** and an existing Figure parameter. Move the slider off neutral and drag to save a pose. The mesh checks for folds between keys and as bones move.

[Mesh checks and manual review](docs/manual-qa.md#mesh-and-inspector) · [Release notes](docs/release-notes.md). Physical mouse and pen testing is still pending.

### Alpha.5 — cutting, painting and moving artwork

- Recall a Pencil preset in **Library → Brushes**. Choose linear, smooth or Gaussian falloff for fill and stroke gradients. On a static figure eight both lobes share one fill. Use **Shift+Bucket** for a bounded region between separate open strokes on one editable layer.
- Use **Select → Scissors** to split an open stroke or cut a rectangle or ellipse out of a solid fill. Cut first, then apply a gradient. [Cutting guide](docs/scissors.md)
- Cycle White, Checkerboard and Godot beside the ruler. Grid visibility, pivot snapping and the curve magnet have separate controls.
- Moving a shared rest joint preserves bone transforms. The seam panel shows both endpoints and protects keyed Travel. [Release notes and limits](docs/release-notes.md)

### Alpha.4 — bending a line and editing Warp

- Draw a straight **Line**, press **V** and drag across it. The first bend follows a quadratic arc. A diagonal pull keeps the ends from hooking back. Press **N** to inspect the handles. Pen gestures are unchanged.
- Simple translucent round strokes keep their opacity through a bend. An extreme bend can still leave a darker edge pixel with antialiasing.
- In **Bézier Warp 2×2** on a 3×3 base, moving a tangent now leaves the corresponding anchor's response unchanged. Saved nonzero anchor offsets keep their previous behavior.

### Drawing and selection

- Drag with **Line**, press **V** and pull the middle of the segment to bend it. Drag the first Pen anchor when closing to set the tangent. Small pointer movements keep a corner.
- Press **I** in Select to sample a fill, stroke or visible image pixel. Click a target to apply the color and alpha. Shift-click transfers directly. With **Bucket** active, the top color picker changes the next fill and leaves the previous outline intact.
- Select a drawing in Layers to move its frame after editing paths. Deformer rows reopen an existing Warp and identify the drawings it affects. Seams use ordered source and target selection.
- **Library.** Project SVG, PNG and JPEG files can be inserted as independent copies. Linked Animate symbols share edits. A shared catalog of external folders is planned. [Import without overwriting project files](docs/add-file.md#add-files-to-library).

Check imported holes, pivots and tweened motion against the source. Missing bitmap files can leave artwork incomplete. SWF is unsupported. See [import scope](docs/open-artwork.md), [QA and open issues](docs/manual-qa.md) and [release notes](docs/release-notes.md).

### Earlier beta downloads

The public [v0.26.0-beta.2 prerelease](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/releases/tag/v0.26.0-beta.2) is preserved as the earlier snapshot. Its interface and capabilities differ from the current source.

[Plugin only ZIP](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/releases/download/v0.26.0-beta.2/Atelier2D-0.26.0-beta.2-plugin.zip) · [Test project ZIP](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/releases/download/v0.26.0-beta.2/Atelier2D-0.26.0-beta.2-test-project.zip) · [SHA-256 checksums](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/releases/download/v0.26.0-beta.2/SHA256SUMS.txt)

## Русский

**Atelier 2D — публичная альфа 0.27.0-alpha.9.** Независимый плагин для Godot: рисование кривых, сборка фигуры, риггинг, деформации и подготовка интерактивной анимации для игры. В Godot появляется рабочая вкладка **Edit**; обычный редактор 2D остаётся доступен.

[Скачать текущий исходный проект (ZIP)](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/archive/refs/heads/main.zip) · [Предыдущие релизы](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/releases)

### Как начать

1. Распакуйте ZIP и импортируйте `project.godot` в Godot 4.7.2 Standard или .NET.
2. Откройте [Workshop](Workshop.tscn) для пустого рисунка или одну из учебных сцен.
3. Нажмите **Edit** возле вкладок 2D/3D. Слева постоянные инструменты по семействам, стрелки раскрывают подгруппы; сверху параметры выбранного инструмента. Пресеты «Рисунок», «Риг», «Деформация», «Движение» не запускают инструменты автоматически.
4. **F6** запускает открытую сцену, **F5** — основную игровую сцену с кротами, **F8** останавливает запуск.

### Альфа.9 — захват эластичной линии в игре

После изменения размера окна потяните линию за видимый конец. Захват работает и с полями по краям изображения. [Что проверено и как повторить](docs/manual-qa.md#elastic-path-input) · [Изменения](docs/release-notes.md). Физическую мышь и перо ещё не проверяли.

### Альфа.8 — добавление файлов и защита ключей Warp

Откройте **Библиотека → Заготовки → Файлы проекта → Добавить файлы в библиотеку…**. Выберите SVG, PNG или JPEG и папку назначения. Занятые имена пропускаются. **Не перетаскивайте файлы из Проводника в окно Godot.** Редактор может заменить одноимённый файл, и отмена в сцене его не восстановит.

Обе команды снятия Warp проверяют ключи силы всех участников. Поиск слоёв понимает и `Up`, и «Вверх». В [тестовых сценах](docs/manual-qa.md#edit-timings) ускорились выбор и перенос фигур с отверстиями, но на больших сценах задержка остаётся. [Что проверено и что попробовать](docs/manual-qa.md#library-import-warp-keys-and-layers) · [Изменения](docs/release-notes.md). Ручной приёмки художником ещё не было.

### Альфа.7 — сохранение выделения

- В **Edit** выделите группу, выберите цель «Кривая» и нажмите ПКМ на пересечении кривых внутри рамки. В меню **«Под курсором»** видны доступные варианты. Группа останется выделенной, пока вы не выберете один из них.
- В **Inspector → Влияния…** откройте общую сетку Warp ещё раз. Выделение нескольких рисунков или одного контура сохранится.

[Результаты и два шага для проверки](docs/manual-qa.md#selection-fixes) · [Изменения](docs/release-notes.md). Ручной проверки художником с мышью или пером ещё не было.

### Альфа.6 — общая сетка и ключи

- В **Деформация → Сетка и веса → Поза · изгиб** потяните внутри треугольника. Кисти «Расширить» и «Сжать» меняют форму вокруг места нажатия. При повороте владельца сетки радиус сохраняется.
- В **Inspector → Влияния…** видны участники общей сетки, источники воздействий и причины блокировки.
- Выберите «Ключ» с именем существующего параметра Figure, сдвиньте ползунок от нейтрали и потяните сетку. При переходе между ключами и движении костей действует защита от складывания треугольников.

[Как попробовать](docs/deform-gestures.md#кисть-и-ключ-сетки) · [Результаты проверок](docs/manual-qa.md#mesh-and-inspector). Срез ожидает ручной приёмки с мышью и пером.

### Рисование, риг и планы

- **Опубликовано:** общие параметры рисования, Pen и правка кривых, заливки, рамка трансформации, нейтральные слои, привязка костей, швы, Bézier Warp/Surface, линейки, зеркальный вид, размещение и прозрачность 1D/XY.
- **Новое в alpha.5.** Кисти карандаша можно сохранить в Библиотеке проекта. У градиентов заливки и обводки есть линейный, мягкий и гауссов спад. У статической восьмёрки обе петли имеют одну общую заливку. **Shift + Ведро** выбирает ограниченную область между отдельными открытыми штрихами одного редактируемого слоя.
- **Выбор → Ножницы.** Разрежьте открытый штрих или вырежьте прямоугольник либо эллипс из сплошной заливки. Градиент назначайте после выреза. [Как резать](docs/scissors.md)
- **Холст.** Рядом с линейкой переключаются белый фон, шахматка и фон Godot. Видимость сетки, привязка рамки к сетке и магнит кривых независимы.
- **Риг и швы.** Правка общего сустава в Rest сохраняет масштаб, скос и отражение кости. Видны оба конца шва. Защита Travel не даёт потерять связь с ключами.
- **На ручном ревью.** При 40–100 слоях в тестовой сцене Edit заметно замедлялся. Самопересечения при живой деформации остаются открытой задачей. Проверка физической мышью и планшетом впереди.
- **Новое в alpha.4.** Первый изгиб прямой через **V** строится по квадратичной кривой. При диагональной тяге конец линии больше не загибается назад. **N** показывает узлы. Перо работает по-прежнему.
- **Обводка и Warp.** У простых полупрозрачных круглых штрихов исчезло потемнение на изгибе. При очень сильном изгибе возможен один тёмный пиксель на краю. В Warp 2×2 на основе из 3×3 узлов правка ручки больше не меняет отклик опоры. Существующие смещения сохранены.
- **Рисование.** Проведите линию, нажмите **V** и потяните середину для изгиба. В режиме выбора нажмите **I**, возьмите цвет и щёлкните по цели. Цвет в верхней панели при активной заливке применяется к следующей области.
- **Библиотека.** SVG, PNG и JPEG из проекта можно вставлять как независимые копии. Связанные символы Animate получают правки оригинала. Общая библиотека внешних папок в планах. [Как добавить файлы без перезаписи](docs/add-file.md#add-files-to-library).
- **Статус.** Публичная альфа. [Проверки и дальнейшие задачи](docs/manual-qa.md), [история изменений](docs/release-notes.md).

### Руководство

- [Слои, выделение и независимая заливка](docs/artwork-layers.md)
- [Карта команд и жестов](docs/workspace-commands.md)
- [Первые действия и проверка редактора](docs/workspace-checks.md)
- [Наглядная инструкция Willow](docs/willow-workflows.md#кратко-по-русски)
- [Импорт SVG, PNG/JPEG и части FLA/XFL](docs/open-artwork.md)
- [Работа с параметрами, действиями и игровым кодом](docs/runtime-actor.md)

Поддержка отдельных форматов, физики и совместных деформаций пока имеет ограничения. Проверяйте удобство на собственных рисунках и сообщайте о проблемах с шагами воспроизведения. Последние автоматические проверки не заменяют работу человека в редакторе.

[Проверки и производительность](docs/engineering-checks.md) · [Ограничения](docs/limitations.md) · [Как помочь](CONTRIBUTING.md)

[MIT License](LICENSE)
