# Text areas

import std/hashes
import std/lenientops
import std/math
import std/options
import std/strutils
import std/tables
import std/unicode

import nanovg except TextRow   # clashes with Koi's

import koi/cursor
import koi/deps/with
import koi/drawlist except Color   # clashes with NanoVG's
import koi/events
import koi/utils

import koi/core {.all.}
import koi/shortcuts {.all.}
import koi/styles {.all.}
import koi/widgets/label {.all.}
import koi/widgets/tooltip {.all.}
import koi/widgets/scrollbar {.all.}
import koi/widgets/textediting {.all.}


# {{{ TextArea

type
  TextAreaConstraint* = object
    maxLen*: Option[Natural]

# {{{ TextArea style
type TextAreaStyle* = ref object
  box*:             BoxStyle
  text*:            LabelStyle    # always left-aligned
  textPadVert*:     float
  textPadTop*:      float         # extra space above the first row
  cursorWidth*:     float
  cursorColor*:     Color
  selectionColor*:  Color
  scrollBarNormal*: ScrollBarStyle
  scrollBarEdit*:   ScrollBarStyle
  scrollBarWidth*:  float

proc makeTextAreaStyle(p: Palette): TextAreaStyle =
  result = TextAreaStyle(
    box: BoxStyle(
      cornerRadius: p.cornerRadius,
      fillColors:   p.fieldFills,
      strokeWidth:  0.0,
      strokeColors: stateColors(black())
    ),
    text:            makeLabelStyle(p),
    textPadVert:     2.0,
    textPadTop:      0.0,
    cursorWidth:     1.0,
    cursorColor:     p.accent,
    selectionColor:  p.selectionColor,
    scrollBarNormal: makeInnerScrollBarStyle(p),
    scrollBarEdit:   makeInnerScrollBarStyle(p),
    scrollBarWidth:  12.0
  )

  with result.text:
    padHoriz   = 8.0
    lineHeight = 1.4
    colors     = p.fieldTexts

  # Visible on both the normal and the hovered text area
  let
    fill       = p.onBackground(p.widget)
    useBlack   = contrast(black(), fill) > contrast(white(), fill)
    thumbColor = if useBlack: black() else: white()

  result.scrollBarNormal.thumb.fillColors =
    stateColors(normal=thumbColor.withAlpha(0.4),
                hover=thumbColor.withAlpha(0.43),
                down=thumbColor.withAlpha(0.35))

var DefaultTextAreaStyle = makeTextAreaStyle(getDarkPalette())

proc getDefaultTextAreaStyle*(): TextAreaStyle =
  DefaultTextAreaStyle.deepCopy

proc setDefaultTextAreaStyle*(style: TextAreaStyle) =
  DefaultTextAreaStyle = style.deepCopy

# }}}
# {{{ textAreaExitEditMode()
proc textAreaExitEditMode(id: ItemId, ta: var TextAreaStateVars) =
  alias(ui, g_uiState)

  clearCharBuf()

  ta.state = tasDefault
  ta.activeItem = 0
#  ta.cursorPos = 0
#  ta.displayStartRow = 0
  ta.selection = NoSelection
  ta.originalText = ""

  ui.focusCaptured = false
  setCursorShape(csArrow)

