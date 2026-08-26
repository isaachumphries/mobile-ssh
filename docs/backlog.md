# Deferred Backlog — plan.md item 5

**Documentation:** [← Foundation Design](foundation-design.md) | [← Android Risks](android-risks.md) | [← README](README.md) | [← Root README](../README.md)

Work deliberately left out of the vertical slice. Every item names a path that
exists today, or the exact path to create. Ordered by **dependency on the
foundation**, not by value: Tier 0 blocks the most, Tier 4 blocks nothing.

**Legend** — `ADD` = no existing signature changes. **`CHANGE`** = modifies a
shipped signature or contract. Changes are the expensive ones.

See also: [foundation-design.md](foundation-design.md) (the design, R1–R24) and
[android-risks.md](android-risks.md) (Tier A/B/C hazards).

---

## Two cross-cutting facts to read first

**`sendCommand` takes a `String`, not a `QuickCommand`.**
`lib/domain/session/terminal_session.dart` declares
`Future<void> sendCommand(String command)`, implemented in
`default_terminal_session.dart` as `sendText('$command\n')` and routed to the
non-bracketed path (R13). **This is right and should not change.** `QuickCommand`
is a presentation concept (label, icon, destructive flag); pushing it into
`domain/session/` would make the session depend on a model it does not use and
drag icon/label concerns into the one file meant to stay pure I/O wiring.
Consequence: **items 8, 9 and 10 are pure ADDs.**

**`ServerRepository` does not exist yet.** The only ports today are
`CredentialStore`/`CredentialResolver` and `HostKeyStore`. `ServerProfile` is
already serializable and secret-free, so the model side is done — but nothing
persists it. Items 5, 6, 7, 11 and 12 block on item 1.

---

## TIER 0 — Load-bearing. Nothing in Tier 1 starts until these land.

### 1. `ServerRepository` port + secure-storage implementation
- `lib/domain/ports/server_repository.dart` **(NEW)**
- `lib/data/storage/secure_server_repository.dart` **(NEW)**
- `lib/core/ids.dart` **(NEW — `lib/core/` does not exist yet)**
- `lib/app/providers.dart` **(MODIFY — add `serverRepositoryProvider`)**
- **Hangs off:** `ServerProfile`. **Type:** ADD. **Blocks:** 5, 6, 7, 11, 12.
- Shape: `getAll()`, `getById(String)`, `watchAll()`, `upsert(ServerProfile)`,
  `delete(String)`. One JSON blob under a single secure-storage key is fine.
- **Id generation is currently duplicated and private:**
  `InMemoryCredentialStore._newId()` is the only generator in the repo. Extract
  it to `lib/core/ids.dart` rather than writing a second one.
- **Watch out:** `ConnectScreen` hardcodes `id: 'manual'` and `SessionRegistry`
  keys its maps by `profile.id`. Once saved servers have real ids, every ad-hoc
  connection needs a unique id or two servers collide on one registry slot.

### 2. `SecureCredentialStore` — persisted credentials, and the eviction conflict
- `lib/data/storage/secure_credential_store.dart` **(NEW)**
- `lib/app/providers.dart` **(MODIFY — swap the in-memory backing store)**
- `lib/features/terminal/view/terminal_screen.dart` **(MODIFY — `_evictCredentials`)**
- **Hangs off:** `CredentialStore`/`CredentialResolver`, which need **no change**.
- **Type:** ADD for the store. **CHANGE** for the eviction policy. **Blocks:** 5, 6, 13.
- **The conflict, plainly:** `_evictCredentials()` deletes credential refs right
  after a successful connect. That is deliberate and correct for a one-shot manual
  connection. But a *saved* server whose entire point is "reconnect without
  retyping" must **not** be evicted. Cheapest fix: make eviction the caller's
  decision and call it only from the ad-hoc path, rather than universally.
- **Test to extend:** `test/app/credential_isolation_test.dart` — the facade
  downcast defence must still hold when the backing object changes.

### 3. `SessionRegistry` observability
- `lib/domain/session/session_registry.dart` **(MODIFY)**
- **Type:** **CHANGE** — additive members on a class both `providers.dart` and
  `terminal_screen.dart` consume. **Blocks:** 5, 7, 11.
- Three gaps, all found by asking what the dashboard needs:
  1. **No way to enumerate live sessions.** Only `sessionFor(String)` exists and
     `_sessions` is private. Add `Iterable<String> get activeServerIds` plus a
     change stream to rebuild on.
  2. **`_connections` has no accessor.** Health polling needs
     `SshConnection.exec()`, currently unreachable. Add `connectionFor(String)`.
  3. **`acquire()` requires a `TerminalPort`.** Online/offline checks want a
     connection with no terminal and no shell. Decide between a terminal-less
     `probe()` path and the health service holding its own `SshConnector`
     *before* writing item 7.

