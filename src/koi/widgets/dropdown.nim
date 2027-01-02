# Drop-downs

import std/lenientops
import std/math
import std/tables

import nanovg except TextRow   # clashes with Koi's

import koi/deps/with
import koi/drawlist except Color   # clashes with NanoVG's
import koi/events
import koi/shapes
import koi/utils

import koi/core {.all.}
import koi/styles {.all.}
import koi/widgets/label {.all.}
import koi/widgets/tooltip {.all.}
import koi/widgets/scrollbar {.all.}


# {{{ DropDown

# {{{ DropDown style

type DropDownItemStyle* = ref object
  box*:   BoxStyle    # only drawn for the hovered item
  label*: LabelStyle

type DropDownItemListStyle* = ref object
  align*:          HorizontalAlign    # relative to the button
  padHoriz*:       float
  padVert*:        float
  box*:            BoxStyle
  shadow*:         ShadowStyle
  item*:           DropDownItemStyle
  scrollBar*:      ScrollBarStyle
  scrollBarWidth*: float

type DropDownStyle* = ref object
  box*:      BoxStyle
  label*:    LabelStyle
  itemList*: DropDownItemListStyle

proc makeDropDownStyle(p: Palette): DropDownStyle =
  # These don't change while the list is open
  let
    hover = p.hoverColor(p.widget)
    fills = stateColors(normal=p.widget, hover=hover, down=p.widget,
                        disabled=p.recessed(0.07))

    texts = stateColors(normal=p.textOn(p.widget), hover=p.textOn(hover),
                        down=p.textOn(p.widget),
                        disabled=p.text.withAlpha(0.5))

  result = DropDownStyle(
    box: BoxStyle(
      cornerRadius: p.cornerRadius,
      fillColors:   fills,
      strokeWidth:  0.0,
      strokeColors: stateColors(black())
    ),
    label: makeLabelStyle(p),

    itemList: DropDownItemListStyle(
      align:    haCenter,
      padHoriz: 7.0,
      padVert:  7.0,

      box: BoxStyle(
        cornerRadius: p.cornerRadius,
        fillColors:   stateColors(p.recessed(0.05)),
        strokeWidth:  0.0,
        strokeColors: stateColors(black())
      ),
      shadow: makeShadowStyle(p),

      item: DropDownItemStyle(
        box: BoxStyle(
          cornerRadius: 0.0,
          fillColors:   stateColors(p.accent),
          strokeWidth:  0.0
        ),
        label: makeLabelStyle(p)
      ),
      scrollBar:      makeInnerScrollBarStyle(p),
      scrollBarWidth: 12.0
    )
  )

  with result:
    label.padHoriz = 8.0
    label.colors   = texts

    with itemList:
      item.label.padHoriz = 0.0
      item.label.colors   = stateColors(normal=p.text,
                                        hover=p.textOn(p.accent))

var DefaultDropDownStyle = makeDropDownStyle(getDarkPalette())

proc getDefaultDropDownStyle*(): DropDownStyle =
  DefaultDropDownStyle.deepCopy

proc setDefaultDropDownStyle*(style: DropDownStyle) =
  DefaultDropDownStyle = style.deepCopy

