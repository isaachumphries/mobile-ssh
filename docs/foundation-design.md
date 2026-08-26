# Foundation Design — plan.md items 1–3

**Documentation:** [← README](README.md) | [Android Risks →](android-risks.md) | [Backlog →](backlog.md) | [← Root README](../README.md)

STATUS: REVIEWED v2. No code written. Design only.
Reviewed by: architecture, security, and Flutter/Dart passes. All package APIs cited
below were verified against the real sources in ~/.pub-cache (xterm2 5.2.0,
dartssh2 3.3.1, Flutter 3.47.1), not from documentation or memory.
Changes marked [R#] came out of review; rationale is in "Review resolutions" at the end.

Layering rule: `domain/` may not import any package that isn't pure Dart core.
That single rule is what makes xterm2 and dartssh2 swappable.

## (a) Folder / module structure

```
lib/
├── main.dart                        # runApp + ProviderScope, nothing else
├── app/
│   ├── app.dart                     # MaterialApp, theme, routes
│   ├── router.dart                  # named routes + arguments
│   └── providers.dart               # root DI: repositories, stores, connector wiring
├── core/                            # tiny cross-cutting helpers, no domain knowledge
│   ├── result.dart                  # Result<T,F> / typed failure wrapper
│   ├── ids.dart                     # id generation (uuid v4)
│   └── logging.dart                 # one log fn, redaction-aware
├── domain/                          # PURE DART. No dartssh2, no xterm2, no Flutter.
│   ├── models/
│   │   ├── server_profile.dart      # saved server: host, port, user, auth descriptor
│   │   ├── credential_ref.dart      # opaque handle to a secret; contains no secret
│   │   ├── secret.dart              # in-memory-only secret wrapper (non-serializable)
│   │   ├── ssh_auth_method.dart     # sealed auth variants (password / key / future)
│   │   ├── terminal_geometry.dart   # cols, rows, pixelWidth, pixelHeight
│   │   ├── ssh_signal.dart          # enum: intr, quit, term, hup...
│   │   ├── ssh_failure.dart         # sealed failure taxonomy for UI messaging
│   │   └── quick_command.dart       # QuickCommand model (label, icon, script, destructive)
│   ├── ports/
│   │   ├── ssh_connector.dart       # opens connections (connect + auth)
│   │   ├── ssh_connection.dart      # a live connection's lifecycle + state stream
│   │   ├── ssh_shell.dart           # a PTY shell channel: stdout/stdin/resize/close
│   │   ├── terminal_port.dart       # terminal emulator surface (xterm2 hides behind this)
│   │   ├── server_repository.dart   # CRUD over saved servers (no secrets)
│   │   └── credential_store.dart    # CredentialStore (write) + CredentialResolver (read)
│   └── session/
│       ├── terminal_session.dart          # the TerminalSession interface
│       ├── default_terminal_session.dart  # THE wiring: ssh stdout <-> terminal. Pure Dart.
│       └── terminal_session_state.dart    # sealed session state
├── data/                            # the only place package types are allowed
│   ├── ssh/
│   │   ├── dartssh2_connector.dart  # implements SshConnector (uses SSHClient)
│   │   ├── dartssh2_connection.dart # implements SshConnection
│   │   ├── dartssh2_shell.dart      # implements SshShell (uses SSHSession, PTY config)
│   │   └── auth/dartssh2_auth_strategies.dart # sealed-variant -> dartssh2 auth, internal
│   ├── terminal/
│   │   └── xterm2_terminal_adapter.dart # implements TerminalPort (owns xterm2 Terminal)
│   └── storage/
│       ├── secure_credential_store.dart  # CredentialStore/Resolver over flutter_secure_storage
│       ├── secure_server_repository.dart # ServerRepository over secure storage (JSON blob)
│       └── dtos/server_profile_dto.dart  # toJson/fromJson, secret-free by construction
├── features/
│   ├── terminal/
│   │   ├── state/
│   │   │   ├── terminal_session_provider.dart # family(serverId).autoDispose
│   │   │   └── terminal_controller.dart       # Notifier: user intents -> session calls
│   │   ├── view/terminal_screen.dart
│   │   ├── widgets/
│   │   │   ├── terminal_surface.dart     # the ONLY widget that touches TerminalView
│   │   │   ├── quick_command_bar.dart    # maps over the catalog, renders buttons
│   │   │   └── connection_status_chip.dart
│   │   └── commands/quick_commands.dart  # <-- THE CATALOG. Add `docker ps` here.
│   ├── servers/                      # (later) list, add/edit form, delete
│   └── settings/                     # (later)
└── test/ (mirrors lib/) with test/fakes/ holding FakeSshConnection, FakeTerminalPort
```

Swap test:
- Swap xterm2: rewrite `data/terminal/xterm2_terminal_adapter.dart` + `features/terminal/widgets/terminal_surface.dart`. `domain/` untouched.
- Swap dartssh2: rewrite the four files in `data/ssh/`.
- Enforcement: `test/architecture_test.dart` greps `lib/domain/**` for `package:dartssh2` / `package:xterm` / `package:flutter` and fails the build.

## (b) State management: Riverpod (flutter_riverpod 2.x, no codegen)

Chosen for: top-level providers (jump-to-definition, not tree archaeology); `autoDispose` so a live SSH socket is never hand-torn-down at 11pm; `family(serverId)` scales directly into the multi-server dashboard; `StreamProvider.family` + `ref.onCancel`/`ref.onResume` gives health polling for free.
Codegen skipped deliberately: build_runner staleness is the exact 11pm failure mode being optimized against.

REJECTED — Provider: BuildContext-based lookup makes per-server scoping and disposal depend on widget-tree placement; mistakes fail at runtime (`ProviderNotFoundException`), not compile time. Wiring repository -> connector -> session needs a fiddly `ProxyProvider` chain.
REJECTED — Bloc: event/state/bloc triple-file ceremony is too expensive on a 3-day budget, and a terminal is a continuous byte stream, not a discrete state machine; modeling keystrokes as typed events is noise.

Root providers (`lib/app/providers.dart`, kept alive):
`secureStorageProvider`, `credentialStoreProvider`, `credentialResolverProvider`, `serverRepositoryProvider`, `sshConnectorProvider`.
[R3] The resolver provider is FILE-PRIVATE: declare it as `_credentialResolverProvider`
inside `app/providers.dart` and consume it only there when building `sshConnectorProvider`.
Riverpod providers are ordinary top-level variables, so a public name is reachable by any
file that imports `providers.dart` — which every feature provider does. Dart's leading-
underscore library privacy is the only compiler-enforced boundary available; "we just won't
call it" is a convention, not a control. Architecture test asserts the public name
`credentialResolverProvider` appears nowhere outside `lib/app/providers.dart`.

[R1] Sessions live in an app-scoped registry, NOT in an autoDispose provider.
Root: `final sessionRegistryProvider = Provider<SessionRegistry>((ref) =>
        SessionRegistry(connector: ref.watch(sshConnectorProvider)));`
`SessionRegistry` is a plain Dart class in `domain/session/`:
  `Future<TerminalSession> acquire(String serverId)` — idempotent; returns the live
     cached session for that server, else connects and starts a new one.
  `Future<void> release(String serverId)` — explicit, user-triggered ("Disconnect");
     calls `session.dispose()`.
Feature provider (no autoDispose):
`final terminalSessionProvider = FutureProvider.family<TerminalSession, String>(
   (ref, serverId) => ref.watch(sessionRegistryProvider).acquire(serverId));`

Why: autoDispose tears down on listener-count-zero. Widget rebuilds (soft keyboard,
rotation) do NOT drop to zero, so that risk is overstated — but a Navigator pop does,
which would kill a live SSH socket merely because the user visited the dashboard. Health
polling and the multi-server dashboard both require connections to outlive the route.
Disposal is now explicit release, not a navigation side effect.

[R2] `FutureProvider` means "acquire the session object", NOT "session is healthy".
It resolves once and stays `AsyncData(session)` even after the link drops. The status
chip MUST watch `session.states` separately; never infer liveness from the AsyncValue.

## (c) Core abstractions — signatures only

Port rule: nothing below names SSHClient, SSHSession, SSHPtyConfig, Terminal, or TerminalView.

```dart
// domain/models/credential_ref.dart
final class CredentialRef {
  const CredentialRef(this.id, this.kind);
  final String id;              // opaque secure-storage key, NOT the secret
  final CredentialKind kind;
  factory CredentialRef.fromJson(Map<String, Object?> json);
  Map<String, Object?> toJson();
}
enum CredentialKind { password, privateKey, privateKeyPassphrase }

// domain/models/secret.dart -- in-memory only, hostile to serialization
final class Secret {
  Secret.fromString(String value);
  Secret.fromBytes(Uint8List value);
  Uint8List expose();           // deliberately ugly name: the audit grep target
  void wipe();                  // [R4] best-effort: zeroes ONLY this wrapper's own byte
                                // buffer. Cannot erase the original Dart String (immutable,
                                // GC-managed), copies dartssh2 makes, or OS memory. Prefer
                                // Secret.fromBytes(utf8.encode(controller.text)) at every
                                // call site and clear the TextEditingController separately.
  @override String toString();  // returns 'Secret(<redacted>)'
  // no toJson, no ==, no copyWith, no getters
}

// domain/models/ssh_auth_method.dart
sealed class SshAuthMethod {
  Map<String, Object?> toJson();
  static SshAuthMethod fromJson(Map<String, Object?> json);
}
final class PasswordAuth extends SshAuthMethod {
  const PasswordAuth({required CredentialRef passwordRef});
}
final class PrivateKeyAuth extends SshAuthMethod {
  const PrivateKeyAuth({required CredentialRef keyRef, CredentialRef? passphraseRef});
}
// future additions purely additive: AgentAuth, KeyboardInteractiveAuth

// domain/models/terminal_geometry.dart
final class TerminalGeometry {
  const TerminalGeometry({required int columns, required int rows,
                          int pixelWidth = 0, int pixelHeight = 0});
  // [R17] value equality is REQUIRED, not cosmetic: the resize debounce drops duplicates,
  // and without == every layout pass is a distinct object so the dedupe never fires.
  @override bool operator ==(Object other);
  @override int get hashCode;
}

// domain/models/ssh_failure.dart
// [R5] fields are now declared, not just described in prose.
sealed class SshFailure {}
final class HostUnreachable extends SshFailure { const HostUnreachable(this.host); final String host; }
final class ConnectTimeout   extends SshFailure { const ConnectTimeout(this.phase); final String phase; }
final class AuthRejected     extends SshFailure { const AuthRejected(this.method); final String method; }
final class HostKeyMismatch  extends SshFailure {
  const HostKeyMismatch({required this.expected, required this.actual});
  final String expected; final String actual;   // SHA256:… fingerprints; safe to display
}
final class CredentialMissing extends SshFailure { const CredentialMissing(this.refId); final String refId; }
final class ConnectionLost   extends SshFailure {}
// [R6] new variants — these used to collapse into UnknownSshFailure and tell you nothing.
final class ShellOpenFailed  extends SshFailure {}   // SSHChannelOpenError (server MaxSessions
                                                     // exhausted) / SSHChannelRequestError (PermitTTY no)
final class ProtocolError    extends SshFailure {}   // SSHStateError / SSHPacketError
final class UnknownSshFailure extends SshFailure {}
// Map dartssh2 errors in ONE exhaustive switch in dartssh2_connector.dart so the sealed
// class makes the compiler flag anything unmapped.

// domain/models/server_profile.dart
final class ServerProfile {
  const ServerProfile({
    required String id, required String label,
    required String host, required int port, required String username,
    required SshAuthMethod auth,          // holds refs only
    String terminalType = 'xterm-256color',
    Map<String, String> environment = const {},
  });
  ServerProfile copyWith({...});
  Map<String, Object?> toJson();
  factory ServerProfile.fromJson(Map<String, Object?> json);
}

// domain/ports/ssh_connector.dart
enum SshConnectionStatus {
  idle, resolvingCredentials, connecting, authenticating,
  connected, disconnecting, disconnected, failed,
}
final class SshConnectionState {
  const SshConnectionState({required SshConnectionStatus status,
                            SshFailure? failure, required DateTime at});
}
abstract interface class SshConnector {
  /// Resolves credentials internally via CredentialResolver, then connects+authenticates.
  /// [R7] THREE timeouts, because dartssh2 has three and two of them default to null.
  /// A socket that connects but never finishes key exchange otherwise hangs forever —
  /// this is the most demo-destroying failure mode in the stack.
  Future<SshConnection> connect(
    ServerProfile profile, {
    Duration connectTimeout   = const Duration(seconds: 15),  // -> SSHSocket.connect(timeout:)
    Duration handshakeTimeout = const Duration(seconds: 15),  // -> SSHClient(handshakeTimeout:) [null by default]
    Duration authTimeout      = const Duration(seconds: 30),  // -> SSHClient(authTimeout:)      [null by default]
  });
}

// domain/ports/ssh_connection.dart
abstract interface class SshConnection {
  String get connectionId;
  String get serverId;
  SshConnectionState get state;
  Stream<SshConnectionState> get states;      // broadcast
  /// [R8] geometry is DEFAULTED, not required: the session is constructed before
  /// TerminalView's first layout, so no caller can supply a true size yet. Mirrors
  /// SSHPtyConfig's own 80x24 default. start() issues a corrective resize immediately.
  Future<SshShell> startShell({
    TerminalGeometry geometry = const TerminalGeometry(columns: 80, rows: 24),
    String terminalType = 'xterm-256color',
    Map<String, String> environment = const {},
  });
  Future<SshExecResult> exec(String command, {Duration? timeout}); // health polling later
  /// [R9] explicit liveness probe. dartssh2's internal SSHKeepAlive SWALLOWS ping errors
  /// (they are caught and ignored), so a Doze-killed socket looks connected until the
  /// user's next keystroke fails. An awaited ping() surfaces what the timer discarded.
  /// Call from AppLifecycleListener.onResume.
  bool get isClosed;
  Future<void> ping({Duration timeout = const Duration(seconds: 5)});
  Future<void> disconnect();
  Future<void> dispose();
}
final class SshExecResult {
  // [R10] exitCode is NULLABLE: SSHSession.exitCode is int? and is null when the remote
  // process was killed by a signal, in which case exitSignal is set instead.
  const SshExecResult({
    int? exitCode,
    String? exitSignal,
    required String stdout,
    required String stderr,
  });
}

// domain/ports/ssh_shell.dart
abstract interface class SshShell {
  Stream<Uint8List> get stdout;    // raw bytes; decoding is the session's job
  Stream<Uint8List> get stderr;
  Future<void> write(Uint8List data);
  Future<void> resize(TerminalGeometry geometry);   // PTY resize, explicit and testable
  Future<void> sendSignal(SshSignal signal);
  // [R11] mirror dartssh2 exactly: a SYNC nullable getter, not a Future-returning getter.
  // A Future getter builds a fresh Future per access, so two reads yield two unrelated
  // Futures and N listeners on done. Valid to read any time; meaningful once done completes.
  int? get exitCode;
  Future<int?> waitExitCode();                      // the async "wait for it" form
  Future<void> get done;
  /// [R12] impl must call the VOID SSHSession.close(), then await session.done under a
  /// timeout — a wedged socket must not freeze the back button.
  Future<void> close();
}

// domain/ports/terminal_port.dart (implemented by Xterm2TerminalAdapter)
abstract interface class TerminalPort {
  TerminalGeometry get geometry;               // ALWAYS current; never starved by a missed event
  Stream<String> get onInput;                  // broadcast; adapter owns the controller
  Stream<TerminalGeometry> get onResize;       // broadcast; view-driven size changes
  void write(String data);                     // emulator input (i.e. SSH output)

  // [R13] ordinary input and clipboard paste MUST be separate. Terminal.paste() wraps text
  // in bracketed-paste escapes; bash 5.1+/readline enable that mode by default, so a
  // trailing '\n' arrives as LITERAL TEXT and the command never runs. Routing quick
  // commands through paste is the headline feature silently failing.
  void writeInput(String text);                // -> Terminal.textInput  (NOT bracketed)
  void pasteText(String text);                 // -> Terminal.paste      (bracketed)

  // [R14] key injection stays domain-typed so the port keeps no xterm2 types, while the
  // ADAPTER delegates to Terminal.keyInput — which encodes against live terminal modes.
  // Do NOT hand-roll escape bytes: under DECCKM (vim, less) up-arrow is ESC O A, not
  // ESC [ A, so hardcoded sequences break inside exactly the programs you care about.
  bool sendKey(TerminalKeyCode key, {bool ctrl = false, bool alt = false, bool shift = false});

  void clear();
  void setTitle(String title);
  /// [R15] teardown ORDER matters: null out terminal.onOutput and terminal.onResize FIRST,
  /// then close the stream controllers. Reverse order lets a late callback fire into a
  /// closed controller ("Cannot add event after closing").
  Future<void> dispose();
}

// domain/models/terminal_key.dart — hand-maintained domain mirror of xterm2's TerminalKey
// subset. ~25 lines; this is the price of the swap guarantee.
enum TerminalKeyCode {
  escape, tab, enter, backspace,
  arrowUp, arrowDown, arrowLeft, arrowRight,
  keyA, /* ... */ keyZ, digit0, /* ... */ digit9,
}

// domain/session/terminal_session_state.dart
sealed class TerminalSessionState {}
final class SessionStarting extends TerminalSessionState {}
final class SessionRunning extends TerminalSessionState {}
final class SessionClosed extends TerminalSessionState { const SessionClosed({int? exitCode}); }
final class SessionFailed extends TerminalSessionState { const SessionFailed(SshFailure failure); }

// domain/session/terminal_session.dart
abstract interface class TerminalSession {
  String get sessionId;
  String get serverId;
  TerminalSessionState get state;
  Stream<TerminalSessionState> get states;
  Future<void> start();                              // subscribes both directions
  Future<void> sendText(String text);                // raw, no newline appended -> writeInput
  Future<void> sendCommand(QuickCommand command);    // appends '\n' -> writeInput, NOT paste
  Future<void> pasteText(String text);               // [R13] genuine clipboard paste only
  Future<void> sendSignal(SshSignal signal);
  void sendKey(TerminalKeyCode key, {bool ctrl = false, bool alt = false, bool shift = false});
  // [R16] fire-and-forget: the session COALESCES a resize burst into at most one wire
  // request per debounce window, so a Future would lie about which call completed.
  void resize(TerminalGeometry geometry);
  Future<void> close();                              // graceful: close shell, keep state
  /// [R12] Idempotent. MUST NOT throw. Riverpod's ref.onDispose does NOT await this, so a
  /// throw here becomes an unhandled async error with no stack pointing at your code.
  Future<void> dispose();
}

// domain/session/default_terminal_session.dart
final class DefaultTerminalSession implements TerminalSession {
  DefaultTerminalSession({
    required String sessionId,
    required String serverId,
    required SshShell shell,
    required TerminalPort terminal,
  });
}

// domain/ports/server_repository.dart
abstract interface class ServerRepository {
  Future<List<ServerProfile>> getAll();
  Future<ServerProfile?> getById(String id);
  Stream<List<ServerProfile>> watchAll();
  Future<ServerProfile> upsert(ServerProfile profile);   // secret-free in, secret-free out
  Future<void> delete(String id);                        // impl also deletes orphaned refs
}

// domain/ports/credential_store.dart
abstract interface class CredentialStore {              // WRITE side (UI may hold this)
  Future<CredentialRef> put(CredentialKind kind, Secret secret);
  Future<void> replace(CredentialRef ref, Secret secret);
  Future<void> delete(CredentialRef ref);
  Future<bool> exists(CredentialRef ref);
  Future<List<CredentialRef>> listRefs();               // refs only, never material
}
abstract interface class CredentialResolver {           // READ side (SSH adapter only)
  Future<Secret> resolve(CredentialRef ref);            // throws CredentialMissing
}
```

`DefaultTerminalSession.start()` does exactly FIVE things:

1. `shell.stdout.transform(const Utf8Decoder(allowMalformed: true)).listen(terminal.write)`
2. `shell.stderr.transform(const Utf8Decoder(allowMalformed: true)).listen(terminal.write)`
   [R18] TWO SEPARATE decoder instances. Chunked-conversion state (a dangling multi-byte
   lead byte) is per-instance; interleaving two byte streams through one shared decoder
   corrupts boundaries exactly the way naive decoding does. Note `SSHSession.stderr` is
   documented "may be empty if remote is in PTY", so on the shell path it legitimately
   never emits — keep it (exec() needs it), but don't debug it for an hour on Thursday.
   Use `.transform(...)`, NOT `utf8.decode(chunk)` per event: transform uses
   `startChunkedConversion`, which is what carries partial state across TCP reads.
   `allowMalformed: true` also stops the first invalid byte from `cat /dev/urandom`
   throwing a FormatException INTO the stream and silently killing the subscription.
3. `terminal.onInput` -> `shell.write` (encode with `utf8.encode`).
4. `terminal.onResize` -> debounced `shell.resize` (~100-150ms trailing + drop-if-identical).
5. [R19] **A corrective `shell.resize(terminal.geometry)` issued unconditionally, right
   after subscribing.** `Terminal.onResize` fires from inside `performLayout()` on the
   FIRST layout pass — before the async connect/startShell has resolved and before anyone
   is listening. Broadcast streams do not replay, so that event is GONE. Without step 5
   the remote PTY stays at SSHPtyConfig's 80x24 default forever while the phone renders
   ~45 columns: line-wrap garbage, and htop/vim drawn at the wrong size. Read
   `terminal.geometry` synchronously; never wait for an event that already fired.

Also subscribe `shell.done` to emit `SessionClosed`.

[R20] Only `Xterm2TerminalAdapter` may ever assign `terminal.onOutput` or
`terminal.onResize` — they are single callback slots, so a second assignment anywhere
silently wins and the first consumer goes deaf. And `onResize` fires BEFORE buffers
resize, so the adapter must use the callback ARGUMENTS, not read terminal dimensions
synchronously inside it.

[R21] `TerminalView.deleteDetection` must be set `true` in `terminal_surface.dart`. Its
in-source doc: "Workaround to detect delete key for platforms and IMEs that does not emit
hardware delete event. Preferred on mobile platforms." Gboard is such an IME — with the
`false` default, typing works and BACKSPACE SILENTLY DOES NOTHING. Leave `keyboardType`
at its `TextInputType.emailAddress` default; that is a deliberate xterm2 hack to suppress
autocorrect and the suggestion bar, not a bug to "fix".

## Acceptance checks
1. docker ps -> `lib/features/terminal/commands/quick_commands.dart` (one const list entry;
   `quick_command_bar.dart` maps over it; execution flows through existing
   `TerminalSession.sendCommand(QuickCommand)`). No widget/session/SSH edit.
2. Rejected state options named: Provider, Bloc (reasons above).
3. No plaintext credential path: no port signature, persisted model, or serializable value
   object accepts/returns/contains plaintext credential material. `Secret` is the only holder;
   no toJson/==/getter; toString redacts; material only via `expose()`. Audit greps: `.expose()`
   and `resolve(` must appear only under `lib/data/ssh/` and `lib/data/storage/`.

## [R22] Host-key verification — MUST SHIP FRIDAY, not deferred

Verified in dartssh2 source (`ssh_transport.dart:1783-1785`):

```dart
final userVerified = onVerifyHostKey != null
    ? await Future.value(onVerifyHostKey!(_hostkeyType!.name, fingerprint))
    : true;
```

**Leaving `onVerifyHostKey` null accepts ANY host key**, even though
`disableHostkeyVerification` defaults to `false`. The safe-looking default is not safe.
Doing nothing here is not "TOFU with a warning" — it is no verification at all, and it
makes the entire Secret/CredentialRef isolation moot: an attacker does not need to break
credential storage, they just need to be the box the credential is handed to. This app is
explicitly for connecting to home servers from a phone, i.e. over untrusted wifi.

The fix is small because dartssh2 does the work for you. `SSHHostkeyVerifyHandler` is
`FutureOr<bool> Function(String type, Uint8List fingerprint)` (`ssh_transport.dart:42`)
and the fingerprint arrives ALREADY formatted as OpenSSH-style `SHA256:<base64>`. So:

- Store a `"host:port" -> "SHA256:..."` map. Fingerprints are public data — secure storage
  is for tamper-resistance, not confidentiality.
- Unseen host: record it, show a one-time "first connection, verify this fingerprint" prompt.
- Seen and matching: return `true`.
- Seen and MISMATCHED: return `false` and surface `HostKeyMismatch` — **block**, do not warn.
  Returning false makes dartssh2 raise `SSHHostkeyError` and close the transport.
- Never set `disableHostkeyVerification: true`.

The full `KnownHostsRepository` (known_hosts import/export, multi-algorithm, rotation UX)
stays deferred. This minimal pinned-fingerprint store is ~20 lines and is the difference
between real TOFU and security theatre.

## Other deferred gaps (explicitly on the backlog, not the Friday path)
- Auto-reconnect / a `reconnecting` state. Add reconnect logic only after the happy path
  is stable, or you lose Thursday.
- `AppLifecycleListener` wiring: only `onDetach` may close the connection. Android fires
  `hidden`/`paused` on EVERY lock-screen and app-switch — closing there means glancing at
  a notification kills your shell. `onPause` may pause rendering, never the transport.
- Biometric-gated Keystore, crash-reporter guardrails, analyzer-based (rather than grep)
  layering test.

## [R23] Android manifest
Set `android:allowBackup="false"` (or an explicit rule excluding the flutter_secure_storage
prefs file). One line, removes any ambiguity for an app storing SSH private keys.

## [R24] Logging contract for `core/logging.dart`
"Redaction-aware" must concretely mean: the log function never receives a `Secret` and never
transitively calls `.expose()` (same grep discipline as the other audits); raw
`SshShell.stdout`/`stderr` are NEVER logged — that is the one place real plaintext secrets
legitimately flow (a user typing `sudo` inside their shell), so any future verbose-logging
feature must exclude it by construction; and all UI-facing error text goes through a single
`mapToUserMessage(SshFailure)` rather than ad-hoc interpolation, so there is one place to audit.
`CredentialRef.id` and fingerprints are safe to log.

---

## Review resolutions (R1–R24)

| # | Change | From |
|---|---|---|
| R1 | App-scoped `SessionRegistry` replaces `autoDispose` session ownership | architecture + Flutter review |
| R2 | `FutureProvider` = "acquire", not "healthy"; watch `states` for liveness | Flutter review |
| R3 | `_credentialResolverProvider` file-private (underscore is the only real control) | security review |
| R4 | `Secret.wipe()` guarantee narrowed to its own byte buffer | security review |
| R5 | `SshFailure` variants declare real fields | Flutter review |
| R6 | Added `ShellOpenFailed`, `ProtocolError` | risk register B3 |
| R7 | Three separate timeouts on `connect` | risk register A2 |
| R8 | `startShell` geometry defaulted, not required | risk register A3 |
| R9 | `isClosed` + explicit `ping()` liveness probe | risk register B2 |
| R10 | `SshExecResult.exitCode` nullable + `exitSignal` | risk register A6 |
| R11 | `SshShell.exitCode` sync `int?` + `waitExitCode()` | Flutter review |
| R12 | Disposal contract: idempotent, non-throwing, timeout on `done` | Flutter review + B6 |
| R13 | `writeInput` vs `pasteText` split (bracketed paste) | risk register B4 |
| R14 | Domain-typed `sendKey` → `Terminal.keyInput` | risk register A4 |
| R15 | Adapter teardown order: null callbacks before closing controllers | Flutter review |
| R16 | `TerminalSession.resize` is `void` (coalesced) | Flutter review + A5 |
| R17 | `TerminalGeometry` value equality (dedupe depends on it) | risk register A5 |
| R18 | Two separate `Utf8Decoder` instances, `.transform` not per-chunk decode | Flutter review |
| R19 | Corrective resize as a mandatory 5th wiring step | risk register A3 |
| R20 | Only the adapter may assign `onOutput`/`onResize`; use callback args | risk register |
| R21 | `deleteDetection: true`; leave `keyboardType` alone | risk register A1 |
| R22 | Host-key TOFU promoted from deferred to must-ship | security review (verified in source) |
| R23 | `android:allowBackup="false"` | security review |
| R24 | Concrete logging/redaction contract | security review |

**Unchanged and explicitly validated:** the layering rule, the folder tree, the Riverpod
choice, the repository split, the `CredentialStore`/`CredentialResolver` read/write
separation, the `docker ps` findability check, and the decision to put the UTF-8 decoder in
`DefaultTerminalSession` (confirmed correct: `Terminal.write` takes `String`, terminal.dart:748).

**One dissent recorded:** the architecture pass argued against abstracting the terminal
emulator at all, on the grounds that a general terminal port costs weeks. That concern is
sound in general but does not apply to `TerminalPort` as scoped here — it carries no
escape-sequence, scrollback, or key-encoding semantics (`sendKey` delegates encoding to
xterm2). The constraint to honour is that `TerminalPort` **must not grow** toward a general
terminal abstraction; if it starts acquiring cell/attribute/mode concepts, delete it and
inline xterm2.
