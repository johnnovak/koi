# Text areas

import std/options
import std/strformat
import std/strutils

import glfw

import ../harness
import common
import koi

# {{{ Text area editing
proc textAreaEditScenes() =
  const
    Ctrl      = {mkCtrl}
    Shift     = {mkShift}
    CtrlShift = {mkCtrl, mkShift}

    Text = "One two three four five\n\nsix seven eight nine ten eleven " &
           "twelve\nthirteen"

  var
    area = Text
    text = "Text"

  proc ui() =
    koi.textArea(10, 10, 180, 70, area)
    koi.textField(10, 90, 180, 22, text)

  koi.setShortcuts(smLinux)

  uiScene("textarea-keys", ui)
  shot("normal")
  click(50, 20)
  key(keyHome)
  key(keyRight, Ctrl);          shot("next-word")
  key(keyDown);                 shot("empty-line")
  key(keyDown);                 shot("below-empty-line")
  key(keyDown)
  key(keyDown);                 shot("last-line")
  key(keyUp, Shift);            shot("select-up")
  key(keyPageUp, Shift);        shot("select-page-up")
  key(keyHome, CtrlShift);      shot("select-to-start")
  key(keyEnd, Ctrl);            shot("end")
  key(keyPageUp);               shot("page-up")
  key(keyHome, Ctrl)
  key(keyEnd, Shift);           shot("select-to-line-end")
  key(keyC, Ctrl)
  key(keyEnd)
  key(keyEnter, Shift);         shot("new-line")
  key(keyV, Ctrl);              shot("pasted")
  key(keyHome, Shift);          shot("select-to-line-start")
  key(keyX, Ctrl);              shot("cut")
  key(keyV, Ctrl)
  key(keyLeft, Ctrl)
  key(keyBackspace, CtrlShift); shot("delete-to-line-start")
  key(keyHome, Shift)
  key(keyEnd, Shift)
  key(keyDelete, CtrlShift);    shot("delete-selection")
  key(keyA, Ctrl)
  typeText("New");              shot("replaced")
  key(keyTab); frame();         shot("tab")
  key(keyTab, Shift); frame();  shot("shift-tab")

  area = Text

  uiScene("textarea-mouse", ui)
  click(50, 20); wait(1)
  moveTo(40, 20);  press(); shot("cursor")
  moveTo(70, 20);  shot("select")
  moveTo(90, 60);  shot("select-lines")
  moveTo(90, 100)
  for _ in 1..3: frame()
  shot("scroll-down")
  moveTo(60, 20)
  for _ in 1..3: frame()
  shot("scroll-up")
  release(); shot("released")

  wait(1)
  click(80, 20)
  press()
  moveTo(100, 60); shot("double-click")
  release();       shot("double-click-released")

  typeText("X")
  click(300, 300); shot("click-outside")

  koi.setShortcuts(DefaultShortcutMode)

# }}}
# {{{ Scroll bars of several text areas
proc scrollBarIdScenes() =
  var
    area1 = LongText
    area2 = LongText
    area3 = LongText

  proc ui() =
    koi.setNextId("area1")
    koi.textArea(10, 10, 180, 80, area1)
    koi.setNextId("area2")
    koi.textArea(10, 100, 180, 80, area2)

    koi.beginScrollView(210, 10, 200, 170)
    koi.label(10, 10, 100, 22, "Scroll view")
    koi.textArea(10, 40, 160, 80, area3)
    koi.endScrollView(height=300)

  uiScene("scrollbar-id", ui)
  drag(184, 110, 184, 130); shot("second-area")
  release()
  drag(404, 20, 404, 40);   shot("scroll-view")
  release()

# }}}
# {{{ New lines in text areas
proc newLineScenes() =
  const
    Shift     = {mkShift}
    MaxLength = TextAreaConstraint(maxLen: 3.Natural.some)

  var
    area = "One two three"
    full = "abc"

  proc ui() =
    koi.textArea(10, 10, 150, 60, area)
    koi.textArea(10, 80, 150, 60, full, constraint=MaxLength.some)

  koi.setShortcuts(smLinux)

  uiScene("new-line", ui)
  click(20, 20)
  key(keyHome)
  for _ in 1..3: key(keyRight)
  for _ in 1..4: key(keyRight, Shift)
  key(keyEnter, Shift);  shot("replaces-selection")
  key(keyTab); frame()
  key(keyEnd)
  key(keyEnter, Shift);  shot("max-length")

  koi.setShortcuts(DefaultShortcutMode)

# }}}
# {{{ Deleting in an empty text area
proc emptyTextAreaScenes() =
  const CtrlShift = {mkCtrl, mkShift}

  var area = ""

  proc ui() =
    koi.textArea(10, 10, 150, 60, area)

  koi.setShortcuts(smLinux)

  uiScene("empty-textarea", ui)
  click(20, 20)
  key(keyBackspace, CtrlShift); shot("delete-to-line-start")
  key(keyDelete, CtrlShift);    shot("delete-to-line-end")

  koi.setShortcuts(DefaultShortcutMode)

# }}}
# {{{ Clicking on the last character
proc lastCharScenes() =
  var area = "MMMM"

  proc ui() =
    koi.textArea(10, 10, 150, 60, area)

  uiScene("last-char", ui)
  click(20, 20)
  wait(1)
  click(64, 20); shot("right-half")
  wait(1)
  click(58, 20); shot("left-half")

