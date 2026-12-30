# Renders fixed scenes that cover every widget in its various states.
#
# Build with "nim scenes", then run from the project root:
#
#   tests/scenes capture DIR
#   tests/scenes compare DIR [OUT]
#
# See harness.nim for the details.

import std/math
import std/options
import std/strformat

import glfw
import nanovg

import harness
import koi
import koi/drawlist

# {{{ Scenes

proc uiScene(name: string, ui: proc ()) =
  scene(name, proc () =
    koi.beginFrame()

    vg.beginPath()
    vg.rect(0, 0, koi.winWidth(), koi.winHeight())
    vg.fillColor(gray(0.3))
    vg.fill()

    ui()

    koi.endFrame()
  )

const DefaultShortcutMode = when defined(windows):  smWindows
                            elif defined(macosx): smMac
                            else:                 smLinux

const SelectAllMods = if DefaultShortcutMode == smMac: {mkSuper}
                      else: {mkCtrl}

const LongText =
  "A merry little surge of electricity piped by automatic " &
  "alarm from the mood organ beside his bed awakened Rick Deckard.\n\n" &
  "Surprised—it always surprised him to find himself awake without prior " &
  "notice—he rose from the bed, stood up in his multicolored pajamas, and " &
  "stretched.\nNow, in her bed, his wife Iran opened her gray, unmerry " &
  "eyes, blinked, then groaned and shut her eyes again."

type Fruit = enum
  fOrange = "Orange"
  fBanana = "Banana"
  fApple  = "Apple"

# {{{ Buttons
proc buttonScenes() =
  var
    t1 = false
    t2 = true
    c1 = false
    c2 = true

    radio  = 1
    multi  = @[0, 2]
    grid   = 4
    custom = 1

  var labelRight = getDefaultLabelStyle()

  labelRight.align = haRight
  labelRight.color = white()

  var labelMulti = getDefaultLabelStyle()

  labelMulti.multiLine       = true
  labelMulti.align           = haCenter
  labelMulti.vertAlignFactor = 0.15

  var labelMultiLeft = getDefaultLabelStyle()

  labelMultiLeft.multiLine       = true
  labelMultiLeft.vertAlignFactor = 0.15

  var bs = getDefaultButtonStyle()

  bs.strokeWidth      = 2.0
  bs.strokeColor      = red()
  bs.strokeColorHover = green()

  var cs = getDefaultCheckBoxStyle()

  cs.iconActive   = "X"
  cs.iconInactive = "-"
  cs.strokeWidth  = 1.0

  let customDraw: RadioButtonsDrawProc =
    proc (vg: NVGContext, id: ItemId, x, y, w, h: float,
          buttonIdx, numButtons: Natural, label: string,
          state: WidgetState, style: RadioButtonsStyle) =
      vg.beginPath()
      vg.fillColor(hsl(0.1 * buttonIdx.float, 0.6, 0.5))
      vg.rect(x, y, w-4, h-4)
      vg.fill()

      if state in {wsActive, wsActiveHover, wsActiveDown}:
        vg.strokeColor(white())
        vg.strokeWidth(2)
        vg.stroke()

  proc ui() =
    koi.label(10, 10, 100, 22, "Left label")
    koi.label(120, 10, 100, 22, "Right label", style=labelRight)
    koi.label(230, 10, 60, 22, "Clipped long label")
    koi.label(300, 10, 100, 22, "Disabled", state=wsDisabled)
    koi.label(10, 330, 200, 80, "Multi-line label that wraps\nto a few lines",
              style=labelMulti)
    koi.label(230, 330, 120, 80, "Left aligned label that wraps",
              style=labelMultiLeft)
    koi.label(410, 10, 60, 22, "")

    discard koi.button(10, 40, 110, 22, "Button", tooltip="Tooltip")
    discard koi.button(130, 40, 110, 22, "Disabled", disabled=true)
    discard koi.button(250, 40, 110.4, 22.3, "Stroked", style=bs)
    discard koi.button(370, 40, 60, 22, "Very long text")
    # Overlaps the first button
    discard koi.button(100, 50, 25, 22, "o")

    koi.toggleButton(10, 80, 110, 22, t1, "Off", "On")
    koi.toggleButton(130, 80, 110, 22, t2, "Off", "On")
    koi.toggleButton(250, 80, 110, 22, t2, "Disabled", disabled=true)

    koi.checkBox(10, 120, 22, c1)
    koi.checkBox(40, 120, 22, c2, style=cs)
    koi.checkBox(70, 120, 22, c1, style=cs)
    koi.checkBox(100, 120, 22, c2, disabled=true, style=cs)

    koi.radioButtons(10, 160, 200, 24, @["One", "Two", "Three"], radio)
    koi.multiRadioButtons(230, 160, 200, 24, @["A", "B", "C", "D"], multi)
    koi.radioButtons(10, 200, 40, 24, @["1", "2", "3", "4", "5", "6", "7"],
                     grid, layout=RadioButtonsLayout(kind: rblGridHoriz,
                                                     itemsPerRow: 3))
    koi.radioButtons(200, 200, 40, 24, @["1", "2", "3", "4", "5", "6", "7"],
                     grid, layout=RadioButtonsLayout(kind: rblGridVert,
                                                     itemsPerColumn: 3))
    koi.radioButtons(350, 200, 120, 30, @["1", "2", "3", "4"], custom,
                     drawProc=customDraw.some)

  uiScene("buttons", ui)
  shot("normal")
  moveTo(20, 50);   shot("button-hover")
  press();          shot("button-down")
  release()
  moveTo(110, 55);  shot("button-overlap")
  moveTo(200, 50);  shot("button-disabled-hover")
  moveTo(300, 50);  shot("button-stroke-hover")
  moveTo(20, 90);   shot("toggle-hover")
  press();          shot("toggle-down")
  release();        shot("toggle-on-hover")
  click(20, 130);   shot("checkbox-on-hover")
  moveTo(180, 170); shot("radio-hover")
  press();          shot("radio-down")
  release()
  click(260, 170);  shot("multiradio")
  click(100, 210);  shot("radio-grid")
  click(400, 210);  shot("radio-custom")

# }}}
# {{{ Custom drawing
proc customDrawScenes() =
  proc drawState(vg: NVGContext, x, y, w, h: float, state: WidgetState) =
    vg.beginPath()
    vg.rect(x, y, w, h)
    vg.fillColor(hsl(0.1 * state.ord.float, 0.6, 0.5))
    vg.fill()

  proc drawText(vg: NVGContext, x, y: float, text: string) =
    vg.setFont(14, horizAlign=haLeft)
    vg.fillColor(white())
    discard vg.text(x, y, text)

  let drawButton: ButtonDrawProc =
    proc (vg: NVGContext, id: ItemId, x, y, w, h: float, label: string,
          state: WidgetState, style: ButtonStyle) =
      vg.drawState(x, y, w, h, state)
      vg.drawText(x+5, y + h*0.5, label)

  let drawToggleButton: ToggleButtonDrawProc =
    proc (vg: NVGContext, id: ItemId, x, y, w, h: float, label: string,
          state: WidgetState, style: ToggleButtonStyle) =
      vg.drawState(x, y, w, h, state)
      vg.drawText(x+5, y + h*0.5, label)

  let drawCheckBox: CheckBoxDrawProc =
    proc (vg: NVGContext, id: ItemId, x, y, w: float, checked: bool,
          state: WidgetState, style: CheckBoxStyle) =
      vg.drawState(x, y, w, w, state)
      vg.drawText(x+5, y + w*0.5, if checked: "+" else: "-")

  var
    toggle = false
    check  = false

  proc ui() =
    discard koi.button(10, 10, 100, 22, "Button", drawProc=drawButton.some)

    koi.toggleButton(10, 40, 100, 22, toggle, "Off", "On",
                     drawProc=drawToggleButton.some)

    koi.checkBox(10, 70, 22, check, drawProc=drawCheckBox.some)

  uiScene("custom-draw", ui)
  shot("normal")
  moveTo(20, 20); shot("button-hover")
  press();        shot("button-down")
  release()
  moveTo(20, 50); shot("toggle-hover")
  press();        shot("toggle-down")
  release();      shot("toggle-on")
  moveTo(20, 80)
  press();        shot("checkbox-down")
  release();      shot("checkbox-on")

