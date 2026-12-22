#!/bin/sh
# Run from any directory. Only the disposable checkout and HOME are writable targets.
set -eu

root=$(CDPATH='' cd -- "$(dirname "$0")/../.." && pwd)
tmp=$(mktemp -d "${TMPDIR:-/tmp}/dotfiles-deploy.XXXXXXXX")
trap 'rm -rf "$tmp"' EXIT
trap 'exit 1' HUP INT TERM
tmp=$(CDPATH='' cd -- "$tmp" && pwd -P)
cd "$tmp"
bin="$tmp/bin"
fixture="$tmp/checkout"
mkdir -p "$bin" "$fixture/scripts/agents" "$fixture/shells" "$fixture/utils/git-hooks" "$fixture/omarchy"
cp "$root/deploy.sh" "$fixture/"
cp "$root/scripts/profile.sh" "$root/scripts/list-aur-packages.sh" "$fixture/scripts/"
cp "$root/scripts/agents/link-skills.sh" "$fixture/scripts/agents/"
cp -R "$root/utils/virtualenvwrapper-zsh-hooks" "$fixture/utils/"
cp "$root/omarchy/shell.json" "$fixture/omarchy/"
stock="$tmp/omarchy/config/omarchy/shell.json"
mkdir -p "${stock%/*}"
echo '{"version":1,"bar":{"layout":{"right":[{"id":"omarchy.tray"}]}}}' > "$stock"
# Only use known home-relative targets. Never deploy absolute manifest paths in tests.
awk -F'|' '$3 == ".config/git/hooks" || $3 == ".zshrc" || $3 == ".user-env" ||
           $3 == ".config/omarchy/shell.json" ||
           $3 == ".virtualenvs/postactivate" || $3 == ".virtualenvs/postdeactivate"' \
  "$root/scripts/links.conf" > "$fixture/scripts/links.conf"
echo 'repo shell' > "$fixture/shells/zshrc"
echo 'baseline' > "$fixture/shells/user-env"
echo 'test-package' > "$fixture/omarchy/aur.packages"
echo ':' > "$fixture/scripts/agents/omarchy-retire-usage.sh"
# Deploy verifies no skill links without the manage-skills definition.
mkdir -p "$fixture/utils/agents/skills/manage-skills"
: > "$fixture/utils/agents/skills/manage-skills/SKILL.md"

# Use an allowlist so a missing stub cannot fall through to a live system command.
for tool in awk basename cat chmod cmp cp cut date dirname grep mkdir mktemp readlink rm rmdir sh touch; do
  ln -s "$(PATH=/usr/bin:/bin command -v "$tool")" "$bin/$tool"
done
cat > "$bin/stub" <<'STUB'
#!/bin/sh
inject_failure() {
  if [ "$1" = "$FAILURE" ]; then
    : > "$HOME/failure-injected"
    exit 1
  fi
}
command_name=${0##*/}
case "$command_name" in
  git|curl|brew|sudo|pacman|omarchy|systemctl) : > "$HOME/external-call" ;;
esac
case "$command_name" in
  uname) if [ "${1:-}" = -m ]; then echo x86_64; else echo "$OS"; fi ;;
  id) echo tester ;;
  getent) echo 'tester:x:1000:1000::/home/tester:/usr/bin/zsh' ;;
  git)
    inject_failure git
    if [ "$1" = pull ] && [ -d "$HOME/after-pull" ]; then
      mv "$HOME/dotfiles/scripts" "$HOME/before-pull" || exit 1
      mv "$HOME/after-pull" "$HOME/dotfiles/scripts" || exit 1
    fi
    ;;
  systemctl|python3) exit 0 ;;
  sudo) [ "$1" = pacman ] && exec "$@"; exit 1 ;;
  pacman) inject_failure pacman ;;
  brew) if [ "${2:-}" = --cask ]; then inject_failure cask; else inject_failure brew; fi ;;
  omarchy)
    case "$*" in
      'pkg aur add '*) inject_failure aur ;;
      'install ai t3-code '*) inject_failure t3 ;;
      'install ai cli --check claude') [ "$FAILURE" != cli ] ;;
      'install ai cli claude') inject_failure cli ;;
      'shell shell reloadConfig') inject_failure reload; echo ok ;;
      'plugin add '*)
        echo "$*" >> "$HOME/omapop"
        inject_failure plugin
        mkdir -p "$HOME/.config/omarchy/plugins/io.github.jondkinney.omapop"
        ;;
      'plugin '*|'bar '*) echo "$*" >> "$HOME/omapop"; inject_failure bar ;;
    esac
    ;;
  mv|ln)
    case "$*" in
      *"$HOME/.config/git/hooks"*)
        if [ "$command_name" = mv ]; then : > "$HOME/backup-attempted"; fi
        inject_failure "$command_name"
        ;;
    esac
    # In the simulated Arch backup BSD mv lacks -T. Never move into a directory.
    if [ "$command_name" = mv ] && [ "${1:-}" = -nT ] && [ "$HOST_OS" = Darwin ]; then
      [ ! -e "$3" ] && [ ! -L "$3" ] || exit 1
      shift
      set -- -n "$@"
    fi
    exec "/bin/$command_name" "$@"
    ;;
  curl)
    inject_failure curl
    cat <<'INSTALLER'
