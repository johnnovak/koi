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
    s.box.cornerRadius = 0

  change(getDefaultToggleButtonStyle, setDefaultToggleButtonStyle):
    s.box.cornerRadius = 0

  change(getDefaultCheckBoxStyle, setDefaultCheckBoxStyle):
    s.box.cornerRadius = 0

  change(getDefaultRadioButtonsStyle, setDefaultRadioButtonsStyle):
    s.box.cornerRadius = 0

  change(getDefaultScrollBarStyle, setDefaultScrollBarStyle):
    s.track.cornerRadius = 0

  change(getDefaultDropDownStyle, setDefaultDropDownStyle):
    s.box.cornerRadius = 0

  change(getDefaultTextFieldStyle, setDefaultTextFieldStyle):
    s.text.colors.normal = red()

  change(getDefaultTextAreaStyle, setDefaultTextAreaStyle):
    s.text.colors.normal = red()

  change(getDefaultSliderStyle, setDefaultSliderStyle):
    s.track.cornerRadius = 0

  change(getDefaultSectionHeaderStyle, setDefaultSectionHeaderStyle):
    s.triangle.colors.normal = red()

  change(getDefaultSubSectionHeaderStyle, setDefaultSubSectionHeaderStyle):
    s.triangle.colors.normal = green()

  change(getDefaultScrollViewStyle, setDefaultScrollViewStyle):
    s.scrollBarWidth = 30

  change(getDefaultDialogStyle, setDefaultDialogStyle):
    s.titleBar.box.fillColors.normal = blue()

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
    normal:         stateColor(part, wsNormal),
    hover:          stateColor(part, wsHover),
    down:           stateColor(part, wsDown),
    active:         stateColor(part, wsActive),
    activeHover:    stateColor(part, wsActiveHover),
    activeDown:     stateColor(part, wsActiveDown),
    disabled:       stateColor(part, wsDisabled),
    activeDisabled: stateColor(part, wsActiveDisabled)
  )

# }}}
# {{{ boxStyle()
proc boxStyle(cornerRadius, strokeWidth: float, fill, stroke: Part): BoxStyle =
  BoxStyle(
    cornerRadius: cornerRadius,
    fillColors:   stateColors(fill),
    strokeWidth:  strokeWidth,
    strokeColors: stateColors(stroke)
  )

