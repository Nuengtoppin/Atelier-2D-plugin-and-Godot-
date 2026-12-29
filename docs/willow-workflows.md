# Willow: illustrated artist workflows / Наглядная инструкция

This guide is for the current source preview, not the older Beta 2 release ZIP. The screenshots are from Godot 4.7.2 running Atelier on Windows with the Compatibility renderer.

## 1. Open a scene

1. Download the [current source ZIP](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/archive/refs/heads/main.zip), extract it, and import the root `project.godot` in Godot 4.7.2 Standard or .NET.
2. Open `examples/Willow/Studio.tscn` in the FileSystem dock.
3. Click **Edit** beside Godot's **2D** and **3D** tabs. If missing, enable **Atelier 2D** in Project Settings → Plugins.
4. Save Scene As for your experiments. **F6** runs the open scene. **F5** runs the project's main scene (Mole), so use F6 for Willow.

The left tool groups stay available across Draw, Rig, Deform and Motion. Open a group with its arrow. Layers and Library are on the left. Parameters and Influences are on the right. Pan using **MMB** or **Space + drag**, zoom with the wheel and fit the drawing with **F**. Ordinary Godot 2D remains its own workspace. The screenshots in this guide show an earlier layout. See [the current controls](tools.md).

![Draw workspace: a selected contour, its layer and the fill/stroke palette](screenshots/willow-draw.png)

## 2. Draw and style a line

1. In a blank Workshop, create a Figure using **Edit → Bones → Create Figure with skeleton** (hover the toolbar for the label). Then choose **Drawing → Pen**, click two or more points, and drag at least 7 screen pixels while placing a point for Bézier handles. Use the top-bar continuation modifier when the next segment should also be smooth.
2. **Enter**, **Done**, or double-click the final node to finish an open path. **Right-click** or **Backspace** removes the last node added in the current drawing session. Click the first node to close instead.
3. Choose **Nodes (N)**, select the path and drag anchors or handles. Double-click a segment to insert a node.
4. In **Nodes**, select the contour and click **Width** in the top bar. Hover anywhere on the stroke and drag a width or alpha handle to add a profile point. Alt changes only one side; Shift changes opacity. Right-click a profile point to remove it, or a cap/corner without a profile point to open its settings. **W** opens detailed line style, and **Profiles** accesses presets. See [direct width editing](width-direct.md).

![Acute line join during a held node edit at 696% zoom](screenshots/willow-acute.png)

## 3. Sew two lines without adding a node to the support

1. Draw two open paths in one layer. In **Pen**, Shift+right-click an available endpoint on the branch (ordinary right-click steps back during drawing). In **Nodes**, right-click the endpoint. Choose **Stitch to curve…**, then click the support curve.
2. Open **Connections → Stitches** to adjust the fork, including matched or following widths and clean contact. The branch follows the support's deformation.
3. For an endpoint attached to a separate closed contour, use the node menu's sliding link, then **Link · properties… → Seam → Travel**. Move Travel and check the solved line, not merely its original node.

![T/Y fork made of three editable strokes](screenshots/willow-fork.png)

![Sliding seam: the red line follows the ellipse, with measured gap zero at this position](screenshots/willow-seam.png)

The join currently transfers motion from the support to the branch in one direction. For a fill or stroke mask, select two overlapping drawings and open **Connections → AutoPatch**, check the source/mask pair, swap roles if needed, and preview the cut. Fully enclosed fill holes are not supported by this operation.

## 4. Make a physical line

1. On a Figure, draw an open line with **Pen → Enter** and select that path.
2. Open **Deform → Soft path**. Under **Material**, choose **Rope**. The preset enables Soft path and Drag, so check that **Drag** is on.
3. Enable **Free rope** for a line that doesn't return to its original drawn shape. Adjust **Stretch resistance %**, damping and gravity. Keep Free rope off for the older elastic mode.
4. Pull the line and release. To set local flexibility or pin points, use **Brush**, **Pin** or **Whole path**. The same setup can be reopened through the Effects icon beside a path's eye in Layers. Compare the prepared red thread in Willow with F6.

![Soft path on Willow, including whole-path temperature, pin, brush, and material controls](screenshots/willow-soft-path.png)

This is contour physics, not a general cloth solver or a rigid-body collision system.

## 5. Warp, Mesh and parameter corrections

- **Bézier Warp:** select a drawing or several drawings, open **Deform → Warp**, create a smooth unpinned Warp if needed and choose **Bézier**. The four square anchors carry their adjacent handles; the eight round tangent handles bend the edges independently. **Done** accepts the edit, **Esc** cancels the gesture, Ctrl+Z reverses a committed edit. [Details](bezier-warp.md).
- **Mesh:** choose **Deform → Mesh and weights**. Start with **4 corners** (two triangles) or **Manual** for the outline; Ctrl+LMB flips a valid internal diagonal. Bind vertices to bones and adjust weights. The mesh remains distinct from the coarse Warp.
- **Correct current pose:** try the neutral [Look scene walkthrough](pose-correction.md). With two keyed drivers away from neutral, select the contour → **Parameters → Correct current pose**, adjust a node or handle, and set Reach. The original keys remain intact.

![Bézier Warp with a pulled tangent and two drawings following the same field](screenshots/willow-bezier.png)

## 6. Animate and test

In Willow, select **Figure → Willow → Trunk**, open **Parameters → Shared actions → Wind** and scrub the value. Then open **Timeline**, select Willow and play or scrub its timeline. Press F6 to try scene playback and interaction. For a second example, [Wave](q09-wave.md) has two independent instances.

![Willow in Motion, with the Wind parameter track and frame controls](screenshots/willow-motion.png)

## Кратко по-русски

- В группе **Рисование** выберите **Перо** и нарисуйте открытый путь. Завершите его клавишей Enter. Для правки узлов и ручек нажмите **N** на холсте. Двойной щелчок по сегменту добавляет узел.
- В группе **Узлы и форма** выберите **Ширина и непрозрачность**. Щёлкните правой кнопкой мыши по углу или концу штриха, чтобы настроить форму стыка, радиус и сужение.
- **ПКМ по свободному концу → Пришить к линии…**: щёлкните по опоре. Для скользящей связи — **Свойства связи → Шов → Ход**.
- Откройте **Деформация → Мягкий контур**, выберите материал Rope и проверьте, что Drag включён. Для нити без памяти формы включите Free rope и настройте сопротивление растяжению.
- **Warp → Bézier** изгибает общую рамку, **Mesh / Weights** редактирует треугольники и веса костей. **Параметры → Поправка текущей позы** запоминает правку сочетания ключей.
- Нажмите **Таймлайн**, выберите клип Willow и запустите просмотр или двигайте указатель времени. F6 запускает открытый пример. F5 запускает Mole.
- [Полное руководство Willow](willow.md), [проверки Windows](windows-acceptance.md), [ограничения](limitations.md).

Feature coverage: the latest code candidate passed 182 automated suites (935 checks) in each of EN and RU, plus 10 Python bridge checks in each. Graphical checks were run separately. This does not certify ease of use or stable 60 FPS for complex scenes. SVG and modern ZIP FLA/XFL import remain partial; SWF and PSD are not supported. Surface is 2.5D relief rather than full 3D. If a gesture is confusing, please report the first click you expected to work, what happened, and the scene/tool you were using.
