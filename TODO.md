# TODO

## To be investigated

- **Keep the wrapped rows of text areas across frames.** `textArea` calls
  `textBreakLines` in every frame, even if it isn't being edited, which measures
  and wraps the whole text again. The rows could be kept until the text, width,
  or font changes. Measure first whether it's worth it.

## Bugs

- Scroll bar:
  - Click-repeat bug: click & hold, wait until track is under the cursor, then
    click & hold at the opposite side of the track without leaving the widget
  - Click-hold doesn't work if the tooltip appeared

- Text field:
  - Move cursor past the right edge when text doesn't fit into the text field -
    the cursor should be after the last character, not after the one before the
    last

## Features and improvements

- Global expandable arrays

- OS X specific shortcuts (e.g. Ctrl-A = Select All on Win)
- Value stepper widget
- Proper tooltip sizing/formatting (requires multi-line wrapping...)
- Scroll wheel support (where it makes sense)

- Re-use code between widgets

- "Normalise" widgets:
  - Button
  - ToggleButton
  - CheckBox (special case of ToggleButton)
  - DropDown (should use Popup?)
  - RadioButton (should use ToggleButton?)
  - TextField
  - TextArea
  - ScrollBar (orientation decided by w/h params)
  - ValueSlider (orientation decided by w/h params)
  - Popup
  - Dialog
  - ScrollView

- "Orientation" parameters for all widgets (15 values):

  ```
     TopLeft  Top        TopRight
        Left  Center        Right
  BottomLeft  Bottom  BottomRight

  TopRow       = TopLeft Top TopRight
  BottomRow    = BottomLeft Bottom BottomRight
  LeftColumn   = TopLeft Left BottomLeft
  RightColumn  = TopRight Right BottomRight
  CenterRow    = Left Center Right
  CenterColumn = Top Center Bottom
  ```

- Custom draw proc for all widgets
- Disabled state for all widgets

- Keyboard support for dropdowns
- Complete theming support
- Menus

- Set theme parameters globally? (e.g. font, corner roundness, colours)
- SweepCheckBox?

- All widget styles: gradient support, shadow support, text shadow support

## Tests

- Test shortcuts & widgets with capslock & numlock again

- Test all text field shortcuts with edge cases:
  - empty string
  - single space
  - 1 char, cursor at start
  - 1 char, cursor at end
  - \>1 char, cursor at end

- Test all text area shortcuts with edge cases:
  - empty string
  - single space
  - single new line
  - two new line chars
  - 1 char, cursor at start
  - 1 char, cursor at end
  - \>1 char, cursor at end
  - in first row
  - in last row
  - at first char
  - at last char
