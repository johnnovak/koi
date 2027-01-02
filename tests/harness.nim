# Drives Koi UIs with scripted input, and captures or compares screenshots.
#
# Must be compiled with -d:koiTest. The UI is rendered into an off-screen
# framebuffer; no window is shown.
#
# Screenshots depend on the GPU and the NanoVG version, so only compare the
# ones captured on the same machine.

import std/options
import std/os
import std/strformat
import std/tables

from glfw import DefaultOpenglWindowConfig, Window, getProcAddress, newWindow
import nanovg except Image
import pixie/common
import pixie/fileformats/png
import pixie/images

import koi
import koi/glad/gl

when not defined(koiTest):
  {.error: "The tests must be compiled with -d:koiTest".}

# {{{ Screenshots

# {{{ captureFramebuffer()
proc captureFramebuffer(w, h: int): Image =
  result = newImage(w, h)

  glPixelStorei(GL_PACK_ALIGNMENT, 1)
  glReadPixels(0, 0, w.GLsizei, h.GLsizei, GL_RGBA, GL_UNSIGNED_BYTE,
               result.data[0].addr)

  # The alpha of the framebuffer is never visible, and Pixie would use it to
  # convert the colours when saving the image
  for c in result.data.mitems: c.a = 255

  # OpenGL returns the bottom row first
  result.flipVertical()

# }}}

proc writePng(path: string, image: Image) =
  createDir(path.parentDir)
  writeFile(path, encodePng(image))

proc readPng(path: string): Image =
  decodePng(readFile(path)).convertToImage()

# {{{ diff()
proc diff(a, b: Image): tuple[pixels, maxDelta: int] =
  if a.width != b.width or a.height != b.height:
    return (a.width * a.height, 255)

  for i in 0..a.data.high:
    let
      p     = a.data[i]
      q     = b.data[i]
      delta = max([abs(p.r.int - q.r.int), abs(p.g.int - q.g.int),
                   abs(p.b.int - q.b.int)])

    if delta > 0: inc(result.pixels)
    result.maxDelta = max(result.maxDelta, delta)

# }}}

# }}}
# {{{ Setup

type
  Mode = enum mCapture, mCompare, mCommands

var
  vg*: NVGContext

  g_mode:   Mode
  g_refDir: string
  g_outDir: string

  g_win: Window

  g_fb:       NVGLUFramebuffer
  g_fbWidth:  int
  g_fbHeight: int

  g_groupName: string
  g_sceneName: string
  g_renderUI:  proc ()

  g_numShots: int
  g_numDiffs: int
  g_commands: OrderedTable[string, string]   # by group

proc frame*() =
  # Renders a single frame
  nvgluBindFramebuffer(g_fb)
  g_renderUI()

# {{{ parseArgs()
proc parseArgs() =
  let
    program = getAppFilename().extractFilename
    args    = commandLineParams()

  if args.len notin 2..3 or args[0] notin ["capture", "compare", "commands"]:
    echo fmt"Usage: {program} capture DIR"
    echo fmt"       {program} compare DIR [OUT]"
    echo fmt"       {program} commands DIR"
    echo ""
    echo "capture   Save the screenshots to DIR"
    echo "compare   Compare against the screenshots in DIR, and save the ones"
    echo "          that differ to OUT"
    echo "commands  Save a description of the draw commands to DIR"
    quit(1)

  g_mode = case args[0]
           of "capture": mCapture
           of "compare": mCompare
           else:         mCommands

  g_refDir = args[1]

  if g_mode in {mCapture, mCommands}: createDir(g_refDir)

  if args.len > 2:
    g_outDir = args[2]
    createDir(g_outDir)

