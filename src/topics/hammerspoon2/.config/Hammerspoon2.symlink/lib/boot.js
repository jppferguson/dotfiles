const { mergeInto } = require("./merge.js")
const { showAlert } = require("./alert.js")
const { bindShortcuts } = require("./shortcuts.js")
const defaultBindings = require("../bindings.js").shortcuts
const moduleNames = require("../modules/index.js")

const requireIfPresent = fileName => {
  const path = hs.appinfo.configDir + "/" + fileName
  return hs.fs.exists(path) ? require(path) : {}
}

const selectModules = (names, excluded = []) => {
  for (const name of excluded) {
    if (!names.includes(name)) console.warn(`config.js excludes ${name}, which does not exist`)
  }
  return names.filter(name => !excluded.includes(name))
}

// Load, configure and start every module, then bind the shortcuts. A module
// that throws is reported and dropped, so the rest still work
const boot = () => {
  const local = requireIfPresent("config.js")
  requireIfPresent("init-local.js")

  const modules = {}
  const failed = []
  const guard = (name, step) => {
    try {
      step()
    } catch (error) {
      console.error(`${name}: ${error}`)
      delete modules[name]
      failed.push(name)
    }
  }

  for (const name of selectModules(moduleNames, local.modulesExclude)) {
    guard(name, () => {
      const module = require("../modules/" + name.replace(".", "/") + ".js")
      mergeInto(module.config ??= {}, local.modules?.[name] ?? {})
      modules[name] = module
    })
  }

  const context = { modules, shortcuts: [] }
  for (const [name, module] of Object.entries(modules)) guard(name, () => module.start?.(context))
  context.shortcuts = bindShortcuts({ ...defaultBindings, ...local.shortcuts }, modules)

  showAlert(failed.length ? "Hammerspoon loaded without: " + failed.join(", ") : "Hammerspoon loaded")
  return context
}

module.exports = boot
