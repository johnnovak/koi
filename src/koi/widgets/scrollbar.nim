# Scroll bars

import std/math

import nanovg except TextRow   # clashes with Koi's

import koi/drawlist except Color   # clashes with NanoVG's
import koi/utils

import koi/core {.all.}
import koi/styles {.all.}
import koi/widgets/tooltip {.all.}


# {{{ ScrollBar

# {{{ ScrollBar style

type ScrollBarAutoFadeStyle* = ref object
  enabled*:    bool
  distance*:   float
  startAlpha*: float
  endAlpha*:   float

type ScrollBarStyle* = ref object
  track*:        BoxStyle
  thumb*:        BoxStyle
  thumbMinSize*: float
  thumbPad*:     float
  autoFade*:     ScrollBarAutoFadeStyle

proc makeScrollBarStyle(p: Palette): ScrollBarStyle =
  let thumb = p.barColor(p.widget)

  ScrollBarStyle(
    track: BoxStyle(
      cornerRadius: p.cornerRadius,
      fillColors:   stateColors(normal=p.widget, hover=p.hoverColor(p.widget),
                                down=p.widget),
      strokeWidth:  0.0,
      strokeColors: stateColors(black())
    ),
    thumb: BoxStyle(
      cornerRadius: p.smallRadius,
      fillColors:   stateColors(normal=thumb, hover=p.hoverColor(thumb),
                                down=p.pressedColor),
      strokeWidth:  0.0,
      strokeColors: stateColors(black())
    ),
    thumbMinSize: 10.0,
    thumbPad:     3.0,

    autoFade: ScrollBarAutoFadeStyle(
      enabled:    false,
      distance:   60.0,
      startAlpha: 0.5,
      endAlpha:   1.0
    )
  )

proc makeInnerScrollBarStyle(p: Palette): ScrollBarStyle =
  # For scroll bars inside of other widgets, which only show the thumb
  result = makeScrollBarStyle(p)

  result.track.fillColors = stateColors(black(0))
  result.thumb.fillColors = stateColors(normal=p.widgetTone(1.05),
                                        hover=p.widgetTone(1.2),
                                        down=p.widgetTone(0.95))

var DefaultScrollBarStyle = makeScrollBarStyle(getDarkPalette())

proc getDefaultScrollBarStyle*(): ScrollBarStyle =
  DefaultScrollBarStyle.deepCopy

proc setDefaultScrollBarStyle*(style: ScrollBarStyle) =
  DefaultScrollBarStyle = style.deepCopy

# }}}
# {{{ ScrollBarDrawParams
type
  ScrollBarDrawParams = object
    horiz*:           bool
    x*, y*, w*, h*:   float
    thumbPos*:        float   # along the direction of the scroll bar
    thumbW*, thumbH*: float
    state*:           WidgetState
    alpha*:           float   # zero if the scroll bar is not visible

# }}}
# {{{ calcScrollBarAlpha()
proc calcScrollBarAlpha(distance: float, alongside: bool,
                        style: ScrollBarStyle): float =
  alias(s, style)

  if not s.autoFade.enabled: 1.0

  elif distance < s.autoFade.distance and alongside and
       not g_uiState.focusCaptured:

    lerp(s.autoFade.endAlpha, s.autoFade.startAlpha,
         distance / s.autoFade.distance)
  else: 0.0

# }}}
# {{{ addScrollBar()
proc addScrollBar(dl: var DrawList; p: ScrollBarDrawParams;
                  style: ScrollBarStyle) =
  alias(s, style)

  if p.alpha <= 0: return

  # Draw track
  var (x, y, w, h) = snapToGrid(p.x, p.y, p.w, p.h, s.track.strokeWidth)

  dl.addBox(x, y, w, h, p.state, s.track, p.alpha)

  # Draw thumb
  (x, y, w, h) = snapToGrid(x, y, w, h, s.thumb.strokeWidth)

  let (thumbX, thumbY) = if p.horiz: (p.thumbPos, y + s.thumbPad)
                         else:       (x + s.thumbPad, p.thumbPos)

  dl.addBox(thumbX, thumbY, p.thumbW, p.thumbH, p.state, s.thumb, p.alpha)

