# Buttons, toggle buttons, checkboxes, and radio buttons

import std/lenientops
import std/math
import std/options
import std/sequtils
import std/setutils

import nanovg except TextRow   # clashes with Koi's

import koi/deps/with
import koi/drawlist except Color   # clashes with NanoVG's
import koi/utils

import koi/core {.all.}
import koi/styles {.all.}
import koi/widgets/label {.all.}
import koi/widgets/tooltip {.all.}


# {{{ Button

# {{{ Button style

type ButtonStyle* = ref object
  box*:   BoxStyle
  label*: LabelStyle

proc makeButtonStyle(p: Palette): ButtonStyle =
  result = ButtonStyle(
    box: BoxStyle(
      cornerRadius: p.cornerRadius,
      fillColors:   p.widgetFills,
      strokeWidth:  0.0,
      strokeColors: stateColors(black())
    ),
    label: makeLabelStyle(p)
  )

  with result.label:
    padHoriz = 8.0
    align    = haCenter
    colors   = p.widgetTexts

var DefaultButtonStyle = makeButtonStyle(getDarkPalette())

proc getDefaultButtonStyle*(): ButtonStyle =
  DefaultButtonStyle.deepCopy

proc setDefaultButtonStyle*(style: ButtonStyle) =
  DefaultButtonStyle = style.deepCopy

# }}}
# {{{ ButtonDrawProc*
type
  ButtonDrawProc* = proc (vg: NVGContext,
                          id: ItemId, x, y, w, h: float, label: string,
                          state: WidgetState, style: ButtonStyle)

# }}}
# {{{ addButton()
proc addButton(dl: var DrawList; x, y, w, h: float; label: string;
               state: WidgetState, style: ButtonStyle) =

  alias(s, style)

  let (x, y, w, h) = snapToGrid(x, y, w, h, s.box.strokeWidth)

  dl.addBox(x, y, w, h, state, s.box)
  dl.addLabel(x, y, w, h, label, state, s.label)

# }}}
# {{{ addCustomButton()
proc addCustomButton(dl: var DrawList; drawProc: ButtonDrawProc;
                     id: ItemId, x, y, w, h: float, label: string,
                     state: WidgetState, style: ButtonStyle) =

  # The closure must be in a separate proc because its context would be
  # allocated even if the widget has no custom drawing proc
  dl.addCustom(proc () =
    drawProc(g_nvgContext, id, x, y, w, h, label, state, style)
  )

# }}}
# {{{ button()
proc button(id:         ItemId,
            x, y, w, h: float,
            label:      string,
            tooltip:    string,
            disabled:   bool,
            drawProc:   Option[ButtonDrawProc] = ButtonDrawProc.none,
            style:      ButtonStyle = DefaultButtonStyle): bool =

  alias(ui, g_uiState)

  let (x, y) = addDrawOffset(x, y)

  # Hit testing
  if isHit(x, y, w, h):
    setHot(id)
    if not disabled and ui.mbLeftDown and hasNoActiveItem():
      setActive(id)

  # LMB released over active widget means it was clicked
  if not ui.mbLeftDown and isHot(id) and isActive(id):
    result = true

  let state = if   disabled: wsDisabled
              elif isHot(id) and hasNoActiveItem(): wsHover
              elif isHot(id) and isActive(id): wsDown
              else: wsNormal

  if drawProc.isSome:
    currDrawList.addCustomButton(drawProc.get, id, x, y, w, h, label, state,
                                 style)
  else:
    currDrawList.addButton(x, y, w, h, label, state, style)

  if isHot(id):
    handleTooltip(id, tooltip)

# }}}
# {{{ Button templates

template button*(x, y, w, h: float,
                 label:      string,
                 tooltip:    string = "",
                 disabled:   bool = false,
                 drawProc:   Option[ButtonDrawProc] = ButtonDrawProc.none,
                 style:      ButtonStyle = DefaultButtonStyle): bool =

  let i = instantiationInfo(fullPaths=true)
  let id = getNextId(i.filename, i.line)

  button(id, x, y, w, h, label, tooltip, disabled, drawProc, style)


