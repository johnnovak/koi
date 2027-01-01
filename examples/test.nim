import std/lenientops
import std/options
import std/strformat

import glad/gl
import glfw
from glfw/wrapper import showWindow
import nanovg

import koi


# Global NanoVG context
var vg*: NVGContext


### UI DATA ################################################

type Fruits = enum
  fOrange    = "Orange"
  fBanana    = "Banana"
  fBlueberry = "Blueberry"
  fApricot   = "Apricot"
  fApple     = "Apple"

type ImageType = enum
  itPng     = "PNG"
  itJpg     = "JPG"
  itOpenExr = "OpenEXR"

var
  scrollBarVal1 = 30.0
  scrollBarVal2 = 0.0
  scrollBarVal3 = 50.0
  scrollBarVal4 = 0.0
  scrollBarVal5 = 50.0

  sliderVal1 = 50.0
  sliderVal2 = -20.0
  sliderVal3 = 30.0
  sliderVal4 = -20.0

  toggleButtonVal1 = false
  toggleButtonVal2 = true

  checkBoxVal1 = true
  checkBoxVal2 = false

  multiRadioButtonsSeqVal = @[2]
  multiRadioButtonsEnumVal = {fOrange, fApricot}

  radioButtonsVal1 = itJpg
  customRadioButtonsVal1 = 1
  customRadioButtonsVal2 = 1
  customGridRadioButtonsVal = 1

  customVertRadioButtonsVal = 1
  customVertGridRadioButtonsVal = 1

  dropDownVal1 = Fruits(0)
  dropDownVal2 = 0
  dropDownVal3 = 3
  dropDownTopRight = 0
  dropDownBottomLeft = 0
  dropDownBottomRight = 0

#  textFieldVal1 = ""
#  textFieldVal2 = "Nobody expects the Spanish Inquisition!"
#  textFieldVal3 = "Raw text field"
#
  textFieldVal1 = "Some text"
  textFieldVal2 = "Look behind—you! A three-headed monkey!"
  textFieldVal3 = "42"
  textFieldVal4 = "Can't edit this"

  textAreaVal1 = "A merry little surge of electricity piped by automatic alarm from the mood organ beside his bed awakened Rick Deckard. Surprised—it always surprised him to find himself awake without prior notice—he rose from the bed, stood up in his multicolored pajamas, and stretched.\n\nNow, in her bed, his wife Iran opened her gray, unmerry eyes, blinked, then groaned and shut her eyes again.     A merry little surge of electricity piped by automatic alarm from the mood organ beside his bed awakened Rick Deckard. Surprised—it always surprised him to find himself awake without prior notice—he rose from the bed, stood up in his multicolored pajamas, and stretched.\n\nNow, in her bed, his wife Iran opened her gray, unmerry eyes, blinked, then groaned and shut her eyes again."

  dialogOpen    = false
  dialogSection = true
  dialogFruit   = Fruits(0)

  dialogCheckBoxVals: array[12, bool]

  testImage = NoImage

  useLightTheme = false

############################################################

proc createWindow(): Window =
  var cfg           = DefaultOpenglWindowConfig
  cfg.size          = (w: 1000, h: 800)
  cfg.title         = "Koi Test"
  cfg.resizable     = true
  cfg.visible       = true
  cfg.bits          = (r: 8'i32.some, g: 8'i32.some, b: 8'i32.some, a: 8'i32.some, stencil: 8'i32.some, depth: 16'i32.some)
  cfg.nMultiSamples = 4
#  cfg.decorated     = false
#  cfg.focusOnShow   = true
#  cfg.transparentFramebuffer = true

  when defined(macosx):
    cfg.version = glv32
    cfg.forwardCompat = true
    cfg.profile = opCoreProfile

  newWindow(cfg)


proc loadData(vg: NVGContext) =
  let regularFont = vg.createFont("sans", "data/Roboto-Regular.ttf")
  if regularFont == NoFont:
    quit "Could not load regular italic.\n"

  let boldFont = vg.createFont("sans-bold", "data/Roboto-Bold.ttf")
  if boldFont == NoFont:
    quit "Could not load bold font.\n"


