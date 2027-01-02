# Drives the example programs, clicking through all their widgets.
#
# Build with "nim demos", then run from the project root:
#
#   tests/bin/demos capture DIR
#   tests/bin/demos compare DIR [OUT]
#
# See harness.nim for the details.

import glfw

import harness
import koi

import ../examples/test as testdemo
import ../examples/palettetest
import ../examples/paneltest

# {{{ Widget test

proc runTestDemo() =
  testdemo.vg = harness.vg

  scene("test", testdemo.renderUI)
  shot("start")

  # Buttons
  moveTo(150, 111); shot("button-hover")
  press();          shot("button-down")
  release()
  moveTo(150, 171); shot("button-disabled")

  # Tooltip
  moveTo(150, 141); wait(0.1); wait(0.5)
  shot("tooltip")
  moveTo(300, 400); wait(0.2); wait(0.2)
  shot("tooltip-fading")
  wait(1); wait(1)

  # Scroll bars
  drag(157, 231, 200, 231); shot("horiz-scrollbar-drag")
  release()
  drag(331, 130, 331, 90);  shot("vert-scrollbar-drag")
  release()

  # Clicking on the track scrolls repeatedly
  moveTo(250, 291)
  press(); frame(); wait(0.4); wait(0.1); wait(0.1)
  shot("scrollbar-track-click")
  release()

  # Sliders
  drag(180, 351, 220, 351); shot("horiz-slider-drag")
  release()
  drag(180, 381, 150, 381); shot("inverted-slider-drag")
  release()
  drag(331, 560, 331, 500); shot("vert-slider-drag")
  release()

  # Typing a value into a slider
  click(180, 351); frame()
  shot("slider-edit")
  typeText("75.5");         shot("slider-edit-typed")
  queueKey(keyEnter);       shot("slider-edit-ending")
  shot("slider-edit-done")

  # Drop-downs
  click(150, 441);          shot("dropdown-open")
  moveTo(150, 510);         shot("dropdown-hover")
  click(150, 510);          shot("dropdown-selected")
  click(480, 441);          shot("dropdown-disabled")

  # These open upwards, downwards, and with a scroll bar
  click(935, 31);           shot("dropdown-top-right")
  key(keyEscape)
  click(935, 771);          shot("dropdown-bottom-right")
  key(keyEscape)
  click(65, 771);           shot("dropdown-bottom-left")
  moveTo(65, 400);          shot("dropdown-bottom-left-hover")
  key(keyEscape)

  # Text fields
  click(150, 501);          shot("textfield-edit")
  typeText("New text");     shot("textfield-typed")
  key(keyTab); frame();     shot("textfield-tab")
  key(keyRight)
  key(keyBackspace);        shot("textfield-backspace")
  key(keyEnter)
  click(150, 561);          shot("raw-textfield-edit")
  key(keyEscape)
  click(550, 481);          shot("textfield-disabled")

  # Check boxes & toggle buttons
  click(111, 621);          shot("checkbox-toggled")
  click(550, 351);          shot("togglebutton-on")
  click(550, 381);          shot("togglebutton-disabled")

  # Radio buttons
  moveTo(125, 682);         shot("radio-hover")
  press();                  shot("radio-down")
  release();                shot("radio-selected")
  click(200, 712)
  click(520, 712);          shot("multi-radio-selected")
  click(590, 112)
  moveTo(543, 263);         shot("custom-radio-hover")
  click(543, 263)
  click(813, 173);          shot("custom-radio-selected")

  # Text area
  moveTo(750, 400);         shot("textarea-hover")
  click(750, 400);          shot("textarea-edit")
  typeText("inserted ");    shot("textarea-typed")
  key(keyDown, {mkShift})
  key(keyDown, {mkShift});  shot("textarea-selection")
  scroll(-4);               shot("textarea-scrolled")
  moveTo(944, 400);         shot("textarea-scrollbar-hover")
  drag(944, 420, 944, 440); shot("textarea-scrollbar-drag")
  release()
  moveTo(750, 400)
  key(keyEscape);           shot("textarea-done")

  # Dialog
  click(700, 631); frame();  shot("dialog")
  moveTo(400, 111);          shot("dialog-blocks-widgets")
  moveTo(630, 400);          shot("dialog-near-scrollbar")
  scroll(-8);                shot("dialog-scrolled")
  scroll(20)
  click(560, 345); frame();  shot("dialog-dropdown")
  key(keyEscape)
  click(530, 372);           shot("dialog-checkbox")
  moveTo(600, 520); press(); shot("dialog-close-down")
  queueButton(pressed=false); shot("dialog-closing")
  shot("dialog-closed")

  # Themes
  click(835, 631); frame()
  click(700, 631); frame();  shot("light-theme-dialog")
  key(keyEscape)
  click(600, 520); frame()
  click(835, 631); frame();  shot("dark-theme")

