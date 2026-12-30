// Show what Spotify is playing
const { showAlert } = require("../../lib/alert.js")

// Asking whether Spotify is running first stops AppleScript from launching it
const TRACK_SCRIPT = `
if application "Spotify" is not running then return {}
tell application "Spotify" to return {name, album, artist} of current track`

const showTrack = async () => {
  const { success, result } = await hs.osascript.applescript(TRACK_SCRIPT)
  showAlert(success && result?.length ? result.join("\n") : "Spotify is not playing")
}

const triggers = { "Spotify What Track": showTrack }

module.exports = { triggers }
