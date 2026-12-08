#Requires AutoHotkey v2.0

if A_LineFile = A_ScriptFullPath
    throw Error("Run moom.ahk instead; it loads shortcuts.ahk with shared modifier tracking.")

class Shortcuts {
    ; Matches PowerToys KeyboardManagerConstants::KEYBOARDMANAGER_SHORTCUT_FLAG so
    ; Keyboard Manager skips both single-key (LWin->LCtrl) and shortcut (RWin+V->LCtrl+V) remaps.
    static PowerToysShortcutFlag := 0x101
    static ProtectedClasses := "^(Progman|WorkerW|Shell_TrayWnd|Shell_SecondaryTrayWnd|NotifyIconOverflowWindow|TopLevelWindowForOverflowXamlIsland|Shell_InputSwitchTopLevelWindow)$"
    static ProtectedExes := Map(
        "searchhost.exe", true,
        "startmenuexperiencehost.exe", true,
        "shellexperiencehost.exe", true,
        "lockapp.exe", true,
        "textinputhost.exe", true
    )

    ; Multi-tab apps where Win+W closes a tab instead of the whole window (macOS Cmd+W).
    static TabCloseApps := Map(
        "msedge.exe", "^w",
        "chrome.exe", "^w",
        "firefox.exe", "^w",
        "brave.exe", "^w",
        "vivaldi.exe", "^w",
        "opera.exe", "^w",
        "arc.exe", "^w",
        "zen.exe", "^w",
        "chromium.exe", "^w",
        "code.exe", "^w",
        "code - insiders.exe", "^w",
        "vscodium.exe", "^w",
        "cursor.exe", "^w",
        "windsurf.exe", "^w",
        "zed.exe", "^w",
        "t3 code.exe", "^w",
        "t3 code (beta).exe", "^w",
        "obsidian.exe", "^w",
        "notepad++.exe", "^w",
        "notepad.exe", "^w",
        "thunderbird.exe", "^w",
        "windowsterminal.exe", "^+w"
    )

    static Register(host) {
        ; Ctrl+Win+Shift+4 launches Snipping Tool directly via URI so PowerToys cannot interfere.
        HotIf host.Match.Bind(host, 11, false)
        Hotkey "*^+4", this.HandleSnippingTool.Bind(this)

        ; Win+E archives the selected email in Outlook. Use *e so repeated presses
        ; while holding Left Win still match after Send "{Backspace}" releases LCtrl.
        HotIf this.MatchOutlookArchive.Bind(this, host)
        Hotkey "*e", this.HandleOutlookArchive.Bind(this)

        ; Mac-style Win+W (close tab or focused window) and Win+Q (quit entire app).
        HotIf this.MatchWinOnly.Bind(this, host)
        Hotkey "*w", this.HandleCloseWindow.Bind(this)
        Hotkey "*q", this.HandleQuitApp.Bind(this)

        ; Win+Alt+C opens Windows Clipboard History (Win+V) without triggering PowerToys remaps.
        HotIf host.Match.Bind(host, 5, false)
        Hotkey "*!c", this.HandleClipboardHistory.Bind(this)
    }

    static MatchWinOnly(host, *) {
        if !(host.LWinDown || host.RWinDown)
            return false
        return host.Modifiers(true, GetKeyState("Ctrl", "P"),
            GetKeyState("Alt", "P"), GetKeyState("Shift", "P")) = 1
    }

    static MatchOutlookArchive(host, *) {
        if !this.MatchWinOnly(host)
            return false
        return WinActive("ahk_exe OUTLOOK.EXE") || WinActive("ahk_exe olk.exe")
    }

    static HandleSnippingTool(*) {
        static hideError := () => ToolTip()
        try Run "ms-screenclip:"
        catch Error as err {
            ToolTip "Shortcuts: " err.Message
            SetTimer hideError, -2500
        } finally KeyWait "4"
    }