# }}}
# {{{ styleStateScenes()
proc styleStateScenes() =
  # Every part and state of the widgets has a different colour, and every part
  # a different corner radius and stroke width, so mixing up any of them shows

  # {{{ Styles
  var label = getDefaultLabelStyle()
  label.colors = stateColors(pText)

  var button = getDefaultButtonStyle()
  button.box          = boxStyle(3, 1, pFill, pStroke)
  button.label.colors = stateColors(pText)

  var toggle = getDefaultToggleButtonStyle()
  toggle.box          = boxStyle(4, 2, pFill, pStroke)
  toggle.label.colors = stateColors(pText)

  var check = getDefaultCheckBoxStyle()
  check.box          = boxStyle(5, 1, pFill, pStroke)
  check.icon.colors  = stateColors(pIcon)
  check.iconInactive = "-"
  check.iconActive   = "X"

  var radio = getDefaultRadioButtonsStyle()
  radio.padHoriz     = 5
  radio.box          = boxStyle(6, 2, pFill, pStroke)
  radio.label.colors = stateColors(pText)

  var scrollBar = getDefaultScrollBarStyle()
  scrollBar.track = boxStyle(7, 1, pTrack, pTrackStroke)
  scrollBar.thumb = boxStyle(4, 2, pThumb, pThumbStroke)

  var slider = getDefaultSliderStyle()
  slider.track            = boxStyle(8, 2, pTrack, pTrackStroke)
  slider.bar.cornerRadius = 5
  slider.bar.fillColors   = stateColors(pThumb)
  slider.label.colors     = stateColors(pText)
  slider.value.colors     = stateColors(pIcon)

  var dropDown = getDefaultDropDownStyle()
  dropDown.box                          = boxStyle(3, 1, pFill, pStroke)
  dropDown.label.colors                 = stateColors(pText)
  dropDown.itemList.box                 = boxStyle(6, 2, pPopup, pPopupStroke)
  dropDown.itemList.shadow.color        = stateColor(pShadow, wsNormal)
  dropDown.itemList.item.box.fillColors = stateColors(pItemFill)
  dropDown.itemList.item.label.colors   = stateColors(pItem)

  var field = getDefaultTextFieldStyle()
  field.box            = boxStyle(4, 1, pFill, pStroke)
  field.text.colors    = stateColors(pText)
  field.cursorColor    = stateColor(pCursor, wsNormal)
  field.selectionColor = stateColor(pItemFill, wsNormal)

  var area = getDefaultTextAreaStyle()
  area.box                            = boxStyle(5, 2, pFill, pStroke)
  area.text.lineHeight                = 1.2
  area.text.colors                    = stateColors(pText)
  area.cursorColor                    = stateColor(pCursor, wsNormal)
  area.selectionColor                 = stateColor(pItemFill, wsNormal)
  area.scrollBarNormal                = scrollBar
  area.scrollBarEdit.thumb.fillColors = stateColors(pCursor)

  var header = getDefaultSectionHeaderStyle()
  header.box.fillColors  = stateColors(pHeader)
  header.separatorColor  = stateColor(pStroke, wsNormal)
  header.triangle.colors = stateColors(pTriangle)
  header.label.colors    = stateColors(pText)

  var view = getDefaultScrollViewStyle()
  view.scrollBar = scrollBar

  var popup = getDefaultPopupStyle()
  popup.box          = boxStyle(9, 2, pPopup, pPopupStroke)
  popup.shadow.color = stateColor(pShadow, wsNormal)

  var dialog = getDefaultDialogStyle()
  dialog.box.cornerRadius        = 8
  dialog.box.fillColors          = stateColors(pPopup)
  dialog.outerStrokeWidth        = 3
  dialog.outerStrokeColor        = stateColor(pPopupStroke, wsNormal)
  dialog.innerStrokeWidth        = 2
  dialog.innerStrokeColor        = stateColor(pStroke, wsNormal)
  dialog.shadow.color            = stateColor(pShadow, wsNormal)
  dialog.titleBar.box.fillColors = stateColors(pHeader)
  dialog.titleBar.label.colors   = stateColors(pText)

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
  moveTo(300, 170); shot("section-hover")
  press();          shot("section-down")
  # Don't close the section
  moveTo(300, 300); release()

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
# {{{ Style parts

# {{{ tooltipStyleScene()
proc tooltipStyleScene() =
  let oldStyle = getDefaultTooltipStyle()

  var style = getDefaultTooltipStyle()
  style.maxWidth     = 150
  style.padHoriz     = 20
  style.padVert      = 5
  style.box          = boxStyle(3, 2, pPopup, pPopupStroke)
  style.shadow.color = stateColor(pShadow, wsNormal)

  style.label.fontSize   = 18
  style.label.lineHeight = 1.2
  style.label.colors     = stateColors(pText)

  setDefaultTooltipStyle(style)

  proc ui() =
    discard koi.button(10, 10, 110, 22, "Button",
                       tooltip="A tooltip with more than one row")

  uiScene("style-tooltip", ui)
  moveTo(20, 20)
  wait(0.1); wait(0.5); frame()
  shot("normal")

  setDefaultTooltipStyle(oldStyle)

