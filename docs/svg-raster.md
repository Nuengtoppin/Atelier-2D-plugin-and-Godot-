# SVG images and references

Choose **Add File…** in Atelier Layers. When editable import would omit features, the dialog lists those omissions. Choose **Image layer** for artwork that must appear in the game or **Reference** for a drawing guide visible only in Edit.

## What gets rendered

The SVG page can be smaller than the visible artwork. Godot can return a successful page render even if entire groups lie outside it. Atelier preserves the page when it contains the drawing. For artwork beyond the page, Atelier exports the visible drawing, rounds its edges out to whole pixels and reports its origin and size. Negative coordinates are preserved. An SVG with hidden groups keeps them hidden.

Increasing the SVG resolution adds pixels without changing the drawing's size or position. The reference controls remember visibility, opacity, position, resolution, scale and frame settings for each source and saved scene in the editor's local project metadata. **Fit reference** changes the camera. The lock protects position, scale, removal and replacement and still allows opacity changes. Switching files keeps each source's preferences. Only one reference or frame sequence is active per scene.

## Renderer and limits

In-page, flat, solid primitives use Godot directly. More complex SVGs need a local Inkscape 1.x command-line installation to measure and render the drawing. Atelier checks the standard Windows Program Files, Linux /usr/bin or /usr/local/bin, and macOS application locations. For another installation, set the environment variable `ATELIER_INKSCAPE` to an absolute path to the executable before starting Godot. On Windows choose `inkscape.exe`. This is an editor-side conversion. The game has no Inkscape dependency.

The renderer receives a temporary static SVG rebuilt from supported geometry, transforms, local links, inline paints, gradients and clipping paths. SMIL animation is omitted with a warning. External files, scripts, stylesheets, text, embedded images, filters, masks and patterns are unsupported in this route. If conversion is unavailable or the drawing relies on unsupported effects, export a transparent PNG from the source editor using the **Drawing** area.

The parser limits SVG files to 16 MiB, 64 levels and 50,000 nodes including referenced expansions. The output must fit within 8192 pixels per side and 16,777,216 pixels overall. A failed conversion reports an error instead of silently lowering the requested resolution.

## Regression check

Run `godot --headless --script res://tests/godot/svg_raster_check.gd` from the plugin project. The neutral example contains a linear gradient outside the top left of the page, a radial gradient in a nested instance and a compound path beyond the bottom right. The Godot 4.7.2 page render contains just the central 20 × 20 group. The complete drawing starts at (−60, −40) and spans 210 × 140 source units. The check verifies the positions, colors and hole at 1× and 2× and exercises rejection of unsafe inputs. Without Inkscape it checks the explicit PNG guidance.
