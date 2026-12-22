#!/bin/sh
# Exercise the git identity templates and doctor's account checks in a
# throwaway home. gh is a stub; nothing here reads the caller's accounts.
set -eu
umask 077
root=$(CDPATH='' cd -- "$(dirname "$0")/../.." && pwd)
tmp=$(mktemp -d "${TMPDIR:-/tmp}/dotfiles-accounts.XXXXXXXX")
trap 'rm -rf "$tmp"' EXIT
tmp=$(CDPATH='' cd -- "$tmp" && pwd) # macOS TMPDIR ends in a slash

HOME="$tmp/home"
export HOME GIT_CONFIG_NOSYSTEM=1
unset XDG_CONFIG_HOME GIT_CONFIG_GLOBAL GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GH_TOKEN GITHUB_TOKEN GH_CONFIG_DIR
unset GIT_AUTHOR_NAME GIT_AUTHOR_EMAIL GIT_COMMITTER_NAME GIT_COMMITTER_EMAIL EMAIL
firm="$HOME/src/firm"
mkdir -p "$HOME/.config/dotfiles" "$tmp/bin" "$firm/clients/papers-only"
cp -Rp "$root/utils/gitconfig.d" "$HOME/.gitconfig.d"

# fill in the templates the way the README says to
uncomment(){ sed 's/^# \(\[includeIf\)/\1/; s/^#   path/  path/' "$1"; }
profile(){ # profile <name> <email>
  sed "s/^# name = .*/name = Test/; s/^# email = .*/email = $2/; s/^# \(sshCommand.*\)KEY/\1$1-key/" \
    "$HOME/.gitconfig.d/profile.example" > "$HOME/.gitconfig.d/$1"
}
own_rules(){ uncomment "$root/utils/gitconfig-local" | sed 's/PERSONAL/me/g; s/COMPANY/firm/g' | sed '/^## clients/,$d'; }
client_rule(){ uncomment "$root/utils/gitconfig-local" | sed -n '/^## clients/,$p' | sed "s/COMPANY/firm/; s/CLIENT/$1/"; }
personal=me@personal.example; company=me@company.example
profile me "$personal"
profile firm "$company"
own_rules > "$HOME/.gitconfig-local"
# the shared config minus the OS credential helper and hooks
printf '[user]\n  useconfigonly = true\n[include]\n  path = ~/.gitconfig-local\n' > "$HOME/.gitconfig"

# gh stub: $tmp/logins lists known logins, $tmp/active holds the active one
cat > "$tmp/bin/gh" <<STUB
#!/bin/sh
case "\$1 \$2" in
  "config get") cat "$tmp/active" ;;
  "auth token")
    [ "\$3 \$4 \$5" = "--hostname github.com --user" ] || exit 2
    grep -qxF -- "\$6" "$tmp/logins" && echo "stub-token-for-\$6" ;;
  *) exit 2 ;;
esac
STUB
# direnv stub: every .envrc is approved, except in folders listed in $tmp/unapproved
cat > "$tmp/bin/direnv" <<STUB
#!/bin/sh
[ "\$1 \$2" = "status --json" ] || exit 2
allowed=0; if grep -qxF -- "\$PWD" "$tmp/unapproved"; then allowed=1; fi
printf '{\n  "state": {\n    "foundRC": {\n      "allowed": %s,\n      "path": "x"\n    }\n  }\n}\n' "\$allowed"
STUB
: > "$tmp/unapproved"
chmod +x "$tmp/bin/gh" "$tmp/bin/direnv"
PATH="$tmp/bin:$PATH"; export PATH
echo personal > "$tmp/active"
printf 'personal\nacme-login\n' > "$tmp/logins"

die(){ echo "FAIL $1" >&2; [ ! -f "$tmp/out" ] || cat "$tmp/out" >&2; exit 1; }
email_is(){
  actual="$(git -C "$1" config user.email || true)"
  [ "$actual" = "$2" ] || die "$1 resolves '$actual', expected '$2'"
}
key_is(){
  actual="$(git -C "$1" config core.sshCommand || true)"
  [ "$actual" = "ssh -o IdentitiesOnly=yes -i ~/.ssh/$2" ] || die "$1 uses SSH command '$actual', expected key $2"
}
new_repo(){ mkdir -p "$1"; git init -q "$1"; }