# }}}
# {{{ textArea()
proc textArea(
  id:         ItemId,
  x, y, w, h: float,
  text_out:   var string,
  tooltip:    string = "",
  disabled:   bool = false,
  activate:   bool = false,
  drawWidget: bool,
  constraint: Option[TextAreaConstraint] = TextAreaConstraint.none,
  style:      TextAreaStyle = DefaultTextAreaStyle
) =

  alias(vg, g_nvgContext)
  alias(ui, g_uiState)
  alias(tab, ui.tabActivationState)
  alias(s, style)

  # Only limits what can be entered; the app's text can be longer
  const MaxTextRuneLen = MaxGlyphs

  var text = text_out

  discard ui.itemState.hasKeyOrPut(id, TextAreaStateVars())
  var ta = cast[TextAreaStateVars](ui.itemState[id])

  let TextRightPad = s.text.fontSize

  let (ox, oy) = (x, y)
  let (x, y) = addDrawOffset(x, y)

  # The text is displayed within this rectangle (used for drawing later)
  let
    textBoxX = x + s.text.padHoriz
    textBoxW = w - s.text.padHoriz - s.scrollBarWidth
    textBoxY = y + s.textPadVert
    textBoxH = h - s.textPadVert*2

  proc setFont() =
    vg.setFont(s.text.fontSize, name=s.text.fontFace, vertAlign=vaBaseline)

  setFont()
  var (_, _, lineHeight) = vg.textMetrics()
  lineHeight = floor(lineHeight * s.text.lineHeight)

  # The baseline of the first row
  let textStartY = floor(textBoxY + s.textPadTop + lineHeight * 1.1)

  # At least one row, even if the text area is too short for that
  var maxDisplayRows = max(((textBoxH - s.textPadTop) / lineHeight).int, 1)

  alias(glyphs, g_glyphs)

  # TODO suboptimal to do this on every frame?
  var rows = textBreakLines(text, textBoxW)


  proc enterEditMode(id: ItemId, text: string, cursorPos: Natural) =
    setActive(id)
    # TODO clear at the end of each frame?
    clearCharBuf()

    ta.state              = tasEdit
    ta.activeItem         = id
    ta.cursorPos          = cursorPos
    ta.originalText       = text
    ta.selection.startPos = -1
    ta.selection.endPos   = 0
    ta.lastCursorXPos     = float.none

    ui.focusCaptured = true


  proc exitEditMode() = textAreaExitEditMode(id, ta)

  proc calcGlyphPosForRow(x, y: float, row: TextRow): Natural =
    let rowLen = row.endPos - row.startPos + 1
    if rowLen > glyphs.len:
      glyphs.setLen(rowLen)

    setFont()
    return vg.textGlyphPositions(x, y, text, row.startBytePos, row.endBytePos,
                                 glyphs)


  proc getCursorPosAt(x, y: float): Natural =
    # The space above the first visible row belongs to that row. The text is
    # only scrolled if the mouse is dragged outside of the widget.
    let
      widgetY = textBoxY - s.textPadVert
      y       = if y >= widgetY: max(y, textStartY - lineHeight) else: y

    let row = clamp(
      (floor((y - textStartY) / lineHeight) + ta.displayStartRow + 1).int,
      0, rows.high.int
    )
    let numGlyphs = calcGlyphPosForRow(textBoxX, 0, rows[row])

    for p in 0..<numGlyphs:
      let midX = glyphs[p].minX + (glyphs[p].maxX - glyphs[p].minX) * 0.5
      if x < midX:
        return rows[row].startPos + p

    if row == rows.high and numGlyphs > 0:
      return rows[row].endPos + 1

    result = rows[row].endPos


  proc getCurrRow(): (Natural, TextRow) =
    if ta.cursorPos == text.runeLen:
      return (rows.high.Natural, rows[^1])
    else:
      for i, row in rows:
        if ta.cursorPos >= row.startPos and
           ta.cursorPos <= row.endPos:
          return (i.Natural, row)

  proc findClosestCursorPos(row: TextRow, cx: float): Natural =
    # The empty row after a new line at the end of the text
    if row.startPos == text.runeLen:
      return row.startPos

    result = if row.nextRowPos == -1: row.endPos+1 else: row.endPos
    for pos in 0..(row.endPos - row.startPos):
      if glyphs[pos].x > cx:
        let prevPos = max(pos-1, 0)
        if (glyphs[pos].x - cx) < (cx - glyphs[prevPos].x):
          return row.startPos + pos
        else:
          return row.startPos + prevPos

  proc getCursorXPos(currRow: TextRow): float =
    let numGlyphs = calcGlyphPosForRow(textBoxX, 0, currRow)
    if numGlyphs == 0:
      result = textBoxX
    elif ta.cursorPos >= text.runeLen:
      result = glyphs[numGlyphs-1].maxX.float
    else:
      let pos = ta.cursorPos - currRow.startPos
      result = glyphs[pos].x.float

  func displayEndRow(): Natural =
    min(ta.displayStartRow.int + maxDisplayRows-1, rows.high).Natural

  # Must be called after scrolling the text in edit mode, otherwise the text
  # would be scrolled back to the cursor
  proc moveCursorIntoView() =
    let
      (currRowIdx, currRow) = getCurrRow()
      startRow              = ta.displayStartRow.Natural

    if ta.lastCursorXPos.isNone:
      ta.lastCursorXPos = getCursorXPos(currRow).some

    if currRowIdx < startRow or currRowIdx > displayEndRow():
      let targetRow = if currRowIdx < startRow: rows[startRow]
                      else: rows[displayEndRow()]

      discard calcGlyphPosForRow(textBoxX, 0, targetRow)
      ta.cursorPos = findClosestCursorPos(targetRow, ta.lastCursorXPos.get)


  var tabActivate = false

  if not ui.focusCaptured and ta.state == tasDefault:
    if not disabled:
      tabActivate = handleTabActivation(id)

    # Hit testing
    if isHit(x, y, w - s.scrollBarWidth, h) or activate or tabActivate:
      setHot(id)
      if not disabled and
         ((ui.mbLeftDown and hasNoActiveItem()) or activate or tabActivate):
        let cursorPos = if activate or tabActivate: text.runeLen.Natural
                        else: getCursorPosAt(ui.mx, ui.my)
        enterEditMode(id, text, cursorPos)
        ta.state = tasEditLMBPressed


  # {{{ Event handling

  # Handle scrollwheel
  var hasScrollWheelEvent = false
  if ta.activeItem == id and ta.state >= tasEditLMBPressed:
    setHot(id)
    setActive(id)

  proc calcScrollBarEndVal(): float = max(rows.len.float - maxDisplayRows, 0)

  # The mouse can be over the scroll bar too
  if (isHot(id) or isHit(x, y, w, h)) and
     ui.hasEvent and ui.currEvent.kind == ekScroll:
    ta.displayStartRow = (ta.displayStartRow - ui.currEvent.oy)
                           .clamp(0, calcScrollBarEndVal())
    hasScrollWheelEvent = true
    setEventHandled()

  # We 'fall through' to the edit state to avoid a 1-frame delay when going
  # into edit mode
  if ta.activeItem == id and ta.state >= tasEditLMBPressed:
    setCursorShape(csIBeam)

    if ta.state == tasEditLMBPressed:
      if not ui.mbLeftDown:
        ta.state = tasEdit

    elif ta.state == tasDragStart:
      if ui.mbLeftDown:
        let dragCursorPos = getCursorPosAt(ui.mx, ui.my)
        ta.selection = updateSelection(ta.selection, ta.cursorPos,
                                       newCursorPos=dragCursorPos)
        ta.cursorPos = dragCursorPos
      else:
        ta.state = tasEdit

    # This state is needed to prevent going into drag-select mode after
    # selecting a word by double-clicking
    elif ta.state == tasDoubleClicked:
      if not ui.mbLeftDown:
        ta.state = tasEdit

    else:
      if hasScrollWheelEvent:
        moveCursorIntoView()

      # The scroll bar handles the LMB itself, see below
      let insideScrollBar = mouseInside(x+w - s.scrollBarWidth, y,
                                        s.scrollBarWidth, h)

      if ui.mbLeftDown and not insideScrollBar and
         ui.scrollBarState.state == sbsDefault:

        if mouseInside(x, y, w, h):
          ta.selection = NoSelection
          ta.cursorPos = getCursorPosAt(ui.mx, ui.my)
          ta.lastCursorXPos = float.none

          if isDoubleClick():
            let word = findWordAt(text, ta.cursorPos)
            ta.selection.startPos = word.startPos
            ta.selection.endPos   = word.endPos
            ta.cursorPos          = word.endPos
            ta.state              = tasDoubleClicked
          else:
            ui.x0 = ui.mx
            ta.state = tasDragStart

        # LMB pressed outside the text field exits edit mode
        else:
          exitEditMode()

    # Handle text field shortcuts
    # (If we exited edit mode above, this will result in a noop as the current
    # event is not a key event.)

    # "Fall-through" into edit mode happens here
    var maxLen = MaxTextRuneLen.Natural.some
    if constraint.isSome:
      maxLen = min(constraint.get.maxLen.get(MaxTextRuneLen),
                   MaxTextRuneLen).Natural.some

    if ui.hasEvent and (not ui.eventHandled) and
       ui.currEvent.kind == ekKey and
       ui.currEvent.action in {kaDown, kaRepeat}:

      alias(shortcuts, g_textFieldEditShortcuts)
      let sc = mkKeyShortcut(ui.currEvent.key, ui.currEvent.mods)

      setEventHandled()

      # Only use the stored X position for consecutive prev/next line
      # actions
      if not (sc in shortcuts[tesCursorToPreviousLine] or
              sc in shortcuts[tesCursorToNextLine] or
              sc in shortcuts[tesCursorPageUp] or
              sc in shortcuts[tesCursorPageDown] or

              sc in shortcuts[tesSelectionToPreviousLine] or
              sc in shortcuts[tesSelectionToNextLine] or
              sc in shortcuts[tesSelectionPageUp] or
              sc in shortcuts[tesSelectionPageDown]):

        ta.lastCursorXPos = float.none

      let res = handleCommonTextEditingShortcuts(sc, text, ta.cursorPos,
                                                 ta.selection, maxLen)
      if res.isSome:
        text = res.get.text
        ta.cursorPos = res.get.cursorPos
        ta.selection = res.get.selection

      else:
        let (currRowIdx, currRow) = getCurrRow()

        # Editing
        if sc in shortcuts[tesInsertNewline]:
          let res = insertString(text, ta.cursorPos, ta.selection, "\n",
                                 maxLen)
          text         = res.text
          ta.cursorPos = res.cursorPos
          ta.selection = res.selection

        # Cursor movement
        elif sc in shortcuts[tesCursorToLineStart]:
          ta.cursorPos = currRow.startPos
          ta.selection = NoSelection

        elif sc in shortcuts[tesCursorToLineEnd]:
          ta.cursorPos = if currRow.nextRowPos > 0: currRow.endPos
                         else: text.runeLen
          ta.selection = NoSelection

        # Selection
        elif sc in shortcuts[tesSelectionToLineStart]:
          let newCursorPos = currRow.startPos
          ta.selection = updateSelection(ta.selection, ta.cursorPos,
                                         newCursorPos)
          ta.cursorPos = newCursorPos

        elif sc in shortcuts[tesSelectionToLineEnd]:
          let newCursorPos =
            if currRow.nextRowPos < 0:
              text.runeLen
            elif text.runeAtPos(currRow.endPos).isWhiteSpace:
              currRow.endPos
            else:
              # Wrapped after a hyphen or inside of a word, so the last
              # character is visible
              currRow.endPos + 1

          ta.selection = updateSelection(ta.selection, ta.cursorPos,
                                         newCursorPos)
          ta.cursorPos = newCursorPos

        # Cursor movement & selection
        elif sc in shortcuts[tesCursorToPreviousLine] or
             sc in shortcuts[tesCursorPageUp] or
             sc in shortcuts[tesSelectionToPreviousLine] or
             sc in shortcuts[tesSelectionPageUp]:

          if currRowIdx > 0:
            if ta.lastCursorXPos.isNone:
              ta.lastCursorXPos = getCursorXPos(currRow).some

            let targetRowIdx = if sc in shortcuts[tesCursorPageUp] or
                                  sc in shortcuts[tesSelectionPageUp]:
              max(currRowIdx.int - maxDisplayRows, 0)
            else: currRowIdx-1

            let targetRow = rows[targetRowIdx]
            discard calcGlyphPosForRow(textBoxX, 0, targetRow)
            let newCursorPos = findClosestCursorPos(targetRow,
                                                    ta.lastCursorXPos.get)

            if sc in shortcuts[tesSelectionToPreviousLine] or
               sc in shortcuts[tesSelectionPageUp]:
              ta.selection = updateSelection(ta.selection, ta.cursorPos,
                                             newCursorPos)
              ta.cursorPos = newCursorPos
            else:
              ta.cursorPos = newCursorPos
              ta.selection = NoSelection


        elif sc in shortcuts[tesCursorToNextLine] or
             sc in shortcuts[tesCursorPageDown] or
             sc in shortcuts[tesSelectionToNextLine] or
             sc in shortcuts[tesSelectionPageDown]:

          if currRowIdx < rows.high:
            if ta.lastCursorXPos.isNone:
              ta.lastCursorXPos = getCursorXPos(currRow).some

            let targetRowIdx = if sc in shortcuts[tesCursorPageDown] or
                                  sc in shortcuts[tesSelectionPageDown]:
              min(currRowIdx + maxDisplayRows, rows.high)
            else: currRowIdx+1

            let targetRow = rows[targetRowIdx]
            discard calcGlyphPosForRow(textBoxX, 0, targetRow)

            let newCursorPos = findClosestCursorPos(targetRow,
                                                    ta.lastCursorXPos.get)

            if sc in shortcuts[tesSelectionToNextLine] or
               sc in shortcuts[tesSelectionPageDown]:
              ta.selection = updateSelection(ta.selection, ta.cursorPos,
                                             newCursorPos)
              ta.cursorPos = newCursorPos
            else:
              ta.cursorPos = newCursorPos
              ta.selection = NoSelection

        # Delete
        elif sc in shortcuts[tesDeleteToLineStart] or
             sc in shortcuts[tesDeleteToLineEnd]:

          if hasSelection(ta.selection):
            let res = deleteSelection(text, ta.selection, ta.cursorPos)
            text = res.text
            ta.cursorPos = res.cursorPos
            ta.selection = res.selection
          else:
            let beforeCurrRow =
              if currRow.startPos == 0: ""
              else: text.runeSubStr(0, currRow.startPos)

            let afterCurrRow =
              if currRow.nextRowPos < 0: ""
              else: text.runeSubStr(currRow.nextRowPos)

            let newCurrRow =
              if sc in shortcuts[tesDeleteToLineStart]:
                let cursorPos = ta.cursorPos
                ta.cursorPos = currRow.startPos
                if text == "": ""
                else:
                  text.runeSubStr(cursorPos, currRow.endPos - cursorPos + 1)
              else:
                let hasLineBreak =
                  currRow.nextRowPos > 0 and
                  text.runeAtPos(currRow.endPos) == "\n".runeAt(0)

                text.runeSubStr(currRow.startPos,
                                ta.cursorPos - currRow.startPos) &
                  (if hasLineBreak: "\n" else: "")

            text = beforeCurrRow & newCurrRow & afterCurrRow

        # General
        elif sc in shortcuts[tesPrevTextField]:
          exitEditMode()
          tab.activatePrev = true
          tab.itemToActivate = tab.prevItem

        elif sc in shortcuts[tesNextTextField]:
          exitEditMode()
          tab.activateNext = true

        elif sc in shortcuts[tesAccept]:
          exitEditMode()
          # Note we won't process any remaining characters in the buffer
          # because exitEditMode() clears the char buffer

        elif sc in shortcuts[tesCancel]:
          text = ta.originalText
          exitEditMode()
          # Note we won't process any remaining characters in the buffer
          # because exitEditMode() clears the char buffer

    # Splice newly entered characters into the string.
    # (If we exited edit mode in the above key handler, this will result in
    # a noop as exitEditMode() clears the char buffer.)
    if not charBufEmpty():
      var newChars = consumeCharBuf()
      let res = insertString(text, ta.cursorPos, ta.selection, newChars, maxLen)
      text = res.text
      ta.cursorPos = res.cursorPos
      ta.selection = res.selection

      # TODO this might not be entirely correct
      setEventHandled()

    # Update textarea field vars after the edits
    let textLen = text.runeLen

    if textLen == 0:
      ta.cursorPos = 0
      ta.selection = NoSelection

    # Recalculate lines after an edit -- necessary for the scrollbar to work
    # correctly
    rows = textBreakLines(text, textBoxW)

  # }}}

  let editing = ta.activeItem == id

  # Update state vars
  maxDisplayRows = max(((textBoxH - s.textPadTop) / lineHeight).int, 1)

  var currRow = rows.high
  for rowIdx, row in rows:
    if ta.cursorPos >= row.startPos and
       ta.cursorPos <= row.endPos:
      currRow = rowIdx
      break

  if editing:
    if currRow < ta.displayStartRow.int:
      ta.displayStartRow = currRow.float
    else:
      if currRow > displayEndRow():
        ta.displayStartRow = max(currRow - (maxDisplayRows-1), 0).float

    let maxDisplayStartRow = max(rows.len.int - maxDisplayRows, 0)
    ta.displayStartRow = min(ta.displayStartRow, maxDisplayStartRow.float)

  text_out = text


  # {{{ Draw widget

  # The scroll bar must be updated first as that changes the displayed rows
  let
    sbId    = hashId($id & ":scrollBar")
    sbStyle = if editing: s.scrollBarEdit else: s.scrollBarNormal

    scrollBarEndVal  = calcScrollBarEndVal()
    scrollBarVisible = scrollBarEndVal > 0

    thumbSize = maxDisplayRows.float *
                ((rows.len.float - maxDisplayRows) / rows.len)

    oldDisplayStartRow = ta.displayStartRow

    oldHotItem       = ui.hotItem
    oldActiveItem    = ui.activeItem
    oldFocusCaptured = ui.focusCaptured

  # The text area captures the focus in edit mode, but its scroll bar must
  # still work, except when selecting text with the mouse
  let releaseFocus = scrollBarVisible and editing and ta.state == tasEdit
  if releaseFocus:
    ui.activeItem    = if ui.scrollBarState.state == sbsDefault: 0 else: sbId
    ui.focusCaptured = false

  var scrollBar: ScrollBarDrawParams

  if scrollBarVisible:
    scrollBar = updateVertScrollBar(
      sbId,
      x = (ox+w - s.scrollBarWidth), y = oy, w = s.scrollBarWidth, h = h,
      startVal = 0, endVal = scrollBarEndVal,
      ta.displayStartRow,
      thumbSize = thumbSize, clickStep = 2, style = sbStyle
    )
  else:
    ta.displayStartRow = 0

  if releaseFocus:
    ui.hotItem       = oldHotItem
    ui.activeItem    = oldActiveItem
    ui.focusCaptured = oldFocusCaptured

    if ta.displayStartRow != oldDisplayStartRow:
      moveCursorIntoView()

  block:
    alias(dl, currDrawList)

    let state = if   disabled: wsDisabled
                elif isHot(id) and hasNoActiveItem(): wsHover
                elif editing: wsActive
                else: wsNormal

    let (x, y, w, h) = snapToGrid(x, y, w, h, s.box.strokeWidth)

    # Draw text field background
    if drawWidget:
      dl.addBox(x, y, w, h, state, s.box)

    elif editing:
      dl.addRect(textBoxX, textBoxY + s.textPadVert,
                 textBoxW, textBoxH - s.textPadVert*2,
                 cornerRadius=0, s.box.fillColors.forState(state))

    # Make clip region slightly wider because of the cursor
    dl.pushClip(textBoxX, textBoxY, textBoxW + TextRightPad, textBoxH)

    let
      font          = vg.findFont(s.text.fontFace)
      sel           = normaliseSelection(ta.selection)
      textX         = textBoxX
      cursorYAdjust = floor(lineHeight*0.77)

    var
      textY = textStartY
      numGlyphs: Natural

    let displayEndRow = displayEndRow()

    for rowIdx in ta.displayStartRow.int..displayEndRow:
      let row = rows[rowIdx]

      # Draw selection
      if editing:
        numGlyphs = calcGlyphPosForRow(textX, textY, row)

        if hasSelection(ta.selection):
          let selStartX =
            if sel.startPos < row.startPos:
              textX
            elif sel.startPos >= row.startPos and
                 sel.startPos <= row.endPos:
              glyphs[sel.startPos - row.startPos].minX
            else: -1

          let selEndX =
            if sel.endPos-1 >= row.endPos:
              textX + textBoxW
            elif sel.endPos-1 >= row.startPos and
                 sel.endPos-1 < row.endPos:
              glyphs[sel.endPos-1 - row.startPos].maxX
            else: -1

          if selStartX >= 0 and selEndX >= 0:
            let
              selY     = textY - cursorYAdjust
              selWidth = selEndX - selStartX

            dl.addRect(selStartX, selY, selWidth, lineHeight,
                       cornerRadius=0, s.selectionColor)

      # Draw text
      dl.addTextRow(textX, textY, text, row, font, s.text.fontSize,
                    haLeft, vaBaseline, s.text.colors.forState(state))

      # Draw cursor
      if editing:
        var cursorX = float.none
        var drawCursorAtEndOfLine = false

        if ta.cursorPos >= row.startPos and
           ta.cursorPos <= row.endPos:

          let n = ta.cursorPos - row.startPos
          if n < numGlyphs:
            cursorX = (glyphs[n].x.float).some
          else:
            drawCursorAtEndOfLine = true

        elif rowIdx == rows.high and ta.cursorPos == text.runeLen:
          drawCursorAtEndOfLine = true

        if drawCursorAtEndOfLine:
          if numGlyphs > 0:
            cursorX = (glyphs[numGlyphs-1].maxX.float).some
          else:
            cursorX = textX.some

        if cursorX.isSome:
          let
            cursorY1 = textY - cursorYAdjust
            cursorY2 = cursorY1 + lineHeight

          dl.addTextCursor(cursorX.get, cursorY1, cursorY2,
                           s.cursorColor, s.cursorWidth)

      textY += lineHeight

    dl.popClip()

    if scrollBarVisible:
      dl.addScrollBar(scrollBar, sbStyle)

  # }}}

  if isHot(id):
    handleTooltip(id, tooltip)

  # TODO a bit hacky, why is it needed?
  if activate or tabActivate:
    ui.tooltipState.state = tsOff

  if not disabled:
    tab.prevItem = id

  ui.itemState[id] = ta

