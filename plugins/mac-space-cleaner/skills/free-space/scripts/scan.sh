#!/usr/bin/env bash
#
# scan.sh — READ-ONLY disk-space scanner for macOS.
# Finds reclaimable space across caches, dev tooling, AI models, leftover
# data from uninstalled apps, and more. It NEVER deletes anything.
#
# Output is a categorized, human-readable report. The orchestrating skill
# reads this report, shows it to the user, and asks before deleting.
#
# Compatible with the stock macOS bash 3.2.

set -u
LC_ALL=C

# ---------- helpers ----------------------------------------------------------

hsize() { # arg: size in KB -> human readable
  awk -v k="${1:-0}" 'BEGIN{
    if (k >= 1048576) printf "%.1f GB", k/1048576;
    else if (k >= 1024) printf "%.0f MB", k/1024;
    else printf "%d KB", k
  }'
}

kb() { # arg: path -> size in KB (0 if missing)
  [ -e "$1" ] || { echo 0; return; }
  du -sk "$1" 2>/dev/null | awk '{print $1; exit}'
}

age_days() { # arg: path -> days since last modification (or 99999)
  local m now
  m=$(stat -f %m "$1" 2>/dev/null) || { echo 99999; return; }
  now=$(date +%s)
  echo $(( (now - m) / 86400 ))
}

hr() { printf '%s\n' "------------------------------------------------------------"; }
section() { printf '\n## %s\n' "$1"; }

SAFE_KB=0      # clearly-safe reclaimable (pure cache / build artifacts / trash)
REVIEW_KB=0    # reclaimable but worth a glance (models, orphans, projects)
add_safe()   { SAFE_KB=$((SAFE_KB + ${1:-0})); }
add_review() { REVIEW_KB=$((REVIEW_KB + ${1:-0})); }

# Print "  <size>  <label>" and optionally accumulate. $1=path $2=label $3=safe|review|none
line_for() {
  local k; k=$(kb "$1")
  [ "${k:-0}" -gt 0 ] || return 0
  printf '  %-9s %s\n' "$(hsize "$k")" "$2"
  case "${3:-none}" in safe) add_safe "$k";; review) add_review "$k";; esac
}

# ---------- header -----------------------------------------------------------

echo "# macOS Disk-Space Scan (read-only)"
echo "host: $(scutil --get ComputerName 2>/dev/null || hostname)   user: $(whoami)"
df -h / | awk 'NR==1{print "  "$0} END{print "  "$0}'
echo
echo "Legend: [SAFE] regenerates automatically · [MODELS] re-downloadable · [REVIEW] verify first"

# ---------- 1. Claude Desktop VM --------------------------------------------

