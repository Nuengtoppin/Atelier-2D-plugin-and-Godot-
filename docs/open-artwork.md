# Open artwork in Atelier 2D

Enable Atelier 2D in Godot 4.7.2, switch to **Edit** and open the **File** menu in the upper left. You can start with an empty editor. The original drawing and any open scene keep their contents.

| Action | Result |
| --- | --- |
| **Open File…** | Converts one file to an editable document in a new tab. Atelier saves the new scene under `res://Atelier/Documents/`, selects the artwork and fits the view. |
| **Open as Project…** | Choose a source file, review any warnings, then choose a parent directory outside other Godot projects. Atelier creates a new subdirectory and launches the same Godot editor with the artwork open in Edit. |
| **Add File…** | [Insert artwork](add-file.md) into the current scene. You can also drop files on the canvas or a group in Atelier Layers. |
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
2. Drag a symbol onto the canvas or click **Instance**. The new instance links to a native Godot scene. Double-click the library item to open its original. Save the original to update linked instances.
3. For editable local layers choose **Copy**, or select an instance and choose **Make independent**. The composition initially opened from the FLA and its nested artwork are local editable layers. Changes to a library original only affect linked instances.

To bring the library into a document converted by an earlier release, open the source again and copy the new `AnimateLibrary/` folder next to the older scene if that folder is absent. Keep any existing library to preserve its links.

For ZIP-based FLA files with an overstated directory byte count, Atelier checks the entire directory and matches its entries to their local headers. The importer can correct this field in a temporary copy. It reports the correction and leaves the original unchanged. An inconsistent directory or local header still requires a clean FLA or XFL.

In an editable SVG, the option **Guide marks as Marker2D** recognizes outlined circles in guide groups and unfilled outlines in named registration groups. It keeps those outlines hidden in the tree. Other artwork in the same group stays intact. Uncheck the option to preserve their original visibility. A full-image import includes all visible marks from the source.

In **Rig**, use **Bone chain** or **Joints** to snap to nearby Marker2D nodes. Hold **Alt** to place a point freely. The marker supplies a position. Create and bind bones separately. In **Transform**, the upper yellow handle rotates a group and the central cross sets its pivot. Neither handle appears in PNGs or the running game.

## По-русски

Включите плагин в Godot и откройте **Edit → Файл**. Для начала работы пустую сцену создавать не нужно.

- **Открыть файл…** создаёт документ в новой вкладке. **Ctrl+S** сохраняет правки в сцене. Чтобы продолжить работу, откройте сохранённую сцену **.tscn** из `res://Atelier/Documents/`. Повторный выбор исходника создаст ещё одну копию.
- **Открыть как проект…** создаёт самостоятельный проект. Выберите исходный файл и папку вне других проектов Godot. Внутри появится новая папка с **project.godot**, плагином и рисунком. Откроется новое окно редактора. **F5** запускает рисунок. При нескольких сценах Animate первой откроется начальная сцена, остальные сохранятся рядом.
- **Добавить файл…** вставляет слои в текущую сцену. Можно перетащить файл на холст или в группу.
- **Экспорт PNG…** сохраняет видимые слои текущего кадра с прозрачным фоном. **Свести в один слой · новая копия…** создаёт отдельную вкладку с одним изображением.

Для SVG с предупреждениями выберите **Редактируемые контуры с указанными потерями**, чтобы получить дерево слоёв. **Весь рисунок · слой изображения** создаёт одну текстуру. Векторный импорт сохраняет поддерживаемые группы, контуры и градиенты. Сложные эффекты и SVG-анимация могут потребовать другого способа переноса. Для растеризации сложных SVG нужен Inkscape. Для Animate подходят ZIP-версии FLA и распакованные XFL. Старые бинарные FLA нужно пересохранить в XFL.

Если на сцене Animate нет рисунка, выберите начальную композицию из списка. Обе команды открытия сохраняют все объявленные символы FLA или XFL в папку `AnimateLibrary/` рядом со сценой. Переносите её вместе со сценой. Команда **Добавить файл…** вставляет только выбранную композицию с её содержимым.

Откройте **Edit → Библиотека → Animate**. Здесь можно выбрать папку или искать по исходному имени и пути. Миниатюры показывают первый кадр на момент импорта. Значок сцены может означать пустой кадр или скрытую графику.

- Перетащите символ на холст или нажмите **Экземпляр**. Двойной щелчок по символу открывает исходную сцену. Сохраните изменения, чтобы обновить связанные экземпляры.
- Для правки отдельных слоёв нажмите **Копия** или выберите экземпляр и нажмите **Сделать независимым**. Начальная композиция и её вложенные рисунки остаются редактируемыми локальными слоями.
- Для старого документа можно повторно открыть исходный FLA и скопировать новую папку `AnimateLibrary/` рядом со старой сценой, если такой папки ещё нет. Существующую библиотеку сохраните, чтобы остались рабочими ссылки на экземпляры.

При векторном импорте SVG флажок **Метки в Marker2D** сохраняет распознанные служебные контуры скрытыми. Снимите его, если метки должны остаться в рисунке. При создании костей и перемещении суставов в **Риг** курсор привязывается к ближайшему Marker2D. Для свободного перемещения удерживайте **Alt**. Кости и привязки создаются отдельно. В режиме трансформации жёлтые ручки задают поворот и точку опоры группы. Они видны только в редакторе.
