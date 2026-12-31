const { describe, it, beforeEach, mock } = require("node:test")
const assert = require("node:assert/strict")
const { install, load, startModule } = require("./fake-hs.js")

let fake
beforeEach(() => {
  mock.restoreAll()
  mock.method(console, "error", () => {})
  mock.method(console, "warn", () => {})
  fake = install()
})

const lastAlert = () => fake.alerts.at(-1)?.message
const FRAME = { x: 0, y: 0, w: 1200, h: 800 }

describe("application.autohide", () => {
  it("hides listed apps when they lose focus, until switched off", async () => {
    const { triggers } = startModule("application.autohide")
    const calendar = fake.addApp({ name: "Calendar" })
    await fake.emit("application.didDeactivate", calendar)
    await fake.emit("application.didDeactivate", fake.addApp({ name: "Mail" }))
    await fake.emit("application.didDeactivate", null)
    assert.equal(fake.named("hide Calendar").length, 1)
    assert.equal(fake.named("hide Mail").length, 0)

    triggers["Autohide Toggle"]()
    await fake.emit("application.didDeactivate", calendar)
    assert.equal(fake.named("hide Calendar").length, 1)
    assert.equal(fake.settings.autohide, false)
  })

  it("stays off after a restart", async () => {
    fake.settings.autohide = false
    startModule("application.autohide")
    await fake.emit("application.didDeactivate", fake.addApp({ name: "Calendar" }))
    assert.equal(fake.named("hide Calendar").length, 0)
  })
})

describe("application.screens", () => {
  beforeEach(() => {
    fake.addScreen({ name: "Main", frame: FRAME })
    fake.addScreen({ name: "Built-in Retina Display", frame: FRAME })
  })

  it("waits for a launching app's window, then places it", async () => {
    startModule("application.screens")
    const spotify = fake.addApp({ name: "Spotify" })
    const placed = fake.emit("application.didLaunch", spotify)
    assert.equal(fake.named("moveToScreen").length, 0)
    spotify.mainWindow = fake.createWindow({ frame: FRAME })
    await fake.runTimers()
    await placed
    assert.deepEqual(fake.named("moveToScreen"), [["Built-in Retina Display", { duration: 0 }]])
    assert.equal(fake.named("maximize").length, 1)
  })

  it("ignores apps that are not listed", async () => {
    startModule("application.screens")
    await fake.emit("application.didLaunch", fake.addApp({ name: "Mail" }))
    assert.equal(fake.timers.length, 0)
  })

  it("places every running app when the screens change, skipping the rest", async () => {
    startModule("application.screens")
    fake.addApp({ name: "Code", mainWindow: fake.createWindow({ frame: FRAME }) })
    fake.addApp({ name: "Slack" })
    await fake.emit("screen.change")
    assert.deepEqual(fake.named("moveToScreen"), [["Main", { duration: 0 }]])
  })
})

describe("application.toggle", () => {
  const ITERM = "com.googlecode.iterm2"
  const toggle = () => load("modules/application/toggle").triggers["Terminal Toggle"]()

  it("launches, brings forward or hides the terminal", () => {
    toggle()
    assert.deepEqual(fake.named("launchOrFocus"), [[ITERM]])
    const iterm = fake.addApp({ name: "iTerm2", bundleID: ITERM })
    fake.frontmostApp = fake.addApp({ name: "Mail" })
    toggle()
    assert.equal(fake.named("activate iTerm2").length, 1)
    fake.frontmostApp = iterm
    toggle()
    assert.equal(fake.named("hide iTerm2").length, 1)
    iterm.isHidden = true
    toggle()
    assert.equal(fake.named("launchOrFocus").length, 2)
  })

  describe("with Ghostty's quick terminal", () => {
    beforeEach(() => { load("modules/application/toggle").config.terminal = "ghostty-quick-terminal" })

    it("toggles it", async () => {
      fake.scripts = () => ({ success: true, result: true })
      await toggle()
      assert.equal(fake.named("applescript").length, 1)
      assert.equal(fake.named("launchOrFocus").length, 0)
    })

    it("opens Ghostty first when it has no terminal", async () => {
      let hasTerminal = false
      fake.scripts = () => ({ success: true, result: hasTerminal })
      const toggled = toggle()
      await new Promise(setImmediate)
      assert.deepEqual(fake.named("launchOrFocus"), [["com.mitchellh.ghostty"]])
      await fake.runTimers()
      hasTerminal = true
      await fake.runTimers()
      await toggled
      assert.equal(fake.named("applescript").length, 3)
    })

    it("gives up after about five seconds", async () => {
      fake.scripts = () => ({ success: false, result: null })
      const toggled = toggle()
      await new Promise(setImmediate)
      for (let attempt = 0; attempt < 25; attempt += 1) await fake.runTimers()
      await toggled
      assert.equal(fake.timers.length, 0)
      assert.equal(console.warn.mock.callCount(), 1)
    })
  })
})

