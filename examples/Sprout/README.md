# Sprout · from a blank Workshop to playback

[Русский](#цветок-от-рисунка-до-запуска) · [Changes and limits](../../docs/edit-preview.md)

Open the project root in **Godot 4.7.2**, open [Studio.tscn](Studio.tscn) and press **F6** to play this scene. The project keeps Mole as its F5 main scene. To make an isolated copy with Sprout on **F5**, use the launcher from the repository root in PowerShell.

```powershell
.\tools\ArtistDemo.ps1 -Example Sprout -Godot 'C:\path\to\godot.exe'
```

Replace the executable path with your installation. No launcher is needed for F6. The example uses AtelierMotion autoplay. It needs no external source art or animation export.

| Frame 1 · rest | Frame 31 · turn and blink |
| --- | --- |
| ![Open eyes and a pointed leaf](../../docs/screenshots/sprout-rest.jpg) | ![Tilted face, narrowed eyes and a round leaf](../../docs/screenshots/sprout-turn.jpg) |

## Find the three tracks

1. In **Edit**, select **Ellipse2** in Layers, open **Motion** and choose **Sprout**. Click the ruler at frame **31**. The frame count starts at 1.
2. **Expression X** drives HeadTilt. Its value of 45 turns four drawings around a common pivot by about 32°. **Expression Y** drives Blink from 0 to 1. Both eyes narrow without changing width. The **Warp** track reaches 0%, so the leaf becomes an oval.
3. At frame **62** the eyes are open and the leaf is pointed again. The clip lasts three seconds at 24 fps. **Exit** returns to artwork editing.
4. To pose the face interactively, click the pin on **Expression** in Parameters. Move from the top center (0, 0) to (45, 1). The pin position is local to your editor. The paired parameters and clip belong to the scene.
5. In **Rig → FK**, rotate the horizontal bone to lift only the leaf. The vertical bone carries the stem, face and child bone. Use **Esc** to cancel the test pose. Bone rotations are separate from the three recorded tracks.

![The Edit workspace with Expression and Warp at frame 31](../../docs/screenshots/sprout-timeline.png)

## How the drawing was made

The original scene started as an empty Workshop. It was drawn with the visible **Edit** tools. One rectangle makes the stem, four ellipses make the head, eyes and leaf, and an open Pencil stroke makes the mouth. The face is a group of four drawings. HeadTilt uses **Whole drawing → Rotate** on the group. Since the eyes already share that transform, Blink uses **Shape points → Height** on the two eye outlines. The leaf uses a 3 × 3 Warp with its middle left handle moved up and left.

After saving and reopening, the artist check ran F5 twice in a practice project. The first run checked the face, the second included the leaf track. The two illustrations above are frames from a separate Godot Movie Maker render of the saved scene. The [runtime test](../../tests/godot/sprout_runtime_check.gd) inspects the actual sample at frames 1, 31 and 62.

## Separate linked-line check

Open [Travel.tscn](Travel.tscn) and press **F6**. In Edit, select **Ink**, press **N** and right-click the original second point. Choose **Travel along path…**. Use **Fit art** if the dock covers the line. The red stroke meets the ellipse at 38% on load. Drag the highlighted point or click the Travel scale. To check for delayed updates, pause partway through a slow drag with the mouse button down. Continuous redraw during that hold still needs confirmation.

## Цветок от рисунка до запуска

В корневом проекте откройте [Studio.tscn](Studio.tscn) и нажмите **F6**. Для запуска по **F5** используйте команду в начале страницы с путём к своему Godot. Она создаёт учебную копию. В общем проекте на F5 остаётся пример с кротом.

1. В **Edit** выберите лист **Ellipse2**, откройте **Motion → Sprout** и нажмите на линейку у кадра **31**. На этом кадре X = 45 наклоняет лицо, Y = 1 сужает оба глаза, а Warp = 0% округляет лист. На кадре **62** возвращается исходная поза.
2. Нажмите **Выход** и закрепите **Expression** булавкой в параметрах. Начните с середины верхнего края. X задаёт наклон группы из четырёх рисунков, Y меняет высоту контуров двух глаз. Карточка закрепляется локально.
3. В **Rig → FK** поверните горизонтальную кость, чтобы поднять лист. Поворот вертикальной кости двигает весь цветок. **Esc** отменяет пробную позу. В клипе записаны наклон головы, моргание и сила Warp.
4. Для проверки шва откройте [Travel.tscn](Travel.tscn). Выберите Ink → **N** → ПКМ по исходной второй точке → **Ход по контуру**. При необходимости впишите рисунок в холст. После жеста красная линия касается эллипса. Обновление штриха во время долгого удержания ЛКМ ещё предстоит проверить.
