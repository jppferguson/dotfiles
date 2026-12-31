// A panel listing every shortcut, in groups. Press the help keys again, press
// Escape or click the panel to close it. The built-in hs.hotkey.showHotkeys()
// shows the keys but not what each one does
const { keyLabels } = require("../../lib/shortcuts.js")

const FADE_SECONDS = 0.15
const SCREEN_SHARE = 0.92

// Sizes in points, before scaling to fit the screen
const PADDING = 36
const COLUMN_WIDTH = 350
const COLUMN_GAP = 56
const TITLE_HEIGHT = 64
const HEADING_HEIGHT = 36
const ROW_HEIGHT = 35
const GROUP_GAP = 22
const KEY_SIZE = 27
const KEY_GAP = 4
const KEY_DEPTH = 2.5
const KEY_TEXT_PADDING = 8

const white = alpha => ({ red: 1, green: 1, blue: 1, alpha })
const grey = level => ({ red: level, green: level, blue: level + 0.02, alpha: 1 })
const BACKGROUND = { red: 0.09, green: 0.09, blue: 0.11, alpha: 0.97 }
const ACCENT = { red: 0.45, green: 0.75, blue: 1, alpha: 1 }

// The modifiers are nearly always the same, so the last key stands out instead
const MODIFIER_KEY = { top: grey(0.25), bottom: grey(0.2), side: grey(0.13), edge: white(0.1), text: white(0.65) }
const MAIN_KEY = { top: grey(0.97), bottom: grey(0.86), side: grey(0.58), edge: white(0.3), text: grey(0.12) }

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
      ["Hammerspoon", ["Keyboard Help", "Hammerspoon Reload", "Hammerspoon Console", "Hammerspoon Docs"]],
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

const layOut = (columns, screenFrame) => {
  const width = PADDING * 2 + columns.length * COLUMN_WIDTH + (columns.length - 1) * COLUMN_GAP
  const height = PADDING * 2 + TITLE_HEIGHT + Math.max(...columns.map(columnHeight))
  const scale = Math.min(
    config.maxScale, screenFrame.w * SCREEN_SHARE / width, screenFrame.h * SCREEN_SHARE / height)
  const frame = {
    x: screenFrame.x + (screenFrame.w - width * scale) / 2,
    y: screenFrame.y + (screenFrame.h - height * scale) / 2,
    w: width * scale,
    h: height * scale,
  }
  return { width, height, scale, frame }
}

const drawPanel = (canvas, columns, { width, height, scale }) => {
  const elements = []

  const box = (x, y, w, h, radius, style) => elements.push({
    type: "rectangle", action: "fill", ...style,
    roundedRectRadii: { xRadius: radius * scale, yRadius: radius * scale },
    frame: { x: x * scale, y: y * scale, w: w * scale, h: h * scale },
  })

  const measure = (content, size, font) => canvas.minimumTextSize({ textSize: size, ...font }, content)

  // Centred on middle, since fonts differ in how much space they leave above
  const text = (content, x, middle, w, size, font, style) => {
    const h = measure(content, size, font).h
    elements.push({
      type: "text", text: content, textSize: size * scale, textLineBreak: "truncateTail", ...font, ...style,
      frame: { x: x * scale, y: (middle - h / 2) * scale, w: w * scale, h: (h + 1) * scale },
    })
  }

  // Single keys are all one size, as on a keyboard, so that they line up
  const keyWidth = label =>
    (label.length > 1 ? measure(label, 12, config.fonts.key).w + KEY_TEXT_PADDING * 2 : KEY_SIZE)

  const keycap = (label, x, middle, { top, bottom, side, edge, text: textColor }) => {
    const w = keyWidth(label)
    const y = middle - KEY_SIZE / 2
    box(x, y + KEY_DEPTH, w, KEY_SIZE, 6, { fillColor: side })
    box(x, y, w, KEY_SIZE, 6, {
      action: "strokeAndFill", fillGradient: "linear", fillGradientColors: [top, bottom], fillGradientAngle: 90,
      strokeColor: edge, strokeWidth: scale,
    })
    text(label, x, middle, w, label.length > 1 ? 12 : 14, config.fonts.key, { textColor, textAlignment: "center" })
  }

  // Drawn from the right, so that the last keys line up. Returns the left edge
  const keycaps = (labels, right, middle) => labels.reduceRight((edge, label, index) => {
    const x = edge - keyWidth(label)
    keycap(label, x, middle, index === labels.length - 1 ? MAIN_KEY : MODIFIER_KEY)
    return x - KEY_GAP
  }, right)

  box(0, 0, width, height, 18, { fillColor: BACKGROUND })
  text("Keyboard shortcuts", PADDING, PADDING + 12, 500, 26, config.fonts.title, { textColor: white(1) })
  const escLeft = width - PADDING - 48 - keyWidth("Esc")
  keycap("Esc", escLeft, PADDING + 12, MODIFIER_KEY)
  text("Close", width - PADDING - 48, PADDING + 12, 48, 14, config.fonts.label,
    { textColor: white(0.55), textAlignment: "right" })

  columns.forEach((groups, index) => {
    const x = PADDING + index * (COLUMN_WIDTH + COLUMN_GAP)
    let y = PADDING + TITLE_HEIGHT
    for (const group of groups) {
      text(group.title, x, y + HEADING_HEIGHT / 2 - 4, COLUMN_WIDTH, 15, config.fonts.heading, { textColor: ACCENT })
      y += HEADING_HEIGHT
      for (const { name, mods, key } of group.shortcuts) {
        const middle = y + ROW_HEIGHT / 2
        const keysLeft = keycaps(keyLabels(mods, key), x + COLUMN_WIDTH, middle)
        text(name, x, middle, keysLeft - x, 16, config.fonts.label, { textColor: white(0.92) })
        y += ROW_HEIGHT
      }
      y += GROUP_GAP
    }
  })

  canvas.appendElements(elements)
}

const show = () => {
  const columns = groupShortcuts(context.shortcuts)
  const layout = layOut(columns, hs.screen.primary().frame)
  panel = hs.canvas.create(layout.frame)
  drawPanel(panel, columns, layout)
  panel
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
