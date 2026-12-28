# Beta test scenes

[Overview](../README.md) · [Artist guide](README.md) · [Report a problem](limitations.md#report-a-problem)

**Tie** and **Mole** are beta test scenes. Each has a repeatable check and an expected result. The sleeve is a separate exercise for curve correction. These paths work in the Beta 2 test ZIP and the source checkout. Extract the test ZIP into a fresh folder and import `project.godot` in Godot 4.7.2. You can run all three exercises without Python. For **v0.26.0-beta.1** use [the guide shipped with that ZIP](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/blob/v0.26.0-beta.1/docs/beta-tests.md). The plugin ZIP contains only the add-on and installation files.

In Godot’s **FileSystem**, double-click a scene and select **Scene → Save Scene As…**. Save into your own practice folder. Click **Edit** and press **F**. Use the original files again for a clean comparison.

In the current development checkout, focus the canvas and press **N** to edit nodes. Open **Timeline** at the bottom of Edit to preview clips. Use the group arrows on the left to reach the tools. The steps below use the labels and shortcuts from the Beta 2 ZIP.

## Tie — rig and deformation

Open `res://examples/Tie/Tie.tscn`.

![The Tie test in Edit with the bone chain, art layers and FK controls visible](screenshots/beta-tie.png)

1. Under **Layers**, filter for `Stripe`. Toggle the eye on `Figure/tie/Tie/Blade/Stripe` twice. Only the orange stripe should disappear and return. Clear the filter.
2. Press **Alt+N** on `Stripe`, pick **Base** and drag one square a few pixels. Press **Ctrl+Z**. The shape should return without disturbing the rig.
3. Press **Alt+V**, pick `Figure/tie/Tie/Blade/Silk` and select **Rig → FK · pose**. Choose `Bone_2`, enter **15°**, and click **Preview FK angle**. Check the fabric, stripe and highlight. **Reset pose** should restore the starting angle.
4. Select `Blade` and open **Deform → Mesh / weights** to inspect its triangles. Select `Silk` and open **Warp · lattice**. Move the middle point of the 3×3 grid slightly sideways.
5. Save and reopen the copy. The Warp edit should persist and the discarded FK preview should be gone.

**Known baseline** — the original `Stripe` can report `invalid result` for a stitch. A fallback keeps the drawing visible. Include the warning in a report if its behavior changes.

## Mole — frames and game actions

Open `res://examples/Mole/Studio.tscn`. Click `Знак` under `Studio` in the Scene tree. Select **Edit → Motion → Time clips** and choose `Studio`. The clip has 48 frames at 24 fps.

![The Mole test on frame 13 with all seven timeline tracks](screenshots/beta-mole.png)

1. Click the ruler, then select the `Глаза` row. Type **13** into **Frame**. Expect open eyes and the rotation track at −9°. Go to **19** and check for closed eyes. The three stored variants belong to `Голова/Глаза`.
2. Step through the blink. Frames 1–16 and 24–48 are open (`Открыты`), 17–18 and 22–23 are half-open (`Прикрыты`), and 19–21 are closed (`Закрыты`).
3. In the practice copy, choose frame **21**, choose the half-open variant and click **+ Add to frame**. Check that frame 20 stays closed. Undo the new key and confirm that 21 is closed again.
4. Return to the base and press **F5**. The project launches `examples/Mole/Playground.tscn` with two instances of `examples/Mole/Mole.tscn`. Move **Tilt** and **Lamp** on the left. Press **Space** to blink. Pause the right instance and repeat the left controls. The left should still respond.
5. Press **F8** to stop. If both eyes appear overlaid before you choose a frame in Studio, click the ruler again. Use **Save Scene As…** for this scene. The library template copier cannot copy all its resources.

![The running Mole test with manual and scripted instances](screenshots/beta-playground.png)

## Sleeve — correct one pose

Open `res://examples/Sleeve/PoseSleeveDemo.tscn`. Select `Figure_Copy/sleeve/Sleeve/Cloth/Panel` on the right sleeve.

1. Choose **Draw → Nodes → In pose · Key**. Select `Общий сгиб` (shared bend) and enter **20°**.
2. Move anchor 3 near the elbow slightly outward. Release, then pull a round handle. Undo once. Only the handle edit should disappear.
3. Compare 0°, 10°, 20° and 40°. Zero should stay neutral, 10° should interpolate and the original 40° key should stay intact. The left sleeve provides a reference.
4. Save the practice scene at 20°, reopen it and check the same source and angle. These numbers represent bone angles, independent of the timeline frame number.
