import std/options

import glad/gl
import glfw
from glfw/wrapper import showWindow
import nanovg

import koi

type
  LineWidth = enum
    lwThin   = (0, "Thin"),
    lwNormal = (1, "Normal")

  GridStyle = enum
    gsNone   = (0, "None"),
    gsSolid  = (1, "Solid"),
    gsLoose  = (2, "Loose"),
    gsCross  = (3, "Cross")

  OutlineStyle = enum
    osNone                = (0, "None"),
    osCell                = (1, "Cell"),
    osSquareEdges         = (2, "Square Edges"),
    osRoundedEdges        = (3, "Rounded Edges"),
    osRoundedEdgesFilled  = (4, "Filled Rounded Edges")

  OutlineFillStyle = enum
    ofsSolid    = (0, "Solid")
    ofsHatched  = (1, "Hatched")

  Theme = object
    general:                GeneralStyle
    widget:                 WidgetStyle
    textField:              TextFieldStyle
    dialog:                 DialogStyle
    window:                 WindowStyle
    statusBar:              StatusBarStyle
    levelDropDown:          LevelDropDownStyle
    aboutButton:            AboutButtonStyle
    level:                  LevelStyle
    notesPane:              NotesPaneStyle
    toolbarPane:            ToolbarPaneStyle

  GeneralStyle = object
    backgroundColor:        Color
    highlightColor:         Color

  WidgetStyle = object
    bgColor:                Color
    bgColorHover:           Color
    bgColorDisabled:        Color
    textColor:              Color
    textColorDisabled:      Color

  TextFieldStyle = object
    bgColorActive:          Color
    textColorActive:        Color
    cursorColor:            Color
    selectionColor:         Color

  DialogStyle = object
    titleBarBgColor:        Color
    titleBarTextColor:      Color
    backgroundColor:        Color
    textColor:              Color
    warningTextColor:       Color

  WindowStyle = object
    backgroundColor:        Color
    bgColorUnfocused:       Color
    textColor:              Color
    textColorUnfocused:     Color
    modifiedFlagColor:      Color
    buttonColor:            Color
    buttonColorHover:       Color
    buttonColorDown:        Color

  StatusBarStyle = object
    backgroundColor:        Color
    textColor:              Color
    commandBgColor:         Color
    commandColor:           Color
    coordsColor:            Color

  LevelDropDownStyle = object
    buttonColor:            Color
    buttonColorHover:       Color
    textColor:              Color
    itemListColor:          Color
    itemColor:              Color
    itemColorHover:         Color

  AboutButtonStyle = object
    color:                  Color
    colorHover:             Color
    colorActive:            Color

  LevelStyle = object
    backgroundColor:        Color
    drawColor:              Color
    lightDrawColor:         Color
    lineWidth:              LineWidth
    coordsColor:            Color
    coordsHighlightColor:   Color
    cursorColor:            Color
    cursorGuideColor:       Color
    gridStyleBackground:    GridStyle
    gridColorBackground:    Color
    gridStyleFloor:         GridStyle
    gridColorFloor:         Color
    selectionColor:         Color
    pastePreviewColor:      Color
    linkMarkerColor:        Color
    bgHatch:                bool
    bgHatchColor:           Color
    bgHatchStrokeWidth:     float
    bgHatchSpacingFactor:   float
    outlineStyle:           OutlineStyle
    outlineFillStyle:       OutlineFillStyle
    outlineOverscan:        bool
    outlineColor:           Color
    outlineWidthFactor:     float
    innerShadowColor:       Color
    innerShadowWidthFactor: float
    outerShadowColor:       Color
    outerShadowWidthFactor: float
    floorColor:             array[9, Color]
    noteMarkerColor:        Color
    noteCommentColor:       Color
    noteIndexColor:         Color
    noteIndexBgColor:       array[4, Color]
    noteTooltipBgColor:     Color
    noteTooltipTextColor:   Color

  NotesPaneStyle = object
    textColor:              Color
    indexColor:             Color
    indexBgColor:           array[4, Color]

  ToolbarPaneStyle = object
    buttonBgColor:          Color
    buttonBgColorHover:     Color