# }}}
# {{{ updateHorizScrollBar()

# This only handles the input, so widgets that contain a scroll bar can draw
# their scrolled contents before drawing the scroll bar on top.
#
# Must be kept in sync with updateVertScrollBar!
proc updateHorizScrollBar(id:         ItemId,
                          x, y, w, h: float,
                          startVal:   float,
                          endVal:     float,
                          value_out:  var float,
                          tooltip:    string = "",
                          disabled:   bool = false,
                          thumbSize:  float = -1.0,
                          clickStep:  float = -1.0,
                          style:      ScrollBarStyle
                         ): ScrollBarDrawParams =

  alias(ui, g_uiState)
  alias(sb, ui.scrollBarState)
  alias(s, style)

  var value = value_out.clampToRange(startVal, endVal)

  var thumbSize = if thumbSize > abs(startVal - endVal): -1.0 else: thumbSize
  let clickStep = if clickStep > abs(startVal - endVal): -1.0 else: clickStep

  let (x, y) = addDrawOffset(x, y)

  # Calculate current thumb position
  if thumbSize < 0: thumbSize = 0.000001

  let
    thumbW = max((w - s.thumbPad*2) / (abs(startVal - endVal) / thumbSize),
                 s.thumbMinSize)

    thumbH    = h - s.thumbPad*2
    thumbMinX = x + s.thumbPad
    thumbMaxX = max(x + w - s.thumbPad - thumbW, thumbMinX)

  func calcThumbX(val: float): float =
    let t = invLerp(startVal, endVal, val)
    lerp(thumbMinX, thumbMaxX, t)

  let thumbX = calcThumbX(value)

  # Hit testing
  if isHit(x, y, w, h):
    setHot(id)
    if not disabled and ui.mbLeftDown and hasNoActiveItem():
      setActive(id)

  let insideThumb = mouseInside(thumbX, y, thumbW, h)

  # New thumb position & value calculation
  var
    newThumbX = thumbX
    newValue = value

  func calcNewValue(newThumbX: float): float =
    # There's no room for moving the thumb in very short scroll bars
    if thumbMinX == thumbMaxX: return value

    let t = invLerp(thumbMinX, thumbMaxX, newThumbX)
    lerp(startVal, endVal, t)

  proc calcNewValueTrackClick(newValue: float): float =
    let clickStep = if clickStep < 0: abs(startVal - endVal) * 0.1
                    else: clickStep

    let (s, e) = if startVal < endVal: (startVal, endVal)
                 else: (endVal, startVal)
    # TODO newValue is captured, isn't this a bug?
    clamp(newValue + sb.clickDir * clickStep, s, e)

  if isActive(id):
    case sb.state
    of sbsDefault:
      if insideThumb:
        ui.x0 = ui.mx
        if shiftDown():
          disableCursor()
          sb.state = sbsDragHidden
        else:
          sb.state = sbsDragNormal
        ui.widgetMouseDrag = true
      else:
        let s = sgn(endVal - startVal).float
        if ui.mx < thumbX: sb.clickDir = -1 * s
        else:              sb.clickDir =  1 * s
        sb.state = sbsTrackClickFirst
        ui.t0    = currTime()

    of sbsDragNormal:
      if shiftDown():
        disableCursor()
        sb.state = sbsDragHidden
      else:
        let dx = ui.dx - ui.x0

        newThumbX = clamp(thumbX + dx, thumbMinX, thumbMaxX)
        newValue = calcNewValue(newThumbX)

        ui.x0 = clamp(ui.dx, thumbMinX, thumbMaxX + thumbW)

    of sbsDragHidden:
      # TODO not needed with widgetMouseDrag
      # Technically, the cursor can move outside the widget when it's disabled
      # in "drag hidden" mode, and then it will cease to be "hot". But in
      # order to not break the tooltip processing logic, we're making here
      # sure the widget is always hot in "drag hidden" mode.
