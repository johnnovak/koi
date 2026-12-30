# Lists of draw commands.
#
# Widgets don't draw anything directly; they append commands to the draw list
# of their layer, then the lists are drawn at the end of the frame.
#
# The commands are plain data without any references. They're fully resolved:
# drawing them doesn't depend on any widget styles or the state of the UI.

import nanovg


# {{{ Types

type
  DrawProc* = proc (vg: NVGContext)

  DrawCmdKind* = enum
    dcCustom

  DrawCmd* = object
    case kind*: DrawCmdKind
    of dcCustom:
      procIdx*: int32   # index into the list's `procs`

  DrawList* = object
    cmds:  seq[DrawCmd]
    procs: seq[DrawProc]

# }}}
# {{{ clear*()
proc clear*(dl: var DrawList) =
  # This keeps the capacity, so the memory is reused in the next frame
  dl.cmds.setLen(0)
  dl.procs.setLen(0)

# }}}
# {{{ addCustom*()
proc addCustom*(dl: var DrawList, p: DrawProc) =
  # Draws with arbitrary NanoVG calls
  dl.cmds.add(DrawCmd(kind: dcCustom, procIdx: dl.procs.len.int32))
  dl.procs.add(p)

# }}}
# {{{ draw*()
proc draw*(dl: DrawList, vg: NVGContext) =
  for cmd in dl.cmds:
    case cmd.kind
    of dcCustom:
      dl.procs[cmd.procIdx](vg)

# }}}

# vim: et:ts=2:sw=2:fdm=marker