# Global NanoVG context
var vg*: NVGContext


### UI DATA ##################################################################
var
  sectionUserInterface        = true
  sectionUserInterfaceGeneral = false
  sectionWidget               = false
  sectionTextField            = false
  sectionDialog               = false
  sectionTitleBar             = false
  sectionStatusBar            = false
  sectionLeveldropDown        = true
  sectionAboutButton          = false

  sectionLevel           = true
  sectionLevelGeneral    = true
  sectionOutline         = true
  sectionShadow          = true
  sectionBackgroundHatch = true
  sectionFloorColors     = true
  sectionNotes           = true

  sectionPanes       = true
  sectionNotesPane   = true
  sectionToolbarPane = true

var currTheme: Theme

var
  themeName = "Default"
  themeAuthor = "chaos"

  section1 = true
  section2 = true

  dropDownVal1 = 0
  dropDownVal2 = 0
  dropDownVal3 = 0

  checkBoxVal1 = false
  checkBoxVal2 = false
  checkBoxVal3 = false
  checkBoxVal4 = false
  checkBoxVal5 = false
  checkBoxVal6 = false

  disabled = false

##############################################################################

proc createWindow(): Window =
  var cfg = DefaultOpenglWindowConfig
  cfg.size          = (w: 1000, h: 800)
  cfg.title         = "Koi Test"
  cfg.resizable     = true
  cfg.visible       = false
  cfg.bits          = (r: 8'i32.some, g: 8'i32.some, b: 8'i32.some, a: 8'i32.some, stencil: 8'i32.some, depth: 16'i32.some)
  cfg.debugContext  = true
  cfg.nMultiSamples = 4

  when defined(macosx):
    cfg.version       = glv32
    cfg.forwardCompat = true
    cfg.profile       = opCoreProfile

  newWindow(cfg)


proc loadData(vg: NVGContext) =
  let regularFont = vg.createFont("sans", "data/Roboto-Regular.ttf")
  if regularFont == NoFont:
    quit "Could not add font italic.\n"

  let boldFont = vg.createFont("sans-bold", "data/Roboto-Bold.ttf")
  if boldFont == NoFont:
    quit "Could not add font italic.\n"


var propsSliderStyle = getDefaultSliderStyle()
propsSliderStyle.track.cornerRadius = 8.0
propsSliderStyle.bar.cornerRadius   = 6.0

