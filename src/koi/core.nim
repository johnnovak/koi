# What all the widgets share: the UI state, input, layout, and drawing

import std/hashes
import std/json
import std/lenientops
import std/math
import std/options
import std/sequtils
import std/sets
import std/setutils
import std/strutils
import std/tables
import std/unicode

import nanovg

import koi/cursor
import koi/drawlist except Color   # clashes with NanoVG's
import koi/events
import koi/glad/gl
from koi/input/glfw as input import nil
import koi/rect
import koi/renderer/nanovg as renderer
import koi/ringbuffer
import koi/shapes
import koi/utils


# {{{ Types

type ItemId* = int64

# {{{ DrawLayer*

# In drawing order; later layers cover the earlier ones
type
  DrawLayer* = enum
    layerDefault,
    layerDialog,
    layerPopup,
    layerWidgetOverlay,
    layerTooltip,
    layerGlobalOverlay,
    layerWindowDecoration

# }}}

# {{{ ColorPickerState

type
  ColorPickerColorMode = enum
    ccmRGB, ccmHSV, ccmHex

  ColorPickerMouseMode = enum
    cmmNormal, cmmLMBDown, cmmDragWheel, cmmDragTriangle

  ColorPickerStateVars = object
    opened*:          bool
    colorMode*:       ColorPickerColorMode
    lastColorMode*:   ColorPickerColorMode
    mouseMode*:       ColorPickerMouseMode
    activeItem*:      ItemId
    h*, s*, v*:       float
    hexString*:       string
    lastHue*:         float
    colorCopyBuffer*: Option[Color]

# }}}
# {{{ DialogState

type
  DialogStateVars = object
    prevLayer*:                       DrawLayer
    widgetInsideDialogCapturedFocus*: bool

# }}}
# {{{ DropDownState

type
  DropDownState = enum
    dsClosed, dsOpenLMBPressed, dsOpen

  DropDownStateVars = ref object of RootObj
    state*:      DropDownState

    # Drop-down in open mode, 0 if no drop-down is open currently
    activeItem*: ItemId

    # The item list is displayed starting from the item with this index
    displayStartItem*: float

# }}}
# {{{ PopupState

type
  PopupState = enum
    psOpenLMBDown, psOpen

  PopupStateVars = object
    state*:     PopupState
    prevLayer*: DrawLayer
    closed*:    bool
    widgetInsidePopupCapturedFocus*: bool

# }}}
# {{{ RadioButtonState

type
  RadioButtonStateVars = object
    activeItem*: ItemId

# }}}
# {{{ SectionHeaderState

type
  SectionHeaderStateVars = object
    openSubHeaders*: bool

# }}}
# {{{ ScrollBarState

type
  ScrollBarState = enum
    sbsDefault,
    sbsDragNormal,
    sbsDragHidden,
    sbsTrackClickFirst,
    sbsTrackClickDelay,
    sbsTrackClickRepeat

  ScrollBarStateVars = object
    state*:    ScrollBarState

    # Set when the LMB is pressed inside the scroll bar's track but outside of
    # the knob:
    # -1 = LMB pressed on the left side of the knob
    #  1 = LMB pressed on the right side of the knob
    clickDir*: float

# }}}
# {{{ ScrollViewState

type
  ScrollViewStateVars = object
    # The scroll views we're currently inside of, the innermost one is the last
    activeItems*: seq[ItemId]

# }}}
# {{{ SliderState

type
  SliderState = enum
    ssDefault,
    ssDragHidden,
    ssEditValue,
    ssCancel

  SliderStateVars = object
    state*:        SliderState

    # Whether the cursor was moved before releasing the LMB in drag mode
    cursorMoved*:  bool
    cursorPosX*:   float
    cursorPosY*:   float

    valueText*:    string

    # Slider whose value is being edited, 0 if there isn't any
    editModeItem*: ItemId

    oldValue*:     float

# }}}
# {{{ TextAreaState
type
  TextSelection = object
    # Rune position of the start of the selection (inclusive),
    # -1 if nothing is selected
    startPos*: int

    # Rune position of the end of the selection (exclusive)
    endPos*:   Natural

type
  TextAreaState = enum
    tasDefault
    tasEditLMBPressed,
    tasEdit
    tasDragStart,
    tasDoubleClicked

  TextAreaStateVars = ref object of RootObj
    state*:           TextAreaState

    # The cursor is before the Rune with this index. If the cursor is at the end
    # of the text, the cursor pos equals the length of the text. From this
    # follows that the cursor position for an empty string is 0.
    cursorPos*:       Natural

    # Current text selection
    selection*:       TextSelection

    # Text area item in edit mode, 0 if no text area is being edited
    activeItem*:      ItemId

    # The text is displayed starting from the row with this index
    displayStartRow*: float

    # The original text is stored when going into edit mode so it can be
    # restored if the editing is cancelled
    originalText*:    string

    # Used by the move cursor to next/previous line actions
    lastCursorXPos*:  Option[float]

