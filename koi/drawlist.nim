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

  CornerRadius* = object
    topLeft*, topRight*, bottomRight*, bottomLeft*: float32

  # `Rect` for the commands, which only use float32
  Rect32* = object
    x*, y*, w*, h*: float32

  FillKind* = enum
    fkColor,
    fkPaint    # NanoVG paint, such as an image

  Fill* = object
    case kind*: FillKind
    of fkColor:
      color*: Color

    of fkPaint:
      paint*: Paint

  DrawCmdKind* = enum
    dcRect,
    dcText,        # single line
    dcCustom       # arbitrary NanoVG calls

  # The text of a command, as a byte range in the list's `textBuffer`. Storing
  # a string in every command would need an allocation for each.
  TextSlice* = object
    start*, len*: int32

  DrawCmd* = object
    # For text, only `x` and `y` are used, as the anchor point
    rect*:            Rect32

    case kind*: DrawCmdKind
    of dcRect:
      cornerRadius*:  CornerRadius
      fill*:          Fill
      strokeColor*:   Color
      strokeWidth*:   float32

    of dcText:
      text*:          TextSlice
      font*:          Font
      fontSize*:      float32
      horizAlign*:    HorizontalAlign
      vertAlign*:     VerticalAlign
      textColor*:     Color
      clip*:          Option[Rect32]

    of dcCustom:
      procIdx*: int32   # index into the list's `procs`

  DrawList* = object
    cmds:       seq[DrawCmd]    # in drawing order

    # The text of all commands, one after the other without separators. Each
    # command finds its own part with its `TextSlice`.
    textBuffer: string

    # Referred to by index from the commands
    procs:      seq[DrawProc]

# }}}
# {{{ clear*()
proc clear*(dl: var DrawList) =
  # This keeps the capacity, so the memory is reused in the next frame
  dl.cmds.setLen(0)
  dl.textBuffer.setLen(0)
  dl.procs.setLen(0)

# }}}

# {{{ toRect32()
converter toRect32(r: Rect): Rect32 = Rect32(x: r.x, y: r.y, w: r.w, h: r.h)

# }}}
# {{{ Fills
func colorFill*(color: Color): Fill = Fill(kind: fkColor, color: color)

func paintFill*(paint: Paint): Fill = Fill(kind: fkPaint, paint: paint)

func isVisible(fill: Fill): bool = fill.kind != fkColor or fill.color.a > 0

# }}}
# {{{ addRect*()
func cornerRadius*(r: float): CornerRadius =
  CornerRadius(topLeft: r, topRight: r, bottomRight: r, bottomLeft: r)

proc addRect*(dl: var DrawList, x, y, w, h: float,
              cornerRadius: CornerRadius, fill: Fill,
              strokeColor: Color = Color(), strokeWidth: float = 0) =
  # Draws a rectangle, optionally with rounded corners. The fill is skipped if
  # it's fully transparent, and the stroke if its width is zero.
  dl.cmds.add(DrawCmd(
    kind: dcRect,
    rect:         rect(x, y, w, h),
    cornerRadius: cornerRadius,
    fill:         fill,
    strokeColor:  strokeColor,
    strokeWidth:  strokeWidth
  ))

proc addRect*(dl: var DrawList, x, y, w, h: float,
              cornerRadius: CornerRadius, fillColor: Color,
              strokeColor: Color = Color(), strokeWidth: float = 0) =

  dl.addRect(x, y, w, h, cornerRadius, colorFill(fillColor),
             strokeColor, strokeWidth)

proc addRect*(dl: var DrawList, x, y, w, h: float,
              cornerRadius: float, fillColor: Color,
              strokeColor: Color = Color(), strokeWidth: float = 0) =

  dl.addRect(x, y, w, h, drawlist.cornerRadius(cornerRadius), fillColor,
             strokeColor, strokeWidth)

# }}}
# {{{ addTextSlice()
proc addTextSlice(dl: var DrawList, text: openArray[char]): TextSlice =
  let start = dl.textBuffer.len
  dl.textBuffer.setLen(start + text.len)
  copyMem(dl.textBuffer[start].addr, text[0].unsafeAddr, text.len)

  TextSlice(start: start.int32, len: text.len.int32)

# }}}
# {{{ addText*()
proc addText*(dl: var DrawList, x, y: float, text: openArray[char],
              font: Font, fontSize: float,
              horizAlign: HorizontalAlign, vertAlign: VerticalAlign,
              color: Color, clip: Option[Rect] = Rect.none) =
  # Draws a single line of text
  if text.len == 0: return

  dl.cmds.add(DrawCmd(
    kind:       dcText,
    rect:       rect(x, y, 0, 0),
    text:       dl.addTextSlice(text),
    font:       font,
    fontSize:   fontSize,
    horizAlign: horizAlign,
    vertAlign:  vertAlign,
    textColor:  color,
    clip:       clip.map(toRect32)
  ))

# }}}
# {{{ addCustom*()
proc addCustom*(dl: var DrawList, p: DrawProc) =
  # Draws with arbitrary NanoVG calls
  dl.cmds.add(DrawCmd(kind: dcCustom, procIdx: dl.procs.len.int32))
  dl.procs.add(p)

# }}}

# {{{ setFill()
proc setFill(vg: NVGContext, fill: Fill) =
  case fill.kind
  of fkColor: vg.fillColor(fill.color)
  of fkPaint: vg.fillPaint(fill.paint)

# }}}
# {{{ drawRect()
proc drawRect(cmd: DrawCmd, vg: NVGContext) =
  let
    r  = cmd.rect
    cr = cmd.cornerRadius

  vg.beginPath()
  vg.roundedRect(r.x, r.y, r.w, r.h,
                 cr.topLeft, cr.topRight, cr.bottomRight, cr.bottomLeft)

  if cmd.fill.isVisible:
    vg.setFill(cmd.fill)
    vg.fill()

  if cmd.strokeWidth > 0 and cmd.strokeColor.a > 0:
    vg.strokeColor(cmd.strokeColor)
    vg.strokeWidth(cmd.strokeWidth)
    vg.lineJoin(lcjMiter)
    vg.stroke()

# }}}
# {{{ drawText()
proc drawText(dl: DrawList, cmd: DrawCmd, vg: NVGContext) =
  if cmd.clip.isSome:
    let c = cmd.clip.get

    vg.save()
    vg.intersectScissor(c.x, c.y, c.w, c.h)

  vg.fontFace(cmd.font)
  vg.fontSize(cmd.fontSize)
  vg.textAlign(cmd.horizAlign, cmd.vertAlign)
  vg.fillColor(cmd.textColor)

  let
    r = cmd.rect

    # Both inclusive
    startPos = cmd.text.start
    endPos   = cmd.text.start + cmd.text.len - 1

  discard vg.text(r.x, r.y, dl.textBuffer, startPos, endPos)

  if cmd.clip.isSome:
    vg.restore()

# }}}
# {{{ draw*()
proc draw*(dl: DrawList, vg: NVGContext) =
  for cmd in dl.cmds:
    case cmd.kind
    of dcRect:
      drawRect(cmd, vg)

    of dcText:
      dl.drawText(cmd, vg)

    of dcCustom:
      dl.procs[cmd.procIdx](vg)

# }}}

# vim: et:ts=2:sw=2:fdm=marker
