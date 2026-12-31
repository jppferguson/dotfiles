const { describe, it, beforeEach } = require("node:test")
const assert = require("node:assert/strict")
const { install, load } = require("./fake-hs.js")

const UNLOCK = { keyCode: 32, flags: ["ctrl", "alt", "cmd"], characters: "u" }
const UNLOCK_COMBO = "ctrl+alt+cmd+u"

let fake
let lock
beforeEach(() => {
  fake = install()
  fake.addScreen({ name: "Main", frame: { x: 0, y: 0, w: 1200, h: 800 } })
  fake.addScreen({ name: "Second", frame: { x: 1200, y: 0, w: 1200, h: 800 } })
  fake.focusedWindow = fake.createWindow({ frame: { x: 100, y: 100, w: 500, h: 300 } })
  load("lib/boot")()
  lock = load("modules/system/childlock")
})

const activate = () => lock.triggers["Child Lock Activate"]()
const type = event => fake.taps.at(-1).callback(event)
const isLocked = () => fake.taps.length > 0 && fake.taps.at(-1).isEnabled()

describe("child lock", () => {
  it("covers every screen and swallows keys", () => {
    activate()
    assert.equal(isLocked(), true)
    // Two overlays and the cursor
    assert.equal(fake.canvases.length, 3)
    assert.equal(type({ keyCode: 46, flags: [], characters: "m" }), false)
    assert.ok(fake.canvases.some(({ elements }) => elements.some(({ text }) => text === "Press ⌃⌥⌘U to unlock")))
  })

  it("unlocks from the event tap, and reports what was typed", async () => {
    activate()
    type({ keyCode: 46, flags: [], characters: "m" })
    assert.equal(type(UNLOCK), false)
    await fake.runTimers()
    assert.equal(isLocked(), false)
    assert.ok(fake.canvases.every(({ isDestroyed }) => isDestroyed))
    assert.equal(fake.alerts.at(-1).message, "👶 Zoë typed: \"m\"")
  })

  it("unlocks from the shortcut when the event tap sees nothing", () => {
    activate()
    const before = { ...fake.focusedWindow.frame }
    fake.press(UNLOCK_COMBO)
    assert.equal(isLocked(), false)
    assert.deepEqual({ ...fake.focusedWindow.frame }, before)
  })

  it("does Window Half Top with the same keys while unlocked", () => {
    fake.press(UNLOCK_COMBO)
    assert.deepEqual({ ...fake.focusedWindow.frame }, { x: 0, y: 0, w: 1200, h: 400 })
    activate()
    fake.press(UNLOCK_COMBO)
    fake.focusedWindow.frame = { x: 100, y: 100, w: 500, h: 300 }
    fake.press(UNLOCK_COMBO)
    assert.equal(fake.focusedWindow.frame.h, 400)
  })

  it("needs every modifier to unlock", async () => {
    activate()
    type({ ...UNLOCK, flags: ["cmd"] })
    await fake.runTimers()
    assert.equal(isLocked(), true)
  })

  it("does not lock when macOS refuses the event tap", () => {
    fake.isTapAllowed = false
    activate()
    assert.equal(fake.canvases.length, 0)
    assert.equal(fake.alerts.at(-1).message, "Child lock needs the Accessibility permission")
  })

  it("lets go of the keyboard when the overlay cannot be drawn", t => {
    const errors = t.mock.method(console, "error", () => {})
    fake.hs.canvas.create = () => { throw new Error("no canvas") }
    activate()
    assert.equal(isLocked(), false)
    assert.equal(fake.named("removeWatcher").length, 1)
    assert.equal(fake.alerts.at(-1).message, "Child lock could not start")
    assert.equal(errors.mock.callCount(), 1)
  })

  it("locks once, however often it is asked", () => {
    activate()
    activate()
    assert.equal(fake.taps.length, 1)
  })

  it("locks after a minute idle, only when armed", () => {
    fake.idleSeconds = 61
    fake.tick(10)
    assert.equal(isLocked(), false)
    lock.triggers["Child Lock Toggle"]()
    assert.equal(fake.settings.childlock, true)
    fake.idleSeconds = 59
    fake.tick(10)
    assert.equal(isLocked(), false)
    fake.idleSeconds = 61
    fake.tick(10)
    assert.equal(isLocked(), true)
  })
})

