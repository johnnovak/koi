# What text fields and text areas have in common

import std/options
import std/strformat

import glfw

import ../harness
import common
import koi

# {{{ Text
proc textScenes() =
  var
    t1 = "Some text"
    t2 = "Look behind you! A three-headed monkey! And quite a long text"
    t3 = "Raw text"
    t4 = "Disabled"

    empty = ""
    area  = LongText

  proc ui() =
    koi.textField(10, 10, 150, 22, t1, tooltip="Text field")
    koi.textField(10, 40, 150, 22, t2)
    koi.rawTextField(10, 70, 150, 22, t3)
    koi.textField(10, 100, 150, 22, t4, disabled=true)
    koi.textField(10, 130, 150, 22, empty)
    koi.textArea(200, 10, 220, 180, area)

  uiScene("text", ui)
  shot("normal")
  moveTo(20, 20);   shot("hover")
  click(20, 20);    shot("edit-all-selected")
  key(keyRight);    shot("edit-cursor-end")
  typeText("é!")
  shot("edit-typed")
  key(keyHome);     shot("edit-cursor-home")
  key(keyEnter);    frame()
  click(20, 50);    shot("edit-long")
  key(keyRight);    shot("edit-long-end")
  key(keyEscape);   frame()
  click(20, 80);    shot("edit-raw")
  key(keyEscape);   frame()
  click(20, 140);   shot("edit-empty")
  key(keyEscape);   frame()
  moveTo(250, 60);  shot("area-hover")
  click(250, 60);   shot("area-edit")
  key(keyDown, {mkShift})
  key(keyDown, {mkShift}); shot("area-selection")
  scroll(-3);       shot("area-scrolled")
  moveTo(414, 100); shot("area-scrollbar-hover")
  moveTo(250, 60)
  key(keyEscape);   shot("area-done")

  # Rows that end with a newline or a multi-byte character
  var
    newline   = "One\n\nThree\n"
    multiByte = "Café"
    longWord  = "éééééééééééééééééééééééééééééé"
    emptyArea = ""

  proc rowEndsUI() =
    koi.textArea(10,  10,  200, 100, newline)
    koi.textArea(230, 10,  200, 100, multiByte)
    koi.textArea(10,  130, 200, 100, longWord)
    koi.textArea(230, 130, 200, 100, emptyArea)

  uiScene("text-rows", rowEndsUI)
  shot("normal")
  click(100, 90);  key(keyA, SelectAllMods); shot("newline")
  key(keyEscape);  frame()
  click(400, 30);  shot("multi-byte")
  typeText("é");   shot("multi-byte-typed")
  key(keyEscape);  frame()
  click(100, 150); shot("long-word")
  key(keyEscape);  frame()
  click(300, 150); shot("empty")
  scroll(-1);      shot("empty-scrolled")

  # Rows that are narrower than a single character
  var narrow = "WW\nW"

  proc narrowUI() =
    koi.textArea(10, 10, 20, 100, narrow)

  uiScene("text-narrow", narrowUI)
  shot("normal")

# }}}
# {{{ Text editing shortcuts
proc shortcutScenes() =
  const
    Text     = "One two three"
    LongWord = "Abcdefghijklmnopqrstuvwxyz"

  var
    text = Text
    area = LongText

  proc ui() =
    koi.textField(10, 10, 150, 22, text)
    koi.textArea(200, 10, 300, 180, area)

  proc test(mode: ShortcutMode,
            lineStart, lineEnd, deleteToLineEnd: KeyShortcut) =

    let name = $mode

    text = Text
    area = LongText

    koi.setShortcuts(mode)

    uiScene("shortcuts-" & name, ui)
    click(20, 20)
    key(lineStart.key, lineStart.mods);             shot("line-start")
    key(lineEnd.key, lineEnd.mods);                 shot("line-end")
    key(lineStart.key, lineStart.mods + {mkShift}); shot("select-to-start")
    key(keyEscape); frame()

    click(250, 30)
    key(keyPageDown);            shot("page-down")
    key(keyPageUp);              shot("page-up")
    key(keyPageDown, {mkShift}); shot("select-page-down")
    key(keyEscape); frame()

    area = "One two\nThree"

    click(250, 30)
    key(lineStart.key, lineStart.mods)
    for _ in 1..3: key(keyRight)

    key(deleteToLineEnd.key, deleteToLineEnd.mods); shot("delete-to-line-end")
    key(keyEscape); frame()

    # Selecting to the end of a row that's wrapped inside of a word
    area = LongWord & LongWord & LongWord

    click(250, 30)
    key(lineStart.key, lineStart.mods)
    key(lineEnd.key, lineEnd.mods + {mkShift}); shot("select-to-wrapped-end")
    key(keyBackspace);                          shot("delete-wrapped-row")
    key(keyEscape); frame()

  test(smMac, lineStart=mkKeyShortcut(keyLeft, {mkSuper}),
              lineEnd=mkKeyShortcut(keyRight, {mkSuper}),
              deleteToLineEnd=mkKeyShortcut(keyDelete, {mkSuper}))

  test(smWindows, lineStart=mkKeyShortcut(keyHome),
                  lineEnd=mkKeyShortcut(keyEnd),
                  deleteToLineEnd=mkKeyShortcut(keyDelete, {mkCtrl, mkShift}))

  koi.setShortcuts(DefaultShortcutMode)

