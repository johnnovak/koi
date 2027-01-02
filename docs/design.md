# How Koi works

Design notes for people working on Koi itself. For using it, see the programs in
the `examples` directory.

## Overview

Koi is an immediate mode UI library. The app calls a proc for every widget in
every frame; the widget handles its input, updates the app's data, and draws
itself. There's no widget tree, and the app never has to synchronise its data
with the UI.

| File                      | Contents                                               |
|---------------------------|--------------------------------------------------------|
| `koi.nim`                 | Everything not listed below, including all the widgets |
| `koi/drawlist.nim`        | Draw commands and the lists that store them            |
| `koi/shapes.nim`          | Mid-level primitives made of several draw commands     |
| `koi/renderer/nanovg.nim` | Draws the commands with NanoVG                         |
| `koi/ringbuffer.nim`      | Queue used for the input events                        |
| `koi/rect.nim`            | Rectangle type                                         |
| `koi/utils.nim`           | Small helpers such as `alias` and `lerp`               |
| `koi/deps/with.nim`       | The `with` macro                                       |
| `koi/glad`                | OpenGL loader                                          |

Koi uses GLFW for the window and input, and NanoVG for drawing. The UI state is
in a single global object, `g_uiState`.

## The frame

```nim
while not win.shouldClose:
  if koi.shouldRenderNextFrame(): glfw.pollEvents()
  else:                           glfw.waitEvents()

  koi.beginFrame()
  # call the widgets here
  koi.endFrame()

  glfw.swapBuffers(win)
```

1. `beginFrame` reads the mouse position, takes one event from the queue, resets
   the per-frame state, clears the draw lists, and starts a NanoVG frame.
2. Each widget handles its input and adds its draw commands to a draw list.
3. `endFrame` updates the tooltip, draws all lists, and resets the active item
   if no mouse button is down.

Koi only renders when needed. Every event sets `framesLeft` to 5, `endFrame`
decrements it, and the app waits for the next event once it reaches zero.
Anything that changes without input, such as a tooltip fading out, must keep
calling `setFramesLeft`.

## Input

GLFW callbacks put key, mouse button, and scroll events into a queue. **Only one
event is processed per frame**, so a quick press and release can't get lost. The
widget that uses an event calls `setEventHandled`, and the others then ignore
it. Typed characters are kept in a separate buffer.

## Widget IDs

Widgets need an ID to be recognised across frames. The public widget calls are
templates that create it by hashing the source file name and line number of the
call. Two widgets created by the same line, for example in a loop, therefore get
the same ID. Call `setNextId` with a unique string before each one to avoid
that.

## Hot, active, and focus

- **Hot:** the widget under the mouse cursor. Reset in every frame.
- **Active:** the widget being interacted with, normally from pressing the left
  mouse button until releasing it. Other widgets don't react in the meantime.
  It's set to -1 if the button was pressed outside of all widgets, so dragging
  the cursor onto a widget doesn't activate it.
- **Focus captured:** a text field being edited, an open drop-down, a popup, or
  a dialog blocks everything else. `isHit` and `hasEvent` always return false
  while `focusCaptured` is set. Dialogs and popups lift this for their own
  contents between their begin and end calls.

### No overlapping widgets

**Widgets in the same layer must not overlap.** This is by design. Every widget
does its hit testing and drawing in a single call, when it can't know yet
whether a later widget will cover it. Supporting overlaps would need a separate
layout pass, or hit testing against the previous frame; not having them keeps
the widgets and the input handling simple.

Nothing checks for this, but overlapping widgets don't work properly. For
example, if two buttons overlap:

- Both can appear hovered, as the first one has already added its draw commands
  by the time the second one becomes hot.
- The first one called becomes active and gets the click, even though the second
  one is drawn on top of it.

Open drop-downs, popups, and dialogs can cover other widgets because they're
special cases: they're drawn in a higher layer, and capture the focus, so the
widgets beneath them don't react. Putting something in a higher layer only
changes the drawing order, not the hit testing.

## Widget state

The app owns the values, and passes them in as `var` parameters. Koi only keeps
what's needed for the interaction, in one of two places:

