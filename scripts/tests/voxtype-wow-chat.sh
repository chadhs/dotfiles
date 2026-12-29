#!/bin/sh
# Run from any directory. Popups and clipboard writes go to stubs, never the live desktop.
set -eu

root=$(CDPATH='' cd -- "$(dirname "$0")/../.." && pwd)
tmp=$(mktemp -d "${TMPDIR:-/tmp}/voxtype-wow-chat.XXXXXXXX")
trap 'rm -rf "$tmp"' EXIT
trap 'exit 1' HUP INT TERM

mkdir "$tmp/bin"
cat > "$tmp/bin/omarchy-notification-send" <<'STUB'
#!/bin/sh
printf '%s\n' "$*" > "$POPUP_LOG.part"
mv "$POPUP_LOG.part" "$POPUP_LOG"
echo 7
STUB
chmod +x "$tmp/bin/omarchy-notification-send"

cat > "$tmp/bin/wl-copy" <<'STUB'
#!/bin/sh
printf '%s\n' "$*" > "$CLIP_ARGS"
cat > "$CLIP_TEXT"
STUB
chmod +x "$tmp/bin/wl-copy"

export POPUP_LOG="$tmp/popup" CLIP_ARGS="$tmp/clip-args" CLIP_TEXT="$tmp/clip-text" XDG_RUNTIME_DIR="$tmp"
PATH="$tmp/bin:$PATH"

failures=0

run() { printf '%s' "$1" | bash "$root/omarchy/bin/voxtype-wow-chat"; }

check() {
  if [ "$2" != "$3" ]; then
    printf 'FAIL %s\n  expected: [%s]\n  actual:   [%s]\n' "$1" "$2" "$3"
    failures=$((failures + 1))
  fi
}

fresh() { rm -f "$tmp/voxtype-wow-chat.channel"; }

# Starts from the party default; "then_routes" keeps the channel from before.
routes() { fresh; then_routes "$1" "$2"; }
then_routes() { check "$1" "$2" "$(run "$1")"; }

# Spoken channels, with the punctuation and casing Parakeet may add.
routes 'Party chat, need a second.' '/p need a second.'
routes 'Raid chat. Stack on me.' '/ra Stack on me.'
routes 'raid chat stack on me' '/ra stack on me'
routes 'Guild chat: hello everyone' '/g hello everyone'
routes 'Say, chat, nice mount!' '/s nice mount!'
routes 'Battleground chat, defend the flag' '/bg defend the flag'
routes 'Battle ground chat. Defend' '/bg Defend'
routes 'BG chat, incoming farm' '/bg incoming farm'
routes 'B.G. chat incoming' '/bg incoming'
routes 'Instance chat, pulling now' '/instance pulling now'
routes 'Reply, on my way' '/r on my way'
routes 'Reply chat, on my way' '/r on my way'
routes 'Reply on my way' '/r on my way'

# Likely mishearings.
routes 'Rate chat stack on me' '/ra stack on me'
routes 'Build chat hello' '/g hello'

# Ordinary sentences stay whole and go to party.
routes 'Need mana' '/p Need mana'
routes 'Raid starts at eight' '/p Raid starts at eight'
routes 'Say that again?' '/p Say that again?'
routes 'Guild bank is full' '/p Guild bank is full'
routes 'I said it in raid chat earlier' '/p I said it in raid chat earlier'
routes 'Party chatter is loud' '/p Party chatter is loud'
routes 'Battleground is starting' '/p Battleground is starting'
routes 'Instance is locked' '/p Instance is locked'
routes 'Replying in a second' '/p Replying in a second'
routes 'I will reply later' '/p I will reply later'
routes 'Reply, chatter is loud' '/r chatter is loud'

