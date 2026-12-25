# Install Atelier 2D

Use a copy of your project. The tested editor is Godot 4.7.2 .NET on Windows 11.

1. Extract the plugin ZIP outside the project. Copy the full `addons/atelier` folder into the project alongside `project.godot`. The plugin file should be at `res://addons/atelier/plugin.cfg`. Preserve its `runtime` folder.
2. Open the project. Under **Project → Project Settings → Plugins**, enable **Atelier 2D**.
3. Create and save a scene with a Node2D root. Open **Edit → Rig → Create Figure with skeleton**. Switch to **Draw → Shape +**, place three points and press **Enter**.
4. Choose English or Russian through Godot’s editor language setting. Restart when prompted. Other editor languages use English.

For an upgrade, back up your project first. Close the editor and replace the old add-on folder as a unit. Keep your artwork outside that folder. Existing scenes may still depend on runtime scripts even when you disable the editor plugin.

[Artist guide and test scenes](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/tree/v0.26.0-beta.1/docs)
