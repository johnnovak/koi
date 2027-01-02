# The public API of Koi; programs only have to import this module.
#
# In the modules exported here, `*` marks what programs can use. To share the
# rest, they import each other with `{.all.}`. Never do that here: exporting
# such a module makes its private symbols public.
#
# The names of exported modules are visible to programs too. They're prefixed
# because a module called `label` would hide the widget in `koi.label(...)`.

import koi/cursor
import koi/events

import koi/core as koiCore
import koi/frame as koiFrame
import koi/shortcuts as koiShortcuts
import koi/styles as koiStyles
import koi/theme as koiTheme

import koi/widgets/label as koiLabel
import koi/widgets/tooltip as koiTooltip
import koi/widgets/buttons as koiButtons
import koi/widgets/scrollbar as koiScrollBar
import koi/widgets/dropdown as koiDropDown
import koi/widgets/textediting as koiTextEditing
import koi/widgets/textfield as koiTextField
import koi/widgets/textarea as koiTextArea
import koi/widgets/slider as koiSlider
import koi/widgets/sectionheader as koiSectionHeader
import koi/widgets/containers as koiContainers
import koi/widgets/color as koiColor

export cursor
export events

export koiCore
export koiFrame
export koiShortcuts
export koiStyles
export koiTheme

export koiLabel
export koiTooltip
export koiButtons
export koiScrollBar
export koiDropDown
export koiTextEditing
export koiTextField
export koiTextArea
export koiSlider
export koiSectionHeader
export koiContainers
export koiColor
