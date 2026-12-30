const { describe, it, beforeEach } = require("node:test")
const assert = require("node:assert/strict")
const { install, load } = require("./fake-hs.js")

let fake
beforeEach(() => { fake = install() })

const SCREEN = { x: 100, y: 50, w: 1200, h: 800 }
const GRID = { columns: 12, rows: 4 }

describe("frames", () => {
  it("centres a window on its own screen", () => {
    const { centredIn } = load("lib/frames")
    assert.deepEqual(centredIn(SCREEN, { w: 600, h: 400 }), { x: 400, y: 250, w: 600, h: 400 })
  })

  it("treats frames within 20 points as the same, and compares every edge", () => {
    const { framesMatch } = load("lib/frames")
    assert.equal(framesMatch(SCREEN, { ...SCREEN, x: 119, w: 1181 }), true)
    assert.equal(framesMatch(SCREEN, { ...SCREEN, h: 820 }), false)
    assert.equal(framesMatch(SCREEN, { ...SCREEN, y: 70 }), false)
  })
})

describe("grid", () => {
  it("converts between frames and cells, rounding to the nearest cell", () => {
    const { cellFromFrame, frameFromCell } = load("lib/grid")
    const cell = { x: 3, y: 1, w: 6, h: 2 }
    assert.deepEqual(frameFromCell(cell, SCREEN, GRID), { x: 400, y: 250, w: 600, h: 400 })
    assert.deepEqual(cellFromFrame({ x: 430, y: 240, w: 570, h: 410 }, SCREEN, GRID), cell)
  })

  it("keeps cells on the screen and at least one cell big", () => {
    const { cellFromFrame, frameFromCell } = load("lib/grid")
    assert.equal(cellFromFrame({ ...SCREEN, w: 5, h: 5 }, SCREEN, GRID).w, 1)
    assert.deepEqual(frameFromCell({ x: -2, y: 9, w: 40, h: 4 }, SCREEN, GRID), { x: 100, y: 650, w: 1200, h: 200 })
  })

  it("resizes from the near edge, and grows backwards at the far edge", () => {
    const { resizeCell } = load("lib/grid")
    const middle = { x: 3, y: 1, w: 6, h: 2 }
    assert.deepEqual(resizeCell.wider(middle, GRID), { ...middle, w: 7 })
    assert.deepEqual(resizeCell.thinner(middle, GRID), { ...middle, w: 5 })
    assert.deepEqual(resizeCell.taller(middle, GRID), { ...middle, h: 3 })
    assert.deepEqual(resizeCell.shorter(middle, GRID), { ...middle, h: 1 })
    assert.deepEqual(resizeCell.wider({ x: 6, y: 0, w: 6, h: 4 }, GRID), { x: 5, y: 0, w: 7, h: 4 })
    assert.deepEqual(resizeCell.taller({ x: 0, y: 2, w: 1, h: 2 }, GRID), { x: 0, y: 1, w: 1, h: 3 })
  })

  it("stops at one cell and at the full screen", () => {
    const { resizeCell } = load("lib/grid")
    const full = { x: 0, y: 0, w: 12, h: 4 }
    assert.deepEqual(resizeCell.wider(full, GRID), full)
    assert.deepEqual(resizeCell.taller(full, GRID), full)
    assert.equal(resizeCell.thinner({ ...full, w: 1 }, GRID).w, 1)
    assert.equal(resizeCell.shorter({ ...full, h: 1 }, GRID).h, 1)
  })

  const middle = { x: 3, y: 1, w: 6, h: 2 }
  for (const [direction, expected] of [
    ["left", { x: 2 }], ["right", { x: 4 }], ["up", { y: 0 }], ["down", { y: 2 }],
  ]) {
    it(`moves one cell ${direction} away from the edges`, () => {
      assert.deepEqual(load("lib/grid").pushCell(middle, direction, GRID), { cell: { ...middle, ...expected } })
    })
  }

  for (const [direction, cell, expected] of [
    ["left", { x: 0, y: 0, w: 6, h: 4 }, { x: 0, y: 0, w: 5, h: 4 }],
    ["right", { x: 6, y: 0, w: 6, h: 4 }, { x: 7, y: 0, w: 5, h: 4 }],
    ["up", { x: 0, y: 0, w: 6, h: 2 }, { x: 0, y: 0, w: 6, h: 1 }],
    ["down", { x: 0, y: 2, w: 6, h: 2 }, { x: 0, y: 3, w: 6, h: 1 }],
  ]) {
    it(`shrinks towards the ${direction} edge when already there`, () => {
      assert.deepEqual(load("lib/grid").pushCell(cell, direction, GRID), { cell: expected })
    })
  }

  it("sends a one-cell window on to the next screen right or down only", () => {
    const { pushCell } = load("lib/grid")
    const corner = { x: 11, y: 3, w: 1, h: 1 }
    assert.deepEqual(pushCell(corner, "right", GRID), { cell: { ...corner, x: 0 }, nextScreen: "east" })
    assert.deepEqual(pushCell(corner, "down", GRID), { cell: { ...corner, y: 0 }, nextScreen: "south" })
    assert.deepEqual(pushCell({ x: 0, y: 0, w: 1, h: 1 }, "left", GRID), { cell: { x: 0, y: 0, w: 1, h: 1 } })
  })
})

describe("screens", () => {
  it("finds screens by position from the primary one, and by name", () => {
    const left = fake.addScreen({ name: "Left", frame: SCREEN })
    fake.screens = []
    const main = fake.addScreen({ name: "Main", frame: SCREEN, toWest: () => left })
    const laptop = fake.addScreen({ name: "Built-in Retina Display", frame: SCREEN })
    const { findScreen } = load("lib/screens")
    assert.equal(findScreen("0,0"), main)
    assert.equal(findScreen("-1,0"), left)
    assert.equal(findScreen("-2,0"), null)
    assert.equal(findScreen("1,0"), null)
    assert.equal(findScreen("Built-in"), laptop)
    assert.equal(findScreen("Projector"), null)
  })
})

describe("chooser", () => {
  it("limits the width on a big screen, and works it out again for each screen", () => {
    const { showChooser } = load("lib/chooser")
    const big = fake.addScreen({ name: "Big", frame: { ...SCREEN, w: 2560 } })
    const small = fake.addScreen({ name: "Small", frame: { ...SCREEN, w: 1000 } })
    const chooser = fake.hs.chooser.create()
    fake.mainScreen = big
    showChooser(chooser, { width: 0.6, maxWidth: 640 })
    assert.equal(chooser.width, 0.25)
    assert.equal(chooser.isVisible, true)
    fake.mainScreen = small
    showChooser(chooser, { width: 0.6, maxWidth: 640 })
    assert.equal(chooser.width, 0.6)
  })
})

describe("merge", () => {
  it("merges nested settings and replaces arrays", () => {
    const { mergeInto } = load("lib/merge")
    const target = { a: { b: 1, c: 2 }, list: [1, 2, 3] }
    mergeInto(target, { a: { c: 3 }, list: [9], extra: true })
    assert.deepEqual(target, { a: { b: 1, c: 3 }, list: [9], extra: true })
  })
})