if [ "$FAILURE" = installer ]; then
  : > "$HOME/failure-injected"
  exit 1
fi
mkdir -p "$HOME/.oh-my-zsh"
: > "$HOME/.oh-my-zsh/oh-my-zsh.sh"
template="${ZDOTDIR:-$HOME}/.zshrc"
case " $* " in
  *" --keep-zshrc "*) if [ -e "$template" ]; then exit 0; fi ;;
esac
echo 'installer shell' > "$template"
INSTALLER
    ;;
  *) exit 1 ;;
esac
STUB
chmod +x "$bin/stub"
for tool in uname id getent git systemctl python3 sudo pacman brew omarchy mv ln curl; do
  ln -s stub "$bin/$tool"
done

new_home() {
  os=$1
  home="$tmp/$os $2"
  repo="$home/dotfiles"
  mkdir -p "$home"
  cp -R "$fixture" "$repo"
  if [ "${3:-}" != fresh ]; then
    mkdir "$home/.oh-my-zsh"
    : > "$home/.oh-my-zsh/oh-my-zsh.sh"
  fi
}

fail() {
  echo "FAIL ${home##*/} — $1" >&2
  cat "$home/log" >&2
  exit 1
}

# run_deploy EXPECTED_STATUS [FAILURE_TO_INJECT [DEPLOY_ARGS...]]
run_deploy() {
  expected=$1
  failure=${2:-}
  shift
  if [ "$#" -gt 0 ]; then shift; fi
  result=success
  env -i HOME="$home" TMPDIR="$tmp" PATH="$bin" OS="$os" HOST_OS="$(uname)" DOTFILES_PROFILE=desktop \
    OMARCHY_PATH="$tmp/omarchy" DOTFILES_LINKS_ONLY="${links_only:-0}" \
    FAILURE="$failure" sh "$repo/deploy.sh" "$@" </dev/null > "$home/log" 2>&1 || result=failure
  if [ -n "$failure" ] && [ ! -f "$home/failure-injected" ]; then
    fail "did not exercise $failure failure"
  fi
  [ "$result" = "$expected" ] || fail "expected $expected, got $result"
  if [ "$result" = failure ] && grep -q 'setup complete!' "$home/log"; then
    fail "reported success after failure"
  fi
}

check_original() {
  [ ! -L "$1" ] && [ "$(cat "$1")" = original ] || fail "lost original $1"
}

for platform in Darwin Linux; do
  new_home "$platform" rerun
  for pass in first second; do
    run_deploy success
    [ "$(readlink "$home/.zshrc")" = "$repo/shells/zshrc" ] || fail "wrong shell link"
    [ "$(readlink "$home/.config/git/hooks")" = "$repo/utils/git-hooks" ] || fail "wrong hooks link"
    [ ! -L "$home/.user-env" ] || fail "linked copy-once file"
    if [ "$pass" = first ]; then
      [ "$(cat "$home/.user-env")" = baseline ] || fail "missing copy-once baseline"
      echo original > "$home/.user-env"
    else
      check_original "$home/.user-env"
    fi
  done
done