# }}}
# {{{ TextFieldState
type
  TextFieldState = enum
    tfsDefault,
    tfsEditLMBPressed,
    tfsEdit
    tfsDragStart,
    tfsDragDelay,
    tfsDragScroll,
    tfsDoubleClicked

  TextFieldStateVars = object
    state*:           TextFieldState

    # The cursor is before the Rune with this index. If the cursor is at the end
    # of the text, the cursor pos equals the length of the text. From this
    # follows that the cursor position for an empty string is 0.
    cursorPos*:       Natural

    # Current text selection
    selection*:       TextSelection

    # Text field item in edit mode, 0 if no text field is being edited
    activeItem*:      ItemId

    # The text is displayed starting from the Rune with this index
    displayStartPos*: Natural

    # The text will be drawn at thix X coordinate (can be smaller than the
    # starting X coordinate of the textbox)
    displayStartX*:   float

    # The original text is stored when going into edit mode so it can be
    # restored if the editing is cancelled
    originalText*:    string

# }}}
# {{{ TooltipState

type
  TooltipState = enum
    tsOff, tsShowDelay, tsShow, tsFadeOutDelay, tsFadeOut

  TooltipStateVars = object
    state*:       TooltipState
    lastState*:   TooltipState

    # Used for the various tooltip delays & timeouts
    t0*:          float
    text*:        string

    # Hot item from the last frame
    lastHotItem*: ItemId

# }}}

# {{{ WidgetState*

type WidgetState* = enum
  wsNormal, wsHover, wsDown,
  wsActive, wsActiveHover, wsActiveDown,
  wsDisabled, wsActiveDisabled

# }}}
# {{{ WidgetGrouping
type WidgetGrouping = enum
  wgNone, wgStart, wgMiddle, wgEnd

# }}}

# {{{ UIState

type
  UIState = object
    # General state
    # *************
    hasEvent*:        bool
    currEvent*:       Event
    eventHandled*:    bool

    # Frames left to render; this is decremented in endFrame()
    framesLeft*:      Natural

    # Scale factor
    scale*:           float

    # This is the draw layer all widgets will draw on
    # TODO bit hacky, it's needed only for drawing the CSD decoration on top
    # of everything
    currentLayer*:    DrawLayer

    # Window dimensions (in virtual pixels)
    winWidth*, winHeight*: float

    # Set if a widget has captured the focus (e.g., a textfield in edit mode)
    # so all other UI interactions (hovers, tooltips, etc.) should be disabled
    focusCaptured*:   bool

    tooltipState*:    TooltipStateVars

    # True if a dialog is currently open
    dialogOpen*:      bool

    # Reset to empty seq at the start of the frame
    drawOffsetStack*: seq[DrawOffset]

    # Hit checking clip rectangle (e.g., when inside a scrollview)
    # TODO should dialog and popup use this as well? or instead of
    # focuscaptured?
    hitClipRect*:     Rect
    oldHitClipRect*:  Rect

    # The hit clip rectangles of the outer views
    hitClipStack*:    seq[Rect]

    # Mouse state
    # -----------
    mx*, my*:         float

    # When widgetMouseDrag is true, only dx and dy are updated instead
    # of mx and my
    widgetMouseDrag*: bool
    dx*, dy*:    float

    # Mouse cursor position from the last frame
    lastMx*, lastMy*: float

    mbLeftDown*:      bool
    mbRightDown*:     bool
    mbMiddleDown*:    bool

    # Time and position of the last left mouse button down event (for
    # double-click detection)
    mbLeftDownT*:     float
    mbLeftDownX*:     float
    mbLeftDownY*:     float

    lastMbLeftDownT*: float
    lastMbLeftDownX*: float
    lastMbLeftDownY*: float

    cursorShape*:     CursorShape

    # Keyboard state
    # --------------
    keyStates*:      array[0..ord(Key.high), bool]

    # Active & hot items
    # ------------------
    hotItem*:        ItemId    # reset at the start of the frame to 0
    activeItem*:     ItemId

    # General purpose widget states
    # -----------------------------
    # For relative mouse movement calculations
    x0*, y0*:        float

    # For delays & timeouts
    t0*:             float

    # For keeping track of the cursor in hidden drag mode.
    # Dragging can be only active along the X or Y-axis, but not both:
    # - in horizontal drag mode: dragX >= 0, dragY  < 0
    # - in vertical drag mode:   dragX  < 0, dragY >= 0
    dragX*, dragY*:  float

    # Widget-specific states
    # **********************

    # Global widget states (per widget type)
    colorPickerState*:   ColorPickerStateVars
    dialogState*:        DialogStateVars
    popupState*:         PopupStateVars
    radioButtonState*:   RadioButtonStateVars
    scrollBarState*:     ScrollBarStateVars
    scrollViewState*:    ScrollViewStateVars
    sectionHeaderState*: SectionHeaderStateVars
    sliderState*:        SliderStateVars
    textFieldState*:     TextFieldStateVars

    # Per-instance data storage for widgets that require it (e.g., ScrollView)
    itemState*:          Table[ItemId, ref RootObj]

    # Auto-layout
    # ***********
    autoLayoutParams*:   AutoLayoutParams
    autoLayoutState*:    AutoLayoutStateVars

    # Tab-activation
    # **************
    tabActivationState*: TabActivationStateVars


  DrawOffset* = object
    # Origin offset, used for relative coordinate handling (e.g., in dialogs)
    ox*, oy*: float

  AutoLayoutParams* = object
    itemsPerRow*:       Natural
    rowWidth*:          float

    # Replace with table of 'itemsPerRow' number of column widths
    labelWidth*:        float

    sectionPad*:        float
    leftPad*:           float
    rightPad*:          float
    rowPad*:            float
    rowGroupPad*:       float
    defaultRowHeight*:  float
    defaultItemHeight*: float

  AutoLayoutStateVars = object
    rowWidth*:           float
    rowHeight*:          float
    x*, y*:              float
    currColIndex*:       Natural
    nextRowHeight*:      Option[float]
    nextItemWidth*:      float
    nextItemHeight*:     float
    firstRow*:           bool
    prevSection*:        bool
    groupBegin*:         bool

  TabActivationStateVars = object
    prevItem*:           ItemId
    itemToActivate*:     ItemId
    activateNext*:       bool
    activatePrev*:       bool

