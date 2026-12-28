#!/bin/sh
# Run from any directory. Hyprland, D-Bus, umu-run, and /proc are stubbed.
set -eu

root=$(CDPATH='' cd -- "$(dirname "$0")/../.." && pwd)
tmp=$(mktemp -d "${TMPDIR:-/tmp}/launch-battlenet.XXXXXXXX")
trap 'rm -rf "$tmp"' EXIT
trap 'exit 1' HUP INT TERM

mkdir -p "$tmp/bin" "$tmp/prefix/drive_c/Program Files (x86)/Battle.net" "$tmp/other-prefix" "$tmp/proc"
ln -s . "$tmp/prefix/pfx"
: > "$tmp/prefix/drive_c/Program Files (x86)/Battle.net/Battle.net Launcher.exe"

cat > "$tmp/bin/hyprctl" <<'STUB'
#!/bin/sh
if [ "$1" = clients ] && [ "$2" = -j ]; then
  cat "$HYPR_CLIENTS_FILE"
  exit 0
fi
if [ "$1" = dispatch ]; then
  printf 'hyprctl:%s\n' "$2" >> "$TEST_LOG"
  exit 0
fi
exit 1
STUB

cat > "$tmp/bin/busctl" <<'STUB'
#!/bin/sh
case "$*" in
  *"get-property org.kde.StatusNotifierWatcher"*)
    cat "$SNI_ITEMS_FILE"
    ;;
  *"GetConnectionUnixProcessID s :1.10"*)
    echo "u 1001"
    ;;
  *"GetConnectionUnixProcessID s :1.20"*)
    echo "u 1002"
    ;;
  *"org.kde.StatusNotifierItem Activate ii 0 0"*)
    # Extract service name (argument after "call")
    while [ "$1" != call ]; do shift; done
    shift
    printf 'sni-activate:%s:%s\n' "$1" "$2" >> "$TEST_LOG"
    if [ "${SNI_RESTORES_WINDOW:-0}" = 1 ]; then
      printf '[{"mapped":true,"class":"steam_app_battlenet","title":"Battle.net","address":"0xrestored"}]\n' > "$HYPR_CLIENTS_FILE"
    fi
    ;;
  *)
    exit 1
    ;;
esac
STUB

cat > "$tmp/bin/umu-run" <<'STUB'
#!/bin/sh
printf 'umu-run:verb=%s:pfx=%s:exe=%s\n' "${PROTON_VERB:-}" "${WINEPREFIX:-}" "$1" >> "$TEST_LOG"
if [ "${UMU_RESTORES_WINDOW:-0}" = 1 ]; then
  printf '[{"mapped":true,"class":"steam_app_battlenet","title":"Battle.net","address":"0xruninprefix"}]\n' > "$HYPR_CLIENTS_FILE"
fi
STUB

cat > "$tmp/bin/fake-omarchy-launch" <<'STUB'
#!/bin/sh
printf 'omarchy-launch:%s\n' "$*" >> "$TEST_LOG"
STUB

chmod +x "$tmp/bin/hyprctl" "$tmp/bin/busctl" "$tmp/bin/umu-run" "$tmp/bin/fake-omarchy-launch"

export PATH="$tmp/bin:$PATH"
export BATTLENET_PREFIX="$tmp/prefix"
export OMARCHY_LAUNCH_BATTLENET="$tmp/bin/fake-omarchy-launch"
export BATTLENET_PROC_ROOT="$tmp/proc"
export BATTLENET_WAIT_TRIES=2
export BATTLENET_WAIT_INTERVAL=0
export HYPR_CLIENTS_FILE="$tmp/clients.json"
export SNI_ITEMS_FILE="$tmp/sni.json"
export TEST_LOG="$tmp/log"

failures=0

check() {
  if [ "$2" != "$3" ]; then
    printf 'FAIL %s\n  expected:\n%s\n  actual:\n%s\n' "$1" "$2" "$3"
    failures=$((failures + 1))
  fi
}

reset_state() {
  rm -rf "$tmp/proc"
  mkdir -p "$tmp/proc"
  : > "$TEST_LOG"
  printf '[]\n' > "$HYPR_CLIENTS_FILE"
  printf '{"type":"as","data":[]}\n' > "$SNI_ITEMS_FILE"
  export SNI_RESTORES_WINDOW=0
  export UMU_RESTORES_WINDOW=0
}

add_proc() {
  pid=$1
  cmdline=$2
  wineprefix=$3
  mkdir -p "$tmp/proc/$pid"
  printf '%s\0' "$cmdline" > "$tmp/proc/$pid/cmdline"
  printf 'HOME=/tmp\0WINEPREFIX=%s\0' "$wineprefix" > "$tmp/proc/$pid/environ"
}

run_launcher() {
  "$root/omarchy/bin/launch-battlenet" "$@"
}

