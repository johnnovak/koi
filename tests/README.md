# Tests

## Screenshot tests

These drive the UI with scripted mouse, keyboard, and clock input, and compare
the result with earlier screenshots. Everything is rendered off-screen, and the
system clipboard isn't touched.

- `scenes` shows every widget in its various states, at two UI scales
- `demos` clicks through the two programs in the `examples` directory

The screenshots are saved as PNG files with [Pixie](https://github.com/treeform/pixie),
which only the tests need:

```
nimble install pixie
```

To check a change for visual differences, run these from the project root:

```
# Before the change
nim scenes && tests/scenes capture tests/screenshots/scenes
nim demos  && tests/demos  capture tests/screenshots/demos

# After the change
nim scenes && tests/scenes compare tests/screenshots/scenes tests/screenshots/diff
nim demos  && tests/demos  compare tests/screenshots/demos  tests/screenshots/diff
```

Any screenshots that differ are saved to the last directory.

The screenshots aren't checked in because they depend on the GPU and the NanoVG
version. Always capture and compare on the same machine. The display doesn't
matter, as the tests always use a pixel ratio of 2.

## Draw commands

`scenes-commands.txt` describes the draw commands behind every screenshot of
`scenes` at UI scale 1.0. This doesn't depend on the GPU, so it's checked in. To
see how a change affects the commands:

```
nim scenes && tests/scenes commands tests/scenes-commands.txt
git diff tests/scenes-commands.txt
```

Commit the updated file if the differences are intended.

## Benchmark

`nim bench && tests/bench` prints the frame time and the number of memory
allocations for the two example programs.