# }}}
# {{{ Sliders & scroll bars
proc valueScenes() =
  var
    h1 = 30.0
    h2 = 0.0
    h3 = 100.0

    v1 = 60.0

    s1 = 0.0
    s2 = 3.0
    s3 = 50.0
    s4 = 98.0
    s5 = 100.0

    g1 = 2.0
    g2 = 50.0
    g3 = 99.0

    vs = 40.0

  var ss = getDefaultSliderStyle()

  ss.trackStrokeWidth  = 1.0
  ss.trackStrokeColor  = white()
  ss.trackCornerRadius = 4.0
  ss.valueCornerRadius = 4.0
  ss.valueSuffix       = "%"

  var sbs = getDefaultScrollBarStyle()

  sbs.trackStrokeWidth = 1.0
  sbs.thumbStrokeWidth = 2.0
  sbs.thumbStrokeColor = white()

  var fade = getDefaultScrollBarStyle()
  fade.autoFade = true

  proc ui() =
    koi.horizScrollBar(10, 10, 200, 22, 0, 100, h1, thumbSize=20,
                       clickStep=10, tooltip="Scroll")
    koi.horizScrollBar(10, 40, 200, 22, 0, 100, h2)
    koi.horizScrollBar(10, 70, 200, 22, 100, 0, h3, thumbSize=20, style=sbs)
    koi.vertScrollBar(230, 10, 22, 120, 0, 100, v1, thumbSize=20)
    koi.vertScrollBar(270, 10, 22, 120, 0, 100, v1, thumbSize=20, style=fade)

    koi.horizSlider(10, 120, 200, 22, 0, 100, s1, label="Zero")
    koi.horizSlider(10, 150, 200, 22, 0, 100, s2)
    koi.horizSlider(10, 180, 200, 22, 0, 100, s3, label="Half")
    koi.horizSlider(10, 210, 200, 22, 0, 100, s4)
    koi.horizSlider(10, 240, 200, 22, 0, 100, s5)

    koi.horizSlider(10, 280, 200, 20, 0, 100, g1, style=ss)
    koi.horizSlider(10, 300, 200, 20, 0, 100, g2, style=ss)
    koi.horizSlider(10, 320, 200, 20, 0, 100, g3, style=ss)
    koi.horizSlider(10, 350, 200, 20, 0, 100, g2, style=ss)

    koi.vertSlider(320, 10, 22, 120, 0, 100, vs)
    koi.vertSlider(360, 10, 22, 120, 0, 100, vs, style=ss)

  uiScene("values", ui)
  shot("normal")
  moveTo(80, 20);   shot("scrollbar-hover")
  press()
  moveTo(120, 20);  shot("scrollbar-drag")
  release();        shot("scrollbar-released")
  moveTo(300, 60);  shot("scrollbar-fade")
  moveTo(50, 190);  shot("slider-hover")
  press()
  moveTo(90, 190);  shot("slider-drag")
  release();        shot("slider-released")
  click(50, 160);   frame()
  shot("slider-edit")
  queueKey(keyEnter)
  shot("slider-edit-ending")
  shot("slider-edit-done")
  moveTo(330, 60)
  press()
  moveTo(330, 40);  shot("vert-slider-drag")
  release()

# }}}
# {{{ Slider bars
proc sliderBarScenes() =
  var vals = [0.0, 1.0, 2.0, 3.0, 5.0, 8.0,
              50.0, 92.0, 95.0, 97.0, 99.0, 100.0]

  var ss = getDefaultSliderStyle()

  ss.trackStrokeWidth = 1.0
  ss.trackStrokeColor = white()

  proc ui() =
    for i in 0..vals.high:
      let y = 10 + i.float * 25

      # The default corner radius is more than half the height of the lower
      # bars
      koi.horizSlider(10,  y, 100, 22, 0, 100, vals[i])
      koi.horizSlider(120, y, 100, 17, 0, 100, vals[i])
      koi.horizSlider(230, y, 100, 17, 0, 100, vals[i], style=ss)

  uiScene("slider-bars", ui)
  shot("normal")

# }}}
# {{{ Dragging
proc dragScenes() =
  var
    h1 = 30.0
    h2 = 30.0
    v1 = 30.0
    v2 = 30.0

    s1 = 30.0
    s2 = 30.0
    s3 = 30.0

  proc ui() =
    koi.horizScrollBar(10, 10, 200, 22, 0, 100, h1, thumbSize=20, clickStep=10)
    koi.horizScrollBar(10, 40, 200, 22, 100, 0, h2, thumbSize=20, clickStep=10)
    koi.vertScrollBar(230, 10, 22, 200, 0, 100, v1, thumbSize=20, clickStep=10)
    koi.vertScrollBar(260, 10, 22, 200, 100, 0, v2, thumbSize=20, clickStep=10)

    koi.horizSlider(10, 70, 200, 22, 0, 100, s1)
    koi.horizSlider(10, 100, 200, 22, 100, 0, s2)
    koi.vertSlider(290, 10, 22, 200, 0, 100, s3)

  # The value moves slower if Shift is pressed, and even slower with Shift+Alt
  proc testFineDrag(name: string, x1, y1, dx, dy: float) =
    drag(x1, y1, x1 + dx, y1 + dy);     shot(name & "-drag")
    holdKey(keyLeftShift); frame()
    moveTo(x1 + dx*3, y1 + dy*3);       shot(name & "-fine-drag")
    holdKey(keyLeftAlt); frame()
    moveTo(x1 + dx*9, y1 + dy*9);       shot(name & "-ultra-fine-drag")
    releaseKey(keyLeftAlt)
    releaseKey(keyLeftShift); frame();  shot(name & "-drag-again")
    release()

  # Holding down the button moves the thumb until it's under the cursor
  proc testTrackClick(name: string, x, y: float) =
    moveTo(x, y)
    press()
    frame();                    shot(name & "-track-click")
    wait(0.4); wait(0.1);       shot(name & "-track-repeat")
    for _ in 1..10: wait(0.1)
    shot(name & "-track-end")
    release()

  uiScene("drag-scrollbar", ui)
  testFineDrag("horiz",          x1=80, y1=20, dx=20, dy=0)
  testFineDrag("horiz-inverted", x1=140, y1=50, dx = -20, dy=0)
  testFineDrag("vert",           x1=240, y1=75, dx=0, dy=20)
  testFineDrag("vert-inverted",  x1=270, y1=140, dx=0, dy = -20)

  testTrackClick("horiz",          x=20, y=20)
  testTrackClick("horiz-inverted", x=200, y=50)
  testTrackClick("vert",           x=240, y=200)
  testTrackClick("vert-inverted",  x=270, y=20)

  uiScene("drag-slider", ui)
  testFineDrag("horiz",          x1=50, y1=80, dx=20, dy=0)
  testFineDrag("horiz-inverted", x1=150, y1=110, dx = -20, dy=0)
  testFineDrag("vert",           x1=300, y1=150, dx=0, dy = -20)

