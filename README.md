# Atelier 2D for Godot

**Development preview 07** · Godot 4.7.2 · MIT

Atelier is a vector-art authoring and rigging add-on for Godot. Edit layered Bézier artwork in the 2D editor, attach it to bones, apply corrective shapes and deformers, and retain procedural deformation in the game runtime. The goal is a game-ready authoring workflow, not a replacement for every feature of a dedicated animation package.

![Atelier sleeve template, original and independent copy](docs/screenshots/sleeve-template.png)

## What you can try

- Select artwork directly on the canvas, including overlapping objects; edit points, curves, fills, and strokes with contextual controls.
- Build Bone2D rigs, weights, shared parameters, corrective keys, Warp and silhouette cages.
- Attach points to curves or mesh triangles; use the supported seam and sliding attachment modes.
- Inspect active effects, their evaluation stages and influence, and compare the source contour with the final one.
- Duplicate a Figure template, replace its artwork, and adjust it independently of the original.
- Import supported SVG paths as editable vector artwork rather than a raster texture.

![Contour editing and effect inspection](docs/screenshots/contour-effects.png)

## Getting started

1. Clone or download this repository, then open `project.godot` in Godot 4.7.2. The add-on is enabled in the demonstration project.
2. Open `Workshop.tscn` for a blank workspace, `proof/TieIntegrated_Run_7590384.tscn` for a rigged tie, or `proof/SleeveStudio07.tscn` for the reusable sleeve template example. Use **Save Scene As** before editing the examples. F6 runs the current scene.
3. For Windows launchers (`Workshop.bat`, `Tie.bat`, `Sleeve.bat`), set the `GODOT` environment variable to your Godot executable, or make `godot.exe` available on PATH.
4. For a separate Godot project, copy only `addons/atelier/` (including `.uid` files), enable Atelier 2D in **Project Settings → Plugins**, and open your own Node2D scene. The full runtime folder must remain available for live deformations.

## Documentation and verification

- [Start here / Руководство](START_HERE_07.md)
- [Artist workspace](ARTIST_WORKSPACE_07.md), [overlapping selection](CHOICE_07.md), [effects](EFFECTS_07.md)
- [Sleeve template](SLEEVE_TEMPLATE_07.md), [portable add-on and runtime](PORTABLE_07.md)
- [Preview 07 notes and limitations](RELEASE_NOTES_07.md)
- `RunChecks.ps1` runs the regression suite in a disposable copy. The integrated build passed 233 Godot checks (one expected headless skip), 10 Python checks, and 16 additional portability checks. The runtime-only PCK was actually exported and launched with installed Godot; a standalone executable export was not verified.

## Status

This is a development preview, **not beta 1.0**. SVG support covers a subset of paths and styles; this is not a general FLA/SWF project reader. Some combined deformation and contact modes are limited, and full cloth physics, Android performance and all authoring workflows have not been verified. See the release notes for exact boundaries. No external game assets are included.

## Русский

Atelier 2D — независимый инструмент для редактирования векторной графики, риггинга и деформаций в Godot. Открой `Workshop.tscn`, готовый пример галстука или рукава. [Краткая инструкция](START_HERE_07.md) и [заметки о версии](RELEASE_NOTES_07.md) на русском. Проект пока в разработке.

## License and contributions

[MIT](LICENSE). Issues, feedback and pull requests are welcome. Please include a minimal reproducible example when reporting a problem.
