# Measures the frame time and the number of memory allocations per frame of the
# `test` and `paneltest` example programs.
#
# Build with "nim bench", then run tests/bin/bench from the project root.

import std/monotimes
import std/strformat
import std/times

import glfw

import harness
import koi

import ../examples/test as testdemo
import ../examples/paneltest

const
  WarmupFrames = 100
  Frames       = 1000

proc measure(name: string) =
  for _ in 0..<WarmupFrames: frame()

  let
    allocs = getAllocStats()
    start  = getMonoTime()

  for _ in 0..<Frames: frame()

  let elapsed = (getMonoTime() - start).inMicroseconds.float
  echo fmt"{name}: {elapsed / Frames:.1f} us/frame, " &
       fmt"{$(getAllocStats() - allocs)} in {Frames} frames"

initHarness(1000, 800)

testdemo.vg = harness.vg
scene("test", testdemo.renderUI)
measure("test")

# Open all sections
paneltest.vg = harness.vg
scene("panel", paneltest.renderUI)
holdKey(keyLeftControl)
click(200, 117)
releaseKey(keyLeftControl)
moveTo(500, 700)
measure("paneltest")

deinitHarness()

# vim: et:ts=2:sw=2:fdm=marker
