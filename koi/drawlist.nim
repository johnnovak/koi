# Lists of draw commands.
#
# Widgets don't draw anything directly; they append commands to the draw list
# of their layer, then the lists are drawn at the end of the frame.
#
# The commands are plain data without any references. They're fully resolved:
# drawing them doesn't depend on any widget styles or the state of the UI.

import std/options

import nanovg

import rect


# {{{ Types

type
  DrawProc* = proc (vg: NVGContext)

  DrawCmdKind* = enum
    dcText,
    dcCustom

  # Part of the list's text buffer
  TextSlice* = object
    start*, len*: int32

  DrawCmd* = object
    case kind*: DrawCmdKind
    of dcText:
      x*, y*:         float32
      text*:          TextSlice
      font*:          Font
      fontSize*:      float32
      horizAlign*:    HorizontalAlign
      vertAlign*:     VerticalAlign
      textColor*:     Color
      hasClip*:       bool
      clipX*, clipY*: float32
      clipW*, clipH*: float32

    of dcCustom:
      procIdx*: int32   # index into the list's `procs`

  DrawList* = object
    cmds:  seq[DrawCmd]
    text:  string
    procs: seq[DrawProc]

# }}}
# {{{ clear*()
proc clear*(dl: var DrawList) =
  # This keeps the capacity, so the memory is reused in the next frame
  dl.cmds.setLen(0)
  dl.text.setLen(0)
  dl.procs.setLen(0)

# }}}

# {{{ addTextSlice()
proc addTextSlice(dl: var DrawList, text: openArray[char]): TextSlice =
  let start = dl.text.len
  dl.text.setLen(start + text.len)
  copyMem(dl.text[start].addr, text[0].unsafeAddr, text.len)

  TextSlice(start: start.int32, len: text.len.int32)

# }}}
# {{{ addText*()
proc addText*(dl: var DrawList, x, y: float, text: openArray[char],
              font: Font, fontSize: float,
              horizAlign: HorizontalAlign, vertAlign: VerticalAlign,
              color: Color, clip: Option[Rect] = Rect.none) =
  # Draws a single line of text
  if text.len == 0: return

  let c = clip.get(Rect())

  dl.cmds.add(DrawCmd(
    kind:       dcText,
    x:          x,
    y:          y,
    text:       dl.addTextSlice(text),
    font:       font,
    fontSize:   fontSize,
    horizAlign: horizAlign,
    vertAlign:  vertAlign,
    textColor:  color,
    hasClip:    clip.isSome,
    clipX: c.x, clipY: c.y, clipW: c.w, clipH: c.h
  ))

# }}}
# {{{ addCustom*()
proc addCustom*(dl: var DrawList, p: DrawProc) =
  # Draws with arbitrary NanoVG calls
  dl.cmds.add(DrawCmd(kind: dcCustom, procIdx: dl.procs.len.int32))
  dl.procs.add(p)

# }}}

# {{{ drawText()
proc drawText(dl: DrawList, cmd: DrawCmd, vg: NVGContext) =
  if cmd.hasClip:
    vg.save()
    vg.intersectScissor(cmd.clipX, cmd.clipY, cmd.clipW, cmd.clipH)

  vg.fontFace(cmd.font)
  vg.fontSize(cmd.fontSize)
  vg.textAlign(cmd.horizAlign, cmd.vertAlign)
  vg.fillColor(cmd.textColor)

  let
    # Both inclusive
    startPos = cmd.text.start
    endPos   = cmd.text.start + cmd.text.len - 1

  discard vg.text(cmd.x, cmd.y, dl.text, startPos, endPos)

  if cmd.hasClip:
    vg.restore()

# }}}
# {{{ draw*()
proc draw*(dl: DrawList, vg: NVGContext) =
  for cmd in dl.cmds:
    case cmd.kind
    of dcText:
      dl.drawText(cmd, vg)

    of dcCustom:
      dl.procs[cmd.procIdx](vg)

# }}}

# vim: et:ts=2:sw=2:fdm=marker
