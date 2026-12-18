# shellcheck shell=sh
# Sourced by deploy.sh with DOTFILES_ROOT, warn, and fail defined.

# Match manage-skills ownership.  A missing target is only identifiable
# when it has the same skill name as the link.  Never follow arbitrary aliases.
managed_skill_link() (
  # Use the same ASCII name rules as the Python audit in every locale.
  LC_ALL=C
  # Compare the link the way setup does, so "//" or a trailing slash written
  # under an earlier HOME spelling still matches.
  read_root_link "$1" || exit 1
  destination="$root_target"
  for part in "${1##*/}" "${destination##*/}"; do
    [ "${#part}" -le 64 ] || exit 1
    case "$part" in ''|-*|*-|*--*|*[!a-z0-9-]*) exit 1 ;; esac
  done
  case "${destination%/*}" in
    "$shared"|"$physical_shared"|"$local_dir"|"${shared%/*}/drafts"|"${physical_shared%/*}/drafts")
      if [ -e "$destination" ] || [ -L "$destination" ]; then
        [ -f "$destination/SKILL.md" ]
        exit $?
      fi ;;
    "$home/dotfiles/utils/agents/skills"|"$physical_home/dotfiles/utils/agents/skills")
      # Recover only same-name links left by moving the default checkout.
      [ ! -e "$home/dotfiles" ] && [ ! -L "$home/dotfiles" ] || exit 1 ;;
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

# Succeed when name $1 is in the newline-terminated list $2.  Skill names
# are plain ASCII, so a literal case match is enough.
name_listed(){
  case "
$2" in *"
$1
"*) return 0 ;; esac
  return 1
}

skill_blocked(){
  name_listed "$1" "$blocked_skills"
}

# Read a root or skill link into root_target, normalized like os.path.abspath:
# drop "." parts and repeated slashes.  Fail for spellings setup never
# matches: relative targets, ".." parts, or exactly two leading slashes,
# which abspath keeps.
read_root_link(){
  root_target=$(readlink "$1") || return 1
  case "$root_target" in
    //|//[!/]*|*/../*|*/..) return 1 ;;
    /*) ;;
    *) return 1 ;;
  esac
  normalize_path "$root_target"
  root_target="$normalized_path"
}

# Set normalized_path to $1 without repeated slashes, "." parts, or a
# trailing slash, the way pathlib and os.path.abspath spell it.
normalize_path(){
  normalized_path="$1"
  while :; do
    case "$normalized_path" in
      *//*) normalized_path="${normalized_path%%//*}/${normalized_path#*//}" ;;
      */./*) normalized_path="${normalized_path%%/./*}/${normalized_path#*/./}" ;;
      */.) normalized_path="${normalized_path%/.}" ;;
      ?*/) normalized_path="${normalized_path%/}" ;;
      *) break ;;
    esac
  done
}