# }}}
# {{{ Entering slider values
proc sliderEditScenes() =
  var value = 30.0

  proc ui() =
    koi.horizSlider(10, 10, 200, 22, 0, 100, value, label="Value")

  proc enter(s: string) =
    click(50, 20); frame()
    key(keyBackspace)
    typeText(s)
    key(keyEnter); frame(); frame()

  uiScene("slider-edit", ui)
  enter("42.5"); shot("valid")
  enter("101");  shot("too-large")
  enter("-1");   shot("too-small")
  enter("50")
  enter("abc");  shot("not-a-number")
  enter("");     shot("empty")

  click(50, 20); frame()
  typeText("70")
  key(keyEscape); frame()
  shot("cancelled")

  click(50, 20); frame()
  typeText("80")
  click(300, 300); frame()
  shot("click-outside")

# }}}
# {{{ Drop-downs
proc dropDownScenes() =
  var
    fruit = fBanana
    d1    = 0
    d2    = 2

  var items: seq[string]
  for i in 1..30: items.add(fmt"Item number {i}")

  proc ui() =
    koi.dropDown(10, 10, 110, 22, fruit, tooltip="Fruit")
    koi.dropDown(150, 10, 110, 22, items, d1)
    koi.dropDown(300, 10, 110, 22, items, d2, disabled=true)
    discard koi.button(10, 60, 110, 22, "Underneath")

  uiScene("dropdown", ui)
  shot("closed")
  moveTo(20, 20);   shot("hover")
  press();          shot("open")
  release()
  moveTo(60, 75);   shot("item-hover")
  press();          frame()
  shot("selected")
  release()

  click(200, 20);   frame()
  shot("long-open")
  moveTo(200, 100); shot("long-item-hover")
  scroll(-5);       shot("long-scrolled")
  moveTo(266, 100); shot("long-scrollbar-hover")

# }}}
# {{{ Drop-down size
proc dropDownSizeScenes() =
  var
    a = 0
    b = 0
    c = 9

  var items: seq[string]
  for i in 1..10: items.add(fmt"Item number {i}")

  proc ui() =
    let y = koi.winHeight()

    # Fits above, doesn't fit in either direction (more space below, then more
    # space above)
    koi.dropDown(10,  y-40, 110, 22, items, a)
    koi.dropDown(130, y*0.5 - 40, 110, 22, items, b)
    koi.dropDown(250, y*0.5 + 20, 110, 22, items, c)

  proc open(x, y: float) =
    click(x, y); frame()

  uiScene("dropdown-size", ui)
  let y = koi.winHeight()

  open(20, y-30);  shot("above")
  key(keyEscape);  frame()
  shot("escape")

  open(140, y*0.5 - 30);    shot("cropped-below")
  scroll(-20)
  moveTo(140, y*0.5 + 10);  shot("cropped-below-scrolled")
  press(); release();       shot("cropped-below-selected")

  open(260, y*0.5 + 30);    shot("cropped-above")
  moveTo(260, y*0.5 - 10);  shot("cropped-above-hover")
  moveTo(20, 20);           shot("moved-away")

# }}}
# {{{ Text
proc textScenes() =
  var
    t1 = "Some text"
    t2 = "Look behind you! A three-headed monkey! And quite a long text"
    t3 = "Raw text"
    t4 = "Disabled"

    empty = ""
    area  = LongText

  proc ui() =
    koi.textField(10, 10, 150, 22, t1, tooltip="Text field")
    koi.textField(10, 40, 150, 22, t2)
    koi.rawTextField(10, 70, 150, 22, t3)
    koi.textField(10, 100, 150, 22, t4, disabled=true)
    koi.textField(10, 130, 150, 22, empty)
    koi.textArea(200, 10, 220, 180, area)

  uiScene("text", ui)
  shot("normal")
  moveTo(20, 20);   shot("hover")
  click(20, 20);    shot("edit-all-selected")
  key(keyRight);    shot("edit-cursor-end")
  typeText("é!")
  shot("edit-typed")
  key(keyHome);     shot("edit-cursor-home")
  key(keyEnter);    frame()
  click(20, 50);    shot("edit-long")
  key(keyRight);    shot("edit-long-end")
  key(keyEscape);   frame()
  click(20, 80);    shot("edit-raw")
  key(keyEscape);   frame()
  click(20, 140);   shot("edit-empty")
  key(keyEscape);   frame()
  moveTo(250, 60);  shot("area-hover")
  click(250, 60);   shot("area-edit")
  key(keyDown, {mkShift})
  key(keyDown, {mkShift}); shot("area-selection")
  scroll(-3);       shot("area-scrolled")
  moveTo(414, 100); shot("area-scrollbar-hover")
  moveTo(250, 60)
  key(keyEscape);   shot("area-done")

  # Rows that end with a newline or a multi-byte character
  var
    newline   = "One\n\nThree\n"
    multiByte = "Café"
    longWord  = "éééééééééééééééééééééééééééééé"
    emptyArea = ""

  proc rowEndsUI() =
    koi.textArea(10,  10,  200, 100, newline)
    koi.textArea(230, 10,  200, 100, multiByte)
    koi.textArea(10,  130, 200, 100, longWord)
    koi.textArea(230, 130, 200, 100, emptyArea)

  uiScene("text-rows", rowEndsUI)
  shot("normal")
  click(100, 90);  key(keyA, SelectAllMods); shot("newline")
  key(keyEscape);  frame()
  click(400, 30);  shot("multi-byte")
  typeText("é");   shot("multi-byte-typed")
  key(keyEscape);  frame()
  click(100, 150); shot("long-word")
  key(keyEscape);  frame()
  click(300, 150); shot("empty")
  scroll(-1);      shot("empty-scrolled")

  # Rows that are narrower than a single character
  var narrow = "WW\nW"

  proc narrowUI() =
    koi.textArea(10, 10, 20, 100, narrow)

  uiScene("text-narrow", narrowUI)
  shot("normal")

