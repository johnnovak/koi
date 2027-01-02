# Setting up Koi, and the start and end of every frame

import std/options

import nanovg

import koi/events
import koi/glad/gl
from koi/input/glfw as input import nil
import koi/renderer/nanovg as renderer
import koi/ringbuffer
import koi/utils

import koi/core {.all.}
import koi/shortcuts {.all.}
import koi/widgets/tooltip {.all.}
import koi/widgets/scrollbar {.all.}
import koi/widgets/slider {.all.}
import koi/widgets/color {.all.}

when defined(koiTest):
  import std/strutils
  import std/unicode

  import koi/drawlist except Color   # clashes with NanoVG's


# {{{ General

# {{{ getScale*()
proc getScale*(): float=
  g_uiState.scale

# }}}
# {{{ setScale*()
proc setScale*(scale: float) =
  assert(scale > 0.0)
  g_uiState.scale = scale

# }}}
# {{{ init*()

proc init*(nvg: NVGContext, getProcAddress: proc) =
  if not gladLoadGL(getProcAddress):
    quit "Error initialising OpenGL"

  g_nvgContext = nvg

  input.init(keyCb, charCb, mouseButtonCb, scrollCb)

  # Default to OS-appropriate shortcuts
  let shortcutMode = when defined(windows): smWindows
                     elif defined(macosx):  smMac
                     else:                  smLinux

  setShortcuts(shortcutMode)
  setScale(1.0)
  setFramesLeft()

# }}}
# {{{ deinit*()

proc deinit*() =
  input.deinit()

# }}}
# {{{ beginFrame*()

proc beginFrame*() =
  alias(ui, g_uiState)
  alias(vg, g_nvgContext)

  let (winWidth, winHeight) = input.windowSize()

  ui.winWidth  = winWidth.float  / g_uiState.scale
  ui.winHeight = winHeight.float / g_uiState.scale

  ui.drawOffsetStack = @[
    DrawOffset(ox: 0, oy: 0)
  ]

  ui.currentLayer = layerDefault

  # Store mouse state
  ui.lastMx = ui.mx
  ui.lastMy = ui.my

  if ui.widgetMouseDrag:
    (ui.dx, ui.dy) = currCursorPos()
    ui.dx /= g_uiState.scale
    ui.dy /= g_uiState.scale
  else:
    (ui.mx, ui.my) = currCursorPos()
    ui.mx /= g_uiState.scale
    ui.my /= g_uiState.scale

  ui.hasEvent = false
  ui.eventHandled = false

  # Get next pending event from the queue
  if g_eventBuf.canRead():
    ui.currEvent = g_eventBuf.read().get
    ui.hasEvent = true
    let ev = ui.currEvent

    setFramesLeft()

    # Update current mouse button state
    if ev.kind == ekMouseButton:
      case ev.button
      of mbLeft:
        ui.mbLeftDown = ev.pressed

        if ev.pressed:
          ui.lastMbLeftDownX = ui.mbLeftDownX
          ui.lastMbLeftDownY = ui.mbLeftDownY
          ui.lastMbLeftDownT = ui.mbLeftDownT

          ui.mbLeftDownT = currTime()
          ui.mbLeftDownX = ui.mx
          ui.mbLeftDownY = ui.my

      of mbRight:  ui.mbRightDown  = ev.pressed
      of mbMiddle: ui.mbMiddleDown = ev.pressed
      else: discard

  # Reset hot item
  ui.hotItem = 0

  # Reset hit area clipping
  resetHitClip()
  ui.hitClipStack                = @[]
  ui.scrollViewState.activeItems = @[]

  # Reset auto-layout
  initAutoLayout(DefaultAutoLayoutParams)

  # Clear all draw layers
  clearDrawLayers()

  # Render to FBO before starting the main frame
  if g_checkeredImage == NoImage:
    createCheckeredImage(vg)

  # Update and render
  let (fbWidth, fbHeight) = currFramebufferSize()
  glViewport(0, 0, fbWidth.GLsizei, fbHeight.GLsizei)

  glClear(GL_COLOR_BUFFER_BIT or
          GL_DEPTH_BUFFER_BIT or
          GL_STENCIL_BUFFER_BIT)

  vg.beginFrame(ui.winWidth, ui.winHeight, getPxRatio())

# }}}
# {{{ endFrame*()

proc endFrame*() =
  alias(ui, g_uiState)
  alias(vg, g_nvgContext)

  # Post-frame processing
  tooltipPost()

  input.setCursorShape(ui.cursorShape)

  drawDrawLayers(g_nvgContext)

  # Widget specific postprocessing
  #
  # NOTE: These must be called before the "Active state reset" section below
  # as they usually depend on the pre-reset value of the activeItem!
  scrollBarPost()
  sliderPost()

  # Active state reset
  if ui.mbLeftDown or ui.mbRightDown or ui.mbMiddleDown:
    if ui.activeItem == 0 and ui.hotItem == 0:
      # LMB was pressed outside of any widget. We need to mark this as
      # a separate state so we can't just "drag into" a widget while the LMB
      # is being depressed and activate it
      ui.activeItem = -1
  else:
    if ui.activeItem != 0:
      # If the LMB was released inside the active widget, that has already
      # been handled at this point--we're just clearing the active item here.
      # This also takes care of the case when the LMB was depressed inside the
      # widget but released outside of it.
      ui.activeItem = 0

  # Decrement remaining frames counter
  if ui.framesLeft > 0: dec(ui.framesLeft)

  vg.endFrame()

# }}}
# {{{ shouldRenderNextFrame*()
proc shouldRenderNextFrame*(): bool =
  alias(ui, g_uiState)
  ui.framesLeft > 0

# }}}
# {{{ nvgContext*()
proc nvgContext*(): NVGContext =
  g_nvgContext

# }}}

# {{{ Test API
when defined(koiTest):
  proc testDrawCommands*(): string =
    # Describes the draw commands of the last frame
    for layer, dl in g_drawLayers:
      let commands = $dl
      if commands != "":
        result &= $layer & "\n" & commands.strip().indent(2) & "\n"

  proc testReset*() =
    # Resets all UI state except for the scale factor
    let scale = g_uiState.scale
    g_uiState = UIState(scale: scale)

    g_nextIdString  = ""
    g_testMouseX    = -1000
    g_testMouseY    = -1000
    g_testTime      = 100
    g_testClipboard = ""

    clearCharBuf()
    clearEventBuf()

  proc testMoveMouse*(x, y: float) =
    # Coordinates are in virtual pixels
    g_testMouseX = x * g_uiState.scale
    g_testMouseY = y * g_uiState.scale

  proc testAdvanceTime*(seconds: float) = g_testTime += seconds

  proc testEvent*(ev: Event) = discard g_eventBuf.write(ev)

  proc testHoldKey*(key: Key, down: bool) =
    # Only updates the key's state; doesn't generate any events
    g_uiState.keyStates[ord(key)] = down

  proc testTypeText*(s: string) =
    for r in s.runes: charCb(r)

# }}}

# }}}

# vim: et:ts=2:sw=2:fdm=marker
