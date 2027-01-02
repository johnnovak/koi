# Text fields

import std/lenientops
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
import koi/widgets/textediting {.all.}


# {{{ TextField

type
  TextFieldConstraintKind* = enum
    tckString, tckInteger  # TODO tckFloat

  TextFieldConstraint* = object
    case kind*: TextFieldConstraintKind
    of tckString:
      minLen*: Natural
      maxLen*: Option[Natural]

    of tckInteger:
      minInt*, maxInt*: int

# {{{ TextField style

type TextFieldStyle* = ref object
  box*:              BoxStyle
  text*:             LabelStyle    # always left-aligned and in a single line
  textPadVert*:      float
  cursorWidth*:      float
  cursorPadVert*:    float
  cursorColor*:      Color
  selectionPadVert*: float
  selectionColor*:   Color

proc makeTextFieldStyle(p: Palette): TextFieldStyle =
  result = TextFieldStyle(
    box: BoxStyle(
      cornerRadius: p.cornerRadius,
      fillColors:   p.fieldFills,
      strokeWidth:  0.0,
      strokeColors: stateColors(black())
    ),
    text:             makeLabelStyle(p),
    textPadVert:      2.0,
    cursorWidth:      1.0,
    cursorPadVert:    2.0,
    cursorColor:      p.accent,
    selectionPadVert: 2.0,
    selectionColor:   p.selectionColor
  )

  with result.text:
    padHoriz = 8.0
    colors   = p.fieldTexts

var DefaultTextFieldStyle = makeTextFieldStyle(getDarkPalette())

proc getDefaultTextFieldStyle*(): TextFieldStyle =
  DefaultTextFieldStyle.deepCopy

proc setDefaultTextFieldStyle*(style: TextFieldStyle) =
  DefaultTextFieldStyle = style.deepCopy

# }}}
# {{{ RawTextFieldStyle

proc makeRawTextFieldStyle(p: Palette): TextFieldStyle =
  result = makeTextFieldStyle(p)

  # There's no box, so the text is on the background
  result.text.colors = stateColors(p.text, disabled=p.text.withAlpha(0.7))

var DefaultRawTextFieldStyle = makeRawTextFieldStyle(getDarkPalette())

proc getDefaultRawTextFieldStyle*(): TextFieldStyle =
  DefaultRawTextFieldStyle.deepCopy

proc setDefaultRawTextFieldStyle*(style: TextFieldStyle) =
  DefaultRawTextFieldStyle = style.deepCopy

# }}}
# {{{ textFieldEnterEditMode()
proc textFieldEnterEditMode(id: ItemId, text: string, startX: float) =
  alias(ui, g_uiState)
  alias(tf, ui.textFieldState)

  setActive(id)
  # TODO clear at the end of each frame?
  clearCharBuf()

  tf.state = tfsEdit
  tf.activeItem = id
  tf.cursorPos = text.runeLen
  tf.displayStartPos = 0
  tf.displayStartX = startX
  tf.originalText = text
  tf.selection.startPos = 0
  tf.selection.endPos = tf.cursorPos

  ui.focusCaptured = true

# }}}
# {{{ textFieldExitEditMode*()
proc textFieldExitEditMode*(id: ItemId = 0, startX: float = 0) =
  alias(ui, g_uiState)
  alias(tf, ui.textFieldState)

  clearCharBuf()

  tf.state = tfsDefault
  tf.activeItem = 0
  tf.cursorPos = 0
  tf.selection = NoSelection
  tf.displayStartPos = 0
  tf.displayStartX = startX
  tf.originalText = ""

  ui.focusCaptured = false
  setCursorShape(csArrow)

