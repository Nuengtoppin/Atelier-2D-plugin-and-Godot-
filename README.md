# Atelier 2D for Godot

**Public alpha (0.27.0-alpha.1)** · Editable 2D artwork, rigging and animation inside Godot.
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

This public alpha is newer than the Beta 2 release ZIPs. Expect workflow changes, unfinished tools and bugs. The old beta tags are historical snapshots, not a maturity guarantee. Windows checks use Godot 4.7.2 Standard and the Compatibility renderer; earlier .NET checks are documented separately. Automated results do not guarantee that the tools are intuitive for every artist, work on all devices, or hold 60 FPS in every scene.

- [Workspace checks](docs/workspace-checks.md)
- [Engineering checks and performance](docs/engineering-checks.md)
- [Known limits and workarounds](docs/limitations.md)
- [Contribution guide](CONTRIBUTING.md) · [Report an issue](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/issues)

### Next alpha patch — development roadmap (2026-12-29)

The current public source is **0.27.0-alpha.1**. The next update is a workflow and stability patch, not a feature-complete beta.

| Status | Work |
| --- | --- |
| Published in alpha.1 | Draw/Rig/Deform/Motion workspace, editable curves and styles, layer-scoped editing and transforms, seam and Bézier Warp controls, compact canvas parameters, and updated guides. |
| Implemented locally, not yet published | More predictable Pen and node editing, segment snapping and width/opacity profiles; neutral layer/group names and renaming; filled brush strokes and a first continuous eraser for supported open strokes. Targeted checks have passed; integration is still pending. |
| Planned for the next alpha | Consolidate shape and drawing tool options; refine curve/node gestures, stroke caps and alpha joins, and transform-frame selection. |
| Planned for the next alpha | Clarify bone binding and detaching; improve Warp responsiveness, handle picking, cancellation and Surface workflow. |
| Planned for the next alpha | Simplify seam selection and feedback; verify layer/library behavior, Godot-style rulers and measurement mode, and 1D/XY pin docking, scrolling and opacity. |

The next patch will prioritize targeted editor tests plus a joint regression (drawing → rig/deform → animation → save/reopen and game playback). We will keep the alpha label until these core workflows are stable enough for beta testing. Planned items may change based on test results.

[Alpha.1 release notes](docs/release-notes.md)

### Earlier beta downloads

The public [v0.26.0-beta.2 prerelease](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/releases/tag/v0.26.0-beta.2) is preserved as the earlier snapshot. Its interface and capabilities differ from the current source.

[Plugin only ZIP](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/releases/download/v0.26.0-beta.2/Atelier2D-0.26.0-beta.2-plugin.zip) · [Test project ZIP](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/releases/download/v0.26.0-beta.2/Atelier2D-0.26.0-beta.2-test-project.zip) · [SHA-256 checksums](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/releases/download/v0.26.0-beta.2/SHA256SUMS.txt)

## Русский

**Atelier 2D — публичная альфа 0.27.0-alpha.1.** Независимый плагин для Godot: рисование кривых, сборка фигуры, риггинг, деформации и подготовка интерактивной анимации для игры. В Godot появляется рабочая вкладка **Edit**; обычный редактор 2D остаётся доступен.

[Скачать текущий исходный проект (ZIP)](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/archive/refs/heads/main.zip) · [Предыдущие релизы](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/releases)

### Как начать

1. Распакуйте ZIP и импортируйте `project.godot` в Godot 4.7.2 Standard или .NET.
2. Откройте [Workshop](Workshop.tscn) для пустого рисунка или одну из учебных сцен.
3. Нажмите **Edit** возле вкладок 2D/3D. Слева постоянные инструменты по семействам, стрелки раскрывают подгруппы; сверху параметры выбранного инструмента. Пресеты «Рисунок», «Риг», «Деформация», «Движение» не запускают инструменты автоматически.
4. **F6** запускает открытую сцену, **F5** — основную игровую сцену с кротами, **F8** останавливает запуск.

### План следующей альфы (29.12.2026)

- **Уже опубликовано (alpha.1):** рабочее пространство, кривые и стили, слои, трансформации, швы, Bézier Warp, карточки параметров и обновлённые руководства.
- **Сделано локально, ещё не опубликовано:** улучшения Pen и узлов, магнит к сегментам, профили ширины и прозрачности, нейтральные слои и группы, заливочная кисть и ластик для поддерживаемых открытых штрихов. Целевые проверки пройдены, общая интеграция впереди.
- **Следующий патч:** единые параметры рисования и примитивов, жесты узлов, плавные края и alpha; рамка выделения; привязка костей; отзывчивость и отмена Warp, Surface; удобный выбор шва; слои/библиотека; линейки и Ruler Mode по Godot, закрепление и прозрачность 1D/XY.
- **Перед переходом на бету:** совместный прогон рисования, рига, деформаций и анимации, сохранение/повторное открытие и запуск сцены. До этого сохраняем статус альфы.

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
