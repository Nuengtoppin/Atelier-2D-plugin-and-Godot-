# Install Atelier 2D

**Requirements** · Godot 4.7.2 and the included GDScript add-on. You can install and run it without Python, Git or a build step.

Use a copy of your project. Tested on Windows 11 with Godot 4.7.2 Standard and .NET. Choose Standard if you only need GDScript. The .NET editor needs its own .NET SDK.

1. Extract the plugin ZIP outside the project. Copy the full `addons/atelier` folder into the project alongside `project.godot`. The plugin file should be at `res://addons/atelier/plugin.cfg`. Preserve its `runtime` folder.
2. Open the project. Under **Project → Project Settings → Plugins**, enable **Atelier 2D**.
3. Create and save a scene with a Node2D root. Open **Edit**. Use the arrow beside **Bones** on the left to choose **Create Figure with skeleton**. Choose **Drawing → Pen**, place three points and click the first one to close the path. In the Beta 2 ZIP these tools are under **Rig** and **Draw**.
4. Choose English or Russian through Godot’s editor language setting. Restart when prompted. Other editor languages use English.

For an upgrade, back up your project first. Close the editor and replace the old add-on folder as a unit. Keep your artwork outside that folder. Existing scenes may still depend on runtime scripts even when you disable the editor plugin.

[Artist guide and test scenes](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/tree/v0.26.0-beta.2/docs)
