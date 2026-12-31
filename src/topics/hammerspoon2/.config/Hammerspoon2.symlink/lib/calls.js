// Whether a camera or the default microphone is in use, which usually means a
// call. macOS only says so for cameras once Hammerspoon has the Camera permission
const isCameraInUse = () => hs.permissions.checkCamera() && hs.camera.all().some(camera => camera.isInUse)

const isMicrophoneInUse = () => hs.audiodevice.defaultInputDevice()?.isInUse ?? false

const isOnCall = () => isCameraInUse() || isMicrophoneInUse()

const askForCamera = () => {
  if (!hs.permissions.checkCamera()) hs.permissions.requestCamera()
}

module.exports = { askForCamera, isOnCall }
