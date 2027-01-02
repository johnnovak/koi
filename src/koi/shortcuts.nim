# Keyboard shortcuts of the widgets

import std/hashes
import std/tables

import koi/events
import koi/utils


type KeyShortcut* = object
  key*:    Key
  mods*:   set[ModifierKey]

# {{{ mkKeyShortcut*()
func mkKeyShortcut*(k: Key, m: set[ModifierKey] = {}): KeyShortcut {.inline.} =
  # always ignore caps lock state
  var m = m - {mkCapsLock}

  # ignore numlock state mod non-keypad shortcuts
  if not (k >= keyKp0 and k <= keyKpDecimal):
    m =  m - {mkNumLock}

  KeyShortcut(key: k, mods: m)

# }}}

# {{{ Shortcuts

type TextEditShortcuts = enum
  tesCursorOneCharLeft,
  tesCursorOneCharRight,
  tesCursorToPreviousWord,
  tesCursorToNextWord,
  tesCursorToLineStart,
  tesCursorToLineEnd,
  tesCursorToDocumentStart,
  tesCursorToDocumentEnd,
  tesCursorToPreviousLine,
  tesCursorToNextLine,
  tesCursorPageUp,
  tesCursorPageDown,

  tesSelectionAll,
  tesSelectionOneCharLeft,
  tesSelectionOneCharRight,
  tesSelectionToPreviousWord,
  tesSelectionToNextWord,
  tesSelectionToLineStart,
  tesSelectionToLineEnd,
  tesSelectionToDocumentStart,
  tesSelectionToDocumentEnd,
  tesSelectionToPreviousLine,
  tesSelectionToNextLine,
  tesSelectionPageUp,
  tesSelectionPageDown,

  tesDeleteOneCharLeft,
  tesDeleteOneCharRight,
  tesDeleteWordToRight,
  tesDeleteWordToLeft,
  tesDeleteToLineStart,
  tesDeleteToLineEnd,

  tesCutText,
  tesCopyText,
  tesPasteText,

  tesInsertNewline,

  tesPrevTextField,
  tesNextTextField,

  tesAccept,
  tesCancel

# }}}
# {{{ Shortcut definitions - Windows/Linux

