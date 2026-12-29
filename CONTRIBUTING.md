# Contributing to Atelier 2D

[Artist guide](docs/README.md) · [Architecture and ownership](docs/architecture.md) · [Starter tasks](docs/contributor-tasks.md) · [Windows measurements](docs/engineering-checks.md) · [Project layout](docs/structure.md)

Atelier is a GDScript plugin and an example Godot project. Use Godot 4.7.2 Standard or .NET. For source checks, use Python 3.10+ and the standard library. Git is only needed for history and comparisons. A local Inkscape installation enables the complex SVG raster path. Without it, the raster suite exercises the explicit fallback message.

## Feedback, QA and first contributions

Atelier is an alpha. Artists and testers are welcome even if they do not write code. Use [the feedback form](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/issues/new?template=feedback.yml) for public, actionable reports. The Issues list is the shared work queue; please search it first and add your evidence to an existing issue rather than filing a duplicate. No separate QA spreadsheet is required.

| Category | What it means | Example |
| --- | --- | --- |
| Bug | An existing or documented operation behaves incorrectly. | A Bézier handle jumps, Undo fails, an independent layer moves. |
| Incomplete | A known or expected capability is not implemented or is only partial. | One contour can be selected but cannot yet be moved with its own transform frame. |
| Usability | A task is possible and correct, but unnecessarily difficult, slow or unclear. | Too many clicks to select the two sides of a seam. |
| Observation | A suggestion, duplicate tool, layout concern or behavior whose intended semantics are not yet clear. | Two modifiers seem to do the same thing; reorganize the tool strip. |

Treat the category and impact separately. **Blocking** means data loss, damaged links or no usable route through a core workflow; **Major** means an important operation is impaired or requires a substantial workaround; **Minor** means local friction or presentation. If you are unsure, say so. Alpha does not make every inconvenience a bug, and a passing test does not make a workflow comfortable.

### A useful QA report

- Give the version or commit, operating system, Godot version, language, display scale and input device when relevant. Work on a copy.
- State the task, selected scope (layer, contour, group, bones), tool, exact clicks/keys, what happened, and the expected outcome. For performance, note zoom, scene size, and what was measured.
- Attach a minimal shareable scene, screenshot or short recording if possible. Remove personal data and avoid publishing third-party assets without permission. A text report is welcome if you cannot attach a file.
- Say whether you reproduced it, found a workaround, or are making a design suggestion. A test report can also say what worked. Do not invent a successful check or hide a failure.
- If a session reveals several independent issues, file one issue per distinct actionable problem. A cross-cutting `[META]` issue may link related issues and summarize the shared problem or design decision; do not copy all their contents into a parallel checklist.

Maintainers classify and prioritize the report, record reproduction or a clear reason it is not yet reproducible, and link a fix/PR and its test evidence. Close a confirmed fix after retest on an identified revision; ask for more information or keep uncertain observations open. Use the existing GitHub labels (`bug`, `enhancement`, `documentation`, `question`, `duplicate`) as appropriate; `help wanted` and `good first issue` are invitations, not severity levels. Contributors can claim a focused task by commenting on its issue, then make one reviewable PR. Do not implement the same task in parallel unless coordinated.

## Make one change

1. Open `project.godot` and try **Edit**. Use **Save Scene As…** before altering examples. For a blank drawing use [Workshop](Workshop.tscn). **F5** runs Mole. **F6** runs the open scene. **F8** returns to the editor.
2. Reproduce the problem with a small shareable drawing. Record the active screen, selection, tool, modifiers, expected result and the first unexpected step. Include the editor language and display scale for UI defects.
3. Pick one owner in the [architecture map](docs/architecture.md). Add a failing case at the narrowest useful level. For a gesture, also send input through the Window. A direct tool call cannot detect a focus or event-routing bug.
4. Keep each change reviewable. Follow the local indentation, use descriptive `snake_case` names and type new boundaries. Preserve the serialized field names, defaults, node paths and IDs. Keep the script's generated `.gd.uid` next to it.
5. Check the original reproduction and an adjacent case. List commands, counts, failures and paths you could not verify. Keep logs, credentials, personal imports, generated screenshots, archives and editor state outside the change.

## Fast checks from the repository root

```sh
python -B tools/check_layout.py
python -B -m unittest discover -s tests -p test_runner.py -v
python -B -m unittest discover -s tests/animate -p test_xfl_static.py -v
git diff --check
```

The layout check covers exact path spelling, UIDs, documentation links and literal GDScript dependencies. It cannot resolve dynamic paths. The runner tests cover suite selection and the profiling hooks. The Animate tests exercise the Python bridge separately.

## Run Godot checks

The examples use a command named `godot`. Replace it with the path to your console executable if needed. Each `--out` must be a **new directory outside the checkout**. The runner creates a disposable project there, generates the synthetic Animate fixture, imports it and writes `results.json` plus one log per suite. Only that project exposes the normally ignored test fixtures to Godot. Some tests write a scene and others open it in a second process.

