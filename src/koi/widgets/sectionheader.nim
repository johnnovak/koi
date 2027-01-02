# Section headers

import std/strutils
import std/unicode

import nanovg except TextRow   # clashes with Koi's

import koi/deps/with
import koi/shapes
import koi/utils

import koi/core {.all.}
import koi/styles {.all.}
import koi/widgets/label {.all.}
import koi/widgets/tooltip {.all.}


# {{{ SectionHeader

# {{{ SectionHeaderStyle
type SectionHeaderTriangleStyle* = ref object
  size*:    float
  leftPad*: float
  colors*:  StateColors

type SectionHeaderStyle* = ref object
  height*:         float
  hitRightPad*:    float
  box*:            BoxStyle
  separatorColor*: Color
  triangle*:       SectionHeaderTriangleStyle
  label*:          LabelStyle
  labelLeftPad*:   float

proc makeSectionHeaderStyle(p: Palette): SectionHeaderStyle =
  result = SectionHeaderStyle(
    height:      32.0,
    hitRightPad: 13.0,

    box: BoxStyle(
      cornerRadius: 0.0,
      fillColors:   stateColors(p.darkened(0.15)),
      strokeWidth:  0.0
    ),
    separatorColor: p.background,

    triangle: SectionHeaderTriangleStyle(
      size:    4.0,
      leftPad: 11.0,
      colors:  stateColors(p.tone(0.9))
    ),
    label:        makeLabelStyle(p),
    labelLeftPad: 28.0
  )

  with result.label:
    colors = stateColors(p.tone(1.25))

var DefaultSectionHeaderStyle = makeSectionHeaderStyle(getDarkPalette())

proc getDefaultSectionHeaderStyle*(): SectionHeaderStyle =
  DefaultSectionHeaderStyle.deepCopy

proc setDefaultSectionHeaderStyle*(style: SectionHeaderStyle) =
  DefaultSectionHeaderStyle = style.deepCopy

# }}}
# {{{ SubSectionHeaderStyle

proc makeSubSectionHeaderStyle(p: Palette): SectionHeaderStyle =
  result = SectionHeaderStyle(
    height:      25.0,
    hitRightPad: 13.0,

    box: BoxStyle(
      cornerRadius: 0.0,
      fillColors:   stateColors(p.darkened(0.05)),
      strokeWidth:  0.0
    ),
    separatorColor: p.background,

    triangle: SectionHeaderTriangleStyle(
      size:    3.0,
      leftPad: 21.0,
      colors:  stateColors(p.strongText)
    ),
    label:        makeLabelStyle(p),
    labelLeftPad: 38.0
  )

  with result.label:
    colors = stateColors(p.tone(1.5))

var DefaultSubSectionHeaderStyle =
  makeSubSectionHeaderStyle(getDarkPalette())

proc getDefaultSubSectionHeaderStyle*(): SectionHeaderStyle =
  DefaultSubSectionHeaderStyle.deepCopy

proc setDefaultSubSectionHeaderStyle*(style: SectionHeaderStyle) =
  DefaultSubSectionHeaderStyle = style.deepCopy

# }}}
# {{{ sectionHeader()
proc sectionHeader(id:           ItemId,
                   x, y, w:      float,
                   label:        string,
                   expanded_out: var bool,
                   subHeader:    bool,
                   tooltip:      string,
                   disabled:     bool,
                   style:        SectionHeaderStyle): bool =

  alias(ui, g_uiState)
  alias(ss, ui.sectionHeaderState)
  alias(s, style)

  let (x, y) = addDrawOffset(x, y)

  let h = s.height

  # Cascade-open sub-headers in action
  if ss.openSubHeaders:
    if subHeader:
      if not disabled: expanded_out = true
    else:
      ss.openSubHeaders = false

  else:
    # Hit testing
    if isHit(x, y, w - s.hitRightPad, h):
      setHot(id)
      if not disabled and ui.mbLeftDown and hasNoActiveItem():
        setActive(id)

    # LMB released over active widget means it was clicked
    if not ui.mbLeftDown and isHot(id) and isActive(id):

      # Ctrl+LMB cascade-opens all sub-headers of this header
      if not subHeader and ctrlDown():
        expanded_out      = true
        ss.openSubHeaders = true
      else:
        expanded_out = not expanded_out

  let expanded = expanded_out

  # Draw section header
  block:
    alias(dl, currDrawList)

    let (x, y, w, h) = snapToGrid(x, y, w, h, s.box.strokeWidth)

    let state = if   disabled: wsDisabled
                elif isHot(id) and hasNoActiveItem(): wsHover
                elif isHot(id) and isActive(id): wsDown
                else: wsNormal

    # Draw background
    dl.addBox(x, y, w, h, state, s.box)
    dl.addHorizLine(x, y+h, w, s.separatorColor)

    # Draw triangle
    let
      ts   = s.triangle.size
      tx   = x + s.triangle.leftPad
      ty   = y + h*0.5
      fill = s.triangle.colors.forState(state)

    if expanded:
      # Points down
      dl.addTriangle(x1 = tx,        y1 = ty - ts,
                     x2 = tx + ts*2, y2 = ty - ts,
                     x3 = tx + ts,   y3 = ty + ts*1.2, fill)
    else:
      # Points right
      dl.addTriangle(x1 = tx,          y1 = ty + ts,
                     x2 = tx,          y2 = ty - ts,
                     x3 = tx + ts*2.2, y3 = ty, fill)

    # Draw label
    dl.addLabel(x + s.labelLeftPad, y, w - s.labelLeftPad, h, label,
                state, s.label)

  if isHot(id):
    handleTooltip(id, tooltip)

  result = expanded_out

# }}}
# {{{ sectionHeader templates

template sectionHeader*(
  label:    string,
  expanded: var bool,
  tooltip:  string = "",
  disabled: bool = false,
  style:    SectionHeaderStyle = DefaultSectionHeaderStyle
): bool =

  let i = instantiationInfo(fullPaths=true)
  let id = getNextId(i.filename, i.line, label)

  nextRowHeight(style.height)

  autoLayoutPre(section=true)

  let result = sectionHeader(
    id, 0,
    g_uiState.autoLayoutState.y,
    g_uiState.autoLayoutState.rowWidth,
    label, expanded, subHeader=false,
    tooltip, disabled, style
  )

  autoLayoutPost(section=true)
  result


template subSectionHeader*(
  label:    string,
  expanded: var bool,
  tooltip:  string = "",
  disabled: bool = false,
  style:    SectionHeaderStyle = DefaultSubSectionHeaderStyle
): bool =

  let i = instantiationInfo(fullPaths=true)
  let id = getNextId(i.filename, i.line, label)

  nextRowHeight(style.height)

  autoLayoutPre(section=true)

  let result = sectionHeader(
    id, 0,
    g_uiState.autoLayoutState.y,
    g_uiState.autoLayoutState.rowWidth,
    label, expanded, subHeader=true,
    tooltip, disabled, style
  )

  autoLayoutPost(section=true)
  result

# }}}

# }}}

# vim: et:ts=2:sw=2:fdm=marker