describe("audio.airpods", () => {
  let macbook
  let desk
  let airpods
  beforeEach(() => {
    macbook = fake.createAudioDevice({ uid: "macbook" })
    desk = fake.createAudioDevice({ uid: "desk", transportType: "usb" })
    airpods = fake.createAudioDevice({ uid: "airpods", transportType: "bluetooth" })
    fake.audio = { input: desk, output: null, inputs: [macbook, desk, airpods] }
  })

  it("puts the microphone back when connecting AirPods takes it", async () => {
    startModule("audio.airpods")
    await fake.emit("audiodevice.dev+")
    fake.audio.input = airpods
    await fake.emit("audiodevice.dIn")
    assert.equal(fake.named("setDefaultInputDevice desk").length, 1)
  })

  it("uses another microphone when the last one has gone", async () => {
    startModule("audio.airpods")
    fake.audio.inputs = [macbook, airpods]
    await fake.emit("audiodevice.dev-")
    fake.audio.input = airpods
    await fake.emit("audiodevice.dIn")
    assert.equal(fake.named("setDefaultInputDevice macbook").length, 1)
  })

  it("leaves a deliberate switch alone", async () => {
    startModule("audio.airpods")
    fake.audio.input = airpods
    await fake.emit("audiodevice.dIn")
    assert.equal(fake.calls.length, 0)
  })
})

describe("audio.headphones", () => {
  it("mutes when the jack changes", async () => {
    fake.audio.output = fake.createAudioDevice({ uid: "speakers" })
    startModule("audio.headphones")
    await fake.emit("device.jack", false)
    assert.equal(fake.audio.output.volume, 0)
  })

  it("starts without an output device", () => {
    assert.doesNotThrow(() => startModule("audio.headphones"))
  })
})

describe("audio.music", () => {
  const showTrack = () => startModule("audio.music").triggers["Spotify What Track"]()

  it("shows the track", async () => {
    fake.scripts = () => ({ success: true, result: ["Song", "Album", "Artist"] })
    await showTrack()
    assert.equal(lastAlert(), "Song\nAlbum\nArtist")
  })

  it("says so when nothing is playing or the script fails", async () => {
    fake.scripts = () => ({ success: true, result: [] })
    await showTrack()
    assert.equal(lastAlert(), "Spotify is not playing")
    fake.scripts = () => ({ success: false, result: null })
    await showTrack()
    assert.equal(lastAlert(), "Spotify is not playing")
  })
})

describe("input.jiggler", () => {
  it("declares activity only while the mouse is still", () => {
    const { triggers } = startModule("input.jiggler")
    fake.tick(120)
    assert.equal(fake.named("declareActivity").length, 1)
    fake.mouse.x += 50
    fake.tick(120)
    assert.equal(fake.named("declareActivity").length, 1)
    fake.tick(120)
    assert.equal(fake.named("declareActivity").length, 2)
    triggers["Jiggler Toggle"]()
    fake.tick(120)
    assert.equal(fake.named("declareActivity").length, 2)
    assert.equal(fake.settings.jiggler, false)
  })
})

