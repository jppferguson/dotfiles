const wait = seconds => new Promise(resolve => { hs.timer.doAfter(seconds, resolve) })

module.exports = { wait }
