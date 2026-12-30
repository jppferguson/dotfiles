// Triggers with no other home
const { typeText } = require("../../lib/typing.js")

const pasteAsKeystrokes = () => {
  const text = hs.pasteboard.readString()
  if (text) typeText(text)
}

const triggers = {
  "Hammerspoon Console": () => hs.openConsole(),
  "Hammerspoon Reload": () => hs.reload(),
  "Hammerspoon Docs": () => hs.docs.show(),
  "Defeat Paste Blocking": pasteAsKeystrokes,
}

module.exports = { triggers }