# }}}
# {{{ textField()
proc textField(
  id:         ItemId,
  x, y, w, h: float,
  text_out:   var string,
  tooltip:    string = "",
  disabled:   bool = false,
  activate:   bool = false,
  drawWidget: bool,  # TODO should be style option?
  constraint: Option[TextFieldConstraint] = TextFieldConstraint.none,
  style:      TextFieldStyle = DefaultTextFieldStyle
) =

  # Longer texts are displayed as they are, and are only cut when editing them
  const MaxTextRuneLen = 1024

  var text = text_out

  alias(ui, g_uiState)
  alias(tf, ui.textFieldState)
  alias(s, style)
  alias(tab, ui.tabActivationState)

  let (x, y) = addDrawOffset(x, y)

  # The text is displayed within this rectangle (used for drawing later)
  let (textBoxX, textBoxY, textBoxW, textBoxH) = snapToGrid(
    x = x + s.text.padHoriz,
    y = y,
    w = w - s.text.padHoriz*2,
    h = h
  )

  alias(glyphs, g_glyphs)

  var tabActivate = false

  if not ui.focusCaptured and tf.state == tfsDefault:
    if not disabled:
      tabActivate = handleTabActivation(id)

    # Hit testing
    if isHit(x, y, w, h) or activate or tabActivate:
      setHot(id)
      if not disabled and
         ((ui.mbLeftDown and hasNoActiveItem()) or activate or tabActivate):
        textFieldEnterEditMode(id, text.firstRunes(MaxTextRuneLen),
                               textBoxX)
        tf.state        = tfsEditLMBPressed
        tf.originalText = text


  proc exitEditMode() = textFieldExitEditMode(id, textBoxX)

  proc setFont() =
    g_nvgContext.setFont(s.text.fontSize, name=s.text.fontFace)

  proc calcGlyphPos() =
    setFont()
    discard g_nvgContext.textGlyphPositions(0, 0, text, glyphs)


  func enforceConstraint(text, originalText: string): string =
    # TODO stripping should be optional
    var text = unicode.strip(text)
    result = text
    if constraint.isSome:
      alias(c, constraint.get)

      case c.kind
      of tckString:
        if text.runeLen < c.minLen:
          result = originalText

      of tckInteger:
        try:
          let i = parseInt(text)
          if   i < c.minInt: result = $c.minInt
          elif i > c.maxInt: result = $c.maxInt
          else:              result = $i
        except ValueError:
          result = originalText


  proc getCursorPosAt(x: float): Natural =
    for p in tf.displayStartPos..max(text.runeLen-1, 0):
      let midX = glyphs[p].minX + (glyphs[p].maxX - glyphs[p].minX) * 0.5
      if x < tf.displayStartX + midX - glyphs[tf.displayStartPos].x:
        return p
    result = text.runeLen


  proc getCursorXPos(): float =
    if tf.cursorPos == 0: textBoxX

    elif tf.cursorPos == text.runeLen:
      tf.displayStartX + glyphs[tf.cursorPos-1].maxX -
                         glyphs[tf.displayStartPos].x

    elif tf.cursorPos > 0:
      tf.displayStartX + glyphs[tf.cursorPos].x -
                         glyphs[tf.displayStartPos].x
    else: textBoxX


  const ScrollRightOffset = 10

  # {{{ Event handling

  # We 'fall through' to the edit state to avoid a 1-frame delay when going
  # into edit mode
  if tf.activeItem == id and tf.state >= tfsEditLMBPressed:
    text = text.firstRunes(MaxTextRuneLen)
    calcGlyphPos()  # required for the mouse interactions

    setHot(id)
    setActive(id)
    setCursorShape(csIBeam)

    if tf.state == tfsEditLMBPressed:
      if not ui.mbLeftDown:
        tf.state = tfsEdit

    elif tf.state == tfsDragStart:
      let cursorX = getCursorXPos()
      if ui.mbLeftDown:
        if (ui.mx < textBoxX and cursorX < textBoxX + 10) or
           (ui.mx > textBoxX + textBoxW - ScrollRightOffset and
            cursorX > textBoxX + textBoxW - ScrollRightOffset - 10):
          ui.t0    = currTime()
          tf.state = tfsDragDelay
        else:
          let mouseCursorPos = getCursorPosAt(ui.mx)
          tf.selection = updateSelection(tf.selection, tf.cursorPos,
                                         newCursorPos=mouseCursorPos)
          tf.cursorPos = mouseCursorPos
      else:
        tf.state = tfsEdit

    elif tf.state == tfsDragDelay:
      if ui.mbLeftDown:
        var dx = ui.mx - textBoxX
        if dx > 0:
          dx = (textBoxX + textBoxW - ScrollRightOffset) - ui.mx

        if dx < 0:
          if currTime() - ui.t0 > TextFieldScrollDelay / (-dx/10):
            tf.state = tfsDragScroll
        else:
          tf.state = tfsDragStart
      else:
        tf.state = tfsEdit

    elif tf.state == tfsDragScroll:
      if ui.mbLeftDown:
        let newCursorPos = if ui.mx < textBoxX:
          max(tf.cursorPos - 1, 0)
        elif ui.mx > textBoxX + textBoxW - ScrollRightOffset:
          min(tf.cursorPos + 1, text.runeLen)
        else:
          tf.cursorPos

        tf.selection = updateSelection(tf.selection, tf.cursorPos,
                                       newCursorPos)
        tf.cursorPos = newCursorPos
        ui.t0        = currTime()
        tf.state     = tfsDragDelay
      else:
        tf.state = tfsEdit

    # This state is needed to prevent going into drag-select mode after
    # selecting a word by double-clicking
    elif tf.state == tfsDoubleClicked:
      if not ui.mbLeftDown:
        tf.state = tfsEdit

    else:
      if ui.mbLeftDown:
        if mouseInside(x, y, w, h):
          tf.selection = NoSelection
          tf.cursorPos = getCursorPosAt(ui.mx)

          if isDoubleClick():
            let word = findWordAt(text, tf.cursorPos)
            tf.selection.startPos = word.startPos
            tf.selection.endPos   = word.endPos
            tf.cursorPos          = word.endPos
            tf.state              = tfsDoubleClicked
          else:
            ui.x0 = ui.mx
            tf.state = tfsDragStart

        # LMB pressed outside the text field exits edit mode
        else:
          text = enforceConstraint(text, tf.originalText)
          exitEditMode()

    # Handle text field shortcuts
    # (If we exited edit mode above, this will result in a noop as the current
    # event is not a key event.)

    # "Fall-through" into edit mode happens here
    var maxLen = MaxTextRuneLen.Natural.some
    if constraint.isSome and constraint.get.kind == tckString:
      maxLen = min(constraint.get.maxLen.get(MaxTextRuneLen),
                   MaxTextRuneLen).Natural.some

    if ui.hasEvent and (not ui.eventHandled) and
       ui.currEvent.kind == ekKey and
       ui.currEvent.action in {kaDown, kaRepeat}:

      alias(shortcuts, g_textFieldEditShortcuts)
      let sc = mkKeyShortcut(ui.currEvent.key, ui.currEvent.mods)

      setEventHandled()

      let res = handleCommonTextEditingShortcuts(sc, text, tf.cursorPos,
                                                 tf.selection, maxLen)
      if res.isSome:
        text = res.get.text
        tf.cursorPos = res.get.cursorPos
        tf.selection = res.get.selection

      else:
        # Cursor movement
        if sc in shortcuts[tesCursorToLineStart]:
          tf.cursorPos = 0
          tf.selection = NoSelection

        elif sc in shortcuts[tesCursorToLineEnd]:
          tf.cursorPos = text.runeLen
          tf.selection = NoSelection

        # Selection
        elif sc in shortcuts[tesSelectionToLineStart]:
          let newCursorPos = 0
          tf.selection = updateSelection(tf.selection, tf.cursorPos,
                                         newCursorPos)
          tf.cursorPos = newCursorPos

        elif sc in shortcuts[tesSelectionToLineEnd]:
          let newCursorPos = text.runeLen
          tf.selection = updateSelection(tf.selection, tf.cursorPos,
                                         newCursorPos)
          tf.cursorPos = newCursorPos

        # Delete
        elif sc in shortcuts[tesDeleteToLineStart] or
             sc in shortcuts[tesDeleteToLineEnd]:

          if hasSelection(tf.selection):
            let res = deleteSelection(text, tf.selection, tf.cursorPos)
            text = res.text
            tf.cursorPos = res.cursorPos
            tf.selection = res.selection
          else:

            if sc in shortcuts[tesDeleteToLineStart]:
              text = text.runeSubStr(tf.cursorPos)
              tf.cursorPos = 0
            else:
              text = text.runeSubStr(0, tf.cursorPos)

        # General
        elif sc in shortcuts[tesPrevTextField]:
          text = enforceConstraint(text, tf.originalText)
          exitEditMode()
          tab.activatePrev = true
          tab.itemToActivate = tab.prevItem

        elif sc in shortcuts[tesNextTextField]:
          text = enforceConstraint(text, tf.originalText)
          exitEditMode()
          tab.activateNext = true

        elif sc in shortcuts[tesAccept]:
          text = enforceConstraint(text, tf.originalText)
          exitEditMode()
          # Note we won't process any remaining characters in the buffer
          # because exitEditMode() clears the char buffer

        elif sc in shortcuts[tesCancel]:
          text = tf.originalText
          exitEditMode()
          # Note we won't process any remaining characters in the buffer
          # because exitEditMode() clears the char buffer

    # Splice newly entered characters into the string.
    # (If we exited edit mode in the above key handler, this will result in
    # a noop as exitEditMode() clears the char buffer.)
    if not charBufEmpty():
      var newChars = consumeCharBuf()
      let res = insertString(text, tf.cursorPos, tf.selection, newChars, maxLen)
      text = res.text
      tf.cursorPos = res.cursorPos
      tf.selection = res.selection

      # TODO this might not be entirely correct
      setEventHandled()

    # Update textfield state vars based on the new text & current cursor
    # position. There's nothing to update if we exited edit mode above, and
    # the original text might be too long for the glyph buffer.
    let textLen = text.runeLen

    if textLen == 0 or tf.state == tfsDefault:
      tf.cursorPos = 0
      tf.selection = NoSelection
      tf.displayStartPos = 0
      tf.displayStartX = textBoxX

    else:
      # Need to recalculate glyph positions as the text might have changed
      calcGlyphPos()

      # Text fits into the text box
      if glyphs[textLen-1].maxX < textBoxW:
        tf.displayStartPos = 0
        tf.displayStartX = textBoxX
      else:
        var p = min(tf.cursorPos, textLen-1)
        let startOffsetX = textBoxX - tf.displayStartX

        proc calcDisplayStart(fromPos: Natural): (Natural, float) =
          let x0 = glyphs[fromPos].maxX
          var p = fromPos

          while p > 0 and x0 - glyphs[p].minX < textBoxW: dec(p)

          let
            displayStartPos = p
            textW = x0 - glyphs[p].minX
            startOffsetX = textW - textBoxW
            displayStartX = min(textBoxX - startOffsetX, textBoxX)

          (displayStartPos, displayStartX)

        # Cursor past the right edge of the text box
        if glyphs[p].maxX -
           glyphs[tf.displayStartPos].minX - startOffsetX > textBoxW:

          (tf.displayStartPos, tf.displayStartX) = calcDisplayStart(p)

        # Make sure the text is always aligned to the right edge of the text
        # box
        elif glyphs[textLen-1].maxX -
             glyphs[tf.displayStartPos].minX - startOffsetX < textBoxW:

          (tf.displayStartPos, tf.displayStartX) = calcDisplayStart(textLen-1)

        # Cursor past the left edge of the text box
        elif glyphs[p].minX < glyphs[tf.displayStartPos].minX + startOffsetX:
          tf.displayStartX = textBoxX
          tf.displayStartPos = min(tf.displayStartPos, p)

  # }}}


  text_out = text

  let editing = tf.activeItem == id

  # Draw text field
  block:
    alias(dl, currDrawList)

    let (x, y, w, h) = snapToGrid(x, y, w, h, s.box.strokeWidth)

    let state = if   disabled: wsDisabled
                elif isHot(id) and hasNoActiveItem(): wsHover
                elif editing: wsActive
                else: wsNormal

    # Draw text field background
    if drawWidget:
      dl.addBox(x, y, w, h, state, s.box)

    elif editing:
      dl.addRect(textBoxX, textBoxY + s.textPadVert,
                 textBoxW, textBoxH - s.textPadVert*2,
                 cornerRadius=0, s.box.fillColors.forState(state))

    # Make clip region slightly wider because of the cursor
    let xPad = 3
    dl.pushClip(textBoxX-xPad, textBoxY, textBoxW + xPad*2, textBoxH)

    # Draw selection & cursor when editing
    if editing:
      # Draw selection
      if hasSelection(tf.selection):
        var ns = normaliseSelection(tf.selection)
        ns.endPos = max(ns.endPos-1, 0)

        let
          selStartX = tf.displayStartX + glyphs[ns.startPos].minX -
                                         glyphs[tf.displayStartPos].x

          selEndX = tf.displayStartX + glyphs[ns.endPos].maxX -
                                       glyphs[tf.displayStartPos].x

          selWidth = selEndX - selStartX
          selYPad  = s.selectionPadVert

        dl.addRect(selStartX, y+selYPad, selWidth, h-selYPad*2,
                   cornerRadius=0, s.selectionColor)

      # Draw cursor
      let cursorX = getCursorXPos()

      dl.addTextCursor(cursorX, y + s.cursorPadVert, y + h - s.cursorPadVert,
                       s.cursorColor, s.cursorWidth)

    # Draw text, scrolled into view when editing
    let
      font        = g_nvgContext.findFont(s.text.fontFace)
      textX       = if editing: tf.displayStartX else: textBoxX
      textY       = y + h*s.text.vertAlignFactor
      displayText = if editing: text.runeSubStr(tf.displayStartPos) else: text

    dl.addText(textX, textY, displayText, font, s.text.fontSize,
               haLeft, vaMiddle, s.text.colors.forState(state))

    dl.popClip()

  if isHot(id):
    handleTooltip(id, tooltip)

  # TODO a bit hacky, why is it needed?
  if activate or tabActivate:
    ui.tooltipState.state = tsOff

  if not disabled:
    tab.prevItem = id

