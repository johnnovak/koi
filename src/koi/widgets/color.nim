# The colour picker

import std/lenientops
import std/math
import std/options

import nanovg except TextRow   # clashes with Koi's

import koi/deps/with
import koi/drawlist except Color   # clashes with NanoVG's
import koi/events
import koi/shapes
import koi/utils

import koi/core {.all.}
import koi/shortcuts {.all.}
import koi/styles {.all.}
import koi/widgets/label {.all.}
import koi/widgets/tooltip {.all.}
import koi/widgets/buttons {.all.}
import koi/widgets/textfield {.all.}
import koi/widgets/slider {.all.}
import koi/widgets/containers {.all.}


# {{{ Color

# {{{ Color style
type ColorStyle* = ref object
  box*:          BoxStyle    # the colour is drawn instead of the fill
  popup*:        PopupStyle
  radioButtons*: RadioButtonsStyle
  slider*:       SliderStyle
  textField*:    TextFieldStyle

proc makeColorStyle(p: Palette): ColorStyle =
  let
    borderColor = p.darkened(0.2)
    fill        = p.darkened(0.05)
    hoverFill   = p.hoverColor(fill, 0.05)
    barFill     = p.behindText(p.widgetTone(0.7))
    textColor   = p.tone(1.25)

  result = ColorStyle(
    box: BoxStyle(
      cornerRadius: p.cornerRadius,
      strokeWidth:  1.0,
      strokeColors: stateColors(borderColor)
    ),
    popup:        makePopupStyle(p),
    radioButtons: makeRadioButtonsStyle(p),
    slider:       makeSliderStyle(p),
    textField:    makeTextFieldStyle(p)
  )

  with result.radioButtons:
    padHoriz = 2.0
    padVert  = 3.0

    box.cornerRadius = p.smallRadius
    box.fillColors   = stateColors(normal=fill, hover=hoverFill, down=barFill,
                                   active=barFill)

    label.padHoriz = 0.0
    label.fontSize = p.fontSize - 1
    label.colors   = stateColors(normal=p.tone(0.75), down=textColor,
                                 active=p.strongText)

  with result.slider:
    track.cornerRadius = p.smallRadius
    track.fillColors   = stateColors(normal=fill, hover=hoverFill, down=fill)
    track.strokeWidth  = 1.0
    track.strokeColors = stateColors(borderColor)
    trackPad           = 0.0
    bar.cornerRadius   = p.smallRadius
    bar.fillColors     = stateColors(normal=barFill,
                                     hover=p.hoverColor(barFill),
                                     down=barFill)

    label.padHoriz = 5.0
    label.fontSize = p.fontSize - 1
    label.colors   = stateColors(normal=textColor, hover=p.tone(1.5),
                                 down=textColor)

    value.padHoriz = 5.0
    value.fontSize = p.fontSize - 1
    value.align    = haRight
    valuePrecision = 0

  with result.textField:
    box.cornerRadius = p.smallRadius
    box.fillColors   = stateColors(normal=fill, hover=hoverFill, active=fill)
    box.strokeWidth  = 1.0
    box.strokeColors = stateColors(borderColor)

    text.fontSize = p.fontSize - 1
    text.colors   = stateColors(textColor)

  result.slider.textField = result.textField.deepCopy

var DefaultColorStyle = makeColorStyle(getDarkPalette())

proc getDefaultColorStyle*(): ColorStyle =
  DefaultColorStyle.deepCopy

proc setDefaultColorStyle*(style: ColorStyle) =
  DefaultColorStyle = style.deepCopy

# }}}
# {{{ createCheckeredImage()
var g_checkeredImage: Image
var g_checkeredImageSize: float

proc createCheckeredImage(vg: NVGContext) =
  const a = 14
  g_checkeredImageSize = a.float

  let pxRatio = getPxRatio()

  g_checkeredImage = vg.renderToImage(
    width=(a*pxRatio).int, height=(a*pxRatio).int, pxRatio,
    {ifRepeatX, ifRepeatY}
  ):
    vg.scale(pxRatio, pxRatio)

    vg.strokeWidth(0)
    vg.fillColor(gray(0.7))
    vg.beginPath()
    vg.rect(0, 0, a, a)
    vg.fill()

    vg.fillColor(gray(0.4))
    vg.beginPath()
    vg.rect(0, 0, a*0.5, a*0.5)
    vg.fill()

    vg.beginPath()
    vg.rect(a*0.5, a*0.5, a, a)
    vg.fill()

