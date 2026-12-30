// Put applications on their usual screen, maximised, when they launch or when
// the screens change
const { findScreen } = require("../../lib/screens.js")
const { wait } = require("../../lib/wait.js")

const LAUNCH_ATTEMPTS = 10
const LAUNCH_RETRY_SECONDS = 0.5

const config = {
  // Application name to screen hint (see lib/screens.js)
  applications: {
    Code: "0,0",
    Simulator: "Built-in",
    Slack: "-1,0",
    Spotify: "Built-in",
  },
}

const placeWindow = app => {
  const win = app.mainWindow
  if (!win) return false
  const screen = findScreen(config.applications[app.name])
  if (screen) win.moveToScreen(screen, { duration: 0 })
  hs.window.maximize(win)
  return true
}

// An application is reported as launched before its first window exists
const placeWhenReady = async app => {
  if (!app || !(app.name in config.applications)) return
  for (let attempt = 0; attempt < LAUNCH_ATTEMPTS; attempt += 1) {
    if (placeWindow(app)) return
    await wait(LAUNCH_RETRY_SECONDS)
  }
}

const placeAll = () => {
  for (const name of Object.keys(config.applications)) {
    const app = hs.application.matchingName(name)
    if (app) placeWindow(app)
  }
}

const start = () => {
  hs.application.on("didLaunch", placeWhenReady)
  hs.screen.on("change", placeAll)
}

const triggers = { "Reset App Locations": placeAll }

module.exports = { config, triggers, start }
