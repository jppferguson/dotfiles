// List every shortcut while the help keys are held. The built-in
// hs.hotkey.showHotkeys() shows the keys but not what each one does
const { formatCombo } = require("../../lib/shortcuts.js")

const HOLD_SECONDS = 3600

let context = { shortcuts: [] }
let helpAlert = null

const show = () => {
  hide()
  const lines = context.shortcuts.map(({ name, mods, key }) => `${formatCombo(mods, key)}  ${name}`)
  helpAlert = hs.ui.alert(lines.join("\n")).duration(HOLD_SECONDS).show()
}

const hide = () => {
  helpAlert?.close()
  helpAlert = null
}

const start = bootContext => { context = bootContext }

const triggers = { "Keyboard Help": { pressed: show, released: hide } }

module.exports = { triggers, start }
