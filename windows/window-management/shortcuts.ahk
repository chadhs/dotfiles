#Requires AutoHotkey v2.0

if A_LineFile = A_ScriptFullPath
    throw Error("Run moom.ahk instead; it loads shortcuts.ahk with shared modifier tracking.")

class Shortcuts {
    static WinHeldCtrl := false
    static AltTabActive := false

    static ProtectedClasses := "^(Progman|WorkerW|Shell_TrayWnd|Shell_SecondaryTrayWnd|NotifyIconOverflowWindow|TopLevelWindowForOverflowXamlIsland|Shell_InputSwitchTopLevelWindow)$"
    static ProtectedExes := Map(
        "searchhost.exe", true,
        "startmenuexperiencehost.exe", true,
        "shellexperiencehost.exe", true,
        "lockapp.exe", true,
        "textinputhost.exe", true
    )

    ; Apps where Alt+Backspace / Alt+Delete already act as Meta word deletion natively.
    static WordDeleteExcludedExes := Map(
        "windowsterminal.exe", true,
        "wezterm-gui.exe", true,
        "alacritty.exe", true,
        "ghostty.exe", true,
        "mintty.exe", true,
        "conhost.exe", true,
        "pwsh.exe", true,
        "powershell.exe", true,
        "cmd.exe", true,
        "emacs.exe", true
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

    static RegisterWinRemap(host) {
        ; Map both Left and Right Win to LCtrl inside AutoHotkey so Win+L never locks
        ; Windows, Win+Click acts as Ctrl+Click, and physical Ctrl stays separate.
        HotIf
        Hotkey "*LWin", this.OnWinDown.Bind(this, host, "LWin"), "P1"
        Hotkey "*LWin up", this.OnWinUp.Bind(this, host, "LWin"), "P1"
        Hotkey "*RWin", this.OnWinDown.Bind(this, host, "RWin"), "P1"
        Hotkey "*RWin up", this.OnWinUp.Bind(this, host, "RWin"), "P1"
    }

    static Register(host) {
        ; Ctrl+Win+Shift+4 launches Snipping Tool directly via URI.
        HotIf host.Match.Bind(host, 11, false)
        Hotkey "*^+4", this.HandleSnippingTool.Bind(this)

        ; Win+E archives the selected email in Outlook.
        HotIf this.MatchOutlookArchive.Bind(this, host)
        Hotkey "*e", this.HandleOutlookArchive.Bind(this, host)

        ; Mac-style Win+W (close tab or focused window), Win+Q (quit app), and Win+Space (Command Palette).
        HotIf this.MatchWinOnly.Bind(this, host)
        Hotkey "*w", this.HandleCloseWindow.Bind(this, host)
        Hotkey "*q", this.HandleQuitApp.Bind(this)
        Hotkey "*Space", this.HandleCommandPalette.Bind(this)

        ; Mac-style Cmd+Tab app switcher (keeps physical Ctrl+Tab free for app tabs).
        HotIf this.MatchWinWithOptionalShift.Bind(this, host)
        Hotkey "*Tab", this.HandleAppSwitch.Bind(this, host)

        ; Line and document navigation/selection (macOS Cmd+Arrow / Cmd+Shift+Arrow).
        HotIf this.MatchWinNavigation.Bind(this, host)
        Hotkey "*Left", this.HandleLineMove.Bind(this, host, "Home")
        Hotkey "*Right", this.HandleLineMove.Bind(this, host, "End")
        Hotkey "*Up", this.HandleDocumentMove.Bind(this, host, "Home")
        Hotkey "*Down", this.HandleDocumentMove.Bind(this, host, "End")

        ; Delete to line start (macOS Cmd+Backspace -> Shift+Home, Backspace).
        HotIf this.MatchLineDelete.Bind(this, host)
        Hotkey "*Backspace", this.HandleDeleteLineStart.Bind(this, host)

        ; Word navigation and selection (macOS Option+Arrow / Option+Shift+Arrow).
        HotIf this.MatchWordMove.Bind(this, host)
        Hotkey "*Left", this.HandleWordAction.Bind(this, "Left")
        Hotkey "*Right", this.HandleWordAction.Bind(this, "Right")

        ; Word deletion (macOS Option+Backspace / Option+Delete).
        HotIf this.MatchWordDelete.Bind(this, host)
        Hotkey "*Backspace", this.HandleWordAction.Bind(this, "Backspace")
        Hotkey "*Delete", this.HandleWordAction.Bind(this, "Delete")

        ; Win+Alt+C opens Windows Clipboard History (Win+V).
        HotIf host.Match.Bind(host, 5, false)
        Hotkey "*!c", this.HandleClipboardHistory.Bind(this)
    }

    static ResetState() {
        this.WinHeldCtrl := false
        this.AltTabActive := false
    }

    static OnWinDown(host, side, *) {
        if side = "LWin" {
            if host.LWinDown
                return
            host.LWinDown := true
        } else {
            if host.RWinDown
                return
            host.RWinDown := true
        }
        if !this.AltTabActive && !GetKeyState("LCtrl") {
            Send "{Blind}{LCtrl down}"
            this.WinHeldCtrl := true
        }
    }

    static OnWinUp(host, side, *) {
        if side = "LWin"
            host.LWinDown := false
        else
            host.RWinDown := false
        if host.LWinDown || host.RWinDown
            return
        if this.AltTabActive {
            this.AltTabActive := false
            this.WinHeldCtrl := false
            Send "{Blind}{LAlt up}"
            return
        }
        if this.WinHeldCtrl {
            this.WinHeldCtrl := false
            if !GetKeyState("LCtrl", "P")
                Send "{Blind}{LCtrl up}"
        }
    }

    static RestoreWinCtrlIfHeld(host) {
        if (host.LWinDown || host.RWinDown) && !this.AltTabActive && this.WinHeldCtrl && !GetKeyState("LCtrl")
            Send "{Blind}{LCtrl down}"
    }

    static MatchWinOnly(host, *) {
        if !(host.LWinDown || host.RWinDown)
            return false
        return host.Modifiers(true, GetKeyState("Ctrl", "P"),
            GetKeyState("Alt", "P"), GetKeyState("Shift", "P")) = 1
    }

    static MatchWinWithOptionalShift(host, *) {
        if !(host.LWinDown || host.RWinDown)
            return false
        mods := host.Modifiers(true, GetKeyState("Ctrl", "P"),
            GetKeyState("Alt", "P"), GetKeyState("Shift", "P"))
        return mods = 1 || mods = 9
    }

    static MatchWinNavigation(host, *) {
        return !this.AltTabActive && this.MatchWinWithOptionalShift(host)
    }

    static MatchLineDelete(host, *) {
        if this.AltTabActive || !this.MatchWinOnly(host)
            return false
        return !this.IsLineDeleteExcluded()
    }

    static MatchWordMove(host, *) {
        mods := host.Modifiers(host.WinPressed(), GetKeyState("Ctrl", "P"),
            GetKeyState("Alt", "P"), GetKeyState("Shift", "P"))
        return mods = 4 || mods = 12
    }

    static MatchWordDelete(host, *) {
        mods := host.Modifiers(host.WinPressed(), GetKeyState("Ctrl", "P"),
            GetKeyState("Alt", "P"), GetKeyState("Shift", "P"))
        if mods != 4
            return false
        return !this.IsWordDeleteExcluded()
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

    static HandleOutlookArchive(host, *) {
        try {
            if GetKeyState("LCtrl")
                Send "{Blind}{LCtrl up}"
            Send "{Backspace}"
            this.RestoreWinCtrlIfHeld(host)
        } finally KeyWait "e"
    }

    static HandleCommandPalette(*) {
        static hideError := () => ToolTip()
        try {
            this.WinHeldCtrl := false
            if GetKeyState("LCtrl")
                Send "{Blind}{LCtrl up}"
            Send "#{Space}"
        } catch Error as err {
            ToolTip "Shortcuts: " err.Message
            SetTimer hideError, -2500
        } finally KeyWait "Space"
    }

    static HandleClipboardHistory(*) {
        static hideError := () => ToolTip()
        try {
            this.WinHeldCtrl := false
            this.ReleaseLogicalAlt()
            if GetKeyState("LCtrl")
                Send "{Blind}{LCtrl up}"
            Send "#v"
        } catch Error as err {
            ToolTip "Shortcuts: " err.Message
            SetTimer hideError, -2500
        } finally KeyWait "c"
    }

    static HandleAppSwitch(host, *) {
        if !this.AltTabActive {
            this.AltTabActive := true
            this.WinHeldCtrl := false
            if GetKeyState("LCtrl")
                Send "{Blind}{LCtrl up}"
            Send "{Blind}{LAlt down}{Tab}"
        } else {
            Send "{Blind}{Tab}"
        }
    }

    static HandleLineMove(host, key, *) {
        if GetKeyState("LCtrl")
            Send "{Blind}{LCtrl up}"
        Send "{Blind}{" key "}"
        this.RestoreWinCtrlIfHeld(host)
    }

    static HandleDocumentMove(host, key, *) {
        if GetKeyState("LCtrl") {
            Send "{Blind}{" key "}"
        } else {
            Send "{Blind}{LCtrl down}{" key "}{LCtrl up}"
            this.RestoreWinCtrlIfHeld(host)
        }
    }

    static HandleDeleteLineStart(host, *) {
        try {
            if GetKeyState("LCtrl")
                Send "{Blind}{LCtrl up}"
            Send "+{Home}{Backspace}"
            this.RestoreWinCtrlIfHeld(host)
        } finally KeyWait "Backspace"
    }

    static HandleWordAction(key, *) {
        this.ReleaseLogicalAlt()
        if GetKeyState("LCtrl") {
            Send "{Blind}{" key "}"
        } else {
            Send "{Blind}{LCtrl down}{" key "}{LCtrl up}"
        }
    }

    static ReleaseLogicalAlt() {
        ; Mask and release logical Alt once so repeated word moves/selections while
        ; holding Alt do not flicker Alt or activate app menu bars.
        if GetKeyState("LAlt") || GetKeyState("RAlt") {
            Send "{Blind}{vkE8}"
            if GetKeyState("LAlt")
                Send "{Blind}{LAlt up}"
            if GetKeyState("RAlt")
                Send "{Blind}{RAlt up}"
        }
    }

    static HandleCloseWindow(host, *) {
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
                this.RestoreWinCtrlIfHeld(host)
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
        if GetKeyState("LWin") || GetKeyState("RWin")
            Send "{Blind}{vkE8}"
    }

    static SendTabClose(chord) {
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
                        targets.Push(hwnd)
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
                        targets.Push(hwnd)
                }
            }
            return targets
        }

