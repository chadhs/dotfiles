#!/bin/sh
# omarchy post-update — health check to run after `omarchy update` and/or
# `omarchy plugin update`.
#
# Emits PASS/INFO/WARN/FAIL per check like doctor.sh (INFO = expected state,
# WARN = look at eventually); exits non-zero when FAILs exist. Safe to re-run.
#
# Read-only: never patches plugins, restarts the shell, or sends notifications.
# Repairs are explicit: sh scripts/omarchy-repair-switcharoo.sh.
#
# Checks:
#   1. switcharoo patch applied (report only)
#   1b. patch sentinels present in the applied Switcher.qml (report only)
#   2. switcharoo global shortcuts + sentinel binds live
#   3. switchboard service responds
#   4. hyprctl configerrors empty
#   5. shell.json and temporary T3 Code override vs packaged templates
#   6. doctor.sh (symlink integrity and the rest)

## resolve paths (safe to run from anywhere)
SCRIPT_DIR="$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)"
REPO_ROOT="$(CDPATH='' cd -- "${SCRIPT_DIR}/.." && pwd)"

pass_count=0; info_count=0; warn_count=0; fail_count=0
pass(){ printf 'PASS  %s\n' "$1"; pass_count=$((pass_count+1)); }
info(){ printf 'INFO  %s\n' "$1"; info_count=$((info_count+1)); }
warn(){ printf 'WARN  %s\n' "$1"; warn_count=$((warn_count+1)); }
fail(){ printf 'FAIL  %s\n' "$1"; fail_count=$((fail_count+1)); }

SWITCHAROO_CLONE="${HOME}/.config/omarchy/plugins/io.github.gabrielvincent.switcharoo"
PATCH_FILE="${REPO_ROOT}/omarchy/plugins/patches/switcharoo-local.patch"

## 0. tool prerequisites (guarded so partial installs degrade to WARN, not crash)
HAVE_GIT=0; HAVE_JQ=0
command -v git >/dev/null 2>&1 && HAVE_GIT=1
command -v jq >/dev/null 2>&1 && HAVE_JQ=1

## 1. switcharoo patch
if [ ! -d "$SWITCHAROO_CLONE" ]; then
  fail "switcharoo clone missing: $SWITCHAROO_CLONE (omarchy plugin add gabrielvincent/omarchy-switcharoo first)"
elif [ ! -f "$PATCH_FILE" ]; then
  fail "patch snapshot missing: $PATCH_FILE"
elif [ "$HAVE_GIT" != "1" ]; then
  fail "git not found — cannot verify the switcharoo patch"
else
  local_diff="$(git -C "$SWITCHAROO_CLONE" diff 2>/dev/null)"
  if [ -z "$local_diff" ]; then
    fail "switcharoo patches absent; repair explicitly: sh scripts/omarchy-repair-switcharoo.sh"
  else
    # Prefix-normalized compare: the snapshot may be generated as a tree diff
    # (a/, b/) while the clone's worktree diff honors diff.mnemonicPrefix
    # (i/, w/) — content is what matters.
    normalize_diff() {
      sed -e 's|^diff --git [aiw]/\([^ ]*\) [biw]/|diff --git \1 |' \
          -e 's|^--- [aiw]/|--- |' \
          -e 's|^\+\+\+ [biw]/|+++ |'
    }
    if [ "$(git -C "$SWITCHAROO_CLONE" diff | normalize_diff)" = "$(normalize_diff < "$PATCH_FILE")" ]; then
      pass "switcharoo patch in place"
    else
      warn "switcharoo clone differs from snapshot — if these are intended re-ports, regenerate: git -C ~/.config/omarchy/plugins/io.github.gabrielvincent.switcharoo diff > ~/dotfiles/omarchy/plugins/patches/switcharoo-local.patch"
    fi
  fi
fi

## 1b. patch sentinels present in the applied QML (loud failure)
# A pass above proves the diff matched or applied — not that the plugin code
# actually carries the change (a stale snapshot can apply cleanly and still
# be wrong). Assert the patch's distinctive strings in the clone; extend
# PATCH_SENTINELS when switcharoo-local.patch gains hunks.
PATCH_SENTINELS="omarchy-window-raise-front releaseModifiers readShellConfigFromFile"
if [ -d "$SWITCHAROO_CLONE" ] && [ -f "$SWITCHAROO_CLONE/Switcher.qml" ]; then
  missing_sentinels=""
  for sentinel in $PATCH_SENTINELS; do
    grep -q "$sentinel" "$SWITCHAROO_CLONE/Switcher.qml" 2>/dev/null ||
      missing_sentinels="$missing_sentinels $sentinel"
  done
  if [ -z "$missing_sentinels" ]; then
    pass "patch sentinels present in Switcher.qml"
  else
    fail "patch sentinels missing from Switcher.qml:$missing_sentinels (stale or half-applied patch; re-port: see omarchy/plugins/patches/README.md)"

  fi
fi

