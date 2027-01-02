# Popups, views, scroll views, and dialogs

import std/math
import std/options
import std/tables

import nanovg except TextRow   # clashes with Koi's

import koi/deps/with
import koi/drawlist except Color   # clashes with NanoVG's
import koi/events
import koi/rect
import koi/utils

import koi/core {.all.}
import koi/styles {.all.}
import koi/widgets/label {.all.}
import koi/widgets/scrollbar {.all.}
import koi/widgets/textfield {.all.}
import koi/widgets/textarea {.all.}


# {{{ Popup

# {{{ Popup style
type PopupStyle* = ref object
  box*:             BoxStyle
  shadow*:          ShadowStyle
  autoClose*:       bool
  autoCloseBorder*: float

proc makePopupStyle(p: Palette): PopupStyle =
  PopupStyle(
    box: BoxStyle(
      cornerRadius: p.cornerRadius,
      fillColors:   stateColors(p.recessed(0.2)),
      strokeWidth:  0.0,
      strokeColors: stateColors(black())
    ),
    shadow:          makeShadowStyle(p),
    autoClose:       true,
    autoCloseBorder: 40.0
  )

var DefaultPopupStyle = makePopupStyle(getDarkPalette())

proc getDefaultPopupStyle*(): PopupStyle =
  DefaultPopupStyle.deepCopy

proc setDefaultPopupStyle*(style: PopupStyle) =
  DefaultPopupStyle = style.deepCopy

# }}}
# {{{ closePopup*()
proc closePopup*() =
  alias(ui, g_uiState)
  alias(ps, ui.popupState)

  ui.focusCaptured = false
  ps.state = psOpenLMBDown  # just resetting the default state
  ps.closed = true

  ui.hitClipRect = ui.oldHitClipRect

# }}}
# {{{  beginPopup*()
proc beginPopup*(w, h: float,
                 ax, ay, aw, ah: float,
                 style: PopupStyle = DefaultPopupStyle): bool =
  alias(ui, g_uiState)
  alias(ps, ui.popupState)
  alias(s, style)

  var (x, y) = addDrawOffset(ax, ay)
  (x, y) = fitRectWithinWindow(w, h, x, y, aw, ah, haLeft)

  # TODO maybe use a stack or something?
  ui.oldHitClipRect = ui.hitClipRect
  ui.hitClipRect = rect(x, y, w, h)

  # Hit testing
  let
    inside = mouseInside(x, y, w, h)
    b = s.autoCloseBorder
    insideBorder = mouseInside(x-b, y-b, w+b*2, h+b*2)

  if ps.state == psOpenLMBDown:
    ps.closed = false
    if not ui.mbLeftDown:
      ps.state = psOpen

  if not ps.widgetInsidePopupCapturedFocus and ps.state == psOpen and
     ((s.autoClose and not (inside or insideBorder)) or
     (ui.mbLeftDown and not inside)):
    closePopup()
    return false

  ui.focusCaptured = ps.widgetInsidePopupCapturedFocus

  # Handle ESC
  if hasEvent() and
     ui.currEvent.kind == ekKey and
     ui.currEvent.action in {kaDown} and
     ui.currEvent.key == keyEscape:

    setEventHandled()
    closePopup()
    return false

  # Not closed
  ps.prevLayer = ui.currentLayer

  # Draw popup window
  block:
    alias(dl, g_drawLayers[layerPopup])

    dl.addShadow(x, y, w, h, s.shadow)

    # Draw background
    let (x, y, w, h) = snapToGrid(x, y, w, h, s.box.strokeWidth)

    dl.addBox(x, y, w, h, wsNormal, s.box)

  pushDrawOffset(
    DrawOffset(ox: x, oy: y)
  )

  ui.currentLayer = layerPopup

  result = true

