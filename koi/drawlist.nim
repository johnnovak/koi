# Lists of draw commands.
#
# Widgets don't draw anything directly; they append commands to the draw list
# of their layer, then the lists are drawn at the end of the frame.
#
# The commands are plain data without any references. They're fully resolved:
# drawing them doesn't depend on any widget styles or the state of the UI.
#
# All coordinates are in virtual pixels, with the origin in the top left corner
# of the window and Y pointing down. This is the same for every graphics API:
# only the renderer needs to know about the differences, such as Y pointing up
# in the clip space of OpenGL and Direct3D, or the origin of textures being the
# bottom left corner in OpenGL.

import std/math
import std/options
import std/strformat
import std/strutils

import nanovg
from nanovg/wrapper import miterLimit   # not exported by `nanovg`

import rect


# {{{ Types

type
  DrawProc* = proc (vg: NVGContext)

  CornerRadius* = object
    topLeft*, topRight*, bottomRight*, bottomLeft*: float32

  # `Rect` for the commands, which only use float32
  Rect32* = object
    x*, y*, w*, h*: float32

  Point* = object
    x*, y*: float32

  FillKind* = enum
    fkColor,
    fkLinearGradient,
    fkBoxGradient,
    fkImage

  Fill* = object
    case kind*: FillKind
    of fkColor:
      color*:      Color

    # The colour changes from `startColor` to `endColor` between the two points,
    # and stays the same beyond them
    of fkLinearGradient:
      startPoint*: Point
      endPoint*:   Point
      startColor*: Color
      endColor*:   Color

    # The colour depends on the distance from the edge of a rounded rectangle:
    # it changes from `innerColor` to `outerColor` over `boxFeather` pixels,
    # and the middle of the transition is at the edge
    of fkBoxGradient:
      boxRect*:    Rect32
      boxRadius*:  float32
      boxFeather*: float32
      innerColor*: Color
      outerColor*: Color

    # `imageRect` is where one copy of the image goes; what's outside of it
    # depends on how the image was created
    of fkImage:
      image*:      Image
      imageRect*:  Rect32
      imageAngle*: float32    # clockwise around the top left corner, in radians
      imageAlpha*: float32

  PathElementKind* = enum
    peMoveTo,      # starts a new subpath
    peLineTo,
    peBezierTo,    # cubic Bézier curve
    peClose        # line to the start of the subpath

  PathElement* = object
    case kind*: PathElementKind
    of peMoveTo, peLineTo:
      point*:    Point

    of peBezierTo:
      control1*: Point
      control2*: Point
      endPoint*: Point

    of peClose: discard

  LineCap* = enum
    lcButt, lcRound, lcSquare

  DrawCmdKind* = enum
    dcRect,
    dcPath,
    dcText,        # single line
    dcPushClip,
    dcPopClip,
    dcCustom       # arbitrary NanoVG calls

  # The text of a command, as a byte range in the list's `textBuffer`. Storing
  # a string in every command would need an allocation for each.
  TextSlice* = object
    start*, len*: int32

  RectCmd* = object
    rect*:         Rect32
    cornerRadius*: CornerRadius
    fill*:         Fill
    strokeColor*:  Color
    strokeWidth*:  float32

  # The elements are a range in the list's `pathElements`
  PathCmd* = object
    elementStart*: int32
    elementCount*: int32
    fill*:         Fill
    strokeColor*:  Color
    strokeWidth*:  float32
    lineCap*:      LineCap

  TextCmd* = object
    pos*:          Point           # where the alignment is relative to
    text*:         TextSlice
    font*:         Font
    fontSize*:     float32
    horizAlign*:   HorizontalAlign
    vertAlign*:    VerticalAlign
    color*:        Color
    clip*:         Option[Rect32]

  DrawCmd* = object
    case kind*: DrawCmdKind
    of dcRect:     rect*:     RectCmd
    of dcPath:     path*:     PathCmd
    of dcText:     text*:     TextCmd
    of dcPushClip: clipRect*: Rect32
    of dcPopClip:  discard
    of dcCustom:   procIdx*:  int32   # index into the list's `procs`

  DrawList* = object
    cmds:       seq[DrawCmd]    # in drawing order

    # The text of all commands, one after the other without separators. Each
    # command finds its own part with its `TextSlice`.
    textBuffer: string

    # The elements of all paths, one after the other. The path being built
    # starts at `pathStart`.
    pathElements: seq[PathElement]
    pathStart:    int

    # Referred to by index from the commands
    procs:      seq[DrawProc]

