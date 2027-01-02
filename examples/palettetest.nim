# Shows a selection of widgets, and controls for changing the palette that
# their styles are made from. The widgets follow the changes in real time.

import std/options
import std/strformat

import glad/gl
import glfw
from glfw/wrapper import showWindow
import nanovg

import koi
import koi/utils

# {{{ State
const
  PaletteBarHeight = 126.0
  Margin           = 16.0
  ColumnWidth      = 298.0

type Fruit = enum
  fOrange    = "Orange"
  fBanana    = "Banana"
  fBlueberry = "Blueberry"
  fApricot   = "Apricot"
  fApple     = "Apple"
  fCherry    = "Cherry"
  fGrape     = "Grape"
  fLemon     = "Lemon"
  fMango     = "Mango"
  fPeach     = "Peach"

var
  vg*: NVGContext

  g_window:       Window
  g_defaultTheme: Theme

  g_palette = koi.getDarkPalette()

  g_toggleOff = false
  g_toggleOn  = true
  g_checkOff  = false
  g_checkOn   = true
  g_radio     = 1
  g_fruit     = fBanana
  g_slider    = 0.4
  g_vertValue = 0.6
  g_scrollPos = 30.0
  g_color     = rgba(0.3, 0.6, 0.9, 0.7)
  g_text      = "Edit me"
  g_area      = ""

  g_section1    = true
  g_section2    = true
  g_subSection1 = true
  g_subSection2 = true
  g_subSection3 = false

  g_listCheck  = [true, false, true, false]
  g_listColors = [red(), green(), blue()]

  g_dialogOpen = false

for i in 1..12:
  g_area &= &"Line {i} of the text area\n"

# }}}
# {{{ paletteCode()
proc paletteCode(p: Palette): string =
  func code(c: Color): string =
    &"rgba({c.r:.3f}, {c.g:.3f}, {c.b:.3f}, {c.a:.3f})"

  "Palette(\n" &
  &"  background:   {code(p.background)},\n" &
  &"  widget:       {code(p.widget)},\n" &
  &"  accent:       {code(p.accent)},\n" &
  &"  text:         {code(p.text)},\n" &
  &"  cornerRadius: {p.cornerRadius:.1f},\n" &
  &"  fontFace:     \"{p.fontFace}\",\n" &
  &"  fontSize:     {p.fontSize:.1f}\n" &
  ")"

# }}}

# {{{ Palette controls
#
# These always use the default styles, so you can see them with any palette
proc renderPaletteBar() =
  alias(t, g_defaultTheme)
  alias(p, g_palette)

  let w = koi.winWidth()

  vg.beginPath()
  vg.rect(0, 0, w, PaletteBarHeight)
  vg.fillColor(gray(0.2))
  vg.fill()

  vg.beginPath()
  vg.rect(0, PaletteBarHeight-1, w, 1)
  vg.fillColor(black())
  vg.fill()

  let labelStyle = t.label

  # Colours
  const ColorWidth = 96.0
  var x = Margin

  template colorInput(name: string, col: Color) =
    koi.label(x, 8, ColorWidth, 20, name, style=labelStyle)

    # The template is a single line of code for Koi, so the colours need their
    # own IDs
    koi.setNextId("palette" & name)
    koi.color(x, 29, ColorWidth, 22, col, style=t.color)
    x += ColorWidth + 10

  colorInput("Background", p.background)
  colorInput("Widget",     p.widget)
  colorInput("Accent",     p.accent)
  colorInput("Text",       p.text)

  # Corner radius and font
  let sliderStyle = t.slider.deepCopy
  sliderStyle.valuePrecision = 1

  koi.label(x, 8, 110, 20, "Corner radius", style=labelStyle)
  koi.horizSlider(x, 29, 110, 22, 0, 12, p.cornerRadius, style=sliderStyle)
  x += 120

  var fontIndex = if p.fontFace == "sans-bold": 0 else: 1

  koi.label(x, 8, 110, 20, "Font", style=labelStyle)
  koi.dropDown(x, 29, 110, 22, @["Bold", "Regular"], fontIndex,
               style=t.dropDown)
  p.fontFace = if fontIndex == 0: "sans-bold" else: "sans"
  x += 120

  koi.label(x, 8, 110, 20, "Font size", style=labelStyle)
  koi.horizSlider(x, 29, 110, 22, 10, 18, p.fontSize, style=sliderStyle)

  # Presets
  x = Margin

  koi.label(x, 63, 60, 22, "Palette", style=labelStyle)
  x += 66

  if koi.button(x, 63, 70, 22, "Dark", style=t.button):
    p = koi.getDarkPalette()
  x += 76

  if koi.button(x, 63, 70, 22, "Light", style=t.button):
    p = koi.getLightPalette()
  x += 96

  koi.label(x, 63, 60, 22, "Accent", style=labelStyle)
  x += 60

  for (name, accent) in {"Orange": rgb(1.0, 0.65, 0.0),
                         "Blue":   rgb(0.2, 0.45, 0.9),
                         "Green":  rgb(0.3, 0.7, 0.35),
                         "Red":    rgb(0.8, 0.2, 0.2),
                         "Purple": rgb(0.55, 0.35, 0.8)}:

    # All buttons are on the same line of code, so they need their own IDs
    koi.setNextId("accent" & name)
    if koi.button(x, 63, 70, 22, name, style=t.button):
      p.accent = accent
    x += 76

  if koi.button(Margin, 94, 146, 22, "Copy palette as code", style=t.button):
    g_window.clipboardString = paletteCode(p)

  koi.label(Margin + 158, 94, 600, 22,
            "These controls always use the default styles", style=labelStyle)