# }}}
# {{{ Text editing shortcuts
proc shortcutScenes() =
  const
    Text     = "One two three"
    LongWord = "Abcdefghijklmnopqrstuvwxyz"

  var
    text = Text
    area = LongText

  proc ui() =
    koi.textField(10, 10, 150, 22, text)
    koi.textArea(200, 10, 300, 180, area)

  proc test(mode: ShortcutMode,
            lineStart, lineEnd, deleteToLineEnd: KeyShortcut) =

    let name = $mode

    text = Text
    area = LongText

    koi.setShortcuts(mode)

    uiScene("shortcuts-" & name, ui)
    click(20, 20)
    key(lineStart.key, lineStart.mods);             shot("line-start")
    key(lineEnd.key, lineEnd.mods);                 shot("line-end")
    key(lineStart.key, lineStart.mods + {mkShift}); shot("select-to-start")
    key(keyEscape); frame()

    click(250, 30)
    key(keyPageDown);            shot("page-down")
    key(keyPageUp);              shot("page-up")
    key(keyPageDown, {mkShift}); shot("select-page-down")
    key(keyEscape); frame()

    area = "One two\nThree"

    click(250, 30)
    key(lineStart.key, lineStart.mods)
    for _ in 1..3: key(keyRight)

    key(deleteToLineEnd.key, deleteToLineEnd.mods); shot("delete-to-line-end")
    key(keyEscape); frame()

    # Selecting to the end of a row that's wrapped inside of a word
    area = LongWord & LongWord & LongWord

    click(250, 30)
    key(lineStart.key, lineStart.mods)
    key(lineEnd.key, lineEnd.mods + {mkShift}); shot("select-to-wrapped-end")
    key(keyBackspace);                          shot("delete-wrapped-row")
    key(keyEscape); frame()

  test(smMac, lineStart=mkKeyShortcut(keyLeft, {mkSuper}),
              lineEnd=mkKeyShortcut(keyRight, {mkSuper}),
              deleteToLineEnd=mkKeyShortcut(keyDelete, {mkSuper}))

  test(smWindows, lineStart=mkKeyShortcut(keyHome),
                  lineEnd=mkKeyShortcut(keyEnd),
                  deleteToLineEnd=mkKeyShortcut(keyDelete, {mkCtrl, mkShift}))

  koi.setShortcuts(DefaultShortcutMode)

# }}}
# {{{ Text field editing
proc textFieldEditScenes() =
  const
    Ctrl      = {mkCtrl}
    Shift     = {mkShift}
    CtrlShift = {mkCtrl, mkShift}

  var
    text   = "One two, three_4 five"
    second = "Second"
    third  = "Third"

  proc ui() =
    koi.textField(10, 10, 150, 22, text)
    koi.textField(10, 40, 150, 22, second)
    koi.rawTextField(10, 70, 150, 22, third)

  # The default shortcuts depend on the platform
  koi.setShortcuts(smLinux)

  uiScene("textfield-keys", ui)
  click(20, 20)
  key(keyHome)
  key(keyRight, Ctrl);          shot("next-word")
  key(keyRight, Ctrl)
  key(keyRight, CtrlShift);     shot("select-next-word")
  key(keyLeft);                 shot("selection-start")
  key(keyLeft, CtrlShift);      shot("select-prev-word")
  key(keyRight);                shot("selection-end")
  key(keyRight, Shift)
  key(keyRight, Shift)
  key(keyLeft, Shift);          shot("select-chars")
  key(keyBackspace);            shot("delete-selection")
  key(keyDelete)
  key(keyBackspace);            shot("delete-chars")
  key(keyDelete, Ctrl);         shot("delete-next-word")
  key(keyBackspace, Ctrl);      shot("delete-prev-word")
  typeText("six seven")
  key(keyLeft, Ctrl)
  key(keyEnd, CtrlShift);       shot("select-to-end")
  key(keyC, Ctrl)
  key(keyHome, CtrlShift);      shot("select-to-start")
  key(keyHome, Ctrl)
  key(keyV, Ctrl);              shot("pasted")
  key(keyA, Ctrl)
  key(keyX, Ctrl);              shot("cut")
  key(keyV, Ctrl)
  key(keyLeft, Ctrl)
  key(keyDelete, CtrlShift);    shot("delete-to-end")
  key(keyBackspace, CtrlShift); shot("delete-to-start")

  key(keyEscape); frame()
  shot("cancelled")

  click(20, 20)
  key(keyTab);        frame(); shot("tab")
  key(keyTab);        frame(); shot("tab-raw")
  key(keyTab, Shift); frame(); shot("shift-tab")

  text = "Look behind you! A three-headed monkey!"

  uiScene("textfield-mouse", ui)
  click(20, 20); wait(1)
  moveTo(40, 20);  press(); shot("cursor")
  moveTo(70, 20);  shot("select")
  moveTo(20, 20);  shot("select-backwards")
  moveTo(140, 20); frame()
  moveTo(160, 20)
  for _ in 1..8: wait(0.2)
  shot("scroll-right")
  moveTo(120, 20)
  moveTo(20, 20); frame()
  moveTo(5, 20)
  for _ in 1..8: wait(0.2)
  shot("scroll-left")
  moveTo(60, 20); frame()
  release();      shot("released")

  wait(1)
  click(80, 20)
  press()
  moveTo(100, 20); shot("double-click")
  release();       shot("double-click-released")

  # The change is kept when clicking somewhere else
  typeText("X")
  click(300, 300); shot("click-outside")

  koi.setShortcuts(DefaultShortcutMode)

# }}}
# {{{ Text field constraints
proc constraintScenes() =
  const
    Length = TextFieldConstraint(
      kind: tckString, minLen: 3, maxLen: 6.Natural.some
    )
    Range = TextFieldConstraint(kind: tckInteger, minInt: 10, maxInt: 50)

  var
    text   = "Text"
    number = "20"

  proc ui() =
    koi.textField(10, 10, 150, 22, text, constraint=Length.some)
    koi.textField(10, 40, 150, 22, number, constraint=Range.some)

  proc enter(x, y: float, s: string) =
    click(x, y)
    key(keyBackspace)
    typeText(s)
    key(keyEnter); frame()

  uiScene("constraints", ui)
  enter(20, 20, "12345678"); shot("too-long")
  enter(20, 20, "ab");       shot("too-short")
  enter(20, 20, "  abc ");   shot("stripped")
  enter(20, 50, "9");        shot("too-small")
  enter(20, 50, "51");       shot("too-large")
  enter(20, 50, "+042");     shot("valid")
  enter(20, 50, "abc");      shot("not-a-number")

# }}}
# {{{ Text area editing
proc textAreaEditScenes() =
  const
    Ctrl      = {mkCtrl}
    Shift     = {mkShift}
    CtrlShift = {mkCtrl, mkShift}

    Text = "One two three four five\n\nsix seven eight nine ten eleven " &
           "twelve\nthirteen"

  var
    area = Text
    text = "Text"

  proc ui() =
    koi.textArea(10, 10, 180, 70, area)
    koi.textField(10, 90, 180, 22, text)

  koi.setShortcuts(smLinux)

  uiScene("textarea-keys", ui)
  shot("normal")
  click(50, 20)
  key(keyHome)
  key(keyRight, Ctrl);          shot("next-word")
  key(keyDown);                 shot("empty-line")
  key(keyDown);                 shot("below-empty-line")
  key(keyDown)
  key(keyDown);                 shot("last-line")
  key(keyUp, Shift);            shot("select-up")
  key(keyPageUp, Shift);        shot("select-page-up")
  key(keyHome, CtrlShift);      shot("select-to-start")
  key(keyEnd, Ctrl);            shot("end")
  key(keyPageUp);               shot("page-up")
  key(keyHome, Ctrl)
  key(keyEnd, Shift);           shot("select-to-line-end")
  key(keyC, Ctrl)
  key(keyEnd)
  key(keyEnter, Shift);         shot("new-line")
  key(keyV, Ctrl);              shot("pasted")
  key(keyHome, Shift);          shot("select-to-line-start")
  key(keyX, Ctrl);              shot("cut")
  key(keyV, Ctrl)
  key(keyLeft, Ctrl)
  key(keyBackspace, CtrlShift); shot("delete-to-line-start")
  key(keyHome, Shift)
  key(keyEnd, Shift)
  key(keyDelete, CtrlShift);    shot("delete-selection")
  key(keyA, Ctrl)
  typeText("New");              shot("replaced")
  key(keyTab); frame();         shot("tab")
  key(keyTab, Shift); frame();  shot("shift-tab")

  area = Text

  uiScene("textarea-mouse", ui)
  click(50, 20); wait(1)
  moveTo(40, 20);  press(); shot("cursor")
  moveTo(70, 20);  shot("select")
  moveTo(90, 60);  shot("select-lines")
  moveTo(90, 100)
  for _ in 1..3: frame()
  shot("scroll-down")
  moveTo(60, 20)
  for _ in 1..3: frame()
  shot("scroll-up")
  release(); shot("released")

  wait(1)
  click(80, 20)
  press()
  moveTo(100, 60); shot("double-click")
  release();       shot("double-click-released")

  typeText("X")
  click(300, 300); shot("click-outside")

  koi.setShortcuts(DefaultShortcutMode)

