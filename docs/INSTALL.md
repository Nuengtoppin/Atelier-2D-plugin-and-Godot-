# Install Atelier 2D

**Requirements** · Godot 4.7.2 and the included GDScript add-on. You can install and run it without Python, Git or a build step.

Use a copy of your project. Tested on Windows 11 with Godot 4.7.2 Standard and .NET. Choose Standard if you only need GDScript. The .NET editor needs its own .NET SDK.

1. Extract the plugin ZIP outside the project. Copy the full `addons/atelier` folder into the project alongside `project.godot`. The plugin file should be at `res://addons/atelier/plugin.cfg`. Preserve its `runtime` folder.
2. Open the project. Under **Project → Project Settings → Plugins**, enable **Atelier 2D**.
3. Create and save a scene with a Node2D root. Open **Edit**. In **Layers**, click **+ Figure** to make an independent artwork group. Choose **Drawing → Line** and drag from start to finish for a straight stroke. Use **Pen** to place and drag Bézier anchors; click the first anchor to close the path.
4. Choose English or Russian through Godot’s editor language setting. Restart when prompted. Other editor languages use English.

For an upgrade, back up your project first. Close the editor and replace the old add-on folder as a unit. Keep your artwork outside that folder. Existing scenes may still depend on runtime scripts even when you disable the editor plugin.

[Artist guide and test scenes](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/tree/main/docs)