# }}}
# {{{ Widgets

# {{{ renderWidgetColumn()
proc renderWidgetColumn(x, y: float) =
  const
    LabelWidth = 84.0
    ItemWidth  = 102.0
    ItemHeight = 22.0
    RowHeight  = 29.0

  let
    x1 = x + LabelWidth
    x2 = x1 + ItemWidth + 10

  var y = y

  template row(name: string, body: untyped) =
    koi.label(x, y, LabelWidth, ItemHeight, name)
    body
    y += RowHeight

  koi.label(x1, y, ItemWidth, ItemHeight, "Enabled", wsActive)
  koi.label(x2, y, ItemWidth, ItemHeight, "Disabled", wsDisabled)
  y += RowHeight

  row "Button":
    if koi.button(x1, y, ItemWidth, ItemHeight, "Open dialog",
                  tooltip="Opens a dialog with more widgets"):
      g_dialogOpen = true

    discard koi.button(x2, y, ItemWidth, ItemHeight, "Button", disabled=true)

  row "Toggle off":
    koi.toggleButton(x1, y, ItemWidth, ItemHeight, g_toggleOff, "Off", "On",
                     tooltip="A toggle button")
    koi.toggleButton(x2, y, ItemWidth, ItemHeight, g_toggleOff, "Off", "On",
                     disabled=true)

  row "Toggle on":
    koi.toggleButton(x1, y, ItemWidth, ItemHeight, g_toggleOn, "Off", "On")
    koi.toggleButton(x2, y, ItemWidth, ItemHeight, g_toggleOn, "Off", "On",
                     disabled=true)

  row "Checkbox":
    koi.checkBox(x1, y, ItemHeight, g_checkOff, tooltip="A checkbox")
    koi.checkBox(x1 + 30, y, ItemHeight, g_checkOn)
    koi.checkBox(x2, y, ItemHeight, g_checkOff, disabled=true)
    koi.checkBox(x2 + 30, y, ItemHeight, g_checkOn, disabled=true)

  row "Radio":
    koi.radioButtons(x1, y, ItemWidth, ItemHeight, @["1", "2", "3"], g_radio)
    koi.radioButtons(x2, y, ItemWidth, ItemHeight, @["1", "2", "3"], g_radio,
                     disabled=true)

  row "Drop-down":
    koi.dropDown(x1, y, ItemWidth, ItemHeight, g_fruit,
                 tooltip="Pick a fruit")
    koi.dropDown(x2, y, ItemWidth, ItemHeight, g_fruit, disabled=true)

  row "Text field":
    koi.textField(x1, y, ItemWidth, ItemHeight, g_text,
                  tooltip="Click to edit the text")
    koi.textField(x2, y, ItemWidth, ItemHeight, g_text, disabled=true)

  row "Slider":
    koi.horizSlider(x1, y, ItemWidth, ItemHeight, 0, 1, g_slider,
                    tooltip="Double-click to enter a value")
    koi.horizSlider(x2, y, ItemWidth, ItemHeight, 0, 1, g_slider,
                    disabled=true)

  row "Scroll bar":
    koi.horizScrollBar(x1, y+3, ItemWidth, 16, 0, 100, g_scrollPos,
                       thumbSize=25)
    koi.horizScrollBar(x2, y+3, ItemWidth, 16, 0, 100, g_scrollPos,
                       thumbSize=25, disabled=true)

  row "Colour":
    koi.color(x1, y, ItemWidth, ItemHeight, g_color)
    koi.color(x2, y, ItemWidth, ItemHeight, g_color, disabled=true)

  y += 8

  koi.label(x, y, LabelWidth, ItemHeight, "Vertical")
  koi.vertSlider(x1, y, 22, 110, 0, 1, g_vertValue)
  koi.vertScrollBar(x1 + 40, y, 16, 110, 0, 100, g_scrollPos, thumbSize=25)
  koi.vertSlider(x2, y, 22, 110, 0, 1, g_vertValue, disabled=true)
  koi.vertScrollBar(x2 + 40, y, 16, 110, 0, 100, g_scrollPos, thumbSize=25,
                    disabled=true)

