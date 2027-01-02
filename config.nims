proc setCommonCompileParams() =
  --gc:orc
  --deepcopy:on
  --d:nimPreviewFloatRoundtrip
  --d:nvgGL3
  --d:glfwStaticLib
  --d:glStaticProcs
  --path:"src"

  # Nim 2.4 generates the C code in a child process by default, but that
  # crashes in tasks that use setCommand
  --spawnCodegen:off

  --hint:"Name:off"

task test, "build test":
  --d:debug
  setCommand "c", "tests/examples/test"
  setCommonCompileParams()

task paneltest, "build panel test":
  --d:debug
  setCommand "c", "tests/examples/paneltest"
  setCommonCompileParams()

task palettetest, "build palette test":
  --d:debug
  setCommand "c", "tests/examples/palettetest"
  setCommonCompileParams()

task testRelease, "build test":
  --d:release
  setCommand "c", "tests/examples/test"
  setCommonCompileParams()

task paneltestRelease, "build panel test":
  --d:release
  setCommand "c", "tests/examples/paneltest"
  setCommonCompileParams()

task palettetestRelease, "build palette test":
  --d:release
  setCommand "c", "tests/examples/palettetest"
  setCommonCompileParams()

task scenes, "build screenshot test of all widgets":
  --d:release
  --d:koiTest
  --outdir:"tests/bin"
  setCommand "c", "tests/scenes"
  setCommonCompileParams()

task demos, "build screenshot test of the example programs":
  --d:release
  --d:koiTest
  --outdir:"tests/bin"
  setCommand "c", "tests/demos"
  setCommonCompileParams()

task bench, "build benchmark":
  --d:release
  --d:koiTest
  --d:nimAllocStats
  --outdir:"tests/bin"
  setCommand "c", "tests/bench"
  setCommonCompileParams()
