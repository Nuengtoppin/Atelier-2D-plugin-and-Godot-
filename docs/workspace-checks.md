# От первой линии до ключа в Edit

[Карта команд и владельцев](workspace-commands.md) · [Слои и библиотека](artwork-layers.md) · [Запуск тестов](../CONTRIBUTING.md#run-godot-checks)

## Что находится где

**Сверху** выберите удобный вид. Рисунок, Риг, Деформация и Движение подсвечивают группы, сохраняя текущий инструмент. Кнопка «Движение» сама не запускает клип. В строке под видами видны инструмент, цель и его быстрые настройки. При недостатке места прокрутите строку горизонтально. Дополнительные параметры открывает «Ещё». У сетки эта кнопка называется «Сетка…», у Warp — «Решётка…». При малой ширине остаётся многоточие. Кнопки завершения и отмены остаются у правого края.

**Слева** стрелка рядом со значком раскрывает группу. Например, для сетки откройте «Деформация» и выберите «Сетка и веса» из любого вида. Значок показывает активную операцию в группе, а после выхода возвращается к последнему выбору для проекта. У серого пункта указана причина блокировки.

**Справа** откройте Инспектор для выбранных объектов. Если два контура отличаются по цвету, проверьте пометку о разных значениях. В «Параметрах» остаются регуляторы, в «Воздействиях» видны назначения. **Внизу** выберите канал и образец цвета. Кнопка «Таймлайн» открывает просмотр, «Стоп» останавливает воспроизведение внутри него, «Выйти» возвращает исходную позу.

## Короткая проверка мышью

1. Откройте [Workshop](../Workshop.tscn) и сохраните сцену под своим именем. В «Слоях» нажмите кнопку добавления слоя. В группе рисования выберите «Линия», поставьте четыре точки, закончите путь. На том же слое повторите с «Контур» и «Форма». Должны появиться три пути. Похожие команды в меню «Слои» явно начинают новый слой.
2. Переключите цель выбора на кривую и щёлкните по форме. Убедитесь, что меняете выделение. Внизу задайте красную заливку и синий штрих. Попробуйте градиент. Отмените и верните изменения. Две соседние кривые и цвета для новых линий должны сохраниться.
3. Выберите открытую линию и нажмите **N** на холсте. Потяните участок между узлами, двойным щелчком добавьте точку. Выберите симметричные ручки. На конце линии примените «Остриё». Проверьте нулевую ширину в этой точке и прежнее положение ручек.
4. В «Соединениях» выберите соединение концов. Откройте другое меню и закройте его по **Esc**. Соединение всё ещё ждёт второй конец. Следующий **Esc** или **Ctrl+Z** отменяет ожидание. Удерживая узел, прокрутите колесо в обе стороны и отпустите. Одна отмена должна вернуть точки и обе ручки. Повторите с **Esc** до отпускания, затем **Ctrl+Shift+Z** должен вернуть первый перенос. **Alt+M** переключает магнит. Проверяйте отдельно магнит, изменение топологии, сохраняемый шов и маску AutoPatch.
5. Вернитесь к выделению слоя. Нарисуйте отдельный прямоугольник, добавьте его к выделению через **Shift** и смените все четыре вида. Выделение, камера и история должны сохраниться. Выберите весь прямоугольник. В группе костей протяните одну кость и нажмите **Enter**. Смените вид и проверьте прямой вход в цепь, сетку, швы и Warp. Первый явный вход в Warp для подходящего слоя может назначить решётку. Перед этим убедитесь, что выбран нужный слой.
6. Для шва по четырём точкам выберите замкнутую форму, затем команду шва. Укажите направляющую на другом слое, выберите две точки на форме и две на направляющей. Проверьте отмену предварительного шва. Чтобы хранить шов, его нужно явно записать. Пошаговый пример работы с сеткой и швами есть в [практикуме Willow](willow-workflows.md#кратко-по-русски).
7. На прямоугольнике откройте ключ формы, выберите ручной источник и нажмите «Назначить». На значении 45 передвиньте одну точку. Вернитесь в основу, нажмите **Ctrl+S** и переоткройте сцену. Исходная геометрия должна остаться прежней, а ключ по-прежнему должен менять точку. **F6** запускает текущую сцену, **F5** в этом проекте запускает Mole. Остановите игру через **F8**.

## Как повторить автоматические сценарии

В корне проекта выполните команды для Godot 4.7.2 Standard. Замените `godot` путём к консольному исполняемому файлу, если он отсутствует в PATH. Для каждого запуска используйте новый каталог вне проекта. Вторая команда требует рабочего графического драйвера и открывает окна.

```powershell
python -B tools/run_checks.py --godot godot --language en --out ../qa-edit-en --filter "^(WorkspaceActions|Edit19Layout|Edit20Palette|CommonTools|WindowGestures)$"
python -B tools/run_checks.py --godot godot --language ru --gpu --out ../qa-edit-ru --filter "^(PlayWorkspace|PlayArtist|PlayWillow|PlayWave|WindowArtistRuntime|WindowMesh|WindowGestures|Native2DIsolation)$"
```

Для ручной сетки выделите отдельный векторный слой без сетки и жёсткой привязки. Откройте **Сетка и веса → Сетка… → Вручную**. Поставьте две точки и смените вид. Нажмите **Готово**. Обе точки должны остаться на холсте. **Esc** или **Ctrl+Z** убирает черновик, сохраняя слой. Повторите с четырьмя точками. **Enter** или щелчок по первой вершине создаёт сетку. **Готово** создаёт её и выходит из инструмента. Один **Ctrl+Z** возвращает слой без сетки.

Выберите **Поверхность** и откройте «Ещё». Здесь находятся создание поверхности, наложение и перепривязка контура. У инструментов деформации закрытие меню по **Esc** возвращает к текущей операции. В режиме кисти щелчок по холсту закрывает «Ещё». На рисунке не должно быть мазка до следующего нажатия. Проверьте, что при переключении между сеткой, Warp, швами, AutoPatch, влияниями и поверхностью размер холста остаётся тем же.

[WindowMesh](../tests/godot/window_mesh_check.gd) открывает Daisy на 1280 × 720. Для ручной проверки выберите слой Stalk, откройте «Сетка и веса» и переключите «Кисть» → «Поза · изгиб» → «Основа · узлы» → «Вес %». Проверьте цель вверху. У позы есть свой уровень ручек и радиус влияния. Поля кисти весов видны только при активной кисти. У Warp уровень и Bézier выбираются в одном меню.

[WorkspaceActions](../tests/godot/workspace_actions_check.gd) начинает с пустой сцены, использует настоящие кнопки и меню и проверяет отмену и повторное чтение с диска. В этом сценарии предпросмотр шва отменяется. [WindowArtist](../tests/godot/window_artist_check.gd) отдельно записывает сетку, шов, AutoPatch и мягкий контур. [Проверка игровых процессов](../tests/godot/play_shortcuts_check.gd) ждёт подтверждения от игрового окна и останавливает его даже при потере ответа. В режиме без графики используется сохранение через API редактора. Нажатие **Ctrl+S**, кадры и запуск игры требуют графического прогона.

Проверки рабочего места относятся к изменению после `5d6aa64`. [Результаты инженерной ревизии](engineering-checks.md) относятся к предыдущей контрольной точке. Изменение размеров холста влияет на сравнение кадров, поэтому при повторных замерах записывайте и размер окна, и размер холста.
## Independent region and eyedropper acceptance / Заливка области и пипетка

The four-stroke proof uses ordinary Edit controls, not a prebuilt drawing. Open Workshop, add one artwork layer, choose **Line** in the left Pen family, place two anchors, and finish. Repeat for four separate strokes with coincident endpoints. Select the whole layer using **Layer** as the canvas target (the last authored path can remain selected). Activate **Bucket**, choose a visible Fill color, and click inside. The new fill sits behind the original four independent strokes. Undo removes just that fill. With Nodes, move one endpoint to open a gap; select the layer again and the Bucket refuses the unclosed boundary without changing history. Undo the node edit, select the layer and color again if needed, fill, save the scene, and run F6. This is a static editable fill, not a binding that follows the original strokes automatically.

В пустой сцене Workshop создайте один слой, затем четыре открытые линии через семейство Пера → «Линия». Ставьте по две точки, завершайте каждую линию; соедините концы точно. Выберите **весь слой**, не одну последнюю кривую. Включите ведро, выберите цвет и щёлкните внутрь. Ctrl+Z удаляет только новую заливку; исходные кривые остаются. Инструментом узлов разомкните один угол, снова выберите слой: ведро откажется заливать разрыв. Отмените правку узла, заново при необходимости выберите слой и цвет, восстановите заливку, сохраните и запустите F6.

![Real region-fill check](screenshots/region-fill.png)

When using the eyedropper, the active destination (Fill or Stroke) is shown before sampling. The sampled source can be a vector fill, stroke or undeformed raster pixel. An open stroke temporarily selects Stroke, without losing the previous Fill choice when the path closes. Color sampling preserves the other paint channel, alpha and width; use one Undo to reverse the applied color. Direct region-fill boundaries and import restrictions are listed in [Artwork layers](artwork-layers.md).

These checks drive real Godot editor Window events and use the actual Compatibility renderer; physical tablet ergonomics and individual artist preferences remain manual checks. Reproduce the targeted tests with:

```sh
python -B tools/run_checks.py --godot godot --out ../qa-region --gpu --filter "^(ArtistRegion|PlayRegionArtist|CommonTools)$" --language ru
```
### Integrated Windows acceptance · 29 December 2026

On the integrated workspace checkpoint `67af6b6`, Windows Godot 4.7.2 Standard passed 201 headless suites / 1047 cases in each of EN and RU. The separate real OpenGL runs passed 99 suites / 697 cases in EN and 40 suites / 230 cases in RU, including the F5/F6 child launches. The final icon and paint-channel polish was then checked in a targeted suite: 80 passing cases across the ten existing graphical suites in EN (on `8f514e2`), plus the corrected visible region workflow and F6 (6 cases on `3d73777`), and all 86 cases in one final RU run on `3d73777`, with no failures or skips in the successful targeted runs. Earlier iterations of the new region fixture exposed missing explicit layer selection after drawing and Undo; the final visible workflow includes those steps. The subsequent document, screenshot and test-minimum updates do not alter production scripts. The previous performance benchmark was not repeated for cosmetic changes.
