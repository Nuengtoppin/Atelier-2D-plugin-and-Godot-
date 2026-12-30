# Идеи для обсуждения / Future concepts

Открытые вопросы для авторов и контрибьюторов. Они не входят в критерии beta.

These are discussion topics. None is a beta requirement or a committed API.

## 1. Две стороны группы / Front and Back

В режиме изоляции группы можно было бы добавить вторую сторону с нуля или создать её зеркальной копией. Обе стороны редактируются независимо, но используют общую опору и параметры. При повороте рукава какая сторона перекрывает другую и когда меняется порядок отрисовки? Это опция для 2D, без UV-развёртки и обязательного этапа моделирования.

An isolated group could optionally hold two drawings with a shared pivot and parameters. Start the back blank or mirror the front once, then edit each side independently. Compare how Live2D uses [XY parameters](https://docs.live2d.com/en/cubism-editor-tutorials/xy/) for a turn and [draw order](https://docs.live2d.com/en/cubism-editor-manual/draworder/) for overlap. Could the artist set the crossing point directly?

## 2. Каталог эффектов / Finding and editing effects

Сейчас есть [Surface](effects-travel-surface.md), [Warp](bezier-warp.md), [Mesh](artwork-layers.md) и [упругие линии с температурой](temperature-b2.md). Каталог мог бы показывать доступные инструменты, а список на слое или группе — уже применённые эффекты. В [Layers](deformer-layers-qa.md) уже видны участники деформеров. В [плане для Inspector](contributor-tasks.md#mesh-and-inspector) порядок стадий фиксирован. Приоритет доступен только там, где его поддерживает эффект. Для хранения и повторного применения данных и пресетов эффектов в **Library** можно развить существующие механизмы работы с клипами и [материалами Figure](c03.md).

- Деформация и физика. Можно ли настройками получить ткань, мягкое тело или «живой объём»? Разрыв остаётся гипотезой.
- Внешний вид. Светофильтры, цвет, прозрачность и режимы смешивания. «ПФО» — рабочее название.

Following the [After Effects catalog](https://helpx.adobe.com/after-effects/desktop/apply-effects-and-animation-presets/effects-and-animation-presets/effects-animation-presets-overview.html), browse available effects separately from those applied to a layer or group. [Layers](deformer-layers-qa.md) already shows deformer members. The [Inspector proposal](contributor-tasks.md#mesh-and-inspector) keeps stage order fixed and exposes priority only where supported. **Library** could extend existing clip and [Figure material](c03.md) workflows to store and reuse effect data and presets. Could cloth, soft bodies and volume response be presets? Tearing is speculative. Light filters, color, alpha and blend modes belong in a visual category. “ПФО” is a working label only.

## 3. Карта влияния / Influence map

В Mesh уже есть карты весов костей по вершинам. Общую карту влияния можно развить на этой основе. Например, у рукава можно оставить манжету жёсткой, плавно усиливая движение к локтю. Маска или градиент задаёт локальный вес от 0 до 1. Форма — линейная или радиальная. Спад — линейный, мягкий или гауссов. Вес отвечает за силу воздействия. Как сочетать кости, Warp, физику и Surface при пересечении масок? Смешивание цветов остаётся отдельной операцией.

Mesh already stores per-vertex bone weights. A shared influence map could extend that same weighting logic. Compare [Blender vertex groups and modifier masks](https://docs.blender.org/manual/en/latest/modeling/modifiers/common_options.html) with [Live2D physics inputs and outputs](https://docs.live2d.com/en/cubism-editor-manual/physical-operation-setting/). A linear or radial gradient could use linear, smooth or Gaussian falloff. A local weight of 0–1 describes strength. How should bones, Warp, physics and Surface combine when their masks overlap? Keep evaluation order and priority separate from spatial weights and color blending.

### P3

**После [одного параметра](contributor-tasks.md#mesh-and-inspector), только для обсуждения.** У рукава одновременно сгибается локоть и надувается ткань. Допустимы ли обе формы вместе? Сравнить сумму смещений с ограничением вкладов только в зоне пересечения. Проверять треугольники и жёсткую манжету. Отдельно выяснить, стоит ли повторно использовать карту между эффектами с разными координатами и добавить направляющую вдоль рукава. Сохранить отдельные роли Mesh, Warp, Surface и швов.

**Beyond [one parameter](contributor-tasks.md#mesh-and-inspector), for discussion only.** A sleeve bends and billows at once. Can two individually safe shapes fold a triangle together? Compare adding offsets with limiting contributions only where they overlap. Check the cuff stays rigid. Could effects in different coordinate spaces share a mask? Would a guide down the sleeve help? Keep Mesh, Warp, Surface and seams distinct.

Ориентиры для интерфейса / Cubism UX references · [Blend shape weight limits](https://docs.live2d.com/en/cubism-editor-manual/limit-settings-for-blend-shape-weights/) · [Deform Paths](https://docs.live2d.com/en/cubism-editor-manual/deformpath/)

## 4. Сборка для Godot / Game resources

**Сейчас** [Figure → Actor](runtime-actor.md) и **Publish / Update animations** уже позволяют использовать рисунок и анимации в игре. **Вопрос** — нужен ли отдельный сборщик, который сохранит художественный проект отдельно и перенесёт в игру только сцены и их зависимости, без черновиков и редакторских данных?

Можно сравнить варианты Live, Optimized и Baked по частям персонажа. Например, оставить взгляд интерактивным, а движение ткани упростить или запечь. Как сохранить ID и связи при обновлении? Сравнить изображение и реакцию на ввод, размер сборки и время кадра.

The existing Figure → Actor workflow and animation publishing remain available. Should a collector copy only game scenes and required resources while keeping the editable original separate? Live, Optimized and Baked are possible per-part choices. Simplifying physics or [baking motion](https://docs.blender.org/manual/en/latest/physics/baking.html) could trade interactivity for speed or change storage costs. Check IDs, links, visual output and control behavior after each update.

## 5. Отверстия / Holes

[Составные контуры SVG](svg-editable.md) сохраняют отверстия. [Shift+Bucket](artwork-layers.md) поддерживает одно однозначно вложенное отверстие. При импорте FLA некоторые отверстия могут заполниться. В локальной ревизии [Ножницы](scissors.md) уже вычитают простые фигуры. Импорт распознаёт однозначную вложенность Animate Punch. Сложные пересечения и неоднозначные границы остаются открытым вопросом.

SVG compound fills preserve holes, and Shift+Bucket supports one unambiguous nested hole. Some FLA imports fill the opening. The local [Scissors](scissors.md) revision supports simple cutouts and unambiguous nested Animate Punch contours. Intersections and ambiguous boundaries still need investigation.

## 6. Кисть из символа / Symbol brush

Можно ли выбрать любой символ как штамп и повторять его вдоль свободного штриха? Например, для ветки с листьями задавать шаг, разброс размера и угла. Сохранённое начальное значение (seed) позволило бы повторить раскладку. Падение листьев могло бы стать отдельным эффектом. Ещё одна идея — вести статическую или анимированную текстуру вдоль деформируемой кривой, сохраняя исходный путь редактируемым.

An artist could stamp a chosen symbol along a freehand path, vary leaf size and rotation with a seed and later add a falling effect. Could a static or animated texture follow a deforming curve while the original path stays editable? For repeated symbols, keep spacing and seeded variation reproducible when reopening a scene. These experiments are separate from basic Pencil presets.

Compare the [Animate Brush tool](https://helpx.adobe.com/animate/desktop/animation/custom-brushes.html) for drawing and smoothing, [Photoshop Brush Settings](https://helpx.adobe.com/photoshop/desktop/apply-painting-techniques/brushes-presets/display-brush-panel-brush-options.html) for organizing controls, and [Texture and Dual Brush](https://helpx.adobe.com/photoshop/desktop/apply-painting-techniques/brushes-presets/textured-and-dual-brush-settings.html) for texture experiments.
