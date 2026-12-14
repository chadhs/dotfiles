#!/bin/zsh
# No `set -u`: we source ~/.sh_aliases and run `cd` (update-dotfiles), which can
# trip nounset in user hooks (e.g. chruby_auto's RUBY_AUTO_VERSION) and aliases.
set -eo pipefail

## resolve paths (safe to run from anywhere)
SCRIPT_DIR="$(CDPATH= cd -- "$(dirname "${0}")" && pwd)"
REPO_ROOT="$(CDPATH= cd -- "${SCRIPT_DIR}/.." && pwd)"
BREWFILE="${REPO_ROOT}/Brewfile"

## preflight checks
[ -r "${BREWFILE}" ] || { echo "missing Brewfile at ${BREWFILE}, exiting..." ; exit 1; }
[ -r "${SCRIPT_DIR}/npm-pkgs.txt" ] || { echo "missing npm package list, exiting..." ; exit 1; }
[ -r "${SCRIPT_DIR}/gem-pkgs.txt" ] || { echo "missing gem package list, exiting..." ; exit 1; }

## read in language package lists
npm_pkgs="$(grep '^[^#[:blank:]]' "${SCRIPT_DIR}/npm-pkgs.txt" | tr '\n' ' ')"
gem_pkgs="$(grep '^[^#[:blank:]]' "${SCRIPT_DIR}/gem-pkgs.txt" | tr '\n' ' ')"

## helpers (keep POSIX sh syntax so `sh -n` in CI stays green)
failed_steps=""
record_failure() {
  echo "warning: ${1} failed, skipping and continuing..." >&2
  failed_steps="${failed_steps:+${failed_steps}
}  - ${1}"
}

run_step() {
  step_name="$1"
  shift
  if ! "$@"; then
    record_failure "${step_name}"
  fi
}

## do it!
# Source aliases first (separate statement) so masup expands. A single
# ` . aliases && masup ` line is parsed before aliases exist, so masup fails.
# shellcheck disable=SC1090
. ~/.sh_aliases

echo "updating packages..."
run_step "update-dotfiles" update-dotfiles

# Run brew steps individually instead of `brewup` (`&&` chain) so a single
# failing formula/cask doesn't skip cleanup, doctor, or later steps.
# `brew upgrade` already skips failing items internally and upgrades the rest.
run_step "brew update" brew update
run_step "brew upgrade" brew upgrade
echo "reconciling Brewfile packages..."
# `--no-upgrade` installs missing Brewfile entries without re-attempting
# upgrades that already failed in `brew upgrade`.
run_step "brew bundle" brew bundle --file="${BREWFILE}" --no-upgrade
run_step "brew cleanup" brew cleanup
brew doctor || echo "note: brew doctor reported warnings (continuing)" >&2

echo "updating Mac App Store apps..."
if ! { masup; }; then
  record_failure "masup"
fi

echo "updating global npm packages..."
for pkg in ${=npm_pkgs}; do
  run_step "npm (${pkg})" npm install -g "${pkg}"
done

echo "updating global gem packages..."
for pkg in ${=gem_pkgs}; do
  run_step "gem (${pkg})" gem install "${pkg}"
done

if [ -n "${failed_steps}" ]; then
  echo "done with skipped failures:" >&2
  printf '%s\n' "${failed_steps}" >&2
  exit 1
fi
echo "done."
