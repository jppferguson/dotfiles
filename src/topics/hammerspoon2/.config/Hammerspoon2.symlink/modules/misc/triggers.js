// Triggers with no other home
const { pressShortcut, typeText } = require("../../lib/typing.js")

const pasteAsKeystrokes = () => {
  const text = hs.pasteboard.readString()
  if (text) typeText(text)
}

const triggers = {
  "Hammerspoon Console": () => hs.openConsole(),
  "Hammerspoon Reload": () => hs.reload(),
  "Hammerspoon Docs": () => hs.docs.show(),
  "Defeat Paste Blocking": pasteAsKeystrokes,
  // The macOS picker, on its own shortcut
  "Emoji Picker": () => pressShortcut(["ctrl", "cmd"], "space"),
}

module.exports = { triggers }