# }}}
# {{{ colorWheel()
proc colorWheel(x, y, w, h: float; hue, sat, val: var float) =
  alias(ui, g_uiState)
  alias(cs, ui.colorPickerState)

  let (x, y) = addDrawOffset(x, y)

  let
    # Circle
    cx = x + w*0.5
    cy = y + h*0.5
    r1 = (if w < h: w else: h) * 0.5
    r0 = r1 - r1*0.20

    # Triangle
    x1 = cx + r0 * cos(5*PI/6)
    y1 = cy + r0 * sin(5*PI/6)
    x2 = cx + r0 * cos(PI/6)
    y2 = cy + r0 * sin(PI/6)
    x3 = cx + r0 * cos(1.5*PI)
    y3 = cy + r0 * sin(1.5*PI)


  proc wheelAngleFromCursor(): float =
    let dx = ui.mx - cx
    let dy = ui.my - cy
    result = arctan2(dy, dx)

  func hueFromWheelAngle(a: float): float =
    let aa = if a > 0: a else: 2*PI + a
    result = (aa / (2*PI) + 0.5) mod 1.0

  proc calcTriangleHalfPlaneDeterminants(): (float, float, float) =
    let m1 = (y3-y1)/(x3-x1)
    var mx = ui.mx - x1
    var my = ui.my - y1
    let dLeft = m1*mx - my

    let m2 = (y3-y2)/(x3-x2)
    mx = ui.mx - x2
    my = ui.my - y2
    let dRight = m2*mx - my

    let dBottom = if ui.my < y1: -1.0 else: 1.0
    result = (dLeft, dRight, dBottom)

  # Hit testing
  if cs.mouseMode == cmmNormal:
    if isHit(x, y, w, h) and ui.mbLeftDown:
      let
        dy = ui.my - cy
        a = wheelAngleFromCursor()
        r = dy / sin(a)

      if r >= r0 and r <= r1:
        hue = hueFromWheelAngle(a)
        cs.mouseMode = cmmDragWheel
        ui.focusCaptured = true
      else:
        let (dLeft, dRight, dBottom) = calcTriangleHalfPlaneDeterminants()
        let insideTriangle = dLeft < 0 and dRight < 0 and dBottom < 0
        if insideTriangle:
          cs.mouseMode = cmmDragTriangle
          ui.focusCaptured = true
        else:
          cs.mouseMode = cmmLMBDown  # LMB down outside of any active area

  elif cs.mouseMode == cmmLMBDown:
    if not ui.mbLeftDown:
      cs.mouseMode = cmmNormal

  # "Fall-through" from hit testing stage
  if cs.mouseMode == cmmDragWheel:
    if not ui.mbLeftDown:
      cs.mouseMode = cmmNormal
      ui.focusCaptured = false
    else:
      let a = wheelAngleFromCursor()
      hue = hueFromWheelAngle(a)

  elif cs.mouseMode == cmmDragTriangle:
    if not ui.mbLeftDown:
      cs.mouseMode = cmmNormal
      ui.focusCaptured = false
    else:
      var mx, my: float
      let (dLeft, dRight, dBottom) = calcTriangleHalfPlaneDeterminants()
      let insideTriangle = dLeft < 0 and dRight < 0 and dBottom < 0

      if insideTriangle:
        mx = ui.mx
        my = ui.my
      # Cursor is to the left of the left side -> project Y coord to the side
      elif dLeft > 0:
        my = clamp(ui.my, y3, y1)
        let dy = y1-y3
        mx = lerp(x1, x3, (y1-my)/dy)
      # Cursor is to the right of the right side -> project Y coord to the side
      elif dRight > 0:
        my = clamp(ui.my, y3, y1)
        let dy = y1-y3
        mx = lerp(x2, x3, (y1-my)/dy)
      # Cursor below the bottom side -> project the X coord to the side
      elif dBottom > 0:
        mx = clamp(ui.mx, x1, x2)
        my = y1

      # Convert screen-coordinates into "local" coordinates (triangle within
      # the unit-circle), so we can rotate them
      mx -= cx
      my -= cy

      var M: TransformMatrix
      M.rotate(2*PI/3)

      let (rx, ry) = transformPoint(M, mx, my)

      # Because of the rotation trick, we can easily calculate the saturation
      # and value from the "local" mouse coordinates (value runs along the
      # Y axis, saturation along the X axis)
      let dy = y1-y3
      val = ((ry)-(y3-cy)) / dy
      val = clamp(val, 0, 1)  # there's a chance to over/undershoot

      const Eps = 0.0001
      sat = if val < Eps: 0.0
            else:
              let xs = lerp(x3-cx, x1-cx, val)
              let xe = lerp(x3-cx, x2-cx, val)
              invLerp(xs, xe, rx)

      sat = clamp(sat, 0, 1)  # there's a chance to over/undershoot


  # Draw color wheel
  block:
    alias(dl, currDrawList)

    proc addMarker(x, y: float) =
      dl.addCircle(x, y, r=5, Fill(), strokeColor=black(0.8), strokeWidth=1)
      dl.addCircle(x, y, r=4, Fill(), strokeColor=white(0.8), strokeWidth=1)

    # Draw triangle
    dl.addTriangle(x1, y1, x2, y2, x3, y3,
                   linearGradient(x3, y3, x2, y2,
                                  hsla(hue, 1.0, 0.5, 1.0), white()))

    dl.addTriangle(x1, y1, x2, y2, x3, y3,
                   linearGradient(x1, y1, (x2+x3)*0.5, (y2+y3)*0.5,
                                  black(), black(0)))

    # Draw triangle marker. The first corner is black, the second one is white,
    # and the third one is the pure hue.
    let
      xs = lerp(x1, x2, val)
      ys = lerp(y1, y2, val)
      xe = lerp(x1, x3, val)
      ye = lerp(y1, y3, val)

    addMarker(lerp(xs, xe, sat), lerp(ys, ye, sat))

    # Draw wheel
    const Segments = 6

    let
      r  = (r0 + r1)*0.5

      # Hides the gaps between the segments
      da = 0.5 / r1

    for i in 0..<Segments:
      let
        a0 =  float(i)        / Segments * 2*PI - da
        a1 = (float(i) + 1.0) / Segments * 2*PI + da

      dl.beginPath()
      dl.arc(cx, cy, r0, a0, a1)
      dl.arc(cx, cy, r1, a1, a0)
      dl.closePath()

      dl.addPath(linearGradient(cx + r*cos(a0), cy + r*sin(a0),
                                cx + r*cos(a1), cy + r*sin(a1),
                                hsla(0.5 + a0 / (2*PI), 1.0, 0.5, 1.0),
                                hsla(0.5 + a1 / (2*PI), 1.0, 0.5, 1.0)))

    # Draw wheel marker
    let a = PI + hue * 2*PI
    addMarker(cx + r*cos(a), cy + r*sin(a))

