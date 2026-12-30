// Count as active while the mouse is still, so the Mac does not look idle
const { showAlert } = require("../../lib/alert.js")

const STORAGE_KEY = "jiggler"

const config = {
  frequencySeconds: 120,
  message: { on: "Circus Enabled", off: "Circus Disabled" },
}

let isActive = true
let lastPosition = null

const declareIfStill = () => {
  const position = hs.mouse.absolutePosition()
  const isStill = lastPosition &&
    Math.floor(position.x) === Math.floor(lastPosition.x) &&
    Math.floor(position.y) === Math.floor(lastPosition.y)
  lastPosition = position
  if (isActive && isStill) hs.power.declareActivity()
}

const setActive = active => {
  isActive = active
  hs.userdefaults.set(STORAGE_KEY, active)
  showAlert(active ? config.message.on : config.message.off)
}

const start = () => {
  isActive = hs.userdefaults.get(STORAGE_KEY) ?? true
  lastPosition = hs.mouse.absolutePosition()
  hs.timer.doEvery(config.frequencySeconds, declareIfStill)
}

const triggers = { "Jiggler Toggle": () => setActive(!isActive) }

module.exports = { config, triggers, start }
