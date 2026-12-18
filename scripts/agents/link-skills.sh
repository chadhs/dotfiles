# shellcheck shell=sh
# Sourced by deploy.sh with DOTFILES_ROOT, warn, and fail defined.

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
    skill_target="$dest/$name"
    if [ -L "$skill_target" ]; then
      case "$(readlink "$skill_target")" in
        "$DOTFILES_ROOT/"*|"$HOME/dotfiles/"*|"$local_dir/"*) ;;
        *) continue ;;
      esac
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
        case "$(readlink "$target")" in
          "$DOTFILES_ROOT/"*|"$HOME/dotfiles/"*|"$local_dir/"*|"$dest/"*) ln -sfn "$source" "$target" ;;
          # omarchy-managed or foreign: leave alone
        esac
      elif [ ! -e "$target" ]; then
        ln -s "$source" "$target"
      fi
    done
    # Prune our stale links (skill removed or renamed upstream of the merge dir).
    for target in "$target_dir"/*; do
      [ -L "$target" ] || continue
      name="$(basename "$target")"
      [ -e "$dest/$name" ] && continue
      case "$(readlink "$target")" in
        "$DOTFILES_ROOT/"*|"$HOME/dotfiles/"*|"$local_dir/"*|"$dest/"*) rm -f "$target" ;;
      esac
    done
  elif [ -L "$target_dir" ]; then
    case "$(readlink "$target_dir")" in
      "$dest") ;;
      "$shared") ln -sfn "$dest" "$target_dir" ;;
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
  shared="${DOTFILES_ROOT}/utils/agents/skills"
  local_dir="$HOME/.agents/skills-local"
  dest="$HOME/.agents/skills"

  if [ -L "$dest" ]; then
    [ "$(readlink "$dest")" = "$shared" ] || fail "refusing to replace custom skills link: $dest"
    rm -f "$dest"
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
    case "$(readlink "$entry")" in
      "$DOTFILES_ROOT/"*|"$HOME/dotfiles/"*|"$local_dir/"*) rm -f "$entry" ;;
    esac
  done

  sync_skill_target "$HOME/.claude/skills"
  sync_skill_target "$HOME/.gemini/config/skills"
}
