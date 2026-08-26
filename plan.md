## Project
 
I'm building a Flutter mobile app (Android-first) for homelab/self-hosted server enthusiasts. It lets a user save a list of their home servers (Raspberry Pis, NAS boxes, home servers) and connect to each over SSH from their phone. Each server has a terminal view plus a row of one-tap preset commands for common checks (disk space, uptime, running Docker containers, memory usage) and destructive actions behind a confirmation (reboot).
 
This is a 3-day class project due Friday, first week of the semester. I do not want you to one-shot the whole app. I want you to **build the underlying foundation first**: architecture, folder structure, core abstractions, and the thinnest possible vertical slice that proves the SSH-to-terminal pipeline actually works end to end. Feature screens (dashboard list, quick command buttons, saved-server CRUD) come after the foundation is solid, in later sessions.
 
## Constraints and non-negotiables
 
- **Platform**: Flutter, Android target primarily (no iOS-specific concerns needed, but don't write Android-only code where cross-platform is free).
- **Core packages**: `xterm2` for the terminal display/rendering widget, `dartssh2` for the SSH client and PTY session. Both are pure Dart — no native platform channels needed for the SSH+terminal core.
- **No backend server, no cloud sync.** All server connection details are stored locally on-device only.
- **Credentials**: never store SSH passwords in plaintext in shared_preferences or a plain file. Use `flutter_secure_storage` (or equivalent) for anything credential-shaped, even in this early foundation. Prefer designing for key-based auth as a first-class option, not just password auth bolted on.
## What "clean" means for this project
 
I want this codebase to be genuinely extensible past Friday — I intend to keep building on it after the class deadline (more preset commands, multi-server dashboard, possibly a "server health" polling feature later). So:
 
- **Separate concerns clearly**: SSH/networking logic, terminal state, and UI widgets should not be tangled together. I should be able to swap the terminal rendering widget or the SSH library later without rewriting business logic.
- **Use a repository pattern** for anything that reads/writes server connection data (saved servers, credentials), so the storage mechanism (secure storage now, maybe SQLite or a sync backend later) is an implementation detail behind an interface.
- **Pick one state management approach and apply it consistently.** Give me your recommendation (Provider, Riverpod, or Bloc) with a short reason tied to this project's size and my timeline, rather than defaulting to whatever's most familiar. Optimize for something I can reason about quickly at 11pm the night before a deadline, not maximal architectural purity.
- **Define clear interfaces/abstract classes for the SSH session and terminal bridge** (e.g. something like `TerminalSession`) so that the "pipe SSH stdout into the terminal, pipe terminal input into SSH stdin" wiring lives in one well-named, testable place rather than inline in a widget's `initState`.
- **Naming and folder structure should make it obvious where new code goes.** When I ask you in a future session to "add a quick command button for docker ps," the right file to touch should be findable in seconds.
- Favor straightforward, boring solutions over clever ones. This is a class project on a deadline, not a place to demonstrate exotic patterns for their own sake — but do apply a design pattern where it genuinely earns its complexity (e.g. repository pattern for storage, a simple factory or strategy if we end up with multiple auth methods), and briefly note *why* in a comment or the plan itself when you do.
## What I want in your plan (before writing code)
 
1. **Proposed folder/module structure** for the project, with a one-line description of what lives in each folder.
2. **State management recommendation** (per above) and how it'll be wired into this structure.
3. **The core abstractions/interfaces you'll define** for: SSH connection lifecycle, terminal I/O bridging, and server credential storage. Show the shape of these (method signatures, not full implementations) so I can sanity-check the design before you build it.
4. **The thin vertical slice for this session**: a single hardcoded or manually-entered server connection that successfully opens an SSH shell session with a proper PTY (xterm-256color, correct TERM variable, resize handling) and renders it live in a terminal view on screen. No saved-server list yet, no quick commands yet — just proof that the pipeline works.
5. **What you're explicitly deferring** to future sessions (dashboard UI, saved servers CRUD, preset command buttons, destructive-action confirmations, online/offline status checks) so I have a clear backlog.
6. **Any risks or rough edges** you foresee with `xterm2`/`dartssh2` on Android specifically (e.g. keyboard handling, background/lock-screen behavior, resize edge cases) that could bite me later in the week.
Once I approve the plan, implement just the vertical slice described in point 4. Stop there and hand back to me rather than continuing on to the deferred features.
 

