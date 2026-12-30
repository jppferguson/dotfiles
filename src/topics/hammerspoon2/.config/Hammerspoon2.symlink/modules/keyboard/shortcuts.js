// A panel listing every shortcut, in groups. Press the help keys again, press
// Escape or click the panel to close it. The built-in hs.hotkey.showHotkeys()
// shows the keys but not what each one does
const { formatCombo } = require("../../lib/shortcuts.js")

const FADE_SECONDS = 0.15
const SCREEN_SHARE = 0.92

// Sizes in points, before scaling to fit the screen
const PADDING = 36
const COLUMN_WIDTH = 330
const COLUMN_GAP = 48
const KEYS_WIDTH = 120
const TITLE_HEIGHT = 58
const HEADING_HEIGHT = 34
const ROW_HEIGHT = 30
const GROUP_GAP = 20

const white = alpha => ({ red: 1, green: 1, blue: 1, alpha })
const BACKGROUND = { red: 0.09, green: 0.09, blue: 0.11, alpha: 0.96 }
const ACCENT = { red: 0.45, green: 0.75, blue: 1, alpha: 1 }

const config = {
  // How much larger than its normal size the panel may grow on a big screen
  maxScale: 1.3,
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
      ["Hammerspoon", ["Keyboard Help", "Hammerspoon Reload", "Hammerspoon Console", "Hammerspoon Docs"]],
    ],
    [
      ["Text", ["Anycomplete", "Emoji Picker", "Scratchpad Toggle", "Defeat Paste Blocking"]],
      ["System", [
        "Caffeine Toggle", "Child Lock Activate", "Child Lock Toggle", "System Screensaver", "System Sleep",
        "Show Date And Time", "WiFi Toggle",
      ]],
    ],
  ],
}

let context = { shortcuts: [] }
let panel = null
let escapeKey = null

// The groups to draw, holding only shortcuts that are bound
const groupShortcuts = shortcuts => {
  const byName = new Map(shortcuts.map(shortcut => [shortcut.name, shortcut]))
  const columns = config.columns.map(groups => groups.map(([title, names]) => ({
    title,
    shortcuts: names.filter(name => byName.has(name)).map(name => byName.get(name)),
  })))
  const grouped = new Set(config.columns.flat().flatMap(([, names]) => names))
  const others = shortcuts.filter(({ name }) => !grouped.has(name))
  columns.at(-1).push({ title: "Other", shortcuts: others })
  return columns.map(groups => groups.filter(group => group.shortcuts.length > 0)).filter(groups => groups.length > 0)
}

const columnHeight = groups => groups.reduce(
  (height, group) => height + HEADING_HEIGHT + group.shortcuts.length * ROW_HEIGHT, (groups.length - 1) * GROUP_GAP)

const buildPanel = (columns, screenFrame) => {
  const width = PADDING * 2 + columns.length * COLUMN_WIDTH + (columns.length - 1) * COLUMN_GAP
  const height = PADDING * 2 + TITLE_HEIGHT + Math.max(...columns.map(columnHeight))
  const scale = Math.min(
    config.maxScale, screenFrame.w * SCREEN_SHARE / width, screenFrame.h * SCREEN_SHARE / height)

  const text = (content, x, y, w, size, style) => ({
    type: "text", text: content, textSize: size * scale, textLineBreak: "truncateTail", ...style,
    frame: { x: x * scale, y: y * scale, w: w * scale, h: size * 1.5 * scale },
  })

  const elements = [
    {
      type: "rectangle", action: "fill", fillColor: BACKGROUND,
      roundedRectRadii: { xRadius: 16 * scale, yRadius: 16 * scale },
      frame: { x: 0, y: 0, w: width * scale, h: height * scale },
    },
    text("Keyboard shortcuts", PADDING, PADDING - 6, 400, 24, { textColor: white(1), textWeight: "bold" }),
    text("Esc to close", width - PADDING - 200, PADDING, 200, 14, { textColor: white(0.5), textAlignment: "right" }),
  ]

  columns.forEach((groups, index) => {
    const x = PADDING + index * (COLUMN_WIDTH + COLUMN_GAP)
    let y = PADDING + TITLE_HEIGHT
    for (const group of groups) {
      elements.push(text(group.title, x, y, COLUMN_WIDTH, 15, { textColor: ACCENT, textWeight: "semibold" }))
      y += HEADING_HEIGHT
      for (const { name, mods, key } of group.shortcuts) {
        elements.push(
          text(name, x, y, COLUMN_WIDTH - KEYS_WIDTH, 17, { textColor: white(0.9) }),
          text(formatCombo(mods, key), x + COLUMN_WIDTH - KEYS_WIDTH, y, KEYS_WIDTH, 17,
            { textColor: white(1), textWeight: "medium", textAlignment: "right" }),
        )
        y += ROW_HEIGHT
      }
      y += GROUP_GAP
    }
  })

  const frame = {
    x: screenFrame.x + (screenFrame.w - width * scale) / 2,
    y: screenFrame.y + (screenFrame.h - height * scale) / 2,
    w: width * scale,
    h: height * scale,
  }
  return { frame, elements }
}

const show = () => {
  const { frame, elements } = buildPanel(groupShortcuts(context.shortcuts), hs.screen.primary().frame)
  panel = hs.canvas.create(frame)
    .appendElements(elements)
    .level("floating")
    .canvasMouseEvents(true, false, false, false)
    .mouseCallback(hide)
    .show(FADE_SECONDS)
  // Escape belongs to other apps again as soon as the panel closes
  if (escapeKey) escapeKey.enable()
  else escapeKey = hs.hotkey.bind([], "escape", hide, null)
}

const hide = () => {
  escapeKey?.disable()
  panel?.destroy(FADE_SECONDS)
  panel = null
}

const start = bootContext => { context = bootContext }

const triggers = { "Keyboard Help": () => (panel ? hide() : show()) }

module.exports = { config, triggers, start }