# }}}
# {{{ endPopup*()
proc endPopup*() =
  alias(ui, g_uiState)
  alias(ps, ui.popupState)

  ps.widgetInsidePopupCapturedFocus = ui.focusCaptured

  popDrawOffset()

  ui.currentLayer = ps.prevLayer

  # Don't capture the focus again if closePopup() was called before this
  if not ps.closed:
    ui.focusCaptured = true

  ui.hitClipRect = ui.oldHitClipRect

# }}}

# }}}

# {{{ View

# {{{ beginView*()
proc beginView*(id: ItemId, x, y, w, h: float) =
  let (x, y) = addDrawOffset(x, y)

  currDrawList.pushClip(x, y, w, h)

  pushHitClip(x, y, w, h)

  pushDrawOffset(
    DrawOffset(ox: x, oy: y)
  )


template beginView*(x, y, w, h: float) =

  let i = instantiationInfo(fullPaths=true)
  let id = getNextId(i.filename, i.line)

  beginView(id, x, y, w, h)

# }}}
# {{{ endView*()
proc endView*() =
  currDrawList.popClip()

  popDrawOffset()
  autoLayoutFinal()
  popHitClip()

# }}}

# }}}

# {{{ ScrollView

# {{{ ScrollView style

type ScrollViewStyle* = ref object
  scrollBar*:              ScrollBarStyle
  scrollBarWidth*:         float
  scrollWheelSensitivity*: float

proc makeScrollViewStyle(p: Palette): ScrollViewStyle =
  result = ScrollViewStyle(
    scrollBar:              makeInnerScrollBarStyle(p),
    scrollBarWidth:         12.0,
    scrollWheelSensitivity: if defined(macosx): 10.0 else: 40.0
  )

  with result.scrollBar:
    track.fillColors = stateColors(normal=black(0), hover=black(0.15))

  with result.scrollBar.autoFade:
    enabled    = true
    distance   = 60.0
    startAlpha = 0.3
    endAlpha   = 1.0

var DefaultScrollViewStyle = makeScrollViewStyle(getDarkPalette())

proc getDefaultScrollViewStyle*(): ScrollViewStyle =
  DefaultScrollViewStyle.deepCopy

proc setDefaultScrollViewStyle*(style: ScrollViewStyle) =
  DefaultScrollViewStyle = style.deepCopy

# }}}

type ScrollViewState = ref object of RootObj
  x, y, w, h:    float
  viewStartY:    float
  contentHeight: float
  style:         ScrollViewStyle

proc getClampedStartY(ss: ScrollViewState): float =
  result = ss.viewStartY.clamp(0, max(ss.contentHeight - ss.h, 0))

# {{{ setScrollViewStartY*()
proc setScrollViewStartY*(id: ItemId, startY: float) =
  alias(ui, g_uiState)

  var ss = cast[ScrollViewState](ui.itemState[id])
  ss.viewStartY = startY
  ui.itemState[id] = ss

# }}}
# {{{ getScrollViewStartY*()
proc getScrollViewStartY*(id: ItemId): float =
  alias(ui, g_uiState)

  var ss = cast[ScrollViewState](ui.itemState[id])
  result = ss.getClampedStartY()

# }}}

# {{{ beginScrollView*()
proc beginScrollView*(id: ItemId, x, y, w, h: float,
                      style: ScrollViewStyle = DefaultScrollViewStyle) =
  alias(ui, g_uiState)

  let (x, y) = addDrawOffset(x, y)

  currDrawList.pushClip(x, y, w, h)

  ui.scrollViewState.activeItems.add(id)

  pushHitClip(x, y, w, h)

  # Update scroll view instance state
  discard ui.itemState.hasKeyOrPut(id,
    ScrollViewState(
      x:     x,
      y:     y,
      w:     w,
      h:     h,
      style: style
    )
  )
  var ss = cast[ScrollViewState](ui.itemState[id])

  pushDrawOffset(
    DrawOffset(ox: x, oy: y - ss.getClampedStartY)
  )

  ss.x     = x
  ss.y     = y
  ss.w     = w
  ss.h     = h
  ss.style = style

  ui.itemState[id] = ss