# }}}

# }}}

# {{{ Globals

var
  g_nvgContext: NVGContext
  g_uiState: UIState

let
  HighlightColor = rgb(1.0, 0.65, 0.0)

# }}}
# {{{ Configuration

# TODO these could become settable global parameters
const
  TooltipShowDelay       = 0.4
  TooltipFadeOutDelay    = 0.1
  TooltipFadeOutDuration = 0.4

  TextFieldScrollDelay   = 0.1

  ScrollBarFineDragDivisor         = 10.0
  ScrollBarUltraFineDragDivisor    = 100.0
  ScrollBarTrackClickRepeatDelay   = 0.3
  ScrollBarTrackClickRepeatTimeout = 0.05

  SliderFineDragDivisor      = 10.0
  SliderUltraFineDragDivisor = 100.0

  # TODO make it a font param for every widget
  TextVertAlignFactor = 0.55

  DoubleClickMaxDelay = 0.5
  DoubleClickMaxXOffs = 4.0
  DoubleClickMaxYOffs = 4.0

  WindowEdgePad = 10.0

# }}}

# {{{ Event helpers

# {{{ Test hooks
#
# Compiling with -d:koiTest replaces the real mouse and clock with scripted
# ones, so that UI scenes can be rendered repeatably. See tests/scenes.nim

when defined(koiTest):
  var
    # In window coordinates (unscaled)
    g_testMouseX: float
    g_testMouseY: float

    g_testTime: float

    # Keeps the user's clipboard intact
    g_testClipboard: string

proc currTime(): float =
  when defined(koiTest): g_testTime
  else:                  input.getTime()

proc currCursorPos(): tuple[x, y: float64] =
  when defined(koiTest): (g_testMouseX.float64, g_testMouseY.float64)
  else:                  input.cursorPos()

proc moveCursor(x, y: float64) =
  when defined(koiTest):
    g_testMouseX = x
    g_testMouseY = y
  else:
    input.setCursorPos(x, y)

# }}}

func hashId*(id: string): ItemId =
  let hash32 = hash(id).uint32
  # Make sure the IDs are always positive integers
  let h = int64(hash32) - int32.low + 1
  assert h > 0
  h

func mkIdString*(filename: string, line: int, id: string): string =
  result = filename & ":" & $line & ":" & id

var g_nextIdString: string

proc generateId*(filename: string, line: int, id: string = ""): ItemId =
  hashId(mkIdString(filename, line, id))

proc getNextId*(filename: string, line: int, id: string = ""): ItemId =
  if g_nextIdString == "":
    result = generateId(filename, line, id)
  else:
    result = hashId(g_nextIdString)
    g_nextIdString = ""

proc setNextId*(id: string) =
  g_nextIdString = id

proc setFramesLeft*(n: Natural = 5) =
  alias(ui, g_uiState)
  ui.framesLeft = n

proc mouseInside*(x, y, w, h: float): bool =
  alias(ui, g_uiState)
  ui.mx >= x and ui.mx <= x+w and
  ui.my >= y and ui.my <= y+h

proc isHot*(id: ItemId): bool =
  g_uiState.hotItem == id

proc setHot*(id: ItemId) =
  alias(ui, g_uiState)
  ui.hotItem = id

proc isActive*(id: ItemId): bool =
  g_uiState.activeItem == id

proc setActive*(id: ItemId) =
  g_uiState.activeItem = id

proc hasHotItem*(): bool =
  g_uiState.hotItem > 0

proc hasNoActiveItem*(): bool =
  g_uiState.activeItem == 0

proc hasActiveItem*(): bool =
  g_uiState.activeItem > 0

proc isDialogOpen*(): bool =
  g_uiState.dialogOpen

proc setHitClip*(x, y, w, h: float) =
  alias(ui, g_uiState)
  ui.hitClipRect = rect(x, y, w, h)

proc resetHitClip*() =
  alias(ui, g_uiState)
  ui.hitClipRect = rect(0, 0, ui.winWidth, ui.winHeight)

proc pushHitClip(x, y, w, h: float) =
  # Nested views can only be hit inside the outer view
  alias(ui, g_uiState)
  const Nothing = Rect(x: -1, y: -1, w: 0, h: 0)

  ui.hitClipStack.add(ui.hitClipRect)
  ui.hitClipRect = rect(x, y, w, h).intersect(ui.hitClipRect).get(Nothing)

