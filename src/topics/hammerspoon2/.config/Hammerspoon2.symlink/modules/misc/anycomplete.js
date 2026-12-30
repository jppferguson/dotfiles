// Google's search suggestions as autocomplete anywhere. From
// https://github.com/andrewhampton/dotfiles/blob/master/hammerspoon/.hammerspoon/anycomplete.lua
const { showChooser } = require("../../lib/chooser.js")
const { typeText } = require("../../lib/typing.js")
const { wait } = require("../../lib/wait.js")

const ENDPOINT = "https://suggestqueries.google.com/complete/search?client=firefox&q="
const REFOCUS_SECONDS = 0.1

const config = {
  // A share of the screen, up to a limit in points
  width: 0.5,
  maxWidth: 640,
  colours: { background: "#1e1e1e", text: "#668099", subText: "#4d6680" },
}

const fetchSuggestions = async query => {
  const { body } = await hs.http.get(ENDPOINT + hs.http.encodeForQuery(query))
  const [, suggestions] = JSON.parse(body)
  return suggestions.map(text => ({ text }))
}

const complete = () => {
  const previousApp = hs.application.frontmost()
  const chooser = hs.chooser.create()
  let choices = []

  // A function rather than an array, which the chooser would filter again
  chooser.setChoices(() => choices)
  chooser.backgroundColor = HSColor.hex(config.colours.background)
  chooser.textColor = HSColor.hex(config.colours.text)
  chooser.subTextColor = HSColor.hex(config.colours.subText)

  chooser.onQueryChange = async query => {
    try {
      const suggestions = query ? await fetchSuggestions(query) : []
      // Replies can arrive out of order: drop any for an older query
      if (chooser.query !== query) return
      choices = suggestions
      chooser.refreshChoices()
    } catch (error) {
      console.warn("Anycomplete: " + error)
    }
  }

  chooser.onSelect = async choice => {
    previousApp?.activate()
    if (!choice) return
    await wait(REFOCUS_SECONDS)
    await typeText(choice.text)
  }

  showChooser(chooser, config)
}

const triggers = { "Anycomplete": complete }

module.exports = { config, triggers }