template button*(label:    string,
                 tooltip:  string = "",
                 disabled: bool = false,
                 drawProc: Option[ButtonDrawProc] = ButtonDrawProc.none,
                 style:    ButtonStyle = DefaultButtonStyle): bool =

  let i = instantiationInfo(fullPaths=true)
  let id = getNextId(i.filename, i.line)

  autoLayoutPre()

  let res = button(id,
                   g_uiState.autoLayoutState.x, autoLayoutNextY(),
                   autoLayoutNextItemWidth(), autoLayoutNextItemHeight(),
                   label, tooltip, disabled, drawProc, style)

  autoLayoutPost()
  res

# }}}

# }}}

# {{{ ToggleButton

# {{{ ToggleButton style

type ToggleButtonStyle* = ref object
  box*:   BoxStyle
  label*: LabelStyle

proc makeToggleButtonStyle(p: Palette): ToggleButtonStyle =
  result = ToggleButtonStyle(
    box: BoxStyle(
      cornerRadius: p.cornerRadius,
      fillColors:   p.toggleFills,
      strokeWidth:  0.0,
      strokeColors: stateColors(black())
    ),
    label: makeLabelStyle(p)
  )

  with result.label:
    padHoriz = 8.0
    align    = haCenter
    colors   = p.toggleTexts

var DefaultToggleButtonStyle = makeToggleButtonStyle(getDarkPalette())

proc getDefaultToggleButtonStyle*(): ToggleButtonStyle =
  DefaultToggleButtonStyle.deepCopy

proc setDefaultToggleButtonStyle*(style: ToggleButtonStyle) =
  DefaultToggleButtonStyle = style.deepCopy

# }}}
# {{{ ToggleButtonDrawProc*
type
  ToggleButtonDrawProc* = proc (vg: NVGContext,
                                id: ItemId, x, y, w, h: float, label: string,
                                state: WidgetState, style: ToggleButtonStyle)


# }}}
# {{{ addToggleButton()
proc addToggleButton(dl: var DrawList; x, y, w, h: float; label: string;
                     state: WidgetState, style: ToggleButtonStyle) =

  alias(s, style)

  let (x, y, w, h) = snapToGrid(x, y, w, h, s.box.strokeWidth)

  dl.addBox(x, y, w, h, state, s.box)
  dl.addLabel(x, y, w, h, label, state, s.label)

# }}}
# {{{ addCustomToggleButton()
proc addCustomToggleButton(dl: var DrawList; drawProc: ToggleButtonDrawProc;
                           id: ItemId, x, y, w, h: float, label: string,
                           state: WidgetState, style: ToggleButtonStyle) =

  dl.addCustom(proc () =
    drawProc(g_nvgContext, id, x, y, w, h, label, state, style)
  )

# }}}
# {{{ toggleButton()
proc toggleButton(
  id:          ItemId,
  x, y, w, h:  float,
  active_out:  var bool,
  label:       string,
  labelActive: string = "",
  tooltip:     string,
  disabled:    bool = false,
  drawProc:    Option[ToggleButtonDrawProc] = ToggleButtonDrawProc.none,
  style:       ToggleButtonStyle = DefaultToggleButtonStyle) =

  var active = active_out

  alias(ui, g_uiState)

  let (x, y) = addDrawOffset(x, y)

  # Hit testing
  if isHit(x, y, w, h):
    setHot(id)
    if not disabled and ui.mbLeftDown and hasNoActiveItem():
      setActive(id)

  # LMB released over active widget means it was clicked
  active = if not ui.mbLeftDown and isHot(id) and isActive(id): not active
           else: active

  active_out = active

  let state = if disabled:
                if active: wsActiveDisabled else: wsDisabled
              elif isHot(id) and hasNoActiveItem():
                if active: wsActiveHover else: wsHover
              elif isHot(id) and isActive(id):
                if active: wsActiveDown else: wsDown
              else:
                if active: wsActive else: wsNormal

  let displayLabel = if active and labelActive != "": labelActive
                     else: label

  if drawProc.isSome:
    currDrawList.addCustomToggleButton(drawProc.get, id, x, y, w, h,
                                       displayLabel, state, style)
  else:
    currDrawList.addToggleButton(x, y, w, h, displayLabel, state, style)

  if isHot(id):
    handleTooltip(id, tooltip)

