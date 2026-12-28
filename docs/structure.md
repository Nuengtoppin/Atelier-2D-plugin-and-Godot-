# Project layout

[Home](../README.md) · [Contributing](../CONTRIBUTING.md) · [Architecture](architecture.md) · [Test scenes](beta-tests.md) · [Build a candidate](releasing.md)

In a source checkout, open `project.godot` in Godot 4.7.2. Python is only used for development checks and packaging. Use **Workshop.tscn** for a blank drawing. **F5** launches the two actors in **examples/Mole/Playground.tscn**.

| Task | Where to work |
| --- | --- |
| Install the plugin in another game | Copy `addons/atelier/` as a unit. The editor and runtime live under this folder. |
| Try a bend or a pose correction | Open `examples/Tie/Tie.tscn` or `examples/Sleeve/PoseSleeveDemo.tscn`. |
| Inspect the frame timeline | Open `examples/Mole/Studio.tscn`. The game actor and its controller are in the same folder. |
| Learn an individual technique | Open `examples/Studies/` in a source checkout. |
| Import artwork | Choose an SVG from `samples/`. Keep art used by only one scene next to that scene. |
| Write a guide | Use `docs/` and `docs/screenshots/`. Keep dated local reports outside the published guide. |
| Add a check or a fixture | Use `tests/godot/`, `tests/animate/`, `tests/imported/`, `tests/portable/` or `tests/proof/` on `development/edit`. |
| Build or verify | Use `tools/` in a source checkout. Generated archives go to `dist/candidate/`. |

## Upgrading from Beta 1

**Already using the Beta 1 ZIP?** Its [original instructions](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/blob/v0.26.0-beta.1/docs/beta-tests.md) match that archive. Copy custom scenes before updating. For projects that reference the example scenes by path, update the paths below. The plugin still lives at `res://addons/atelier/`.

| Beta 1 | Beta 2 and current source |
| --- | --- |
| `proof/TieIntegrated_Run_7590384.tscn` | `examples/Tie/Tie.tscn` |
| `proof/PoseSleeveDemo.tscn` | `examples/Sleeve/PoseSleeveDemo.tscn` |
| `AnimateDemo/Studio.tscn` | `examples/Mole/Studio.tscn` |
| `Game/Mole.tscn`, `Game/Playground.tscn`, `Game/playground.gd` | Same filenames under `examples/Mole/` |

## Working branches

Use [main](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/tree/main) for the plugin, documentation and examples. The [development/edit](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/tree/development/edit) branch includes the development source and regression checks. Tags identify published snapshots. A checkout can include changes since the latest tag.

Keep tests, launchers and reports out of the project root. Godot skips folders marked with `.gdignore`. The test runner enables the fixtures inside a separate temporary project. Keep each script together with its `.gd.uid` and update string paths and binary reference data when moving scenes.

## Run checks on Windows

For the cross-platform runner and optional graphical checks see [CONTRIBUTING](../CONTRIBUTING.md). The original Windows runner uses PowerShell, Python 3.10+ and the Godot console executable. Set `GODOT` to its full path or put the executable on PATH. The example uses a command named `godot`.

```powershell
$env:GODOT = (Get-Command godot).Source
python tools/check_layout.py
.\tools\RunChecks.ps1 -Language en
.\tools\RunChecks.ps1 -Language ru
$scratch = Join-Path $env:TEMP ([guid]::NewGuid().ToString())
.\tests\portable\RunPortable07.ps1 -Godot $env:GODOT -ScratchRoot $scratch -IncludeSleeve
```

The runner prints the scratch path and summary. The synthetic Animate fixture is generated in that copy when absent. Check the Layers eye and Undo in a window as well. See [release preparation](releasing.md) for the separate downloads.
