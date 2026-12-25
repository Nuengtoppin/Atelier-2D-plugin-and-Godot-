# Atelier 2D for Godot

Draw a Bézier path, bind it to a bone and adjust its outline in a pose. Atelier adds an **Edit** workspace to Godot. Your drawing, rig and animation live in a Godot scene.

**0.26.0-beta.1** · Tested on Windows 11 with Godot 4.7.2 .NET, Compatibility renderer · GDScript · English and Russian

## Choose a download

Download the [v0.26.0-beta.1 pre-release](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/releases/tag/v0.26.0-beta.1). If you have the source checkout, use its `project.godot` or copy its `addons/atelier` directory.

| Goal | Archive | Start here |
| --- | --- | --- |
| Test the tools on a ready-made rig | `Atelier2D-0.26.0-beta.1-test-project.zip` | Extract into a new folder. Import `project.godot` in Godot and open [the two beta tests](docs/beta-tests.md). |
| Install the plugin in a project | `Atelier2D-0.26.0-beta.1-plugin.zip` | Copy `addons/atelier` into a **copy** of your project. Enable **Atelier 2D** under **Project → Project Settings → Plugins**. |

Wait for import to finish, open a scene and click **Edit** in the top bar. Press **F** over the canvas to fit the artwork. The plugin follows the editor language. Russian selects Russian, other languages use English. Saved scene names stay as authored.

## What to try

| Beta test scene | What to check | First observation |
| --- | --- | --- |
| **Tie** · `proof/TieIntegrated_Run_7590384.tscn` | Vector selection, FK, weights and Warp | A small bend should move the fabric and stripe together. The stripe has a [known stitch warning](docs/limitations.md). |
| **Mole** · `AnimateDemo/Studio.tscn` | Drawing swaps, time clips and game actions | On the Studio timeline, the eyes are open on frame 13 and closed on frame 19. **F5** runs two independently controlled instances. |

For a focused curve test, try the [sleeve exercise](docs/beta-tests.md#sleeve--correct-one-pose). Use **Save Scene As…** before editing any test scene.

[Artist guide](docs/README.md) · [Tools and shortcuts](docs/tools.md) · [Known limits and bug reports](docs/limitations.md) · [Beta notes](docs/release-notes.md) · [License](LICENSE)

For contributors · [Architecture and design boundaries](docs/architecture.md) · [Build and release instructions](docs/releasing.md)