# }}}
# {{{ Panel test

proc runPanelDemo() =
  paneltest.vg = harness.vg

  scene("panel", paneltest.renderUI)
  shot("start")

  # Section headers
  moveTo(200, 145);         shot("subsection-hover")
  click(200, 145);          shot("subsection-opened")
  click(200, 145);          shot("subsection-closed")
  click(200, 117);          shot("section-closed")
  click(200, 117)

  # Ctrl+click opens all sub-sections
  holdKey(keyLeftControl)
  click(200, 117)
  releaseKey(keyLeftControl)
  shot("section-ctrl-click")

  # Scrolling
  moveTo(250, 400);         shot("scrollbar-far")
  moveTo(390, 400);         shot("scrollbar-near")
  scroll(-20);              shot("scrolled")
  scroll(-500);             shot("scrolled-to-end")
  moveTo(408, 650);         shot("scrollbar-hover")
  drag(408, 650, 408, 400); shot("scrollbar-drag")
  release()
  moveTo(250, 400)
  scroll(1000);             shot("scrolled-to-start")

  # Colour picker inside a scroll view
  click(330, 178); frame(); shot("colorpicker")
  drag(375, 277, 385, 285); shot("colorpicker-triangle-drag")
  release()
  key(keyEscape); frame();  shot("colorpicker-closed")

  # Second panel
  click(798, 205);          shot("checkbox")
  click(835, 320); frame(); shot("dropdown")
  click(835, 370); frame(); shot("dropdown-selected")
  moveTo(750, 400)
  scroll(-10);              shot("panel-scrolled")
  moveTo(890, 400);         shot("panel-scrollbar-near")
  scroll(1000)

  # Disabling all widgets. Clicking on them has no effect then.
  click(670, 112);          shot("disabled")
  click(798, 205);          shot("disabled-checkbox")
  click(835, 320); frame(); shot("disabled-dropdown")
  click(200, 117);          shot("disabled-section")
  click(330, 178); frame(); shot("disabled-color")
  click(670, 112);          shot("enabled-again")

# }}}
# {{{ Palette test

proc runPaletteDemo() =
  let oldTheme = koi.getTheme()
  palettetest.vg = harness.vg

  scene("palette", palettetest.renderUI)
  shot("dark")

  moveTo(150, 182);         shot("button-hover")
  press();                  shot("button-down")
  release(); frame();       shot("dialog")
  click(610, 476); frame(); shot("dialog-closed")

  click(150, 327); frame(); shot("dropdown")
  moveTo(150, 380);         shot("dropdown-hover")
  key(keyEscape); frame()

  click(450, 230);          shot("textarea-edit")
  key(keyEscape); frame()

  # Changing the palette
  click(425, 74); frame();  shot("dark-blue")
  click(193, 74); frame();  shot("light")
  click(150, 327); frame(); shot("light-dropdown")
  key(keyEscape); frame()
  click(577, 74); frame();  shot("light-red")

  drag(484, 40, 424, 40);   shot("no-corner-radius")
  release()

  # The colour inputs have their own pickers
  click(274, 40); frame();  shot("accent-picker")
  key(keyEscape); frame()

  koi.setTheme(oldTheme)

# }}}

startTests(1000, 800)
koi.setScale(1.0)

runTestDemo()
runPanelDemo()
runPaletteDemo()

finishTests()

# vim: et:ts=2:sw=2:fdm=marker
