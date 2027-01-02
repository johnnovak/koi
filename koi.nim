import std/hashes
import std/json
import std/lenientops
import std/math
import std/options
import std/sequtils
import std/sets
import std/setutils
import std/strformat
import std/strutils
import std/tables
import std/unicode

import glfw
import nanovg

import koi/deps/with
import koi/drawlist except Color   # clashes with NanoVG's
import koi/glad/gl
import koi/rect
import koi/renderer/nanovg as renderer
import koi/ringbuffer
import koi/shapes
import koi/utils

export CursorShape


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
    opened:          bool
    colorMode:       ColorPickerColorMode
    lastColorMode:   ColorPickerColorMode
    mouseMode:       ColorPickerMouseMode
    activeItem:      ItemId
    h, s, v:         float
    hexString:       string
    lastHue:         float
    colorCopyBuffer: Option[Color]

# }}}
# {{{ DialogState

type
  DialogStateVars = object
    prevLayer:                       DrawLayer
    widgetInsideDialogCapturedFocus: bool

# }}}
# {{{ DropDownState

type
  DropDownState = enum
    dsClosed, dsOpenLMBPressed, dsOpen

  DropDownStateVars = ref object of RootObj
    state:      DropDownState

    # Drop-down in open mode, 0 if no drop-down is open currently
    activeItem: ItemId

    # The item list is displayed starting from the item with this index
    displayStartItem: float

# }}}
# {{{ PopupState

type
  PopupState = enum
    psOpenLMBDown, psOpen

  PopupStateVars = object
    state:     PopupState
    prevLayer: DrawLayer
    closed:    bool
    widgetInsidePopupCapturedFocus: bool

# }}}
# {{{ RadioButtonState

type
  RadioButtonStateVars = object
    activeItem: ItemId

# }}}
# {{{ SectionHeaderState

type
  SectionHeaderStateVars = object
    openSubHeaders: bool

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
    state:    ScrollBarState

    # Set when the LMB is pressed inside the scroll bar's track but outside of
    # the knob:
    # -1 = LMB pressed on the left side of the knob
    #  1 = LMB pressed on the right side of the knob
    clickDir: float

# }}}
# {{{ ScrollViewState

type
  ScrollViewStateVars = object
    # The scroll views we're currently inside of, the innermost one is the last
    activeItems: seq[ItemId]

# }}}
# {{{ SliderState

type
  SliderState = enum
    ssDefault,
    ssDragHidden,
    ssEditValue,
    ssCancel

  SliderStateVars = object
    state:        SliderState

    # Whether the cursor was moved before releasing the LMB in drag mode
    cursorMoved:  bool
    cursorPosX:   float
    cursorPosY:   float

    valueText:    string

    # Slider whose value is being edited, 0 if there isn't any
    editModeItem: ItemId

    oldValue:     float

# }}}
# {{{ TextAreaState
type
  TextSelection = object
    # Rune position of the start of the selection (inclusive),
    # -1 if nothing is selected
    startPos: int

    # Rune position of the end of the selection (exclusive)
    endPos:   Natural

type
  TextAreaState = enum
    tasDefault
    tasEditLMBPressed,
    tasEdit
    tasDragStart,
    tasDoubleClicked

  TextAreaStateVars = ref object of RootObj
    state:           TextAreaState

    # The cursor is before the Rune with this index. If the cursor is at the end
    # of the text, the cursor pos equals the length of the text. From this
    # follows that the cursor position for an empty string is 0.
    cursorPos:       Natural

    # Current text selection
    selection:       TextSelection

    # Text area item in edit mode, 0 if no text area is being edited
    activeItem:      ItemId

    # The text is displayed starting from the row with this index
    displayStartRow: float

    # The original text is stored when going into edit mode so it can be
    # restored if the editing is cancelled
    originalText:    string

    # Used by the move cursor to next/previous line actions
    lastCursorXPos:  Option[float]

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
    state:           TextFieldState

    # The cursor is before the Rune with this index. If the cursor is at the end
    # of the text, the cursor pos equals the length of the text. From this
    # follows that the cursor position for an empty string is 0.
    cursorPos:       Natural

    # Current text selection
    selection:       TextSelection

    # Text field item in edit mode, 0 if no text field is being edited
    activeItem:      ItemId

    # The text is displayed starting from the Rune with this index
    displayStartPos: Natural

    # The text will be drawn at thix X coordinate (can be smaller than the
    # starting X coordinate of the textbox)
    displayStartX:   float

    # The original text is stored when going into edit mode so it can be
    # restored if the editing is cancelled
    originalText:    string

# }}}
# {{{ TooltipState

type
  TooltipState = enum
    tsOff, tsShowDelay, tsShow, tsFadeOutDelay, tsFadeOut

  TooltipStateVars = object
    state:       TooltipState
    lastState:   TooltipState

    # Used for the various tooltip delays & timeouts
    t0:          float
    text:        string

    # Hot item from the last frame
    lastHotItem: ItemId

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
  EventKind* = enum
    ekKey, ekMouseButton, ekScroll

  Event* = object
    case kind*: EventKind
    of ekKey:
      key*:     Key
      action*:  KeyAction

    of ekMouseButton:
      button*:  MouseButton
      pressed*: bool
      x*, y*:   float64

    of ekScroll:
      ox*, oy*: float64

    mods*:      set[ModifierKey]

  UIState = object
    # General state
    # *************
    hasEvent:        bool
    currEvent:       Event
    eventHandled:    bool

    # Frames left to render; this is decremented in endFrame()
    framesLeft:      Natural

    # Scale factor
    scale:           float

    # This is the draw layer all widgets will draw on
    # TODO bit hacky, it's needed only for drawing the CSD decoration on top
    # of everything
    currentLayer:    DrawLayer

    # Window dimensions (in virtual pixels)
    winWidth, winHeight: float

    # Set if a widget has captured the focus (e.g., a textfield in edit mode)
    # so all other UI interactions (hovers, tooltips, etc.) should be disabled
    focusCaptured:   bool

    tooltipState:    TooltipStateVars

    # True if a dialog is currently open
    dialogOpen:      bool

    # Reset to empty seq at the start of the frame
    drawOffsetStack: seq[DrawOffset]

    # Hit checking clip rectangle (e.g., when inside a scrollview)
    # TODO should dialog and popup use this as well? or instead of
    # focuscaptured?
    hitClipRect:     Rect
    oldHitClipRect:  Rect

    # The hit clip rectangles of the outer views
    hitClipStack:    seq[Rect]

    # Mouse state
    # -----------
    mx, my:          float

    # When widgetMouseDrag is true, only dx and dy are updated instead
    # of mx and my
    widgetMouseDrag: bool
    dx, dy:    float

    # Mouse cursor position from the last frame
    lastMx, lastMy:  float

    mbLeftDown:      bool
    mbRightDown:     bool
    mbMiddleDown:    bool

    # Time and position of the last left mouse button down event (for
    # double-click detection)
    mbLeftDownT:     float
    mbLeftDownX:     float
    mbLeftDownY:     float

    lastMbLeftDownT: float
    lastMbLeftDownX: float
    lastMbLeftDownY: float

    cursorShape:     CursorShape

    # Keyboard state
    # --------------
    keyStates:      array[0..ord(Key.high), bool]

    # Active & hot items
    # ------------------
    hotItem:        ItemId    # reset at the start of the frame to 0
    activeItem:     ItemId

    # General purpose widget states
    # -----------------------------
    # For relative mouse movement calculations
    x0, y0:         float

    # For delays & timeouts
    t0:             float

    # For keeping track of the cursor in hidden drag mode.
    # Dragging can be only active along the X or Y-axis, but not both:
    # - in horizontal drag mode: dragX >= 0, dragY  < 0
    # - in vertical drag mode:   dragX  < 0, dragY >= 0
    dragX, dragY:   float

    # Widget-specific states
    # **********************

    # Global widget states (per widget type)
    colorPickerState:   ColorPickerStateVars
    dialogState:        DialogStateVars
    popupState:         PopupStateVars
    radioButtonState:   RadioButtonStateVars
    scrollBarState:     ScrollBarStateVars
    scrollViewState:    ScrollViewStateVars
    sectionHeaderState: SectionHeaderStateVars
    sliderState:        SliderStateVars
    textFieldState:     TextFieldStateVars

    # Per-instance data storage for widgets that require it (e.g., ScrollView)
    itemState:          Table[ItemId, ref RootObj]

    # Auto-layout
    # ***********
    autoLayoutParams:   AutoLayoutParams
    autoLayoutState:    AutoLayoutStateVars

    # Tab-activation
    # **************
    tabActivationState: TabActivationStateVars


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
    rowWidth:           float
    rowHeight:          float
    x, y:               float
    currColIndex:       Natural
    nextRowHeight:      Option[float]
    nextItemWidth:      float
    nextItemHeight:     float
    firstRow:           bool
    prevSection:        bool
    groupBegin:         bool

  TabActivationStateVars = object
    prevItem:           ItemId
    itemToActivate:     ItemId
    activateNext:       bool
    activatePrev:       bool

# }}}

# }}}
# {{{ Globals

var
  g_nvgContext: NVGContext
  g_uiState: UIState

  g_cursorArrow:       Cursor
  g_cursorIBeam:       Cursor
  g_cursorCrosshair:   Cursor
  g_cursorHand:        Cursor
  g_cursorResizeEW:    Cursor
  g_cursorResizeNS:    Cursor
  g_cursorResizeNWSE:  Cursor
  g_cursorResizeNESW:  Cursor
  g_cursorResizeAll:   Cursor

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
  else:                  getTime()

proc currCursorPos(win: Window): tuple[x, y: float64] =
  when defined(koiTest): (g_testMouseX.float64, g_testMouseY.float64)
  else:                  win.cursorPos()

proc moveCursor(win: Window, x, y: float64) =
  when defined(koiTest):
    g_testMouseX = x
    g_testMouseY = y
  else:
    win.cursorPos = (x, y)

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

proc currFramebufferSize(win: Window): tuple[w, h: int32] =
  when defined(koiTest):
    let (w, h) = win.size
    (w * TestPxRatio, h * TestPxRatio)
  else:
    win.framebufferSize

# }}}
# {{{ scaleAlpha()
func scaleAlpha(c: Color, factor: float): Color = c.withAlpha(c.a * factor)