describe("keyboard.shortcuts", () => {
  const mods = ["ctrl", "alt", "cmd"]
  const shortcuts = [
    { name: "System Sleep", mods, key: "s" },
    { name: "Window Push Left", mods, key: "left" },
    { name: "My Own Shortcut", mods, key: "y" },
  ]
  let toggle
  beforeEach(() => {
    fake.addScreen({ name: "Main", frame: { x: 0, y: 25, w: 1512, h: 920 } })
    toggle = startModule("keyboard.shortcuts", { modules: {}, shortcuts }).triggers["Keyboard Help"]
  })

  const texts = () => fake.canvases[0].elements.map(({ text }) => text).filter(Boolean)

  it("lists bound shortcuts in groups, with unknown ones under Other", () => {
    toggle()
    // Keys are drawn from the right, one keycap each
    assert.deepEqual(texts().slice(3), [
      "Push window", "←", "⌘", "⌥", "⌃", "Window Push Left",
      "System", "S", "⌘", "⌥", "⌃", "System Sleep",
      "Other", "Y", "⌘", "⌥", "⌃", "My Own Shortcut",
    ])
  })

  it("keeps the keys of a shortcut apart, and clear of its name", () => {
    toggle()
    const { elements } = fake.canvases[0]
    const right = ({ frame }) => frame.x + frame.w
    const named = text => elements.find(element => element.text === text)
    const [arrow, cmd, alt, ctrl, name] = ["←", "⌘", "⌥", "⌃", "Window Push Left"].map(named)
    for (const [left, next] of [[name, ctrl], [ctrl, alt], [alt, cmd], [cmd, arrow]]) assert.ok(right(left) <= next.frame.x)
  })

  it("closes with the same keys, Escape or a click, and gives Escape back", () => {
    const closers = [toggle, () => fake.press("escape"), () => fake.canvases.at(-1).click()]
    for (const close of closers) {
      toggle()
      assert.equal(fake.canvases.at(-1).isDestroyed, false)
      close()
      assert.equal(fake.canvases.at(-1).isDestroyed, true)
      assert.equal(fake.hotkeys.find(({ combo }) => combo === "escape").isEnabled, false)
    }
    assert.equal(fake.hotkeys.length, 1)
  })

  for (const frame of [{ x: 0, y: 25, w: 1512, h: 920 }, { x: 0, y: 0, w: 1024, h: 600 }, { x: 0, y: 0, w: 2560, h: 1415 }]) {
    it(`keeps every shipped shortcut inside the panel on a ${frame.w} by ${frame.h} screen`, () => {
      fake = install()
      fake.addScreen({ name: "Main", frame })
      load("lib/boot")()
      fake.press("ctrl+alt+cmd+/")
      const panel = fake.canvases.at(-1)
      assert.ok(panel.frame.x >= frame.x && panel.frame.x + panel.frame.w <= frame.x + frame.w)
      assert.ok(panel.frame.y >= frame.y && panel.frame.y + panel.frame.h <= frame.y + frame.h)
      for (const element of panel.elements) {
        assert.ok(element.frame.x + element.frame.w <= panel.frame.w + 0.01, element.text)
        assert.ok(element.frame.y + element.frame.h <= panel.frame.h + 0.01, element.text)
      }
      const shown = panel.elements.map(({ text }) => text)
      assert.deepEqual(Object.keys(load("bindings").shortcuts).filter(name => !shown.includes(name)), [])
      assert.equal(shown.includes("Other"), false)
    })
  }
})

describe("misc.anycomplete", () => {
  let chooser
  let editor
  beforeEach(() => {
    editor = fake.addApp({ name: "Editor" })
    fake.frontmostApp = editor
    fake.httpGet = async () => ({ status: 200, body: JSON.stringify(["cat", ["cats", "cat food"]]) })
    startModule("misc.anycomplete").triggers.Anycomplete()
    chooser = fake.choosers[0]
  })

  const search = query => {
    chooser.query = query
    return chooser.onQueryChange(query)
  }

  it("is no wider than its limit", () => {
    fake.addScreen({ name: "Big", frame: { x: 0, y: 0, w: 2560, h: 1440 } })
    startModule("misc.anycomplete").triggers.Anycomplete()
    assert.equal(fake.choosers.at(-1).width, 0.25)
  })

  it("offers suggestions and types the chosen one into the previous app", async () => {
    await search("cat")
    assert.deepEqual(chooser.choices(), [{ text: "cats" }, { text: "cat food" }])
    const typed = chooser.onSelect({ text: "cats" })
    await fake.runTimers()
    await typed
    assert.equal(fake.named("activate Editor").length, 1)
    assert.deepEqual(fake.named("type"), [["cats"]])
  })

  it("types nothing when dismissed", async () => {
    await chooser.onSelect(null)
    assert.equal(fake.named("type").length, 0)
  })

  it("ignores a reply to an older query", async () => {
    let replyToOld
    fake.httpGet = () => new Promise(resolve => { replyToOld = resolve })
    const old = search("c")
    chooser.query = "cat"
    replyToOld({ body: JSON.stringify(["c", ["old"]]) })
    await old
    assert.deepEqual(chooser.choices(), [])
  })

  it("survives a failed or unreadable reply", async () => {
    fake.httpGet = async () => { throw new Error("offline") }
    await search("cat")
    fake.httpGet = async () => ({ body: "<html>" })
    await search("cat")
    assert.deepEqual(chooser.choices(), [])
  })

  it("encodes the query and skips an empty one", async () => {
    const urls = []
    fake.httpGet = async url => { urls.push(url); return { body: '["", []]' } }
    await search("a&b c")
    await search("")
    assert.equal(urls.length, 1)
    assert.ok(urls[0].endsWith("&q=a%26b%20c"))
  })
})

