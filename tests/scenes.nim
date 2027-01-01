# Renders fixed scenes that cover every widget in its various states.
#
# Build with "nim scenes", then run from the project root:
#
#   tests/bin/scenes capture DIR
#   tests/bin/scenes compare DIR [OUT]
#   tests/bin/scenes commands DIR
#
# The scenes are in the `scenes` directory, with one file per group. See
# harness.nim for the details.

import harness
import koi

import scenes/buttons
import scenes/colors
import scenes/containers
import scenes/drawing
import scenes/dropdowns
import scenes/layout
import scenes/section_headers
import scenes/sliders
import scenes/styles
import scenes/text_areas
import scenes/text_editing
import scenes/text_fields
import scenes/tooltips
import scenes/ui_state

startTests(520, 420)

for scale in [1.0, 1.2]:
  koi.setScale(scale)

  group("buttons",         buttons.run)
  group("sliders",         sliders.run)
  group("dropdowns",       dropdowns.run)
  group("text_editing",    text_editing.run)
  group("text_fields",     text_fields.run)
  group("text_areas",      text_areas.run)
  group("containers",      containers.run)
  group("section_headers", section_headers.run)
  group("colors",          colors.run)
  group("tooltips",        tooltips.run)
  group("layout",          layout.run)
  group("drawing",         drawing.run)
  group("styles",          styles.run)
  group("ui_state",        ui_state.run)

finishTests()

# vim: et:ts=2:sw=2:fdm=marker
