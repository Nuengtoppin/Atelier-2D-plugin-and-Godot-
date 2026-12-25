# Atelier 2D for Godot

**Development preview (06 / 0.25), not beta 1.0.** Atelier is a vector authoring and rigging add-on for Godot 4.7.2. It edits Bézier artwork directly in the 2D editor and keeps procedural deformation available in the game runtime.

## Try it

- Open `project.godot` in Godot 4.7.2. The add-on is enabled in the sample project.
- Open `Workshop.tscn` for a blank authoring workspace, or `proof/TieIntegrated_Run_6987185.tscn` for the neutral, rigged tie example. Save a copy before editing. F6 runs the current scene.
- In a separate Godot project, copy `addons/atelier/` into `addons/`, and enable Atelier 2D in Project Settings → Plugins. The add-on must retain its runtime scripts for live deformation. This preview has not yet been verified on every Godot version or platform.
- The editor supports selection of shapes and groups, vector curves and fills, Bone2D weights, corrective keys, grouped parameters, Warp, triangular cages and authored attachments. Some combinations are intentionally limited. The paired contact mode is experimental. SVG support covers a subset of geometry and styles; it is not a full Flash/Animate project reader.

## Documentation

Detailed authoring notes are in `README_WORKSHOP.md`, `POINT_LINKS.md`, `MESH_CAGE.md`, `EFFECTS_CONTEXT.md`, `TIE_WORKFLOW.md`, and `RELEASE_NOTES_06.md`. The tests and examples are development artifacts; generated logs, editor cache, and personal files are not tracked. No external game assets are included.

## Статус

Atelier — независимый инструмент для редактирования векторных форм и деформаций в Godot. Откройте `Workshop.tscn` или готовый пример галстука. Подробности и ограничения — в `README_WORKSHOP.md`. Выпуск ещё в работе. Лицензия MIT; см. LICENSE.

## License

MIT (see LICENSE). Contributions are welcome via issues and pull requests.
