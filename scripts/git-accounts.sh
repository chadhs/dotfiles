# shellcheck shell=sh
# git-accounts.sh — check that each folder has its own git and GitHub account.
# Sourced (not run) by scripts/doctor.sh, which provides pass/info/warn/fail.
# Reads local config only and changes nothing. It never prints a token.
# Setup steps: utils/git-accounts/README.md

git_accounts_guide="utils/git-accounts/README.md"

# home_path <path>: expand a leading ~/ and drop a trailing slash
home_path(){
  case "$1" in
    \~/*) home_path_out="$HOME/${1#\~/}" ;;
    *) home_path_out="$1" ;;
  esac
  printf '%s\n' "${home_path_out%/}"
}

# key_paths: read git config lines, print each SSH key path
# -i can follow other options, as in the profile template
key_paths(){ grep -o -e '-i  *[^"[:space:]]*' | sed 's/^-i  *//' | sort -u; }

# profile_ssh_keys: every key named in ~/.gitconfig.d (comments don't count)
profile_ssh_keys(){
  grep -h -i '^[[:space:]]*sshCommand' "$HOME"/.gitconfig.d/* 2>/dev/null | key_paths
}

# git_key <git config args>: the resolved SSH key as a full path
git_key(){ home_path "$(git "$@" core.sshCommand 2>/dev/null | key_paths)"; }

# has_line <lines> <line>
has_line(){ printf '%s\n' "$1" | grep -qxF -- "$2"; }

# machine_setting <name>: one value from this machine's private answers file
machine_setting(){
  sed -n "s/^[[:space:]]*$1[[:space:]]*=//p" "$machine_file" 2>/dev/null | head -n 1 | sed 's/^[[:space:]]*//; s/[[:space:]]*$//'
}

# envrc_login <folder>: the login its .envrc names
envrc_login(){
  sed -n "s/^gh_login=[\"']\{0,1\}\([A-Za-z0-9_-]*\).*/\1/p" "$1/.envrc" 2>/dev/null | head -n 1
}

# stores_token <folder>: its .envrc holds a GitHub token in plain text
stores_token(){ grep -Eq 'gh[pousr]_[A-Za-z0-9]|github_pat_' "$1/.envrc"; }

# check_approved <label> <folder>
# direnv skips an unapproved .envrc, which leaves gh on the default account.
check_approved(){
  approved="$(cd "$2" && direnv status --json 2>/dev/null | tr -d '\n' |
    sed -n 's/.*"foundRC": *{ *"allowed": *\([0-9]*\).*/\1/p')"
  case "$approved" in
    0) return 0 ;;
    '') warn "$1: can't tell whether direnv approved $2/.envrc" ;;
    *) fail "$1: direnv has not approved $2/.envrc, so gh would use the default account (review it, then run: direnv allow $2)" ;;
  esac
  return 1
}

# check_folder_gh <label> <folder>
# The folder's .envrc must be approved and name a login that gh holds.
check_folder_gh(){
  if stores_token "$2"; then
    warn "$1: .envrc stores a GitHub token in plain text (switch to the template in utils/git-accounts/envrc)"
    return 0
  fi
  folder_login="$(envrc_login "$2")"
  if [ -z "$folder_login" ]; then
    warn "$1: .envrc has no gh_login line, so its GitHub account can't be checked"
  elif ! command -v gh >/dev/null 2>&1; then
    fail "$1: gh is not installed"
  elif ! gh auth token --hostname github.com --user "$folder_login" >/dev/null 2>&1; then
    fail "$1: gh has no login for $folder_login (see $git_accounts_guide)"
  elif check_approved "$1" "$2"; then
    pass "$1: GitHub account $folder_login"
  fi
}

# uses_github <repo>
uses_github(){
  git -C "$1" config --get-regexp '^remote\..*\.url$' 2>/dev/null | sed 's/^[^ ]* //' |
    grep -Eqi '^([a-z+]+://)?([^/@]*@)?[^/:]*github[^/:]*[:/]'
}

# check_ssh_remotes <label> <repo>: HTTPS ignores the folder's SSH key
check_ssh_remotes(){
  if git -C "$2" remote -v 2>/dev/null | grep -Eq '[[:space:]]https?://.*\(push\)$'; then
    warn "$1: $2 pushes over HTTPS, which ignores the folder's SSH key (switch the remote to SSH)"
  fi
}