# }}}
# {{{ textPaddingStyleScene()
proc textPaddingStyleScene() =
  var field = getDefaultTextFieldStyle()
  field.text.vertAlignFactor = 0.8
  field.cursorWidth          = 3
  field.cursorPadVert        = 6
  field.selectionPadVert     = 9

  var area = getDefaultTextAreaStyle()
  area.textPadTop = 15

  var
    text  = "Text"
    lines = "One\nTwo\nThree\nFour\nFive"

  proc ui() =
    koi.textField(10, 10, 100, 40, text, style=field)
    koi.textArea(10, 60, 100, 80, lines, style=area)

  uiScene("style-text-padding", ui)
  click(20, 30);  shot("field")
  key(keyEscape); frame()
  # Clicking on the second row moves the cursor there
  click(20, 105); shot("area")

# }}}
# {{{ colorStyleScene()
proc colorStyleScene() =
  var style = getDefaultColorStyle()
  style.box                       = boxStyle(3, 2, pFill, pStroke)
  style.popup.box                 = boxStyle(9, 2, pPopup, pPopupStroke)
  style.popup.shadow.color        = stateColor(pShadow, wsNormal)
  style.radioButtons.box          = boxStyle(6, 1, pFill, pStroke)
  style.radioButtons.label.colors = stateColors(pText)

  style.slider.track          = boxStyle(8, 2, pTrack, pTrackStroke)
  style.slider.bar.fillColors = stateColors(pThumb)
  style.slider.label.colors   = stateColors(pText)
  style.slider.value.colors   = stateColors(pIcon)

  style.textField.box            = boxStyle(4, 1, pFill, pStroke)
  style.textField.text.colors    = stateColors(pText)
  style.textField.cursorColor    = stateColor(pCursor, wsNormal)
  style.textField.selectionColor = stateColor(pItemFill, wsNormal)

  style.slider.textField                = style.textField.deepCopy
  style.slider.textField.box.fillColors = stateColors(pHeader)

  var c = rgba(1.0, 0.5, 0.1, 0.6)

  proc ui() =
    koi.color(20, 20, 100, 22, c, style=style)

  uiScene("style-color", ui)
  moveTo(40, 30); shot("hover")
  press();        shot("rgb")
  release()

  let (x, y) = koi.fitRectWithinWindow(w=180, h=311, ax=19, ay=20, aw=102,
                                       ah=22, haLeft)

  click(x + 60,  y + 217); frame()
  shot("slider-edit")
  key(keyEscape); frame()

  click(x + 140, y + 189); frame(); frame()
  click(x + 60,  y + 217); shot("hex-edit")

# }}}

# }}}
# {{{ checkTextColor()
#
# The text colour of a palette must only change text, and it must change all
# text on widgets, whether that's lighter or darker than the widget
proc checkTextColor() =
  func boxes(t: Theme): seq[BoxStyle] =
    @[t.button.box, t.dialog.titleBar.box, t.dropDown.itemList.box,
      t.popup.box, t.scrollBar.thumb, t.scrollBar.track, t.sectionHeader.box,
      t.slider.bar, t.slider.track, t.subSectionHeader.box, t.textArea.box,
      t.textArea.scrollBarNormal.thumb, t.textField.box, t.tooltip.box]

  func isGreen(c: Color): bool =
    c.g > c.r and c.g > c.b

  for palette in [getDarkPalette(), getLightPalette()]:
    for widget in [gray(0.3), gray(0.85)]:
      var p = palette
      p.widget = widget

      let grayBoxes = makeTheme(p).boxes

      p.text = rgb(0.2, 0.6, 0.1)
      let theme = makeTheme(p)

      for i, box in theme.boxes:
        doAssert box.fillColors == grayBoxes[i].fillColors

      doAssert theme.button.label.colors.normal.isGreen
      doAssert theme.button.label.colors.active.isGreen
      doAssert theme.textField.text.colors.normal.isGreen

