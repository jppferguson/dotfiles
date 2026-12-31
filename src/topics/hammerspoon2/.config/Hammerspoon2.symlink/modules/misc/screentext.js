// Copy the text in an area of the screen: drag over it and macOS reads the
// text, on this Mac, from a screenshot that is deleted straight afterwards
const { showAlert } = require("../../lib/alert.js")
const { modifiersReleased } = require("../../lib/typing.js")

const SCREENCAPTURE = "/usr/sbin/screencapture"

let isCapturing = false

// False when Escape cancelled it, which leaves no file and no error message
const captureArea = async path => {
  try {
    await hs.task.runAsync(SCREENCAPTURE, ["-i", "-x", path])
  } catch (error) {
    if (error.stderr || error.exitCode !== 1) throw error
  }
  return hs.fs.exists(path)
}

const copyText = text => {
  if (!text.trim()) showAlert("No text found there")
  else if (!hs.pasteboard.writeString(text)) showAlert("Could not copy the text")
  else showAlert("Copied text from the screen")
}

const copyScreenText = async () => {
  if (isCapturing) return
  if (!hs.permissions.checkScreenRecording()) {
    showAlert("Allow Hammerspoon to record the screen, then restart it")
    hs.permissions.requestScreenRecording()
    return
  }

  isCapturing = true
  const path = `${hs.fs.tempDirectory()}hammerspoon-text-${Date.now()}.png`
  try {
    // Holding Control sends the screenshot to the clipboard instead of the file
    if (await modifiersReleased() && await captureArea(path)) copyText((await hs.ocr.recognizeText(path)).text)
  } catch (error) {
    console.error("Screen text: " + error)
    showAlert("Could not read text from the screen")
  } finally {
    if (hs.fs.exists(path)) hs.fs.deletePath(path)
    isCapturing = false
  }
}

const triggers = { "Copy Screen Text": copyScreenText }

module.exports = { triggers }