# }}}
# {{{ getPxRatio*()
proc getPxRatio*(): float =
  let win = glfw.currentContext()
  let (winWidth, _) = win.size
  let (fbWidth, _) = currFramebufferSize(win)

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

type KeyShortcut* = object
  key*:    Key
  mods*:   set[ModifierKey]

# {{{ mkKeyShortcut*()
func mkKeyShortcut*(k: Key, m: set[ModifierKey] = {}): KeyShortcut {.inline.} =
  # always ignore caps lock state
  var m = m - {mkCapsLock}

  # ignore numlock state mod non-keypad shortcuts
  if not (k >= keyKp0 and k <= keyKpDecimal):
    m =  m - {mkNumLock}

  KeyShortcut(key: k, mods: m)

# }}}

# {{{ Shortcuts

type TextEditShortcuts = enum
  tesCursorOneCharLeft,
  tesCursorOneCharRight,
  tesCursorToPreviousWord,
  tesCursorToNextWord,
  tesCursorToLineStart,
  tesCursorToLineEnd,
  tesCursorToDocumentStart,
  tesCursorToDocumentEnd,
  tesCursorToPreviousLine,
  tesCursorToNextLine,
  tesCursorPageUp,
  tesCursorPageDown,

  tesSelectionAll,
  tesSelectionOneCharLeft,
  tesSelectionOneCharRight,
  tesSelectionToPreviousWord,
  tesSelectionToNextWord,
  tesSelectionToLineStart,
  tesSelectionToLineEnd,
  tesSelectionToDocumentStart,
  tesSelectionToDocumentEnd,
  tesSelectionToPreviousLine,
  tesSelectionToNextLine,
  tesSelectionPageUp,
  tesSelectionPageDown,

  tesDeleteOneCharLeft,
  tesDeleteOneCharRight,
  tesDeleteWordToRight,
  tesDeleteWordToLeft,
  tesDeleteToLineStart,
  tesDeleteToLineEnd,

  tesCutText,
  tesCopyText,
  tesPasteText,

  tesInsertNewline,

  tesPrevTextField,
  tesNextTextField,

  tesAccept,
  tesCancel

# }}}
# {{{ Shortcut definitions - Windows/Linux

let g_textFieldEditShortcuts_WinLinux = {

  # Cursor movement
  tesCursorOneCharLeft:     @[mkKeyShortcut(keyLeft),
                              mkKeyShortcut(keyKp4,       {})],

  tesCursorOneCharRight:    @[mkKeyShortcut(keyRight,     {}),
                              mkKeyShortcut(keyKp6,       {})],

  tesCursorToPreviousWord:  @[mkKeyShortcut(keyLeft,      {mkCtrl}),
                              mkKeyShortcut(keyKp4,       {mkCtrl}),
                              mkKeyShortcut(keySlash,     {mkCtrl})],

  tesCursorToNextWord:      @[mkKeyShortcut(keyRight,     {mkCtrl}),
                              mkKeyShortcut(keyKp6,       {mkCtrl})],

  tesCursorToLineStart:     @[mkKeyShortcut(keyHome,      {}),
                              mkKeyShortcut(keyKp7,       {})],

  tesCursorToLineEnd:       @[mkKeyShortcut(keyEnd,       {}),
                              mkKeyShortcut(keyKp1,       {})],

  tesCursorToDocumentStart: @[mkKeyShortcut(keyHome,      {mkCtrl}),
                              mkKeyShortcut(keyKp7,       {mkCtrl})],

  tesCursorToDocumentEnd:   @[mkKeyShortcut(keyEnd,       {mkCtrl}),
                              mkKeyShortcut(keyKp1,       {mkCtrl})],

  tesCursorToPreviousLine:  @[mkKeyShortcut(keyUp,        {}),
                              mkKeyShortcut(keyKp8,       {})],

  tesCursorToNextLine:      @[mkKeyShortcut(keyDown,      {}),
                              mkKeyShortcut(keyKp2,       {})],

  tesCursorPageUp:          @[mkKeyShortcut(keyPageUp,    {}),
                              mkKeyShortcut(keyKp9,       {})],

  tesCursorPageDown:        @[mkKeyShortcut(keyPageDown,  {}),
                              mkKeyShortcut(keyKp3,       {})],

  # Selection
  tesSelectionAll:          @[mkKeyShortcut(keyA,         {mkCtrl})],

  tesSelectionOneCharLeft:  @[mkKeyShortcut(keyLeft,      {mkShift}),
                              mkKeyShortcut(keyKp4,       {mkShift})],

  tesSelectionOneCharRight: @[mkKeyShortcut(keyRight,     {mkShift}),
                              mkKeyShortcut(keyKp6,       {mkShift})],

  tesSelectionToPreviousWord: @[mkKeyShortcut(keyLeft,    {mkCtrl, mkShift}),
                                mkKeyShortcut(keyKp4,     {mkCtrl, mkShift})],

  tesSelectionToNextWord:   @[mkKeyShortcut(keyRight,     {mkCtrl, mkShift}),
                              mkKeyShortcut(keyKp6,       {mkCtrl, mkShift})],

  tesSelectionToLineStart:  @[mkKeyShortcut(keyHome,      {mkShift}),
                              mkKeyShortcut(keyKp7,       {mkShift})],

  tesSelectionToLineEnd:    @[mkKeyShortcut(keyEnd,       {mkShift}),
                              mkKeyShortcut(keyKp1,       {mkShift})],

  tesSelectionToDocumentStart:  @[mkKeyShortcut(keyHome,  {mkCtrl, mkShift}),
                                  mkKeyShortcut(keyKp7,   {mkCtrl, mkShift})],

  tesSelectionToDocumentEnd:  @[mkKeyShortcut(keyEnd,     {mkCtrl, mkShift}),
                                mkKeyShortcut(keyKp1,     {mkCtrl, mkShift})],

  tesSelectionToPreviousLine: @[mkKeyShortcut(keyUp,      {mkShift}),
                                mkKeyShortcut(keyKp8,     {mkShift})],

  tesSelectionToNextLine:   @[mkKeyShortcut(keyDown,      {mkShift}),
                               mkKeyShortcut(keyKp2,      {mkShift})],

  tesSelectionPageUp:       @[mkKeyShortcut(keyPageUp,    {mkShift}),
                              mkKeyShortcut(keyKp9,       {mkShift})],

  tesSelectionPageDown:     @[mkKeyShortcut(keyPageDown,  {mkShift}),
                              mkKeyShortcut(keyKp3,       {mkShift})],

  # Delete
  tesDeleteOneCharLeft:     @[mkKeyShortcut(keyBackspace, {})],

  tesDeleteOneCharRight:    @[mkKeyShortcut(keyDelete,    {}),
                              mkKeyShortcut(keyKpDecimal, {})],

  tesDeleteWordToLeft:      @[mkKeyShortcut(keyBackspace, {mkCtrl})],

  tesDeleteWordToRight:     @[mkKeyShortcut(keyDelete,    {mkCtrl}),
                              mkKeyShortcut(keyKpDecimal, {mkCtrl})],

  tesDeleteToLineStart:     @[mkKeyShortcut(keyBackspace, {mkCtrl, mkShift})],

  tesDeleteToLineEnd:       @[mkKeyShortcut(keyDelete,    {mkCtrl, mkShift}),
                              mkKeyShortcut(keyKpDecimal, {mkCtrl, mkShift})],

  # Clipboard
  tesCutText:                 @[mkKeyShortcut(keyX,       {mkCtrl})],
  tesCopyText:                @[mkKeyShortcut(keyC,       {mkCtrl})],
  tesPasteText:               @[mkKeyShortcut(keyV,       {mkCtrl})],

  # General
  tesInsertNewline:           @[mkKeyShortcut(keyEnter,   {mkShift}),
                                mkKeyShortcut(keyKpEnter, {mkShift})],

  tesPrevTextField:           @[mkKeyShortcut(keyTab,     {mkShift})],
  tesNextTextField:           @[mkKeyShortcut(keyTab,     {})],

  tesAccept:                  @[mkKeyShortcut(keyEnter,   {}),
                                mkKeyShortcut(keyKpEnter, {})],

  tesCancel:              @[mkKeyShortcut(keyEscape,      {}),
                            # vim-mode addition
                            mkKeyShortcut(keyLeftBracket, {mkCtrl})]
}.toTable

