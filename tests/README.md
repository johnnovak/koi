# Tests

| Program  | What it does                                                     |
|----------|------------------------------------------------------------------|
| `scenes` | Shows every widget in its various states, at two UI scales       |
| `demos`  | Clicks through the programs in the `examples` directory          |
| `bench`  | Measures the frame time and memory allocations of two of these   |

The first two take screenshots, and compare them with the ones from before a
change. `scenes` can also write down the draw commands behind each screenshot.
There are no other assertions: a test fails if the UI looks different, and
it's up to you whether the difference is intended.

## Running the tests

Run everything from the root directory of the project, as the tests load their
fonts from `data`. They need [Pixie](https://github.com/treeform/pixie) for
reading and writing PNG files, in addition to what Koi itself needs:

```
nimble install pixie
```

### Screenshots

To check a change for visual differences:

```
# Before the change
nim scenes && tests/bin/scenes capture tests/screenshots/scenes
nim demos  && tests/bin/demos  capture tests/screenshots/demos

# After the change
nim scenes && tests/bin/scenes compare tests/screenshots/scenes tests/screenshots/diff
nim demos  && tests/bin/demos  compare tests/screenshots/demos  tests/screenshots/diff
```

`compare` lists the screenshots that differ, with the number of different pixels
and the largest difference of a colour channel. It saves the new versions to the
last directory, under the same names, so you can look at them side by side. The
exit code is 1 if there are any.

The screenshots aren't checked in, because they depend on the GPU and the NanoVG
version. Always capture and compare on the same machine.

### Draw commands

The `commands` directory has the draw commands behind every screenshot of
`scenes` as text, with one file for each group of scenes:

```
=== buttons-normal
layerDefault
  rect 10 40 110 22 corner-radius 5 5 5 5 fill #999999ff stroke #000000ff 0
  text 65 52.1 font 1 14 anchor middle baseline middle #333333ff clip 18 40 94 22 "Button"
```

These don't depend on the GPU, so they're checked in, and show in a PR what
changed. They also find changes that can't be seen, such as a shape that's drawn
twice. To update them:

```
nim scenes && tests/bin/scenes commands tests/commands
git diff tests/commands
```

Commit the new files if the differences are intended.

### Benchmark

```
nim bench && tests/bin/bench
```

This prints the average time per frame, and the number of memory allocations in
1000 frames, for `test` and `paneltest`. It doesn't wait for the GPU, so the
time is mostly that of the CPU.

## How it works

```
scenes.nim, demos.nim      which scenes there are, what to click, when to shoot
        |
   harness.nim             off-screen window, input procs, screenshots
        |
Koi with -d:koiTest        takes the mouse, clock, and clipboard from variables
```

### Scripted input

The tests are compiled with `-d:koiTest`. It replaces everything in Koi that
would make the result depend on the computer or the user:

- The mouse position, the clock, and the clipboard are variables. Tooltip
  delays and double clicks therefore only depend on what the test does, and
  your real clipboard isn't touched.
- The pixel ratio is always 2, whatever the display has.
- The mouse cursor is never hidden or captured.

It also adds a few procs for setting these, such as `testMoveMouse`,
`testEvent`, and `testAdvanceTime`. `testEvent` puts an event into the same
queue that the real input uses, so the widgets work exactly as they do in a
real program. `testReset` brings Koi back to its initial state, and
`testDrawCommands` returns the draw commands of the last frame.

All of this is in the "Test" folds of `core.nim` and `frame.nim`. Without
`-d:koiTest`, none of it is compiled.

### The harness

`harness.nim` wraps these in procs that read like a script. It's used by all
three programs.

**Setup:** `startTests` reads the command line, creates a hidden window with an
OpenGL context, loads the fonts, and initialises NanoVG and Koi, like any other
program does. Then it creates a framebuffer that's twice the size of the window,
which everything is rendered to. Multisampling is off. `finishTests` prints the
results.

**Scenes:** a scene is a proc that renders a whole frame, like `renderUI` in a
normal program. `scene` resets Koi, then calls it once. After that, the harness
keeps calling the same proc every time a new frame is needed. There's no main
loop: a frame is only rendered when the script asks for one.

**Input:** `moveTo`, `press`, `release`, `click`, `drag`, `scroll`, `key`,
`typeText`, and `wait` simulate what the user does, and render a frame after
each step. `drag` doesn't release the button, so you can take a screenshot
before that. To send several events without a frame in between, use
`queueButton` and `queueKey`, and call `frame` yourself. `holdKey` and
`releaseKey` are for modifier keys during clicks.

**Screenshots:** `shot` renders one more frame, reads the pixels back from the
framebuffer, and then saves them, or compares them with the earlier screenshot.
With `commands`, it stores the draw commands instead. The files are called
`GROUP/SCENE-SHOT@SCALE.png`, for example
`buttons/buttons-normal@1.0.png`.

### The scenes

`scenes.nim` runs all groups at UI scales 1.0 and 1.2. Each group is a file in
the `scenes` directory for one widget or topic, with a `run` proc that calls the
others. The screenshots and the draw commands of each group are stored
separately. The draw commands are only written for scale 1.0, because the scale
isn't part of them.

`scenes/common.nim` has what they share. Most importantly, `uiScene` is a
`scene` that also calls `beginFrame` and `endFrame`, and draws a background.

### The demos

`demos.nim` imports the example programs as modules. Their `main` proc doesn't
run then. Instead, it gives them the NanoVG context of the harness, and uses
their `renderUI` proc as the scene. This tests the examples themselves, and how
widgets work together in a larger UI.

It clicks at fixed positions, so if you move something in an example, adjust
these too. Otherwise the clicks miss, and the screenshots show that nothing
happened.

### The benchmark

`bench.nim` uses the same setup without taking screenshots. It renders 100
frames to warm up, as the draw lists allocate memory until they're large enough,
and then measures the next 1000. `-d:nimAllocStats` makes Nim count the
allocations.

## Adding a test

Add a scene to the file of the widget, and take a screenshot for each state:

```nim
proc muteScenes() =
  var muted = false

  proc ui() =
    koi.checkBox(10, 10, 22, muted, tooltip="Mute")

  uiScene("mute", ui)
  shot("normal")
  moveTo(20, 20);      shot("hover")
  wait(0.5); frame();  shot("tooltip")
  press();             shot("down")
  release();           shot("checked")
```

Then call it from `run` at the end of the file. A few things to know:

- Variables are kept between the scenes, only Koi's own state is reset.
- Some things take a few frames to show up, such as the tooltip above. If a
  screenshot looks one step behind, call `frame` before `shot`.
- Look at the screenshots of a new scene. Nothing else tells you whether they're
  right.

For a new file, add it to the imports and the `group` calls in `scenes.nim`, and
commit the new file in `commands`.