    static HandleOutlookArchive(*) {
        try Send "{Backspace}"
        finally KeyWait "e"
    }

    static HandleClipboardHistory(*) {
        static hideError := () => ToolTip()
        try this.OpenClipboardHistory()
        catch Error as err {
            ToolTip "Shortcuts: " err.Message
            SetTimer hideError, -2500
        } finally KeyWait "c"
    }

    static OpenClipboardHistory() {
        this.SendKeyInputs(this.ClipboardHistoryEvents(), this.PowerToysShortcutFlag)
    }

    static ClipboardHistoryEvents() {
        events := [[0xE8, 0], [0xE8, 2]]  ; Mask Alt menu bar and Start Menu before releasing modifiers.
        for mod in [
            ["LCtrl", 0xA2, 2], ["RCtrl", 0xA3, 3],
            ["LAlt", 0xA4, 2], ["RAlt", 0xA5, 3],
            ["LWin", 0x5B, 3], ["RWin", 0x5C, 3],
            ["LShift", 0xA0, 2], ["RShift", 0xA1, 2]
        ] {
            if GetKeyState(mod[1])
                events.Push([mod[2], mod[3]])
        }
        events.Push([0x5B, 1], [0x56, 0], [0x56, 2], [0x5B, 3])  ; LWin+V
        return events
    }

    static SendKeyInputs(events, extraInfo := 0) {
        buf := this.BuildKeyInputs(events, extraInfo, &inputSize)
        sent := DllCall("user32\SendInput", "uint", events.Length, "ptr", buf, "int", inputSize, "uint")
        if sent != events.Length
            throw OSError()
    }

    static BuildKeyInputs(events, extraInfo := 0, &inputSize?) {
        inputSize := A_PtrSize = 8 ? 40 : 28
        extraOffset := A_PtrSize = 8 ? 24 : 16
        buf := Buffer(events.Length * inputSize, 0)
        for index, ev in events {
            offset := (index - 1) * inputSize
            vk := ev[1]
            flags := ev[2]
            scan := DllCall("user32\MapVirtualKeyW", "uint", vk, "uint", 0, "uint")
            NumPut "uint", 1, buf, offset                    ; INPUT_KEYBOARD
            NumPut "ushort", vk, buf, offset + A_PtrSize     ; ki.wVk
            NumPut "ushort", scan, buf, offset + A_PtrSize + 2
            NumPut "uint", flags, buf, offset + A_PtrSize + 4
            NumPut "uptr", extraInfo, buf, offset + extraOffset
        }
        return buf
    }

    static HandleCloseWindow(*) {
        static hideError := () => ToolTip()
        try {
            id := WinActive("A")
            if !id || this.IsProtectedWindow(id) {
                this.MaskWinIfDown()
                return
            }
            chord := this.TabCloseShortcut(id)
            if chord != "" {
                this.SendTabClose(chord)
            } else {
                this.MaskWinIfDown()
                this.CloseWindow(id)
            }
        } catch TargetError {
            return
        } catch Error as err {
            ToolTip "Shortcuts: " err.Message
            SetTimer hideError, -2500
        } finally KeyWait "w"
    }

    static HandleQuitApp(*) {
        static hideError := () => ToolTip()
        try {
            this.MaskWinIfDown()
            id := WinActive("A")
            if !id || this.IsProtectedWindow(id)
                return
            this.QuitApp(id)
        } catch TargetError {
            return
        } catch Error as err {
            ToolTip "Shortcuts: " err.Message
            SetTimer hideError, -2500
        } finally KeyWait "q"
    }

    static MaskWinIfDown() {
        ; Prevent the Start Menu from opening on Right Win release when no keystroke was sent.
        if GetKeyState("LWin") || GetKeyState("RWin")
            Send "{Blind}{vkE8}"
    }