let g_textFieldEditShortcuts_WinLinux = {

  # Cursor movement
  tesCursorOneCharLeft:     @[mkKeyShortcut(keyLeft),
                              mkKeyShortcut(keyKp4,       {})],

  tesCursorOneCharRight:    @[mkKeyShortcut(keyRight,     {}),
                              mkKeyShortcut(keyKp6,       {})],

  tesCursorToPreviousWord:  @[mkKeyShortcut(keyLeft,      {mkCtrl}),
                              mkKeyShortcut(keyKp4,       {mkCtrl}),
                              mkKeyShortcut(keySlash,     {mkCtrl})],

  tesCursorToNextWord:      @[mkKeyShortcut(keyRight,     {mkCtrl}),
                              mkKeyShortcut(keyKp6,       {mkCtrl})],

  tesCursorToLineStart:     @[mkKeyShortcut(keyHome,      {}),
                              mkKeyShortcut(keyKp7,       {})],

  tesCursorToLineEnd:       @[mkKeyShortcut(keyEnd,       {}),
                              mkKeyShortcut(keyKp1,       {})],

  tesCursorToDocumentStart: @[mkKeyShortcut(keyHome,      {mkCtrl}),
                              mkKeyShortcut(keyKp7,       {mkCtrl})],

  tesCursorToDocumentEnd:   @[mkKeyShortcut(keyEnd,       {mkCtrl}),
                              mkKeyShortcut(keyKp1,       {mkCtrl})],

  tesCursorToPreviousLine:  @[mkKeyShortcut(keyUp,        {}),
                              mkKeyShortcut(keyKp8,       {})],

  tesCursorToNextLine:      @[mkKeyShortcut(keyDown,      {}),
                              mkKeyShortcut(keyKp2,       {})],

  tesCursorPageUp:          @[mkKeyShortcut(keyPageUp,    {}),
                              mkKeyShortcut(keyKp9,       {})],

  tesCursorPageDown:        @[mkKeyShortcut(keyPageDown,  {}),
                              mkKeyShortcut(keyKp3,       {})],

  # Selection
  tesSelectionAll:          @[mkKeyShortcut(keyA,         {mkCtrl})],

  tesSelectionOneCharLeft:  @[mkKeyShortcut(keyLeft,      {mkShift}),
                              mkKeyShortcut(keyKp4,       {mkShift})],

  tesSelectionOneCharRight: @[mkKeyShortcut(keyRight,     {mkShift}),
                              mkKeyShortcut(keyKp6,       {mkShift})],

  tesSelectionToPreviousWord: @[mkKeyShortcut(keyLeft,    {mkCtrl, mkShift}),
                                mkKeyShortcut(keyKp4,     {mkCtrl, mkShift})],

  tesSelectionToNextWord:   @[mkKeyShortcut(keyRight,     {mkCtrl, mkShift}),
                              mkKeyShortcut(keyKp6,       {mkCtrl, mkShift})],

  tesSelectionToLineStart:  @[mkKeyShortcut(keyHome,      {mkShift}),
                              mkKeyShortcut(keyKp7,       {mkShift})],

  tesSelectionToLineEnd:    @[mkKeyShortcut(keyEnd,       {mkShift}),
                              mkKeyShortcut(keyKp1,       {mkShift})],

  tesSelectionToDocumentStart:  @[mkKeyShortcut(keyHome,  {mkCtrl, mkShift}),
                                  mkKeyShortcut(keyKp7,   {mkCtrl, mkShift})],

  tesSelectionToDocumentEnd:  @[mkKeyShortcut(keyEnd,     {mkCtrl, mkShift}),
                                mkKeyShortcut(keyKp1,     {mkCtrl, mkShift})],

  tesSelectionToPreviousLine: @[mkKeyShortcut(keyUp,      {mkShift}),
                                mkKeyShortcut(keyKp8,     {mkShift})],

  tesSelectionToNextLine:   @[mkKeyShortcut(keyDown,      {mkShift}),
                               mkKeyShortcut(keyKp2,      {mkShift})],

  tesSelectionPageUp:       @[mkKeyShortcut(keyPageUp,    {mkShift}),
                              mkKeyShortcut(keyKp9,       {mkShift})],

  tesSelectionPageDown:     @[mkKeyShortcut(keyPageDown,  {mkShift}),
                              mkKeyShortcut(keyKp3,       {mkShift})],

  # Delete
  tesDeleteOneCharLeft:     @[mkKeyShortcut(keyBackspace, {})],

  tesDeleteOneCharRight:    @[mkKeyShortcut(keyDelete,    {}),
                              mkKeyShortcut(keyKpDecimal, {})],

  tesDeleteWordToLeft:      @[mkKeyShortcut(keyBackspace, {mkCtrl})],

  tesDeleteWordToRight:     @[mkKeyShortcut(keyDelete,    {mkCtrl}),
                              mkKeyShortcut(keyKpDecimal, {mkCtrl})],

  tesDeleteToLineStart:     @[mkKeyShortcut(keyBackspace, {mkCtrl, mkShift})],

  tesDeleteToLineEnd:       @[mkKeyShortcut(keyDelete,    {mkCtrl, mkShift}),
                              mkKeyShortcut(keyKpDecimal, {mkCtrl, mkShift})],

  # Clipboard
  tesCutText:                 @[mkKeyShortcut(keyX,       {mkCtrl})],
  tesCopyText:                @[mkKeyShortcut(keyC,       {mkCtrl})],
  tesPasteText:               @[mkKeyShortcut(keyV,       {mkCtrl})],

  # General
  tesInsertNewline:           @[mkKeyShortcut(keyEnter,   {mkShift}),
                                mkKeyShortcut(keyKpEnter, {mkShift})],

  tesPrevTextField:           @[mkKeyShortcut(keyTab,     {mkShift})],
  tesNextTextField:           @[mkKeyShortcut(keyTab,     {})],

  tesAccept:                  @[mkKeyShortcut(keyEnter,   {}),
                                mkKeyShortcut(keyKpEnter, {})],

  tesCancel:              @[mkKeyShortcut(keyEscape,      {}),
                            # vim-mode addition
                            mkKeyShortcut(keyLeftBracket, {mkCtrl})]
}.toTable