# }}}
# {{{ Shortcut definitions - Mac
let g_textFieldEditShortcuts_Mac = {

  # Cursor movement
  tesCursorOneCharLeft:     @[mkKeyShortcut(keyLeft,      {}),
                              mkKeyShortcut(keyKp4,       {}),
                              mkKeyShortcut(keyB,         {mkCtrl})],

  tesCursorOneCharRight:    @[mkKeyShortcut(keyRight,     {}),
                              mkKeyShortcut(keyKp6,       {}),
                              mkKeyShortcut(keyF,         {mkCtrl})],

  # Option with the keypad types digits
  tesCursorToPreviousWord:  @[mkKeyShortcut(keyLeft,      {mkAlt})],

  tesCursorToNextWord:      @[mkKeyShortcut(keyRight,     {mkAlt})],

  tesCursorToLineStart:     @[mkKeyShortcut(keyLeft,      {mkSuper}),
                              mkKeyShortcut(keyKp4,       {mkSuper}),
                              mkKeyShortcut(keyA,         {mkCtrl})],

  tesCursorToLineEnd:       @[mkKeyShortcut(keyRight,     {mkSuper}),
                              mkKeyShortcut(keyKp6,       {mkSuper}),
                              mkKeyShortcut(keyE,         {mkCtrl})],

  # Home and End go to the start and end of the whole text on macOS
  tesCursorToDocumentStart: @[mkKeyShortcut(keyUp,        {mkSuper}),
                              mkKeyShortcut(keyKp8,       {mkSuper}),
                              mkKeyShortcut(keyHome,      {})],

  tesCursorToDocumentEnd:   @[mkKeyShortcut(keyDown,      {mkSuper}),
                              mkKeyShortcut(keyKp2,       {mkSuper}),
                              mkKeyShortcut(keyEnd,       {})],

  tesCursorToPreviousLine:  @[mkKeyShortcut(keyUp,        {}),
                              mkKeyShortcut(keyKp8,       {}),
                              mkKeyShortcut(keyP,         {mkCtrl})],

  tesCursorToNextLine:      @[mkKeyShortcut(keyDown,      {}),
                              mkKeyShortcut(keyKp2,       {}),
                              mkKeyShortcut(keyN,         {mkCtrl})],

  # These two are slight alterations of the standard macOS behaviour (the
  # standard is to just scroll the content but leave the cursor in the same
  # spot on the screen).
  tesCursorPageUp:          @[mkKeyShortcut(keyPageUp,    {}),
                              mkKeyShortcut(keyKp9,       {})],

  tesCursorPageDown:        @[mkKeyShortcut(keyPageDown,  {}),
                              mkKeyShortcut(keyKp3,       {})],

  # Selection
  tesSelectionAll:          @[mkKeyShortcut(keyA,         {mkSuper})],

  tesSelectionOneCharLeft:  @[mkKeyShortcut(keyLeft,      {mkShift}),
                                mkKeyShortcut(keyKp4,     {mkShift})],

  tesSelectionOneCharRight: @[mkKeyShortcut(keyRight,     {mkShift}),
                                mkKeyShortcut(keyKp6,     {mkShift})],

  tesSelectionToPreviousWord: @[mkKeyShortcut(keyLeft,    {mkAlt,   mkShift}),
                                mkKeyShortcut(keyKp4,     {mkAlt,   mkShift})],

  tesSelectionToNextWord:   @[mkKeyShortcut(keyRight,     {mkAlt,   mkShift}),
                                mkKeyShortcut(keyKp6,     {mkAlt,   mkShift})],

  tesSelectionToLineStart:  @[mkKeyShortcut(keyLeft,      {mkSuper, mkShift}),
                              mkKeyShortcut(keyKp4,       {mkSuper, mkShift}),
                              mkKeyShortcut(keyA,         {mkCtrl,  mkShift})],

  tesSelectionToLineEnd:    @[mkKeyShortcut(keyRight,     {mkSuper, mkShift}),
                              mkKeyShortcut(keyKp6,       {mkSuper, mkShift}),
                              mkKeyShortcut(keyE,         {mkCtrl,  mkShift})],

  tesSelectionToDocumentStart: @[mkKeyShortcut(keyUp,     {mkSuper, mkShift}),
                                 mkKeyShortcut(keyKp8,    {mkSuper, mkShift}),
                                 mkKeyShortcut(keyHome,   {mkShift})],

  tesSelectionToDocumentEnd: @[mkKeyShortcut(keyDown,     {mkSuper, mkShift}),
                               mkKeyShortcut(keyKp2,      {mkSuper, mkShift}),
                               mkKeyShortcut(keyEnd,      {mkShift})],

  tesSelectionToPreviousLine: @[mkKeyShortcut(keyUp,      {mkShift}),
                                mkKeyShortcut(keyKp8,     {mkShift}),
                                mkKeyShortcut(keyP,       {mkCtrl, mkShift})],

  tesSelectionToNextLine:   @[mkKeyShortcut(keyDown,      {mkShift}),
                              mkKeyShortcut(keyKp2,       {mkShift}),
                              mkKeyShortcut(keyN,         {mkCtrl, mkShift})],

  # These two are additions to the standard macOS text editing behaviour.
  tesSelectionPageUp:       @[mkKeyShortcut(keyPageUp,    {mkShift}),
                                mkKeyShortcut(keyKp9,     {mkShift})],

  tesSelectionPageDown:     @[mkKeyShortcut(keyPageDown,  {mkShift}),
                              mkKeyShortcut(keyKp3,       {mkShift})],

  # Delete
  tesDeleteOneCharLeft:   @[mkKeyShortcut(keyBackspace,   {}),
                            mkKeyShortcut(keyH,           {mkCtrl})],

  tesDeleteOneCharRight:  @[mkKeyShortcut(keyDelete,      {}),
                            mkKeyShortcut(keyD,           {mkCtrl})],

  tesDeleteWordToLeft:    @[mkKeyShortcut(keyBackspace,   {mkAlt})],
  tesDeleteWordToRight:   @[mkKeyShortcut(keyDelete,      {mkAlt})],

  tesDeleteToLineStart:   @[mkKeyShortcut(keyBackspace,   {mkSuper})],

  tesDeleteToLineEnd:     @[mkKeyShortcut(keyDelete,      {mkSuper}),
                            mkKeyShortcut(keyK,           {mkCtrl})],

  # Clipboard
  tesCutText:             @[mkKeyShortcut(keyX,           {mkSuper})],
  tesCopyText:            @[mkKeyShortcut(keyC,           {mkSuper})],
  tesPasteText:           @[mkKeyShortcut(keyV,           {mkSuper})],

  # General
  tesInsertNewline:       @[mkKeyShortcut(keyEnter,       {mkShift}),
                            mkKeyShortcut(keyKpEnter,     {mkShift}),
                            mkKeyShortcut(keyO,           {mkCtrl})],

  tesPrevTextField:       @[mkKeyShortcut(keyTab,         {mkShift})],
  tesNextTextField:       @[mkKeyShortcut(keyTab,         {})],

  tesAccept:              @[mkKeyShortcut(keyEnter,       {}),
                            mkKeyShortcut(keyKpEnter,     {})],

  tesCancel:              @[mkKeyShortcut(keyEscape,      {}),
                            # vim-mode addition
                            mkKeyShortcut(keyLeftBracket, {mkCtrl})]
}.toTable

# }}}

var g_textFieldEditShortcuts: Table[TextEditShortcuts, seq[KeyShortcut]]

const CharBufSize = 256
var
  g_charBuf: array[CharBufSize, Rune]
  g_charBufIdx: Natural

proc charCb(win: Window, codePoint: Rune) =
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
proc keyCb(win: Window, key: Key, scanCode: int32, action: KeyAction,
           mods: set[ModifierKey]) =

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
  else:                  glfw.currentContext().clipboardString = s

# }}}
# {{{ fromClipboard*()
proc fromClipboard*(): string =
  when defined(koiTest): g_testClipboard
  else:                  $glfw.currentContext().clipboardString

# }}}

# }}}
# {{{ Mouse handling

# {{{ mouseButtonCb()
proc mouseButtonCb(win: Window, button: MouseButton, pressed: bool,
                   modKeys: set[ModifierKey]) =

  let (x, y) = win.currCursorPos()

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
proc scrollCb(win: Window, offset: tuple[x, y: float64]) =
  # The scroll callback seems to only be called during pollEvents/waitEvents.
  # GLFW coalesces all scroll events since the last poll into a single event.
  discard g_eventBuf.write(
    Event(
      kind: ekScroll,
      ox:   offset.x,
      oy:   offset.y
    )
  )

# }}}

# {{{ showCursor*()
proc showCursor*() =
  when not defined(koiTest):
    glfw.currentContext().cursorMode = cmNormal

# }}}
# {{{ hideCursor*()
proc hideCursor*() =
  when not defined(koiTest):
    glfw.currentContext().cursorMode = cmHidden

# }}}
# {{{ disableCursor*()
proc disableCursor*() =
  when not defined(koiTest):
    glfw.currentContext().cursorMode = cmDisabled

# }}}
# {{{ setCursorShape*()
proc setCursorShape*(cs: CursorShape) =
  g_uiState.cursorShape = cs

# }}}
# {{{ applyCursorShape()
proc applyCursorShape(cs: CursorShape) =
  let win = glfw.currentContext()

  var c: Cursor
  if   cs == csArrow:       c = g_cursorArrow
  elif cs == csIBeam:       c = g_cursorIBeam
  elif cs == csCrosshair:   c = g_cursorCrosshair
  elif cs == csHand:        c = g_cursorHand
  elif cs == csResizeEW:    c = g_cursorResizeEW
  elif cs == csResizeNS:    c = g_cursorResizeNS
  elif cs == csResizeNWSE:  c = g_cursorResizeNWSE
  elif cs == csResizeNESW:  c = g_cursorResizeNESW
  elif cs == csResizeAll:   c = g_cursorResizeAll

  win.cursor = c

# }}}
# {{{ setCursorPosX*()
proc setCursorPosX*(x: float) =
  let win = glfw.currentContext()
  let (_, currY) = win.currCursorPos()
  win.moveCursor(x * g_uiState.scale, currY)

# }}}
# {{{ setCursorPosY*()
proc setCursorPosY*(y: float) =
  let win = glfw.currentContext()
  let (currX, _) = win.currCursorPos()
  win.moveCursor(currX, y * g_uiState.scale)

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

# {{{ Widgets

# {{{ Common styles

# {{{ StateColors*
#
# The colours of a part of a widget in each `WidgetState`
type StateColors* = object
  normal*:         Color
  hover*:          Color
  down*:           Color
  active*:         Color
  activeHover*:    Color
  activeDown*:     Color
  disabled*:       Color
  activeDisabled*: Color

# }}}
# {{{ stateColors*()
func stateColors*(normal:         Color,
                  hover:          Color = normal,
                  down:           Color = hover,
                  active:         Color = normal,
                  activeHover:    Color = active,
                  activeDown:     Color = down,
                  disabled:       Color = normal.scaleAlpha(0.5),
                  activeDisabled: Color = active.scaleAlpha(0.5)
                 ): StateColors =

  # The colours that aren't given default to a similar state. Disabled widgets
  # are half-transparent.
  StateColors(
    normal:         normal,
    hover:          hover,
    down:           down,
    active:         active,
    activeHover:    activeHover,
    activeDown:     activeDown,
    disabled:       disabled,
    activeDisabled: activeDisabled
  )

# }}}
# {{{ forState*()
func forState*(colors: StateColors, state: WidgetState): Color =
  case state
  of wsNormal:         colors.normal
  of wsHover:          colors.hover
  of wsDown:           colors.down
  of wsActive:         colors.active
  of wsActiveHover:    colors.activeHover
  of wsActiveDown:     colors.activeDown
  of wsDisabled:       colors.disabled
  of wsActiveDisabled: colors.activeDisabled

# }}}
# {{{ Palette*
#
# The colours and the font all the default styles are made from. All other
# colours are derived from these.
type Palette* = object
  background*:   Color  # behind the widgets, and the base of neutral colours
  widget*:       Color  # buttons, fields, drop-downs, checkboxes
  accent*:       Color  # selected and pressed widgets, cursor, selection
  text*:         Color  # text on the background

  cornerRadius*: float
  fontFace*:     string
  fontSize*:     float

