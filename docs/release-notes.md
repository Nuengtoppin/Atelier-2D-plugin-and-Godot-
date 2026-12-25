# Atelier 2D v0.26.0-beta.1

**Public beta for Godot 4.7.2.** Atelier adds an Edit workspace for drawing Bézier paths, rigging them with bones and correcting curves in a pose. Expect rough edges. Please test on a copy of your project.

Tested on Windows 11 with Godot 4.7.2 .NET and the Compatibility renderer. The plugin uses GDScript. The interface follows Godot’s editor language for English and Russian. Other languages fall back to English.

## Downloads

- **[Test project](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/releases/download/v0.26.0-beta.1/Atelier2D-0.26.0-beta.1-test-project.zip)** — extract into a new folder, import `project.godot` and open **Edit**. Start here to try the beta.
- **[Plugin only](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/releases/download/v0.26.0-beta.1/Atelier2D-0.26.0-beta.1-plugin.zip)** — copy `addons/atelier` into your project and enable Atelier 2D under **Project Settings → Plugins**.
- **[SHA256SUMS.txt](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/releases/download/v0.26.0-beta.1/SHA256SUMS.txt)** — checksums for both ZIPs.

## What to test

| Test scene | Try this |
| --- | --- |
| Tie | Bend the second bone by 15°, reset the pose and move the center of the Warp grid. Check the stripe against the fabric. |
| Mole | Compare frames 13 and 19 in Studio. Press F5 and check that the left character can blink while the right one is paused. |
| Sleeve | Adjust a Bézier handle at 20° and compare the result with the 0° and 40° poses. |

This build fixes rotation tracks overwriting unrelated alpha, external offsets being reset on stop, broken action targets after scene-tree renames and lookup of renamed skeletons.

## Known issues

- The Tie stripe can report an invalid stitch and fall back to its original shape.
- Eye variants can overlap before choosing a frame in Studio. Click the ruler on frame 13.
- Copying Studio as a library template can fail. Use **Save Scene As…**.
- Reparenting animated nodes needs manual verification. SVG support is partial and Animate import is experimental.

[Step-by-step tests](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/blob/v0.26.0-beta.1/docs/beta-tests.md) · [Artist guide](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/blob/v0.26.0-beta.1/docs/README.md) · [Known limits](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/blob/v0.26.0-beta.1/docs/limitations.md)

[Report a bug](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/issues) with your Godot version, OS, scene, frame or angle, and steps to reproduce it.
