// Open clicked links in the browser used most recently. This makes Hammerspoon
// the default browser, which macOS asks to confirm. From
// https://github.com/scottcs/dot_hammerspoon/blob/master/.hammerspoon/modules/browser.lua
const SCHEMES = ["http", "https"]

const config = {
  browsers: ["company.thebrowser.Browser", "com.apple.Safari", "com.google.Chrome", "org.mozilla.firefox"],
  defaultBrowser: "com.google.Chrome",
  // Always installed, so a link is never lost
  fallbackBrowser: "com.apple.Safari",
}

let currentBrowser = null

const openLink = (_scheme, _host, _params, fullURL) => {
  if (hs.urlevent.openURLWithBundle(fullURL, currentBrowser)) return
  console.error(`Could not open a link in ${currentBrowser}, using ${config.fallbackBrowser}`)
  hs.urlevent.openURLWithBundle(fullURL, config.fallbackBrowser)
}

const start = () => {
  currentBrowser = config.defaultBrowser
  hs.urlevent.httpCallback = openLink
  hs.application.on("didActivate", app => {
    if (app && config.browsers.includes(app.bundleID)) currentBrowser = app.bundleID
  })

  const self = hs.appinfo.bundleIdentifier
  for (const scheme of SCHEMES) {
    // Setting it again would show the macOS dialog on every reload
    if (hs.urlevent.getDefaultHandler(scheme)?.toLowerCase() !== self.toLowerCase()) {
      hs.urlevent.setDefaultHandler(scheme, self)
    }
  }
}

module.exports = { config, start }