# check_client <folder>
# Every repo needs an author and SSH key, and nothing may come from the
# owner's own profiles or another client.
check_client(){
  client_name="${1##*/}"; client_repos=0; client_github=0; client_bad=0; client_emails=""
  while IFS= read -r client_git; do
    [ -n "$client_git" ] || continue
    client_repos=$((client_repos+1))
    client_repo="${client_git%/.git}"
    client_email="$(git -C "$client_repo" config user.email 2>/dev/null)"
    client_key="$(git_key -C "$client_repo" config)"
    client_problem=""
    if [ -z "$client_email" ] || [ -z "$client_key" ]; then
      client_problem="has no git author or SSH key (see $git_accounts_guide)"
    elif has_line "$own_emails" "$client_email"; then
      client_problem="commits as ${client_email}, which is one of your own emails"
    elif has_line "$own_keys" "$client_key"; then
      client_problem="uses ${client_key}, which is one of your own keys"
    elif has_line "$other_client_emails" "$client_email"; then
      client_problem="commits as ${client_email}, which another client uses"
    elif ! has_line "$client_emails" "$client_email"; then
      client_emails="${client_emails}${client_email}
"
    fi
    if [ -n "$client_problem" ]; then
      fail "client ${client_name}: ${client_repo} ${client_problem}"
      client_bad=1
    fi
    if uses_github "$client_repo"; then client_github=1; fi
    check_ssh_remotes "client ${client_name}" "$client_repo"
    # direnv loads only the nearest .envrc unless it calls source_up
    client_sub="$client_repo"
    while [ "$client_sub" != "$1" ]; do
      if [ -f "$client_sub/.envrc" ]; then
        if stores_token "$client_sub"; then
          warn "client ${client_name}: $client_sub/.envrc stores a GitHub token in plain text, which replaces the client's account (remove it)"
        elif ! grep -q '^[[:space:]]*source_up' "$client_sub/.envrc"; then
          warn "client ${client_name}: $client_sub/.envrc hides the client's GitHub account (add source_up as its first line)"
        else
          check_approved "client ${client_name}" "$client_sub"
        fi
      fi
      client_sub="$(dirname "$client_sub")"
    done
  done <<REPOS
$(find -H "$1" -maxdepth 6 -name node_modules -prune -o -name .git -print -prune 2>/dev/null)
REPOS
  # a folder with only documents needs no account
  [ "$client_repos" -gt 0 ] || return 0
  other_client_emails="${other_client_emails}${client_emails}"
  if [ "$client_bad" -eq 0 ]; then
    pass "client ${client_name}: commits as $(printf '%s' "$client_emails" | tr '\n' ' ' | sed 's/ $//')"
  fi
  client_login="$(envrc_login "$1")"
  if [ -n "$client_login" ] && has_line "$own_logins" "$client_login"; then
    fail "client ${client_name}: .envrc uses $client_login, which is one of your own logins"
  elif [ -f "$1/.envrc" ]; then
    check_folder_gh "client ${client_name}" "$1"
  elif [ "$client_github" -eq 1 ]; then
    fail "client ${client_name}: no .envrc, so GitHub commands have no account (see $git_accounts_guide)"
  fi
}

# check_own_folder <folder> <profile email>
# A repo may set its own author on purpose, so differences are only listed.
check_own_folder(){
  own_differ=""; own_github=0
  for own_git in "$1/.git" "$1"/*/.git; do
    [ -e "$own_git" ] || continue
    own_repo="${own_git%/.git}"
    [ "$(git -C "$own_repo" config user.email 2>/dev/null)" = "$2" ] || own_differ="$own_differ ${own_repo##*/}"
    # a company repo on GitHub names its login in its own .envrc
    own_login=""
    [ "$own_repo" = "$1" ] || own_login="$(envrc_login "$own_repo")"
    if [ -n "$own_login" ]; then
      own_logins="${own_logins}${own_login}
"
      check_folder_gh "$own_repo" "$own_repo"
    elif uses_github "$own_repo"; then
      own_github=1
    fi
  done
  [ -z "$own_differ" ] || info "$1: repos that don't use the folder's email ($2):$own_differ"
  if [ -f "$1/.envrc" ]; then
    own_logins="${own_logins}$(envrc_login "$1")
"
    check_folder_gh "$1" "$1"
  elif [ "$own_github" -eq 1 ]; then
    warn "$1: no .envrc, so GitHub commands there use the default account (see $git_accounts_guide)"
  fi
}

# check_ssh_config_mode: ssh refuses every connection when others can write to
# its config. A plain git pull under umask 002 leaves the linked file that way.
check_ssh_config_mode(){
  if [ -n "$(find -L "$HOME/.ssh/config" -prune \( -perm -020 -o -perm -002 \) 2>/dev/null)" ]; then
    fail "$HOME/.ssh/config is writable by others, so ssh refuses to run (run: chmod go-w $HOME/.ssh/config)"
  fi
}

