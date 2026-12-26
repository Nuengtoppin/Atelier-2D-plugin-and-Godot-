# Editing imported SVG artwork

Choose **Atelier Layers → + → Add File…** and select an SVG. Normal paths become editable artwork. If the file needs an approximation, read the import report before accepting supported elements. To preserve visible effects, choose [an image layer or reference](svg-raster.md) when the converter can render the source.

## Working with the result

- Use **Fit Selection** to see a drawing extending outside its SVG page. The importer keeps negative coordinates and original scale.
- Select an individual shape. In the Godot Inspector expand **Fill Gradient** or **Stroke Gradient**, then **Stops**. Change each color and its alpha there. Several paths referencing the same paint server can share one resource. Use **Make Unique** before changing a shared resource for one path.
- **Start** and **End** specify a linear gradient vector. For a radial gradient they specify the center and focus. **Radius** controls the outer circle. With **Object Bounds** enabled, coordinates are fractions of the current path bounds. Otherwise they use the local SVG coordinate system. **Transform** applies to the gradient independently of the shape.
- Atelier's fill and stroke controls tint the corresponding paint and adjust its alpha. The Layers **Opacity** field changes the whole object's Godot modulate alpha. On a group it multiplies child opacity without changing the saved child colors. Overlapping translucent objects can therefore differ from an isolated SVG group rendered to a single surface.
- Use **Nodes** and its path picker to edit a hole or another part of a compound fill. These paths share one paint and their own anchors can be posed. The fill is tessellated again after geometry changes. A compound path made of demonstrably separate simple shapes can be split into individual artwork nodes with derived IDs.

Save the Figure scene normally. Curves, paint transforms, colors and opacity are part of the scene. The original SVG is needed for source updates only. Project files retain a res:// link. External files retain a display name and a lookup key in the Figure. The absolute path stays in the editor’s local project metadata. Use **Other SVG…** to relink a missing source on another machine. Keep explicit source IDs stable for updates. Modified secondary subpaths are kept local when a revised SVG changes their structure, because external ordinal IDs cannot safely remap local rigging.

## Supported features and limits

The vector reader handles paths and common shapes, nested affine transformations, absolute CSS lengths, viewport-relative geometry percentages, viewBox alignment, named groups and layer visibility. It resolves local use, symbol and gradient references, both href spellings, stop opacity, pad, reflect, repeat, objectBoundingBox and userSpaceOnUse. Even-odd and nonzero compound fills use one triangle list to preserve holes and overlapping regions. Gradient textures are generated for display from the saved editable resources. Dense repeats and very sharp transitions can be limited by texture sampling.

The reader does not run scripts, load external references or evaluate CSS stylesheets. XML DTDs, external links and active content are blocked. Input limits include 16 MiB per file, 64 levels, 30,000 expanded visits, 10,000 shapes and 256 active paint definitions. Large or numerically unstable paths may need simplification. SVG masks, filters, clipping, patterns, embedded images, text and SMIL animation require another route or an explicit partial import. Partial imports report unsupported elements and effects. SVG stroke caps and joins use Atelier's stroke geometry. Nested viewport overflow remains visible with a warning.

## Verification

Run the following checks from the plugin project. The pixel test requires a graphics driver.

```sh
godot --headless --script res://tests/godot/svg_compound_check.gd
godot --headless --script res://tests/godot/animate_bridge_check.gd
godot --rendering-method gl_compatibility --script res://tests/godot/svg_gradient_gpu_check.gd
```

The first check edits a gradient stop and anchor, saves a PackedScene and reloads it. The GPU check compares a live Art node with the Edit renderer, including an off-center radial focus, repeating colors, an even-odd hole, stroke paint and changes to a gradient stop.
