// A chooser's width is a share of the screen, which is too wide on a big one.
// Work out the share again each time it opens, since the screen may differ
const showChooser = (chooser, { width, maxWidth }) => {
  const screen = hs.screen.main() ?? hs.screen.primary()
  chooser.width = screen ? Math.min(width, maxWidth / screen.frame.w) : width
  chooser.show()
}

module.exports = { showChooser }