# 1. --help passes directly to Omarchy's launcher even when a window exists.
reset_state
printf '[{"mapped":true,"class":"steam_app_battlenet","title":"Battle.net","address":"0x123"}]\n' > "$HYPR_CLIENTS_FILE"
run_launcher --help
check '--help passthrough' 'omarchy-launch:--help' "$(cat "$TEST_LOG")"

# 2. Already-visible Battle.net window is focused with no D-Bus or umu calls,
#    ignoring World of Warcraft and unmapped windows.
reset_state
printf '[{"mapped":true,"class":"steam_app_battlenet","title":"World of Warcraft","address":"0xwow"},{"mapped":false,"class":"steam_app_battlenet","title":"Battle.net","address":"0xhidden"},{"mapped":true,"class":"steam_app_battlenet","title":"Battle.net","address":"0xbnet"}]\n' > "$HYPR_CLIENTS_FILE"
run_launcher
check 'focus open Battle.net window' 'hyprctl:hl.dsp.focus({ window = "address:0xbnet" })' "$(cat "$TEST_LOG")"

# 3. Tray-hidden Battle.net restores via double SNI Activate on matching prefix only.
reset_state
add_proc 1001 'C:\Program Files (x86)\Battle.net\Battle.net.exe --from-launcher' "$tmp/other-prefix"
add_proc 1002 'C:\Program Files (x86)\Battle.net\Battle.net.exe --from-launcher' "$tmp/prefix/pfx/"
printf '[{"mapped":false,"class":"steam_app_battlenet","title":"Battle.net","address":"0xhidden"}]\n' > "$HYPR_CLIENTS_FILE"
printf '{"type":"as","data":[":1.10/StatusNotifierItem",":1.20/StatusNotifierItem"]}\n' > "$SNI_ITEMS_FILE"
export SNI_RESTORES_WINDOW=1
run_launcher
expected_sni='sni-activate::1.20:/StatusNotifierItem
sni-activate::1.20:/StatusNotifierItem
hyprctl:hl.dsp.focus({ window = "address:0xrestored" })'
check 'restore from tray via double SNI Activate' "$expected_sni" "$(cat "$TEST_LOG")"

# 4. Tray-hidden Battle.net without SNI falls back to PROTON_VERB=runinprefix.
reset_state
add_proc 1002 'C:\Program Files (x86)\Battle.net\Battle.net.exe --from-launcher' "$tmp/prefix/pfx/"
export UMU_RESTORES_WINDOW=1
run_launcher
expected_fallback="umu-run:verb=runinprefix:pfx=$tmp/prefix:exe=$tmp/prefix/drive_c/Program Files (x86)/Battle.net/Battle.net Launcher.exe
hyprctl:hl.dsp.focus({ window = \"address:0xruninprefix\" })"
check 'fallback to PROTON_VERB=runinprefix when SNI missing' "$expected_fallback" "$(cat "$TEST_LOG")"

# 5. Tray-hidden Battle.net where SNI Activate fails to map a window falls back to runinprefix.
reset_state
add_proc 1002 'C:\Program Files (x86)\Battle.net\Battle.net.exe --from-launcher' "$tmp/prefix/pfx/"
printf '{"type":"as","data":[":1.20/StatusNotifierItem"]}\n' > "$SNI_ITEMS_FILE"
export SNI_RESTORES_WINDOW=0
export UMU_RESTORES_WINDOW=1
run_launcher
expected_sni_fallback="sni-activate::1.20:/StatusNotifierItem
sni-activate::1.20:/StatusNotifierItem
umu-run:verb=runinprefix:pfx=$tmp/prefix:exe=$tmp/prefix/drive_c/Program Files (x86)/Battle.net/Battle.net Launcher.exe
hyprctl:hl.dsp.focus({ window = \"address:0xruninprefix\" })"
check 'fallback to PROTON_VERB=runinprefix when SNI does not restore' "$expected_sni_fallback" "$(cat "$TEST_LOG")"

# 5. Helper-only process or different-prefix Battle.net does not block cold launch.
reset_state
add_proc 1001 'C:\Program Files (x86)\Battle.net\Battle.net.exe --from-launcher' "$tmp/other-prefix"
add_proc 1002 'C:\Program Files (x86)\Battle.net\Battle.net.exe --type=gpu-process' "$tmp/prefix/pfx/"
printf '[{"mapped":true,"class":"steam_app_battlenet","title":"World of Warcraft","address":"0xwow"}]\n' > "$HYPR_CLIENTS_FILE"
run_launcher --with-mangohud
check 'cold launch when only WoW/other-prefix/helper exist' 'omarchy-launch:--with-mangohud' "$(cat "$TEST_LOG")"

[ "$failures" -eq 0 ] || exit 1
echo 'launch-battlenet: ok'
