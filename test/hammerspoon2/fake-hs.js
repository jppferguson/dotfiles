// A stand-in for Hammerspoon 2's global hs object. It records what the config
// asks for and lets a test fire events. Using anything it does not define
// throws, so a typo cannot pass a test.
const path = require("node:path")

const CONFIG_DIR = path.resolve(__dirname, "../../src/topics/hammerspoon2/.config/Hammerspoon2.symlink")

const strict = (name, members) => new Proxy(members, {
  get(target, property) {
    if (typeof property === "symbol" || property in target || property === "then") return target[property]
    throw new Error(`fake hs has no ${name}.${property}`)
  },
  set(target, property, value) {
    if (!(property in target)) throw new Error(`fake hs has no ${name}.${String(property)} to set`)
    target[property] = value
    return true
  },
})

class FakeRect {
  constructor(x, y, w, h) { Object.assign(this, { x, y, w, h }) }
}

const createFake = () => {
  const calls = []
  const record = (name, returns) => (...args) => {
    calls.push([name, ...args])
    return typeof returns === "function" ? returns(...args) : returns
  }

  const listeners = {}
  const emitter = module => (event, listener) => { (listeners[`${module}.${event}`] ??= []).push(listener) }

  const fake = {
    calls,
    alerts: [],
    hotkeys: [],
    timers: [],
    menubars: {},
    choosers: [],
    canvases: [],
    taps: [],
    settings: {},
    files: {},
    screens: [],
    mainScreen: null,
    apps: [],
    frontmostApp: null,
    focusedWindow: null,
    windows: [],
    modifiers: [],
    mouse: { x: 100, y: 100 },
    idleSeconds: 0,
    isTapAllowed: true,
    isTypingAllowed: true,
    isScreenRecordingAllowed: true,
    runTask: async () => ({ exitCode: 0, stdout: "", stderr: "" }),
    recognizeText: async () => ({ text: "" }),
    refusedKeys: [],
    preventedSleep: new Set(),
    pasteboard: { text: null, types: [], isWritable: true },
    audio: { input: null, output: null, inputs: [] },
    cameras: [],
    isCameraAllowed: true,
    wifi: { network: null, power: true, canSwitch: true },
    urlHandlers: { http: "com.apple.safari", https: "com.apple.safari" },
    unopenableBrowsers: [],
    scripts: () => ({ success: true, result: null, raw: "" }),
    httpGet: async () => ({ status: 200, body: "[]" }),
    voices: [],
    isPersonalVoiceAllowed: true,
    requestPersonalVoice: async () => fake.isPersonalVoiceAllowed,
    speak: async () => true,

    named: name => calls.filter(([called]) => called === name).map(([, ...args]) => args),
    emit: (event, ...args) => Promise.all((listeners[event] ?? []).map(listener => listener(...args))),
    press: combo => fake.hotkeys.find(hotkey => hotkey.combo === combo && hotkey.isEnabled)?.pressed(),
    release: combo => fake.hotkeys.find(hotkey => hotkey.combo === combo)?.released(),
    // Fire every one-off timer waiting now, letting promises settle in between
    async runTimers() {
      const due = fake.timers.filter(timer => !timer.repeats && !timer.isStopped)
      fake.timers = fake.timers.filter(timer => !due.includes(timer))
      for (const timer of due) await timer.callback()
      await new Promise(setImmediate)
    },
    tick: seconds => fake.timers
      .filter(timer => timer.repeats && timer.seconds === seconds && !timer.isStopped)
      .forEach(timer => timer.callback()),

    addScreen({ name, frame, ...neighbours }) {
      const screen = strict("screen", {
        id: fake.screens.length + 1, name, frame, uuid: "uuid of " + name, fullFrame: frame,
        next: () => fake.screens[(fake.screens.indexOf(screen) + 1) % fake.screens.length],
        toEast: () => null, toWest: () => null, toNorth: () => null, toSouth: () => null,
        ...neighbours,
      })
      fake.screens.push(screen)
      return screen
    },
    createWindow: ({ id = 1, frame, screen = fake.screens[0], attributes = {} }) => strict("window", {
      id, frame, screen, isStandard: true, isMinimized: false, isFullscreen: false, spaces: [],
      moveAndResize({ x, y, w, h }, duration) {
        calls.push(["moveAndResize", id, duration])
        this.frame = { x, y, w, h }
        return true
      },
      axElement: () => strict("element", { attributeValue: name => attributes[name] ?? null }),
      toggleFullscreen: record("toggleFullscreen", true),
      moveToScreen(target, options) {
        calls.push(["moveToScreen", target.name, options])
        return true
      },
    }),
    createElement: (attributes, children = []) => strict("element", {
      attributeValue: name => attributes[name] ?? null,
      children: () => children,
    }),
    addApp({ name, bundleID = name, mainWindow = null, isHidden = false, menuBar = null }) {
      const app = strict("application", {
        pid: fake.apps.length + 1, name, bundleID, mainWindow, isHidden,
        axElement: () => fake.createElement({ AXMenuBar: menuBar }),
        activate: record("activate " + name, true),
        hide: record("hide " + name),
      })
      fake.apps.push(app)
      return app
    },
    createAudioDevice({ uid, transportType = "built-in", canMute = true, isMuted = false }) {
      const muteListeners = new Set()
      const device = strict("audio device", {
        uid, transportType, name: uid + " microphone", volume: 0.5, isInUse: false,
        get inputMuted() { return isMuted },
        set inputMuted(muted) { if (canMute) isMuted = muted },
        muteListeners,
        on(event, listener) {
          if (event === "min") muteListeners.add(listener)
          else emitter("device")(event, listener)
        },
        off(event, listener) { muteListeners.delete(listener) },
        setDefaultInputDevice: record("setDefaultInputDevice " + uid, true),
      })
      return device
    },
    addCamera({ isInUse = false } = {}) {
      const camera = strict("camera", {
        isBusy: isInUse,
        get isInUse() {
          if (!fake.isCameraAllowed) throw new Error("camera.isInUse needs the Camera permission")
          return camera.isBusy
        },
      })
      fake.cameras.push(camera)
      return camera
    },
  }

  const createTimer = (seconds, callback, repeats) => {
    const timer = { seconds, callback, repeats, isStopped: false, stop() { timer.isStopped = true } }
    fake.timers.push(timer)
    return timer
  }

  const createAlert = message => {
    const alert = strict("alert", {
      message, seconds: null, isShowing: false,
      duration(seconds) { alert.seconds = seconds; return alert },
      show() { alert.isShowing = true; fake.alerts.push(alert); return alert },
      close() { alert.isShowing = false },
    })
    return alert
  }

  const createMenubar = (hidden, name) => {
    const item = strict("menubar", {
      title: null, icon: null, tooltip: null, menu: null, click: null, isShown: !hidden,
      setIcon(icon) { item.icon = icon },
      setTooltip(tooltip) { item.tooltip = tooltip },
      setClickCallback(callback) { item.click = callback },
      setMenu(menu) { item.menu = menu },
      hide() { item.isShown = false },
      show() { item.isShown = true },
    })
    fake.menubars[name] = item
    return item
  }

  const createChooser = () => {
    const chooser = strict("chooser", {
      choices: null, refreshes: 0, isVisible: false, query: "", placeholder: "Search...", width: 0.5, visibleRows: 10,
      backgroundColor: null, textColor: null, subTextColor: null, onSelect: null, onQueryChange: null,
      setChoices(choices) { chooser.choices = choices; return chooser },
      refreshChoices() { chooser.refreshes += 1; return chooser },
      show() { chooser.isVisible = true; return chooser },
      hide() { chooser.isVisible = false; return chooser },
    })
    fake.choosers.push(chooser)
    return chooser
  }

  const createCanvas = frame => {
    const canvas = strict("canvas", {
      frame, elements: [], isDestroyed: false, click: null, behaviours: [], ignoresMouse: false, activatesOnClick: true,
      appendElements(elements) { canvas.elements.push(...elements); return canvas },
      minimumTextSize: ({ textSize }, text) => ({ w: text.length * textSize * 0.6, h: textSize * 1.3 }),
      level: () => canvas,
      behaviorList(names) { canvas.behaviours = names; return canvas },
      clickActivating(isActivating) { canvas.activatesOnClick = isActivating; return canvas },
      ignoreMouseEvents(isIgnoring) { canvas.ignoresMouse = isIgnoring; return canvas },
      canvasMouseEvents(...flags) {
        if (flags.length < 4 || flags.some(flag => typeof flag !== "boolean")) throw new Error("canvasMouseEvents needs four flags")
        return canvas
      },
      mouseCallback(callback) { canvas.click = callback; return canvas },
      setTopLeft(point) { Object.assign(canvas.frame, point); return canvas },
      show: () => canvas,
      destroy() { canvas.isDestroyed = true },
    })
    fake.canvases.push(canvas)
    return canvas
  }

  const createTap = (types, callback) => {
    let isRunning = false
    const tap = strict("event tap", {
      types, callback,
      start() { isRunning = fake.isTapAllowed; return tap },
      stop() { isRunning = false; return tap },
      isEnabled: () => isRunning,
    })
    fake.taps.push(tap)
    return tap
  }

  const bindHotkey = (mods, key, pressed, released) => {
    const combo = [...mods, key].join("+")
    if (fake.refusedKeys.includes(combo)) return null
    const hotkey = strict("hotkey", {
      combo, pressed, released, isEnabled: true,
      enable() { hotkey.isEnabled = true; return true },
      disable() { hotkey.isEnabled = false },
    })
    fake.hotkeys.push(hotkey)
    return hotkey
  }

  fake.hs = strict("hs", {
    reload: record("reload"),
    openConsole: record("openConsole"),
    appinfo: strict("hs.appinfo", { configDir: CONFIG_DIR, bundleIdentifier: "net.tenshu.Hammerspoon-2" }),
    application: strict("hs.application", {
      on: emitter("application"),
      frontmost: () => fake.frontmostApp,
      matchingName: name => fake.apps.find(app => app.name === name) ?? null,
      matchingBundleID: bundleID => fake.apps.find(app => app.bundleID === bundleID) ?? null,
      launchOrFocus: record("launchOrFocus", Promise.resolve(true)),
    }),
    audiodevice: strict("hs.audiodevice", {
      on: emitter("audiodevice"),
      defaultInputDevice: () => fake.audio.input,
      defaultOutputDevice: () => fake.audio.output,
      allInputDevices: () => fake.audio.inputs,
    }),
    camera: strict("hs.camera", { all: () => fake.cameras }),
    canvas: strict("hs.canvas", { create: createCanvas }),
    chooser: strict("hs.chooser", { create: createChooser }),
    docs: strict("hs.docs", { show: record("docs.show") }),
    eventtap: strict("hs.eventtap", {
      consume: false,
      emit: true,
      eventTypes: strict("hs.eventtap.eventTypes", { keyDown: 10 }),
      addWatcher: createTap,
      removeWatcher: record("removeWatcher"),
      currentModifiers: () => fake.modifiers,
      keyStroke: record("keyStroke"),
      keyStrokesAsync: record("type", Promise.resolve()),
    }),
    fs: strict("hs.fs", {
      homeDirectory: () => "/home",
      tempDirectory: () => "/tmp/",
      deletePath: file => delete fake.files[file],
      exists: file => file in fake.files,
      read: file => fake.files[file] ?? null,
      write(file, content) { fake.files[file] = content; return true },
      append(file, content) { fake.files[file] = (fake.files[file] ?? "") + content; return true },
    }),
    hostinfo: strict("hs.hostinfo", { idleTime: () => fake.idleSeconds }),
    hotkey: strict("hs.hotkey", { bind: bindHotkey }),
    http: strict("hs.http", { get: url => fake.httpGet(url), encodeForQuery: encodeURIComponent }),
    keycodes: strict("hs.keycodes", { names: { 32: "u", 46: "m" } }),
    menubar: strict("hs.menubar", { create: createMenubar }),
    mouse: strict("hs.mouse", { absolutePosition: () => ({ ...fake.mouse }) }),
    notify: strict("hs.notify", { create: options => ({ send: () => calls.push(["notify", options]) }) }),
    ocr: strict("hs.ocr", { recognizeText: path => fake.recognizeText(path) }),
    osascript: strict("hs.osascript", {
      async applescript(source) {
        calls.push(["applescript", source])
        return fake.scripts(source)
      },
    }),
    pasteboard: strict("hs.pasteboard", {
      on: emitter("pasteboard"),
      readString: () => fake.pasteboard.text,
      types: () => fake.pasteboard.types,
      writeString: record("copy", () => fake.pasteboard.isWritable),
      clear: record("clearPasteboard"),
    }),
    permissions: strict("hs.permissions", {
      requestNotifications: record("requestNotifications", Promise.resolve(true)),
      checkCamera: () => fake.isCameraAllowed,
      requestCamera: record("requestCamera", () => Promise.resolve(fake.isCameraAllowed)),
      checkEventPosting: () => fake.isTypingAllowed,
      requestEventPosting: record("requestEventPosting"),
      checkScreenRecording: () => fake.isScreenRecordingAllowed,
      requestScreenRecording: record("requestScreenRecording"),
      checkLocation: () => true,
      requestLocation: record("requestLocation", Promise.resolve(true)),
      checkPersonalVoice: () => fake.isPersonalVoiceAllowed,
      requestPersonalVoice: record("requestPersonalVoice", () => fake.requestPersonalVoice()),
    }),
    power: strict("hs.power", {
      isSleepPrevented: type => fake.preventedSleep.has(type),
      preventSleep: type => Boolean(fake.preventedSleep.add(type)),
      allowSleep: type => fake.preventedSleep.delete(type),
      declareActivity: record("declareActivity"),
      lockScreen: record("lockScreen"),
      systemSleep: record("systemSleep"),
      startScreensaver: record("startScreensaver"),
    }),
    screen: strict("hs.screen", {
      on: emitter("screen"),
      all: () => fake.screens,
      primary: () => fake.screens[0] ?? null,
      main: () => fake.mainScreen ?? fake.screens[0] ?? null,
    }),
    speech: strict("hs.speech", {
      voices: () => fake.voices,
      speak: record("speak", (...args) => fake.speak(...args)),
      stop: record("stopSpeaking"),
    }),
    task: strict("hs.task", {
      create: (launchPath, args) => ({ start: () => calls.push(["task", launchPath, args]) }),
      runAsync(launchPath, args) {
        calls.push(["task", launchPath, args])
        return fake.runTask(launchPath, args)
      },
    }),
    timer: strict("hs.timer", {
      doAfter: (seconds, callback) => createTimer(seconds, callback, false),
      doEvery: (seconds, callback) => createTimer(seconds, callback, true),
    }),
    ui: strict("hs.ui", { alert: createAlert }),
    urlevent: strict("hs.urlevent", {
      httpCallback: null,
      getDefaultHandler: scheme => fake.urlHandlers[scheme],
      setDefaultHandler: record("setDefaultHandler", true),
      openURLWithBundle: record("openURL", (_url, browser) => !fake.unopenableBrowsers.includes(browser)),
    }),
    userdefaults: strict("hs.userdefaults", {
      get: key => fake.settings[key] ?? null,
      set(key, value) { fake.settings[key] = value },
    }),
    wifi: strict("hs.wifi", {
      on: emitter("wifi"),
      currentNetwork: () => fake.wifi.network,
      interfaceDetails: () => ({ power: fake.wifi.power }),
      setPower: record("setWifiPower", () => fake.wifi.canSwitch),
    }),
    window: strict("hs.window", {
      animationDuration: 0.2,
      allWindows: () => fake.windows,
      focusedWindow: () => fake.focusedWindow,
      maximize: record("maximize", true),
    }),
  })
  return fake
}

// Install a fresh fake and forget every loaded config file, so each test
// starts from a newly launched Hammerspoon
const install = () => {
  const fake = createFake()
  for (const file of Object.keys(require.cache)) {
    if (file.startsWith(CONFIG_DIR)) delete require.cache[file]
  }
  globalThis.hs = fake.hs
  globalThis.HSRect = FakeRect
  globalThis.HSSize = class { constructor(w, h) { Object.assign(this, { w, h }) } }
  globalThis.HSColor = { hex: value => value }
  globalThis.HSImage = {
    fromPath: file => ({ file: path.relative(CONFIG_DIR, file) }),
    fromSymbol: symbol => ({ symbol }),
  }
  return fake
}

const load = file => require(path.join(CONFIG_DIR, file))

// Load one module and start it, as lib/boot.js does
const startModule = (name, context = { modules: {}, shortcuts: [] }) => {
  const module = load("modules/" + name.replace(".", "/"))
  module.start?.(context)
  return module
}

module.exports = { CONFIG_DIR, install, load, startModule }
