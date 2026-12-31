// Copy the path of the Finder selection, or of the document open in any other
// app, as plain text
const { showAlert } = require("../../lib/alert.js")

const FINDER = "com.apple.finder"
const FILE_URL = /^file:\/\/(?:localhost)?(\/.*)$/

// With nothing selected, the insertion location is the front window's folder
const FINDER_PATHS = `
  tell application id "${FINDER}"
    set chosen to selection
    if chosen is {} then set chosen to {insertion location}
    set chosenPaths to {}
    repeat with chosenItem in chosen
      set end of chosenPaths to POSIX path of (chosenItem as alias)
    end repeat
    return chosenPaths
  end tell`

let isAskingFinder = false
// Counts requests, so that a slow answer from Finder cannot replace a path
// copied from another app since
let requests = 0

const withoutTrailingSlash = path => (path.length > 1 ? path.replace(/\/$/, "") : path)

const pathFromURL = url => {
  const encodedPath = typeof url === "string" ? url.match(FILE_URL)?.[1] : null
  if (!encodedPath) return null
  try {
    return decodeURIComponent(encodedPath)
  } catch {
    return null
  }
}

const copy = paths => {
  const text = paths.map(withoutTrailingSlash).join("\n")
  if (!hs.pasteboard.writeString(text)) showAlert("Could not copy the path")
  else showAlert(paths.length > 1 ? `Copied ${paths.length} paths` : "Copied " + text)
}

const copyFromFinder = async () => {
  if (isAskingFinder) return
  isAskingFinder = true
  const request = requests += 1
  try {
    const { success, result, raw } = await hs.osascript.applescript(FINDER_PATHS)
    if (request !== requests) return
    if (success && result?.length) copy(result)
    // -1743 is macOS refusing to let one app control another
    else if (/-1743|not authori[sz]ed/i.test(raw)) showAlert("Allow Hammerspoon to control Finder in Privacy & Security, Automation")
    else showAlert("Finder has no path to copy here")
  } finally {
    isAskingFinder = false
  }
}

const copyFromWindow = () => {
  requests += 1
  const path = pathFromURL(hs.window.focusedWindow()?.axElement().attributeValue("AXDocument"))
  if (path) copy([path])
  else showAlert("This window does not say which file it has open")
}

const copyPath = () => (hs.application.frontmost()?.bundleID === FINDER ? copyFromFinder() : copyFromWindow())

const triggers = { "Copy File Path": copyPath }

module.exports = { triggers }