proc setTheme(light: bool) =
  let palette = if light: koi.getLightPalette() else: koi.getDarkPalette()

  koi.setTheme(koi.makeTheme(palette))


proc renderUI*() =
  koi.beginFrame()

  # Theme switch
  #
  # It comes before the other widgets, so they use the new theme right away
  let oldUseLightTheme = useLightTheme

  koi.toggleButton(780, 620, 110, 22, useLightTheme, label = "Light theme",
                   tooltip = "Switch between the dark and the light theme")

  if useLightTheme != oldUseLightTheme:
    setTheme(useLightTheme)

  vg.beginPath()
  vg.rect(0, 0, koi.winWidth(), koi.winHeight())
  vg.fillColor(if useLightTheme: koi.getLightPalette().background
               else: gray(0.3))
  vg.fill()

  let
    w = 110.0
    h = 22.0
    pad = h + 8
  var
    x = 100.0
    y = 70.0

  var labelStyle = getDefaultLabelStyle()
  labelStyle.fontSize      = 15.0
  labelStyle.colors.normal = if useLightTheme: gray(0.2) else: gray(0.8)

#  vg.scissor(0, 0, 630, 100)

  koi.label(x, y, 200, h, "Koi widget tests", style = labelStyle)

  # Buttons
  y += pad
  if koi.button(x, y, w, h, "Start", tooltip = "I am the first!"):
    echo "button 1 pressed"

  y += pad
  if koi.button(x, y, w, h, "Stop (very long text)", tooltip = "Middle one..."):
    echo "button 2 pressed"

  y += pad
  if koi.button(x, y, w, h, "Disabled", tooltip = "This is a disabled button",
                disabled = true):
    echo "button 3 pressed"

  # ScrollBars

  y += pad * 2
  koi.horizScrollBar(
    x, y, w * 1.5, h,
    startVal = 0, endVal = 100,
    scrollBarVal1,
    tooltip = "Horizontal ScrollBar 1",
    thumbSize = 20, clickStep = 10.0)

  y += pad
  koi.horizScrollBar(
    x, y, w * 1.5, h ,
    startVal = 0, endVal = 1,
    scrollBarVal2,
    tooltip = "Horizontal ScrollBar 2",
    thumbSize = -1, clickStep = -1)

  koi.vertScrollBar(
    320, 60, h, 140,
    startVal = 0.0, endVal = 100,
    scrollBarVal3,
    tooltip = "Vertical ScrollBar 1",
    thumbSize = 20, clickStep = 10)

  koi.vertScrollBar(
    350, 60, h, 140,
    startVal = 1, endVal = 0,
    scrollBarVal4,
    tooltip = "Vertical ScrollBar 2",
    thumbSize = -1, clickStep = -1)

  y += pad
  koi.horizScrollBar(
    x, y, w * 1.5, h,
    startVal = 100, endVal = 0,
    scrollBarVal5,
    tooltip = "Horizontal ScrollBar 3",
    thumbSize = 20, clickStep = 10.0)

  # Sliders

  y += pad * 2
  koi.horizSlider(
    x, y, w * 1.5, h,
    startVal = 0, endVal = 100,
    sliderVal1,
    tooltip = "Horizontal Slider 1")

  y += pad
  koi.horizSlider(
    x, y, w * 1.5, h,
    startVal = 50, endVal = -30,
    sliderVal2,
    tooltip = "Horizontal Slider 2")

  koi.vertSlider(
    320, 460, h, 120,
    startVal = 0, endVal = 100,
    sliderVal3,
    tooltip = "Vertical Slider 1")

  koi.label(300, 590, w, h, fmt"{sliderVal3:.3f}", style = labelStyle)

  koi.vertSlider(
    400, 460, h, 120,
    startVal = 50, endVal = -30,
    sliderVal4,
    tooltip = "Vertical Slider 2")

  koi.label(380, 590, w, h, fmt"{sliderVal4:.3f}", style = labelStyle)

  # dropDowns

  y += pad * 2
  koi.dropDown(
    x, y, w, h,
    dropDownVal1,
    tooltip = "Select a fruit")

  koi.dropDown(
    280, y, w, h,
    items = @["Red", "Green", "Blue", "Yellow", "Purple (with little yellow dots)"],
    dropDownVal2,
    tooltip = "Select a colour")

  koi.dropDown(
    430, y, w, h,
    items = @["This", "dropDown", "Is", "Disabled"],
    dropDownVal3,
    tooltip = "Disabled dropDown",
    disabled = true)

  koi.dropDown(
    koi.winWidth() - (w+10), 20, w, h,
    items = @["Red", "Green", "Blue", "Yellow", "Purple (with little yellow dots)"],
    dropDownTopRight,
    tooltip = textAreaVal1)

  koi.dropDown(
    koi.winWidth() - (w+10), koi.winHeight() - 40, w, h,
    items = @["Red", "Green", "Blue", "Yellow", "Purple (with little yellow dots)"],
    dropDownBottomRight,
    tooltip = textAreaVal1)

  koi.dropDown(
    10, koi.winHeight() - 40, w, h,
    items = @[
      "Red1", "Green1", "Blue1", "Yellow1", "Purple1 (with little yellow dots)",
      "Red2", "Green2", "Blue2", "Yellow2", "Purple2 (with little yellow dots)",
      "Red3", "Green3", "Blue3", "Yellow3", "Purple3 (with little yellow dots)",
      "Red4", "Green4", "Blue4", "Yellow4", "Purple4 (with little yellow dots)"
    ],
    dropDownBottomLeft,
    tooltip = textAreaVal1)

  # Text fields
  y += pad * 2
  koi.textField(
    x, y, w * 1.0, h, textFieldVal1, tooltip = "Text field 1")

  y += pad
  koi.textField(
    x, y, w * 1.5, h, textFieldVal2, tooltip = "Text field 2")

  y += pad
  koi.rawTextField(
    x, y, w * 1.0, h, textFieldVal3, tooltip = "Text field 3")

  # Checkboxes
  y += pad * 2
  koi.checkBox(
    x, y, h, checkBoxVal1, tooltip = "CheckBox 1")

  koi.checkBox(
    x + 30, y, h, checkBoxVal2, tooltip = "CheckBox 2")

  # Radio buttons (horiz)
  y += pad * 2
  koi.radioButtons(
    x, y, 150, h+2,
    radioButtonsVal1,
    tooltips = @["Save PNG image", "Save JPG image", "Save EXR image"])

  y += pad
  koi.multiRadioButtons(
    x, y, 220, h+2,
    labels = @["One", "Two", "The Third Option"],
    multiRadioButtonsSeqVal,
    tooltips = @["First (1)", "Second (2)", "Third (3)"])

  koi.multiRadioButtons(
    x+300, y, 400, h+2,
    multiRadioButtonsEnumVal,
    tooltips = @["First (1)", "Second (2)", "Third (3)"]
  )

  # Custom drawn radio buttons
  var radioButtonsDrawProc: RadioButtonsDrawProc =
    proc (vg: NVGContext,
          id: ItemId, x, y, w, h: float,
          buttonIdx, numButtons: Natural, label: string,
          state: WidgetState, style: RadioButtonsStyle) =

      var bgCol = hsl(0.08 * buttonIdx, 0.6, 0.5)

      if state in {wsHover, wsActiveHover}:
        bgCol = bgCol.lerp(white(), 0.3)
      if state == wsDown:
        bgCol = bgCol.lerp(black(), 0.3)

      const Pad = 4

      vg.beginPath()
      vg.fillColor(bgCol)
      vg.rect(x, y, w-Pad, h-Pad)
      vg.fill()

      vg.fillColor(black(0.7))
      vg.setFont(14.0, horizAlign=haCenter)
      discard vg.text(x + (w-Pad)*0.5, y + h*0.5, label)

      if state in {wsActive, wsActiveHover, wsActiveDown}:
        vg.strokeColor(rgb(1.0, 0.4, 0.4))
        vg.strokeWidth(2)
        vg.stroke()

  koi.radioButtons(
    500, 100, 150, 30,
    labels = @["1", "2", "3", "4"],
    customRadioButtonsVal1,
    tooltips = @["First (1)", "Second (2)", "Third (3)", "Fourth (4)"],
    drawProc=radioButtonsDrawProc.some
  )

  koi.radioButtons(
    500, 160, 30, 30,
    labels = @["1", "2", "3", "4"],
    customRadioButtonsVal2,
    tooltips = @["First (1)", "Second (2)", "Third (3)", "Fourth (4)"],
    layout=RadioButtonsLayout(kind: rblGridHoriz, itemsPerRow: 4),
    drawProc=radioButtonsDrawProc.some
  )

  koi.radioButtons(
    500, 220, 30, 30,
    labels = @["1", "2", "3", "4", "5", "6", "7", "8", "9", "A", "B"],
    customGridRadioButtonsVal,
    tooltips = @[],
    layout=RadioButtonsLayout(kind: rblGridHoriz, itemsPerRow: 4),
    drawProc=radioButtonsDrawProc.some
  )

  # Radio buttons (vert)
  koi.radioButtons(
    700, 100, 30, 30,
    labels = @["1", "2", "3", "4"],
    customVertRadioButtonsVal,
    tooltips = @["First (1)", "Second (2)", "Third (3)", "Fourth (4)"],
    layout=RadioButtonsLayout(kind: rblGridVert, itemsPerColumn: 4),
    drawProc=radioButtonsDrawProc.some
  )

  koi.radioButtons(
    770, 100, 30, 30,
    labels = @["1", "2", "3", "4", "5", "6", "7", "8", "9", "A", "B",],
    customVertGridRadioButtonsVal,
    tooltips = @[],
    layout=RadioButtonsLayout(kind: rblGridVert, itemsPerColumn: 4),
    drawProc=radioButtonsDrawProc.some
  )


  koi.textArea(
    650, 300, 300, 225, textAreaVal1, tooltip = "Text area 1")

  # Toggle buttons
  koi.toggleButton(500, 340, w, h, toggleButtonVal1,
                   label = "Off", labelActive = "On",
                   tooltip = "Toggle button 1")

  koi.toggleButton(500, 370, w, h, toggleButtonVal2,
                   label = "Disabled", tooltip = "Disabled toggle button",
                   disabled = true)

  # Disabled text field
  koi.textField(500, 470, w, h, textFieldVal4,
                tooltip = "Disabled text field", disabled = true)

  # Image
  if testImage == NoImage:
    var pixels = @[
      200'u8, 80, 80, 255,    80, 200, 80, 255,
      80, 80, 200, 255,       200, 200, 80, 100
    ]
    testImage = vg.createImageRGBA(2, 2, {ifNearest}, pixels)

  koi.image(500, 510, 100, 60,
            vg.imagePattern(500, 510, 100, 60, 0, testImage, 1.0))

  # Multi-line label
  var multiLineLabelStyle = getDefaultLabelStyle()

  multiLineLabelStyle.multiLine       = true
  multiLineLabelStyle.vertAlignFactor = 0.2

  koi.label(650, 540, 300, 60,
            "A longer label that doesn't fit into a single line, so it is " &
            "wrapped.\nThis is on a new line.",
            style = multiLineLabelStyle)

  # Dialog
  if koi.button(650, 620, w, h, "Open dialog"):
    dialogOpen = true

  if dialogOpen:
    koi.beginDialog(320, 300, "Test dialog")

    koi.beginScrollView(x=10, y=40, w=300, h=200)

    var ap = DefaultAutoLayoutParams

    ap.rowWidth = 300
    ap.rightPad = 16

    koi.initAutoLayout(ap)

    if koi.sectionHeader("Options", dialogSection):
      koi.label("Fruit")
      koi.dropDown(dialogFruit)

      for i in 0..dialogCheckBoxVals.high:
        koi.setNextId(fmt"dialogCheckBox{i}")
        koi.label(fmt"Option {i+1}")
        koi.checkBox(dialogCheckBoxVals[i])

    koi.endScrollView()

    if koi.button(200, 260, w, h, "Close", tooltip = "Close the dialog"):
      koi.closeDialog()
      dialogOpen = false

    koi.endDialog()

  # Menu

  x = 70.0
  y = 20.0

