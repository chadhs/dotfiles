# shellcheck shell=sh
# profile.sh — machine profile for scripts/links.conf scopes.
# Sourced (not run) by deploy.sh and scripts/doctor.sh; POSIX sh.
#
# A scope may carry a profile suffix: `linux-laptop` means "linux, and only
# when this machine's profile is laptop". Plain scopes (all|mac|linux) match
# every profile.
#
# The profile resolves from, in order:
#   1. $DOTFILES_PROFILE
#   2. the first word of ~/.config/dotfiles/profile (machine-local, never
#      committed; e.g. `echo laptop > ~/.config/dotfiles/profile`)
#   3. "desktop"
# An unknown profile matches no profile-scoped lines, so a typo leaves those
# files alone instead of linking another machine's config over them.

dotfiles_profile_file="${HOME}/.config/dotfiles/profile"

# dotfiles_profile — print the resolved profile name
dotfiles_profile(){
  if [ -n "${DOTFILES_PROFILE:-}" ]; then
    printf '%s\n' "${DOTFILES_PROFILE}"
    return 0
  fi
  if [ -r "${dotfiles_profile_file}" ]; then
    p="$(awk 'NF && $1 !~ /^#/ { print $1; exit }' "${dotfiles_profile_file}")"
    if [ -n "${p}" ]; then
      printf '%s\n' "${p}"
      return 0
    fi
  fi
  printf '%s\n' desktop
}

# dotfiles_profile_source — print where the profile came from
dotfiles_profile_source(){
  if [ -n "${DOTFILES_PROFILE:-}" ]; then
    echo "DOTFILES_PROFILE"
  elif [ -r "${dotfiles_profile_file}" ] &&
       [ -n "$(awk 'NF && $1 !~ /^#/ { print $1; exit }' "${dotfiles_profile_file}")" ]; then
    echo "${dotfiles_profile_file}"
  else
    echo "default"
  fi
}

# scope_os <scope> — the OS part of a scope (linux-laptop -> linux)
scope_os(){
  printf '%s\n' "${1%%-*}"
}

# scope_profile_ok <scope> <profile> — true when the scope has no profile
# suffix or its suffix equals <profile>
scope_profile_ok(){
  case "$1" in
    *-*) [ "${1#*-}" = "$2" ] ;;
    *) return 0 ;;
  esac
}
