# Atelier 06: rendering and mask cost

This update is deliberately limited to performance, not new geometry. All measurements used the existing neutral 05 integrated Tie fixture (three composed drawings, with authored skin, Warp, sliding seam, interval seam and AutoPatch). Godot 4.7.2 console, headless CPU timings; not a GPU FPS claim.

## What changed

- The selection overlay obtains the same local fill polygons/stroke runs that the editor CanvasItem already sent to the renderer. It no longer re-tessellates and re-clips the selected drawing on every overlay paint. Transform and zoom are applied live. The current visible selection and scope are still filtered normally. A completed Art redraw replaces all recorded geometry and coalesces a deferred overlay repaint. Before the first actual draw, the old fresh calculation is the fallback. Actual click and lasso hit-testing still use fresh geometry (including cuts), never the presentation cache. The cached paths are transient and restricted to editor draw; no new persisted data.
- AutoPatch makes a one-axis 32-bin index over the **current** mask edges. A conservative bounding box (including the existing 0.001 distance tolerance) filters out impossible candidates. Existing intersections, closest point tests, midpoint inside test, material marks, brush intervals, sort order and output pieces/runs are unchanged. Index is rebuilt for the current mask, so changes to shape, transform, pose or AutoPatch require no extra invalidation.

## CPU timings

100 iterations per mode, exact same composed fixture. Idle overlay baseline 70.8ms, moving 69.1ms for three drawings. After, visible-path conversion 0.017ms idle / 0.019ms moving. Moving render geometry with a no-op sink 69.5ms before AutoPatch indexing / 31.6ms after. Fresh hit geometry 31.7ms after, so click computation still costs actual geometry. Actual mask cut 322 stroke points against 606 mask points: 27.9ms with only preliminary AABB rejection, 3.9ms after spatial bins. Normal runtime cost for three Art process calls remained approximately 1.5ms idle / 5.4ms while moving; separate guide path 1.3ms; source refresh 0.08–0.10ms. The latter was not changed because its current cost on this tie is small and immediate duplicate-ID handling must remain correct. Real editor FPS depends on other tools, GPU, and scene; these are method timings, not screen measurements.

## Repeat the proof

Run the integrated editor workflow first to generate `proof/TieIntegratedParity.bin` and its saved test scene. Then:

```
Godot --headless --path . --script res://perf_probe.gd --quit-after 320
```

The probe compares actual output fill/stroke arrays recorded by the renderer with the existing fresh picker on 101 sampled Tie poses, and compares the optimized mask output dictionary exactly with the unmodified reference algorithm, plus 200 deterministic near-boundary synthetic paths. It uses a no-op canvas sink to isolate CPU geometry; there is no visible mouse or GPU benchmark. Existing editor workflow tests still exercise the actual tools. The independent curve/silhouette additions in 06 need the same integrated check after merging.
## Second pass: interval seam validation

The Stripe shape alone still consumed about 12–13ms in the composed tie. Interval seams validated the source and result by checking every pair of nonadjacent edges. The same conservative edge bins now narrow those exact intersection and endpoint-distance checks, and monotonic arc interval lookup is binary instead of repeated linear scans. No seam rule has changed. A separate probe `perf_seams_check.gd` compares old and new validity on 82 actual composed closed contours (41 signed poses × source and result), then checks 300 deterministic crossing/near-boundary/degenerate/simple paths and exact arc samples. Validity averaged 6.90ms old / 0.91ms new; Stripe fresh geometry 12.3→5.7ms. Three moving-render geometry calls averaged 24.97ms after both changes. The editor overlay path conversion stayed 0.017ms. A separate experiment caching Curve2D rest tessellation by control points gave no robust gain and was dropped. Guide polling, Warp projection and actual hit testing remain fresh to avoid stale deformation/translation.

```
Godot --headless --path . --script res://perf_seams_check.gd --quit-after 320
```
