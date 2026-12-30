// Find a screen from a hint: "x,y" counts screens from the primary one ("-1,0"
// is the screen to its left), anything else matches part of the screen's name
const POSITION = /^(-?\d+),(-?\d+)$/

const findScreen = hint => {
  const position = hint.match(POSITION)
  if (!position) return hs.screen.all().find(screen => screen.name.includes(hint)) ?? null

  let screen = hs.screen.primary()
  const walk = (steps, method) => {
    for (let step = 0; step < Math.abs(steps) && screen; step += 1) screen = screen[method]()
  }
  const [x, y] = [Number(position[1]), Number(position[2])]
  walk(x, x < 0 ? "toWest" : "toEast")
  walk(y, y < 0 ? "toNorth" : "toSouth")
  return screen
}

module.exports = { findScreen }
