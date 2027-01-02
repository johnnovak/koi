# Sliders

import std/lenientops
import std/math
import std/strutils

import nanovg except TextRow   # clashes with Koi's

import koi/deps/with
import koi/drawlist except Color   # clashes with NanoVG's
import koi/utils

import koi/core {.all.}
import koi/styles {.all.}
import koi/widgets/label {.all.}
import koi/widgets/tooltip {.all.}
import koi/widgets/textfield {.all.}


# {{{ Slider

# {{{ Slider style

type SliderStyle* = ref object
  track*:              BoxStyle
  trackPad*:           float
  bar*:                BoxStyle
  label*:              LabelStyle
  value*:              LabelStyle
  valuePrecision*:     Natural
  valueSuffix*:        string
  textField*:          TextFieldStyle    # for editing the value
  cursorFollowsValue*: bool

proc makeSliderStyle(p: Palette): SliderStyle =
  let
    track       = p.behindText(p.onBackground(p.widget))
    trackRadius = p.cornerRadius * 2

  result = SliderStyle(
    track: BoxStyle(
      cornerRadius: trackRadius,
      fillColors:   stateColors(normal=track, hover=p.hoverColor(track),
                                down=track),
      strokeWidth:  0.0,
      strokeColors: stateColors(black())
    ),
    trackPad: 3.0,

    bar: BoxStyle(
      cornerRadius: trackRadius * 0.8,
      fillColors:   stateColors(p.barColor(track)),
      strokeWidth:  0.0
    ),
    label:              makeLabelStyle(p),
    value:              makeLabelStyle(p),
    valuePrecision:     3,
    valueSuffix:        "",
    textField:          makeRawTextFieldStyle(p),
    cursorFollowsValue: true
  )

  with result:
    label.padHoriz = 8.0
    label.align    = haLeft
    label.colors   = stateColors(p.strongText)

    value.padHoriz = 8.0
    value.align    = haCenter
    value.colors   = stateColors(p.strongText)

var DefaultSliderStyle = makeSliderStyle(getDarkPalette())

proc getDefaultSliderStyle*(): SliderStyle =
  DefaultSliderStyle.deepCopy

proc setDefaultSliderStyle*(style: SliderStyle) =
  DefaultSliderStyle = style.deepCopy

