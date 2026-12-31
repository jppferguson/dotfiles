const { describe, it, beforeEach } = require("node:test")
const assert = require("node:assert/strict")
const { install, startModule } = require("./fake-hs.js")

const LAPTOP = { x: 0, y: 25, w: 1512, h: 920 }
// What macOS gives as the character of a key that types none
const ARROW = String.fromCharCode(0xf703)
const F12 = String.fromCharCode(0xf70f)

let fake
let toggle
beforeEach(() => {
  fake = install()
  fake.addScreen({ name: "Main", frame: LAPTOP })
  toggle = startModule("keyboard.appshortcuts").triggers["Current App Shortcuts"]
})

// An item is [title, character, modifiers, key code] or [title, items]. Values
// are as VS Code and Chrome reported them on macOS 27.4
const item = ([title, value, modifiers, keyCode]) => {
  if (Array.isArray(value)) {
    const submenu = fake.createElement({ AXRole: "AXMenu" }, value.map(item))
    return fake.createElement({ AXRole: "AXMenuItem", AXTitle: title }, [submenu])
  }
  return fake.createElement({
    AXRole: "AXMenuItem", AXTitle: title, AXMenuItemCmdChar: value,
    AXMenuItemCmdModifiers: modifiers, AXMenuItemCmdVirtualKey: keyCode,
  })
}
const openApp = (name, menus) => {
  const bar = Object.entries(menus).map(([title, items]) => fake.createElement(
    { AXRole: "AXMenuBarItem", AXTitle: title }, [fake.createElement({ AXRole: "AXMenu" }, items.map(item))]))
  fake.frontmostApp = fake.addApp({ name, menuBar: fake.createElement({ AXRole: "AXMenuBar" }, bar) })
}
const panel = () => fake.canvases.at(-1)
const texts = () => panel().elements.map(({ text }) => text).filter(Boolean)
// Without the title and the Close key
const body = () => texts().slice(texts().indexOf("Close") + 1)
const manyItems = count => Array.from({ length: count }, (_, index) => ["Item " + index, "K", 0])