# }}}
# {{{ ToggleButton templates

template toggleButton*(
  x, y, w, h:  float,
  active_out:  var bool,
  label:       string,
  labelActive: string = "",
  tooltip:     string = "",
  disabled:    bool = false,
  drawProc:    Option[ToggleButtonDrawProc] = ToggleButtonDrawProc.none,
  style:       ToggleButtonStyle = DefaultToggleButtonStyle) =

  let i = instantiationInfo(fullPaths=true)
  let id = getNextId(i.filename, i.line)

  toggleButton(id, x, y, w, h, active_out, label, labelActive, tooltip,
               disabled, drawProc, style)


template toggleButton*(
  active_out:  var bool,
  label:       string,
  labelActive: string = "",
  tooltip:     string = "",
  disabled:    bool = false,
  drawProc:    Option[ToggleButtonDrawProc] = ToggleButtonDrawProc.none,
  style:       ToggleButtonStyle = DefaultToggleButtonStyle) =

  let i = instantiationInfo(fullPaths=true)
  let id = getNextId(i.filename, i.line)

  autoLayoutPre()

  toggleButton(id,
               g_uiState.autoLayoutState.x, autoLayoutNextY(),
               autoLayoutNextItemWidth(), autoLayoutNextItemHeight(),
               active_out, label, labelActive, tooltip, disabled, drawProc,
               style)

  autoLayoutPost()

# }}}

# }}}

# {{{ CheckBox

# {{{ CheckBox style

type CheckBoxStyle* = ref object
  box*:          BoxStyle
  icon*:         LabelStyle
  iconInactive*: string
  iconActive*:   string

proc makeCheckBoxStyle(p: Palette): CheckBoxStyle =
  let
    hover        = p.hoverColor(p.widget)

    # Always darker than what's behind it when it's on
    checkedFill  = black(0.3)
    checkedIcon  = p.textOn(checkedFill)

    disabledFill = p.recessed(0.07)
    disabledIcon = p.text.withAlpha(0.5)

  result = CheckBoxStyle(
    box: BoxStyle(
      cornerRadius: p.cornerRadius,
      fillColors:   stateColors(normal=p.widget, hover=hover,
                                down=checkedFill, active=checkedFill,
                                disabled=disabledFill,
                                activeDisabled=disabledFill),
      strokeWidth:  0.0,
      strokeColors: stateColors(black())
    ),
    icon:         makeLabelStyle(p),
    iconInactive: "",
    iconActive:   "√"
  )

  with result.icon:
    align  = haCenter
    colors = stateColors(normal=p.textOn(p.widget), hover=p.textOn(hover),
                         down=checkedIcon, active=checkedIcon,
                         disabled=disabledIcon, activeDisabled=disabledIcon)

var DefaultCheckBoxStyle = makeCheckBoxStyle(getDarkPalette())

proc getDefaultCheckBoxStyle*(): CheckBoxStyle =
  DefaultCheckBoxStyle.deepCopy

proc setDefaultCheckBoxStyle*(style: CheckBoxStyle) =
  DefaultCheckBoxStyle = style.deepCopy

# }}}
# {{{ CheckBoxDrawProc*
type
  CheckBoxDrawProc* = proc (vg: NVGContext,
                            id: ItemId, x, y, w: float, checked: bool,
                            state: WidgetState, style: CheckBoxStyle)


# }}}
# {{{ addCheckBox()
proc addCheckBox(dl: var DrawList; x, y, w: float; checked: bool;
                 state: WidgetState, style: CheckBoxStyle) =

  alias(s, style)

  let (x, y, w, _) = snapToGrid(x, y, w, w, s.box.strokeWidth)

  dl.addBox(x, y, w, w, state, s.box)

  let icon = if checked: s.iconActive else: s.iconInactive
  dl.addLabel(x, y, w, w, icon, state, s.icon)

