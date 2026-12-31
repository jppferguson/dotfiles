// A panel of keyboard shortcuts drawn as keycaps, one at a time. Press the keys
// that opened it again, press Escape or click it to close it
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
const CLOSE_WIDTH = 130
const NOTE_WIDTH = 130

const white = alpha => ({ red: 1, green: 1, blue: 1, alpha })
const grey = level => ({ red: level, green: level, blue: level + 0.02, alpha: 1 })
const BACKGROUND = { red: 0.09, green: 0.09, blue: 0.11, alpha: 0.97 }
const ACCENT = { red: 0.45, green: 0.75, blue: 1, alpha: 1 }

// The modifiers are nearly always the same, so the last key stands out instead
const MODIFIER_KEY = { top: grey(0.25), bottom: grey(0.2), side: grey(0.13), edge: white(0.1), text: white(0.65) }
const MAIN_KEY = { top: grey(0.97), bottom: grey(0.86), side: grey(0.58), edge: white(0.3), text: grey(0.12) }

let open = null
let escapeKey = null

const columnHeight = groups => groups.reduce(
  (height, group) => height + HEADING_HEIGHT + group.rows.length * ROW_HEIGHT, (groups.length - 1) * GROUP_GAP)

const panelWidth = columnCount => PADDING * 2 + columnCount * COLUMN_WIDTH + (columnCount - 1) * COLUMN_GAP

const layOut = (columns, screenFrame, maxScale) => {
  const width = panelWidth(columns.length)
  const height = PADDING * 2 + TITLE_HEIGHT + Math.max(...columns.map(columnHeight))
  const scale = Math.min(maxScale, screenFrame.w * SCREEN_SHARE / width, screenFrame.h * SCREEN_SHARE / height)
  const frame = {
    x: screenFrame.x + (screenFrame.w - width * scale) / 2,
    y: screenFrame.y + (screenFrame.h - height * scale) / 2,
    w: width * scale,
    h: height * scale,
  }
  return { width, height, scale, frame }
}

// Fill columns from the top. A group that does not fit goes in the next column,
// whole or, if split, as much of it as is left over. Rows with no room at all
// are counted rather than shown
const flow = (groups, columnCount, height, split) => {
  const columns = [[]]
  let hidden = 0
  for (const { title, rows } of groups) {
    let remaining = rows
    while (remaining.length) {
      const column = columns.at(-1)
      const used = column.length ? columnHeight(column) + GROUP_GAP : 0
      const fitting = Math.floor((height - used - HEADING_HEIGHT) / ROW_HEIGHT)
      if (fitting >= (split ? 1 : remaining.length)) {
        column.push({ title, rows: remaining.slice(0, fitting) })
        remaining = remaining.slice(fitting)
      } else if (column.length && columns.length < columnCount) {
        columns.push([])
      } else {
        hidden += remaining.length
        remaining = []
      }
    }
  }
  return { columns, hidden }
}

// The shortest columns that show everything, splitting groups only if they must
const flowShortest = (groups, columnCount, maxHeight) => {
  for (const split of [false, true]) {
    for (let height = HEADING_HEIGHT + ROW_HEIGHT; height <= maxHeight; height += 1) {
      const arranged = flow(groups, columnCount, height, split)
      if (arranged.hidden === 0) return arranged
    }
  }
  return null
}

// Arrange groups to be wide rather than tall: in as many columns as fit at
// normal size. Use more, smaller columns only to show everything, and below
// minScale, where nobody could read them, leave some out instead
const arrangeGroups = (groups, screenFrame, { minScale, maxScale }) => {
  const heightAt = scale => screenFrame.h * SCREEN_SHARE / scale - PADDING * 2 - TITLE_HEIGHT
  const widthScale = columnCount => screenFrame.w * SCREEN_SHARE / panelWidth(columnCount)
  let widest = null
  let columnCount = 1
  for (; widthScale(columnCount) >= minScale; columnCount += 1) {
    if (widest && widthScale(columnCount) < 1) return widest
    const maxHeight = heightAt(Math.min(maxScale, widthScale(columnCount)))
    widest = flowShortest(groups, columnCount, maxHeight) ?? widest
  }
  return widest ?? flow(groups, Math.max(1, columnCount - 1), heightAt(minScale), true)
}