- **Per widget type,** for example `sliderState`. This is enough when only one
  widget of that type can be in use at a time.
- **Per widget,** in the `itemState` table by ID. Used by scroll views,
  drop-downs, and text areas, which must remember their scroll position.

Most widgets with several stages of interaction are small state machines, such
as `ScrollBarState`. The `...Post` procs called by `endFrame` clean up when the
button is released outside of the widget.

## Coordinates and layout

All coordinates are in *virtual pixels*: window coordinates divided by the UI
scale. `snapToGrid` rounds shapes to whole virtual pixels to keep edges sharp.

Views, dialogs, and popups push a *draw offset*, so the coordinates of the
widgets inside them are relative to their top left corner. Views also restrict
hit testing to their own area.

Most widgets come in two versions:

- With `x, y, w, h` parameters, placed exactly there.
- Without them, using *auto-layout*. This fills rows from left to right,
  typically with a label and a widget. `initAutoLayout` sets the row width,
  column count, and padding; `nextRowHeight`, `nextItemWidth`, and
  `nextItemHeight` override the next row or item.

## Drawing

Widgets don't draw directly. They add commands to the `DrawList` of the current
layer, and `endFrame` draws the layers from bottom to top:

`layerDefault`, `layerDialog`, `layerPopup`, `layerWidgetOverlay`,
`layerTooltip`, `layerGlobalOverlay`, `layerWindowDecoration`

This is how an open drop-down can cover widgets that are called after it. Within
a layer, commands are drawn in the order they were added.

### Commands

- Commands are generic primitives: rectangles, paths, text, and clips. They
  don't know about widgets; a button is a rectangle and a text command.
- Commands are plain data and fully resolved. Colours, coordinates, and
  transparency are final, so drawing them needs no styles or UI state.
- Text, path elements, and custom drawing procs are stored in separate buffers
  of the list. Commands refer to them by position.
- Lists keep their memory between frames.
- Commands have their own types for colours, fonts, images, and alignment, so
  they don't depend on the graphics API.
- Clips are push and pop commands. They only affect drawing, not hit testing.

### Fills

Rectangles and paths can be filled with a colour, a gradient, or an image.
Colours can be used as fills directly, without converting them. Strokes always
have a single colour.

- **Linear gradient:** the colour changes between two points.
- **Box gradient:** the colour depends on the distance from the edge of a
  rounded rectangle. This is how shadows and glows are drawn. With a zero-sized
  rectangle, it's a radial gradient.
- **Image:** the image is stretched to a rectangle, which can be rotated. It's
  multiplied with a tint colour, which also makes it transparent.

The position of gradients and images doesn't depend on the shape they fill. For
example, a shadow is a box gradient that fills a larger rectangle, so there's
room for the blurred edges.

### Paths

Paths work like in SVG. They're made of lines and Bézier curves, and can have
any number of subpaths:

```nim
dl.beginPath()
dl.moveTo(10, 10)
dl.lineTo(30, 10)
dl.lineTo(20, 30)
dl.closePath()
dl.addPath(fill=red())
```

The order of the points decides what is a hole: if a subpath inside another one
goes the opposite way around, it's cut out. For example, this is a donut:

```nim
dl.beginPath()
dl.arc(cx, cy, outerRadius, 0, 2*PI)
dl.closePath()
dl.arc(cx, cy, innerRadius, 2*PI, 0)
dl.closePath()
dl.addPath(fill)
```

Separate shapes in the same path must all go the same way around, otherwise the
smaller ones are taken for holes.

### Mid-level primitives

`koi/shapes.nim` has procs such as `addLine`, `addCircle`, and `addShadow`. Each
one adds a complete shape made of ordinary commands, so new ones can be added
without touching the renderer.

To draw thousands of small shapes with the same fill, it's faster to add them
all to a single path.

### Custom drawing

- `addDrawLayer` adds a closure to a layer, which is called with the NanoVG
  context when the layer is drawn. Variables are captured by reference, so it
  sees the values they have at that point.
- Buttons, toggle buttons, checkboxes, and radio buttons accept a `drawProc`
  that replaces their built-in drawing. It works the same way.
