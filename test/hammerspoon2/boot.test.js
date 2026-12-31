const { after, describe, it, beforeEach, mock } = require("node:test")
const assert = require("node:assert/strict")
const fs = require("node:fs")
const os = require("node:os")
const path = require("node:path")
const { CONFIG_DIR, install, load } = require("./fake-hs.js")

// Every key name used here was reported by hs.hotkey.getKeyCodeMap() on a UK
// layout, on Hammerspoon 2.0.1
const KNOWN_KEYS = new Set([
  ..."abcdefghijklmnopqrstuvwxyz0123456789§`,./;'[]\\=-",
  ...Array.from({ length: 20 }, (_, index) => "f" + (index + 1)),
  "left", "right", "up", "down", "space", "return", "escape", "tab",
])

let fake
let errors
let warnings
beforeEach(() => {
  mock.restoreAll()
  errors = mock.method(console, "error", () => {}).mock
  warnings = mock.method(console, "warn", () => {}).mock
  mock.method(console, "log", () => {})
  fake = install()
  fake.addScreen({ name: "Main", frame: { x: 0, y: 0, w: 1200, h: 800 } })
})

// Stand in for this machine's git-ignored config.js, in a folder of its own so
// a real one is neither read nor overwritten
const useLocalConfig = local => {
  const folder = fs.mkdtempSync(path.join(os.tmpdir(), "hammerspoon2-"))
  after(() => fs.rmSync(folder, { recursive: true }))
  const file = path.join(folder, "config.js")
  fs.writeFileSync(file, "module.exports = " + JSON.stringify(local))
  fake.files[file] = ""
  fake.hs.appinfo.configDir = folder
}

const messages = calls => calls.map(call => call.arguments.join(" "))

describe("the shipped config", () => {
  it("lists every module file exactly once", () => {
    const root = path.join(CONFIG_DIR, "modules")
    const files = fs.readdirSync(root, { recursive: true })
      .filter(file => file.endsWith(".js") && file !== "index.js")
      .map(file => file.replace(/\.js$/, "").replace("/", "."))
    assert.deepEqual([...load("modules/index")].sort(), files.sort())
  })

  it("starts every module and binds every shortcut without a complaint", () => {
    const { modules, shortcuts } = load("lib/boot")()
    assert.deepEqual(messages(errors.calls), [])
    assert.deepEqual(messages(warnings.calls), [])
    assert.equal(Object.keys(modules).length, load("modules/index").length)
    assert.equal(shortcuts.length, Object.keys(load("bindings").shortcuts).length)
    assert.equal(fake.alerts.at(-1).message, "Hammerspoon loaded")
  })

  it("gives no two shortcuts the same keys, and uses only keys that exist", () => {
    const { comboId } = load("lib/shortcuts")
    const { modifiers, shortcuts } = load("bindings")
    const combos = Object.values(shortcuts).map(([modifier, key]) => comboId(modifiers[modifier], key))
    assert.deepEqual(combos.filter((combo, index) => combos.indexOf(combo) !== index), [])
    assert.deepEqual(Object.values(shortcuts).map(([, key]) => key).filter(key => !KNOWN_KEYS.has(key)), [])
  })

  it("has every icon it asks for", () => {
    load("lib/boot")()
    for (const { icon } of Object.values(fake.menubars)) {
      if (icon?.file) assert.ok(fs.existsSync(path.join(CONFIG_DIR, icon.file)), icon.file)
    }
  })

  it("runs from init.js", () => {
    load("init")
    assert.equal(fake.alerts.at(-1).message, "Hammerspoon loaded")
  })

  it("ships example files that load", () => {
    useLocalConfig(load("config.example"))
    load("init-local.example")
    load("lib/boot")()
    assert.deepEqual(messages(errors.calls), [])
    assert.deepEqual(messages(warnings.calls), [])
    assert.equal(fake.hs.window.animationDuration, 0.1)
  })
})

describe("a machine's config.js", () => {
  it("leaves out excluded modules and warns about names that do not exist", () => {
    useLocalConfig({ modulesExclude: ["system.wifi", "misc.weather"], shortcuts: { "WiFi Toggle": null } })
    const { modules } = load("lib/boot")()
    assert.equal("system.wifi" in modules, false)
    assert.equal(Object.keys(modules).length, load("modules/index").length - 1)
    assert.deepEqual(messages(warnings.calls), ["config.js excludes misc.weather, which does not exist"])
  })

  it("changes and removes shortcuts", () => {
    useLocalConfig({ shortcuts: { "Spotify What Track": ["mash", "y"], "System Sleep": null } })
    load("lib/boot")()
    const combos = fake.hotkeys.map(hotkey => hotkey.combo)
    assert.ok(combos.includes("ctrl+alt+cmd+y"))
    assert.ok(!combos.includes("ctrl+alt+cmd+w"))
    assert.ok(!combos.includes("ctrl+alt+cmd+s"))
  })
})

describe("when something is broken", () => {
  it("drops a module that throws, says so, and starts the rest", () => {
    fake.hs.wifi.on = () => { throw new Error("no Wi-Fi") }
    const { modules } = load("lib/boot")()
    assert.equal("system.wifi" in modules, false)
    assert.ok("window.management" in modules)
    assert.match(messages(errors.calls)[0], /system\.wifi: Error: no Wi-Fi/)
    assert.equal(fake.alerts.at(-1).message, "Hammerspoon loaded without: system.wifi")
  })

  it("reports a shortcut macOS refuses and binds the others", () => {
    fake.refusedKeys = ["ctrl+alt+cmd+m"]
    const { shortcuts } = load("lib/boot")()
    assert.deepEqual(messages(errors.calls), ["Could not bind Window Toggle Maximise to ⌃⌥⌘M"])
    assert.ok(shortcuts.some(({ name }) => name === "Window Toggle Center"))
  })

  it("reports an unknown modifier", () => {
    useLocalConfig({ shortcuts: { "System Sleep": ["hyper", "s"] } })
    load("lib/boot")()
    assert.deepEqual(messages(errors.calls), ["System Sleep: unknown modifier hyper"])
  })
})