## the repo is public: it ships one blank profile and no active rules
[ "$(ls "$root/utils/gitconfig.d")" = profile.example ] || die "utils/gitconfig.d must hold only profile.example"
[ -z "$(git config --file "$root/utils/gitconfig.d/profile.example" --list)" ] || die "profile.example must stay blank"
if git config --file "$root/utils/gitconfig-local" --get-regexp '^includeif' >/dev/null; then
  die "gitconfig-local must not ship active rules"
fi
echo "PASS shared templates hold no identity"

## templates: folder rules
new_repo "$HOME/src/me/site"
new_repo "$HOME/dotfiles"
new_repo "$firm/internal"
new_repo "$firm/clients/acme/app"
git -C "$firm/clients/acme/app" remote add origin git@github.com:acme-org/app.git
email_is "$HOME/src/me/site" "$personal"
email_is "$HOME/dotfiles" "$personal"
email_is "$firm/internal" "$company"
key_is "$HOME/src/me/site" me-key
key_is "$firm/internal" firm-key
git -C "$firm/internal" commit -q --allow-empty -m init
git -C "$firm/internal" worktree add -q "$HOME/elsewhere/internal-wt" 2>/dev/null
email_is "$HOME/elsewhere/internal-wt" "$company"
key_is "$HOME/elsewhere/internal-wt" firm-key
email_is "$firm/clients/acme/app" ""
if git -C "$firm/clients/acme/app" commit -q --allow-empty -m init 2>/dev/null; then
  die "a client repo without a profile accepted a commit"
fi
echo "PASS folder rules keep clients apart from personal and company"

## template: .envrc, as direnv would run it
load_envrc(){
  sed "s/^gh_login=.*/gh_login=$1/" "$root/utils/git-accounts/envrc" > "$tmp/envrc"
  bash -euc 'log_error(){ echo "$*" >&2; }; . "$1"; printenv GH_TOKEN' _ "$tmp/envrc" 2> "$tmp/envrc.err"
}
[ "$(load_envrc acme-login)" = "stub-token-for-acme-login" ] || die ".envrc did not fetch the token"
[ ! -s "$tmp/envrc.err" ] || die ".envrc warned about a known login"
[ "$(load_envrc nobody)" = "no-gh-login-for-nobody" ] || die ".envrc must not leave GH_TOKEN empty"
grep -q "no gh login for 'nobody'" "$tmp/envrc.err" || die ".envrc did not warn about a missing login"
echo "PASS .envrc fetches its token and blocks the fallback account"

## doctor checks
pass(){ echo "PASS $1"; }; info(){ echo "INFO $1"; }
warn(){ echo "WARN $1"; }; fail(){ echo "FAIL $1"; }
# shellcheck source=scripts/git-accounts.sh
. "$root/scripts/git-accounts.sh"
# doctor runs without errexit, and `||` turns it off here too
run(){ check_git_accounts > "$tmp/out" 2>&1 || die "check_git_accounts returned an error"; }
says(){ grep -qF -- "$1" "$tmp/out" || die "doctor did not say: $1"; }
clean(){ if grep -Eq '^(WARN|FAIL)' "$tmp/out"; then die "unexpected problem after: $1"; fi; }

run
says "WARN no $HOME/.config/dotfiles/git-accounts"
sed 's|^clients=.*|clients=~/src/firm/clients|' "$root/utils/git-accounts/machine.example" > "$HOME/.config/dotfiles/git-accounts"
run
says "/clients/acme/app has no git author or SSH key"
says "FAIL client acme: no .envrc"
says "WARN no default_github in"
if grep -q papers-only "$tmp/out"; then die "a folder without repos was checked"; fi