# }}}
# {{{ renderPanel()
proc renderPanel(x, y, h: float) =
  koi.beginScrollView(x, y, ColumnWidth, h)

  var ap = DefaultAutoLayoutParams

  ap.rowWidth   = ColumnWidth
  ap.labelWidth = 150
  ap.rightPad   = 16

  initAutoLayout(ap)

  if koi.sectionHeader("Section", g_section1):
    if koi.subSectionHeader("Subsection", g_subSection1):
      koi.label("Checkbox")
      koi.checkBox(g_listCheck[0])

      koi.label("Checkbox")
      koi.checkBox(g_listCheck[1])

      koi.label("Drop-down")
      koi.dropDown(g_fruit)

      koi.label("Slider")
      koi.horizSlider(0, 1, g_slider)

    if koi.subSectionHeader("Colours", g_subSection2):
      koi.label("Colour 1")
      koi.color(g_listColors[0])

      koi.label("Colour 2")
      koi.color(g_listColors[1])

      koi.label("Colour 3")
      koi.color(g_listColors[2])

    if koi.subSectionHeader("Closed", g_subSection3):
      koi.label("Text field")
      koi.textField(g_text)

  if koi.sectionHeader("Another section", g_section2):
    koi.label("Checkbox")
    koi.checkBox(g_listCheck[2])

    koi.label("Checkbox")
    koi.checkBox(g_listCheck[3])

    koi.label("Text field")
    koi.textField(g_text)

    koi.label("Drop-down")
    koi.dropDown(g_fruit)

  koi.endScrollView()

# }}}
# {{{ drawShadow()
proc drawShadow(x, y, w, h: float, s: ShadowStyle) =
  if s.enabled:
    let
      sx = x + s.xOffset
      sy = y + s.yOffset

    vg.beginPath()
    vg.rect(sx - s.feather, sy - s.feather, w + s.feather*2, h + s.feather*2)
    vg.fillPaint(vg.boxGradient(sx, sy, w, h, s.cornerRadius, s.feather,
                                s.color, black(0.0)))
    vg.fill()

# }}}
# {{{ drawPreviews()
proc drawPreviews(x, y: float) =
  # Dialogs block the palette controls, and tooltips disappear, so this draws
  # lookalikes that are always visible
  let
    ds = koi.getDefaultDialogStyle()
    w  = ColumnWidth
    h  = 148.0
    th = ds.titleBar.height
    cr = ds.box.cornerRadius

  drawShadow(x, y, w, h, ds.shadow)

  vg.beginPath()
  vg.roundedRect(x, y, w, h, cr)
  vg.fillColor(ds.box.fillColors.normal)
  vg.fill()

  vg.beginPath()
  vg.roundedRect(x, y, w, th, cr, cr, 0, 0)
  vg.fillColor(ds.titleBar.box.fillColors.normal)
  vg.fill()

  koi.label(x, y, w, th, "Dialog preview", style=ds.titleBar.label)
  koi.label(x + 14, y + th + 12, w - 28, 22, "Save the changes?")

  discard koi.button(x + w - 184, y + h - 36, 80, 22, "Save")
  discard koi.button(x + w - 94,  y + h - 36, 80, 22, "Cancel")

  # Tooltip
  let
    ts = koi.getDefaultTooltipStyle()
    tx = x + 14
    ty = y + 68.0
    tw = 150.0
    tipHeight = 32.0

  drawShadow(tx, ty, tw, tipHeight, ts.shadow)

  vg.beginPath()
  vg.roundedRect(tx, ty, tw, tipHeight, ts.box.cornerRadius)
  vg.fillColor(ts.box.fillColors.normal)
  vg.fill()

  koi.label(tx + ts.padHoriz, ty, tw - ts.padHoriz*2, tipHeight,
            "Tooltip preview", style=ts.label)