# }}}
# {{{ addCustomCheckBox()
proc addCustomCheckBox(dl: var DrawList; drawProc: CheckBoxDrawProc;
                       id: ItemId, x, y, w: float, checked: bool,
                       state: WidgetState, style: CheckBoxStyle) =

  dl.addCustom(proc () =
    drawProc(g_nvgContext, id, x, y, w, checked, state, style)
  )

# }}}
# {{{ checkBox()
proc checkBox(id:          ItemId,
              x, y, w:     float,
              checked_out: var bool,
              tooltip:     string,
              disabled:    bool = false,
              drawProc:    Option[CheckBoxDrawProc] = CheckBoxDrawProc.none,
              style:       CheckBoxStyle = DefaultCheckBoxStyle) =

  var checked = checked_out

  alias(ui, g_uiState)

  let (x, y) = addDrawOffset(x, y)

  # Hit testing
  if isHit(x, y, w, w):
    setHot(id)
    if not disabled and ui.mbLeftDown and hasNoActiveItem():
      setActive(id)

  # LMB released over active widget means it was clicked
  checked = if not ui.mbLeftDown and isHot(id) and isActive(id): not checked
            else: checked

  checked_out = checked

  let state = if disabled:
                if checked: wsActiveDisabled else: wsDisabled
              elif isHot(id) and hasNoActiveItem():
                if checked: wsActiveHover else: wsHover
              elif isHot(id) and isActive(id):
                if checked: wsActiveDown else: wsDown
              else:
                if checked: wsActive else: wsNormal

  if drawProc.isSome:
    currDrawList.addCustomCheckBox(drawProc.get, id, x, y, w, checked, state,
                                   style)
  else:
    currDrawList.addCheckBox(x, y, w, checked, state, style)

  if isHot(id):
    handleTooltip(id, tooltip)

# }}}
# {{{ CheckBox templates

template checkBox*(x, y, w:  float,
                   active:   var bool,
                   tooltip:  string = "",
                   disabled: bool = false,
                   drawProc: Option[CheckBoxDrawProc] = CheckBoxDrawProc.none,
                   style:    CheckBoxStyle = DefaultCheckBoxStyle) =

  let i = instantiationInfo(fullPaths=true)
  let id = getNextId(i.filename, i.line)

  checkBox(id, x, y, w, active, tooltip, disabled, drawProc, style)


template checkBox*(active:   var bool,
                   tooltip:  string = "",
                   disabled: bool = false,
                   drawProc: Option[CheckBoxDrawProc] = CheckBoxDrawProc.none,
                   style:    CheckBoxStyle = DefaultCheckBoxStyle) =

  let i = instantiationInfo(fullPaths=true)
  let id = getNextId(i.filename, i.line)

  autoLayoutPre()

  checkBox(id,
           g_uiState.autoLayoutState.x, autoLayoutNextY(),
           autoLayoutNextItemHeight(),
           active, tooltip, disabled, drawProc, style)

  autoLayoutPost()

# }}}

# }}}

# {{{ RadioButtons

type
  RadioButtonsLayoutKind* = enum
    rblHoriz, rblGridHoriz, rblGridVert

  RadioButtonsLayout* = object
    case kind*: RadioButtonsLayoutKind
    of rblHoriz: discard
    of rblGridHoriz: itemsPerRow*:    Natural
    of rblGridVert:  itemsPerColumn*: Natural

# {{{ RadioButtons style

type RadioButtonsStyle* = ref object
  padHoriz*: float
  padVert*:  float
  box*:      BoxStyle
  label*:    LabelStyle

proc makeRadioButtonsStyle(p: Palette): RadioButtonsStyle =
  result = RadioButtonsStyle(
    padHoriz: 3.0,
    padVert:  3.0,

    box: BoxStyle(
      cornerRadius: p.cornerRadius,
      fillColors:   p.widgetFills,
      strokeWidth:  0.0,
      strokeColors: stateColors(black())
    ),
    label: makeLabelStyle(p)
  )

  with result.label:
    padHoriz = 8.0
    align    = haCenter
    colors   = p.widgetTexts

