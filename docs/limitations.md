# Known limits and bug reports

[Artist guide](README.md) · [Beta test scenes](beta-tests.md)

## Check these first

| Symptom | What to do |
| --- | --- |
| An external drop on Godot can overwrite a project file of the same name | Use [Add files to Library…](add-file.md#add-files-to-library) for SVG, PNG and JPEG. For other formats, use your file manager to copy uniquely named files to a project folder. Scene Undo cannot recover files. |
| Remove Warp is disabled | Check the named drawing, including unselected members. Open **Motion → Group key** for its parameter and choose **Warp strength → Remove property** if you want to discard those keys. The same action clears a detached channel in an older scene. |
| Picking a drawing low in a large stack still lags | [Alpha.8 timings](manual-qa.md#edit-timings) improved for compound fills. Two canvas draws per click were still observed in the test. |
| The Tie stripe is visible but the stitch check reports `invalid result` | The solver kept the original geometry. Compare with the untouched scene. Check the direction and four endpoints on a copy. The exact failing segment remains unresolved. |
| The Mole has overlapping eyes before playback | Click the ruler on frame 13 and then 19. Keep the variants under `Голова/Глаза`. |
| Studio cannot be copied as a library template | Use **Save Scene As…**. The template validator rejects the embedded audio and can also flag an external SVG reference. |
| Controls look disabled | Exit motion preview or finish a key draft. Check layer locks and whether you selected a linked instance. |
| Dock labels are clipped | Widen the dock, scroll the toolbar or hover over the icon. |
| English controls appear beside Cyrillic names | The test project preserves scene names, source IDs and track labels. The game language can differ from the editor language. |

## Boundaries for this alpha

- **Animation.** One writer should drive each animated component. Use a parent node for an external game offset. A rename within the scene tree and moving a node to another parent exercise different paths. Recheck tracks after reparenting, replacing nodes or editing scene files outside Godot.
- **Rig.** The tools use native bones and forward kinematics. Keep `Figure/AtelierMotion` intact in the sample actor. Multiple skeletons with ambiguous ownership need manual review.
- **Baking.** Use the live runtime for XY, drawing swaps and ordinary property, event or audio tracks. The current time-based baker supports a narrower deformation workflow.
- **Import.** See the [format table](open-artwork.md). SVG supports editable linear and radial gradients. Filters, masks, embedded images, text and overlapping translucent groups can require a PNG. Animate supports ZIP-based FLA and unpacked XFL, including a subset of symbols and held frames. Check the report for tweening, scripts and effects.
- **Templates.** External scene dependencies, custom scripts, audio and some custom curve resources can block independent template copying.
- **Compatibility.** This candidate was checked on Windows 11 with Godot 4.7.2 and the Compatibility renderer. Other operating systems, export targets and engine versions need separate testing.

## Report a problem

Use [GitHub Issues](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/issues). Include the alpha version or commit, Godot build, OS, renderer and editor language. Give the starting scene, node, mode, frame or angle, exact steps, expected result and actual result. Say whether it still happens after reopening a copy. Remove personal file paths from logs. Attach only artwork you can share.