template beginScrollView*(x, y, w, h: float,
                          style: ScrollViewStyle = DefaultScrollViewStyle) =

  let i = instantiationInfo(fullPaths=true)
  let id = getNextId(i.filename, i.line, "")

  beginScrollView(id, x, y, w, h, style)

# }}}
# {{{ endScrollView*()
proc endScrollView*(height: float = -1.0) =
  alias(ui, g_uiState)
  alias(a, ui.autoLayoutState)

  currDrawList.popClip()

  popDrawOffset()

  let autoLayout = height < 0
  if autoLayout:
    autoLayoutFinal()

  let id = ui.scrollViewState.activeItems.pop()
  var ss = cast[ScrollViewState](ui.itemState[id])

  var viewStartY = ss.getClampedStartY

  let visibleHeight = ss.h
  let contentHeight = if autoLayout: a.y else: height

  if contentHeight > visibleHeight:
    let offs = drawOffset()

    # Handle scrollwheel
    let thumbSize = visibleHeight *
                    ((contentHeight - visibleHeight) / contentHeight)

    let endVal = contentHeight - visibleHeight

    if isHit(ss.x, ss.y, ss.w, ss.h):
      if hasEvent() and ui.currEvent.kind == ekScroll:
        viewStartY -= ui.currEvent.oy * ss.style.scrollWheelSensitivity
        setEventHandled()

    viewStartY = viewStartY.clamp(0, endVal)

    # Display scroll bar
    let sbId = hashId($id & ":scrollBar")

    vertScrollBar(
      sbId,
      x = (ss.x + ss.w - ss.style.scrollBarWidth) - offs.ox,
      y = ss.y - offs.oy,
      w = ss.style.scrollBarWidth, h = visibleHeight,
      startVal = 0, endVal = endVal,
      viewStartY,
      thumbSize = thumbSize, clickStep = 20,
      style = ss.style.scrollBar
    )

  else:
    viewStartY = 0

  ss.viewStartY    = viewStartY
  ss.contentHeight = contentHeight

  ui.itemState[id] = ss

  # If cascade opening sub-headers was activated on the last subheader of the
  # scrollview, there's no further header elements that would reset the flag,
  # so we must do it here
  ui.sectionHeaderState.openSubHeaders = false

  popHitClip()

# }}}

# }}}

# {{{ Dialog

# {{{ Dialog style
type DialogTitleBarStyle* = ref object
  enabled*: bool
  height*:  float
  box*:     BoxStyle    # uses the corner radius of the dialog's box
  label*:   LabelStyle

type DialogStyle* = ref object
  box*:              BoxStyle
  outerStrokeWidth*: float
  outerStrokeColor*: Color
  innerStrokeWidth*: float
  innerStrokeColor*: Color
  shadow*:           ShadowStyle
  titleBar*:         DialogTitleBarStyle

proc makeDialogStyle(p: Palette): DialogStyle =
  let radius = p.cornerRadius * 1.4

  result = DialogStyle(
    box: BoxStyle(
      cornerRadius: radius,
      fillColors:   stateColors(p.recessed(0.1)),
      strokeWidth:  0.0,
      strokeColors: stateColors(black())
    ),
    outerStrokeWidth: 0.0,
    outerStrokeColor: black(),
    innerStrokeWidth: 0.0,
    innerStrokeColor: white(),

    shadow: ShadowStyle(
      enabled:      true,
      xOffset:      2.0,
      yOffset:      3.0,
      widthOffset:  0.0,
      heightOffset: 0.0,
      cornerRadius: radius + 5,
      feather:      25.0,
      color:        black(0.4)
    ),
    titleBar: DialogTitleBarStyle(
      enabled: true,
      height:  30.0,
      box:     BoxStyle(fillColors: stateColors(p.darkened(0.25))),
      label:   makeLabelStyle(p)
    )
  )

  with result.titleBar.label:
    padHoriz = 10.0
    fontSize = p.fontSize + 1
    colors   = stateColors(p.tone(1.4))