proc popHitClip() =
  alias(ui, g_uiState)
  ui.hitClipRect = ui.hitClipStack.pop()


proc focusCaptured*(): bool = g_uiState.focusCaptured

proc setFocusCaptured*(c: bool) =
  g_uiState.focusCaptured = c

proc isHit*(x, y, w, h: float): bool =
  alias(ui, g_uiState)
  let r = rect(x, y, w, h).intersect(ui.hitClipRect)
  if r.isSome:
    let r = r.get
    result = not ui.focusCaptured and mouseInside(r.x, r.y, r.w, r.h)
  else:
    result = false

proc winWidth*():  float = g_uiState.winWidth
proc winHeight*(): float = g_uiState.winHeight

proc mx*(): float = g_uiState.mx
proc my*(): float = g_uiState.my

proc lastMx*(): float = g_uiState.lastMx
proc lastMy*(): float = g_uiState.lastMy


proc hasEvent*(): bool =
  alias(ui, g_uiState)
  not ui.focusCaptured and ui.hasEvent and (not ui.eventHandled)

proc currEvent*(): Event = g_uiState.currEvent

proc eventHandled*(): bool = g_uiState.eventHandled
proc setEventHandled*() = g_uiState.eventHandled = true

proc mbLeftDown*():   bool = g_uiState.mbLeftDown
proc mbRightDown*():  bool = g_uiState.mbRightDown
proc mbMiddleDown*(): bool = g_uiState.mbMiddleDown

proc isKeyDown*(key: Key): bool =
  if key == keyUnknown: false
  else: g_uiState.keyStates[ord(key)]

proc shiftDown*(): bool = isKeyDown(keyLeftShift)   or isKeyDown(keyRightShift)
proc altDown*():   bool = isKeyDown(keyLeftAlt)     or isKeyDown(keyRightAlt)
proc ctrlDown*():  bool = isKeyDown(keyLeftControl) or isKeyDown(keyRightControl)
proc superDown*(): bool = isKeyDown(keyLeftSuper)   or isKeyDown(keyRightSuper)

# }}}
# {{{ Drawing & widget utils

# {{{ currFramebufferSize()
when defined(koiTest):
  # Fixed so the tests don't depend on the display
  const TestPxRatio* = 2

proc currFramebufferSize(): tuple[w, h: int] =
  when defined(koiTest):
    let (w, h) = input.windowSize()
    (w * TestPxRatio, h * TestPxRatio)
  else:
    input.framebufferSize()

# }}}
# {{{ scaleAlpha()
func scaleAlpha(c: Color, factor: float): Color = c.withAlpha(c.a * factor)

# }}}
# {{{ getPxRatio*()
proc getPxRatio*(): float =
  let (winWidth, _) = input.windowSize()
  let (fbWidth, _)  = currFramebufferSize()

  result = fbWidth / (winWidth / g_uiState.scale)

# }}}
# {{{ snapToGrid*()
func snapToGrid*(x, y, w, h: float,
                 strokeWidth: float = 0.0): (float, float, float, float) =

  let s = (strokeWidth mod 2) * 0.5
  let
    x = round(x) - s
    y = round(y) - s
    w = round(w) + s*2
    h = round(h) + s*2

  result = (x, y, w, h)

# }}}
# {{{ fitRectWithinWindow*()
proc fitRectWithinWindow*(w, h: float, ax, ay, aw, ah: float,
                          align: HorizontalAlign): (float, float) =
  alias(ui, g_uiState)

  var x = case align
          of haLeft:   ax
          of haCenter: ax+aw*0.5 - w*0.5
          of haRight:  ax+aw - w

  var y = ay+ah
  let pad = WindowEdgePad

  if x+w > ui.winWidth  - pad: x = ax+aw - w
  if y+h > ui.winHeight - pad: y = ay-h

  if   x < pad: x = pad
  elif x+w > ui.winWidth - pad: x = ui.winWidth - pad - w

  if   y < pad: y = pad
  elif y+h > ui.winHeight - pad: y = ui.winHeight - pad - h

  result = (x, y)

# }}}

# {{{ setFont*()
proc setFont*(vg: NVGContext, size: float, name: string = "sans-bold",
              horizAlign: HorizontalAlign = haLeft,
              vertAlign: VerticalAlign = vaMiddle) =
  vg.fontFace(name)
  vg.fontSize(size)
  vg.textAlign(horizAlign, vertAlign)

# }}}
# {{{ textBreakLines*()
type
  TextRow* = object
    startPos*:       Natural
    startBytePos*:   Natural

    endPos*:         Natural
    endBytePos*:     Natural   # last byte of the last character

    nextRowPos*:     int
    nextRowBytePos*: int

    width*:          float
    # TODO
#    minX*:  cfloat
#    maxX*:  cfloat


