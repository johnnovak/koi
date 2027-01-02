# Using Koi

A quickstart for using Koi in your own programs. For how it works inside, see
the [design notes](design.md).

Koi is an *immediate mode* UI library. Your program calls a proc for every
widget in every frame, and the widget handles its input, updates your data, and
draws itself, all in that one call. There are no widget objects to create, no
callbacks to register, and nothing to keep in sync with your data:

```nim
if koi.button("Reset"):
  volume = 50

koi.horizSlider(0, 100, volume)
```

To show a widget, call its proc. To hide it, don't.

## A first program

Koi needs a GLFW window with an OpenGL context, a NanoVG context, and a font
called `sans-bold`. This is a complete program that sets these up and shows a
few widgets:

```nim
import std/options

import glfw
import koi
import nanovg


type Shape = enum
  sCircle = "Circle"
  sSquare = "Square"
  sStar   = "Star"

var
  name   = "Koi"
  shape  = sCircle
  size   = 50.0
  filled = true


proc renderUI() =
  koi.beginFrame()

  koi.label("Name")
  koi.textField(name)

  koi.label("Shape")
  koi.dropDown(shape)

  koi.label("Size")
  koi.horizSlider(0, 100, size)

  koi.label("Filled")
  koi.checkBox(filled)

  if koi.button("Reset", tooltip = "Go back to the original size"):
    size = 50

  koi.endFrame()


proc createWindow(): Window =
  var cfg = DefaultOpenglWindowConfig

  cfg.size  = (w: 400, h: 300)
  cfg.title = "My first Koi program"

  # NanoVG needs a stencil buffer
  cfg.bits = (r: 8'i32.some, g: 8'i32.some, b: 8'i32.some, a: 8'i32.some,
              stencil: 8'i32.some, depth: 16'i32.some)

  cfg.nMultiSamples = 4

  when defined(macosx):
    cfg.version       = glv32
    cfg.forwardCompat = true
    cfg.profile       = opCoreProfile

  newWindow(cfg)


proc main() =
  glfw.initialize()

  let win = createWindow()

  nvgInit(getProcAddress)
  let vg = nvgCreateContext({nifStencilStrokes, nifAntialias})

  if vg.createFont("sans-bold", "data/Roboto-Bold.ttf") == NoFont:
    quit "Could not load the font"

  koi.init(vg, getProcAddress)

  while not win.shouldClose:
    if koi.shouldRenderNextFrame(): glfw.pollEvents()
    else:                           glfw.waitEvents()

    renderUI()

    glfw.swapBuffers(win)

  koi.deinit()
  nvgDeleteContext(vg)
  glfw.terminate()


main()
```

Save it as `first.nim` in the root directory of Koi, where it finds the font,
then build and run it:

```
nim c -r --path:src -d:nvgGL3 -d:glfwStaticLib -d:glStaticProcs first.nim
```

In your own project, also pass `--deepcopy:on`, which Koi needs to copy styles.
Here, it comes from Koi's `nim.cfg`.

Create the window and the NanoVG context before calling `koi.init`, which
installs its own key, character, mouse button, and scroll callbacks in the
window. Don't replace these, or Koi won't get the input.

The programs in the [examples](../tests/examples) directory are good to copy from:

| Program       | Shows                                                       |
|---------------|-------------------------------------------------------------|
| `test`        | Every widget, with exact positions and many custom styles   |
| `paneltest`   | A settings panel with sections, using auto-layout           |
| `palettetest` | A palette editor with a preview, for making your own themes |

## The main loop

Call all widgets between `beginFrame` and `endFrame`, once per frame.

Koi only renders when there's something to do. `shouldRenderNextFrame` returns
true for a few frames after every event, and as long as Koi is animating
something, such as a tooltip that's fading out. Otherwise the loop sleeps in
`waitEvents`, and doesn't use the CPU.

Koi handles one input event per frame, so several frames can be needed for the
events that arrived at once. Keep rendering while `shouldRenderNextFrame`
returns true, and don't wait for new events before that.

If your program changes what is displayed without any input, for example to play
an animation, call `koi.setFramesLeft()` in every frame until it's finished.
If the change comes from another thread, also wake up the loop with GLFW's
`postEmptyEvent`.

