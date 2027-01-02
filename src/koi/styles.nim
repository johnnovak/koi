# What the styles of all widgets are made of

import std/math

import nanovg except TextRow   # clashes with Koi's

import koi/drawlist except Color   # clashes with NanoVG's
import koi/shapes
import koi/utils

import koi/core {.all.}


# {{{ Common styles

# {{{ StateColors*
#
# The colours of a part of a widget in each `WidgetState`
type StateColors* = object
  normal*:         Color
  hover*:          Color
  down*:           Color
  active*:         Color
  activeHover*:    Color
  activeDown*:     Color
  disabled*:       Color
  activeDisabled*: Color

# }}}
# {{{ stateColors*()
func stateColors*(normal:         Color,
                  hover:          Color = normal,
                  down:           Color = hover,
                  active:         Color = normal,
                  activeHover:    Color = active,
                  activeDown:     Color = down,
                  disabled:       Color = normal.scaleAlpha(0.5),
                  activeDisabled: Color = active.scaleAlpha(0.5)
                 ): StateColors =

  # The colours that aren't given default to a similar state. Disabled widgets
  # are half-transparent.
  StateColors(
    normal:         normal,
    hover:          hover,
    down:           down,
    active:         active,
    activeHover:    activeHover,
    activeDown:     activeDown,
    disabled:       disabled,
    activeDisabled: activeDisabled
  )

# }}}
# {{{ forState*()
func forState*(colors: StateColors, state: WidgetState): Color =
  case state
  of wsNormal:         colors.normal
  of wsHover:          colors.hover
  of wsDown:           colors.down
  of wsActive:         colors.active
  of wsActiveHover:    colors.activeHover
  of wsActiveDown:     colors.activeDown
  of wsDisabled:       colors.disabled
  of wsActiveDisabled: colors.activeDisabled

# }}}
# {{{ Palette*
#
# The colours and the font all the default styles are made from. All other
# colours are derived from these.
type Palette* = object
  background*:   Color  # behind the widgets, and the base of neutral colours
  widget*:       Color  # buttons, fields, drop-downs, checkboxes
  accent*:       Color  # selected and pressed widgets, cursor, selection
  text*:         Color  # text on the background

  cornerRadius*: float
  fontFace*:     string
  fontSize*:     float

# }}}
# {{{ getDarkPalette*()
func getDarkPalette*(): Palette =
  # The default styles are made from this
  Palette(
    background:   gray(0.3),
    widget:       gray(0.6),
    accent:       rgb(1.0, 0.65, 0.0),
    text:         gray(0.7),

    cornerRadius: 5.0,
    fontFace:     "sans-bold",
    fontSize:     14.0
  )

# }}}
# {{{ getLightPalette*()
func getLightPalette*(): Palette =
  result = getDarkPalette()

  result.background = gray(0.93)
  result.widget     = gray(0.78)
  result.text       = gray(0.15)

# }}}

# }}}
# {{{ Palette formulas

# {{{ shade()
func shade(c: Color, amount: float): Color =
  # Makes a colour lighter, or darker if `amount` is negative
  rgba(clamp(c.r + amount, 0.0, 1.0),
       clamp(c.g + amount, 0.0, 1.0),
       clamp(c.b + amount, 0.0, 1.0), c.a)

# }}}
# {{{ luminance()
func toLinear(v: float): float =
  if v <= 0.04045: v / 12.92
  else: pow((v + 0.055) / 1.055, 2.4)

func toSRGB(v: float): float =
  if v <= 0.0031308: v * 12.92
  else: 1.055 * pow(v, 1/2.4) - 0.055

func luminance(c: Color): float =
  # Relative luminance, as defined by WCAG
  0.2126*toLinear(c.r) + 0.7152*toLinear(c.g) + 0.0722*toLinear(c.b)

# }}}
# {{{ contrast()
func contrast(a, b: Color): float =
  # Contrast ratio, from 1 to 21
  let
    la = luminance(a)
    lb = luminance(b)

  (max(la, lb) + 0.05) / (min(la, lb) + 0.05)

# }}}
# {{{ isDark()
func isDark(p: Palette): bool =
  luminance(p.text) > luminance(p.background)

# }}}
# {{{ mix()
func mix(a, b: Color, amount: float): Color =
  # `a` at 0, `b` at 1. Goes further in the same direction outside of this
  # range.
  func mix(a, b: float): float =
    clamp(a + (b-a)*amount, 0.0, 1.0)

  rgb(mix(a.r, b.r), mix(a.g, b.g), mix(a.b, b.b))

# }}}
# {{{ withLuminance()
func withLuminance(c: Color, lum: float): Color =
  # Makes a colour lighter or darker until it has the given luminance, without
  # changing its hue
  let old = luminance(c)

  func adjust(v: float): float =
    let
      l   = toLinear(v)
      new = if lum < old: l * (lum / old)
            else:         l + (1-l) * (lum-old) / max(1-old, 0.001)

    clamp(toSRGB(new), 0.0, 1.0)

  rgb(adjust(c.r), adjust(c.g), adjust(c.b))