# }}}
# {{{ clear*()
proc clear*(dl: var DrawList) =
  # This keeps the capacity, so the memory is reused in the next frame
  dl.cmds.setLen(0)
  dl.textBuffer.setLen(0)
  dl.pathElements.setLen(0)
  dl.procs.setLen(0)

  dl.pathStart = 0

# }}}
# {{{ toRect32(), point()
converter toRect32(r: Rect): Rect32 = Rect32(x: r.x, y: r.y, w: r.w, h: r.h)

func point(x, y: float): Point = Point(x: x, y: y)

# }}}
# {{{ Fills
converter toFill*(color: Color): Fill = Fill(kind: fkColor, color: color)

func linearGradient*(x1, y1, x2, y2: float,
                     startColor, endColor: Color): Fill =
  Fill(
    kind: fkLinearGradient,
    startPoint: point(x1, y1),
    endPoint:   point(x2, y2),
    startColor: startColor,
    endColor:   endColor
  )

func boxGradient*(x, y, w, h: float, cornerRadius, feather: float,
                  innerColor, outerColor: Color): Fill =
  Fill(
    kind: fkBoxGradient,
    boxRect:    rect(x, y, w, h),
    boxRadius:  cornerRadius,
    boxFeather: max(feather, 1),
    innerColor: innerColor,
    outerColor: outerColor
  )

func imageFill*(image: Image, x, y, w, h: float,
                angle: float = 0, alpha: float = 1): Fill =
  Fill(
    kind: fkImage,
    image:      image,
    imageRect:  rect(x, y, w, h),
    imageAngle: angle,
    imageAlpha: alpha
  )

func isVisible(fill: Fill): bool = fill.kind != fkColor or fill.color.a > 0

# }}}
# {{{ Path building

# A path is made up of subpaths, which start with `moveTo` or `arc`:
#
#   dl.beginPath()
#   dl.moveTo(10, 10)
#   dl.lineTo(30, 10)
#   dl.lineTo(20, 30)
#   dl.closePath()
#   dl.addPath(fill)
#
# The order of the points matters if subpaths overlap: when the inner one goes
# the opposite way around, it cuts a hole into the outer one. This is the
# non-zero fill rule of SVG. For example, this draws a donut:
#
#   dl.beginPath()
#   dl.arc(cx, cy, r1, 0, 2*PI)
#   dl.closePath()
#   dl.arc(cx, cy, r0, 2*PI, 0)
#   dl.closePath()
#   dl.addPath(fill)
#
# A single path can have thousands of subpaths, which is faster than adding
# many small ones. They share the same fill, and they should all go the same
# way around, apart from the holes.

# {{{ beginPath*()
proc beginPath*(dl: var DrawList) =
  dl.pathStart = dl.pathElements.len

# }}}
# {{{ hasCurrentPoint()
func hasCurrentPoint(dl: DrawList): bool =
  dl.pathElements.len > dl.pathStart and dl.pathElements[^1].kind != peClose

# }}}
# {{{ currentPoint()
func currentPoint(dl: DrawList): Point =
  # Where the last element ends
  let e = dl.pathElements[^1]

  case e.kind
  of peMoveTo, peLineTo: e.point
  of peBezierTo:         e.endPoint
  of peClose:            raiseAssert("the subpath is closed")

# }}}
# {{{ moveTo*()
proc moveTo*(dl: var DrawList, x, y: float) =
  # Starts a new subpath
  dl.pathElements.add(PathElement(kind: peMoveTo, point: point(x, y)))

# }}}
# {{{ lineTo*()
proc lineTo*(dl: var DrawList, x, y: float) =
  assert dl.hasCurrentPoint, "call moveTo or arc first"

  dl.pathElements.add(PathElement(kind: peLineTo, point: point(x, y)))

# }}}
# {{{ bezierTo*()
proc bezierTo*(dl: var DrawList, c1x, c1y, c2x, c2y, x, y: float) =
  # Adds a cubic Bézier curve that ends at `x` and `y`
  assert dl.hasCurrentPoint, "call moveTo or arc first"

  dl.pathElements.add(PathElement(
    kind: peBezierTo,
    control1: point(c1x, c1y),
    control2: point(c2x, c2y),
    endPoint: point(x, y)
  ))