check_git_accounts(){
  command -v git >/dev/null 2>&1 || return 0
  check_ssh_config_mode
  machine_file="$HOME/.config/dotfiles/git-accounts"
  clients_dir="$(home_path "$(machine_setting clients)")"

  # a global email would let a repo without a rule commit anyway
  global_email="$(git -C / config user.email 2>/dev/null)"
  [ -z "$global_email" ] || warn "git has a global email ($global_email), so repos outside every folder rule can still commit (remove it from $HOME/.gitconfig-local or $HOME/.config/git/config)"

  # one "pattern|profile" line per gitdir rule
  folder_rules="$(git config --file "$HOME/.gitconfig-local" --get-regexp '^includeif\.gitdir:.*\.path$' 2>/dev/null |
    sed 's/^includeif\.gitdir:\(.*\)\.path \(.*\)$/\1|\2/')"
  [ -n "$folder_rules" ] || warn "$HOME/.gitconfig-local has no folder rules (see $git_accounts_guide)"

  bad_profiles=""; good_profiles=""
  own_emails=""; own_keys=""; own_logins=""; own_dirs=""; other_client_emails=""
  while IFS='|' read -r rule_pattern rule_profile; do
    [ -n "$rule_profile" ] || continue
    profile_path="$(home_path "$rule_profile")"
    profile_email="$(git config --file "$profile_path" user.email 2>/dev/null)"
    profile_key="$(git_key config --file "$profile_path")"
    # git silently ignores a missing file or an empty setting
    if [ -z "$(git config --file "$profile_path" user.name 2>/dev/null)" ] ||
       [ -z "$profile_email" ] || [ -z "$profile_key" ] ||
       grep -Eq '^[^#]*(YOUR NAME|YOU@EXAMPLE\.COM|\.ssh/KEY)' "$profile_path"; then
      has_line "$bad_profiles" "$rule_profile" || bad_profiles="${bad_profiles}${rule_profile}
"
    else
      good_profiles=1
    fi
    rule_dir="$(home_path "${rule_pattern%%/\**}")"
    if [ -n "$clients_dir" ]; then
      case "$rule_dir/" in "$clients_dir"/*) continue ;; esac
    fi
    # rules outside the clients folder are the owner's own identities
    own_emails="${own_emails}${profile_email}
"
    own_keys="${own_keys}${profile_key}
"
    has_line "$own_dirs" "$rule_dir" && continue
    own_dirs="${own_dirs}${rule_dir}
"
    check_own_folder "$rule_dir" "$profile_email"
  done <<RULES
$folder_rules
RULES
  if [ -n "$bad_profiles" ]; then
    fail "$HOME/.gitconfig-local uses profiles that are missing or unfinished: $(printf '%s' "$bad_profiles" | tr '\n' ' ')(each needs a name, email and SSH key)"
  elif [ -n "$good_profiles" ]; then
    pass "git folder rules point at complete profiles"
  fi
  check_ssh_remotes dotfiles "$HOME/dotfiles"

  if [ ! -r "$machine_file" ]; then
    warn "no $machine_file, so client folders and the default GitHub account are not checked (see $git_accounts_guide)"
    return 0
  fi

  if [ -z "$clients_dir" ]; then
    info "no clients folder set in $machine_file, so client checks are skipped"
  elif [ ! -d "$clients_dir" ]; then
    warn "clients folder not found: $clients_dir (check $machine_file)"
  else
    # direnv uses the nearest .envrc, so one here would cover a client without its own
    shared_dir="$clients_dir"
    while :; do
      [ -e "$shared_dir/.envrc" ] && warn "$shared_dir/.envrc would apply to every client folder without its own .envrc (remove it)"
      case "$shared_dir" in "$HOME"|/|.) break ;; esac
      shared_dir="$(dirname "$shared_dir")"
    done
    for client_dir in "$clients_dir"/*/; do
      [ -d "$client_dir" ] && check_client "${client_dir%/}"
    done
  fi

  default_login="$(machine_setting default_github)"
  if [ -z "$default_login" ]; then
    warn "no default_github in $machine_file (see $git_accounts_guide)"
  elif ! command -v gh >/dev/null 2>&1; then
    warn "gh is not installed, so the default GitHub account is not checked"
  else
    active_login="$(gh config get user --host github.com 2>/dev/null)"
    if [ "$active_login" = "$default_login" ]; then
      pass "default GitHub account is $default_login (T3's Default account should match)"
    else
      fail "active GitHub account is ${active_login:-not set}, expected $default_login (run: gh auth switch --hostname github.com --user $default_login)"
    fi
  fi
  return 0
}
