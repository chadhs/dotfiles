# dotfiles

configs and systems preferences for all the machines i frequent now and in the future.

obviously you **want to read** the best part... [emacs-config.org](editors/emacs-config.org) — and its nvim counterpart: [editors/nvim/README.md](editors/nvim/README.md) with the [emacs parity keymap doc](editors/nvim/EMACS-PARITY.md).

## what's in here

| dir | contents |
| --- | --- |
| `editors/` | emacs config ([emacs-config.org](editors/emacs-config.org)), neovim config ([editors/nvim](editors/nvim/README.md)), `ideavimrc`, `editorconfig`, jetbrains plugins |
| `shells/` | zsh + bash profiles/rc files, `inputrc`, the `digitalnomad` zsh theme |
| `utils/` | `gitconfig`, `tmux.conf`, ghostty + karabiner + espanso + linearmouse config, `ssh_config`, [agent skills](utils/agents/README.md), [T3 Code](utils/t3-code/README.md), [Thunderbird](utils/thunderbird/README.md), misc tool config and scripts (`project-ruby-exec`, `autogit.sh`, ...) |
| `omarchy/` | owned omarchy customizations (hypr keymaps/input, omarchy-shell bar config, moom config, ghostty config, `omarchy-moom` script, plugin patches) — see [omarchy/README.md](omarchy/README.md) |
| `windows/` | native Windows Neovim and Emacs deployment, dependencies, tests, and a read-only agent skill audit. See [windows/README.md](windows/README.md). |
| `scripts/` | `bootstrap-mac.sh`, `doctor.sh`, `weekly-update.sh`, `omarchy-post-update.sh`, `macos-defaults.sh`, `links.conf`, npm/gem package lists (`deploy.sh` lives at the repo root, like the `Brewfile`) |
| [`scripts/agents/`](scripts/agents/) | Agent skill deployment and audit helpers, Omarchy agent usage migration, and shared agent tests. |
| `.github/` | CI checks shell scripts, the link manifest, Thunderbird, and shared editors.  The skills suite runs on Ubuntu, macOS, and Windows. |

## scripts
### setting up native Windows editors

Run `windows/deploy.ps1` in PowerShell 7 to use the shared Neovim and Emacs
configuration without WSL. See [windows/README.md](windows/README.md) for setup,
backup behavior, machine-local overrides, and verified editor tools.

### setting up a new mac
the `bootstrap-mac.sh` script is designed to be run once for initial setup, although it should remain safe to re-run if interrupted.

```sh
git clone https://github.com/chadhs/dotfiles.git ~/dotfiles
cd ~/dotfiles
sh scripts/bootstrap-mac.sh
```

it will:
- wait for Xcode Command Line Tools
- install Homebrew if needed
- install packages from the root `Brewfile` (`brew bundle`)
- apply macOS defaults (`scripts/macos-defaults.sh`)
- run `deploy.sh` for symlinks / shell setup
- optionally switch your login shell to Homebrew zsh

#### macOS external mouse and key repeat setup
- **external mice (`LinearMouse`)**. installed from the `Brewfile` and configured by [`utils/linearmouse/linearmouse.json`](utils/linearmouse/linearmouse.json) (linked to `~/.config/linearmouse/linearmouse.json` via `scripts/links.conf`). the scheme targets `category: "mouse"` only, so built-in and Apple trackpads keep macOS defaults. for external mice, it keeps macOS natural scrolling on, locks scroll distance to 3 lines per click, tunes adaptive pointer tracking (`acceleration: 1.2`, `speed: 0.14`) to match libinput on Omarchy, and enables universal Back/Forward for mouse side buttons.
- **key repeat (`scripts/macos-defaults.sh`)**. sets `InitialKeyRepeat` to `15` (225 ms) and `KeyRepeat` to `2` (30 ms, ~33 chars/sec) alongside `ApplePressAndHoldEnabled = false`. macOS uses 15 ms ticks, so this matches System Settings -> Keyboard at Fast and Short and lands between Windows 11 defaults (500 ms delay, 30 chars/sec) and Omarchy defaults (250 ms delay, 40 chars/sec). for backspace faster than Omarchy, run `defaults write -g KeyRepeat -int 1` (15 ms, ~67 chars/sec) and log out and back in.

### Brewfile location
the `Brewfile` lives at the **repo root** (not under `scripts/`). that matches Homebrew’s usual layout so `cd ~/dotfiles && brew bundle` works without extra flags, while `scripts/weekly-update.sh` still passes `--file` explicitly.