# }}}
# {{{ horizSlider()
proc horizSlider(id:         ItemId,
                 x, y, w, h: float,
                 startVal:   float,
                 endVal:     float,
                 value_out:  var float,
                 tooltip:    string = "",
                 disabled:   bool = false,
                 label:      string = "",
                 style:      SliderStyle = DefaultSliderStyle,
                 grouping:   WidgetGrouping = wgNone) =

  alias(ui, g_uiState)
  alias(ss, ui.sliderState)
  alias(s, style)

  var value = value_out.clampToRange(startVal, endVal)

  let (ox, oy) = (x, y)
  let (x, y) = addDrawOffset(x, y)

  let
    posMinX = x + s.trackPad
    posMaxX = x + w - s.trackPad

  # Calculate current slider position
  func calcPosX(val: float): float =
    let t = invLerp(startVal, endVal, val)
    lerp(posMinX, posMaxX, t)

  func formatValue(value: float, trimZeros: bool): string =
    let precision = s.valuePrecision
    result = if precision == 0: $value.int
             else: value.formatFloat(ffDecimal, precision)
    if trimZeros: trimZeros(result)
    result &= s.valueSuffix

  let posX = calcPosX(value)

  # Hit testing
  if ss.editModeItem == id:
    setActive(id)
  elif isHit(x, y, w, h):
    setHot(id)
    if not disabled and ui.mbLeftDown and hasNoActiveItem():
      setActive(id)

  # New position & value calculation
  var newPosX = posX

  if isActive(id):
    case ss.state:
    of ssDefault:
      ui.x0 = ui.mx
      ui.dragX = ui.mx
      ui.dragY = -1.0
      ui.widgetMouseDrag = true
      ss.state = ssDragHidden
      ss.cursorMoved = false
      ss.oldValue = value
      disableCursor()

    of ssDragHidden:
      if ui.dragX != ui.dx:
        ss.cursorMoved = true

      if not ui.mbLeftDown and not ss.cursorMoved:
        ss.state        = ssEditValue
        ss.valueText    = formatValue(value, trimZeros=true)
        ss.editModeItem = id
        showCursor()

      else:
        # Technically, the cursor can move outside the widget when it's
        # disabled in "drag hidden" mode, and then it will cease to be "hot".
        # But in order to not break the tooltip processing logic, we're making
        # here sure the widget is always hot in "drag hidden" mode.
        setHot(id)

        let d = if shiftDown():
          if altDown(): SliderUltraFineDragDivisor
          else:         SliderFineDragDivisor
        else: 1

        let dx = (ui.dx - ui.x0) / d

        newPosX = clamp(posX + dx, posMinX, posMaxX)
        let t = invLerp(posMinX, posMaxX, newPosX)
        value = lerp(startVal, endVal, t)
        ui.x0 = ui.dx

        ss.cursorPosX = if s.cursorFollowsValue: newPosX
                        else: ui.dragX

    of ssEditValue:
      discard

    of ssCancel:
      value = ss.oldValue
      if not ui.mbLeftDown:
        ss.state = ssDefault

  value_out = value

  # Draw slider
  block:
    alias(dl, currDrawList)

    let state = if   disabled: wsDisabled
                elif isHot(id) and hasNoActiveItem(): wsHover
                elif isActive(id): wsDown
                else: wsNormal

    let sw = s.track.strokeWidth
    let (x, y, w, h) = snapToGrid(x, y, w, h, sw)

    func groupedCornerRadius(r: float): CornerRadius =
      case grouping
      of wgNone:   cornerRadius(r)
      of wgStart:  CornerRadius(topLeft: r, topRight: r)
      of wgMiddle: cornerRadius(0)
      of wgEnd:    CornerRadius(bottomRight: r, bottomLeft: r)

    let trackCornerRadius = groupedCornerRadius(s.track.cornerRadius)

    # Draw track background
    dl.addRect(x, y, w, h, trackCornerRadius,
               s.track.fillColors.forState(state))

    if not (ss.editModeItem == id and ss.state == ssEditValue):
      # Draw slider bar
      let
        vx = x + s.trackPad
        vy = y + s.trackPad
        vw = w - s.trackPad*2
        vh = h - s.trackPad*2
        cr = s.bar.cornerRadius

        # TODO hacky
        barW = (newPosX - vx).int + (if sw mod 2 == 1: 0.5 else: 0)

      # Only the right edge must be clipped, hence the extra padding
      let
        pad   = max(s.bar.strokeWidth, 1)
        clipX = vx - pad
        clipY = vy - pad
        clipW = barW + pad
        clipH = vh + pad*2

      dl.pushClip(clipX, clipY, clipW, clipH)
      dl.addBox(vx, vy, vw, vh, groupedCornerRadius(cr), state, s.bar)
      dl.popClip()

      # Draw label text
      dl.addLabel(x, y, w, h, label, state, s.label)

      # Draw value text
      let valueString = formatValue(value, trimZeros=false)

      dl.addLabel(x, y, w, h, valueString, state, s.value)

    # Draw track outline
    dl.addRect(x, y, w, h, trackCornerRadius, fill=Color(),
               s.track.strokeColors.forState(state), strokeWidth=sw)

  # Handle text field edit mode
  if isActive(id) and ss.state == ssEditValue:
    ss.valueText.removeSuffix(s.valueSuffix)

    rawTextField(ox, oy, w, h, ss.valueText, activate=true,
                 style=s.textField)

    if ui.textFieldState.state == tfsDefault:
      value = try:
        let f = parseFloat(ss.valueText)
        if   f.isNaN:           value
        elif startVal < endVal: clamp(f, startVal, endVal)
        else:                   clamp(f, endVal, startVal)
      except: value

      value_out = value
      newPosX = calcPosX(value)

      ss.editModeItem = 0
      ss.state        = ssDefault

      # Needed for the tooltips to work correctly
      setHot(id)

    else:
      setActive(id)
      setHot(id)

  if isHot(id):
    handleTooltip(id, tooltip)

# }}}
# {{{ horizSlider templates

template horizSlider*(x, y, w, h: float,
                      startVal:   float = 0.0,
                      endVal:     float = 1.0,
                      value:      var float,
                      tooltip:    string = "",
                      disabled:   bool = false,
                      label:      string = "",
                      style:      SliderStyle = DefaultSliderStyle,
                      grouping:   WidgetGrouping = wgNone) =

  let i = instantiationInfo(fullPaths=true)
  let id = getNextId(i.filename, i.line)

  horizSlider(id, x, y, w, h, startVal, endVal, value, tooltip, disabled,
              label, style, grouping)


template horizSlider*(startVal:   float = 0.0,
                      endVal:     float = 1.0,
                      value:      var float,
                      tooltip:    string = "",
                      disabled:   bool = false,
                      label:      string = "",
                      style:      SliderStyle = DefaultSliderStyle,
                      grouping:   WidgetGrouping = wgNone) =

  let i = instantiationInfo(fullPaths=true)
  let id = getNextId(i.filename, i.line)

  autoLayoutPre()

  horizSlider(id,
              g_uiState.autoLayoutState.x, autoLayoutNextY(),
              autoLayoutNextItemWidth(), autoLayoutNextItemHeight(),
              startVal, endVal, value, tooltip, disabled, label, style,
              grouping)

  autoLayoutPost()

