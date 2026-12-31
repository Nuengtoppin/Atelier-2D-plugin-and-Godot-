# Alpha.9 — focused regression and manual QA

## Elastic path input

**0.27.0-alpha.9 · 31 December 2026 · Windows · Godot 4.7.2 Standard and .NET.** Automated input in real Godot windows. Physical mouse and tablet acceptance is pending.

**Проверить вручную.** В отдельной копии проекта задайте для базового окна 960×640 режим растяжения `canvas_items` и сохранение пропорций `keep`. Откройте [Willow](../examples/Willow/Studio.tscn) и запустите F6 в отдельном окне. Потяните за свободный конец **Silk → Elastic**. Попробуйте 720×480, 960×640, 1440×960, затем широкое и высокое окно с полями. Конец должен следовать за указателем, крепление оставаться на месте. Отпустите кнопку и потяните за пустое место вдали от линии. Захвата быть не должно.

**Результат.** В отдельной игровой сцене два пути ввода дали 2 из 12 правильных результатов до правки и 12 из 12 после неё. При 75% пропал ложный захват в пустой области. Дрейф закреплённого конца равен нулю. В восьми штатных запусках получено 50 PASS, 0 FAIL, 0 SKIP. Проверки в игровой сцене посчитаны отдельно. Физической мышью и пером пока не проверяли.

**Reproduction.** In a disposable project copy, set the 960×640 base window to `canvas_items` stretch and `keep` aspect. Run Willow with F6 in a separate window. Pull the free end of **Silk → Elastic** at the sizes above, including a window with side or top margins. Release and try dragging empty space. The visible end should follow the pointer while its anchor stays fixed. Empty space should leave the line alone.

**Evidence.** Godot already removes window stretch and margins from incoming events. [Art.pull](../addons/atelier/runtime/art.gd) now maps the path into those same viewport coordinates. Edit still supplies its own transform. The [Q08Boundary regression](../tests/godot/q08_boundary_check.gd) sends raw window positions with a translated canvas and a scaled drawing. It failed on the old runtime and passed with the fix.

- **Game window.** `Window.push_input` and `Input.parse_input_event` each exercised five visible grabs at 720×480, 960×640, 1440×960, 1120×640 and 960×800, plus one empty click at 75%. Pixel checks accounted for margins outside the rendered texture. Correct outcomes rose from 2/12 to 12/12. Both entry points also passed on a separate transformed line with Escape or right-click cancellation.
- **Editor and runtime.** Eight runs recorded 50 PASS, 0 FAIL and 0 SKIP. Q08Boundary contributed 5 each in EN headless and RU GPU. FreeRope, Willow, WholePath, WholePathRuntime, Edit13Links and PlayWillow contributed 3, 5, 9, 4, 16 and 3. GPU F5/F6 launched Mole and Willow at 960×640. A separate 1440×960 check launched a game and its editable Figure. F8 stopped each child. The separate game and line probes are excluded from the suite total.

## Library import, Warp keys and Layers

