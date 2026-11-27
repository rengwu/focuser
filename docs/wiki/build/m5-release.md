---
title: M5 brief — Measurement and release
section: Build
updated: 2026-11-27
---
# M5 brief — Measurement and release

Written by Claude for Codex on 2026-11-27, from [M5 in the plan](../plan.md#m5-measurement-and-release). Pushback first, then build. It starts after M4's review passes.

**Who does what.** Codex builds everything below and commits after review. Publishing (a GitHub repository, a push, a release) is outward-facing: Claude asks the user first, and only Claude does it. Codex never pushes or calls `gh`.

## Decisions that apply

| Decision | What it means for M5 |
| --- | --- |
| [DEC-016](../decisions.md#round-1-2026-11-27) | GitHub Releases, ad hoc signed, not notarized, manual updates, MIT, no network or telemetry. |
| [DEC-017](../decisions.md#round-1-2026-11-27) | Measure every budget. |
| [DEC-024](../decisions.md#round-3-2026-11-27) | No custom icon yet: the README and release go without one. |

## Scope

**1. Measure the budgets** on the release build where the measurement allows it, and on the testing build where it needs the driver (say which), against the [merged table](../research/alignment.md#merged-budgets):

- shortcut to the first panel frame;
- Tab to the selection moving;
- quick release to verified focus (p50 and p95 over at least 50 switches);
- the picture timings with 10 and 24–30 windows;
- memory idle, at peak with 30 windows, and after 100 switches;
- idle CPU and wake-ups over five minutes.

Fix what misses where the cause is clear; otherwise record the miss with its cause.

**2. Release build without test code.** The production build has no self-test, fixture, input posting or per-switch diagnostics. Check with `strings` for the testing names and report the binary size.

**3. Archive.** `build.sh` also writes `build/Focuser.zip` with `ditto -c -k --keepParent` and prints its SHA-256, as Apparate's does. The asset is named `Focuser.zip`.

**4. README and licence**, in Apparate's and Klip's format and tone:

- `LICENSE`: MIT, in the name on the commits.
- `README.md`:
  - `# Focuser`, the tagline **A fast, lightweight window switcher for macOS.**, and "Native Swift and AppKit.";
  - a download link to `…/releases/latest/download/Focuser.zip` (the repository URL is confirmed with the user before publishing);
  - a demo image of the panel made from fixture windows only, never the user's windows;
  - **Features**, each checked against the code;
  - **Install**, including the two permissions and why;
  - the requirements: macOS 27 or later, Apple Silicon;
  - the ad-hoc signing note with **Open Anyway**;
  - **Update** (quit, replace, settings kept);
  - **Build**;
  - one line linking the wiki.

**5. Release notes draft**, `docs/wiki/release/0.1.0.md`: what Focuser does, install steps, the permissions and what each is for, and known limits, each true for this build:

- the keyboard pause while the process is stopped;
- the purple indicator and the periodic Screen Recording confirmation, as observed;
- Stage Manager not checked;
- no custom icon.

Add the archive checksum once built.

**6. Privacy review before publication.** Check the whole history, not just the working tree, for anything from the user's Mac: window titles, app content, real screenshots, home-directory paths in evidence, measurement files with identifiers. Report findings to Claude; nothing is rewritten without the user's go-ahead.

**7. Clean-install check**, recorded as a run: unzip the archive into a fresh folder, verify the signature and requirement, launch it, confirm it takes the shortcut with the existing grants, switch once, and quit. Record the result.

**8. Carried from M3 and M4.** Measure these with the rest and fix them where the cause is clear:

- Warm window listing missed its target in M3.
- The panel's first frame after the delay: the target is 16 ms and the limit is 50 ms. M3 measured 22.60 ms with 24 windows cold. On a fresh worker with a 140 ms delay, M4 measured 42.57 ms in the orchestrator's run and 24.32–26.43 ms in Codex's.
- The `GetProcessForPID` deprecation warning in the build: remove it if a supported call does the same job, or record why it stays.

The caption backings added in M3 are a visible change to the agreed design. The user judges them in the finished app, so the README demo image shows them as built.

## Checks

All of the above, plus `swift test`, both builds and the self-test once more on the final build.

## Records

The measurement run, the clean-install run, the release notes draft, the privacy review result, and the README's features checked against the feature pages.

## Off limits

Pushing, `gh`, creating a repository, the app icon.