const TextBreakRunes = @[
  # Breaking spaces
  "\u0020", # space
  "\u2000", # en quad
  "\u2001", # em quad
  "\u2002", # en space
  "\u2003", # em space
  "\u2004", # three-per-em space
  "\u2005", # four-per-em space
  "\u2006", # six-per-em space
  "\u2008", # punctuation space
  "\u2009", # thin space
  "\u200a", # hair space
  "\u205f", # medium mathematical space
  "\u3000", # ideographic space

  # Breaking hyphens
  "\u002d", # hyphen-minus
  "\u00ad", # soft hyphen (shy)
  "\u2010", # hyphen
  "\u2012", # figure dash
  "\u2013", # en dash
  "\u007c", # vertical line
].mapIt(it.runeAt(0))


# TODO support for start & end pos
proc textBreakLines*(text: string, maxWidth: float): seq[TextRow] =

  var glyphs {.noinit.}: array[1024, GlyphPosition]
  result = newSeq[TextRow]()

  if text == "":
    return @[TextRow(
      startPos:        0,
      startBytePos:    0,
      endPos:          0,
      endBytePos:      0,
      nextRowPos:     -1,
      nextRowBytePos: -1,
      width:           0
    )]

  let textLen = text.runeLen

  # These are read before the buffer is filled for the first time
  for i in [0, glyphs.high-1, glyphs.high]:
    glyphs[i] = GlyphPosition()

  # Not a proc, as that would move the buffer to the heap and clear it
  template fillGlyphsBuffer(textPos, textBytePos: Natural) =
    glyphs[0] = glyphs[^2]
    glyphs[1] = glyphs[^1]
    # TODO using maxX as the next start pos might not be entirely accurate
    # we should use the x pos of the next glyph
    let numGlyphs = g_nvgContext.textGlyphPositions(
      glyphs[1].maxX, 0, text, startPos = textBytePos,
      toOpenArray(glyphs, 2, glyphs.high)
    )

    # The end of the last rune is needed as well
    let endPos = 2 + numGlyphs
    if endPos <= glyphs.high:
      glyphs[endPos].x = glyphs[endPos-1].maxX

  const
    NewLine = "\n".runeAt(0)

  var
    prevRune: Rune

    textPos = 0       # current rune position
    textBytePos = 0   # byte offset of the current rune
    prevTextPos = 0
    prevTextBytePos = 0

    # glyphPos is ahead by 1 rune, so glyphs[glyphPos].x will give us the end
    # of the current rune
    glyphPos = 3

    rowStartPos, rowStartBytePos: Natural
    rowStartX = glyphs[0].x

    lastBreakPos = -1
    lastBreakBytePos = -1
    lastBreakPosStartX: float
    lastBreakPosPrev: Natural


  fillGlyphsBuffer(textPos, textBytePos)

  for rune in text.runes:
    if glyphPos >= glyphs.len:
      fillGlyphsBuffer(textPos, textBytePos)
      glyphPos = 2


    if rune == NewLine and prevRune != NewLine:
      discard

    else:
      if prevRune == NewLine:
        # we're at the rune after the endline
        let newLineEndX           = glyphs[glyphPos-1].x
        let runeBeforeNewLineEndX = glyphs[glyphPos-2].x

        let row = TextRow(
          startPos:       rowStartPos,
          startBytePos:   rowStartBytePos,
          endPos:         prevTextPos,
          endBytePos:     prevTextBytePos,
          nextRowPos:     textPos,
          nextRowBytePos: textBytePos,
          width:          runeBeforeNewLineEndX - rowStartX
        )
        result.add(row)

        rowStartPos = row.nextRowPos
        rowStartBytePos = row.nextRowBytePos
        rowStartX = newLineEndX
        lastBreakPos = -1
        lastBreakBytePos = -1

      else: # not a new line

        # are we at the start of a new word?
        if prevRune in TextBreakRunes and rune notin TextBreakRunes:
          lastBreakPos = textPos
          lastBreakBytePos = textBytePos

          lastBreakPosPrev = prevTextPos

          let prevRuneEndX = glyphs[glyphPos-1].x
          lastBreakPosStartX = prevRuneEndX

        let currRuneEndX = glyphs[glyphPos].x

        if currRuneEndX - rowStartX > maxWidth:
          # break line at the last found break position
          if lastBreakPos > 0:
            let row = TextRow(
              startPos:       rowStartPos,
              startBytePos:   rowStartBytePos,
              endPos:         lastBreakPosPrev,
              endBytePos:     lastBreakBytePos-1,
              nextRowPos:     lastBreakPos,
              nextRowBytePos: lastBreakBytePos,
              width:          lastBreakPosStartX - rowStartX
            )
            result.add(row)

            rowStartPos = row.nextRowPos
            rowStartBytePos = row.nextRowBytePos
            rowStartX = lastBreakPosStartX
            lastBreakPos = -1
            lastBreakBytePos = -1

          # no break position has been found (the line is basically a single
          # long word); a row always has at least one character, even if it
          # doesn't fit
          elif textPos > rowStartPos:
            let prevRuneEndX = glyphs[glyphPos-1].x
            let row = TextRow(
              startPos:       rowStartPos,
              startBytePos:   rowStartBytePos,
              endPos:         prevTextPos,
              endBytePos:     textBytePos-1,
              nextRowPos:     textPos,
              nextRowBytePos: textBytePos,
              width:          prevRuneEndX - rowStartX
            )
            result.add(row)

            rowStartPos = row.nextRowPos
            rowStartBytePos = row.nextRowBytePos
            rowStartX = prevRuneEndX
            lastBreakPos = -1
            lastBreakBytePos = -1

    # flush last row if we're processing the last rune
    if textPos == textLen-1:
      if rune == NewLine:
        let runeBeforeNewLineEndX = glyphs[glyphPos-1].x

        let lastEmptyRowStartPos = textLen
        let lastEmptyRowStartBytePos = textBytePos+1

        result.add(TextRow(
          startPos:       rowStartPos,
          startBytePos:   rowStartBytePos,
          endPos:         textPos,
          endBytePos:     textBytePos,
          nextRowPos:     lastEmptyRowStartPos,
          nextRowBytePos: lastEmptyRowStartBytePos,
          width:          runeBeforeNewLineEndX - rowStartX
        ))
        result.add(TextRow(
          startPos:       lastEmptyRowStartPos,
          startBytePos:   lastEmptyRowStartBytePos,
          endPos:         lastEmptyRowStartPos,
          endBytePos:     lastEmptyRowStartBytePos,
          nextRowPos:     -1,
          nextRowBytePos: -1,
          width:          0
        ))
      else:
        let currRuneEndX = glyphs[glyphPos].x
        result.add(TextRow(
          startPos:       rowStartPos,
          startBytePos:   rowStartBytePos,
          endPos:         textPos,
          endBytePos:     text.high,
          nextRowPos:     -1,
          nextRowBytePos: -1,
          width:          currRuneEndX - rowStartX
        ))

    prevRune = rune
    prevTextPos = textPos
    prevTextBytePos = textBytePos

    inc(textPos)
    inc(textBytePos, rune.size)
    inc(glyphPos)