On some systems, GLFW doesn't return from `pollEvents` while the user is moving
or resizing the window. To keep drawing in the meantime, render a frame from the
`windowPositionCb` and `framebufferSizeCb` callbacks too, as the examples do.

## Widgets

| Widget                              | Value                              |
|-------------------------------------|------------------------------------|
| `label`, `image`                    | None                               |
| `button`                            | None; returns true if clicked      |
| `toggleButton`, `checkBox`          | `bool`                             |
| `radioButtons`, `dropDown`          | An enum, or an index               |
| `multiRadioButtons`                 | An enum set, or a `seq` of indexes |
| `textField`, `textArea`             | `string`                           |
| `horizSlider`, `vertSlider`         | `float`                            |
| `horizScrollBar`, `vertScrollBar`   | `float`                            |
| `color`                             | `Color`                            |
| `sectionHeader`, `subSectionHeader` | `bool`; also returns it            |

Your program owns the values. Pass them as `var` parameters, and the widget
changes them directly.

Widgets that offer a choice are easiest to use with an enum. The string values
of the enum are the labels:

```nim
type Quality = enum
  qDraft = "Draft"
  qFinal = "Final"

var quality = qDraft

koi.radioButtons(quality)
```

With an index, pass the labels too:

```nim
var selected = 0

koi.dropDown(@["Red", "Green", "Blue"], selected)
```

Most widgets have these optional parameters:

- **`tooltip`** is shown when the cursor stays on the widget. Radio buttons have
  `tooltips`, one for each button.
- **`disabled`** dims the widget, and it stops reacting to input. Labels have a
  `state` instead, which should be `wsDisabled` next to a disabled widget.
