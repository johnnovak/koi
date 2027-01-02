# Draw lists, clips, custom drawing, and images

import std/math
import std/options

import glfw
import nanovg

import ../harness
import common
import koi
import koi/drawlist
import koi/renderer/nanovg as renderer

# {{{ Custom drawing
proc customDrawScenes() =
  proc drawState(vg: NVGContext, x, y, w, h: float, state: WidgetState) =
    vg.beginPath()
    vg.rect(x, y, w, h)
    vg.fillColor(hsl(0.1 * state.ord.float, 0.6, 0.5))
    vg.fill()

  proc drawText(vg: NVGContext, x, y: float, text: string) =
    vg.setFont(14, horizAlign=haLeft)
    vg.fillColor(white())
    discard vg.text(x, y, text)

  let drawButton: ButtonDrawProc =
    proc (vg: NVGContext, id: ItemId, x, y, w, h: float, label: string,
          state: WidgetState, style: ButtonStyle) =
      vg.drawState(x, y, w, h, state)
      vg.drawText(x+5, y + h*0.5, label)

  let drawToggleButton: ToggleButtonDrawProc =
    proc (vg: NVGContext, id: ItemId, x, y, w, h: float, label: string,
          state: WidgetState, style: ToggleButtonStyle) =
      vg.drawState(x, y, w, h, state)
      vg.drawText(x+5, y + h*0.5, label)

  let drawCheckBox: CheckBoxDrawProc =
    proc (vg: NVGContext, id: ItemId, x, y, w: float, checked: bool,
          state: WidgetState, style: CheckBoxStyle) =
      vg.drawState(x, y, w, w, state)
      vg.drawText(x+5, y + w*0.5, if checked: "+" else: "-")

  var
    toggle = false
    check  = false

  proc ui() =
    discard koi.button(10, 10, 100, 22, "Button", drawProc=drawButton.some)

    koi.toggleButton(10, 40, 100, 22, toggle, "Off", "On",
                     drawProc=drawToggleButton.some)

    koi.checkBox(10, 70, 22, check, drawProc=drawCheckBox.some)

  uiScene("custom-draw", ui)
  shot("normal")
  moveTo(20, 20); shot("button-hover")
  press();        shot("button-down")
  release()
  moveTo(20, 50); shot("toggle-hover")
  press();        shot("toggle-down")
  release();      shot("toggle-on")
  press();        shot("toggle-on-down")
  release()
  moveTo(20, 80)
  press();        shot("checkbox-down")
  release();      shot("checkbox-on")
  press();        shot("checkbox-on-down")
  release()

# }}}
# {{{ Images, views, popups, custom drawing
proc miscScenes() =
  var pixels = @[
    255'u8, 0, 0, 255,   0, 255, 0, 255,
    0, 0, 255, 255,      255, 255, 0, 128
  ]
  let
    image = vg.createImageRGBA(2, 2, {ifNearest}, pixels)
    paint = vg.imagePattern(0, 0, 100, 60, 0, image, 1.0)

  var popupOpen = false

  proc ui() =
    koi.image(20.4, 20.4, 80, 50, paint)

    koi.beginView(hashId("view"), 150, 20, 100, 60)
    koi.label(10, 5, 200, 22, "Clipped by the view")
    discard koi.button(60, 30, 80, 22, "Button")
    koi.addDrawLayer(koi.currentLayer(), vg):
      vg.beginPath()
      vg.fillColor(red())
      vg.circle(150, 80, 20)
      vg.fill()
    koi.endView()

    # A clip opened and closed in separate calls
    koi.addDrawLayer(koi.currentLayer(), vg):
      vg.save()
      vg.intersectScissor(20, 100, 60, 30)
    discard koi.button(10, 105, 110, 22, "Split clip")
    koi.addDrawLayer(koi.currentLayer(), vg):
      vg.restore()

    koi.addDrawLayer(layerGlobalOverlay, vg):
      vg.drawShadow(300, 20, 80, 40)
      vg.beginPath()
      vg.rect(300, 20, 80, 40)
      vg.fillColor(white(0.5))
      vg.fill()

    koi.beginView(hashId("view2"), 20, 150, 300, 60)
    if koi.button(10, 10, 110, 22, "Open popup"): popupOpen = true
    if popupOpen:
      if koi.beginPopup(150, 100, 10, 10, 110, 22):
        koi.label(10, 10, 100, 22, "In popup")
        if koi.button(10, 40, 100, 22, "Close"):
          koi.closePopup()
          popupOpen = false
        koi.endPopup()
      else: popupOpen = false
    koi.endView()
    discard koi.button(280, 200, 110, 22, "After the view")

  uiScene("misc", ui)
  shot("normal")
  click(40, 170);  frame()
  shot("popup")
  moveTo(80, 235); shot("popup-hover")
  press()
  queueButton(pressed=false)
  shot("popup-closing")
  shot("popup-closed")
  koi.closePopup()

