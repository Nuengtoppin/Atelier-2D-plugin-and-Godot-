# What belongs in Atelier

[Overview](../README.md) · [Test cases](beta-tests.md) · [Known limits](limitations.md)

The scene is the document. The most useful work in Atelier happens where a vector artist needs to manipulate a curve while a rig is deforming it. Generic property playback and repeated property panels are the first places to simplify.

| Area | Current beta | Recommended boundary |
| --- | --- | --- |
| Drawing | Editable curves, point IDs and handles, layer picking and pose corrections | Keep these in Atelier. Use Godot’s 2D screen to check the full scene and draw order. |
| Rig | Native Skeleton2D and Bone2D plus curve binding, FK preview and weights | Keep native transforms, bone hierarchy and rest positions. Keep the mapping from bones to individual art points in Atelier. |
| Deformation | Warp cages, seams, point constraints, temperature maps and corrective keys | Keep the geometric solver and the artist controls together. |
| Ordinary animation | The motion controller evaluates transforms, visibility, color, events and audio | Prototype export of a single transform track to [Animation](https://docs.godotengine.org/en/4.7/classes/class_animation.html) and [AnimationPlayer](https://docs.godotengine.org/en/4.7/classes/class_animationplayer.html). Compare results before retiring the old path. |
| Actions | The actor exposes parameters and actions such as `tilt` and `blink` | Keep the actor API. Let the game use [AnimationTree](https://docs.godotengine.org/en/4.7/classes/class_animationtree.html) for state transitions when it needs them. Preserve drawing exposures and shape keys in the artist timeline. |
| Editor | Selection, contextual Inspector controls, history, Layers and Library | Keep point editing and link diagnostics. Consolidate duplicate numeric controls in Inspector. Leave general file browsing to FileSystem and committed undo to EditorUndoRedoManager. |
| Files | PackedScene, script resources and dictionaries for motion data | Keep scenes as the shareable unit. Introduce typed resources for clip data incrementally, with round-trip tests for existing files. |

## A useful first comparison

Take the rotation track of `Rig/Наклон` in Studio. Run a second copy with a native track. Compare the angle before the first key, at frame 13, between keys, across the loop boundary and after stop. Change its alpha and position externally during playback. The angle owner must leave those components intact. Repeat after a rename, undo, save and reopen. Only one player should write a given component at a time.

## Compatibility note

Atelier motion targets are relative to the Figure. The Godot scene dock interprets a serialized NodePath on the controller relative to the controller itself. This beta reads older channel paths into Figure-relative strings, keeps the original resources intact and updates the logical targets on rename. Moving a node to another parent still needs a separate check.
