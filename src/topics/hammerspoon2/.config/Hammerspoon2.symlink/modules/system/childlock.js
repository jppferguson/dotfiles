// Child lock: swallow every key behind an overlay, at once or after a minute
// idle. The unlock combination is the only way out, so it works two ways: the
// event tap watches for it, and the shortcut claim below catches it when
// macOS hides keys from event taps (secure input, such as a password field)
const { showAlert } = require("../../lib/alert.js")
const { formatCombo } = require("../../lib/shortcuts.js")
const { menuIcon } = require("../../lib/icons.js")

const STORAGE_KEY = "childlock"
const WHITE = { red: 1, green: 1, blue: 1, alpha: 1 }
const GREY = { red: 0.65, green: 0.65, blue: 0.65, alpha: 1 }
const SHADE = { red: 0, green: 0, blue: 0, alpha: 0.85 }

const config = {
  cursor: "🦄",
  cursorSize: 64,
  blameText: "👶 Zoë typed",
  idleSeconds: 60,
  checkSeconds: 10,
  unlock: { mods: ["ctrl", "alt", "cmd"], key: "u" },
  message: { on: "Childlock enabled", off: "Childlock disabled" },
  icon: { on: "childlock/on.png", off: "childlock/off.png" },
}

// Whether the lock comes on by itself when the Mac is idle
let isArmed = false
// What to undo when unlocking, or null while unlocked
let lock = null

const isUnlockEvent = event =>
  hs.keycodes.names[event.keyCode] === config.unlock.key &&
  config.unlock.mods.every(mod => event.flags.includes(mod))

const createOverlay = screen => {
  const { x, y, w, h } = screen.frame
  const line = (text, textSize, textColor, top, width, height) => ({
    type: "text", text, textSize, textColor, textAlignment: "center",
    frame: { x: (w - width) / 2, y: h / 2 + top, w: width, h: height },
  })
  const unlockKeys = formatCombo(config.unlock.mods, config.unlock.key)
  return hs.canvas.create({ x, y, w, h })
    .appendElements([
      { type: "rectangle", action: "fill", fillColor: SHADE, frame: { x: 0, y: 0, w, h } },
      line("👶 Child Lock Active 🔒", 48, WHITE, -60, 600, 60),
      line(`Press ${unlockKeys} to unlock`, 24, GREY, 10, 400, 40),
    ])
    .level("screenSaver")
    .ignoreMouseEvents(true)
    .show()
}

const cursorCorner = () => {
  const { x, y } = hs.mouse.absolutePosition()
  return { x: x - config.cursorSize, y: y - config.cursorSize }
}

const createCursor = () => {
  const size = config.cursorSize
  return hs.canvas.create({ ...cursorCorner(), w: size, h: size })
    .appendElements([{
      type: "text", text: config.cursor, textSize: size, textColor: WHITE, textAlignment: "right",
      frame: { x: 0, y: 0, w: size, h: size },
    }])
    .level("cursor")
    .ignoreMouseEvents(true)
    .show()
}

const activate = () => {
  if (lock) return
  let typed = ""
  const tap = hs.eventtap.addWatcher([hs.eventtap.eventTypes.keyDown], event => {
    if (isUnlockEvent(event)) {
      // Stopping a tap from inside its own callback is asking for trouble
      hs.timer.doAfter(0, deactivate)
    } else {
      typed += event.characters ?? ""
    }
    return hs.eventtap.consume
  })
  tap?.start()
  if (!tap?.isEnabled()) {
    if (tap) hs.eventtap.removeWatcher(tap)
    showAlert("Child lock needs the Accessibility permission")
    return
  }

  const cursor = createCursor()
  lock = {
    tap,
    cursor,
    overlays: hs.screen.all().map(createOverlay),
    tracker: hs.timer.doEvery(0.05, () => cursor.setTopLeft(cursorCorner())),
    typed: () => typed,
  }
}

const deactivate = () => {
  if (!lock) return
  const { tap, cursor, overlays, tracker, typed } = lock
  lock = null
  tap.stop()
  hs.eventtap.removeWatcher(tap)
  tracker.stop()
  cursor.destroy()
  for (const overlay of overlays) overlay.destroy()

  const keys = typed()
  if (keys) showAlert(`${config.blameText}: "${keys}"`)
}

const childlock = {
  config,
  menubar: null,
  isOn: () => isArmed,
  toggle: () => setArmed(!isArmed),
}

const setArmed = armed => {
  isArmed = armed
  childlock.menubar.setIcon(menuIcon(armed ? config.icon.on : config.icon.off))
  hs.userdefaults.set(STORAGE_KEY, armed)
  showAlert(armed ? config.message.on : config.message.off)
}

childlock.start = () => {
  childlock.menubar = hs.menubar.create(false, "childlock")
  childlock.menubar.setTooltip("Child Lock")
  childlock.menubar.setClickCallback(childlock.toggle)
  setArmed(hs.userdefaults.get(STORAGE_KEY) ?? false)

  childlock.claims = [{
    name: "Child Lock Deactivate", ...config.unlock, isActive: () => lock !== null, run: deactivate,
  }]
  hs.timer.doEvery(config.checkSeconds, () => {
    if (isArmed && hs.hostinfo.idleTime() > config.idleSeconds) activate()
  })
}

childlock.triggers = {
  "Child Lock Activate": activate,
  "Child Lock Toggle": childlock.toggle,
}

module.exports = childlock
