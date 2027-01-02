---
name: repo-map
description: Map of the Koi repo - where things live and how to find a section of the 8000-line koi.nim without reading it all. Use before searching or exploring the code, unless you already know the location.
---

# Koi repo map

Koi is an immediate mode UI library for Nim, on top of GLFW and NanoVG.

## Finding code in koi.nim

Never read `src/koi.nim` whole. Its sections are marked with nested
`# {{{ Name` / `# }}}` folds, which work as an index. Exported procs usually
have a `*` in the name.

    grep -in '{{{.*dropdown' src/koi.nim    # one widget's sections
    grep -n '{{{ [A-Z]' src/koi.nim         # mostly the larger sections

Then Read from the matching line up to the next heading.

Order of the file:

1. Types: the state object of each widget, then `UIState`
2. Globals (`g_uiState`, `g_nvgContext`), configuration constants, test hooks
3. Drawing & widget utils, draw layers
4. Keyboard handling and shortcuts (separate Windows/Linux and Mac tables),
   mouse handling, layout handling
5. Widgets: common styles, Palette formulas, Boxes, Shadow, Label, Tooltip,
   Popup, Image, Button, ToggleButton, CheckBox, RadioButtons, ScrollBar,
   DropDown, common text functions, TextField, TextArea, Slider, Color, View,
   SectionHeader, ScrollView, Dialog, then the themes, Menu (commented out)
6. General: `init`, `deinit`, `beginFrame`, `endFrame`,
   `shouldRenderNextFrame`, scale
7. Test API, only compiled for the tests

A widget section typically has: style, `addX()` (adds the draw commands), `x()`
(input handling and state), then the public templates, which generate the ID
and do the auto-layout.

## Other files

| Path                          | Contents                                                 |
|-------------------------------|----------------------------------------------------------|
| `src/koi/drawlist.nim`        | Draw commands and the lists that store them              |
| `src/koi/shapes.nim`          | Mid-level primitives made of several draw commands       |
| `src/koi/renderer/nanovg.nim` | Draws the commands with NanoVG                           |
| `src/koi/input/glfw.nim`      | Gets the input from GLFW; no other module uses it        |
| `src/koi/events.nim`          | Input events, `Key`, `ModifierKey`, `MouseButton`        |
| `src/koi/cursor.nim`          | `CursorShape`                                            |
| `src/koi/ringbuffer.nim`      | Input event queue                                        |
| `src/koi/rect.nim`            | Rectangle type                                           |
| `src/koi/utils.nim`           | `alias`, `lerp`, and other small helpers                 |
| `src/koi/deps/with.nim`       | The `with` macro                                         |
| `src/koi/glad/`, `examples/glad/` | OpenGL loaders; large, don't read                    |
| `examples/test.nim`           | Example program with the widgets                         |
| `examples/paneltest.nim`      | Example program with panels                              |
| `examples/palettetest.nim`    | Example program for trying out palettes                  |
| `tests/harness.nim`           | Scripted input, screenshot capture and compare           |
| `tests/scenes.nim`            | Runs the screenshot scenes                               |
| `tests/scenes/`               | The scenes, one file per widget or topic                 |
| `tests/demos.nim`             | Clicks through the example programs                      |
| `tests/bench.nim`             | Frame time and allocation benchmark                      |
| `tests/commands/`             | Checked-in draw command dumps; generated, only diff them |
| `menutest.nim`                | Standalone menu macro experiment                         |
| `config.nims`                 | Build tasks and compile flags                            |
| `data/`                       | Roboto fonts                                             |

## Docs

- `docs/usage.md`: how to use Koi in a program (main loop, widgets, layout,
  dialogs, input, styles, themes, custom drawing)
- `docs/design.md`: how Koi works inside (frame, IDs, hot/active, layout, text,
  drawing, the renderer, styles, writing a widget, limitations). Read the
  relevant section before changing the internals.
- `docs/cpp-port.md`: ideas for a C++ port and future renderer
- `tests/README.md`: how to run the tests, how they work, and how to add one
- `TODO.md`: known bugs and plans

## Building

Run from the repo root. The tasks only compile; run the binary separately.

- `nim test`, `nim paneltest`, `nim palettetest`: the examples (add `Release`
  to the name for release builds)
- `nim scenes`, `nim demos`, `nim bench`: the tests, built with `-d:koiTest`
  into `tests/bin`

## Keeping this up to date

Update this file when files, build tasks, or the order of `koi.nim` change.
Don't add line numbers.