---

## TIER 1 — Sits directly on Tier 0.

### 4. Router + app shell
- `lib/app/app.dart` **(NEW)**, `lib/app/router.dart` **(NEW)**
- `lib/main.dart` **(MODIFY — `home:` becomes the dashboard)**
- **Type:** ADD + a one-line CHANGE. **Needs:** item 5.
- `TerminalScreen` takes a `ServerProfile` object, not an id. Passing the object
  through route arguments works today and needs no change.

### 5. Multi-server dashboard UI *(plan.md 5.1)*
- `lib/features/servers/view/server_list_screen.dart` **(NEW — dir does not exist)**
- `lib/features/servers/widgets/server_tile.dart` **(NEW)**
- `lib/features/servers/state/server_list_provider.dart` **(NEW)**
- **Hangs off:** `ServerRepository.watchAll()` (1) + `SessionRegistry.activeServerIds` (3).
- **Type:** ADD. **Needs 1 and 3** — the list body is server records, the
  connected badge is registry state.
- First screen needing real feature providers. `TerminalScreen` holds its state in
  local fields; that is fine for one screen — **do not retrofit it for symmetry.**

### 6. Saved-server CRUD *(plan.md 5.2)*
- `lib/features/servers/view/server_form_screen.dart` **(NEW)**
- `lib/features/terminal/view/connect_screen.dart` **(MODIFY or retire)**
- **Type:** ADD. **Needs 1 and 2** — saving a server whose password is evicted
  seconds later is a server you cannot reconnect to.
- `ConnectScreen` is already ~90% of the add-server form, with correct credential
  handling. **Lift it rather than rewriting**, and keep the controller clearing:
  `Secret.wipe()` cannot reach the `String` inside a `TextEditingController`.
- Delete must also delete the profile's `CredentialRef`s or secure storage
  accumulates orphans. The ref-extraction `switch` already exists in
  `terminal_screen.dart` — move it somewhere reusable.

### 7. Online/offline status checks *(plan.md 5.5)*
- `lib/features/servers/state/server_health_provider.dart` **(NEW)**
- `lib/domain/health/server_health.dart` **(NEW)**
- **Hangs off:** `SshConnection.exec()` and `ping()`. **Type:** ADD. **Needs 1 and 3.**
- Two distinct notions of "online", not interchangeable: `ping()` probes an
  *already-open* connection (it exists because dartssh2 swallows keepalive
  errors); a never-connected server needs a full `connect()` handshake. Do not
  collapse both into one boolean.
- Poll interval must respect `AppLifecycleListener` (item 11) — polling every 30s
  from a backgrounded app is the fastest route to a battery complaint.

---

## TIER 2 — Purely additive on the existing session. Any time, any order.

### 8. Preset command buttons *(plan.md 5.3)*
- `lib/features/terminal/commands/quick_commands.dart` **(NEW — dir does not exist)**
- `lib/domain/models/quick_command.dart` **(NEW)**
- `lib/features/terminal/widgets/quick_command_bar.dart` **(NEW)**
- `lib/features/terminal/view/terminal_screen.dart` **(MODIFY — one widget in the
  `Column`, beside `KeyAccessoryBar`)**
- **Hangs off:** `TerminalSession.sendCommand(String)` — **already implemented.**
- **Type:** pure ADD.
- This catalog file is the design's findability answer: adding `docker ps` is one
  const entry, because the bar maps over the list and execution goes through the
  existing `sendCommand`. Seed with plan.md's four: `df -h`, `uptime`,
  `docker ps`, `free -h`.
- **R13 is already satisfied** — `sendCommand` routes to non-bracketed input, so
  the trailing `\n` is a real Enter. Do **not** "optimise" this to `pasteText`:
  under bash 5.1+ bracketed paste the command lands on the prompt and never runs.
- Copy the `KeyAccessoryBar` structure — a horizontal `ListView` of chips,
  already proven on screen.

### 9. Destructive actions behind confirmation *(plan.md 5.4)*
- `lib/features/terminal/widgets/confirm_command_dialog.dart` **(NEW)**
- `lib/features/terminal/widgets/quick_command_bar.dart` **(MODIFY — gate on `destructive`)**
- **Type:** pure ADD. **Needs 8 only.**
- Reuse the dialog shape from `TerminalScreen._confirmHostKey`:
  `barrierDismissible: false` with a `?? false` fail-closed default. Do not
  invent a second pattern.
- **Expected downstream:** `sudo reboot` kills the connection; the session emits
  `SessionClosed` and the status chip reads "closed". That is correct and needs
  no code — but it is exactly what makes item 13 tempting. Resist.