# Recognize a whole-catalog link left by older installers.  Accept only the
# spellings setup accepts: the physical checkout, its path through a linked
# HOME, or ~/dotfiles when that names this checkout.  Other aliases stay custom.
legacy_root_link(){
  read_root_link "$1" || return 1
  case "$root_target" in
    "$physical_shared") return 0 ;;
    "$home"/*)
      [ "$physical_home/${root_target#"$home"/}" != "$physical_shared" ] || return 0 ;;
  esac
  case "$root_target" in
    "$home/dotfiles/utils/agents/skills"|"$physical_home/dotfiles/utils/agents/skills")
      [ -d "$root_target" ] || return 1
      [ "$(CDPATH='' cd -P -- "$root_target" 2>/dev/null && pwd -P)" = "$physical_shared" ] ;;
    *) return 1 ;;
  esac
}

# Check linked sources against the original installation before moving a
# legacy directory or any consumer.  Ordinary directories need no Python.
# Print each skill name that must stay unchanged, one per line.  Fail only
# when the sources cannot be checked at all.
check_skill_sources() (
  nl='
'
  scripts="$shared/manage-skills/scripts"
  blocked=''
  ready=''
  require_checker(){
    [ -z "$ready" ] || return 0
    # Never run the check through a source link we are about to inspect.
    for path in "$shared" "$shared/manage-skills" "$scripts" "$scripts/links.py" "$scripts/audit.py"; do
      [ ! -L "$path" ] || exit 1
    done
    # Without arguments links.py only proves that Python 3.9+ can load it.
    python3 -IB "$scripts/links.py" >&2 || exit 1
    ready=1
  }
  # Setup cannot verify anything without its own definition either.
  [ -f "$shared/manage-skills/SKILL.md" ] || exit 1
  for source_root in "$shared" "$local_dir"; do
    # Setup cannot list an unreadable catalog either.  Never prune its links.
    if [ -d "$source_root" ] && { [ ! -r "$source_root" ] || [ ! -x "$source_root" ]; }; then
      exit 1
    fi
    if [ -L "$source_root" ]; then
      [ -d "$source_root" ] || exit 1
      require_checker
      python3 -IB "$scripts/links.py" "$source_root" >&2 || exit 1
    fi
  done
  for source_root in "$shared" "$local_dir"; do
    for source in "$source_root"/*; do
      # Setup ignores node_modules, as the glob ignores dot-names.
      [ "${source##*/}" != node_modules ] || continue
      if [ -L "$source" ] && [ ! -e "$source" ]; then
        :
      elif [ ! -d "$source" ]; then
        continue
      elif [ ! -f "$source/SKILL.md" ] || [ ! -r "$source/SKILL.md" ]; then
        # Match setup: never replace a working link with an incomplete skill.
        :
      elif [ -L "$source" ] || [ -L "$source/SKILL.md" ]; then
        require_checker
        python3 -IB "$scripts/links.py" "$source/SKILL.md" >&2 && continue
      else
        continue
      fi
      name="${source##*/}"
      name_listed "$name" "$blocked" || blocked="$blocked$name$nl"
    done
  done
  printf '%s' "$blocked"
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
      .*|node_modules) continue ;;
    esac
    skill_blocked "$name" && continue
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
  while [ "$parent" != "$home" ]; do
    case "$parent" in "$home/"*) ;; *) fail "skill directory outside HOME: $target_dir" ;; esac
    if [ -L "$parent" ] || { [ -e "$parent" ] && [ ! -d "$parent" ]; }; then
      warn "leaving custom skill parent in place: $parent"
      return 0
    fi
    parent="${parent%/*}"
  done
  if [ -d "$target_dir" ] && [ ! -L "$target_dir" ]; then
    # Preserve existing real entries and links owned by packages or other tools.
    for entry in "$dest"/*; do
      [ -d "$entry" ] || continue
      name="$(basename "$entry")"
      case "$name" in
        .*|node_modules) continue ;;
      esac
      skill_blocked "$name" && continue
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
    # A blocked source may resolve through any of them, so wait until it is fixed.
    for target in "$target_dir"/*; do
      [ -z "$blocked_skills" ] || break
      [ -L "$target" ] || continue
      name="$(basename "$target")"
      if [ -d "$shared/$name" ] || [ -d "$local_dir/$name" ]; then
        continue
      fi
      managed_skill_link "$target" || continue
      rm -f "$target"
    done
  elif [ -L "$target_dir" ]; then
    if read_root_link "$target_dir" && [ "$root_target" = "$dest" ]; then
      :
    elif legacy_root_link "$target_dir"; then
      # A blocked override may still resolve through the legacy root.
      if [ -n "$blocked_skills" ]; then
        warn "leaving legacy skills link in place until blocked skills are fixed: $target_dir"
      else
        ln -sfn "$dest" "$target_dir"
      fi
    else
      warn "leaving custom skills link in place: $target_dir"
    fi
  elif [ ! -e "$target_dir" ]; then
    # A blocked source may resolve through this path.  Creating it could close a loop.
    if [ -n "$blocked_skills" ]; then
      warn "deferring $target_dir until blocked skills are fixed"
    else
      mkdir -p "${target_dir%/*}"
      ln -s "$dest" "$target_dir"
    fi
  else
    warn "leaving custom skills file in place: $target_dir"
  fi
}

# Merge repo + machine-local skill dirs into ~/.agents/skills as per-skill symlinks.
# Local names override shared names. Syncs ~/.claude/skills and
# ~/.gemini/config/skills (Antigravity / T3 Antigravity threads) from the merge dir.
link_agent_skills(){
  # Spell HOME like setup's Path.home(), so links written under a HOME with a
  # trailing slash still match on the next run.
  normalize_path "$HOME"
  home="$normalized_path"
  physical_home=$(CDPATH='' cd -- "$home" && pwd -P)
  # deploy.sh spells DOTFILES_ROOT from HOME, so normalize it the same way.
  normalize_path "${DOTFILES_ROOT}/utils/agents/skills"
  shared="$normalized_path"
  physical_shared="$shared"
  if [ -d "$shared" ]; then
    physical_shared=$(CDPATH='' cd -- "$shared" && pwd -P)
  fi
  local_dir="$home/.agents/skills-local"
  dest="$home/.agents/skills"

  if [ -L "$home/.agents" ] || { [ -e "$home/.agents" ] && [ ! -d "$home/.agents" ]; }; then
    warn "leaving agent skills unchanged: $home/.agents is a custom link or file. Skipping skill links."
    return 0
  fi
  if { [ -e "$local_dir" ] || [ -L "$local_dir" ]; } && [ ! -d "$local_dir" ]; then
    warn "leaving agent skills unchanged: $local_dir is not a directory. Skipping skill links."
    return 0
  fi
  if ! blocked_skills=$(check_skill_sources); then
    warn "leaving agent skills unchanged: could not verify skill sources. Check for a missing manage-skills definition, an unreadable catalog, a catalog linked into the installation, or Python older than 3.9, then run audit skills."
    return 0
  fi
  # Command substitution drops the final newline of the list.
  nl='
'
  if [ -n "$blocked_skills" ]; then
    blocked_skills="$blocked_skills$nl"
  fi
  remaining="$blocked_skills"
  while [ -n "$remaining" ]; do
    name="${remaining%%"$nl"*}"
    remaining="${remaining#*"$nl"}"
    warn "leaving agent skill $name unchanged: its source is incomplete, has a broken link, or depends on an installed link. Fix it and run audit skills."
  done
  if [ -L "$dest" ]; then
    if ! legacy_root_link "$dest"; then
      warn "leaving agent skills unchanged: custom skills link $dest. Skipping skill links."
      return 0
    fi
    # A blocked override may still resolve through the legacy root.
    if [ -n "$blocked_skills" ]; then
      warn "leaving agent skills unchanged until blocked skills are fixed: $dest is a legacy link"
      return 0
    fi
    rm -f "$dest"
  elif [ -e "$dest" ] && [ ! -d "$dest" ]; then
    warn "leaving agent skills unchanged: custom skills file $dest. Skipping skill links."
    return 0
  fi
  mkdir -p "$local_dir" "$dest"

  link_skills_from "$shared" "$dest"
  link_skills_from "$local_dir" "$dest"

  # Prune only stale links owned by dotfiles or skills-local; leave package-managed
  # (e.g. omarchy) or third-party symlinks in ~/.agents/skills untouched.
  # A blocked source may resolve through a stale link, so wait until it is fixed.
  if [ -n "$blocked_skills" ]; then
    warn "deferring stale skill link cleanup until blocked skills are fixed"
  fi
  for entry in "$dest"/*; do
    [ -z "$blocked_skills" ] || break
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

  sync_skill_target "$home/.claude/skills"
  sync_skill_target "$home/.gemini/config/skills"
}
