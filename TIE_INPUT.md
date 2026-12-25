# Этап 1 · выбор и ввод на импортированном галстуке

Открыть **Workshop.bat**, Библиотека → SVG проекта → найти tie.svg → Добавить в сцену. Импорт выбирает весь узел tie, но остаётся в режиме **Выбор Atelier**, а не включает явную рамку. Щелчок по узлу галстука на холсте выбирает именно видимый Cap; ничего не нужно предварительно снимать.

## Управление

- ЛКМ по рисунку → выбрать видимый Art. Shift+щелчок добавляет/снимает рисунок, Ctrl+щелчок убирает из текущего выбора. Alt+щелчок выбирает ближайшую художественную папку. Выделение рамкой/лассо продолжает работать.
- Двойной ЛКМ по Art → узлы этого контура. Alt+двойной ЛКМ → внутрь художественной папки; Esc возвращает на уровень выше. Для экземпляра символа двойной щелчок, как и прежде, ведёт к оригиналу при доступной правке. В режиме узлов двойной щелчок по сегменту остаётся вставкой узла. При удержанном ключе и недоступной правке двойной щелчок только выбирает, не открывает запись/рамку.
- Клик по дочернему рисунку в рамке выбранной группы теперь отличается от настоящей протяжки: участок до 5 экранных px ничего не двигает. Протяжка выбранного рисунка/группы/нескольких рисунков от 5 px запускает рамку (одна отменяемая транзакция). Esc и ПКМ отменяют жест; потеря кнопки мыши за пределами холста не оставляет незаписанный перенос. Рамка со шкалами и ручками сохраняет свои прежние возможности.
- Явный инструмент **Рамка** остаётся для сознательного переноса и масштаба. Alt+V — снова выбор; можно не искать кнопку в дереве. Alt+N — узлы; Alt+L — лассо; Alt+G — рамка; Alt+M — магнит (только когда быстрые настройки оформления доступны). Сочетания работают в обработчике холста и не добавляют глобальных/системных привязок; обычную L без Alt не забираем. Вне панели 2D и в защищённом режиме группового ключа новые клавиши не перехватываются.
- Замок у дочернего Art блокирует перенос всей ветки; доступные рисунки по-прежнему можно выбирать для просмотра. При активном удержанном ключе рамка недоступна.
- У нижней панели слоёв подсказка следует режиму: выбор, лассо, рамка, узлы, сустав. Практика профессиональных редакторов: отдельно выбор рисунка и режим трансформации, выбор по реальной геометрии, а не по origin.

## Регрессия

Вариант выделяет единый нейтральный tie.svg через настоящий список библиотеки, проверяет первую точку Cap, Shift+Stripe, Ctrl, обычную и групповую рамку, короткий дрожащий клик, потерю button_mask, Escape и ПКМ, drill-down, локальные Alt+V/N/L/G/M, inherited lock, удержанный ключ. Тест подаёт InputEventMouseButton/MouseMotion/Key в реальный обработчик. Проверено 10 сценариев input, отдельно 47 прежних. Один старый физический клик по глазику Tree остаётся SKIP в headless; сигнал/эффект/Undo прошли.
    $godot = if ($env:GODOT) { $env:GODOT } else { "godot.exe" }
    & $godot --headless --path . --editor res://Workshop.tscn --quit-after 320 --log-file proof/TieInputQA.log -- --tie-input-check

Уточнение: визуальная ручная проверка физического нажатия кнопок/горячих клавиш в реальном окне ещё нужна; программный callback сам по себе не доказывает удобство. Новая физика и runtime не менялись.

## Stage 1b: AutoPatch band hit-testing

Selection follows runtime fill clipping: cuts expose underlying artwork; visible stroke remains selectable unless separately masked. Hidden or missing mask and hole/invalid clipping retain the original fill; a fully covered source has no fill hit. The actual imported tie regression tests layer selection through the cut, retained fill, matching runtime pieces, Undo/Redo, reopened scene, hidden-mask fallback, stroke-only behavior, full coverage, and hole fallback. The full tie input check reports 16 PASS.

## Input 06

- At Workshop launch, Atelier geometry selection is active. The native Godot selection button explicitly returns to normal native handling.
- In the canvas toolbar, select Рисунок, Кривая, Заливка, Штрих or Папка. Curve/fill/stroke select a path in the owning Art (not separate scene nodes), and outline highlights the selected path. In Nodes, the old handles have priority; clicking another visible path switches without leaving Nodes.
- Group selection chooses nearest artistic folder; Alt+Up climbs ancestry; RMB offers parent and outer group. In Папка, lasso/rectangle select actual descendant contours, omit duplicate nested branches, then Warp creates one shared grid for selected artwork.
- Esc exits an active effect gesture/mode; passive effect pages now pick visible Art directly, preserving the page. Active gesture remains exclusive.
- Layer status and hints occupy one line each, full text in hover tooltip.
- Tests use actual tool input callbacks, not physical mouse or a screenshot: tie input 21 PASS, including multiple paths, native selection bypass, actual group lasso to shared Warp and passive effects.
