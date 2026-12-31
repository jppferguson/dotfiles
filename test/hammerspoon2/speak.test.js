const { describe, it, beforeEach, mock } = require("node:test")
const assert = require("node:assert/strict")
const { install, load, startModule } = require("./fake-hs.js")

const OTHER = { identifier: "daniel", name: "Daniel", isPersonalVoice: false }
const FIRST = { identifier: "personal-1", name: "Jamie", isPersonalVoice: true }
const SECOND = { identifier: "personal-2", name: "Jamie Quiet", isPersonalVoice: true }

let fake
let toggle
let chooser
beforeEach(() => {
  mock.restoreAll()
  mock.method(console, "error", () => {})
  fake = install()
  fake.voices = [OTHER, FIRST, SECOND]
  toggle = startModule("misc.speak").triggers["Speak Text"]
  chooser = fake.choosers[0]
})

const lastAlert = () => fake.alerts.at(-1)?.message
const enter = async text => {
  await toggle()
  chooser.onQueryChange(text)
  // The real chooser hides itself before calling onSelect
  chooser.hide()
  await chooser.onSelect(chooser.choices()[0])
}

describe("misc.speak", () => {
  it("speaks what was typed in the first Personal Voice and returns focus", async () => {
    fake.frontmostApp = fake.addApp({ name: "Editor" })
    await enter(" Hello there ")
    assert.deepEqual(fake.named("speak"), [["Hello there", { voice: "personal-1" }]])
    assert.equal(fake.named("activate Editor").length, 1)
  })

  it("uses the Personal Voice named in the config", async () => {
    load("modules/misc/speak").config.voice = "Jamie Quiet"
    await enter("Hello")
    assert.deepEqual(fake.named("speak"), [["Hello", { voice: "personal-2" }]])
  })

  it("says so when the named voice is not a Personal Voice", async () => {
    load("modules/misc/speak").config.voice = "Daniel"
    await toggle()
    assert.equal(chooser.isVisible, false)
    assert.equal(lastAlert(), "No Personal Voice called Daniel")
  })

  it("says nothing when dismissed or left empty", async () => {
    await toggle()
    chooser.onQueryChange("Hello")
    await chooser.onSelect(null)
    await enter("  ")
    assert.deepEqual(fake.named("speak"), [])
  })

  it("does not repeat the last text when nothing new is typed", async () => {
    await toggle()
    chooser.onQueryChange("Hello")
    await toggle()
    await toggle()
    assert.equal(chooser.query, "")
    await chooser.onSelect(chooser.choices()[0])
    assert.deepEqual(fake.named("speak"), [])
  })

  it("stops speaking when it opens, and closes with the same shortcut", async () => {
    await toggle()
    assert.equal(chooser.isVisible, true)
    assert.equal(fake.named("stopSpeaking").length, 1)
    await toggle()
    assert.equal(chooser.isVisible, false)
    assert.equal(fake.named("stopSpeaking").length, 1)
  })

  it("asks for permission once, then opens", async () => {
    fake.isPersonalVoiceAllowed = false
    let answer
    fake.requestPersonalVoice = () => new Promise(resolve => { answer = resolve })
    const opening = toggle()
    await toggle()
    assert.equal(fake.named("requestPersonalVoice").length, 1)
    assert.equal(chooser.isVisible, false)
    answer(true)
    await opening
    assert.equal(chooser.isVisible, true)
  })

  it("explains a refusal, and asks again next time", async () => {
    fake.isPersonalVoiceAllowed = false
    await toggle()
    await toggle()
    assert.equal(chooser.isVisible, false)
    assert.equal(lastAlert(), "Allow Hammerspoon to use your Personal Voice in Accessibility settings")
    assert.equal(fake.named("requestPersonalVoice").length, 2)
  })

  it("says so when there is no Personal Voice", async () => {
    fake.voices = [OTHER]
    await toggle()
    assert.equal(chooser.isVisible, false)
    assert.equal(lastAlert(), "Create a Personal Voice in Accessibility settings first")
  })

  it("says so when speaking fails", async () => {
    fake.speak = async () => { throw new Error("unknown voice") }
    await enter("Hello")
    assert.equal(lastAlert(), "Could not speak the text")
  })
})
