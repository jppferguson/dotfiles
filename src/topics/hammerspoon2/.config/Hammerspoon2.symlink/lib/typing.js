const { showAlert } = require("./alert.js")

// Type text as key presses. macOS silently drops them without a permission
// that is separate from Accessibility, so check for it rather than do nothing
const typeText = async text => {
  if (!hs.permissions.checkEventPosting()) {
    showAlert("Allow Hammerspoon to send keystrokes, then restart it")
    hs.permissions.requestEventPosting()
    return
  }
  await hs.eventtap.keyStrokesAsync(text)
}

module.exports = { typeText }
