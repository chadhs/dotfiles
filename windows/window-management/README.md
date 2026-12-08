# Moom and macOS shortcuts on Windows

AutoHotkey v2 runs the active Omarchy Moom window-management shortcuts and macOS-style editing and desktop shortcuts on Windows 11. Use either physical Windows key in place of Command or Super. Turn PowerToys Keyboard Manager off so AutoHotkey owns the keyboard hook cleanly; FancyZones, Command Palette, Peek, and other PowerToys utilities keep running.

## Install and run at login

Run [deploy.ps1](deploy.ps1) in PowerShell 7. It places portable AutoHotkey v2.0.32 in `C:\tools\AutoHotkey`, creates a per-user Startup shortcut at `%APPDATA%\Microsoft\Windows\Start Menu\Programs\Startup\MoomWindowManagement.lnk`, and starts `moom.ahk`. No installer or administrator approval is required.

```powershell
.\windows\window-management\deploy.ps1
```

Preview changes first with `-WhatIf`. Stop the script and remove the Startup shortcut with:

```powershell
.\windows\window-management\deploy.ps1 -Uninstall
```

Right-click the green AutoHotkey tray icon and choose **Exit** to stop the script for the current session. The script watches for PowerToys Keyboard Manager starting after boot or restarting after an update and reclaims top keyboard hook order automatically once no modifier keys are held. You can also trigger that manually from the tray menu with **Reconnect keyboard shortcuts**. Keep FancyZones' **Override Windows Snap hotkeys** off so its arrow shortcuts do not compete with Moom halves.

## Notepad-only trial

To test changes against Notepad alone before enabling all windows:

```powershell
& 'C:\tools\AutoHotkey\AutoHotkey64.exe' "$PWD\windows\window-management\moom.ahk" --notepad-only
```

## Keymap

| Keys | Action |
| --- | --- |
| `Win+Ctrl+Alt+Arrow` | Left, right, top, or bottom half |
| `Win+Shift+Alt+Left/Right` | Narrow panel, 5 of 12 columns |
| `Win+Ctrl+Shift+Alt+Left/Right` | Wide panel, 7 of 12 columns |
| `Win+Ctrl+Alt+M/B` | Centered two-thirds / left three-quarters |
| `Win+Ctrl+Alt+F/R` | Fill work area / revert last script action |

| Keys | Action |
| --- | --- |
| `Win+Alt+Q/W/Z/X` | Move to top left, top right, bottom left, or bottom right without resizing |
| `Win+Ctrl+Alt+Q/W/Z/X` | Resize into those quarters |
| `Win+Alt+Arrow` | Nudge 50 logical pixels. Hold to repeat. |
| `Ctrl+Alt+Left/Right` | Move to the previous or next monitor, with wraparound |

### Extra shortcuts

Defined in [shortcuts.ahk](shortcuts.ahk) and loaded automatically by `moom.ahk` outside `--notepad-only`:

| Keys | Scope | Action |
| --- | --- | --- |
| `Win+<key>` / `Win+Click` | Global | Acts as `Ctrl+<key>` / `Ctrl+Click` on both Left and Right Win (`Win+L` focuses URL bars without locking Windows) |
| `Win+Tab` / `Win+Shift+Tab` | Global | Windows `Alt+Tab` app switcher (leaves physical `Ctrl+Tab` free for app tabs) |
| `Win+Space` | Global | Open PowerToys Command Palette (`Win+Space`; leaves physical `Ctrl+Space` free) |
| `Alt+Left/Right` | Global | Move one word left or right (`Ctrl+Left/Right`) |
| `Alt+Shift+Left/Right` | Global | Select one word left or right (`Ctrl+Shift+Left/Right`) |
| `Alt+Backspace` / `Alt+Delete` | GUI apps | Delete previous or next word (`Ctrl+Backspace/Delete`; native Meta delete in terminals and Emacs) |
| `Win+Left/Right` | Global | Move to start or end of line (`Home` / `End`) |
| `Win+Shift+Left/Right` | Global | Select to start or end of line (`Shift+Home` / `Shift+End`) |
| `Win+Up/Down` | Global | Move to start or end of document (`Ctrl+Home` / `Ctrl+End`) |
| `Win+Shift+Up/Down` | Global | Select to start or end of document (`Ctrl+Shift+Home` / `Ctrl+Shift+End`) |
| `Win+Backspace` | GUI text fields | Delete to start of line (`Shift+Home`, `Backspace`; skipped in terminals, Emacs, and Explorer file lists) |
| `Ctrl+Win+Shift+4` | Global | Open Snipping Tool capture overlay via `ms-screenclip:` |
| `Win+Alt+C` | Global | Open Windows Clipboard History (`Win+V`) |
| `Win+E` | Classic and New Outlook | Archive selected message via `Backspace` |
| `Win+W` | Global | Close tab in multi-tab apps (browsers, VS Code, T3 Code, File Explorer, Notepad, Windows Terminal), or close the focused window elsewhere |
| `Win+Q` | Global | Quit the focused app by closing all of its visible windows (skips desktop, taskbar, and shell surfaces) |

The script uses each monitor's work area and scaling. `Gap` in `moom.ahk` defaults to zero. `F` leaves the window in its normal state and keeps the taskbar visible. `R` restores the most recent script action only when that window is focused. Manual moves do not enter the undo history. Apps that enforce a minimum size may not fit every placement, and elevated apps ignore non-elevated hooks.

The Mac task-list shortcut is absent because the live Omarchy keymap uses that chord to change tiling layouts. This script does not port Omarchy's tiling or text-editing shortcuts.

## Checks

Run `moom.tests.ahk` and `shortcuts.tests.ahk` with AutoHotkey v2 on a Windows desktop:

```powershell
& 'C:\tools\AutoHotkey\AutoHotkey64.exe' /ErrorStdOut "$PWD\windows\window-management\moom.tests.ahk"
& 'C:\tools\AutoHotkey\AutoHotkey64.exe' /ErrorStdOut "$PWD\windows\window-management\shortcuts.tests.ahk"
```

`moom.tests.ahk` compares the keymap against `omarchy/hypr/bindings.lua`, verifies `LWin` tracking, checks the 12x8 geometry, and moves a temporary window on the attached displays. `shortcuts.tests.ahk` verifies extra shortcut modifier masks, multi-tab and shell window classification, terminal/Emacs editing exclusions, and single-window close vs. full-app quit on temporary windows.
