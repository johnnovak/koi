# Views, scroll views, dialogs, and popups

import std/math
import std/strformat

import glfw
import nanovg

import ../harness
import common
import koi
import koi/drawlist
import koi/renderer/nanovg as renderer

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

  style.outerStrokeWidth = 3.0
  style.innerStrokeWidth = 2.0
  style.outerStrokeColor = red()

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
# {{{ Closing a dialog while editing
proc closeDialogScenes() =
  const
    DialogWidth  = 200.0
    DialogHeight = 120.0

  var
    isOpen = true
    check  = false
    text   = "Text"

  proc ui() =
    if isOpen:
      koi.beginDialog(DialogWidth, DialogHeight, "Dialog")
      koi.textField(10, 40, 100, 22, text)
      koi.checkBox(120, 40, 22, check)

      if koi.ctrlDown():
        koi.closeDialog()
        isOpen = false

      koi.endDialog()

  uiScene("close-dialog", ui)
  let
    x = floor((koi.winWidth()  - DialogWidth)  * 0.5)
    y = floor((koi.winHeight() - DialogHeight) * 0.5)

  click(x+20, y+50);         shot("editing")
  holdKey(keyLeftControl);   frame()
  releaseKey(keyLeftControl)
  frame();                   shot("closed")

  isOpen = true
  frame()
  click(x+130, y+50);        shot("checkbox")
  click(x+20, y+50)
  typeText("New");           shot("editing-again")

# }}}
# {{{ Hidden widgets of nested views
proc nestedViewScenes() =
  var clicks = 0

  proc ui() =
    koi.beginView(10, 10, 200, 40)
    koi.beginView(0, 0, 100, 20)
    koi.label(10, 0, 90, 20, "Inner view")
    koi.endView()

    # Below the visible part of the outer view
    if koi.button(0, 60, 100, 22, "Hidden"): inc(clicks)
    koi.endView()

    koi.label(10, 120, 100, 22, fmt"Clicks: {clicks}")

  uiScene("nested-views", ui)
  click(20, 80); shot("hidden-clicked")

# }}}
# {{{ Nested scroll views
proc nestedScrollViewScenes() =
  proc ui() =
    koi.beginScrollView(10, 10, 220, 120)
    koi.beginScrollView(0, 0, 180, 80)

    for i in 0..9:  koi.label(10, i.float*22, 100, 22, fmt"Inner {i}")
    koi.endScrollView(height=220)

    for i in 4..12: koi.label(10, i.float*22, 100, 22, fmt"Outer {i}")
    koi.endScrollView(height=290)

  uiScene("nested-scroll-views", ui)
  shot("normal")
  moveTo(50, 40);  scroll(-1); shot("inner-scrolled")
  moveTo(50, 110); scroll(-1); shot("outer-scrolled")

# }}}
# {{{ Layer after a dialog
proc dialogLayerScenes() =
  proc ui() =
    koi.setCurrentLayer(layerPopup)
    koi.beginDialog(200, 100, "Dialog")
    koi.endDialog()

    # Drawn on top of the dialog
    discard koi.button(10, koi.winHeight()*0.5, 400, 22, "On the popup layer")
    koi.setCurrentLayer(layerDefault)

  uiScene("dialog-layer", ui)
  shot("normal")

# }}}
# {{{ run*()
proc run*() =
  scrollViewScenes()
  dialogScenes()
  popupScenes()
  viewScenes()
  closeDialogScenes()
  nestedViewScenes()
  nestedScrollViewScenes()
  dialogLayerScenes()

# }}}

# vim: et:ts=2:sw=2:fdm=marker