# A running installer keeps its old function bodies when git pull moves the
# migration.  Recreate that caller without needing repository history in CI.
new_home Linux self-update
sed 's|scripts/agents/omarchy-retire-usage.sh|scripts/omarchy-retire-usage.sh|' \
  "$fixture/deploy.sh" > "$repo/deploy.sh"
grep -Fq 'scripts/omarchy-retire-usage.sh' "$repo/deploy.sh" || fail "missing legacy caller"
cp -R "$repo/scripts" "$home/after-pull"
mv "$repo/scripts/agents/omarchy-retire-usage.sh" "$repo/scripts/omarchy-retire-usage.sh"
if [ -f "$root/scripts/omarchy-retire-usage.sh" ]; then
  cp "$root/scripts/omarchy-retire-usage.sh" "$home/after-pull/"
fi
cp "$root/scripts/agents/omarchy-retire-usage.sh" "$home/after-pull/agents/"
mkdir -p "$tmp/omarchy/bin" "$home/.local/bin"
for collector in codex cursor opencode; do
  ln -s "$bin/stub" "$tmp/omarchy/bin/omarchy-agent-usage-$collector"
done
legacy_usage="$home/.local/bin/omarchy-agent-usage-cursor"
ln -s "$repo/omarchy/bin/omarchy-agent-usage-cursor" "$legacy_usage"
run_deploy success
[ ! -L "$legacy_usage" ] || fail "pre-update deploy did not run the relocated migration"

existing_hooks() {
  new_home "$@"
  hooks="$home/.config/git/hooks"
  mkdir -p "$hooks"
  echo original > "$hooks/pre-commit"
}

existing_hooks Darwin unmanaged
run_deploy failure
check_original "$hooks/pre-commit"

new_home Linux foreign
mkdir -p "$home/.config/git" "$home/local-hooks"
ln -s "$home/local-hooks" "$home/.config/git/hooks"
run_deploy failure
[ "$(readlink "$home/.config/git/hooks")" = "$home/local-hooks" ] || fail "replaced an unmanaged link"

new_home Linux legacy-copy
ln -s "$repo/shells/user-env" "$home/.user-env"
run_deploy success
grep -Fq 'expected a local copy' "$home/log" || fail "did not warn about a symlink to a copy-once source"
[ -L "$home/.user-env" ] || fail "replaced a legacy symlink without review"

for operation in mv ln; do
  existing_hooks Linux "$operation"
  run_deploy failure "$operation"
  [ -f "$home/backup-attempted" ] || fail "did not exercise hooks backup"
  check_original "$hooks/pre-commit"
done

existing_hooks Linux preflight
echo 'link|linux|.missing|utils/no-such-file' >> "$repo/scripts/links.conf"
run_deploy failure
[ ! -e "$home/backup-attempted" ] || fail "started moving files before checking all sources"
check_original "$hooks/pre-commit"

existing_hooks Linux backup
mkdir "$hooks.bak-omarchy"
echo older > "$hooks.bak-omarchy/pre-commit"
run_deploy success
run_deploy success
[ "$(readlink "$hooks")" = "$repo/utils/git-hooks" ] || fail "wrong hooks link after backup"
[ "$(cat "$hooks.bak-omarchy/pre-commit")" = older ] || fail "overwrote first backup"
set -- "$hooks".bak-omarchy-*/pre-commit
[ "$#" -eq 1 ] || fail "expected one additional backup"
check_original "$1"

existing_hooks Linux preview fresh
run_deploy success '' --dry-run
check_original "$hooks/pre-commit"
for target in external-call backup-attempted .oh-my-zsh .zshrc .user-env .ssh .agents .config/omarchy; do
  [ ! -e "$home/$target" ] && [ ! -L "$home/$target" ] || fail "dry run created $target"
done

add='plugin add https://github.com/jondkinney/omapop.git --yes --enable'
exclude='bar set io.github.jondkinney.omapop excludedApps Fortnite*'
new_home Linux template
# macOS sh would keep the setting after a "links_only=1 run_deploy" call
links_only=1
run_deploy success
links_only=
[ ! -e "$home/omapop" ] || fail "links-only installed a plugin"
live="$home/.config/omarchy/shell.json"
grep -Fq '"id": "io.github.jondkinney.omapop"' "$live" || fail "missing Omapop widget"
grep -Fq '"excludedApps": "Fortnite*"' "$live" || fail "missing Fortnite exclusion"
run_deploy success
run_deploy success
[ "$(cat "$home/omapop")" = "$add" ] || fail "expected one Omapop install for the template"

