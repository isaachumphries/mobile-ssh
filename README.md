# SSH Mobile App

A Flutter Android app for SSH access to homelab servers and self-hosted systems from a phone, with live terminal rendering and one-tap preset commands.

The vertical slice is complete: one manually-entered server with real SSH shell support (xterm-256color PTY), live terminal rendering via xterm2, and resize propagation. Saved server management, dashboard, and quick-command buttons are deferred to later work (see Backlog).

## Known Blocker: Android APK Build

The Android APK does not currently build in this environment. The issue is a JDK version mismatch:

- **Current environment:** JDK 26
- **Required:** JDK 17 or 21
- **Problem:** Android Gradle Plugin's `JdkImageTransform` fails running `jlink` against the Android SDK's `core-for-system-modules.jar`

**Fix:** Install JDK 17 or 21, then configure Flutter to use it:
```bash
flutter config --jdk-dir /usr/lib/jvm/java-21-openjdk
```

Additionally, `compileSdk` is pinned to 36 in `android/app/build.gradle.kts` because the local SDK has `android-37.0` but Gradle resolves the hash `android-37` differently. Update `compileSdk = 37` only if you confirm the SDK version is stable.

## Verification Status

- **Code quality:** `flutter analyze` is clean
- **Test coverage:** 21 tests pass (architecture, session wiring, credential isolation)
- **Real SSH server:** Not tested yet — vertical slice verified locally with mocked ports only

## How to Run

```bash
flutter pub get
flutter test                    # Run the 21 tests
flutter run                     # Once JDK 26 issue is resolved
```

## Architecture Orientation

The codebase uses a three-layer structure to remain extensible:

**Layering rule:** `domain/` imports only `dart:*`; `data/` holds the only `dartssh2` and `xterm2` imports; `features/` is UI only.

This rule makes it possible to swap the SSH library or terminal renderer without rewriting business logic.

### Key Components

| Component | Purpose | Exports | Dependencies |
|-----------|---------|---------|--------------|
| `domain/session/` | SSH↔terminal wiring | `TerminalSession` + state stream | SSH shell + terminal port |
| `domain/ports/` | Provider interfaces | `SshConnector`, `SshConnection`, `TerminalPort` | Pure Dart models |
| `data/ssh/` | dartssh2 integration | `Dartssh2Connector` et al | SSH client library |
| `data/terminal/` | xterm2 integration | `Xterm2TerminalAdapter` | Terminal renderer |
| `features/terminal/` | UI screens | Connect and terminal shells | State via Riverpod |

### Where to Add a Feature

| Feature | File |
|---------|------|
| New quick command (e.g., `docker ps`) | `lib/features/terminal/commands/quick_commands.dart` (will be created in Tier 2 backlog) |
| New SSH auth method (key, agent, etc.) | `lib/domain/models/ssh_auth_method.dart` (add a sealed variant) + the `switch` in `lib/data/ssh/dartssh2_connector.dart` |
| Different SSH library | Rewrite `lib/data/ssh/` (no `domain/` changes) |
| Different terminal renderer | Rewrite `lib/data/terminal/xterm2_terminal_adapter.dart` + `lib/features/terminal/widgets/terminal_surface.dart` |

The SSH↔terminal wiring lives in `lib/domain/session/default_terminal_session.dart` (5 pure I/O steps: pipe stdout/stderr to terminal, pipe terminal input to shell, debounce resizes, handle lifecycle).

## Documentation Index

- **[Foundation Design](docs/foundation-design.md)** — Architecture, module structure, state management choice (Riverpod), core abstractions, and 24 design review resolutions (R1–R24). Start here.
- **[Android Risk Register](docs/android-risks.md)** — Tier A/B/C hazards (xterm2 + dartssh2 on Android), likelihood, cost to fix, and suggested 3-day order. Informs the architecture decisions above.
- **[Backlog](docs/backlog.md)** — Deferred work (Tier 0–4), blocking order, and which files to touch for each item. Read after understanding the foundation.
