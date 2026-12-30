# Shared by the scenes

import glfw
import nanovg

import ../harness
import koi

proc uiScene*(name: string, ui: proc ()) =
  scene(name, proc () =
    koi.beginFrame()

    vg.beginPath()
    vg.rect(0, 0, koi.winWidth(), koi.winHeight())
    vg.fillColor(gray(0.3))
    vg.fill()

    ui()

    koi.endFrame()
  )

const DefaultShortcutMode* = when defined(windows):  smWindows
                             elif defined(macosx): smMac
                             else:                 smLinux

const SelectAllMods* = if DefaultShortcutMode == smMac: {mkSuper}
                       else: {mkCtrl}

const LongText* =
  "A merry little surge of electricity piped by automatic " &
  "alarm from the mood organ beside his bed awakened Rick Deckard.\n\n" &
  "Surprised—it always surprised him to find himself awake without prior " &
  "notice—he rose from the bed, stood up in his multicolored pajamas, and " &
  "stretched.\nNow, in her bed, his wife Iran opened her gray, unmerry " &
  "eyes, blinked, then groaned and shut her eyes again."

type Fruit* = enum
  fOrange = "Orange"
  fBanana = "Banana"
  fApple  = "Apple"

# Koi's templates must not use this instead of their own variables
proc ui*() {.used.} = discard

# vim: et:ts=2:sw=2:fdm=marker
