// Copy to config.js, which git ignores, for settings on this machine only
module.exports = {
  // Modules to leave out, by the names in modules/index.js
  modulesExclude: [],

  // Settings for a module, merged into the config at the top of its file
  modules: {
    "application.toggle": { terminal: "ghostty-quick-terminal" },
    "window.management": { animationDuration: 0.1 },
  },

  // Shortcuts to change, or switch off with null. See bindings.js
  shortcuts: {
    "Spotify What Track": ["mash", "y"],
  },
}