# }}}
# {{{ Shortcut definitions - Mac
let g_textFieldEditShortcuts_Mac = {

  # Cursor movement
  tesCursorOneCharLeft:     @[mkKeyShortcut(keyLeft,      {}),
                              mkKeyShortcut(keyKp4,       {}),
                              mkKeyShortcut(keyB,         {mkCtrl})],

  tesCursorOneCharRight:    @[mkKeyShortcut(keyRight,     {}),
                              mkKeyShortcut(keyKp6,       {}),
                              mkKeyShortcut(keyF,         {mkCtrl})],

  # Option with the keypad types digits
  tesCursorToPreviousWord:  @[mkKeyShortcut(keyLeft,      {mkAlt})],

  tesCursorToNextWord:      @[mkKeyShortcut(keyRight,     {mkAlt})],

  tesCursorToLineStart:     @[mkKeyShortcut(keyLeft,      {mkSuper}),
                              mkKeyShortcut(keyKp4,       {mkSuper}),
                              mkKeyShortcut(keyA,         {mkCtrl})],

  tesCursorToLineEnd:       @[mkKeyShortcut(keyRight,     {mkSuper}),
                              mkKeyShortcut(keyKp6,       {mkSuper}),
                              mkKeyShortcut(keyE,         {mkCtrl})],

  # Home and End go to the start and end of the whole text on macOS
  tesCursorToDocumentStart: @[mkKeyShortcut(keyUp,        {mkSuper}),
                              mkKeyShortcut(keyKp8,       {mkSuper}),
                              mkKeyShortcut(keyHome,      {})],

  tesCursorToDocumentEnd:   @[mkKeyShortcut(keyDown,      {mkSuper}),
                              mkKeyShortcut(keyKp2,       {mkSuper}),
                              mkKeyShortcut(keyEnd,       {})],

  tesCursorToPreviousLine:  @[mkKeyShortcut(keyUp,        {}),
                              mkKeyShortcut(keyKp8,       {}),
                              mkKeyShortcut(keyP,         {mkCtrl})],

  tesCursorToNextLine:      @[mkKeyShortcut(keyDown,      {}),
                              mkKeyShortcut(keyKp2,       {}),
                              mkKeyShortcut(keyN,         {mkCtrl})],

  # These two are slight alterations of the standard macOS behaviour (the
  # standard is to just scroll the content but leave the cursor in the same
  # spot on the screen).
  tesCursorPageUp:          @[mkKeyShortcut(keyPageUp,    {}),
                              mkKeyShortcut(keyKp9,       {})],

  tesCursorPageDown:        @[mkKeyShortcut(keyPageDown,  {}),
                              mkKeyShortcut(keyKp3,       {})],

  # Selection
  tesSelectionAll:          @[mkKeyShortcut(keyA,         {mkSuper})],

  tesSelectionOneCharLeft:  @[mkKeyShortcut(keyLeft,      {mkShift}),
                                mkKeyShortcut(keyKp4,     {mkShift})],

  tesSelectionOneCharRight: @[mkKeyShortcut(keyRight,     {mkShift}),
                                mkKeyShortcut(keyKp6,     {mkShift})],

  tesSelectionToPreviousWord: @[mkKeyShortcut(keyLeft,    {mkAlt,   mkShift}),
                                mkKeyShortcut(keyKp4,     {mkAlt,   mkShift})],

  tesSelectionToNextWord:   @[mkKeyShortcut(keyRight,     {mkAlt,   mkShift}),
                                mkKeyShortcut(keyKp6,     {mkAlt,   mkShift})],

  tesSelectionToLineStart:  @[mkKeyShortcut(keyLeft,      {mkSuper, mkShift}),
                              mkKeyShortcut(keyKp4,       {mkSuper, mkShift}),
                              mkKeyShortcut(keyA,         {mkCtrl,  mkShift})],

  tesSelectionToLineEnd:    @[mkKeyShortcut(keyRight,     {mkSuper, mkShift}),
                              mkKeyShortcut(keyKp6,       {mkSuper, mkShift}),
                              mkKeyShortcut(keyE,         {mkCtrl,  mkShift})],

  tesSelectionToDocumentStart: @[mkKeyShortcut(keyUp,     {mkSuper, mkShift}),
                                 mkKeyShortcut(keyKp8,    {mkSuper, mkShift}),
                                 mkKeyShortcut(keyHome,   {mkShift})],

  tesSelectionToDocumentEnd: @[mkKeyShortcut(keyDown,     {mkSuper, mkShift}),
                               mkKeyShortcut(keyKp2,      {mkSuper, mkShift}),
                               mkKeyShortcut(keyEnd,      {mkShift})],

  tesSelectionToPreviousLine: @[mkKeyShortcut(keyUp,      {mkShift}),
                                mkKeyShortcut(keyKp8,     {mkShift}),
                                mkKeyShortcut(keyP,       {mkCtrl, mkShift})],

  tesSelectionToNextLine:   @[mkKeyShortcut(keyDown,      {mkShift}),
                              mkKeyShortcut(keyKp2,       {mkShift}),
                              mkKeyShortcut(keyN,         {mkCtrl, mkShift})],

  # These two are additions to the standard macOS text editing behaviour.
  tesSelectionPageUp:       @[mkKeyShortcut(keyPageUp,    {mkShift}),
                                mkKeyShortcut(keyKp9,     {mkShift})],

  tesSelectionPageDown:     @[mkKeyShortcut(keyPageDown,  {mkShift}),
                              mkKeyShortcut(keyKp3,       {mkShift})],

  # Delete
  tesDeleteOneCharLeft:   @[mkKeyShortcut(keyBackspace,   {}),
                            mkKeyShortcut(keyH,           {mkCtrl})],

  tesDeleteOneCharRight:  @[mkKeyShortcut(keyDelete,      {}),
                            mkKeyShortcut(keyD,           {mkCtrl})],

  tesDeleteWordToLeft:    @[mkKeyShortcut(keyBackspace,   {mkAlt})],
  tesDeleteWordToRight:   @[mkKeyShortcut(keyDelete,      {mkAlt})],

  tesDeleteToLineStart:   @[mkKeyShortcut(keyBackspace,   {mkSuper})],

  tesDeleteToLineEnd:     @[mkKeyShortcut(keyDelete,      {mkSuper}),
                            mkKeyShortcut(keyK,           {mkCtrl})],

  # Clipboard
  tesCutText:             @[mkKeyShortcut(keyX,           {mkSuper})],
  tesCopyText:            @[mkKeyShortcut(keyC,           {mkSuper})],
  tesPasteText:           @[mkKeyShortcut(keyV,           {mkSuper})],

  # General
  tesInsertNewline:       @[mkKeyShortcut(keyEnter,       {mkShift}),
                            mkKeyShortcut(keyKpEnter,     {mkShift}),
                            mkKeyShortcut(keyO,           {mkCtrl})],

  tesPrevTextField:       @[mkKeyShortcut(keyTab,         {mkShift})],
  tesNextTextField:       @[mkKeyShortcut(keyTab,         {})],

  tesAccept:              @[mkKeyShortcut(keyEnter,       {}),
                            mkKeyShortcut(keyKpEnter,     {})],

  tesCancel:              @[mkKeyShortcut(keyEscape,      {}),
                            # vim-mode addition
                            mkKeyShortcut(keyLeftBracket, {mkCtrl})]
}.toTable

