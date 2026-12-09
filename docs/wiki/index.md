---
title: Peekaboo
updated: 2026-12-10
---
# Peekaboo

A lean, native and fast window switcher for macOS. Planning notes, research, decisions and open questions.

## Planning

- [Requirements](requirements.md) — what the user asked for.
- [Decisions](decisions.md) — accepted choices, the performance budgets, and what is still open.
- [Implementation plan](plan.md) — draft milestones from core to release, how the build runs, and when the user is asked.

## Research

Claude and Codex researched the topic independently, at the user's request, and then compared conclusions.

- [Claude research report](research/claude/report.md)
- [Codex research report](research/codex/report.md)
- [Research alignment](research/alignment.md) — what both agree on, where Claude changed position, and the five disputes put to the user.

## Spikes

- [Listing and capture spike](spikes/2026-11-27-listing-and-capture.md) — listing the windows costs 0.2 ms; a picture costs 25–40 ms per window, one at a time.
- [Switching on macOS 27](spikes/2026-11-27-switching.md) — automated results and the supervised switching tests.

## Design

- [App icon](design-icon.md) — Peekaboo: a black window with two eyes, on a white-to-violet tile.

## Build

- [Briefs](build/index.md) — Claude's brief for each piece of work, which Codex builds from.

## Features

- [Feature map](features/index.md) — switching, desktop membership and exact window focus.

## Verification

- [Test setup and runs](verification/setup.md) — build, test commands and recorded results.
