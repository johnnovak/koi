# Text fields

import std/options

import glfw

import ../harness
import common
import koi

# {{{ Text field editing
proc textFieldEditScenes() =
  const
    Ctrl      = {mkCtrl}
    Shift     = {mkShift}
    CtrlShift = {mkCtrl, mkShift}

  var
    text   = "One two, three_4 five"
    second = "Second"
    third  = "Third"

  proc ui() =
    koi.textField(10, 10, 150, 22, text)
    koi.textField(10, 40, 150, 22, second)
    koi.rawTextField(10, 70, 150, 22, third)

  # The default shortcuts depend on the platform
  koi.setShortcuts(smLinux)

  uiScene("textfield-keys", ui)
  click(20, 20)
  key(keyHome)
  key(keyRight, Ctrl);          shot("next-word")
  key(keyRight, Ctrl)
  key(keyRight, CtrlShift);     shot("select-next-word")
  key(keyLeft);                 shot("selection-start")
  key(keyLeft, CtrlShift);      shot("select-prev-word")
  key(keyRight);                shot("selection-end")
  key(keyRight, Shift)
  key(keyRight, Shift)
  key(keyLeft, Shift);          shot("select-chars")
  key(keyBackspace);            shot("delete-selection")
  key(keyDelete)
  key(keyBackspace);            shot("delete-chars")
  key(keyDelete, Ctrl);         shot("delete-next-word")
  key(keyBackspace, Ctrl);      shot("delete-prev-word")
  typeText("six seven")
  key(keyLeft, Ctrl)
  key(keyEnd, CtrlShift);       shot("select-to-end")
  key(keyC, Ctrl)
  key(keyHome, CtrlShift);      shot("select-to-start")
  key(keyHome, Ctrl)
  key(keyV, Ctrl);              shot("pasted")
  key(keyA, Ctrl)
  key(keyX, Ctrl);              shot("cut")
  key(keyV, Ctrl)
  key(keyLeft, Ctrl)
  key(keyDelete, CtrlShift);    shot("delete-to-end")
  key(keyBackspace, CtrlShift); shot("delete-to-start")

  key(keyEscape); frame()
  shot("cancelled")

  click(20, 20)
  key(keyTab);        frame(); shot("tab")
  key(keyTab);        frame(); shot("tab-raw")
  key(keyTab, Shift); frame(); shot("shift-tab")

  text = "Look behind you! A three-headed monkey!"

  uiScene("textfield-mouse", ui)
  click(20, 20); wait(1)
  moveTo(40, 20);  press(); shot("cursor")
  moveTo(70, 20);  shot("select")
  moveTo(20, 20);  shot("select-backwards")
  moveTo(140, 20); frame()
  moveTo(160, 20)
  for _ in 1..8: wait(0.2)
  shot("scroll-right")
  moveTo(120, 20)
  moveTo(20, 20); frame()
  moveTo(5, 20)
  for _ in 1..8: wait(0.2)
  shot("scroll-left")
  moveTo(60, 20); frame()
  release();      shot("released")

  wait(1)
  click(80, 20)
  press()
  moveTo(100, 20); shot("double-click")
  release();       shot("double-click-released")

  # The change is kept when clicking somewhere else
  typeText("X")
  click(300, 300); shot("click-outside")

  koi.setShortcuts(DefaultShortcutMode)

# }}}
# {{{ Text field constraints
proc constraintScenes() =
  const
    Length = TextFieldConstraint(
      kind:   tckString,
      minLen: 3,
      maxLen: 6.Natural.some
    )
    Range = TextFieldConstraint(kind: tckInteger, minInt: 10, maxInt: 50)

  var
    text   = "Text"
    number = "20"

  proc ui() =
    koi.textField(10, 10, 150, 22, text, constraint=Length.some)
    koi.textField(10, 40, 150, 22, number, constraint=Range.some)

  proc enter(x, y: float, s: string) =
    click(x, y)
    key(keyBackspace)
    typeText(s)
    key(keyEnter); frame()

  uiScene("constraints", ui)
  enter(20, 20, "12345678"); shot("too-long")
  enter(20, 20, "ab");       shot("too-short")
  enter(20, 20, "  abc ");   shot("stripped")
  enter(20, 50, "9");        shot("too-small")
  enter(20, 50, "51");       shot("too-large")
  enter(20, 50, "+042");     shot("valid")
  enter(20, 50, "abc");      shot("not-a-number")

# }}}
# {{{ Double-click timing
proc doubleClickScenes() =
  var text = "One two three"

  proc ui() =
    koi.textField(10, 10, 150, 22, text)

  uiScene("double-click", ui)
  click(50, 20)
  wait(1)
  click(50, 20)
  wait(0.3)
  click(50, 20); shot("normal-speed")

  wait(1)
  click(50, 20)
  wait(0.6)
  click(50, 20); shot("too-slow")

  wait(1)
  press()
  wait(2)
  release()
  click(50, 20); shot("after-long-press")

# }}}
# {{{ Minimum length of accented text
proc minLengthScenes() =
  const MinLength = TextFieldConstraint(
    kind:   tckString,
    minLen: 3,
    maxLen: 6.Natural.some
  )

  var text = "hello"

  proc ui() =
    koi.textField(10, 10, 150, 22, text, constraint=MinLength.some)

  uiScene("min-length", ui)
  click(20, 20)
  typeText("éé")
  key(keyEnter); frame(); shot("too-short")
  click(20, 20)
  typeText("ééé")
  key(keyEnter); frame(); shot("long-enough")

# }}}
# {{{ run*()
proc run*() =
  textFieldEditScenes()
  constraintScenes()
  doubleClickScenes()
  minLengthScenes()

# }}}

# vim: et:ts=2:sw=2:fdm=marker