#      setHot(id)

      if shiftDown():
        let d = if altDown(): ScrollBarUltraFineDragDivisor
                else:         ScrollBarFineDragDivisor
        let dx = (ui.dx - ui.x0) / d

        newThumbX = clamp(thumbX + dx, thumbMinX, thumbMaxX)
        newValue = calcNewValue(newThumbX)

        ui.x0 = ui.dx
        ui.dragX = newThumbX + thumbW*0.5
        ui.dragY = -1.0
      else:
        sb.state = sbsDragNormal
        showCursor()
        setCursorPosX(ui.dragX)
        ui.dx = ui.dragX
        ui.x0 = ui.dragX

    of sbsTrackClickFirst:
      newValue = calcNewValueTrackClick(newValue)
      newThumbX = calcThumbX(newValue)

      sb.state = sbsTrackClickDelay
      ui.t0    = currTime()
      setFramesLeft()

    of sbsTrackClickDelay:
      if currTime() - ui.t0 > ScrollBarTrackClickRepeatDelay:
        sb.state = sbsTrackClickRepeat
      setFramesLeft()

    of sbsTrackClickRepeat:
      if isHot(id):
        if currTime() - ui.t0 > ScrollBarTrackClickRepeatTimeout:
          newValue = calcNewValueTrackClick(newValue)
          newThumbX = calcThumbX(newValue)

          if sb.clickDir * sgn(endVal - startVal).float > 0:
            if newThumbX + thumbW > ui.mx:
              newThumbX = thumbX
              newValue = value
          else:
            if newThumbX < ui.mx:
              newThumbX = thumbX
              newValue = value

          ui.t0 = currTime()
      else:
        ui.t0 = currTime()
      setFramesLeft()

  value_out = newValue

  if isHot(id):
    handleTooltip(id, tooltip)

  let state = if   disabled: wsDisabled
              elif isHot(id) and hasNoActiveItem(): wsHover
              elif isActive(id): wsDown
              else: wsNormal

  let alpha = calcScrollBarAlpha(distance=abs(y - ui.my),
                                 alongside=ui.mx >= x and ui.mx <= x + w,
                                 style)
  ScrollBarDrawParams(
    horiz:    true,
    x:        x,
    y:        y,
    w:        w,
    h:        h,
    thumbPos: newThumbX,
    thumbW:   thumbW,
    thumbH:   thumbH,
    state:    state,
    alpha:    alpha
  )

# }}}
# {{{ updateVertScrollBar()

