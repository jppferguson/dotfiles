// Default shortcuts. Override them per machine in config.js
const modifiers = {
  cmd: ["cmd"],
  mash: ["ctrl", "alt", "cmd"],
}

const shortcuts = {
  // Apps
  "Autohide Toggle": ["mash", "f13"],
  "Reset App Locations": ["mash", "f14"],
  "Jiggler Toggle": ["mash", "f15"],
  "Terminal Toggle": ["cmd", "§"],

  // Hammerspoon
  "Hammerspoon Console": ["mash", "\\"],
  "Hammerspoon Reload": ["mash", "r"],
  "Hammerspoon Docs": ["mash", "`"],
  "Keyboard Help": ["mash", "/"],
  "Current App Shortcuts": ["mash", "i"],

  // Audio
  "Microphone Mute Toggle": ["mash", "n"],
  "Spotify What Track": ["mash", "w"],

  // Misc
  "Anycomplete": ["mash", "a"],
  "Copy File Path": ["mash", "o"],
  "Copy Screen Text": ["mash", "t"],
  "Defeat Paste Blocking": ["mash", "v"],
  "Emoji Picker": ["mash", "e"],
  "Find Mouse Pointer": ["mash", "x"],
  "Scratchpad Toggle": ["mash", "space"],
  "Speak Text": ["mash", "b"],

  // System. While the child lock is on, mash+u unlocks it instead of doing
  // Window Half Top (see modules/system/childlock.js)
  "Caffeine Toggle": ["mash", ","],
  "Child Lock Activate": ["mash", "l"],
  "Child Lock Toggle": ["mash", "z"],
  "System Screensaver": ["mash", "f6"],
  "System Sleep": ["mash", "s"],
  "Show Date And Time": ["mash", "d"],
  "WiFi Toggle": ["mash", "f5"],

  // Windows: whole window
  "Window Toggle Center": ["mash", "c"],
  "Window Toggle Maximise": ["mash", "m"],
  "Window Toggle Fullscreen": ["mash", "f"],
  "Window Next Screen": ["mash", "0"],

  // Windows: halves
  "Window Half Left": ["mash", "h"],
  "Window Half Right": ["mash", "k"],
  "Window Half Top": ["mash", "u"],
  "Window Half Bottom": ["mash", "j"],

  // Windows: push around the grid
  "Window Push Left": ["mash", "left"],
  "Window Push Right": ["mash", "right"],
  "Window Push Up": ["mash", "up"],
  "Window Push Down": ["mash", "down"],

  // Windows: resize on the grid
  "Window Resize Thinner": ["mash", "["],
  "Window Resize Wider": ["mash", "]"],
  "Window Resize Taller": ["mash", "="],
  "Window Resize Shorter": ["mash", "'"],
}

module.exports = { modifiers, shortcuts }