**0.27.0-alpha.8 · 31 December 2026 · Windows · Godot 4.7.2 Standard and .NET · automated input.** Artist acceptance with a physical mouse or pen is pending. This is a targeted follow-up to the [alpha.7 findings](#library-layers-and-warp).

**Проверить вручную**

1. В разделе **Библиотека → Заготовки → Файлы проекта** нажмите **Добавить файлы в библиотеку…**. Выберите внешний SVG и папку проекта. Повторите с другим файлом того же имени. Ожидается сообщение «имя занято». Сравните содержимое обоих исходников и файла в проекте. **Не перетаскивайте файлы из ОС прямо в Godot.** В чистом проекте без Atelier программное событие `files_dropped` заменило одноимённый SVG без диалога. Физическое перетаскивание не проверяли. Отмена в сцене не возвращает файлы.
2. Назначьте A и B общий Warp, C — отдельный. Задайте ключи силы только на B. Выберите A и попробуйте снять Warp через «Влияния» и сам инструмент. Оба указывают на B. Esc во время изгиба возвращает исходную форму. В старой сцене с ключами без решётки откройте **Движение → Групповой ключ**, выберите сохранённый параметр и слой B, затем **Сила Warp → Снять свойство**. Проверьте Ctrl+Z и повтор. До отвязки открытие Warp не назначает новую решётку этому рисунку.
3. Через F2 назовите слой, затем отдельный контур `Up`. Выберите соседний слой. В русской версии должны находиться и «Вверх», и `Up`. Проверьте отмену переименования, перетаскивание рамки и выбор сквозь отверстие.

**Результат.** В 16 выбранных запусках штатных проверок зафиксировали 194 PASS, 0 FAIL, 0 SKIP. Ввод программный. В отдельном маршруте Edit внешний SVG добавили через диалоги, создали две независимые копии, передвинули вложенную группу A, изменили Warp и записали ключи силы. После Undo/Redo, сохранения, открытия и F6 копия B и исходный SVG совпали с исходным состоянием. Задержка выбора на тяжёлых сценах остаётся заметной.

**Checks and limits**

- **Library.** The editor dialogs copied a read-only SVG once. A second import skipped the occupied name. Two sources with the same filename, existing project paths, cancellation, missing files, format errors, PNG and JPEG were checked. A stock project without Atelier reproduced the overwrite through a synthetic root window event. [Godot's file drop handler](https://github.com/godotengine/godot/blob/4.7.2-stable/editor/editor_node.cpp#L7041-L7089) runs separately. A physical desktop drop was not tested. Use the [explicit command](add-file.md#add-files-to-library) and avoid simultaneous writes to that folder.
- **Warp.** With B alone keyed on shared A+B, both Inspector and the tool blocked removal from A and named B. Escape restored the active drag. An older scene with a detached channel and its original parameter showed a warning. Group key allowed explicit removal, Undo and Redo. Reopen and headless F6 matched the expected states at 0/50/100, including the independent C.
- **Layers.** F2 search matched the stored `Up` and the Russian editor label «Вверх» on a layer and a path after selecting a neighbour. Undo restored paths and IDs. A temporary snap probe initially assumed a 48-unit step at 44% zoom. The 24-unit step spans 10.56 px there. With zoom fixed, all seven cases passed, including 48 units at 30.064%, multiple targets, independent point snapping and one Undo. Snap code was unchanged.
- **Coverage.** The 16 selected runs recorded 194 PASS, 0 FAIL and 0 SKIP. Library and linked scenes contributed 31, Warp and shared parameters 38, Layers and selection 52, geometry, cuts and gradients 73. Counts include the RU/EN runs of Library and selection once each per language. The separate smoke, probes and measurements are excluded. The smoke used the Library dialogs, two independent copies, a nested group move, Warp strength keys, native history, save, reopen and headless F6. B and the SVG stayed unchanged.

### Edit timings

**Время от ввода до конца отрисовки кадра / Input to frame post-draw, p50 / p95 in ms.** Each cell shows alpha.7 → alpha.8. Windows, Godot .NET 4.7.2 Compatibility, GTX 1070, 1920 × 1080, 100% zoom, RU. The same three saved scenes with compound fills and the same synthetic input script ran before and after. Each row uses 4 warm-ups and 24 measured events per gesture. Clicks alternate between the bottom two drawings. Each move belongs to a single continuous drag, undone once.

| Layers / слои | Hover / наведение | Click / щелчок | Move / перенос | Redraw / отрисовка |
| ---: | ---: | ---: | ---: | ---: |
| 10 | 22.48 / 24.03 → 9.07 / 10.52 | 79.67 / 88.36 → 38.42 / 42.14 | 19.62 / 36.35 → 9.39 / 10.26 | 21.02 / 22.22 → 8.74 / 9.81 |
| 40 | 78.99 / 83.81 → 27.35 / 29.12 | 254.03 / 283.43 → 95.68 / 98.69 | 135.53 / 141.04 → 25.05 / 26.19 | 78.85 / 86.96 → 27.27 / 28.17 |
| 100 | 202.22 / 212.52 → 71.86 / 79.40 | 629.16 / 659.35 → 235.93 / 251.22 | 352.59 / 375.03 → 64.24 / 80.88 | 200.02 / 203.93 → 70.06 / 90.19 |

On 100 layers, median bottom hit testing fell from 181.03 to 51.77 ms. Top hit testing stayed near 1.35 ms. The scene poll used to redraw an already painted transform within the same frame. On 40 and 100 layers, 24 moves now produce 24 draw passes instead of 48. **Clicks still produced 48 passes for 24 events.** These are Edit measurements. Runtime FPS and physical device latency were not measured.

На 100 слоях p95 щелчка снизился на 62%, движения рамки — на 78%. На 40 и 100 слоях за 24 движения получилось 24 прохода отрисовки вместо 48. За 24 щелчка осталось 48 проходов. Это замеры Edit в конкретных сценах. Частоту кадров игры и задержку физического устройства не измеряли.

## Selection fixes

**Alpha.7 · 30 December 2026 · ручная приёмка художником не проводилась.** This corrective release uses the editor changes reviewed at `e7ebb19`. See [Mesh and Inspector](#mesh-and-inspector) for the separate Mesh results and limitations.

**Review.** The group frame passes its existing hit list to the standard context menu. The Inspector uses the deferred Layers action and keeps the selection only for drawings on that same Warp. Scene, visibility, lock and gesture checks still run. No new controls, translations, runtime changes or file migrations were needed. The runner thresholds, dependency checks and strict contour comparisons are unchanged.

**Release smoke.** Godot Standard 4.7.2 headless, Windows, isolated English and Russian profiles. Each run reported 24 PASS, 0 FAIL, 0 SKIP. Overlap07 exercised native 2D and an extra Edit viewport right-click in a temporary copy. In both profiles the plugin reported `0.27.0-alpha.7`. RevisionEffectsRig exercised the shared Warp, path selection, Cancel, Done and Undo/Redo. These checks overlap the earlier 129 passes per configuration recorded below. The full hosted run is separate.

**Что проверить вручную**

1. В Edit выделите группу, выберите цель «Кривая» и нажмите ПКМ на перекрывающихся контурах внутри рамки. В тесте с тремя попаданиями появились «Под курсором · 3» и «Under cursor · 3». Проверьте, что до выбора строки выделена группа, после выбора активен нужный контур, а история Undo не изменилась.
2. Выделите два рисунка с общей сеткой и откройте её через Inspector → «Влияния…». В тесте строка Warp показывала двух участников и статус «В ПОКОЕ» / «AT REST». Оба рисунка должны остаться выделенными. Повторите с одним контуром, затем проверьте блокировку одного участника.

Ввод в этих проверках был программным. Удобство работы физической мышью или пером и поведение на других устройствах ещё предстоит оценить.

## Library, Layers and Warp

> **Alpha.7 archive / Архив alpha.7.** [Follow-up and current workarounds / Повторная проверка и актуальные рекомендации](#library-import-warp-keys-and-layers)

**0.27.0-alpha.7 · 2026-12-30** · [`c703d8f0`](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/commit/c703d8f0e4809dc9f0d545460a9a1d50f9efff65) · [CI ✓](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/actions/runs/52811140269)

### Проверка и обходные пути

**Риск потери файла.** В тестовой папке FileSystem уже лежал SVG. При программной имитации переноса на Edit другого SVG с тем же именем Godot заменил файл проекта без подтверждения. Undo убрал слой, но не вернул файл. **В Проводнике скопируйте файлы с уникальными именами в выбранную папку проекта, затем вставляйте их через «Библиотека → Файлы проекта».** Не перетаскивайте внешние файлы на окно Godot.

Замена воспроизвелась и на экране 2D. Godot 4.7.2 сам копирует файл по имени в папку под указателем или в текущую папку. Atelier отдельно обрабатывает вставку. Проверка имени только в плагине не предотвращает штатное копирование. Физический перенос из Проводника с отключённым плагином не проверяли.

**Что прошло.** Из одного SVG в проекте создали копии A и B с независимыми кривыми и ID. В Layers за ручку рамки переместили вложенную группу копии A, изогнули Warp и задали силу 100 / 50 / 0% при значениях параметра 0 / 50 / 100. Undo/Redo каждой правки, повторное открытие и запуск сцены через F6 сохранили ожидаемые контуры и связи. B и исходный SVG не изменились. Отдельно проверены связанные символы и «Сделать независимым». Общая библиотека внешних папок остаётся в планах.

**Другие открытые проблемы по приоритету**

1. **Скрытые ключи Warp.** Назначьте A и B общий Warp, а C — отдельный. Запишите ключи силы только для B. Inspector блокирует снятие общей решётки. «Warp → Ещё → Снять Warp» с A или B снимает её с обоих. Та же команда обходит защиту и у одиночного Warp с ключами. Ключи B остаются, «Снять свойство» недоступно, Inspector показывает «ДЕЙСТВУЕТ». Новая решётка подхватывает старые ключи. Независимый C не затронут. При необходимости верните решётку через Undo. Сначала в «Групповом ключе» выберите B → «Сила Warp» → «Снять свойство», затем снимайте Warp.
2. **Задержка Edit.** На 100 слоях p95 до кадра составил 851,6 мс для щелчка по нижним рисункам и 395,2 мс для шага переноса. Условия ниже.
3. **Поиск в RU.** Через F2 назовите контур `Up`, выберите другой слой и ищите видимую подпись «Вверх». Строка пропадает. Ищите по имени из F2 — `Up`. Имя и ID сохранены.

### Checks and workarounds

**File loss risk.** A simulated drop onto Edit silently replaced an SVG in the selected FileSystem folder with a different external SVG of the same name. Undo removed the layer but did not restore the file. **Use File Explorer to copy uniquely named files into a specific project folder, then insert them via Library → Project files.** Avoid dropping external files onto the Godot window.

The same window event also reproduced the overwrite on the 2D screen. Godot 4.7.2 copies by filename into the folder under the pointer or the current folder. Atelier handles insertion separately. A filename check in the plugin alone cannot prevent this native overwrite. A physical Explorer drop with the plugin disabled remains untested.

**What passed.** Placing one project SVG twice gave copies A and B independent curves and IDs. In Layers, we moved a nested group in A by its frame, bent its Warp and set strength to 100 / 50 / 0% at parameter values 0 / 50 / 100. Undo/Redo for each edit, reopening and running the scene with F6 preserved the expected contours and bindings. B and the source SVG stayed unchanged. Linked symbols and **Make independent** passed separately. A shared catalog of external folders remains future work.

**Other open issues in priority order**

1. **Hidden Warp keys.** Give A and B a shared Warp and C a separate one. Key strength only on B. Inspector blocks shared grid removal. **Warp → More → Remove Warp** on either drawing detaches both. It also bypasses the guard on a single keyed Warp. B retains its keys, **Remove property** becomes unavailable and Inspector reports **ACTIVE**. The old keys drive a newly assigned grid. C was unaffected. Undo the removal if needed. Use **Group key → B → Warp strength → Remove property** before removing the Warp.
2. **Edit latency.** At 100 layers, p95 input-to-frame latency was 851.6 ms for clicks near the bottom of the stack and 395.2 ms per drag motion. See conditions below.
3. **Russian search.** Rename a path to `Up` with F2, select another layer and search for the displayed label `Вверх`. The row disappears. Search for the original F2 name `Up`. The name and ID are intact.

**Условия замера / Measurement setup** · Windows, Godot 4.7.2 Mono, OpenGL Compatibility, GTX 1070, 1920 × 1080, zoom 100%.

- В сцене 234 контура, 2 122 точки и 66 отверстий. Измеряли от события до `frame_post_draw`, по 24 события после прогрева. На 24 движения пришлось 48 проходов отрисовки. Причина повторов не установлена. Перестройка дерева при каждом движении не подтверждена.
- The scene had 234 paths, 2,122 points and 66 holes. We measured from input to `frame_post_draw` for 24 events per series after warm-up. We saw 48 draw passes for 24 motions. The cause remains open. We found no evidence of a tree rebuild on every motion.

**Границы / Scope**

- В журналах CI по Warp — 54 PASS для RU и столько же для EN. Снятие Warp проверено отдельно в пяти headless-запусках. В Layers прошли 109 проверок, отдельный тест поиска дал 1 FAIL и 1 PASS. Для связки SVG → Layers → Warp → F6 сравнивались данные в Standard headless. Ввод программный. Ручной приёмки с мышью или пером ещё не было.
- The Warp review found 54 passes per language in the RU and EN CI logs. Five separate headless runs covered Warp removal. Layers passed 109 checks, with one failure and one pass in the separate search test. The SVG → Layers → Warp → F6 check compared data in Standard headless. Input was synthetic. Artist testing with a physical mouse or pen is pending.

[Godot 4.7.2 · folder selection](https://github.com/godotengine/godot/blob/4.7.2-stable/editor/docks/filesystem_dock.cpp#L2990-L2997) · [Native file copy](https://github.com/godotengine/godot/blob/4.7.2-stable/editor/editor_node.cpp#L7041-L7089) · [Atelier drop handler](../addons/atelier/editor/add_file.gd#L80-L88) · [Inspector guard](../addons/atelier/editor/effect_tree.gd#L291-L310) · [Warp removal](../addons/atelier/editor/warp_tool.gd#L427-L428)

## Alpha.6 release checks

**Alpha.6 release smoke · 30 December 2026.** Godot 4.7.2 .NET, Windows, EN, OpenGL Compatibility, single window, isolated profile. Edit reported `0.27.0-alpha.6` and reopened a neutral sleeve scene with two bones, a seam, Warp and a shared mesh key. A synthetic drag inside a triangle at the midpoint followed by Esc restored the pose without a history entry. F6 launched the scene in a separate process. The serialized comparison of vertices, four contours, the seam point, keys and topology signature matched the reopened editor byte for byte. These four checks are separate from the 169 headless passes.

**Повтор замера.** В контрольном запуске alpha.6 на том же рукаве при масштабе 100% задержка от события до кадра составила 26,90 / 39,63 / 39,84 мс (p50 / p95 / максимум, 32 движения). В первом прогоне p95 был 34,09 мс. Это два коротких замера в Edit на GTX 1070. Они не характеризуют частоту кадров игры.

**Preflight.** The alpha.5 tree lacked a UID for the ruler test, and the canvas profiler expected the layer loop to follow `visible_art()` immediately. The test now carries its generated UID. The profiler accounts for hover setup without moving the start of timing or relaxing the check for the render loop. The layout check and all 13 runner tests passed locally. The instrumented Simple and Travel scenes each redrew 240/240 frames. These checks are independent of the Mesh regression.

## CI alpha.6 · локальная проверка / local checks

[GitHub Actions on `5387a25`](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/actions/runs/52786107730) reported 11 failing suites and 7 blocked suites per language. Ten suites also failed on alpha.5 on Windows, where RevisionEffectsRig reached the obsolete bone caption. The selection loss in that suite first appeared on alpha.6.

| Scope | Reproduction and fix |
|---|---|
| Overlap07 | Right-click coincident curves inside a selected group frame. The menu now lists the hits and keeps the group selected. |
| RevisionEffectsRig | Reopen a shared Warp from the Inspector. Layers now preserves the selected members or exact contour. The check waits for deferred dispatch and verifies direct assignments and driven drawings. |
| Core, Polish, OpenArtwork, XYMultiReopen | Release the closing Pen click and explicitly select smooth continuation. At 100% UI scale, toggling rulers moves the migrated card from x=16 to 12 and back without changing its saved x=12, the second card or the pose. |
| Edit12Deform, Q07Ribbon, Q09Wave, LiveInk and LiveReopen | Replaced six obsolete calls with verified path selections. Click the middle of Plain in Nodes because both ends lie within the selected leaf’s edge hit area. |
| Edit23Reopen | [Also reproduced on alpha.1](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/actions/runs/52431882367). After Redo, Bone2D saved an angle one float32 step lower with Ubuntu glibc 2.39. Button retained 419 pre-Warp samples but reloaded with 441 generated points instead of 440 (about 0.000061 px difference). The fixture checks the Redo transform, sets the same 20° as Edit22 before saving, then compares the loaded pose, Bézier controls and strict contour counts. Both linked widths changed from 4 to 6. The independent copy stayed at 4. |

**Локально на `b5758b2`.** Godot Standard 4.7.2 headless, Windows и Linux x86-64 (Debian 13 с загрузчиком и библиотеками Ubuntu 24.04). В каждом из четырёх прогонов RU/EN по 129 PASS, 0 FAIL, 0 SKIP. Проверены все 18 затронутых наборов, XYMulti, Edit23Linked, BlockASelection и Edit21Inspector. Отдельно на Linux EN прошли 37 проверок BezierWarp, WindowMesh и Edit14Surface.

В `b8063cb` тест Core отправляет ПКМ через окно Godot по второй выбранной строке Layers при 1920×1080 и 1024×600. Повторные 16 PASS в каждой конфигурации в сумму не добавляли. Математика Warp и копирование ресурсов не менялись. Это результаты выборки в изолированных профилях. Статус полной матрицы публикуется в [GitHub Actions](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/actions).

## Alpha.5 release smoke

Release smoke on Godot 4.7.2 .NET, RU OpenGL, isolated profile. Plugin code from `febad9b` with version `0.27.0-alpha.5`. Edit reopened the neutral gradient figure eight with its fill and stroke. F6 launched the scene in a child process. Alpha was 0.502 in both lobes and 0 outside. Synthetic input only. The targeted runs below overlap and should not be added together.

## Совместимость инструментов и нагрузка / Compatibility review

База `2f96c80`, Godot 4.7.2, Windows, OpenGL, GTX 1070. Изолированный профиль, нейтральные сцены. Ввод синтетический через Edit и команды плагина. Без пользовательских файлов, физической мыши, планшета и сравнения в живом Adobe.

### Что попробовать

1. Нарисуйте два свободных штриха разной ширины и прозрачности. Сохраните и верните кисть в Library. Разрежьте первый штрих, отмените и повторите.
2. Вырежьте круг из одноцветного эллипса и прямоугольник из сплошной фигуры. Затем выберите внешнюю заливку и примените Linear с гауссовым спадом и Radial соответственно. Сохраните, откройте и запустите F6.
3. Переместите группу за ручку рамки с привязкой. В проверке опора попала в (256, 160) с шагом 32. Undo и Redo восстановили обе позиции.
4. В той же сцене на независимых слоях проверьте кость, шов и Warp. В общем параметре при значении 100 сохранены ход шва 70 и сила Warp 55. После открытия и F6 сохранились обе составные заливки, направляющая и привязка к Bone2D. Проверка общего сустава Rest сохранила масштаб, скос, отражение и разницу позы с Undo/Redo.

### Находки

| Класс и приоритет | Шаги и ожидание | Факт и статус |
| --- | --- | --- |
| Баг подсказки · P2 | Назначить ключ хода шва, выбрать источник и нажать ножницами. Ожидается пояснение, почему шов нельзя снять. | Раньше советовали сразу снять шов в Effects, где действие заблокировано. Исправлено в alpha.5 через существующую причину блокировки Travel. Проверено в RU Edit после открытия и EN Q05 с ключом и без него. Ничего не удаляется автоматически. |
| Недоработка производительности · P2 | Вести указатель в режиме выбора над множеством кривых и составных заливок. Ожидается плавный отклик. | На 40 и 100 слоях p95 превышает 100 мс. На ревью, конкретная стадия не установлена. |
| Неудобство · низкий приоритет | Попробовать вырезать отверстие после окраски градиентом. | Порядок операций важен. Сначала нужен вырез в простой заливке. Известное ограничение, защита сохранена. |
| Наблюдение · без дефекта | Применить ножницы к слою с костью, швом, Warp или составной градиентной заливкой. Ожидается отказ без правок. | Во всех четырёх случаях совпали ID, точки и ручки кривых, параметры, связи и версия истории. Подтверждено. |

### 202 секунды активного ввода

| Слои | Контуры / точки / отверстия | Движения | Edit p50 / p95 / max, мс | F6 p50 / p95 / max, мс |
| ---: | ---: | ---: | ---: | ---: |
| 10 | 24 / 232 / 6 | 1 344 | 27.36 / 29.77 / 40.55 | 0.39 / 0.43 / 0.64 |
| 40 | 94 / 862 / 26 | 480 | 95.79 / 103.46 / 118.29 | 0.81 / 0.95 / 1.26 |
| 100 | 234 / 2 122 / 66 | 192 | 256.29 / 272.62 / 296.06 | 1.68 / 1.94 / 2.33 |

Edit 1920×1080 измеряет от подачи движения до `frame_post_draw` с запросом перерисовки. F6 960×640 измеряет 150 интервалов `process_frame` при перемещении корня после прогрева. Условия различаются. p95 синхронной отправки события 0.22 мс не учитывает весь кадр. Пик рабочего набора редактора по выборкам Windows каждые 1.5 с составил 1 094 МиБ. Короткий прогон не исключает утечки.

Слои размножены программно. 21 цикл переключения Select, Nodes, Scissors, Pencil, градиента и фона, Grid Snap, Alt+M, отмены черновика через ПКМ или Esc и переноса группы с Undo/Redo прошёл без падений и расхождений. Проверено переключение магнита, точность захвата и ограничение оси Shift отдельно не измерялись. В первых попытках временный сценарий обратился к неверному объекту панели, а проверка архива прочитала параметры до инициализации сцены. Обе проверки повторены после исправления тестового кода. Сцены без тестовых скриптов загрузились с 7 и 100 слоями.

## Alpha.5 combined drawing review

Windows, Godot 4.7.2, isolated project from `8d4f91f`. The final UI checks include the Russian target label correction in `1970e26`. The selected runs produced **89 PASS**. Earlier package totals and reruns are excluded.

- EN headless — Pencil 25, Q05 seams 12, Edit10 Rig 8, shipped assets 2 (47 scenes and 5 resources), Select palette 7 (11 families and 53 commands), cut geometry 5 and Animate Punch fixtures 3.
- RU headless — gradient 8, including independent fill and stroke, stop alpha, native picker events, Undo/Redo and reload.
- Single-window OpenGL — RU Scissors 8, EN runtime 5, RU combined scene 4 and restart 2. Input went through Edit controls using synthetic events and neutral color fixtures. The cut left the gradient untouched. A solid shape acquired an editable hole. Native history, point IDs, saved gradients, Library recall, child-process F6 and F8 were checked. The checkerboard stayed out of playback.
- Separately, EN GPU frame moves passed **6/6**, each with one Undo. Tested all four Grid / Grid Snap combinations, a custom pivot, group and shared selection, a rotated and scaled parent, mirrored view, zoom and both magnet states. Atelier has no independent camera rotation control.

The first palette run started in Workshop and failed the Sleeve scene assertion. It passed on the specified fixture. One grid expectation assumed a doubled interval even at 10.56 px. Doubling starts below 10 px. The repeat used the actual zoom and crossed that threshold. A temporary scene script reloaded during save and another attempt logged no checks. Only the clean run with a retained probe and confirmed F6 receipt counts.

Reference scope follows [Photoshop brush options](https://helpx.adobe.com/photoshop/desktop/apply-painting-techniques/brushes-presets/display-brush-panel-brush-options.html), [Photoshop gradients](https://helpx.adobe.com/photoshop/desktop/adjust-color/color-effects-techniques/apply-gradient-fill.html), [Animate paint](https://helpx.adobe.com/animate/desktop/multimedia-and-video/strokes-fills-gradients.html), [Animate Punch and Godot Geometry2D](scissors.md) and [Godot editor history](https://docs.godotengine.org/en/4.7/classes/class_editorundoredomanager.html). Gaussian falloff is an Atelier option. No live Adobe comparison, physical mouse, tablet, separate-window acceptance or full regression in this pass.

## Alpha.5 Scissors review

[Scissors, editable holes and Animate Punch](scissors.md) covers the Select menu, cut tips, compound fills, exact curve spans, protected layers, save and reload, and GPU transparency. Use an isolated Workshop. The editor test feeds Window events through Godot Input and uses native history. Physical mouse and tablet checks remain open.

## Alpha.5 review — Rig and seams

**В alpha.5, на ревью. Ручная проверка мышью и пером не проводилась.** Godot 4.7.2 on Windows, code at `1057ada`. Tests used a separate project and synthetic input.

- **Rig** — Moving a shared rest joint preserves native Bone2D scale, skew, reflection and pose offsets. A contrasting outline identifies the selected bone over similar fills.
- **Seams** — After picking B, the panel and canvas identify the selected endpoints. A Travel channel blocks detaching, replacing the guide or switching to a mode without Travel. Select **Seam travel → Remove property** in Parameters first. This also exposes a stranded channel in older scenes for explicit removal. Attraction still moves A toward B and leaves B fixed.
- **Combined checks** — 48 PASS in EN. Headless Q05 passed 12 editor, 2 reopen and 3 runtime checks. Warp passed 16 editor and 4 runtime checks. Single-window OpenGL Rig passed 11 checks including save, reopen, F6 in a child process and F8.
- **Separate windows** — The first GPU Rig run had 6 PASS and three failed assertions. The synthetic pointer missed the Auto weights hover check in the popup, then the weight and binding checks failed. Single-window passed with the same assertions. Native popup input remains open.
- **Earlier audit limits** — Two experimental frame captures in the separate seam audit crashed. Standard captures completed on OpenGL and Vulkan. The crash cause remains unknown.

The comparisons used official [Godot Bone2D](https://docs.godotengine.org/en/4.7/classes/class_bone2d.html) and [Skeleton2D](https://docs.godotengine.org/en/4.7/classes/class_skeleton2d.html) references, [Moho Bone Tools](https://www.lostmarble.com/moho/manual/bone_tools.html) and [binding tutorial](https://www.lostmarble.com/moho/manual/tut03/01/index.html), and the Live2D Cubism [Glue](https://docs.live2d.com/en/cubism-editor-manual/glue/) and [mesh editing](https://docs.live2d.com/en/cubism-editor-manual/mesh-edit-manual/) manuals. The tests exercised Atelier only. Bidirectional weights, gradient fields and an effects catalog remain proposals.

## Alpha.4 published checks

Godot 4.7.2 on Windows. The curve work recorded 239 PASS across 18 focused runs (178 headless EN and 61 OpenGL). The integrated Warp and curve code at `7708873` recorded 71 PASS headless EN (16 Warp editor, 4 runtime, 15 drawing targets and region fill, 15 EditInput, 21 CurveUX). These sets overlap. The largest measured runtime seam gap was 0.0000153 units against a 0.01 tolerance.

**GPU coverage.** In a separate RU GPU run on the Alpha.3 base with the Warp patch, the new anchor test passed. Three assertions failed both with and without the patch. The first failed after a synthetic Layers button click while the native pointer was outside the button. The complete GPU Warp sequence remains unverified. See [Warp details](bezier-warp.md) and [curve measurements](#first-bend-with-select-after-alpha3).

## Priorities before beta

- Try [Mesh and Inspector](#mesh-and-inspector) with a physical mouse and tablet. Check the radius on a rotated owner, a locked member and a key at either side of neutral.
- Complete [artist acceptance](pipeline-acceptance.md) in EN and RU with a physical pen and mouse. Check layer dragging after tool changes, Bucket, Undo/Redo, saving, reopening and F5 playback on a fresh drawing.
- Verify live seam repaint during Travel, Surface, XY/1D controls and keys. Check the native Layers buttons and separate popups. Revisit input delays in long sessions and the remaining dark pixel on extreme bends.
- Compare imported holes, pivots and tweened motion with source artwork and check missing bitmap reports. SWF remains unsupported.

## Future work / META

### Статическая восьмёрка / Static self-intersection · alpha.5

- **Баг, исправлено в alpha.5.** В Edit замкнуть путь с перекрестием, выбрать Nodes и перетащить узел через противоположное ребро. Раньше оставался только контур. Теперь обе петли принадлежат одной заливке, Bucket по любой петле меняет её целиком. При устранении пересечения возвращается обычная триангуляция. Новых узлов, разрезов и ID нет.
- **Проверено.** Godot 4.7.2, GPU Edit, программный ввод, одна активная тестовая сцена. Выбор обеих петель, Bucket и отмена, движение узла, Undo/Redo, сверка ID и ручек, линейный градиент, сохранение и повторное открытие. F6 на прозрачном фоне показал разные цвета и альфу 0,502 в обеих петлях, 0 снаружи. Headless: `svg_compound_check` 43/43 (включая двойной обход, касание, почти совпадающие рёбра и отверстия), `scissors_geometry_check` 5/5, `scissors_animate_check` 3/3. Один запуск с двумя одновременно управлявшими Edit тестовыми скриптами завершился аварийно после ошибки выбора неактивного узла. С одним скриптом не повторилось. Ручная мышь и перо не проверены.
- **Scope.** [SVG winding](https://www.w3.org/TR/SVG2/painting.html#FillRuleProperty) uses nonzero by default and parity for existing evenodd shapes. Rendering and picking share the bounded SVG mesh. [Animate Merge Drawing](https://helpx.adobe.com/se/animate/desktop/multimedia-and-video/drawing.html) can split geometry into editable segments. Atelier keeps one editable path. Documentation comparison only, no live Animate result. Rig, seams, keys, live deformation and masks remain outside the new fallback. Scissors and Shift+Bucket retain their own restrictions. Empty or over-budget meshes can still show a fill warning.

### Рисование / Drawing review

В alpha.5, на ревью. Для ручной приёмки откройте пустую сцену. Нарисуйте карандашом линию и сохраните кисть в Библиотеке. На одном слое сделайте градиент, на другом вырежьте круг из одноцветной фигуры. Переключите фон и сетку. Перенесите оба слоя за общую рамку, отмените и повторите перенос. Сохраните, откройте заново и сравните с F6.

| Area | Available in alpha.5 | Still to review |
| --- | --- | --- |
| Gradient | Linear and radial Fill and Stroke each offer linear, smooth and Gaussian falloff. Color and opacity share stop positions. | Judge handle placement and scrolling on artists’ displays. Shared influence fields are [separate](future-concepts.md). |
| [Scissors](scissors.md) | Split an open stroke or subtract a rectangle or ellipse from a simple solid fill. Preserve editable boundaries. | Check real imported openings. Ambiguous FLA regions can still fill in. Keep bound, animated, locked and gradient targets protected. |
| Pencil | Library stores project-local presets for subsequent strokes. Brush fill retains its round, constant-width tip. | Check pressure on hardware. Symbol stamps, texture and portable packs remain future work. |
| View | Grid display and frame snapping are independent. A shared pivot keeps layers together. | Try custom pivots, narrow docks and display scaling with a physical mouse. |

### Mesh and Inspector

**Alpha.6 · ожидает ручной приёмки · 30 декабря 2026.** В сборку вошли [P1-M, P1-I и P2-K](contributor-tasks.md#mesh-and-inspector). [P3](future-concepts.md#p3) остаётся концепцией. [Маршрут в Edit](deform-gestures.md#кисть-и-ключ-сетки) проверен программным вводом в Godot 4.7.2 на Windows. Приёмка художником с мышью и пером впереди.

- **Исправлено · сбой при смене экрана.** Удалить временный PNG из группы с сеткой, затем перейти из Edit в 2D. В дереве оставалась ссылка на удалённого участника. В одном повторе Godot завершился в `get_path_to`. Теперь недоступная строка скрывается до перестроения дерева. Повтор с тем же удалением прошёл.
- **Исправлено · радиус при повороте.** При 100% масштаба повернуть рукав на 45° и повторить тот же локальный сдвиг кистью 25%. До правки радиус менялся с 159,75 до 137,68 пикселя, число затронутых вершин с 24 до 18. После правки оба раза затронуты 24 из 59 вершин. Максимальное расхождение позы меньше 0,00005 единицы. Смещения вершин соответствовали показанному кругу и спаду с погрешностью до 0,000087 пкс. На сетке из четырёх вершин при радиусе 0% минимальный круг в обоих случаях захватывал две. Манжета вне области не сместилась, Undo вернул исходник.
- **Проверено вместе.** На общей сетке два рисунка, две кости, точечный шов и Warp с маской 0% на манжете. У отдельного рисунка C контур остался прежним. Замок на манжете блокировал сетку. Параметр с диапазоном −1…6 и нейтралью 2 давал половину добавочного сгиба при 4. После открытия в новом процессе максимальное расхождение вершин составило 0,000069 единицы, точки шва — 0,000031. На контурах рукава и манжеты проверили расстояние от каждой точки до второй ломаной в обе стороны, максимум 0,000126. После открытия в Edit и при запуске F6 точно совпали вершины, четыре контура, точка шва, ключи и подпись топологии.
- **Границы.** Один существующий параметр Figure. При потере ID или неверной топологии остаётся базовая поза. Защита ограничивает локальное вырождение треугольника. Далёкие части могут наложиться. Проверены автоматизированные RU/EN и GPU Edit в одном окне, без физического ввода и запуска Cubism. В [Cubism](https://docs.live2d.com/en/cubism-editor-manual/deform-brush/) расширение зависит от удержания. В Atelier его задаёт длина жеста.

**Mesh · manual review route.** In Edit, open Mesh and weights → Pose · bend, drag inside a triangle and undo. Open Influences on a cuff with a zero Warp mask. Check the owner and members, hide handles and lock the cuff. Unlock it and show the handles again. Choose Key and an existing Figure parameter. Move the shared slider off neutral and bend the mesh. Check the midpoint, undo, reload and use F6. One driver per mesh. Missing or ambiguous IDs and invalid tracks fall back to the base. Guards prevent local triangle folds, with no guarantee against overlap of distant parts. P3 remains exploratory.

**Evidence.** A deleted PNG no longer leaves an unsafe deformer row on switching to 2D. The 25% brush kept 24/59 vertices after a 45° rotation. The low-density minimum captured 2/4 at both angles. The two-bone fixture preserved the material seam, isolated drawing and masked cuff. Maximum vertex drift on save and reload was below 0.000069 owner units. After reload, F6 matched Edit exactly on the posed vertices, four sampled contours, seam point, keys and topology signature. Automated RU/EN checks, single-window GPU, no physical pointer, pen or live Cubism comparison.

**Combined regression · Godot 4.7.2 .NET, Windows, code at `6ecd141`.** 169 PASS, 0 FAIL, 0 skipped in 22 headless runs. Mesh and anchors 35, Rig / Warp / DeformUX 37, Effects / Inspector 20, links / Travel 31, group keys / shared parameters / ranges / Actor 46. Separate GPU gestures, F6 and focused development runs excluded from this count.

**Timing · GPU Edit, GTX 1070.** 32 synthetic motions per drag on one sleeve with 59 vertices and 85 triangles. Each column shows p50 / p95 / max. Measured the synchronous input callback, a separate forced field update during preview and the delay from injected motion to `frame_post_draw`. The forced update excludes key sampling while previewing. The last column includes editor scheduling and drawing, so it cannot isolate GPU time.

| Pose and zoom | Input (µs) | Field (µs) | Motion to frame (ms) |
| --- | --- | --- | --- |
| Base 80% | 351 / 421 / 441 | 36 / 39 / 45 | 19.373 / 24.501 / 27.949 |
| Base 128% | 361 / 612 / 815 | 36 / 40 / 50 | 19.520 / 28.172 / 28.978 |
| Key preview, two bones, seam and Warp 100% | 416 / 465 / 504 | 108 / 137 / 139 | 27.345 / 34.087 / 40.589 |

### Longer-term ideas

[Future concepts / Идеи для обсуждения](future-concepts.md) covers optional research outside the beta criteria.

C1 smoothing across Warp patches and self-intersecting live deformations are deferred. Library storage for external files and folders with repeated placement of independent copies is under review and has not been manually verified. Automated import and linked-symbol checks cover a different workflow.

## Alpha.3 — focused regression and manual QA

Godot 4.7.2 on Windows, integrated code at 8d79c5b. The final EN headless sample recorded 123 PASS across CurveUX (21), EditInput (13), CommonTools (13), drawing targets and Bucket (5), LayerStack (22), selection (14), Bezier Warp editor/runtime (15/4) and Q05 seam editor/reopen/runtime (11/2/3). No failures or skips in the final sample. The first CurveUX run with retained project settings failed the Pen preview stroke assertion at line 144. After a clean run passed, a controlled repeat isolated the saved brush stroke alpha. At width 9 and alpha 0, both the rectangle and preview correctly had no visible stroke, but the test expected a stroke overlay. Changing only alpha to 0.40784314 produced the expected width-9 overlay. CurveUX now sets a visible fill and stroke for this fixture and retains the original assertion. Both saved settings passed 21/21 on retest. No product change was needed. Four older suites with obsolete selection calls (Edit12Deform, LiveInk, Q07 and Q09) were outside this sample.

A single-window GPU editor smoke used synthetic pointer and keyboard events with a neutral drawing. The editor displayed bent Line segments, the eyedropper and the Warp cage with its Layers entry.

**Still open.** Physical pen input, separate native popups and full artist acceptance were outside this run. Inspect imported holes, pivots, tween fidelity and missing bitmap references. SWF is unsupported.

**Library / META.** Automated checks for import and linked symbols cover shared instances. External file and folder storage with repeated placement of independent copies remains a future patch item under review, without manual verification.

## Alpha.2 — manual QA and follow-up

29 December 2026 · Godot 4.7.2, Windows 11. Tested code candidate: 0dc1f568. This is a manual exploratory pass, not a full acceptance suite. Categories follow [CONTRIBUTING](../CONTRIBUTING.md): Bug, Incomplete, Usability, Observation; impact is separate.

| Area | Result / next step | Status |
| --- | --- | --- |
| Selection and layers | Individual path selection and F2 rename confirmed. Independent path transform is incomplete; group nesting drag needs review. Choosing content inside a selected group should be explicit and predictable. | PASS / Incomplete / Observation |
| Frame movement | New ordinary drawing layers sometimes show a transform frame but cannot be dragged; later the tester reported wider loss of drag input. Reproduce after tool transitions and Warp/Fill/Library actions. | Bug report, Major |
| Curves | Basic drawing and snapping passed. Reconsider default Line/Open Path before Pen/Pencil and whether Closed Path duplicates Pen. Make primitives easier to find. | PASS / Usability |
| Fill and outline | Static figure-eight covered in alpha.5 review above. Live deformations remain deferred. Fill on open paths reportedly removed the outline; selecting a new bucket color changed previous paint. Reproduce; separate committed bucket fill from live property editing. | Temporary limit / Observation |
| Width and joins | Global width/alpha profile useful; discuss local width points anywhere along a path (initial 0–200% range), independent from anchors, and optional per-side control. Examine angular/sliced stroke joins and spiky selection overlays at thick corners. | Observation |
| Bézier Warp | Basic deformation and retained result on Done/reentry confirmed. Some input delay; check transactional Done/Cancel/Exit/reset and editable old versus new cages, move/rotate handles. | PASS / Observation |
| Performance | A short system sampling session did not show machine-wide CPU, GPU or memory saturation; the actual hitch was not captured. Profile input, geometry, overlay and redraw separately, before/after Warp. | Observation, cause unconfirmed |
| Rig and workspace | Bone visuals generally looked reasonable; white rotation/bone highlights are hard to see on a light canvas. Review Joint Rest indicator, don't remove blindly. F5 runs main Mole example, F6 open scene. | Usability / Observation |
| Library | External file and folder storage with repeated placement of independent copies is planned for a future patch. | Under review, manually unverified |
| Not manually tested | Seams, Surface, XY/1D controls and key editing; no manual PASS claimed. | NOT TESTED |

## По-русски

- **Баг, Major:** рамка обычных новых слоёв перестаёт принимать перетаскивание; воспроизвести после последовательности инструментов.
- **Недоработка:** независимое перемещение выбранного Path; вложенность групп проверить, не считать заранее багом.
- **Неудобства:** узнаваемость примитивов, порядок инструментов Open Path → Pen → Pencil, контраст подсветки костей и поворота.
- **Наблюдения:** ограничение самопересечений при живой деформации, угловатость соединений обводки, локальные точки ширины/альфы, разрывы подсветки толстых линий, заливка без потери контура и с отдельным цветом следующего применения; сеанс Warp с подтверждением/отменой, движение и поворот решётки.
- **Производительность:** небольшие просадки после длительной ручной работы; перегрузку ПК при замере не зафиксировали, причина пока неизвестна.
- **META — Library.** Хранение внешних файлов и папок и повторная вставка независимых копий запланированы для будущего патча. Статус QA — на ревью, вручную не проверено. Автоматические проверки импорта и связанных символов не подтверждают этот сценарий.
- **Не проверено вручную:** швы, Surface, параметры XY/1D и ключи. Магнит, базовые кривые и Warp проверены положительно.

For contributors: use the [feedback form](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/issues/new?template=feedback.yml). Reproduce on a copy, state version and gesture, and distinguish an observed problem from a proposed change.
## Next Alpha patch — local QA follow-up (29 December 2026)

Baseline e1b9d57 on Godot 4.7.2 / Windows 11. This section tracks a local candidate, not an already published release.

- **MAN-19/26, reproduced and fixed:** At Curve/Fill/Stroke depth, selecting an ordinary layer in the tree displayed a frame while its pointer handler refused the drag (6/6 baseline attempts). The frame now follows actual selection scope, and stale Bucket/Eyedropper release ownership cannot swallow the next drag release. Stationary clicks still select the exact path. Regression includes transform and Undo.
- **MAN-20:** Active Bucket changes its brush for the next explicit fill; selected objects are recolored only through selection/style editing. The baseline preserved independent boundary strokes and rejected unsupported open contours. The candidate adds explicit safeguards and tests for preserving the prior fill, stroke resources, width and history. The originally reported loss of outline was not reproduced.
- **Usability:** Open Path precedes Pen/Pencil, primitive choices show distinct icons, drag/bone feedback uses contrasting orange, Warp/Surface commit and exit labels clarify existing per-gesture Undo. Same-figure folder drop and Undo preserve transforms and children. No new cross-Figure move behavior.
- **Verification:** 53 passing assertions across six targeted editor checks for the behavioral candidate; 79 passing assertions from the independent baseline QA (including seams, Surface, XY/1D and keys). These are not new manual acceptance passes.
- **Performance baseline:** 40 events per phase in a complex neutral test scene: natural frame time p50 24.24 / 28.65 / 25.29 ms (before / during / after Warp), p95 43.00 / 50.10 / 45.04 ms. Visible artwork render p50 18.50 / 18.92 / 18.86 ms; mouse processing p50 1.21 / 2.20 / 1.17 ms. Simple Workshop frame p50 about 6.7–8.3 ms. Independent before/after results follow; no claim that long-session lag is completely resolved.
- **Still under design:** whole-session Warp rollback / fresh-cage semantics, local width and alpha points, self-intersection under deformation, and future library intake. These are not marked as fixed.

### MAN-16 — measured hover fix and independent comparison

The editor was recalculating all visible deformed paths for passive selection hover immediately after drawing them. In the complex test scene this duplicated work across 12 visible layers, 31 paths and 4,976 prepared vertices. The optimized candidate only reuses current-pass geometry whose scene, pose revision, camera/transform, document and overlay identity still match; actual clicks and drags use fresh geometry. No deformation safeguards were removed.

Godot 4.7.2, Windows 11 / GTX 1070. Profiling used 15 warmed frames per instrumented hover position; natural frame timing used 40 mouse events per phase. Values below are milliseconds, not a promise of universal FPS.

| Scenario | Alpha.2 (e1b9d57) p50 / p95 / max | Candidate p50 / p95 / max |
| --- | --- | --- |
| Complex scene, empty canvas hover: detail | 99.641 / 112.666 / 112.666 | 4.641 / 4.959 / 4.959 |
| Complex scene, empty canvas hover: selection.paint | 107.330 / 120.336 / 120.336 | 11.991 / 12.592 / 12.592 |
| Complex scene, natural before Warp | 24.244 / 42.995 / 49.838 | 24.898 / 44.502 / 45.683 |
| Complex scene, natural during Warp | 28.649 / 50.096 / 58.090 | 27.927 / 48.721 / 51.358 |
| Complex scene, natural after Done | 25.291 / 45.040 / 47.192 | 23.984 / 43.217 / 44.399 |
| Workshop, natural before Warp | 6.736 / 8.032 / 9.393 | 6.923 / 8.173 / 8.622 |

Passive hover detail is 95.3% faster at the tested empty position; selection.paint saves 95.339 ms (88.8%). Natural drag improvement is modest; before Warp one series was slightly slower (+0.654 ms median, +1.507 ms p95), and repeatability of these small differences is unestablished. Actual artwork rendering remains the main cost (~18 ms median in this complex scene), including deformation, stroke smoothing and relief shading. Long interactive sessions, physical tablet and broader renderer optimizations remain unverified.

Functional regression: 8 PASS in expanded selection suite, 13 PASS from independent targeted checks, 6/6 ordinary layer drags at Curve/Fill/Stroke depth, 92/92 hover parity, 3/3 fresh clicks before redraw after Warp/zoom/transform; scene change, lost-ready and stale-overlay cases passed. Bucket preserves previous fill and source strokes. Keep these separate from the original release's manual acceptance pass.

### Layer hierarchy and exact path selection — 29 December 2026

Reproduced on `19de047`. Verified the fixes with Godot 4.7.2 on Windows in a headless editor using separate English and Russian profiles. `BlockASelection` passed 14 checks in each locale. The cases below are part of that suite. English companion checks passed for `LayerStack` (22), `BlockAFocus` (7) and `CurveUX` (21).

- **Path selection** — On a layer with two paths, select Right in Layers and double-click Left on the canvas. Layer, Curve, Fill and Stroke all select Left in Nodes and the tree (4/4 per locale). F2 targets the path. Warp, Mesh and Bind stay disabled. The reverse direction at Layer depth also passed.
- **MAN-19/26** — Select the layer, then hide or lock it or its parent. Undo restores the selected row and frame. A handle drag changes the transform and one Undo restores it (4/4 per locale). The original handle and empty-gap drags at Curve, Fill and Stroke passed again (6/6 per locale). A selected path stays narrow across parent visibility Undo/Redo and layer unlock.
- **Sibling order** — Drag onto the lower edge of a different folded sibling at the end of the tree. The layer stays in its folder. After reordering, + Layer and a new rectangle appear immediately above the selected ordinary drawing. Redo restores the new layer in place. Newly created groups and layers have distinct internal names within the Figure and can move up without a name collision.
- **Remaining limit** — Existing nodes keep their names and links. If two old branches have matching internal names, use F2 to give one a unique name before moving it. Clipboard and imported branches retain their existing naming rules. Physical pointer and tablet input were outside this targeted run.

### Drawing controls and shortcut ownership — 29 December 2026

Reproduced four input bugs on `4a54dbd`. [EditInput](../tests/godot/edit_input_check.gd) uses a blank Workshop, toolbar and menu clicks, window input and the scene’s own Undo history. It passed 11 checks in each of English and Russian in a headless Godot 4.7.2 editor on Windows. English companion checks passed for `ButlerCanvas` (7), `Edit21Inspector` (6), `C02` (16), `WorkspaceActions` (22) and `BlockASelection` (14). Hardware pen input, display scaling and GPU rendering still need a live check.

- **Inspector** — Draw a line at 1.25 px. Switch to Parameters and use More → Inspector. Apply without editing. The document and history stay identical. Change only Stroke HEX and undo once. Repeat after setting 300 px in Nodes → W. Both original widths survive. A separate closed-path check also exercised both Fill and Stroke picker popups at each width. Preview made no history entry and closing each changed picker made one.
- **Esc** — In Nodes, press Width · α and drag from the middle. Press Esc while holding, then release. The marker, geometry, point IDs and history stay as before the press. Press Esc again. The heading and palette both show Nodes, Actions is back and both width toggles are off. W → Alt+V → N leaves the profile handles off. Cancelling a held Pen draft also leaves the path intact.
- **Delete** — Try a marker, a single inserted anchor, and the last point being drawn with Pen. Each local action undoes in one step. A multiple-node selection, a ruler over a marker and a held Alt stroke after Finish all leave the document alone. A focused text field keeps Delete. With the whole layer selected, the native confirmation still opens and Esc dismisses it.
- **Connections** — Start Join from an endpoint, or start a point link with another drawing available. Press W and drag over the middle of the source path. Width controls stay disabled. The first Ctrl+Z cancels the waiting operation without a marker or a history change.

Additional checks covered hidden path snapping and visibility Undo/Redo, Alt+M and Shift in Rectangle and Ellipse, + Path with both closed-path fill states, and reselecting a tapered end at 50% tip width. The failed two-point Closed path Finish already preserved Backspace on the starting revision. The old `ButlerCanvas` test clicked outside the frame after Finish. Its next path now starts with **+ Path**. All seven checks passed against the original editor with only that test updated.

**Remaining checks and limitations** — At 1280×720 and 1× scale the Russian toolbar still needs horizontal scrolling for some width fields. Line still allows closing a two-point segment. Closed path still exposes both Finish and Close. Opacity interpolates to neighboring profile points or ends. To limit a change to a short span, add two neutral profile points first. The gesture does not split the curve. Compound artwork snapping and long sessions were outside this run.

## Focused editor regression on de78005

Godot 4.7.2 on Windows recorded 89 PASS across curves, selection, seams, Bucket and repeated EN/RU input checks, including single-window GPU. The separate-window GPU run failed at Delete then Esc. In 3/3 isolated repeats, synthetic Esc targeted the main window while the confirmation dialog had focus. Addressing both key events to the dialog closed it with selection and Undo history unchanged. Physical keyboard input was not tested.

After the test fix, headless EN passed 11/11. Separate-window GPU RU passed the initial Delete/Esc check but recorded only 6 PASS and three assertion failures, starting with hover over More > Inspector and followed by Inspector visibility and the next Delete confirmation. Multi-window coverage remains incomplete.

## MAN-20 toolbar color regression on 6b51c75

With brush stroke disabled, fill one of two unfilled contours using Bucket and change the top toolbar color. Previously the toolbar click canceled Bucket, so the color edit applied the brush style to the selected path and made its stroke transparent.

With the fix, Godot 4.7.2 GPU RU single-window kept Bucket active, the same document, stroke RGBA 18121b68, width 9 and Undo version 13. The next fill used ce9b77d0, preserved the first fill c37843d0 and advanced Undo to 14. Esc exited Bucket. Headless EN passed drawing target 5/5 and common tools 11/11. Input was synthetic. Separate windows and physical mouse input were not tested in this run.

## Line, Pen and Eyedropper on 29 December 2026

Compared public Alpha.2 (`e1b9d57`), `7f324b8` and the pre-change `fa03228` with Godot 4.7.2 on Windows. In each, V left Line active, so dragging again added a path. The Select arrow could move the pivot or layer. Nodes already supported bending. Pen closed on press and ignored a closing pull. A normal eyedropper click could change an unrelated selection, while sampling a selected PNG could demand a target path.

A blank document in Animate 2024 served as the reference. See Adobe’s guides to [Line](https://helpx.adobe.com/animate/desktop/multimedia-and-video/draw-simple-lines-shapes.html), [Selection](https://helpx.adobe.com/ro/animate/desktop/multimedia-and-video/reshape-lines-shapes.html), [Pen](https://helpx.adobe.com/ph_en/animate/desktop/multimedia-and-video/drawing-pen-tool.html) and [Eyedropper](https://helpx.adobe.com/se/animate/desktop/multimedia-and-video/strokes-fills-gradients.html). Both editors were exercised through their Windows interfaces with automated pointer and keyboard input.

- **Line** — Drag a straight line, press V and pull the midpoint down 76 px. Both ends stay put. Undo restores the line, and a 5 px drag leaves Redo available. Select bends independent open two-point strokes. The upper move handle and Alt+G retain layer transforms. Ctrl still subtracts from selection. Use N for longer paths.
- **Pen** — Place three corners, then drag up 73 px from the first anchor. The closing side curves with a downward handle and the first edge stays straight. Undo and close by clicking for a straight edge. An existing first tangent survives. Check for two Line anchors and three logical Pen anchors plus the usual closing copy.
- **Eyedropper** — In Select, press I with the canvas focused. Pick a fill, a stroke or a visible image pixel, then click the target. Check that only the second click changes history. Existing stroke widths survive. A target with zero width uses the sampled stroke width when available. Shift-click the sample for a direct transfer to the chosen channel. Verify that the other channel and the source stay intact.

In a separate Vulkan editor at 77% zoom, the Line gesture began 3 px below the centerline. An uncached reload of the saved scene confirmed the curve, the incoming Pen tangent and the paint transfers. The triangle and rectangle had fill `#3478dfff`. The triangle retained stroke `#512f46ff`, and the rectangle took stroke `#38a364ff` from the Line. All three widths remained 4. A PNG reference supplied `#62a5dc91` including alpha. Both 1.25 and 4 px lines allowed bending and sampling at offsets of 0, 1, 2, 3, 4 and 6 px. An exact fill hit took priority over a nearby stroke.

Headless EN recorded 138 PASS across EditInput, CommonTools, BlockADrawingTarget, WindowGestures, ArtistRegion, BlockASelection, CurveUX, WorkspaceActions and Q05. Single-window OpenGL RU repeated the first five suites with 70 PASS. No errors or warnings appeared in those runs. This check did not cover separate popup windows, a physical mouse or a stylus.

## First bend with Select after Alpha.3

In a blank scene, draw a 336 px vertical Line. Press V and pull left from the center. Use N to inspect the handles, then undo before each new trial. On `471591d`, both end tangents turned 90° even on a shallow bend. With the revised gesture, pulls of 28 and 84 px gave 18.43° and 45° from vertical. The same gestures in Animate 2024 gave 18.28° and 44.75° in saved XFL. Grabbing 42 px from the top and pulling 56 px produced peak deflections of 66.26 px before, 35 px after and 34.18 px in XFL.

- **Diagonals** — With a horizontal line, drag the center 72 px along and 48 px across. Check that the axis never turns back at the end. At 132 px along, Animate overshot the end by about 16 px. Select deliberately limits the quadratic control point’s projection to the chord on a first bend.
- **Existing curves** — Move both handles to different angles in N, switch to V and drag again. Undo and Redo should recover each shape. Reopen the scene and check both IDs, handles and layer transform. The Nodes mode selector should follow the selected anchor after a context command, Undo, manual Auto handle edit or canceled Shift drag.
- **Transparency** — At 50% opacity pull 72 px along and 48 px across a round stroke of width 48 or 96 px. Repeat with width 48 and lift 12. Godot 4.7.2 OpenGL recorded a peak alpha of 0.498 and identical Edit and runtime pixels in all three cases. One limit remains. Pulling 150 px along and 40 px across from ⅛ of the length at width 48 left a single darker edge pixel at 4 of 16 subpixel positions with AA on and none with AA off. Dense folds still have a tessellation limit.

Automated Windows pointer input covered Line, V, N and native Undo/Redo in an isolated Godot window. Additional window events covered 50%, 100% and 400% zoom, mirrored and skewed layers, and Layer, Curve and Stroke selection. The focused suites recorded 178 PASS in headless EN and 61 PASS in OpenGL, including RU EditInput and CurveUX. No stylus input was tested.