proc renderUI*() =
  koi.beginFrame()

  vg.beginPath()
  vg.rect(0, 0, koi.winWidth(), koi.winHeight())
  vg.fillColor(gray(0.3))
  vg.fill()

  ############################################################################

  # Disables all the other widgets. The panels can still be scrolled.
  if koi.button(600, 100, 140, 24,
                label = if disabled: "Enable widgets" else: "Disable widgets"):
    disabled = not disabled

  let labelState = if disabled: wsDisabled else: wsNormal

  ############################################################################

  var w = 314.0
  koi.beginScrollView(x=100, y=100, w=w, h=600)

  var ap = DefaultAutoLayoutParams
  ap.rowWidth = w
  ap.rightPad = 16

  initAutoLayout(ap)

  if koi.sectionHeader("User Interface", sectionUserInterface,
                       disabled=disabled):

    if koi.subSectionHeader("General", sectionUserInterfaceGeneral,
                            disabled=disabled):
      koi.label("Background", labelState)
      koi.color(currTheme.general.backgroundColor, disabled)

      koi.label("Highlight", labelState)
      koi.color(currTheme.general.highlightColor, disabled)

    if koi.subSectionHeader("Widget", sectionWidget, disabled=disabled):
      koi.label("Background", labelState)
      koi.color(currTheme.widget.bgColor, disabled)

      koi.label("Background Hover", labelState)
      koi.color(currTheme.widget.bgColorHover, disabled)

      koi.label("Background Disabled", labelState)
      koi.color(currTheme.widget.bgColorDisabled, disabled)

      koi.label("Text", labelState)
      koi.color(currTheme.widget.textColor, disabled)

      koi.label("Text Disabled", labelState)
      koi.color(currTheme.widget.textColorDisabled, disabled)

    if koi.subSectionHeader("Text Field", sectionTextField, disabled=disabled):
      koi.label("Background Active", labelState)
      koi.color(currTheme.textField.bgColorActive, disabled)

      koi.label("Text Active", labelState)
      koi.color(currTheme.textField.textColorActive, disabled)

      koi.label("Cursor", labelState)
      koi.color(currTheme.textField.cursorColor, disabled)

      koi.label("Selection", labelState)
      koi.color(currTheme.textField.selectionColor, disabled)

    if koi.subSectionHeader("Dialog", sectionDialog, disabled=disabled):
      koi.label("Title Bar Background", labelState)
      koi.nextItemHeight(81)
      koi.color(currTheme.dialog.titleBarBgColor, disabled)

      koi.label("Title Bar Text", labelState)
      koi.color(currTheme.dialog.titleBarTextColor, disabled)

      koi.label("Background", labelState)
      koi.nextItemHeight(61)
      koi.color(currTheme.dialog.backgroundColor, disabled)

      koi.label("Text", labelState)
      koi.color(currTheme.dialog.textColor, disabled)

      koi.label("Warning Text", labelState)
      koi.color(currTheme.dialog.warningTextColor, disabled)

    if koi.subSectionHeader("Title Bar", sectionTitleBar, disabled=disabled):
      koi.label("Background", labelState)
      koi.color(currTheme.window.backgroundColor, disabled)

      koi.label("Background Unfocused", labelState)
      koi.color(currTheme.window.bgColorUnfocused, disabled)

      koi.label("Text", labelState)
      koi.color(currTheme.window.textColor, disabled)

      koi.label("Text Unfocused", labelState)
      koi.color(currTheme.window.textColorUnfocused, disabled)

      koi.label("Modified Flag", labelState)
      koi.color(currTheme.window.modifiedFlagColor, disabled)

      koi.label("Button", labelState)
      koi.color(currTheme.window.buttonColor, disabled)

      koi.label("Button Hover", labelState)
      koi.color(currTheme.window.buttonColorHover, disabled)

      koi.label("Button Down", labelState)
      koi.color(currTheme.window.buttonColorDown, disabled)

    if koi.subSectionHeader("Status Bar", sectionStatusBar, disabled=disabled):
      koi.label("Background", labelState)
      koi.color(currTheme.statusBar.backgroundColor, disabled)

      koi.label("Text", labelState)
      koi.color(currTheme.statusBar.textColor, disabled)

      koi.label("Command Background", labelState)
      koi.color(currTheme.statusBar.commandBgColor, disabled)

      koi.label("Command", labelState)
      koi.color(currTheme.statusBar.commandColor, disabled)

      koi.label("Coordinates", labelState)
      koi.color(currTheme.statusBar.coordsColor, disabled)

    if koi.subSectionHeader("Level Drop Down", sectionLeveldropDown,
                            disabled=disabled):
      koi.nextRowHeight(21)
      koi.label("Button", labelState)
      koi.color(currTheme.levelDropDown.buttonColor, disabled)

      koi.label("Button Hover", labelState)
      koi.color(currTheme.levelDropDown.buttonColorHover, disabled)

      koi.nextRowHeight(21)
      koi.label("Text", labelState)
      koi.color(currTheme.levelDropDown.textColor, disabled)

      koi.label("Item List", labelState)
      koi.color(currTheme.levelDropDown.itemListColor, disabled)

      koi.nextRowHeight(21)
      koi.label("Item", labelState)
      koi.color(currTheme.levelDropDown.itemColor, disabled)

      koi.label("Item Hover", labelState)
      koi.color(currTheme.levelDropDown.itemColorHover, disabled)

    if koi.subSectionHeader("About Button", sectionAboutButton,
                            disabled=disabled):
      koi.label("Color", labelState)
      koi.color(currTheme.aboutButton.color, disabled)

      koi.label("Hover", labelState)
      koi.color(currTheme.aboutButton.colorHover, disabled)

      koi.label("Active", labelState)
      koi.color(currTheme.aboutButton.colorActive, disabled)


  if koi.sectionHeader("Level", sectionLevel, disabled=disabled):
    if koi.subSectionHeader("General", sectionLevelGeneral, disabled=disabled):
      group:
        koi.label("Background", labelState)
        koi.color(currTheme.level.backgroundColor, disabled)

        koi.label("Draw", labelState)
        koi.color(currTheme.level.drawColor, disabled)

        koi.label("Draw Light", labelState)
        koi.color(currTheme.level.lightDrawColor, disabled)

        koi.label("Line Width", labelState)
        koi.dropDown(currTheme.level.lineWidth, disabled=disabled)

      group:
        koi.label("Coordinates", labelState)
        koi.color(currTheme.level.coordsColor, disabled)

        koi.label("Coordinates Highlight", labelState)
        koi.color(currTheme.level.coordsHighlightColor, disabled)

        koi.label("Cursor", labelState)
        koi.color(currTheme.level.cursorColor, disabled)

        koi.label("Cursor Guides", labelState)
        koi.color(currTheme.level.cursorGuideColor, disabled)

      group:
        koi.label("Grid Style Background", labelState)
        koi.dropDown(currTheme.level.gridStyleBackground, disabled=disabled)

        koi.label("Grid Background", labelState)
        koi.color(currTheme.level.gridColorBackground, disabled)

        koi.label("Grid Style Floor", labelState)
        koi.dropDown(currTheme.level.gridStyleFloor, disabled=disabled)

        koi.label("Grid Floor", labelState)
        koi.color(currTheme.level.gridColorFloor, disabled)

      group:
        koi.label("Selection", labelState)
        koi.color(currTheme.level.selectionColor, disabled)

        koi.label("Paste Preview", labelState)
        koi.color(currTheme.level.pastePreviewColor, disabled)

      group:
        koi.label("Link Marker", labelState)
        koi.color(currTheme.level.linkMarkerColor, disabled)

    if koi.subSectionHeader("Background Hatch", sectionBackgroundHatch,
                            disabled=disabled):
      koi.label("Background Hatch?", labelState)
      koi.checkBox(currTheme.level.bgHatch, disabled=disabled)

      koi.label("Hatch", labelState)
      koi.color(currTheme.level.bgHatchColor, disabled)

      koi.label("Hatch Stroke Width", labelState)
      koi.horizSlider(startVal=0, endVal=10,
                      currTheme.level.bgHatchStrokeWidth,
                      disabled=disabled, style=propsSliderStyle)

      koi.label("Hatch Spacing", labelState)
      koi.horizSlider(startVal=0, endVal=10,
                      currTheme.level.bgHatchSpacingFactor,
                      disabled=disabled, style=propsSliderStyle)

    if koi.subSectionHeader("Outline", sectionOutline, disabled=disabled):
      koi.label("Outline Style", labelState)
      koi.dropDown(currTheme.level.outlineStyle, disabled=disabled)

      koi.label("Outline Fill Style", labelState)
      koi.dropDown(currTheme.level.outlineFillStyle, disabled=disabled)

      koi.label("Outline Overscan", labelState)
      koi.checkBox(currTheme.level.outlineOverscan, disabled=disabled)

      koi.label("Outline", labelState)
      koi.color(currTheme.level.outlineColor, disabled)

      koi.label("Outline Width", labelState)
      koi.horizSlider(startVal=0, endVal=10,
                      currTheme.level.outlineWidthFactor,
                      disabled=disabled, style=propsSliderStyle)

    if koi.subSectionHeader("Shadow", sectionShadow, disabled=disabled):
      group:
        koi.label("Inner Shadow", labelState)
        koi.color(currTheme.level.innerShadowColor, disabled)

        koi.label("Inner Shadow Width", labelState)
        koi.horizSlider(startVal=0, endVal=10,
                        currTheme.level.innerShadowWidthFactor,
                        disabled=disabled, style=propsSliderStyle)

      group:
        koi.label("Outer Shadow", labelState)
        koi.color(currTheme.level.outerShadowColor, disabled)

        koi.label("Outer Shadow Width", labelState)
        koi.horizSlider(startVal=0, endVal=10,
                        currTheme.level.outerShadowWidthFactor,
                        disabled=disabled, style=propsSliderStyle)

    if koi.subSectionHeader("Floor Colors", sectionFloorColors,
                            disabled=disabled):
      koi.label("Floor 1", labelState)
      koi.color(currTheme.level.floorColor[0], disabled)

      koi.label("Floor 2", labelState)
      koi.color(currTheme.level.floorColor[1], disabled)

      koi.label("Floor 3", labelState)
      koi.color(currTheme.level.floorColor[2], disabled)

      koi.label("Floor 4", labelState)
      koi.color(currTheme.level.floorColor[3], disabled)

      koi.label("Floor 5", labelState)
      koi.color(currTheme.level.floorColor[4], disabled)

      koi.label("Floor 6", labelState)
      koi.color(currTheme.level.floorColor[5], disabled)

      koi.label("Floor 7", labelState)
      koi.color(currTheme.level.floorColor[6], disabled)

      koi.label("Floor 8", labelState)
      koi.color(currTheme.level.floorColor[7], disabled)

      koi.label("Floor 9", labelState)
      koi.color(currTheme.level.floorColor[8], disabled)

    if koi.subSectionHeader("Notes", sectionNotes, disabled=disabled):
      group:
        koi.label("Marker", labelState)
        koi.color(currTheme.level.noteMarkerColor, disabled)

        koi.label("Comment", labelState)
        koi.color(currTheme.level.noteCommentColor, disabled)

      group:
        koi.label("Index", labelState)
        koi.color(currTheme.level.noteIndexColor, disabled)

        koi.label("Index Background 1", labelState)
        koi.color(currTheme.level.noteIndexBgColor[0], disabled)

        koi.label("Index Background 2", labelState)
        koi.color(currTheme.level.noteIndexBgColor[1], disabled)

        koi.label("Index Background 3", labelState)
        koi.color(currTheme.level.noteIndexBgColor[2], disabled)

        koi.label("Index Background 4", labelState)
        koi.color(currTheme.level.noteIndexBgColor[3], disabled)

      group:
        koi.label("Tooltip Background", labelState)
        koi.color(currTheme.level.noteTooltipBgColor, disabled)

        koi.label("Tooltip Text", labelState)
        koi.color(currTheme.level.noteTooltipTextColor, disabled)

  if koi.sectionHeader("Panes", sectionPanes, disabled=disabled):
    if koi.subSectionHeader("Notes Pane", sectionNotesPane, disabled=disabled):
      koi.label("Text", labelState)
      koi.color(currTheme.notesPane.textColor, disabled)

      koi.label("Index", labelState)
      koi.color(currTheme.notesPane.indexColor, disabled)

      koi.label("Index Background 1", labelState)
      koi.color(currTheme.notesPane.indexBgColor[0], disabled)

      koi.label("Index Background 2", labelState)
      koi.color(currTheme.notesPane.indexBgColor[1], disabled)

      koi.label("Index Background 3", labelState)
      koi.color(currTheme.notesPane.indexBgColor[2], disabled)

      koi.label("Index Background 4", labelState)
      koi.color(currTheme.notesPane.indexBgColor[3], disabled)

    if koi.subSectionHeader("Toolbar Pane", sectionToolbarPane,
                            disabled=disabled):
      koi.label("Button Background", labelState)
      koi.color(currTheme.toolbarPane.buttonBgColor, disabled)

      koi.label("Button Background Hover", labelState)
      koi.color(currTheme.toolbarPane.buttonBgColorHover, disabled)

  koi.endScrollView()


