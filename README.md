# Atelier 2D for Godot

**[Download the current Edit preview](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/archive/refs/heads/main.zip)** · [Инструкция и изменения](docs/willow.md) · [Quick start](docs/willow.md#quick-start-in-english) · [Русский](#русский)

## Willow and Wave · Godot 4.7.2

Import the extracted `project.godot`. Open [Willow](examples/Willow/Studio.tscn) and press **F6**. Pull the red thread or the leaf edge, then press **F8** to return to Edit. **F5** runs Mole in this project.

**Using this development checkout?** In **Edit** choose a tool from the left. Click its small arrow for related operations. Draw, Rig, Deform and Motion are optional views. To edit a pose or open the Timeline, choose that command explicitly. The row above the canvas shows the current tool and where it writes. Choose one layer in Layers for Warp or Mesh. A selected path keeps its own scope. [Workspace guide and checks](docs/workspace-checks.md) · [Command map](docs/workspace-commands.md)

- Try variable stroke width and opacity, T/Y joins, AutoPatch masks and Wind animation in [Willow](docs/willow.md).
- Switch a soft contour, seam or Warp between a single [Whole path value](docs/temperature-b2.md) and its local brush map without losing pins.
- Open [Wave](examples/Wave/Pair.tscn) and press **F6**. Play **surge** and move **X** or **Y** to control one of two independent instances.

[Windows checks and limitations](docs/windows-acceptance.md) · [Earlier Sprout preview](docs/edit-preview.md) · [Artist guide](docs/README.md)


### Willow update · 28 December 2026

- Draw and edit open curves with direct width/opacity handles, configurable caps, rounding, tapers and a persistent tool strip.
- Attach branch strokes to arbitrary positions on a support curve, preview sliding seams, match widths and trim overlaps with AutoPatch.
- Soft contours support whole-path or local temperature, pins, and optional **Free rope** with independent stretch resistance.
- Use four anchors and eight tangent handles in Bézier Warp, four-corner or manually authored Mesh topology, and **Correct current pose** for combined-driver shape corrections without replacing ordinary keys.
- Edit remembers the view per scene, native 2D remains unobstructed, and visible contour segments are cached/culled without changing source geometry. SVG guide markers are opt-in and standard stroke caps/joins are retained.

[Illustrated step-by-step guide / Наглядная инструкция](docs/willow-workflows.md) · [Correct current pose](docs/pose-correction.md) · [Windows acceptance](docs/windows-acceptance.md).

For the earlier published source and its results see [Windows acceptance](docs/windows-acceptance.md). See the [local engineering results](docs/engineering-checks.md) for paired Windows measurements and [CONTRIBUTING](CONTRIBUTING.md) to run the checks. The older Beta 2 release ZIPs are unchanged.

## Try Sprout in Godot 4.7.2

Extract the preview, import `project.godot`, open [examples/Sprout/Studio.tscn](examples/Sprout/Studio.tscn) and press **F6**. Watch both eyes blink as the head tilts and the leaf changes shape. In **Edit → Motion**, compare frames **1, 31 and 62**. In the development checkout, click **Timeline** below the canvas to do this. [How to edit the drawing and run it with F5](examples/Sprout/README.md).

| Frame 1 · rest | Frame 31 · blink, turn and Warp |
| --- | --- |
| ![Sprout at rest](docs/screenshots/sprout-rest.jpg) | ![Sprout in motion](docs/screenshots/sprout-turn.jpg) |

In the preview ZIP the tool strip stays available across Edit modes. Opening Motion keeps the artwork in place. The transport header now wraps and the clock labels stay in place during time zoom. Very narrow docks may still require scrolling. The [preview notes](docs/edit-preview.md) describe the checks, workarounds and limits of Bézier Warp, Surface Ink and animation export.

## Earlier Beta 2 downloads

**[Public beta · v0.26.0-beta.2](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/releases/tag/v0.26.0-beta.2)** · Godot 4.7.2 · English / Русский · [MIT](LICENSE)

Draw Bézier curves, rig them with bones and refine the outline while the character is posed. Atelier adds an **Edit** workspace to Godot, with a frame-by-frame timeline and actions you can trigger from GDScript.

**Godot 4.7.2 Standard is enough.** Atelier uses GDScript. Both downloads run without Python, a build step or a separate installer.

| Try the beta with sample scenes | Use Atelier in your own project |
| --- | --- |
| **[↓ Download test project · ZIP](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/releases/download/v0.26.0-beta.2/Atelier2D-0.26.0-beta.2-test-project.zip)** | **[↓ Download plugin only · ZIP](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/releases/download/v0.26.0-beta.2/Atelier2D-0.26.0-beta.2-plugin.zip)** |
| Extract the ZIP, import `project.godot` and open a test scene. The plugin is enabled. | Copy `addons/atelier` into a **copy** of your project. Enable **Atelier 2D** in **Project Settings → Plugins**. |

**[Browse the beta source](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/tree/v0.26.0-beta.2)**. Beta 2 groups the test scenes under `examples/`. Upgrading from Beta 1? [Check the moved paths](docs/structure.md#upgrading-from-beta-1) before replacing any sample scenes.

[Release notes](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/releases/tag/v0.26.0-beta.2) · [Artist guide](docs/README.md) · [Tools and shortcuts](docs/tools.md) · [SHA-256 checksums](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/releases/download/v0.26.0-beta.2/SHA256SUMS.txt) · [Русский](#русский)

## Artist workflow in this development build

From PowerShell, run `./tools/ArtistDemo.ps1 -Godot <path-to-Godot>` for a fresh practice copy. Open Edit in Studio and use F5 for the linked game scene. The [Look guide](examples/Look/README.md) covers head and gaze, and [Daisy](examples/Daisy/README.md) covers rigging and corrective keys. Use `-Example Daisy` for the two-flower comparison.

В локальной сборке запустите `./tools/ArtistDemo.ps1 -Godot <путь-к-Godot>`. В копии откроется Studio. Нажмите F5, чтобы проверить [голову и взгляд](examples/Look/README.md). Для [ромашки с ригом](examples/Daisy/README.md) добавьте `-Example Daisy`.

For [Keyforms](examples/Keyforms/README.md) add `-Example Keyforms`. Try Blink, pupil offset and Turn in the game. In Edit, use **Publish / Update animations** to export a named clip to an [AnimationLibrary](docs/runtime-actor.md).

Для проверки обоих глаз, смещения зрачка и поворота с бликом добавьте `-Example Keyforms`. [Пошаговый пример](examples/Keyforms/README.md) включает публикацию клипов для AnimationPlayer и AnimationTree.

## Open artwork in this development build

In **Edit → File**, choose **[Open File…](docs/open-artwork.md)** for a new tab or **Open as Project…** for a separate, portable Godot project. Keep drawing in Atelier, then use **Export PNG…** or flatten a copy into a single image layer.

- **SVG** imports editable shapes, groups, compound paths and linear or radial gradients. Check the report for approximations or unsupported features.
- **Animate** imports a subset of ZIP-based FLA and unpacked XFL, including layers, vector shapes, symbols and held frames. Open the document to browse the full [symbol library](docs/open-artwork.md#using-the-animate-library), then edit a symbol and save it to update existing placements, nested symbols and new instances. ActionScript is never executed.
- **PNG and JPEG** open as embedded image layers. You can also drag them onto an existing drawing.

Complex SVG raster conversion uses a local Inkscape installation. Ready-made scenes run without it. These changes are in the development source. The beta 2 downloads above predate this workflow.

## What you can do in Edit

- **Draw** — create layered vector artwork, edit anchors and handles, and import supported SVG paths as editable curves.
- **Rig** — build bone chains with Godot’s `Skeleton2D` and `Bone2D`, bind artwork and preview a bend before applying it.
- **Deform** — paint weights, bend several layers with a shared Warp grid and use seams to keep contours together.
- **Motion** — correct a shape at one pose, swap drawings on the timeline and play actions such as `blink` in a game.

## Two beta test scenes

| [Tie · rigging and deformation](docs/beta-tests.md#tie--rig-and-deformation) | [Mole · frames and game actions](docs/beta-tests.md#mole--frames-and-game-actions) |
| --- | --- |
| [![Tie with a two-bone rig in Edit](docs/screenshots/beta-tie.png)](docs/screenshots/beta-tie.png) | [![Mole on frame 13 with seven timeline tracks](docs/screenshots/beta-mole.png)](docs/screenshots/beta-mole.png) |
| `examples/Tie/Tie.tscn` | `examples/Mole/Studio.tscn` |
| Use **FK · pose** to preview a 15° bend on `Bone_2`. Reset the pose, then move the center of the Warp grid. Watch how the stripe follows the fabric. | Select `Знак`, open **Timeline** (**Motion → Time clips** in the ZIP) and compare frames **13** and **19**. Press **F5** to try two independently controlled instances. |

For a closer look at editing in a pose, [adjust the sleeve at 20°](docs/beta-tests.md#sleeve--correct-one-pose) and compare the neighboring poses.

## Before you test

Tested on **Windows 11 with Godot 4.7.2 Standard and .NET** and the Compatibility renderer. The plugin uses GDScript. The interface follows Godot’s editor language. Russian and English are supported, with English as the fallback. Scene and track names keep their original spelling.

Use **Save Scene As…** before editing a sample. The Tie stripe can fall back to its original shape if a stitch fails. In Studio, eye variants may overlap until you select a frame. SVG import is partial and Animate import is experimental.

[Known issues and workarounds](docs/limitations.md) · [Report a bug](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/issues/new)

## Русский

**[Скачать текущую сборку Edit](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/archive/refs/heads/main.zip)** · [Запуск и изменения](docs/willow.md) · [Проверки на Windows](docs/windows-acceptance.md)

Импортируйте `project.godot` в Godot 4.7.2. Откройте [иву](examples/Willow/Studio.tscn) и нажмите **F6**. Потяните красную нить. Нажмите **F8**, чтобы вернуться в Edit. В этом проекте **F5** запускает Mole.

**В этой рабочей версии** откройте «Редактировать» и выберите инструмент слева. Стрелка раскрывает родственные команды. Верхние кнопки меняют вид, а инструмент и выделение остаются прежними. Таймлайн открывается отдельно внизу. Над холстом проверьте, куда попадёт правка. Для Warp или сетки выберите весь слой в дереве. [Как пройти путь от линии до ключа](docs/workspace-checks.md) · [Карта команд](docs/workspace-commands.md)

В [Willow](docs/live-ink.md) можно менять ширину и прозрачность линии, настраивать маски и швы, двигать ветви параметром Wind. [Весь контур](docs/temperature-b2.md) задаёт общую температуру с сохранением локальной раскраски. В [Wave](docs/q09-wave.md) два экземпляра одного рисунка позволяют сравнить анимацию с исходной позой.


**Обновление Willow:** прямые ручки ширины/альфы, заострения и радиусы, шов к произвольной точке, свободная физическая нить с отдельным сопротивлением растяжению, Bézier Warp (12 ручек), ручная сетка и «Поправка текущей позы». [Наглядная инструкция с реальными кадрами редактора](docs/willow-workflows.md#кратко-по-русски). [Замеры и проверка редактора](docs/engineering-checks.md) · [Как проверить исходный код](CONTRIBUTING.md#коротко-по-русски) · [Прежние проверки на Windows](docs/windows-acceptance.md).

### Пример Sprout

Распакуйте архив, импортируйте `project.godot`, откройте [пример с цветком](examples/Sprout/README.md#цветок-от-рисунка-до-запуска) в `examples/Sprout/Studio.tscn` и нажмите **F6**. На кадре **31** цветок наклоняет голову и моргает, а лист становится овальным. К кадру **62** возвращается исходная поза. В учебной копии Sprout этот же пример запускается по **F5**.

В опубликованной сборке рисунок остаётся на месте при открытии Motion. В рабочей версии для просмотра нажмите «Таймлайн» под холстом. Кнопки клипа переносятся по ширине панели. В очень узком окне дополнительные настройки могут требовать прокрутки. Обходные пути и ограничения перечислены в [описании сборки](docs/edit-preview.md).

### Предыдущая бета

**[Публичная бета v0.26.0-beta.2](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/releases/tag/v0.26.0-beta.2)** добавляет в Godot рабочий экран **Edit** для рисования, риггинга, правки кривых в позе и покадровой анимации. Язык интерфейса берётся из настроек редактора.

[Скачать проект со стендами](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/releases/download/v0.26.0-beta.2/Atelier2D-0.26.0-beta.2-test-project.zip) · [Скачать только плагин](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/releases/download/v0.26.0-beta.2/Atelier2D-0.26.0-beta.2-plugin.zip)

Для первой пробы распакуйте проект и импортируйте `project.godot`. На галстуке проверьте сгиб и деформацию, а на кроте сравните кадры **13** и **19**. **F5** запускает игровую сцену с двумя кротами. Работайте с копиями сцен.

**Python не нужен.** Достаточно обычного Godot 4.7.2 Standard и готового плагина. Версия .NET тоже подходит. В проекте со стендами плагин уже включён. Откройте `examples/Tie/Tie.tscn` или `examples/Mole/Studio.tscn`.

**В текущей ветке разработки** откройте **Edit → Файл → Открыть файл…** для новой вкладки или **Открыть как проект…** для отдельного проекта Godot. SVG сохраняет поддерживаемые группы, контуры и градиенты. Для ZIP-версий FLA и распакованного XFL поддерживается часть возможностей Animate, включая слои, символы и кадры. В **Библиотека → Animate** доступны все объявленные символы открытого документа. Правка оригинала после сохранения обновляет исходный шаблон, вложенные символы и новые экземпляры. PNG и JPEG открываются как слои изображения. Экспорт PNG и сведение в отдельную копию находятся в том же меню. В архивах Beta 2 этих команд ещё нет.

## Working on Atelier

[Contributing and local checks](CONTRIBUTING.md) · [Architecture and state ownership](docs/architecture.md) · [Good first issues and help wanted](docs/contributor-tasks.md) · [Layout](docs/structure.md)

Use Godot 4.7.2 and Python 3.10+ for development. Start with `python -B tools/check_layout.py`. For a window-input regression try `WindowGestures`. To test the left palette through save and F6, use `--gpu --filter "^PlayWorkspace$"`. For a scene that is drawn, rigged, saved, reopened and run twice, try `WindowArtistRuntime`. [The contributor guide](CONTRIBUTING.md#run-godot-checks) shows the exact commands.

[Development branch](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/tree/development/edit) · [Edit preview](docs/edit-preview.md) · [Preview 07 archive](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/tree/1b83fcb483afb5ff7d70c56e309f04d1245de007)
