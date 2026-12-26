# Artist pipeline acceptance

Use [Daisy](../examples/Daisy/README.md) as the common fixture. Record the commit,
Godot version, locale and disposable project paths. Keep the main scene of the
source checkout unchanged.

## Automated checks

Run these commands from the integration checkout with Godot 4.7.2.

```powershell
python -B tools/check_layout.py
./tools/RunChecks.ps1 -Godot $env:GODOT
./tools/CheckDaisy.ps1 -Godot $env:GODOT
```

Set `GODOT` to the Godot console executable. Both scripts print the location
of their disposable project. Keep the first project's `tests/proof/qa07/Summary.json`
and Python log, plus the second project's stage logs.

1. The general suite covers drawing, file import, layer selection and movement,
   Undo/Redo, rigging, shared parameters, timeline, motors and runtime controls.
   Record any unexpected skip, warning, error or failed assertion.
2. CheckDaisy starts from an empty Figure with a Skeleton2D. Insert
   `samples/daisy.svg` from the library. Bind Face and Crown, undo and redo
   the binding, paint Stalk weights, author Smile and a shared petal Warp.
   Save Studio and build Actor once with nod, smile and bloom.
3. Reopen Studio, launch Playground as the main scene and check simultaneous
   actions, stem continuity, rigid alignment and return to rest.
4. Launch Pair as the main scene. Check the left smile and stationary right
   mouth at 0, 0.5, 1, 1.5 and 2 seconds. In Edit drag the middle anchor
   of the existing Smile key five units down, reset the slider and save Studio.
   Reopen Studio and rerun Pair in a new process. Require 11 then 16 units
   at peak, the same public name and unchanged Actor and Pair files.

## Manual acceptance after screen coordination

- In a fresh copy follow the [Daisy steps](../examples/Daisy/README.md) in
  Russian and English. Inspect canvas selection, layer scrolling, Ctrl/Shift,
  native Tree buttons, clipping, Undo/Redo and the actual Ctrl+S and F5 keys.
- Separately draw a simple flower from scratch in Edit, move its petals into
  a group and verify stacking and visibility after reopening. Repeat the
  rig, named control, save and two-instance checks on this new drawing.
- Record screenshots, language, steps and observed result for failures.
  Headless input and direct main-scene launches leave these manual checks open.
