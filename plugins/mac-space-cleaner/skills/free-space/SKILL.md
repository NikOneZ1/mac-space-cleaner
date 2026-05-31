---
name: free-space
description: >-
  Free up disk space on a Mac safely. Scans for reclaimable space — app
  caches, developer caches (npm/uv/cargo/gradle/…), local AI models
  (Ollama/HuggingFace), Trash, Xcode build data, Docker images, leftover data
  from uninstalled apps, old node_modules, and large stray files — then deletes
  only what the user approves. Use when the user says their Mac is low on disk
  space, the startup disk is full, or asks to clean up / free space / reclaim
  storage on macOS.
allowed-tools: >-
  Bash(du *), Bash(df *), Bash(ls *), Bash(stat *), Bash(lsof *),
  Bash(ollama list), Bash(docker system df), Bash(tmutil listlocalsnapshots *),
  Bash(brew --cache)
---

# Free Up Space on macOS

Reclaim disk space **safely and interactively**. You scan first, show the user
what's recoverable, and delete only what they explicitly approve.

This skill is for macOS only. If the OS is not Darwin, say so and stop.

## Golden rules — never break these

1. **Scan before you delete.** Always run the scanner and show the report first.
2. **Confirm every deletion group** with the user before removing anything. Use
   `AskUserQuestion` with multi-select. Never delete on your own initiative.
3. **Never touch user data.** Off-limits, no exceptions: `~/Documents`,
   `~/Desktop`, `~/Pictures`/Photos Library, `~/Movies`, `~/Music`, iCloud Drive,
   Mail, Messages, Keychains, `~/.ssh`, `~/.gnupg`, `.env` files, password
   stores, and the *only* copy of any iOS/Time-Machine backup.
4. **Cache ≠ data.** Only delete things that regenerate (caches, build
   artifacts) or are re-downloadable (model weights, package caches), or data
   belonging to apps the user has uninstalled.
5. **Verify "orphans."** The scanner's uninstalled-app list is a *heuristic*.
   Before deleting any app's leftover data, confirm the app is really gone
   (`ls /Applications "$HOME/Applications" /Applications/Utilities`). Shared
   vendor folders are traps — e.g. `Google` is Chrome's, not orphaned.
6. **Warn about running apps.** Clearing an app's cache while it runs can glitch
   it. Tell the user to quit it first (Electron apps especially). Never force-quit.
7. **No broad/dangerous removes.** Never `rm -rf ~`, `~/Library`, `/`, or any
   path with an unexpanded variable. Delete specific, named paths only. Quote
   paths with spaces. Never use `sudo`.
8. **Docker disk image:** never delete `Docker.raw` directly — it wipes
   containers/volumes. Only suggest Docker Desktop → *Settings → Resources →
   Purge data*, or `docker system prune` for unused images.
9. **Prefer reversible.** When unsure and the item is small, move to `~/.Trash`
   instead of `rm` so the user can recover it.

## Step 1 — Scan (read-only)

Run the scanner. It deletes nothing.

```!
bash ${CLAUDE_SKILL_DIR}/scripts/scan.sh
```

Note current free space from the report header so you can show before/after.

## Step 2 — Summarize

Present a tight summary: current free space, then a table of categories with
their reclaimable sizes. Group them as the scanner labels them:

- **[SAFE]** — pure caches, Trash, build artifacts. Regenerate automatically.
- **[MODELS]** — local AI models / package caches. Re-downloadable.
- **[REVIEW]** — orphaned app data, node_modules, Docker, backups, big files.

Call out the single biggest wins. If something is risky (e.g. an iOS backup
that may be the only one, Xcode Archives, Docker with active containers), flag
it explicitly and recommend keeping it.

## Step 3 — Ask what to clean

Use `AskUserQuestion` (multi-select). Offer the [SAFE] bucket as the
recommended default. Put [MODELS] and [REVIEW] groups as separate options with
honest descriptions of what's lost and how to get it back. For orphaned apps,
list the specific apps so the user recognizes them.

## Step 4 — Delete only the approved groups

Record `df -k /` before. Then, for each approved group, use these safe recipes:

- **Claude Desktop VM:** re-check it's inactive (`lsof …/vm_bundles/*/*.img`
  returns nothing). Then `rm -rf ~/Library/Application\ Support/Claude/vm_bundles/*.bundle`.
- **Trash:** `find ~/.Trash -mindepth 1 -maxdepth 1 -exec rm -rf {} +`
- **Caches:** delete *named* entries, e.g. `rm -rf ~/Library/Caches/<app>`.
  Never remove the whole `~/Library`.
- **Dev caches:** prefer native cleaners when present —
  `npm cache clean --force`, `brew cleanup -s`, `uv cache clean`,
  `yarn cache clean`, `pnpm store prune`, `go clean -cache`,
  `pod cache clean --all`. Otherwise `rm -rf` the specific cache dir.
- **Local AI models:** for Ollama, `ollama list` then `ollama rm <model>` per
  model (keeps manifests consistent). For HuggingFace/torch, `rm -rf` the cache
  dir. Confirm the user doesn't need them locally first.
- **Xcode:** `rm -rf ~/Library/Developer/Xcode/DerivedData/*` and, if approved,
  `~/Library/Developer/Xcode/iOS\ DeviceSupport/*`. Never delete Archives unless
  the user says so.
- **Orphaned app data:** verify the app is uninstalled, then remove its data
  across `Application Support`, `Caches`, `Containers`, `Group Containers`,
  `Preferences/<bundleid>.plist`, `HTTPStorages`, `Saved Application State`,
  and `Logs`. Match by name and bundle id.
- **node_modules:** only for projects the user confirms are inactive. `rm -rf`
  the `node_modules` dir; it rebuilds with `npm install`.
- **Old Node versions (nvm):** keep the current/default + latest; remove others
  from `~/.nvm/versions/node/`.
- **Time Machine local snapshots:** `tmutil deletelocalsnapshots /` (explain
  these are usually auto-managed).
- **Large stray files / old installers:** confirm each individually before `rm`.

Run deletions, capturing roughly how much each freed.

## Step 5 — Report

Show `df -h /` before vs after and total reclaimed. Note that free space may
rise by *more* than you deleted, because macOS releases purgeable/snapshot
space as the disk empties. List anything you intentionally left and why
(running apps, Docker image, backups). Offer the in-app-only items the scanner
can't safely touch (e.g. Telegram media: Settings → Data and Storage → Storage
Usage → Clear Cache).

## Tone

Be concrete with sizes and paths. Be conservative: when in doubt, keep it and
tell the user how to remove it themselves. The user should always understand
exactly what is about to be deleted before it happens.