# }}}
# {{{ Pasting an empty string
proc emptyPasteScenes() =
  const Ctrl = {mkCtrl}

  var
    text = "Text"
    area = "Text area"

  proc ui() =
    koi.textField(10, 10, 150, 22, text)
    koi.textArea(10, 40, 150, 60, area)

  koi.setShortcuts(smLinux)

  uiScene("paste-empty", ui)
  click(20, 20)
  key(keyV, Ctrl);      shot("text-field")
  key(keyTab); frame()
  key(keyV, Ctrl);      shot("text-area")

  koi.setShortcuts(DefaultShortcutMode)

# }}}
# {{{ Replacing text at the maximum length
proc maxLengthScenes() =
  const
    FieldLength = TextFieldConstraint(kind: tckString, maxLen: 5.Natural.some)
    AreaLength  = TextAreaConstraint(maxLen: 5.Natural.some)

  var
    text = "hello"
    area = "hello"

  proc ui() =
    koi.textField(10, 10, 150, 22, text, constraint=FieldLength.some)
    koi.textArea(10, 40, 150, 60, area, constraint=AreaLength.some)

  koi.setShortcuts(smLinux)

  uiScene("max-length", ui)
  click(20, 20)
  typeText("a");         shot("text-field-replaced")
  typeText("bcdef");     shot("text-field-full")

  key(keyTab); frame()
  key(keyA, {mkCtrl})
  typeText("a");         shot("text-area-replaced")
  typeText("bcdef");     shot("text-area-full")

  koi.setShortcuts(DefaultShortcutMode)

# }}}
# {{{ Quick clicks on text fields
proc quickClickScenes() =
  var
    text   = "Some text"
    area   = "Text area"
    clicks = 0

  proc ui() =
    koi.textField(10, 10, 150, 22, text)
    koi.textArea(10, 40, 150, 60, area)

    if koi.button(10, 110, 150, 22, "Button"): inc(clicks)
    koi.label(170, 110, 100, 22, fmt"Clicks: {clicks}")

  # The release is still in the queue when the press is handled
  proc quickClick(x, y: float) =
    moveTo(x, y)
    queueButton(pressed=true)
    queueButton(pressed=false)
    frame(); frame()

  uiScene("quick-click", ui)
  quickClick(50, 20)
  key(keyRight)
  moveTo(20, 20);     shot("text-field")
  quickClick(20, 200)
  click(20, 120);     shot("button")

  quickClick(50, 50)
  moveTo(20, 50);     shot("text-area")
  quickClick(20, 200)
  click(20, 120);     shot("button-again")

# }}}
# {{{ Long texts
proc longTextScenes() =
  var text, area: string

  for _ in 1..1000:
    text.add("word ")
    area.add("word ")

  proc ui() =
    koi.textField(10, 10, 200, 22, text)
    koi.textArea(10, 40, 200, 80, area, disabled=true)
    koi.label(10, 130, 200, 22, fmt"Lengths: {text.len}, {area.len}")

  uiScene("long-text", ui)
  shot("normal")
  click(20, 20);           shot("editing")
  key(keyEscape); frame(); shot("cancelled")

# }}}
# {{{ Constraints without a maximum length
proc noMaxLengthScenes() =
  const MinLength = TextFieldConstraint(kind: tckString, minLen: 3)

  var
    text = "hello"
    area = "hello"

  proc ui() =
    koi.textField(10, 10, 150, 22, text, constraint=MinLength.some)
    koi.textArea(10, 40, 150, 60, area, constraint=TextAreaConstraint().some)

  uiScene("no-max-length", ui)
  click(20, 20)
  typeText("abcdef");    shot("text-field")
  key(keyTab); frame()
  typeText("abcdef");    shot("text-area")

# }}}
# {{{ Selecting after an empty selection
proc emptySelectionScenes() =
  const Shift = {mkShift}

  var
    text = "One two three"
    area = "One two three"

  proc ui() =
    koi.textField(10, 10, 150, 22, text)
    koi.textArea(10, 40, 150, 60, area)

  proc select() =
    key(keyHome)
    key(keyRight, Shift)
    key(keyLeft, Shift)
    for _ in 1..3: key(keyRight)
    key(keyLeft, Shift)

  koi.setShortcuts(smLinux)

  uiScene("empty-selection", ui)
  click(20, 20)
  select();             shot("text-field")
  key(keyTab); frame()
  select();             shot("text-area")

  koi.setShortcuts(DefaultShortcutMode)

# }}}
# {{{ Tab and disabled text fields
proc tabDisabledScenes() =
  const Shift = {mkShift}

  var
    first = "First"
    field = "Disabled"
    area  = "Disabled"
    last  = "Last"

  proc ui() =
    koi.textField(10, 10, 150, 22, first)
    koi.textField(10, 40, 150, 22, field, disabled=true)
    koi.textArea(10, 70, 150, 40, area, disabled=true)
    koi.textField(10, 120, 150, 22, last)

  uiScene("tab-disabled", ui)
  click(20, 20)
  key(keyTab); frame()
  typeText("Next");            shot("tab")
  key(keyTab, Shift); frame()
  typeText("Previous");        shot("shift-tab")

# }}}
# {{{ Cursor position after Tab
proc tabCursorScenes() =
  var
    text = "Text"
    area = LongText

  proc ui() =
    koi.textField(10, 10, 180, 22, text)
    koi.textArea(10, 40, 180, 80, area)

  uiScene("tab-cursor", ui)
  click(20, 20)
  moveTo(60, 60)
  key(keyTab); frame()
  shot("end-of-text")

# }}}
# {{{ run*()
proc run*() =
  textScenes()
  shortcutScenes()
  emptyPasteScenes()
  maxLengthScenes()
  quickClickScenes()
  longTextScenes()
  noMaxLengthScenes()
  emptySelectionScenes()
  tabDisabledScenes()
  tabCursorScenes()

# }}}

# vim: et:ts=2:sw=2:fdm=marker