#[
  case menuBar(x, y, 500, h, names = @["File", "Edit", "Help"]):
  of "File":
    if menuParentItem("&New", some(mkKeyEvent(keyN, {mkSuper}))):
      if menuItem("&General"):       echo "File -> New -> General"
      if menuItem("2&D Animation"):  echo "File -> New -> 2D Animation"
      if menuItem("&Sculpting"):     echo "File -> New -> Sculpting"
      if menuItem("&VFX"):           echo "File -> New -> VFX"
      if menuItem("Video &Editing"): echo "File -> New -> Video Editing"

    if menuItem("&Open...", some(mkKeyEvent(keyO, {mkSuper}))):
      echo "File -> Open"

    if menuParentItem("Open &Recent...",
                   some(mkKeyEvent(keyO, {mkShift, mkSuper}))):
      discard menuItem("No recent files", disabled = true)

    if menuItem("Revert", shortcut = none(KeyEvent), disabled = true,
             tooltip = "Reload the saved file."):
      echo "File -> Revert"

    if menuParentItem("Recover", shortcut = none(KeyEvent)):
      if menuItem("&Last Session", tooltip = "Open the last closed file."):
        echo "File -> Revert"

      if menuItem("&Auto Save",
                  tooltip = "Open an automatically saved file to recover it."):
        echo "File -> Revert"

    menuItemSeparator()

    if menuItem("&Save", some(mkKeyEvent(keyO, {mkSuper})),
                tooltip = "Save the current file."):
      echo "File -> Save"

    if menuItem("Save &As...", some(mkKeyEvent(keyO, {mkShift, mkSuper})),
                tooltip = "Save the current file in the desired location."):
      echo "File -> Save As"

    if menuItem("Save &Copy...",
                tooltip = "Save the current file in the desired location."):
      echo "File -> Save Copy"

    menuItemSeparator()

    if menuItem("&Quit", some(mkKeyEvent(keyQ, {mkSuper})),
                tooltip = "Quit the program."):
      echo "File -> Save Copy"

  of "Edit":
    if menuItem("&Undo", some(mkKeyEvent(keyZ, {mkSuper}))):
      echo "Edit -> Undo"

    if menuItem("&Redo", some(mkKeyEvent(keyZ, {mkShift, mkSuper}))):
      echo "Edit -> Redo"

    menuItemSeparator()

    if menuItem("Undo &History..."): echo "Edit -> Undo History"

  of "Help":
    if menuItem("&Manual"):    echo "Help -> Manual"
    if menuItem("&Tutorials"): echo "Help -> Tutorials"
    if menuItem("&Support"):   echo "Help -> Support"

    menuItemSeparator()

    if menuItem("Save System &Info"): echo "Help -> Save System Info"

  else: discard
]#

  ############################################################

  koi.endFrame()