        for hwnd in WinGetList("ahk_exe " exe) {
            if hwnd = id
                continue
            try {
                if !this.IsProtectedWindow(hwnd) && this.IsClosableAppWindow(hwnd)
                    targets.Push(hwnd)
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

    static IsWordDeleteExcluded() {
        try {
            id := WinActive("A")
            return id ? this.IsWordDeleteExcludedExe(WinGetProcessName(id)) : false
        } catch TargetError {
            return false
        }
    }

    static IsWordDeleteExcludedExe(exe) {
        return this.WordDeleteExcludedExes.Has(StrLower(exe))
    }

    static IsLineDeleteExcluded() {
        try {
            id := WinActive("A")
            if !id
                return true
            exe := WinGetProcessName(id)
            focusedCtrl := ""
            try {
                ctrlHwnd := ControlGetFocus(id)
                if ctrlHwnd
                    focusedCtrl := ControlGetClassNN(ctrlHwnd, id)
            }
            return this.IsLineDeleteExcludedInfo(exe, focusedCtrl)
        } catch TargetError {
            return true
        }
    }

    static IsLineDeleteExcludedInfo(exe, focusedCtrl := "") {
        lowerExe := StrLower(exe)
        if this.WordDeleteExcludedExes.Has(lowerExe) || this.ProtectedExes.Has(lowerExe)
            return true
        if lowerExe = "explorer.exe"
            return !(focusedCtrl ~= "i)^(Edit|RichEdit)")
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
