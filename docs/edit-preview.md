# Edit preview · 27 December 2026

[Русский](#что-изменилось) · [Try Sprout](../examples/Sprout/README.md) · [Artist guide](README.md)

**[Current preview · Willow and Wave](willow.md)** · [Инструкция и изменения](willow.md#что-добавили)

This page describes the earlier Sprout preview on **development/edit** after [3f9de44](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/tree/3f9de4445a0d90d6b0433c6c61e90a2b899a22cc). The published Beta 2 archives still contain the earlier version.

## What you can try

| Area | In this preview | Boundary |
| --- | --- | --- |
| Drawing | The tool strip stays visible across Draw, Rig, Deform and Motion. Draw a Pencil stroke, select a closed outline to fill, sample a colour and move or zoom the view. The opposite resize handle stays anchored. | Sweep the eraser across one selected plain open stroke, or explicitly delete a whole eligible contour. Rigged paths are protected. |
| Rig and Mesh | Bind several drawings rigidly to one bone, or share a mesh across a group. Use automatic weights, brush adjustments and FK. | For one shared mesh put the drawings under a common owner. Arbitrary subsets and exact numeric editing per vertex are outside the verified workflow. |
| [Bézier Warp](bezier-warp.md) and [linked points](revision-b2.md) | Shape the four edges with eight handles. Supported smooth Warp pairs now account for both deformation fields when positioning a linked point. | One region, one overall strength and a fixed 64 × 64 field. No independent handle keys or nested cages. Some combinations report LIMITED. |
| [Soft path](temperature-b2.md) and [Surface](effects-travel-surface.md) | Adjust flexibility along a line. Draw and fill closed Ink on a relief, then control both tilt axes without lighting. | Projection has geometric limits. No true 3D surfaces, folds or back-face culling. |
| [Motion](clip-library.md) | Record both axes with Auto-key XY, select a box of keys, move or copy matching tracks, preview a range and explicitly ripple keys. | The A–B range applies to preview only. Game playback uses the complete saved clip. |
| [Game](behavior-presets.md) and [publication](runtime-actor.md) | Reuse a blink action at different speeds in Live Actor presets. Check export capabilities before publishing. | Native animation export covers supported time-based SharedParameter channels. Effects, behaviour and a free Warp track need live playback for this workflow. |
| [Import](open-artwork.md) | Review mixed PNG/SVG content and Animate import warnings before relying on the result. | SVG and ZIP FLA/XFL coverage is partial. A successful import does not certify visual parity. |

## Reproduced and fixed

Opening Motion could move the artwork on screen even when the zoom value stayed unchanged. The editor now accounts for the canvas origin in viewport coordinates when the lower dock opens. With the same [CommonTools check](../tests/godot/common_tools_check.gd), the earlier implementation failed on the transition into Motion at width 1920. The updated implementation passed Draw → Rig → Deform → Motion → Draw at widths 1920 and 1280. This test injects Godot editor input in headless mode.

Marquee and lasso motion now redraw the selection overlay separately. On four Look figures at 1920 × 1080 on a GTX 1070, p95 frame time during a moving marquee fell from 13.04 to 3.14 ms across 300 measured frames after warm-up. Moving the actual Travel geometry remained expensive in its separate workload, at about 120 ms p95 in Edit.

## What the artist check established

[Sprout](../examples/Sprout/README.md) started in a blank Workshop. The six drawings, two bones, two expression parameters and leaf Warp were created through the visible Godot editor. The saved scene was reopened and run with F5 in a practice project. The face tilts, both eyes narrow and the leaf rounds out at frame 31. The recorded keys restore the original pose by frame 62. The run used Windows, Godot 4.7.2 Mono, the Compatibility renderer and remote mouse and keyboard input.

## What still needs work

- **Timeline labels.** Focusing a track can scroll the entire lower panel sideways and hide its names. Drag the thin scrollbar back left. Select time on the numbered ruler and check the Frame field.
- **Saving.** Ctrl+S during clip preview can return to Draw. Recorded keys survived both observed saves. Reopen Motion and reselect the frame to continue.
- **Dock height.** A short lower panel can hide Group key controls. Pull the divider up. If the drawing disappears behind the dock, use Fit art (F).
- **Travel.** On the [linked line](../examples/Sprout/Travel.tscn) the red stroke reached the marker after the drag. The recording did not show a reliable mid-drag hold. A fast slider drag sometimes left the old value during recording. Clicking the scale or moving the node worked. The held-button redraw issue remains open.
- **Coverage.** This check did not establish physical input latency, exported EXE behaviour, or all DPI and window combinations.

## Что изменилось

Ветка **development/edit** содержит новый рабочий вариант. Архивы опубликованной Beta 2 остались прежними.

- **Рисование.** Инструменты доступны при смене режимов. Добавлены карандаш, круглая кисть с заливкой, ластик участка или целого контура, заливка замкнутой формы, пипетка и привязка противоположной ручки при изменении размера.
- **Риг и деформации.** Для жёсткой привязки можно выбрать несколько рисунков. Для общей сетки Mesh поместите их в одну папку. Есть автоматические веса и кисть. Точный численный ввод веса каждой вершины здесь не подтверждён.
- **Warp и Surface.** У Bézier Warp четыре опоры и восемь независимых ручек в одной области. Ключ управляет общей силой. Замкнутый рисунок на рельефе можно залить цветом и управлять двумя наклонами. Складок и отсечения обратной стороны пока нет.
- **Motion и игра.** Есть запись XY, рамка выбора, групповая правка ключей, копирование и сдвиг последующих ключей. Диапазон A–B действует в просмотре. В игре идёт весь клип. Пресеты Live Actor позволяют переиспользовать действие с разными настройками. В нативную AnimationLibrary попадают поддерживаемые временные дорожки параметров.
- **Импорт.** Добавлены проверки и предупреждения для смешанных рисунков и Animate. Для сложных SVG, FLA и XFL сохраняются ограничения. Полное визуальное совпадение не гарантируется.

**Исправление с проверкой до и после.** При открытии Motion рисунок мог сдвинуться, хотя масштаб оставался прежним. Теперь редактор учитывает положение начала холста относительно окна. Один и тот же тест интерфейса раньше останавливался при переходе в Motion на ширине 1920. После исправления переходы прошли при ширине 1920 и 1280.

**Проверено в видимом редакторе.** [Цветок Sprout](../examples/Sprout/README.md) нарисован с нуля и запущен после повторного открытия. На кадре 31 наклон головы, моргание и форма листа меняются вместе, к кадру 62 возвращается исходная поза. В общем проекте используйте F6, в учебной копии Sprout — F5.

**Остаётся открытым.** У таймлайна иногда уезжают подписи. Верните нижнюю полосу прокрутки влево. Ctrl+S может закрыть просмотр и вернуть Draw, записанные ключи сохранились. Для низкой панели Group key поднимите разделитель. Если под панель ушёл рисунок, нажмите F. В проверке Travel линия правильно касалась эллипса после жеста, но поведение штриха при длительном удержании ЛКМ ещё не подтверждено. В режиме записи быстрый перенос ползунка иногда не срабатывал. Щелчок по шкале и перенос самого узла помогали.