describe("misc.triggers", () => {
  it("types the clipboard, if it holds text", () => {
    const { triggers } = startModule("misc.triggers")
    triggers["Defeat Paste Blocking"]()
    fake.pasteboard.text = "hello"
    triggers["Defeat Paste Blocking"]()
    assert.deepEqual(fake.named("type"), [["hello"]])
  })

  it("opens the macOS emoji picker once the shortcut's keys are up", async () => {
    const { triggers } = startModule("misc.triggers")
    fake.modifiers = ["ctrl", "alt", "cmd"]
    const opened = triggers["Emoji Picker"]()
    await fake.runTimers()
    assert.equal(fake.named("keyStroke").length, 0)
    fake.modifiers = []
    await fake.runTimers()
    await opened
    assert.deepEqual(fake.named("keyStroke"), [[["ctrl", "cmd"], "space"]])
  })

  it("asks for permission instead of typing nothing", () => {
    const { triggers } = startModule("misc.triggers")
    fake.isTypingAllowed = false
    fake.pasteboard.text = "hello"
    triggers["Defeat Paste Blocking"]()
    assert.equal(fake.named("type").length, 0)
    assert.equal(fake.named("requestEventPosting").length, 1)
    assert.equal(lastAlert(), "Allow Hammerspoon to send keystrokes, then restart it")
  })

  it("opens the console and docs, and reloads", () => {
    const { triggers } = startModule("misc.triggers")
    triggers["Hammerspoon Console"]()
    triggers["Hammerspoon Docs"]()
    triggers["Hammerspoon Reload"]()
    assert.deepEqual(fake.calls.map(([name]) => name), ["openConsole", "docs.show", "reload"])
  })
})

describe("misc.url", () => {
  const SAFARI = "com.apple.Safari"
  const CHROME = "com.google.Chrome"
  const open = url => fake.hs.urlevent.httpCallback("https", "example.com", {}, url, 1)

  it("opens links in the browser used last", async () => {
    startModule("misc.url")
    open("https://example.com/1")
    await fake.emit("application.didActivate", fake.addApp({ name: "Safari", bundleID: SAFARI }))
    await fake.emit("application.didActivate", fake.addApp({ name: "Mail" }))
    open("https://example.com/2")
    assert.deepEqual(fake.named("openURL"), [["https://example.com/1", CHROME], ["https://example.com/2", SAFARI]])
  })

  it("falls back to Safari rather than losing a link", () => {
    fake.unopenableBrowsers = [CHROME]
    startModule("misc.url")
    open("https://example.com")
    assert.deepEqual(fake.named("openURL").at(-1), ["https://example.com", SAFARI])
  })

  it("asks to be the default browser only when it is not already", () => {
    startModule("misc.url")
    assert.deepEqual(fake.named("setDefaultHandler").map(([scheme]) => scheme), ["http", "https"])
    fake = install()
    fake.urlHandlers = { http: "net.tenshu.hammerspoon-2", https: "net.tenshu.hammerspoon-2" }
    startModule("misc.url")
    assert.equal(fake.named("setDefaultHandler").length, 0)
  })
})