# }}}
# {{{ checkSliderText()
#
# The text of sliders is on both the bar and the track, so the bar can't be too
# close to the text colour, whatever the colour of the widgets is
#
# The colours are grey, so it's enough to check one channel. A grey of 0.6 is
# the default widget colour, and one of 0.349 has a contrast of 3 with black
# text. The track may go a bit further while it's hovered.
proc checkSliderText() =
  for widget in [black(), gray(0.25), gray(0.3), gray(0.85), white()]:
    var
      dark  = getDarkPalette()
      light = getLightPalette()

    dark.widget  = widget
    light.widget = widget

    let
      darkStyle  = makeTheme(dark).slider
      lightStyle = makeTheme(light).slider

    for box in [darkStyle.bar, darkStyle.track]:
      doAssert box.fillColors.normal.r < 0.61
      doAssert box.fillColors.hover.r  < 0.71

    for box in [lightStyle.bar, lightStyle.track]:
      doAssert box.fillColors.normal.r > 0.349
      doAssert box.fillColors.hover.r  > 0.249

    # The bar must be visible on the track
    for style in [darkStyle, lightStyle]:
      doAssert abs(style.bar.fillColors.normal.r -
                   style.track.fillColors.normal.r) > 0.04

# }}}
# {{{ themeScene()
#
# The widgets with a light theme. Changing a style afterwards must not affect
# the rest of the theme.
proc themeScene() =
  let oldTheme = getTheme()

  var p = getLightPalette()

  p.accent       = rgb(0.4, 0.7, 1.0)
  p.fontSize     = 13
  p.cornerRadius = 2

  let theme = makeTheme(p)
  setTheme(theme)

  # Neither of these may change the default styles
  theme.label.colors.normal = red()
  getTheme().button.box.fillColors.normal = red()

  # Only changes the buttons, and not the other styles with labels
  var buttonStyle = getDefaultButtonStyle()
  buttonStyle.label.colors.normal = blue()
  setDefaultButtonStyle(buttonStyle)

  doAssert getTheme().button.label.colors.normal     == blue()
  doAssert getTheme().button.box.fillColors.normal   == p.widget
  doAssert getTheme().label.colors.normal            == p.text

  doAssert getTheme().radioButtons.box.fillColors.active == p.accent

  var
    on    = true
    off   = false
    idx   = 1
    value = 40.0
    text  = "Text"
    c     = rgb(0.9, 0.3, 0.2)

  proc ui() =
    koi.addDrawLayer(koi.currentLayer(), vg):
      vg.beginPath()
      vg.rect(0, 0, koi.winWidth(), koi.winHeight())
      vg.fillColor(p.background)
      vg.fill()

    koi.label(10, 10, 100, 22, "Label")
    discard koi.button(10, 40, 100, 22, "Button")
    discard koi.button(10, 70, 100, 22, "Disabled", disabled=true)
    koi.toggleButton(10, 100, 100, 22, off, "Off", "On")
    koi.toggleButton(10, 130, 100, 22, on, "Off", "On")
    koi.checkBox(10, 160, 22, on)
    koi.radioButtons(10, 190, 100, 22, @["One", "Two"], idx)
    koi.horizScrollBar(10, 220, 100, 22, 0, 100, value)
    koi.horizSlider(10, 250, 100, 22, 0, 100, value)
    koi.textField(10, 280, 100, 22, text)
    koi.rawTextField(130, 280, 100, 22, text)
    koi.color(10, 310, 100, 22, c)
    koi.dropDown(130, 130, 100, 22, @["One", "Two", "Three"], idx)
    koi.textArea(130, 10, 100, 90, text)

    koi.beginScrollView(x=250, y=10, w=150, h=80)

    var ap = DefaultAutoLayoutParams
    ap.rowWidth = 150
    initAutoLayout(ap)

    if koi.sectionHeader("Section", on):
      discard koi.subSectionHeader("Sub-section", on)
      koi.label("Label")
    koi.endScrollView()

  uiScene("theme", ui)
  click(180, 141); frame()
  moveTo(180, 170)
  shot("light")
  key(keyEscape);  frame()

  setTheme(oldTheme)