# }}}
# {{{ arc*()
proc arc*(dl: var DrawList, cx, cy, r, startAngle, endAngle: float) =
  # Adds an arc of at most a full circle. This starts a new subpath if there's
  # no open one, otherwise a line connects the arc to the current point.
  #
  # Angles are in radians; zero points to the right, and larger angles are
  # further clockwise. If `endAngle` is less than `startAngle`, the arc goes
  # anticlockwise.
  let
    sweep = clamp(endAngle - startAngle, -2*PI, 2*PI)

    # A Bézier curve is a good approximation of up to a quarter of a circle
    numCurves = max(ceil(sweep.abs / (PI*0.5)).int, 1)
    step      = sweep / numCurves.float

    # Distance of the control points from the end points
    d = r * 4/3 * tan(step*0.25)

  var
    (s0, c0) = (sin(startAngle), cos(startAngle))
    (x0, y0) = (cx + r*c0, cy + r*s0)

  if not dl.hasCurrentPoint:
    dl.moveTo(x0, y0)
  elif dl.currentPoint != point(x0, y0):
    dl.lineTo(x0, y0)

  for i in 1..numCurves:
    let
      a = startAngle + step*i.float

      (s1, c1) = (sin(a), cos(a))
      (x1, y1) = (cx + r*c1, cy + r*s1)

    dl.bezierTo(x0 - d*s0, y0 + d*c0,
                x1 + d*s1, y1 - d*c1, x1, y1)

    (s0, c0) = (s1, c1)
    (x0, y0) = (x1, y1)

# }}}
# {{{ closePath*()
proc closePath*(dl: var DrawList) =
  # Connects the end of the current subpath to its start. Not needed for
  # fills, as these are always closed.
  assert dl.hasCurrentPoint, "call moveTo or arc first"

  dl.pathElements.add(PathElement(kind: peClose))

# }}}

# }}}
# {{{ Adding commands

# {{{ addRect*()
func cornerRadius*(r: float): CornerRadius =
  CornerRadius(topLeft: r, topRight: r, bottomRight: r, bottomLeft: r)

proc addRect*(dl: var DrawList, x, y, w, h: float,
              cornerRadius: CornerRadius, fill: Fill,
              strokeColor: Color = Color(), strokeWidth: float = 0) =
  # Draws a rectangle, optionally with rounded corners. The fill is skipped if
  # it's fully transparent, and the stroke if its width is zero.
  dl.cmds.add(DrawCmd(kind: dcRect, rect: RectCmd(
    rect:         rect(x, y, w, h),
    cornerRadius: cornerRadius,
    fill:         fill,
    strokeColor:  strokeColor,
    strokeWidth:  strokeWidth
  )))

proc addRect*(dl: var DrawList, x, y, w, h: float,
              cornerRadius: float, fill: Fill,
              strokeColor: Color = Color(), strokeWidth: float = 0) =

  dl.addRect(x, y, w, h, drawlist.cornerRadius(cornerRadius), fill,
             strokeColor, strokeWidth)

# }}}
# {{{ addPath*()
proc addPath*(dl: var DrawList, fill: Fill = Fill(),
              strokeColor: Color = Color(), strokeWidth: float = 0,
              lineCap: LineCap = lcButt) =
  # Draws everything since the last `beginPath`. This can be called again to
  # draw the same path in another way.
  #
  # The stroke is drawn on top of the fill. The fill is skipped if it's fully
  # transparent, and the stroke if its width is zero.
  let count = dl.pathElements.len - dl.pathStart
  if count == 0: return

  dl.cmds.add(DrawCmd(kind: dcPath, path: PathCmd(
    fill:         fill,
    strokeColor:  strokeColor,
    strokeWidth:  strokeWidth,
    lineCap:      lineCap,
    elementStart: dl.pathStart.int32,
    elementCount: count.int32
  )))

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

  dl.cmds.add(DrawCmd(kind: dcText, text: TextCmd(
    pos:        point(x, y),
    text:       dl.addTextSlice(text),
    font:       font,
    fontSize:   fontSize,
    horizAlign: horizAlign,
    vertAlign:  vertAlign,
    color:      color,
    clip:       clip.map(toRect32)
  )))

# }}}
# {{{ pushClip*()
proc pushClip*(dl: var DrawList, x, y, w, h: float) =
  # Restricts drawing to the intersection of the rectangle and the current
  # clip area until the matching `popClip`
  dl.cmds.add(DrawCmd(kind: dcPushClip, clipRect: rect(x, y, w, h)))

# }}}
# {{{ popClip*()
proc popClip*(dl: var DrawList) =
  dl.cmds.add(DrawCmd(kind: dcPopClip))

