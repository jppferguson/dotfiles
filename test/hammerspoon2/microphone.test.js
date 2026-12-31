const { describe, it, beforeEach } = require("node:test")
const assert = require("node:assert/strict")
const { install, load, startModule } = require("./fake-hs.js")

let fake
let macbook
let desk
let toggle
beforeEach(() => {
  fake = install()
  macbook = fake.createAudioDevice({ uid: "macbook" })
  desk = fake.createAudioDevice({ uid: "desk", transportType: "usb" })
  fake.audio.inputs = [macbook, desk]
  fake.audio.input = macbook
  toggle = startModule("audio.microphone").triggers["Microphone Mute Toggle"]
})

const isIconShown = () => fake.menubars.microphone.isShown
const lastAlert = () => fake.alerts.at(-1)?.message
const switchTo = device => {
  fake.audio.input = device
  return fake.emit("audiodevice.dIn")
}
// Something other than this module changes a device, and macOS reports it
const changeElsewhere = (device, muted) => {
  device.inputMuted = muted
  for (const listener of [...device.muteListeners]) listener()
}
const reload = () => {
  const { settings, audio } = fake
  fake = install()
  Object.assign(fake, { settings, audio })
  toggle = startModule("audio.microphone").triggers["Microphone Mute Toggle"]
}

describe("audio.microphone", () => {
  it("mutes and unmutes, and says which", () => {
    toggle()
    assert.deepEqual([macbook.inputMuted, isIconShown(), lastAlert()], [true, true, "Muted: macbook microphone"])
    toggle()
    assert.deepEqual([macbook.inputMuted, isIconShown(), lastAlert()], [false, false, "Unmuted: macbook microphone"])
  })

  it("unmutes from the menu bar icon", () => {
    toggle()
    fake.menubars.microphone.click()
    assert.equal(macbook.inputMuted, false)
  })

  it("follows the default microphone, then unmutes them all", async () => {
    toggle()
    await switchTo(desk)
    assert.deepEqual([macbook.inputMuted, desk.inputMuted, isIconShown()], [true, true, true])
    toggle()
    assert.deepEqual([macbook.inputMuted, desk.inputMuted, isIconShown()], [false, false, false])
  })

  it("remembers what it muted, and the icon, after a reload", async () => {
    toggle()
    await switchTo(desk)
    reload()
    assert.equal(isIconShown(), true)
    toggle()
    assert.deepEqual([macbook.inputMuted, desk.inputMuted], [false, false])
  })

  it("leaves alone a device that was muted before it came along", async () => {
    desk.inputMuted = true
    toggle()
    await switchTo(desk)
    await switchTo(macbook)
    toggle()
    assert.deepEqual([macbook.inputMuted, desk.inputMuted], [false, true])
  })

  it("agrees with the final microphone when AirPods switch it straight back", async () => {
    startModule("audio.airpods")
    const airpods = fake.createAudioDevice({ uid: "airpods", transportType: "bluetooth" })
    toggle()
    const lateListeners = [...macbook.muteListeners]
    fake.audio.inputs.push(airpods)
    await fake.emit("audiodevice.dev+")
    await switchTo(airpods)
    assert.deepEqual(fake.named("setDefaultInputDevice macbook"), [[]])
    for (const listener of lateListeners) listener()
    await switchTo(macbook)
    assert.deepEqual([macbook.inputMuted, isIconShown()], [true, true])
    toggle()
    assert.deepEqual(fake.audio.inputs.map(({ inputMuted }) => inputMuted), [false, false, false])
  })

  it("ignores a late event from the previous microphone", () => {
    toggle()
    fake.audio.input = desk
    changeElsewhere(macbook, true)
    assert.equal(fake.settings.microphone.isMuting, true)
  })

  it("says so when a microphone can't be muted, or there is none", async () => {
    const fixed = fake.createAudioDevice({ uid: "fixed", canMute: false })
    fake.audio.inputs.push(fixed)
    await switchTo(fixed)
    toggle()
    assert.deepEqual([isIconShown(), lastAlert()], [false, "This microphone can't be muted"])
    await switchTo(null)
    toggle()
    assert.deepEqual([isIconShown(), lastAlert()], [false, "No microphone connected"])
  })

  it("stops muting, and says so, after a switch to one that can't be muted", async () => {
    const fixed = fake.createAudioDevice({ uid: "fixed", canMute: false })
    fake.audio.inputs.push(fixed)
    toggle()
    await switchTo(fixed)
    assert.deepEqual([macbook.inputMuted, isIconShown(), lastAlert()], [false, false, "This microphone can't be muted"])
  })

  it("stops muting every device when unmuted elsewhere", async () => {
    toggle()
    await switchTo(desk)
    changeElsewhere(desk, false)
    assert.deepEqual([macbook.inputMuted, isIconShown()], [false, false])
  })

  it("shows the icon when muted elsewhere", () => {
    changeElsewhere(macbook, true)
    assert.equal(isIconShown(), true)
  })

  it("stops muting when unmuted while Hammerspoon was not running", async () => {
    toggle()
    await switchTo(desk)
    desk.inputMuted = false
    reload()
    assert.deepEqual([macbook.inputMuted, isIconShown()], [false, false])
  })

  it("unmutes an unplugged device when it comes back", async () => {
    toggle()
    await switchTo(desk)
    fake.audio.inputs = [desk]
    toggle()
    assert.equal(macbook.inputMuted, true)
    fake.audio.inputs = [desk, macbook]
    await fake.emit("audiodevice.dev+")
    assert.equal(macbook.inputMuted, false)
  })

  it("unmutes an unplugged device that came back while Hammerspoon was not running", async () => {
    toggle()
    await switchTo(desk)
    fake.audio.inputs = [desk]
    toggle()
    fake.audio.inputs = [desk, macbook]
    reload()
    assert.equal(macbook.inputMuted, false)
  })

  it("keeps the icon to itself when the menu bar folds and unfolds", async () => {
    fake.addScreen({ name: "Built-in", frame: { x: 0, y: 0, w: 1200, h: 800 } })
    startModule("system.menubar-manager", { modules: { "audio.microphone": load("modules/audio/microphone") } })
    toggle()
    await fake.emit("screen.change")
    await fake.runTimers()
    assert.equal(isIconShown(), true)
    toggle()
    fake.addScreen({ name: "Desk", frame: { x: 1200, y: 0, w: 1200, h: 800 } })
    await fake.emit("screen.change")
    await fake.runTimers()
    assert.equal(isIconShown(), false)
  })
})