# }}}
# {{{ getDarkPalette*()
func getDarkPalette*(): Palette =
  # The default styles are made from this
  Palette(
    background:   gray(0.3),
    widget:       gray(0.6),
    accent:       rgb(1.0, 0.65, 0.0),
    text:         gray(0.7),

    cornerRadius: 5.0,
    fontFace:     "sans-bold",
    fontSize:     14.0
  )

# }}}
# {{{ getLightPalette*()
func getLightPalette*(): Palette =
  result = getDarkPalette()

  result.background = gray(0.93)
  result.widget     = gray(0.78)
  result.text       = gray(0.15)

# }}}

# }}}
# {{{ Palette formulas

# {{{ shade()
func shade(c: Color, amount: float): Color =
  # Makes a colour lighter, or darker if `amount` is negative
  rgba(clamp(c.r + amount, 0.0, 1.0),
       clamp(c.g + amount, 0.0, 1.0),
       clamp(c.b + amount, 0.0, 1.0), c.a)

# }}}
# {{{ luminance()
func toLinear(v: float): float =
  if v <= 0.04045: v / 12.92
  else: pow((v + 0.055) / 1.055, 2.4)

func toSRGB(v: float): float =
  if v <= 0.0031308: v * 12.92
  else: 1.055 * pow(v, 1/2.4) - 0.055

func luminance(c: Color): float =
  # Relative luminance, as defined by WCAG
  0.2126*toLinear(c.r) + 0.7152*toLinear(c.g) + 0.0722*toLinear(c.b)

# }}}
# {{{ contrast()
func contrast(a, b: Color): float =
  # Contrast ratio, from 1 to 21
  let
    la = luminance(a)
    lb = luminance(b)

  (max(la, lb) + 0.05) / (min(la, lb) + 0.05)

# }}}
# {{{ isDark()
func isDark(p: Palette): bool =
  luminance(p.text) > luminance(p.background)

# }}}
# {{{ mix()
func mix(a, b: Color, amount: float): Color =
  # `a` at 0, `b` at 1. Goes further in the same direction outside of this
  # range.
  func mix(a, b: float): float =
    clamp(a + (b-a)*amount, 0.0, 1.0)

  rgb(mix(a.r, b.r), mix(a.g, b.g), mix(a.b, b.b))

# }}}
# {{{ withLuminance()
func withLuminance(c: Color, lum: float): Color =
  # Makes a colour lighter or darker until it has the given luminance, without
  # changing its hue
  let old = luminance(c)

  func adjust(v: float): float =
    let
      l   = toLinear(v)
      new = if lum < old: l * (lum / old)
            else:         l + (1-l) * (lum-old) / max(1-old, 0.001)

    clamp(toSRGB(new), 0.0, 1.0)

  rgb(adjust(c.r), adjust(c.g), adjust(c.b))

# }}}
# {{{ tone()
func tone(p: Palette, amount: float): Color =
  # The text colour at 1, and stronger above that. Only for text, as anything
  # else would change with the text colour.
  mix(p.background, p.text, amount)

# }}}
# {{{ recessed()
func recessed(p: Palette, amount: float): Color =
  # The background colour, but further away from the text: darker in dark
  # palettes, lighter in light ones
  p.background.shade(if p.isDark: -amount else: amount)

# }}}
# {{{ darkened()
func darkened(p: Palette, amount: float): Color =
  # Darker than the background in both dark and light palettes
  p.background.shade(-amount)

# }}}
# {{{ onBackground()
func onBackground(p: Palette, c: Color): Color =
  # What a transparent colour looks like on the background
  mix(p.background, c, c.a)

# }}}
# {{{ widgetTone()
func widgetTone(p: Palette, amount: float): Color =
  # The background colour at 0, a darker widget colour at 1. It's darker so
  # text is readable on it in dark palettes, and so it stands out from the
  # background in light ones.
  let
    darkest = if p.isDark: p.background else: black()
    darker  = mix(darkest, p.widget, 0.7)

  mix(p.background, darker, amount)

# }}}
# {{{ behindText()
func behindText(p: Palette, c: Color): Color =
  # Limits a colour to what `strongText` is readable on: not too light in dark
  # palettes, and not too dark in light ones. This is for sliders, where the
  # same text is partly on the bar and partly on the track, so the colour of the
  # text can't depend on either. The limit in dark palettes is just above the
  # default widget colour.
  let
    lum   = luminance(c)
    limit = if p.isDark: min(lum, 0.32) else: max(lum, 0.1)

  if limit == lum: c else: c.withLuminance(limit)

# }}}
# {{{ strongText()
func strongText(p: Palette): Color =
  # Text that stands out from normal text
  p.tone(1.75)

# }}}
# {{{ textOn()
func textOn(p: Palette, fill: Color): Color =
  # Readable text on top of any colour. The opposite colour is about as dark or
  # as light as the background, but it has the hue of the text.
  let
    opposite = p.text.withLuminance(luminance(p.recessed(0.05)))
    fill     = p.onBackground(fill)

  if contrast(p.strongText, fill) > contrast(opposite, fill): p.strongText
  else: opposite

# }}}
# {{{ hoverColor()
func hoverColor(p: Palette, c: Color, amount = 0.1): Color =
  # Lighter in dark palettes, darker in light ones. Transparent colours also get
  # more opaque, otherwise the change wouldn't be visible.
  let
    shaded  = c.shade(if p.isDark: amount else: -amount)
    overlay = if p.isDark: white() else: black()
    added   = (1-c.a) * 0.15
    alpha   = c.a + added

  if added == 0: shaded
  else:          mix(shaded, overlay, added / alpha).withAlpha(alpha)

# }}}
# {{{ pressedColor()
func pressedColor(p: Palette): Color =
  p.accent.shade(-0.1)

# }}}
# {{{ barColor()
func barColor(p: Palette, track: Color): Color =
  # The bar of sliders and the thumb of scroll bars, on a track that has the
  # widget colour. If that's too similar, it's a shade of the track instead.
  let
    bar   = p.recessed(0.05)
    track = p.onBackground(track)

  if contrast(bar, track) > 1.15: bar
  else: p.hoverColor(track, 0.15)

# }}}
# {{{ widgetFills()
func widgetFills(p: Palette): StateColors =
  # Buttons and radio buttons
  stateColors(normal=p.widget, hover=p.hoverColor(p.widget),
              down=p.pressedColor, active=p.accent,
              activeHover=p.hoverColor(p.accent))

# }}}
# {{{ widgetTexts()
func widgetTexts(p: Palette): StateColors =
  # Text on `widgetFills`
  let
    fills  = p.widgetFills
    normal = p.textOn(fills.normal)
    active = p.textOn(fills.active)

  stateColors(normal=normal, hover=p.textOn(fills.hover),
              down=p.textOn(fills.down), active=active,
              activeHover=p.textOn(fills.activeHover),
              disabled=normal.withAlpha(0.7),
              activeDisabled=active.withAlpha(0.7))

# }}}
# {{{ toggleFills()
func toggleFills(p: Palette): StateColors =
  # Toggle buttons, which look pushed in when they're on
  stateColors(normal=p.widget, hover=p.hoverColor(p.widget),
              down=p.recessed(-0.05), active=p.recessed(0.05),
              activeHover=p.recessed(0.03))

# }}}
# {{{ toggleTexts()
func toggleTexts(p: Palette): StateColors =
  # Text on `toggleFills`
  let
    fills  = p.toggleFills
    normal = p.textOn(fills.normal)
    active = p.textOn(fills.active)

  stateColors(normal=normal, hover=p.textOn(fills.hover),
              down=p.textOn(fills.down), active=active,
              disabled=normal.withAlpha(0.7),
              activeDisabled=active.withAlpha(0.7))

# }}}
# {{{ fieldFills()
func fieldFills(p: Palette): StateColors =
  # Text fields and text areas, which are active while they're being edited
  stateColors(normal=p.widget, hover=p.hoverColor(p.widget),
              active=p.recessed(0.05), disabled=p.recessed(0.07))

# }}}
# {{{ fieldTexts()
func fieldTexts(p: Palette): StateColors =
  # Text on `fieldFills`
  let fills = p.fieldFills

  stateColors(normal=p.textOn(fills.normal), hover=p.textOn(fills.hover),
              active=p.text, disabled=p.text.withAlpha(0.5))

# }}}
# {{{ selectionColor()
func selectionColor(p: Palette): Color =
  # The background of selected text
  p.accent.withAlpha(0.4)

# }}}
# {{{ smallRadius()
func smallRadius(p: Palette): float =
  # For parts inside of other parts
  p.cornerRadius * 0.8

# }}}

# }}}
# {{{ Boxes

# {{{ BoxStyle*
#
# A rectangle with a fill and a stroke, such as the background of a widget.
# Widgets without states only use the `normal` colours.
type BoxStyle* = ref object
  cornerRadius*: float
  fillColors*:   StateColors
  strokeWidth*:  float
  strokeColors*: StateColors

# }}}
# {{{ addBox()
proc addBox(dl: var DrawList; x, y, w, h: float; cornerRadius: CornerRadius;
            state: WidgetState, style: BoxStyle, alpha: float = 1.0) =
  alias(s, style)

  dl.addRect(x, y, w, h, cornerRadius,
             fill=s.fillColors.forState(state).scaleAlpha(alpha),
             strokeColor=s.strokeColors.forState(state).scaleAlpha(alpha),
             s.strokeWidth)

proc addBox(dl: var DrawList; x, y, w, h: float;
            state: WidgetState, style: BoxStyle, alpha: float = 1.0) =

  dl.addBox(x, y, w, h, cornerRadius(style.cornerRadius), state, style, alpha)

# }}}

# }}}
# {{{ Shadow

# {{{ Shadow style
type ShadowStyle* = ref object
  enabled*:      bool
  xOffset*:      float
  yOffset*:      float
  widthOffset*:  float
  heightOffset*: float
  cornerRadius*: float
  feather*:      float
  color*:        Color

proc makeShadowStyle(p: Palette): ShadowStyle =
  ShadowStyle(
    enabled:      true,
    xOffset:      1.0,
    yOffset:      1.0,
    widthOffset:  0.0,
    heightOffset: 0.0,
    cornerRadius: p.cornerRadius + 3,
    feather:      8.0,
    color:        black(0.4)
  )

