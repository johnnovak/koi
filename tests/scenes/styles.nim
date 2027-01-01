# The default styles

import std/options

import nanovg

import ../harness
import common
import koi
import koi/drawlist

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
    s.titleBarBgFillColor = blue()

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
# {{{ run*()
proc run*() =
  defaultStyleScenes()

# }}}

# vim: et:ts=2:sw=2:fdm=marker