# }}}
# {{{ initHarness*()
proc initHarness*(width, height: int) =
  # Sets up off-screen rendering
  glfw.initialize()

  var cfg = DefaultOpenglWindowConfig

  cfg.size    = (w: width.int32, h: height.int32)
  cfg.title   = "Koi tests"
  cfg.visible = false

  cfg.bits = (r: 8'i32.some, g: 8'i32.some, b: 8'i32.some,
              a: 8'i32.some, stencil: 8'i32.some, depth: 16'i32.some)

  cfg.nMultiSamples = 0

  when defined(macosx):
    cfg.version       = glfw.glv32
    cfg.forwardCompat = true
    cfg.profile       = glfw.opCoreProfile

  g_win = newWindow(cfg)

  nvgInit(getProcAddress)
  vg = nvgCreateContext({nifStencilStrokes, nifAntialias, nifDebug})

  if vg.createFont("sans",      "data/Roboto-Regular.ttf") == NoFont or
     vg.createFont("sans-bold", "data/Roboto-Bold.ttf") == NoFont:
    quit "Could not load the fonts; run the tests from the project root"

  koi.init(vg, getProcAddress)

  g_fbWidth  = width  * koi.TestPxRatio
  g_fbHeight = height * koi.TestPxRatio

  g_fb = vg.nvgluCreateFramebuffer(g_fbWidth, g_fbHeight, {})

  # Koi creates some images in the very first frame, which resets the bound
  # framebuffer
  g_renderUI = proc () =
    koi.beginFrame()
    koi.endFrame()

  frame()

# }}}
# {{{ deinitHarness*()
proc deinitHarness*() =
  nvgluDeleteFramebuffer(g_fb)
  koi.deinit()
  nvgDeleteContext(vg)
  glfw.terminate()

# }}}

proc startTests*(width, height: int) =
  parseArgs()
  initHarness(width, height)

# {{{ finishTests*()
proc finishTests*() =
  # Prints the results and exits
  deinitHarness()

  case g_mode
  of mCapture:
    echo fmt"{g_numShots} screenshots captured"

  of mCompare:
    echo fmt"{g_numShots} screenshots compared, {g_numDiffs} different"
    if g_numDiffs > 0: quit(1)

  of mCommands:
    for group, commands in g_commands:
      let name = if group == "": getAppFilename().extractFilename
                 else: group

      writeFile(g_refDir / fmt"{name}.txt", commands)

# }}}

# }}}
# {{{ Scenes

# {{{ group*()
proc group*(name: string, renderScenes: proc ()) =
  # Renders a group of scenes. Every group has its own subdirectory of
  # screenshots, and its own file of draw commands.
  g_groupName = name
  renderScenes()

# }}}
# {{{ scene*()
proc scene*(name: string, renderUI: proc ()) =
  # Starts a new scene with a clean UI state. `renderUI` must render a whole
  # frame, including the beginFrame() and endFrame() calls.
  g_sceneName = name
  g_renderUI  = renderUI

  koi.testReset()
  frame()

# }}}
# {{{ shot*()
proc shot*(name: string) =
  # Renders a frame, then captures or compares it
  frame()

  if g_mode == mCommands:
    # The UI scale only affects how the commands are drawn
    if koi.getScale() == 1.0:
      g_commands.mgetOrPut(g_groupName, "") &=
        fmt"=== {g_sceneName}-{name}" & "\n" &
        koi.testDrawCommands() & "\n"
    return

  let image = captureFramebuffer(g_fbWidth, g_fbHeight)
  inc(g_numShots)

  let
    filename = g_groupName / fmt"{g_sceneName}-{name}@{koi.getScale()}.png"
    refPath  = g_refDir / filename

  case g_mode
  of mCapture:
    writePng(refPath, image)

  of mCommands: discard

  of mCompare:
    var message = ""
    if not fileExists(refPath):
      message = "no reference screenshot"
    else:
      let d = diff(readPng(refPath), image)
      if d.pixels > 0:
        message = fmt"{d.pixels} pixels differ, max delta {d.maxDelta}"

    if message != "":
      inc(g_numDiffs)
      echo fmt"{filename}: {message}"
      if g_outDir != "": writePng(g_outDir / filename, image)

# }}}

# }}}
# {{{ Input events

# All of these render a frame after the input event, except for the queue*
# procs

proc queueButton*(pressed: bool, mods: set[ModifierKey] = {},
                  button: MouseButton = mbLeft) =
  koi.testEvent(Event(kind: ekMouseButton, button: button, pressed: pressed,
                      mods: mods))

proc queueKey*(k: Key, mods: set[ModifierKey] = {}) =
  koi.testEvent(Event(kind: ekKey, key: k, action: kaDown, mods: mods))

proc moveTo*(x, y: float) =
  koi.testMoveMouse(x, y)
  frame()

proc press*(mods: set[ModifierKey] = {}) =
  queueButton(pressed=true, mods)
  frame()

proc release*(mods: set[ModifierKey] = {}) =
  queueButton(pressed=false, mods)
  frame()

proc click*(x, y: float) =
  moveTo(x, y)
  press()
  release()

proc drag*(x1, y1, x2, y2: float) =
  # Doesn't release the button
  moveTo(x1, y1)
  press()
  moveTo(x2, y2)

proc scroll*(oy: float) =
  koi.testEvent(Event(kind: ekScroll, ox: 0, oy: oy))
  frame()

proc key*(k: Key, mods: set[ModifierKey] = {}) =
  queueKey(k, mods)
  frame()

proc holdKey*(k: Key)    = koi.testHoldKey(k, down=true)
proc releaseKey*(k: Key) = koi.testHoldKey(k, down=false)

proc typeText*(s: string) =
  koi.testTypeText(s)
  frame()

proc wait*(seconds: float) =
  koi.testAdvanceTime(seconds)
  frame()

# }}}

# vim: et:ts=2:sw=2:fdm=marker
