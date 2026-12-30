// On the laptop screen alone, fold the caffeine and child lock menu bar items
// into one, so they do not disappear behind the notch
const { menuIcon } = require("../../lib/icons.js")

const SETTLE_SECONDS = 1

const config = {
  managed: { "system.caffeine": "Caffeine", "system.childlock": "Child Lock" },
  icon: { on: "caffeine/on.pdf", off: "caffeine/off.pdf" },
}

let modules = {}
let menubar = null
let isFolded = false

const managedModules = () => Object.entries(config.managed)
  .filter(([name]) => modules[name]?.menubar)
  .map(([name, label]) => ({ label, module: modules[name] }))

const updateIcon = () => {
  const isAwake = modules["system.caffeine"]?.isOn() ?? false
  menubar.setIcon(menuIcon(isAwake ? config.icon.on : config.icon.off))
}

const buildMenu = () => [
  ...managedModules().map(({ label, module }) => ({
    title: label,
    checked: module.isOn(),
    fn: () => {
      module.toggle()
      updateIcon()
    },
  })),
  { title: "-" },
  { title: "Reload Config", fn: () => hs.reload() },
]

const isLaptopOnly = () => {
  const screens = hs.screen.all()
  return screens.length === 1 && screens[0].name.includes("Built-in")
}

const update = () => {
  const shouldFold = isLaptopOnly()
  if (shouldFold === isFolded) return
  isFolded = shouldFold
  for (const { module } of managedModules()) {
    if (isFolded) module.menubar.hide()
    else module.menubar.show()
  }
  if (isFolded) {
    updateIcon()
    menubar.show()
  } else {
    menubar.hide()
  }
}

const start = context => {
  modules = context.modules
  menubar = hs.menubar.create(true, "menubar-manager")
  menubar.setTooltip("Hammerspoon")
  menubar.setMenu(buildMenu)
  update()
  // macOS reports a change before the new arrangement has settled
  hs.screen.on("change", () => { hs.timer.doAfter(SETTLE_SECONDS, update) })
}

module.exports = { config, start }