    static SendTabClose(chord) {
        ; PowerToys remaps Left Win to LCtrl, so LCtrl is already logically down while
        ; Left Win is held. Use {Blind} so PowerToys' modifier state is not disturbed.
        if GetKeyState("LCtrl") && !GetKeyState("LWin") && !GetKeyState("RWin") && SubStr(chord, 1, 1) = "^"
            Send "{Blind}" SubStr(chord, 2)
        else
            Send chord
    }

    static CloseWindow(id) {
        PostMessage 0x0010, 0, 0, , id
    }

    static QuitApp(id) {
        targets := this.QuitTargets(id)
        for index, hwnd in targets {
            try PostMessage 0x0010, 0, 0, , hwnd
            catch TargetError
                continue
            catch Error as err {
                if index = 1
                    throw err
            }
        }
        return targets.Length
    }

    static QuitTargets(id) {
        if this.IsProtectedWindow(id)
            return []
        exe := WinGetProcessName(id)
        lowerExe := StrLower(exe)
        targets := [id]

        if lowerExe = "explorer.exe" {
            for hwnd in WinGetList("ahk_exe explorer.exe") {
                if hwnd = id
                    continue
                try {
                    cls := WinGetClass(hwnd)
                    if (cls = "CabinetWClass" || cls = "ExploreWClass") && this.IsClosableAppWindow(hwnd)
                        targets.Push hwnd
                }
            }
            return targets
        }

        if lowerExe = "applicationframehost.exe" {
            appKey := this.UwpAppKey(id)
            if appKey = ""
                return targets
            for hwnd in WinGetList("ahk_exe ApplicationFrameHost.exe") {
                if hwnd = id
                    continue
                try {
                    if !this.IsWindowCloaked(hwnd) && this.IsClosableAppWindow(hwnd) && this.UwpAppKey(hwnd) = appKey
                        targets.Push hwnd
                }
            }
            return targets
        }

        for hwnd in WinGetList("ahk_exe " exe) {
            if hwnd = id
                continue
            try {
                if !this.IsProtectedWindow(hwnd) && this.IsClosableAppWindow(hwnd)
                    targets.Push hwnd
            }
        }
        return targets
    }

    static IsProtectedWindow(id) {
        return this.IsProtectedWindowInfo(WinGetProcessName(id), WinGetClass(id))
    }

    static IsProtectedWindowInfo(exe, cls) {
        lowerExe := StrLower(exe)
        if cls ~= this.ProtectedClasses || this.ProtectedExes.Has(lowerExe)
            return true
        if lowerExe = "explorer.exe" && cls != "CabinetWClass" && cls != "ExploreWClass"
            return true
        return false
    }

    static TabCloseShortcut(id) {
        return this.TabCloseShortcutFor(WinGetProcessName(id), WinGetClass(id))
    }

    static TabCloseShortcutFor(exe, cls) {
        lowerExe := StrLower(exe)
        if lowerExe = "explorer.exe"
            return (cls = "CabinetWClass" || cls = "ExploreWClass") ? "^w" : ""
        return this.TabCloseApps.Has(lowerExe) ? this.TabCloseApps[lowerExe] : ""
    }

    static IsClosableAppWindow(hwnd) {
        if !DllCall("user32\IsWindowVisible", "ptr", hwnd, "int")
            return false
        if WinGetExStyle(hwnd) & 0x80  ; WS_EX_TOOLWINDOW
            return false
        return true
    }

    static IsWindowCloaked(hwnd) {
        cloaked := 0
        hr := DllCall("dwmapi\DwmGetWindowAttribute", "ptr", hwnd, "uint", 14, "uint*", &cloaked, "uint", 4, "int")
        return hr = 0 && cloaked != 0
    }

    static UwpAppKey(id) {
        for ctrl in WinGetControlsHwnd(id) {
            try {
                childExe := WinGetProcessName(ctrl)
                if childExe && StrLower(childExe) != "applicationframehost.exe"
                    return StrLower(childExe)
            }
        }
        return ""
    }
}
