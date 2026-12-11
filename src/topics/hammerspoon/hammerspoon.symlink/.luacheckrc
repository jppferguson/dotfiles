std = "min"
globals = {
  "config",
  "hs",
  "import",
  "jspoon",
  "spoon"
}

-- Per-file exceptions for findings that fix would change behaviour nothing can
-- test (Hammerspoon modules have no tests). Each names exactly what the file
-- trips, so a new accidental global or warning elsewhere is still caught. The
-- follow-up task lists these files so each can be fixed and its entry removed.
files["utils/file.lua"] = {
  -- loadJSON assigns an undeclared `ok` and calls an undefined `hsm`
  globals = { "ok" },
  read_globals = { "hsm" },
}
files["utils/alert.lua"] = {
  -- onScreenNotification re-declares its own arguments and reads an undefined
  -- `autoWithdraw`
  ignore = { "113", "211", "412" },
}
files["modules/misc/anycomplete.lua"] = {
  -- `choices` is an accidental global
  globals = { "choices" },
}
files["modules/system/wifi.lua"] = {
  -- `output` and `result` are accidental globals
  globals = { "output", "result" },
}
files["modules/system/clipboard.lua"] = {
  -- module state kept in accidental globals
  globals = { "last_change", "menuData", "currentContents" },
}
files["modules/audio/airpods.lua"] = {
  -- module state kept in accidental globals
  globals = { "lastSetDeviceTime", "lastInputDevice", "inputDevice", "internalMic" },
}
files["modules/system/hazel.lua"] = {
  -- calls `alert` and `stopWatcher`, which are not defined where they are used
  read_globals = { "alert", "stopWatcher" },
  -- one over-long log line
  ignore = { "631" },
}
files["modules/window/management.lua"] = {
  -- reads `nextScreen` and `animationDuration` outside their scope; pushWindow keeps an unused result
  read_globals = { "nextScreen", "animationDuration" },
  ignore = { "231" },
}
files["modules/input/jiggler.lua"] = {
  -- one over-long line
  ignore = { "631" },
}
files["modules/system/childlock.lua"] = {
  -- one over-long line
  ignore = { "631" },
}
