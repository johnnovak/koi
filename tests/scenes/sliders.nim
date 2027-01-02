# Sliders and scroll bars

import std/strformat

import glfw
import nanovg

import ../harness
import common
import koi

# {{{ Sliders & scroll bars
proc valueScenes() =
  var
    h1 = 30.0
    h2 = 0.0
    h3 = 100.0

    v1 = 60.0

    s1 = 0.0
    s2 = 3.0
    s3 = 50.0
    s4 = 98.0
    s5 = 100.0

    g1 = 2.0
    g2 = 50.0
    g3 = 99.0

    vs = 40.0

  var ss = getDefaultSliderStyle()

  ss.track.strokeWidth         = 1.0
  ss.track.strokeColors.normal = white()
  ss.track.cornerRadius        = 4.0
  ss.bar.cornerRadius          = 4.0
  ss.valueSuffix               = "%"

  var sbs = getDefaultScrollBarStyle()

  sbs.track.strokeWidth         = 1.0
  sbs.thumb.strokeWidth         = 2.0
  sbs.thumb.strokeColors.normal = white()

  var fade = getDefaultScrollBarStyle()
  fade.autoFade.enabled = true

  proc ui() =
    koi.horizScrollBar(10, 10, 200, 22, 0, 100, h1, thumbSize=20,
                       clickStep=10, tooltip="Scroll")
    koi.horizScrollBar(10, 40, 200, 22, 0, 100, h2)
    koi.horizScrollBar(10, 70, 200, 22, 100, 0, h3, thumbSize=20, style=sbs)
    koi.vertScrollBar(230, 10, 22, 120, 0, 100, v1, thumbSize=20)
    koi.vertScrollBar(270, 10, 22, 120, 0, 100, v1, thumbSize=20, style=fade)

    koi.horizSlider(10, 120, 200, 22, 0, 100, s1, label="Zero")
    koi.horizSlider(10, 150, 200, 22, 0, 100, s2)
    koi.horizSlider(10, 180, 200, 22, 0, 100, s3, label="Half")
    koi.horizSlider(10, 210, 200, 22, 0, 100, s4)
    koi.horizSlider(10, 240, 200, 22, 0, 100, s5)

    koi.horizSlider(10, 280, 200, 20, 0, 100, g1, style=ss)
    koi.horizSlider(10, 300, 200, 20, 0, 100, g2, style=ss)
    koi.horizSlider(10, 320, 200, 20, 0, 100, g3, style=ss)
    koi.horizSlider(10, 350, 200, 20, 0, 100, g2, style=ss)

    koi.vertSlider(320, 10, 22, 120, 0, 100, vs)
    koi.vertSlider(360, 10, 22, 120, 0, 100, vs, style=ss)

  uiScene("values", ui)
  shot("normal")
  moveTo(80, 20);   shot("scrollbar-hover")
  press()
  moveTo(120, 20);  shot("scrollbar-drag")
  release();        shot("scrollbar-released")
  moveTo(300, 60);  shot("scrollbar-fade")
  moveTo(50, 190);  shot("slider-hover")
  press()
  moveTo(90, 190);  shot("slider-drag")
  release();        shot("slider-released")
  click(50, 160);   frame()
  shot("slider-edit")
  queueKey(keyEnter)
  shot("slider-edit-ending")
  shot("slider-edit-done")
  moveTo(330, 60)
  press()
  moveTo(330, 40);  shot("vert-slider-drag")
  release()

# }}}
# {{{ Slider bars
proc sliderBarScenes() =
  var vals = [0.0, 1.0, 2.0, 3.0, 5.0, 8.0,
              50.0, 92.0, 95.0, 97.0, 99.0, 100.0]

  var ss = getDefaultSliderStyle()

  ss.track.strokeWidth         = 1.0
  ss.track.strokeColors.normal = white()

  proc ui() =
    for i in 0..vals.high:
      let y = 10 + i.float * 25

      # The default corner radius is more than half the height of the lower
      # bars
      koi.horizSlider(10,  y, 100, 22, 0, 100, vals[i])
      koi.horizSlider(120, y, 100, 17, 0, 100, vals[i])
      koi.horizSlider(230, y, 100, 17, 0, 100, vals[i], style=ss)

  uiScene("slider-bars", ui)
  shot("normal")

