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
