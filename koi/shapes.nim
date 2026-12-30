# Mid-level drawing primitives.
#
# Each proc adds one complete shape, made up of ordinary draw commands. The
# renderer doesn't know about these shapes, so adding new ones is easy.
#
# Only use the public procs of the draw list here. If a shape pushes a clip
# area, it must pop it as well.

import nanovg

import drawlist


# {{{ addLine*()
proc addLine*(dl: var DrawList, x1, y1, x2, y2: float,
              color: Color, width: float = 1.0, cap: LineCap = lcButt) =
  dl.beginPath()
  dl.moveTo(x1, y1)
  dl.lineTo(x2, y2)
  dl.addPath(strokeColor=color, strokeWidth=width, lineCap=cap)

# }}}
# {{{ addTriangle*()
proc addTriangle*(dl: var DrawList, x1, y1, x2, y2, x3, y3: float,
                  fill: Fill) =
  dl.beginPath()
  dl.moveTo(x1, y1)
  dl.lineTo(x2, y2)
  dl.lineTo(x3, y3)
  dl.closePath()
  dl.addPath(fill)

# }}}
# {{{ addShadow*()
proc addShadow*(dl: var DrawList, x, y, w, h: float,
                cornerRadius, feather: float, color: Color) =
  # Draws a rounded rectangle with blurred edges
  let
    # Half of the blur is outside of the rectangle
    blur = feather*0.5

    fill = boxGradient(x, y, w, h, cornerRadius, feather,
                       innerColor=color, outerColor=black(0.0))

  dl.addRect(x - blur, y - blur, w + blur*2, h + blur*2,
             CornerRadius(), fill)

# }}}

# vim: et:ts=2:sw=2:fdm=marker