# }}}
# {{{ Scroll view
proc scrollViewScenes() =
  var
    s1 = true
    s2 = true
    s3 = false

    checks: array[12, bool]

    slider = 30.0
    col    = rgba(1.0, 0.5, 0.0, 0.5)
    text   = "text"

  proc ui() =
    koi.beginScrollView(x=20, y=20, w=300, h=300)

    var ap = DefaultAutoLayoutParams
    ap.rowWidth = 300
    initAutoLayout(ap)

    if koi.sectionHeader("Section", s1):
      koi.group:
        for i in 0..checks.high:
          koi.label(fmt"Check {i}")
          koi.checkBox(checks[i])

      if koi.subSectionHeader("Sub-section", s2):
        koi.label("Slider")

        # Extends under the scroll bar
        koi.horizSlider(startVal=0, endVal=100, slider)
        koi.label("Color")
        koi.color(col)
        koi.label("Text")
        koi.textField(text)

    if koi.sectionHeader("Closed section", s3):
      koi.label("Hidden")

    koi.endScrollView()

  uiScene("scrollview", ui)
  shot("normal")
  moveTo(100, 100); shot("scrollbar-fade")
  moveTo(280, 100); shot("scrollbar-fade-near")
  scroll(-100);     shot("scrolled")
  moveTo(312, 100); shot("scrollbar-hover")
  moveTo(312, 214); shot("scrollbar-over-slider")
  moveTo(312, 200); press(); frame()
  shot("scrollbar-drag")
  release()

# }}}
# {{{ Section headers
proc sectionHeaderScenes() =
  const ViewId = 1234

  var
    open1 = false
    open2 = false
    subs: array[4, bool]

  proc ui() =
    koi.beginScrollView(ViewId, x=10, y=10, w=250, h=100)

    var ap = DefaultAutoLayoutParams
    ap.itemsPerRow = 1
    ap.rowWidth    = 250
    initAutoLayout(ap)

    if koi.sectionHeader("First", open1):
      if koi.subSectionHeader("Sub 1", subs[0]): koi.label("Label 1")
      if koi.subSectionHeader("Sub 2", subs[1]): koi.label("Label 2")

    if koi.sectionHeader("Second", open2):
      if koi.subSectionHeader("Sub 3", subs[2]): koi.label("Label 3")
      if koi.subSectionHeader("Sub 4", subs[3]): koi.label("Label 4")

    koi.endScrollView()

    koi.label(280, 10, 100, 22, fmt"{koi.getScrollViewStartY(ViewId):.1f}")

  uiScene("section-header", ui)
  shot("closed")
  click(50, 25);          shot("open")
  click(50, 55);          shot("sub-open")
  click(50, 25);          shot("closed-again")

  # Ctrl opens all sub-headers of the section
  holdKey(keyLeftControl)
  moveTo(50, 60)
  press({mkCtrl})
  release({mkCtrl})
  releaseKey(keyLeftControl); frame()
  shot("all-open")

  koi.setScrollViewStartY(ViewId, 40);   shot("start-y")
  koi.setScrollViewStartY(ViewId, 1000); shot("start-y-too-large")

  # Scroll bar of the view
  koi.setScrollViewStartY(ViewId, 0)
  moveTo(255, 105); press()
  for _ in 1..3: wait(0.4)
  shot("track-click")
  release()

# }}}
# {{{ Colour picker
proc colorScenes() =
  var
    c1 = rgba(1.0, 0.5, 0.1, 0.6)
    c2 = rgb(0.1, 0.4, 0.9)

  proc ui() =
    koi.color(20, 20, 100, 22, c1)
    koi.color(20, 60, 100, 60.5, c2)

  uiScene("color", ui)
  shot("closed")
  click(40, 30);     frame()
  shot("rgb")

  # The popup moves up if it doesn't fit below the button, so its position
  # depends on the UI scale
  let (_, y) = koi.fitRectWithinWindow(w=180, h=311, ax=20, ay=20, aw=100,
                                       ah=22, haLeft)

  # Hue wheel
  moveTo(40, y+88);  press(); frame()
  shot("wheel-drag")
  release()
  # Triangle
  moveTo(110, y+88); press(); frame()
  shot("triangle-drag")
  release()
  moveTo(100, y+193); shot("mode-hover")
  click(105, y+193);  frame(); frame()
  shot("hsv")
  click(160, y+193);  frame(); frame()
  shot("hex")
  click(80, y+223);   frame()
  shot("hex-edit")

# }}}
# {{{ Colour picker editing
proc colorEditScenes() =
  var
    c1 = rgba(1.0, 0.5, 0.1, 0.6)
    c2 = rgb(0.1, 0.4, 0.9)

  proc ui() =
    koi.color(200, 20, 100, 22, c1)
    koi.color(310, 20, 100, 22, c2)

  koi.setShortcuts(smLinux)

  uiScene("color-copy", ui)
  moveTo(220, 30); key(keyC, {mkCtrl})
  moveTo(330, 30); key(keyV, {mkCtrl})
  shot("pasted")

  c2 = rgb(0.1, 0.4, 0.9)

  uiScene("color-edit", ui)
  click(220, 30); frame()

  # The top left corner of the popup, which is at another place if it doesn't
  # fit below the button
  let (x, y) = koi.fitRectWithinWindow(w=180, h=311, ax=199, ay=20, aw=102,
                                       ah=22, haLeft)

  # The centre of the colour wheel
  let
    cx = x + 90
    cy = y + 90

  moveTo(cx - 70, cy); press()
  moveTo(cx + 10, cy - 100); shot("wheel-drag-outside")
  moveTo(cx + 80, cy + 30);  shot("wheel-drag-right")
  release()

  moveTo(cx, cy); press()
  moveTo(cx - 100, cy);      shot("triangle-drag-left")
  moveTo(cx + 100, cy + 10); shot("triangle-drag-right")
  moveTo(cx - 10, cy + 100); shot("triangle-drag-below")
  moveTo(cx, cy - 150);      shot("triangle-drag-above")
  moveTo(cx + 5, cy + 5);    shot("triangle-drag-inside")
  release()

  # The button doesn't do anything outside of the wheel and the triangle
  moveTo(x + 20, y + 20); press()
  moveTo(cx, cy);            shot("drag-from-corner")
  release()

  # Hex mode
  click(x + 140, y + 189); frame(); frame()
  click(x + 60, y + 217);  frame()
  key(keyA, {mkCtrl})
  typeText("20c040")
  key(keyEnter); frame();    shot("hex-entered")

  moveTo(cx - 70, cy); press(); frame()
  shot("hex-wheel-drag")
  release()

  moveTo(x + 100, y + 287); press()
  moveTo(x + 50, y + 287);   shot("hex-alpha-drag")
  release()

  koi.setShortcuts(DefaultShortcutMode)