```sh
python -B tools/run_checks.py --godot godot --out ../qa-gestures --filter "^(WindowGestures|WindowArtistRuntime|Native2DIsolation)$"
python -B tools/run_checks.py --godot godot --out ../qa-en --language en
python -B tools/run_checks.py --godot godot --out ../qa-ru --language ru
```

The runner reads [RunChecks.ps1](tools/RunChecks.ps1). Selecting a consumer such as `WindowArtistRuntime` includes the earlier writer and reopen test. A regex with no matches is an error. For a long run, `--shard 1` through `--shard 4` select ordered groups. Do not sum overlapping filtered runs. Check exit status, warnings, skips and the individual logs. A failed producer blocks its consumers even if an older fixture exists. The reported PASS count is a count of logged cases. The Python bridge reports its own unittest count.

For a new suite add a named `Editor`, `Runtime` or `Check` entry in the manifest, a corresponding flag in the [development harness](tests/godot/atelier_dev_harness.gd) for editor checks and prerequisites in [run_checks.py](tools/run_checks.py) if needed. Keep dependencies earlier in the same group. Use an explicit PASS minimum. A missing success marker must fail the run.

## Check the real editor and renderer

Run these on a desktop with a working OpenGL driver. They start Godot windows and child game processes. Keep other input away while they run.

```sh
python -B tools/run_checks.py --godot godot --gpu --language en --out ../qa-window --filter "^(WindowGestures|WindowManual|WindowBone|WindowShared|WindowMesh|WindowArtistRuntime|WorkspaceActions|Edit19Layout|Edit20Palette|LayerStack|CanvasNavigation|Native2DIsolation|PlayWillow|PlayWave|PlayArtist|PlayWorkspace)$"
python -B tools/run_checks.py --godot godot --gpu --language ru --out ../qa-render --filter "^(LineGPU|AffineGPU|GradientGPU|LayerOpacityGPU|QualityGPU|LayerOrderGPU|ButlerClipGPU)$"
```

- **WindowGestures** sends presses, motion, held wheel in both directions and release through Godot input. One Ctrl+Z must restore anchors and both tangents. Esc must keep the previous redo branch.
- **WindowManual**, **WindowBone** and **WindowShared** operate native parameter sliders. Check Escape followed by more movement before release. The first two suites also save a scene during a drag and verify that an external edit survives.
- **WindowArtistRuntime** starts from a blank document, draws with Pen, binds a rig, edits Warp and a weighted mesh, stitches, paints a patch, grabs a soft stroke, assigns a motor, saves, reopens and instances twice. The graphical run uses Ctrl+S. Headless uses `save_scene_as(path, false)` to avoid a thumbnail on the dummy renderer.
- **WindowMesh** opens Daisy at 1280 × 720, switches from weight painting to mesh pose, rest nodes and exact weights, then checks the target, available controls, original geometry and scene history on return to 2D.
- **WorkspaceActions** uses the [group menus and shared toolbar](docs/workspace-commands.md) to edit three paths on one layer, select two layers, choose bones, Mesh, Stitches and Warp directly from each preset and save a manual key. **Edit19Layout** and **Edit20Palette** exercise resizing, the shared controls and the command catalog.
- **PlayWillow** and **PlayWave** send F5/F6/F8 in the editor and verify the child scene and pixels. **PlayArtist** and **PlayWorkspace** run F6 on newly authored scenes. They include their producer tests automatically. **Native2DIsolation** exercises pan and wheel on the native screen. These are automated window events. Repeat with a physical mouse or tablet when changing capture, focus or pressure.
- A manual pass should include a text field, Shift/Ctrl layer selection, a held drag across a ruler, losing window focus, cancel, save and reopen. Check both locales and narrow docks. Use [the artist workflow](docs/willow-workflows.md) for a longer session.

## Performance work

Use [profile_matrix.py](tools/profile_matrix.py) with a real display. It adds probes only in its disposable project. `--window-input` includes window dispatch. Omit it for direct Control timing. For a paired comparison, add `--against` with a **trusted local commit hash** that has the same scenes, resources and APIs. It reads that code from Git, uses the current test harness for both sides, restores the temporary scripts and runs the current sources. It never switches branches.

During a comparison, the runner uses the project's normal `tests/.gdignore` convention for both revisions. Only the requested profiles and their dependencies load by explicit path. This keeps unrelated modern tests from depending on tools absent from an older revision. The marker is restored on exit. Run the full suites separately. The comparison accepts changed add-on scripts, script UIDs and the Tabler glyph license notice. A changed input scene, resource or project file stops the run.

```sh
python -B tools/profile_matrix.py --godot godot --out ../qa-profile --window-input
```

When toolbar layouts differ, use `--fixed-canvas` on the same display backend at 100% editor scale. It allocates a 1152 × 640 region at (416, 215) inside the 1920 × 1080 editor, turns off rulers and checks the rectangle during every drag. The original Edit canvas receives the events. The task fails if either layout cannot accommodate that region. Omit the option for everyday performance at the default layout. Keep the two kinds of timing separate.

With a compatible local reference, append `--against <commit> --compare-frames` to the profile command. This adds separate, uninstrumented processes for 84 runtime image and geometry pairs and 42 cropped editor images. The command fails on missing, duplicate or different frame records. Only compare exact pixels on the same display backend, layout and driver. Changes to intentionally revised artwork need a different test.