- **`style`** changes the colours and sizes; see [Styles](#styles).

Text fields and text areas can have a `constraint`, such as a range of numbers.
Setting `activate` to true puts them in edit mode, as if the user had clicked
them:

```nim
let percentage = TextFieldConstraint(kind: tckInteger, minInt: 0, maxInt: 100)

koi.textField(zoomText, constraint = percentage.some)
```

### Widgets in loops

Koi recognises a widget by the line of code that calls it. If the same line
creates several widgets, give each of them a name that's unique in the whole
program, otherwise they all react at the same time:

```nim
for i, layer in layers.mpairs:
  koi.setNextId("layerVisible" & $i)
  koi.checkBox(layer.visible)
```

The same goes for widgets in a proc that's called more than once per frame.
Labels and images don't need this.

## Layout

Most widgets come in two versions. One has `x, y, w, h` as the first parameters,
and is placed exactly there. The other one doesn't have them, and uses
auto-layout.

Widgets **must not overlap**. This is by design, and nothing checks for it. Only
open drop-downs, popups, dialogs, and tooltips can cover other widgets.

### Coordinates

The origin is the top left corner of the window, or of the view, dialog, or
popup that the widget is in. All sizes are in *virtual pixels*. Change the size
of the whole UI with `koi.setScale`. At a scale of 1.5, a virtual pixel is as
large as 1.5 pixels of the window, and `koi.winWidth()` and `koi.winHeight()`
get smaller accordingly. High-DPI displays are handled automatically.

### Auto-layout

Auto-layout fills rows from left to right, by default with two columns: a label,
and a widget that gets the rest of the width. To change that, pass your own
parameters to `initAutoLayout`:

```nim
var params = DefaultAutoLayoutParams

params.rowWidth   = 250
params.labelWidth = 100

koi.initAutoLayout(params)

koi.label("Width")
koi.horizSlider(0, 100, width)

koi.label("Height")
koi.horizSlider(0, 100, height)
```

- `initAutoLayout` also goes back to the first row. `beginFrame` calls it with
  the default parameters, but views, dialogs, and popups don't, so call it after
  each of them if you use auto-layout there.
- `nextItemWidth`, `nextItemHeight`, and `nextRowHeight` change the size of the
  next widget or row only.
- For rows with more than two columns, set `itemsPerRow`. Every widget after the
  first one gets the rest of the row, so call `nextItemWidth` before each of
  them except the last one.
- `nextLayoutColumn` leaves a cell empty.
- `koi.group:` adds some space above the rows in its block.

### Sections

`sectionHeader` is a bar with a title that opens and closes a part of a panel.
Only call the widgets of the section when it's open:

```nim
if koi.sectionHeader("Size", sizeOpen):
  koi.label("Width")
  koi.horizSlider(0, 100, width)

  if koi.subSectionHeader("Advanced", advancedOpen):
    koi.label("Snap to grid")
    koi.checkBox(snap)
```

### Views

A view is an area with its own coordinates that cuts off everything outside of
it. Use `beginView` for a fixed area, or `beginScrollView` for one that gets a
scroll bar when its contents don't fit:

```nim
koi.beginScrollView(10, 50, 250, 200)

var params = DefaultAutoLayoutParams

params.rowWidth   = 250
params.labelWidth = 100
params.rightPad   = 16   # room for the scroll bar

koi.initAutoLayout(params)

for i, layer in layers.mpairs:
  koi.label(layer.name)
  koi.setNextId("scrolledVisible" & $i)
  koi.checkBox(layer.visible)

koi.endScrollView()
```

With auto-layout, `endScrollView` knows how high the contents are. If you
position the widgets yourself, pass it the height.

Views can be nested, but there's only one auto-layout. Once you've used it in
the inner view, don't continue with it in the outer one.

## Dialogs and popups

Dialogs and popups are shown for as long as you call them, so you need a
variable for whether they're open. They block everything else in the window.

Close a **dialog** with `closeDialog`, and also set your variable:

```nim
if koi.button("Delete..."):
  confirmOpen = true

if confirmOpen:
  koi.beginDialog(260, 120, "Delete the file?")

  if koi.button(20, 70, 100, 24, "Delete"):
    deleteFile()
    koi.closeDialog()
    confirmOpen = false

  if koi.button(140, 70, 100, 24, "Cancel"):
    koi.closeDialog()
    confirmOpen = false

  koi.endDialog()
```

A **popup** is placed next to another widget, whose position and size you pass
after the size of the popup. The user can close it by pressing Escape, clicking
somewhere else, or moving the cursor away from it. `beginPopup` then returns
false, and `endPopup` must not be called:

```nim
if koi.button(10, 10, 100, 24, "Options"):
  optionsOpen = true

if optionsOpen:
  if koi.beginPopup(180, 50, 10, 10, 100, 24):
    koi.label(10, 14, 100, 22, "Snap to grid")
    koi.checkBox(130, 14, 22, snap)
    koi.endPopup()
  else:
    optionsOpen = false
```

To close it from your code, call `closePopup`, and also set your variable. Only
one popup can be open at a time. A dialog can open a popup, though.

## Keyboard and mouse

Every frame has at most one input event, such as a key press. To react to
keyboard shortcuts, check it after calling the widgets, so they get it first:

```nim
if koi.hasEvent():
  let ev = koi.currEvent()

  if ev.kind == ekKey and ev.action == kaDown and
     ev.key == keyS and ev.mods == {mkCtrl}:

    save()
    koi.setEventHandled()
```

`hasEvent` returns false if the event has been used already, which is what
`setEventHandled` is for. It's also false while a text is being edited, and
outside of an open dialog or popup.

The keys, modifiers, and mouse buttons are Koi's own types, but they have the
same names as those of GLFW. If a module uses them and GLFW too, import only
what you need from `glfw`, or the compiler can't tell them apart:

```nim
from glfw import Window, newWindow
import koi
```

Everything else is available with the name of the module, such as
`glfw.pollEvents()` and `glfw.glv32`. Creating the window in a separate module
also avoids the problem.

Apart from the callbacks that Koi installs, you can use GLFW for whatever you
like.

`koi.mx()` and `koi.my()` are the position of the cursor in the window. There's
also `mouseInside`, `mbLeftDown`, `isDoubleClick`, `isKeyDown`, `shiftDown`, and
so on.

## Styles

Every widget type has a default style, an object with its colours and sizes. To
change how one widget looks, modify a copy of the default and pass it to the
widget:

```nim
var style = koi.getDefaultButtonStyle()

style.box.cornerRadius = 12
style.box.fillColors   = stateColors(rgb(0.7, 0.2, 0.2))
style.label.fontSize   = 16

if koi.button("Delete", style = style):
  deleteFile()
```

To change all widgets of the type, set the copy as the new default with
`koi.setDefaultButtonStyle(style)`.

Colours are usually a `StateColors` object, which has one for every state of the
widget: `normal`, `hover`, `down`, `active`, and so on. `stateColors` makes one,
and works out the states that you leave out:

```nim
style.box.fillColors = stateColors(
  normal = gray(0.4),
  hover  = gray(0.5),
  down   = gray(0.3)
)
```

It only does this once. If you change `style.box.fillColors.normal` afterwards,
the other states keep their colours.

## Themes

A theme has the default styles of all widgets. The easiest way to get one is
from a palette, which only has a few colours, a corner radius, and a font:

```nim
var palette = koi.getLightPalette()

palette.accent       = rgb(0.2, 0.45, 0.9)
palette.cornerRadius = 0

koi.setTheme(koi.makeTheme(palette))
```

| Field          | Used for                                        |
|----------------|-------------------------------------------------|
| `background`   | The background behind the widgets               |
| `widget`       | Buttons, fields, sliders, and checkboxes        |
| `accent`       | Pressed buttons, and everything that's selected |
| `text`         | Texts and symbols                               |
| `cornerRadius` | Rounded corners                                 |
| `fontFace`     | Font name, as passed to NanoVG's `createFont`   |
| `fontSize`     | Size of all texts                               |

All other colours, such as those of dialogs and section headers, are made from
these.

Koi doesn't draw the background of the window. Fill it yourself, with the same
colour as `palette.background`; see [Custom drawing](#custom-drawing).

Start from `getDarkPalette`, which is the default look, or `getLightPalette`. To
try out your own colours, run `palettetest`. It can copy the palette to the
clipboard as code.

You can set a new theme at any time between frames. To change a few styles of a
theme, do it before setting it:

```nim
let theme = koi.makeTheme(koi.getDarkPalette())

theme.button.label.fontSize = 16

koi.setTheme(theme)
```

Themes are copied when they're set, so later changes need another call to
`setTheme`. Styles that you pass to widgets yourself don't follow the theme. Get
them from the defaults again after changing it, or just create them in every
frame.

## Custom drawing

To draw something yourself, add a block to a *draw layer*. It's called with the
NanoVG context at the end of the frame. Within a layer, everything is drawn in
the order it was added, so a background must come before the widgets:

```nim
koi.addDrawLayer(layerDefault, vg):
  vg.fillColor(gray(0.3))
  vg.beginPath()
  vg.rect(0, 0, koi.winWidth(), koi.winHeight())
  vg.fill()
```

- The block runs later, so it sees the values that its variables have at the end
  of the frame.
- It always uses the coordinates of the window. In a view, dialog, or popup,
  convert them before the block with `let (x, y) = koi.addDrawOffset(x, y)`, and
  use `koi.currentLayer()` as the layer.
- Anything you draw with NanoVG directly, without a block, ends up behind all
  widgets.

Buttons, toggle buttons, checkboxes, and radio buttons can also be drawn by your
own proc, while Koi still handles the input. It gets the position in window
coordinates:

```nim
let drawRoundButton: ButtonDrawProc =
  proc (vg: NVGContext, id: ItemId, x, y, w, h: float, label: string,
        state: WidgetState, style: ButtonStyle) =

    vg.fillColor(style.box.fillColors.forState(state))
    vg.beginPath()
    vg.circle(x + w*0.5, y + h*0.5, h*0.5)
    vg.fill()

if koi.button(10, 10, 40, 40, "", drawProc = drawRoundButton.some):
  play()
```

**Images** are drawn with the `image` widget. Load them with NanoVG, and pass a
pattern with the same position, in window coordinates:

```nim
koi.image(10, 10, 64, 64, vg.imagePattern(10, 10, 64, 64, 0, logo, 1.0))
```

## When something doesn't work

- **Texts are missing:** the font isn't loaded, or its name isn't the `fontFace`
  of the palette, which is `sans-bold` by default.
- **Several widgets react at the same time:** they're created by the same line
  of code. See [Widgets in loops](#widgets-in-loops).
- **A widget gets the clicks meant for another one:** they overlap.
- **Nothing changes until the mouse is moved:** call `setFramesLeft`. See
  [The main loop](#the-main-loop).
- **Nothing reacts after closing a dialog or popup:** only your variable was
  changed, without calling `closeDialog` or `closePopup`.
- **The contents of a view or dialog start too low:** call `initAutoLayout` at
  its beginning.
