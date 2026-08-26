# Android Risk Register — xterm2 5.2.0 / dartssh2 3.3.1

**Documentation:** [← Foundation Design](foundation-design.md) | [← README](README.md) | [Backlog →](backlog.md) | [← Root README](../README.md)

Every API below was read from the real package sources in `~/.pub-cache`, not from docs.
Ranked by **likelihood of biting before Friday**. Tier A breaks the vertical slice itself;
Tier C is explicitly "do not touch this week."

---

## TIER A — will bite while building the slice

### A1. Backspace silently does nothing on Gboard
**xterm2 · `TerminalView.deleteDetection`** (terminal_view.dart:203), default `false`.
In-source doc: *"Workaround to detect delete key for platforms and IMEs that does not emit
hardware delete event. Preferred on mobile platforms."* Gboard is such an IME. Typing works,
backspace no-ops — reads as "the app is broken" during a demo.
**Mitigation:** `deleteDetection: true`. One line. Do NOT change `keyboardType` off its
`TextInputType.emailAddress` default — that is a deliberate hack to kill autocorrect.
*Likelihood: certain. Cost: zero.*

### A2. Connect hangs forever on a mistyped host
**dartssh2 · `SSHClient(handshakeTimeout, authTimeout)`** (ssh_client.dart:225) — **both are
`Duration?` defaulting to `null`, i.e. no timeout.** `SSHSocket.connect(timeout:)` is separate.
You will mistype a LAN IP. TCP to a firewalled port + null handshake timeout = infinite
spinner, no error, no log line.
**Mitigation:** never construct `SSHClient` without all three timeouts. → interface change **R7**.
*Likelihood: certain during dev.*

