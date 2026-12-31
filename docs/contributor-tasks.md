# Tasks for contributors

[How to run checks](../CONTRIBUTING.md) · [Architecture](architecture.md) · [Known limits](limitations.md)

These are proposed tasks for a source checkout. Each row describes a possible small change with a finish line. Check existing work before starting. The labels below are suggestions for triage.

## good first issue

| Task | Where to start | Evidence for review |
| --- | --- | --- |
| Document how to recover a hidden or locked parent when a stroke cannot be selected. | [Layers guide](layer-workflow.md) and [artist guide](README.md) | Reproduce in a copy of Workshop, verify both language labels and link the exact command. Run `tools/check_layout.py`. |
| Add one regression for the neutral mark on a signed parameter range with an asymmetric midpoint. | [Parameter slider](../addons/atelier/editor/parameter_slider.gd), [range check](../tests/godot/parameter_ranges_check.gd) | Use fractional bounds and compare the panel and canvas card before and after reopening. Run `ParameterRangesRuntime`. Keep the serialized domain unchanged. |
| Add a negative selection test for a folded parent containing a locked and a hidden child. | [Layer stack check](../tests/godot/layer_stack_check.gd) | Click the actual Tree row with Shift and Ctrl. Check the native selection, canvas roots and history index. Restore the original flags. Run `LayerStack` in both locales. |
| Improve a missing-guide diagnostic in the affected tool. | [Localization](../addons/atelier/editor/localization.gd), [joins](../addons/atelier/editor/joins.gd) | Identify the affected contour and a safe next action in English and Russian. Exercise a removed guide and an intact guide. Run `Localization` and `SeamSurfaceRuntime`. |

## help wanted

| Task | Keep the scope small | Evidence for review |
| --- | --- | --- |
| Verify mouse and tablet capture on another Windows device. | Start with the [window gesture suite](../tests/godot/window_gesture_check.gd) and one physical device. | Record device, DPI, editor scale and focus changes. Compare a stationary second pointer with a genuinely lost release. Include the curve, handles and redo state. |
| Extend coverage of transparent joins under mirrored transforms. | Add a neutral case to [line GPU checks](../tests/godot/line_style_gpu.gd). | Compare shared Edit and runtime output across zooms. Include alpha, winding, cap and join checks. Keep tolerances explicit. |
| Trace the cost of a specific slow scene. | Use the [profile matrix](../tools/profile_matrix.py) and one source drawing. | Provide a reproducible pair of runs, counts, p50/p95/max, cache invalidation cases and a geometry comparison. A timing-only change needs a separate correctness check. |
| Check a reparented motion track on a small Figure. | [Motion controller](../addons/atelier/runtime/motion/controller.gd), [actor API](runtime-actor.md) | Include rename, reparent, one Undo, reopen and two independently playing instances. Confirm an unrelated transform component survives. Document any necessary data migration separately. |

Performance work that changes file formats, replaces the solver or adds a native dependency needs its own design and compatibility evidence. An isolated test, a guide correction or a focused diagnostic is a better first contribution.

## Mesh and Inspector

