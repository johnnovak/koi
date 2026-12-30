# The colour picker

import glfw
import nanovg

import ../harness
import common
import koi

# {{{ Colour picker
proc colorScenes() =
  var
    c1 = rgba(1.0, 0.5, 0.1, 0.6)
    c2 = rgb(0.1, 0.4, 0.9)

  proc ui() =
    koi.color(20, 20, 100, 22, c1)
    koi.color(20, 60, 100, 60.5, c2)

  uiScene("color", ui)
  shot("closed")
  click(40, 30);     frame()
  shot("rgb")

  # The popup moves up if it doesn't fit below the button, so its position
  # depends on the UI scale
  let (_, y) = koi.fitRectWithinWindow(w=180, h=311, ax=20, ay=20, aw=100,
                                       ah=22, haLeft)

  # Hue wheel
  moveTo(40, y+88);  press(); frame()
  shot("wheel-drag")
  release()
  # Triangle
  moveTo(110, y+88); press(); frame()
  shot("triangle-drag")
  release()
  moveTo(100, y+193); shot("mode-hover")
  click(105, y+193);  frame(); frame()
  shot("hsv")
  click(160, y+193);  frame(); frame()
  shot("hex")
  click(80, y+223);   frame()
  shot("hex-edit")

# }}}
# {{{ Colour picker editing
proc colorEditScenes() =
  var
    c1 = rgba(1.0, 0.5, 0.1, 0.6)
    c2 = rgb(0.1, 0.4, 0.9)

  proc ui() =
    koi.color(200, 20, 100, 22, c1)
    koi.color(310, 20, 100, 22, c2)

  koi.setShortcuts(smLinux)

  uiScene("color-copy", ui)
  moveTo(220, 30); key(keyC, {mkCtrl})
  moveTo(330, 30); key(keyV, {mkCtrl})
  shot("pasted")

  c2 = rgb(0.1, 0.4, 0.9)

  uiScene("color-edit", ui)
  click(220, 30); frame()

  # The top left corner of the popup, which is at another place if it doesn't
  # fit below the button
  let (x, y) = koi.fitRectWithinWindow(w=180, h=311, ax=199, ay=20, aw=102,
                                       ah=22, haLeft)

  # The centre of the colour wheel
  let
    cx = x + 90
    cy = y + 90

  moveTo(cx - 70, cy); press()
  moveTo(cx + 10, cy - 100); shot("wheel-drag-outside")
  moveTo(cx + 80, cy + 30);  shot("wheel-drag-right")
  release()

  moveTo(cx, cy); press()
  moveTo(cx - 100, cy);      shot("triangle-drag-left")
  moveTo(cx + 100, cy + 10); shot("triangle-drag-right")
  moveTo(cx - 10, cy + 100); shot("triangle-drag-below")
  moveTo(cx, cy - 150);      shot("triangle-drag-above")
  moveTo(cx + 5, cy + 5);    shot("triangle-drag-inside")
  release()

  # The button doesn't do anything outside of the wheel and the triangle
  moveTo(x + 20, y + 20); press()
  moveTo(cx, cy);            shot("drag-from-corner")
  release()

  # Hex mode
  click(x + 140, y + 189); frame(); frame()
  click(x + 60, y + 217);  frame()
  key(keyA, {mkCtrl})
  typeText("20c040")
  key(keyEnter); frame();    shot("hex-entered")

  moveTo(cx - 70, cy); press(); frame()
  shot("hex-wheel-drag")
  release()

  moveTo(x + 100, y + 287); press()
  moveTo(x + 50, y + 287);   shot("hex-alpha-drag")
  release()

  koi.setShortcuts(DefaultShortcutMode)

# }}}
# {{{ Entering hex colours
proc hexColorScenes() =
  var c = rgb(0.2, 0.3, 0.4)

  proc ui() =
    koi.color(20, 20, 100, 22, c)

  koi.setShortcuts(smLinux)

  uiScene("hex-color", ui)
  click(40, 30); frame()

  let (x, y) = koi.fitRectWithinWindow(w=180, h=311, ax=19, ay=20, aw=102,
                                       ah=22, haLeft)

  proc enter(s, name: string) =
    click(x + 60, y + 217); frame()
    key(keyA, {mkCtrl})
    typeText(s);            shot(name & "-typed")
    key(keyEnter); frame(); shot(name & "-entered")

  click(x + 140, y + 189); frame(); frame()
  enter("#FF8000", "hash")
  enter("zz",      "invalid")
  enter("12",      "incomplete")

  koi.setShortcuts(DefaultShortcutMode)

# }}}
# {{{ Pasting a colour without copying
proc pasteColorScenes() =
  var c = rgb(1.0, 0.5, 0.0)

  proc ui() =
    koi.color(20, 20, 100, 22, c)

  koi.setShortcuts(smLinux)

  uiScene("color-paste", ui)
  moveTo(40, 30)
  key(keyV, {mkCtrl}); shot("nothing-copied")

  koi.setShortcuts(DefaultShortcutMode)

# }}}
# {{{ run*()
proc run*() =
  colorScenes()
  colorEditScenes()
  hexColorScenes()
  pasteColorScenes()

# }}}

# vim: et:ts=2:sw=2:fdm=marker
