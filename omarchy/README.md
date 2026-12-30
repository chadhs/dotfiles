# omarchy — owned omarchy customizations

Personal customizations for [Omarchy](https://omarchy.org) on Arch and
Hyprland, verified against Omarchy 4.5 on 2026-11-07. Prefer stock
implementations while preserving Mac shortcuts and Moom behavior.

Run repository scripts from `~/dotfiles`. `deploy.sh` uses the Linux entries
in `scripts/links.conf`; that manifest is the source of truth for deployed
paths. Monitor ports, workspace blocks, ICC paths, and some launcher settings
are specific to this machine and need review on another computer.

## What's here

| path | deploys to | notes |
| --- | --- | --- |
| `hypr/bindings.lua` | `~/.config/hypr/bindings.lua` | mac-style text nav, Moom chords, switcher wiring, Vicinae on SUPER+SPACE |
| `hypr/input.lua` | `~/.config/hypr/input.lua` | no tap-to-click, natural scroll, per-device list |
| `hypr/looknfeel.lua` | `~/.config/hypr/looknfeel.lua` | rounding, borders, float-on-top rules and the [Espanso sync window](#espanso-and-the-desktop-kvm) |
| `hypr/monitors.lua` | `~/.config/hypr/monitors.lua` | 1.6 scale (omarchy default is `"auto"`) plus per-output `icc =` paths. Profiles: [docs/display-profiles.md](docs/display-profiles.md) |
| `hypr/workspaces.lua` | `~/.config/hypr/workspaces.lua` | five persistent workspaces per display using 4.5 monitor blocks |
| `hypr/laptop/*.lua` | `~/.config/hypr/{bindings,input,monitors,workspaces}.lua` | laptop profile (MacBook) versions of the four files above; see "Machine profiles" |
| `voxtype/config.toml` | `~/.config/voxtype/config.toml` (`linux-desktop`) | Voxtype Vulkan + Parakeet Ultra config, VAD/LARD cleanup, and custom word replacements. Setup: [docs/VOICE-SETUP.md](docs/VOICE-SETUP.md) |
| `shell.json` | `~/.config/omarchy/shell.json` (copy-once) | Starting layout with an opaque bar, [Omapop](#omapop), Switchboard and Switcharoo. Each machine keeps its own settings. |
| `moom.conf` | `~/.config/omarchy/moom.conf` | `MOOM_MODE=planA` |
| `extensions/omarchy-menu.jsonc` | `~/.config/omarchy/extensions/omarchy-menu.jsonc` | Omarchy menu extensions (`Appearance -> Custom Background`, `Install -> Style -> Custom Background`) |
| `ghostty/config` | `~/.config/ghostty/config` | linux terminal config (fork of omarchy's, with local font-size/padding tweaks; mac ghostty stays `utils/ghostty/config`) |
| `env/90-shell.conf` | `~/.config/environment.d/90-dotfiles-shell.conf` | session `SHELL` mirror (ghostty launches `$SHELL`; guards against systemd user-manager staleness after chsh) |
| `bin/` | `~/.local/bin/` | `omarchy-moom`, `omarchy-quit-app`, `omarchy-quit-all-apps`, `omarchy-agent-tools-update`, `omarchy-window-raise-front`, `focus-new-windows`, `espanso-eac-guard`, `trackpad-check`, `omarchy-scheduled-theme`, `omarchy-theme-toggle`, `omarchy-custom-bg` |
| `bin/folio` | `~/.local/bin/folio` | Files and Super+Shift+F open `~/Downloads` when it exists. Explicit paths and commands pass through to `/usr/bin/folio` unchanged. |
| [bin/omarchy-agent-crash](bin/omarchy-agent-crash) | `~/.local/bin/omarchy-agent-crash` | [Diagnose crashes in T3 Code](#diagnose-crashes-in-t3-code) |
| [crash-t3/omarchy-agent](crash-t3/omarchy-agent) | `~/.config/omarchy/crash-t3/omarchy-agent` | Private helper that captures Omarchy's crash prompt. Keep it off the global `PATH`. |
| `systemd/user/` | `~/.config/systemd/user/` | `deploy.sh` enables `focus-new-windows.service`, `espanso.service` and `espanso-eac-guard.service`. The desktop also gets `espanso-keyboard.service` and `openrgb-profile.service`. The scheduled theme timer is opt-in. |
| `openrgb/profiles/default.json` | `~/.config/OpenRGB/profiles/default.json` (copy-once, `linux-desktop`) | omtower static `#0000FF` lighting profile for ASUS Aura hub and `ENE DRAM` |
| `coolercontrol/` | `/etc/coolercontrol/` and `/etc/modules-load.d/nct6775.conf` (manual root restore, `linux-desktop`) | omtower CoolerControl profiles, Modes, UI labels, and `nct6775` module config (no secrets) |
| `espanso/default.yml` | `~/.config/espanso/config/default.yml` | Wayland/Hyprland keyboard layout override (`us`); matches come from `utils/espanso/{common,private}.yml` |
| `vicinae/` | `~/.config/vicinae/settings.json`, copy-once `~/.local/share/vicinae/shortcuts/shortcuts.json` | launcher config + `{query}` web-search shortcuts (see below) |
| `aur.packages` | — | Extra packages for `deploy.sh` and `doctor.sh`, including Vicinae, Espanso and optional agent packages. See [T3 Code OpenRouter setup](../utils/t3-code/README.md). |
| `applications/nixfred.blip.desktop` | `~/.local/share/applications/nixfred.blip.desktop` | Blip Messages launcher for Omarchy and Vicinae; requires the Blip plugin |
| `applications/iCloud *.desktop`, `applications/icons/` | `~/.local/share/applications/`, `~/.local/share/icons/hicolor/256x256/apps/` | iCloud web app launchers and icons (see below) |
| `plugins/patches/` | — | local patches for plugin-manager-managed plugins (see below) |
| [themed/t3code-composer.patch](themed/t3code-composer.patch) | manual | [temporary fix for the first T3 Code prompt](#temporary-t3-code-composer-fix) |
| `plugins/animated-lock/render-matrix.py` | — | renders the quarter-speed Matrix lock screen video |
| `docs/moom-omarchy-plan.md` | — | design doc for `omarchy-moom` + the Moom chords in `bindings.lua` |
| `docs/display-profiles.md` | — | DisplayCAL / SpyderX ICC workflow and how Hyprland loads them |
| `bin/voxtype-wow-chat` | `~/.local/bin/voxtype-wow-chat` (`linux-desktop`) | Turns a spoken channel ("raid chat, ...") into a WoW chat command and shows it in a popup |
| `docs/VOICE-SETUP.md` | — | Systemwide Voxtype dictation (Vulkan GPU, Parakeet Ultra, `F9` toggle, WoW clipboard + dual-mic Discord setup) |
| `docs/backlog.md` | — | future Omarchy system improvements to revisit later |

## Omarchy 4.5 baseline

See [docs/omarchy-4.5-review.md](docs/omarchy-4.5-review.md) for the verified
stock replacements, retained behaviors, and rollback/acceptance checks.

The clock intentionally uses `ddd d MMM h:mm AP`: weekday, date, month,
and 12-hour time. Keep this live preference, not the older repo formatting
or the packaged weekday/24-hour default. The bar uses `background: "opaque"`.

`hypr/workspaces.lua` keeps the first five workspaces on each display
persistent using Omarchy's assigned blocks: DP-2 uses 1–5; DP-3 uses 11–15,
shown as 1–5 on that bar. If ports or monitor-block assignments change,
review this file against `~/.local/state/omarchy/monitors/workspaces`.
Deployment restores its loader via `scripts/ensure-omarchy-workspaces.py`.

Use `o.rebind` for replacement keybindings, `o.bind` for additions, and
`hl.unbind` for standalone disabling or relocation. The cleanup preserved
all 309 live bindings; retain dictation's separate press/release handlers.

T3 Code uses Omarchy's official self-updating AppImage. Fresh full deployments
install Nightly through `omarchy install ai t3-code nightly --no-launch`;
existing installs retain their selected channel. T3 is not in the AUR list.

Evolve Companion and its OBS launcher have been removed. Project Arise and
its OBS-enabled launcher remain machine-local and unchanged. The WC3-specific
Battle.net wrapper and launcher are also removed; use standard Battle.net,
which retains OBS capture. The separate CertFix Proton runner remains on disk.
See [OBS setup](docs/OBS-SETUP.md) for the current launch paths.

## Maintenance and backups

`aiup` (`omarchy-agent-tools-update`) updates installed Claude, Codex, OpenCode,
Cursor, Antigravity CLI and Pi packages. Use `aiup --dry-run` to preview them.
It checks a temporary copy of the package databases and stops if an update
needs another package. T3 Code updates itself. Use `omarchy update` separately
for a full system update.

From the repository root:

```sh
sh scripts/doctor.sh
sh scripts/omarchy-post-update.sh
```

Both commands are read-only. The post-update audit checks plugin patches,
live bindings, shell configuration, and doctor results. If Switcharoo patches
are missing, `sh scripts/omarchy-repair-switcharoo.sh` is a separate repair:
it refuses a dirty plugin clone, checks/applies the patch, and restarts the
shell. Review unfamiliar plugin changes before attempting repair.

Local rollback copies live in `~/.local/state/omarchy/backups/`, outside Git.
Backup/recovery filename patterns are ignored. Commit configuration and
maintenance instructions, not copied app data, usage records, or backups.

Preview link changes with `sh deploy.sh --dry-run`. Review live edits before
relinking. Deploy moves real files at managed `link` and `force` targets to
adjacent `.bak-omarchy` backups and stops if the backup fails.
`DOTFILES_LINKS_ONLY=1 sh deploy.sh` skips package managers and pulling, but
still writes files and manages user services.

`shell.json` is a copy-once template, not a link. Omarchy writes a new file
whenever bar or plugin settings change (`omarchy bar` commands,
`omarchy plugin enable`/`disable`, dragging or double-clicking the bar), which
breaks a symlink. Some of its settings also differ by machine: the lock clone,
which plugins are installed, the bar background. Deploy copies the template
only where no `shell.json` exists, and from then on each machine's live file
wins. Make a change on each machine that should have it, and update the repo
template only when new machines should start with it. Doctor reports drift as
INFO.

## Omapop

On a new Omarchy desktop or laptop, run `sh deploy.sh` from the desktop session.
Full deployment installs and enables [Omapop](https://github.com/jondkinney/omapop)
when the shell configuration matches the stock Omarchy file or this repo's
template exactly. It skips customized layouts and existing Omapop installs,
including disabled ones. Links-only mode skips the download.

Select text to open the action bar. In terminals, hold Shift while selecting.
The default `Fortnite*` exclusion hides the popup in windows whose class starts
with `Fortnite`. Omapop continues to run in the background.

To finish an interrupted install or opt in on a customized machine, run
the following from the desktop session. If you already have exclusions, add
`Fortnite*` in Omapop's settings instead of replacing the list with the last command.

```sh
id=io.github.jondkinney.omapop
test -d "$HOME/.config/omarchy/plugins/$id" || omarchy plugin add https://github.com/jondkinney/omapop.git
omarchy plugin enable "$id"
omarchy bar set "$id" excludedApps 'Fortnite*'
```

## Diagnose crashes in T3 Code

Click **Diagnose with AI** on a **Process crashed** notification to start a
new **Work** thread with Antigravity's **Gemini 4 Neon** (`gemini-4-neon`).
Each click submits Omarchy's crash details and diagnosis instructions. To
try a previous crash, press **Super+Shift+Alt+Comma** to replay the six most
recent notifications, then click the crash card.

On a new machine, run `sh deploy.sh`, open T3 Code, add `~/Work` as a project
and sign in to Antigravity. Keep crash capture enabled and an agent selected
in Omarchy. The watcher skips crashes when `omarchy default agent` is empty.
Other Omarchy actions keep using that default.

The notification runs through a Bash login shell. Check which launcher it
finds without starting a diagnosis. The path should end in
`dotfiles/omarchy/bin/omarchy-agent-crash`.

```sh
env PATH=/usr/bin:/bin bash -lc 'readlink -f "$(command -v omarchy-agent-crash)"'
```

If it finds `/usr/bin/omarchy-agent-crash`, add these lines at the end of
`~/.bash_profile` and repeat the check. This selects only the crash launcher.

```bash
if [[ -x "$HOME/.local/bin/omarchy-agent-crash" ]]; then
  hash -p "$HOME/.local/bin/omarchy-agent-crash" omarchy-agent-crash
fi
```

The launcher temporarily puts the private helper first on `PATH` while
`/usr/bin/omarchy-agent-crash` builds the prompt. If an Omarchy update breaks
the handoff, check that the packaged script still calls
`omarchy-agent --pick --prompt`. To use the default agent for a single
diagnosis, run `/usr/bin/omarchy-agent-crash <pid>` with a PID from
`coredumpctl list`.

## Temporary T3 Code composer fix

With Omarchy 4.6.1-1 and T3 Code 0.1.15, the Omarchy theme shows a lighter
band under the first letters of a new thread's prompt. T3 moves its glass
layer inside the focus border when it shows the checkout row. The patch
hides that layer only while the row is visible.

**Test the stock theme after an Omarchy or T3 update.** The local template
replaces the entire packaged file. `sh scripts/omarchy-post-update.sh` warns
when the two files differ by more than the saved patch. To test without the
override, move it to the backup directory and refresh the theme.

```sh
themed="$HOME/.config/omarchy/themed"
backup="$HOME/.local/state/omarchy/backups"
mkdir -p "$backup" &&
  mv "$themed/t3code.css.tpl" "$backup/t3code.css.tpl.$(date +%s)" &&
  omarchy theme refresh
```

In T3, select **Omarchy** and focus a new thread in a Git project with
**Current checkout** visible. Type two lines and check for an even fill
and a clear focus border. Check a follow-up prompt too. If both look right,
leave the override out and revert the dotfiles commit that added this patch,
its documentation and the audit check. Deployment never reinstalls it.

If the band remains, run the following from the repo root to patch a user
copy of the current template. If the patch no longer applies, review the
new template before restoring any CSS.

```sh
stock="${OMARCHY_PATH:-/usr/share/omarchy}/default/themed"
themed="$HOME/.config/omarchy/themed"
fix="$PWD/omarchy/themed/t3code-composer.patch"
test ! -e "$themed/t3code.css.tpl" &&
  git -C "$stock" apply --check "$fix" &&
  mkdir -p "$themed" &&
  cp "$stock/t3code.css.tpl" "$themed/" &&
  git -C "$themed" apply "$fix" &&
  omarchy theme refresh
```

## Matrix screensaver lock

**Super+Alt+Ctrl+L** locks the session and plays the Matrix animation on both
monitors. Keyboard or mouse activity brings up the normal unlock prompt, and
pressing `Escape` on an empty password field (first press clears any typed
text) or leaving the prompt idle for 10 seconds returns to the Matrix
animation. **Super+Ctrl+L** opens Omarchy's regular lock screen.

The [animated lock patch](plugins/patches/animated-lock.patch) targets
Omarchy 4.6.0-1. It adds the animation to a local clone of `omarchy.lock`
with Omarchy's existing Wayland lock and authentication.

### Set up on an unlocked session

1. From the repo root, set the local plugin path and clone the stock lock
   plugin if needed.

   ```sh
   plugin_id="${USER}.lock"
   plugin="$HOME/.config/omarchy/plugins/$plugin_id"
   test -d "$plugin" || omarchy plugin clone omarchy.lock
   ```

2. Disable the clone while patching it.

   ```sh
   omarchy plugin disable "$plugin_id"
   ```

   Apply the patch to a stock clone. If your clone already has
   `AnimatedLockService.qml` and `ScreensaverView.qml`, proceed to the video.

   ```sh
   patch="$PWD/omarchy/plugins/patches/animated-lock.patch"
   git -C "$plugin" apply --check "$patch" &&
     git -C "$plugin" apply "$patch"
   ```

3. Render the loop. The renderer needs `ttfx`, FFmpeg, fontconfig, Python
   with Pillow, and the JetBrains Mono Nerd Font and Noto CJK fonts. It
   captures the effect at 120 fps through its final logo reveal using your
   Omarchy screensaver branding, then plays all the frames at 30 fps for
   quarter speed. The resulting loop is about 1 minute 44 seconds.

   ```sh
   python3 omarchy/plugins/animated-lock/render-matrix.py --output "$plugin/screensaver.mp4"
   ```

   To restore the exact clip, copy
   `~/.local/state/omarchy/backups/animated-lock/matrix-quarter-speed.mp4`
   to `"$plugin/screensaver.mp4"`. Keep that backup outside Git.

4. Validate and enable the clone while unlocked.

   ```sh
   omarchy plugin validate "$plugin" &&
     omarchy shell shell rescanPlugins &&
     omarchy plugin enable "$plugin_id"
   omarchy shell lock status
   ```

   The status should report `"screensaver": false` and `"passwordPam": true`
   before you try each shortcut. If the status still reflects the old lock
   service, run `omarchy restart shell` while unlocked and check it again.

### Redeploy, update, or roll back

- Deploy leaves an existing `shell.json` alone, so the clone stays enabled.
  The repo template keeps the stock lock, because enabling a clone disables
  `omarchy.lock` and a machine without the clone folder would have no lock
  screen. On a new machine, set up the clone with the steps above. The plugin
  folder and video live under `~/.config/omarchy/plugins/`, outside Git.
- After an Omarchy update, review the new stock lock service before reusing
  the patch. While unlocked, disable the old clone and move it out of the
  plugins directory before creating a fresh clone. Apply the patch only after
  `git apply --check` passes, then verify the animated shortcut, password
  unlock, and regular lock.
- To roll back, run `omarchy plugin disable "${USER}.lock"` while unlocked.
  That restores the built-in lock, which the animated shortcut also falls
  back to.

## Scheduled Solarized themes

Solarized Dark is the current choice on this machine. Automatic switching is disabled; use the manual
Vicinae toggle below when you want Light. Omarchy saves the selected theme
across logins.

When explicitly enabled, `omarchy-scheduled-theme.timer` selects Solarized
Light at 10am and Solarized Dark at 7pm using the system timezone, including
daylight saving changes. Each scheduled run selects that theme's Ripples
background. An already-active theme is not reloaded; if only the background
differs, only the background is changed. Manual theme and background choices
stay until the next scheduled run.

The timer starts with the graphical session, or when enabled with `--now`, and
checks the appearance after five seconds. Persistent calendar triggers catch
up after a missed switch at login or resume, choosing the theme for the current
time. They do not wake the computer. There is no periodic enforcement between
these runs.

Install `solarized-light` and `solarized-dark` separately through Omarchy. Each
must include `backgrounds/1-ripples.png`. The script checks the selected theme
and image before making changes and logs an error if either is missing. Theme
assets, current-theme state, and systemd timer timestamps remain outside this
repo. The desktop session supplies Omarchy's PATH and graphical environment.

The scheduled-theme script and both units remain installed so the schedule can
be enabled again. `deploy.sh` links them and reloads systemd on Arch, but leaves
the timer's enabled state alone. Redeploying the dotfiles does not re-enable
a disabled schedule. The oneshot service is static and is activated only by
the timer or an explicit manual start.

```sh
# Inspect the next scheduled switch and recent results.
systemctl --user list-timers --all omarchy-scheduled-theme.timer
journalctl --user -u omarchy-scheduled-theme.service -n 30 --no-pager

# Apply the current time's theme and Ripples now, during a desktop session.
systemctl --user start omarchy-scheduled-theme.service

# Stop scheduled changes and prevent activation at the next login.
systemctl --user disable --now omarchy-scheduled-theme.timer

# Re-enable the schedule; apply the current time's theme after five seconds.
systemctl --user enable --now \
  "$HOME/dotfiles/omarchy/systemd/user/omarchy-scheduled-theme.timer"
```

The full unit path lets systemd recreate its link if disabling the timer
removed it.

## Manual light/dark toggle

Run `omarchy-theme-toggle` from a terminal or SUPER+SPACE → "Toggle Light/Dark Theme"
in Vicinae. Light switches to Dark and vice versa. Other themes switch to
Solarized Dark first. Like the scheduled script it applies the theme's Ripples
background, checks assets before touching anything, and the
result persists across logins until you change it again. If you explicitly
enable the optional schedule, the next scheduled run overrides manual choices.

One repo file (`omarchy/bin/omarchy-theme-toggle`) is linked twice by
`links.conf`: to `~/.local/bin/` for terminal use and into
`~/.local/share/vicinae/scripts/` so Vicinae indexes it as a script command.
The `@vicinae.*` directives are comments, so the same file serves both entry
points; `vicinae script check` validates them. After changing the directives,
reload with the "Reload Script Directories" command in Vicinae. Vicinae's
silent mode needs layer-shell, which the launcher already uses.

```sh
# Validate the Vicinae directives after editing.
vicinae script check omarchy/bin/omarchy-theme-toggle
```

## Custom backgrounds

Store theme-independent wallpapers in `~/Pictures/wallpapers` (override with
`OMARCHY_CUSTOM_WALLPAPERS_DIR`). Run `omarchy-custom-bg` from a terminal,
SUPER+SPACE → "Custom Background" in Vicinae, or SUPER+ALT+SPACE → Appearance →
Custom Background to pick any image or video using Omarchy's native image
picker and apply it with `omarchy theme bg set`. Run `omarchy-custom-bg open`
or Install → Style → Custom Background to open the folder in Folio. Theme
changes continue to apply the new theme's background as usual.

Like `omarchy-theme-toggle`, `omarchy/bin/omarchy-custom-bg` is linked to both
`~/.local/bin/` and `~/.local/share/vicinae/scripts/` by `links.conf`.

```sh
# Validate the Vicinae directives after editing.
vicinae script check omarchy/bin/omarchy-custom-bg
```

## Thunderbird

`deploy.sh` installs Thunderbird from the Arch repository. The mail
block in `hypr/bindings.lua` adds Super+E for archive and Ctrl+Super+M for the
folder picker, scoped to Thunderbird and [Sealwax](#sealwax). In Thunderbird,
these require tbkeys-lite and Quick
Folder Move with the settings documented in
[utils/thunderbird](../utils/thunderbird/README.md).
Thunderbird is in the multi-tab Super+W set, which forwards Ctrl+W and follows
Thunderbird's native tab and last-tab behavior.

That directory owns the adaptive Solarized theme manifest, its packaging
script, the UI refinement stylesheet and installer, and the portable preference
reference. Follow its one-time setup
steps for the theme, extensions, iCloud folder discovery, and validation.
Mail profiles and credentials remain machine-local; deployment does not
rewrite them.

## Sealwax

[Sealwax](https://github.com/PixDevsApps/sealwax) is installed by hand from the
developer's Arch package. It updates from its own menu (**Check for Updates…**),
not through `omarchy update`.

`sealwax/keys.toml` adds keys beside the defaults: Backspace deletes, and two
chords receive Super+E and Ctrl+Super+M from `hypr/bindings.lua`. Restart
Sealwax after editing it. Accounts and preferences stay machine-local.

## focus on open: `focus-new-windows` + float-on-top rules

The problem: launching an app while a floating window has focus meant the
new app could lose keyboard focus or remain hidden below a large floater.
The 4.5 trial reproduced the visibility problem on a mixed-layout workspace,
though focus succeeded in that trial. Native floating workspaces passed;
that does not replace these helpers for mixed floating/tiled use.

The fix is three repo-owned pieces:

1. **`focus-new-windows`** (`omarchy/bin/`, run by
   `omarchy/systemd/user/focus-new-windows.service`): listens on Hyprland's
   event socket for `openwindow` events and re-focuses the new window
   ~0.15s after it maps to work around the previously observed focus bounce.
   Skips pinned overlays and windows opening on non-active workspaces.
   Gotchas baked in (cost real debugging time): event addresses have no
   `0x` prefix, the socket lives in `$XDG_RUNTIME_DIR/hypr/`, socat needs
   `-U` (socket→stdout) not `-u` when stdin is null, and window focus goes
   through `hyprctl eval 'hl.dsp.focus({ window = "0x..." })'` — the classic
   `hyprctl dispatch focuswindow address:` does not parse in 0.56's Lua
   dispatcher. Debug trail: `$XDG_RUNTIME_DIR/focus-new-windows.log`.
2. **Raise-front on open** (also `focus-new-windows`, added after the
   switcharoo migration exposed the gap): focus alone cannot lift a tiled
   window above the floating layer, so after refocusing, the window goes
   through `omarchy-window-raise-front` — raised, and floated in place
   (tiled geometry preserved) only when a floater actually covers it.
   Eligible newly launched apps are raised this way. Trade-off: such
   windows stay floating until re-tiled (SUPER+ALT+T).
3. **Float-on-top window rules** (`omarchy/hypr/looknfeel.lua`): no setting
   can raise a tiled window above floating windows, so apps that must be
   *seen* when a full-screen floater is up are floated via `o.window(...)`
   rules (ChatGPT today; add more with the class from `hyprctl activewindow`).

`hyprland.lua` used to be vendored to carry those rules, which was fragile —
it is omarchy's config *entrypoint* template, so an upstream change to its
require list would silently never load. The rules now live in
`looknfeel.lua` (safe to own: stock is comments/examples, real defaults load
from `default/hypr/` regardless). The entrypoint remains machine-local: it
loads our workspace and DisplayCAL modules and contains game-specific
fullscreen rules. Do not reset it to stock without preserving those additions. Deployment restores the
workspace loader without replacing the entrypoint. The focus unit is enabled
by `deploy.sh` (`systemctl --user enable --now`); an `autostart.lua` hook was rejected
deliberately — that file stays stock omarchy.

## AI usage: stock Omarchy 4.5 collectors

Omarchy now owns Cursor, OpenCode (including Go), and Codex collection. The
old custom collectors, record writers, Codex limits patch, and eight systemd
units were retired after verifying the packaged replacements on 2026-11-07.
No dotfiles service writes to the agents panel's records anymore.

The stock OpenCode record is `opencode.json`, replacing `opencode-go.json`.
It reads both OpenCode database formats and counts typed prompts instead of
assistant steps, so the prompt total differs from the old collector. Token
coverage and all three Go limit windows were verified. Codex returned fresh
weekly limits and reset times without the patch. Cursor remains disabled;
its stock record correctly reports paused limits rather than contacting the
provider. Claude is enabled.

Use `omarchy agent usage-update codex opencode` for an explicit refresh.
The panel manages ordinary refreshes. Do not reinstall the retired timers or
path watchers. `scripts/agents/omarchy-retire-usage.sh` removes only known dotfiles
links and units on older installations; deploy invokes it after confirming
that the packaged collectors exist. Old Go records move outside the panel's
watch directory into the local backup directory.

## Showing and hiding agents in the panel

The `omarchy.agents` panel takes per-agent `providers` settings under its bar
entry. `enabled` defaults to true for every agent that has a record, and a
disabled agent drops its tab and pauses its limit fetching:

```sh
omarchy bar set omarchy.agents providers '{"claude": {"enabled": false}, "cursor": {"enabled": false}}' --json
```

Bring an agent back by changing its `enabled` field to true while preserving
the other provider entries. The shell hot-reloads the result.

These settings live in each machine's own `~/.config/omarchy/shell.json`,
so change them on every machine that should match. The repo's `shell.json`
is only the template for new machines.

`omarchy bar set` treats a dotted key literally, so pass the complete
`providers` object when changing visibility. In the template, Claude is
enabled and Cursor is disabled. Direct collector checks may still produce
paused records; panel visibility and collection preferences are controlled by
these settings.

## Color profiles

Each monitor gets an ICC from DisplayCAL (SpyderX). Hyprland loads it with
`icc =` on the `hl.monitor` blocks in `hypr/monitors.lua`. The `.icc` files
live under `~/.local/share/DisplayCAL/storage/`, not in this repo.

How to measure a new pair, what to do when DisplayCAL hangs after the
patches, and how to `profcheck` the result: [docs/display-profiles.md](docs/display-profiles.md).

## Vicinae (SUPER+SPACE)

Omarchy's native menu searches apps and nested commands. It does not do
home-directory file search or `{query}` web searches, so SUPER+SPACE opens
[Vicinae](https://docs.vicinae.com/) instead. SUPER+ALT+SPACE is the full
Omarchy menu (including Appearance and Trigger), replacing 4.5's Apps-grid shortcut. SUPER+ESCAPE, the bar menu button,
and the clipboard overlays stay stock.

Search for **Quit All Apps** in Vicinae or run `omarchy-quit-all-apps`.
The confirmation menu defaults to **Cancel**. Choose **Quit All Apps** to
ask windows on every workspace to close and return to workspace 1 on the
focused monitor. Apps can still prompt to save or keep running in the tray.

`vicinae-bin` is in [`aur.packages`](aur.packages). `sh deploy.sh` installs
it with the other AUR apps (yay will prompt for sudo), links the settings,
copies the shortcuts baseline if missing, then enables the packaged
`vicinae.service` (the package owns that unit; we do not vendor a copy).
Doctor FAILs if the package or unit is missing.

`vicinae-bin` is x86_64-only, so `aur.packages` marks it `x86_64` and
deploy and doctor skip it on the aarch64 MacBook, which runs a user-local
Vicinae build instead. `cursor-bin` is marked the same way. Entries with no
architecture install everywhere.

Web search is five `{query}` shortcuts in `vicinae/shortcuts.json` (Google,
DuckDuckGo, Wikipedia, YouTube, GitHub). They are fallbacks: type anything
that is not an app, highlight Search Google, Enter. Files stay out of the
root box; use the Search Files command (also a fallback).

`app` must be `"default"` (Vicinae's sentinel for the xdg default browser).
An empty string looks up an app id that does not exist and toasts
`No app with id`. Do not pin `chromium` here; the next machine may use
Firefox.

`shortcuts.json` is copy-once because Vicinae writes visit counts there.
Doctor reports that drift as INFO. `deploy.sh` still seeds any repo ids
the live file is missing, so an empty file Vicinae created before the
first deploy does not strand the fallbacks. To reset the engines, delete
the live file and re-run deploy.

**Settings GUI caveat:** Vicinae writes `~/.config/vicinae/settings.json`
and can replace the symlink with a regular file — same class of problem as
the ghostty text-size slider. Doctor flags it (FAIL: not a symlink). First preserve the live settings in
the repo, then restore the link; blind redeployment would lose live edits. Prefer editing
`omarchy/vicinae/settings.json` in the repo.

## iCloud web apps

Press **Super + Space** and type `iCloud` in Vicinae to find Calendar, Drive,
Mail, Notes, Photos, and Reminders. Use `iCloud <App>` for launcher names so
they appear in the same search. Each opens in its own Omarchy web app window.
Sign in to your Apple Account in the browser when prompted.

On Linux, `deploy.sh` copies missing launchers and their bundled icons using
`scripts/links.conf`. Omarchy manages the local copies after deployment.

## Machine-local configuration

- `~/.config/hypr/autostart.lua`, `xdph.conf`, `hyprsunset.conf` — stock
  omarchy; let `omarchy` manage them.
- `~/.config/hypr/displaycal.lua` — local window rules so DisplayCAL prompts
  stay off the measurement patch. Required from `hyprland.lua`. See
  [docs/display-profiles.md](docs/display-profiles.md).
- `monitors.lua` and `looknfeel.lua` are repo-owned exceptions: `monitors.lua` for the 1.6 scale (a rebuild silently reset it to
  `"auto"`; now versioned per machine profile, see below), `looknfeel.lua`
  as the safe home for the float-on-top rules.

## Machine profiles

Two machines deploy from this repo: the tower (`desktop`) and a MacBook Pro
M1 Pro (`laptop`). `bindings.lua`, `input.lua`, `monitors.lua`, and
`workspaces.lua` differ between them, so `scripts/links.conf` scopes them as
`linux-desktop` or `linux-laptop`. Everything else is shared.

| profile | Hyprland files | displays | notes |
| --- | --- | --- | --- |
| `desktop` | `hypr/*.lua` | DP-2/DP-3, 1.6 scale, DisplayCAL ICC; workspaces 1-5 and 11-15 | Switchboard overview; WoW, mail, 1Password, voxtype bindings |
| `laptop` | `hypr/laptop/*.lua` | eDP-1, `auto` scale (2); 1-5 on eDP-1, external blocks assigned on hotplug | Spaceview overview (Switchboard is unavailable on ARM); Caps Lock -> Escape; `apple-spi-trackpad` |

The profile resolves from `$DOTFILES_PROFILE`, then the first word of
`~/.config/dotfiles/profile` (machine-local, not committed), then detection,
then `desktop`. Detection picks `laptop` when `/sys/class/power_supply` has a
system battery: type `Battery` and not scope `Device`, since wireless mice and
keyboards report their own batteries (the tower has one). Battery names vary
by driver, so the name isn't checked. A fresh laptop therefore gets the laptop
files without setup. To pin a profile anyway:

```sh
mkdir -p ~/.config/dotfiles && echo laptop > ~/.config/dotfiles/profile
```

`sh scripts/doctor.sh` prints the active profile and its source as INFO. It
warns when the profile matches no profile-scoped lines, and when a profile set
by hand disagrees with what detection finds. Deploy stops on an unknown
profile before changing links or loading a missing workspace module.

The shared shortcuts (Mac-style editing, Moom, Switcharoo, Cmd+W, Cmd+Q) live in
both `hypr/bindings.lua` and `hypr/laptop/bindings.lua`. Change both when
editing one of those. Machine-only bindings stay in their own file. Super+W
sends Ctrl+Shift+W to Ghostty, Ctrl+W to other tagged multi-tab apps, and closes
the active window elsewhere. Super+Q runs `omarchy-quit-app`, except windows
tagged `confirm-quit` in `hypr/looknfeel.lua` (Chromium profiles via
`chromium-based-browser`, plus T3 Code `com.t3tools.T3Code`; Chromium PWAs stay
untagged) require a second Super+Q press within 1.5s while an Omarchy OSD prompt
is shown—T3 Code's built-in `confirmQuit` setting only guards native `Ctrl+Q`,
not Hyprland's `window.close` dispatcher. Run `lua scripts/tests/super-w.lua`
and `lua scripts/tests/super-q.lua` from the repository root to check both
profiles without closing any windows.

## ghostty config caveat: the text-size slider

`omarchy display text size <px>` edits `~/.config/ghostty/config` with
`sed -i`, which **replaces the symlink with a regular file** — one slider
drag silently severs the repo link. Doctor flags it (FAIL: not a symlink). Preserve any desired live changes
in the repo before restoring the link. Terminal font size changes are repo edits now:
change `font-size` in `omarchy/ghostty/config`, commit, and pull/deploy on
other machines.

## Blip messaging

The bar layout includes `nixfred.blip` after the tray. **Blip Messages** in
Omarchy’s app launcher or Vicinae opens or focuses its full window through:

```sh
qs -p /usr/share/omarchy/shell ipc call nixfred.blip app
```

The launcher is repo-owned; the plugin itself stays under the Omarchy plugin
manager. Install [Blip](https://github.com/nixfred/blip) separately and run its
bundled setup wizard against your Mac. The initial setup used revision
`438f5c06769b2982d7b90b54cb8a00adba6135ba`, version 2.3.3. Keep SIP, Gatekeeper,
and FileVault enabled. Blip requires Full Disk Access and Messages Automation
for SSH on the Mac; the dedicated restricted key does not narrow those grants
for other unrestricted SSH logins.

The Mac address, bridge settings, keys, and caches stay machine-local. The
wizard saves the address in `~/.config/blip/bridge.conf`; a `blip_mac` shell
variable is only shorthand for setup and maintenance. Keep Mac-specific SSH
Host blocks in `~/.ssh/config.d/`, which both OS configs already include.
If the wizard appends a block to the linked `~/.ssh/config`, move just that
new block into a local include before committing dotfiles.

Use a command-scoped setup agent so it does not change the terminal’s Git
identity environment:

```sh
ssh-agent bash -c '
  ssh-add "$HOME/.ssh/id_ed25519" &&
  exec "$HOME/.config/omarchy/plugins/nixfred.blip/scripts/blip-setup" "$1"
' blip-setup you@your-mac
```

For manual release updates, select a published tag, rerun that wizard to
update the Mac bridge too, and run `omarchy restart shell`. The installed Omarchy 4.5
`omarchy plugin update nixfred.blip` follows the remote default-branch HEAD and can
advance even a detached checkout; it is not a release-only updater.

To pause the client, use `omarchy plugin disable nixfred.blip` and restart
the shell. Full removal also needs key revocation and permission cleanup on
the Mac; removing the widget alone does not remove access. Preserve retained
sent attachments in `~/.blip/sent` and `~/Pictures/.blip-outbox` until any
needed originals are saved. If permanently removing Blip from dotfiles,
remove its bar entry, launcher, and `links.conf` mapping together so a later
deploy does not recreate the shortcut.

## Switcharoo plugin patches

The window switcher (`io.github.gabrielvincent.switcharoo`, installed via
`omarchy plugin add`) is **not vendored** — the plugin manager owns its clone
under `~/.config/omarchy/plugins/` and `omarchy plugin update` refreshes it.
The installed updater fetches upstream and attempts a fast-forward. Local
changes can prevent an update; failed validation can roll it back. Keep the
snapshot in [plugins/patches](plugins/patches/README.md), and run the read-only
post-update audit after updates. Do not assume a successful update preserved
every local behavior.

The current snapshot contains three changes:

- `releaseModifiers` supports both Alt and Super release-to-commit.
- `raise-front` surfaces a selected tiled window covered by a floater.
- `config-fallback` reads plugin options from `shell.json` when the shell API
  does not expose them.

Retire each patch only after the installed upstream version provides its
behavior and the regression checks pass. A release-modifier fix alone does
not establish that the config fallback or raise helper is obsolete.

The retired altswitch fork previously lived vendored here
(`omarchy/plugins/io.github.pablo-merino.altswitch/`, with SUPER-chord support
in `altswitch.lua`); switcharoo superseded it and the vendored copy was
removed — recover it from git history if ever needed.

## Espanso and EAC guard

Text expansion on Omarchy uses `espanso-wayland-bin` from the AUR on `x86_64`,
tracked in `omarchy/aur.packages`. All runtime dependencies already ship with
Omarchy, and the package post-install hook grants `cap_dac_override+p` on
`/usr/bin/espanso` so it can read evdev keys and inject text on Wayland without
any custom kernel module.

### Configuration and service layout

- `omarchy/espanso/default.yml` links to `~/.config/espanso/config/default.yml`
  and sets `keyboard_layout: { layout: us }` so Hyprland key detection runs
  without layout warnings.
- `utils/espanso/common.yml` links to `~/.config/espanso/match/common.yml`, and
  `utils/espanso/private.yml` copies once to
  `~/.config/espanso/match/private.yml` so personal triggers stay out of git.
- `omarchy/systemd/user/espanso.service` runs `/usr/bin/espanso daemon`
  directly instead of `espanso launcher`. The Debian binary's wxWidgets wizard
  crashes against Arch's `libwx_gtk3u_core-3.2`, while the headless daemon and
  Wayland text expansion work cleanly. Switch to `espanso-wayland` compiled
  from source if you ever want Espanso's built-in search bar or forms GUI.

### Espanso and the desktop KVM

Espanso 2.4.1 on Wayland can [lose a keyboard after USB reconnect](https://github.com/espanso/espanso/issues/2848).
On the desktop, `deploy.sh` links [the watcher](bin/espanso-keyboard) and
enables [its user service](systemd/user/espanso-keyboard.service). Omarchy
supplies `inotifywait` through `inotify-tools`.

The watcher groups new `/dev/input/by-id/*-event-kbd` links, waits for
unlock and restarts Espanso once if it was running. The Compx receiver
reports the mouse thumb buttons as a keyboard, so the watcher skips that
exact link. If the receiver changes, check `ls -l /dev/input/by-id/*-event-kbd`
before updating the exclusion.

The [Hyprland rule](hypr/looknfeel.lua) keeps `Espanso.SyncTool` floating
at 0.1% opacity to prevent the [rainbow flash](https://github.com/espanso/espanso/issues/2901).
It still needs keyboard focus to finish checking modifier keys. Apply the
rule after Omarchy sets title bars and opacity. Blocking focus can leave
text expansion waiting indefinitely.

To verify, follow the log while switching away and back. Expect one restart
when the Ferris reconnects and none for the Compx receiver alone. Confirm
that a snippet expands in a text editor and the window layout stays put.

```sh
journalctl --user -f -u espanso-keyboard.service -u espanso.service
```

After an Espanso upgrade, test keyboard reconnects with the watcher stopped
(`systemctl --user stop espanso-keyboard.service`). Start it again if needed.
Retire the window rule separately once restarting Espanso no longer flashes
without the rule.

### Automatic pause during Easy Anti-Cheat games

Easy Anti-Cheat Linux v2 runs `easyanticheat_eos.service` via socket activation
only while a protected game such as Fortnite is open, so Epic Games Launcher
can stay running in the background for updates.

`omarchy/bin/espanso-eac-guard`, run by
`omarchy/systemd/user/espanso-eac-guard.service`, connects passively to the
system D-Bus with zero polling and no edits to Easy Anti-Cheat itself:

1. Subscribes to systemd manager signals and watches `easyanticheat_eos.service`.
2. Stops `espanso.service` immediately on `JobNew=start` or when `ActiveState`
   enters `activating` or `active`, remembering whether Espanso was running.
3. Restarts `espanso.service` once `easyanticheat_eos.service` returns to
   `inactive`.

Check recent pause and resume events with:

```sh
journalctl --user -u espanso-eac-guard.service -n 20
```

### Machine-local Fortnite launcher for Vicinae

Games live outside dotfiles because install paths vary per machine. On this
desktop, `~/.local/bin/launch-fortnite` invokes `/usr/bin/EpicGamesLauncher`
with Fortnite's Epic app URI, and `~/.local/share/applications/Fortnite.desktop`
points to that script with `~/.local/share/icons/hicolor/256x256/apps/fortnite.png`
so Vicinae indexes Fortnite directly.

## RGB lighting with OpenRGB (desktop)

On omtower (`linux-desktop`), `openrgb` from Arch `extra` replaces Windows 11
and ASUS Aura for restoring case, GPU, and RAM lighting after a long power-off.

### Setup and hardware layout

- Package and permissions: install with `omarchy pkg add openrgb` and add the
  user to the `i2c` group (`sudo usermod -aG i2c $USER`, then log out and back
  in) so OpenRGB can reach RAM on `/dev/i2c-5` without root.
- Controllers managed in `omarchy/openrgb/profiles/default.json` (copied once
  to `~/.config/OpenRGB/profiles/default.json`): two `ENE DRAM` sticks on
  `i2c-5` and `ASUS PRIME B760M-A AX6` (`0b05:19af`), with all three
  Addressable RGB headers sized to 60 LEDs and set to `Static` `#0000FF`
  (`R 0`, `G 0`, `B 255`, Hue `240°`, `100%` brightness).
- GPU sync: the `ZOTAC GAMING GeForce RTX 5080 AMP Extreme INFINITY` connects
  to the motherboard ARGB hub via Spectra Link. Its direct detector is disabled
  in `~/.config/OpenRGB/OpenRGB.json` and omitted from `default.json` so
  OpenRGB does not knock it out of external hub sync. If a power-off ever
  resets Spectra Link itself, re-enable that detector in OpenRGB Settings to
  drive `#0000FF` directly over NVIDIA I2C without Windows.
- Login restore: `omarchy/systemd/user/openrgb-profile.service` runs
  `openrgb --profile default` as a oneshot unit on `graphical-session.target`
  when `/usr/bin/openrgb` and `~/.config/OpenRGB/profiles/default.json` exist.

### Verify or undo

```sh
openrgb --profile default
systemctl --user status openrgb-profile.service
```

To stop automatic restore, run
`systemctl --user disable openrgb-profile.service`. To remove OpenRGB
completely, run `omarchy pkg drop openrgb` and delete `~/.config/OpenRGB/`.

## Fan control with CoolerControl (desktop)

On omtower (`linux-desktop`), `coolercontrol` and `coolercontrold` from Arch
`extra` replace Windows Fan Control for on-demand fan exercise and noise
isolation, while leaving BIOS and GPU firmware curves in charge by default.

### Setup and hardware layout

- Kernel driver: the `ASUS PRIME B760M-A AX6` exposes its Nuvoton `nct6798`
  Super I/O chip through `nct6775`, persisted in
  `/etc/modules-load.d/nct6775.conf` (`omarchy/coolercontrol/nct6775.conf`).
- Active controls: `nct6798` `fan2` (`CPU`, BIOS idle ~22% / ~700 RPM),
  `nct6798` `fan5` (`Chasis`, BIOS idle ~22% / ~1030 RPM), and both
  `NVIDIA GeForce RTX 5080` fan channels (`GPU 1` and `GPU 2`, 0% zero-RPM
  idle, controlled through NVML as root on Wayland without X11 Coolbits).
  Unused motherboard headers `fan1`, `fan3`, `fan4`, and `fan6` are disabled
  in `config.toml`.
- Profiles and Modes (`omarchy/coolercontrol/config.toml`, `modes.json`,
  `config-ui.json`): fixed-speed profiles `Fixed 50%` and `Fixed 75%`, plus
  six Modes: `Default` (BIOS auto on `nct6798`, zero-RPM on RTX 5080),
  `Exercise All 50%`, `Exercise All 75%`, `Isolate Chassis`, `Isolate CPU`,
  and `Isolate GPU`. Auth files (`.passwd`, `.tokens`, `coolercontrol.key`)
  stay local in `/etc/coolercontrol/` and are not committed.

### Restore on a fresh desktop install

```sh
omarchy pkg add coolercontrol
sudo install -Dm644 ~/dotfiles/omarchy/coolercontrol/nct6775.conf /etc/modules-load.d/nct6775.conf
sudo modprobe nct6775
sudo install -Dm644 ~/dotfiles/omarchy/coolercontrol/config.toml /etc/coolercontrol/config.toml
sudo install -Dm644 ~/dotfiles/omarchy/coolercontrol/modes.json /etc/coolercontrol/modes.json
sudo install -Dm644 ~/dotfiles/omarchy/coolercontrol/config-ui.json /etc/coolercontrol/config-ui.json
sudo systemctl enable --now coolercontrold.service
```

### Verify or undo

Open CoolerControl from the app launcher or `http://localhost:11987`. Always
leave `Default` mode active before closing the app because `coolercontrold`
runs in the background and reapplies the last active Mode on boot. To reset a
forgotten UI password, run `sudo coolercontrold --reset-password`.

To revert completely to BIOS and GPU defaults:

```sh
sudo systemctl disable --now coolercontrold.service
omarchy pkg drop coolercontrol
sudo rm -rf /etc/coolercontrol /etc/modules-load.d/nct6775.conf
sudo modprobe -r nct6775
```
