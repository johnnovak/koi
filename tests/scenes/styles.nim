# The default styles

import std/options

import glfw
import nanovg

import ../harness
import common
import koi
import koi/drawlist except Color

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
    s.colors.normal = yellow()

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
    s.scrollBarWidth = 30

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
# {{{ Style states

# {{{ stateColor()
type Part = enum
  # Every part has its own hue
  pFill, pStroke, pText, pIcon, pTrack, pTrackStroke, pThumb, pThumbStroke,
  pItem, pItemFill, pPopup, pPopupStroke, pHeader, pTriangle, pShadow, pCursor

proc stateColor(part: Part, state: WidgetState): Color =
  # Every state has its own lightness
  let
    hue       = part.ord / (Part.high.ord + 1)
    lightness = 0.2 + state.ord.float * 0.1

  hsl(hue, 0.8, lightness)

# }}}
# {{{ stateColors()
proc stateColors(part: Part): StateColors =
  StateColors(
    normal:      stateColor(part, wsNormal),
    hover:       stateColor(part, wsHover),
    down:        stateColor(part, wsDown),
    active:      stateColor(part, wsActive),
    activeHover: stateColor(part, wsActiveHover),
    activeDown:  stateColor(part, wsDown),
    disabled:    stateColor(part, wsDisabled)
  )

# }}}
# {{{ setColors()
template setColors(s, field: untyped, part: Part) =
  s.field = stateColor(part, wsNormal)

  when compiles(s.`field Hover`):
    s.`field Hover` = stateColor(part, wsHover)
  when compiles(s.`field Down`):
    s.`field Down` = stateColor(part, wsDown)
  when compiles(s.`field Active`):
    s.`field Active` = stateColor(part, wsActive)
  when compiles(s.`field ActiveHover`):
    s.`field ActiveHover` = stateColor(part, wsActiveHover)
  when compiles(s.`field Disabled`):
    s.`field Disabled` = stateColor(part, wsDisabled)