# }}}

var g_textFieldEditShortcuts: Table[TextEditShortcuts, seq[KeyShortcut]]

const
  CopyColorShortcut_WinLinux  = mkKeyShortcut(keyC, {mkCtrl})
  PasteColorShortcut_WinLinux = mkKeyShortcut(keyV, {mkCtrl})

  CopyColorShortcut_Mac       = mkKeyShortcut(keyC, {mkSuper})
  PasteColorShortcut_Mac      = mkKeyShortcut(keyV, {mkSuper})

var
  g_copyColorShortcut  = CopyColorShortcut_WinLinux
  g_pasteColorShortcut = PasteColorShortcut_WinLinux

# {{{ setShortcuts*()
type
  ShortcutMode* = enum
    smWindows = (0, "Windows")
    smMac     = (1, "Mac")
    smLinux   = (2, "Linux")

proc setShortcuts*(sm: ShortcutMode) =
  alias(shortcuts, g_textFieldEditShortcuts)
  shortcuts = initTable[TextEditShortcuts, seq[KeyShortcut]]()

  # Make sure all shortcuts are present in the table
  for e in TextEditShortcuts:
    shortcuts[e] = @[]

  case sm
  of smWindows, smLinux:
    for k, v in g_textFieldEditShortcuts_WinLinux:
      shortcuts[k] = v

    g_copyColorShortcut  = CopyColorShortcut_WinLinux
    g_pasteColorShortcut = PasteColorShortcut_WinLinux

  of smMac:
    for k, v in g_textFieldEditShortcuts_Mac:
      shortcuts[k] = v

    g_copyColorShortcut  = CopyColorShortcut_Mac
    g_pasteColorShortcut = PasteColorShortcut_Mac

# }}}

# vim: et:ts=2:sw=2:fdm=marker
