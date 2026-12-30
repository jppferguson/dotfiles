// Quick place to jot things down, one line each in ~/scratchpad.md. From
// https://github.com/scottcs/dot_hammerspoon/blob/master/.hammerspoon/modules/scratchpad.lua
const { showChooser } = require("../../lib/chooser.js")
const { menuIcon } = require("../../lib/icons.js")

const COMMANDS = [
  { text: "Append...", subText: "Append to Scratchpad", command: "append" },
  { text: "Edit", subText: "Edit Scratchpad", command: "edit" },
]

const config = {
  file: "~/scratchpad.md",
  // A share of the screen, up to a limit in points
  width: 0.6,
  maxWidth: 640,
  icon: "scratchpad/icon.pdf",
}

let chooser = null
let previousApp = null
// The chooser may clear its query before onSelect runs
let typed = ""

const filePath = () => config.file.replace(/^~/, hs.fs.homeDirectory())

const readLines = () => {
  const content = hs.fs.exists(filePath()) ? hs.fs.read(filePath()) ?? "" : ""
  return content.split(/\r?\n/).filter(line => line !== "")
}

const append = text => {
  if (text) hs.fs.append(filePath(), text + "\n")
}

const removeLine = removed => {
  const content = hs.fs.read(filePath())
  if (content === null) return
  hs.fs.write(filePath(), content.split("\n").filter(line => line.replace(/\r$/, "") !== removed).join("\n"))
}

const edit = () => {
  if (!hs.fs.exists(filePath())) hs.fs.write(filePath(), "")
  hs.task.create("/usr/bin/open", ["-t", filePath()]).start()
}

const onSelect = choice => {
  previousApp?.activate()
  previousApp = null
  if (choice?.command === "append") append(typed)
  if (choice?.command === "edit") edit()
  typed = ""
  chooser.query = ""
}

const toggle = () => {
  if (chooser.isVisible) {
    chooser.hide()
    return
  }
  previousApp = hs.application.frontmost()
  showChooser(chooser, config)
}

// Click a line to copy it, or Ctrl-click to remove it
const onLineClicked = line => {
  if (hs.eventtap.currentModifiers().includes("ctrl")) removeLine(line)
  else hs.pasteboard.writeString(line)
}

// Shift or Ctrl-click the icon to edit the file instead of listing it
const buildMenu = heldModifiers => {
  const isEditing = heldModifiers.includes("shift") || heldModifiers.includes("ctrl")
  if (isEditing) edit()
  const lines = isEditing ? [] : readLines()
  return [
    ...lines.map(line => ({ title: line, fn: () => onLineClicked(line) })),
    { title: "-" },
    { title: "Add Item", fn: toggle },
    { title: "Edit Scratchpad", fn: edit },
  ]
}

const start = () => {
  const menubar = hs.menubar.create(false, "scratchpad")
  menubar.setIcon(menuIcon(config.icon))
  menubar.setTooltip("Scratchpad")
  menubar.setMenu(buildMenu)

  chooser = hs.chooser.create()
  chooser.visibleRows = COMMANDS.length
  // A function, so typing a note does not filter the commands away
  chooser.setChoices(() => COMMANDS)
  chooser.onQueryChange = query => { typed = query }
  chooser.onSelect = onSelect
}

const triggers = { "Scratchpad Toggle": toggle }

module.exports = { config, triggers, start }