### A3. First-layout resize race — PTY opens at 80×24 and stays there
**xterm2 · `Terminal.onResize` fires inside `performLayout()`** (ui/render.dart:364) on the
**first** pass, `autoResize` default `true`. **dartssh2 · `SSHPtyConfig(width: 80, height: 24)`**
(ssh_client.dart:59).
The session is built before `TerminalView` ever lays out, so the real first `onResize` fires
with nobody listening and is dropped (broadcast streams don't replay). Remote PTY stays 80×24
while the phone renders ~45 columns: wrap garbage, `htop`/`vim` at the wrong size. Structural,
not intermittent.
**Mitigation:** adapter always exposes latest `TerminalPort.geometry`; `start()` issues one
unconditional corrective `shell.resize(terminal.geometry)`. → **R8**, **R19**.
*Likelihood: certain.*

### A4. There is no Ctrl key on a phone — functional gap, not polish
**xterm2 · `Terminal.keyInput(TerminalKey key, {shift, alt, ctrl, superKey, capsLock, numLock,
type, text}) -> bool`** (terminal.dart:782); `TerminalKey` enum (core/input/keys.dart).
Without an accessory bar you cannot send Ctrl-C, Esc, Tab, or arrows: cannot exit `htop`,
cannot exit `vim`, no tab-completion, no shell history.
**Do not hand-roll escape bytes.** Under DECCKM application-cursor mode (which `vim` and `less`
enable) up-arrow is `ESC O A`, not `ESC [ A`. `keyInput` encodes against live terminal modes;
hardcoded bytes break inside exactly the programs you most want.
**Mitigation:** accessory bar → domain-typed `sendKey` backed by `keyInput`. → **R14**.
Minimum for Friday: Esc, Tab, Ctrl (sticky), ↑ ↓ ← →.
*Likelihood: certain the moment anything interactive runs.*

### A5. Keyboard show/hide causes a SIGWINCH storm
**xterm2 · `autoResize: true`** → `onResize` per layout pass; **dartssh2 ·
`SSHSession.resizeTerminal(width, height, [pixelWidth = 0, pixelHeight = 0])`**
(ssh_session.dart:92) — each call is a real channel request on the wire.
Android animates keyboard insets over ~250ms → burst of layout passes → burst of SIGWINCHs.
Full-screen TUIs redraw on every one: visible flicker, wasteful on a Pi over LTE.
**Mitigation:** trailing ~100–150ms debounce + drop-if-identical, inside
`DefaultTerminalSession`. Dedupe needs value equality → **R16**, **R17**.
*Likelihood: certain (every keyboard open).*

### A6. `SshExecResult.exitCode` typed non-null over a nullable source
**dartssh2 · `SSHSession.exitCode` is `int?`**, with `SSHSessionExitSignal? get exitSignal`
for the killed-by-signal case. A `kill -9`'d health check yields null.
**Mitigation:** → **R10**. Zero cost now; a baked-in type error later.

---

## TIER B — bites this week, after the slice works

### B1. Session torn down every time the screen locks
**Flutter · `AppLifecycleState` = detached, resumed, inactive, hidden, paused;
`AppLifecycleListener({onResume, onInactive, onHide, onShow, onPause, onRestart, onDetach, …})`.**
Android fires `hidden`/`paused` on **every** lock-screen and app-switch, not on termination.
The intuitive implementation ("close the connection on pause") means glancing at a
notification kills your shell.
**Mitigation:** only `onDetach` closes the socket. `onPause` may pause rendering, never the
transport. Never put teardown in `onStateChange`.

### B2. Zombie socket after Doze — and keepalive failures are silently swallowed
**dartssh2 · `keepAliveInterval` default `Duration(seconds: 10)`** (ssh_client.dart:243) drives
`SSHKeepAlive`, a `Timer.periodic` calling `ping()`. **Ping errors are caught and ignored**;
a drop surfaces only via `SSHClient.done`. `SSHSocket.connect` wraps a plain `dart:io` socket
in the app process — subject to Android Doze/process freeze; the package documents no
backgrounding handling.
Compounding: `Timer.periodic` doesn't fire reliably under Doze → keepalives stop → server
times out → socket dead. And because ping errors are swallowed, the UI still says "connected"
until the user's next keystroke fails.
**Mitigation:** drive `SshConnection.states` from `SSHClient.done`/`isClosed`, **never** from
keepalive success. On `onResume`, actively `await ping().timeout(...)` — awaiting it yourself
gets the error the timer discards. → **R9**.

### B3. No failure bucket for "server refused a PTY / out of channels"
**dartssh2 · `SSHChannelOpenError`** (server `MaxSessions` exhausted — common on a Pi with
three phones connected) and **`SSHChannelRequestError`** (`PermitTTY no`). Both currently
collapse to `UnknownSshFailure`, which tells 11pm-you nothing.
**Mitigation:** → **R6**, mapped in one exhaustive `switch`.

### B4. Bracketed paste makes quick-command buttons not execute
**xterm2 · `Terminal.paste(String)`** (terminal.dart:881) wraps in bracketed-paste when
enabled, vs **`Terminal.textInput(String)`** (:868).
bash 5.1+/readline enable bracketed paste by default, so a trailing `\n` sent via `paste()`
arrives as **literal text** — the command lands on the prompt and **does not run**. The
headline feature failing in the most confusing way available.
**Mitigation:** `sendCommand`/`sendText` → `writeInput`; only real clipboard → `pasteText`. → **R13**.

### B5. Host-key verification — see R22, promoted OUT of "deferred"
**dartssh2 · `ssh_transport.dart:1783`**: `onVerifyHostKey != null ? … : true`.
Null handler ⇒ **any host key accepted**, despite `disableHostkeyVerification` defaulting
`false`. Not TOFU-with-a-warning; no verification at all. Full detail and the ~20-line fix are
in `foundation-design.md` **R22**.

### B6. `SSHSession.close()` is `void` — `dispose()` can hang or throw
Completion is observable only via `done`. On a wedged socket (the Doze case) `done` may never
complete, so `dispose()` hangs → "app freezes when I hit back", expensive to debug late.
Worse, Riverpod's `ref.onDispose` **does not await** its callback, so a throw becomes an
unhandled async error with no stack pointing at your code.
**Mitigation:** `close()` then `done.timeout(2s, onTimeout: () {})`; `dispose()` idempotent and
non-throwing. → **R12**.

---

## TIER C — do NOT fix before Friday

- **IME composing text is uninspectable.** xterm2 tracks `_composingText` privately
  (terminal_view.dart:245), no public API. Tapping a quick command mid-composition (swipe
  typing, CJK IME) can interleave garbage. Cheap partial hedge if you're already in the file:
  `focusNode.unfocus()` before sending. Otherwise ignore — needs an upstream API.
- **Scrollback depth.** `Terminal.maxLines` defaults to 1000 (terminal.dart:366) — bounded, so
  no OOM risk. Only symptom is `docker logs` scrolling off. Bump to ~5000 someday.
- **Key-exchange isolate spawn.** dartssh2 3.3.1 (2026-08-19) *removed* the isolate offload
  from X25519/NIST KX because on memory-constrained Android the spawn delay let the server
  time out KX before `SSH_MSG_NEWKEYS`, surfacing as `SSHAuthAbortError` with a null reason
  (#226). **Already fixed — the entire mitigation is pinning `dartssh2: 3.3.1` and committing
  the lockfile. There is no device-side workaround to write.** Finite-field DH still offloads
  by design, so a very old server negotiating `diffie-hellman-group14` could in principle hit
  something similar; *if and only if* you see `SSHAuthAbortError` with a null `reason`,
  constrain `algorithms:` to prefer curve25519. Do not pre-emptively touch `algorithms`.
- **Auto-reconnect.** Adding it before the happy path is stable is how you lose Thursday.
- **Pixel dimensions.** `SSHPtyConfig(pixelWidth: 0, pixelHeight: 0)` and `resizeTerminal`'s
  optional pixel args — `TerminalGeometry` already carries them, pass through for free.
  Nothing on the roadmap (sixel/images) needs them.
- **Hardware keyboards.** `hardwareKeyboardOnly`, `shortcuts`, `onKeyEvent` exist for
  OTG/Bluetooth. Not a phone-first concern.

---

## Suggested three-day order
- **Wednesday:** A1, A2, A3, A6 + bake R7/R8/R10/R17 into the ports before any code exists.
- **Thursday:** A4 and A5 (the accessory bar is the difference between a demo and a toy),
  then B1, B6, and R22 (host keys).
- **Friday morning if it exists:** B2, B3.
- **Backlog:** all of Tier C, plus B4 (only matters once quick commands exist).