describe("keyboard.appshortcuts", () => {
  it("lists the front app's shortcuts by menu, with submenus, leaving out the rest", () => {
    openApp("Code", {
      Apple: [["Lock Screen", "Q", 4]],
      File: [["Save", "S", 0], ["Save As…", "S", 1], ["Open Recent", [["More…", "R", 12], ["project", null, 0]]]],
      Help: [["About", null, 0]],
    })
    toggle()
    assert.equal(texts()[0], "Code")
    assert.deepEqual(body(), ["File", "S", "⌘", "Save", "S", "⌘", "⇧", "Save As…", "R", "⌃", "More…"])
  })

  it("names the keys that do not type a character", () => {
    openApp("Code", {
      Go: [
        ["Next", ARROW, 2, 124], ["Definition", F12, 8, 111], ["Clear", "\b", 1, 51], ["Expand", "\t", 8, 48],
        ["Left Half", null, 28, 123],
      ],
    })
    toggle()
    assert.deepEqual(body(), [
      "Go", "→", "⌘", "⌥", "Next", "F12", "Definition", "⌫", "⌘", "⇧", "Clear", "⇥", "Expand", "←", "⌃", "fn", "Left Half",
    ])
  })

  it("names them from the character when there is no key code", () => {
    openApp("Code", { Go: [["Next", ARROW, 0], ["Definition", F12, 8], ["Expand", "\t", 8], ["Play", " ", 8]] })
    toggle()
    assert.deepEqual(body(), ["Go", "→", "⌘", "Next", "F12", "Definition", "⇥", "Expand", "Space", "Play"])
  })

  it("has room to say what did not fit beside a single column", () => {
    fake.mainScreen = fake.addScreen({ name: "Narrow", frame: { x: 0, y: 0, w: 500, h: 600 } })
    openApp("Big", { Edit: manyItems(80) })
    toggle()
    assert.ok(panel().elements.find(({ text }) => text?.endsWith(" more did not fit")).frame.w > 80)
  })

  for (const frame of [LAPTOP, { x: 0, y: 0, w: 1024, h: 600 }, { x: -2560, y: 0, w: 2560, h: 1415 }]) {
    for (const count of [1, 60, 400]) {
      it(`stays on a ${frame.w} by ${frame.h} screen, and readable, with ${count} shortcuts`, () => {
        fake.mainScreen = fake.addScreen({ name: "Front", frame })
        const half = Math.floor(count / 2)
        openApp("Big", { Edit: manyItems(count - half), View: manyItems(half) })
        toggle()
        const { frame: at, elements } = panel()
        assert.ok(at.x >= frame.x && at.x + at.w <= frame.x + frame.w)
        assert.ok(at.y >= frame.y && at.y + at.h <= frame.y + frame.h)
        for (const element of elements) {
          assert.ok(element.frame.x + element.frame.w <= at.w + 0.01, element.text)
          assert.ok(element.frame.y + element.frame.h <= at.h + 0.01, element.text)
        }
        const items = elements.filter(({ text }) => text?.startsWith("Item "))
        assert.ok(items[0].textSize >= 16 * 0.65 - 0.01)
        const hidden = parseInt(texts().find(text => text.endsWith(" more did not fit")) ?? "0", 10)
        assert.equal(items.length + hidden, count)
        if (count === 1) assert.equal(hidden, 0)
        if (count === 400 && frame.w < 2000) assert.ok(hidden > 0)
      })
    }
  }

  it("goes wide rather than tall when there is room, keeping menus whole", () => {
    fake.mainScreen = fake.addScreen({ name: "Big", frame: { x: 0, y: 0, w: 2560, h: 1415 } })
    const menus = ["File", "Edit", "View", "Tab", "Help"]
    openApp("Browser", Object.fromEntries(menus.map(title => [title, manyItems(6)])))
    toggle()
    const headings = panel().elements.filter(({ text }) => menus.includes(text))
    assert.deepEqual(headings.map(({ text }) => text), menus)
    assert.equal(new Set(headings.map(({ frame }) => frame.y)).size, 1)
    assert.equal(new Set(headings.map(({ frame }) => frame.x)).size, 5)
  })

  it("does not shrink the text just to go wider", () => {
    openApp("Browser", { File: manyItems(6), Edit: manyItems(6), View: manyItems(6), Tab: manyItems(6) })
    toggle()
    assert.ok(panel().elements.find(({ text }) => text === "Item 0").textSize >= 16)
  })

  it("closes with its own keys, Escape or a click, and gives Escape back", () => {
    openApp("Code", { File: manyItems(3) })
    for (const close of [toggle, () => fake.press("escape"), () => panel().click()]) {
      toggle()
      assert.equal(panel().isDestroyed, false)
      close()
      assert.equal(panel().isDestroyed, true)
      assert.equal(fake.hotkeys.find(({ combo }) => combo === "escape").isEnabled, false)
    }
  })

  it("takes the place of the help panel, and the other way round", () => {
    const help = startModule("keyboard.shortcuts", {
      modules: {}, shortcuts: [{ name: "System Sleep", mods: ["cmd"], key: "s" }],
    }).triggers["Keyboard Help"]
    openApp("Code", { File: manyItems(3) })
    const visible = () => fake.canvases.filter(({ isDestroyed }) => !isDestroyed).length
    for (const press of [help, toggle, help]) {
      press()
      assert.equal(visible(), 1)
    }
    fake.press("escape")
    assert.equal(visible(), 0)
    assert.equal(fake.hotkeys.length, 1)
  })

  it("says so when there are no menus to read, or no app", () => {
    fake.frontmostApp = fake.addApp({ name: "Helper" })
    toggle()
    assert.equal(fake.alerts.at(-1).message, "No menu shortcuts found in Helper")
    fake.frontmostApp = null
    toggle()
    assert.equal(fake.alerts.at(-1).message, "No menu shortcuts found")
    assert.equal(fake.canvases.length, 0)
  })
})
