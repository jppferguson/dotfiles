# Hammerspoon 2 migration

Status: approved by Jamie on 30 December 2026. Tickets: doto `2969f4b1` (research), `dbc47165` (the Lua tidy-up this replaces).

## Why

Hammerspoon 1 is archived and unmaintained, and its author recommends version 2. Version 2 is a separate app configured in JavaScript, so the config has to be rewritten. A trial on the MacBook Pro (macOS 27.4, Hammerspoon 2.0.1) passed on 30 December 2026: permissions, `§` shortcuts, moving a window, the Ghostty quick terminal and a symlinked config folder all work.

## Goals

- Every feature in the port list below works in Hammerspoon 2 with the same shortcuts.
- Every ported module has tests, run by `dot validate` and CI.
- Going back to version 1 takes one minute until it is removed.

Not goals: new features, porting saved state (toggles and clipboard history start empty), TypeScript, or setting up Hammerspoon on the Mac mini.

## Approaches

| Approach | Trade-off |
| --- | --- |
| **One branch, whole port, one switch-over (chosen)** | One large review, but no period where two apps share the shortcuts. Version 1 is a complete fallback |
| One feature at a time on `main` | Smaller steps, but each needs switching off in version 1 as it moves, for little extra safety |
| Replace the existing topic in place | Fewest files, but loses the fallback |

The branch has one commit per module, each with its tests, so it can still be reviewed in pieces.

## What gets ported

The rule is parity with what runs today. Anything already switched off, covered by macOS, or without an equivalent and rarely used is dropped or parked.

| Feature | Plan |
| --- | --- |
| Window management: halves, centre, maximise, fullscreen, next screen | Port |
| Window grid: push and resize | Rebuild on plain frame arithmetic (12 by 4 grid) |
| Terminal toggle (`Cmd+§`) | Port. iTerm stays the shared default; the MacBook Pro's local config sets the Ghostty quick terminal |
| Autohide, app screen placement | Port |
| AirPods mic fix, mute on headphone unplug, Spotify track | Port |
| Caffeine, child lock, menu bar manager | Port |
| Clipboard history, scratchpad, anycomplete | Port. Clipboard watches the pasteboard instead of hooking `Cmd+C`, and never records copies marked as passwords or temporary |
| Link routing to the last used browser | Port |
| Wi-Fi notifications and toggle | Port |
| Sleep and screensaver, date and time, console, reload, docs, paste unblocking | Port |
| Jiggler | Port using `hs.power.declareActivity()`, keeping the old keystroke only if chat apps still go idle |
| Keyboard help | Rebuild as a grouped panel, opened and closed with the same keys: the built-in `hs.hotkey.showHotkeys()` lists the keys but not what they do |
| Window hints | Parked: no equivalent in version 2 and rarely used. Revisit if one appears |
| Interactive grid overlay | Drop: no equivalent |
| Night shift | Drop: already excluded, macOS has it |
| Emoji Spoon and the Spoon plumbing | Drop the Spoon: `Ctrl+Alt+Cmd+E` now opens the macOS picker |
| Hazel folder rules | Drop: all four rules are off |
| Playground | Drop: test stub |

That is 20 modules ported (window hints and the grid overlay are parts of two of them) and four dropped: roughly 1,700 lines of JavaScript before tests (an estimate).

### Deliberate behaviour changes

- `Ctrl+Alt+Cmd+U` is bound to both Window Half Top and Child Lock Deactivate. It will unlock while the child lock is on, and do Half Top otherwise. It must keep unlocking: it is the only combination the lock lets through, and the one the lock screen shows. Tests cover both states.
- Centring uses the window's own screen. Today it ignores the screen's position, so it is wrong on a second display.
- The Hammerspoon Console shortcut opens the console but does not close it: version 2 cannot say whether it is open.
- Window shortcuts with no focused window show the "Can't move window" alert. Today they throw before reaching it.

## Structure

```text
src/topics/hammerspoon2/
  install.sh
  .config/Hammerspoon2.symlink/    linked to ~/.config/Hammerspoon2
    init.js                        loads the config, modules and shortcuts
    bindings.js                    shortcut table
    config.example.js              copied to config.js (gitignored) per machine
    init-local.example.js          copied to init-local.js (gitignored)
    modules/<area>/<name>.js
    lib/                           grid, screen lookup, shortcut binding, alerts
    assets/
test/hammerspoon2/                 tests and the fake hs
```

- Each module exports `{ config, triggers, start }`, the same shape as the Lua modules. Requiring a module does nothing by itself, so tests can load it safely.
- Calculations live in plain functions that take and return values. Only thin wrappers touch `hs`.
- `init.js` loads each module separately: one that fails logs an error and the rest still load.
- An excluded or included name that does not exist logs a warning and changes nothing else.

## Tests

Node's built-in runner (`node --test`), so the repo gains no `package.json` or dependencies. Node gets a new pin in `mise.toml`.

- **Calculations:** grid push and resize at every edge, halves, centring on a second screen, screen lookup.
- **Modules:** a small fake `hs` records calls, so each trigger is checked for what it asks Hammerspoon to do. Calling something the fake does not define fails the test.
- **Config:** every shortcut points at a real trigger, no two shortcuts share a key, exclusions work, and one broken module does not stop the rest.
- **Repo:** a new `js` check in `dot validate` runs `node --check` and the tests. The CI workflow lists its checks by name, so `js` is added there too.

The fake only proves our side. Permissions and Hammerspoon's own behaviour are checked by hand on the MacBook Pro.

## Other repo changes

- **Brewfile:** add `hammerspoon/tap/hammerspoon2` as a trusted cask, and update the guard in `test/brewfile-check.bats` that allows only one trusted entry. Keep `hammerspoon` for now. The Brewfile is shared, so the Mac mini is treated as it is for version 1: listed, but not set up.
- **Install:** `install.sh` installs the cask when the app is missing, with bats tests like version 1's.
- **Docs:** README, `AGENT_CONTEXT.md`, and the permission steps in `docs/machine-checklist.md`.

## Switching over

1. While the branch is in progress, point `~/.config/Hammerspoon2` on the MacBook Pro at the worktree. Quit version 1 while testing.
2. Jamie works through a checklist of every shortcut and automatic feature, including a fresh login: upstream issue 687 reports the config loading up to 15 seconds late.
3. Merge, run `dot symlink`, turn on launch at login for version 2 and turn it off for version 1.
4. Use it for a week. To go back, quit version 2 and open version 1; macOS may ask which app should handle links.
5. In a second ticket, remove the version 1 topic, its cask, and the Lua checks and tools. Check that links still open in the right browser.

## Risks

- **Version 2 is days old.** The fallback covers this.
- **Accessibility can fail to grant for some people** (upstream issue 686). It worked on the MacBook Pro.
- **Synthetic keystrokes are untested.** Permission is granted, but paste unblocking and anycomplete depend on them, so they are ported early.

## Tickets

1. **Port the config to Hammerspoon 2:** everything up to step 3 above.
2. **Remove Hammerspoon 1:** step 5, blocked until a week after the switch.

`dbc47165` closes as replaced by these, since the modules it would delete are simply not ported.

## Left to the builder

The shape of the fake `hs`, how the `lib` files divide, and the order of modules after the core and the keystroke features.