# }}}
# {{{ addCustom*()
proc addCustom*(dl: var DrawList, p: DrawProc) =
  # Draws with arbitrary NanoVG calls
  dl.cmds.add(DrawCmd(kind: dcCustom, procIdx: dl.procs.len.int32))
  dl.procs.add(p)

# }}}

# }}}
# {{{ `$`*()
proc `$`*(dl: DrawList): string =
  # Returns a textual description of the commands for testing, one per line.
  # Paths are in SVG syntax.

  # NanoVG's image IDs depend on what was created before, so the images are
  # numbered by their first use instead
  var images: seq[Image]

  func imageNumber(image: Image): int =
    if image notin images: images.add(image)
    images.find(image) + 1

  func num(f: float32): string =
    result = f.formatFloat(ffDecimal, precision=2)
    result.trimZeros()
    if result == "-0": result = "0"

  func nums(values: varargs[float32]): string =
    for i, v in values:
      if i > 0: result &= " "
      result &= num(v)

  func nums(p: Point): string = nums(p.x, p.y)

  func nums(r: Rect32): string = nums(r.x, r.y, r.w, r.h)

  func nums(r: CornerRadius): string =
    nums(r.topLeft, r.topRight, r.bottomRight, r.bottomLeft)

  func color(c: Color): string =
    result = "#"
    for v in [c.r, c.g, c.b, c.a]:
      result &= round(v * 255).int.toHex(2).toLowerAscii()

  func fill(f: Fill): string =
    case f.kind
    of fkColor: color(f.color)

    of fkLinearGradient:
      fmt"linear {nums(f.startPoint)} {nums(f.endPoint)} " &
      fmt"{color(f.startColor)} {color(f.endColor)}"

    of fkBoxGradient:
      fmt"box {nums(f.boxRect)} corner-radius {num(f.boxRadius)} " &
      fmt"feather {num(f.boxFeather)} " &
      fmt"{color(f.innerColor)} {color(f.outerColor)}"

    of fkImage:
      fmt"image {imageNumber(f.image)} {nums(f.imageRect)} " &
      fmt"angle {num(f.imageAngle)} alpha {num(f.imageAlpha)}"

  func element(e: PathElement): string =
    case e.kind
    of peMoveTo: fmt"M {nums(e.point)}"
    of peLineTo: fmt"L {nums(e.point)}"

    of peBezierTo:
      fmt"C {nums(e.control1)} {nums(e.control2)} {nums(e.endPoint)}"

    of peClose:  "Z"

  func rect(c: RectCmd): string =
    fmt"rect {nums(c.rect)} corner-radius {nums(c.cornerRadius)} " &
    fmt"fill {fill(c.fill)} " &
    fmt"stroke {color(c.strokeColor)} {num(c.strokeWidth)}"

  func path(c: PathCmd): string =
    result = "path "
    for i in c.elementStart..<(c.elementStart + c.elementCount):
      result &= element(dl.pathElements[i]) & " "

    result &= fmt"fill {fill(c.fill)} " &
              fmt"stroke {color(c.strokeColor)} {num(c.strokeWidth)} " &
              fmt"{c.lineCap}"

  func text(c: TextCmd): string =
    let
      start = c.text.start
      text  = dl.textBuffer[start..<(start + c.text.len)]

      clip = if c.clip.isSome: " clip " & nums(c.clip.get)
             else: ""

    fmt"text {nums(c.pos)} font {c.font.int} {num(c.fontSize)} " &
    fmt"{c.horizAlign} {c.vertAlign} {color(c.color)}{clip} " &
    text.escape()

  for cmd in dl.cmds:
    result &= (
      case cmd.kind
      of dcRect:     rect(cmd.rect)
      of dcPath:     path(cmd.path)
      of dcText:     text(cmd.text)
      of dcPushClip: fmt"push-clip {nums(cmd.clipRect)}"
      of dcPopClip:  "pop-clip"
      of dcCustom:   "custom"
    ) & "\n"

# }}}
# {{{ Drawing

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
    vg.fillPaint(vg.imagePattern(r.x, r.y, r.w, r.h, fill.imageAngle,
                                 fill.image, fill.imageAlpha))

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

  vg.fontFace(cmd.font)
  vg.fontSize(cmd.fontSize)
  vg.textAlign(cmd.horizAlign, cmd.vertAlign)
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
      dl.procs[cmd.procIdx](vg)

# }}}

# }}}

# vim: et:ts=2:sw=2:fdm=marker
