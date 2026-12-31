const { describe, it, beforeEach, mock } = require("node:test")
const assert = require("node:assert/strict")
const { install, startModule } = require("./fake-hs.js")

let fake
let copyScreenText
beforeEach(() => {
  mock.restoreAll()
  mock.method(console, "error", () => {})
  fake = install()
  fake.runTask = async (_command, args) => { fake.files[args.at(-1)] = "image" }
  fake.recognizeText = async () => ({ text: "Error 42\nTry again" })
  copyScreenText = startModule("misc.screentext").triggers["Copy Screen Text"]
})

const copied = () => fake.named("copy").map(([text]) => text)
const lastAlert = () => fake.alerts.at(-1)?.message
const failWith = details => { fake.runTask = async () => { throw Object.assign(new Error("failed"), details) } }

describe("misc.screentext", () => {
  it("copies the text in the chosen area, with its line breaks", async () => {
    await copyScreenText()
    const [[command, args]] = fake.named("task")
    assert.equal(command, "/usr/sbin/screencapture")
    assert.ok(args.includes("-i"))
    assert.deepEqual(copied(), ["Error 42\nTry again"])
    assert.deepEqual(fake.files, {})
  })

  it("says so when there is no text there", async () => {
    fake.recognizeText = async () => ({ text: " \n" })
    await copyScreenText()
    assert.deepEqual(copied(), [])
    assert.equal(lastAlert(), "No text found there")
    assert.deepEqual(fake.files, {})
  })

  it("deletes the image and says so when the text cannot be read", async () => {
    fake.recognizeText = async () => { throw new Error("unreadable") }
    await copyScreenText()
    assert.deepEqual(copied(), [])
    assert.equal(lastAlert(), "Could not read text from the screen")
    assert.deepEqual(fake.files, {})
  })

  it("deletes a partial image and says so when the capture fails", async () => {
    fake.runTask = async (_command, args) => {
      fake.files[args.at(-1)] = "partial"
      throw Object.assign(new Error("failed"), { exitCode: 1, stderr: "could not create image" })
    }
    await copyScreenText()
    assert.deepEqual(copied(), [])
    assert.equal(lastAlert(), "Could not read text from the screen")
    assert.deepEqual(fake.files, {})
  })

  it("does nothing when cancelled, whichever way macOS reports it", async () => {
    fake.runTask = async () => ({ exitCode: 0, stdout: "", stderr: "" })
    await copyScreenText()
    failWith({ exitCode: 1, stderr: "" })
    await copyScreenText()
    assert.deepEqual(copied(), [])
    assert.equal(fake.alerts.length, 0)
  })

  it("asks for the Screen Recording permission before anything else", async () => {
    fake.isScreenRecordingAllowed = false
    await copyScreenText()
    assert.equal(fake.named("requestScreenRecording").length, 1)
    assert.equal(fake.named("task").length, 0)
  })

  it("waits for the shortcut's own keys to come up, as Control changes what is captured", async () => {
    fake.modifiers = ["ctrl", "alt", "cmd"]
    const capture = copyScreenText()
    await fake.runTimers()
    assert.equal(fake.named("task").length, 0)
    fake.modifiers = []
    await fake.runTimers()
    await capture
    assert.equal(copied().length, 1)
  })

  it("ignores a second press during a capture, then works again", async () => {
    await Promise.all([copyScreenText(), copyScreenText()])
    assert.equal(fake.named("task").length, 1)
    await copyScreenText()
    assert.equal(fake.named("task").length, 2)
  })
})
