# Shapes of the mouse cursor. The modules in `koi/input` show them.

type
  CursorShape* = enum
    csArrow,
    csIBeam,
    csCrosshair,
    csHand,
    csResizeEW,
    csResizeNS,
    csResizeNWSE,
    csResizeNESW,
    csResizeAll,
    csNotAllowed
