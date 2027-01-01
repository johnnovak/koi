# Drop-downs

import std/math
import std/strformat

import glfw
import nanovg

import ../harness
import common
import koi
import koi/drawlist

# {{{ Drop-downs
proc dropDownScenes() =
  var
    fruit = fBanana
    d1    = 0
    d2    = 2

  var items: seq[string]
  for i in 1..30: items.add(fmt"Item number {i}")

  proc ui() =
    koi.dropDown(10, 10, 110, 22, fruit, tooltip="Fruit")
    koi.dropDown(150, 10, 110, 22, items, d1)
    koi.dropDown(300, 10, 110, 22, items, d2, disabled=true)
    discard koi.button(10, 60, 110, 22, "Underneath")

  uiScene("dropdown", ui)
  shot("closed")
  moveTo(20, 20);   shot("hover")
  press();          shot("open")
  release()
  moveTo(60, 75);   shot("item-hover")
  press();          frame()
  shot("selected")
  release()

  click(200, 20);   frame()
  shot("long-open")
  moveTo(200, 100); shot("long-item-hover")
  scroll(-5);       shot("long-scrolled")
  moveTo(266, 100); shot("long-scrollbar-hover")

# }}}
# {{{ Drop-down size
proc dropDownSizeScenes() =
  var
    a = 0
    b = 0
    c = 9

  var items: seq[string]
  for i in 1..10: items.add(fmt"Item number {i}")

  proc ui() =
    let y = koi.winHeight()

    # Fits above, doesn't fit in either direction (more space below, then more
    # space above)
    koi.dropDown(10,  y-40, 110, 22, items, a)
    koi.dropDown(130, y*0.5 - 40, 110, 22, items, b)
    koi.dropDown(250, y*0.5 + 20, 110, 22, items, c)

  proc open(x, y: float) =
    click(x, y); frame()

  uiScene("dropdown-size", ui)
  let y = koi.winHeight()

  open(20, y-30);  shot("above")
  key(keyEscape);  frame()
  shot("escape")

  open(140, y*0.5 - 30);    shot("cropped-below")
  scroll(-20)
  moveTo(140, y*0.5 + 10);  shot("cropped-below-scrolled")
  press(); release();       shot("cropped-below-selected")

  open(260, y*0.5 + 30);    shot("cropped-above")
  moveTo(260, y*0.5 - 10);  shot("cropped-above-hover")
  moveTo(20, 20);           shot("moved-away")

# }}}
# {{{ run*()
proc run*() =
  dropDownScenes()
  dropDownSizeScenes()

# }}}

# vim: et:ts=2:sw=2:fdm=marker
