# Artwork layers and selection / Художественные слои и выделение

Each Figure retains its own artwork hierarchy and skeleton. Grouping preserves the original paths.

## Quick workflow (English)

In **Edit → Draw**, click **+ Layer** on an empty canvas. This creates **Layer 1** and its skeleton in one undoable action. Use the folder button for **Group 1**, then add layers inside it. New layers use the first available number across the scene. The labels follow the interface language. Existing Godot node paths stay intact.

Expand a vector layer to see individual paths and fills. Select one and press **F2** or right-click → **Rename path**. Double-click still opens Nodes. The name follows the path through save, Undo and Redo. Hidden, locked, imported and linked content, including linked stroke presets, is protected.

A single editable Figure normally stays out of the drawing tree. For a drop onto the root, enable **Scene → Show figure root**. The **Scene** menu also selects a root or adds another Figure with a skeleton. Multiple Figures keep separate branches. Selecting, hiding or locking a root, isolation and rigging can expose the hierarchy.

1. Select **Group**, **Layer**, or **Curve / Fill / Stroke** as the canvas selection target. Select a group for the whole assembled part, a layer for one drawing or image, or a curve for an exact editable path. Shift adds/toggles targets; Ctrl removes from an area or path selection. Group and child roots are deduplicated.
2. Right-click an ordinary group in Layers and choose **Isolate** to focus it. The tree shows the current branch; other artwork stays visible but dimmed on the Edit canvas. **Back** restores the whole context without changing the saved scene. The disclosure arrows still expand and collapse the tree. Double-click a layer name or press F2 to rename it; a linked scene opens its original.
3. Draw with Pen, Pencil, Rectangle or Ellipse. The style caption states whether you are creating a new path or editing existing artwork. For Pencil and primitives, the destination modifier offers **New layer** or **Into selected layer**. Rectangles and ellipses create independent layers by default. Choose the append option to add a new identifiable path to one selected, unlocked vector layer. Pen's **+ Path** adds another path in the current drawing.
4. To recolor, select the exact path or a layer with just one eligible path. Change Fill, Stroke or width. The original contour ID and anchor IDs stay intact. For a layer containing multiple paths, explicitly select a path; the editor does not choose an unrelated one. Multiple selected paths can be inspected as a selection, but an unsupported batch paint operation is refused. The compound boundary and its paint owner are distinct: a hole's geometry can be selected without treating its ignored paint as visible.
5. For whole-artwork **Warp**, **Mesh/Weights** or direct bone binding, select the layer(s) or group(s), not the individual path. The current whole-layer implementations refuse to silently broaden a path selection. Select the whole layer deliberately in Layers. An existing assigned effect can be reopened in context via **Influences**; a shared Warp shows its actual assigned members.
6. In **Library**, use **Assets** for artwork files, drawings, symbols, and scenes, or **Motion** for Figure clips and presets. Each tab remembers its source. Select a card for its type and full source tooltip; names are kept short unless ambiguous. The insertion buttons distinguish independent copies and linked instances. Imported Animate symbol drag creates a linked instance, while double-click opens the original. The Godot FileSystem remains the project file browser.

## Filling between strokes: current supported subset

The Bucket first handles an existing closed path as before. To make an independent area fill:

1. Choose one ordinary independent vector layer and draw a simple closed boundary from multiple separate open stroke paths. Endpoints must actually coincide (use Snap); the tool does not guess at visible gaps.
2. Select the layer (or explicitly select all boundary paths), choose a visible Fill color, activate **Bucket**, and click the empty area inside the boundary.
3. The tool copies the boundary's Bézier curve into one new filled path, behind the original boundary strokes. It keeps all source ID/geometry. Ctrl+Z removes only the generated fill. The new fill is independently editable; it is not a live constraint that follows later edits of the boundary.

A static closed figure eight has one path and one fill. Bucket on either lobe recolors both. Moving a node to remove the crossing restores ordinary filling.

For intersecting independent open strokes on one editable layer, use **Shift+Bucket** to trace one bounded face, including transversal cubic intersections. It can also create a compound fill for one unambiguous nested hole. It keeps the source paths intact. Ordinary Bucket still uses the simple endpoint-connected case. Both modes refuse ambiguous or unsupported topology, open gaps, cross-layer boundaries, raster content, protected or hidden paths, imported/linked/animated/deformed layers and unsupported line profiles; multiple nested holes and self-intersections are not covered by the new mode. These restrictions do not disable ordinary closed-path filling or compound-path authoring. They avoid inventing a second live deformation system or silently changing source geometry.

## Быстрый маршрут (русский)

В режиме **Редактировать → Рисунок** нажмите **+ Слой** на пустом холсте. «Слой 1» и его скелет создаются за один шаг и отменяются вместе. Кнопка с папкой создаёт «Группу 1». Выберите её, чтобы добавить слои внутрь. Новый слой получает первый свободный номер во всей сцене. Подпись зависит от языка интерфейса и не меняет существующие пути узлов Godot.

Раскройте векторный слой, выберите один контур или заливку и нажмите **F2** либо **ПКМ → Переименовать контур**. Двойной щелчок открывает «Узлы». Имя сохраняется вместе с рисунком, работают отмена и повтор. Скрытые, заблокированные, импортированные и связанные объекты защищены, в том числе контуры со связанным профилем штриха.

Корень единственной доступной фигуры обычно скрыт. Для переноса прямо в корень включите **Сцена → Показывать корень фигуры**. В меню **Сцена** также можно выбрать корень или добавить фигуру со скелетом. У каждой фигуры своя ветка. Корень виден при его выборе, скрытии или блокировке, а также при изоляции и работе с ригом.

- В Выделении выберите глубину: **группа → слой → контур**. Клик по группе даёт общий объект; Shift добавляет участника. Для назначения общего Warp, Mesh или кости выберите сам слой/группу, а не только контур.
- ПКМ по группе → **Изолировать** фокусирует её ветку. Двойной щелчок по имени слоя или F2 переименовывает слой. Внешние рисунки остаются для ориентира, но приглушаются. **Назад** возвращает весь объект. Это лишь режим редактора, он не меняет игровой результат. Существующие связи сохраняются; выход из фокуса нужен для переноса или перегруппировки за его пределами.
- **Новый слой / В выбранный слой** у карандаша и фигур определяет назначение следующего контура. Прямоугольник и эллипс по умолчанию самостоятельные. Для изменения существующего цвета выберите его конкретный контур, не создавая рисунок заново.
- У статической замкнутой восьмёрки один контур и одна заливка. Ведро в любой петле перекрашивает обе. В режиме «Узлы» можно убрать пересечение без разрезания пути.
- Для отдельной заливки между открытыми штрихами разместите их на одном редактируемом слое. Если концы соединены, щёлкните внутри Ведром. При поперечных пересечениях, в том числе на кривых, нажмите **Shift + Ведро** внутри нужной ограниченной области. Поддерживается и одно однозначное вложенное отверстие. Исходные штрихи сохраняются. Отмена убирает заливку одним шагом.
- Для этого режима не подходят зазоры, границы на разных слоях, самопересечения одного штриха, неоднозначные вложения, защищённые, скрытые, растровые, импортированные, связанные, анимированные и деформируемые границы. Есть ограничения по профилям линий.
- В библиотеке **Заготовки** и **Движения**: одна карточка, источник в подсказке, ясный выбор между независимой копией и связанным экземпляром.

See [artist guide](README.md), [tools and keys](tools.md), and [engineering checks](engineering-checks.md).
