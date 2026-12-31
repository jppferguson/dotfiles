// A panel listing every shortcut, in groups. The built-in
// hs.hotkey.showHotkeys() shows the keys but not what each one does
const { hidePanel, isOpen, showPanel } = require("../../lib/panel.js")
const { keyLabels } = require("../../lib/shortcuts.js")

const PANEL = "help"

const config = {
  // How much larger than its normal size the panel may grow on a big screen
  maxScale: 1.3,
  // textFont takes the PostScript name of any installed font. The keys use the
  // system font, which has the symbols for the modifiers
  fonts: {
    title: { textFont: "AvenirNext-Bold" },
    heading: { textFont: "AvenirNext-DemiBold" },
    label: { textFont: "AvenirNext-Medium" },
    key: { textWeight: "medium", textDesign: "rounded" },
  },
  // Shortcuts not named here are listed under Other
  columns: [
    [
      ["Windows", ["Window Toggle Maximise", "Window Toggle Center", "Window Toggle Fullscreen", "Window Next Screen"]],
      ["Window halves", ["Window Half Left", "Window Half Right", "Window Half Top", "Window Half Bottom"]],
      ["Push window", ["Window Push Left", "Window Push Right", "Window Push Up", "Window Push Down"]],
    ],
    [
      ["Resize window", ["Window Resize Wider", "Window Resize Thinner", "Window Resize Taller", "Window Resize Shorter"]],
      ["Apps", ["Terminal Toggle", "Autohide Toggle", "Reset App Locations", "Jiggler Toggle", "Spotify What Track"]],
      ["Hammerspoon", ["Keyboard Help", "Current App Shortcuts", "Hammerspoon Reload", "Hammerspoon Console", "Hammerspoon Docs"]],
    ],
    [
      ["Text", [
        "Anycomplete", "Emoji Picker", "Scratchpad Toggle", "Defeat Paste Blocking", "Copy File Path", "Copy Screen Text",
      ]],
      ["System", [
        "Caffeine Toggle", "Child Lock Activate", "Child Lock Toggle", "System Screensaver", "System Sleep",
        "Show Date And Time", "Microphone Mute Toggle", "Find Mouse Pointer", "WiFi Toggle",
      ]],
    ],
  ],
}

let context = { shortcuts: [] }

// The groups to draw, holding only shortcuts that are bound
const groupShortcuts = shortcuts => {
  const rows = new Map(shortcuts.map(({ name, mods, key }) => [name, { name, labels: keyLabels(mods, key) }]))
  const columns = config.columns.map(groups => groups.map(([title, names]) => ({
    title,
    rows: names.filter(name => rows.has(name)).map(name => rows.get(name)),
  })))
  const grouped = new Set(config.columns.flat().flatMap(([, names]) => names))
  const others = [...rows.values()].filter(({ name }) => !grouped.has(name))
  columns.at(-1).push({ title: "Other", rows: others })
  return columns.map(groups => groups.filter(group => group.rows.length > 0)).filter(groups => groups.length > 0)
}

const show = () => showPanel(PANEL, {
  title: "Keyboard shortcuts", columns: groupShortcuts(context.shortcuts), fonts: config.fonts,
}, hs.screen.primary().frame, config.maxScale)

const start = bootContext => { context = bootContext }

const triggers = { "Keyboard Help": () => (isOpen(PANEL) ? hidePanel() : show()) }

module.exports = { config, triggers, start }