### setting up an omarchy/arch machine
assumes [omarchy](https://omarchy.org) is already installed. the deploy step covers packages the omarchy image doesn't include, links the shared configs, and offers to switch the login shell to zsh.
run it from the desktop session so it can install [Omapop](omarchy/README.md#omapop) for text selections on a fresh setup. the popup skips Fortnite by default.

```sh
git clone https://github.com/chadhs/dotfiles.git ~/dotfiles
cd ~/dotfiles
sh deploy.sh
```

notes on omarchy-managed configs (deliberate split):
- **omarchy owns**: tmux config (XDG), hyprland look'n'feel, `monitors.lua` (machine-generated) — the repo does not manage these on linux. (ghostty is repo-owned on linux too — see the slider caveat in [omarchy/README.md](omarchy/README.md).)
- **the repo owns** (linux-scoped in `scripts/links.conf`): git config + hooks, ssh config, shells (`~/.profile`, zsh chain), nvim, emacs, editorconfig, agent skills, and the owned omarchy customizations in `omarchy/` (hypr `bindings.lua`/`input.lua`/`monitors.lua`/`workspaces.lua` per machine profile, shell bar config, moom, Vicinae). Set `laptop` in `~/.config/dotfiles/profile` on the MacBook; the tower uses the `desktop` default (see [Machine profiles](omarchy/README.md#machine-profiles)). SUPER+SPACE is Vicinae (apps, web-search fallbacks, Search Files); SUPER+ALT+SPACE is the Omarchy menu. AUR apps (`vicinae-bin` and the agent desktop tools) are listed in [`omarchy/aur.packages`](omarchy/aur.packages) and installed by `deploy.sh`; see [omarchy/README.md](omarchy/README.md).
- `~/.bashrc` stays omarchy's on linux; the repo's minimal bashrc is mac-only.
- tmux auto-attach in zsh only fires for SSH sessions now, so desktop terminals aren't swallowed.

the window switcher (switcharoo) and window overview (switchboard) are plugin-manager plugins; switcharoo carries a local patch snapshotted in `omarchy/plugins/patches/` — re-apply it after `omarchy plugin update` — see [omarchy/README.md](omarchy/README.md).

#### git / ssh / gh auth on omarchy

- **git and GitHub accounts** follow the folder a repo sits in, as on the mac. see [git and github accounts](utils/git-accounts/README.md) for the new-machine and new-client checklists. gitconfig and ssh_config are small per-OS forks (`utils/gitconfig_linux`, `utils/ssh_config_linux`) — keep them in sync with the mac files.
- **per-folder gh tokens** flow through direnv: `.envrc` names a login and fetches its token from `gh`. the oh-my-zsh `direnv` plugin (linux zsh branch) loads it per directory. use `direnv exec <repo-root> gh ...` when a token must be guaranteed (see the `git-host-auth` skill).
- **git over SSH** uses per-account keys via `core.sshCommand` in `~/.gitconfig.d/*` — **copy the keys manually** to `~/.ssh/` on a new machine (machine-local, never in the repo).
- **keep SSH agents from changing the selected Git account**: each account file should use `ssh -o IdentitiesOnly=yes -i ~/.ssh/<account-key>` for `core.sshCommand`. The [profile template](utils/gitconfig.d/profile.example) includes this flag. These files are copied only once, so update existing local account files manually while retaining their machine-specific key paths. A setup agent should be scoped to its command, e.g. `ssh-agent bash -c 'ssh-add "$HOME/.ssh/id_ed25519" && exec your-setup-command'`, rather than replacing the current shell’s agent.
- **git over HTTPS** has no credential helper on linux by default; if ever needed, set `helper = !gh auth git-credential` in `~/.gitconfig-local` (it composes with the direnv token flow) — commented recipe in `utils/gitconfig-local`.

### git hooks and ssh on macOS and Omarchy

The global hooks filter attribution in commit messages and delegate to executable hooks installed in Git's hooks directory, including in linked worktrees. A tracked `.husky/` directory no longer opts a project into running code. For a trusted project, review its scripts and install the hooks you want locally. Setting a repository-specific `core.hooksPath` bypasses the global filter.

SSH uses a per-connection socket under `~/.ssh/cm-%C`, except for GitHub and GitLab. Those hosts serve several accounts, so they never share a connection. Local includes take precedence over the defaults. Agent forwarding is off unless you opt in for a specific destination in `~/.ssh/config.d/ssh_config`. For example, replace the name below with a host you trust and that needs your agent for a second hop.

```sshconfig
Host trusted-bastion
  ForwardAgent yes
```

Check the result without connecting with `ssh -G trusted-bastion | grep -E '^(forwardagent|controlpath) '`.

### keeping config changes in sync
1. Preview the local manifest with `sh deploy.sh --dry-run`. It reports planned links, copies, backups and conflicts without pulling, installing, writing files or starting services.
2. Run `sh deploy.sh` to update with a fast-forward pull, check the manifest, install required packages and apply the configuration. A failed pull, required install, backup or link stops deployment. Optional agent CLI and service enablement failures produce warnings.
3. For maintenance from the current checkout, `DOTFILES_LINKS_ONLY=1 sh deploy.sh` skips Git and package managers. It still writes files, installs Oh My Zsh if missing, and manages Omarchy user services.

[`scripts/links.conf`](scripts/links.conf) drives both deployment and `scripts/doctor.sh`. Copy-once files keep their local edits. On Omarchy, real files and directories at `link` or `force` targets move to `<target>.bak-omarchy`, with a numeric suffix if needed. If linking fails, deploy tries to restore that target. Earlier successful changes remain in place. On macOS, move any existing Git hooks directory aside yourself after reviewing it. Deploy refuses to replace it.

### agent coding setup
See the [skill guide](utils/agents/README.md) for examples and what each skill can change.  For a read-only audit, run `sh scripts/doctor.sh --skills` on macOS or Linux and [`.\windows\doctor.ps1 -Skills`](windows/README.md#agent-skill-audit) in PowerShell 7 on Windows 11.

shared skills live in `utils/agents/skills/`. after `deploy.sh`, Codex, Cursor, OpenCode, and Copilot discover them in `~/.agents/skills`. Claude uses `~/.claude/skills`, and T3's Antigravity provider uses `~/.gemini/config/skills`. see [utils/agents/README.md](utils/agents/README.md).

Machine-only skills go in `~/.agents/skills-local/`.  A local skill with the same name as a shared skill wins on that machine.  Say `setup skills` or run the [standalone skill manager](utils/agents/README.md#install-or-repair-skills-only) to repair links without pulling updates or running the full dotfiles installer.  Use `show skills` to inspect the inventory and preferences.

on Omarchy, `deploy.sh` installs the T3 Code AppImage and uses mise for Claude Code, Codex, and OpenCode when available. the macOS setup uses Homebrew and does not require mise. T3 Code supplies its own Antigravity ACP runtime on either platform. see [utils/t3-code/README.md](utils/t3-code/README.md).

### keeping your mac packages up to date
`scripts/weekly-update.sh` is the single full maintenance entry point: brew upgrade, Brewfile reconcile, Mac App Store apps, and global npm/gem packages.

`sh scripts/weekly-update.sh` (safe to run from any cwd)

for ad-hoc brew/cask/mas updates from a shell, use the aliases: `brewup`, `caskup`, `masup` (npm/gem globals are handled by weekly-update)

### checking machine health
`sh scripts/doctor.sh` verifies this machine still matches what `deploy.sh` sets up: symlinks intact and pointing at the repo, copy-once baseline files present (warns on drift from the repo version), git identity configured, [git and GitHub accounts](utils/git-accounts/README.md) set up per folder, toolchain present, Brewfile packages installed, and agent skills linked. FAILs mean broken setup (usually re-run `deploy.sh`); WARNs are informational. safe to run anytime, from any cwd.

the same lint/syntax checks (shellcheck, `links.conf` validation) also run remotely on every push/PR via [`.github/workflows/ci.yml`](.github/workflows/ci.yml).

### after omarchy / plugin updates
`sh scripts/omarchy-post-update.sh` runs after any `omarchy update` or `omarchy plugin update`: it re-applies the local switcharoo patch if the plugin update wiped it (restarting omarchy-shell), verifies the switcher chords/shortcuts and switchboard service are live, checks `hyprctl configerrors`, flags `shell.json`/`hyprland.lua` drift against omarchy's current templates, and finishes with a doctor pass. exits non-zero on FAILs; safe to re-run. see [omarchy/plugins/patches/README.md](omarchy/plugins/patches/README.md) for the patch itself.

### manual steps after bootstrap
things that can't be automated from the shell, in rough order. set up [git and GitHub accounts](utils/git-accounts/README.md#new-machine) once your SSH keys are available:

1. **1Password SSH agent** — System Settings → 1Password → enable SSH agent (then set `IdentityAgent` in `~/.ssh/config.d/ssh_config`). never set `IdentityFile` there for `Host *`, GitHub or GitLab: ssh would try that key after the folder's own. the folder rules still need each key file in `~/.ssh`.
2. **sign into 1Password, iCloud, and the App Store** — `mas` and `scripts/weekly-update.sh` need a signed-in App Store.
3. **Karabiner-Elements permissions** — grant the system extension and Input Monitoring when macOS prompts (System Settings → Privacy & Security).
4. **espanso** — grant Accessibility permission, then enable it as a login item.
5. **LinearMouse** — grant Accessibility permission (System Settings → Privacy & Security → Accessibility) and enable Start at login under General.
6. **Emacs.app first launch** — if Gatekeeper complains, right-click → Open (cask builds are signed but not always notarized).
7. **PopClip / Moom / other cask apps** — grant Accessibility permissions as prompted on first launch.

`sh scripts/doctor.sh` after finishing to confirm everything landed.

### GUI neovim (neovide)
MacVim is no longer installed. for occasional GUI/Finder opens, use **Neovide** (installed via the Brewfile); it shares this repo's `init.lua`, so colors and plugins match terminal nvim.

- Finder → right click file → **Open With** → **Neovide**
- (optional) set as default for a file type via **Get Info** → Open with → Change All

## more info

this repo also contains other utility scripts, editor settings, etc...  feel free to use anything you find useful. ^_^

### lang version philosophy

where possible run the latest stable version via homebrew as a base version.  if you need a specific version for development use a version manager or docker.

#### current exceptions

- node@24
- corretto21 (amazon jdk)
- postgresql@17 (lives commented-out in the [Brewfile](Brewfile); uncomment it on a machine when you actually need it)

(node@24 and corretto21 are pinned in the [Brewfile](Brewfile); keep this list in sync with it.)

### fun options

create a `~/.box-name` to override the host name that is used for display purposes in zsh
