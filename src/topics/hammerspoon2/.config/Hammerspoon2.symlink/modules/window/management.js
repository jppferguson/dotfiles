// Window management: halves, centre, maximise, fullscreen, screens and grid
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

const moveToFraction = fraction => withWindow((win, screen) => setFrame(win, fractionOf(screen.frame, fraction)))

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

  "Window Half Left": moveToFraction({ x: 0, y: 0, w: 0.5, h: 1 }),
  "Window Half Right": moveToFraction({ x: 0.5, y: 0, w: 0.5, h: 1 }),
  "Window Half Top": moveToFraction({ x: 0, y: 0, w: 1, h: 0.5 }),
  "Window Half Bottom": moveToFraction({ x: 0, y: 0.5, w: 1, h: 0.5 }),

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