# }}}

# {{{ pushDrawOffset*()
proc pushDrawOffset*(ds: DrawOffset) =
  g_uiState.drawOffsetStack.add(ds)

# }}}
# {{{ popDrawOffset*()
proc popDrawOffset*() =
  alias(ui, g_uiState)
  if ui.drawOffsetStack.len > 1:
    discard ui.drawOffsetStack.pop()

# }}}
# {{{ drawOffset*()
proc drawOffset*(): DrawOffset =
  g_uiState.drawOffsetStack[^1]

# }}}
# {{{ addDrawOffset*()
proc addDrawOffset*(x, y: float): (float, float) =
  let offs = drawOffset()
  result = (offs.ox + x, offs.oy + y)

# }}}

# {{{ toHex*()
func toHex*(c: Color): string =
  const RgbMax = 255
  (c.r * RgbMax).int.toHex(2) &
  (c.g * RgbMax).int.toHex(2) &
  (c.b * RgbMax).int.toHex(2)

# }}}
# {{{ colorFromHexStr*()
func colorFromHexStr*(s: string, default: Color = Color()): Color =
  # Accepts "FF8000" and "#FF8000"; returns `default` for anything else
  const RgbMax = 255

  let s = s.strip
  let h = if s.startsWith("#"): s.substr(1) else: s

  if h.len == 6 and h.allCharsInSet(HexDigits):
    let r = parseHexInt(h.substr(0, 1)) / RgbMax
    let g = parseHexInt(h.substr(2, 3)) / RgbMax
    let b = parseHexInt(h.substr(4, 5)) / RgbMax
    rgb(r, g, b)
  else:
    default

# }}}


# {{{ renderToImage*()
template renderToImage*(vg: NVGContext,
                        width, height: int, pxRatio: float,
                        imageFlags: set[ImageFlags],
                        body: untyped): Image =
  var fb = vg.nvgluCreateFramebuffer(width, height, imageFlags)

  let (fboWidth, fboHeight) = vg.imageSize(fb.image)

  nvgluBindFramebuffer(fb)

  glViewport(0, 0, fboWidth.GLsizei, fboHeight.GLsizei)
  glClear(GL_COLOR_BUFFER_BIT or GL_STENCIL_BUFFER_BIT)

  vg.beginFrame(width.float, height.float, pxRatio)
  body
  vg.endFrame()

  nvgluBindFramebuffer(nil)

  let image = fb.image
  fb.image = NoImage  # prevent deleting the image when deleting the FB
  nvgluDeleteFramebuffer(fb)
  image

# }}}

# {{{ clampToRange*()
func clampToRange*(value, startVal, endVal: float): float =
  if startVal <= endVal: value.clamp(startVal, endVal)
  else:                  value.clamp(endVal, startVal)

# }}}

# {{{ enumToSeq*()
proc enumToSeq*[E: enum](): seq[string] =
  result = newSeq[string]()
  for e in E.low..E.high:
    result.add($e)

# }}}

# }}}
# {{{ Draw layers

var
  # Filled by the widgets during the frame, drawn in `endFrame()`
  g_drawLayers: array[DrawLayer, DrawList]

# Adds custom drawing code to a layer; `body` only runs in `endFrame()`
template addDrawLayer*(layer: DrawLayer, vg, body: untyped) =
  g_drawLayers[layer].addCustom(proc () =
    let vg {.used.} = g_nvgContext
    body
  )

