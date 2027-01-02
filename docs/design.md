# How Koi works

Design notes for people working on Koi itself. See [Using Koi](usage.md) for how
to use it in a program. That's also worth reading first, as it isn't repeated
here.

## Overview

Koi is an immediate mode UI library. The app calls a proc for every widget in
every frame; the widget handles its input, updates the app's data, and adds its
shapes to a list, which is drawn at the end of the frame. There's no widget
tree. Between frames, Koi only remembers what's needed for the interaction, such
as which widget is being dragged.

The source files are in `src`:

| File                      | Contents                                                      |
|---------------------------|---------------------------------------------------------------|
| `koi.nim`                 | What programs import; exports the modules up to `koi/widgets` |
| `koi/core.nim`            | What all widgets share: UI state, input, layout, draw layers  |
| `koi/frame.nim`           | `init`, `beginFrame`, `endFrame`, and the procs for the tests |
| `koi/shortcuts.nim`       | Keyboard shortcuts                                            |
| `koi/styles.nim`          | `Palette` and its formulas, boxes, shadows                    |
| `koi/theme.nim`           | `Theme`, with the styles of all widgets                       |
| `koi/widgets`             | The widgets, with similar ones in the same file               |
| `koi/drawlist.nim`        | Draw commands and the lists that store them                   |
| `koi/shapes.nim`          | Mid-level primitives made of several draw commands            |
| `koi/renderer/nanovg.nim` | Draws the commands with NanoVG                                |
| `koi/input/glfw.nim`      | Gets the input from GLFW                                      |
| `koi/events.nim`          | Input events, keys, and mouse buttons                         |
| `koi/cursor.nim`          | Shapes of the mouse cursor                                    |
| `koi/ringbuffer.nim`      | Queue used for the input events                               |
| `koi/rect.nim`            | Rectangle type                                                |
| `koi/utils.nim`           | Small helpers such as `alias` and `lerp`                      |
| `koi/deps/with.nim`       | The `with` macro                                              |
| `koi/glad`                | OpenGL loader                                                 |

Koi uses GLFW for the window and input, and NanoVG for drawing. The UI state is
in a single global object, `g_uiState`.

### Public and private

In the modules that `koi.nim` exports, `*` means that programs can use
something. Everything else is private, but these modules still have to share it.
They import each other with `{.all.}`, which makes the private symbols available
too:

```nim
import koi/core {.all.}
```

The fields of private types also need a `*`, as `{.all.}` doesn't include those.
Programs can't get to them, because they can't get to the type.

`koi.nim` exports the modules, so it must import them without `{.all.}`.
Otherwise, it would make their private symbols public. It also gives them other
names, such as `koiLabel`. The name of an exported module is visible to
programs, and `koi.label(...)` wouldn't compile with a module called `label`.

`core.nim` doesn't import any widgets, and a widget only imports those it's made
of, so there are no circular imports.

## The frame

