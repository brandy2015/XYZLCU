# Live mode, `hyper`, stream, and checked clicks

This note documents the development `hyper` speed tier, the resident frame stream, AX-checked clicks, and `xyzlcu live`. These commands are on `main` after this change; they are not a tagged release.

## Speed tier `hyper`

Profiles: `normal` / `fast` / `turbo` / `instant` / `hyper`.

`hyper` is the machine-speed tier above `instant`:

- hover, click hold, key hold, double-click gap, step delay, and drag step default to **0 ms**
- Unicode typing coalesces 64 UTF-16 units per event
- cursor and keyboard overlays are skipped so dispatch never waits on animation
- explicit `--hold` / `--delay` still override

Select it with `--speed hyper`, `XYZLCU_SPEED=hyper`, `xyzlcu speed set hyper`, or the Agent menu-bar switch. `xyzlcu speed get`, `xyzlcu status`, `xyzlcu serve --status`, and `xyzlcu doctor --mcp` report the active profile.

Guide mode, focus window locks, `--lane` isolation, background zero-focus-steal / zero-cursor-drift, and `--assert-no-contention` stay in force.

## Resident frame stream

```sh
xyzlcu stream start --fps 5 --quality 0.6 --window-id N
xyzlcu stream status
xyzlcu stream frame --stdout
xyzlcu stream stop
```

The daemon keeps an in-memory ring buffer (latest JPEG, timestamp, window bounds, sequence). Identical frames are skipped by perceptual hash. Default path writes nothing to disk.

MCP: `live_stream_start`, `live_stream_stop`, `live_stream_status`, `live_latest_frame`.

FPS is clamped to 2…10. `live_latest_frame` reads the ring buffer; it does not start a new screenshot.

## AX-checked clicks

Vision models often name the right control and miss its coordinates by 50–400 pt.

```sh
xyzlcu checked-click 120 80 --target Save --role AXButton --background --app Notes --max-drift-pt 400
xyzlcu click 120 80 --verify-target Save --app Notes
```

XYZLCU hit-tests the AX element at `(x, y)`. If the label matches, it clicks immediately. Otherwise it searches the window AX tree, then on-device OCR, and snaps to the verified center when the drift is within `--max-drift-pt` (default 400). The receipt includes `ok`, `snapped`, `axVerified`, `requestedPoint`, `actualPoint`, `driftPt`, `matchedLabel`, and `route`.

MCP: `checked_click`.

## `xyzlcu live`

```sh
export OPENAI_API_KEY=...          # or GEMINI_API_KEY
xyzlcu live --provider openai --fps 5 --quality 0.6 --max-duration 120 --background --app Notes
```

The local live loop reads frames from the stream, sends JPEG (and optional audio chunks) over WebSocket to the OpenAI Realtime API or Gemini Live API, and executes returned desktop actions against the resident daemon in `hyper` mode with AX-checked clicks.

Safety:

- abort on physical mouse movement or Esc×2
- sensitive labels (`Delete`, `Pay`, `密码`, …) refuse unless `--yes`
- API keys come only from the environment; they are never hardcoded
- Guide mode refuses `live` and `checked-click`

Linux `swift test` covers the ring buffer, change detector, snap policy, and protocol adapters. ScreenCaptureKit capture and live WebSocket sessions remain macOS runtime paths.
