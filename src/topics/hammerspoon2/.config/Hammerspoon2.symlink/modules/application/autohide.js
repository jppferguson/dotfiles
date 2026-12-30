// Hide the listed applications as soon as they lose focus
const { showAlert } = require("../../lib/alert.js")

const STORAGE_KEY = "autohide"

const config = {
  applications: ["Calendar"],
  message: { on: "Application Auto Hide Enabled", off: "Application Auto Hide Disabled" },
}

let isActive = true

const setActive = active => {
  isActive = active
  hs.userdefaults.set(STORAGE_KEY, active)
  showAlert(active ? config.message.on : config.message.off)
}

const start = () => {
  isActive = hs.userdefaults.get(STORAGE_KEY) ?? true
  hs.application.on("didDeactivate", app => {
    if (isActive && app && config.applications.includes(app.name)) app.hide()
  })
}

const triggers = { "Autohide Toggle": () => setActive(!isActive) }

module.exports = { config, triggers, start }
