const { describe, it, beforeEach } = require("node:test")
const assert = require("node:assert/strict")
const { install, startModule } = require("./fake-hs.js")

const MAIN = { x: 0, y: 30, w: 1200, h: 800 }
const SECOND = { x: 1200, y: 0, w: 1200, h: 1000 }
const START = { x: 100, y: 130, w: 500, h: 300 }

let fake
let win
let triggers
beforeEach(() => {
  fake = install()
  const second = fake.addScreen({ name: "Second", frame: SECOND })
  fake.screens = []
  fake.addScreen({ name: "Main", frame: MAIN, toEast: () => second })
  fake.screens.push(second)
  win = fake.createWindow({ frame: START })
  fake.focusedWindow = win
  triggers = startModule("window.management").triggers
})

const frame = () => ({ ...win.frame })

describe("window management", () => {
  for (const [name, expected] of [
    ["Window Half Left", { x: 0, y: 30, w: 600, h: 800 }],
    ["Window Half Right", { x: 600, y: 30, w: 600, h: 800 }],
    ["Window Half Top", { x: 0, y: 30, w: 1200, h: 400 }],
    ["Window Half Bottom", { x: 0, y: 430, w: 1200, h: 400 }],
  ]) {
    it(name, () => {
      triggers[name]()
      assert.deepEqual(frame(), expected)
    })
  }

  describe("pressing a half shortcut again", () => {
    // Stand in for an app that refuses to be narrower than minimum. Until it
    // settles, a window's frame is the one it was asked for
    const refuseNarrowerThan = minimum => {
      let current = win.frame
      Object.defineProperty(win, "frame", { get: () => current, set(target) { current = target } })
      return async () => {
        current = { ...current, w: Math.max(current.w, minimum) }
        await fake.runTimers()
      }
    }
    const rounded = () => Object.fromEntries(Object.entries(frame()).map(([side, value]) => [side, Math.round(value)]))

    for (const [name, frames] of [
      ["Left", [{ x: 0, y: 30, w: 600, h: 800 }, { x: 0, y: 30, w: 400, h: 800 }, { x: 0, y: 30, w: 800, h: 800 }]],
      ["Right", [{ x: 600, y: 30, w: 600, h: 800 }, { x: 800, y: 30, w: 400, h: 800 }, { x: 400, y: 30, w: 800, h: 800 }]],
      ["Top", [{ x: 0, y: 30, w: 1200, h: 400 }, { x: 0, y: 30, w: 1200, h: 267 }, { x: 0, y: 30, w: 1200, h: 533 }]],
      ["Bottom", [{ x: 0, y: 430, w: 1200, h: 400 }, { x: 0, y: 563, w: 1200, h: 267 }, { x: 0, y: 297, w: 1200, h: 533 }]],
    ]) {
      it(`gives a third, two thirds, then a half again: ${name}`, async () => {
        for (const expected of [...frames, frames[0]]) {
          triggers["Window Half " + name]()
          assert.deepEqual(rounded(), expected)
          await fake.runTimers()
        }
      })
    }

    it("starts again at a half after a move by hand or another direction", async () => {
      triggers["Window Half Left"]()
      await fake.runTimers()
      win.frame = { ...START }
      triggers["Window Half Left"]()
      assert.equal(frame().w, 600)
      triggers["Window Half Right"]()
      assert.deepEqual(frame(), { x: 600, y: 30, w: 600, h: 800 })
      triggers["Window Half Left"]()
      assert.deepEqual(frame(), { x: 0, y: 30, w: 600, h: 800 })
    })

    for (const minimum of [500, 600]) {
      it(`goes on to two thirds when the window stops at ${minimum} points`, async () => {
        const settle = refuseNarrowerThan(minimum)
        const widths = []
        for (let press = 0; press < 4; press += 1) {
          triggers["Window Half Left"]()
          await settle()
          widths.push(rounded().w)
        }
        assert.deepEqual(widths, [600, minimum, 800, 600])
      })
    }

    it("keeps up with quick presses", () => {
      const widths = [1, 2, 3].map(() => {
        triggers["Window Half Left"]()
        return rounded().w
      })
      assert.deepEqual(widths, [600, 400, 800])
    })

    it("cycles each window separately", () => {
      triggers["Window Half Left"]()
      triggers["Window Half Left"]()
      const other = fake.createWindow({ id: 2, frame: { ...START } })
      fake.focusedWindow = other
      triggers["Window Half Left"]()
      assert.equal(other.frame.w, 600)
      fake.focusedWindow = win
      triggers["Window Half Left"]()
      assert.equal(rounded().w, 800)
    })
  })

  it("maximises, then puts the window back", () => {
    triggers["Window Toggle Maximise"]()
    assert.deepEqual(frame(), MAIN)
    triggers["Window Toggle Maximise"]()
    assert.deepEqual(frame(), START)
  })

  it("centres on the window's own screen, then puts it back", () => {
    win.screen = fake.screens[1]
    triggers["Window Toggle Center"]()
    assert.deepEqual(frame(), { x: 1550, y: 350, w: 500, h: 300 })
    triggers["Window Toggle Center"]()
    assert.deepEqual(frame(), START)
  })

  it("remembers each window separately", () => {
    triggers["Window Toggle Maximise"]()
    const other = fake.createWindow({ id: 2, frame: { ...MAIN } })
    fake.focusedWindow = other
    triggers["Window Toggle Maximise"]()
    assert.deepEqual({ ...other.frame }, MAIN)
  })

  it("resizes and pushes on the 12 by 4 grid", () => {
    win.frame = { x: 300, y: 230, w: 600, h: 400 }
    triggers["Window Resize Wider"]()
    assert.deepEqual(frame(), { x: 300, y: 230, w: 700, h: 400 })
    triggers["Window Push Down"]()
    assert.deepEqual(frame(), { x: 300, y: 430, w: 700, h: 400 })
    triggers["Window Push Down"]()
    assert.deepEqual(frame(), { x: 300, y: 630, w: 700, h: 200 })
  })

  it("pushes a one-cell window on to the screen to the right", () => {
    win.frame = { x: 1100, y: 30, w: 100, h: 800 }
    triggers["Window Push Right"]()
    assert.deepEqual(frame(), { x: 1200, y: 0, w: 100, h: 1000 })
  })

  it("leaves a one-cell window alone when there is no screen that way", () => {
    win.frame = { x: 0, y: 630, w: 1200, h: 200 }
    triggers["Window Push Down"]()
    assert.deepEqual(frame(), { x: 0, y: 630, w: 1200, h: 200 })
  })

  it("moves to the next screen, or says there is only one", () => {
    triggers["Window Next Screen"]()
    assert.deepEqual(fake.named("moveToScreen"), [["Second", { duration: 0 }]])
    fake.screens = [fake.screens[0]]
    triggers["Window Next Screen"]()
    assert.equal(fake.alerts.at(-1).message, "There's only one monitor...")
  })

  it("toggles fullscreen", () => {
    triggers["Window Toggle Fullscreen"]()
    assert.equal(fake.named("toggleFullscreen").length, 1)
  })

  it("shows an alert, and does not throw, when no window has focus", () => {
    fake.focusedWindow = null
    for (const trigger of Object.values(triggers)) trigger()
    assert.equal(fake.alerts.length, Object.keys(triggers).length)
    assert.ok(fake.alerts.every(({ message }) => message === "Can't move window"))
  })
})
