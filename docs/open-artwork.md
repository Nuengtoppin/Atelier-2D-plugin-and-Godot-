# Open artwork in Atelier 2D

Enable Atelier 2D in Godot 4.7.2, switch to **Edit** and open the **File** menu in the upper left. You can start with an empty editor. The original drawing and any open scene keep their contents.

| Action | Result |
| --- | --- |
| **Open File…** | Converts one file to an editable document in a new tab. Atelier saves the new scene under `res://Atelier/Documents/`, selects the artwork and fits the view. |
| **Open as Project…** | Choose a source file, review any warnings, then choose a parent directory outside other Godot projects. Atelier creates a new subdirectory and launches the same Godot editor with the artwork open in Edit. |
| **Add File…** | [Insert artwork](add-file.md) into the current scene. Drag project files from FileSystem to the canvas or a group. For external images use [Library](add-file.md#add-files-to-library). |
| **Export PNG…** | Saves the visible frame with a transparent background. Pick a pixel scale before saving. Guides, editor overlays and non-Atelier game nodes stay out of the result. |
| **Flatten to One Layer · New Copy…** | Opens the rendered frame as a separate document with one embedded image. The original layers remain editable in their own tab. |

## Keeping your edits

**Ctrl+S** saves the current Godot scene. Open that **.tscn** again from the FileSystem dock to resume editing. Opening the source artwork again starts a fresh conversion with a numbered directory if needed. **F** fits the artwork. **Shift+F** fits a selection.

A separate project includes **project.godot**, its main scene, the installed Atelier plugin and license. The viewport follows the drawing or Animate stage. **F5** runs the main scene of that project. In a tab inside a game, F5 still runs the game's main scene. The standalone vector SVG project also keeps a copy at `source/Artwork.svg` for source updates. Review that file before sharing the project. Images and converted Animate scenes are embedded and can be reopened without their source files.

## File support

| Source | What you can edit | Limits |
| --- | --- | --- |
| **SVG** | [Paths, groups, compound fills, linear and radial gradients](svg-editable.md), transforms and supported local instances | Static artwork. Review warnings for strokes, masks, text, filters and translucent overlaps. The [full image option](svg-raster.md) for complex SVGs requires a local Inkscape 1.x installation. |
| **FLA / XFL** | ZIP-based FLA or an unpacked XFL marker or DOMDocument.xml. Supported vector artwork, folders, symbols, layers and held frames open with a Timeline clip. | Each Animate scene has its own .tscn. The first opens automatically. Legacy binary FLA, ActionScript, audio and full tween/effect fidelity are outside this importer. |
| **PNG / JPEG** | One image layer with transform, binding and opacity controls. | Bitmap pixels stay rasterized. A flat image has no recoverable vector layer tree. |

PNG output is a single RGBA frame. The available scale factors respect an 8192-pixel side limit and 16,777,216 pixels overall. A larger scale renders vector edges at higher resolution. It does not add detail to source bitmaps. Set print dimensions or a color profile in your print application.

## Animate templates and rigging guides

Animate projects sometimes leave the stage empty and keep complete drawings in the library. Choose a drawing from the symbol list in the import dialog. Atelier offers the main stages when they contain supported artwork. When a library symbol is selected, Atelier measures the artwork across keyframes, preserves the local coordinates and sets up a Skeleton2D. Empty target and registration point symbols become native Marker2D nodes. The import report covers the whole source library.

### Using the Animate library

**Open File** and **Open as Project** save every declared symbol in `AnimateLibrary/` beside the document. This includes unused symbols, empty helpers and hidden layers. Keep the directory together with the scene when moving the document. **Add File** inserts just the selected composition and its local dependencies.

1. Open **Edit → Library → Animate**. The number in the selector counts all symbols. Filter by folder or search the original name or path. The thumbnails show the first frame at import. A scene icon can indicate a blank first frame or a hidden reference.
2. Double-click a symbol in **Library** or an instance in **Atelier Layers**. Edit the original in its own tab and press **Ctrl+S**. Godot updates the original placements, nested occurrences and instances dragged onto the canvas. Each instance keeps its position, transform and frame settings.
3. Drag a symbol or click **Instance** for a linked placement. Choose **Copy** for fully independent layers. **Make independent** detaches a local instance. To detach an inherited placement, open the containing symbol and detach it there. This edits the containing symbol everywhere it is used.

Each symbol lives in a native Godot scene. When a symbol is chosen as the starting composition, the document inherits from its scene and keeps the canvas offset and skeleton in the document. For a structural edit to the composition, open its library original. Use **Open File** or **Open as Project** to convert older FLA/XFL sources again. Older local layers remain separate so that importing cannot overwrite existing edits.

For ZIP-based FLA files with an overstated directory byte count, Atelier checks the entire directory and matches its entries to their local headers. The importer can correct this field in a temporary copy. It reports the correction and leaves the original unchanged. An inconsistent directory or local header still requires a clean FLA or XFL.

In an editable SVG, the option **Guide marks as Marker2D** recognizes outlined circles in guide groups and unfilled outlines in named registration groups. It keeps those outlines hidden in the tree. Other artwork in the same group stays intact. Uncheck the option to preserve their original visibility. A full-image import includes all visible marks from the source.

In **Rig**, use **Bone chain** or **Joints** to snap to nearby Marker2D nodes. Hold **Alt** to place a point freely. The marker supplies a position. Create and bind bones separately. In **Transform**, drag the handle above the frame to move the group. Drag a corner to scale, just outside it to rotate, or the central cross to set the pivot. These controls appear only in the editor.

## По-русски

Включите плагин в Godot и откройте **Edit → Файл**. Для начала работы пустую сцену создавать не нужно.

- **Открыть файл…** создаёт документ в новой вкладке. **Ctrl+S** сохраняет правки в сцене. Чтобы продолжить работу, откройте сохранённую сцену **.tscn** из `res://Atelier/Documents/`. Повторный выбор исходника создаст ещё одну копию.
- **Открыть как проект…** создаёт самостоятельный проект. Выберите исходный файл и папку вне других проектов Godot. Внутри появится новая папка с **project.godot**, плагином и рисунком. Откроется новое окно редактора. **F5** запускает рисунок. При нескольких сценах Animate первой откроется начальная сцена, остальные сохранятся рядом.
- **Добавить файл…** вставляет слои в текущую сцену. Из FileSystem можно перетащить ресурс на холст или в группу. Внешние изображения добавляйте через [библиотеку](add-file.md#add-files-to-library).
- **Экспорт PNG…** сохраняет видимые слои текущего кадра с прозрачным фоном. **Свести в один слой · новая копия…** создаёт отдельную вкладку с одним изображением.

Для SVG с предупреждениями выберите **Редактируемые контуры с указанными потерями**, чтобы получить дерево слоёв. **Весь рисунок · слой изображения** создаёт одну текстуру. Векторный импорт сохраняет поддерживаемые группы, контуры и градиенты. Сложные эффекты и SVG-анимация могут потребовать другого способа переноса. Для растеризации сложных SVG нужен Inkscape. Для Animate подходят ZIP-версии FLA и распакованные XFL. Старые бинарные FLA нужно пересохранить в XFL.

Если на сцене Animate нет рисунка, выберите начальную композицию из списка. Обе команды открытия сохраняют все объявленные символы FLA или XFL в папку `AnimateLibrary/` рядом со сценой. Переносите её вместе со сценой. Команда **Добавить файл…** вставляет только выбранную композицию с её содержимым.

Откройте **Edit → Библиотека → Animate**. Здесь можно выбрать папку или искать по исходному имени и пути. Миниатюры показывают первый кадр на момент импорта. Значок сцены может означать пустой кадр или скрытую графику.

- Дважды щёлкните по символу в библиотеке или по экземпляру в **Слоях Atelier**. Измените оригинал в отдельной вкладке и нажмите **Ctrl+S**. Обновятся исходные размещения в шаблоне, вложенные символы и новые связанные экземпляры. Каждый экземпляр сохраняет положение, поворот, масштаб и настройки кадра.
- Перетаскивание и кнопка **Экземпляр** добавляют связанный объект. **Копия** вставляет полностью независимые слои. Команда **Сделать независимым** отделяет локальный экземпляр. Для унаследованного элемента откройте в библиотеке содержащий его символ и отделите элемент там. Изменение отразится во всех экземплярах этого символа.
- Если начальная композиция выбрана из библиотеки, основная сцена наследует её. Положение рисунка на странице и скелет остаются в документе. Для изменения структуры композиции откройте её оригинал в библиотеке.
- Чтобы получить связи для ранее импортированного файла, откройте исходный FLA или XFL заново в отдельном документе. Локальные правки старого документа останутся в прежней сцене.

При векторном импорте SVG флажок **Метки в Marker2D** сохраняет распознанные служебные контуры скрытыми. Снимите его, если метки должны остаться в рисунке. При создании костей и перемещении суставов в **Риг** курсор привязывается к ближайшему Marker2D. Для свободного перемещения удерживайте **Alt**. Кости и привязки создаются отдельно. В режиме трансформации ручка над рамкой перемещает группу. Потяните угол для масштаба, область чуть снаружи угла для поворота, крест в центре для переноса опоры. Эти элементы видны только в редакторе.