# Must be kept in sync with updateHorizScrollBar!
proc updateVertScrollBar(id:         ItemId,
                         x, y, w, h: float,
                         startVal:   float,
                         endVal:     float,
                         value_out:  var float,
                         tooltip:    string = "",
                         disabled:   bool = false,
                         thumbSize:  float = -1.0,
                         clickStep:  float = -1.0,
                         style:      ScrollBarStyle
                        ): ScrollBarDrawParams =

  alias(ui, g_uiState)
  alias(sb, ui.scrollBarState)
  alias(s, style)

  var value = value_out.clampToRange(startVal, endVal)

  var thumbSize = if thumbSize > abs(startVal - endVal): -1.0 else: thumbSize
  let clickStep = if clickStep > abs(startVal - endVal): -1.0 else: clickStep

  let (x, y) = addDrawOffset(x, y)

  # Calculate current thumb position
  if thumbSize < 0: thumbSize = 0.000001

  let
    thumbW = w - s.thumbPad*2

    thumbH = max((h - s.thumbPad*2) / (abs(startVal - endVal) / thumbSize),
                 s.thumbMinSize)

    thumbMinY = y + s.thumbPad
    thumbMaxY = max(y + h - s.thumbPad - thumbH, thumbMinY)

  func calcThumbY(value: float): float =
    let t = invLerp(startVal, endVal, value)
    lerp(thumbMinY, thumbMaxY, t)

  let thumbY = calcThumbY(value)

  # Hit testing
  if isHit(x, y, w, h):
    setHot(id)
    if not disabled and ui.mbLeftDown and hasNoActiveItem():
      setActive(id)

  let insideThumb = mouseInside(x, thumbY, w, thumbH)

  # New thumb position & value calculation
  var
    newThumbY = thumbY
    newValue = value

  func calcNewValue(newThumbY: float): float =
    # There's no room for moving the thumb in very short scroll bars
    if thumbMinY == thumbMaxY: return value

    let t = invLerp(thumbMinY, thumbMaxY, newThumbY)
    lerp(startVal, endVal, t)

  proc calcNewValueTrackClick(): float =
    let clickStep = if clickStep < 0: abs(startVal - endVal) * 0.1
                    else: clickStep

    let (s, e) = if startVal < endVal: (startVal, endVal)
                 else: (endVal, startVal)
    clamp(newValue + sb.clickDir * clickStep, s, e)

  if isActive(id):
    case sb.state
    of sbsDefault:
      if insideThumb:
        ui.y0 = ui.my
        if shiftDown():
          disableCursor()
          sb.state = sbsDragHidden
        else:
          sb.state = sbsDragNormal
        ui.widgetMouseDrag = true
      else:
        let s = sgn(endVal - startVal).float
        if ui.my < thumbY: sb.clickDir = -1 * s
        else:              sb.clickDir =  1 * s
        sb.state = sbsTrackClickFirst
        ui.t0    = currTime()

    of sbsDragNormal:
      if shiftDown():
        disableCursor()
        sb.state = sbsDragHidden
      else:
        let dy = ui.dy - ui.y0

        newThumbY = clamp(thumbY + dy, thumbMinY, thumbMaxY)
        newValue = calcNewValue(newThumbY)

        ui.y0 = clamp(ui.dy, thumbMinY, thumbMaxY + thumbH)

    of sbsDragHidden:
      # Technically, the cursor can move outside the widget when it's disabled
      # in "drag hidden" mode, and then it will cease to be "hot". But in
      # order to not break the tooltip processing logic, we're making here
      # sure the widget is always hot in "drag hidden" mode.
      setHot(id)

      if shiftDown():
        let d = if altDown(): ScrollBarUltraFineDragDivisor
                else:         ScrollBarFineDragDivisor
        let dy = (ui.dy - ui.y0) / d

        newThumbY = clamp(thumbY + dy, thumbMinY, thumbMaxY)
        newValue = calcNewValue(newThumbY)

        ui.y0 = ui.dy
        ui.dragX = -1.0
        ui.dragY = newThumbY + thumbH*0.5
      else:
        sb.state = sbsDragNormal
        showCursor()
        setCursorPosY(ui.dragY)
        ui.dy = ui.dragY
        ui.y0 = ui.dragY

    of sbsTrackClickFirst:
      newValue = calcNewValueTrackClick()
      newThumbY = calcThumbY(newValue)

      sb.state = sbsTrackClickDelay
      ui.t0    = currTime()
      setFramesLeft()

    of sbsTrackClickDelay:
      if currTime() - ui.t0 > ScrollBarTrackClickRepeatDelay:
        sb.state = sbsTrackClickRepeat
      setFramesLeft()

    of sbsTrackClickRepeat:
      if isHot(id):
        if currTime() - ui.t0 > ScrollBarTrackClickRepeatTimeout:
          newValue = calcNewValueTrackClick()
          newThumbY = calcThumbY(newValue)

          if sb.clickDir * sgn(endVal - startVal).float > 0:
            if newThumbY + thumbH > ui.my:
              newThumbY = thumbY
              newValue = value
          else:
            if newThumbY < ui.my:
              newThumbY = thumbY
              newValue = value

          ui.t0 = currTime()
      else:
        ui.t0 = currTime()
      setFramesLeft()

  value_out = newValue

  if isHot(id):
    handleTooltip(id, tooltip)

  let state = if   disabled: wsDisabled
              elif isHot(id) and hasNoActiveItem(): wsHover
              elif isActive(id): wsDown
              else: wsNormal

  let alpha = calcScrollBarAlpha(distance=abs(x - ui.mx),
                                 alongside=ui.my >= y and ui.my <= y + h,
                                 style)
  ScrollBarDrawParams(
    horiz:    false,
    x:        x,
    y:        y,
    w:        w,
    h:        h,
    thumbPos: newThumbY,
    thumbW:   thumbW,
    thumbH:   thumbH,
    state:    state,
    alpha:    alpha
  )

