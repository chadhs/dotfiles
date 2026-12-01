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
#   3. detection: "laptop" when the machine has a system battery
#   4. "desktop"
# An unknown profile matches no profile-scoped lines, so a typo leaves those
# files alone instead of linking another machine's config over them.

dotfiles_profile_file="${HOME}/.config/dotfiles/profile"
# overridable so the detection can be tested against fixture directories
dotfiles_power_supply_dir="${DOTFILES_POWER_SUPPLY_DIR:-/sys/class/power_supply}"

# dotfiles_profile_from_file — print the profile file's first word, if any
dotfiles_profile_from_file(){
  [ -r "${dotfiles_profile_file}" ] || return 0
  awk 'NF && $1 !~ /^#/ { print $1; exit }' "${dotfiles_profile_file}"
}

# dotfiles_profile_detect — print "laptop" when a system battery exists, else
# nothing. Only type Battery counts, and not scope Device: wireless mice and
# keyboards report their own batteries that way (the tower has one). Battery
# names vary by driver (BAT0 on x86, macsmc-battery on Apple silicon), so the
# name is not checked.
dotfiles_profile_detect(){
  for dotfiles_ps in "${dotfiles_power_supply_dir}"/*; do
    [ -r "${dotfiles_ps}/type" ] || continue
    [ "$(cat "${dotfiles_ps}/type")" = "Battery" ] || continue
    if [ -r "${dotfiles_ps}/scope" ] && [ "$(cat "${dotfiles_ps}/scope")" = "Device" ]; then
      continue
    fi
    echo laptop
    return 0
  done
}

# dotfiles_profile — print the resolved profile name
dotfiles_profile(){
  if [ -n "${DOTFILES_PROFILE:-}" ]; then
    printf '%s\n' "${DOTFILES_PROFILE}"
    return 0
  fi
  p="$(dotfiles_profile_from_file)"
  [ -n "${p}" ] || p="$(dotfiles_profile_detect)"
  printf '%s\n' "${p:-desktop}"
}

# dotfiles_profile_source — print where the profile came from
dotfiles_profile_source(){
  if [ -n "${DOTFILES_PROFILE:-}" ]; then
    echo "DOTFILES_PROFILE"
  elif [ -n "$(dotfiles_profile_from_file)" ]; then
    echo "${dotfiles_profile_file}"
  elif [ -n "$(dotfiles_profile_detect)" ]; then
    echo "detected: system battery"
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