# }}}
# {{{ dropDown()
proc dropDown[T](id:               ItemId,
                 x, y, w, h:       float,
                 items:            seq[string],
                 selectedItem_out: var T,
                 tooltip:          string,
                 disabled:         bool,
                 style:            DropDownStyle) =

  assert selectedItem_out.ord <= items.high
  # All items must be selectable
  assert items.len == 0 or
         (T.low.int64 <= 0 and items.high.uint64 <= T.high.uint64)

  var selectedItem = selectedItem_out.clamp(T.low, T.high)

  alias(ui, g_uiState)
  alias(s, style)
  alias(ls, style.itemList)

  let (x, y) = addDrawOffset(x, y)

  var
    itemListX, itemListY, itemListW, itemListH: float
    maxDisplayItems = items.len
    scrollBarVisible = false
    hoverItem = -1

  discard ui.itemState.hasKeyOrPut(id, DropDownStateVars())
  var ds = cast[DropDownStateVars](ui.itemState[id])

  let itemHeight = h  # TODO just temporarily

  proc closeDropDown() =
    ds.state = dsClosed
    ds.activeItem = 0
    ui.focusCaptured = false

  if ds.state == dsClosed:
    if isHit(x, y, w, h):
      setHot(id)
      if not disabled and ui.mbLeftDown and hasNoActiveItem():
        setActive(id)
        ds.state = dsOpenLMBPressed
        ds.activeItem = id
        ui.focusCaptured = true

  # We 'fall through' to the open state to avoid a 1-frame delay when clicking
  # the button
  if ds.activeItem == id and ds.state >= dsOpenLMBPressed:

    # Handle ESC
    if ui.hasEvent and (not ui.eventHandled) and
       ui.currEvent.kind == ekKey and
       ui.currEvent.action in {kaDown}:

      if ui.currEvent.key == keyEscape:
        setEventHandled()
        closeDropDown()

    # Calculate the position of the box around the drop-down items
    var maxItemWidth = 0.0

    g_nvgContext.setFont(ls.item.label.fontSize, name=ls.item.label.fontFace)

    for i in items:
      let tw = g_nvgContext.textWidth(i)
      maxItemWidth = max(tw, maxItemWidth)

    itemListW = max(maxItemWidth + ls.padHoriz*2, w)
    let fullItemListH = float(items.len) * itemHeight + ls.padVert*2

    (itemListX, itemListY) = fitRectWithinWindow(itemListW, fullItemListH,
                                                 x, y, w, h,
                                                 ls.align)

    # Crop item list to the window
    let fullyFitsBelow = y+h + fullItemListH + WindowEdgePad <= ui.winHeight
    let fullyFitsAbove = y - fullItemListH - WindowEdgePad >= 0

    if fullyFitsBelow:
      itemListY = y+h
      itemListH = fullItemListH

    elif fullyFitsAbove:
      itemListY = y - fullItemListH
      itemListH = fullItemListH

    else:
      func calcMaxDisplayItems(spaceY: float): Natural =
        max(
          floor((spaceY - WindowEdgePad - ls.padVert*2) / itemHeight),
          0
        ).Natural

      func calcItemListH(numItems: Natural): float =
        numItems * itemHeight + ls.padVert*2

      let maxDownwardSpace = ui.winHeight - (y+h)
      let maxUpwardSpace = y

      if maxDownwardSpace > maxUpwardSpace:
        maxDisplayItems = calcMaxDisplayItems(maxDownwardSpace)
        itemListH = calcItemListH(maxDisplayItems)
        itemListY = y+h
      else:
        maxDisplayItems = calcMaxDisplayItems(maxUpwardSpace)
        itemListH = calcItemListH(maxDisplayItems)
        itemListY = y - itemListH

    scrollBarVisible = maxDisplayItems < items.len
    if scrollBarVisible:
      itemListW += ls.scrollBarWidth
      let (x, _) = fitRectWithinWindow(itemListW, fullItemListH,
                                       x, y, w, h,
                                       ls.align)
      itemListX = x

    let (itemListX, itemListY, itemListW, itemListH) = snapToGrid(
      itemListX, itemListY, itemListW, itemListH, ls.box.strokeWidth
    )

    # Handle scrollwheel
    if scrollBarVisible:
      let scrollBarEndVal = max(items.len.float - maxDisplayItems, 0)

      if ui.hasEvent and ui.currEvent.kind == ekScroll:
        ds.displayStartItem = (ds.displayStartItem - ui.currEvent.oy)
                                .clamp(0, scrollBarEndVal)
        setEventHandled()
    else:
      ds.displayStartItem = 0

    # Hit testing
    let
      insideButton = mouseInside(x, y, w, h)
      insideItemList = mouseInside(itemListX, itemListY, itemListW, itemListH)

    if insideButton or insideItemList:
      setHot(id)
      setActive(id)
    else:
      closeDropDown()

    if insideItemList:
      if not scrollBarVisible or
         ui.mx < itemListX + itemListW - ls.scrollBarWidth:
        # The bottom padding belongs to the last displayed item
        hoverItem = min(
          ((ui.my - itemListY - ls.padVert) / itemHeight).int,
          maxDisplayItems-1
        ) + ds.displayStartItem.Natural

    # LMB released inside the box selects the item under the cursor and closes
    # the dropDown
    if ds.state == dsOpenLMBPressed:
      if not ui.mbLeftDown:
        if hoverItem >= 0:
          selectedItem = T(hoverItem)
          closeDropDown()
        else:
          ds.state = dsOpen
    else:
      if ui.mbLeftDown:
        if hoverItem >= 0:
          selectedItem = T(hoverItem)
          closeDropDown()
        elif insideButton:
          closeDropDown()

  selectedItem_out = selectedItem

  let state = if disabled: wsDisabled
              elif isHot(id) and hasNoActiveItem(): wsHover
              elif isHot(id) and isActive(id): wsDown
              else: wsNormal

  # Draw button
  block:
    alias(dl, currDrawList)

    let (x, y, w, h) = snapToGrid(x, y, w, h, s.box.strokeWidth)

    dl.addBox(x, y, w, h, state, s.box)

    let itemText = items[ord(selectedItem)]

    dl.addLabel(x, y, w, h, itemText, state, s.label)

  # Draw item list
  if isActive(id) and ds.state >= dsOpenLMBPressed:
    alias(dl, g_drawLayers[layerWidgetOverlay])

    # The scroll bar must be updated first as that changes the displayed items
    var scrollBar: ScrollBarDrawParams

    if scrollBarVisible:
      let
        sbId = hashId($id & ":scrollBar")
        offs = drawOffset()

        endVal    = max(items.len.float - maxDisplayItems, 0)
        thumbSize = maxDisplayItems.float *
                    ((items.len.float - maxDisplayItems) / items.len)

        oldHotItem       = ui.hotItem
        oldActiveItem    = ui.activeItem
        oldFocusCaptured = ui.focusCaptured

      ui.activeItem    = if ui.scrollBarState.state == sbsDefault: 0 else: sbId
      ui.focusCaptured = false

      scrollBar = updateVertScrollBar(
        sbId,
        x = (itemListX + itemListW - ls.scrollBarWidth) - offs.ox,
        y = itemListY - offs.oy,
        w = ls.scrollBarWidth, h = itemListH,
        startVal = 0, endVal = endVal,
        ds.displayStartItem,
        thumbSize = thumbSize, clickStep = 2,
        style = ls.scrollBar
      )

      ui.hotItem       = oldHotItem
      ui.activeItem    = oldActiveItem
      ui.focusCaptured = oldFocusCaptured

    dl.addShadow(itemListX, itemListY, itemListW, itemListH, ls.shadow)

    # Draw item list box
    dl.addBox(itemListX, itemListY, itemListW, itemListH, wsNormal,
              ls.box)

    # Draw items
    let
      ix    = itemListX + ls.padHoriz
      start = ds.displayStartItem.Natural

    var iy = itemListY + ls.padVert

    for i in start..<(start + maxDisplayItems):
      let state = if i == hoverItem: wsHover else: wsNormal

      if state == wsHover:
        dl.addBox(itemListX, iy, itemListW, h, state, ls.item.box)

      dl.addLabel(ix, iy, itemListW, h, items[i], state, ls.item.label)

      iy += itemHeight

    if scrollBarVisible:
      dl.addScrollBar(scrollBar, ls.scrollBar)

  if isHot(id):
    handleTooltip(id, tooltip)

  ui.itemState[id] = ds

