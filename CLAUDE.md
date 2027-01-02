# Koi

Immediate mode UI library for Nim. Use the `repo-map` skill to find code, and
`tests/README.md` for the screenshot tests.

Read the relevant sections of `docs/design.md` before changing how Koi works or
adding a widget. Some limitations are by design, for example that widgets can't
overlap; don't try to fix those.

Update the docs in the same PR if a change affects them: `docs/usage.md` is for
programs that use Koi, and `docs/design.md` for its internals. Compile any
changed code examples.

## Code style

Apply these to all new and changed code without being asked. Check the diff
against them before committing. Don't restyle code that the change doesn't
touch.

### Assignments and declarations

- Put related assignments in groups separated by blank lines, and line up the
  `=` within each group. The same goes for the types in `var` blocks and object
  fields.
- Separate assignments from the calls and control flow around them with a blank
  line.
- Each group has its own alignment.

```nim
let scale = g_uiState.scale
g_uiState = UIState(scale: scale)

g_nextIdString = ""
g_testMouseX   = -1000
g_testMouseY   = -1000
g_testTime     = 100

clearCharBuf()
clearEventBuf()
```

- These are for readability, so use your judgement. Don't let one long name or
  multi-line value push a whole block to the right; give it its own group:

```nim
var cfg = DefaultOpenglWindowConfig

cfg.size    = (w: width, h: height)
cfg.title   = "Koi tests"
cfg.visible = false

cfg.bits = (r: 8'i32.some, g: 8'i32.some, b: 8'i32.some,
            a: 8'i32.some, stencil: 8'i32.some, depth: 16'i32.some)

cfg.nMultiSamples = 0
```

- Line up the values of object constructors too, including that of `kind`. Put a
  blank line before a nested object that follows single-line fields, but not
  after it:

```nim
SectionHeaderStyle(
  box: BoxStyle(
    cornerRadius: 0.0,
    strokeWidth:  0.0
  ),
  labelLeftPad:   28.0,
  separatorColor: gray(0.3),

  triangle: SectionHeaderTriangleStyle(
    size:    4.0,
    leftPad: 11.0
  )
)
```

### Folds

- Use two levels of `# {{{ Name` / `# }}}` folds: the outer ones group related
  procs, and the inner ones hold a single proc.
- Name the inner ones after the proc: `# {{{ initHarness*()`, with the `*` if
  it's exported.
- Every larger proc gets its own fold. Small related ones can share the group's
  fold without one.
- Put a blank line before `# }}}`, and between the headings of an outer and an
  inner fold.

### Comments

- Use regular `#` comments, never `##` doc comments, including at the top of
  files.
- Use British spelling in comments and docs ("colour", "centre"), but American
  in identifiers (`fillColor`).

### Line length

- Keep lines under 80 characters. Line up wrapped parameters and arguments with
  the first one.