# the new-client checklist fixes everything
profile acme me@acme.example
client_rule acme >> "$HOME/.gitconfig-local"
sed 's/^gh_login=.*/gh_login=acme-login/' "$root/utils/git-accounts/envrc" > "$firm/clients/acme/.envrc"
sed 's/^default_github=.*/default_github=personal/' "$HOME/.config/dotfiles/git-accounts" > "$tmp/machine"
cp "$tmp/machine" "$HOME/.config/dotfiles/git-accounts"
sed 's/^gh_login=.*/gh_login=personal/' "$root/utils/git-accounts/envrc" > "$HOME/src/me/.envrc"
run; clean "new-client checklist"
says "PASS client acme: commits as me@acme.example"
says "PASS client acme: GitHub account acme-login"
says "PASS default GitHub account is personal"
says "PASS $HOME/src/me: GitHub account personal"
email_is "$firm/clients/acme/app" me@acme.example
key_is "$firm/clients/acme/app" acme-key
# shellcheck disable=SC2088  # literal tildes, as written in the profiles
[ "$(profile_ssh_keys | tr '\n' ' ')" = "~/.ssh/acme-key ~/.ssh/firm-key ~/.ssh/me-key " ] || die "wrong profile key list"

echo "$firm/clients/acme" > "$tmp/unapproved"; run
says "FAIL client acme: direnv has not approved $firm/clients/acme/.envrc"
: > "$tmp/unapproved"

echo 'export FOO=1' > "$firm/clients/acme/app/.envrc"; run
says "WARN client acme: $firm/clients/acme/app/.envrc hides"
printf 'source_up\nexport FOO=1\n' > "$firm/clients/acme/app/.envrc"; run; clean "source_up"
echo "$firm/clients/acme/app" > "$tmp/unapproved"; run
says "FAIL client acme: direnv has not approved $firm/clients/acme/app/.envrc"
: > "$tmp/unapproved"
rm "$firm/clients/acme/app/.envrc"

git -C "$firm/clients/acme/app" config core.sshCommand "ssh -i $HOME/.ssh/me-key"; run
says "which is one of your own keys"
git -C "$firm/clients/acme/app" config --unset core.sshCommand

new_repo "$firm/clients/acme/a/b/c/deep"
git -C "$firm/clients/acme/a/b/c/deep" config user.email "$personal"; run
says "a/b/c/deep commits as $personal"
rm -r "$firm/clients/acme/a"

# a client rule left pointing at one of the owner's profiles
cp "$HOME/.gitconfig-local" "$tmp/rules"
for own in me firm; do
  sed "s|\(path = ~/.gitconfig.d/\)acme|\1$own|" "$tmp/rules" > "$HOME/.gitconfig-local"; run
  says "which is one of your own emails"
done
cp "$tmp/rules" "$HOME/.gitconfig-local"

new_repo "$firm/clients/gitlab-only/tools"
profile gitlab-only me@gitlab-only.example
client_rule gitlab-only >> "$HOME/.gitconfig-local"
git -C "$firm/clients/gitlab-only/tools" remote add github git@gitlab.com:x/github-tools.git
run; clean "a GitLab client without .envrc"
sed 's/@gitlab-only/@acme/' "$HOME/.gitconfig.d/gitlab-only" > "$tmp/profile"
cp "$HOME/.gitconfig.d/gitlab-only" "$tmp/profile.good"; cp "$tmp/profile" "$HOME/.gitconfig.d/gitlab-only"; run
says "which another client uses"
cp "$tmp/profile.good" "$HOME/.gitconfig.d/gitlab-only"

git -C "$firm/clients/acme/app" remote set-url origin https://github.com/acme-org/app.git; run
says "WARN client acme: $firm/clients/acme/app pushes over HTTPS"
git -C "$firm/clients/acme/app" remote set-url origin git@github.com:acme-org/app.git

sed 's/^gh_login=.*/gh_login=personal/' "$root/utils/git-accounts/envrc" > "$firm/clients/acme/.envrc"; run
says "FAIL client acme: .envrc uses personal, which is one of your own logins"
sed 's/^gh_login=.*/gh_login=acme-login/' "$root/utils/git-accounts/envrc" > "$firm/clients/acme/.envrc"

