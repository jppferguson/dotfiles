// Toggle the terminal: hide it if it is in front, otherwise bring it forward
const { wait } = require("../../lib/wait.js")

const GHOSTTY = "com.mitchellh.ghostty"
const POLL_ATTEMPTS = 25
const POLL_SECONDS = 0.2

const config = {
  // A bundle ID to toggle, or "ghostty-quick-terminal" for Ghostty's drop-down
  terminal: "com.googlecode.iterm2",
}

const toggleApp = bundleID => {
  const app = hs.application.matchingBundleID(bundleID)
  if (!app || app.isHidden) hs.application.launchOrFocus(bundleID)
  else if (hs.application.frontmost()?.pid !== app.pid) app.activate()
  else app.hide()
}

// Ghostty's AppleScript runs an action on a terminal, so it needs one to exist
const QUICK_TERMINAL_SCRIPT = `
tell application "Ghostty"
  if (count terminals) is 0 then return false
  perform action "toggle_quick_terminal" on terminal 1
end tell`

const performQuickTerminal = async () => {
  const outcome = await hs.osascript.applescript(QUICK_TERMINAL_SCRIPT)
  return outcome.success && outcome.result !== false
}

// Before Ghostty has any terminal, open its window and drop the quick terminal
// over it, giving up after about five seconds
const toggleQuickTerminal = async () => {
  if (await performQuickTerminal()) return
  await hs.application.launchOrFocus(GHOSTTY)
  for (let attempt = 0; attempt < POLL_ATTEMPTS; attempt += 1) {
    await wait(POLL_SECONDS)
    if (await performQuickTerminal()) return
  }
  console.warn("Ghostty opened no terminal, so there is no quick terminal to show")
}

const triggers = {
  "Terminal Toggle": () =>
    (config.terminal === "ghostty-quick-terminal" ? toggleQuickTerminal() : toggleApp(config.terminal)),
}

module.exports = { config, triggers }