describe("child lock during a call", () => {
  let camera
  let microphone
  beforeEach(() => {
    camera = fake.addCamera()
    fake.addCamera()
    microphone = fake.createAudioDevice({ uid: "built-in" })
    fake.audio.input = microphone
    lock.triggers["Child Lock Toggle"]()
    fake.idleSeconds = 61
  })

  it("waits while a camera is in use, then locks", () => {
    camera.isBusy = true
    fake.tick(10)
    assert.equal(isLocked(), false)
    camera.isBusy = false
    fake.tick(10)
    assert.equal(isLocked(), true)
  })

  it("waits while the microphone is in use, then locks", () => {
    microphone.isInUse = true
    fake.tick(10)
    assert.equal(isLocked(), false)
    microphone.isInUse = false
    fake.tick(10)
    assert.equal(isLocked(), true)
  })

  it("still locks from the shortcut", () => {
    camera.isBusy = true
    microphone.isInUse = true
    fake.press("ctrl+alt+cmd+l")
    assert.equal(isLocked(), true)
  })

  it("locks when idle with no camera or microphone connected", () => {
    fake.cameras = []
    fake.audio.input = null
    fake.tick(10)
    assert.equal(isLocked(), true)
  })
})

describe("child lock and the Camera permission", () => {
  const toggle = () => lock.triggers["Child Lock Toggle"]()

  it("does not ask when it is already allowed, or while disarmed", () => {
    toggle()
    fake.isCameraAllowed = false
    toggle()
    assert.equal(fake.named("requestCamera").length, 0)
  })

  it("asks once when armed, and relies on the microphone if refused", () => {
    fake.isCameraAllowed = false
    fake.addCamera({ isInUse: true })
    fake.audio.input = fake.createAudioDevice({ uid: "built-in" })
    fake.audio.input.isInUse = true
    fake.idleSeconds = 61
    toggle()
    fake.tick(10)
    assert.equal(isLocked(), false)
    fake.audio.input.isInUse = false
    fake.tick(10)
    assert.equal(isLocked(), true)
    assert.equal(fake.named("requestCamera").length, 1)
  })

  it("asks at startup when it was left armed", () => {
    fake = install()
    fake.isCameraAllowed = false
    fake.settings.childlock = true
    load("lib/boot")()
    assert.equal(fake.named("requestCamera").length, 1)
  })
})

describe("child lock when macOS refuses the unlock keys", () => {
  it("does not lock, by shortcut or when idle", t => {
    t.mock.method(console, "error", () => {})
    fake = install()
    fake.addScreen({ name: "Main", frame: { x: 0, y: 0, w: 1200, h: 800 } })
    fake.refusedKeys = [UNLOCK_COMBO]
    fake.settings.childlock = true
    load("lib/boot")()
    fake.press("ctrl+alt+cmd+l")
    fake.idleSeconds = 61
    fake.tick(10)
    assert.equal(fake.taps.length, 0)
    assert.equal(fake.alerts.at(-1).message, "Child lock is off: its unlock shortcut could not be set up")
  })
})

describe("child lock without Window Half Top", () => {
  it("still binds the unlock keys", () => {
    fake = install()
    const childlock = load("modules/system/childlock")
    childlock.start()
    load("lib/shortcuts").bindShortcuts({}, { "system.childlock": childlock })
    childlock.triggers["Child Lock Activate"]()
    assert.equal(isLocked(), true)
    fake.press(UNLOCK_COMBO)
    assert.equal(isLocked(), false)
  })
})
