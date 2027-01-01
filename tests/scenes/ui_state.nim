# The UI state

import std/strformat

import glfw

import ../harness
import common
import koi

# {{{ Rendering more frames
proc framesLeftScenes() =
  var frames = 0

  proc ui() =
    koi.label(10, 10, 200, 22, fmt"{frames} more frames rendered")

  uiScene("frames-left", ui)
  while koi.shouldRenderNextFrame(): frame()

  koi.setFramesLeft(3)
  while koi.shouldRenderNextFrame():
    frame()
    inc(frames)
  shot("normal")

# }}}
# {{{ UI state
proc uiStateScenes() =
  var
    dialog  = false
    hitClip = false
    fruit   = fOrange

  proc ui() =
    koi.dropDown(10, 70, 100, 22, fruit)

    if hitClip: koi.setHitClip(120, 70, 50, 22)
    discard koi.button(120, 70, 100, 22, "Button")
    if hitClip: koi.resetHitClip()

    # The state of the widgets above
    let state = fmt"hot {koi.hasHotItem()}, active {koi.hasActiveItem()}, " &
                fmt"captured {koi.focusCaptured()}, " &
                fmt"dialog {koi.isDialogOpen()}"

    let buttons = fmt"left {koi.mbLeftDown()}, right {koi.mbRightDown()}, " &
                  fmt"middle {koi.mbMiddleDown()}"

    koi.label(10, 10, 400, 22, state)
    koi.label(10, 40, 400, 22, buttons)

    if dialog:
      koi.beginDialog(200, 100, "Dialog")
      koi.endDialog()

  uiScene("ui-state", ui)
  shot("normal")
  moveTo(200, 80);              shot("hot")
  press();                      shot("active")
  release()
  queueButton(pressed=true,  button=mbRight);  shot("right-button")
  queueButton(pressed=false, button=mbRight);  frame()
  queueButton(pressed=true,  button=mbMiddle); shot("middle-button")
  queueButton(pressed=false, button=mbMiddle); frame()

  hitClip = true;               shot("outside-hit-clip")
  moveTo(130, 80);              shot("inside-hit-clip")

  click(20, 80); frame();       shot("drop-down")
  key(keyEscape)
  dialog = true; frame();       shot("dialog")

# }}}
# {{{ run*()
proc run*() =
  framesLeftScenes()
  uiStateScenes()

# }}}

# vim: et:ts=2:sw=2:fdm=marker