var DefaultRadioButtonsStyle = makeRadioButtonsStyle(getDarkPalette())

proc getDefaultRadioButtonsStyle*(): RadioButtonsStyle =
  DefaultRadioButtonsStyle.deepCopy

proc setDefaultRadioButtonsStyle*(style: RadioButtonsStyle) =
  DefaultRadioButtonsStyle = style.deepCopy

# }}}
# {{{ RadioButtonsDrawProc*
type
  RadioButtonsDrawProc* = proc (
    vg: NVGContext,
    id: ItemId, x, y, w, h: float,
    buttonIdx, numButtons: Natural, label: string,
    state: WidgetState, style: RadioButtonsStyle
  )

# }}}
# {{{ addRadioButton()
proc addRadioButton(dl: var DrawList; x, y, w, h: float;
                    buttonIdx, numButtons: Natural; label: string;
                    state: WidgetState, style: RadioButtonsStyle) =

  alias(s, style)

  let
    first = (buttonIdx == 0)
    last  = (buttonIdx == numButtons-1)

    cr = s.box.cornerRadius

    cornerRadius = if numButtons == 1:
                     cornerRadius(cr)
                   elif first:
                     CornerRadius(topLeft:  cr, bottomLeft:  cr)
                   elif last:
                     CornerRadius(topRight: cr, bottomRight: cr)
                   else:
                     cornerRadius(0)

  dl.addBox(x, y, w, h, cornerRadius, state, s.box)
  dl.addLabel(x, y, w, h, label, state, s.label)

# }}}
# {{{ addCustomRadioButton()
proc addCustomRadioButton(dl: var DrawList; drawProc: RadioButtonsDrawProc;
                          id: ItemId, x, y, w, h: float,
                          buttonIdx, numButtons: Natural, label: string,
                          state: WidgetState, style: RadioButtonsStyle) =

  dl.addCustom(proc () =
    drawProc(g_nvgContext, id, x, y, w, h, buttonIdx, numButtons, label,
             state, style)
  )

