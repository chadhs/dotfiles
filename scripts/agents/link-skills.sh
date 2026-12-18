# shellcheck shell=sh
# Sourced by deploy.sh with DOTFILES_ROOT, warn, and fail defined.

# Match manage-skills ownership.  A missing target is only identifiable
# when it has the same skill name as the link.  Never follow arbitrary aliases.
managed_skill_link() (
  # Use the same ASCII name rules as the Python audit in every locale.
  LC_ALL=C
  destination=$(readlink "$1") || exit 1
  for part in "${1##*/}" "${destination##*/}"; do
    [ "${#part}" -le 64 ] || exit 1
    case "$part" in ''|-*|*-|*--*|*[!a-z0-9-]*) exit 1 ;; esac
  done
  case "${destination%/*}" in
    "$shared"|"$physical_shared"|"$local_dir"|"$DOTFILES_ROOT/utils/agents/drafts"|"${physical_shared%/*}/drafts")
      if [ -e "$destination" ] || [ -L "$destination" ]; then
        [ -f "$destination/SKILL.md" ]
        exit $?
      fi ;;
    "$HOME/dotfiles/utils/agents/skills"|"$physical_home/dotfiles/utils/agents/skills")
      # Recover only same-name links left by moving the default checkout.
      [ ! -e "$HOME/dotfiles" ] && [ ! -L "$HOME/dotfiles" ] || exit 1 ;;
    "$dest")
      [ "${1%/*}" != "$dest" ] || exit 1
      [ -d "$destination" ] || [ "${1##*/}" = "${destination##*/}" ] || exit 1
      if [ -e "$destination" ] || [ -L "$destination" ]; then
        managed_skill_link "$destination"
        exit $?
      fi ;;
    *) exit 1 ;;
  esac
  [ "${1##*/}" = "${destination##*/}" ]
)

