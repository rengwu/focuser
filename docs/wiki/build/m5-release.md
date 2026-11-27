---
title: M5 brief — Measurement and release
section: Build
updated: 2026-11-27
---
# M5 brief — Measurement and release

Written by Claude for Codex on 2026-11-27, from [M5 in the plan](../plan.md#m5-release-preparation). Pushback first, then build. It starts after M4's review passes.

**Split on 2026-11-27 (round 5).** The user's first hands-on test added [M6](m6-settings-revisions.md). So the final measurements and publishing run on the finished app, items 1, 7, 8 and 10 below moved to [M7](m7-measure-publish.md). M5 is now items 2–6 and 9: the release build without test code, the local archive, the README and licence, the release notes draft, the privacy review and the Glass backdrop. It's reviewed and committed after the user picks the backdrop.

**Who does what.** Codex builds everything below and commits after review. Publishing (a GitHub repository, a push, a release) is outward-facing: Claude asks the user first, and only Claude does it. Codex never pushes or calls `gh`.

## Decisions that apply

| Decision | What it means for M5 |
| --- | --- |
| [DEC-016](../decisions.md#round-1-2026-11-27) | GitHub Releases, ad hoc signed, not notarized, manual updates, MIT, no network or telemetry. |
| [DEC-017](../decisions.md#round-1-2026-11-27) | Measure every budget. |
| [DEC-024](../decisions.md#round-3-2026-11-27) | No custom icon yet: the README and release go without one. |
| [DEC-025](../decisions.md#round-4-2026-11-27) | Public repository at github.com/rengwu/focuser, **no release yet**. The README tells people to build from source. The archive and release notes stay local drafts. |
| [DEC-026](../decisions.md#round-4-2026-11-27) | Before the first push, rewrite the history: home paths become `~`, the temporary-directory token goes, `indicator-observation.png` is dropped. Milestone commits, name and email stay. |
| [DEC-027](../decisions.md#round-4-2026-11-27) | Remove the per-title caption backings. The Glass panel gets a visible backdrop of its own around the tiles, and the user picks its strength. |

## Scope

**1. Measure the budgets** (moved to M7) on the release build where the measurement allows it, and on the testing build where it needs the driver (say which), against the [merged table](../research/alignment.md#merged-budgets):

- shortcut to the first panel frame;
- Tab to the selection moving;
- quick release to verified focus (p50 and p95 over at least 50 switches);
- the picture timings with 10 and 24–30 windows;
- memory idle, at peak with 30 windows, and after 100 switches;
- idle CPU and wake-ups over five minutes.

Fix what misses where the cause is clear; otherwise record the miss with its cause.

**2. Release build without test code.** The production build has no self-test, fixture, input posting or per-switch diagnostics. Check with `strings` for the testing names and report the binary size.

**3. Archive.** Kept as a local draft ([DEC-025](../decisions.md#round-4-2026-11-27)): nothing is uploaded. `build.sh` also writes `build/Focuser.zip` with `ditto -c -k --keepParent` and prints its SHA-256, as Apparate's does. The asset is named `Focuser.zip`.

**4. README and licence**, in Apparate's and Klip's format and tone:

- `LICENSE`: MIT, in the name on the commits.
- `README.md`:
  - `# Focuser`, the tagline **A fast, lightweight window switcher for macOS.**, and "Native Swift and AppKit.";
  - no download link yet ([DEC-025](../decisions.md#round-4-2026-11-27)). Say there is no release yet, and point to **Build**.
  - a demo image of the panel made from fixture windows only, never the user's windows;
  - **Features**, each checked against the code;
  - **Install**: build, move the app to /Applications, open it, and grant the two permissions, saying why each is needed;
  - the requirements: macOS 27 or later, Apple Silicon;
  - **Update**: pull, build, quit, replace; settings are kept. Leave out the ad-hoc **Open Anyway** note until there's a release, because a local build isn't quarantined.
  - **Build**;
  - one line linking the wiki.

**5. Release notes draft** (stays a draft; [DEC-025](../decisions.md#round-4-2026-11-27)), `docs/wiki/release/0.1.0.md`: what Focuser does, install steps, the permissions and what each is for, and known limits, each true for this build:

- the keyboard pause while the process is stopped;
- the purple indicator and the periodic Screen Recording confirmation, as observed;
- Stage Manager not checked;
- no custom icon.

Add the archive checksum once built.

**6. Privacy review before publication.** Check the whole history, not just the working tree, for anything from the user's Mac: window titles, app content, real screenshots, home-directory paths in evidence, measurement files with identifiers. Report findings to Claude; nothing is rewritten without the user's go-ahead.

**7. Clean-install check** (moved to M7; the calibration runs stay in M5's record), recorded as a run: unzip the archive into a fresh folder, verify the signature and requirement, launch it, confirm it takes the shortcut with the existing grants, switch once, and quit. Record the result.

**8. Carried from M3 and M4** (moved to M7). Measure these with the rest and fix them where the cause is clear:

- Warm window listing missed its target in M3.
- The panel's first frame after the delay: the target is 16 ms and the limit is 50 ms. M3 measured 22.60 ms with 24 windows cold. On a fresh worker with a 140 ms delay, M4 measured 42.57 ms in the orchestrator's run and 24.32–26.43 ms in Codex's.
- The `GetProcessForPID` deprecation warning in the build: remove it if a supported call does the same job, or record why it stays.

**9. Glass panel backdrop** ([DEC-027](../decisions.md#round-4-2026-11-27)). Do this before the final measurements and the README image.

- Remove the per-title caption backings.
- Give the Glass panel a visible backdrop that encompasses the tiles over any wallpaper. Keep it Liquid Glass (DEC-010): for example, the glass view's tint, its style, or a dimming layer under it. Blurred stays as it is.
- Make three strengths, from subtle to strong. Capture each on the fixture gradient, plain white and plain black, in light and dark. Report the lowest caption contrast for each, measured as in M3.
- Recommend one. Claude takes the captures to the user, who picks one. The chosen strength becomes the product.

**10. History rewrite** ([DEC-026](../decisions.md#round-4-2026-11-27)) (moved to M7).

- Back up first: a `git bundle` of every ref in `local/`.
- Rewrite every reachable commit: absolute home paths become `~`, the temporary-directory token goes, and `docs/wiki/evidence/2026-11-27T012718Z-m3-pictures/indicator-observation.png` is removed, along with the links to it.
- Keep the milestone commits, messages, authors and dates.
- Verify:
  - `git fsck`;
  - each rewritten commit's tree differs from the original only by those edits;
  - a scan of every reachable blob finds no account name and no token.
- Then make one follow-up commit that updates the wiki's commit-hash references to the new hashes. Report the old → new map.
- Claude reviews it and pushes. Codex never pushes.

## Checks

For M5's items: `swift test`, both builds, the production exclusion check, the backdrop captures, and the hidden renders. M7 reruns everything on the final build.

## Records

The backdrop comparison, the user's pick, the release notes draft, the privacy review result, the clean-install calibration, and the README's features checked against the feature pages.

## Off limits

Pushing, `gh`, creating a repository, the app icon.
