# Systemwide Voice Dictation Setup (Omarchy Desktop)

Reproducible setup for local GPU-accelerated voice-to-text across coding,
general desktop use, and gaming on Omarchy Linux (`linux-desktop` profile).

## Architecture Overview

- **Engine:** [Voxtype](https://voxtype.io/) (`voxtype-vulkan` backend) running
  `parakeet-ultra-Q8_0.gguf` on the NVIDIA RTX 5080 via Vulkan (~720 MiB VRAM,
  0% idle GPU compute, ~50–60 ms transcription for typical sentences).
- **Cleanup:** Voice Activity Detection (VAD) + basic filler-word filtering
  (`text.filter_filler_words = true`, with `text.lard_disfluency = false` so
  real words are never stripped) + custom word replacements in
  `omarchy/voxtype/config.toml`.
- **Single hotkey (`F9` mouse button):** Click-to-toggle in
  `omarchy/hypr/bindings.lua`:
  - **General desktop & coding (including T3 Code):** Runs
    `voxtype record toggle` using `output.mode = "paste"` with
    `output.restore_clipboard = true` (atomic paste with zero dropped characters
    on long prompts, restoring the prior clipboard 200 ms later).  If the live
    clipboard currently carries `x-kde-passwordManagerHint` (for example, the
    last WoW chat line or a copied password), `F9` clears it first with
    `wl-copy --clear` so `restore_clipboard` cannot strip the sensitive hint and
    leak it into Omarchy's clipboard history.
  - **World of Warcraft (Retail, Classic, Era, Forever, PTR, Gamescope):** Runs
    `voxtype record toggle --file="${XDG_RUNTIME_DIR:-/tmp}/voxtype-wow-chat.last" --profile wow`
    so dictation never touches combat keys, XWayland typing drivers, or
    Omarchy's clipboard history.  `voxtype-wow-chat` copies the formatted chat
    line with `wl-copy --sensitive` (which Omarchy's clipboard watcher skips),
    and the clipboard is replaced with a sensitive blank first so the chat macro
    cannot send an old message or a copied password.
  - **T3 Code override toggle:** Flip `f9_use_t3_builtin` in
    `omarchy/hypr/bindings.lua` between `false` (Voxtype) and `true` (forward
    `F9` to T3 Code's built-in voice).
- **Backup Omarchy defaults:** `Right Alt` (hold-to-talk) and `Alt + Space`
  (toggle) remain active from Omarchy's stock `default/hypr/bindings/dictation.lua`.

## Fresh-Install Steps

1. Deploy dotfiles (`sh deploy.sh`) so `omarchy/hypr/bindings.lua` and
   `omarchy/voxtype/config.toml` are linked via `scripts/links.conf`.
2. Ensure Voxtype is selected as the Omarchy dictation backend:

   ```sh
   omarchy default dictation voxtype
   ```

3. Switch Voxtype from CPU to the Vulkan GPU backend:

   ```sh
   sudo voxtype setup gpu --enable
   ```

4. Download the Parakeet Ultra model and VAD model:

   ```sh
   voxtype setup --download --model parakeet-ultra-Q8_0.gguf --activate
   voxtype setup vad
   ```

5. Restart and verify the daemon:

   ```sh
   systemctl --user enable --now voxtype
   systemctl --user restart voxtype
   voxtype info accel
   voxtype doctor
   ```

   `voxtype info accel` should report `State: gpu`, `Backend: vulkan`, and the
   RTX 5080 device.

## Configuration and Tuning

Tracked at `omarchy/voxtype/config.toml` (symlinked to
`~/.config/voxtype/config.toml`):

- `engine = "parakeet"`, `parakeet.model = "parakeet-ultra-Q8_0.gguf"`
- `vad.enabled = true`, `text.lard_disfluency = false` (LARD is kept off because
  it can aggressively delete real words; basic `"um"`/`"uh"` filtering remains
  enabled via `text.filter_filler_words = true`), `text.language = "en"`
- `audio.max_duration_secs = 180` (allows longer coding prompts without cutting off)
- `output.mode = "paste"`, `output.restore_clipboard = true`,
  `output.append_text = " "` (atomic paste prevents `wtype` from dropping digits,
  ending letters, or trailing spaces on 300–400+ character dictations, and
  restores the previous clipboard 200 ms later; `pre_type_delay_ms = 120` and
  `type_delay_ms = 5` remain set if you ever switch back to `type`)
- `[text.replacements]`: case-insensitive word and phrase fixes (`Omarchy`,
  `Voxtype`, `dotfiles`, `T3 Code`, `Hyprland`, `Quickshell`, etc.)
- `[output.post_process]`: fast `sed` pass (`trim = false`) for leading-punctuation
  replacements like `.files` -> `dotfiles` that word-boundary matching in
  `[text.replacements]` skips.

**Symlink caveat:** Running `voxtype config set ...` may replace the symlink at
`~/.config/voxtype/config.toml` with a regular file.  Prefer editing
`~/dotfiles/omarchy/voxtype/config.toml` directly and running
`systemctl --user restart voxtype`, or verify with `sh scripts/doctor.sh`.

## Coding (T3 Code)

- Local speech-to-text in T3 Code is disabled on this machine so T3 does not
  hold an extra ~2.0 GB of GPU VRAM for its own Parakeet worker while Voxtype
  handles dictation OS-wide.
- To compare T3's built-in live-streaming voice against Voxtype at any time:
  1. Re-enable local dictation in T3 Code settings.
  2. Set `local f9_use_t3_builtin = true` in `omarchy/hypr/bindings.lua` and
     save (Hyprland auto-reloads).

## Gaming (World of Warcraft + Discord)

### Dual-Microphone PipeWire Setup

PipeWire allows both USB microphones to run simultaneously without conflict:

- **System default mic (Voxtype):** Logitech Brio 501
  (`alsa_input.usb-046d_Brio_501_2633SJC05A38-02.analog-stereo`).  Voxtype uses
  `audio.device = "default"`.
- **Discord voice chat:** Blue Yeti (`Yeti Stereo Microphone`) selected
  explicitly under Discord **Settings > Voice & Video > Input Device**, using
  **Voice Activity** (open mic) + **Krisp** noise suppression.
- Use the physical mute button on the front of the Yeti to mute Discord; this
  only mutes the Yeti stream, so `F9` continues to dictate cleanly through the
  Brio while muted in Discord.

### WoW Voice-to-Chat Workflow

1. Tap `F9` (mouse button) while fighting to start recording; tap `F9` again to
   stop.  Because Hyprland detects WoW (`wow*.exe` or exact title
   `World of Warcraft`), Voxtype runs `--file=... --profile wow` and never
   simulates keystrokes during combat; `voxtype-wow-chat` puts the formatted
   line on the live clipboard with `wl-copy --sensitive` so it stays out of
   Omarchy's clipboard history.  Start with a channel to choose where it goes:

   | Say first | Sends as |
   |---|---|
   | "party chat" | `/p` |
   | "raid chat" | `/ra` |
   | "guild chat" | `/g` |
   | "say chat" | `/s` |
   | "battleground chat" or "BG chat" | `/bg` |
   | "instance chat" | `/instance` |
   | "reply" or "reply chat" | `/r`, to whoever whispered last |
   | no channel | the last channel used by voice |

   A channel on its own ("raid chat") switches without a message, and
   "which chat" on its own shows the current voice channel.  It starts as party,
   and returns to party after two hours without dictating or a restart.
2. Check the popup, which shows the channel and message (for example
   **RAID** / "stack on me").  If it is wrong, tap `F9` and dictate again.
3. Tap the Ferris Sweep gaming-layer QMK macro (maintained in
   `~/src/chadhs/qmk_firmware`) to open chat, paste, and send
   (`Enter` -> short delay -> `Ctrl+V` -> short delay -> `Enter`, with held
   modifiers cleared and restored).

The channel is only recognized as two words at the very start, so "Raid starts
at eight" never switches it.  "Reply" also works alone, because forgetting
"chat" would otherwise send a private message to a group.  WoW picks who `/r`
goes to when the message is sent, so the popup cannot name them.  WoW's own current channel is not visible to the
script, so typing in another channel does not change the voice channel; every
dictated message names its channel instead.  The rules live in
`omarchy/bin/voxtype-wow-chat`; add any mishearings of a channel name there and
to `scripts/tests/voxtype-wow-chat.sh`.  The stock `Right Alt` and `Alt + Space`
dictation keys do not use these rules.

## Troubleshooting

```sh
# Confirm Vulkan GPU acceleration is active
voxtype info accel

# Full health check (config, models, VAD, LARD, wtype, systemd service)
voxtype doctor

# Inspect recent transcriptions and timings
journalctl --user -u voxtype -n 30 --no-pager

# Verify Hyprland F9 binding after editing bindings.lua
hyprctl reload && hyprctl configerrors
hyprctl binds | grep -B 2 -A 5 'key: F9'

# Check active PipeWire microphones and default source
pactl list sources short
pactl get-default-source
```