## 2. switcharoo global shortcuts + sentinel binds
if command -v hyprctl >/dev/null 2>&1 && command -v jq >/dev/null 2>&1 && hyprctl -j activewindow >/dev/null 2>&1; then
  shortcuts="$(hyprctl globalshortcuts 2>/dev/null)"
  for sc in next previous; do
    case "$shortcuts" in
      *"omarchy-switcharoo:$sc"*) pass "global shortcut omarchy-switcharoo:$sc registered" ;;
      *) fail "global shortcut omarchy-switcharoo:$sc missing (plugin loaded? shell restarted?)" ;;
    esac
  done

  switcharoo_binds="$(hyprctl -j binds 2>/dev/null | jq '[.[] | select(.description == "Switcharoo switcher")] | length')"
  if [ "${switcharoo_binds:-0}" -ge 1 ]; then
    pass "switcharoo sentinel binds present ($switcharoo_binds: alt+tab family, see omarchy/hypr/bindings.lua)"
  else
    fail "no 'Switcharoo switcher' binds found (plugin checks for this sentinel; see omarchy/hypr/bindings.lua)"
  fi

  # desktop profile: Switchboard; laptop profile: Spaceview (Switchboard's
  # source is unavailable there; see omarchy/hypr/laptop/bindings.lua)
  if hyprctl -j binds 2>/dev/null | jq -e '.[] | select(.description == "Switchboard: window overview" or .description == "Spaceview: window overview")' >/dev/null 2>&1; then
    pass "window overview binding present (Switchboard or Spaceview)"
  else
    warn "window overview binding missing (super+shift+backslash; see omarchy/hypr/bindings.lua or omarchy/hypr/laptop/bindings.lua)"
  fi

  if hyprctl -j binds 2>/dev/null | jq -e '.[] | select(.description == "Vicinae")' >/dev/null 2>&1; then
    pass "vicinae SUPER+SPACE bind present"
  else
    warn "vicinae SUPER+SPACE bind missing (see omarchy/hypr/bindings.lua)"
  fi

  errors="$(hyprctl configerrors 2>/dev/null)"
  if [ -z "$errors" ]; then
    pass "hyprctl configerrors clean"
  else
    fail "hyprctl configerrors: $errors"
  fi
else
  info "hyprctl/jq not reachable — skipping live-bind checks (run inside the Hyprland session)"
fi

## 3. switchboard service responds
if [ "$HAVE_JQ" != "1" ]; then
  info "jq not found — skipping switchboard service check"
elif command -v omarchy-shell >/dev/null 2>&1 && omarchy-shell switchboard status 2>/dev/null | jq -e '.open != null' >/dev/null 2>&1; then
  pass "switchboard service responds"
else
  warn "switchboard service did not respond (omarchy-shell switchboard status)"
fi

## 4. template drift vs omarchy's current templates (report-only)
OMARCHY_TEMPLATES="${OMARCHY_PATH:-/usr/share/omarchy}"

template="$OMARCHY_TEMPLATES/config/omarchy/shell.json"
if [ "$HAVE_JQ" != "1" ]; then
  info "jq not found — skipping shell.json drift check"
elif [ ! -f "$template" ]; then
  warn "omarchy shell.json template not found at $template — skipped"
else
  missing_keys="$(for k in $(jq -r 'keys[]' "$template" 2>/dev/null); do
    # An omitted dock section inherits packaged defaults; it is not lost configuration.
    [ "$k" = "dock" ] && continue
    jq -e --arg k "$k" 'has($k)' "$REPO_ROOT/omarchy/shell.json" >/dev/null 2>&1 || echo "$k"
  done)"
  if [ -n "$missing_keys" ]; then
    warn "shell.json: omarchy template has top-level keys ours lacks: $(echo $missing_keys) — review and fold in if needed ($template)"
  else
    pass "shell.json: required sections present; omitted dock settings inherit stock defaults"
  fi
fi

# A local T3 template masks upstream fixes until we move it aside and refresh.
t3_stock="$OMARCHY_TEMPLATES/default/themed/t3code.css.tpl"
t3_override="$HOME/.config/omarchy/themed/t3code.css.tpl"
if [ -f "$t3_override" ] && grep -Fq '[data-slot="composer-shell"][data-context-row]' "$t3_override"; then
  if [ ! -f "$t3_stock" ]; then
    warn "T3 Code stock template missing at $t3_stock — review the temporary override (omarchy/README.md)"
  elif diff -u --suppress-blank-empty --label a/t3code.css.tpl --label b/t3code.css.tpl \
      "$t3_stock" "$t3_override" | cmp -s - "$REPO_ROOT/omarchy/themed/t3code-composer.patch"; then
    info "T3 Code composer workaround active — test stock after T3 or Omarchy updates (omarchy/README.md)"
  else
    warn "T3 Code template diff changed — test stock before keeping the composer workaround (omarchy/README.md)"
  fi
fi

## 5. doctor (symlink integrity + the rest)
if sh "$SCRIPT_DIR/doctor.sh" >/dev/null 2>&1; then
  pass "doctor.sh clean"
else
  fail "doctor.sh reported FAILs — run it directly for details: sh $SCRIPT_DIR/doctor.sh"
fi

echo "omarchy-post-update: $pass_count passed, $info_count info, $warn_count warnings, $fail_count failures"
[ "$fail_count" -eq 0 ] || exit 1