const drawPanel = (canvas, { title, note, columns, fonts }, { width, height, scale }) => {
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
    (label.length > 1 ? measure(label, 12, fonts.key).w + KEY_TEXT_PADDING * 2 : KEY_SIZE)

  const keycap = (label, x, middle, { top, bottom, side, edge, text: textColor }) => {
    const w = keyWidth(label)
    const y = middle - KEY_SIZE / 2
    box(x, y + KEY_DEPTH, w, KEY_SIZE, 6, { fillColor: side })
    box(x, y, w, KEY_SIZE, 6, {
      action: "strokeAndFill", fillGradient: "linear", fillGradientColors: [top, bottom], fillGradientAngle: 90,
      strokeColor: edge, strokeWidth: scale,
    })
    text(label, x, middle, w, label.length > 1 ? 12 : 14, fonts.key, { textColor, textAlignment: "center" })
  }

  // Drawn from the right, so that the last keys line up. Returns the left edge
  const keycaps = (labels, right, middle) => labels.reduceRight((edge, label, index) => {
    const x = edge - keyWidth(label)
    keycap(label, x, middle, index === labels.length - 1 ? MAIN_KEY : MODIFIER_KEY)
    return x - KEY_GAP
  }, right)

  box(0, 0, width, height, 18, { fillColor: BACKGROUND })
  const titleWidth = Math.min(500, width - PADDING * 2 - CLOSE_WIDTH - (note ? NOTE_WIDTH : 0))
  text(title, PADDING, PADDING + 12, titleWidth, 26, fonts.title, { textColor: white(1) })
  if (note) {
    text(note, PADDING + titleWidth, PADDING + 12, width - PADDING * 2 - CLOSE_WIDTH - titleWidth, 14, fonts.label,
      { textColor: white(0.55) })
  }
  const escLeft = width - PADDING - 48 - keyWidth("Esc")
  keycap("Esc", escLeft, PADDING + 12, MODIFIER_KEY)
  text("Close", width - PADDING - 48, PADDING + 12, 48, 14, fonts.label,
    { textColor: white(0.55), textAlignment: "right" })

  columns.forEach((groups, index) => {
    const x = PADDING + index * (COLUMN_WIDTH + COLUMN_GAP)
    let y = PADDING + TITLE_HEIGHT
    for (const group of groups) {
      text(group.title, x, y + HEADING_HEIGHT / 2 - 4, COLUMN_WIDTH, 15, fonts.heading, { textColor: ACCENT })
      y += HEADING_HEIGHT
      for (const { name, labels } of group.rows) {
        const middle = y + ROW_HEIGHT / 2
        const keysLeft = keycaps(labels, x + COLUMN_WIDTH, middle)
        text(name, x, middle, keysLeft - x, 16, fonts.label, { textColor: white(0.92) })
        y += ROW_HEIGHT
      }
      y += GROUP_GAP
    }
  })

  canvas.appendElements(elements)
}

const isOpen = id => open?.id === id

const hidePanel = () => {
  escapeKey?.disable()
  open?.canvas.destroy(FADE_SECONDS)
  open = null
}

// Groups are {title, rows}, and a row is {name, labels}
const showPanel = (id, { title, groups }, screenFrame, { fonts, minScale, maxScale }) => {
  hidePanel()
  const { columns, hidden } = arrangeGroups(groups, screenFrame, { minScale, maxScale })
  const note = hidden ? hidden + " more did not fit" : null
  const layout = layOut(columns, screenFrame, maxScale)
  const canvas = hs.canvas.create(layout.frame)
  drawPanel(canvas, { title, note, columns, fonts }, layout)
  canvas
    .level("floating")
    .canvasMouseEvents(true, false, false, false)
    .mouseCallback(hidePanel)
    .show(FADE_SECONDS)
  open = { id, canvas }
  // Escape belongs to other apps again as soon as the panel closes
  if (escapeKey) escapeKey.enable()
  else escapeKey = hs.hotkey.bind([], "escape", hidePanel, null)
}

module.exports = { hidePanel, isOpen, showPanel }