### 10. Command output capture / non-interactive results
- `lib/features/terminal/state/` **(NEW dir)** if it needs its own provider
- **Hangs off:** `SshConnection.exec()`. **Type:** ADD. **Needs 3** to reach the connection.
- Optional. Only worth it to render `docker ps` as a table rather than terminal
  text. Item 8 works fully without it.

### 11. `AppLifecycleListener` wiring *(risks B1)*
- `lib/app/app.dart` **(NEW, or MODIFY once item 4 lands)**
- **Hangs off:** `SessionRegistry.disposeAll()` — exists, no change. **Type:** pure ADD.
- **There is no `AppLifecycleListener` anywhere in `lib/` today.**
- **The whole rule:** only `onDetach` closes sockets. Android fires
  `hidden`/`paused` on every lock-screen and app-switch, so teardown there kills
  the shell every time a notification arrives. Never put teardown in
  `onStateChange`.

### 12. Doze / zombie-socket detection on resume *(risks B2)*
- `lib/app/app.dart` **(MODIFY — the `onResume` callback from item 11)**
- **Hangs off:** `SshConnection.ping()` and `isClosed` — both already implemented
  for exactly this. **Type:** pure ADD. **Needs 11 and 3.**
- On resume, `await ping().timeout(...)` per live connection. Liveness is already
  correctly driven off `_client.done` rather than keepalive success; the resume
  probe is the missing half, catching the socket Doze killed while
  `Timer.periodic` was frozen.

---

## TIER 3 — Hardening. Each requires a CHANGE to shipped code.

### 13. Auto-reconnect
- `lib/domain/ports/ssh_connection.dart` **(MODIFY — add `reconnecting` to `SshConnectionStatus`)**
- `lib/domain/session/session_registry.dart` **(MODIFY)**
- `lib/domain/session/terminal_session_state.dart` **(MODIFY, likely)**
- **Type:** **CHANGE**, the most invasive item here — `SshConnectionStatus` is
  switched on across the UI. **Needs 2 and 3.**
- **The credential tension, explicitly:** credentials are deleted after a
  successful connect, so a silent reconnect **cannot** re-resolve them and **must
  re-prompt**. That is the documented, intended tradeoff. Either accept the
  re-prompt, or make item 2's persisted store the reconnect path for saved
  servers only. Decide *before* writing reconnect logic or you write it twice.
- A reconnect opens a **new PTY**: scrollback and any running process are gone.
  Say so in the UI rather than pretending the session resumed.

### 14. Full known-hosts management
- `lib/domain/ports/host_key_store.dart` **(MODIFY — add `all()` and `remove(String)`)**
- `lib/features/settings/view/known_hosts_screen.dart` **(NEW — dir does not exist)**
- **Type:** **CHANGE** to a shipped port.
- TOFU verification already ships and works, so this is *management UI*, not
  security work. Today a legitimate server rekey is unrecoverable without
  clearing app data — that is the real user-facing gap.

### 15. Architecture test coverage for new folders
- `test/architecture_test.dart` **(MODIFY)**
- The xterm2 assertion is a *count* (`<= 2`), not a path allowlist. Tighten it
  once `features/` grows.
- The `ServerProfile` sentinel test greps source text; add a real round-trip
  assertion (`jsonEncode(profile)` contains no known secret) once
  `SecureServerRepository` exists. A grep cannot see a field added via a mixin.

---

## TIER 4 — Do not touch unless it actually bites.

Carried from [android-risks.md](android-risks.md) Tier C so they are not lost:

- **Scrollback depth** — `Terminal.maxLines` is set to 5000 in
  `lib/data/terminal/xterm2_terminal_adapter.dart`. Bounded, no OOM risk.
- **IME composing text** — `focusNode.unfocus()` before sending, in
  `quick_command_bar.dart` (item 8). One line, hedges garbled swipe/CJK input.
  Cannot be fixed properly without an upstream xterm2 API.
- **Pixel dimensions** — already plumbed end to end. Nothing on the roadmap needs
  them. Zero attention.
- **KX algorithm pinning** — the mitigation is `dartssh2: 3.3.1` pinned with the
  lockfile committed. No device-side workaround exists. Touch `algorithms:` if
  and only if you observe `SSHAuthAbortError` with a null `reason`.
- **Hardware keyboards** — `hardwareKeyboardOnly`, `shortcuts`, `onKeyEvent` in
  `terminal_surface.dart`. Not phone-first.

---

## Suggested order at 11pm

**8 → 9** first: pure ADDs, no foundation work, and they deliver plan.md's
headline feature against a session method that already exists. Then **1 → 2 → 3**
as one block (they interlock; splitting them means touching `providers.dart`
three times). Then **5 → 6**, then **11 → 12** (cheap, and item 7 wants them),
then **7**. Leave **13** last.
