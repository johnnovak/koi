# Auto-layout

import nanovg

import ../harness
import common
import koi
import koi/drawlist

# {{{ Layout
proc layoutScenes() =
  var
    pixels = @[255'u8, 0, 0, 255,  0, 255, 0, 255]
    idx    = 0
    text   = "Text"

  let
    image = vg.createImageRGBA(2, 1, {ifNearest, ifRepeatX}, pixels)
    paint = vg.imagePattern(0, 0, 20, 20, 0, image, 1.0)

  proc customItem(color: nanovg.Color) =
    koi.nextItemHeight(10)
    koi.autoLayoutPre()

    let
      x = koi.autoLayoutNextX() + 10
      y = koi.autoLayoutNextY() + 10
      w = koi.autoLayoutNextItemWidth()
      h = koi.autoLayoutNextItemHeight()

    koi.addDrawLayer(koi.currentLayer(), vg):
      vg.beginPath()
      vg.rect(x, y, w, h)
      vg.fillColor(color)
      vg.fill()

    koi.autoLayoutPost()

  proc ui() =
    koi.beginView(hashId("view"), 10, 10, 300, 300)

    var ap = DefaultAutoLayoutParams

    ap.rowWidth    = 300
    ap.itemsPerRow = 3
    ap.labelWidth  = 100

    initAutoLayout(ap)

    koi.label("First")
    koi.nextItemWidth(120)
    koi.image(paint)
    koi.nextItemWidth(40)
    discard koi.button("B")

    koi.nextRowHeight(40)
    koi.label("Row height")
    koi.nextItemWidth(120)
    koi.nextItemHeight(20)
    koi.textField(text)
    koi.nextItemWidth(60)
    koi.dropDown(@["One", "Two"], idx)

    customItem(red())
    customItem(blue())
    koi.nextLayoutColumn()

    koi.label("Last row")

    koi.endView()

  uiScene("layout", ui)
  shot("normal")
  vg.deleteImage(image)

# }}}
# {{{ Images in high rows
proc imageLayoutScenes() =
  var pixels = @[255'u8, 255, 255, 255]

  let
    image = vg.createImageRGBA(1, 1, {ifRepeatX, ifRepeatY}, pixels)
    paint = vg.imagePattern(0, 0, 20, 20, 0, image, 1.0)

  proc ui() =
    koi.beginView(10, 10, 300, 200)

    var ap = DefaultAutoLayoutParams
    ap.rowWidth = 300
    initAutoLayout(ap)

    koi.nextRowHeight(60)
    koi.label("Image")
    koi.image(paint)
    koi.endView()

  uiScene("image-layout", ui)
  shot("normal")
  vg.deleteImage(image)

# }}}
# {{{ Auto-layout without parameters
proc defaultLayoutScenes() =
  proc ui() =
    koi.label("Hello")
    koi.label("there")

  uiScene("default-layout", ui)
  for _ in 1..3: frame()
  shot("normal")

# }}}
# {{{ Size of the next item
proc nextItemSizeScenes() =
  proc ui() =
    koi.beginView(10, 10, 300, 300)

    var ap = DefaultAutoLayoutParams
    ap.rowWidth = 300
    initAutoLayout(ap)

    # Must not affect the first item of the next row
    koi.nextRowHeight(40)
    koi.label("Tall")
    koi.nextItemHeight(40)
    discard koi.button("Button 1")
    koi.nextRowHeight(40)
    discard koi.button("Button 2")
    koi.label("Second")

    # Replaces the label width in the first column
    koi.nextItemWidth(80)
    discard koi.button("Narrow")
    discard koi.button("The rest")

    koi.endView()

  uiScene("next-item-size", ui)
  shot("normal")

# }}}
# {{{ run*()
proc run*() =
  layoutScenes()
  imageLayoutScenes()
  defaultLayoutScenes()
  nextItemSizeScenes()

# }}}

# vim: et:ts=2:sw=2:fdm=marker
