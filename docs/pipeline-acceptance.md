# Artist pipeline acceptance

This is a test plan for the integrated build. A green component suite alone does
not establish that an artist can complete the following steps.

## Prepare a disposable project

Record the tested commit, Godot version, locale and source file checksum.
Use a fresh project copy with Atelier enabled. Use a simple two-part paper fan
with a stationary handle and a moving blade. Keep one editable SVG version
and draw a second version from scratch in Edit. Repeat the path below for
both versions, retaining the same document throughout each run.

## Follow one object across the editor and game

1. Use [File > Open File](open-artwork.md) for the SVG. For the drawn version
   start in an empty scene. Add a contrasting mark to the blade with the drawing
   tools. Verify layer order and visibility, edit a point, undo and redo. Save
   the scene, close it and reopen it. Check the mark, bounds and editable layers.
2. Place the pivot at the handle tip. Bind the blade and mark to the moving
   part. Preview a rotation. The handle stays still, the mark follows the
   blade, and resetting the pose returns both to their original positions.
3. Drive the motion with one named parameter. Check minimum, midpoint and
   maximum in the dock and pinned control. Verify that one drag creates one
   undo step. Record two time keys and compare the midpoint with the slider.
   Preview and stop the motor. Save and reopen. Check bindings, keys and base
   pose with no transient preview baked into the document.
4. Save the reusable game resource through the integrated authoring UI.
   In the disposable project, instance it twice in a host scene and set that
   scene as the project main scene. F5 runs the configured main scene even
   when a different tab is active. Keep the repository main scene unchanged.
5. In a new runtime process load the saved resource from disk. Exercise the
   exposed control on one instance using the existing game API. Compare
   transforms at all three values with the editor results. Verify the second
   instance stays unchanged, an unknown control fails safely, and releasing
   the override restores playback. Restart and check the saved defaults.
6. Reopen the authoring scene, change the mark and save again. Verify the
   game receives the revision without losing the control or rig. Confirm the
   original SVG checksum and unrelated scenes are unchanged.

## Evidence and release decision

- Run `python -B tools/check_layout.py` and `./tools/RunChecks.ps1 -Godot <console-exe>`
  from the integrated checkout. Retain the disposable project's
  `tests/proof/qa07/Summary.json`, individual logs and Python result.
  Investigate every unexpected skip, warning, error or failed assertion.
- Add a headless editor-to-runtime regression for both paths once the
  interfaces land. Capture the saved scene paths, control IDs, expected and
  actual transforms, and any failing step. Do not substitute a prebuilt demo
  scene for the object authored in the test.
- After arranging screen access, repeat in the visible editor in Russian and
  English. Check clipping, selection, pointer input, visual alignment, actual
  F5 launch and interaction. Record manual results separately. Headless runs
  cannot establish these visual and input checks.
