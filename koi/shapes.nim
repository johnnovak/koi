# Mid-level drawing primitives.
#
# Each proc adds one complete shape, made up of ordinary draw commands. The
# renderer doesn't know about these shapes, so adding new ones is easy.
#
# Only use the public procs of the draw list here. If a shape pushes a clip
# area, it must pop it as well.

import std/math

import drawlist


# {{{ addLine*()
proc addLine*(dl: var DrawList, x1, y1, x2, y2: float,
              color: DrawColor, width: float = 1.0, cap: LineCap = lcButt) =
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
# {{{ addCircle*()
proc addCircle*(dl: var DrawList, cx, cy, r: float, fill: Fill,
                strokeColor: DrawColor = DrawColor(), strokeWidth: float = 0) =
  dl.beginPath()
  dl.arc(cx, cy, r, 0, 2*PI)
  dl.closePath()
  dl.addPath(fill, strokeColor, strokeWidth)

# }}}
# {{{ addShadow*()
proc addShadow*(dl: var DrawList, x, y, w, h: float,
                cornerRadius, feather: float, color: DrawColor) =
  # Draws a rounded rectangle with blurred edges
  let
    # Half of the blur is outside of the rectangle
    blur = feather*0.5

    fill = boxGradient(x, y, w, h, cornerRadius, feather,
                       innerColor=color, outerColor=DrawColor())

  dl.addRect(x - blur, y - blur, w + blur*2, h + blur*2,
             CornerRadius(), fill)

# }}}

# vim: et:ts=2:sw=2:fdm=marker