section "Claude Desktop VM  [SAFE if inactive]"
VM=~/Library/Application\ Support/Claude/vm_bundles
if [ -d "$VM" ]; then
  active=no
  for img in "$VM"/*/*.img; do
    [ -e "$img" ] || continue
    if lsof "$img" >/dev/null 2>&1; then active=yes; fi
  done
  k=$(kb "$VM")
  if [ "$active" = yes ]; then
    printf '  %-9s vm_bundles (VM is ACTIVE right now — do NOT delete)\n' "$(hsize "$k")"
  else
    printf '  %-9s vm_bundles (not active — rebuilds next time you use the desktop agent/VM)\n' "$(hsize "$k")"
    add_safe "$k"
  fi
else
  echo "  (none)"
fi

# ---------- 2. Trash ---------------------------------------------------------

section "Trash  [SAFE]"
line_for ~/.Trash "~/.Trash (empties the bin)" safe

# ---------- 3. User caches ---------------------------------------------------

section "Application caches  [SAFE]"
CACHES=~/Library/Caches
if [ -d "$CACHES" ]; then
  total=$(kb "$CACHES")
  printf '  %-9s ~/Library/Caches (total)\n' "$(hsize "$total")"
  add_safe "$total"
  du -sk "$CACHES"/* 2>/dev/null | sort -rn | head -8 | while read -r k p; do
    printf '      %-9s %s\n' "$(hsize "$k")" "$(basename "$p")"
  done
fi
# Electron app web caches inside Application Support (regenerate on launch)
echo "  Electron app web caches (regenerate on next launch):"
find ~/Library/Application\ Support -maxdepth 2 -type d \
  \( -name Partitions -o -name "Code Cache" -o -name GPUCache -o -name "Service Worker" -o -name CachedData \) \
  2>/dev/null | while read -r d; do
    k=$(kb "$d"); [ "${k:-0}" -gt 51200 ] || continue   # only >50MB
    printf '      %-9s %s\n' "$(hsize "$k")" "${d/#$HOME/~}"
  done

# ---------- 4. Developer caches ---------------------------------------------

section "Developer caches  [SAFE]"
BREW_CACHE=$(brew --cache 2>/dev/null)
for d in \
  ~/.npm/_cacache ~/.npm/_npx \
  ~/.cache/uv ~/.cache/pip ~/Library/Caches/pip \
  ~/.cache/yarn ~/.yarn/cache ~/Library/Caches/Yarn \
  ~/Library/pnpm/store ~/.pnpm-store \
  ~/.cache/go-build ~/go/pkg/mod/cache \
  ~/.cargo/registry/cache ~/.gradle/caches ~/.m2/repository \
  ~/.bun/install/cache ~/.deno ~/.node-gyp \
  ~/Library/Caches/ms-playwright ~/Library/Caches/Cypress \
  ~/Library/Caches/CocoaPods ~/Library/Caches/Homebrew "$BREW_CACHE"
do
  [ -n "$d" ] && line_for "$d" "${d/#$HOME/~}" safe
done

# ---------- 5. Local AI models ----------------------------------------------

section "Local AI models  [MODELS — re-downloadable]"
if command -v ollama >/dev/null 2>&1; then
  ollama list 2>/dev/null | awk 'NR>1{printf "      (ollama) %s  %s %s\n",$1,$3,$4}'
fi
for d in ~/.ollama/models ~/.cache/huggingface ~/.cache/torch \
         ~/.cache/lm-studio ~/.lmstudio ~/Library/Application\ Support/LM\ Studio \
         ~/.cache/whisper
do
  line_for "$d" "${d/#$HOME/~}" review
done

# ---------- 6. Docker --------------------------------------------------------

section "Docker  [REVIEW — keep if you use containers]"
DOCK=~/Library/Containers/com.docker.docker
if [ -d "$DOCK" ]; then
  line_for "$DOCK" "Docker disk image (only fully reclaimable via Docker Desktop > Purge data)" review
  command -v docker >/dev/null 2>&1 && docker system df 2>/dev/null | sed 's/^/      /'
else
  echo "  (Docker not installed)"
fi

# ---------- 7. Xcode / iOS ---------------------------------------------------

section "Xcode & iOS  [SAFE for DerivedData/caches; REVIEW for backups]"
line_for ~/Library/Developer/Xcode/DerivedData "Xcode DerivedData (build artifacts)" safe
line_for ~/Library/Developer/Xcode/Archives "Xcode Archives (REVIEW — app archives)" review
line_for ~/Library/Developer/Xcode/iOS\ DeviceSupport "iOS DeviceSupport (rebuilds when device reconnects)" safe
line_for ~/Library/Developer/CoreSimulator/Caches "CoreSimulator caches" safe
line_for ~/Library/Application\ Support/MobileSync/Backup "iOS device backups (REVIEW — may be your only backup!)" review

# ---------- 8. Leftover data from UNINSTALLED apps --------------------------

section "Leftover data from uninstalled apps  [REVIEW — verify each]"
# Build a blob of installed app names + bundle ids (lowercased).
INSTALLED=$(
  for dir in /Applications /Applications/Utilities "$HOME/Applications" \
             /System/Applications /System/Applications/Utilities; do
    [ -d "$dir" ] || continue
    for app in "$dir"/*.app; do
      [ -d "$app" ] || continue
      basename "$app" .app
      /usr/bin/defaults read "$app/Contents/Info" CFBundleIdentifier 2>/dev/null
    done
  done | tr '[:upper:]' '[:lower:]'
)
is_installed() { # arg: folder/bundle name
  local n; n=$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]')
  # apple/system + known shared-vendor folders are never "orphans"
  case "$n" in
    com.apple.*|*.apple.*|apple|cloudkit|clouddocs|fileprovider|mobilesync|\
    addressbook|callhistory*|syncservices|crashreporter*|icdd|icloud*|dock|\
    knowledge|biome|gamekit|geoservices|firstparty*|appstore*|.*|caches|\
    google|chrome|*virtualenv*|*pip*|*node*) return 0;;
  esac
  printf '%s\n' "$INSTALLED" | grep -qiF "$n" && return 0
  # also try matching first token (e.g. "com.tinyspeck.slackmacgap" -> "slack")
  local tok; tok=$(printf '%s' "$n" | awk -F. '{print $(NF-0)}' | sed 's/macgap//;s/desktop//')
  [ -n "$tok" ] && printf '%s\n' "$INSTALLED" | grep -qiF "$tok"
}
found_orphan=no
for base in ~/Library/Application\ Support ~/Library/Containers ~/Library/Group\ Containers; do
  for item in "$base"/*; do
    [ -d "$item" ] || continue
    name=$(basename "$item")
    is_installed "$name" && continue
    k=$(kb "$item"); [ "${k:-0}" -gt 10240 ] || continue   # only >10MB
    printf '  %-9s %s\n' "$(hsize "$k")" "${item/#$HOME/~}"
    add_review "$k"; found_orphan=yes
  done
done
[ "$found_orphan" = no ] && echo "  (no obvious orphans over 10MB — or detection was conservative)"
echo "  NOTE: heuristic. Confirm an app is truly uninstalled before deleting its data."

# ---------- 9. node_modules in projects -------------------------------------

section "node_modules in projects  [REVIEW — rebuild with install]"
for root in ~/Documents ~/Projects ~/Developer ~/Desktop ~/code ~/dev ~/work ~/src; do
  [ -d "$root" ] || continue
  find "$root" -maxdepth 5 -type d -name node_modules -prune 2>/dev/null
done | while read -r d; do
  k=$(kb "$d"); [ "${k:-0}" -gt 102400 ] || continue   # only >100MB
  printf '  %-9s %s  (untouched %sd)\n' "$(hsize "$k")" "${d/#$HOME/~}" "$(age_days "$d")"
done

# ---------- 10. Old / large Downloads ---------------------------------------

section "Downloads — installers & large old files  [REVIEW]"
find ~/Downloads -maxdepth 1 -type f \
  \( -iname '*.dmg' -o -iname '*.pkg' -o -iname '*.zip' -o -iname '*.iso' \) 2>/dev/null \
  | while read -r f; do
    k=$(kb "$f"); printf '  %-9s %s  (%sd old)\n' "$(hsize "$k")" "$(basename "$f")" "$(age_days "$f")"
  done | sort -rh | head -15

# ---------- 11. Time Machine local snapshots --------------------------------

section "Time Machine local snapshots  [REVIEW]"
snaps=$(tmutil listlocalsnapshots / 2>/dev/null | grep -c 'com.apple')
if [ "${snaps:-0}" -gt 0 ]; then
  echo "  $snaps local snapshot(s) present — hold 'purgeable' space."
  echo "  Remove with: tmutil deletelocalsnapshots / (or let macOS thin them automatically)"
else
  echo "  (none)"
fi

# ---------- 12. Big stray files ---------------------------------------------

section "Large stray files >1GB (outside Library / node_modules)  [REVIEW]"
find "$HOME" -type f -size +1G 2>/dev/null \
  -not -path "*/Library/*" -not -path "*/node_modules/*" -not -path "*/.git/*" \
  | while read -r f; do
    printf '  %-9s %s\n' "$(hsize "$(kb "$f")")" "${f/#$HOME/~}"
  done | sort -rh | head -15

# ---------- totals -----------------------------------------------------------

hr
printf 'ESTIMATED RECLAIMABLE\n'
printf '  Clearly safe (caches, trash, build artifacts):  ~%s\n' "$(hsize "$SAFE_KB")"
printf '  Worth reviewing (models, orphans, projects):    ~%s\n' "$(hsize "$REVIEW_KB")"
printf '  Combined:                                       ~%s\n' "$(hsize "$((SAFE_KB + REVIEW_KB))")"
hr
echo "Read-only scan complete. Nothing was deleted."
