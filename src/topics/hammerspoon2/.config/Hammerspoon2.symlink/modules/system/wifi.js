// Say when the Wi-Fi network changes, and switch Wi-Fi on and off. macOS only
// gives out the network name with the Location permission
const { showAlert } = require("../../lib/alert.js")

let lastNetwork = null

const notifyIfChanged = () => {
  const network = hs.wifi.currentNetwork()
  if (network === lastNetwork) return
  lastNetwork = network
  hs.notify.create({
    title: "Wi-Fi Status",
    subtitle: network ? "Network:" : "Disconnected",
    body: network ?? "",
  })?.send()
}

const toggle = () => {
  const turnOn = !hs.wifi.interfaceDetails()?.power
  if (hs.wifi.setPower(turnOn)) showAlert(turnOn ? "Wi-Fi: On" : "Wi-Fi: Off")
  else showAlert("Could not switch Wi-Fi " + (turnOn ? "on" : "off"))
}

const start = () => {
  hs.permissions.requestNotifications()
  if (!hs.permissions.checkLocation()) hs.permissions.requestLocation()
  lastNetwork = hs.wifi.currentNetwork()
  hs.wifi.on("ssidChange", notifyIfChanged)
}

const triggers = { "WiFi Toggle": toggle }

module.exports = { triggers, start }