# }}}
# {{{ Dialog
proc dialogScenes() =
  const
    DialogWidth  = 300.0
    DialogHeight = 280.0

  var
    checks: array[14, bool]

    header = true
    fruit  = fOrange
    behind = 30.0

  var style = getDefaultDialogStyle()

  style.outerBorderWidth = 3.0
  style.innerBorderWidth = 2.0
  style.outerBorderColor = red()

  proc ui() =
    koi.horizSlider(10, 10, 200, 22, 0, 100, behind)

    koi.beginDialog(DialogWidth, DialogHeight, "Dialog title", style=style)
    koi.beginScrollView(x=10, y=40, w=280, h=180)

    var ap = DefaultAutoLayoutParams
    ap.rowWidth = 280
    initAutoLayout(ap)

    if koi.sectionHeader("Section", header):
      for i in 0..checks.high:
        koi.label(fmt"Check {i}")
        koi.checkBox(checks[i])

    koi.endScrollView()

    koi.dropDown(10, 240, 110, 22, fruit)
    discard koi.button(200, 240, 80, 22, "OK", tooltip="Close the dialog")

    koi.endDialog()

  uiScene("dialog", ui)
  frame()
  shot("normal")

  # The dialog is centred, so its position depends on the UI scale
  let
    x = floor((koi.winWidth()  - DialogWidth)  * 0.5)
    y = floor((koi.winHeight() - DialogHeight) * 0.5)

  moveTo(x+260, y+130); shot("scrollview-near")
  scroll(-10);          shot("scrolled")
  moveTo(x+230, y+250); shot("button-hover")
  moveTo(x+30,  y+250); press(); frame()
  shot("dropdown-open")
  release()
  key(keyEscape); frame()

  moveTo(x+284, y+120); shot("scrollbar-hover")
  press()
  moveTo(x+284, y+160); shot("scrollbar-drag")
  release()

# }}}
# {{{ Tooltip
proc tooltipScenes() =
  proc ui() =
    discard koi.button(10, 10, 110, 22, "Short", tooltip="Short tooltip")
    discard koi.button(10, 40, 110, 22, "Long", tooltip=LongText)
    koi.label(10, 100, 200, 22, "Underneath")

  uiScene("tooltip", ui)
  moveTo(20, 20)
  wait(0.1); wait(0.5); frame()
  shot("short")
  moveTo(20, 50); frame(); frame()
  shot("long")
  moveTo(300, 300)
  wait(0.2)
  wait(0.2)
  shot("fading")

  proc trailingNewlineUI() =
    discard koi.button(10, 10, 110, 22, "Newline",
                       tooltip="First line\n\nThird line\n")

  uiScene("tooltip-newline", trailingNewlineUI)
  moveTo(20, 20)
  wait(0.1); wait(0.5); frame()
  shot("shown")

# }}}
# {{{ Tooltip timing
proc tooltipTimingScenes() =
  proc ui() =
    discard koi.button(10, 10, 110, 22, "First", tooltip="First tooltip")
    discard koi.button(10, 40, 110, 22, "Second", tooltip="Second tooltip")

  uiScene("tooltip-timing", ui)
  moveTo(20, 20)
  wait(0.3);                shot("delay")
  # Moving the cursor restarts the delay
  moveTo(30, 20)
  wait(0.3);                shot("delay-restarted")
  wait(0.2); frame();       shot("shown")
  moveTo(200, 200);         shot("fade-out-delay")
  # There's no delay if another tooltip is still visible
  moveTo(20, 50); frame();  shot("other-widget")
  press();                  shot("hidden-by-press")
  release()

  moveTo(20, 20)
  wait(0.5); frame()
  moveTo(200, 200)
  wait(0.2); wait(0.2);     shot("fading")
  wait(0.3);                shot("faded")

# }}}
# {{{ Popups
proc popupScenes() =
  var
    isOpen = false
    value  = 30.0

  var style = getDefaultPopupStyle()

  style.autoClose       = false
  style.autoCloseBorder = 10.0

  proc ui() =
    if koi.button(10, 10, 110, 22, "Open popup"): isOpen = true
    if isOpen:
      if koi.beginPopup(150, 100, 10, 10, 110, 22, style=style):
        koi.label(10, 10, 100, 22, "In popup")
        koi.horizSlider(10, 40, 130, 22, 0, 100, value)
        koi.endPopup()
      else: isOpen = false

    discard koi.button(200, 10, 110, 22, "Behind", tooltip="Tooltip")

  proc open() =
    click(20, 28); frame()

  uiScene("popup", ui)
  open()
  moveTo(300, 300); frame();     shot("moved-away")
  press(); release();            shot("click-outside")

  open()
  key(keyEscape); frame();       shot("escape")

  style.autoClose = true
  open()
  moveTo(80, 50);                shot("inside")
  moveTo(167, 50); frame();      shot("auto-close-border")
  moveTo(175, 50); frame();      shot("auto-closed")

  # Dragging outside of the popup keeps it open
  open()
  moveTo(40, 82); press()
  moveTo(200, 20); frame();      shot("drag-outside")
  release()

# }}}
# {{{ Images, views, popups, custom drawing
proc miscScenes() =
  var pixels = @[
    255'u8, 0, 0, 255,   0, 255, 0, 255,
    0, 0, 255, 255,      255, 255, 0, 128
  ]
  let
    image = vg.createImageRGBA(2, 2, {ifNearest}, pixels)
    paint = vg.imagePattern(0, 0, 100, 60, 0, image, 1.0)

  var popupOpen = false

  proc ui() =
    koi.image(20.4, 20.4, 80, 50, paint)

    koi.beginView(hashId("view"), 150, 20, 100, 60)
    koi.label(10, 5, 200, 22, "Clipped by the view")
    discard koi.button(60, 30, 80, 22, "Button")
    koi.addDrawLayer(koi.currentLayer(), vg):
      vg.beginPath()
      vg.fillColor(red())
      vg.circle(150, 80, 20)
      vg.fill()
    koi.endView()

    # A clip opened and closed in separate calls
    koi.addDrawLayer(koi.currentLayer(), vg):
      vg.save()
      vg.intersectScissor(20, 100, 60, 30)
    discard koi.button(10, 105, 110, 22, "Split clip")
    koi.addDrawLayer(koi.currentLayer(), vg):
      vg.restore()

    koi.addDrawLayer(layerGlobalOverlay, vg):
      vg.drawShadow(300, 20, 80, 40)
      vg.beginPath()
      vg.rect(300, 20, 80, 40)
      vg.fillColor(white(0.5))
      vg.fill()

    koi.beginView(hashId("view2"), 20, 150, 300, 60)
    if koi.button(10, 10, 110, 22, "Open popup"): popupOpen = true
    if popupOpen:
      if koi.beginPopup(150, 100, 10, 10, 110, 22):
        koi.label(10, 10, 100, 22, "In popup")
        if koi.button(10, 40, 100, 22, "Close"):
          koi.closePopup()
          popupOpen = false
        koi.endPopup()
      else: popupOpen = false
    koi.endView()
    discard koi.button(280, 200, 110, 22, "After the view")

  uiScene("misc", ui)
  shot("normal")
  click(40, 170);  frame()
  shot("popup")
  moveTo(80, 235); shot("popup-hover")
  press()
  queueButton(pressed=false)
  shot("popup-closing")
  shot("popup-closed")
  koi.closePopup()