describe("misc.scratchpad", () => {
  const FILE = "/home/scratchpad.md"
  let toggle
  let chooser
  let menu
  beforeEach(() => {
    toggle = startModule("misc.scratchpad").triggers["Scratchpad Toggle"]
    chooser = fake.choosers[0]
    menu = fake.menubars.scratchpad.menu
  })

  it("appends what was typed", () => {
    fake.files[FILE] = "one\n"
    toggle()
    chooser.onQueryChange("two")
    chooser.onSelect({ command: "append" })
    assert.equal(fake.files[FILE], "one\ntwo\n")
    chooser.onSelect({ command: "append" })
    assert.equal(fake.files[FILE], "one\ntwo\n")
  })

  it("does nothing but return focus when dismissed", () => {
    fake.frontmostApp = fake.addApp({ name: "Editor" })
    toggle()
    chooser.onQueryChange("two")
    chooser.onSelect(null)
    assert.equal(FILE in fake.files, false)
    assert.equal(fake.named("activate Editor").length, 1)
  })

  it("is no wider than its limit", () => {
    fake.addScreen({ name: "Big", frame: { x: 0, y: 0, w: 2560, h: 1440 } })
    toggle()
    assert.equal(chooser.width, 0.25)
  })

  it("opens and closes with the same shortcut", () => {
    toggle()
    assert.equal(chooser.isVisible, true)
    toggle()
    assert.equal(chooser.isVisible, false)
  })

  it("copies a clicked line and removes a Ctrl-clicked one", () => {
    fake.files[FILE] = "one\n\ntwo\n"
    const [one] = menu([])
    one.fn()
    assert.deepEqual(fake.named("copy"), [["one"]])
    fake.modifiers = ["ctrl"]
    one.fn()
    assert.equal(fake.files[FILE], "\ntwo\n")
  })

  it("creates the file before editing it", () => {
    menu(["shift"])
    assert.equal(fake.files[FILE], "")
    assert.deepEqual(fake.named("task"), [["/usr/bin/open", ["-t", FILE]]])
  })
})

describe("system.caffeine", () => {
  it("keeps the display awake, remembers it and shows it", () => {
    const { triggers } = startModule("system.caffeine")
    assert.equal(fake.preventedSleep.has("display"), false)
    triggers["Caffeine Toggle"]()
    assert.equal(fake.preventedSleep.has("display"), true)
    assert.equal(fake.settings.caffeine, true)
    assert.equal(fake.menubars.caffeine.icon.file, "assets/icons/caffeine/on.pdf")
    fake.menubars.caffeine.click()
    assert.equal(fake.preventedSleep.has("display"), false)
  })

  it("comes back on after a restart", () => {
    fake.settings.caffeine = true
    startModule("system.caffeine")
    assert.equal(fake.preventedSleep.has("display"), true)
  })
})

describe("system.clipboard", () => {
  const copy = async (text, types = ["public.utf8-plain-text"]) => {
    fake.pasteboard = { text, types }
    await fake.emit("pasteboard.change", 1)
  }
  const titles = (held = []) => fake.menubars.clipboard.menu(held).map(({ title }) => title)

  it("lists the newest copy first, without repeats", async () => {
    startModule("system.clipboard")
    assert.deepEqual(titles(), ["None", "-", "Clear All"])
    await copy("one")
    await copy("two")
    await copy("one")
    assert.deepEqual(titles(), ["one", "two", "-", "Clear All"])
    assert.deepEqual(fake.settings.clipboard, ["one", "two"])
  })

  for (const type of [
    "org.nspasteboard.ConcealedType", "org.nspasteboard.TransientType", "org.nspasteboard.AutoGeneratedType",
    "com.agilebits.onepassword", "de.petermaurer.TransientPasteboardType", "com.typeit4me.clipping",
    "Pasteboard generator type",
  ]) {
    it("never records a copy marked " + type, async () => {
      startModule("system.clipboard")
      await copy("hunter2", ["public.utf8-plain-text", type])
      assert.deepEqual(titles(), ["None", "-", "Clear All"])
      assert.equal(fake.settings.clipboard, undefined)
    })
  }

  it("ignores copies with no text", async () => {
    startModule("system.clipboard")
    await copy(null, ["public.png"])
    assert.equal(fake.settings.clipboard, undefined)
  })

  it("keeps 30 entries and shortens long ones", async () => {
    startModule("system.clipboard")
    for (let index = 0; index < 35; index += 1) await copy("x".repeat(50) + index)
    assert.equal(fake.settings.clipboard.length, 30)
    assert.equal(titles()[0], "x".repeat(40) + "…")
  })

  it("copies an entry in full, or types it with Alt", async () => {
    fake.settings.clipboard = ["y".repeat(50)]
    startModule("system.clipboard")
    fake.menubars.clipboard.menu([])[0].fn()
    fake.menubars.clipboard.menu(["alt"])[0].fn()
    assert.deepEqual(fake.named("copy"), [["y".repeat(50)]])
    assert.deepEqual(fake.named("type"), [["y".repeat(50)]])
  })

  it("clears everything", () => {
    fake.settings.clipboard = ["one"]
    startModule("system.clipboard")
    fake.menubars.clipboard.menu([]).at(-1).fn()
    assert.deepEqual(fake.settings.clipboard, [])
    assert.equal(fake.named("clearPasteboard").length, 1)
  })
})