proc addTextRow(dl: var DrawList; x, y: float; text: string; row: TextRow;
                font: Font, fontSize: float,
                horizAlign: HorizontalAlign, vertAlign: VerticalAlign,
                color: Color) =

  # If the text ends with a newline, the last row is empty and starts after the
  # end of the text
  if row.startBytePos <= text.high:
    dl.addText(x, y, text.toOpenArray(row.startBytePos, row.endBytePos),
               font, fontSize, horizAlign, vertAlign, color)

proc addHorizLine(dl: var DrawList; x, y, w: float; color: Color) =
  # Draws a horizontal line that is aligned to the pixel grid
  let (x, y, w, _) = snapToGrid(x, y, w, 0, strokeWidth=1.0)
  dl.addLine(x-1, y, x-1+w, y, color, cap=lcSquare)

# Draw list of the current layer; widgets add their commands to this
template currDrawList(): var DrawList =
  g_drawLayers[g_uiState.currentLayer]

proc clearDrawLayers() =
  for dl in g_drawLayers.mitems:
    dl.clear()

proc drawDrawLayers(vg: NVGContext) =
  # Draw all layers on top of each other
  for dl in g_drawLayers:
    dl.draw(vg)

# TODO shouldn't expose this...
proc currentLayer*(): DrawLayer = g_uiState.currentLayer
proc setCurrentLayer*(l: DrawLayer) = g_uiState.currentLayer = l

# }}}
# {{{ Keyboard handling

const CharBufSize = 256
var
  g_charBuf: array[CharBufSize, Rune]
  g_charBufIdx: Natural

proc charCb(codePoint: Rune) =
  if g_charBufIdx <= g_charBuf.high:
    g_charBuf[g_charBufIdx] = codePoint
    inc(g_charBufIdx)


proc clearCharBuf() = g_charBufIdx = 0

proc charBufEmpty(): bool = g_charBufIdx == 0

proc consumeCharBuf(): string =
  for i in 0..<g_charBufIdx:
    result &= g_charBuf[i]
  clearCharBuf()


const EventBufSize = 64
var g_eventBuf = initRingBuffer[Event](EventBufSize)

proc clearEventBuf*() = g_eventBuf.clear()


# No key events will be generated for these keys
# TODO this could be made configurable
const ExcludedKeyEvents = @[
#  keyLeftShift,
#  keyLeftControl,
#  keyLeftAlt,
#  keyLeftSuper,
#  keyRightShift,
#  keyRightControl,
#  keyRightAlt,
#  keyRightSuper,
  keyCapsLock,
  keyScrollLock,
  keyNumLock
]

# {{{ keyCb()
proc keyCb(key: Key, action: KeyAction, mods: set[ModifierKey]) =

  alias(ui, g_uiState)

  let keyIdx = ord(key)
  if keyIdx >= 0 and keyIdx <= ui.keyStates.high:
    case action
    of kaDown, kaRepeat: ui.keyStates[keyIdx] = true
    of kaUp:             ui.keyStates[keyIdx] = false

  if key notin ExcludedKeyEvents:
    let event = Event(
      kind:   ekKey,
      key:    key,
      action: action,
      mods:   mods
    )
    discard g_eventBuf.write(event)

# }}}

# {{{ toClipboard*()
proc toClipboard*(s: string) =
  when defined(koiTest): g_testClipboard = s
  else:                  input.toClipboard(s)

# }}}
# {{{ fromClipboard*()
proc fromClipboard*(): string =
  # Returns an empty string if the clipboard has no text in it
  when defined(koiTest): g_testClipboard
  else:                  input.fromClipboard()

# }}}

# }}}
# {{{ Mouse handling

# {{{ mouseButtonCb()
proc mouseButtonCb(button: MouseButton, pressed: bool,
                   modKeys: set[ModifierKey]) =

  let (x, y) = currCursorPos()

  discard g_eventBuf.write(
    Event(
      kind:    ekMouseButton,
      button:  button,
      pressed: pressed,
      x:       x / g_uiState.scale,
      y:       y / g_uiState.scale,
      mods:    modKeys
    )
  )

# }}}
# {{{ scrollCb()
proc scrollCb(ox, oy: float64) =
  discard g_eventBuf.write(
    Event(
      kind: ekScroll,
      ox:   ox,
      oy:   oy
    )
  )

# }}}

# {{{ showCursor*()
proc showCursor*() =
  when not defined(koiTest): input.showCursor()

# }}}
# {{{ hideCursor*()
proc hideCursor*() =
  when not defined(koiTest): input.hideCursor()

# }}}
# {{{ disableCursor*()
proc disableCursor*() =
  when not defined(koiTest): input.disableCursor()

# }}}
# {{{ setCursorShape*()
proc setCursorShape*(cs: CursorShape) =
  g_uiState.cursorShape = cs

# }}}
# {{{ setCursorPosX*()
proc setCursorPosX*(x: float) =
  let (_, currY) = currCursorPos()
  moveCursor(x * g_uiState.scale, currY)

# }}}
# {{{ setCursorPosY*()
proc setCursorPosY*(y: float) =
  let (currX, _) = currCursorPos()
  moveCursor(currX, y * g_uiState.scale)

