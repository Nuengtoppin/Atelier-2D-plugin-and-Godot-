# Atelier 2D for Godot

**[Public beta · v0.26.0-beta.1](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/releases/tag/v0.26.0-beta.1)** · Godot 4.7.2 · English / Русский · [MIT](LICENSE)

Draw Bézier curves, rig them with bones and refine the outline while the character is posed. Atelier adds an **Edit** workspace to Godot, with a frame-by-frame timeline and actions you can trigger from GDScript.

| Try the beta with sample scenes | Use Atelier in your own project |
| --- | --- |
| **[↓ Download test project · ZIP](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/releases/download/v0.26.0-beta.1/Atelier2D-0.26.0-beta.1-test-project.zip)** | **[↓ Download plugin only · ZIP](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/releases/download/v0.26.0-beta.1/Atelier2D-0.26.0-beta.1-plugin.zip)** |
| Extract the ZIP, import `project.godot` and open a test scene. The plugin is enabled. | Copy `addons/atelier` into a **copy** of your project. Enable **Atelier 2D** in **Project Settings → Plugins**. |

**[Browse the beta source](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/tree/v0.26.0-beta.1)**. The **Code → Download ZIP** menu on `main` still gives you Preview 07.

[Release notes](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/releases/tag/v0.26.0-beta.1) · [Artist guide](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/blob/v0.26.0-beta.1/docs/README.md) · [Tools and shortcuts](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/blob/v0.26.0-beta.1/docs/tools.md) · [SHA-256 checksums](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/releases/download/v0.26.0-beta.1/SHA256SUMS.txt) · [Русский](#русский)

## What you can do in Edit

- **Draw** — create layered vector artwork, edit anchors and handles, and import supported SVG paths as editable curves.
- **Rig** — build bone chains with Godot’s `Skeleton2D` and `Bone2D`, bind artwork and preview a bend before applying it.
- **Deform** — paint weights, bend several layers with a shared Warp grid and use seams to keep contours together.
- **Motion** — correct a shape at one pose, swap drawings on the timeline and play actions such as `blink` in a game.

## Two beta test scenes

| [Tie · rigging and deformation](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/blob/v0.26.0-beta.1/docs/beta-tests.md#tie--rig-and-deformation) | [Mole · frames and game actions](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/blob/v0.26.0-beta.1/docs/beta-tests.md#mole--frames-and-game-actions) |
| --- | --- |
| [![Tie with a two-bone rig in Edit](https://raw.githubusercontent.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/v0.26.0-beta.1/docs/screenshots/beta-tie.png)](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/blob/v0.26.0-beta.1/docs/screenshots/beta-tie.png) | [![Mole on frame 13 with seven timeline tracks](https://raw.githubusercontent.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/v0.26.0-beta.1/docs/screenshots/beta-mole.png)](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/blob/v0.26.0-beta.1/docs/screenshots/beta-mole.png) |
| `proof/TieIntegrated_Run_7590384.tscn` | `AnimateDemo/Studio.tscn` |
| In **Rig**, preview a 15° bend on `Bone_2`. Reset the pose, then move the center of the Warp grid. Watch how the stripe follows the fabric. | Select `Знак`, open **Motion → Time clips** and compare frames **13** and **19**. Press **F5** to try two independently controlled instances. |

For a closer look at editing in a pose, [adjust the sleeve at 20°](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/blob/v0.26.0-beta.1/docs/beta-tests.md#sleeve--correct-one-pose) and compare the neighboring poses.

## Before you test

Tested on **Windows 11 with Godot 4.7.2 .NET** and the Compatibility renderer. The plugin uses GDScript. The interface follows Godot’s editor language. Russian and English are supported, with English as the fallback. Scene and track names keep their original spelling.

Use **Save Scene As…** before editing a sample. The Tie stripe can fall back to its original shape if a stitch fails. In Studio, eye variants may overlap until you select a frame. SVG import is partial and Animate import is experimental.

[Known issues and workarounds](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/blob/v0.26.0-beta.1/docs/limitations.md) · [Report a bug](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/issues/new)

## Русский

**[Публичная бета v0.26.0-beta.1](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/releases/tag/v0.26.0-beta.1)** добавляет в Godot рабочий экран **Edit** для рисования, риггинга, правки кривых в позе и покадровой анимации. Язык интерфейса берётся из настроек редактора.

[Скачать проект со стендами](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/releases/download/v0.26.0-beta.1/Atelier2D-0.26.0-beta.1-test-project.zip) · [Скачать только плагин](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/releases/download/v0.26.0-beta.1/Atelier2D-0.26.0-beta.1-plugin.zip)

Для первой пробы распакуйте проект и импортируйте `project.godot`. На галстуке проверьте сгиб и деформацию, а на кроте сравните кадры **13** и **19**. **F5** запускает игровую сцену с двумя кротами. Работайте с копиями сцен.

<details>
<summary>Preview 07 · earlier version on main</summary>

The files on `main` belong to the earlier development preview. Its [getting started guide](START_HERE_07.md), [artist workspace](ARTIST_WORKSPACE_07.md), [selection tools](CHOICE_07.md), [effects](EFFECTS_07.md), [sleeve template](SLEEVE_TEMPLATE_07.md), [portable runtime](PORTABLE_07.md) and [release notes](RELEASE_NOTES_07.md) apply to that version.

</details>
