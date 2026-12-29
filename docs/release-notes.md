# Atelier 2D 0.27.0-alpha.1

**Public alpha.** The current source targets Godot 4.7.2 Standard or .NET. The development status is deliberately alpha: workflows, editing gestures and scene behavior are still being refined. Older beta releases remain available as historical snapshots; their stability labels do not imply that this development version is complete.

## Current work

- Straight-line creation and curve editing, selection across visible editable layers, layer context operations and multi-object transforms.
- Direct canvas stitch selection, Bézier Warp editing grids with internal controls, and a more explicit view of the existing deformation assignments.
- Compact XY and 1D pinned parameter layout with configurable frame opacity and scrolling above the timeline.
- Read the [current artist guide](README.md), [known limits](limitations.md) and [workspace checks](workspace-checks.md). F5 runs the project's main demonstration; F6 runs the open scene. Experimental authoring behavior is not a guarantee of production compatibility.

The current source is available from [main](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-). The separate plugin and example-project ZIPs must be built from the same tested commit. Never overwrite the assets of a historical release.

**По-русски:** это публичная альфа, версия 0.27.0-alpha.1. Основная задача — удобная повседневная рисовалка в Godot, устойчивые деформации и понятные параметры. Старые беты сохранены в истории. Остаются ограничения и необходима проверка художниками.

---


# Atelier 2D v0.26.0-beta.2

**Public beta for Godot 4.7.2.** Atelier adds an Edit workspace for drawing Bézier paths, rigging them with bones and correcting curves in a pose. Expect rough edges. Please test on a copy of your project.

**No Python or build tools required.** Both ZIPs use GDScript. Tested on Windows 11 with Godot 4.7.2 Standard and .NET using the Compatibility renderer. Choose Standard to run the plugin without the .NET SDK. The interface follows Godot’s editor language for English and Russian. Other languages fall back to English.

## Downloads

- **[Test project](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/releases/download/v0.26.0-beta.2/Atelier2D-0.26.0-beta.2-test-project.zip)** — extract into a new folder, import `project.godot` and open **Edit**. Start here to try the beta.
- **[Plugin only](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/releases/download/v0.26.0-beta.2/Atelier2D-0.26.0-beta.2-plugin.zip)** — copy `addons/atelier` into your project and enable Atelier 2D under **Project Settings → Plugins**.
- **[SHA256SUMS.txt](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/releases/download/v0.26.0-beta.2/SHA256SUMS.txt)** — checksums for both ZIPs.

## What changed in Beta 2

- The test project and the tagged source now use the same `examples/` paths. The project root in Godot shows `addons/`, `examples/`, `samples/`, `README.md` and `Workshop.tscn`.
- Both ZIPs exclude development checks, build scripts and local reports. The plugin ZIP keeps its existing `addons/atelier/` path.
- The editor features and known limitations carry over from Beta 1. This update focuses on project organization and installation.

**Upgrading?** Extract the test project into a fresh directory. Keep your edited scenes and artwork. See the [Beta 1 path map](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/blob/v0.26.0-beta.2/docs/structure.md#upgrading-from-beta-1) if you reference the old examples. For an existing game, back it up, close Godot and replace only the `addons/atelier/` folder.

## What to test

| Test scene | Try this |
| --- | --- |
| Tie · `examples/Tie/Tie.tscn` | Bend the second bone by 15°, reset the pose and move the center of the Warp grid. Check the stripe against the fabric. |
| Mole · `examples/Mole/Studio.tscn` | Compare frames 13 and 19 in Studio. Press F5 and check that the left character can blink while the right one is paused. |
| Sleeve · `examples/Sleeve/PoseSleeveDemo.tscn` | Adjust a Bézier handle at 20° and compare the result with the 0° and 40° poses. |

## Known issues

- The Tie stripe can report an invalid stitch and fall back to its original shape.
- Eye variants can overlap before choosing a frame in Studio. Click the ruler on frame 13.
- Copying Studio as a library template can fail. Use **Save Scene As…**.
- Reparenting animated nodes needs manual verification. SVG support is partial and Animate import is experimental.

[Step-by-step tests](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/blob/v0.26.0-beta.2/docs/beta-tests.md) · [Artist guide](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/blob/v0.26.0-beta.2/docs/README.md) · [Known limits](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/blob/v0.26.0-beta.2/docs/limitations.md)

[Report a bug](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/issues) with your Godot version, OS, scene, frame or angle, and steps to reproduce it.

**По-русски** · Для работы достаточно Godot 4.7.2 Standard. Python и .NET SDK устанавливать не нужно. Чтобы попробовать галстук, крота и рукав, скачайте [проект со стендами](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/releases/download/v0.26.0-beta.2/Atelier2D-0.26.0-beta.2-test-project.zip) и импортируйте `project.godot`. Все три сцены находятся в папке `examples/`.