# }}}
# {{{ tone()
func tone(p: Palette, amount: float): Color =
  # The text colour at 1, and stronger above that. Only for text, as anything
  # else would change with the text colour.
  mix(p.background, p.text, amount)

# }}}
# {{{ recessed()
func recessed(p: Palette, amount: float): Color =
  # The background colour, but further away from the text: darker in dark
  # palettes, lighter in light ones
  p.background.shade(if p.isDark: -amount else: amount)

# }}}
# {{{ darkened()
func darkened(p: Palette, amount: float): Color =
  # Darker than the background in both dark and light palettes
  p.background.shade(-amount)

# }}}
# {{{ onBackground()
func onBackground(p: Palette, c: Color): Color =
  # What a transparent colour looks like on the background
  mix(p.background, c, c.a)

# }}}
# {{{ widgetTone()
func widgetTone(p: Palette, amount: float): Color =
  # The background colour at 0, a darker widget colour at 1. It's darker so
  # text is readable on it in dark palettes, and so it stands out from the
  # background in light ones.
  let
    darkest = if p.isDark: p.background else: black()
    darker  = mix(darkest, p.widget, 0.7)

  mix(p.background, darker, amount)

# }}}
# {{{ behindText()
func behindText(p: Palette, c: Color): Color =
  # Limits a colour to what `strongText` is readable on: not too light in dark
  # palettes, and not too dark in light ones. This is for sliders, where the
  # same text is partly on the bar and partly on the track, so the colour of the
  # text can't depend on either. The limit in dark palettes is just above the
  # default widget colour.
  let
    lum   = luminance(c)
    limit = if p.isDark: min(lum, 0.32) else: max(lum, 0.1)

  if limit == lum: c else: c.withLuminance(limit)

# }}}
# {{{ strongText()
func strongText(p: Palette): Color =
  # Text that stands out from normal text
  p.tone(1.75)

# }}}
# {{{ textOn()
func textOn(p: Palette, fill: Color): Color =
  # Readable text on top of any colour. The opposite colour is about as dark or
  # as light as the background, but it has the hue of the text.
  let
    opposite = p.text.withLuminance(luminance(p.recessed(0.05)))
    fill     = p.onBackground(fill)

  if contrast(p.strongText, fill) > contrast(opposite, fill): p.strongText
  else: opposite

# }}}
# {{{ hoverColor()
func hoverColor(p: Palette, c: Color, amount = 0.1): Color =
  # Lighter in dark palettes, darker in light ones. Transparent colours also get
  # more opaque, otherwise the change wouldn't be visible.
  let
    shaded  = c.shade(if p.isDark: amount else: -amount)
    overlay = if p.isDark: white() else: black()
    added   = (1-c.a) * 0.15
    alpha   = c.a + added

  if added == 0: shaded
  else:          mix(shaded, overlay, added / alpha).withAlpha(alpha)

# }}}
# {{{ pressedColor()
func pressedColor(p: Palette): Color =
  p.accent.shade(-0.1)

# }}}
# {{{ barColor()
func barColor(p: Palette, track: Color): Color =
  # The bar of sliders and the thumb of scroll bars, on a track that has the
  # widget colour. If that's too similar, it's a shade of the track instead.
  let
    bar   = p.recessed(0.05)
    track = p.onBackground(track)

  if contrast(bar, track) > 1.15: bar
  else: p.hoverColor(track, 0.15)

# }}}
# {{{ widgetFills()
func widgetFills(p: Palette): StateColors =
  # Buttons and radio buttons
  stateColors(normal=p.widget, hover=p.hoverColor(p.widget),
              down=p.pressedColor, active=p.accent,
              activeHover=p.hoverColor(p.accent))

# }}}
# {{{ widgetTexts()
func widgetTexts(p: Palette): StateColors =
  # Text on `widgetFills`
  let
    fills  = p.widgetFills
    normal = p.textOn(fills.normal)
    active = p.textOn(fills.active)

  stateColors(normal=normal, hover=p.textOn(fills.hover),
              down=p.textOn(fills.down), active=active,
              activeHover=p.textOn(fills.activeHover),
              disabled=normal.withAlpha(0.7),
              activeDisabled=active.withAlpha(0.7))

# }}}
# {{{ toggleFills()
func toggleFills(p: Palette): StateColors =
  # Toggle buttons, which look pushed in when they're on
  stateColors(normal=p.widget, hover=p.hoverColor(p.widget),
              down=p.recessed(-0.05), active=p.recessed(0.05),
              activeHover=p.recessed(0.03))