# }}}
# {{{ Paths and fills
proc drawListScenes() =
  # Draws with a separate draw list, as the ones of the layers are private
  var dl: DrawList

  proc circle(cx, cy, r: float, clockwise: bool) =
    let endAngle = if clockwise: 2*PI else: -2*PI

    dl.arc(cx, cy, r, 0, endAngle)
    dl.closePath()

  proc zigzag(x, y: float) =
    dl.beginPath()
    dl.moveTo(x, y)
    dl.lineTo(x+40, y)
    dl.lineTo(x+5, y+15)
    dl.lineTo(x+40, y+60)

  proc ui() =
    dl.clear()

    let
      fill   = rgb(0.9, 0.7, 0.2)
      stroke = black(0.8)

    # The hole doesn't depend on which circle is clockwise or comes first
    for i, (r1, cw1, r2, cw2) in [(40.0, true,  20.0, false),
                                  (40.0, false, 20.0, true),
                                  (20.0, true,  40.0, false)]:
      let cx = 60.0 + i.float*100

      dl.beginPath()
      circle(cx, 60, r1, cw1)
      circle(cx, 60, r2, cw2)
      dl.addPath(fill)

    # No hole, as both circles go the same way
    dl.beginPath()
    circle(360, 60, 40, clockwise=true)
    circle(360, 60, 20, clockwise=true)
    dl.addPath(fill, stroke, strokeWidth=2)

    # Filled island in the hole
    dl.beginPath()
    circle(460, 60, 40, clockwise=true)
    circle(460, 60, 30, clockwise=false)
    circle(460, 60, 15, clockwise=true)
    dl.addPath(fill)

    # Open paths; the first corner is cut off because of the miter limit
    for i, cap in [lcButt, lcRound, lcSquare]:
      zigzag(30 + i.float*80, 130)
      dl.addPath(strokeColor=stroke, strokeWidth=10, lineCap=cap)

    zigzag(270, 130)
    dl.addPath(fill, stroke, strokeWidth=3)

    # The same path drawn twice
    dl.beginPath()
    dl.moveTo(350, 190)
    dl.bezierTo(350, 110, 430, 210, 430, 130)
    dl.arc(440, 130, 30, 1.25*PI, 0.25*PI)
    dl.closePath()
    dl.addPath(strokeColor=white(0.3), strokeWidth=12)
    dl.addPath(fill, stroke, strokeWidth=2)

    # Box gradients: blurred edges, sharp edges, and a radial gradient
    for i, (cornerRadius, feather) in [(10.0, 30.0), (10.0, 0.0),
                                       (40.0, 80.0)]:
      let x = 40.0 + i.float*120

      dl.addRect(x-20, 220, 120, 120, CornerRadius(),
                 boxGradient(x, 240, 80, 80, cornerRadius, feather,
                             innerColor=white(), outerColor=blue(0.3)))

    dl.beginPath()
    circle(440, 280, 50, clockwise=true)
    circle(440, 280, 20, clockwise=false)
    dl.addPath(boxGradient(440, 280, 0, 0, 0, feather=100,
                           innerColor=red(), outerColor=black()))

    # The control points of the hole's curve go clockwise, but the curve itself
    # doesn't
    dl.beginPath()
    dl.moveTo(40, 348)
    dl.lineTo(140, 348)
    dl.lineTo(140, 408)
    dl.lineTo(40, 408)
    dl.closePath()
    dl.moveTo(90, 355)
    dl.bezierTo(48, 409, 72, 364, 120, 355)
    dl.closePath()
    dl.addPath(fill)

    koi.addDrawLayer(layerDefault, vg):
      dl.draw(vg)

  uiScene("draw-list", ui)
  shot("paths")

# }}}
# {{{ Default styles
proc defaultStyleScenes() =
  var restoreProcs: seq[proc ()]

  # Changes a default style until the end of the scene
  template change(getStyle, setStyle, body: untyped) =
    block:
      let oldStyle     = getStyle()
      var s {.inject.} = getStyle()
      body
      setStyle(s)
      restoreProcs.add(proc () = setStyle(oldStyle))

  change(getDefaultShadowStyle, setDefaultShadowStyle):
    s.color = red()

  change(getDefaultPopupStyle, setDefaultPopupStyle):
    s.shadow.color = green()

  change(getDefaultLabelStyle, setDefaultLabelStyle):
    s.color = yellow()

  change(getDefaultButtonStyle, setDefaultButtonStyle):
    s.cornerRadius = 0

  change(getDefaultToggleButtonStyle, setDefaultToggleButtonStyle):
    s.cornerRadius = 0

  change(getDefaultCheckBoxStyle, setDefaultCheckBoxStyle):
    s.cornerRadius = 0

  change(getDefaultRadioButtonsStyle, setDefaultRadioButtonsStyle):
    s.buttonCornerRadius = 0

  change(getDefaultScrollBarStyle, setDefaultScrollBarStyle):
    s.trackCornerRadius = 0

  change(getDefaultDropDownStyle, setDefaultDropDownStyle):
    s.buttonCornerRadius = 0

  change(getDefaultTextFieldStyle, setDefaultTextFieldStyle):
    s.textColor = red()

  change(getDefaultTextAreaStyle, setDefaultTextAreaStyle):
    s.textColor = red()

  change(getDefaultSliderStyle, setDefaultSliderStyle):
    s.trackCornerRadius = 0

  change(getDefaultSectionHeaderStyle, setDefaultSectionHeaderStyle):
    s.triangleColor = red()

  change(getDefaultSubSectionHeaderStyle, setDefaultSubSectionHeaderStyle):
    s.triangleColor = green()

  change(getDefaultScrollViewStyle, setDefaultScrollViewStyle):
    s.vertScrollBarWidth = 30

  change(getDefaultDialogStyle, setDefaultDialogStyle):
    s.titleBarBgColor = blue()

  var
    on     = true
    idx    = 1
    value  = 50.0
    text   = "Text"
    dialog = false

  proc ui() =
    koi.label(10, 10, 100, 22, "Label")
    discard koi.button(10, 40, 100, 22, "Button")
    koi.toggleButton(10, 70, 100, 22, on, "Off", "On")
    koi.checkBox(10, 100, 22, on)
    koi.radioButtons(10, 130, 100, 22, @["One", "Two"], idx)
    koi.horizScrollBar(10, 160, 100, 22, 0, 100, value)
    koi.dropDown(10, 190, 100, 22, @["One", "Two"], idx)
    koi.textField(10, 220, 100, 22, text)
    koi.textArea(130, 10, 100, 60, text)
    koi.horizSlider(130, 80, 100, 22, 0, 100, value)

    koi.beginScrollView(x=250, y=10, w=150, h=80)

    var ap = DefaultAutoLayoutParams
    ap.rowWidth = 150
    initAutoLayout(ap)

    if koi.sectionHeader("Section", on):
      discard koi.subSectionHeader("Sub-section", on)
      koi.label("Label")
    koi.endScrollView()

    koi.addDrawLayer(koi.currentLayer(), vg):
      vg.drawShadow(140, 120, 80, 40)

    if dialog:
      koi.beginDialog(200, 100, "Dialog")
      koi.endDialog()

    elif koi.beginPopup(100, 50, 250, 110, 50, 22):
      koi.endPopup()

  uiScene("default-styles", ui)
  moveTo(260, 140); shot("normal")
  koi.closePopup()

  dialog = true
  moveTo(390, 20);  frame()
  shot("dialog")

  for restore in restoreProcs: restore()

