// Put windows back where they were when a set of screens returns, such as after
// undocking and docking again. Positions are kept in memory only, since window
// IDs do not outlive the app they belong to
const { framesMatch } = require("../../lib/frames.js")

const config = {
  // How often to note where windows are. A note counts only once this long has
  // passed without the screens changing, because macOS can move windows before
  // it reports the change. Keep it at five seconds or more
  recordSeconds: 10,
  // How long after the last change the new arrangement is taken as final
  settleSeconds: 2,
}

// Frames by window ID, for each arrangement of screens
const remembered = new Map()
let latest = null
let settling = null

const arrangement = () => hs.screen.all()
  .map(({ uuid, fullFrame: { x, y, w, h } }) => [uuid, x, y, w, h].join(" "))
  .sort()
  .join("|")

// macOS gives an ID of 0 or -1 when it cannot identify a window
const isInPlace = win =>
  win.id > 0 && win.isStandard && !win.isMinimized && !win.isFullscreen && win.frame !== null &&
  // Empty when macOS does not say which spaces a window is on
  (win.spaces.length === 0 || win.spaces.some(({ isCurrent }) => isCurrent))

const record = () => {
  if (settling) return
  const current = arrangement()
  if (latest?.arrangement === current) {
    remembered.set(current, new Map([...(remembered.get(current) ?? []), ...latest.frames]))
  }
  const frames = hs.window.allWindows().filter(isInPlace).map(({ id, frame: { x, y, w, h } }) => [id, { x, y, w, h }])
  latest = { arrangement: current, frames }
}

const putBack = (win, frame) => {
  const target = new HSRect(frame.x, frame.y, frame.w, frame.h)
  win.moveAndResize(target, 0)
  // Moving to another screen can cut a window down to the size of the old one
  if (win.frame && !framesMatch(win.frame, frame)) win.moveAndResize(target, 0)
}

const restore = () => {
  settling = null
  const frames = remembered.get(arrangement())
  if (!frames) return
  for (const win of hs.window.allWindows()) {
    if (frames.has(win.id) && isInPlace(win)) putBack(win, frames.get(win.id))
  }
}

const onScreensChanged = () => {
  latest = null
  settling?.stop()
  settling = hs.timer.doAfter(config.settleSeconds, restore)
}

const start = () => {
  hs.timer.doEvery(config.recordSeconds, record)
  hs.screen.on("change", onScreensChanged)
}

module.exports = { config, start }