# }}}
# {{{ horizScrollBar()
proc horizScrollBar(id:         ItemId,
                    x, y, w, h: float,
                    startVal:   float,
                    endVal:     float,
                    value_out:  var float,
                    tooltip:    string = "",
                    disabled:   bool = false,
                    thumbSize:  float = -1.0,
                    clickStep:  float = -1.0,
                    style:      ScrollBarStyle = DefaultScrollBarStyle) =

  let params = updateHorizScrollBar(id, x, y, w, h, startVal, endVal,
                                    value_out, tooltip, disabled, thumbSize,
                                    clickStep, style)

  currDrawList.addScrollBar(params, style)

# }}}
# {{{ vertScrollBar()
proc vertScrollBar(id:         ItemId,
                   x, y, w, h: float,
                   startVal:   float,
                   endVal:     float,
                   value_out:  var float,
                   tooltip:    string = "",
                   disabled:   bool = false,
                   thumbSize:  float = -1.0,
                   clickStep:  float = -1.0,
                   style:      ScrollBarStyle = DefaultScrollBarStyle) =

  let params = updateVertScrollBar(id, x, y, w, h, startVal, endVal,
                                   value_out, tooltip, disabled, thumbSize,
                                   clickStep, style)

  currDrawList.addScrollBar(params, style)

# }}}
# {{{ scrollBarPost()

proc scrollBarPost() =
  alias(ui, g_uiState)
  alias(sb, ui.scrollBarState)

  # Handle release active scrollbar outside of the widget
  if not ui.mbLeftDown and hasActiveItem():
    case sb.state:
    of sbsDragHidden:
      sb.state = sbsDefault
      showCursor()
      if ui.dragX > -1.0:
        setCursorPosX(ui.dragX)
      else:
        setCursorPosY(ui.dragY)

    else:
      sb.state = sbsDefault

    ui.widgetMouseDrag = false

# }}}
# {{{ ScrollBar templates

template horizScrollBar*(x, y, w, h: float,
                         startVal:  float,
                         endVal:    float,
                         value:     var float,
                         tooltip:   string = "",
                         disabled:  bool = false,
                         thumbSize: float = -1.0,
                         clickStep: float = -1.0,
                         style:     ScrollBarStyle = DefaultScrollBarStyle) =

  let i = instantiationInfo(fullPaths=true)
  let id = getNextId(i.filename, i.line)

  horizScrollBar(id, x, y, w, h, startVal, endVal, value, tooltip, disabled,
                 thumbSize, clickStep, style)


template vertScrollBar*(x, y, w, h: float,
                        startVal:   float,
                        endVal:     float,
                        value:      var float,
                        tooltip:    string = "",
                        disabled:   bool = false,
                        thumbSize:  float = -1.0,
                        clickStep:  float = -1.0,
                        style:      ScrollBarStyle = DefaultScrollBarStyle) =

  let i = instantiationInfo(fullPaths=true)
  let id = getNextId(i.filename, i.line)

  vertScrollBar(id, x, y, w, h, startVal, endVal, value, tooltip, disabled,
                thumbSize, clickStep, style)

# }}}

# }}}

# vim: et:ts=2:sw=2:fdm=marker