# }}}
# {{{ Clip areas
proc clipScenes() =
  var text = "Text field that is cut off"

  proc fillAll(c: nanovg.Color) =
    koi.addDrawLayer(koi.currentLayer(), vg):
      vg.beginPath()
      vg.rect(0, 0, 1000, 1000)
      vg.fillColor(c)
      vg.fill()

  proc ui() =
    koi.beginView(hashId("outer"), 20, 20, 300, 200)
    fillAll(blue(0.3))

    # Custom drawing code can open a clip area in one call and close it in
    # another. This applies to everything between them.
    koi.addDrawLayer(koi.currentLayer(), vg):
      vg.save()
      vg.intersectScissor(40, 40, 200, 140)

    fillAll(green(0.3))
    koi.label(10, 25, 250, 22, "Label that is cut off on the left")
    discard koi.button(160, 50, 110, 22, "Button")
    koi.textField(160, 80, 110, 22, text)

    koi.beginView(hashId("inner"), 10, 110, 100, 200)
    fillAll(red(0.3))
    discard koi.button(40, 10, 110, 22, "Inner view")
    koi.endView()

    koi.beginView(hashId("outside"), 350, 110, 100, 50)
    fillAll(red())
    koi.endView()

    discard koi.button(120, 145, 110, 22, "Button")

    koi.addDrawLayer(koi.currentLayer(), vg):
      vg.restore()

    discard koi.button(240, 145, 110, 22, "Cut by the view")
    koi.endView()

    discard koi.button(240, 200, 110, 22, "After the view")

  uiScene("clip", ui)
  shot("split")

# }}}
# {{{ Paths and fills
proc drawListScenes() =
  # Draws with a separate draw list, as the ones of the layers are private
  var dl: DrawList

  proc circle(cx, cy, r: float, clockwise: bool) =
    let endAngle = if clockwise: 2*PI else: -2*PI

    dl.arc(cx, cy, r, 0, endAngle)
    dl.closePath()

  proc zigzag(x, y: float) =
    dl.beginPath()
    dl.moveTo(x, y)
    dl.lineTo(x+40, y)
    dl.lineTo(x+5, y+15)
    dl.lineTo(x+40, y+60)

  proc ui() =
    dl.clear()

    let
      fill   = rgb(0.9, 0.7, 0.2)
      stroke = black(0.8)

    # The hole doesn't depend on which circle is clockwise or comes first
    for i, (r1, cw1, r2, cw2) in [(40.0, true,  20.0, false),
                                  (40.0, false, 20.0, true),
                                  (20.0, true,  40.0, false)]:
      let cx = 60.0 + i.float*100

      dl.beginPath()
      circle(cx, 60, r1, cw1)
      circle(cx, 60, r2, cw2)
      dl.addPath(fill)

    # No hole, as both circles go the same way
    dl.beginPath()
    circle(360, 60, 40, clockwise=true)
    circle(360, 60, 20, clockwise=true)
    dl.addPath(fill, stroke, strokeWidth=2)

    # Filled island in the hole
    dl.beginPath()
    circle(460, 60, 40, clockwise=true)
    circle(460, 60, 30, clockwise=false)
    circle(460, 60, 15, clockwise=true)
    dl.addPath(fill)

    # Open paths; the first corner is cut off because of the miter limit
    for i, cap in [lcButt, lcRound, lcSquare]:
      zigzag(30 + i.float*80, 130)
      dl.addPath(strokeColor=stroke, strokeWidth=10, lineCap=cap)

    zigzag(270, 130)
    dl.addPath(fill, stroke, strokeWidth=3)

    # The same path drawn twice
    dl.beginPath()
    dl.moveTo(350, 190)
    dl.bezierTo(350, 110, 430, 210, 430, 130)
    dl.arc(440, 130, 30, 1.25*PI, 0.25*PI)
    dl.closePath()
    dl.addPath(strokeColor=white(0.3), strokeWidth=12)
    dl.addPath(fill, stroke, strokeWidth=2)

    # Box gradients: blurred edges, sharp edges, and a radial gradient
    for i, (cornerRadius, feather) in [(10.0, 30.0), (10.0, 0.0),
                                       (40.0, 80.0)]:
      let x = 40.0 + i.float*120

      dl.addRect(x-20, 220, 120, 120, CornerRadius(),
                 boxGradient(x, 240, 80, 80, cornerRadius, feather,
                             innerColor=white(), outerColor=blue(0.3)))

    dl.beginPath()
    circle(440, 280, 50, clockwise=true)
    circle(440, 280, 20, clockwise=false)
    dl.addPath(boxGradient(440, 280, 0, 0, 0, feather=100,
                           innerColor=red(), outerColor=black()))

    # The control points of the hole's curve go clockwise, but the curve itself
    # doesn't
    dl.beginPath()
    dl.moveTo(40, 348)
    dl.lineTo(140, 348)
    dl.lineTo(140, 408)
    dl.lineTo(40, 408)
    dl.closePath()
    dl.moveTo(90, 355)
    dl.bezierTo(48, 409, 72, 364, 120, 355)
    dl.closePath()
    dl.addPath(fill)

    koi.addDrawLayer(layerDefault, vg):
      dl.draw(vg)

  uiScene("draw-list", ui)
  shot("paths")

