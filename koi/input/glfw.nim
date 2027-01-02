# Gets the input from GLFW, along with everything else Koi needs from the
# window and the system: the cursor, the clipboard, the time, and the window
# size.
#
# This is the only part that knows about GLFW. To support another library, write
# a module like this one for it. All procs use the window of the current OpenGL
# context, and sizes and positions are in the units of the window, without Koi's
# scale factor.

import std/enumutils
import std/strutils
import std/unicode

# With `pkg`, as this module has the same name. Only the procs of the window are
# imported, as the types have the same names as Koi's.
from pkg/glfw import `clipboardString=`, `cursor=`, `cursorMode=`,
                     `cursorPos=`, `lockKeyMods=`, clipboardString,
                     currentContext, cursorPos, framebufferSize, size

import ../cursor
import ../events


# {{{ Types

type
  KeyProc*         = proc (key: Key, action: KeyAction, mods: set[ModifierKey])
  CharProc*        = proc (codePoint: Rune)
  MouseButtonProc* = proc (button: MouseButton, pressed: bool,
                           mods: set[ModifierKey])
  ScrollProc*      = proc (ox, oy: float64)

# }}}
# {{{ Globals

var
  g_keyProc:         KeyProc
  g_charProc:        CharProc
  g_mouseButtonProc: MouseButtonProc
  g_scrollProc:      ScrollProc

  g_cursors: array[CursorShape, glfw.Cursor]

# }}}
# {{{ Conversions

# {{{ values()
func values(T: typedesc[enum]): seq[(string, int)] =
  # The names of an enum with their values. The case is ignored, as GLFW's
  # `keyl` is the odd one out.
  for e in T.items: result.add((e.symbolName.toLowerAscii, e.ord))

# }}}

# Koi's types have the same values as GLFW's, so they can simply be cast
static:
  doAssert Key.values         == glfw.Key.values
  doAssert KeyAction.values   == glfw.KeyAction.values
  doAssert ModifierKey.values == glfw.ModifierKey.values
  doAssert MouseButton.values == glfw.MouseButton.values

func toKey(k: glfw.Key): Key = cast[Key](k)

func toKeyAction(a: glfw.KeyAction): KeyAction = cast[KeyAction](a)

func toMouseButton(b: glfw.MouseButton): MouseButton = cast[MouseButton](b)

func toModifierKeys(mods: set[glfw.ModifierKey]): set[ModifierKey] =
  cast[set[ModifierKey]](mods)

func toGlfwCursorShape(cs: CursorShape): glfw.CursorShape =
  case cs
  of csArrow:      glfw.csArrow
  of csIBeam:      glfw.csIBeam
  of csCrosshair:  glfw.csCrosshair
  of csHand:       glfw.csHand
  of csResizeEW:   glfw.csResizeEW
  of csResizeNS:   glfw.csResizeNS
  of csResizeNWSE: glfw.csResizeNWSE
  of csResizeNESW: glfw.csResizeNESW
  of csResizeAll:  glfw.csResizeAll
  of csNotAllowed: glfw.csNotAllowed

# }}}
# {{{ Callbacks

proc keyCb(win: glfw.Window, key: glfw.Key, scanCode: int32,
           action: glfw.KeyAction, mods: set[glfw.ModifierKey]) =

  g_keyProc(key.toKey, action.toKeyAction, mods.toModifierKeys)

proc charCb(win: glfw.Window, codePoint: Rune) = g_charProc(codePoint)

proc mouseButtonCb(win: glfw.Window, button: glfw.MouseButton, pressed: bool,
                   mods: set[glfw.ModifierKey]) =

  g_mouseButtonProc(button.toMouseButton, pressed, mods.toModifierKeys)

proc scrollCb(win: glfw.Window, offset: tuple[x, y: float64]) =
  # The scroll callback seems to only be called during pollEvents/waitEvents.
  # GLFW coalesces all scroll events since the last poll into a single event.
  g_scrollProc(offset.x, offset.y)

# }}}

# {{{ Time

proc getTime*(): float = glfw.getTime()

# }}}
# {{{ Window

proc windowSize*(): tuple[w, h: int] =
  currentContext().size

proc framebufferSize*(): tuple[w, h: int] =
  currentContext().framebufferSize

# }}}
# {{{ Clipboard

proc toClipboard*(s: string) =
  currentContext().clipboardString = s

proc fromClipboard*(): string =
  # Returns an empty string if the clipboard has no text in it
  try:
    $currentContext().clipboardString
  except glfw.GLFWError:
    ""

# }}}
# {{{ Mouse cursor

proc cursorPos*(): tuple[x, y: float64] =
  currentContext().cursorPos

proc setCursorPos*(x, y: float64) =
  currentContext().cursorPos = (x, y)

proc showCursor*() =
  currentContext().cursorMode = glfw.cmNormal

proc hideCursor*() =
  currentContext().cursorMode = glfw.cmHidden

proc disableCursor*() =
  currentContext().cursorMode = glfw.cmDisabled

proc setCursorShape*(cs: CursorShape) =
  currentContext().cursor = g_cursors[cs]

# }}}

# {{{ init*()
proc init*(keyProc: KeyProc, charProc: CharProc,
           mouseButtonProc: MouseButtonProc, scrollProc: ScrollProc) =

  g_keyProc         = keyProc
  g_charProc        = charProc
  g_mouseButtonProc = mouseButtonProc
  g_scrollProc      = scrollProc

  # A shape that isn't available is nil, which shows the normal arrow
  for cs in CursorShape:
    g_cursors[cs] = glfw.createStandardCursor(cs.toGlfwCursorShape)

  let win = currentContext()

  win.keyCb         = keyCb
  win.charCb        = charCb
  win.mouseButtonCb = mouseButtonCb
  win.scrollCb      = scrollCb

  # LockKeyMods must be enabled so we can differentiate between keypad keys
  # and keypad cursor movement keys
  win.lockKeyMods = true

  glfw.swapInterval(1)

# }}}
# {{{ deinit*()
proc deinit*() =
  for cursor in g_cursors: glfw.destroyCursor(cursor)

# }}}

# vim: et:ts=2:sw=2:fdm=marker