# }}}
# {{{ toggleTexts()
func toggleTexts(p: Palette): StateColors =
  # Text on `toggleFills`
  let
    fills  = p.toggleFills
    normal = p.textOn(fills.normal)
    active = p.textOn(fills.active)

  stateColors(normal=normal, hover=p.textOn(fills.hover),
              down=p.textOn(fills.down), active=active,
              disabled=normal.withAlpha(0.7),
              activeDisabled=active.withAlpha(0.7))

# }}}
# {{{ fieldFills()
func fieldFills(p: Palette): StateColors =
  # Text fields and text areas, which are active while they're being edited
  stateColors(normal=p.widget, hover=p.hoverColor(p.widget),
              active=p.recessed(0.05), disabled=p.recessed(0.07))

# }}}
# {{{ fieldTexts()
func fieldTexts(p: Palette): StateColors =
  # Text on `fieldFills`
  let fills = p.fieldFills

  stateColors(normal=p.textOn(fills.normal), hover=p.textOn(fills.hover),
              active=p.text, disabled=p.text.withAlpha(0.5))

# }}}
# {{{ selectionColor()
func selectionColor(p: Palette): Color =
  # The background of selected text
  p.accent.withAlpha(0.4)

# }}}
# {{{ smallRadius()
func smallRadius(p: Palette): float =
  # For parts inside of other parts
  p.cornerRadius * 0.8

# }}}

# }}}
# {{{ Boxes

# {{{ BoxStyle*
#
# A rectangle with a fill and a stroke, such as the background of a widget.
# Widgets without states only use the `normal` colours.
type BoxStyle* = ref object
  cornerRadius*: float
  fillColors*:   StateColors
  strokeWidth*:  float
  strokeColors*: StateColors

# }}}
# {{{ addBox()
proc addBox(dl: var DrawList; x, y, w, h: float; cornerRadius: CornerRadius;
            state: WidgetState, style: BoxStyle, alpha: float = 1.0) =
  alias(s, style)

  dl.addRect(x, y, w, h, cornerRadius,
             fill=s.fillColors.forState(state).scaleAlpha(alpha),
             strokeColor=s.strokeColors.forState(state).scaleAlpha(alpha),
             s.strokeWidth)

proc addBox(dl: var DrawList; x, y, w, h: float;
            state: WidgetState, style: BoxStyle, alpha: float = 1.0) =

  dl.addBox(x, y, w, h, cornerRadius(style.cornerRadius), state, style, alpha)

# }}}

# }}}
# {{{ Shadow

# {{{ Shadow style
type ShadowStyle* = ref object
  enabled*:      bool
  xOffset*:      float
  yOffset*:      float
  widthOffset*:  float
  heightOffset*: float
  cornerRadius*: float
  feather*:      float
  color*:        Color

proc makeShadowStyle(p: Palette): ShadowStyle =
  ShadowStyle(
    enabled:      true,
    xOffset:      1.0,
    yOffset:      1.0,
    widthOffset:  0.0,
    heightOffset: 0.0,
    cornerRadius: p.cornerRadius + 3,
    feather:      8.0,
    color:        black(0.4)
  )

var DefaultShadowStyle = makeShadowStyle(getDarkPalette())

proc getDefaultShadowStyle*(): ShadowStyle =
  DefaultShadowStyle.deepCopy

proc setDefaultShadowStyle*(style: ShadowStyle) =
  DefaultShadowStyle = style.deepCopy

# }}}
# {{{ drawShadow*()
proc drawShadow*(vg: NVGContext, x, y, w, h: float,
                 style: ShadowStyle = DefaultShadowStyle) =
  alias(s, style)

  if s.enabled:
    let (x, y, w, h) = snapToGrid(x, y, w, h)

    let shadow = vg.boxGradient(x + s.xOffset,
                                y + s.yOffset,
                                w + s.widthOffset,
                                h + s.heightOffset,
                                s.cornerRadius, s.feather,
                                s.color, black(0.0))
    vg.fillPaint(shadow)

    vg.beginPath()
    vg.rect(
      x + s.xOffset - s.feather*0.5,
      y + s.yOffset - s.feather*0.5,
      w + s.widthOffset + s.feather,
      h + s.heightOffset + s.feather,
    )
    vg.fill()

# }}}
# {{{ addShadow()
proc addShadow(dl: var DrawList; x, y, w, h: float; style: ShadowStyle,
               alpha: float = 1.0) =
  alias(s, style)

  if s.enabled:
    let (x, y, w, h) = snapToGrid(x, y, w, h)

    dl.addShadow(x + s.xOffset, y + s.yOffset,
                 w + s.widthOffset, h + s.heightOffset,
                 s.cornerRadius, s.feather, s.color.scaleAlpha(alpha))

# }}}

# }}}

# vim: et:ts=2:sw=2:fdm=marker
