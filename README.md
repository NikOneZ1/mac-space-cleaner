# 🧹 mac-space-cleaner

A **safe, interactive** macOS disk-space cleanup skill for [Claude Code](https://claude.com/claude-code).

Your Mac says the disk is full but you "did almost nothing"? This skill finds
the space that quietly disappeared — app caches, developer & AI-model caches,
Trash, Xcode build data, Docker images, and **leftover data from apps you
uninstalled long ago** — and reclaims it. It **scans first, shows you a report,
and deletes only what you approve.** Nothing is removed without your say-so.

> Built after a real session that recovered **~100 GB** (5 GB → 103 GB free).

---

## Install

In Claude Code:

```
/plugin marketplace add NikOneZ1/mac-space-cleaner
/plugin install mac-space-cleaner@mac-space-cleaner
```

Then just ask, or run the command:

```
/mac-space-cleaner:free-space
```

…or say *"my Mac is low on space, clean it up"* and Claude will invoke it.

To update later: `/plugin marketplace update mac-space-cleaner`.

---

## What it does

1. **Scans** (read-only) every common space sink on macOS and prints a report
   grouped by safety.
2. **Summarizes** the biggest wins with sizes.
3. **Asks** which categories you want to clean (multi-select).
4. **Deletes** only the approved groups, using safe per-category recipes.
5. **Reports** before/after free space and what it intentionally left.

### Categories it checks

| Category | Examples | Safety |
| --- | --- | --- |
| App caches | `~/Library/Caches`, Electron web caches | ♻️ regenerates |
| Developer caches | npm, uv, pip, yarn, pnpm, cargo, gradle, maven, go, bun, CocoaPods, Playwright, Homebrew | ♻️ regenerates |
| Local AI models | Ollama, HuggingFace, Torch, LM Studio | ⬇️ re-downloadable |
| Trash | `~/.Trash` | ♻️ |
| Xcode / iOS | DerivedData, DeviceSupport, simulator caches | ♻️ (archives/backups protected) |
| Docker | unused images (never the data disk) | 🔎 review |
| Uninstalled apps | leftover Application Support / Containers / prefs | 🔎 review |
| Projects | stale `node_modules`, old nvm Node versions | 🔎 review |
| Misc | Time Machine local snapshots, large old installers | 🔎 review |
| Claude Desktop VM | `vm_bundles` (can grow to 10–18 GB) | ♻️ if inactive |

---

## Safety

This skill is deliberately conservative:

- **Read-only scan first** — nothing is deleted until you choose.
- **Every deletion is confirmed** via a multi-select prompt.
- **User data is never touched** — Documents, Desktop, Pictures/Photos, Mail,
  Messages, Keychains, SSH/GPG keys, iCloud Drive, and the only copy of any
  backup are all off-limits.
- **"Orphaned app" detection is a heuristic** — Claude verifies an app is
  actually uninstalled before removing its data, and skips shared vendor folders.
- **No `sudo`, no broad `rm -rf`, no Docker data-disk deletion.**

You stay in control the whole way. When in doubt, the skill keeps the file and
tells you how to remove it yourself.

---

## How it's built

```
mac-space-cleaner/
├── .claude-plugin/
│   └── marketplace.json          # marketplace manifest
└── plugins/
    └── mac-space-cleaner/
        ├── .claude-plugin/
        │   └── plugin.json        # plugin manifest
        └── skills/
            └── free-space/
                ├── SKILL.md       # the interactive cleanup playbook
                └── scripts/
                    └── scan.sh    # read-only scanner
```

The scanner (`scan.sh`) does all discovery and **never deletes**. `SKILL.md`
contains the orchestration logic and the per-category safe-deletion recipes.

---

## License

MIT © Nikita Verba