var DefaultShadowStyle = makeShadowStyle(getDarkPalette())

proc getDefaultShadowStyle*(): ShadowStyle =
  DefaultShadowStyle.deepCopy

proc setDefaultShadowStyle*(style: ShadowStyle) =
  DefaultShadowStyle = style.deepCopy

# }}}
# {{{ drawShadow*()
proc drawShadow*(vg: NVGContext, x, y, w, h: float,
                 style: ShadowStyle = DefaultShadowStyle) =
  alias(s, style)

  if s.enabled:
    let (x, y, w, h) = snapToGrid(x, y, w, h)

    let shadow = vg.boxGradient(x + s.xOffset,
                                y + s.yOffset,
                                w + s.widthOffset,
                                h + s.heightOffset,
                                s.cornerRadius, s.feather,
                                s.color, black(0.0))
    vg.fillPaint(shadow)

    vg.beginPath()
    vg.rect(
      x + s.xOffset - s.feather*0.5,
      y + s.yOffset - s.feather*0.5,
      w + s.widthOffset + s.feather,
      h + s.heightOffset + s.feather,
    )
    vg.fill()

# }}}
# {{{ addShadow()
proc addShadow(dl: var DrawList; x, y, w, h: float; style: ShadowStyle,
               alpha: float = 1.0) =
  alias(s, style)

  if s.enabled:
    let (x, y, w, h) = snapToGrid(x, y, w, h)

    dl.addShadow(x + s.xOffset, y + s.yOffset,
                 w + s.widthOffset, h + s.heightOffset,
                 s.cornerRadius, s.feather, s.color.scaleAlpha(alpha))

# }}}

# }}}
# {{{ Label

# {{{ Label style
#
type LabelStyle* = ref object
  padHoriz*:        float
  fontFace*:        string
  fontSize*:        float
  lineHeight*:      float
  multiLine*:       bool
  align*:           HorizontalAlign
  vertAlignFactor*: float
  colors*:          StateColors

proc makeLabelStyle(p: Palette): LabelStyle =
  LabelStyle(
    padHoriz:        0.0,
    fontFace:        p.fontFace,
    fontSize:        p.fontSize,
    lineHeight:      1.4,
    multiLine:       false,
    align:           haLeft,
    vertAlignFactor: 0.55,
    colors:          stateColors(normal=p.text, active=p.strongText)
  )

var DefaultLabelStyle = makeLabelStyle(getDarkPalette())

proc getDefaultLabelStyle*(): LabelStyle =
  DefaultLabelStyle.deepCopy

proc setDefaultLabelStyle*(style: LabelStyle) =
  DefaultLabelStyle = style.deepCopy

# }}}
# {{{ addTextBox()
proc addTextBox(dl: var DrawList; x, y, breakWidth: float; text: string;
                font: Font; fontSize, lineHeight: float;
                horizAlign: HorizontalAlign; vertAlign: VerticalAlign;
                color: Color; clip: Option[Rect]) =
  # Draws text wrapped to `breakWidth`, with a command for each row
  alias(vg, g_nvgContext)

  vg.fontFace(font)
  vg.fontSize(fontSize)
  vg.textAlign(haLeft, vertAlign)

  let
    metrics   = vg.textMetrics()
    rowHeight = metrics.lineHeight * lineHeight

  var y = y

  # Split into lines first, as rows can't be empty
  for line in text.splitLines:
    let rows = vg.textBreakLines(line, breakRowWidth=breakWidth,
                                 maxRows=line.len)

    if rows.len == 0: y += rowHeight

    for row in rows:
      let rowX = case horizAlign
      of haLeft:   x
      of haCenter: x + (breakWidth - row.width)*0.5
      of haRight:  x + breakWidth - row.width

      dl.addText(rowX, y, line.toOpenArray(row.startPos, row.endPos),
                 font, fontSize, haLeft, vertAlign, color, clip)

      y += rowHeight

# }}}
# {{{ addLabel()
proc addLabel(dl: var DrawList; x, y, w, h: float; label: string;
              state: WidgetState = wsNormal,
              style: LabelStyle = DefaultLabelStyle) =

  alias(s, style)

  let (x, y, w, h) = snapToGrid(x, y, w, h)

  let
    textBoxX = x + s.padHoriz
    textBoxW = w - s.padHoriz*2
    textBoxY = y
    textBoxH = h

  let tx = case s.align
  of haLeft:   textBoxX
  of haCenter: textBoxX + textBoxW*0.5
  of haRight:  textBoxX + textBoxW

  let ty = y + h*s.vertAlignFactor

  let
    color = s.colors.forState(state)
    font  = g_nvgContext.findFont(s.fontFace)
    clip  = rect(textBoxX, textBoxY, textBoxW, textBoxH).some

  if s.multiLine:
    # The text is aligned inside the box, so always pass in the left edge
    dl.addTextBox(textBoxX, ty, textBoxW, label,
                  font, s.fontSize, s.lineHeight,
                  s.align, vaMiddle, color, clip)
  else:
    dl.addText(tx, ty, label, font, s.fontSize,
               s.align, vaMiddle, color, clip)

# }}}
# {{{ label*()
proc label*(x, y, w, h: float,
           labelText:  string,
           state:      WidgetState = wsNormal,
           style:      LabelStyle = DefaultLabelStyle) =

  let (x, y) = addDrawOffset(x, y)

  currDrawList.addLabel(x, y, w, h, labelText, state, style)

proc label*(labelText: string,
            state: WidgetState = wsNormal,
            style: LabelStyle = DefaultLabelStyle) =
  alias(ui, g_uiState)

  autoLayoutPre()

  label(ui.autoLayoutState.x, autoLayoutNextY(),
        autoLayoutNextItemWidth(), autoLayoutNextItemHeight(),
        labelText, state, style)

  autoLayoutPost()

# }}}

# }}}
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

# {{{ Image

# {{{ toFill()
converter toFill(paint: Paint): Fill =
  # Only for the paints created by NanoVG's `imagePattern`. Its matrix is a
  # rotation followed by a translation to the top left corner:
  #
  #   | m0  m2  m4 |   | cos  -sin  x |
  #   | m1  m3  m5 | = | sin   cos  y |
  #
  assert paint.image != NoImage, "only image patterns are supported"

  let m = paint.xform

  imageFill(paint.image, x=m[4], y=m[5], w=paint.extent[0], h=paint.extent[1],
            angle=arctan2(m[1], m[0]), tint=paint.innerColor)

# }}}
# {{{ image*()
proc image*(x, y, w, h: float, paint: Paint) =
  let (xo, yo) = addDrawOffset(x, y)
  let (x, y, w, h) = snapToGrid(xo, yo, w, h)

  currDrawList.addRect(x, y, w, h, cornerRadius=0, fill=paint)


proc image*(paint: Paint) =
  alias(ui, g_uiState)
  alias(a, ui.autoLayoutState)

  autoLayoutPre()

  image(a.x, autoLayoutNextY(),
        autoLayoutNextItemWidth(), autoLayoutNextItemHeight(), paint)

  autoLayoutPost()

# }}}

# }}}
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
    horiz:          bool
    x, y, w, h:     float
    thumbPos:       float   # along the direction of the scroll bar
    thumbW, thumbH: float
    state:          WidgetState
    alpha:          float   # zero if the scroll bar is not visible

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

# {{{ Common text functions

type TextEditResult = object
  text:      string
  cursorPos: Natural
  selection: TextSelection

const NoSelection = TextSelection(startPos: -1, endPos: 0)

# {{{ hasSelection()
func hasSelection(sel: TextSelection): bool =
  sel.startPos > -1 and sel.startPos != sel.endPos

# }}}
# {{{ normaliseSelection()
func normaliseSelection(sel: TextSelection): TextSelection =
  if (sel.startPos < sel.endPos):
    TextSelection(
      startPos: sel.startPos,
      endPos:   sel.endPos.int
    )
  else:
    TextSelection(
      startPos: sel.endPos.int,
      endPos:   sel.startPos
    )

# }}}
# {{{ updateSelection()
func updateSelection(sel: TextSelection,
                     cursorPos, newCursorPos: Natural): TextSelection =
  var sel = sel
  if not hasSelection(sel):
    sel.startPos = cursorPos
    sel.endPos   = cursorPos
  sel.endPos = newCursorPos
  result = sel

# }}}
# {{{ isAlphanumeric()
func isAlphanumeric(r: Rune): bool =
  if r.isAlpha: return true
  let s = $r
  if s[0] == '_' or s[0].isDigit: return true

# }}}
# {{{ findNextWordEnd()
func findNextWordEnd(text: string, cursorPos: Natural): Natural =
  var p = cursorPos
  while p < text.runeLen and     text.runeAtPos(p).isAlphanumeric: inc(p)
  while p < text.runeLen and not text.runeAtPos(p).isAlphanumeric: inc(p)
  result = p

# }}}
# {{{ findPrevWordStart()
func findPrevWordStart(text: string, cursorPos: Natural): Natural =
  var p = cursorPos
  while p > 0 and not text.runeAtPos(p-1).isAlphanumeric: dec(p)
  while p > 0 and     text.runeAtPos(p-1).isAlphanumeric: dec(p)
  result = p

# }}}
# {{{ findWordAt()
func findWordAt(text: string,
                cursorPos: Natural): tuple[startPos, endPos: Natural] =
  # Returns the word on either side of the cursor. If there isn't any, returns
  # the spaces and other characters between the surrounding words instead.
  let runes = text.toRunes

  func isWord(p: int): bool =
    p >= 0 and p < runes.len and runes[p].isAlphanumeric

  let word = isWord(cursorPos-1) or isWord(cursorPos)

  func isPartOfIt(p: int): bool =
    p >= 0 and p < runes.len and isWord(p) == word and
    runes[p] != "\n".runeAt(0)

  result = (cursorPos, cursorPos)
  while isPartOfIt(result.startPos.int - 1): dec(result.startPos)
  while isPartOfIt(result.endPos):           inc(result.endPos)

# }}}
# {{{ Glyph buffer

const MaxGlyphs = 4096

# Scratch buffer for the glyph positions of the text widgets. It's a global, so
# the same memory is used in every frame, without allocating or clearing it.
#
# The contents are only valid until the next measurement: text fields measure
# their whole text, and text areas one row at a time, all into this buffer. So
# always measure first, then read the positions straight away. Nothing is kept
# for the next widget or frame.
#
# It only grows if a single row of a text area has more characters than this.
var g_glyphs = newSeq[GlyphPosition](MaxGlyphs)

