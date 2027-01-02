# What text fields and text areas have in common

import std/hashes
import std/options
import std/strutils
import std/tables
import std/unicode

import nanovg except TextRow   # clashes with Koi's

import koi/drawlist except Color   # clashes with NanoVG's
import koi/shapes
import koi/utils

import koi/core {.all.}
import koi/shortcuts {.all.}


# {{{ Common text functions

type TextEditResult = object
  text*:      string
  cursorPos*: Natural
  selection*: TextSelection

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
    let toInsert = fromClipboard()
    if toInsert != "":
      res = insertString(text, cursorPos, selection, toInsert, maxLen)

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

# vim: et:ts=2:sw=2:fdm=marker