# }}}
# {{{ styleStateScenes()
proc styleStateScenes() =
  # Every part and state of the widgets has a different colour, and every part
  # a different corner radius and stroke width, so mixing up any of them shows

  # {{{ Styles
  var label = getDefaultLabelStyle()
  label.colors = stateColors(pText)

  var button = getDefaultButtonStyle()
  button.cornerRadius = 3
  button.strokeWidth  = 1
  setColors(button, fillColor, pFill)
  setColors(button, strokeColor, pStroke)
  button.label.colors = stateColors(pText)

  var toggle = getDefaultToggleButtonStyle()
  toggle.cornerRadius = 4
  toggle.strokeWidth  = 2
  setColors(toggle, fillColor, pFill)
  setColors(toggle, strokeColor, pStroke)
  toggle.label.colors       = stateColors(pText)
  toggle.labelActive.colors = stateColors(pText)

  var check = getDefaultCheckBoxStyle()
  check.cornerRadius = 5
  check.strokeWidth  = 1
  check.iconActive   = "X"
  check.iconInactive = "-"
  setColors(check, fillColor, pFill)
  setColors(check, strokeColor, pStroke)
  check.icon.colors = stateColors(pIcon)

  var radio = getDefaultRadioButtonsStyle()
  radio.buttonPadHoriz     = 5
  radio.buttonCornerRadius = 6
  radio.buttonStrokeWidth  = 2
  setColors(radio, buttonFillColor, pFill)
  setColors(radio, buttonStrokeColor, pStroke)
  radio.label.colors = stateColors(pText)

  var scrollBar = getDefaultScrollBarStyle()
  scrollBar.trackCornerRadius = 7
  scrollBar.trackStrokeWidth  = 1
  scrollBar.thumbCornerRadius = 4
  scrollBar.thumbStrokeWidth  = 2
  setColors(scrollBar, trackFillColor, pTrack)
  setColors(scrollBar, trackStrokeColor, pTrackStroke)
  setColors(scrollBar, thumbFillColor, pThumb)
  setColors(scrollBar, thumbStrokeColor, pThumbStroke)

  var slider = getDefaultSliderStyle()
  slider.trackCornerRadius = 8
  slider.trackStrokeWidth  = 2
  slider.valueCornerRadius = 5
  setColors(slider, trackFillColor, pTrack)
  setColors(slider, trackStrokeColor, pTrackStroke)
  setColors(slider, sliderFillColor, pThumb)
  slider.label.colors = stateColors(pText)
  slider.value.colors = stateColors(pIcon)

  var dropDown = getDefaultDropDownStyle()
  dropDown.buttonCornerRadius   = 3
  dropDown.buttonStrokeWidth    = 1
  dropDown.itemListCornerRadius = 6
  dropDown.itemListStrokeWidth  = 2
  dropDown.itemListFillColor    = stateColor(pPopup, wsNormal)
  dropDown.itemListStrokeColor  = stateColor(pPopupStroke, wsNormal)
  dropDown.itemBgFillColorHover = stateColor(pItemFill, wsHover)
  dropDown.shadow.color         = stateColor(pShadow, wsNormal)
  setColors(dropDown, buttonFillColor, pFill)
  setColors(dropDown, buttonStrokeColor, pStroke)
  dropDown.label.colors = stateColors(pText)
  dropDown.item.colors  = stateColors(pItem)

  var field = getDefaultTextFieldStyle()
  field.bgCornerRadius = 4
  field.bgStrokeWidth  = 1
  field.cursorColor    = stateColor(pCursor, wsNormal)
  field.selectionColor = stateColor(pItemFill, wsNormal)
  setColors(field, bgFillColor, pFill)
  setColors(field, bgStrokeColor, pStroke)
  setColors(field, textColor, pText)

  var area = getDefaultTextAreaStyle()
  area.bgCornerRadius       = 5
  area.bgStrokeWidth        = 2
  area.textLineHeight       = 1.2
  area.cursorColor          = stateColor(pCursor, wsNormal)
  area.selectionColor       = stateColor(pItemFill, wsNormal)
  area.scrollBarStyleNormal = scrollBar
  setColors(area, bgFillColor, pFill)
  setColors(area, bgStrokeColor, pStroke)
  setColors(area, textColor, pText)
  setColors(area.scrollBarStyleEdit, thumbFillColor, pCursor)

  var header = getDefaultSectionHeaderStyle()
  header.bgFillColor    = stateColor(pHeader, wsNormal)
  header.separatorColor = stateColor(pStroke, wsNormal)
  header.triangleColor  = stateColor(pTriangle, wsNormal)
  header.label.colors   = stateColors(pText)

  var view = getDefaultScrollViewStyle()
  view.scrollBarStyle = scrollBar

  var popup = getDefaultPopupStyle()
  popup.bgCornerRadius = 9
  popup.bgStrokeWidth  = 2
  popup.bgFillColor    = stateColor(pPopup, wsNormal)
  popup.bgStrokeColor  = stateColor(pPopupStroke, wsNormal)
  popup.shadow.color   = stateColor(pShadow, wsNormal)

  var dialog = getDefaultDialogStyle()
  dialog.cornerRadius        = 8
  dialog.outerBorderWidth    = 3
  dialog.innerBorderWidth    = 2
  dialog.bgFillColor         = stateColor(pPopup, wsNormal)
  dialog.outerBorderColor    = stateColor(pPopupStroke, wsNormal)
  dialog.innerBorderColor    = stateColor(pStroke, wsNormal)
  dialog.titleBarBgFillColor = stateColor(pHeader, wsNormal)
  dialog.titleBarTextColor   = stateColor(pText, wsNormal)
  dialog.shadow.color        = stateColor(pShadow, wsNormal)

  # }}}

  const
    Buttons = @["One", "Two"]
    Lines   = "One\nTwo\nThree\nFour\nFive"

  var
    on         = true
    off        = false
    idx        = 1
    value      = 50.0
    text       = "Text"
    lines      = Lines
    showDialog = false

  proc widgets() =
    for state in WidgetState:
      koi.label(10 + state.ord.float*70, 10, 70, 22, $state, state, label)

    discard koi.button(10, 40, 100, 22, "Button", style=button)
    discard koi.button(120, 40, 100, 22, "Disabled", disabled=true,
                       style=button)

    koi.toggleButton(10, 70, 100, 22, on, "Off", "On", style=toggle)
    koi.toggleButton(120, 70, 100, 22, on, "Disabled", disabled=true,
                     style=toggle)

    koi.checkBox(10, 100, 22, on, style=check)
    koi.checkBox(40, 100, 22, off, style=check)
    koi.checkBox(120, 100, 22, on, disabled=true, style=check)

    koi.radioButtons(10, 130, 100, 22, Buttons, idx, style=radio)
    koi.radioButtons(120, 130, 50, 22, Buttons, idx,
                     layout=RadioButtonsLayout(kind: rblGridHoriz,
                                               itemsPerRow: 2),
                     style=radio)

    koi.horizScrollBar(10, 160, 100, 22, 0, 100, value, style=scrollBar)
    koi.horizSlider(10, 190, 100, 22, 0, 100, value, label="L", style=slider)
    koi.vertSlider(120, 160, 22, 52, 0, 100, value, style=slider)

    koi.dropDown(10, 220, 100, 22, Buttons, idx, style=dropDown)
    koi.dropDown(120, 220, 100, 22, Buttons, idx, disabled=true,
                 style=dropDown)

    koi.textField(260, 40, 100, 22, text, style=field)
    koi.textField(370, 40, 100, 22, text, disabled=true, style=field)
    koi.textArea(260, 70, 100, 60, lines, style=area)
    koi.textArea(370, 70, 100, 60, lines, disabled=true, style=area)

    koi.beginScrollView(x=260, y=140, w=150, h=60, style=view)
    var ap = DefaultAutoLayoutParams
    ap.rowWidth = 150
    initAutoLayout(ap)
    if koi.sectionHeader("Section", on, style=header):
      discard koi.subSectionHeader("Sub-section", off, style=header)
      koi.label("Label", style=label)
    koi.endScrollView()

  proc ui() =
    widgets()

    if showDialog:
      koi.beginDialog(200, 100, "Dialog", style=dialog)
      koi.endDialog()

  uiScene("style-states", ui)
  shot("normal")

  # Clicking on the same widget twice shows its inactive states too
  for (name, x, y) in [("button",       20.0,  50.0),
                       ("toggle-on",    20.0,  80.0),
                       ("toggle-off",   20.0,  80.0),
                       ("checkbox-on",  20.0, 110.0),
                       ("checkbox-off", 20.0, 110.0),
                       ("radio-off",    20.0, 140.0),
                       ("radio-on",     20.0, 140.0),
                       ("scrollbar",    60.0, 170.0),
                       ("slider",       60.0, 200.0)]:
    moveTo(x, y); shot(name & "-hover")
    press();      shot(name & "-down")

    # Otherwise the slider enters edit mode
    if name == "slider": moveTo(x+10, y)
    release()

  moveTo(20, 230); shot("dropdown-hover")
  press();         shot("dropdown-down")
  release()
  moveTo(20, 260); shot("dropdown-open")
  key(keyEscape); frame()

  moveTo(270, 50);  shot("textfield-hover")
  click(270, 50)
  key(keyA, SelectAllMods); shot("textfield-edit")
  key(keyEscape); frame()

  moveTo(270, 90);  shot("textarea-hover")
  click(270, 90)
  key(keyA, SelectAllMods); shot("textarea-edit")
  key(keyEscape); frame()

  moveTo(405, 170); shot("scrollview-hover")

  showDialog = true
  frame()
  shot("dialog")

  proc popupUi() =
    if koi.beginPopup(100, 50, 100, 100, 50, 22, style=popup):
      koi.endPopup()

  uiScene("style-popup", popupUi)
  moveTo(110, 140); shot("normal")
  koi.closePopup()

# }}}

# }}}
# {{{ run*()
proc run*() =
  defaultStyleScenes()
  styleStateScenes()

# }}}

# vim: et:ts=2:sw=2:fdm=marker