# }}}
# {{{ addTextCursor()
proc addTextCursor(dl: var DrawList; x, y1, y2: float; color: Color;
                   width: float) =
  dl.addLine(x+0.5, y1, x+0.5, y2, color, width)

# }}}
# {{{ firstRunes()
func firstRunes(s: string, n: Natural): string =
  # runeSubStr(0, n) crashes on empty strings
  if s.len <= n: s else: s.runeSubStr(0, n)

# }}}
# {{{ insertString()
func insertString(
  text: string, cursorPos: Natural, selection: TextSelection, toInsert: string,
  maxLen: Option[Natural]
): TextEditResult =

  let ns = normaliseSelection(selection)

  # The selected text will be replaced, so it doesn't count
  let remainingLen = if hasSelection(selection):
                       text.runeLen - (ns.endPos - ns.startPos)
                     else: text.runeLen

  let toInsert = if maxLen.isSome:
                   toInsert.firstRunes(max(maxLen.get - remainingLen, 0))
                 else: toInsert

  if toInsert == "":
    result = TextEditResult(text: text, cursorPos: cursorPos,
                            selection: selection)
  else:
    if hasSelection(selection):
      result.text = text.runeSubStr(0, ns.startPos) & toInsert &
                    text.runeSubStr(ns.endPos)
      result.cursorPos = ns.startPos + toInsert.runeLen

    else:
      result.text = text

      let insertPos = cursorPos
      if insertPos == text.runeLen:
        result.text.add(toInsert)
      else:
        result.text.insert(toInsert, text.runeOffset(insertPos))
      result.cursorPos = cursorPos + toInsert.runeLen

    result.selection = NoSelection

# }}}
# {{{ deleteSelection()
func deleteSelection(text: string, selection: TextSelection,
                     cursorPos: Natural): TextEditResult =
  let ns = normaliseSelection(selection)
  result.text = text.runeSubStr(0, ns.startPos) & text.runeSubStr(ns.endPos)
  result.cursorPos = ns.startPos
  result.selection = NoSelection

# }}}
# {{{ handleCommonTextEditingShortcuts()
proc handleCommonTextEditingShortcuts(
  sc: KeyShortcut, text: string, cursorPos: Natural, selection: TextSelection,
  maxLen: Option[Natural]
): Option[TextEditResult] =

  alias(shortcuts, g_textFieldEditShortcuts)

  var eventHandled = true

  var res: TextEditResult
  res.text = text
  res.cursorPos = cursorPos
  res.selection = selection

  # Cursor movement

  if sc in shortcuts[tesCursorOneCharLeft]:
    if hasSelection(selection):
      res.cursorPos = normaliseSelection(selection).startPos
      res.selection = NoSelection
    else:
      res.cursorPos = max(cursorPos - 1, 0)

  elif sc in shortcuts[tesCursorOneCharRight]:
    if hasSelection(selection):
      res.cursorPos = normaliseSelection(selection).endPos
      res.selection = NoSelection
    else:
      res.cursorPos = min(cursorPos + 1, text.runeLen)

  elif sc in shortcuts[tesCursorToPreviousWord]:
    res.cursorPos = findPrevWordStart(text, cursorPos)
    res.selection = NoSelection

  elif sc in shortcuts[tesCursorToNextWord]:
    res.cursorPos = findNextWordEnd(text, cursorPos)
    res.selection = NoSelection

  elif sc in shortcuts[tesCursorToDocumentStart]:
    res.cursorPos = 0
    res.selection = NoSelection

  elif sc in shortcuts[tesCursorToDocumentEnd]:
    res.cursorPos = text.runeLen
    res.selection = NoSelection

  # Selection

  elif sc in shortcuts[tesSelectionAll]:
    res.selection.startPos = 0
    res.selection.endPos = text.runeLen
    res.cursorPos = text.runeLen

  elif sc in shortcuts[tesSelectionOneCharLeft]:
    let newCursorPos = max(cursorPos - 1, 0)
    res.selection = updateSelection(selection, cursorPos, newCursorPos)
    res.cursorPos = newCursorPos

  elif sc in shortcuts[tesSelectionOneCharRight]:
    let newCursorPos = min(cursorPos+1, text.runeLen)
    res.selection = updateSelection(selection, cursorPos, newCursorPos)
    res.cursorPos = newCursorPos

  elif sc in shortcuts[tesSelectionToPreviousWord]:
    let newCursorPos = findPrevWordStart(text, cursorPos)
    res.selection = updateSelection(selection, cursorPos, newCursorPos)
    res.cursorPos = newCursorPos

  elif sc in shortcuts[tesSelectionToNextWord]:
    let newCursorPos = findNextWordEnd(text, cursorPos)
    res.selection = updateSelection(selection, cursorPos, newCursorPos)
    res.cursorPos = newCursorPos

  elif sc in shortcuts[tesSelectionToDocumentStart]:
    let newCursorPos = 0
    res.selection = updateSelection(selection, cursorPos, newCursorPos)
    res.cursorPos = newCursorPos

  elif sc in shortcuts[tesSelectionToDocumentEnd]:
    let newCursorPos = text.runeLen
    res.selection = updateSelection(selection, cursorPos, newCursorPos)
    res.cursorPos = newCursorPos

  # Delete

  elif sc in shortcuts[tesDeleteOneCharLeft]:
    if hasSelection(selection):
      res = deleteSelection(text, selection, cursorPos)
    elif cursorPos > 0:
      res.text = text.runeSubStr(0, cursorPos-1) &
                 text.runeSubStr(cursorPos)
      res.cursorPos = cursorPos-1
      res.selection = NoSelection

  elif sc in shortcuts[tesDeleteOneCharRight]:
    if hasSelection(selection):
      res = deleteSelection(text, selection, cursorPos)
    elif text.len > 0:
      res.text = text.runeSubStr(0, cursorPos) &
                 text.runeSubStr(cursorPos+1)

  elif sc in shortcuts[tesDeleteWordToRight]:
    if hasSelection(selection):
      res = deleteSelection(text, selection, cursorPos)
    else:
      let p = findNextWordEnd(text, cursorPos)
      res.text = text.runeSubStr(0, cursorPos) & text.runeSubStr(p)

  elif sc in shortcuts[tesDeleteWordToLeft]:
    if hasSelection(selection):
      res = deleteSelection(text, selection, cursorPos)
    else:
      let p = findPrevWordStart(text, cursorPos)
      res.text = text.runeSubStr(0, p) & text.runeSubStr(cursorPos)
      res.cursorPos = p

  # Clipboard

  elif sc in shortcuts[tesCutText]:
    if hasSelection(selection):
      let ns = normaliseSelection(selection)
      toClipboard(text.runeSubStr(ns.startPos, ns.endPos - ns.startPos))
      res = deleteSelection(text, selection, cursorPos)

  elif sc in shortcuts[tesCopyText]:
    if hasSelection(selection):
      let ns = normaliseSelection(selection)
      toClipboard(text.runeSubStr(ns.startPos, ns.endPos - ns.startPos))

  elif sc in shortcuts[tesPasteText]:
    try:
      let toInsert = fromClipboard()
      res = insertString(text, cursorPos, selection, toInsert, maxLen)
    except GLFWError:
      # attempting to retrieve non-text data raises an exception
      discard

  else:
    eventHandled = false

  result = if eventHandled: res.some else: TextEditResult.none

# }}}
# {{{ handleTabActivation()
proc handleTabActivation(id: ItemId): bool =
  alias(tab, g_uiState.tabActivationState)

  if tab.activateNext:
    tab.activateNext = false
    result = true

  elif tab.activatePrev and id == tab.itemToActivate:
    tab.activatePrev = false
    result = true

# }}}

# }}}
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
# {{{ Color

const
  CopyColorShortcut_WinLinux  = mkKeyShortcut(keyC, {mkCtrl})
  PasteColorShortcut_WinLinux = mkKeyShortcut(keyV, {mkCtrl})

  CopyColorShortcut_Mac       = mkKeyShortcut(keyC, {mkSuper})
  PasteColorShortcut_Mac      = mkKeyShortcut(keyV, {mkSuper})

var
  g_copyColorShortcut  = CopyColorShortcut_WinLinux
  g_pasteColorShortcut = PasteColorShortcut_WinLinux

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
# {{{ SectionHeader

# {{{ SectionHeaderStyle
type SectionHeaderTriangleStyle* = ref object
  size*:    float
  leftPad*: float
  colors*:  StateColors

type SectionHeaderStyle* = ref object
  height*:         float
  hitRightPad*:    float
  box*:            BoxStyle
  separatorColor*: Color
  triangle*:       SectionHeaderTriangleStyle
  label*:          LabelStyle
  labelLeftPad*:   float

proc makeSectionHeaderStyle(p: Palette): SectionHeaderStyle =
  result = SectionHeaderStyle(
    height:      32.0,
    hitRightPad: 13.0,

    box: BoxStyle(
      cornerRadius: 0.0,
      fillColors:   stateColors(p.darkened(0.15)),
      strokeWidth:  0.0
    ),
    separatorColor: p.background,

    triangle: SectionHeaderTriangleStyle(
      size:    4.0,
      leftPad: 11.0,
      colors:  stateColors(p.tone(0.9))
    ),
    label:        makeLabelStyle(p),
    labelLeftPad: 28.0
  )

  with result.label:
    colors = stateColors(p.tone(1.25))

var DefaultSectionHeaderStyle = makeSectionHeaderStyle(getDarkPalette())

proc getDefaultSectionHeaderStyle*(): SectionHeaderStyle =
  DefaultSectionHeaderStyle.deepCopy

proc setDefaultSectionHeaderStyle*(style: SectionHeaderStyle) =
  DefaultSectionHeaderStyle = style.deepCopy

# }}}
# {{{ SubSectionHeaderStyle