# }}}
# {{{ DropDown templates - seq[string]
template dropDown*[T: SomeInteger](
  x, y, w, h:   float,
  items:        seq[string],
  selectedItem: var T,
  tooltip:      string = "",
  disabled:     bool = false,
  style:        DropDownStyle = DefaultDropDownStyle
) =

  let i = instantiationInfo(fullPaths=true)
  let id = getNextId(i.filename, i.line)

  dropDown(id, x, y, w, h, items, selectedItem, tooltip, disabled, style)


template dropDown*[T: SomeInteger](
  items:        seq[string],
  selectedItem: var T,
  tooltip:      string = "",
  disabled:     bool = false,
  style:        DropDownStyle = DefaultDropDownStyle
) =

  let i = instantiationInfo(fullPaths=true)
  let id = getNextId(i.filename, i.line)

  autoLayoutPre()

  dropDown(id,
           g_uiState.autoLayoutState.x, autoLayoutNextY(),
           autoLayoutNextItemWidth(), autoLayoutNextItemHeight(),
           items, selectedItem, tooltip, disabled, style)

  autoLayoutPost()

# }}}
# {{{ DropDown templates - enum

template dropDown*[E: enum](
  x, y, w, h:   float,
  selectedItem: var E,
  tooltip:      string = "",
  disabled:     bool = false,
  style:        DropDownStyle = DefaultDropDownStyle
) =

  let
    i = instantiationInfo(fullPaths=true)
    id = getNextId(i.filename, i.line)
    items = enumToSeq[E]()

  dropDown(id, x, y, w, h, items, selectedItem, tooltip, disabled, style)


template dropDown*[E: enum](
  selectedItem: var E,
  tooltip:      string = "",
  disabled:     bool = false,
  style:        DropDownStyle = DefaultDropDownStyle
) =

  let
    i = instantiationInfo(fullPaths=true)
    id = getNextId(i.filename, i.line)
    items = enumToSeq[E]()

  var selItem = ord(selectedItem)

  autoLayoutPre()

  dropDown(id,
           g_uiState.autoLayoutState.x, autoLayoutNextY(),
           autoLayoutNextItemWidth(), autoLayoutNextItemHeight(),
           items, selItem, tooltip, disabled, style)

  selectedItem = E(selItem)

  autoLayoutPost()

# }}}

# }}}

# vim: et:ts=2:sw=2:fdm=marker