# New Omarchy accounts can already have a stock shell.json from /etc/skel.
new_home Linux stock
mkdir -p "$home/.config/omarchy"
cp "$stock" "$home/.config/omarchy/shell.json"
run_deploy success
[ "$(cat "$home/omapop")" = "$(printf '%s\n' "$add" "$exclude")" ] || fail "incorrect stock Omapop setup"

for setup in custom symlink disabled; do
  new_home Linux "$setup"
  mkdir -p "$home/.config/omarchy"
  live="$home/.config/omarchy/shell.json"
  case "$setup" in
    custom) echo '{"version":1,"plugins":[]}' > "$live" ;;
    symlink) ln -s "$stock" "$live" ;;
    disabled)
      cp "$stock" "$live"
      mkdir -p "$home/.config/omarchy/plugins/io.github.jondkinney.omapop"
      ;;
  esac
  cp "$live" "$home/before"
  run_deploy success
  cmp -s "$live" "$home/before" || fail "changed existing shell settings"
  [ ! -e "$home/omapop" ] || fail "modified existing Omapop preferences"
done

new_home Linux bar
mkdir -p "$home/.config/omarchy"
cp "$stock" "$home/.config/omarchy/shell.json"
run_deploy success bar
grep -Fq 'Fortnite*' "$home/log" || fail "missing Fortnite exclusion warning"

for failure in reload plugin; do
  new_home Linux "$failure"
  run_deploy success "$failure"
  grep -q 'warning: Omapop' "$home/log" || fail "missing Omapop warning"
  [ ! -d "$home/.config/omarchy/plugins/io.github.jondkinney.omapop" ] || fail "unexpected plugin install"
done

new_home Darwin installer fresh
mkdir "$home/.virtualenvs"
echo original > "$home/.virtualenvs/postactivate"
echo original > "$home/.zshrc"
run_deploy failure curl
check_original "$home/.zshrc"
rm "$home/failure-injected"
run_deploy failure installer
check_original "$home/.zshrc"
run_deploy success
[ -f "$home/.oh-my-zsh/oh-my-zsh.sh" ] || fail "installer retry did not complete"
check_original "$home/.zshrc"
check_original "$home/.virtualenvs/postactivate"
[ -L "$home/.virtualenvs/postdeactivate" ] || fail "missing virtualenv hook"

for dependency in git brew cask pacman aur t3; do
  case "$dependency" in
    brew|cask) new_home Darwin "$dependency" ;;
    *) new_home Linux "$dependency" ;;
  esac
  run_deploy failure "$dependency"
done

# A custom ~/.agents only skips skill links.  The rest of the deploy continues.
new_home Linux agents-link
mkdir "$home/custom-agents"
ln -s "$home/custom-agents" "$home/.agents"
run_deploy success
grep -Fq 'leaving agent skills unchanged' "$home/log" || fail "missing custom agents warning"
[ -L "$home/.zshrc" ] && [ -L "$home/.config/git/hooks" ] || fail "stopped after skipping skill links"
[ -z "$(ls -A "$home/custom-agents")" ] || fail "wrote through a custom agents link"
[ ! -e "$home/.claude" ] && [ ! -L "$home/.claude" ] || fail "created consumer skills under a custom agents link"

new_home Linux local-skills-file
mkdir "$home/.agents"
echo original > "$home/.agents/skills-local"
run_deploy success
grep -Fq 'is not a directory' "$home/log" || fail "missing local skills warning"
[ -L "$home/.zshrc" ] || fail "stopped after skipping skill links"
check_original "$home/.agents/skills-local"
[ ! -e "$home/.agents/skills" ] && [ ! -L "$home/.agents/skills" ] || fail "created skills beside a local skills file"

new_home Linux optional
run_deploy success cli
grep -q 'warning: could not install' "$home/log" && [ -L "$home/.zshrc" ] || fail "optional CLI failure should warn and continue"
! grep -q 'agent skills' "$home/log" || fail "unexpected agent skills warning"
echo 'PASS deploy safety and repeatability on simulated macOS and Arch Linux'
