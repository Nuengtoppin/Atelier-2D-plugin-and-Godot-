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

## По-русски

Включите плагин в Godot и откройте **Edit → Файл**. Для начала работы пустую сцену создавать не нужно.

- **Открыть файл…** создаёт документ в новой вкладке. **Ctrl+S** сохраняет правки в сцене. Чтобы продолжить работу, откройте сохранённую сцену **.tscn** из `res://Atelier/Documents/`. Повторный выбор исходника создаст ещё одну копию.
- **Открыть как проект…** создаёт самостоятельный проект. Выберите исходный файл и папку вне других проектов Godot. Внутри появится новая папка с **project.godot**, плагином и рисунком. Откроется новое окно редактора. **F5** запускает рисунок. При нескольких сценах Animate первой откроется начальная сцена, остальные сохранятся рядом.
- **Добавить файл…** вставляет слои в текущую сцену. Можно перетащить файл на холст или в группу.
- **Экспорт PNG…** сохраняет видимые слои текущего кадра с прозрачным фоном. **Свести в один слой · новая копия…** создаёт отдельную вкладку с одним изображением.

Для SVG с предупреждениями выберите **Редактируемые контуры с указанными потерями**, чтобы получить дерево слоёв. **Весь рисунок · слой изображения** создаёт одну текстуру. Векторный импорт сохраняет поддерживаемые группы, контуры и градиенты. Сложные эффекты и SVG-анимация могут потребовать другого способа переноса. Для растеризации сложных SVG нужен Inkscape. Для Animate подходят ZIP-версии FLA и распакованные XFL. Старые бинарные FLA нужно пересохранить в XFL.