# }}}
# {{{ Layout
proc layoutScenes() =
  var
    pixels = @[255'u8, 0, 0, 255,  0, 255, 0, 255]
    idx    = 0
    text   = "Text"

  let
    image = vg.createImageRGBA(2, 1, {ifNearest, ifRepeatX}, pixels)
    paint = vg.imagePattern(0, 0, 20, 20, 0, image, 1.0)

  proc customItem(color: Color) =
    koi.nextItemHeight(10)
    koi.autoLayoutPre()

    let
      x = koi.autoLayoutNextX() + 10
      y = koi.autoLayoutNextY() + 10
      w = koi.autoLayoutNextItemWidth()
      h = koi.autoLayoutNextItemHeight()

    koi.addDrawLayer(koi.currentLayer(), vg):
      vg.beginPath()
      vg.rect(x, y, w, h)
      vg.fillColor(color)
      vg.fill()

    koi.autoLayoutPost()

  proc ui() =
    koi.beginView(hashId("view"), 10, 10, 300, 300)

    var ap = DefaultAutoLayoutParams

    ap.rowWidth    = 300
    ap.itemsPerRow = 3
    ap.labelWidth  = 100

    initAutoLayout(ap)

    koi.label("First")
    koi.nextItemWidth(120)
    koi.image(paint)
    koi.nextItemWidth(40)
    discard koi.button("B")

    koi.nextRowHeight(40)
    koi.label("Row height")
    koi.nextItemWidth(120)
    koi.nextItemHeight(20)
    koi.textField(text)
    koi.nextItemWidth(60)
    koi.dropDown(@["One", "Two"], idx)

    customItem(red())
    customItem(blue())
    koi.nextLayoutColumn()

    koi.label("Last row")

    koi.endView()

  uiScene("layout", ui)
  shot("normal")
  vg.deleteImage(image)

# }}}
# {{{ Rendering more frames
proc framesLeftScenes() =
  var frames = 0

  proc ui() =
    koi.label(10, 10, 200, 22, fmt"{frames} more frames rendered")

  uiScene("frames-left", ui)
  while koi.shouldRenderNextFrame(): frame()

  koi.setFramesLeft(3)
  while koi.shouldRenderNextFrame():
    frame()
    inc(frames)
  shot("normal")

# }}}
# {{{ View in a scroll view
proc viewScenes() =
  proc ui() =
    koi.beginScrollView(10, 10, 220, 120)

    koi.beginView(10, 10, 150, 60)
    for i in 0..3:
      koi.label(10, 5 + i.float*22, 100, 22, fmt"Label {i}")
    discard koi.button(70, 5, 110, 22, "Button")
    koi.endView()

    for i in 0..5:
      koi.label(10, 75 + i.float*22, 100, 22, fmt"Outside {i}")

    koi.endScrollView(210)

  uiScene("view", ui)
  shot("normal")
  moveTo(100, 30); shot("button-hover")
  moveTo(190, 30); shot("outside-view")
  scroll(-1)
  moveTo(210, 30); shot("scrolled")

# }}}
# {{{ UI state
proc uiStateScenes() =
  var
    dialog  = false
    hitClip = false
    fruit   = fOrange

  proc ui() =
    koi.dropDown(10, 70, 100, 22, fruit)

    if hitClip: koi.setHitClip(120, 70, 50, 22)
    discard koi.button(120, 70, 100, 22, "Button")
    if hitClip: koi.resetHitClip()

    # The state of the widgets above
    let state = fmt"hot {koi.hasHotItem()}, active {koi.hasActiveItem()}, " &
                fmt"captured {koi.focusCaptured()}, " &
                fmt"dialog {koi.isDialogOpen()}"

    let buttons = fmt"left {koi.mbLeftDown()}, right {koi.mbRightDown()}, " &
                  fmt"middle {koi.mbMiddleDown()}"

    koi.label(10, 10, 400, 22, state)
    koi.label(10, 40, 400, 22, buttons)

    if dialog:
      koi.beginDialog(200, 100, "Dialog")
      koi.endDialog()

  uiScene("ui-state", ui)
  shot("normal")
  moveTo(200, 80);              shot("hot")
  press();                      shot("active")
  release()
  queueButton(pressed=true,  button=mbRight);  shot("right-button")
  queueButton(pressed=false, button=mbRight);  frame()
  queueButton(pressed=true,  button=mbMiddle); shot("middle-button")
  queueButton(pressed=false, button=mbMiddle); frame()

  hitClip = true;               shot("outside-hit-clip")
  moveTo(130, 80);              shot("inside-hit-clip")

  click(20, 80); frame();       shot("drop-down")
  key(keyEscape)
  dialog = true; frame();       shot("dialog")

# }}}
# {{{ Rendering to images
proc renderToImageScenes() =
  let image = vg.renderToImage(80, 40, pxRatio=1.0, {}):
    vg.beginPath()
    vg.roundedRect(5, 5, 70, 30, 8)
    vg.fillColor(blue())
    vg.fill()

  proc ui() =
    koi.image(10, 10, 80, 40, vg.imagePattern(0, 0, 80, 40, 0, image, 1.0))

  uiScene("render-to-image", ui)
  shot("normal")
  vg.deleteImage(image)

# }}}

proc runScenes() =
  buttonScenes()
  customDrawScenes()
  valueScenes()
  sliderBarScenes()
  dragScenes()
  sliderEditScenes()
  dropDownScenes()
  dropDownSizeScenes()
  textScenes()
  shortcutScenes()
  textFieldEditScenes()
  constraintScenes()
  textAreaEditScenes()
  scrollViewScenes()
  sectionHeaderScenes()
  colorScenes()
  colorEditScenes()
  dialogScenes()
  tooltipScenes()
  tooltipTimingScenes()
  popupScenes()
  miscScenes()
  drawListScenes()
  defaultStyleScenes()
  layoutScenes()
  framesLeftScenes()
  viewScenes()
  uiStateScenes()
  renderToImageScenes()

# }}}
# {{{ Main

startTests(520, 420)

for scale in [1.0, 1.2]:
  koi.setScale(scale)
  runScenes()

finishTests()

# }}}

# vim: et:ts=2:sw=2:fdm=marker
