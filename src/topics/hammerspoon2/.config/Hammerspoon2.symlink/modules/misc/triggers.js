// Triggers with no other home
const pasteAsKeystrokes = () => {
  const text = hs.pasteboard.readString()
  if (text) hs.eventtap.keyStrokesAsync(text)
}

const triggers = {
  "Hammerspoon Console": () => hs.openConsole(),
  "Hammerspoon Reload": () => hs.reload(),
  "Hammerspoon Docs": () => hs.docs.show(),
  "Defeat Paste Blocking": pasteAsKeystrokes,
}

module.exports = { triggers }
