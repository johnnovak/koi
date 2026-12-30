# Mid-level drawing primitives.
#
# Each proc adds one complete shape, made up of ordinary draw commands. The
# renderer doesn't know about these shapes, so adding new ones is easy.
#
# Only use the public procs of the draw list here. If a shape pushes a clip
# area, it must pop it as well.

import nanovg

import drawlist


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