# }}}
# {{{ radioButtons()
proc radioButtons[T](
  id:                ItemId,
  x, y, w, h:        float,
  labels:            seq[string],
  activeButtons_out: var seq[T],
  tooltips:          seq[string] = @[],
  disabled:          bool = false,
  multiselect:       bool = false,
  allowNoSelection:  bool = false,
  layout:            RadioButtonsLayout = RadioButtonsLayout(kind: rblHoriz),
  drawProc:          Option[RadioButtonsDrawProc] = RadioButtonsDrawProc.none,
  style:             RadioButtonsStyle = DefaultRadioButtonsStyle
) =

  if multiselect:
    assert activeButtons_out.len <= labels.len
    if not allowNoSelection:
      assert activeButtons_out.len >= 1
  else:
    assert activeButtons_out.len == 1

  for i in 0..activeButtons_out.high:
    assert activeButtons_out[i].ord >= 0 and
           activeButtons_out[i].ord <= labels.high

    activeButtons_out[i] = activeButtons_out[i].clamp(T.low, T.high)

  alias(ui, g_uiState)
  alias(rs, g_uiState.radioButtonState)
  alias(s, style)

  let (xo, yo) = addDrawOffset(x, y)
  let (x, y, w, h) = snapToGrid(xo, yo, w, h, s.box.strokeWidth)

  let numButtons = labels.len

  # Hit testing
  var hotButton = -1

  proc setHotAndActive() =
    setHot(id)
    if not disabled and ui.mbLeftDown and hasNoActiveItem():
      setActive(id)
      rs.activeItem = hotButton

  proc setHotButton(button: int) =
    if hasNoActiveItem() or (hasActiveItem() and button == rs.activeItem):
      hotButton = button

  func calcHorizButtonIdx(x, w: float, numButtons: Natural): int =
    if x < 0 or x > w: -1
    else:
      let bw = w / numButtons
      min(floor(x / bw).int, numButtons-1)

  case layout.kind
  of rblHoriz:
    let button = calcHorizButtonIdx(x = ui.mx-x, w, numButtons)
    setHotButton(button)

    if isHit(x, y, w, h) and hotButton > -1:
      setHotAndActive()

  of rblGridHoriz:
    let
      bbWidth = layout.itemsPerRow * w
      numRows = ceil(numButtons.float / layout.itemsPerRow).Natural
      bbHeight = numRows * h
      row = ((ui.my - y) / h).int
      # The right edge still belongs to the last column
      col    = min(((ui.mx - x) / w).int, layout.itemsPerRow-1)
      button = row * layout.itemsPerRow + col

    if row >= 0 and col >= 0 and button < numButtons:
      setHotButton(button)

    if isHit(x, y, bbWidth, bbHeight) and hotButton > -1:
      setHotAndActive()

  of rblGridVert:
    let
      bbHeight = layout.itemsPerColumn * h
      numCols = ceil(numButtons.float / layout.itemsPerColumn).Natural
      bbWidth = numCols * w
      # The bottom edge still belongs to the last row
      row    = min(((ui.my - y) / h).int, layout.itemsPerColumn-1)
      col    = ((ui.mx - x) / w).int
      button = col * layout.itemsPerColumn + row

    if row >= 0 and col >= 0 and button < numButtons:
      setHotButton(button)

    if isHit(x, y, bbWidth, bbHeight) and hotButton > -1:
      setHotAndActive()

  # LMB released over active widget means it was clicked
  if not ui.mbLeftDown and isHot(id) and isActive(id) and
     rs.activeItem == hotButton:
    let activeButton = T(hotButton)

    if multiselect and not ctrlDown():
      let idx = activeButtons_out.find(activeButton)
      if idx < 0:
        activeButtons_out.add(activeButton)
      else:
        if allowNoSelection or activeButtons_out.len > 1:
          activeButtons_out.del(idx)
    else:
      activeButtons_out = @[activeButton]


  let activeButtons = activeButtons_out

  proc buttonDrawState(i: Natural): WidgetState =
    let state = if   isHot(id) and hasNoActiveItem(): wsHover
                elif isHot(id) and isActive(id): wsDown
                else: wsNormal

    if disabled:
      if T(i) in activeButtons: wsActiveDisabled else: wsDisabled

    elif T(i) in activeButtons:
      if hotButton == i:
        if   state == wsHover: wsActiveHover
        elif state == wsDown:  wsActiveDown
        else:                  wsActive
      else: wsActive

    else:
      if hotButton == i:
        if   state == wsHover: wsHover
        elif state == wsDown:  wsDown
        else:                  wsNormal
      else: wsNormal


  proc drawButton(i: Natural, x, y, w, h: float) =
    let
      label = labels[i]
      state = buttonDrawState(i)

    if drawProc.isSome:
      currDrawList.addCustomRadioButton(drawProc.get, id, x, y, w, h,
                                        buttonIdx=i, numButtons, label, state,
                                        style)

    elif layout.kind == rblHoriz:
      currDrawList.addRadioButton(x, y, w, h, buttonIdx=i, numButtons, label,
                                  state, style)
    else:
      # The padding is part of the grid cells
      let (x, y, w, h) = snapToGrid(x, y, w, h, s.box.strokeWidth)

      let
        bw = w - s.padHoriz
        bh = h - s.padVert

      currDrawList.addRadioButton(x, y, bw, bh, buttonIdx=i, numButtons, label,
                                  state, style)

  # Draw radio buttons
  case layout.kind
  of rblHoriz:
    let bw = (w - (s.padHoriz * (numButtons-1))) / numButtons
    var bx = x
    for i in 0..<numButtons:
      let
        buttonX = round(bx)
        buttonW = round(bx + bw) - buttonX

      drawButton(i, buttonX, y, buttonW, h)
      bx += bw + s.padHoriz

  of rblGridHoriz:
    for i in 0..<numButtons:
      let
        row = i div layout.itemsPerRow
        col = i mod layout.itemsPerRow
        bx  = x + col*w
        by  = y + row*h

      drawButton(i, bx, by, w, h)

  of rblGridVert:
    for i in 0..<numButtons:
      let
        row = i mod layout.itemsPerColumn
        col = i div layout.itemsPerColumn
        bx  = x + col*w
        by  = y + row*h

      drawButton(i, bx, by, w, h)

  if isHot(id):
    let tt = if hotButton >= 0 and hotButton <= tooltips.high:
      tooltips[hotButton]
    else: ""

    handleTooltip(id, tt)