#[


#-----------------------------------------------------------------------------

[toolbarPane]
]#


  w = 300.0
  koi.beginScrollView(x=600, y=150, w=w, h=300)

  ap = DefaultAutoLayoutParams
  ap.rowWidth = w
  ap.rightPad = 16

  initAutoLayout(ap)

  if koi.sectionHeader("First section", section1, disabled=disabled):
    koi.beginGroup()
    koi.label("CheckBox 1", labelState)
    koi.checkBox(checkBoxVal1, tooltip = "Checkbox 1", disabled = disabled)

    koi.label("CheckBox 2", labelState)
    koi.checkBox(checkBoxVal2, tooltip = "Checkbox 2", disabled = disabled)

    koi.label("CheckBox 3", labelState)
    koi.checkBox(checkBoxVal3, tooltip = "Checkbox 3", disabled = disabled)

    koi.label("CheckBox 4", labelState)
    koi.checkBox(checkBoxVal4, tooltip = "Checkbox 4", disabled = disabled)
    koi.endGroup()

    koi.beginGroup()
    koi.label("dropDown 1", labelState)
    koi.dropDown(items = @["Orange", "Banana", "Blueberry", "Apricot", "Apple"],
                 dropDownVal1,
                 tooltip = "Select a fruit", disabled = disabled)

    koi.label("dropDown 2", labelState)
    koi.dropDown(items = @["One", "Two", "Three"],
                 dropDownVal2,
                 tooltip = "Select a number", disabled = disabled)
    koi.endGroup()

  if koi.sectionHeader("Second section", section2, disabled=disabled):
    koi.label("dropDown 1", labelState)
    koi.dropDown(items = @["Orange", "Banana", "Blueberry", "Apricot", "Apple"],
                 dropDownVal3,
                 tooltip = "Select a fruit", disabled = disabled)

    koi.beginGroup()
    koi.label("CheckBox 1", labelState)
    koi.checkBox(checkBoxVal5, tooltip = "Checkbox 1", disabled = disabled)

    koi.label("CheckBox 2", labelState)
    koi.checkBox(checkBoxVal6, tooltip = "Checkbox 2", disabled = disabled)
    koi.endGroup()

  koi.endScrollView()

  ############################################################################

  koi.endFrame()


