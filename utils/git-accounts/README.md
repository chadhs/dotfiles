# git and github accounts

personal, company and client work each use their own author, SSH key and
GitHub login. **the folder a repo sits in decides which ones.**

| folder | profile in `~/.gitconfig.d` | `.envrc` |
| --- | --- | --- |
| `~/dotfiles`, `~/src/PERSONAL/**` | personal | personal login |
| `~/src/COMPANY/<repo>` | company | none if it uses GitLab |
| `~/src/COMPANY/clients/<client>/**` | one per client | the client's login |

until a client folder has its own rule and profile, git refuses to commit
there. it can still clone, fetch and push with your default SSH key, so
**set up the client before cloning anything**.

never put an `.envrc` in the clients folder or any
folder above it, because direnv would apply it to every client folder
without its own. if a company repo is on GitHub, put the `.envrc` in that repo.

> **this repo is public.** real names, emails, companies, clients, logins and
> key names belong only in the files on each machine. the templates here use
> placeholders in CAPITALS.

| piece | what it controls | where it comes from |
| --- | --- | --- |
| `~/.gitconfig-local` | which folder uses which profile | [template](../gitconfig-local), copied once |
| `~/.gitconfig.d/<name>` | author and SSH key | [template](../gitconfig.d/profile.example), one copy per identity |
| `<folder>/.envrc` | GitHub login for `gh` | [template](envrc), copied by hand |
| `~/.config/dotfiles/git-accounts` | default account and clients folder, for doctor | [template](machine.example), copied by hand |
| `gh` | the tokens themselves | `gh auth login` on each machine |
| T3 Settings | the account behind T3's PR features | set by hand on each machine |

`.envrc` asks `gh` for the token each time, so there is no token in the file.
on macOS `gh` keeps tokens in the keychain. on linux without a keyring it
falls back to a plain-text file, `~/.config/gh/hosts.yml`.

## new machine

