const { describe, it, beforeEach } = require("node:test")
const assert = require("node:assert/strict")
const { install, startModule } = require("./fake-hs.js")

let fake
let findMouse
beforeEach(() => {
  fake = install()
  findMouse = startModule("input.findmouse").triggers["Find Mouse Pointer"]
})

const centre = ({ frame }) => ({ x: frame.x + frame.w / 2, y: frame.y + frame.h / 2 })
const visible = () => fake.canvases.filter(({ isDestroyed }) => !isDestroyed)
const running = () => fake.timers.filter(({ isStopped }) => !isStopped)

describe("input.findmouse", () => {
  for (const [where, position] of [
    ["the main screen", { x: 300, y: 200 }],
    ["a screen to the left", { x: -900, y: 400 }],
    ["a screen above", { x: 500, y: -700 }],
  ]) {
    it(`draws a ring centred on the pointer on ${where}`, () => {
      fake.mouse = position
      findMouse()
      assert.deepEqual(centre(visible()[0]), position)
      const [{ center, radius, strokeWidth }] = visible()[0].elements
      assert.ok(center.x + radius + strokeWidth / 2 <= visible()[0].frame.w)
    })
  }

  it("follows the pointer, then goes and leaves nothing running", async () => {
    findMouse()
    fake.mouse = { x: 640, y: 480 }
    fake.tick(0.02)
    assert.deepEqual(centre(visible()[0]), { x: 640, y: 480 })
    await fake.runTimers()
    assert.equal(visible().length, 0)
    assert.equal(running().length, 0)
  })

  it("starts again, with one ring, when pressed again", () => {
    findMouse()
    const [firstEnd] = running().filter(({ repeats }) => !repeats)
    findMouse()
    assert.equal(visible().length, 1)
    assert.equal(firstEnd.isStopped, true)
    assert.equal(running().length, 2)
  })

  it("lets clicks through, and shows over full screen apps", () => {
    findMouse()
    assert.equal(visible()[0].ignoresMouse, true)
    assert.equal(visible()[0].activatesOnClick, false)
    assert.ok(visible()[0].behaviours.includes("fullScreenAuxiliary"))
  })
})
