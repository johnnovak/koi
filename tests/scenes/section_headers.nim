# Section headers

import std/strformat

import glfw

import ../harness
import common
import koi

# {{{ Section headers
proc sectionHeaderScenes() =
  const ViewId = 1234

  var
    open1 = false
    open2 = false
    subs: array[4, bool]

  proc ui() =
    koi.beginScrollView(ViewId, x=10, y=10, w=250, h=100)

    var ap = DefaultAutoLayoutParams
    ap.itemsPerRow = 1
    ap.rowWidth    = 250
    initAutoLayout(ap)

    if koi.sectionHeader("First", open1):
      if koi.subSectionHeader("Sub 1", subs[0]): koi.label("Label 1")
      if koi.subSectionHeader("Sub 2", subs[1]): koi.label("Label 2")

    if koi.sectionHeader("Second", open2):
      if koi.subSectionHeader("Sub 3", subs[2]): koi.label("Label 3")
      if koi.subSectionHeader("Sub 4", subs[3]): koi.label("Label 4")

    koi.endScrollView()

    koi.label(280, 10, 100, 22, fmt"{koi.getScrollViewStartY(ViewId):.1f}")

  uiScene("section-header", ui)
  shot("closed")
  moveTo(50, 25);  press();   shot("pressed")
  moveTo(50, 200); release(); shot("released-outside")
  click(50, 25);          shot("open")
  click(50, 55);          shot("sub-open")
  click(50, 25);          shot("closed-again")

  # Ctrl opens all sub-headers of the section
  holdKey(keyLeftControl)
  moveTo(50, 60)
  press({mkCtrl})
  release({mkCtrl})
  releaseKey(keyLeftControl); frame()
  shot("all-open")

  koi.setScrollViewStartY(ViewId, 40);   shot("start-y")
  koi.setScrollViewStartY(ViewId, 1000); shot("start-y-too-large")

  # Scroll bar of the view
  koi.setScrollViewStartY(ViewId, 0)
  moveTo(255, 105); press()
  for _ in 1..3: wait(0.4)
  shot("track-click")
  release()

# }}}
# {{{ Tooltips of section headers
proc sectionHeaderTooltipScenes() =
  var
    open    = true
    subOpen = false

  proc ui() =
    koi.beginView(10, 10, 250, 200)

    var ap = DefaultAutoLayoutParams
    ap.itemsPerRow = 1
    ap.rowWidth    = 250
    initAutoLayout(ap)

    if koi.sectionHeader("Header", open, tooltip="Tooltip of the header"):
      discard koi.subSectionHeader("Sub-header", subOpen,
                                   tooltip="Tooltip of the sub-header")
    koi.endView()

  uiScene("section-header-tooltip", ui)
  moveTo(50, 25); wait(0.5); frame(); shot("header")
  moveTo(50, 55); wait(0.5); frame(); shot("sub-header")

# }}}
# {{{ run*()
proc run*() =
  sectionHeaderScenes()
  sectionHeaderTooltipScenes()

# }}}

# vim: et:ts=2:sw=2:fdm=marker
