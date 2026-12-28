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
