# Documentation Guide

This directory contains the design and planning documentation for the SSH Mobile App.

## Reading Order

1. **[foundation-design.md](foundation-design.md)** — Start here. Covers the approved architecture, module structure, Riverpod state management, core abstractions (SSH connector, terminal session, credential storage), and 24 design review resolutions (R1–R24) that address Flutter/Dart constraints and package-specific gotchas.

2. **[android-risks.md](android-risks.md)** — Hazards specific to xterm2 5.2.0 and dartssh2 3.3.1 on Android, ranked by likelihood of breaking the work before Friday. Tier A (build-blockers), Tier B (post-vertical-slice), Tier C (defer). Every mitigation points back to the foundation-design resolutions.

3. **[backlog.md](backlog.md)** — Deferred work organized by dependency (Tier 0 blocks all, Tier 4 blocks nothing). Names exact files to create or modify for each feature. Identifies which backlog items are pure ADDs vs. require design changes. Includes a suggested 11pm-friendly order.

## Quick Facts

- **Vertical slice status:** Manual SSH server connection with real PTY + live terminal rendering is complete and tested.
- **Known blocker:** Android APK build requires JDK 17 or 21 (local environment has JDK 26). See root README for fix.
- **Test coverage:** 21 tests pass; all cover the vertical slice (architecture, session wiring, credential isolation).
- **Design review:** Foundation received architecture, security, and Flutter passes. All 24 resolutions are resolved.

## Architecture Principle

One rule makes everything swappable: **`domain/` imports only Dart core.** That's why SSH and terminal libraries live in `data/`, not woven into business logic. Swap xterm2 or dartssh2 later without rewriting sessions or UI.

## Cross-Document References

- **foundation-design.md R7–R24** address issues surfaced in android-risks.md
- **android-risks.md Tier A** corresponds to foundation-design.md items 1–3
- **backlog.md** references both when dependencies are introduced
