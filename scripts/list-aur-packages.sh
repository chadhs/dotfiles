#!/bin/sh
# Print AUR package names from omarchy/aur.packages, one per line.
# Skips blanks and comments (# to end of line). A line may name the
# architectures a package supports (`name x86_64`); packages that do not list
# this machine's `uname -m` are skipped. DOTFILES_AUR_ARCH overrides the
# architecture (for testing). Safe to run from any cwd.

SCRIPT_DIR="$(CDPATH='' cd -- "$(dirname "${0}")" && pwd)"
REPO_ROOT="$(CDPATH='' cd -- "${SCRIPT_DIR}/.." && pwd)"
MANIFEST="${HOME}/dotfiles/omarchy/aur.packages"
[ -r "${MANIFEST}" ] || MANIFEST="${REPO_ROOT}/omarchy/aur.packages"

if [ ! -r "${MANIFEST}" ]; then
  echo "list-aur-packages: missing ${MANIFEST}" >&2
  exit 1
fi

machine_arch="${DOTFILES_AUR_ARCH:-$(uname -m)}"

while IFS= read -r line || [ -n "${line}" ]; do
  line="${line%%#*}"
  # intentional word splitting: name followed by optional architectures
  # shellcheck disable=SC2086
  set -- ${line}
  [ "$#" -gt 0 ] || continue
  name="$1"
  shift
  if [ "$#" -gt 0 ]; then
    match=""
    for arch in "$@"; do
      [ "${arch}" = "${machine_arch}" ] && match=1
    done
    [ -n "${match}" ] || continue
  fi
  printf '%s\n' "${name}"
done < "${MANIFEST}"