# }}}
# {{{ color()
proc color(id: ItemId, x, y, w, h: float, color_out: var Color,
           disabled: bool = false, style: ColorStyle = DefaultColorStyle) =
  alias(ui, g_uiState)
  alias(s, style)
  alias(cs, ui.colorPickerState)

  var color = color_out

  let (ox, oy) = (x, y)
  let (x, y) = addDrawOffset(x, y)

  if isHit(x, y, w, h):
    # Handle copy/paste color
    if hasEvent() and
       ui.currEvent.kind == ekKey and
       ui.currEvent.action in {kaDown}:

      let sc = mkKeyShortcut(ui.currEvent.key, ui.currEvent.mods)

      if sc == g_copyColorShortcut:
        setEventHandled()
        cs.colorCopyBuffer = color.some
      elif sc == g_pasteColorShortcut and not disabled:
        setEventHandled()
        if cs.colorCopyBuffer.isSome:
          color_out = cs.colorCopyBuffer.get

    # Handle open colorpicker popup
    if not disabled and ui.mbLeftDown and hasNoActiveItem():
      cs.activeItem = id
      cs.opened = true
      cs.mouseMode = cmmNormal


  const PopupWidth = 180.0

  if cs.activeItem == id:
    if not beginPopup(w=PopupWidth, h=311, ax=ox-1, ay=oy, aw=w+2, ah=h,
                      style=s.popup):
      cs.activeItem = 0
    else:
      const startY = 14.0
      var
        x = 14.0
        y = x
        w = PopupWidth - 2*x
        h = 20.0

      y = 178.0

      cs.lastColorMode = cs.colorMode

      radioButtons(
        x, y, w+2, h+2,
        labels = @["RGB", "HSV", "Hex"],
        cs.colorMode, style=s.radioButtons)

      y += 30

      const
        RgbMax   = 255
        AlphaMax = 255

      case cs.colorMode
      of ccmRGB:
        var
          r = color.r.float * RgbMax
          g = color.g.float * RgbMax
          b = color.b.float * RgbMax
          a = color.a.float * AlphaMax

        let (oldR, oldG, oldB, oldA) = (r, g, b, a)

        horizSlider(x, y, w, h, startVal=0, endVal=RgbMax, r,
                    grouping=wgStart, label="R", style=s.slider)

        y += 20
        horizSlider(x, y, w, h, startVal=0, endVal=RgbMax, g,
                    grouping=wgMiddle, label="G", style=s.slider)

        y += 20
        horizSlider(x, y, w, h, startVal=0, endVal=RgbMax, b,
                    grouping=wgEnd, label="B", style=s.slider)

        y += 30
        horizSlider(x, y, w, h-1, startVal=0, endVal=AlphaMax, a,
                    label="A", style=s.slider)

        const Eps = 0.0001
        var (hue, sat, val) = rgba(r/RgbMax, g/RgbMax, b/RgbMax,
                                   a/AlphaMax).toHSV

        if sat < Eps or r < Eps and g < Eps and b < Eps:
          hue = cs.lastHue

        let (oldHue, oldSat, oldVal) = (hue, sat, val)

        colorWheel(x, startY, w+0.5, w+0.5, hue, sat, val)

        cs.lastHue = hue

        # Only write the color if it has been changed, otherwise the
        # conversions would alter it slightly
        if (hue, sat, val) != (oldHue, oldSat, oldVal):
          color_out = hsva(hue, sat, val, a/AlphaMax)

        elif (r, g, b, a) != (oldR, oldG, oldB, oldA):
          color_out = rgba(r/RgbMax, g/RgbMax, b/RgbMax, a/AlphaMax)


      of ccmHSV:
        const
          HueMax = 360
          SatMax = 100
          ValMax = 100

        if cs.opened or cs.lastColorMode != ccmHSV:
          (cs.h, cs.s, cs.v) = color.toHSV

        var
          hue = cs.h * HueMax
          sat = cs.s * SatMax
          val = cs.v * ValMax

        var a = color.a.float * AlphaMax

        let (oldHue, oldSat, oldVal, oldA) = (hue, sat, val, a)

        horizSlider(x, y, w, h, startVal=0, endVal=HueMax, hue,
                    grouping=wgStart, label="H", style=s.slider)

        y += 20
        horizSlider(x, y, w, h, startVal=0, endVal=SatMax, sat,
                    grouping=wgMiddle, label="S", style=s.slider)

        y += 20
        horizSlider(x, y, w, h, startVal=0, endVal=ValMax, val,
                    grouping=wgEnd, label="V", style=s.slider)

        y += 30
        horizSlider(x, y, w, h-1, startVal=0, endVal=AlphaMax, a,
                    label="A", style=s.slider)

        let slidersChanged = (hue, sat, val, a) !=
                             (oldHue, oldSat, oldVal, oldA)

        (cs.h, cs.s, cs.v) = (hue/HueMax, sat/SatMax, val/ValMax)

        let (oldH, oldS, oldV) = (cs.h, cs.s, cs.v)

        colorWheel(x, startY, w+0.5, w+0.5, cs.h, cs.s, cs.v)

        if slidersChanged or (cs.h, cs.s, cs.v) != (oldH, oldS, oldV):
          color_out = hsva(cs.h, cs.s, cs.v, a/AlphaMax)


      of ccmHex:
        if cs.opened or cs.lastColorMode != ccmHex:
          cs.hexString = color.toHex

        var a = color.a.float * AlphaMax

        let (oldHexString, oldA) = (cs.hexString, a)

        textField(x, y, w, h-1, cs.hexString, style=s.textField)

        y += 20 + 20 + 30
        horizSlider(x, y, w, h-1, startVal=0, endVal=AlphaMax, a,
                    label="A", style=s.slider)

        # Keep the current color until a valid one has been entered
        if cs.hexString != oldHexString:
          color = colorFromHexStr(cs.hexString, default=color)
                    .withAlpha(color.a.float)

        if a != oldA:
          color = color.withAlpha(a/AlphaMax)

        if ui.textFieldState.state == tfsDefault:
          cs.hexString = color.toHex

        var (hue, sat, val) = color.toHSV
        let (oldHue, oldSat, oldVal) = (hue, sat, val)

        colorWheel(x, startY, w+0.5, w+0.5, hue, sat, val)

        if (hue, sat, val) != (oldHue, oldSat, oldVal):
          color        = hsva(hue, sat, val, color.a.float)
          cs.hexString = color.toHex

        color_out = color


      # Make sure 'opened' is only true in the first frame after opening the
      # color picker
      cs.opened = false

      endPopup()

  # Draw color widget
  #
  # This must come after the popup because editing the hex value changes the
  # color
  block:
    alias(dl, currDrawList)

    let state = if   disabled: wsDisabled
                elif cs.activeItem == id: wsActive
                elif isHit(x, y, w, h) and hasNoActiveItem(): wsHover
                else: wsNormal

    let
      alpha = if disabled: 0.5 else: 1.0

      # The checkered background must only be visible through transparent
      # colours, so it's fainter than the colour on top of it
      checkeredAlpha = if disabled: alpha * (1-color.a) / (1 - alpha*color.a)
                       else: 1.0

    # it's important to use "unsnapped" x & y coords here
    let checkeredFill = imageFill(g_checkeredImage, x=ox+x, y=oy+y,
                                  w=g_checkeredImageSize,
                                  h=g_checkeredImageSize,
                                  tint=white(checkeredAlpha))

    let
      (x, y, w, h) = snapToGrid(x, y, w, h, s.box.strokeWidth)
      cr = s.box.cornerRadius

      colorWidth        = floor(w*0.5)+0.5
      colorCornerRadius = CornerRadius(topLeft: cr, bottomLeft: cr)

      alphaX            = x + colorWidth
      alphaWidth        = w - colorWidth
      alphaCornerRadius = CornerRadius(topRight: cr, bottomRight: cr)

    dl.addRect(x, y, colorWidth, h, colorCornerRadius,
               fill=color.withAlpha(alpha))

    dl.addRect(alphaX, y, alphaWidth, h, alphaCornerRadius, fill=checkeredFill)
    dl.addRect(alphaX, y, alphaWidth, h, alphaCornerRadius,
               fill=color.scaleAlpha(alpha))

    dl.addRect(x, y, w, h, cornerRadius=cr, fill=Color(),
               strokeColor=s.box.strokeColors.forState(state),
               s.box.strokeWidth)

# }}}
# {{{ Color templates

template color*(x, y, w, h: float, col: var Color,
                disabled: bool = false,
                style: ColorStyle = DefaultColorStyle) =
  let i = instantiationInfo(fullPaths=true)
  let id = getNextId(i.filename, i.line)

  color(id, x, y, w, h, col, disabled, style)


template color*(col: var Color,
                disabled: bool = false,
                style: ColorStyle = DefaultColorStyle) =
  let i = instantiationInfo(fullPaths=true)
  let id = getNextId(i.filename, i.line)

  autoLayoutPre()

  color(id,
        g_uiState.autoLayoutState.x, autoLayoutNextY(),
        autoLayoutNextItemWidth(), autoLayoutNextItemHeight(),
        col, disabled, style)

  autoLayoutPost()

# }}}

# }}}

# vim: et:ts=2:sw=2:fdm=marker
