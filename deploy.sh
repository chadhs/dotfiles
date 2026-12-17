#!/bin/sh
# dotfiles deploy
set -e

fail(){ printf 'deploy: %s\n' "$*" >&2; exit 1; }
warnings=0
warn(){ printf 'warning: %s\n' "$*" >&2; warnings=$((warnings+1)); }

case "${HOME:-}" in /*) ;; *) fail "HOME must be an absolute path" ;; esac
case "${1:-}" in
  '') dry_run=0 ;;
  --dry-run) dry_run=1 ;;
  *) fail "usage: sh deploy.sh [--dry-run]" ;;
esac
[ "$#" -le 1 ] || fail "usage: sh deploy.sh [--dry-run]"

## resolve paths (safe to run from anywhere)
SCRIPT_DIR="$(CDPATH='' cd -- "$(dirname "${0}")" && pwd)"
# deploy.sh sits at the repo root, so SCRIPT_DIR is already REPO_ROOT.
REPO_ROOT="$(CDPATH='' cd -- "${SCRIPT_DIR}" && pwd)"
# deploy manages links from ~/dotfiles (matches doctor.sh and bootstrap);
# fall back to the in-place repo when running from a checkout elsewhere
DOTFILES_ROOT="${HOME}/dotfiles"
[ -d "${DOTFILES_ROOT}" ] || DOTFILES_ROOT="${REPO_ROOT}"

## machine profile: selects profile-scoped links.conf lines (linux-desktop,
## linux-laptop); see scripts/profile.sh
# shellcheck source=scripts/profile.sh
. "${REPO_ROOT}/scripts/profile.sh"
machine_profile="$(dotfiles_profile)"


## helpers
update_repo(){
  cd "${DOTFILES_ROOT}" || exit 1
  # SSH rejects group-writable configs, including files behind symlinks.
  (umask go-w; git pull -q --ff-only) ||
    fail "git pull failed. To use this checkout offline, run DOTFILES_LINKS_ONLY=1 sh deploy.sh"
}

os_setup(){
  system_type="$(uname)"
  if [ "$system_type" = "Darwin" ]; then
    system_os="macos"
    pkg_install="brew install"
    package_list="editorconfig git nvim tmux zsh"
    cask_package_list="emacs-app"
  elif [ "$system_type" = "FreeBSD" ]; then
    system_os="freebsd"
    pkg_install="sudo pkg install -y"
    package_list="editorconfig-core-c emacs-nox11 git tmux vim-console zsh"
  elif [ "$system_type" = "Linux" ]; then
    if grep -qi "arch" /etc/os-release 2>/dev/null || command -v pacman >/dev/null 2>&1; then
      system_os="arch"
      pkg_install="sudo pacman -S --needed"
      # git, tmux, zsh etc. ship with omarchy (omarchy-base.packages is the
      # real base manifest — verified there); this list is only the repo's
      # delta plus the git-host auth toolchain (direnv loads per-project
      # gh tokens)
      package_list="editorconfig-core-c zsh direnv github-cli glab thunderbird"
    elif grep -qi "ubuntu\|debian" /proc/version; then
      system_os="debian"
      pkg_install="sudo apt-get install -y"
      package_list="editorconfig  emacs-nox git tmux vim-nox zsh"
    elif grep -qi "red hat" /proc/version; then
      system_os="redhat"
      pkg_install="sudo yum install -y"
      package_list="emacs-nox git tmux vim-enhanced zsh"
    fi
  fi
  [ -n "${system_os:-}" ] || fail "unsupported system: $system_type"
  echo "system: $system_os"
}

verify_packages(){
  if [ "$system_os" = "redhat" ]; then
    sudo yum install -y epel-release || fail "could not install epel-release"
  fi
  # intentional word splitting: pkg_install and package_list are space-separated lists
  # shellcheck disable=SC2086
  $pkg_install $package_list || fail "required packages failed: $package_list"
  if [ "$system_os" = "macos" ]; then
    # intentional word splitting: cask_package_list is a space-separated list
    # shellcheck disable=SC2086
    brew install --cask $cask_package_list || fail "required casks failed: $cask_package_list"
  fi
  if [ "$system_os" = "arch" ]; then
    aur_list="${DOTFILES_ROOT}/scripts/list-aur-packages.sh"
    aur_pkgs=$("$aur_list") || fail "could not read omarchy/aur.packages"
    if [ -n "$aur_pkgs" ]; then
      echo "installing AUR packages from omarchy/aur.packages..."
      # shellcheck disable=SC2086
      omarchy pkg aur add $aur_pkgs || fail "could not install packages from omarchy/aur.packages"
    fi
    # Omarchy 4.5 installs a self-updating AppImage, not an AUR package.
    # Preserve an existing install and its selected update channel.
    if [ ! -x "$HOME/.local/share/t3code/T3-Code.AppImage" ]; then
      omarchy install ai t3-code nightly --no-launch || fail "could not install T3 Code"
    fi
    # Omarchy 4.6 ships coding-agent CLIs as packages in its own repo (instead of mise).
    if command -v omarchy >/dev/null 2>&1; then
      for agent in claude codex opencode; do
        if ! omarchy install ai cli --check "$agent" >/dev/null 2>&1; then
          echo "installing Omarchy AI CLI: $agent..."
          # A broken CLI install must not stop the linking that follows
          # (verify_packages failing exits deploy before symlink_configs).
          if ! omarchy install ai cli "$agent"; then
            warn "could not install $agent CLI. Retry with: omarchy install ai cli $agent"
          fi
        fi
      done
    fi
  fi
}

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

# Arch only. Back up one target immediately before linking it. mv -n may
# report success without moving anything, so check both paths.
backup_omarchy_config(){
  backup="$1.bak-omarchy"
  suffix=0
  while [ -e "$backup" ] || [ -L "$backup" ]; do
    suffix=$((suffix+1))
    backup="$1.bak-omarchy-$suffix"
  done
  mv -nT "$1" "$backup" || fail "could not back up $1 to $backup"
  if [ -e "$1" ] || [ -L "$1" ] || [ ! -e "$backup" ]; then
    fail "could not verify backup of $1 at $backup"
  fi
  echo "backed up $1 -> $backup"
}

# On arch/omarchy the login shell should be /usr/bin/zsh so the repo's zsh
# chain is what sessions get; offer the chsh rather than doing it silently.
offer_login_shell_change(){
  [ "$system_os" = "arch" ] || return 0
  login_shell="$(getent passwd "$(id -un)" | cut -d: -f7)"
  [ "$login_shell" = "/usr/bin/zsh" ] && return 0
  printf 'login shell is %s — change it to /usr/bin/zsh? [y/N] ' "${login_shell:-unknown}"
  read -r reply || reply=n
  case "$reply" in
    y|Y|yes)
      sudo chsh -s /usr/bin/zsh "$(id -un)" || fail "could not change login shell"
      echo "login shell changed to /usr/bin/zsh (re-login to use it)"
      ;;
    *)
      echo "keeping ${login_shell}; run: chsh -s /usr/bin/zsh"
      ;;
  esac
}

# Run the same checks before installation and again just before each write.
# Only Arch adopts real files, and only after a successful backup.
process_links(){
  phase=$1
  manifest="${DOTFILES_ROOT}/scripts/links.conf"
  [ -r "$manifest" ] || fail "missing link manifest: $manifest"
  while IFS='|' read -r mode scope target src; do
    case "${mode}" in ''|\#*) continue ;; esac
    case "$mode" in link|force|forcelink|copy) ;; *) fail "unknown link mode: $mode" ;; esac
    case "$scope" in all|mac|linux|linux-desktop|linux-laptop) ;; *) fail "unknown link scope: $scope" ;; esac
    scope_profile_ok "${scope}" "${machine_profile}" || continue
    os_scope="$(scope_os "${scope}")"
    if [ "${os_scope}" = "mac" ] && [ "${system_os}" != "macos" ]; then
      continue
    fi
    if [ "${os_scope}" = "linux" ]; then
      case "${system_os}" in
        arch|debian|redhat) ;;
        *) continue ;;
      esac
    fi
    case "$target" in ''|*/|.|..|*/..|../*|*/../*) fail "invalid link target: $target" ;; esac
    case "$src" in ''|/*|..|*/..|../*|*/../*|*'|'*) fail "invalid source for $target: $src" ;; esac
    case "${target}" in
      /*) t="${target}" ;;
      *) t="${HOME}/${target}" ;;
    esac
    s="${DOTFILES_ROOT}/${src}"
    [ -e "$s" ] || fail "missing source for $t: $s"
    parent=${t%/*}
    while [ ! -e "$parent" ] && [ ! -L "$parent" ]; do
      parent=${parent%/*}
      [ -n "$parent" ] || parent=/
    done
    [ -d "$parent" ] || fail "not a directory: $parent"

    action="link"
    if [ -L "$t" ]; then
      current=$(readlink "$t")
      if [ "$mode" != copy ] && [ "$current" = "$s" ]; then
        continue
      fi
      case "$mode" in
        force|forcelink)
          case "$current" in
            "$DOTFILES_ROOT"/*) action=relink ;;
            *) fail "refusing to replace unmanaged symlink: $t -> $current" ;;
          esac
          ;;
        *)
          [ -e "$t" ] || fail "dangling symlink: $t -> $current"
          if [ "$phase" = check ]; then
            if [ "$mode" = copy ]; then
              warn "expected a local copy at $t. Edits will follow the existing symlink to $current"
            else
              warn "keeping existing symlink: $t -> $current"
            fi
          fi
          continue ;;
      esac
    elif [ -e "$t" ]; then
      case "$system_os:$mode" in
        arch:link|arch:force) action="backup-and-link" ;;
        *:force) fail "move existing $t aside before deploying" ;;
        *:copy) continue ;;
        *) [ "$phase" != check ] || warn "keeping local file: $t"; continue ;;
      esac
    elif [ "$mode" = copy ]; then
      action=copy
    fi

    if [ "$phase" = check ]; then
      [ "$dry_run" = 0 ] || echo "$action $t <- $s"
      continue
    fi
    mkdir -p "${t%/*}/"
    case "$action" in
      copy) cp -Rp "$s" "$t" ;;
      link) ln -s "$s" "$t" ;;
      relink) ln -sfn "$s" "$t" ;;
      backup-and-link)
        backup_omarchy_config "$t"
        if ! ln -s "$s" "$t"; then
          mv -nT "$backup" "$t" && [ ! -e "$backup" ] ||
            fail "link failed for $t. Original saved at $backup"
          fail "link failed for $t. Restored original"
        fi ;;
    esac
  done < "${manifest}"

  # The stock XDG Emacs directory can shadow the ~/.emacs init chain.
  t="$HOME/.config/emacs"
  if [ "$system_os" = arch ] && [ -e "$t" ] && [ ! -L "$t" ]; then
    if [ "$phase" = apply ]; then
      backup_omarchy_config "$t"
    elif [ "$dry_run" = 1 ]; then
      echo "back up $t"
    fi
  fi
}

# Keep the installer's generated template out of HOME. The manifest owns
# .zshrc, including the choice to preserve an existing one.
install_oh_my_zsh() (
  installer=$(curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh) ||
    fail "could not download Oh My Zsh"
  [ -n "$installer" ] || fail "empty Oh My Zsh installer"
  zdot=$(mktemp -d "${TMPDIR:-/tmp}/dotfiles-zsh.XXXXXXXX")
  trap 'rm -f "$zdot/.zshrc" "$zdot/.zshrc-omztemp"; rmdir "$zdot"' EXIT
  ZSH="$HOME/.oh-my-zsh" ZDOTDIR="$zdot" sh -c "$installer" "" --unattended --keep-zshrc ||
    fail "Oh My Zsh installer failed"
  [ -f "$HOME/.oh-my-zsh/oh-my-zsh.sh" ] && [ -r "$HOME/.oh-my-zsh/oh-my-zsh.sh" ] ||
    fail "Oh My Zsh installer did not create a readable oh-my-zsh.sh"
)

symlink_configs(){
  cd ~ || exit 1
  if [ ! -d "$HOME/.oh-my-zsh" ]; then
    install_oh_my_zsh
  fi

  ## mac bespoke (everything else lives in scripts/links.conf)
  if [ "$system_os" = "macos" ]; then
    [ ! -e ~/iCloudDrive ] && [ ! -L ~/iCloudDrive ] && [ -d ~/Library/Mobile\ Documents/com~apple~CloudDocs ] && \
      ln -s ~/Library/Mobile\ Documents/com~apple~CloudDocs ~/iCloudDrive
  fi

  ## all platforms: ssh config.d placeholder (both ssh_config forks include config.d/*)
  (
    umask 077
    mkdir -p ~/.ssh/config.d
    if [ ! -e ~/.ssh/config.d/ssh_config ] && [ ! -L ~/.ssh/config.d/ssh_config ]; then
      touch ~/.ssh/config.d/ssh_config
    fi
  )

  ## all bespoke
  mkdir -p ~/tmp ~/.emacs.d/views
  [ ! -e ~/.emacs.d/views/agenda.html ] && [ ! -L ~/.emacs.d/views/agenda.html ] && touch ~/.emacs.d/views/agenda.html
  link_agent_skills

  ## manifest-driven links/copies
  process_links apply
  if [ "$system_os" = "arch" ]; then
    if [ "${DOTFILES_LINKS_ONLY:-0}" != 1 ]; then seed_omapop; fi
    python3 "${DOTFILES_ROOT}/scripts/ensure-omarchy-workspaces.py"
    sh "${DOTFILES_ROOT}/scripts/omarchy-retire-usage.sh"
    seed_vicinae_shortcuts
    enable_user_units
  fi
}

# New accounts can already have Omarchy's stock shell.json from /etc/skel.
# Respect custom layouts and existing installs, including disabled ones.
seed_omapop(){
  omapop_id=io.github.jondkinney.omapop
  plugin_dir="$HOME/.config/omarchy/plugins/$omapop_id"
  shell_file="$HOME/.config/omarchy/shell.json"
  if [ -e "$plugin_dir" ] || [ -L "$plugin_dir" ] || [ -L "$shell_file" ]; then
    return 0
  fi
  stock_shell=0
  if ! cmp -s "$shell_file" "$DOTFILES_ROOT/omarchy/shell.json"; then
    cmp -s "$shell_file" "${OMARCHY_PATH:-/usr/share/omarchy}/config/omarchy/shell.json" || return 0
    stock_shell=1
  fi

  # Let the running shell pick up a freshly copied layout before it saves changes.
  if ! omarchy shell shell reloadConfig >/dev/null; then
    warn "Omapop needs a running Omarchy shell. Rerun deploy.sh from the desktop."
  elif ! omarchy plugin add https://github.com/jondkinney/omapop.git --yes --enable; then
    warn "Omapop setup failed. See omarchy/README.md#omapop to finish setup."
  elif [ "$stock_shell" = 1 ]; then
    omarchy bar set "$omapop_id" excludedApps 'Fortnite*' ||
      warn "Omapop is enabled. Add Fortnite* to its excluded apps."
  fi
}

# shortcuts.json is copy-once (Vicinae writes visit counts). If Vicinae created
# an empty file before the first deploy, copy skips and web-search fallbacks
# point at missing ids. Merge any repo ids the live file does not have.
seed_vicinae_shortcuts(){
  repo="${DOTFILES_ROOT}/omarchy/vicinae/shortcuts.json"
  live="${HOME}/.local/share/vicinae/shortcuts/shortcuts.json"
  [ -f "${repo}" ] || return 0
  [ ! -L "$live" ] || return 0
  command -v python3 >/dev/null 2>&1 || return 0
  added="$(python3 - "${repo}" "${live}" <<'PY'
import json, os, sys
repo, live = sys.argv[1], sys.argv[2]
with open(repo, encoding="utf-8") as f:
    baseline = json.load(f)
if not os.path.exists(live):
    raise SystemExit(0)
try:
    with open(live, encoding="utf-8") as f:
        current = json.load(f)
except (OSError, json.JSONDecodeError):
    raise SystemExit(0)
if not isinstance(current, list):
    raise SystemExit(0)
have = {s.get("id") for s in current if isinstance(s, dict)}
added = 0
for s in baseline:
    if isinstance(s, dict) and s.get("id") and s["id"] not in have:
        current.append(s)
        added += 1
if added:
    with open(live, "w", encoding="utf-8") as f:
        json.dump(current, f, indent=2)
        f.write("\n")
    print(added)
PY
)"
  [ -n "${added}" ] || return 0
  echo "seeded ${added} vicinae shortcut(s) into ${live}"
  if command -v systemctl >/dev/null 2>&1; then
    systemctl --user try-restart vicinae.service 2>/dev/null || true
  fi
}

# Enable systemd user units (arch/omarchy only). Two sources:
#   1. units we ship in omarchy/systemd/user/ (linked via scripts/links.conf)
#   2. packaged units we depend on but do not vendor (vicinae.service from
#      vicinae-bin). Skip quietly when the package is not installed yet.
# Idempotent; safe over SSH (our shipped units gate themselves on a live
# graphical session via ConditionEnvironment).
enable_user_units(){
  [ "$system_os" = "arch" ] || return 0
  command -v systemctl >/dev/null 2>&1 || return 0
  systemctl --user daemon-reload || fail "could not reload systemd user units"
  for unit in "${DOTFILES_ROOT}"/omarchy/systemd/user/*.service; do
    [ -e "$unit" ] || continue
    # Static services are activated by their timer/path, not enabled directly.
    grep -Eq '^[[:space:]]*\[Install\][[:space:]]*$' "$unit" || continue
    name="$(basename "$unit")"
    # Skip profile-scoped units not linked on this machine (e.g. linux-desktop).
    [ -e "${HOME}/.config/systemd/user/${name}" ] || continue
    if systemctl --user enable --now "$name" 2>/dev/null; then
      echo "user unit enabled: $name"
    else
      warn "could not enable user unit: $name (enable manually: systemctl --user enable --now $name)"
    fi
  done
  # .path/.timer units trigger shipped services; they carry [Install]
  # themselves and must be enabled directly
  for unit in "${DOTFILES_ROOT}"/omarchy/systemd/user/*.path \
              "${DOTFILES_ROOT}"/omarchy/systemd/user/*.timer; do
    [ -e "$unit" ] || continue
    name="$(basename "$unit")"
    # Theme scheduling is opt-in; preserve the user's manual theme choice.
    [ "$name" = "omarchy-scheduled-theme.timer" ] && continue
    if systemctl --user enable --now "$name" 2>/dev/null; then
      echo "user unit enabled: $name"
    else
      warn "could not enable user unit: $name (enable manually: systemctl --user enable --now $name)"
    fi
  done
  if [ -f /usr/lib/systemd/user/vicinae.service ]; then
    if systemctl --user enable --now vicinae.service 2>/dev/null; then
      echo "user unit enabled: vicinae.service"
    else
      warn "could not enable user unit: vicinae.service (enable manually: systemctl --user enable --now vicinae.service)"
    fi
  fi
}


## work begins here
if [ "$dry_run" = 1 ]; then
  echo "dry run: checking the local checkout without changing anything"
elif [ "${DOTFILES_LINKS_ONLY:-0}" = 1 ]; then
  echo "links-only mode: skipping repo update and package install..."
else
  update_repo
fi
os_setup
echo "machine profile: $machine_profile ($(dotfiles_profile_source))"
case "$system_os:$machine_profile" in
  arch:desktop|arch:laptop) ;;
  arch:*) fail "unknown machine profile: $machine_profile" ;;
esac
process_links check
if [ -e "$HOME/.oh-my-zsh" ] || [ -L "$HOME/.oh-my-zsh" ]; then
  [ -f "$HOME/.oh-my-zsh/oh-my-zsh.sh" ] && [ -r "$HOME/.oh-my-zsh/oh-my-zsh.sh" ] ||
    fail "incomplete Oh My Zsh installation. Review $HOME/.oh-my-zsh before retrying"
elif [ "$dry_run" = 1 ]; then
  echo "install Oh My Zsh"
fi
if [ "$dry_run" = 1 ]; then
  echo "end of link preview. Package, skill, migration and service steps were skipped."
  exit 0
fi

# Call these directly so errexit remains active inside the functions.
if [ "${DOTFILES_LINKS_ONLY:-0}" != 1 ]; then verify_packages; fi
symlink_configs
if [ "${DOTFILES_LINKS_ONLY:-0}" != 1 ]; then offer_login_shell_change; fi
if [ "$warnings" -gt 0 ]; then
  echo "setup finished with $warnings warning(s). Review the messages above."
else
  echo "setup complete!"
fi