# }}}
# {{{ Cursor column of text areas
proc cursorColumnScenes() =
  var area = "The first long line\nThe second long line\nThe third line"

  proc ui() =
    koi.textArea(10, 10, 180, 80, area)

  uiScene("cursor-column", ui)
  click(120, 22)
  key(keyDown);    shot("down")
  click(300, 200)
  wait(1)
  click(20, 22)
  key(keyDown);    shot("down-after-click")

# }}}
# {{{ Scroll bar while editing a text area
proc textAreaScrollBarScenes() =
  var area = LongText

  proc ui() =
    koi.textArea(10, 10, 180, 80, area)

  uiScene("textarea-scrollbar", ui)
  click(50, 30)
  wait(1)
  drag(184, 20, 184, 40); shot("drag")
  release()
  typeText("X");          shot("type-after-drag")

  # The thumb doesn't react while text is being selected
  wait(1)
  drag(50, 40, 184, 60);  shot("select-over-scrollbar")
  moveTo(184, 30);        shot("select-up")
  release()

# }}}
# {{{ Mouse wheel over the scroll bar of text areas
proc textAreaWheelScenes() =
  var area = LongText

  proc ui() =
    koi.textArea(10, 10, 180, 80, area)

  uiScene("textarea-wheel", ui)
  moveTo(184, 50); scroll(-1); shot("over-scrollbar")
  moveTo(50, 50);  scroll(-1); shot("over-text")

# }}}
# {{{ Wrapping of the last character
proc wrapLastCharScenes() =
  var
    areas: array[4, string]
    label = getDefaultLabelStyle()

  for i, a in areas.mpairs:
    for _ in 1..i+9: a.add("a")

  label.multiLine = true

  proc ui() =
    for i, a in areas.mpairs:
      let y = 10 + i.float*60

      koi.setNextId(fmt"area{i}")
      koi.textArea(10, y, 100, 50, a)
      koi.label(150, y, 80, 50, a, style=label)

  uiScene("wrap-last-char", ui)
  shot("normal")

# }}}
# {{{ Scrolling a single row to the end
proc singleRowScenes() =
  var area = "A\n"

  proc ui() =
    koi.textArea(10, 10, 180, 34, area)

  uiScene("textarea-single-row", ui)
  click(12, 27)
  wait(1)
  drag(184, 15, 184, 43); shot("drag-to-end")
  release()
  typeText("X");          shot("type-after-drag")

# }}}
# {{{ Very long rows
proc longRowScenes() =
  var
    area  = "i".repeat(5000)
    style = getDefaultTextAreaStyle()

  style.text.fontSize = 1

  proc ui() =
    koi.textArea(10, 10, 5000, 80, area, style=style)

  koi.setShortcuts(smLinux)

  uiScene("textarea-long-row", ui)
  click(150, 20)
  wait(1)
  key(keyEnd, {mkCtrl})
  key(keyLeft, {mkShift}); shot("select-last-char")

  koi.setShortcuts(DefaultShortcutMode)

# }}}
# {{{ Text areas with no room for a row
proc shortTextAreaScene() =
  var text = "One\nTwo\nThree"

  proc ui() =
    koi.textArea(10, 10, 100, 20, text)

  uiScene("short-textarea", ui)
  shot("normal")
  click(20, 20)
  key(keyDown); key(keyDown)
  shot("last-row")
  key(keyEscape)

# }}}
# {{{ Clicking above the first row
proc clickAboveTextScenes() =
  var
    area  = LongText
    style = getDefaultTextAreaStyle()

  style.textPadTop = 40

  proc ui() =
    koi.textArea(10, 10, 180, 130, area, style=style)

  uiScene("textarea-click-above-text", ui)
  moveTo(50, 80); scroll(-5); shot("scrolled")
  click(50, 15);              shot("clicked")

# }}}
# {{{ Shortcuts on macOS
proc macShortcutScenes() =
  const
    Alt       = {mkAlt}
    Ctrl      = {mkCtrl}
    Shift     = {mkShift}
    CtrlShift = {mkCtrl, mkShift}

  var area = "One two three\nFour five six\nSeven eight"

  proc ui() =
    koi.textArea(10, 10, 180, 80, area)

  # Places the cursor in the middle of the second line
  proc start() =
    wait(1)
    click(60, 40)

  koi.setShortcuts(smMac)

  uiScene("mac-shortcuts", ui)
  click(60, 40)
  start(); key(keyLeft, Alt);    shot("previous-word")
  start(); key(keyRight, Alt);   shot("next-word")
  start(); key(keyA, Ctrl);      shot("line-start")
  start(); key(keyE, Ctrl);      shot("line-end")
  start(); key(keyA, CtrlShift); shot("select-to-line-start")
  start(); key(keyE, CtrlShift); shot("select-to-line-end")
  start(); key(keyHome);         shot("text-start")
  start(); key(keyEnd);          shot("text-end")
  start(); key(keyHome, Shift);  shot("select-to-text-start")
  start(); key(keyEnd, Shift);   shot("select-to-text-end")

  # Option with the keypad types digits on macOS
  start(); queueKey(keyKp4, Alt); typeText("4"); shot("keypad-digit")

  koi.setShortcuts(DefaultShortcutMode)

# }}}
# {{{ run*()
proc run*() =
  textAreaEditScenes()
  scrollBarIdScenes()
  newLineScenes()
  emptyTextAreaScenes()
  lastCharScenes()
  cursorColumnScenes()
  textAreaScrollBarScenes()
  textAreaWheelScenes()
  wrapLastCharScenes()
  singleRowScenes()
  longRowScenes()
  shortTextAreaScene()
  clickAboveTextScenes()
  macShortcutScenes()

# }}}

# vim: et:ts=2:sw=2:fdm=marker