# }}}
# {{{ isDoubleClick*()
proc isDoubleClick*(): bool =
  alias(ui, g_uiState)

  ui.mbLeftDown and
  currTime() - ui.lastMbLeftDownT <= DoubleClickMaxDelay and
  abs(ui.lastMbLeftDownX - ui.mx) <= DoubleClickMaxXOffs and
  abs(ui.lastMbLeftDownY - ui.my) <= DoubleClickMaxYOffs

# }}}

# }}}
# {{{ Layout handling

const DefaultAutoLayoutParams* = AutoLayoutParams(
  itemsPerRow:       2,
  rowWidth:          320.0,
  labelWidth:        175.0,
  sectionPad:        12.0,
  leftPad:           13.0,
  rightPad:          4.0,
  rowPad:            5.0,
  rowGroupPad:       16.0,
  defaultRowHeight:  21.0,
  defaultItemHeight: 21.0
)

# {{{ initAutoLayout*()
proc initAutoLayout*(params: AutoLayoutParams) =
  alias(ui, g_uiState)
  alias(a,  ui.autoLayoutState)

  ui.autoLayoutParams = params

  a = AutoLayoutStateVars.default

  a.rowWidth       = params.rowWidth
  a.nextItemWidth  = params.labelWidth
  a.nextItemHeight = params.defaultItemHeight
  a.firstRow       = true

# }}}
# {{{ nextRowHeight*()
proc nextRowHeight*(h: float) =
  alias(ui, g_uiState)
  ui.autoLayoutState.nextRowHeight = h.some

# }}}
# {{{ nextItemWidth*()
proc nextItemWidth*(w: float) =
  alias(ui, g_uiState)
  ui.autoLayoutState.nextItemWidth = w

# }}}
# {{{ nextItemHeight*()
proc nextItemHeight*(h: float) =
  alias(ui, g_uiState)
  ui.autoLayoutState.nextItemHeight = h

# }}}

# {{{ autoLayoutPre*()
proc autoLayoutPre*(section: bool = false) =
  alias(ui, g_uiState)
  alias(a,  ui.autoLayoutState)
  alias(ap, ui.autoLayoutParams)

  let firstColumn = (a.currColIndex == 0)

  if firstColumn:
    a.rowHeight = if a.nextRowHeight.isSome: a.nextRowHeight.get
                  else: ap.defaultRowHeight

    a.nextRowHeight = float.none
    a.x             = ap.leftPad

  if not a.firstRow:
    if section:
      if a.prevSection:
        a.y -= ap.sectionPad
    else:
      if firstColumn and not a.prevSection:
        a.y -= ap.sectionPad
        a.y += (if a.groupBegin: ap.rowGroupPad else: ap.rowPad)

# }}}
# {{{ autoLayoutPost*()
proc autoLayoutPost*(section: bool = false) =
  alias(ui, g_uiState)
  alias(a,  ui.autoLayoutState)
  alias(ap, ui.autoLayoutParams)

  let lastColumn = (a.currColIndex == ap.itemsPerRow-1)

  if lastColumn or section:
    # Progress to next row
    a.currColIndex   = 0
    a.nextItemWidth  = ap.labelWidth
    a.nextItemHeight = ap.defaultItemHeight

    a.y += a.rowHeight
    a.y += ap.sectionPad
    a.prevSection = section
    a.firstRow    = false

  else:
    # Progress to next column
    inc(a.currColIndex)

    a.x += a.nextItemWidth
    a.nextItemWidth  = a.rowWidth - a.x - ap.rightPad
    a.nextItemHeight = ap.defaultItemHeight

  a.groupBegin = false

# }}}
# {{{ autoLayoutFinal()
proc autoLayoutFinal() =
  alias(ui, g_uiState)
  alias(a, ui.autoLayoutState)

  if a.prevSection:
    a.y -= ui.autoLayoutParams.sectionPad

# }}}
# {{{ autoLayoutNextItemWidth*()
proc autoLayoutNextItemWidth*(): float =
  alias(a, g_uiState.autoLayoutState)
  a.nextItemWidth

# }}}
# {{{ autoLayoutNextItemHeight*()
proc autoLayoutNextItemHeight*(): float =
  alias(a, g_uiState.autoLayoutState)
  a.nextItemHeight.clamp(0, a.rowHeight)

# }}}
# {{{ autoLayoutNextX*()
proc autoLayoutNextX*(): float =
  alias(ui, g_uiState)
  ui.autoLayoutState.x

# }}}
# {{{ autoLayoutNextY*()
proc autoLayoutNextY*(): float =
  alias(a, g_uiState.autoLayoutState)

  result = a.y
  let dy = a.rowHeight - autoLayoutNextItemHeight()
  if dy > 0:
    result += round(dy*0.5)

# }}}

# {{{ beginGroup*()
proc beginGroup*() =
  g_uiState.autoLayoutState.groupBegin = true

# }}}
# {{{ endGroup*()
proc endGroup*() =
  discard

# }}}
# {{{ group*()
template group*(body: untyped) =
  beginGroup()
  body
  endGroup()

# }}}

# {{{ nextLayoutColumn*()
proc nextLayoutColumn*() =
  autoLayoutPre()
  autoLayoutPost()

# }}}

# }}}

# vim: et:ts=2:sw=2:fdm=marker
