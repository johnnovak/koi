# Draws the commands of draw lists with NanoVG.
#
# This is the only part that knows how to draw the commands. To support another
# graphics API, write a module like this one for it.

import std/options

# With `pkg`, as this module has the same name
import pkg/nanovg as nvg
from pkg/nanovg/wrapper import miterLimit   # not exported by `nanovg`

import ../drawlist


# {{{ Converters

# The rest of Koi still uses NanoVG's types, so this is how they end up in the
# commands
converter toColor*(c: nvg.Color): drawlist.Color =
  drawlist.Color(r: c.r, g: c.g, b: c.b, a: c.a)

converter toFontId*(font: Font): FontId = FontId(handle: font.int32)

converter toImageId*(image: Image): ImageId = ImageId(handle: image.int32)

converter toTextAnchor*(align: HorizontalAlign): TextAnchor =
  case align
  of haLeft:   taStart
  of haCenter: taMiddle
  of haRight:  taEnd

converter toTextBaseline*(align: VerticalAlign): TextBaseline =
  case align
  of vaTop:      tbTop
  of vaMiddle:   tbMiddle
  of vaBaseline: tbAlphabetic
  of vaBottom:   tbBottom

# Converters can't be chained, so this is for using NanoVG colours as fills
converter toFill*(c: nvg.Color): Fill = c.toColor.toFill

# The other way around, for the NanoVG calls below
converter toColor(c: drawlist.Color): nvg.Color =
  nvg.Color(r: c.r, g: c.g, b: c.b, a: c.a)

# }}}
# {{{ setFill()
proc setFill(vg: NVGContext, fill: Fill) =
  case fill.kind
  of fkColor:
    vg.fillColor(fill.color)

  of fkLinearGradient:
    let
      p1 = fill.startPoint
      p2 = fill.endPoint

    vg.fillPaint(vg.linearGradient(p1.x, p1.y, p2.x, p2.y,
                                   fill.startColor, fill.endColor))
  of fkBoxGradient:
    let r = fill.boxRect
    vg.fillPaint(vg.boxGradient(r.x, r.y, r.w, r.h,
                                fill.boxRadius, fill.boxFeather,
                                fill.innerColor, fill.outerColor))
  of fkImage:
    let r = fill.imageRect
    var paint = vg.imagePattern(r.x, r.y, r.w, r.h, fill.imageAngle,
                                Image(fill.image.handle), alpha=1.0)

    paint.innerColor = fill.imageTint
    vg.fillPaint(paint)

# }}}
# {{{ drawRect()
proc drawRect(cmd: RectCmd, vg: NVGContext) =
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
# {{{ signedArea()
func signedArea(subpath: openArray[PathElement]): float =
  # Tells which way around a subpath goes: the area is positive if it's
  # clockwise on the screen, and negative otherwise. `drawPath` needs this to
  # find the holes.
  #
  # This is the shoelace formula. Every segment from `a` to `b` forms a
  # triangle with the origin, and `cross(a, b)` is twice its signed area:
  #
  #   origin +------ a
  #           \     /
  #            \   /      positive from a to b, negative from b to a
  #             \ /
  #              b
  #
  # Going around the shape, the parts outside of it cancel out, which leaves
  # twice the area of the shape.
  var
    first = subpath[0].point
    prev  = first

  func cross(a, b: Point): float = a.x.float * b.y - b.x.float * a.y

  for e in subpath:
    case e.kind
    of peMoveTo, peLineTo:
      result += cross(prev, e.point)
      prev = e.point

    of peBezierTo:
      # The same for a curve, which is the integral of `cross(p, dp)` along it.
      # The polygon of the control points isn't enough, as that can go the
      # other way around than the curve itself.
      let (p1, p2, p3) = (e.control1, e.control2, e.endPoint)

      result += (cross(prev, p1)*6 + cross(prev, p2)*3 + cross(prev, p3) +
                 cross(p1, p2)*3 + cross(p1, p3)*3 + cross(p2, p3)*6) * 0.1
      prev = p3

    of peClose: discard

  # Close the subpath, then halve the sum as it's twice the area
  result = (result + cross(prev, first)) * 0.5