# }}}
# {{{ renderDialog()
proc renderDialog() =
  koi.beginDialog(340, 210, "Dialog")

  koi.label(20, 50, 100, 22, "Name")
  koi.textField(130, 50, 190, 22, g_text)

  koi.label(20, 82, 100, 22, "Fruit")
  koi.dropDown(130, 82, 190, 22, g_fruit)

  koi.label(20, 114, 100, 22, "Amount")
  koi.horizSlider(130, 114, 190, 22, 0, 1, g_slider)

  if koi.button(240, 170, 80, 22, "Close"):
    koi.closeDialog()
    g_dialogOpen = false

  koi.endDialog()

# }}}

# }}}

# {{{ renderUI*()
proc renderUI*() =
  if g_defaultTheme == nil:
    g_defaultTheme = koi.getTheme()

  koi.setTheme(koi.makeTheme(g_palette))

  koi.beginFrame()

  vg.beginPath()
  vg.rect(0, 0, koi.winWidth(), koi.winHeight())
  vg.fillColor(koi.getDefaultDialogStyle().box.fillColors.normal)
  vg.fill()

  renderPaletteBar()

  let
    y  = PaletteBarHeight + Margin
    h  = koi.winHeight() - y - Margin
    x1 = Margin
    x2 = x1 + ColumnWidth + Margin
    x3 = x2 + ColumnWidth + Margin

  renderWidgetColumn(x1, y)

  koi.label(x2, y, ColumnWidth, 22, "Text area")
  koi.textArea(x2, y + 29, ColumnWidth, 130, g_area)
  koi.textArea(x2, y + 171, ColumnWidth, 60, g_area, disabled=true)
  drawPreviews(x2, y + 255)

  renderPanel(x3, y, min(h, 500))

  if g_dialogOpen:
    renderDialog()

  koi.endFrame()

# }}}
# {{{ loadData()
proc loadData(vg: NVGContext) =
  if vg.createFont("sans", "data/Roboto-Regular.ttf") == NoFont:
    quit "Could not load regular font.\n"

  if vg.createFont("sans-bold", "data/Roboto-Bold.ttf") == NoFont:
    quit "Could not load bold font.\n"

# }}}
# {{{ Window

# {{{ renderFrame()
proc renderFrame(win: Window) =
  if win.iconified: return
  renderUI()
  glfw.swapBuffers(win)

# }}}
# {{{ createWindow()
proc createWindow(): Window =
  var cfg = DefaultOpenglWindowConfig

  cfg.size      = (w: 960, h: 760)
  cfg.title     = "Koi palette test"
  cfg.resizable = true
  cfg.visible   = false

  cfg.bits = (r: 8'i32.some, g: 8'i32.some, b: 8'i32.some,
              a: 8'i32.some, stencil: 8'i32.some, depth: 16'i32.some)

  cfg.nMultiSamples = 4

  when defined(macosx):
    cfg.version       = glv32
    cfg.forwardCompat = true
    cfg.profile       = opCoreProfile

  newWindow(cfg)

# }}}
# {{{ main()
proc main() =
  glfw.initialize()
  g_window = createWindow()

  nvgInit(getProcAddress)
  vg = nvgCreateContext({nifStencilStrokes, nifAntialias})

  if not gladLoadGL(getProcAddress):
    quit "Error initialising OpenGL"

  loadData(vg)
  koi.init(vg, getProcAddress)

  g_window.windowPositionCb  = proc (win: Window, pos: tuple[x, y: int32]) =
    renderFrame(win)
  g_window.framebufferSizeCb = proc (win: Window, res: tuple[w, h: int32]) =
    renderFrame(win)

  wrapper.showWindow(g_window.getHandle())

  while not g_window.shouldClose:
    if koi.shouldRenderNextFrame(): glfw.pollEvents()
    else: glfw.waitEvents()
    renderFrame(g_window)

  koi.deinit()
  nvgDeleteContext(vg)
  glfw.terminate()

# }}}

# }}}

when isMainModule:
  main()

# vim: et:ts=2:sw=2:fdm=marker