1. run `deploy.sh`. it copies the git templates and links the SSH config.
2. copy the SSH keys you need to `~/.ssh` (`chmod 600`). if a key file is missing, ssh may try a different key.
3. connect to each host once, so later checks recognize it. compare the fingerprint with the one [GitHub](https://docs.github.com/en/authentication/keeping-your-account-and-data-secure/githubs-ssh-key-fingerprints) or [GitLab](https://docs.gitlab.com/user/gitlab_com/#ssh-host-keys-fingerprints) publishes:

   ```sh
   ssh -T git@github.com
   ssh -T git@gitlab.com
   ```

   `Permission denied (publickey)` is fine here. the profiles that name your keys come next.

4. for each identity except clients, copy `~/.gitconfig.d/profile.example` to `~/.gitconfig.d/<name>` and fill it in. then uncomment and fill in the matching rules in `~/.gitconfig-local`. remove any global `user.email` (Omarchy may set one in `~/.config/git/config`).
5. dotfiles was cloned over HTTPS, which ignores the folder's SSH key. switch it:

   ```sh
   git -C ~/dotfiles remote set-url origin git@github.com:chadhs/dotfiles.git
   ```

6. pick this machine's **default GitHub account**: usually your personal one, or the work account on a day job machine.
7. log in to `gh` once per account. the browser decides which account you get, so check the name it shows before approving:

   ```sh
   env -u GH_TOKEN -u GITHUB_TOKEN gh auth login --hostname github.com --git-protocol ssh --skip-ssh-key --web
   ```

8. each login becomes the active one, so switch back to the default. then record it, and your clients folder if you have one, for `doctor.sh`:

   ```sh
   env -u GH_TOKEN -u GITHUB_TOKEN gh auth switch --hostname github.com --user LOGIN
   mkdir -p ~/.config/dotfiles
   cp -i ~/dotfiles/utils/git-accounts/machine.example ~/.config/dotfiles/git-accounts
   "${EDITOR:-vi}" ~/.config/dotfiles/git-accounts
   ```

9. add the personal `.envrc` files. `cp -i` asks before replacing one; answer no and merge by hand if it holds other values:

   ```sh
   mkdir -p ~/src/PERSONAL
   cp -i ~/dotfiles/utils/git-accounts/envrc ~/dotfiles/.envrc
   cp -i ~/dotfiles/utils/git-accounts/envrc ~/src/PERSONAL/.envrc
   ```

   set `gh_login` in both, then approve them. repeat this after every edit, because direnv ignores a changed file until you do:

   ```sh
   direnv allow ~/dotfiles && direnv allow ~/src/PERSONAL
   ```

10. if you use T3 there, open Settings → Source control → GitHub. set **Default account** to the same named account, not "active account". add an owner rule for each GitHub owner you work with. to see the **Push & create PR** button, open a thread's details panel (cmd+shift+B on a mac), right-click it and turn on **Git actions**; it is off by default.
11. do the client steps below for each client, then [check it](#check-it).

a day job works like a client. put it in its own folder inside the clients
folder, which can have any name: `clients=~/src/work` with `~/src/work/EMPLOYER`.

## new client

1. create the client's folder inside your clients folder, and put its SSH key in `~/.ssh`. add the public key to the client's GitHub account.
2. copy [profile.example](../gitconfig.d/profile.example) to `~/.gitconfig.d/<client>` and fill in all three lines.
3. in `~/.gitconfig-local`, copy the commented client block, uncomment it, and fill in the folder and profile.
4. log in to `gh` with the client's account, then switch back to the default (steps 7 and 8 above).
5. copy [envrc](envrc) to `<client folder>/.envrc`, set `gh_login`, and run `direnv allow` on that folder. skip this if the client isn't on GitHub. if a repo inside has its own `.envrc`, make `source_up` its first line, or it hides this one.
6. in T3, add an owner rule from the client's GitHub org to the client's login. restart T3.
7. clone a repo, then [check it](#check-it) there.

## check it

```sh
sh ~/dotfiles/scripts/doctor.sh
```

doctor works offline. it reports missing or unfinished profiles, missing logins and `.envrc` files,
unapproved `.envrc` files, client repos that use one of your own emails or
keys, tokens stored in `.envrc`,
and an active `gh` account that isn't the machine's default. it can't see T3's
settings.

then run this inside a GitHub repo. it confirms with GitHub that the SSH key
and the `gh` login belong to the same account:

```sh
git config user.email
python3 -IB ~/.agents/skills/git-host-auth/scripts/scoped_gh.py -- check
```

## updating a machine that is already set up

update with `deploy.sh`, not a plain `git pull`. a pull or a branch switch can
leave the SSH config writable by your group, and then ssh refuses every
connection. if that happens, run `chmod go-w ~/.ssh/config`.

`deploy.sh` never overwrites `~/.gitconfig-local`, `~/.gitconfig.d` or an
`.envrc`. compare them with the templates, add the missing rules, and create
the machine file if it isn't there:

```sh
diff -u ~/dotfiles/utils/gitconfig-local ~/.gitconfig-local
ls ~/.config/dotfiles/git-accounts
```

if an `.envrc` had a plain-text token, retire that token too. `gh` may be using
the same one, on this machine or others. check how it starts:

- **`ghp_` or `github_pat_`**: log in again on every machine that uses it (steps 7 and 8 above), run `scoped_gh.py -- check`, then delete that one token on GitHub.
- **`gho_`**: it belongs to GitHub CLI. revoking that app signs out `gh` on every machine, so revoke first, then log in again everywhere.

## how t3 fits in

T3 picks an account by the repo's **GitHub owner**, not by folder. a repo rule
wins, then an owner rule, then the default account. that covers the PR
controls in the app.

- you can use every PR button in the app. **Push & create PR** opens a normal PR, not a draft. the first time you use one for a new client, check which account it acted as.
- agents may read, watch and create PRs through T3. their other writes go through the [git-host-auth](../agents/skills/git-host-auth/SKILL.md) helper, which follows the folder. this is an instruction to agents, not a technical lock.
- if a chosen login is missing from `gh`, T3 silently uses another account. run doctor after changing logins, and restart T3.
- never set `GH_TOKEN`, `GITHUB_TOKEN`, `GH_ENTERPRISE_TOKEN`, `GITHUB_ENTERPRISE_TOKEN`, `GH_CONFIG_DIR`, `GH_HOST`, `GH_REPO` or `XDG_CONFIG_HOME` for the T3 app itself. they can override its choice.
- T3's GitHub issue tracker ignores the account rules ([#59335](https://github.com/pingdotgg/t3code/issues/59335)).

## when something fails

- **`no gh login for '…'`**: `gh` has no token for that account. log in, then switch back to the default. GitHub commands in that folder fail until then, rather than using another account.
- **you logged in but the shell still fails**: run `direnv reload`.
- **a linked worktree outside the folder**: git keeps the right author and key, but no `.envrc` applies, so plain `gh` uses the default account. use `scoped_gh.py`, or `direnv exec <main checkout> gh ...`.
- **it works locally but not over SSH to a Mac**: the keychain may be locked. run `security unlock-keychain` in that session.
- **`Bad owner or permissions on ~/.ssh/config`**: run `chmod go-w ~/.ssh/config`.
- **`no email was given and auto-detection is disabled`**: the folder has no profile. add one; don't set a global email.
