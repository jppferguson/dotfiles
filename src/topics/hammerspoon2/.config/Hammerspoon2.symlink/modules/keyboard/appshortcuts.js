// A panel of the shortcuts in the front app's menus. Shortcuts an app does not
// put in a menu cannot be listed
const { showAlert } = require("../../lib/alert.js")
const { arrangeGroups, hidePanel, isOpen, showPanel } = require("../../lib/panel.js")
const { keyLabels } = require("../../lib/shortcuts.js")
const { config: helpConfig } = require("./shortcuts.js")

const PANEL = "app"
const APPLE_MENU = "Apple"

// Keys that do not type a character, by key code
const KEYS = {
  36: "↩", 48: "⇥", 49: "space", 51: "⌫", 53: "⎋", 71: "⌧", 76: "⌅", 115: "↖", 116: "⇞", 117: "⌦", 119: "↘", 121: "⇟",
  123: "←", 124: "→", 125: "↓", 126: "↑",
  122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6", 98: "F7", 100: "F8", 101: "F9", 109: "F10",
  103: "F11", 111: "F12", 105: "F13", 107: "F14", 113: "F15", 106: "F16", 64: "F17", 79: "F18", 80: "F19", 90: "F20",
}

// The same keys by character, for apps that give no key code. The function keys
// follow one another from F1
const CHARACTER_KEYS = {
  "\r": "↩", "\t": "⇥", " ": "space", "\b": "⌫", "\x7f": "⌫", "\x1b": "⎋",
  "\u{f700}": "↑", "\u{f701}": "↓", "\u{f702}": "←", "\u{f703}": "→",
  "\u{f728}": "⌦", "\u{f729}": "↖", "\u{f72b}": "↘", "\u{f72c}": "⇞", "\u{f72d}": "⇟",
}
const F1 = 0xf704
const F20 = 0xf717

const keyFromCharacter = character => {
  const code = character.charCodeAt(0)
  if (code >= F1 && code <= F20) return "F" + (code - F1 + 1)
  return CHARACTER_KEYS[character] ?? character.trim()
}

// Bits of AXMenuItemCmdModifiers. Command is there unless its bit says not
const MODIFIER_BITS = [["fn", 16], ["ctrl", 4], ["alt", 2], ["shift", 1]]
const NO_COMMAND = 8

const config = {
  // Smaller than this, the text is too small to read
  minScale: 0.65,
}

const modifiersFrom = bits => [
  ...MODIFIER_BITS.filter(([, bit]) => bits & bit).map(([name]) => name),
  ...(bits & NO_COMMAND ? [] : ["cmd"]),
]

const readShortcut = item => {
  const character = item.attributeValue("AXMenuItemCmdChar")
  const key = KEYS[item.attributeValue("AXMenuItemCmdVirtualKey")] ?? keyFromCharacter(character ?? "")
  if (!key) return null
  const modifiers = modifiersFrom(item.attributeValue("AXMenuItemCmdModifiers") ?? 0)
  return { name: item.attributeValue("AXTitle") ?? "", labels: keyLabels(modifiers, key) }
}

// Every shortcut in a menu and the menus inside it
const readMenu = element => element.children().flatMap(child => {
  const shortcut = child.attributeValue("AXRole") === "AXMenuItem" ? readShortcut(child) : null
  return [...(shortcut ? [shortcut] : []), ...readMenu(child)]
})

// The Apple menu is the same in every app, so leave it out
const readApp = app => (app.axElement()?.attributeValue("AXMenuBar")?.children() ?? [])
  .map(menu => ({ title: menu.attributeValue("AXTitle") ?? "", menu }))
  .filter(({ title }) => title !== APPLE_MENU)
  .map(({ title, menu }) => ({ title, rows: readMenu(menu) }))
  .filter(({ rows }) => rows.length > 0)

const show = () => {
  const app = hs.application.frontmost()
  const groups = app ? readApp(app) : []
  if (!groups.length) {
    showAlert("No menu shortcuts found" + (app ? " in " + app.name : ""))
    return
  }
  const { frame } = hs.screen.main() ?? hs.screen.primary()
  const { fonts, maxScale } = helpConfig
  const { columns, hidden } = arrangeGroups(groups, frame, { minScale: config.minScale, maxScale })
  const note = hidden ? hidden + " more did not fit" : null
  showPanel(PANEL, { title: app.name, note, columns, fonts }, frame, maxScale)
}

const triggers = { "Current App Shortcuts": () => (isOpen(PANEL) ? hidePanel() : show()) }

module.exports = { config, triggers }
