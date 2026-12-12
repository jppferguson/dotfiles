-- Toggle an application:
-- if frontmost: hide it. if not: activate/launch it
-----------------------------------------------
local m = {}

m.config = {
  -- What Cmd-§ ("Terminal Toggle") opens: an app name to toggle, such as
  -- "iTerm" or "Ghostty", or "Ghostty quick terminal" for Ghostty's drop-down.
  -- Override per machine in config.lua:
  --   config.global['application.toggle'] = { terminal = "Ghostty quick terminal" }
  terminal = "iTerm",
}

m.toggleApp = function(appName)
  local app = hs.appfinder.appFromName(appName)
  if not app or app:isHidden() then
    hs.application.launchOrFocus(appName)
  elseif hs.application.frontmostApplication() ~= app then
    app:activate()
  else
    app:hide()
  end
end

-- Ghostty's AppleScript runs an action on a terminal, so it needs one to exist.
-- Once the quick terminal has been opened it stays a terminal even after every
-- window closes, so only the first use after Ghostty starts needs the fallback.
local quickTerminalScript = [[
tell application "Ghostty"
  if (count terminals) is 0 then return false
  perform action "toggle_quick_terminal" on terminal 1
end tell
]]

local function ghosttyHasTerminal()
  local ok, count = hs.osascript.applescript('tell application "Ghostty" to count terminals')
  return ok and count > 0
end

m.toggleGhosttyQuickTerminal = function()
  local ok, performed = hs.osascript.applescript(quickTerminalScript)
  if ok and performed then return end

  -- Ghostty has no terminal yet: open its window, then drop the quick terminal
  -- over it, giving up after about five seconds
  hs.application.launchOrFocus("Ghostty")
  local attempts = 0
  local poll
  poll = hs.timer.doEvery(0.2, function()
    attempts = attempts + 1
    if ghosttyHasTerminal() then
      poll:stop()
      hs.osascript.applescript(quickTerminalScript)
    elseif attempts >= 25 then
      poll:stop()
    end
  end)
end


-- Add triggers
-----------------------------------------------
m.triggers = {}
m.triggers["Terminal Toggle"] = function()
  if m.config.terminal == "Ghostty quick terminal" then
    m.toggleGhosttyQuickTerminal()
  else
    m.toggleApp(m.config.terminal)
  end
end

----------------------------------------------------------------------------
return m