- Drawing with NanoVG directly during the frame ends up beneath all layers.

NanoVG's state isn't saved and restored around custom drawing, so an app can
open a clip in one closure and close it in another.

### The renderer

The renderer turns the commands into calls to a graphics API. The only one is
`koi/renderer/nanovg.nim`, which uses NanoVG. `endFrame` calls its `draw` proc
for the draw list of each layer:

```nim
proc draw*(dl: DrawList, vg: NVGContext)
```

It goes through the commands in order, and knows nothing about widgets, styles,
or layers:

- **Rectangles, paths, and text** become the matching NanoVG calls. The renderer
  sets all the NanoVG state a command needs, and doesn't rely on what was drawn
  before it.
- **Holes in paths** have to be found by the renderer, because NanoVG doesn't
  work them out from the order of the points. It compares the direction of each
  subpath with that of the largest one.
- **Clips** use NanoVG's state stack: a push saves the state and intersects the
  scissor rectangle, and a pop restores it.
- **Custom commands** just call the closure.

The module also has converters from NanoVG's colours, fonts, and alignments to
the types used in commands, as the styles and the public API still use NanoVG's.
Font and image IDs are only handles that the renderer knows how to interpret.

To support another graphics API, write another module like this one. The draw
commands and the mid-level primitives can stay the same, but some other parts of
Koi still use NanoVG directly:

- measuring text, which the layout and the text fields need
- starting and ending the frame, and creating the checkered image of the colour
  swatches
- fonts and images, which the app loads with NanoVG
- custom drawing, which gets the NanoVG context
- the types in the styles and the public API

See [cpp-port.md](cpp-port.md) for ideas about a future renderer.

## Styles

Most widget types have a style, a `ref object` with colours and sizes. Pass one
to a widget to change its look, or change the default for all of them with
`setDefault...Style`. `getDefault...Style` returns a copy that can be modified
safely:

```nim
var style = koi.getDefaultButtonStyle()

style.box.fillColors.hover = gray(0.8)
style.label.fontSize       = 16

koi.setDefaultButtonStyle(style)
```

Styles are made from the same few parts:

- **`BoxStyle`** is a rectangle with a corner radius, a fill, and a stroke, such
  as the background of a button.
- **`LabelStyle`** has the padding, font, alignment, and colours of a text.
- **`ShadowStyle`** is the shadow of popups and dialogs.
- **`StateColors`** has a colour for each `WidgetState`. Fills, strokes, and
  text colours are all of this type. Parts without states only use `normal`.
  Fields of this type have plural names, such as `fillColors`, and fields with
  a single colour have singular ones, such as `cursorColor`.

Parts of a widget with several settings have their own type, e.g. the item list
of drop-downs is `style.itemList`, and the title bar of dialogs is
`style.titleBar`.

The `stateColors` proc fills in the colours that aren't given from similar
states, so `stateColors(gray(0.5))` is enough for a part that only changes when
it's disabled. Disabled colours are half-transparent by default. This happens
only when the object is created: if you change `normal` afterwards, the other
colours stay the same.

### Order of the fields

The fields of all styles are in the same order, from the outside in and from the
back to the front:

1. `enabled`, if the part can be turned off
2. Position, size, and padding: horizontal, vertical, then single sides
3. The box: corner radius, fill, then stroke, or a `BoxStyle`, followed by any
   extra strokes and the shadow
4. The contents, in the order they're drawn. Settings that belong to a part come
   right after it, such as `scrollBarWidth` after `scrollBar`. In text fields,
   the cursor and the selection come after the text, as they're only there while
   editing.
5. Behaviour, such as `autoClose`

Texts have the padding, font, font size, line height, wrapping, alignment, and
then the colours. For any part, sizes come before colours, so it's
`strokeWidth`, then `strokeColors`. Normal or inactive comes before active.

Object constructors use the same order as the type. `Palette` follows it too:
the colours from the back to the front, then the corner radius, then the font.

`Theme` is different, as it's a list of widgets. It follows the sections of
`koi.nim`, where every style comes after the ones it's made of.

### Themes

