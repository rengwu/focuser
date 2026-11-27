---
title: M7 brief — Measurement, clean install and publish
section: Build
updated: 2026-11-27
---
# M7 brief — Measurement, clean install and publish

Written by Claude for Codex on 2026-11-27. It starts after [M6](m6-settings-revisions.md)'s review passes, and it runs on the final build. It holds the parts of the [M5 brief](m5-release.md) that need the finished app. Pushback first, then build.

## Scope

1. **Budgets.** M5 item 1, including M6's new paths: a session started with a lone function key, the panel on the cursor's display, and the panel on all displays. Also each picture budget with the panel shown on two displays.
2. **Carried misses.** M5 item 8: warm listing, the first frame after the delay, and the `GetProcessForPID` warning.
3. **Clean install.** M5 item 7 on the final archive, with the agreed specifics: launch-argument defaults, the persistent domain unchanged, and `spctl`'s expected rejection recorded.
4. **README recheck.** Check every feature against the code and the feature pages after M6. Make the demo image from fixture windows only, with the chosen backdrop. Fill in the archive checksum in the release notes draft. Both stay local drafts (DEC-025).
5. **Final regression.** `swift test` in debug and release, both builds, the full self-test, the settings self-test and the hidden renders.
6. **Commit**, after Claude's review.
7. **History rewrite.** M5 item 10, after M7's commit: backup bundle, rewrite, verify, then a hash-reference follow-up commit. Report the old → new map.

Claude then reviews the rewritten history, creates the public repository github.com/rengwu/focuser and pushes it. There's no release (DEC-025). Codex never pushes or calls `gh`.

## Records

The measurement run, the clean-install run, the final regression run and the history-rewrite report.

## Off limits

A GitHub release, the app icon.