# The last channel sticks until another is named.
routes 'Raid chat, stack on me' '/ra stack on me'
then_routes 'Now spread out' '/ra Now spread out'
then_routes 'I said it in guild chat earlier' '/ra I said it in guild chat earlier'
then_routes 'Party chat, need mana' '/p need mana'
then_routes 'Thanks' '/p Thanks'
then_routes 'Battleground chat' '/bg'
then_routes 'Two at the farm' '/bg Two at the farm'
then_routes 'Instance chat.' '/instance'
then_routes 'Two left' '/instance Two left'
then_routes 'Reply, busy' '/r busy'
then_routes 'Back in ten' '/r Back in ten'
then_routes 'Which chat?' '/r'
then_routes 'Reply.' '/r'
then_routes 'Reply chat.' '/r'

# A channel alone switches with a bare command: never the words, and never empty,
# which Voxtype would replace with the words.
routes 'Guild chat.' '/g'
then_routes 'Grats!' '/g Grats!'

# "Which chat" sends nothing and changes nothing, but only on its own.
then_routes 'Which chat?' '/g'
then_routes 'Still here' '/g Still here'
then_routes 'Which chat are we using?' '/g Which chat are we using?'

# Back to party after a long break, or if the saved channel is unreadable.
touch -d '119 minutes ago' "$tmp/voxtype-wow-chat.channel"
then_routes 'Still guild' '/g Still guild'
touch -d '121 minutes ago' "$tmp/voxtype-wow-chat.channel"
then_routes 'New session' '/p New session'
echo nonsense > "$tmp/voxtype-wow-chat.channel"
then_routes 'Hello' '/p Hello'

# Edges: line breaks, nothing at all.
routes "  Raid chat, one
two  " '/ra one two'
routes '   ' ''

popup() {
  rm -f "$tmp/popup"
  run "$1" > /dev/null
  tries=0
  while [ ! -f "$tmp/popup" ] && [ "$tries" -lt 50 ]; do
    sleep 0.1
    tries=$((tries + 1))
  done
  cat "$tmp/popup" 2>/dev/null || echo 'no popup'
}

case $(popup 'Raid chat, stack on me') in
  *'RAID stack on me') ;;
  *) check 'popup names the channel' '... RAID stack on me' "$(cat "$tmp/popup")" ;;
esac

case $(popup 'Which chat?') in
  *'RAID Current voice channel') ;;
  *) check '"which chat" shows the channel' 'RAID Current voice channel' "$(cat "$tmp/popup")" ;;
esac
case $(popup 'Say chat') in
  *'SAY Switched, nothing to send') ;;
  *) check 'popup confirms a switch' 'SAY Switched, nothing to send' "$(cat "$tmp/popup")" ;;
esac

fresh
long=$(printf '%0253d' 0)
case $(popup "$long") in
  *'too long'*) ;;
  *) check 'popup warns past 255 characters' 'too long' 'no warning' ;;
esac
fresh
case $(popup "${long%0}") in
  *'too long'*) check 'popup allows exactly 255 characters' 'no warning' 'too long' ;;
esac

# Clipboard copies must pass --sensitive and match the formatted chat line.
clip_check() {
  rm -f "$CLIP_ARGS" "$CLIP_TEXT"
  run "$1" > /dev/null
  check "clipboard args ($1)" '--sensitive' "$(cat "$CLIP_ARGS" 2>/dev/null || true)"
  check "clipboard text ($1)" "$2" "$(cat "$CLIP_TEXT" 2>/dev/null || true)"
}

fresh
clip_check 'Raid chat, stack on me' '/ra stack on me'
clip_check 'Guild chat' '/g'
clip_check 'Which chat?' '/g'

rm -f "$CLIP_ARGS" "$CLIP_TEXT"
run '   ' > /dev/null
if [ -e "$CLIP_ARGS" ] || [ -e "$CLIP_TEXT" ]; then
  check 'empty input skips wl-copy' 'not called' 'called'
fi

[ "$failures" -eq 0 ] || exit 1
echo 'voxtype-wow-chat: ok'