proc makeSubSectionHeaderStyle(p: Palette): SectionHeaderStyle =
  result = SectionHeaderStyle(
    height:      25.0,
    hitRightPad: 13.0,

    box: BoxStyle(
      cornerRadius: 0.0,
      fillColors:   stateColors(p.darkened(0.05)),
      strokeWidth:  0.0
    ),
    separatorColor: p.background,

    triangle: SectionHeaderTriangleStyle(
      size:    3.0,
      leftPad: 21.0,
      colors:  stateColors(p.strongText)
    ),
    label:        makeLabelStyle(p),
    labelLeftPad: 38.0
  )

  with result.label:
    colors = stateColors(p.tone(1.5))

var DefaultSubSectionHeaderStyle =
  makeSubSectionHeaderStyle(getDarkPalette())

proc getDefaultSubSectionHeaderStyle*(): SectionHeaderStyle =
  DefaultSubSectionHeaderStyle.deepCopy

proc setDefaultSubSectionHeaderStyle*(style: SectionHeaderStyle) =
  DefaultSubSectionHeaderStyle = style.deepCopy

# }}}
# {{{ sectionHeader()
proc sectionHeader(id:           ItemId,
                   x, y, w:      float,
                   label:        string,
                   expanded_out: var bool,
                   subHeader:    bool,
                   tooltip:      string,
                   disabled:     bool,
                   style:        SectionHeaderStyle): bool =

  alias(ui, g_uiState)
  alias(ss, ui.sectionHeaderState)
  alias(s, style)

  let (x, y) = addDrawOffset(x, y)

  let h = s.height

  # Cascade-open sub-headers in action
  if ss.openSubHeaders:
    if subHeader:
      if not disabled: expanded_out = true
    else:
      ss.openSubHeaders = false

  else:
    # Hit testing
    if isHit(x, y, w - s.hitRightPad, h):
      setHot(id)
      if not disabled and ui.mbLeftDown and hasNoActiveItem():
        setActive(id)

    # LMB released over active widget means it was clicked
    if not ui.mbLeftDown and isHot(id) and isActive(id):

      # Ctrl+LMB cascade-opens all sub-headers of this header
      if not subHeader and ctrlDown():
        expanded_out      = true
        ss.openSubHeaders = true
      else:
        expanded_out = not expanded_out

  let expanded = expanded_out

  # Draw section header
  block:
    alias(dl, currDrawList)

    let (x, y, w, h) = snapToGrid(x, y, w, h, s.box.strokeWidth)

    let state = if   disabled: wsDisabled
                elif isHot(id) and hasNoActiveItem(): wsHover
                elif isHot(id) and isActive(id): wsDown
                else: wsNormal

    # Draw background
    dl.addBox(x, y, w, h, state, s.box)
    dl.addHorizLine(x, y+h, w, s.separatorColor)

    # Draw triangle
    let
      ts   = s.triangle.size
      tx   = x + s.triangle.leftPad
      ty   = y + h*0.5
      fill = s.triangle.colors.forState(state)

    if expanded:
      # Points down
      dl.addTriangle(x1 = tx,        y1 = ty - ts,
                     x2 = tx + ts*2, y2 = ty - ts,
                     x3 = tx + ts,   y3 = ty + ts*1.2, fill)
    else:
      # Points right
      dl.addTriangle(x1 = tx,          y1 = ty + ts,
                     x2 = tx,          y2 = ty - ts,
                     x3 = tx + ts*2.2, y3 = ty, fill)

    # Draw label
    dl.addLabel(x + s.labelLeftPad, y, w - s.labelLeftPad, h, label,
                state, s.label)

  if isHot(id):
    handleTooltip(id, tooltip)

  result = expanded_out

# }}}
# {{{ sectionHeader templates

template sectionHeader*(
  label:    string,
  expanded: var bool,
  tooltip:  string = "",
  disabled: bool = false,
  style:    SectionHeaderStyle = DefaultSectionHeaderStyle
): bool =

  let i = instantiationInfo(fullPaths=true)
  let id = getNextId(i.filename, i.line, label)

  nextRowHeight(style.height)

  autoLayoutPre(section=true)

  let result = sectionHeader(
    id, 0,
    g_uiState.autoLayoutState.y,
    g_uiState.autoLayoutState.rowWidth,
    label, expanded, subHeader=false,
    tooltip, disabled, style
  )

  autoLayoutPost(section=true)
  result


template subSectionHeader*(
  label:    string,
  expanded: var bool,
  tooltip:  string = "",
  disabled: bool = false,
  style:    SectionHeaderStyle = DefaultSubSectionHeaderStyle
): bool =

  let i = instantiationInfo(fullPaths=true)
  let id = getNextId(i.filename, i.line, label)

  nextRowHeight(style.height)

  autoLayoutPre(section=true)

  let result = sectionHeader(
    id, 0,
    g_uiState.autoLayoutState.y,
    g_uiState.autoLayoutState.rowWidth,
    label, expanded, subHeader=true,
    tooltip, disabled, style
  )

  autoLayoutPost(section=true)
  result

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

# {{{ Theme

# {{{ Theme*
#
# The default styles of all widgets
type Theme* = ref object
  button*:           ButtonStyle
  checkBox*:         CheckBoxStyle
  color*:            ColorStyle
  dialog*:           DialogStyle
  dropDown*:         DropDownStyle
  label*:            LabelStyle
  popup*:            PopupStyle
  radioButtons*:     RadioButtonsStyle
  rawTextField*:     TextFieldStyle
  scrollBar*:        ScrollBarStyle
  scrollView*:       ScrollViewStyle
  sectionHeader*:    SectionHeaderStyle
  shadow*:           ShadowStyle
  slider*:           SliderStyle
  subSectionHeader*: SectionHeaderStyle
  textArea*:         TextAreaStyle
  textField*:        TextFieldStyle
  toggleButton*:     ToggleButtonStyle
  tooltip*:          TooltipStyle

# }}}
# {{{ makeTheme*()
proc makeTheme*(palette: Palette): Theme =
  alias(p, palette)

  Theme(
    button:           makeButtonStyle(p),
    checkBox:         makeCheckBoxStyle(p),
    color:            makeColorStyle(p),
    dialog:           makeDialogStyle(p),
    dropDown:         makeDropDownStyle(p),
    label:            makeLabelStyle(p),
    popup:            makePopupStyle(p),
    radioButtons:     makeRadioButtonsStyle(p),
    rawTextField:     makeRawTextFieldStyle(p),
    scrollBar:        makeScrollBarStyle(p),
    scrollView:       makeScrollViewStyle(p),
    sectionHeader:    makeSectionHeaderStyle(p),
    shadow:           makeShadowStyle(p),
    slider:           makeSliderStyle(p),
    subSectionHeader: makeSubSectionHeaderStyle(p),
    textArea:         makeTextAreaStyle(p),
    textField:        makeTextFieldStyle(p),
    toggleButton:     makeToggleButtonStyle(p),
    tooltip:          makeTooltipStyle(p)
  )

# }}}
# {{{ getTheme*()
proc getTheme*(): Theme =
  # Returns a copy of the current default styles
  Theme(
    button:           getDefaultButtonStyle(),
    checkBox:         getDefaultCheckBoxStyle(),
    color:            getDefaultColorStyle(),
    dialog:           getDefaultDialogStyle(),
    dropDown:         getDefaultDropDownStyle(),
    label:            getDefaultLabelStyle(),
    popup:            getDefaultPopupStyle(),
    radioButtons:     getDefaultRadioButtonsStyle(),
    rawTextField:     getDefaultRawTextFieldStyle(),
    scrollBar:        getDefaultScrollBarStyle(),
    scrollView:       getDefaultScrollViewStyle(),
    sectionHeader:    getDefaultSectionHeaderStyle(),
    shadow:           getDefaultShadowStyle(),
    slider:           getDefaultSliderStyle(),
    subSectionHeader: getDefaultSubSectionHeaderStyle(),
    textArea:         getDefaultTextAreaStyle(),
    textField:        getDefaultTextFieldStyle(),
    toggleButton:     getDefaultToggleButtonStyle(),
    tooltip:          getDefaultTooltipStyle()
  )

# }}}
# {{{ setTheme*()
proc setTheme*(theme: Theme) =
  # Replaces all default styles. Changing the theme later has no effect until
  # it's set again.
  setDefaultButtonStyle(theme.button)
  setDefaultCheckBoxStyle(theme.checkBox)
  setDefaultColorStyle(theme.color)
  setDefaultDialogStyle(theme.dialog)
  setDefaultDropDownStyle(theme.dropDown)
  setDefaultLabelStyle(theme.label)
  setDefaultPopupStyle(theme.popup)
  setDefaultRadioButtonsStyle(theme.radioButtons)
  setDefaultRawTextFieldStyle(theme.rawTextField)
  setDefaultScrollBarStyle(theme.scrollBar)
  setDefaultScrollViewStyle(theme.scrollView)
  setDefaultSectionHeaderStyle(theme.sectionHeader)
  setDefaultShadowStyle(theme.shadow)
  setDefaultSliderStyle(theme.slider)
  setDefaultSubSectionHeaderStyle(theme.subSectionHeader)
  setDefaultTextAreaStyle(theme.textArea)
  setDefaultTextFieldStyle(theme.textField)
  setDefaultToggleButtonStyle(theme.toggleButton)
  setDefaultTooltipStyle(theme.tooltip)

# }}}

# }}}

#[
# {{{ Menu
# {{{ menuBar

proc menuBar(id:         ItemId,
             x, y, w, h: float,
             names:      seq[string]): string =

  alias(ui, g_uiState)

  const PadX = 10

  var menuPosX: seq[float] = @[]

  var posX = x
  for name in names:
    posX += PadX
    menuPosX.add(posX)
    let tw = g_nvgContext.textWidth(name)
    posX += tw + PadX

  menuPosX.add(posX)

  # Hit testing
  if isHit(x, y, w, h):
    setHot(id)
    for i in 0..<menuPosX.high:
      if ui.mx >= menuPosX[i] and ui.mx < menuPosX[i+1]:
        echo fmt"inside {names[i]}"
    if ui.mbLeftDown and hasNoActiveItem():
      setActive(id)

  # LMB released over active widget means it was clicked