# Check linked sources against the original installation before moving a
# legacy directory or any consumer.  Ordinary directories need no Python.
check_skill_sources() (
  set --
  for source_root in "$shared" "$local_dir"; do
    if [ -L "$source_root" ]; then set -- "$@" "$source_root"; fi
    for source in "$source_root"/*; do
      if [ -L "$source" ] || [ -L "$source/SKILL.md" ]; then
        set -- "$@" "$source/SKILL.md"
      fi
    done
  done
  [ "$#" -gt 0 ] || exit 0
  # Never run the check through a source link we are about to inspect.
  scripts="$shared/manage-skills/scripts"
  for path in "$shared" "$shared/manage-skills" "$scripts" "$scripts/links.py" "$scripts/audit.py"; do
    [ ! -L "$path" ] || exit 1
  done
  python3 -IB "$scripts/links.py" "$@"
)

# Symlink each skill directory from src into dest. Skip missing globs and hidden names.
link_skills_from(){
  src="$1"
  dest="$2"
  for skill in "$src"/*; do
    [ -e "$skill" ] || continue
    [ -d "$skill" ] || continue
    name="$(basename "$skill")"
    case "$name" in
      .*) continue ;;
    esac
    # Pick the local override before linking instead of replacing it twice.
    if [ "$src" = "$shared" ] && [ -d "$local_dir/$name" ]; then
      continue
    fi
    skill_target="$dest/$name"
    if [ -L "$skill_target" ]; then
      managed_skill_link "$skill_target" || continue
    elif [ -e "$skill_target" ]; then
      continue
    fi
    ln -sfn "$skill" "$skill_target"
  done
}

# Mirror managed skills from ~/.agents/skills into a consumer skills dir
# (~/.claude/skills or ~/.gemini/config/skills). Add individual links to
# existing real directories, such as those populated by Omarchy. Otherwise
# link the whole directory to the merge dir.
sync_skill_target(){
  target_dir="$1"
  parent="${target_dir%/*}"
  while [ "$parent" != "$HOME" ]; do
    case "$parent" in "$HOME/"*) ;; *) fail "skill directory outside HOME: $target_dir" ;; esac
    if [ -L "$parent" ] || { [ -e "$parent" ] && [ ! -d "$parent" ]; }; then
      warn "leaving custom skill parent in place: $parent"
      return 0
    fi
    parent="${parent%/*}"
  done
  mkdir -p "$(dirname "$target_dir")"
  if [ -d "$target_dir" ] && [ ! -L "$target_dir" ]; then
    # Preserve existing real entries and links owned by packages or other tools.
    for entry in "$dest"/*; do
      [ -d "$entry" ] || continue
      name="$(basename "$entry")"
      case "$name" in
        .*) continue ;;
      esac
      # Omit link-only skills that belong to another tool. A shared or local
      # skill can still be linked here when its name is occupied in the merge dir.
      if [ -L "$entry" ] && [ ! -d "$shared/$name" ] && [ ! -d "$local_dir/$name" ]; then
        continue
      fi
      target="$target_dir/$name"
      # Preserve direct repo links for shared skills. Everything else follows
      # the merge directory, including a protected entry that holds the name.
      source="$entry"
      if [ -L "$entry" ] && [ "$(readlink "$entry")" = "$shared/$name" ]; then
        source="$shared/$name"
      fi
      if [ -L "$target" ]; then
        managed_skill_link "$target" || continue
        ln -sfn "$source" "$target"
      elif [ ! -e "$target" ]; then
        ln -s "$source" "$target"
      fi
    done
    # Prune our stale links (skill removed or renamed upstream of the merge dir).
    for target in "$target_dir"/*; do
      [ -L "$target" ] || continue
      name="$(basename "$target")"
      if [ -d "$shared/$name" ] || [ -d "$local_dir/$name" ]; then
        continue
      fi
      managed_skill_link "$target" || continue
      rm -f "$target"
    done
  elif [ -L "$target_dir" ]; then
    case "$(readlink "$target_dir")" in
      "$dest") ;;
      "$shared"|"$physical_shared") ln -sfn "$dest" "$target_dir" ;;
      *) warn "leaving custom skills link in place: $target_dir" ;;
    esac
  elif [ ! -e "$target_dir" ]; then
    ln -s "$dest" "$target_dir"
  else
    warn "leaving custom skills file in place: $target_dir"
  fi
}

# Merge repo + machine-local skill dirs into ~/.agents/skills as per-skill symlinks.
# Local names override shared names. Syncs ~/.claude/skills and
# ~/.gemini/config/skills (Antigravity / T3 Antigravity threads) from the merge dir.
link_agent_skills(){
  physical_home=$(CDPATH='' cd -- "$HOME" && pwd -P)
  shared="${DOTFILES_ROOT}/utils/agents/skills"
  physical_shared="$shared"
  if [ -d "$shared" ]; then
    physical_shared=$(CDPATH='' cd -- "$shared" && pwd -P)
  fi
  local_dir="$HOME/.agents/skills-local"
  dest="$HOME/.agents/skills"

  if [ -L "$HOME/.agents" ] || { [ -e "$HOME/.agents" ] && [ ! -d "$HOME/.agents" ]; }; then
    fail "refusing to write through custom skill parent: $HOME/.agents"
  fi
  if ! check_skill_sources; then
    warn "leaving agent skills unchanged: could not verify linked skill sources. Check Python 3.9+ and run audit skills."
    return 0
  fi
  if [ -L "$dest" ]; then
    case "$(readlink "$dest")" in
      "$shared"|"$physical_shared") rm -f "$dest" ;;
      *) fail "refusing to replace custom skills link: $dest" ;;
    esac
  elif [ -e "$dest" ] && [ ! -d "$dest" ]; then
    fail "refusing to replace custom skills file: $dest"
  fi
  mkdir -p "$local_dir" "$dest"

  link_skills_from "$shared" "$dest"
  link_skills_from "$local_dir" "$dest"

  # Prune only stale links owned by dotfiles or skills-local; leave package-managed
  # (e.g. omarchy) or third-party symlinks in ~/.agents/skills untouched.
  for entry in "$dest"/*; do
    [ -L "$entry" ] || continue
    name="$(basename "$entry")"
    case "$name" in
      .*) continue ;;
    esac
    if [ -d "$shared/$name" ] || [ -d "$local_dir/$name" ]; then
      continue
    fi
    managed_skill_link "$entry" || continue
    rm -f "$entry"
  done

  sync_skill_target "$HOME/.claude/skills"
  sync_skill_target "$HOME/.gemini/config/skills"
}
