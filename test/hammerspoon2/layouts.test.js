const { describe, it, beforeEach } = require("node:test")
const assert = require("node:assert/strict")
const { install, startModule } = require("./fake-hs.js")

const LEFT = { x: 50, y: 50, w: 600, h: 500 }
const DESK = { x: 1600, y: 100, w: 900, h: 700 }
const SQUASHED = { x: 0, y: 0, w: 400, h: 300 }

let fake
let laptop
let desk
let win
beforeEach(() => {
  fake = install()
  laptop = fake.addScreen({ name: "Built-in", frame: { x: 0, y: 0, w: 1200, h: 800 } })
  desk = fake.addScreen({ name: "Desk", frame: { x: 1200, y: 0, w: 2560, h: 1440 } })
  win = fake.createWindow({ frame: { ...DESK } })
  fake.windows = [win]
  startModule("window.layouts")
})

// Long enough for a note of the positions to be taken and then trusted
const stayPut = () => { fake.tick(10); fake.tick(10) }
const change = async screens => {
  fake.screens = screens
  await fake.emit("screen.change")
}
const settle = () => fake.runTimers()
const undock = async () => {
  await change([laptop])
  win.frame = { ...SQUASHED }
  await settle()
}
const dock = async () => {
  await change([laptop, desk])
  await settle()
}
const moves = () => fake.named("moveAndResize").length

describe("window.layouts", () => {
  it("puts windows back when a set of screens returns", async () => {
    stayPut()
    await undock()
    win.frame = { ...LEFT }
    stayPut()
    await dock()
    assert.deepEqual({ ...win.frame }, DESK)
    await undock()
    assert.deepEqual({ ...win.frame }, LEFT)
  })

  it("does not trust positions from just before a change", async () => {
    stayPut()
    // macOS moves the window, and a note is taken, before it reports the change
    win.frame = { ...SQUASHED }
    fake.tick(10)
    await undock()
    await dock()
    assert.deepEqual({ ...win.frame }, DESK)
  })

  it("does not trust positions while the screens settle", async () => {
    stayPut()
    await undock()
    await change([laptop, desk])
    win.frame = { ...SQUASHED }
    stayPut()
    await settle()
    assert.deepEqual({ ...win.frame }, DESK)
  })

  it("restores once after a burst of changes", async () => {
    stayPut()
    await undock()
    for (let event = 0; event < 3; event += 1) await change([laptop, desk])
    assert.equal(fake.timers.filter(({ repeats, isStopped }) => !repeats && !isStopped).length, 1)
    await settle()
    assert.equal(moves(), 1)
  })

  it("moves nothing for a set of screens, or a resolution, it has not seen", async () => {
    stayPut()
    await undock()
    assert.equal(moves(), 0)
    desk.fullFrame = { x: 1200, y: 0, w: 1920, h: 1080 }
    await dock()
    assert.equal(moves(), 0)
  })

  for (const [what, state] of [
    ["minimised", { isMinimized: true }],
    ["full screen", { isFullscreen: true }],
    ["on another space", { spaces: [{ isCurrent: false }] }],
    ["missing its frame", { frame: null }],
  ]) {
    it("leaves alone a window that is " + what, async () => {
      stayPut()
      await undock()
      Object.assign(win, state)
      await dock()
      assert.equal(moves(), 0)
    })
  }

  it("leaves alone windows macOS cannot identify", async () => {
    fake.windows = [0, -1].map(id => fake.createWindow({ id, frame: { ...DESK } }))
    stayPut()
    await undock()
    await dock()
    assert.equal(moves(), 0)
  })

  it("copes with a window that has closed", async () => {
    stayPut()
    await undock()
    fake.windows = []
    await dock()
    assert.equal(moves(), 0)
  })

  it("asks again when a window is cut down on its way to another screen", async () => {
    stayPut()
    await undock()
    let attempts = 0
    win.moveAndResize = ({ x, y, w, h }) => {
      attempts += 1
      win.frame = attempts === 1 ? { x, y, w: 400, h } : { x, y, w, h }
      return true
    }
    await dock()
    assert.deepEqual({ ...win.frame }, DESK)
  })

  describe("with application.screens", () => {
    beforeEach(() => {
      startModule("application.screens")
      fake.addApp({ name: "Code", mainWindow: win })
      // As the real ones do, unlike the recorders in the fake
      fake.hs.window.maximize = target => { target.frame = { x: 0, y: 0, w: 1200, h: 800 } }
    })

    it("keeps a remembered position over the app's usual screen", async () => {
      stayPut()
      await undock()
      await dock()
      assert.deepEqual({ ...win.frame }, DESK)
    })

    it("leaves the app on its usual screen when there is none", async () => {
      await dock()
      assert.deepEqual({ ...win.frame }, { x: 0, y: 0, w: 1200, h: 800 })
    })
  })
})
