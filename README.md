# koi — immediate mode UI for Nim

![koi-orig-flat](https://github.com/johnnovak/koi/assets/698770/76e55eb0-c01c-4f9d-9ed0-a325058a21b0)

**koi** is a small (~9 KLOC, with comments) immediate mode UI library that uses OpenGL for rendering via NanoVG. It was mainly invented for the dungeon mapping tool [Gridmonger](https://gridmonger.johnnovak.net/) (see screenshot below), and then it evolved into a minimalist but feature-rich general-purpose UI library.

GLFW is currently a hard requirement, but all the code that uses it is in a [single module](/src/koi/input/glfw.nim), so it should be easy to adapt it to other frameworks.

Support is currently *alpha level*, meaning that the API or the functionality might change without warning at any moment.

<img width="1312" alt="image" src="https://github.com/johnnovak/koi/assets/698770/dbf58114-5a68-4937-96ed-cd0109eebc89">

## Documentation

- [Using Koi](/docs/usage.md): a quickstart with a complete first program, then layout, dialogs, styles, themes, and custom drawing
- [Examples](/tests/examples): programs that show all widgets; Gridmonger is a larger real-world example
- [How Koi works](/docs/design.md): design notes for working on **koi** itself, including its limitations (for example, widgets can't overlap by design)
- [Tests](/tests/README.md): how to run the screenshot tests, and how they work

## Dependencies

Nim 2.4.4 or later and the following two libraries are required:

- [nim-glfw](https://github.com/johnnovak/nim-glfw)
- [nim-nanovg](https://github.com/johnnovak/nim-nanovg)

You can install them with [Nimble](https://github.com/nim-lang/nimble):

```
nimble install glfw nanovg
```

## Building

To build the examples:

```
nim test
nim paneltest
nim palettetest
```

or

```
nim testRelease
nim paneltestRelease
nim palettetestRelease
```

Run them from the root directory, for example with `tests/examples/test`, as they load their fonts from the `data` directory.

See [config.nims](/config.nims) on how to link statically **koi** and **GLFW** to your program.

## License

Copyright © 2019-2025 John Novak <<john@johnnovak.net>>

This work is free. You can redistribute it and/or modify it under the terms of
the [Do What The Fuck You Want To Public License, Version 2](http://www.wtfpl.net/), as published
by Sam Hocevar. See the [COPYING](./COPYING) file for more details.


