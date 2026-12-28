# Atelier 2D engineering checks on Windows

[Reproduce the checks](../CONTRIBUTING.md) · [Code and state ownership](architecture.md) · [Earlier Windows runs](windows-acceptance.md)

This local check compares `958921cf893c6a6e29137020a05696ec41e7c43c` against `e23ebf9241ac916cef26b004ba58f26eb645b23c`. The reference has the same tree as the published `8c126373b33771a230c7df93b065ac0a3fc7d89c`. The source scenes, resources and project settings are unchanged. The figures apply to one desktop.

**Коротко.** Удержание узла с зумом на Willow при 96 точках и 696% заняло 64.182 → 17.006 мс по p95 до конца кадра. Обработка ввода заняла 0.347 → 0.346 мс. В Daisy с Mesh и Warp результат по кадру составил 30.550 → 17.164 мс. Ниже указаны отдельные интервалы для CPU, GPU и ввода, условия измерения и прогоны с сохранением сцен. Тесты редактора используют программно поданные события окна. Оценка удобства художником и проверка физического планшета остаются отдельными задачами.

## What changed

- A node drag was drawing the hidden native view and sometimes rebuilding the same Edit view between events. At 96 points and 6.96×, the p95 count of `Art.render_to` calls per sample was 17 → 8. The editor now defers the native redraw while previewing and records which pose it drew. Release or cancel restores ordinary updates.
- The active tool handles its draft and the canvas owns the pointer. The final release position is used even without a last motion. A changed document, a switched tool or a cancelled slider cannot be overwritten by a late release in the tested cases. The first new layer and its Figure undo together.
- CPU work moved out of repeated paths. Art checks guide constraints once per drawing. Shape and profile caches retain bounded subdivisions. Warp caches use unchanged material coordinates and always apply the live pose. Screen fills reuse validated triangles and editor coverage. See [invalidation rules](architecture.md#invalidation-rules).
- The Edit screen still owns the tool state. Its setup, refresh and route now span 31, 22 and 45 lines respectively, down from 452, 203 and 138. Direct `host.` occurrences in that file went from 459 to 344. Layer setup and refresh went from 112 and 111 to 18 and 23. Parameter refresh went from 75 to 31, `LineStyle.change` from 69 to 40 and `Art.render_to` from 81 to 20. These are spans to the next top-level function, including comments and whitespace. Some files grew as dense expressions became explicit helpers. The add-on went from 174 to 179 scripts (118 editor, 60 runtime and the plugin). The literal dependency check found no cycles or runtime-to-editor imports.

The add-on grew from 49,376 to 50,710 lines. Both versions have nine scripts over 1,000 lines. EditScreen now has 1,850 lines. Across the add-on, the count of literal `host.` occurrences fell from 2,541 to 2,411. The five new helper scripts have no such occurrences. The static graph went from 573 to 590 distinct source–target pairs, including literal `extends` references. These counts describe the review surface. They do not measure complexity or prove isolation for dynamic calls.

The first priority was lost edits and improper history ownership. Geometry work followed observed costs and had an independent image check. The remaining large files still have mixed responsibilities. In a follow-up, extract a panel only when its input and result can be described without forwarding the host, duplicating selection state or changing saved resources.

## How to read the times

- Intel Core i5-11400, Windows build 26300, NVIDIA GeForce GTX 1070, driver 582.28. Godot 4.7.2 stable Mono ed1daf0bf ran the GDScript project in OpenGL 3.3 Compatibility, 1920 × 1080, VSync off, windowed, single window, dummy audio, EN. The test window was positioned off the desktop. Hardware rendering was active. Editor scale 1.0, Edit canvas 1254 × 740.
- The paired runner loads trusted local scripts into one disposable project, runs the same harness on each version, and compares driver, scene and window metadata. It keeps the active branch unchanged. To repeat with a compatible local reference, use a fresh output directory outside the checkout. Where the local reference is unavailable, the published `8c126373b33771a230c7df93b065ac0a3fc7d89c` has the same source tree. Use it with `--against` only if it is already present and trusted.

```sh
python -B tools/profile_matrix.py --godot godot --window-input --against e23ebf9 --compare-frames --out ../qa-comparison
```

The command above uses the original layout at the engineering checkpoint. After the workspace update, add `--fixed-canvas` to compare across layout changes as described in [CONTRIBUTING](../CONTRIBUTING.md). This changes the measured area. The historical numbers below retain their original conditions.

- **Editor** uses the actual Editor Window via `Input.parse_input_event` with event accumulation off. The gesture is held through alternating +15% and inverse wheel steps. Each case runs 120 motions, discarding the first 20. Time starts before dispatch and ends on the following `RenderingServer.frame_post_draw`. The 100 samples exclude setup and cancellation. The test verifies the geometry after Escape. The joint case keeps the last test stroke on Willow.
- **Runtime** advances simulations with `--fixed-fps 60` and measures wall time between successive draw completions, excluding collection of the preceding sample. There are 40 warmups and 180 measured frames per scene. No synthetic pointer events run during those samples. Fixed simulation steps say nothing about achieved FPS.
- **Input** includes dispatch and synchronous command handling. **Geometry** is time inside `Art.render_to` minus the timed draw API calls. **Submit** is CPU time in the screen renderer's Godot draw calls, including transforms. **Viewport CPU/GPU** are the separate times returned by RenderingServer for the root viewport. GPU timings may arrive late. **Frame** includes other editor or game work and synchronization. It ends before monitor presentation. The counters overlap and their percentiles must not be added.
- Each triplet is **p50 / p95 / max in milliseconds**, nearest rank. Arrows compare old → current. The raw logs contain the aggregates per scene. Section probes add overhead. Repeated runs vary with the desktop and driver, particularly maxima. None of the timers measures the artist's physical input latency.

| Runtime scene | Actors | Contours | Stored anchors | Exercise |
| --- | --- | --- | --- | --- |
| Willow/Studio | 1 | 48 | 202 | Wind, soft paths, branches and masks |
| Wave/Pair | 2 | 2 | 6 | Left plays surge, right remains independent |
| Look/Playground | 1 | 9 | 45 | Parameterized pose |
| Mole/Playground | 2 | 112 | 1008 | Two character instances |
| Daisy/Studio | 1 | 17 | 41 | Animated Warp and a weighted mesh with 63 vertices, 80 faces, 2 bones |

Counts include the points held by Curve2D, including any repeated closing anchor. Editor cases add an open cubic stroke with 6 or 96 anchors to Willow. Zoom is the requested starting value. The wheel step is clamped at 8×.

## Edit results

| Case | Frame before | Frame after | Input before | Input after |
| --- | --- | --- | --- | --- |
| 6 points, 1× | 19.432 / 37.175 / 37.941 | 13.908 / 17.064 / 21.268 | 0.212 / 0.342 / 0.376 | 0.234 / 0.391 / 0.440 |
| 6 points, 3.98× | 20.615 / 45.964 / 46.733 | 13.676 / 15.855 / 16.800 | 0.208 / 0.348 / 0.439 | 0.210 / 0.367 / 0.436 |
| 6 points, 6.96× | 23.213 / 51.354 / 52.890 | 13.687 / 16.910 / 24.497 | 0.212 / 0.336 / 0.394 | 0.219 / 0.376 / 0.469 |
| 96 points, 1× | 31.359 / 51.197 / 62.410 | 16.637 / 19.670 / 21.237 | 0.222 / 0.389 / 0.596 | 0.224 / 0.387 / 0.485 |
| 96 points, 3.98× | 39.098 / 56.758 / 59.951 | 14.417 / 17.745 / 24.448 | 0.216 / 0.356 / 0.443 | 0.213 / 0.351 / 0.567 |
| 96 points, 6.96× | 45.609 / 64.182 / 69.530 | 14.280 / 17.006 / 22.393 | 0.215 / 0.347 / 0.393 | 0.212 / 0.346 / 0.387 |
| Willow joint, 1× | 19.148 / 22.984 / 25.109 | 12.934 / 14.690 / 15.424 | 1.263 / 1.431 / 1.620 | 0.280 / 0.424 / 0.474 |

| Case | Geometry before | Geometry after | Submit before | Submit after |
| --- | --- | --- | --- | --- |
| 6 points, 1× | 13.536 / 27.805 / 28.703 | 8.351 / 10.669 / 13.763 | 1.119 / 2.276 / 2.439 | 0.892 / 1.096 / 1.690 |
| 6 points, 3.98× | 14.954 / 37.260 / 37.816 | 8.491 / 10.374 / 11.111 | 1.355 / 2.728 / 3.317 | 0.932 / 1.026 / 1.202 |
| 6 points, 6.96× | 16.628 / 42.513 / 43.915 | 8.641 / 11.184 / 16.697 | 1.591 / 3.240 / 3.618 | 0.984 / 1.172 / 1.709 |
| 96 points, 1× | 22.982 / 37.755 / 47.112 | 8.929 / 10.628 / 11.373 | 1.292 / 2.460 / 3.498 | 0.900 / 1.138 / 1.265 |
| 96 points, 3.98× | 32.427 / 47.070 / 49.567 | 8.889 / 10.804 / 15.794 | 1.723 / 2.834 / 3.859 | 0.910 / 1.109 / 1.558 |
| 96 points, 6.96× | 39.305 / 54.355 / 58.869 | 9.038 / 11.401 / 12.341 | 1.987 / 3.571 / 3.823 | 0.930 / 1.049 / 1.102 |
| Willow joint, 1× | 13.233 / 16.879 / 18.038 | 8.578 / 9.785 / 10.262 | 1.016 / 1.137 / 1.398 | 0.849 / 0.937 / 1.111 |

| Case | Viewport CPU before | Viewport CPU after | Viewport GPU before | Viewport GPU after |
| --- | --- | --- | --- | --- |
| 6 points, 1× | 1.947 / 2.104 / 2.641 | 1.950 / 2.247 / 2.843 | 0.668 / 0.859 / 1.060 | 0.483 / 0.695 / 2.305 |
| 6 points, 3.98× | 1.866 / 2.099 / 2.850 | 1.829 / 2.009 / 2.929 | 0.776 / 1.003 / 1.027 | 0.570 / 0.598 / 0.641 |
| 6 points, 6.96× | 1.800 / 1.926 / 3.124 | 1.787 / 2.078 / 3.163 | 0.768 / 0.971 / 1.006 | 0.769 / 0.786 / 0.794 |
| 96 points, 1× | 2.385 / 2.656 / 3.223 | 2.386 / 2.782 / 3.471 | 1.052 / 1.075 / 1.490 | 1.039 / 1.078 / 1.548 |
| 96 points, 3.98× | 1.885 / 2.085 / 2.816 | 1.833 / 2.007 / 3.188 | 0.784 / 1.007 / 1.036 | 0.768 / 0.805 / 0.816 |
| 96 points, 6.96× | 1.817 / 2.047 / 2.805 | 1.770 / 1.949 / 2.206 | 0.778 / 0.974 / 1.000 | 0.768 / 0.786 / 0.796 |
| Willow joint, 1× | 1.534 / 1.711 / 2.514 | 1.508 / 1.615 / 2.878 | 0.758 / 0.786 / 0.793 | 0.757 / 0.780 / 0.783 |

## Runtime results

| Case | Frame before | Frame after | Art process before | Art process after |
| --- | --- | --- | --- | --- |
| Willow/Studio | 4.265 / 4.935 / 12.231 | 3.342 / 5.896 / 12.104 | 0.093 / 0.114 / 0.207 | 0.097 / 0.157 / 0.219 |
| Wave/Pair | 1.228 / 2.119 / 2.595 | 1.277 / 1.657 / 2.206 | 0.042 / 0.073 / 0.139 | 0.044 / 0.057 / 0.087 |
| Look/Playground | 2.076 / 2.819 / 4.195 | 1.906 / 2.591 / 3.904 | 0.241 / 0.304 / 0.425 | 0.241 / 0.329 / 0.602 |
| Mole/Playground | 1.453 / 1.944 / 2.667 | 1.226 / 1.435 / 1.982 | 0.063 / 0.076 / 0.122 | 0.056 / 0.063 / 0.100 |
| Daisy/Studio | 28.830 / 30.550 / 31.801 | 14.472 / 17.164 / 23.136 | 0.064 / 0.082 / 0.107 | 0.063 / 0.084 / 0.152 |

| Case | Geometry before | Geometry after | Submit before | Submit after |
| --- | --- | --- | --- | --- |
| Willow/Studio | 3.456 / 4.000 / 11.378 | 2.536 / 4.293 / 10.942 | 0.104 / 0.126 / 0.688 | 0.099 / 0.173 / 0.732 |
| Wave/Pair | 0.351 / 0.597 / 0.729 | 0.336 / 0.417 / 0.664 | 0.022 / 0.039 / 0.050 | 0.023 / 0.029 / 0.040 |
| Look/Playground | 0.819 / 1.323 / 1.684 | 0.790 / 1.179 / 2.053 | 0.107 / 0.242 / 0.351 | 0.089 / 0.126 / 0.217 |
| Mole/Playground | 0.233 / 0.290 / 0.451 | 0.200 / 0.233 / 0.380 | 0.033 / 0.049 / 0.076 | 0.023 / 0.030 / 0.053 |
| Daisy/Studio | 21.642 / 22.745 / 23.637 | 12.017 / 13.872 / 19.106 | 5.992 / 6.308 / 6.813 | 1.305 / 1.636 / 1.996 |

| Case | Viewport CPU before | Viewport CPU after | Viewport GPU before | Viewport GPU after |
| --- | --- | --- | --- | --- |
| Willow/Studio | 0.313 / 0.374 / 0.929 | 0.328 / 0.541 / 5.000 | 0.061 / 0.094 / 0.504 | 0.061 / 0.133 / 0.384 |
| Wave/Pair | 0.171 / 0.331 / 0.422 | 0.186 / 0.289 / 0.361 | 0.121 / 0.135 / 0.222 | 0.121 / 0.130 / 0.137 |
| Look/Playground | 0.127 / 0.234 / 1.783 | 0.134 / 0.239 / 1.839 | 0.091 / 0.101 / 0.141 | 0.091 / 0.109 / 0.197 |
| Mole/Playground | 0.620 / 0.781 / 1.009 | 0.554 / 0.643 / 1.011 | 0.173 / 0.178 / 0.248 | 0.173 / 0.175 / 0.227 |
| Daisy/Studio | 0.311 / 0.387 / 0.520 | 0.302 / 0.432 / 0.627 | 0.075 / 0.107 / 0.124 | 0.075 / 0.082 / 0.151 |

## What the probes isolated

| Nested CPU timer | Before | After |
| --- | --- | --- |
| Edit, static toolbar refresh | 0.735 / 0.764 / 0.945 | 0.407 / 0.417 / 0.485 |
| Edit joint, refresh within drag | 0.912 / 0.983 / 1.075 | 0.000 / 0.000 / 0.000 |
| Edit 96 at 6.96×, contours | 11.070 / 14.257 / 15.528 | 2.730 / 3.008 / 3.219 |
| Edit 96 at 6.96×, profile meshes | 3.126 / 9.783 / 10.834 | 1.270 / 1.417 / 1.690 |
| Edit 96 at 6.96×, fill edges | 4.382 / 6.399 / 8.395 | 0.073 / 1.316 / 1.400 |
| Willow, parameter refresh | 0.049 / 0.060 / 0.106 | 0.051 / 0.082 / 0.133 |
| Willow, profile meshes | 1.292 / 1.520 / 9.009 | 1.051 / 1.781 / 9.166 |
| Daisy, parameter refresh | 0.056 / 0.069 / 0.090 | 0.057 / 0.086 / 0.122 |
| Daisy, contours | 12.331 / 12.968 / 13.567 | 3.835 / 4.596 / 6.700 |
| Daisy, fill edges | 3.422 / 3.633 / 3.810 | 2.151 / 2.443 / 3.289 |

A separate synchronous toolbar loop uses 20 warmups and 100 refresh calls with the joint tool active. The drag series includes the normal UI work. Neither one measures the deferred Inspector by itself. A separate layer-order trial on 17 Daisy drawings measured p95 hit testing of 0.628 → 0.172 ms and visible-art traversal of 0.249 → 0.076 ms.

Screen renderer draw calls at p95 changed 206 → 102 for the large zoomed edit and 40 → 40 for Daisy. Explicit triangle submissions changed 29092 → 13010 and 9276 → 13818 respectively. A native polygon draw hides its internal triangles. The indexed fill path makes them visible to the counter. This explains why the explicit count for Daisy rises even as CPU submission cost falls.

In an additional instrumented run, 29 Willow fills were triangulated during a node drag. At the median all 29 had identical local polygons to the preceding sample. For animated Daisy the median was zero matches out of twelve. Its p95 CPU triangulation cost was 5.222 ms. Keeping old connectivity based only on equal vertex counts or winding could corrupt a deformed contour. Runtime retains live triangulation. A separate Warp probe found 37 distinct inputs across 2,180 calls with no hits in the former one-entry cache.

## Repeated frame measurements

Willow's instrumented p95 increased from 4.935 to 5.896 ms while its median decreased from 4.265 to 3.342 ms. To check repeatability, a second series ran **without** the temporary probes inside the plugin. It used the same Window route, scenes, dimensions, warmups, frame count and root viewport timing. Each repetition started a fresh process for runtime and another for Edit. The order was `A B B A B A A B` with A as the reference and B as the revised plugin.

Each triplet below gives the median of the four runs' p50, p95 and max, in ms. The two ranges show the lowest and highest run p95. No samples were pooled or removed.

| Case | Frame before | Frame after | p95 range before | p95 range after |
| --- | --- | --- | --- | --- |
| 6 points, 1× | 19.340 / 37.032 / 41.744 | 13.351 / 15.180 / 17.367 | 36.515–37.434 | 14.977–15.247 |
| 6 points, 3.98× | 20.895 / 45.014 / 48.364 | 13.360 / 15.587 / 17.004 | 43.818–45.948 | 15.423–15.738 |
| 6 points, 6.96× | 21.966 / 50.401 / 54.824 | 13.160 / 15.867 / 18.011 | 40.195–50.920 | 15.717–16.060 |
| 96 points, 1× | 30.267 / 48.745 / 54.102 | 16.234 / 18.162 / 19.919 | 48.372–49.191 | 17.666–18.644 |
| 96 points, 3.98× | 37.927 / 56.054 / 61.039 | 14.032 / 16.373 / 18.557 | 52.873–56.475 | 16.184–16.846 |
| 96 points, 6.96× | 45.560 / 62.474 / 64.183 | 13.988 / 16.838 / 19.849 | 61.142–63.624 | 16.686–18.725 |
| Willow joint, 1× | 18.764 / 22.843 / 25.474 | 12.660 / 14.307 / 15.912 | 22.603–23.346 | 14.065–14.661 |
| Willow/Studio | 4.229 / 5.154 / 12.283 | 3.175 / 4.125 / 11.175 | 5.089–5.467 | 3.969–4.637 |
| Wave/Pair | 1.197 / 1.459 / 1.770 | 1.168 / 1.320 / 1.638 | 1.317–1.932 | 1.312–1.412 |
| Look/Playground | 1.747 / 2.370 / 3.170 | 1.681 / 2.076 / 2.734 | 2.253–2.662 | 2.048–2.155 |
| Mole/Playground | 1.205 / 1.454 / 1.835 | 1.191 / 1.484 / 2.028 | 1.372–1.686 | 1.246–2.006 |
| Daisy/Studio | 28.740 / 30.922 / 36.511 | 14.091 / 15.449 / 20.511 | 30.385–32.219 | 15.255–15.663 |

For Edit at 96 points and 6.96×, the p95 ranges were 61.142–63.624 ms and 16.686–18.725 ms. Willow had a lower p95 in every revised run. Wave had overlapping p95 ranges. Look had a lower p95 in every revised run. Mole had overlapping p95 ranges. Daisy had a lower p95 in every revised run. Four repetitions on this desktop are insufficient to establish small differences. The main cost saved in the zoomed Edit case was drawing and geometry.

## Integrated Tie stress case

The [Tie workflow](../tests/godot/tie_workflow_integrated_check.gd) creates the fixture by editing and saving a rigged, masked line. Both revisions read the same generated scene with six visible drawing layers, six contours, 25 stored anchors, a 317-point thread and a 604-point mask in the initial pose. The thread and its guide share a warp. A stripe follows the thread via a seam.

A local probe ran **Godot Standard 4.7.2** on the same GPU in 1920 × 1080 OpenGL, with the same window and VSync settings as above. It created a fresh instance per case. After 12 setup frames it drove either the shared parameter through ±100 or a bone through ±20° with a sine wave, one period per 120 samples. The positive half of the parameter wave changes Warp and Slide, and the negative half returns to the neutral response. Each series used fixed 60 Hz simulation, 40 warmups, then 120 measured frames. Input here measures the assignment, without pointer dispatch. Additional temporary wrappers timed the mask, intersections, Warp and heat functions. These nested costs overlap the other timers. Each revision ran once per case. This experiment is separate from the five-scene matrix.

| Tie | Phase | Before | After |
| --- | --- | --- | --- |
| Tie/parameter | Frame | 35.221 / 38.110 / 44.187 | 24.636 / 26.360 / 29.086 |
| Tie/parameter | Assignment | 0.002 / 0.003 / 0.004 | 0.002 / 0.004 / 0.033 |
| Tie/parameter | Art process | 6.485 / 6.880 / 9.720 | 2.015 / 2.136 / 2.570 |
| Tie/parameter | Geometry | 26.845 / 29.253 / 35.039 | 21.802 / 23.215 / 25.629 |
| Tie/parameter | Submit | 1.330 / 1.439 / 2.213 | 0.267 / 0.313 / 0.376 |
| Tie/parameter | Viewport CPU | 0.215 / 0.268 / 2.247 | 0.206 / 0.275 / 2.298 |
| Tie/parameter | Viewport GPU | 0.053 / 0.071 / 0.145 | 0.054 / 0.106 / 0.291 |
| Tie/parameter | Posed mask | 7.545 / 7.925 / 10.307 | 2.870 / 3.023 / 5.078 |
| Tie/parameter | AutoPatch cuts | 3.550 / 3.705 / 5.642 | 3.114 / 3.320 / 5.089 |
| Tie/parameter | Warp | 7.853 / 8.453 / 9.415 | 3.565 / 4.049 / 4.529 |
| Tie/parameter | Line expansion | 2.714 / 2.871 / 3.494 | 1.318 / 1.399 / 1.504 |
| Tie/bone | Frame | 43.692 / 49.622 / 72.163 | 29.496 / 31.641 / 39.065 |
| Tie/bone | Assignment | 0.006 / 0.010 / 0.011 | 0.005 / 0.009 / 0.020 |
| Tie/bone | Art process | 7.890 / 8.592 / 13.286 | 2.281 / 2.438 / 2.607 |
| Tie/bone | Geometry | 33.002 / 38.406 / 59.689 | 26.233 / 28.270 / 35.494 |
| Tie/bone | Submit | 1.859 / 2.252 / 3.325 | 0.303 / 0.352 / 0.441 |
| Tie/bone | Viewport CPU | 0.238 / 0.285 / 0.299 | 0.207 / 0.276 / 1.496 |
| Tie/bone | Viewport GPU | 0.103 / 0.107 / 0.116 | 0.056 / 0.080 / 0.081 |
| Tie/bone | Posed mask | 9.654 / 10.795 / 14.184 | 3.662 / 3.863 / 6.240 |
| Tie/bone | AutoPatch cuts | 4.249 / 5.195 / 10.272 | 3.697 / 4.516 / 6.496 |
| Tie/bone | Warp | 9.297 / 10.860 / 15.972 | 4.275 / 4.590 / 6.594 |
| Tie/bone | Line expansion | 2.905 / 3.184 / 4.762 | 1.418 / 1.498 / 1.919 |

The legacy `mask_cache` diagnostic was recomputing a full posed mask in `Art._process` while `Patch.prepare` sampled the active draw plan again. It now resolves on demand. A typed Warp pass reuses the crossing list, and a shifted line resolves each knot's falloff once before interpolating cuts. The skinning stage retains double-precision arc lengths for material coordinates. No new cache of moving marked paths is required.

All 24 sampled root images and geometry records matched in separate processes with timers off. A record included every visible contour, material marks, anchors and point IDs. The independent [AutoPatch reference](../tests/godot/perf_probe.gd) matched 101 poses and 200 near-boundary cases. Local comparisons with the original code matched 759,296 Warp points and binary marks in 1,960 calls, plus 79,360 heat weights and 1,280 expansions containing 329,934 marked points. See the [Warp junction](../tests/godot/warp_subdivision_check.gd), [heat map](../tests/godot/whole_path_check.gd) and [dependent mask](../tests/godot/contact_check.gd) regressions. Both moving Tie cases still exceed a 16.67 ms frame budget here. The detailed timing and comparison probes for Tie were kept outside the project.

## Independent timing checks

These processes use the original scene and no matrix timers. The Willow stress run uses normal time advancement and 40 warmups followed by 240 `frame_post_draw` intervals. Scale is 1.0, 0.8 and 0.5 for one, four and eight actors. At eight instances this is 384 stored contours with 1,616 anchors. The timings apply to the supplied layout.

| Willow instances | Frame before | Frame after |
| --- | --- | --- |
| 1 | 4.183 / 4.950 / 12.041 | 3.206 / 4.033 / 10.857 |
| 4 | 16.436 / 22.940 / 27.918 | 11.984 / 18.536 / 22.285 |
| 8 | 31.606 / 41.540 / 50.674 | 23.831 / 30.066 / 46.120 |

### Scaling the Willow workload

A second local probe used the same layout as `live_ink_runtime.gd`, this time with fixed 60 Hz simulation, 40 warmups and 240 measured intervals. It checked the independent players on each instance. It used the matrix timers inside the add-on. Keep these numbers separate from the ordinary wall-clock stress run above.

| Actors | Phase | Before | After |
| --- | --- | --- | --- |
| Willow/1 | Frame | 4.258 / 5.190 / 12.355 | 3.274 / 4.327 / 11.175 |
| Willow/1 | Geometry | 3.473 / 4.005 / 11.380 | 2.481 / 3.100 / 10.293 |
| Willow/1 | Submit | 0.103 / 0.127 / 0.267 | 0.097 / 0.138 / 0.777 |
| Willow/1 | Viewport CPU | 0.308 / 0.407 / 0.650 | 0.308 / 0.416 / 0.521 |
| Willow/1 | Viewport GPU | 0.061 / 0.132 / 0.261 | 0.061 / 0.129 / 0.345 |
| Willow/4 | Frame | 16.108 / 18.996 / 25.596 | 12.097 / 14.365 / 22.056 |
| Willow/4 | Geometry | 13.788 / 15.983 / 23.040 | 9.844 / 11.909 / 19.384 |
| Willow/4 | Submit | 0.422 / 0.500 / 0.694 | 0.390 / 0.444 / 0.769 |
| Willow/4 | Viewport CPU | 1.048 / 1.233 / 4.627 | 1.023 / 1.174 / 2.396 |
| Willow/4 | Viewport GPU | 0.235 / 0.237 / 0.591 | 0.235 / 0.237 / 0.529 |
| Willow/8 | Frame | 31.665 / 36.596 / 47.477 | 23.909 / 28.174 / 35.261 |
| Willow/8 | Geometry | 27.292 / 31.538 / 40.691 | 19.569 / 23.534 / 30.849 |
| Willow/8 | Submit | 0.862 / 1.002 / 1.459 | 0.804 / 0.943 / 1.237 |
| Willow/8 | Viewport CPU | 2.031 / 2.283 / 3.375 | 2.013 / 2.186 / 3.808 |
| Willow/8 | Viewport GPU | 0.825 / 0.830 / 0.847 | 0.635 / 0.829 / 0.840 |

A separate process with the probes off sampled four instants per layout. All 12 root images and selected Willow contours matched the corresponding reference digests. With eight players, geometry alone still took 23.534 ms at p95. Within it, profile construction cost 11.485 → 9.421 ms and contours 5.027 → 4.343 ms. Parameter refresh took 0.475 → 0.476 ms. Art draws at p95 were 8 → 8 across the 384 stored contours. The revised frame median of 23.909 ms exceeds a 16.67 ms budget. This scene remains CPU-bound on this machine. A future throughput test should isolate simultaneous stroke and deformation updates, keep all controllers independent and check image parity.

### Direct Control and small Window drags

The older [direct-Control benchmark](../tests/godot/butler_input_bench.gd) calls `canvas._gui_input` and `zoom_at`. It runs **100 iterations with 20 discarded, 80 measured**. Its total includes waiting for a process frame and a forced draw. The earlier **77.42 ms** number in the [historical record](windows-acceptance.md) uses that method and a different revision. It cannot be converted into game FPS. The following measurements were repeated on both ends of this comparison.

| Direct route | Total before | Total after | Input p95 | Forced draw p95 |
| --- | --- | --- | --- | --- |
| 6 points, 1× | 22.751 / 39.349 / 42.594 | 15.453 / 18.204 / 23.281 | 0.176 → 0.185 | 2.329 → 2.579 |
| 6 points, 3.98× | 22.744 / 46.678 / 47.297 | 14.865 / 17.167 / 18.157 | 0.147 → 0.191 | 1.822 → 2.098 |
| 6 points, 6.96× | 24.231 / 53.324 / 54.850 | 14.714 / 17.966 / 24.154 | 0.164 → 0.161 | 1.950 → 1.795 |
| 96 points, 1× | 32.959 / 52.427 / 55.083 | 18.930 / 21.704 / 23.440 | 0.164 → 0.194 | 2.499 → 2.563 |
| 96 points, 3.98× | 40.079 / 56.887 / 58.469 | 15.947 / 18.164 / 20.237 | 0.152 → 0.169 | 1.961 → 1.993 |
| 96 points, 6.96× | 46.381 / 64.815 / 71.444 | 15.683 / 19.142 / 28.281 | 0.154 → 0.177 | 1.815 → 1.867 |

[Simple and Travel](../tests/godot/c03_travel_bench.gd) use Window mouse events, 40 warmups and 240 samples at 1×. Simple draws one path with no effects on a 1254 × 740 canvas. Travel draws two paths with a slide at 1254 × 616. Each drew 240/240 times. Their geometry phase includes the visible-art traversal and command issuance. The overlay phase includes guides and handles. Use these series only for within-case comparisons.

| Window drag | Before | After |
| --- | --- | --- |
| Simple GUI input | 0.156 / 0.219 / 0.374 | 0.157 / 0.264 / 0.417 |
| Simple geometry | 0.293 / 0.324 / 0.410 | 0.334 / 0.402 / 0.553 |
| Simple overlay | 0.756 / 0.828 / 0.962 | 0.770 / 0.882 / 1.159 |
| Simple full frame | 3.597 / 5.063 / 11.948 | 3.258 / 4.221 / 5.357 |
| Travel GUI input | 0.303 / 0.401 / 0.507 | 0.308 / 0.424 / 0.661 |
| Travel geometry | 0.735 / 0.802 / 1.179 | 0.540 / 0.612 / 0.875 |
| Travel overlay | 0.408 / 0.469 / 0.580 | 0.410 / 0.488 / 0.689 |
| Travel full frame | 3.748 / 5.100 / 6.724 | 3.569 / 4.708 / 5.922 |

Maximum pointer error on Travel was 0.0001364787604 → 0.0001364787604 world units. The small scenes are sensitive to UI scheduling. Treat small changes, particularly isolated peaks, as inconclusive without repeated trials.

## GDScript and a possible compiled kernel

The measured work worth isolating was the one-pixel exterior fringe. A local experiment replayed 14 calls from one warmed Daisy frame, 4,616 input points and 9,226 triangles. It used the same vertices, normals, winding, color and index order. Three series each used 80 warmups and 180 measured batches. The standalone C# console process used optimized .NET 8.0.31, tiered compilation disabled, and the GodotSharp 4.7.2 Vector2 and Color types. The emitted vertices, colors and indices matched exactly for this input.

| CPU per batch | Trial 1 | Trial 2 | Trial 3 |
| --- | --- | --- | --- |
| Godot GDScript | 2.031 / 2.447 / 3.867 | 2.035 / 2.111 / 2.486 | 2.030 / 2.574 / 4.058 |
| Standalone C# | 0.086 / 0.111 / 0.179 | 0.086 / 0.101 / 0.138 | 0.086 / 0.101 / 0.128 |

The managed loop allocated 370,968 bytes per batch. This experiment excluded engine interop, packed-array conversion, draw calls, lifetime management, deployment and full-frame behavior. Even eliminating the entire GDScript cost could save only about 2 ms at the median of this Daisy batch. The particular fill-fringe path was absent from the moving Willow runtime drawing. No C++ build or integrated C# extension was measured. A future optional GDExtension trial could pass many packed paths at once and compare whole-frame costs, memory and pixels. The shipped code stays in GDScript.

Other isolated checks matched 1,320 fringe cases and 254 varied stroke cases with 45,574 triangles. On one 96-anchor profile at 6.96×, 1,084 sampled input points and 2,193 emitted triangles, the GDScript stroke builder took 12.400 / 13.279 / 13.940 ms before and 9.387 / 10.377 / 10.597 ms after the sample and fold changes. The runs alternated implementations with 25 warmups and 120 samples. This is a mesh construction cost on a variable stroke. The large Edit drag above has a plain stroke. The isolated development probes and C# source were kept outside the project.

## Local acceptance and remaining limits

These are separate runs of [the manifest](../tools/RunChecks.ps1) via [the Python runner](../tools/run_checks.py). They overlap. Each includes import and the Python bridge suite. PASS counts the logged markers. The bridge's ten unittest cases are reported separately.

| Run | Suites | PASS | SKIP | Failed suites | Logged warnings |
| --- | --- | --- | --- | --- | --- |
| Standard, complete headless EN | 194 | 986 | 0 | 0 | 0 |
| Standard, complete headless RU | 194 | 986 | 0 | 0 | 0 |
| Mono, Windows and OpenGL EN | 83 | 600 | 0 | 0 | 0 |
| Mono, Windows and launch RU | 15 | 77 | 0 | 0 | 0 |
| Standard, Windows and launch EN | 22 | 136 | 0 | 0 | 0 |

<details>
<summary>Exact graphical selections</summary>

The Windows runs reused one isolated project and refreshed its sources between groups. Each complete headless run used a fresh import. For equivalent graphical selections in a clean directory, replace the executable names below and supply a new output directory per invocation. Use `--position=-4000,0` for the window placement on this machine.

```sh
python -B tools/run_checks.py --godot godot-mono --gpu --language en --out ../gpu-en --filter "^(WindowGestures|WindowManual|WindowBone|WindowShared|LayerStack|CommonTools|MotionExit|RenderSegmentCache|WarpSubdivision|LineStyle|CurveUX|WindowArtistRuntime|ShippedAssets|Native2DIsolation|CanvasNavigation|DrawingPrefs|Edit10Rig|Edit11Curves|Edit12Deform|SeamSurfaceRuntime|Edit15Runtime|Edit16Runtime|C01|C02|C03Runtime|Q02Reopen|Q02Runtime|Q05Reopen|Q05Runtime|Q09Actors|Q09Pair|SharedRuntime|MeshRuntime|MeshAnchorRuntime|BezierWarpRuntime|ButlerPoseEffects|WarpLinksB2|SurfaceXYFillRuntime|LayerRigRuntime|LiveReopen|Willow|PlayWillow|PlayWave|LineGPU|AffineGPU|GradientGPU|LayerOpacityGPU|QualityGPU|LayerOrderGPU|ButlerClipGPU|WholePathRuntime|PoseCorrectionReopen|PoseCorrectionRuntime|LookRuntime|ParameterRangesRuntime|Edit19Activation|Edit20Palette)$"
python -B tools/run_checks.py --godot godot-mono --gpu --language ru --out ../gpu-ru --filter "^(Native2DIsolation|PlayWillow|PlayWave|WindowGestures|WindowManual|WindowBone|WindowShared|WindowArtistRuntime|LayerStack|CommonTools|MotionExit)$"
python -B tools/run_checks.py --godot godot-standard --gpu --language en --out ../gpu-standard --filter "^(ShippedAssets|Native2DIsolation|PlayWillow|PlayWave|WindowGestures|WindowManual|WindowBone|WindowShared|WindowArtistRuntime|LayerStack|CommonTools|MotionExit|LineGPU|QualityGPU|LayerOpacityGPU|CanvasNavigation|WarpSubdivision|RenderSegmentCache)$"
```

</details>

### What was exercised

- [Window gestures](../tests/godot/window_gesture_check.gd) used `Input.parse_input_event` in a Windows editor. A point with two handles was held while the wheel went up and down, then released. One Ctrl+Z restored every point and both handles. Redo restored the edited curve. A second drag cancelled by Esc kept the old history version and redo branch. The tests also used multiple anchors, modifier keys, tool changes, focus loss and document replacement.
- [Native 2D](../tests/godot/native_2d_isolation_check.gd) received the wheel and middle drag with zero or one selected node. The same view reached Edit. Switching screens preserved the native selection, document and history. Tests also covered nonadjacent layers, tool categories and cancellation or save during native slider edits.
- [Artist session](../tests/godot/window_artist_check.gd) started in Workshop. The editor created four drawings, bound a chain, moved a Warp control while zooming, edited a two-bone mesh, cancelled and committed a seam, painted an AutoPatch, dragged a soft stroke and assigned a Warp motor. The graphical run saved with Ctrl+S. Headless used the save API without a thumbnail. A second editor process reopened the file. The save comparison required exact IDs, mesh connectivity and bone order. Point positions and both handles had a tolerance below 0.001 scene units. [Two runtime instances](../tests/godot/window_artist_runtime.gd) resolved their own effects. Stopping one left the other advancing. The reference runtime also loaded this new scene and passed the two-instance and independent-stop checks on Standard.
- [Play shortcuts](../tests/godot/play_shortcuts_check.gd) sent keys through the editor Window. F5 ran the configured Mole scene from Edit. F6 ran Willow from native 2D and Wave from Edit. A temporary observer in the disposable project verified the launched scene, separate child PID, actor state and rendered 960 × 640 output. F8 stopped each run. The normal project has no observer.
- Standard also started with the shipped `tests/.gdignore` restored, no test arguments and the original project settings. Verbose launch logs confirmed that Willow opened in the headless editor and that the ordinary OpenGL game entry points loaded Mole, Willow and Wave. No development harness, test observer or profiling script was loaded in those starts.
- [Shipped assets](../tests/godot/shipped_assets.gd) loaded all 47 tracked scenes (37 public, ten test fixtures) and five resources. Both versions matched on per-scene digests of the checked names, types, IDs, anchors, handles, transforms and style fields. The pass included 753 shapes, 5,143 anchors and 1,776 authored point IDs. Legacy points may receive new IDs in memory. Those generated IDs were excluded from cross-version comparisons. No source scene or resource was rewritten.
- Separate Standard runs pointed only the child processes at a missing Inkscape executable. The SVG raster fallback passed four checks in each language, including the PNG alternative message.
- Four additional runs with editor plugins disabled passed 12 checks across Willow, Look, Wave and the game controller. The results include independent playback and soft motion, action loops, manual takeover and stopping.
- In separate uninstrumented processes, all **84 runtime image and geometry pairs** and **42 cropped Edit canvas images** matched the reference on the same GPU. This includes wheel steps and cancellation. The [line GPU test](../tests/godot/line_style_gpu.gd) matched 48 comparisons including both transform signs at four scales. A different [adapter vs native viewport comparison](../tests/godot/render_quality_gpu_check.gd) saw four pixels differ by one 8-bit channel step at 300%, with zero differences at 100% and 800%. The [clipped vs complete stroke](../tests/godot/butler_clip_gpu.gd) differed by one step in 293 channels in one case and was identical in two. Both small differences were present with exactly the same counts in the original GPU tests on the reference.

### Limits

The Windows events were generated by tests in running Godot windows. No human artist session, physical pen pressure, OS-level pointer capture across monitors, other DPI settings or other GPU drivers were verified. Scene digests cover the fields listed above. They do not prove compatibility for every external project or every legacy resource. Performance can change with the scene, hardware and camera.

The [headless workflow](../.github/workflows/headless.yml) passed local `actionlint` 1.7.12. The layout check and 11 Python runner tests passed locally. The two complete runs used Godot Standard on Windows. The portable Windows archive matched the [published release digest](https://github.com/godotengine/godot/releases/expanded_assets/4.7.2-stable). GitHub-hosted Ubuntu, downloading the Standard build in CI, workflow permissions and job duration remain unverified. No workflow was dispatched.