# }}}
# {{{ vertSlider()
#
# Only draws the track and the bar, so the style's fields for the label, the
# value, and editing the value have no effect
proc vertSlider(id:         ItemId,
                x, y, w, h: float,
                startVal:   float,
                endVal:     float,
                value_out:  var float,
                tooltip:    string = "",
                disabled:   bool = false,
                style:      SliderStyle = DefaultSliderStyle) =

  alias(ui, g_uiState)
  alias(ss, ui.sliderState)
  alias(s,  style)

  var value = value_out.clampToRange(startVal, endVal)

  let (x, y) = addDrawOffset(x, y)

  let
    posMinY = y + h - s.trackPad
    posMaxY = y + s.trackPad

  # Calculate current slider position
  func calcPosY(val: float): float =
    let t = invLerp(startVal, endVal, val)
    lerp(posMinY, posMaxY, t)

  let posY = calcPosY(value)

  # Hit testing
  if isHit(x, y, w, h):
    setHot(id)
    if not disabled and ui.mbLeftDown and hasNoActiveItem():
      setActive(id)

  # New position & value calculation
  var newPosY = posY

  if isActive(id):
    case ss.state:
    of ssDefault:
      ui.y0 = ui.my
      ui.dragX = -1.0
      ui.dragY = ui.my
      ui.widgetMouseDrag = true
      ss.oldValue = value
      disableCursor()
      ss.state = ssDragHidden

    of ssDragHidden:
      # Technically, the cursor can move outside the widget when it's disabled
      # in "drag hidden" mode, and then it will cease to be "hot". But in
      # order to not break the tooltip processing logic, we're making here
      # sure the widget is always hot in "drag hidden" mode.
      setHot(id)

      let d = if shiftDown():
        if altDown(): SliderUltraFineDragDivisor
        else:         SliderFineDragDivisor
      else: 1

      let dy = (ui.dy - ui.y0) / d

      newPosY = clamp(posY + dy, posMaxY, posMinY)
      let t = invLerp(posMinY, posMaxY, newPosY)
      value = lerp(startVal, endVal, t)
      ui.y0 = ui.dy

      ss.cursorPosY = if s.cursorFollowsValue: newPosY
                      else: ui.dragY

    of ssEditValue:
      discard

    of ssCancel:
      value = ss.oldValue
      if not ui.mbLeftDown:
        ss.state = ssDefault

  value_out = value

  # Draw slider
  block:
    alias(dl, currDrawList)

    let state = if   disabled: wsDisabled
                elif isHot(id) and hasNoActiveItem(): wsHover
                elif isActive(id): wsDown
                else: wsNormal

    let sw = s.track.strokeWidth
    let (x, y, w, h) = snapToGrid(x, y, w, h, sw)

    # Draw track background
    dl.addRect(x, y, w, h, s.track.cornerRadius,
               s.track.fillColors.forState(state))

    # Draw value
    let
      vx = x + s.trackPad
      vy = newPosY
      vw = w - s.trackPad*2
      vh = y + h - newPosY - s.trackPad

    dl.addBox(vx, vy, vw, vh, state, s.bar)

    # Draw track outline
    dl.addRect(x, y, w, h, s.track.cornerRadius, fill=Color(),
               s.track.strokeColors.forState(state), strokeWidth=sw)

  if isHot(id):
    handleTooltip(id, tooltip)

# }}}
# {{{ vertSlider templates

template vertSlider*(x, y, w, h: float,
                     startVal:   float,
                     endVal:     float,
                     value:      var float,
                     tooltip:    string = "",
                     disabled:   bool = false,
                     style:      SliderStyle = DefaultSliderStyle) =

  let i = instantiationInfo(fullPaths=true)
  let id = getNextId(i.filename, i.line)

  vertSlider(id, x, y, w, h, startVal, endVal, value, tooltip, disabled,
             style)

# }}}
# {{{ sliderPost
proc sliderPost() =
  alias(ui, g_uiState)
  alias(ss, ui.sliderState)

  # Handle release active slider outside of the widget
  if hasActiveItem():
    if not ui.mbLeftDown or ui.mbRightDown:
      if ss.state == ssDragHidden:
        ss.state = if ui.mbRightDown: ssCancel else: ssDefault
        showCursor()
        if ui.dragX > -1.0:
          setCursorPosX(ss.cursorPosX)
        else:
          setCursorPosY(ss.cursorPosY)

      ui.widgetMouseDrag = false

# }}}

# }}}

# vim: et:ts=2:sw=2:fdm=marker