#  if not ui.mbLeftDown and isHot(id) and isActive(id):
#    result = true

  # Draw menu bar
  let state = if isHot(id) and hasNoActiveItem(): wsHover
    elif isHot(id) and isActive(id): wsActive
    else: wsNormal

  let fillColor = case state
    of wsHover:  gray(0.7)
    of wsActive: HighlightColor
    else:        gray(0.6)

  addDrawLayer(ui.currentLayer, vg):
    vg.save()

    # Draw bar
    vg.beginPath()
    vg.rect(x, y, w, h)
    vg.fillColor(fillColor)
    vg.fill()

    vg.intersectScissor(x, y, w, h)

    vg.setFont(14.0)
    vg.fillColor(gray(0.25))

    for i in 0..names.high:
      discard vg.text(menuPosX[i], y + h*TextVertAlignFactor, names[i])

    vg.restore()


template menuBar*(x, y, w, h: float, names: seq[string]): string =

  let i = instantiationInfo(fullPaths=true)
  let id = getNextId(i.filename, i.line, "")

  menuBar(id, x, y, w, h, names)


proc beginMenuParentItem(name: string,
                         shortcut: Option[KeyEvent] = none(KeyEvent)) =
  discard

proc endMenuParentItem() =
  discard

template menuParentItem*(name: string,
                         shortcut: Option[KeyEvent] = none(KeyEvent)): bool =
  beginMenuParentItem(name, shortcut)
  endMenuParentItem()
  false


proc beginMenuBarItem(name: string) =
  discard

proc endMenuBarItem() =
  discard

template menuBarItem*(name: string, menuItems: untyped): untyped =
  beginMenuBarItem(name)
  menuItems
  endMenuBarItem()


proc menuItem*(name: string,
               shortcut: Option[KeyEvent] = none(KeyEvent),
               disabled = false,
               tooltip: string = ""): bool =
  result = false

proc menuItemSeparator*() =
  discard

# }}}
# }}}
]#

# }}}

# {{{ General

# {{{ setShortcuts*()
type
  ShortcutMode* = enum
    smWindows = (0, "Windows")
    smMac     = (1, "Mac")
    smLinux   = (2, "Linux")

proc setShortcuts*(sm: ShortcutMode) =
  alias(shortcuts, g_textFieldEditShortcuts)
  shortcuts = initTable[TextEditShortcuts, seq[KeyShortcut]]()

  # Make sure all shortcuts are present in the table
  for e in TextEditShortcuts:
    shortcuts[e] = @[]

  case sm
  of smWindows, smLinux:
    for k, v in g_textFieldEditShortcuts_WinLinux:
      shortcuts[k] = v

    g_copyColorShortcut  = CopyColorShortcut_WinLinux
    g_pasteColorShortcut = PasteColorShortcut_WinLinux

  of smMac:
    for k, v in g_textFieldEditShortcuts_Mac:
      shortcuts[k] = v

    g_copyColorShortcut  = CopyColorShortcut_Mac
    g_pasteColorShortcut = PasteColorShortcut_Mac

# }}}
# {{{ getScale*()
proc getScale*(): float=
  g_uiState.scale

# }}}
# {{{ setScale*()
proc setScale*(scale: float) =
  assert(scale > 0.0)
  g_uiState.scale = scale

# }}}
# {{{ init*()

proc init*(nvg: NVGContext, getProcAddress: proc) =
  if not gladLoadGL(getProcAddress):
    quit "Error initialising OpenGL"

  g_nvgContext = nvg

  g_cursorArrow      = createStandardCursor(csArrow)
  g_cursorIBeam      = createStandardCursor(csIBeam)
  g_cursorCrosshair  = createStandardCursor(csCrosshair)
  g_cursorHand       = createStandardCursor(csHand)
  g_cursorResizeEW   = createStandardCursor(csResizeEW)
  g_cursorResizeNS   = createStandardCursor(csResizeNS)
  g_cursorResizeNWSE = createStandardCursor(csResizeNWSE)
  g_cursorResizeNESW = createStandardCursor(csResizeNESW)
  g_cursorResizeAll  = createStandardCursor(csResizeAll)

  let win = currentContext()

  win.keyCb         = keyCb
  win.charCb        = charCb
  win.mouseButtonCb = mouseButtonCb
  win.scrollCb      = scrollCb

  # LockKeyMods must be enabled so we can differentiate between keypad keys
  # and keypad cursor movement keys
  win.lockKeyMods = true

  # Default to OS-appropriate shortcuts
  let shortcutMode = when defined(windows): smWindows
                     elif defined(macosx):  smMac
                     else:                  smLinux

  setShortcuts(shortcutMode)
  setScale(1.0)
  setFramesLeft()

  glfw.swapInterval(1)

# }}}
# {{{ deinit*()

proc deinit*() =
  destroyCursor(g_cursorArrow)
  destroyCursor(g_cursorIBeam)
  destroyCursor(g_cursorCrosshair)
  destroyCursor(g_cursorHand)
  destroyCursor(g_cursorResizeEW)
  destroyCursor(g_cursorResizeNS)
  destroyCursor(g_cursorResizeNWSE)
  destroyCursor(g_cursorResizeNESW)
  destroyCursor(g_cursorResizeAll)

# }}}
# {{{ beginFrame*()

proc beginFrame*() =
  alias(ui, g_uiState)
  alias(vg, g_nvgContext)

  let win = glfw.currentContext()
  let (winWidth, winHeight) = win.size

  ui.winWidth  = winWidth.float  / g_uiState.scale
  ui.winHeight = winHeight.float / g_uiState.scale

  ui.drawOffsetStack = @[
    DrawOffset(ox: 0, oy: 0)
  ]

  ui.currentLayer = layerDefault

  # Store mouse state
  ui.lastMx = ui.mx
  ui.lastMy = ui.my

  if ui.widgetMouseDrag:
    (ui.dx, ui.dy) = win.currCursorPos()
    ui.dx /= g_uiState.scale
    ui.dy /= g_uiState.scale
  else:
    (ui.mx, ui.my) = win.currCursorPos()
    ui.mx /= g_uiState.scale
    ui.my /= g_uiState.scale

  ui.hasEvent = false
  ui.eventHandled = false

  # Get next pending event from the queue
  if g_eventBuf.canRead():
    ui.currEvent = g_eventBuf.read().get
    ui.hasEvent = true
    let ev = ui.currEvent

    setFramesLeft()

    # Update current mouse button state
    if ev.kind == ekMouseButton:
      case ev.button
      of mbLeft:
        ui.mbLeftDown = ev.pressed

        if ev.pressed:
          ui.lastMbLeftDownX = ui.mbLeftDownX
          ui.lastMbLeftDownY = ui.mbLeftDownY
          ui.lastMbLeftDownT = ui.mbLeftDownT

          ui.mbLeftDownT = currTime()
          ui.mbLeftDownX = ui.mx
          ui.mbLeftDownY = ui.my

      of mbRight:  ui.mbRightDown  = ev.pressed
      of mbMiddle: ui.mbMiddleDown = ev.pressed
      else: discard

  # Reset hot item
  ui.hotItem = 0

  # Reset hit area clipping
  resetHitClip()
  ui.hitClipStack                = @[]
  ui.scrollViewState.activeItems = @[]

  # Reset auto-layout
  initAutoLayout(DefaultAutoLayoutParams)

  # Clear all draw layers
  clearDrawLayers()

  # Render to FBO before starting the main frame
  if g_checkeredImage == NoImage:
    createCheckeredImage(vg)

  # Update and render
  let (fbWidth, fbHeight) = currFramebufferSize(win)
  glViewport(0, 0, fbWidth.GLsizei, fbHeight.GLsizei)

  glClear(GL_COLOR_BUFFER_BIT or
          GL_DEPTH_BUFFER_BIT or
          GL_STENCIL_BUFFER_BIT)

  vg.beginFrame(ui.winWidth, ui.winHeight, getPxRatio())

# }}}
# {{{ endFrame*()

proc endFrame*() =
  alias(ui, g_uiState)
  alias(vg, g_nvgContext)

  # Post-frame processing
  tooltipPost()

  applyCursorShape(ui.cursorShape)

  drawDrawLayers(g_nvgContext)

  # Widget specific postprocessing
  #
  # NOTE: These must be called before the "Active state reset" section below
  # as they usually depend on the pre-reset value of the activeItem!
  scrollBarPost()
  sliderPost()

  # Active state reset
  if ui.mbLeftDown or ui.mbRightDown or ui.mbMiddleDown:
    if ui.activeItem == 0 and ui.hotItem == 0:
      # LMB was pressed outside of any widget. We need to mark this as
      # a separate state so we can't just "drag into" a widget while the LMB
      # is being depressed and activate it
      ui.activeItem = -1
  else:
    if ui.activeItem != 0:
      # If the LMB was released inside the active widget, that has already
      # been handled at this point--we're just clearing the active item here.
      # This also takes care of the case when the LMB was depressed inside the
      # widget but released outside of it.
      ui.activeItem = 0

  # Decrement remaining frames counter
  if ui.framesLeft > 0: dec(ui.framesLeft)

  vg.endFrame()

# }}}
# {{{ shouldRenderNextFrame*()
proc shouldRenderNextFrame*(): bool =
  alias(ui, g_uiState)
  ui.framesLeft > 0

# }}}
# {{{ nvgContext*()
proc nvgContext*(): NVGContext =
  g_nvgContext

# }}}

# {{{ Test API
when defined(koiTest):
  proc testDrawCommands*(): string =
    # Describes the draw commands of the last frame
    for layer, dl in g_drawLayers:
      let commands = $dl
      if commands != "":
        result &= $layer & "\n" & commands.strip().indent(2) & "\n"

  proc testReset*() =
    # Resets all UI state except for the scale factor
    let scale = g_uiState.scale
    g_uiState = UIState(scale: scale)

    g_nextIdString  = ""
    g_testMouseX    = -1000
    g_testMouseY    = -1000
    g_testTime      = 100
    g_testClipboard = ""

    clearCharBuf()
    clearEventBuf()

  proc testMoveMouse*(x, y: float) =
    # Coordinates are in virtual pixels
    g_testMouseX = x * g_uiState.scale
    g_testMouseY = y * g_uiState.scale

  proc testAdvanceTime*(seconds: float) = g_testTime += seconds

  proc testEvent*(ev: Event) = discard g_eventBuf.write(ev)

  proc testHoldKey*(key: Key, down: bool) =
    # Only updates the key's state; doesn't generate any events
    g_uiState.keyStates[ord(key)] = down

  proc testTypeText*(s: string) =
    for r in s.runes: charCb(nil, r)

# }}}

# }}}

# vim: et:ts=2:sw=2:fdm=marker
