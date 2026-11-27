---
title: M7 history rewrite verification
section: Verification
updated: 2026-11-27
result: Passed
---
# M7 history rewrite verification

The local backup at `local/pre-rewrite-20261127T225053Z/all-refs.bundle` has SHA-256 `05b32add768ed71eb2470f0d9960b06cbec06d201158bb09837ec490fcee1b79`. Git verified the complete bundle. Restoring it into an empty mirror reproduced both the original M7 branch tip and the M6 worktree branch tip. The 21 local M6 evidence files were copied and hash-checked before the worktree and its branch were removed. The rewritten repository has one branch, `main`.

All 9 milestone commits retained their messages, author and committer identities and timestamps, and mapped parents. Each file path, mode and byte sequence was compared with the corresponding tree restored from the backup. The comparison found 48 changed file versions. The changes replaced the absolute home path with `~`, redacted the per-user temporary-directory token, and removed the recording-indicator image and its Markdown link. The removed image blob is unreachable from main.

The milestone scan covered 462 distinct reachable blobs, including binaries. The absolute home path and temporary-directory token were absent. Both the restored backup and the rewritten history passed Git object validation.

| Old commit | New commit | Changed paths |
| --- | --- | ---: |
| `473e89235d71ca77a21fdfcd0159864f5da2651e` | `ac1307a0db4b10851c651eb6a0262aeaf94e3520` | 6 |
| `c037e1ea48d8023d4c4b7bde6b9b2fe410b88c64` | `84a7d42cdbd0000db9dd1a6d975ff8df7d32743f` | 16 |
| `78f63cb2dcb9bab0c649fcbd5c956fd007090cf5` | `db674921a9de7ddf37df1006706306d95facaa6c` | 21 |
| `f14fa39e46105e72a70a36f06cb2fc31d3a0702e` | `922a07db8641d37ebbc69ec83f3ded9d5ab4aa75` | 27 |
| `2fcfbb9ceadefae8af2551ac9ea75fd4dde2f3fe` | `459c602dfea6fd73eb3599bb7d00147dfb7bf669` | 39 |
| `90dd1e63ad0b20ac560a9cac296cd1136d28e2b6` | `2ea6221c2f850d60e79fb33d4bd9cac8027fbef3` | 51 |
| `f7c2ddc6c1c6df4dde3982360f3a4f57f28abccb` | `e03e0060eb64ffeda86cb3068b3d4be9391a76b6` | 51 |
| `bbbf341d726cb171e6619c49bdcf7710213c52ef` | `725c8903378e69fad3f095f6e5f2cddbf9be956e` | 51 |
| `e3f1d494778927edb88bdd437fd5c4da12dea678` | `36d17a7e9f72b97f9cda1f4d0b6ccf787fcac931` | 51 |

## Approved account matches

Every permitted account match occurs in `github.com/rengwu/focuser`. The table gives the location in each distinct file version, including this verification record.

| File | Line | Account column | Revisions containing the match |
| --- | ---: | ---: | --- |
| `docs/wiki/build/m5-release.md` | 21 | 83 | `e03e006`, `725c890`, `36d17a7` and the follow-up |
| `docs/wiki/build/m7-measure-publish.md` | 20 | 85 | `e03e006`, `725c890`, `36d17a7` and the follow-up |
| `docs/wiki/decisions.md` | 61 | 55 | `e03e006`, `725c890`, `36d17a7` and the follow-up |
| This verification record | 29 | 53 | Hash-reference follow-up |

The follow-up updates the wiki’s milestone references and links this report from the build index.