var DefaultDialogStyle = makeDialogStyle(getDarkPalette())

proc getDefaultDialogStyle*(): DialogStyle =
  DefaultDialogStyle.deepCopy

proc setDefaultDialogStyle*(style: DialogStyle) =
  DefaultDialogStyle = style.deepCopy

# }}}
# {{{ beginDialog*()
proc beginDialog*(w, h: float, title: string,
                  x: Option[float] = float.none,
                  y: Option[float] = float.none,
                  style: DialogStyle = DefaultDialogStyle) =

  alias(ui, g_uiState)
  alias(ds, ui.dialogState)
  alias(s, style)

  ui.dialogOpen    = true
  ui.focusCaptured = ds.widgetInsideDialogCapturedFocus

  let x = if x.isSome: x.get else: floor((ui.winWidth - w) * 0.5)
  let y = if y.isSome: y.get else: floor((ui.winHeight - h) * 0.5)

  ds.prevLayer    = ui.currentLayer
  ui.currentLayer = layerDialog

  # Draw dialog window
  block:
    alias(dl, g_drawLayers[layerDialog])

    let (x, y, w, h) = snapToGrid(x, y, w, h, s.box.strokeWidth)
    let cr = s.box.cornerRadius

    dl.addShadow(x, y, w, h, s.shadow)

    # Outer stroke
    if s.outerStrokeWidth > 0:
      let sw = s.outerStrokeWidth + s.innerStrokeWidth
      let cr = if cr > 0: cr+sw else: 0

      dl.addRect(x-sw, y-sw, w+sw*2, h+sw*2, cornerRadius=cr,
                 s.outerStrokeColor)

    # Inner stroke
    if s.innerStrokeWidth > 0:
      let sw = s.innerStrokeWidth
      let cr = if cr > 0: cr+sw else: 0

      dl.addRect(x-sw, y-sw, w+sw*2, h+sw*2, cornerRadius=cr,
                 s.innerStrokeColor)

    # Dialog background
    dl.addRect(x, y, w, h, cornerRadius=cr, s.box.fillColors.normal)

    # Title bar
    if s.titleBar.enabled:
      dl.addBox(x, y, w, s.titleBar.height,
                CornerRadius(topLeft: cr, topRight: cr), wsNormal,
                s.titleBar.box)

      dl.addLabel(x, y, w, s.titleBar.height, title, wsNormal,
                  s.titleBar.label)

    # Outline, drawn last so the title bar doesn't cover it
    if s.box.strokeWidth > 0:
      dl.addRect(x, y, w, h, cornerRadius=cr, fill=Color(),
                 s.box.strokeColors.normal, s.box.strokeWidth)

  pushDrawOffset(
    DrawOffset(ox: x, oy: y)
  )

# }}}
# {{{ endDialog*()
proc endDialog*() =
  alias(ui, g_uiState)
  alias(ds, ui.dialogState)

  popDrawOffset()
  ui.currentLayer = ds.prevLayer
  if ui.dialogOpen:
    ds.widgetInsideDialogCapturedFocus = ui.focusCaptured
    ui.focusCaptured                   = true

# }}}
# {{{ closeDialog*()
proc closeDialog*() =
  alias(ui, g_uiState)
  alias(ds, ui.dialogState)
  alias(ss, ui.sliderState)

  # Leave edit mode if a value or text was still being edited in the dialog
  if ss.state == ssEditValue:
    ss.state        = ssDefault
    ss.editModeItem = 0

  if ui.textFieldState.activeItem != 0:
    textFieldExitEditMode()

  for state in ui.itemState.values:
    if state of TextAreaStateVars:
      var ta = TextAreaStateVars(state)
      if ta.activeItem != 0:
        textAreaExitEditMode(ta.activeItem, ta)

  ds.widgetInsideDialogCapturedFocus = false

  ui.focusCaptured = false
  ui.dialogOpen = false

# }}}

# }}}

# vim: et:ts=2:sw=2:fdm=marker
