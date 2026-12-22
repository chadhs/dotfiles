#!/bin/sh
# ssh -G only evaluates configuration. Never load the caller's local includes.
set -eu
umask 077
root=$(CDPATH='' cd -- "$(dirname "$0")/../.." && pwd)
tmp=$(mktemp -d "${TMPDIR:-/tmp}/dotfiles-ssh.XXXXXXXX")
trap 'rm -rf "$tmp"' EXIT

cat > "$tmp/hosts" <<'EOF'
Host trusted.invalid
  ForwardAgent yes
EOF

for template in ssh_config ssh_config_linux; do
  awk -v hosts="$tmp/hosts" '
    $1 == "Include" && $2 == "config.d/*" { print "Include \"" hosts "\""; next }
    $1 != "Include"
  ' "$root/utils/$template" > "$tmp/config"
  for host in first second trusted; do
    ssh -G -T -F "$tmp/config" "$host.invalid" > "$tmp/$host"
  done
  grep -qx 'forwardagent yes' "$tmp/trusted"
  for host in first second; do
    grep -qx 'forwardagent no' "$tmp/$host"
    grep -Eq '^controlpath .*/\.ssh/cm-[[:xdigit:]]+$' "$tmp/$host"
  done
  [ "$(grep '^controlpath ' "$tmp/first")" != "$(grep '^controlpath ' "$tmp/second")" ]
  # Git hosts serve several accounts, so they never get a shared socket.
  for host in github.com ssh.github.com gitlab.com; do
    ssh -G -T -F "$tmp/config" "$host" > "$tmp/$host"
    grep -qx 'forwardagent no' "$tmp/$host"
    if grep -Eq '^controlpath .*cm-' "$tmp/$host"; then
      echo "FAIL $template shares connections to $host" >&2
      exit 1
    fi
  done
  echo "PASS $template forwarding and control sockets"
done
