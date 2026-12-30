const DEFAULT_SECONDS = 2

const showAlert = (message, seconds = DEFAULT_SECONDS) => hs.ui.alert(message).duration(seconds).show()

module.exports = { showAlert }