# }}}
# {{{ radioButtons templates - seq[string]

template radioButtons*[T](
  x, y, w, h:   float,
  labels:       seq[string],
  activeButton: var T,
  tooltips:     seq[string] = @[],
  disabled:     bool = false,
  layout:       RadioButtonsLayout = RadioButtonsLayout(kind: rblHoriz),
  drawProc:     Option[RadioButtonsDrawProc] = RadioButtonsDrawProc.none,
  style:        RadioButtonsStyle = DefaultRadioButtonsStyle
) =
  let i = instantiationInfo(fullPaths=true)
  let id = getNextId(i.filename, i.line)

  var activeButtons = @[activeButton]

  radioButtons(id, x, y, w, h, labels, activeButtons, tooltips, disabled,
               multiselect=false, allowNoSelection=false, layout,
               drawProc, style)

  activeButton = activeButtons[0]


template radioButtons*[T](
  labels:       seq[string],
  activeButton: var T,
  tooltips:     seq[string] = @[],
  disabled:     bool = false,
  layout:       RadioButtonsLayout = RadioButtonsLayout(kind: rblHoriz),
  drawProc:     Option[RadioButtonsDrawProc] = RadioButtonsDrawProc.none,
  style:        RadioButtonsStyle = DefaultRadioButtonsStyle
) =
  let i = instantiationInfo(fullPaths=true)
  let id = getNextId(i.filename, i.line)

  autoLayoutPre()

  var activeButtons = @[activeButton]

  radioButtons(id,
               g_uiState.autoLayoutState.x, autoLayoutNextY(),
               autoLayoutNextItemWidth(), autoLayoutNextItemHeight(),
               labels, activeButtons, tooltips, disabled, multiselect=false,
               allowNoSelection=false, layout, drawProc, style)

  activeButton = activeButtons[0]

  autoLayoutPost()

# }}}
# {{{ radioButtons templates - enum

template radioButtons*[E: enum](
  x, y, w, h:   float,
  activeButton: var E,
  tooltips:     seq[string] = @[],
  disabled:     bool = false,
  layout:       RadioButtonsLayout = RadioButtonsLayout(kind: rblHoriz),
  drawProc:     Option[RadioButtonsDrawProc] = RadioButtonsDrawProc.none,
  style:        RadioButtonsStyle = DefaultRadioButtonsStyle
) =
  let
    i = instantiationInfo(fullPaths=true)
    id = getNextId(i.filename, i.line)
    labels = enumToSeq[E]()

  var activeButtons = @[activeButton]

  radioButtons(id, x, y, w, h, labels, activeButtons, tooltips, disabled,
               multiselect=false, allowNoSelection=false, layout,
               drawProc, style)

  activeButton = activeButtons[0]


template radioButtons*[E: enum](
  activeButton: var E,
  tooltips:     seq[string] = @[],
  disabled:     bool = false,
  layout:       RadioButtonsLayout = RadioButtonsLayout(kind: rblHoriz),
  drawProc:     Option[RadioButtonsDrawProc] = RadioButtonsDrawProc.none,
  style:        RadioButtonsStyle = DefaultRadioButtonsStyle
) =
  let
    i = instantiationInfo(fullPaths=true)
    id = getNextId(i.filename, i.line)
    labels = enumToSeq[E]()

  autoLayoutPre()

  var activeButtons = @[activeButton]

  radioButtons(id,
               g_uiState.autoLayoutState.x, autoLayoutNextY(),
               autoLayoutNextItemWidth(), autoLayoutNextItemHeight(),
               labels, activeButtons, tooltips, disabled, multiselect=false,
               allowNoSelection=false, layout, drawProc, style)

  activeButton = activeButtons[0]

  autoLayoutPost()

