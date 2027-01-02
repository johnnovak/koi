# Buttons, toggle buttons, checkboxes, and radio buttons

import std/math
import std/options

import glfw
import nanovg

import ../harness
import common
import koi

# {{{ Buttons
proc buttonScenes() =
  var
    t1 = false
    t2 = true
    c1 = false
    c2 = true

    radio  = 1
    multi  = @[0, 2]
    grid   = 4
    custom = 1

  var labelRight = getDefaultLabelStyle()

  labelRight.align         = haRight
  labelRight.colors.normal = white()

  var labelMulti = getDefaultLabelStyle()

  labelMulti.multiLine       = true
  labelMulti.align           = haCenter
  labelMulti.vertAlignFactor = 0.15

  var labelMultiLeft = getDefaultLabelStyle()

  labelMultiLeft.multiLine       = true
  labelMultiLeft.vertAlignFactor = 0.15

  var bs = getDefaultButtonStyle()

  bs.box.strokeWidth         = 2.0
  bs.box.strokeColors.normal = red()
  bs.box.strokeColors.hover  = green()

  var cs = getDefaultCheckBoxStyle()

  cs.box.strokeWidth = 1.0
  cs.iconInactive    = "-"
  cs.iconActive      = "X"

  let customDraw: RadioButtonsDrawProc =
    proc (vg: NVGContext, id: ItemId, x, y, w, h: float,
          buttonIdx, numButtons: Natural, label: string,
          state: WidgetState, style: RadioButtonsStyle) =
      vg.beginPath()
      vg.fillColor(hsl(0.1 * buttonIdx.float, 0.6, 0.5))
      vg.rect(x, y, w-4, h-4)
      vg.fill()

      if state in {wsActive, wsActiveHover, wsActiveDown}:
        vg.strokeColor(white())
        vg.strokeWidth(2)
        vg.stroke()

  proc ui() =
    koi.label(10, 10, 100, 22, "Left label")
    koi.label(120, 10, 100, 22, "Right label", style=labelRight)
    koi.label(230, 10, 60, 22, "Clipped long label")
    koi.label(300, 10, 100, 22, "Disabled", state=wsDisabled)
    koi.label(10, 330, 200, 80, "Multi-line label that wraps\nto a few lines",
              style=labelMulti)
    koi.label(230, 330, 120, 80, "Left aligned label that wraps",
              style=labelMultiLeft)
    koi.label(410, 10, 60, 22, "")

    discard koi.button(10, 40, 110, 22, "Button", tooltip="Tooltip")
    discard koi.button(130, 40, 110, 22, "Disabled", disabled=true)
    discard koi.button(250, 40, 110.4, 22.3, "Stroked", style=bs)
    discard koi.button(370, 40, 60, 22, "Very long text")
    # Overlaps the first button
    discard koi.button(100, 50, 25, 22, "o")

    koi.toggleButton(10, 80, 110, 22, t1, "Off", "On")
    koi.toggleButton(130, 80, 110, 22, t2, "Off", "On")
    koi.toggleButton(250, 80, 110, 22, t2, "Disabled", disabled=true)

    koi.checkBox(10, 120, 22, c1)
    koi.checkBox(40, 120, 22, c2, style=cs)
    koi.checkBox(70, 120, 22, c1, style=cs)
    koi.checkBox(100, 120, 22, c2, disabled=true, style=cs)

    koi.radioButtons(10, 160, 200, 24, @["One", "Two", "Three"], radio)
    koi.multiRadioButtons(230, 160, 200, 24, @["A", "B", "C", "D"], multi)
    koi.radioButtons(10, 200, 40, 24, @["1", "2", "3", "4", "5", "6", "7"],
                     grid, layout=RadioButtonsLayout(kind: rblGridHoriz,
                                                     itemsPerRow: 3))
    koi.radioButtons(200, 200, 40, 24, @["1", "2", "3", "4", "5", "6", "7"],
                     grid, layout=RadioButtonsLayout(kind: rblGridVert,
                                                     itemsPerColumn: 3))
    koi.radioButtons(350, 200, 120, 30, @["1", "2", "3", "4"], custom,
                     drawProc=customDraw.some)

  uiScene("buttons", ui)
  shot("normal")
  moveTo(20, 50);   shot("button-hover")
  press();          shot("button-down")
  release()
  moveTo(110, 55);  shot("button-overlap")
  moveTo(200, 50);  shot("button-disabled-hover")
  moveTo(300, 50);  shot("button-stroke-hover")
  moveTo(20, 90);   shot("toggle-hover")
  press();          shot("toggle-down")
  release();        shot("toggle-on-hover")
  click(20, 130);   shot("checkbox-on-hover")
  moveTo(180, 170); shot("radio-hover")
  press();          shot("radio-down")
  release()
  click(260, 170);  shot("multiradio")
  click(100, 210);  shot("radio-grid")
  click(400, 210);  shot("radio-custom")

# }}}
# {{{ Edges of radio button grids
proc radioGridEdgeScenes() =
  const
    Columns = 3
    Rows    = 2

  let labels = @["1", "2", "3", "4", "5", "6"]

  var
    horiz = 0
    vert  = 0

  proc ui() =
    koi.radioButtons(10, 10, 30, 24, labels, horiz,
                     layout=RadioButtonsLayout(kind: rblGridHoriz,
                                               itemsPerRow: Columns))

    koi.radioButtons(10, 100, 30, 24, labels, vert,
                     layout=RadioButtonsLayout(kind: rblGridVert,
                                               itemsPerColumn: Rows))

  uiScene("radio-grid-edge", ui)
  moveTo(10 + Columns*30, 20);   shot("right-hover")
  press(); release();            shot("right-clicked")
  moveTo(20, 100 + Rows*24);     shot("bottom-hover")
  press(); release();            shot("bottom-clicked")

# }}}
# {{{ Single radio button
proc singleRadioButtonScenes() =
  var
    selected = 0
    multi    = @[0]

  proc ui() =
    koi.radioButtons(10, 10, 100, 24, @["Only"], selected)
    koi.multiRadioButtons(10, 50, 100, 24, @["Only"], multi)

  uiScene("single-radio-button", ui)
  shot("normal")

# }}}
# {{{ run*()
proc run*() =
  buttonScenes()
  radioGridEdgeScenes()
  singleRadioButtonScenes()

# }}}

# vim: et:ts=2:sw=2:fdm=marker
