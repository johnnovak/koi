# Tooltips

import ../harness
import common
import koi

# {{{ Tooltip
proc tooltipScenes() =
  proc ui() =
    discard koi.button(10, 10, 110, 22, "Short", tooltip="Short tooltip")
    discard koi.button(10, 40, 110, 22, "Long", tooltip=LongText)
    koi.label(10, 100, 200, 22, "Underneath")

  uiScene("tooltip", ui)
  moveTo(20, 20)
  wait(0.1); wait(0.5); frame()
  shot("short")
  moveTo(20, 50); frame(); frame()
  shot("long")
  moveTo(300, 300)
  wait(0.2)
  wait(0.2)
  shot("fading")

  proc trailingNewlineUI() =
    discard koi.button(10, 10, 110, 22, "Newline",
                       tooltip="First line\n\nThird line\n")

  uiScene("tooltip-newline", trailingNewlineUI)
  moveTo(20, 20)
  wait(0.1); wait(0.5); frame()
  shot("shown")

# }}}
# {{{ Tooltip timing
proc tooltipTimingScenes() =
  proc ui() =
    discard koi.button(10, 10, 110, 22, "First", tooltip="First tooltip")
    discard koi.button(10, 40, 110, 22, "Second", tooltip="Second tooltip")

  uiScene("tooltip-timing", ui)
  moveTo(20, 20)
  wait(0.3);                shot("delay")
  # Moving the cursor restarts the delay
  moveTo(30, 20)
  wait(0.3);                shot("delay-restarted")
  wait(0.2); frame();       shot("shown")
  moveTo(200, 200);         shot("fade-out-delay")
  # There's no delay if another tooltip is still visible
  moveTo(20, 50); frame();  shot("other-widget")
  press();                  shot("hidden-by-press")
  release()

  moveTo(20, 20)
  wait(0.5); frame()
  moveTo(200, 200)
  wait(0.2); wait(0.2);     shot("fading")
  wait(0.3);                shot("faded")

# }}}
# {{{ Leaving a widget when its tooltip is due
proc tooltipDueScenes() =
  proc ui() =
    discard koi.button(10, 10, 110, 22, "First", tooltip="First tooltip")
    discard koi.button(10, 40, 110, 22, "Second", tooltip="Second tooltip")

  uiScene("tooltip-due", ui)
  moveTo(20, 20)
  wait(0.5); frame()
  moveTo(300, 200)
  for _ in 1..4: wait(0.3)

  # The second tooltip isn't drawn yet when it becomes due
  moveTo(20, 50)
  wait(0.5)
  moveTo(300, 200); shot("left")

# }}}
# {{{ run*()
proc run*() =
  tooltipScenes()
  tooltipTimingScenes()
  tooltipDueScenes()

# }}}

# vim: et:ts=2:sw=2:fdm=marker