# }}}
# {{{ transparentThemeScene()
#
# The text must be readable on the background, as the widgets don't cover it
proc transparentThemeScene() =
  let oldTheme = getTheme()

  var
    p    = getDarkPalette()
    text = "Text"
    area = "One\nTwo\nThree\nFour\nFive"

  p.widget = white(0)
  setTheme(makeTheme(p))

  proc ui() =
    koi.addDrawLayer(koi.currentLayer(), vg):
      vg.beginPath()
      vg.rect(0, 0, koi.winWidth(), koi.winHeight())
      vg.fillColor(p.background)
      vg.fill()

    discard koi.button(10, 10, 100, 22, "Button")
    discard koi.button(10, 40, 100, 22, "Disabled", disabled=true)
    koi.textField(10, 70, 100, 22, text)
    koi.textArea(10, 100, 100, 60, area)

  uiScene("theme-transparent", ui)
  shot("normal")
  moveTo(20, 20)
  shot("hover")

  setTheme(oldTheme)

# }}}
# {{{ disabledScene()
#
# Clicking on disabled widgets must not change their values
proc disabledScene() =
  const Labels = @["One", "Two"]

  var
    idx   = 1
    idxs  = @[0, 1]
    value = 40.0
    c     = rgba(0.9, 0.3, 0.2, 0.5)
    c2    = green()

    sectionOpen      = true
    subSectionOpen   = false
    otherSectionOpen = false

  proc ui() =
    koi.radioButtons(10, 10, 100, 22, Labels, idx, disabled=true)
    koi.multiRadioButtons(130, 10, 100, 22, Labels, idxs, disabled=true)
    koi.horizScrollBar(10, 40, 100, 22, 0, 100, value, disabled=true)
    koi.vertScrollBar(130, 40, 22, 80, 0, 100, value, disabled=true)
    koi.horizSlider(10, 70, 100, 22, 0, 100, value, label="L", disabled=true)
    koi.vertSlider(160, 40, 22, 80, 0, 100, value, disabled=true)
    koi.color(10, 100, 100, 22, c, disabled=true)
    koi.color(10, 130, 100, 22, c2)
    koi.color(130, 130, 100, 22, c2, disabled=true)

    koi.beginScrollView(x=250, y=10, w=150, h=120)

    var ap = DefaultAutoLayoutParams
    ap.rowWidth = 150
    initAutoLayout(ap)

    discard koi.sectionHeader("Disabled", sectionOpen, disabled=true)
    if koi.sectionHeader("Section", otherSectionOpen):
      discard koi.subSectionHeader("Disabled", subSectionOpen, disabled=true)
    koi.endScrollView()

  uiScene("disabled", ui)
  for (x, y) in [(20.0, 20.0), (140.0, 20.0), (20.0, 50.0), (140.0, 50.0),
                 (20.0, 80.0), (170.0, 50.0), (20.0, 110.0), (300.0, 20.0)]:
    click(x, y); frame()

  # Pasting a colour must not change the disabled one either
  koi.setShortcuts(smLinux)
  moveTo(20, 140); key(keyC, {mkCtrl})
  moveTo(20, 110); key(keyV, {mkCtrl})
  koi.setShortcuts(DefaultShortcutMode)

  # Opening all sub-headers leaves the disabled one closed
  holdKey(keyLeftControl)
  click(300, 55); frame()
  releaseKey(keyLeftControl)
  frame()

  shot("clicked")

  doAssert idx   == 1
  doAssert idxs  == @[0, 1]
  doAssert value == 40
  doAssert c     == rgba(0.9, 0.3, 0.2, 0.5)

  doAssert sectionOpen
  doAssert otherSectionOpen
  doAssert not subSectionOpen

# }}}
# {{{ run*()
proc run*() =
  defaultStyleScenes()
  styleStateScenes()
  tooltipStyleScene()
  textPaddingStyleScene()
  colorStyleScene()
  checkTextColor()
  checkSliderText()
  themeScene()
  transparentThemeScene()
  disabledScene()

# }}}

# vim: et:ts=2:sw=2:fdm=marker
