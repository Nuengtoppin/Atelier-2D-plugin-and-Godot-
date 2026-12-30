# Add File in Atelier Layers

Open a scene with a Node2D root in **Edit**. Select a Figure or a folder and choose **Atelier Layers → + Add → Add File…**. The same action is available on right-click and under **File**. Drag project files from Godot’s **FileSystem** dock onto a tree destination or the canvas. Use the [Library command](#add-files-to-library) below for external images. Selecting a drawing places new siblings beside it. In an empty scene the first successful import creates its Figure and Skeleton2D.

A selection of up to 32 files is one scene action. The importer examines each source before insertion. If a file fails or you cancel a choice, the batch adds no nodes. Select a visible, unlocked local group when the current destination is protected. **Ctrl+Z** removes the batch and **Ctrl+Shift+Z** returns it. **Shift+F** fits the selected artwork while the canvas has focus. **F** fits the scene. The report button shows file names, conversion warnings and the scene holding the imported resources. Save the scene with **Ctrl+S**.

| Source | Result |
| --- | --- |
| PNG and JPEG | A movable Image layer. The lossless Godot texture is embedded in the saved scene. The original source filename is retained for identification. |
| SVG | [Editable artwork](svg-editable.md) when supported. Review omissions before accepting a partial conversion. **File → Image Layer…** also accepts a simple SVG directly as an image. |
| ZIP-based FLA, XFL or DOMDocument.xml | Local Figures with the supported layers, vector shapes, symbols and held frames. Check the report for unsupported elements, tweening and effects. The importer never plays ActionScript. |
| Drawing guide | Choose **+ Add → Reference…** to load an [editor-only reference](svg-raster.md). Select multiple PNG/JPEG files there for a frame sequence. |

Use the **Frame** tool on an image to move, rotate, scale or change the pivot. Use the layer menu to replace, duplicate or remove an image. Replacement preserves the node's transform and binding. A different file can have different native dimensions. The current layer's **Opacity** edits the alpha component of CanvasItem **Modulate**. Changes made in the Inspector and in animation also appear here. A group multiplies child opacity. The saved child values remain unchanged.

Images support rigid bone binding, weighted mesh and shared Warp through a textured grid. On an image, a silhouette mesh follows the rectangular extent. Vector anchors, stroke editing and shape keys require vector artwork. A reference has its own visibility, transform lock, scale, position and opacity. Its row appears below the layers when loaded. Clicking its name fits the camera.

## Add files to Library

1. Open **Edit → Library → Assets → Project files → Add files to Library…** and select SVG, PNG or JPEG files.
2. Choose an existing project folder visible to Library. Check the report. Files already in the project and occupied names are skipped. If two sources share a name, only the first successful copy uses it. Rename the other source or choose another folder to keep both. A skipped or failed file does not undo earlier copies.
3. After Godot refreshes FileSystem, select the destination layer or group and insert a card. Insert twice for independent artwork. **Scene Undo affects the insertion only.** It cannot undo file copies or recover overwritten data.

Avoid dropping external files directly on the Godot window. [Godot can overwrite a file](manual-qa.md#library-import-warp-keys-and-layers) before you confirm a scene action. The Library command checks each destination before copying. Avoid other writes to that folder during import.

**По-русски.** Откройте **Edit → Библиотека → Заготовки → Файлы проекта → Добавить файлы в библиотеку…**. Выберите SVG, PNG или JPEG и существующую папку проекта. Уже добавленные файлы и занятые имена пропускаются. У двух одноимённых файлов сохранится первая успешная копия. Чтобы добавить второй, смените имя или папку. Проверьте отчёт. Ошибки не отменяют предыдущие копии.

После обновления FileSystem выберите слой или группу и вставьте карточку. Повторная вставка даёт независимый рисунок. **Ctrl+Z отменяет только вставку в сцену.** Не перетаскивайте внешние файлы прямо в окно Godot. Редактор может заменить одноимённый файл без предупреждения. Во время копирования не записывайте другие файлы в ту же папку.

## Check scale and registration

`samples/figure-scale-guide.svg` is a neutral 960 × 640 guide. Its cyan square is 100 × 100 units. The cross at (480, 400) marks the centre of the base. Open it through **Reference…** with a scale of 100% and centre X = 480, Y = 320. Toggle **Lock** before drawing. The guide stays behind artwork and is editor-only.

Before confirming a partial import, review the destination, stage dimensions and listed omissions. The final **Report** identifies the scene that holds the new resources.

## Format boundaries

A normal import batch is limited to 128 MiB of source files and 192 MiB of decoded images. PNG/JPEG files are limited to 64 MiB, 24 megapixels and 16384 pixels per side. [SVG rendering limits](svg-raster.md) are checked separately. For nontrivial SVG images or references install Inkscape 1.x locally. A higher rendering resolution preserves canvas units. For unsupported effects export the full **Drawing** as transparent PNG in the source application.

Animate converts its supported subset in memory before insertion. The adapter checks XML paths, element counts and depth, the archive directory and the remaining uncompressed XML budget. Packed libraries and timeline structures are embedded into the scene for Add File. The original Animate converter remains available to development tools that request a separate scene directory.

SWF and PSD are absent from the picker. A future static SWF adapter would need to decode the symbol table, drawing order and placement matrices without a Flash runtime. An optional converter could supply those records. A layered PSD adapter would need per-layer pixel buffers, bounds, groups, alpha and a clear policy for masks and blend modes. Importing only a flattened composite cannot recover the editable layer tree. Until those adapters have their own fixtures, export the graphic or individual layers from the source application.
