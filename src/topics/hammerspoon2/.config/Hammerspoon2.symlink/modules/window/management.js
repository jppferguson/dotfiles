// Window management: halves and thirds, centre, maximise, fullscreen, screens
// and grid
const { showAlert } = require("../../lib/alert.js")
const { framesMatch, fractionOf, centredIn } = require("../../lib/frames.js")
const { cellFromFrame, frameFromCell, resizeCell, pushCell } = require("../../lib/grid.js")

const config = {
  animationDuration: 0.2,
  grid: { columns: 12, rows: 4 },
}

// Where each window was before it was centred or maximised, by window ID
const framesBefore = { centre: new Map(), maximise: new Map() }

const setFrame = (win, { x, y, w, h }) => { win.frame = new HSRect(x, y, w, h) }

const copyFrame = ({ x, y, w, h }) => ({ x, y, w, h })

// Run an action on the focused window, or say why nothing happened
const withWindow = action => () => {
  const win = hs.window.focusedWindow()
  if (!win?.frame || !win.screen) {
    showAlert("Can't move window")
    return
  }
  action(win, win.screen)
}

// Each press of a half shortcut takes the next of these shares of the screen
const CYCLE = [1 / 2, 1 / 3, 2 / 3]
// Allows for the last of a window's animation
const SETTLE_SECONDS = 0.1

const shareOfScreen = {
  left: share => ({ x: 0, y: 0, w: share, h: 1 }),
  right: share => ({ x: 1 - share, y: 0, w: share, h: 1 }),
  top: share => ({ x: 0, y: 0, w: 1, h: share }),
  bottom: share => ({ x: 0, y: 1 - share, w: 1, h: share }),
}

// What the last press asked of each window and where that left it, by window
// ID. A window that cannot be as small as a third ends up at some other size,
// which its frame alone would not show to be a step in the cycle
const lastPresses = new Map()

const cycleShare = edge => withWindow((win, screen) => {
  const frameFor = share => fractionOf(screen.frame, shareOfScreen[edge](share))
  const current = copyFrame(win.frame)
  const last = lastPresses.get(win.id)
  const isWhereLeft = last?.edge === edge && framesMatch(current, last.frame)
  const step = isWhereLeft ? last.step : CYCLE.findIndex(share => framesMatch(current, frameFor(share)))

  const press = { edge, step: (step + 1) % CYCLE.length }
  press.frame = frameFor(CYCLE[press.step])
  lastPresses.set(win.id, press)
  setFrame(win, press.frame)
  // While a window is animating its frame is where it is going, not where it
  // ends up, so look again afterwards
  hs.timer.doAfter(hs.window.animationDuration + SETTLE_SECONDS, () => {
    if (lastPresses.get(win.id) === press && win.frame) press.frame = copyFrame(win.frame)
  })
})

// Move to the target frame, or back to where the window was if already there
const toggleFrame = (history, targetFor) => withWindow((win, screen) => {
  const target = targetFor(win, screen)
  if (!framesMatch(win.frame, target)) {
    history.set(win.id, copyFrame(win.frame))
    setFrame(win, target)
  } else if (history.has(win.id)) {
    setFrame(win, history.get(win.id))
    history.delete(win.id)
  }
})

const moveToNextScreen = withWindow((win, screen) => {
  if (hs.screen.all().length < 2) {
    showAlert("There's only one monitor...")
    return
  }
  const next = screen.next()
  win.moveToScreen(next, { duration: 0 })
  showAlert("Next Monitor - " + next.name)
})

const resize = change => withWindow((win, screen) => {
  const cell = resizeCell[change](cellFromFrame(win.frame, screen.frame, config.grid), config.grid)
  setFrame(win, frameFromCell(cell, screen.frame, config.grid))
})

const push = direction => withWindow((win, screen) => {
  const { cell, nextScreen } = pushCell(cellFromFrame(win.frame, screen.frame, config.grid), direction, config.grid)
  let target = screen
  if (nextScreen) target = nextScreen === "east" ? screen.toEast() : screen.toSouth()
  if (target) setFrame(win, frameFromCell(cell, target.frame, config.grid))
})

const start = () => { hs.window.animationDuration = config.animationDuration }

const triggers = {
  "Window Toggle Center": toggleFrame(framesBefore.centre, (win, screen) => centredIn(screen.frame, win.frame)),
  "Window Toggle Maximise": toggleFrame(framesBefore.maximise, (_win, screen) => copyFrame(screen.frame)),
  "Window Toggle Fullscreen": withWindow(win => win.toggleFullscreen()),
  "Window Next Screen": moveToNextScreen,

  "Window Half Left": cycleShare("left"),
  "Window Half Right": cycleShare("right"),
  "Window Half Top": cycleShare("top"),
  "Window Half Bottom": cycleShare("bottom"),

  "Window Push Left": push("left"),
  "Window Push Right": push("right"),
  "Window Push Up": push("up"),
  "Window Push Down": push("down"),

  "Window Resize Thinner": resize("thinner"),
  "Window Resize Wider": resize("wider"),
  "Window Resize Taller": resize("taller"),
  "Window Resize Shorter": resize("shorter"),
}

module.exports = { config, triggers, start }