To repeat the older direct-Control test, use `tools/run_checks.py` with `--gpu --filter "^DirectInput$"`. It uses 100 iterations including 20 warmups and forces a draw. [measure_ink.py](tools/measure_ink.py) runs the separate Simple and Travel Window checks and accepts `--willow` to time one, four and eight actors.

Record CPU, GPU, editor and driver versions, resolution, zoom, actors, warmup and sample count. Report p50, p95 and max. Separate input, geometry, submission, viewport CPU/GPU and the interval to frame completion. Nested timers overlap. Confirm pixel or geometry parity on relevant fixtures. Forced draws, synthetic fixed deltas and headless times are poor proxies for an interactive frame rate.

## CI scope

[Headless workflow](.github/workflows/headless.yml) defines independent EN and RU jobs for pull requests, pushes to `main` and `development/edit`, and manual dispatch. The workflow pins [checkout](https://github.com/actions/checkout/commit/d23441a48e516b6c34aea4fa41551a30e30af803) and verifies the Linux Standard archive against the [Godot 4.7.2 release digest](https://github.com/godotengine/godot/releases/expanded_assets/4.7.2-stable). It runs the layout and runner tests before the complete headless manifest. A local `actionlint .github/workflows/headless.yml` checks the workflow syntax. Linux execution, downloads and runner timeouts need a hosted run. GPU and physical input remain separate checks.

## Коротко по-русски

Начните с [карты кода](docs/architecture.md) и [небольшой задачи](docs/contributor-tasks.md). Для работы с редактором достаточно Godot 4.7.2 Standard. Проверкам нужен Python 3.10+. Запускайте команды из корня проекта, указывая для `--out` новый каталог вне репозитория. Сцены тестов и временный профиль редактора создаются там. Для воспроизведения ошибки запишите выбранный слой, инструмент, клавиши и точный результат после отмены. Отдельно укажите, какие проверки прошли в окне редактора и какие остались непроверенными.

### Как отправлять замечания

[Оставить отчёт или предложение](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/issues/new?template=feedback.yml) может любой тестировщик, даже без знания кода. Различаем четыре категории: **Bug / Баг** — нарушено рабочее или заявленное поведение; **Incomplete / Недоработка** — функция ещё отсутствует или реализована частично; **Usability / Неудобство** — результат достижим, но процесс слишком сложный или непонятный; **Observation / Замечание** — предложение, дублирующийся жест, компоновка или пока неясное поведение. Например, невозможность двигать отдельный выбранный контур общей рамкой — недоработка, а скачущая ручка кривой — баг, если действие должно работать.

Влияние указывайте отдельно: блокирует основной процесс или портит данные; мешает важному действию; косметика/локальная шероховатость. Приложите версию/коммит, ОС, язык и масштаб интерфейса, слои и инструмент, последовательность жестов, фактический и ожидаемый результат. Сцена или скрин полезны, но не обязательны. Не публикуйте личные данные и чужие неразрешённые материалы.

Ищите существующий Issue перед созданием нового. Один самостоятельный дефект — один Issue; `[META]` может объединять ссылки на связанные задачи, а не дублировать отчёты. Обсуждать решения, подтверждать воспроизведение и тестировать исправления можно без программирования. Если хотите помочь с кодом, отметьтесь в задаче, согласуйте направление и откройте небольшой PR с проверками. Результаты автоматических прогонов и инструкции остаются в существующих документах Engineering checks и Workspace checks.

### Проверка мышью или пером

1. Сохраните [пустую мастерскую](Workshop.tscn) под новым именем. На вкладке **Edit / Редактировать** создайте слой. Пером поставьте четыре точки, вытягивая ручки, и завершите линию клавишей Enter.
2. Когда фокус на холсте, нажмите N. Начните двигать узел. Удерживая левую кнопку, прокрутите колесо в обе стороны, ещё немного сдвиньте точку и отпустите. Одно нажатие Ctrl+Z должно вернуть точку и обе ручки.
3. Повторите движение, нажмите Esc до отпускания кнопки. Кривая должна остаться в исходном положении. Теперь нажмите Ctrl+Shift+Z. Должен повториться первый перенос. Так можно заметить даже пустую запись в истории.
4. Выделите две точки с Shift. Нажимайте кнопки видов **Рисунок**, **Риг**, **Деформация**, **Движение**. Узлы должны остаться активными, а таймлайн закрытым. Проверьте совместный перенос, панораму средней кнопкой и с Пробелом, отмену и выход за край холста.
5. Сохраните рабочую сцену, откройте её заново и сравните кривую и привязки. Для проверки игрового запуска откройте [Willow](examples/Willow/Studio.tscn) и нажмите F6. F8 остановит игру.

Если что-то разошлось, укажите, на каком шаге, размер окна и масштаб интерфейса, модель устройства ввода, удерживаемые клавиши и то, что сделала первая отмена. [Проверки рабочего места](docs/workspace-checks.md) и [замеры движка](docs/engineering-checks.md) дают точки сравнения.