A `Theme` has the default styles of all widgets. `makeTheme` makes one from a
`Palette`:

```nim
var palette = koi.getLightPalette()

palette.accent       = rgb(0.2, 0.45, 0.9)
palette.cornerRadius = 0

koi.setTheme(koi.makeTheme(palette))
```

A palette only has the colours that can't be worked out from the others: the
background, the widgets, the accent, and the text. It also has the corner radius
and the font. `getDarkPalette` is the palette of the default styles.

Everything else is derived from these, with the procs under "Palette formulas"
in `koi.nim`:

- `tone` is for text that stands out. It's the text colour, but further away
  from the background: lighter in dark palettes, and darker in light ones.
- `recessed` is for title bars, popups, and tooltips. It's the background, but
  further away from the text, so it goes the other way.
- `widgetTone` mixes the background and a darker widget colour, for everything
  that's more subtle than a button: sliders, scroll bars, section headers,
  drop-down lists, and text fields while they're being edited.
- `textOn` picks the more readable of two text colours for a fill, so the text
  on widgets works with both light and dark widget and accent colours. It's
  either the text colour made stronger with `tone`, or an opposite colour with
  the same hue that's as dark or as light as the background. If the background,
  the text, and the widgets are all similar, neither of them has much contrast,
  so try out your own palettes with `palettetest`.
- Transparent widget and accent colours are mixed with the background before
  picking the text colour. Text without a box, such as labels and raw text
  fields, doesn't use `textOn`. It has the normal text colour, and active labels
  have the stronger one.
- `hoverColor` makes a fill lighter in dark palettes, and darker in light ones.
- The accent is for everything that's on, selected, or being edited, and
  `pressedColor` is a darker accent for everything that's held down.

The text colour must only affect text, and the symbols next to it.

If a new widget needs another colour, use these instead of adding a field to
`Palette`.

Individual styles can be changed before calling `setTheme`, or later with the
`setDefault...Style` procs. Themes are copied when they're set, so changing one
later has no effect until it's set again. After changing a palette, make a new
theme from it, and set that.

Styles passed to widgets by the app don't follow the theme, unless they're
created from the defaults in every frame. See `setTheme` in
[examples/test.nim](../examples/test.nim) for switching between a dark and a
light theme. To try out palettes, run
[examples/palettetest.nim](../examples/palettetest.nim), which can also copy
them to the clipboard as code.

## Writing a widget

`button` is a good example of the usual structure:

1. Convert the position with `addDrawOffset`.
2. Hit test with `isHit`, then call `setHot`, and `setActive` if the button is
   down and there's no active item.
3. Update the value and the widget's state.
4. Work out the `WidgetState` (normal, hover, down, and so on). Get the colours
   for it with `forState`, or use `addBox` and `addLabel`, which do that.
5. Add the draw commands to `currDrawList`.
6. Call `handleTooltip` if the widget is hot.

Then add the templates that create the ID, one with coordinates and one using
auto-layout. If the widget has a style, see
[Order of the fields](#order-of-the-fields).

Things to watch out for:

- Add the commands *after* updating the state, otherwise the widget is drawn one
  frame late.
- If the widget contains a scroll bar, update it first with
  `updateVertScrollBar`, then draw the contents, then call `addScrollBar`. The
  scroll bar changes what is displayed, but must be drawn on top.
- Text widgets share one buffer for glyph positions. Its contents are only valid
  until the next measurement.
- Create closures in a separate proc. Nim allocates their context when entering
  the enclosing proc, even if the closure is never created.

## Limitations

- Widgets can't overlap; see [above](#no-overlapping-widgets).
- Only one popup can be open at a time, so popups can't be nested.
- Views can be nested, but there's only one auto-layout state. Call
  `initAutoLayout` in the inner view, and don't use auto-layout in the outer one
  after that.
- The contents of a scroll view follow its scroll bar one frame late, as they're
  drawn before the bar is updated.
- Apps can't use the draw commands directly yet, only custom drawing.

## Tests

Compiling with `-d:koiTest` replaces the mouse, keyboard, and clock with
scripted input. See [tests/README.md](../tests/README.md).
