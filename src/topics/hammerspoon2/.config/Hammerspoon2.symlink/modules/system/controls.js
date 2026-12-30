// Sleep, screensaver and lock. System Lock has no default shortcut
const triggers = {
  "System Lock": () => hs.power.lockScreen(),
  "System Sleep": () => hs.power.systemSleep(),
  "System Screensaver": () => hs.power.startScreensaver(),
}

module.exports = { triggers }
