// Mute when the headphone jack changes, so sound never bursts from the speakers
const { showAlert } = require("../../lib/alert.js")

const config = { message: "Headphone jack changed, muting." }

const mute = () => {
  const output = hs.audiodevice.defaultOutputDevice()
  if (output) output.volume = 0
  showAlert(config.message)
}

const start = () => hs.audiodevice.defaultOutputDevice()?.on("jack", mute)

module.exports = { config, start }
