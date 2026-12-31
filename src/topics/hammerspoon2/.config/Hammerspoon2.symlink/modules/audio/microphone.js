// Mute the Mac's microphone for every app at once, with an icon in the menu bar
// while it is muted. The mute stays on if the default microphone changes
const { showAlert } = require("../../lib/alert.js")

const STORAGE_KEY = "microphone"

const config = {
  icon: "mic.slash.fill",
  // The name of the microphone follows on and off, since only that one is muted
  message: { on: "Muted", off: "Unmuted", refused: "This microphone can't be muted", none: "No microphone connected" },
}

let menubar = null
let watched = null
// Whether we are keeping the microphone muted, and which devices we muted, by
// ID. Saved, so that a reload cannot forget one and leave it muted
let state = { isMuting: false, muted: [] }

const save = changes => {
  state = { ...state, ...changes }
  hs.userdefaults.set(STORAGE_KEY, state)
}

const showIcon = () => {
  if (hs.audiodevice.defaultInputDevice()?.inputMuted) menubar.show()
  else menubar.hide()
}

// A device that can't be muted ignores the change, so read it back. One that
// was muted already is not ours to unmute later, so is not recorded
const mute = device => {
  if (device.inputMuted) return true
  device.inputMuted = true
  if (!device.inputMuted) return false
  if (!state.muted.includes(device.uid)) save({ muted: [...state.muted, device.uid] })
  return true
}

// Unmute what we muted. A device that is unplugged stays on the list until it
// comes back, as it may still be muted then
const release = () => {
  const connected = hs.audiodevice.allInputDevices().filter(({ uid }) => state.muted.includes(uid))
  for (const device of connected) device.inputMuted = false
  const done = connected.filter(({ inputMuted }) => !inputMuted).map(({ uid }) => uid)
  save({ isMuting: false, muted: state.muted.filter(uid => !done.includes(uid)) })
}

const announce = ({ inputMuted, name }) => showAlert(`${inputMuted ? config.message.on : config.message.off}: ${name}`)

const refuse = () => {
  release()
  showAlert(config.message.refused)
}

// Called when something else, such as System Settings, may have changed it
const onMuteChanged = () => {
  const input = hs.audiodevice.defaultInputDevice()
  // A late event from the previous microphone says nothing about this one
  if (input?.uid !== watched?.uid) return
  if (state.isMuting && input && !input.inputMuted) release()
  showIcon()
}

const watch = device => {
  watched?.off("min", onMuteChanged)
  watched = device
  watched?.on("min", onMuteChanged)
}

const onInputChanged = () => {
  const input = hs.audiodevice.defaultInputDevice()
  watch(input)
  if (state.isMuting && input && !mute(input)) refuse()
  showIcon()
}

// Unmute anything that was unplugged when the rest were
const releaseReturned = () => {
  if (!state.isMuting && state.muted.length) release()
}

const toggle = () => {
  const input = hs.audiodevice.defaultInputDevice()
  if (!input) {
    showAlert(config.message.none)
    return
  }
  if (input.inputMuted) {
    release()
    // Whoever muted this one, the shortcut was asked to unmute it
    input.inputMuted = false
    announce(input)
  } else if (mute(input)) {
    save({ isMuting: true })
    announce(input)
  } else {
    refuse()
  }
  showIcon()
}

const start = () => {
  state = hs.userdefaults.get(STORAGE_KEY) ?? state
  menubar = hs.menubar.create(true, "microphone")
  menubar.setIcon(HSImage.fromSymbol(config.icon))
  menubar.setTooltip("Microphone muted: click to unmute")
  menubar.setClickCallback(toggle)

  // Someone unmuted it while Hammerspoon was not running
  const input = hs.audiodevice.defaultInputDevice()
  if (state.isMuting && input && !input.inputMuted && state.muted.includes(input.uid)) release()
  releaseReturned()
  onInputChanged()

  hs.audiodevice.on("dIn", onInputChanged)
  hs.audiodevice.on("dev+", releaseReturned)
}

const triggers = { "Microphone Mute Toggle": toggle }

module.exports = { config, triggers, start }
