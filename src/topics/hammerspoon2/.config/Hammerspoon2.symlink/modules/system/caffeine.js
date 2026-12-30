// Keep the display awake
const { showAlert } = require("../../lib/alert.js")
const { menuIcon } = require("../../lib/icons.js")

const STORAGE_KEY = "caffeine"

const config = {
  message: { on: "Coffee is good", off: "Sleep is good" },
  icon: { on: "caffeine/on.pdf", off: "caffeine/off.pdf" },
}

const caffeine = {
  config,
  menubar: null,
  isOn: () => hs.power.isSleepPrevented("display"),
  toggle: () => setOn(!caffeine.isOn()),
}

const setOn = on => {
  if (on) hs.power.preventSleep("display")
  else hs.power.allowSleep("display")
  caffeine.menubar.setIcon(menuIcon(on ? config.icon.on : config.icon.off))
  hs.userdefaults.set(STORAGE_KEY, on)
  showAlert(on ? config.message.on : config.message.off)
}

caffeine.start = () => {
  caffeine.menubar = hs.menubar.create(false, "caffeine")
  caffeine.menubar.setTooltip("Caffeine")
  caffeine.menubar.setClickCallback(caffeine.toggle)
  setOn(hs.userdefaults.get(STORAGE_KEY) ?? false)
}

caffeine.triggers = { "Caffeine Toggle": caffeine.toggle }

module.exports = caffeine