# }}}
# {{{ TextArea templates

template textArea*(
  x, y, w, h: float,
  text:       var string,
  tooltip:    string = "",
  disabled:   bool = false,
  activate:   bool = false,
  constraint: Option[TextAreaConstraint] = TextAreaConstraint.none,
  style:      TextAreaStyle = DefaultTextAreaStyle
) =

  let i = instantiationInfo(fullPaths=true)
  let id = getNextId(i.filename, i.line)

  textArea(id, x, y, w, h, text, tooltip, disabled, activate, drawWidget=true,
           constraint, style)


template textArea*(
  text:       var string,
  tooltip:    string = "",
  disabled:   bool = false,
  activate:   bool = false,
  constraint: Option[TextAreaConstraint] = TextAreaConstraint.none,
  style:      TextAreaStyle = DefaultTextAreaStyle
) =

  let i = instantiationInfo(fullPaths=true)
  let id = getNextId(i.filename, i.line)

  autoLayoutPre()

  textArea(id,
            g_uiState.autoLayoutState.x, autoLayoutNextY(),
            autoLayoutNextItemWidth(), autoLayoutNextItemHeight(),
            text, tooltip, disabled, activate, drawWidget=true, constraint,
            style)

  autoLayoutPost()

# }}}

# }}}

# vim: et:ts=2:sw=2:fdm=marker