# }}}
# {{{ TextField templates

template rawTextField*(
  x, y, w, h: float,
  text:       var string,
  tooltip:    string = "",
  disabled:   bool = false,
  activate:   bool = false,
  constraint: Option[TextFieldConstraint] = TextFieldConstraint.none,
  style:      TextFieldStyle = DefaultRawTextFieldStyle
) =

  let i = instantiationInfo(fullPaths=true)
  let id = getNextId(i.filename, i.line)

  textField(id, x, y, w, h, text, tooltip, disabled, activate,
            drawWidget = false, constraint, style)


template textField*(
  x, y, w, h: float,
  text:       var string,
  tooltip:    string = "",
  disabled:   bool = false,
  activate:   bool = false,
  constraint: Option[TextFieldConstraint] = TextFieldConstraint.none,
  style:      TextFieldStyle = DefaultTextFieldStyle
) =

  let i = instantiationInfo(fullPaths=true)
  let id = getNextId(i.filename, i.line)

  textField(id, x, y, w, h, text, tooltip, disabled, activate,
            drawWidget = true, constraint, style)


template textField*(
  text:       var string,
  tooltip:    string = "",
  disabled:   bool = false,
  activate:   bool = false,
  constraint: Option[TextFieldConstraint] = TextFieldConstraint.none,
  style:      TextFieldStyle = DefaultTextFieldStyle
) =

  let i = instantiationInfo(fullPaths=true)
  let id = getNextId(i.filename, i.line)

  autoLayoutPre()

  textField(id,
            g_uiState.autoLayoutState.x, autoLayoutNextY(),
            autoLayoutNextItemWidth(), autoLayoutNextItemHeight(),
            text, tooltip, disabled, activate, drawWidget=true, constraint,
            style)

  autoLayoutPost()

# }}}

# }}}

# vim: et:ts=2:sw=2:fdm=marker
