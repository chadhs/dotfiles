# shellcheck shell=sh
# Sourced by scripts/doctor.sh with DOTFILES and the diagnostic helpers defined.

shared_skills="$DOTFILES/utils/agents/skills"
local_skills="$HOME/.agents/skills-local"
merged_skills="$HOME/.agents/skills"

check_skill_entries(){
  skill_dir="$1"; skill_label="$2"; short_path="$3"
  for skill in "$shared_skills"/* "$local_skills"/*; do
    [ -d "$skill" ] || continue
    name="${skill##*/}"
    if [ "$skill" = "$shared_skills/$name" ] && [ -d "$local_skills/$name" ]; then
      continue
    fi
    expected="$skill"
    if [ "$skill_dir" != "$merged_skills" ]; then
      merged_entry="$merged_skills/$name"
      if [ "$skill" != "$shared_skills/$name" ] || { [ -d "$merged_entry" ] && [ "$(readlink "$merged_entry" 2>/dev/null)" != "$skill" ]; }; then
        expected="$merged_entry"
      fi
    fi

    skill_path="$skill_dir/$name"
    if [ -d "$skill_path" ]; then
      if [ ! -L "$skill_path" ]; then
        warn "${skill_label} ${name}: shadowed by a real directory in ${short_path}"
        continue
      fi
      case "$(readlink "$skill_path")" in
        "$DOTFILES/"*|"$local_skills/"*) managed_link=true ;;
        "$merged_skills/"*)
          managed_link=false
          [ "$skill_dir" = "$merged_skills" ] || managed_link=true ;;
        *) managed_link=false ;;
      esac
      if [ "$managed_link" = false ]; then
        warn "${skill_label} ${name}: shadowed by a package or third-party link in ${short_path}"
        continue
      fi
    fi
    check_link "${skill_label} ${name}" "$skill_path" "$expected" "run setup skills"
  done
}

# Consumer roots can be real directories or links to the shared merge directory.
check_skill_target(){
  tool_label="$1"; target_dir="$2"; short_path="$3"
  if [ -d "$target_dir" ] && [ ! -L "$target_dir" ]; then
    check_skill_entries "$target_dir" "${tool_label} skill" "$short_path"
  else
    check_link "${short_path}" "$target_dir" "$merged_skills" "run setup skills"
  fi
}

check_agent_skills(){
  check_skill_target "claude" "$HOME/.claude/skills" ".claude/skills"
  check_skill_target "antigravity" "$HOME/.gemini/config/skills" ".gemini/config/skills"
  if [ -d "$merged_skills" ]; then
    check_skill_entries "$merged_skills" "skill" ".agents/skills"
  else
    fail "$merged_skills merge dir missing (run setup skills)"
  fi
}