A frame is everything between `beginFrame` and `endFrame`. See
[The main loop](usage.md#the-main-loop) for how apps call these.

1. `beginFrame` reads the mouse position, takes one event from the queue, resets
   the per-frame state, clears the draw lists, and starts a NanoVG frame.
2. Each widget handles its input and adds its draw commands to a draw list.
3. `endFrame` updates the tooltip, draws all lists, calls the `...Post` procs
   that clean up after the scroll bars and the sliders, and resets the active
   item if no mouse button is down.

Koi only renders when needed. Every event sets `framesLeft` to 5, `endFrame`
decrements it, and the app waits for the next event once it reaches zero. A
single frame isn't enough: a widget can change something that the widgets called
before it display, and they only show it in the next frame. Anything that
changes without input, such as a tooltip fading out, must keep calling
`setFramesLeft`.

## Input

Key, mouse button, and scroll events are put into a queue as they arrive. **Only
one event is processed per frame**, so a quick press and release can't get lost.
The widget that uses an event calls `setEventHandled`, and the others then
ignore it. Typed characters are kept in a separate buffer.

The events come from an input module. The only one is `koi/input/glfw.nim`, which
uses GLFW. `init` gives it a proc for each kind of event, and it calls these from
its GLFW callbacks. It also provides everything else that Koi needs from the
window and the system: the size of the window and the framebuffer, the position
and the shape of the cursor, the clipboard, and the time.

The types in `koi/events.nim` and `koi/cursor.nim` belong to Koi, and only the
input module knows about those of GLFW. The names and values of the keys,
modifiers, and mouse buttons are the same as in GLFW, which is checked when
compiling.

To support another library, write another module with the same procs, and import
it in `koi/core.nim` and `koi/frame.nim` instead. The input module and
[the renderer](#the-renderer) don't know about each other, so they can be
combined freely, as long as the window has what the renderer needs. NanoVG needs
an OpenGL context.

Koi doesn't wrap the rest of GLFW. Creating the window and polling for events,
for example, are up to the app.

## Widget IDs

Widgets need an ID to be recognised across frames. The public widget calls are
templates, so they know where they were called from. They create the ID by
hashing the source file name and the line number, then call a proc that takes
the ID as its first parameter.

Two widgets created by the same line, for example in a loop, get the same ID.
`setNextId` avoids that: the next ID is then the hash of the string passed to
it. Section headers also add their label to the hash.

Widgets made of other widgets derive the IDs of the inner ones from their own.
For example, a scroll view uses `hashId($id & ":scrollBar")` for its scroll bar.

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
  drop-downs, and text areas, which must remember their scroll position. Nothing
  is ever removed from the table, as a widget that isn't called in a frame can
  come back later.

Most widgets with several stages of interaction are small state machines, such
as `ScrollBarState`. The `...Post` procs called by `endFrame` clean up when the
button is released outside of the widget.

## Coordinates and layout

All coordinates are in *virtual pixels*: window coordinates divided by the UI
scale. `beginFrame` converts the size of the window and the mouse position, and
passes the matching pixel ratio to NanoVG, so nothing else has to deal with the
scale. `snapToGrid` rounds shapes to whole virtual pixels to keep edges sharp.

Views, dialogs, and popups push a *draw offset*, which makes the coordinates of
the widgets inside them relative to their top left corner. Widgets convert their
position with `addDrawOffset` first, and only use window coordinates after that.

### Auto-layout

The version of a widget without `x, y, w, h` parameters is a template that gets
them from the auto-layout state. It calls `autoLayoutPre`, which starts a new
row if needed, then the widget with the position and size of the current cell,
then `autoLayoutPost`, which moves on to the next cell.

There's only one auto-layout state. `initAutoLayout` resets it, and nothing
saves and restores it around views, dialogs, or popups.

### Views

`beginView` and `beginScrollView` restrict both the drawing and the input to an
area. These are separate: the clip command in the draw list only affects the
drawing, and `hitClipRect` only the hit testing in `isHit`. For nested views,
both are intersected with the area of the outer view.

The draw offset of a scroll view includes the scroll position. Its height is
only known in `endScrollView`, from the auto-layout or from the app, so that's
where the scroll bar and the scroll wheel are handled. The new position is used
from the next frame on.

## Dialogs and popups

Both are drawn in a higher layer. Between the begin and end calls, this becomes
the current layer, so the widgets inside don't have to know about it.

Both also keep the focus captured while they're open. The begin call lifts this
for their contents, and the end call captures it again. This is why the widgets
outside don't react, regardless of whether they're called before or after the
dialog. If a widget inside captures the focus itself, such as a text field being
edited, this is remembered in `widgetInsideDialogCapturedFocus` or
`widgetInsidePopupCapturedFocus` for the next frame.

- `closeDialog` releases the focus, and ends the editing of any text or slider
  value.
- `beginPopup` checks whether the popup should close. The click that opened it
  is ignored until the button is released, which is what the `psOpenLMBDown`
  state is for.
- Popups also replace `hitClipRect` with their own area, so they work from
  inside a view.

## Tooltips

A widget calls `handleTooltip` in every frame while it's hot, and `tooltipPost`
draws the tooltip at the end of the frame. `tooltipPost` also starts to hide it
every time, and `handleTooltip` takes that back in the next frame. So when the
cursor leaves the widget, or the widget disappears, the tooltip goes away by
itself.

## Text

Text is measured and wrapped with NanoVG. `textBreakLines` splits a text into
rows, which are positions in the original string rather than copies.

Text fields and text areas also need the position of every glyph, to place the
cursor and the selection. These are in `g_glyphs`, a single buffer shared by all
of them, so its contents are only valid until the next measurement.

The shortcuts for editing are in two tables, one for Windows and Linux, and one
for macOS. `init` picks one, and apps can change it with `setShortcuts`.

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

Apps can draw with NanoVG themselves, either with `addDrawLayer`, or by passing
a `drawProc` to a button, toggle button, checkbox, or radio buttons. Both add a
command with a closure to the list, which the renderer calls with the NanoVG
context when it gets there.

- Closures capture variables by reference, so they see the values that these
  have at the end of the frame.
- Drawing with NanoVG directly during the frame ends up beneath all layers, as
  these are only drawn in `endFrame`.
- NanoVG's state isn't saved and restored around closures, so an app can open a
  clip in one and close it in another.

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

Most widget types have a style, a `ref object` with colours and sizes. The
default of each type is in a global variable, such as `DefaultButtonStyle`.
`getDefault...Style` and `setDefault...Style` copy it, so that changing a style
never affects the defaults by accident.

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
only when the object is created, not when one of its colours changes later.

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

`Theme` is different, as it's only a list of the widgets' styles. It's in
alphabetical order.

### Themes

A `Theme` has the styles of all widgets, and `setTheme` makes them the defaults.
Every widget type has a proc that makes its style from a `Palette`, such as
`makeButtonStyle`, and `makeTheme` calls all of them. The built-in defaults are
made in the same way from `getDarkPalette`.

A palette only has the colours that can't be worked out from the others: the
background, the widgets, the accent, and the text. It also has the corner radius
and the font.

Everything else is derived from these, with the procs under "Palette formulas"
in `koi/styles.nim`:

- `tone` is for text that stands out. It's the text colour, but further away
  from the background: lighter in dark palettes, and darker in light ones.
- `recessed` is for dialogs, popups, tooltips, drop-down lists, text fields
  while they're being edited, the bar of sliders, and toggle buttons that are
  on. It's the background, but further away from the text: darker in dark
  palettes, and lighter in light ones.
- `darkened` is for title bars, section headers, and the controls in the colour
  popup. It's darker than the background in all palettes.
- `widgetTone` mixes the background and a darker widget colour, for the scroll
  bars inside of other widgets, and the sliders in the colour popup.
- `behindText` limits how light a slider can be in dark palettes, and how dark
  in light ones. The text is partly on the bar and partly on the track, so its
  colour can't depend on either.
- `barColor` is for sliders and scroll bars, whose track has the widget colour.
  It's a recessed background, or a shade of the track if the two are too
  similar.
- `textOn` picks the more readable of two text colours for a fill, so the text
  on widgets works with both light and dark widget and accent colours. It's
  either the text colour made stronger with `tone`, or an opposite colour with
  the same hue that's about as dark or as light as the background. If the
  background, the text, and the widgets are all similar, neither of them has
  much contrast, so try out your own palettes with `palettetest`.
- Transparent widget and accent colours are mixed with the background before
  picking the text colour. Text without a box, such as labels and raw text
  fields, doesn't use `textOn`. It has the normal text colour, and active labels
  have the stronger one.
- `hoverColor` makes a fill lighter in dark palettes, and darker in light ones.
  It also makes transparent fills a bit more opaque, so there's something to
  see.
- The accent is for selected radio buttons and list items, the cursor, and
  selected text. `pressedColor` is a darker accent for buttons and thumbs that
  are held down. Toggle buttons and checkboxes look pushed in when they're on,
  and don't use the accent.

The text colour must only affect text, and the symbols next to it.

If a new widget needs another colour, use these instead of adding a field to
`Palette`.

To see the effect of a change to the formulas, run `palettetest`, which shows
most widgets with any palette.

## Writing a widget

`button` is a good example of the usual structure. The proc that does the work
takes the ID as its first parameter:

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

Put the widget in a file in `koi/widgets`, and import and export that in
`koi.nim`; see [Public and private](#public-and-private). Add its style to
`koi/theme.nim`.

Things to watch out for:

- Add the commands *after* updating the state, otherwise the widget is drawn one
  frame late.
- If the widget contains a scroll bar, update it first with
  `updateVertScrollBar`, then draw the contents, then call `addScrollBar`. The
  scroll bar changes what is displayed, but must be drawn on top.
- Text widgets share one buffer for glyph positions; see [Text](#text).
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

The tests send scripted input to the widgets, and compare the screenshots and
the draw commands with earlier ones. See [tests/README.md](../tests/README.md)
for how to run them, and how they work.

After changing or adding a widget, also add its new states to the scenes in
`tests/scenes`.
