# Drop-downs

import std/math
import std/strformat

import glfw
import nanovg

import ../harness
import common
import koi
import koi/drawlist
import koi/renderer/nanovg as renderer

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
# {{{ Padding of drop-downs
proc dropDownPaddingScenes() =
  const
    ItemHeight = 22.0
    Padding    = 7.0
    ListY      = 10 + ItemHeight

  var selected = 0

  var items: seq[string]
  for i in 1..30: items.add(fmt"Item number {i}")

  proc ui() =
    koi.dropDown(10, 10, 110, ItemHeight, items, selected)

  uiScene("dropdown-padding", ui)

  # The list ends 10 pixels above the bottom of the window at most
  let
    numItems = floor((koi.winHeight() - ListY - 10 - Padding*2) / ItemHeight)
    bottomY  = ListY + Padding + numItems*ItemHeight + 3

  click(20, 20);       frame()
  moveTo(20, bottomY); shot("hover")
  press(); release();  shot("selected")

  click(20, 20);       frame()
  scroll(-100)
  moveTo(20, bottomY); shot("scrolled-hover")
  press(); release();  shot("scrolled-selected")

# }}}
# {{{ Quick clicks on the scroll bar of drop-downs
proc dropDownQuickClickScenes() =
  var selected = 0

  var items: seq[string]
  for i in 1..30: items.add(fmt"Item number {i}")

  proc ui() =
    koi.dropDown(10, 10, 110, 22, items, selected)

  uiScene("dropdown-quick-click", ui)
  click(20, 20); frame()
  moveTo(126, koi.winHeight() - 30)
  for i in 1..2:
    queueButton(pressed=true)
    queueButton(pressed=false)
    frame(); frame()
    shot(fmt"scrolled-{i}")

# }}}
# {{{ Alignment of drop-down lists
proc dropDownAlignScenes() =
  let items = @["A much longer item", "B"]

  var
    centred = 0
    right   = 0

  var style = getDefaultDropDownStyle()
  style.itemList.align = haRight

  proc ui() =
    koi.dropDown(200, 10, 60, 22, items, centred)
    koi.dropDown(200, 100, 60, 22, items, right, style=style)

  uiScene("dropdown-align", ui)
  click(210, 20);  frame(); shot("centred")
  key(keyEscape);  frame()
  click(210, 110); frame(); shot("right")

# }}}
# {{{ Font of drop-down items
proc dropDownFontScenes() =
  var selected = 0

  var style = getDefaultDropDownStyle()
  style.itemList.item.label.fontFace = "sans"
  style.itemList.item.label.fontSize = 18.0

  proc ui() =
    koi.dropDown(10, 10, 60, 24, @["A long item, mmmmmmmm", "B"], selected,
                 style=style)

  uiScene("dropdown-font", ui)
  click(20, 20); frame()
  shot("open")

# }}}
# {{{ run*()
proc run*() =
  dropDownScenes()
  dropDownSizeScenes()
  dropDownPaddingScenes()
  dropDownQuickClickScenes()
  dropDownAlignScenes()
  dropDownFontScenes()

# }}}

# vim: et:ts=2:sw=2:fdm=marker
