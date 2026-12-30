const { showAlert } = require("../../lib/alert.js")

const showDateAndTime = () => {
  const now = new Date()
  const time = [now.getHours(), now.getMinutes()].map(part => String(part).padStart(2, "0")).join(":")
  const date = now.toLocaleDateString("en-GB", { day: "numeric", month: "long", year: "numeric" })
  showAlert(`It's ${time} on ${date}`)
}

const triggers = { "Show Date And Time": showDateAndTime }

module.exports = { triggers }
