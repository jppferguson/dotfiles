// Type something and hear it in your own voice, made in System Settings >
// Accessibility > Personal Voice
const { showAlert } = require("../../lib/alert.js")
const { showChooser } = require("../../lib/chooser.js")

const COMMANDS = [{ text: "Speak", subText: "Say it in your Personal Voice" }]

const config = {
  // The name of the Personal Voice to use, or null for the first one
  voice: null,
  // A share of the screen, up to a limit in points
  width: 0.6,
  maxWidth: 640,
}

let chooser = null
let previousApp = null
let isAskingPermission = false
// The chooser may clear its query before onSelect runs
let typed = ""

const findVoice = () => hs.speech.voices()
  .find(({ isPersonalVoice, name }) => isPersonalVoice && (!config.voice || name === config.voice))

const requestPermission = async () => {
  isAskingPermission = true
  try {
    return await hs.permissions.requestPersonalVoice()
  } finally {
    isAskingPermission = false
  }
}

const speak = async text => {
  try {
    await hs.speech.speak(text, { voice: findVoice().identifier })
  } catch (error) {
    console.error("Speak text: " + error)
    showAlert("Could not speak the text")
  }
}

const onSelect = async choice => {
  const text = typed.trim()
  typed = ""
  previousApp?.activate()
  previousApp = null
  if (choice && text) await speak(text)
}

const toggle = async () => {
  if (isAskingPermission) return
  if (chooser.isVisible) {
    chooser.hide()
    return
  }
  hs.speech.stop()
  const frontmostApp = hs.application.frontmost()
  if (!hs.permissions.checkPersonalVoice() && !await requestPermission()) {
    showAlert("Allow Hammerspoon to use your Personal Voice in Accessibility settings")
    return
  }
  if (!findVoice()) {
    showAlert(config.voice
      ? "No Personal Voice called " + config.voice
      : "Create a Personal Voice in Accessibility settings first")
    return
  }
  previousApp = frontmostApp
  typed = ""
  chooser.query = ""
  showChooser(chooser, config)
}

const start = () => {
  chooser = hs.chooser.create()
  chooser.placeholder = "Say something..."
  chooser.visibleRows = COMMANDS.length
  // A function, so typing does not filter the command away
  chooser.setChoices(() => COMMANDS)
  chooser.onQueryChange = query => { typed = query }
  chooser.onSelect = onSelect
}

const triggers = { "Speak Text": toggle }

module.exports = { config, triggers, start }
