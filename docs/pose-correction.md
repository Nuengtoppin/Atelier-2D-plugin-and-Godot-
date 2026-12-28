# Correct a combination of parameters

Use **Parameters → Correct current pose** in Edit when the individual keys are fine but their combination pinches a contour. The same command is in **Draw → Nodes** in the drop-down that starts at **Base**. The Russian label is **Поправка текущей позы**.

## Try it on Look

1. Open a practice copy of `examples/Look/Studio.tscn`. Exit Motion preview and select the **RightPupil** drawing.
2. Open **Correct current pose**. In the Nodes bar choose **Head X** and enter **12.375**, then **Gaze X** and enter **0.7**. The neutral value of Gaze X is **0.4**. Pinned XY cards also work.
3. Zoom in. Drag the rightmost node or a Bézier handle. Release to record one undoable edit. Esc during a drag discards that gesture. Subsequent edits at the same combination update its saved correction.
4. Choose **Gaze X** again. At **0.55**, a single correction at full reach contributes half its displacement. At **0.4**, it contributes zero. The ordinary Head and Gaze keys still move the drawing.
5. Use **Poses** to recall the saved values. **Remove correction** deletes that one entry on the selected contour. Ctrl+Z reverses the action. **Done** returns to base nodes and leaves the driver values in place. Reset the sliders before saving if you want to open at rest.
6. Save the Studio scene. An actor using that scene with the updated runtime evaluates the corrections from its existing parameters. No extra animation track or resampled clip is required. Refresh any older exported runtime together with the scene.

## What the controls mean

- The path picker chooses the contour. A drawing with several paths stores each one's corrections separately.
- At least two enabled shape drivers on that path must be away from neutral. The capture records the other enabled keyed axes of the same path at their current values too. Drivers on unrelated paths have no effect.
- **Reach** controls the distance to either side of the captured value. At 100% the correction fades to zero by the next original key or neutral. If there is no further key on a side, the opposite distance is reused. A setting of 50% halves each distance. The amplitude at the centre stays unchanged.
- The percentage next to the pose number shows the current combined influence. Several nearby poses blend smoothly. Recalling a centre produces the recorded correction there, including its handles.
- The correction bar shows bone angles relative to rest and restricts fresh input to the keyed span of the chosen path. It preserves any existing outside angle until you bring it back. Ordinary FK and the one-driver key editor retain their existing ranges.

## Data and limits

Each entry in the drawing's `pose_corrections` stores stable driver IDs, artist values and left/right distances, plus local point and tangent offsets by point ID. Weights use a product of smooth falloffs along the axes. For overlapping samples, weights are normalised with a zero-offset background. A new sample includes the displayed residual at that location before adding the drag. This keeps the preview and mouse release aligned.

The recording leaves the base document, ordinary shape keys, XY corner keys and motion clips intact. Offsets join the mixed contour before contact constraints. The editor protects neutral and single-driver poses, active previews, driven contours, active masks, dynamic paths, surfaces and controlled seams. Use **In pose · Key** for a single source. The tool does not infer a collision, friction, contact timing or automatic return from geometry.

A missing or ambiguous driver disables the affected sample. Restore the original ID or explicitly remove the unavailable correction from **Poses**. The editor guards range remapping and topology operations on segments touched by a saved correction. Inserting a point on unrelated segments is allowed; topology replacement and subdivision/removal of affected segments is refused instead of distorting a saved pose. Reach records the neighbouring distances when the sample is created. If you change the spacing of ordinary keys later, review the affected poses.
