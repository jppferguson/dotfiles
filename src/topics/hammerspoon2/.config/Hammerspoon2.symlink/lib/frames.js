// Frame arithmetic. Frames are plain {x, y, w, h} objects in screen points
const TOLERANCE = 20

const isClose = (a, b) => Math.abs(a - b) < TOLERANCE

// Apps such as terminals snap to whole characters, so edges only need to be near
const framesMatch = (a, b) =>
  isClose(a.x, b.x) && isClose(a.y, b.y) &&
  isClose(a.x + a.w, b.x + b.w) && isClose(a.y + a.h, b.y + b.h)

const fractionOf = (screen, { x, y, w, h }) => ({
  x: screen.x + screen.w * x,
  y: screen.y + screen.h * y,
  w: screen.w * w,
  h: screen.h * h,
})

const centredIn = (screen, { w, h }) => ({
  x: screen.x + (screen.w - w) / 2,
  y: screen.y + (screen.h - h) / 2,
  w,
  h,
})

module.exports = { framesMatch, fractionOf, centredIn }
