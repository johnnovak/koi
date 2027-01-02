# Labels and images

import std/math
import std/options
import std/strutils

import nanovg except TextRow   # clashes with Koi's

import koi/drawlist except Color   # clashes with NanoVG's
import koi/rect
import koi/utils

import koi/core {.all.}
import koi/styles {.all.}


# {{{ Label

# {{{ Label style
#
type LabelStyle* = ref object
  padHoriz*:        float
  fontFace*:        string
  fontSize*:        float
  lineHeight*:      float
  multiLine*:       bool
  align*:           HorizontalAlign
  vertAlignFactor*: float
  colors*:          StateColors

proc makeLabelStyle(p: Palette): LabelStyle =
  LabelStyle(
    padHoriz:        0.0,
    fontFace:        p.fontFace,
    fontSize:        p.fontSize,
    lineHeight:      1.4,
    multiLine:       false,
    align:           haLeft,
    vertAlignFactor: 0.55,
    colors:          stateColors(normal=p.text, active=p.strongText)
  )

var DefaultLabelStyle = makeLabelStyle(getDarkPalette())

proc getDefaultLabelStyle*(): LabelStyle =
  DefaultLabelStyle.deepCopy

proc setDefaultLabelStyle*(style: LabelStyle) =
  DefaultLabelStyle = style.deepCopy

# }}}
# {{{ addTextBox()
proc addTextBox(dl: var DrawList; x, y, breakWidth: float; text: string;
                font: Font; fontSize, lineHeight: float;
                horizAlign: HorizontalAlign; vertAlign: VerticalAlign;
                color: Color; clip: Option[Rect]) =
  # Draws text wrapped to `breakWidth`, with a command for each row
  alias(vg, g_nvgContext)

  vg.fontFace(font)
  vg.fontSize(fontSize)
  vg.textAlign(haLeft, vertAlign)

  let
    metrics   = vg.textMetrics()
    rowHeight = metrics.lineHeight * lineHeight

  var y = y

  # Split into lines first, as rows can't be empty
  for line in text.splitLines:
    let rows = vg.textBreakLines(line, breakRowWidth=breakWidth,
                                 maxRows=line.len)

    if rows.len == 0: y += rowHeight

    for row in rows:
      let rowX = case horizAlign
      of haLeft:   x
      of haCenter: x + (breakWidth - row.width)*0.5
      of haRight:  x + breakWidth - row.width

      dl.addText(rowX, y, line.toOpenArray(row.startPos, row.endPos),
                 font, fontSize, haLeft, vertAlign, color, clip)

      y += rowHeight

# }}}
# {{{ addLabel()
proc addLabel(dl: var DrawList; x, y, w, h: float; label: string;
              state: WidgetState = wsNormal,
              style: LabelStyle = DefaultLabelStyle) =

  alias(s, style)

  let (x, y, w, h) = snapToGrid(x, y, w, h)

  let
    textBoxX = x + s.padHoriz
    textBoxW = w - s.padHoriz*2
    textBoxY = y
    textBoxH = h

  let tx = case s.align
  of haLeft:   textBoxX
  of haCenter: textBoxX + textBoxW*0.5
  of haRight:  textBoxX + textBoxW

  let ty = y + h*s.vertAlignFactor

  let
    color = s.colors.forState(state)
    font  = g_nvgContext.findFont(s.fontFace)
    clip  = rect(textBoxX, textBoxY, textBoxW, textBoxH).some

  if s.multiLine:
    # The text is aligned inside the box, so always pass in the left edge
    dl.addTextBox(textBoxX, ty, textBoxW, label,
                  font, s.fontSize, s.lineHeight,
                  s.align, vaMiddle, color, clip)
  else:
    dl.addText(tx, ty, label, font, s.fontSize,
               s.align, vaMiddle, color, clip)

# }}}
# {{{ label*()
proc label*(x, y, w, h: float,
           labelText:  string,
           state:      WidgetState = wsNormal,
           style:      LabelStyle = DefaultLabelStyle) =

  let (x, y) = addDrawOffset(x, y)

  currDrawList.addLabel(x, y, w, h, labelText, state, style)

proc label*(labelText: string,
            state: WidgetState = wsNormal,
            style: LabelStyle = DefaultLabelStyle) =
  alias(ui, g_uiState)

  autoLayoutPre()

  label(ui.autoLayoutState.x, autoLayoutNextY(),
        autoLayoutNextItemWidth(), autoLayoutNextItemHeight(),
        labelText, state, style)

  autoLayoutPost()

# }}}

# }}}

# {{{ Image

# {{{ toFill()
converter toFill(paint: Paint): Fill =
  # Only for the paints created by NanoVG's `imagePattern`. Its matrix is a
  # rotation followed by a translation to the top left corner:
  #
  #   | m0  m2  m4 |   | cos  -sin  x |
  #   | m1  m3  m5 | = | sin   cos  y |
  #
  assert paint.image != NoImage, "only image patterns are supported"

  let m = paint.xform

  imageFill(paint.image, x=m[4], y=m[5], w=paint.extent[0], h=paint.extent[1],
            angle=arctan2(m[1], m[0]), tint=paint.innerColor)

# }}}
# {{{ image*()
proc image*(x, y, w, h: float, paint: Paint) =
  let (xo, yo) = addDrawOffset(x, y)
  let (x, y, w, h) = snapToGrid(xo, yo, w, h)

  currDrawList.addRect(x, y, w, h, cornerRadius=0, fill=paint)


proc image*(paint: Paint) =
  alias(ui, g_uiState)
  alias(a, ui.autoLayoutState)

  autoLayoutPre()

  image(a.x, autoLayoutNextY(),
        autoLayoutNextItemWidth(), autoLayoutNextItemHeight(), paint)

  autoLayoutPost()

# }}}

# }}}

# vim: et:ts=2:sw=2:fdm=marker
