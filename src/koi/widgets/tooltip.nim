# Tooltips

import std/lenientops

import nanovg except TextRow   # clashes with Koi's

import koi/deps/with
import koi/events
import koi/utils

import koi/core {.all.}
import koi/styles {.all.}
import koi/widgets/label {.all.}


# {{{ Tooltip

# {{{ Tooltip style
type TooltipStyle* = ref object
  maxWidth*: float
  padHoriz*: float
  padVert*:  float
  box*:      BoxStyle
  shadow*:   ShadowStyle
  label*:    LabelStyle    # always left-aligned, uses `padHoriz` above

proc makeTooltipStyle(p: Palette): TooltipStyle =
  result = TooltipStyle(
    maxWidth: 300.0,
    padHoriz: 10.0,
    padVert:  10.0,

    box: BoxStyle(
      cornerRadius: p.cornerRadius,
      fillColors:   stateColors(p.recessed(0.2).withAlpha(0.88)),
      strokeWidth:  0.0
    ),
    shadow: makeShadowStyle(p),
    label:  makeLabelStyle(p)
  )

  with result.label:
    colors = stateColors(p.strongText.withAlpha(0.9))

var DefaultTooltipStyle = makeTooltipStyle(getDarkPalette())

proc getDefaultTooltipStyle*(): TooltipStyle =
  DefaultTooltipStyle.deepCopy

proc setDefaultTooltipStyle*(style: TooltipStyle) =
  DefaultTooltipStyle = style.deepCopy

# }}}
# {{{ handleTooltip*()

proc handleTooltip*(id: ItemId, tooltip: string) =
  alias(ui, g_uiState)
  alias(tt, ui.tooltipState)

  if tooltip != "":
    tt.state = tt.lastState

    # Reset the tooltip show delay if the cursor has been moved inside a
    # widget
    if tt.state == tsShowDelay:
      let cursorMoved = ui.mx != ui.lastMx or ui.my != ui.lastMy
      if cursorMoved:
        tt.t0 = currTime()
      tt.text = tooltip
      setFramesLeft()

    # Hide the tooltip immediately if the LMB is pressed inside the widget
    if (isActive(id) and ui.mbLeftDown) or
       (isHot(id) and ui.eventHandled and ui.currEvent.kind == ekScroll):
      tt.state = tsOff

    # Start the show delay if we just entered the widget with LMB up and no
    # other tooltip is being shown
    elif tt.state == tsOff and not ui.mbLeftDown and
         tt.lastHotItem != id:
      tt.state = tsShowDelay
      tt.t0    = currTime()
      tt.text  = tooltip
      setFramesLeft()

    elif tt.state >= tsShow:
      tt.state = tsShow
      tt.t0    = currTime()
      tt.text  = tooltip
      setFramesLeft()

# }}}
# {{{ drawTooltip()

proc drawTooltip(x, y: float, text: string, alpha: float = 1.0) =
  alias(vg, g_nvgContext)
  alias(dl, g_drawLayers[layerTooltip])
  alias(s, DefaultTooltipStyle)

  vg.setFont(s.label.fontSize, name=s.label.fontFace)

  let
    rows      = textBreakLines(text, s.maxWidth - s.padHoriz*2)
    rowHeight = s.label.fontSize * s.label.lineHeight

    w = if rows.len == 1: vg.textWidth(text) + s.padHoriz*2
        else:             s.maxWidth

    h = rows.len * rowHeight + s.padVert*2

  let (xo, yo) = fitRectWithinWindow(w, h, x-8, y-8, 30, 30, haLeft)

  block:
    let (x, y, w, h) = snapToGrid(xo, yo, w, h, s.box.strokeWidth)

    dl.addShadow(x, y, w, h, s.shadow, alpha)

    # Draw tooltip background
    dl.addBox(x, y, w, h, wsNormal, s.box, alpha)

    # Draw text
    let
      font  = vg.findFont(s.label.fontFace)
      color = s.label.colors.normal.scaleAlpha(alpha)
      tx    = x + s.padHoriz

    var ty = y + s.padVert + rowHeight * s.label.vertAlignFactor

    for row in rows:
      dl.addTextRow(tx, ty, text, row, font, s.label.fontSize,
                    haLeft, vaMiddle, color)
      ty += rowHeight

# }}}
# {{{ tooltipPost()

proc tooltipPost() =
  alias(ui, g_uiState)
  alias(tt, ui.tooltipState)

  let
    ttx = ui.mx
    tty = ui.my

  case tt.state:
  of tsOff: discard

  of tsShowDelay:
    if currTime() - tt.t0 > TooltipShowDelay:
      tt.state = tsShow

  of tsShow:
    drawTooltip(ttx, tty, tt.text)

  of tsFadeOutDelay:
    drawTooltip(ttx, tty, tt.text)
    if currTime() - tt.t0 > TooltipFadeOutDelay:
      tt.state = tsFadeOut
      tt.t0    = currTime()

  of tsFadeOut:
    let t = currTime() - tt.t0
    if t > TooltipFadeOutDuration:
      tt.state = tsOff
    else:
      let alpha = 1.0 - t / TooltipFadeOutDuration
      drawTooltip(ttx, tty, tt.text, alpha)

  # We reset the show delay state or move into the fade out state if the
  # tooltip is being shown; this is to handle the case when the user just
  # moved the cursor outside of a widget. The actual widgets are responsible
  # for "keeping the state alive" every frame if the widget is hot/active by
  # restoring the tooltip state from lastTooltipState.
  tt.lastState = tt.state

  if tt.state == tsShowDelay:
    tt.state = tsOff
  elif tt.state == tsShow:
    tt.state = tsFadeOutDelay
    tt.t0    = currTime()

  # Make sure to keep drawing until the tooltip animation cycle is over
  if tt.state > tsOff:
    setFramesLeft()

  tt.lastHotItem = ui.hotItem

# }}}

# }}}

# vim: et:ts=2:sw=2:fdm=marker
