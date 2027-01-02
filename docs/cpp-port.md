# C++ port and future renderer: notes

Condensed brainstorming notes from December 2026. These are ideas, not
commitments. How drawing works now is in the [design notes](design.md).

## Direction

- Koi stays on NanoVG for the foreseeable future. The widgets only add commands
  to the draw lists, and the renderer in `koi/renderer/nanovg.nim` draws them,
  so another one can take its place.
- Koi will eventually be ported to C++. The port will be used in another app
  that only needs the UI, so Gridmonger's map drawing is not a concern there.
- The C++ version is the better place for a software renderer with texture
  caching. Text will be drawn from a texture atlas.
- The aim for now is to keep these options open.

## What the command buffer should preserve

- Commands are plain data and fully resolved, with no closures, style
  references or UI state lookups. A command minus its position is then most of
  a cache key.
- Commands are generic primitives: rectangles, paths, text, and clips. Anything
  more specific, such as shadows and the colour wheel, is built from them, so a
  renderer doesn't have to know about it.
- Paths and fills follow SVG, not NanoVG: the order of the points decides what
  is a hole, and fills are colours, gradients, or images.
- NanoVG types must stay out of the commands. Only the renderer uses them.
- The text dumps in `tests/commands` can check the port against the Nim
  original. Screenshots will differ slightly between renderers.

## Nim to C++

- Nim features are fine if they have a clear C++ equivalent.
- Local helper procs become `[&]` lambdas.
- Custom draw callbacks become a function pointer plus a context. The context
  must live until replay, so copy it into the command list.

## Caching ideas

- **Rounded rects:** render once with a small vector library, then blit.
  Caching corner masks by radius and stroke width, tinting them when drawing
  and filling the rest with solid spans avoids an entry per size and colour.
- **Box gradients** (shadows): same approach, with blurred corner and edge masks.
- **Paths:** the cache key has to include the path elements, relative to the
  position of the path.
- **Colour picker:** cache the whole thing, or just re-render it, as it's small
  and rarely used. If split up: the ring depends on size, the triangle also on
  hue, and the markers are cheap.
- **Clips:** cache the unclipped shapes, and clip when blitting them, with
  `glScissor` or by trimming the rectangles. The clip area isn't part of the
  cache key.
- **Custom drawing:** an optional cache key per command would allow choosing
  between caching and re-rendering.
- **Unchanged areas:** hash the commands touching each screen tile and redraw
  only tiles whose hash changed. The hash has to include the current clip area.
  Custom commands need a key, or must always count as changed.

## Things to solve

- **Text measurement:** layout currently gets text widths, glyph positions and
  line metrics from NanoVG. The atlas needs a font layer that provides both
  measuring and drawing.
- **Pixel snapping:** `snapToGrid` works in virtual pixels. Snap to physical
  pixels in the renderer, or fractional scales give blurry edges and extra
  cache entries.
- **Custom drawing API:** callbacks take an `NVGContext`. A small canvas
  interface would remove that dependency.
- **Performance:** software rendering cost grows with pixel count, and the
  result still has to be uploaded to the screen. Benchmark at high-DPI sizes.

## Open questions

- Which vector library? "tinysvg" was mentioned, but the exact library isn't
  settled. NanoSVG's rasteriser takes parsed SVG shapes and has no text support.
  Blend2D has a canvas-style API closer to NanoVG.
- If Gridmonger ever leaves NanoVG: how fast is software map drawing, and does
  caching the mostly static map make up for it? Its direct `vg` drawing would
  also have to become commands.