# }}}
# {{{ multiRadioButtons templates - seq[string]

template multiRadioButtons*[T](
  x, y, w, h:       float,
  labels:           seq[string],
  activeButtons:    var seq[T],
  allowNoSelection: bool = false,
  tooltips:         seq[string] = @[],
  disabled:         bool = false,
  layout:           RadioButtonsLayout = RadioButtonsLayout(kind: rblHoriz),
  drawProc:         Option[RadioButtonsDrawProc] = RadioButtonsDrawProc.none,
  style:            RadioButtonsStyle = DefaultRadioButtonsStyle
) =
  let i = instantiationInfo(fullPaths=true)
  let id = getNextId(i.filename, i.line)

  radioButtons(id, x, y, w, h, labels, activeButtons, tooltips, disabled,
               multiselect=true, allowNoSelection, layout, drawProc, style)


template multiRadioButtons*[T](
  labels:           seq[string],
  activeButtons:    var seq[T],
  allowNoSelection: bool = false,
  tooltips:         seq[string] = @[],
  disabled:         bool = false,
  layout:           RadioButtonsLayout = RadioButtonsLayout(kind: rblHoriz),
  drawProc:         Option[RadioButtonsDrawProc] = RadioButtonsDrawProc.none,
  style:            RadioButtonsStyle = DefaultRadioButtonsStyle
) =
  let i = instantiationInfo(fullPaths=true)
  let id = getNextId(i.filename, i.line)

  autoLayoutPre()

  radioButtons(id,
               g_uiState.autoLayoutState.x, autoLayoutNextY(),
               autoLayoutNextItemWidth(), autoLayoutNextItemHeight(),
               labels, activeButtons, tooltips, disabled, multiselect=true,
               allowNoSelection, layout, drawProc, style)

  autoLayoutPost()

# }}}
# {{{ multiRadioButtons templates - enum

template multiRadioButtons*[E: enum](
  x, y, w, h:       float,
  activeButtons:    var set[E],
  allowNoSelection: bool = false,
  tooltips:         seq[string] = @[],
  disabled:         bool = false,
  layout:           RadioButtonsLayout = RadioButtonsLayout(kind: rblHoriz),
  drawProc:         Option[RadioButtonsDrawProc] = RadioButtonsDrawProc.none,
  style:            RadioButtonsStyle = DefaultRadioButtonsStyle
) =
  let
    i = instantiationInfo(fullPaths=true)
    id = getNextId(i.filename, i.line)
    labels = enumToSeq[E]()

  var activeButtonsSeq = activeButtons.toSeq

  radioButtons(id, x, y, w, h, labels, activeButtonsSeq, tooltips, disabled,
               multiselect=true, allowNoSelection, layout, drawProc, style)

  activeButtons = activeButtonsSeq.toSet


template multiRadioButtons*[E: enum](
  activeButtons:    var set[E],
  allowNoSelection: bool = false,
  tooltips:         seq[string] = @[],
  disabled:         bool = false,
  layout:           RadioButtonsLayout = RadioButtonsLayout(kind: rblHoriz),
  drawProc:         Option[RadioButtonsDrawProc] = RadioButtonsDrawProc.none,
  style:            RadioButtonsStyle = DefaultRadioButtonsStyle
) =
  let
    i = instantiationInfo(fullPaths=true)
    id = getNextId(i.filename, i.line)
    labels = enumToSeq[E]()

  autoLayoutPre()

  var activeButtonsSeq = activeButtons.toSeq

  radioButtons(id,
               g_uiState.autoLayoutState.x, autoLayoutNextY(),
               autoLayoutNextItemWidth(), autoLayoutNextItemHeight(),
               labels, activeButtonsSeq, tooltips, disabled, multiselect=true,
               allowNoSelection, layout, drawProc, style)

  activeButtons = activeButtonsSeq.toSet

  autoLayoutPost()

# }}}

# }}}

# vim: et:ts=2:sw=2:fdm=marker