# }}}
# {{{ drawPath()
iterator subpaths(dl: DrawList, cmd: PathCmd): Slice[int] =
  let endPos = cmd.elementStart + cmd.elementCount
  var start  = cmd.elementStart.int

  for i in start+1..endPos:
    if i == endPos or dl.pathElements[i].kind == peMoveTo:
      yield start..<i
      start = i

proc drawPath(dl: DrawList, cmd: PathCmd, vg: NVGContext) =
  # In our paths, a subpath is a hole if it goes the opposite way around as the
  # one that contains it (non-zero fill rule). NanoVG loses this: it treats
  # every subpath as solid unless it's marked with `sHole`, and reverses its
  # points to match. So we have to find the holes ourselves.
  #
  # The largest subpath must be an outer one, so the ones that go the opposite
  # way around are the holes. This also applies to shapes next to each other,
  # so they must all go the same way around.
  var largestArea = 0.0

  for s in dl.subpaths(cmd):
    let area = signedArea(dl.pathElements.toOpenArray(s.a, s.b))
    if area.abs > largestArea.abs:
      largestArea = area

  vg.beginPath()

  for s in dl.subpaths(cmd):
    for i in s:
      let e = dl.pathElements[i]

      case e.kind
      of peMoveTo:   vg.moveTo(e.point.x, e.point.y)
      of peLineTo:   vg.lineTo(e.point.x, e.point.y)
      of peBezierTo: vg.bezierTo(e.control1.x, e.control1.y,
                                 e.control2.x, e.control2.y,
                                 e.endPoint.x, e.endPoint.y)
      of peClose:    vg.closePath()

    let area = signedArea(dl.pathElements.toOpenArray(s.a, s.b))
    if area * largestArea < 0:
      vg.pathWinding(sHole)

  if cmd.fill.isVisible:
    vg.setFill(cmd.fill)
    vg.fill()

  if cmd.strokeWidth > 0 and cmd.strokeColor.a > 0:
    # These would affect custom drawing code too
    vg.save()

    vg.strokeColor(cmd.strokeColor)
    vg.strokeWidth(cmd.strokeWidth)
    vg.lineCap(
      case cmd.lineCap
      of lcButt:   lcjButt
      of lcRound:  lcjRound
      of lcSquare: lcjSquare
    )

    # Same as in SVG
    vg.lineJoin(lcjMiter)
    vg.miterLimit(4)

    vg.stroke()
    vg.restore()

# }}}
# {{{ drawText()
proc drawText(dl: DrawList, cmd: TextCmd, vg: NVGContext) =
  if cmd.clip.isSome:
    let c = cmd.clip.get

    vg.save()
    vg.intersectScissor(c.x, c.y, c.w, c.h)

  let
    horizAlign = case cmd.anchor
      of taStart:  haLeft
      of taMiddle: haCenter
      of taEnd:    haRight

    vertAlign = case cmd.baseline
      of tbTop:        vaTop
      of tbMiddle:     vaMiddle
      of tbAlphabetic: vaBaseline
      of tbBottom:     vaBottom

  vg.fontFace(Font(cmd.font.handle))
  vg.fontSize(cmd.fontSize)
  vg.textAlign(horizAlign, vertAlign)
  vg.fillColor(cmd.color)

  let
    # Both inclusive
    startPos = cmd.text.start
    endPos   = cmd.text.start + cmd.text.len - 1

  discard vg.text(cmd.pos.x, cmd.pos.y, dl.textBuffer, startPos, endPos)

  if cmd.clip.isSome:
    vg.restore()

# }}}
# {{{ draw*()
proc draw*(dl: DrawList, vg: NVGContext) =
  for cmd in dl.cmds:
    case cmd.kind
    of dcRect:
      drawRect(cmd.rect, vg)

    of dcPath:
      dl.drawPath(cmd.path, vg)

    of dcText:
      dl.drawText(cmd.text, vg)

    of dcPushClip:
      let r = cmd.clipRect
      vg.save()
      vg.intersectScissor(r.x, r.y, r.w, r.h)

    of dcPopClip:
      vg.restore()

    of dcCustom:
      dl.procs[cmd.procIdx]()

# }}}

# vim: et:ts=2:sw=2:fdm=marker