sed 's/^gh_login=.*/gh_login=acme-login/' "$root/utils/git-accounts/envrc" > "$tmp/envrc"
printf 'source_up\nexport GH_TOKEN=ghp_notarealtoken\n' > "$firm/clients/acme/app/.envrc"; run
says "WARN client acme: $firm/clients/acme/app/.envrc stores a GitHub token"
rm "$firm/clients/acme/app/.envrc"

# a company repo on GitHub carries its own .envrc
git -C "$firm/internal" remote add origin git@github.com:firm/internal.git; run
says "WARN $firm: no .envrc"
sed 's/^gh_login=.*/gh_login=firm-login/' "$tmp/envrc" > "$firm/internal/.envrc"
echo firm-login >> "$tmp/logins"; run; clean "a company repo with its own .envrc"
says "PASS $firm/internal: GitHub account firm-login"
cp "$firm/internal/.envrc" "$firm/clients/acme/.envrc"; run
says "FAIL client acme: .envrc uses firm-login, which is one of your own logins"
cp "$tmp/envrc" "$firm/clients/acme/.envrc"
rm "$firm/internal/.envrc"; git -C "$firm/internal" remote remove origin

git -C "$HOME/src/me/site" remote add origin git@github.com:me/site.git
mv "$HOME/src/me/.envrc" "$tmp/own-envrc"; run
says "WARN $HOME/src/me: no .envrc"
mv "$tmp/own-envrc" "$HOME/src/me/.envrc"

cp "$HOME/.gitconfig.d/firm" "$tmp/profile.good"
for part in '/^sshCommand/d' '/^name/d' 's/^name = .*/name = YOUR NAME/'; do
  sed "$part" "$tmp/profile.good" > "$HOME/.gitconfig.d/firm"; run
  says "missing or unfinished: ~/.gitconfig.d/firm"
done
cp "$tmp/profile.good" "$HOME/.gitconfig.d/firm"
run; clean "restoring every setting"

git -C "$firm/internal" config user.email "$personal"; run
says "INFO $firm: repos that don't use the folder's email ($company): internal"
git -C "$firm/internal" config --unset user.email

mkdir -p "$HOME/.config/git"
printf '[user]\n  email = global@example.org\n' > "$HOME/.config/git/config"; run
says "WARN git has a global email (global@example.org)"
rm "$HOME/.config/git/config"

# ssh rejects a config that others can write to, even through a symlink
mkdir -p "$HOME/.ssh"; cp "$root/utils/ssh_config" "$tmp/ssh_config"
ln -s "$tmp/ssh_config" "$HOME/.ssh/config"
chmod 664 "$tmp/ssh_config"; run
says "FAIL $HOME/.ssh/config is writable by others"
chmod 644 "$tmp/ssh_config"; run; clean "a private ssh config"

echo acme-login > "$tmp/active"; run
says "FAIL active GitHub account is acme-login, expected personal"
echo personal > "$tmp/active"

echo personal > "$tmp/logins"; run
says "FAIL client acme: gh has no login for acme-login"
printf 'personal\nacme-login\n' > "$tmp/logins"

git -C "$firm/clients/acme/app" config user.email "$company"; run
says "which is one of your own emails"
git -C "$firm/clients/acme/app" config --unset user.email

echo 'export GH_TOKEN=ghp_notarealtoken' > "$firm/clients/acme/.envrc"; run
says "WARN client acme: .envrc stores a GitHub token in plain text"
if grep -q notarealtoken "$tmp/out"; then die "doctor printed a token"; fi
sed 's/^gh_login=.*/gh_login=acme-login/' "$root/utils/git-accounts/envrc" > "$firm/clients/acme/.envrc"

touch "$firm/.envrc"; run
says "WARN $firm/.envrc would apply to every client folder"
rm "$firm/.envrc"

rm "$HOME/.gitconfig.d/acme"; run
says "missing or unfinished: ~/.gitconfig.d/acme"
profile acme me@acme.example

cp "$root/utils/gitconfig-local" "$HOME/.gitconfig-local"; run
says "has no folder rules"
echo "PASS doctor reports each account problem"