describe("system.controls", () => {
  it("sleeps, locks and starts the screensaver", () => {
    const { triggers } = startModule("system.controls")
    triggers["System Lock"]()
    triggers["System Sleep"]()
    triggers["System Screensaver"]()
    assert.deepEqual(fake.calls.map(([name]) => name), ["lockScreen", "systemSleep", "startScreensaver"])
  })
})

describe("system.misc", () => {
  it("shows the date and time", () => {
    mock.timers.enable({ apis: ["Date"], now: new Date(2026, 11, 30, 9, 5) })
    startModule("system.misc").triggers["Show Date And Time"]()
    mock.timers.reset()
    assert.equal(lastAlert(), "It's 09:05 on 30 December 2026")
  })
})

describe("system.wifi", () => {
  it("notifies only when the network changes", async () => {
    fake.wifi.network = "Home"
    startModule("system.wifi")
    await fake.emit("wifi.ssidChange", {})
    fake.wifi.network = null
    await fake.emit("wifi.ssidChange", {})
    fake.wifi.network = "Office"
    await fake.emit("wifi.ssidChange", {})
    assert.deepEqual(fake.named("notify").map(([{ subtitle, body }]) => [subtitle, body]),
      [["Disconnected", ""], ["Network:", "Office"]])
  })

  it("switches Wi-Fi, and says when it cannot", () => {
    const { triggers } = startModule("system.wifi")
    triggers["WiFi Toggle"]()
    assert.deepEqual(fake.named("setWifiPower"), [[false]])
    assert.equal(lastAlert(), "Wi-Fi: Off")
    fake.wifi = { network: null, power: false, canSwitch: false }
    triggers["WiFi Toggle"]()
    assert.equal(lastAlert(), "Could not switch Wi-Fi on")
  })
})

describe("system.menubar-manager", () => {
  let modules
  beforeEach(() => {
    fake.addScreen({ name: "Built-in Retina Display", frame: FRAME })
    modules = {
      "system.caffeine": startModule("system.caffeine"),
      "system.childlock": startModule("system.childlock"),
    }
  })

  const shown = () => Object.entries(fake.menubars).filter(([, item]) => item.isShown).map(([name]) => name)

  it("folds the items into one on the laptop alone, and unfolds them with a second screen", async () => {
    startModule("system.menubar-manager", { modules })
    assert.deepEqual(shown(), ["menubar-manager"])
    fake.addScreen({ name: "DELL", frame: FRAME })
    await fake.emit("screen.change")
    await fake.runTimers()
    assert.deepEqual(shown(), ["caffeine", "childlock"])
  })

  it("stays unfolded with the lid closed on an external screen", () => {
    fake.screens = []
    fake.addScreen({ name: "DELL", frame: FRAME })
    startModule("system.menubar-manager", { modules })
    assert.deepEqual(shown(), ["caffeine", "childlock"])
  })

  it("toggles the modules from its menu", () => {
    startModule("system.menubar-manager", { modules })
    const menu = fake.menubars["menubar-manager"].menu
    assert.deepEqual(menu().slice(0, 2).map(({ title, checked }) => [title, checked]), [["Caffeine", false], ["Child Lock", false]])
    menu()[0].fn()
    assert.equal(menu()[0].checked, true)
    assert.equal(fake.menubars["menubar-manager"].icon.file, "assets/icons/caffeine/on.pdf")
  })

  it("lists only the modules that loaded", () => {
    startModule("system.menubar-manager", { modules: { "system.childlock": modules["system.childlock"] } })
    assert.equal(fake.menubars["menubar-manager"].menu()[0].title, "Child Lock")
  })
})