# }}}
# {{{ Text alignment
proc drawListTextScenes() =
  var dl: DrawList

  proc ui() =
    dl.clear()

    let font = vg.findFont("sans-bold")

    for i, horizAlign in [haLeft, haCenter, haRight]:
      for j, vertAlign in [vaTop, vaMiddle, vaBaseline, vaBottom]:
        let
          x = 80 + i.float*120
          y = 40 + j.float*60

        # Cross at the position of the text
        dl.addRect(x-50, y, 100, 1, CornerRadius(), black(0.5))
        dl.addRect(x, y-20, 1, 40, CornerRadius(), black(0.5))

        dl.addText(x, y, "Type", font, fontSize=20, horizAlign, vertAlign,
                   white())

    koi.addDrawLayer(layerDefault, vg):
      dl.draw(vg)

  uiScene("draw-list-text", ui)
  shot("alignment")

# }}}
# {{{ Rendering to images
proc renderToImageScenes() =
  let image = vg.renderToImage(80, 40, pxRatio=1.0, {}):
    vg.beginPath()
    vg.roundedRect(5, 5, 70, 30, 8)
    vg.fillColor(blue())
    vg.fill()

  proc ui() =
    koi.image(10, 10, 80, 40, vg.imagePattern(0, 0, 80, 40, 0, image, 1.0))

  uiScene("render-to-image", ui)
  shot("normal")
  vg.deleteImage(image)

# }}}
# {{{ Tinted images
#
# Image patterns multiply the image with their colour
proc tintedImageScene() =
  let image = vg.renderToImage(80, 40, pxRatio=1.0, {}):
    vg.beginPath()
    vg.roundedRect(5, 5, 70, 30, 8)
    vg.fillColor(white())
    vg.fill()

  var
    plain  = vg.imagePattern(10,  10, 80, 40, 0, image, 1.0)
    tinted = vg.imagePattern(100, 10, 80, 40, 0, image, 1.0)
    faint  = vg.imagePattern(190, 10, 80, 40, 0, image, 1.0)

  tinted.innerColor = rgb(1.0, 0.6, 0.0)
  faint.innerColor  = rgba(1.0, 0.6, 0.0, 0.4)

  proc ui() =
    koi.image( 10, 10, 80, 40, plain)
    koi.image(100, 10, 80, 40, tinted)
    koi.image(190, 10, 80, 40, faint)

  uiScene("tinted-images", ui)
  shot("normal")
  vg.deleteImage(image)

# }}}
# {{{ run*()
proc run*() =
  customDrawScenes()
  miscScenes()
  clipScenes()
  drawListScenes()
  drawListTextScenes()
  renderToImageScenes()
  tintedImageScene()

# }}}

# vim: et:ts=2:sw=2:fdm=marker