[Roadmap](manual-qa.md#mesh-and-inspector) · [Current gestures](deform-gestures.md) · [Later ideas](future-concepts.md#p3)

**Alpha.9 · artist review pending.** Try the [elastic path check](manual-qa.md#elastic-path-input) in a resized game window. Test the [Warp key protections](manual-qa.md#library-import-warp-keys-and-layers) and [selection fixes](manual-qa.md#selection-fixes) alongside the existing Mesh workflow. P1-M, P1-I and P2-K extend the shared silhouette mesh and Influences view. See the [automated checks and measurements](manual-qa.md#mesh-and-inspector) for the scenarios below. P3 remains a concept.

Use a clean Figure with two sleeve drawings A and B on one group mesh and an independent C. Start without bones. Repeat with two bones, a seam anchored to the mesh and zero Warp influence at the cuff. Lock B to check that the editor names the blocker and protects the shared mesh.

### P1-M · Grab inside a triangle

- In Deform → Mesh and weights, show the owner and separate Rest, Pose and Weights. Keep the existing node, broad and frame controls, Shift selection and numeric edits.
- In Pose, press inside a displayed triangle. Capture the start pose, pointer and falloff once. Drag from the press point without snapping to a vertex. Reuse radius, strength and falloff. Keep direct vertex drags following the pointer even at zero neighbour strength. If the circle misses every vertex on a coarse face, show the minimum useful radius. Ignore presses outside the mesh.
- Offer radial expansion and contraction driven by drag distance. Stop before the first local triangle collapse, explain the limit and allow immediate reversal. The linear area bound for parallel motion does not cover a general radial edit.
- Release records one pose change. A zero-strength interior brush leaves no history entry. Esc, right-click and lost capture restore the starting pose. Check two zoom levels, a shared edge, Undo and Redo. Preserve rest geometry, vertex order, weights, keys and seam anchors.

### P1-I · Inspect real assignments

- Extend Influences with the selected target, owner, members, source, state and any lock reason. Show strength, local mask and priority where supported. Distinguish absent, inactive and zero contribution. Jump to the existing editor without assigning anything. Hiding handles keeps the effect active.
- Follow the [existing vector pipeline](architecture.md). Parameters feed key sampling. `Art.offsets` sums ordinary keys or uses `Effects.solve` for effects and contact, including priority, mixing and point constraints. In `raw_posed_contour`, plain cubic keys can move the curve early without skin or effects. Otherwise project the sampled path through skin/Mesh and apply remaining displacements. Conditional stages follow in order: smoothing → soft contour → Warp and post-correction → Surface → seams → T/Y joins → rendering with AutoPatch. The Inspector cannot reorder stages or layers.
- Reuse the [priority fixture](../tests/godot/effect_context_check.gd). In this scene a key at priority 80 blocks sliding. Raising seam priority to 90 restores it. Match the Inspector reason to `FX.solve` in both states.
- For PNG layers show only assigned steps in the skin → Warp → Surface chain. Check selection changes, a disabled effect, the masked cuff and the locked member.

### P2-K · Key one mesh with one existing parameter

1. After P1, give the mesh owner an explicit key edit mode separate from base pose and contour keys. Use one stable parameter ID in the same Figure. Store vertex deltas relative to base `pose_offsets` with `topology_signature`. Protect keyed topology. A mismatched signature, wrong vertex count or missing source falls back to the base pose with a diagnostic.
2. Use `key_position()` and linear interpolation between adjacent keys. Neutral gives zero delta even on an asymmetric range. Evaluate once per owner as skinned positions plus base offsets plus sampled deltas. Share the result with lines and mesh anchors. Playback must preserve authored data and triangulation. Keep unkeyed scenes unchanged.
3. With fixed bones check signed double area in owner space against rest orientation and the degeneracy threshold at both ends and any interior quadratic extremum. Warn on the affected face and interval, limiting unsafe contributions before collapse. An intentional mirror of the whole group is valid. Use bone or group transforms for rigid turns. With animated bones also validate the final local mesh at each sample.
4. For `A=[(0,0),(1,0),(0,1)]` and `B=[(0,0),(-2,0),(0,-0.5)]`, linear interpolation gives `2S(t)=(1−3t)(1−1.5t)`. Both endpoints give +1. The area vanishes at 1/3 and 2/3 and reaches −0.125 at 0.5. Endpoint checks alone miss this fold.
5. For a safe interval from (0, 0) to (8, 4), expect a midpoint delta of (4, 2) when playing forward, reversing or seeking. Test an asymmetric range. Compare two independent Actor instances. Undo and redo a key, save, reopen and match F6 at the same bone pose and parameter value.

### Ownership and integration

Paths are relative to `addons/atelier`. P2-K uses the Pose controls from P1-M and reports its source and safety limits through P1-I.

| Task | Primary files | Focused checks |
| --- | --- | --- |
| P1-M | [Mesh pose](../addons/atelier/editor/mesh_pose.gd), [weights](../addons/atelier/editor/weights.gd). Respect topology and weight protections in `mesh_points.gd` and `vertex_weights.gd`. | Mesh, MeshRuntime, WindowMesh, MeshAnchor |
| P1-I | [Effect context](../addons/atelier/editor/effect_context.gd), `effect_tree.gd`, `influences.gd`, `context_inspector_panel.gd`. Match `deformer_rows.gd`. | Effects, Edit21Inspector, DeformUX |
| P2-K | [Weighted mesh](../addons/atelier/runtime/weighted_mesh.gd), [pose track](../addons/atelier/runtime/mesh_pose_track.gd), [mesh key editing](../addons/atelier/editor/mesh_key_edit.gd) and `editor/group_keys.gd`. Uses the existing [motion controller](../addons/atelier/runtime/motion/controller.gd). | Group, GroupRuntime, MeshRuntime, MeshAnchorRuntime and the interval cases above |

One integrator handles `workspace_toolbar.gd`, `deform_handles.gd`, localization and check registration. Run focused checks first, then use real canvas gestures in isolated RU and EN profiles. Verify A and B share one change, C is untouched and locking B prevents the edit. Save, reopen and compare F6. Measure input handling, mesh computation and frame time separately on the same drag. Run one combined regression after integration.

Cubism UX references · [Automatic mesh](https://docs.live2d.com/en/cubism-editor-manual/mesh-edit/) · [Deform brushes](https://docs.live2d.com/en/cubism-editor-manual/deform-brush/) · [Parameter keys](https://docs.live2d.com/en/cubism-editor-manual/edit-parameters/) · [Parent-child hierarchy](https://docs.live2d.com/en/cubism-editor-manual/system-of-parent-child-relation/). Atelier keeps its own vector paths and PNG mapping. No ArtMesh compatibility is implied.
