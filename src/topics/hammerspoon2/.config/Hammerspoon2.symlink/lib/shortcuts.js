const { modifiers } = require("../bindings.js")

const SYMBOLS = { ctrl: "⌃", alt: "⌥", shift: "⇧", cmd: "⌘" }
const KEY_NAMES = { left: "←", right: "→", up: "↑", down: "↓", space: "Space" }

const comboId = (mods, key) => [...mods].sort().join("+") + "+" + String(key).toLowerCase()

const keyLabels = (mods, key) => [...mods.map(mod => SYMBOLS[mod] ?? mod), KEY_NAMES[key] ?? String(key).toUpperCase()]

const formatCombo = (mods, key) => keyLabels(mods, key).join("")

// Bind every named shortcut to the trigger of the same name. A trigger is a
// function, or {pressed, released}.
//
// A module can also claim a combination: while claim.isActive() is true, the
// claim gets the key press instead of the shortcut that normally has it. Its
// isBound becomes true once macOS has accepted the combination.
const bindShortcuts = (bindings, modules) => {
  const triggers = Object.assign({}, ...Object.values(modules).map(module => module.triggers ?? {}))
  const claims = Object.values(modules).flatMap(module => module.claims ?? [])
  const bound = []

  const bind = (name, mods, key, pressed, released = null) => {
    const claim = claims.find(candidate => comboId(candidate.mods, candidate.key) === comboId(mods, key))
    const onPressed = claim ? () => (claim.isActive() ? claim.run() : pressed?.()) : pressed
    if (!hs.hotkey.bind(mods, key, onPressed, released)) {
      console.error(`Could not bind ${name} to ${formatCombo(mods, key)}`)
      return
    }
    bound.push({ name, mods, key })
    if (claim) claim.isBound = true
  }

  for (const [name, binding] of Object.entries(bindings)) {
    // A machine's config.js switches a shortcut off by setting it to null
    if (!binding) continue
    const [modifierName, key] = binding
    const trigger = triggers[name]
    if (!modifiers[modifierName]) console.error(`${name}: unknown modifier ${modifierName}`)
    else if (!trigger) console.warn(`${name}: no loaded module provides this shortcut`)
    else if (typeof trigger === "function") bind(name, modifiers[modifierName], key, () => trigger())
    else bind(name, modifiers[modifierName], key, trigger.pressed, trigger.released)
  }

  for (const claim of claims) {
    if (!claim.isBound) bind(claim.name, claim.mods, claim.key, null)
  }

  return bound
}

module.exports = { bindShortcuts, comboId, formatCombo, keyLabels }
