// Draw a ring around the mouse pointer for a moment, to find it on any screen
const FOLLOW_SECONDS = 0.02
const FADE_SECONDS = 0.3

const config = {
  // Sizes in points
  size: 180,
  thickness: 12,
  seconds: 2,
  colour: { red: 1, green: 0.8, blue: 0, alpha: 0.95 },
}

let ring = null

const corner = () => {
  const { x, y } = hs.mouse.absolutePosition()
  return { x: x - config.size / 2, y: y - config.size / 2 }
}

const remove = fadeSeconds => {
  if (!ring) return
  ring.follow.stop()
  ring.end.stop()
  ring.canvas.destroy(fadeSeconds)
  ring = null
}

const findMouse = () => {
  remove(0)
  const canvas = hs.canvas.create({ ...corner(), w: config.size, h: config.size })
    .appendElements([{
      type: "circle", action: "stroke", strokeColor: config.colour, strokeWidth: config.thickness,
      center: { x: config.size / 2, y: config.size / 2 }, radius: (config.size - config.thickness) / 2,
    }])
    .level("cursor")
    // Without these and clickActivating it stays behind a full screen app
    .behaviorList(["canJoinAllSpaces", "fullScreenAuxiliary"])
    .clickActivating(false)
    .ignoreMouseEvents(true)
    .show()
  ring = {
    canvas,
    follow: hs.timer.doEvery(FOLLOW_SECONDS, () => canvas.setTopLeft(corner())),
    end: hs.timer.doAfter(config.seconds, () => remove(FADE_SECONDS)),
  }
}

const triggers = { "Find Mouse Pointer": findMouse }

module.exports = { config, triggers }
