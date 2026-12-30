const { showAlert } = require("./alert.js")
const { wait } = require("./wait.js")

const RELEASE_CHECKS = 60
const RELEASE_CHECK_SECONDS = 0.05

// macOS silently drops sent keys without a permission that is separate from
// Accessibility, so check for it rather than do nothing
const canSendKeys = () => {
  if (hs.permissions.checkEventPosting()) return true
  showAlert("Allow Hammerspoon to send keystrokes, then restart it")
  hs.permissions.requestEventPosting()
  return false
}

const isHoldingModifiers = () =>
  hs.eventtap.currentModifiers().some(modifier => ["cmd", "ctrl", "alt", "shift"].includes(modifier))

// Type text as key presses
const typeText = async text => {
  if (canSendKeys()) await hs.eventtap.keyStrokesAsync(text)
}

// Press a shortcut once the keys that asked for it are up, since macOS can add
// keys still held to the ones sent and set off a different shortcut
const pressShortcut = async (mods, key) => {
  if (!canSendKeys()) return
  for (let check = 0; isHoldingModifiers(); check += 1) {
    if (check === RELEASE_CHECKS) return
    await wait(RELEASE_CHECK_SECONDS)
  }
  hs.eventtap.keyStroke(mods, key)
}

module.exports = { pressShortcut, typeText }