proc renderFrame(win: Window, res: tuple[w, h: int32] = (0,0)) =
  if win.iconified: return
  renderUI()
  glfw.swapBuffers(win)

proc windowPosCb(win: Window, pos: tuple[x, y: int32]) =
  renderFrame(win)

proc framebufSizeCb(win: Window, size: tuple[w, h: int32]) =
  renderFrame(win)

proc init(): Window =
  glfw.initialize()

  var win = createWindow()

  nvgInit(getProcAddress)
  vg = nvgCreateContext({nifStencilStrokes, nifAntialias, nifDebug})

  if not gladLoadGL(getProcAddress):
    quit "Error initialising OpenGL"

  loadData(vg)

  koi.init(vg, getProcAddress)
#  koi.setScale(1.2)

  win.windowPositionCb = windowPosCb
  win.framebufferSizeCb = framebufSizeCb

  win.pos = (400, 150)
  wrapper.showWindow(win.getHandle())

  result = win


proc cleanup() =
  koi.deinit()
  nvgDeleteContext(vg)
  glfw.terminate()


proc main() =
  let win = init()

  while not win.shouldClose:
    if koi.shouldRenderNextFrame():
      glfw.pollEvents()
    else:
      glfw.waitEvents()
    renderFrame(win)

  cleanup()


when isMainModule:
  main()

# vim: et:ts=2:sw=2:fdm=marker
