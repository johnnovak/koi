# The default styles of all widgets

import koi/utils

import koi/styles {.all.}
import koi/widgets/label {.all.}
import koi/widgets/tooltip {.all.}
import koi/widgets/buttons {.all.}
import koi/widgets/scrollbar {.all.}
import koi/widgets/dropdown {.all.}
import koi/widgets/textfield {.all.}
import koi/widgets/textarea {.all.}
import koi/widgets/slider {.all.}
import koi/widgets/sectionheader {.all.}
import koi/widgets/containers {.all.}
import koi/widgets/color {.all.}


# {{{ Theme

# {{{ Theme*
#
# The default styles of all widgets
type Theme* = ref object
  button*:           ButtonStyle
  checkBox*:         CheckBoxStyle
  color*:            ColorStyle
  dialog*:           DialogStyle
  dropDown*:         DropDownStyle
  label*:            LabelStyle
  popup*:            PopupStyle
  radioButtons*:     RadioButtonsStyle
  rawTextField*:     TextFieldStyle
  scrollBar*:        ScrollBarStyle
  scrollView*:       ScrollViewStyle
  sectionHeader*:    SectionHeaderStyle
  shadow*:           ShadowStyle
  slider*:           SliderStyle
  subSectionHeader*: SectionHeaderStyle
  textArea*:         TextAreaStyle
  textField*:        TextFieldStyle
  toggleButton*:     ToggleButtonStyle
  tooltip*:          TooltipStyle

# }}}
# {{{ makeTheme*()
proc makeTheme*(palette: Palette): Theme =
  alias(p, palette)

  Theme(
    button:           makeButtonStyle(p),
    checkBox:         makeCheckBoxStyle(p),
    color:            makeColorStyle(p),
    dialog:           makeDialogStyle(p),
    dropDown:         makeDropDownStyle(p),
    label:            makeLabelStyle(p),
    popup:            makePopupStyle(p),
    radioButtons:     makeRadioButtonsStyle(p),
    rawTextField:     makeRawTextFieldStyle(p),
    scrollBar:        makeScrollBarStyle(p),
    scrollView:       makeScrollViewStyle(p),
    sectionHeader:    makeSectionHeaderStyle(p),
    shadow:           makeShadowStyle(p),
    slider:           makeSliderStyle(p),
    subSectionHeader: makeSubSectionHeaderStyle(p),
    textArea:         makeTextAreaStyle(p),
    textField:        makeTextFieldStyle(p),
    toggleButton:     makeToggleButtonStyle(p),
    tooltip:          makeTooltipStyle(p)
  )

# }}}
# {{{ getTheme*()
proc getTheme*(): Theme =
  # Returns a copy of the current default styles
  Theme(
    button:           getDefaultButtonStyle(),
    checkBox:         getDefaultCheckBoxStyle(),
    color:            getDefaultColorStyle(),
    dialog:           getDefaultDialogStyle(),
    dropDown:         getDefaultDropDownStyle(),
    label:            getDefaultLabelStyle(),
    popup:            getDefaultPopupStyle(),
    radioButtons:     getDefaultRadioButtonsStyle(),
    rawTextField:     getDefaultRawTextFieldStyle(),
    scrollBar:        getDefaultScrollBarStyle(),
    scrollView:       getDefaultScrollViewStyle(),
    sectionHeader:    getDefaultSectionHeaderStyle(),
    shadow:           getDefaultShadowStyle(),
    slider:           getDefaultSliderStyle(),
    subSectionHeader: getDefaultSubSectionHeaderStyle(),
    textArea:         getDefaultTextAreaStyle(),
    textField:        getDefaultTextFieldStyle(),
    toggleButton:     getDefaultToggleButtonStyle(),
    tooltip:          getDefaultTooltipStyle()
  )

# }}}
# {{{ setTheme*()
proc setTheme*(theme: Theme) =
  # Replaces all default styles. Changing the theme later has no effect until
  # it's set again.
  setDefaultButtonStyle(theme.button)
  setDefaultCheckBoxStyle(theme.checkBox)
  setDefaultColorStyle(theme.color)
  setDefaultDialogStyle(theme.dialog)
  setDefaultDropDownStyle(theme.dropDown)
  setDefaultLabelStyle(theme.label)
  setDefaultPopupStyle(theme.popup)
  setDefaultRadioButtonsStyle(theme.radioButtons)
  setDefaultRawTextFieldStyle(theme.rawTextField)
  setDefaultScrollBarStyle(theme.scrollBar)
  setDefaultScrollViewStyle(theme.scrollView)
  setDefaultSectionHeaderStyle(theme.sectionHeader)
  setDefaultShadowStyle(theme.shadow)
  setDefaultSliderStyle(theme.slider)
  setDefaultSubSectionHeaderStyle(theme.subSectionHeader)
  setDefaultTextAreaStyle(theme.textArea)
  setDefaultTextFieldStyle(theme.textField)
  setDefaultToggleButtonStyle(theme.toggleButton)
  setDefaultTooltipStyle(theme.tooltip)

# }}}

# }}}

# vim: et:ts=2:sw=2:fdm=marker
