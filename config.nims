proc setCommonCompileParams() =
  --gc:orc
  --deepcopy:on
  --d:nimPreviewFloatRoundtrip
  --d:nvgGL3
  --d:glfwStaticLib
  --d:glStaticProcs
  --path:"."

  # Nim 2.4 generates the C code in a child process by default, but that
  # crashes in tasks that use setCommand
  --spawnCodegen:off

  --hint:"Name:off"

task test, "build test":
  --d:debug
  setCommand "c", "examples/test"
  setCommonCompileParams()

task paneltest, "build panel test":
  --d:debug
  setCommand "c", "examples/paneltest"
  setCommonCompileParams()

task testRelease, "build test":
  --d:release
  setCommand "c", "examples/test"
  setCommonCompileParams()

task paneltestRelease, "build panel test":
  --d:release
  setCommand "c", "examples/paneltest"
  setCommonCompileParams()

task scenes, "build scene screenshot test":
  --d:release
  --d:koiTest
  setCommand "c", "tests/scenes"
  setCommonCompileParams()