# }}}
# {{{ Dragging
proc dragScenes() =
  var
    h1 = 30.0
    h2 = 30.0
    v1 = 30.0
    v2 = 30.0

    s1 = 30.0
    s2 = 30.0
    s3 = 30.0

  proc ui() =
    koi.horizScrollBar(10, 10, 200, 22, 0, 100, h1, thumbSize=20, clickStep=10)
    koi.horizScrollBar(10, 40, 200, 22, 100, 0, h2, thumbSize=20, clickStep=10)
    koi.vertScrollBar(230, 10, 22, 200, 0, 100, v1, thumbSize=20, clickStep=10)
    koi.vertScrollBar(260, 10, 22, 200, 100, 0, v2, thumbSize=20, clickStep=10)

    koi.horizSlider(10, 70, 200, 22, 0, 100, s1)
    koi.horizSlider(10, 100, 200, 22, 100, 0, s2)
    koi.vertSlider(290, 10, 22, 200, 0, 100, s3)

  # The value moves slower if Shift is pressed, and even slower with Shift+Alt
  proc testFineDrag(name: string, x1, y1, dx, dy: float) =
    drag(x1, y1, x1 + dx, y1 + dy);     shot(name & "-drag")
    holdKey(keyLeftShift); frame()
    moveTo(x1 + dx*3, y1 + dy*3);       shot(name & "-fine-drag")
    holdKey(keyLeftAlt); frame()
    moveTo(x1 + dx*9, y1 + dy*9);       shot(name & "-ultra-fine-drag")
    releaseKey(keyLeftAlt)
    releaseKey(keyLeftShift); frame();  shot(name & "-drag-again")
    release()

  # Holding down the button moves the thumb until it's under the cursor
  proc testTrackClick(name: string, x, y: float) =
    moveTo(x, y)
    press()
    frame();                    shot(name & "-track-click")
    wait(0.4); wait(0.1);       shot(name & "-track-repeat")
    for _ in 1..10: wait(0.1)
    shot(name & "-track-end")
    release()

  uiScene("drag-scrollbar", ui)
  testFineDrag("horiz",          x1=80, y1=20, dx=20, dy=0)
  testFineDrag("horiz-inverted", x1=140, y1=50, dx = -20, dy=0)
  testFineDrag("vert",           x1=240, y1=75, dx=0, dy=20)
  testFineDrag("vert-inverted",  x1=270, y1=140, dx=0, dy = -20)

  testTrackClick("horiz",          x=20, y=20)
  testTrackClick("horiz-inverted", x=200, y=50)
  testTrackClick("vert",           x=240, y=200)
  testTrackClick("vert-inverted",  x=270, y=20)

  uiScene("drag-slider", ui)
  testFineDrag("horiz",          x1=50, y1=80, dx=20, dy=0)
  testFineDrag("horiz-inverted", x1=150, y1=110, dx = -20, dy=0)
  testFineDrag("vert",           x1=300, y1=150, dx=0, dy = -20)

# }}}
# {{{ checkCursorAfterDrag()
proc checkCursorAfterDrag() =
  # Sliders hide the cursor while dragging, and scroll bars do the same if
  # Shift is pressed. Then it must reappear on the widget, no matter how far
  # the mouse has moved sideways.
  var
    h1 = 30.0
    v1 = 30.0
    s1 = 30.0
    s2 = 30.0

  proc ui() =
    koi.horizScrollBar(10, 10, 200, 22, 0, 100, h1, thumbSize=20, clickStep=10)
    koi.vertScrollBar(230, 10, 22, 200, 0, 100, v1, thumbSize=20, clickStep=10)

    koi.horizSlider(10, 70, 200, 22, 0, 100, s1)
    koi.vertSlider(290, 10, 22, 200, 0, 100, s2)

  uiScene("cursor-after-drag", ui)

  proc dragSlider(x, y: float): tuple[x, y: float] =
    drag(x, y, x+30, y+30)
    release(); frame()
    (koi.mx(), koi.my())

  proc dragScrollBar(x, y: float,
                     releaseShiftFirst: bool): tuple[x, y: float] =
    holdKey(keyLeftShift)
    drag(x, y, x+30, y+30)

    if releaseShiftFirst:
      releaseKey(keyLeftShift); frame()

    release(); frame()
    releaseKey(keyLeftShift)
    (koi.mx(), koi.my())

  doAssert dragSlider(50, 80).y   == 80
  doAssert dragSlider(300, 150).x == 300

  for releaseShiftFirst in [false, true]:
    h1 = 30.0
    v1 = 30.0
    doAssert dragScrollBar(80, 20, releaseShiftFirst).y  == 20
    doAssert dragScrollBar(240, 75, releaseShiftFirst).x == 240

# }}}
# {{{ Entering slider values
proc sliderEditScenes() =
  var value = 30.0

  proc ui() =
    koi.horizSlider(10, 10, 200, 22, 0, 100, value, label="Value")

  proc enter(s: string) =
    click(50, 20); frame()
    key(keyBackspace)
    typeText(s)
    key(keyEnter); frame(); frame()

  uiScene("slider-edit", ui)
  enter("42.5"); shot("valid")
  enter("101");  shot("too-large")
  enter("-1");   shot("too-small")
  enter("50")
  enter("abc");  shot("not-a-number")
  enter("");     shot("empty")

  click(50, 20); frame()
  typeText("70")
  key(keyEscape); frame()
  shot("cancelled")

  click(50, 20); frame()
  typeText("80")
  click(300, 300); frame()
  shot("click-outside")

# }}}
# {{{ Entering "nan" as a slider value
proc sliderNanScenes() =
  var value = 30.0

  proc ui() =
    koi.horizSlider(10, 10, 200, 22, 0, 100, value)
    koi.label(10, 40, 200, 22, fmt"Value: {value}")

  uiScene("slider-nan", ui)
  click(50, 20); frame()
  typeText("nan")
  key(keyEnter); frame(); frame()
  shot("entered")

# }}}
# {{{ Padding of slider tracks
proc trackPadScenes() =
  var
    horiz = 50.0
    vert  = 50.0

  var style = getDefaultSliderStyle()
  style.trackPad = 8.0

  proc ui() =
    koi.horizSlider(10, 10, 200, 30, 0, 100, horiz, style=style)
    koi.vertSlider(230, 10, 30, 150, 0, 100, vert, style=style)

  uiScene("track-pad", ui)
  shot("normal")

# }}}
# {{{ run*()
proc run*() =
  valueScenes()
  sliderBarScenes()
  dragScenes()
  checkCursorAfterDrag()
  sliderEditScenes()
  sliderNanScenes()
  trackPadScenes()

# }}}

# vim: et:ts=2:sw=2:fdm=marker
