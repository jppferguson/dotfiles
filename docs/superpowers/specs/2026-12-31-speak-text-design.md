# Speak typed text in a Personal Voice

Status: approved by Jamie on 31 December 2026.

## Why

Type something and have the Mac say it out loud in Jamie's own voice, from a shortcut like the rest of the Hammerspoon 2 config.

Not goals: sending the speech into calls (callers hear only what the microphone picks up), history, or falling back to another voice.

## Approaches

| Approach | Trade-off |
| --- | --- |
| **Hammerspoon 2's chooser and `hs.speech` (chosen)** | Looks and behaves like the scratchpad, and needs nothing else installed |
| macOS Live Speech | Built in, but a separate window that does not match the other shortcuts |

## Behaviour

- `Ctrl+Alt+Cmd+B` opens a one-row box the size of the scratchpad's. `P` was the first choice, but Alfred's clipboard history uses it.
- Return speaks the text, closes the box and returns to the previous app. Escape or the shortcut again closes it silently.
- Opening the box stops anything still being spoken.
- It uses the first Personal Voice, or the one named by `voice` in `config.js`.
- macOS asks for permission on first use. Without permission or a Personal Voice, an alert says why.
- What is typed is never saved.
