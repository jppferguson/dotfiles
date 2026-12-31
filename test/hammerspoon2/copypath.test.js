const { describe, it, beforeEach } = require("node:test")
const assert = require("node:assert/strict")
const { install, startModule } = require("./fake-hs.js")

let fake
let copyPath
beforeEach(() => {
  fake = install()
  copyPath = startModule("misc.copypath").triggers["Copy File Path"]
})

const copied = () => fake.named("copy").map(([text]) => text)
const lastAlert = () => fake.alerts.at(-1).message

describe("misc.copypath in Finder", () => {
  beforeEach(() => { fake.frontmostApp = fake.addApp({ name: "Finder", bundleID: "com.apple.finder" }) })
  const answer = result => { fake.scripts = () => ({ success: true, result, raw: "" }) }

  it("copies every selected item, one per line, without a slash after folders", async () => {
    answer(["/Users/me/My notes.txt", "/Users/me/Café/"])
    await copyPath()
    assert.deepEqual(copied(), ["/Users/me/My notes.txt\n/Users/me/Café"])
    assert.equal(lastAlert(), "Copied 2 paths")
  })

  it("falls back to the front window's folder", async () => {
    answer(["/"])
    await copyPath()
    assert.match(fake.named("applescript")[0][0], /if chosen is \{\} then set chosen to \{insertion location\}/)
    assert.deepEqual(copied(), ["/"])
  })

  it("explains a refused permission, and a view with no path", async () => {
    fake.scripts = () => ({ success: false, result: null, raw: "Not authorised to send Apple events to Finder. (-1743)" })
    await copyPath()
    assert.match(lastAlert(), /^Allow Hammerspoon to control Finder/)
    fake.scripts = () => ({ success: false, result: null, raw: "Can’t make insertion location into type alias. (-1700)" })
    await copyPath()
    assert.equal(lastAlert(), "Finder has no path to copy here")
    assert.deepEqual(copied(), [])
  })

  it("ignores a second press while Finder is answering, then works again", async () => {
    answer(["/tmp"])
    await Promise.all([copyPath(), copyPath()])
    assert.equal(copied().length, 1)
    await copyPath()
    assert.equal(copied().length, 2)
  })

  it("does not replace a path copied from another app while Finder was answering", async () => {
    answer(["/tmp"])
    const asked = copyPath()
    fake.frontmostApp = fake.addApp({ name: "Preview" })
    fake.focusedWindow = fake.createWindow({ frame: null, attributes: { AXDocument: "file:///newer.pdf" } })
    copyPath()
    await asked
    assert.deepEqual(copied(), ["/newer.pdf"])
  })

  it("says so when the clipboard cannot be written", async () => {
    answer(["/tmp"])
    fake.pasteboard.isWritable = false
    await copyPath()
    assert.equal(lastAlert(), "Could not copy the path")
  })
})

describe("misc.copypath in another app", () => {
  beforeEach(() => { fake.frontmostApp = fake.addApp({ name: "Preview" }) })
  const open = AXDocument => { fake.focusedWindow = fake.createWindow({ frame: null, attributes: { AXDocument } }) }

  it("copies the open document's path, decoded", () => {
    open("file:///Users/me/My%20caf%C3%A9%20100%25.pdf")
    copyPath()
    assert.deepEqual(copied(), ["/Users/me/My café 100%.pdf"])
  })

  for (const [what, url] of [["no document", undefined], ["a web address", "https://example.com/a.pdf"], ["a malformed address", "file:///Users/%E0%A4%A"]]) {
    it("leaves the clipboard alone for " + what, () => {
      open(url)
      copyPath()
      assert.deepEqual(copied(), [])
      assert.equal(lastAlert(), "This window does not say which file it has open")
    })
  }

  it("copes with no window at all", () => {
    copyPath()
    assert.equal(lastAlert(), "This window does not say which file it has open")
  })
})