proc renderFrame(win: Window, res: tuple[w, h: int32] = (0,0)) =
  if win.iconified: return
  renderUI()
  glfw.swapBuffers(win)

proc windowPosCb(win: Window, pos: tuple[x, y: int32]) =
  renderFrame(win)

proc framebufSizeCb(win: Window, size: tuple[w, h: int32]) =
  renderFrame(win)

proc init(): Window =
  glfw.initialize()

  var win = createWindow()

  nvgInit(getProcAddress)
  vg = nvgCreateContext({nifStencilStrokes, nifAntialias, nifDebug})

  if not gladLoadGL(getProcAddress):
    quit "Error initialising OpenGL"

  loadData(vg)

  koi.init(vg, getProcAddress)
#  koi.setScale(1.5)

  win.windowPositionCb = windowPosCb
  win.framebufferSizeCb = framebufSizeCb

  win.pos = (400, 150)
  wrapper.showWindow(win.getHandle())

  result = win


proc cleanup() =
  koi.deinit()
  nvgDeleteContext(vg)
  glfw.terminate()


proc main() =
  let win = init()

  currTheme.levelDropDown.buttonColor = red().withAlpha(0.5)

  while not win.shouldClose:
    if koi.shouldRenderNextFrame():
      glfw.pollEvents()
    else:
      glfw.waitEvents()
    renderFrame(win)

  cleanup()


when isMainModule:
  main()

# vim: et:ts=2:sw=2:fdm=marker
