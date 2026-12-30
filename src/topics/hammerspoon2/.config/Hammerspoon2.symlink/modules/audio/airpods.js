// Stop macOS switching the microphone to Bluetooth headphones when they
// connect: using their microphone drops playback to call quality.
// From http://ssrubin.com/posts/fixing-macos-bluetooth-headphone-audio-quality-issues-with-hammerspoon.html
const { showAlert } = require("../../lib/alert.js")

const config = {
  message: "Kept the microphone off the AirPods",
  // How soon after a device appears a microphone switch counts as automatic
  windowSeconds: 2,
}

let deviceListChangedAt = 0
let lastWiredInput = null

const isBluetooth = device => device.transportType.startsWith("bluetooth")

const onDevicesChanged = () => { deviceListChangedAt = Date.now() }

const onInputChanged = () => {
  const input = hs.audiodevice.defaultInputDevice()
  if (!input) return
  if (!isBluetooth(input)) {
    lastWiredInput = input
    return
  }
  if (Date.now() - deviceListChangedAt >= config.windowSeconds * 1000) return

  const inputs = hs.audiodevice.allInputDevices().filter(device => !isBluetooth(device))
  const replacement = inputs.find(device => device.uid === lastWiredInput?.uid) ?? inputs[0]
  if (replacement?.setDefaultInputDevice()) showAlert(config.message)
}

const start = () => {
  const input = hs.audiodevice.defaultInputDevice()
  if (input && !isBluetooth(input)) lastWiredInput = input
  hs.audiodevice.on("dev+", onDevicesChanged)
  hs.audiodevice.on("dev-", onDevicesChanged)
  hs.audiodevice.on("dIn", onInputChanged)
}

module.exports = { config, start }
