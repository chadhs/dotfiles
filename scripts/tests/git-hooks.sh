#!/bin/sh
# Exercise the global hooks using only disposable repositories and Git config.
set -eu

hooks=$(CDPATH='' cd -- "$(dirname "$0")/../../utils/git-hooks" && pwd)
tmp=$(mktemp -d "${TMPDIR:-/tmp}/dotfiles-hooks.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
tmp=$(CDPATH='' cd -- "$tmp" && pwd -P)
cd "$tmp"
mkdir "$tmp/templates"

test_git() {
  # In particular, don't inherit GIT_DIR, GIT_WORK_TREE, or injected config.
  env -i PATH="$PATH" HOME="$tmp" GIT_CONFIG_NOSYSTEM=1 \
    GIT_CONFIG_GLOBAL="$tmp/.gitconfig" GIT_TEMPLATE_DIR="$tmp/templates" git "$@"
}

test_git config --global user.name "Hook Test"
test_git config --global user.email "hooks@example.invalid"
test_git config --global core.hooksPath "$hooks"

repo="$tmp/source repo"
clone="$tmp/clone"
linked="$tmp/linked checkout"
test_git init -q "$repo"
mkdir "$repo/.husky"
for name in pre-commit commit-msg post-checkout; do
  cat > "$repo/.husky/$name" <<'EOF'
#!/bin/sh
echo "$0" >> "$HOME/unexpected-hooks"
EOF
  chmod +x "$repo/.husky/$name"
done
test_git -C "$repo" add .husky
test_git -C "$repo" commit -qm "Fixture with untrusted hooks"
test_git clone -q "$repo" "$clone"
if [ -e "$tmp/unexpected-hooks" ]; then
  echo "Tracked hooks ran during commit or clone:" >&2
  cat "$tmp/unexpected-hooks" >&2
  exit 1
fi

# Git shares the installed hooks between the main and linked worktrees.
mkdir -p "$clone/.git/hooks"
cat > "$clone/.git/hooks/post-checkout" <<'EOF'
#!/bin/sh
echo "$# $3" > "$HOME/checkout-args"
EOF
cat > "$clone/.git/hooks/commit-msg" <<'EOF'
#!/bin/sh
cat "$1" > "$HOME/filtered"
exit 1
EOF
chmod +x "$clone/.git/hooks/post-checkout" "$clone/.git/hooks/commit-msg"
test_git -C "$clone" worktree add -q --detach "$linked" HEAD
[ "$(cat "$tmp/checkout-args")" = "3 1" ]

printf 'Subject\n\nCo-authored-by: Human <human@example.invalid>\n' > "$tmp/expected"
cp "$tmp/expected" "$tmp/message"
printf 'Co-authored-by: Claude <claude@example.invalid>\nMade-with: Cursor\n' >> "$tmp/message"
for tree in "$clone" "$linked"; do
  rm -f "$tmp/filtered"
  if test_git -C "$tree" commit -q --allow-empty -F "$tmp/message"; then
    echo "Installed commit-msg hook failed to reject commit in $tree" >&2
    exit 1
  fi
  cmp "$tmp/expected" "$tmp/filtered"
done
[ ! -e "$tmp/unexpected-hooks" ]
echo "Git hook tests passed"
