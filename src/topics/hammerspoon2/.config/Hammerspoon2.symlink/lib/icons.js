const ICON_SIZE = 16

// A menu bar icon from assets/icons, drawn to suit light and dark menu bars
const menuIcon = path => {
  const image = HSImage.fromPath(hs.appinfo.configDir + "/assets/icons/" + path)
  if (!image) {
    console.warn("Missing icon: " + path)
    return null
  }
  image.size = new HSSize(ICON_SIZE, ICON_SIZE)
  image.template = true
  return image
}

module.exports = { menuIcon }
