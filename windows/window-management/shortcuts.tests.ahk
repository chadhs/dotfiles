#Requires AutoHotkey v2.0
#Include moom.ahk

try {
    TestModifiers()
    TestWinHookRemap()
    TestWindowClassification()
    TestEditingExclusions()
    TestCloseAndQuitWindows()
    Shortcuts.RegisterWinRemap(Moom)
    Shortcuts.Register(Moom)
    Shortcuts.ResetState()
    Shortcuts.UninstallWinHook()
    FileAppend "Shortcuts modifier matching, classification, editing exclusions, close/quit, and hotkey registration passed.`n", "*"
    ExitApp 0
} catch Error as err {
    FileAppend err.Message "`n" err.Stack "`n", "**"
    ExitApp 1
}

TestModifiers() {
    Moom.LWinDown := false
    Moom.RWinDown := false
    Shortcuts.ResetState()

    Assert !Shortcuts.MatchWinOnly(Moom), "MatchWinOnly should be false when Win is up"
    Assert !Shortcuts.MatchWinWithOptionalShift(Moom), "MatchWinWithOptionalShift should be false when Win is up"
    Assert !Shortcuts.MatchWinNavigation(Moom), "MatchWinNavigation should be false when Win is up"

    Moom.LWinDown := true
    Assert Shortcuts.MatchWinOnly(Moom), "MatchWinOnly should be true when LWin is tracked down"
    Assert Shortcuts.MatchWinWithOptionalShift(Moom), "MatchWinWithOptionalShift should be true for LWin"
    Assert Shortcuts.MatchWinNavigation(Moom), "MatchWinNavigation should be true for LWin when Alt-Tab is inactive"

    Shortcuts.AltTabActive := true
    Assert Shortcuts.MatchWinWithOptionalShift(Moom), "Win+Tab should still match while Alt-Tab is active"
    Assert !Shortcuts.MatchWinNavigation(Moom), "Win+Arrow navigation should yield to Alt-Tab grid while Alt-Tab is active"
    Shortcuts.AltTabActive := false

    Assert Moom.Modifiers(Moom.WinPressed(), 1, 0, 1) = 11, "Ctrl+Win+Shift should resolve to 11 for Snipping Tool"
    Assert Moom.Modifiers(Moom.WinPressed(), 0, 1, 0) = 5, "Win+Alt should resolve to 5 for Clipboard History"
    Assert Moom.Modifiers(Moom.WinPressed(), 0, 0, 0) = 1, "Win alone should resolve to 1"
    Assert Moom.Modifiers(Moom.WinPressed(), 0, 0, 1) = 9, "Win+Shift should resolve to 9"
    Moom.LWinDown := false

    Moom.RWinDown := true
    Assert Shortcuts.MatchWinOnly(Moom), "MatchWinOnly should be true when RWin is tracked down"
    Moom.RWinDown := false

    Assert Moom.Modifiers(0, 0, 1, 0) = 4, "Alt alone should resolve to 4 for word moves"
    Assert Moom.Modifiers(0, 0, 1, 1) = 12, "Alt+Shift should resolve to 12 for word selection"
    Assert !Moom.Bindings()[5].Has("c"), "Win+Alt+C should stay free in Moom for Clipboard History"
    for mask in [1, 4, 9, 12]
        Assert !Moom.Bindings().Has(mask), "Shortcut mask " mask " should not collide with Moom bindings"
}

TestWinHookRemap() {
    sent := []
    record(vk, up) => sent.Push(vk ":" (up ? "up" : "down"))

    Moom.LWinDown := false
    Moom.RWinDown := false
    Shortcuts.ResetState()

    Assert Shortcuts.HandleWinKeyEvent(Moom, 0x5B, 0x0100, record), "LWin down should be handled synchronously"
    Assert Moom.LWinDown && Shortcuts.WinHeldCtrl, "LWin down should mark LWinDown and WinHeldCtrl"
    Assert sent.Length = 1 && sent[1] = "162:down", "LWin down should inject LCtrl down synchronously"

    Assert Shortcuts.HandleWinKeyEvent(Moom, 0x5B, 0x0100, record), "LWin auto-repeat should be suppressed"
    Assert sent.Length = 1, "LWin auto-repeat should not re-send LCtrl down"

    Assert Shortcuts.HandleWinKeyEvent(Moom, 0x5B, 0x0101, record), "LWin up should be handled synchronously"
    Assert !Moom.LWinDown && !Shortcuts.WinHeldCtrl, "LWin up should clear LWinDown and WinHeldCtrl"
    Assert sent.Length = 2 && sent[2] = "162:up", "LWin up should inject LCtrl up synchronously"

    sent := []
    Shortcuts.HandleWinKeyEvent(Moom, 0x5B, 0x0100, record)
    Shortcuts.AltTabActive := true
    Shortcuts.WinHeldCtrl := false
    Shortcuts.HandleWinKeyEvent(Moom, 0x5B, 0x0101, record)
    Assert !Shortcuts.AltTabActive && sent.Length = 2 && sent[2] = "164:up", "LWin up during Alt-Tab should release LAlt"
}

TestWindowClassification() {
    Assert Shortcuts.IsProtectedWindowInfo("explorer.exe", "Progman"), "Desktop should be protected"
    Assert Shortcuts.IsProtectedWindowInfo("explorer.exe", "Shell_TrayWnd"), "Taskbar should be protected"
    Assert Shortcuts.IsProtectedWindowInfo("SearchHost.exe", "Windows.UI.Core.CoreWindow"), "SearchHost should be protected"
    Assert !Shortcuts.IsProtectedWindowInfo("explorer.exe", "CabinetWClass"), "File Explorer should not be protected"
    Assert !Shortcuts.IsProtectedWindowInfo("msedge.exe", "Chrome_WidgetWin_1"), "Edge should not be protected"

    Assert Shortcuts.TabCloseShortcutFor("msedge.exe", "Chrome_WidgetWin_1") = "^w", "Edge should close tab with Ctrl+W"
    Assert Shortcuts.TabCloseShortcutFor("T3 Code (Beta).exe", "Chrome_WidgetWin_1") = "^w", "T3 Code should close tab with Ctrl+W"
    Assert Shortcuts.TabCloseShortcutFor("explorer.exe", "CabinetWClass") = "^w", "File Explorer should close tab with Ctrl+W"
    Assert Shortcuts.TabCloseShortcutFor("explorer.exe", "Progman") = "", "Desktop should not have a tab close shortcut"
    Assert Shortcuts.TabCloseShortcutFor("WindowsTerminal.exe", "CASCADIA_HOSTING_WINDOW_CLASS") = "^+w", "Windows Terminal should close tab with Ctrl+Shift+W"
    Assert Shortcuts.TabCloseShortcutFor("emacs.exe", "Emacs") = "", "Emacs should close window instead of sending Ctrl+W"
}

TestEditingExclusions() {
    Assert Shortcuts.IsWordDeleteExcludedExe("WindowsTerminal.exe"), "Terminals should keep native Alt+Backspace"
    Assert Shortcuts.IsWordDeleteExcludedExe("emacs.exe"), "Emacs should keep native Meta+Backspace"
    Assert !Shortcuts.IsWordDeleteExcludedExe("msedge.exe"), "Browsers should map Alt+Backspace to Ctrl+Backspace"
    Assert !Shortcuts.IsWordDeleteExcludedExe("T3 Code (Beta).exe"), "T3 Code should map Alt+Backspace to Ctrl+Backspace"

    Assert Shortcuts.IsLineDeleteExcludedInfo("WindowsTerminal.exe", ""), "Terminals should skip Shift+Home line delete"
    Assert Shortcuts.IsLineDeleteExcludedInfo("emacs.exe", ""), "Emacs should skip Shift+Home line delete"
    Assert Shortcuts.IsLineDeleteExcludedInfo("explorer.exe", "DirectUIHWND3"), "Explorer file lists should skip Shift+Home line delete"
    Assert !Shortcuts.IsLineDeleteExcludedInfo("explorer.exe", "Edit1"), "Explorer rename/address edits should allow Win+Backspace"
    Assert !Shortcuts.IsLineDeleteExcludedInfo("msedge.exe", ""), "Browsers should allow Win+Backspace line delete"
}

TestCloseAndQuitWindows() {
    closedA := 0, closedB := 0
    guiA := Gui("+Resize", "Shortcuts test A")
    guiB := Gui("+Resize", "Shortcuts test B")
    guiA.OnEvent("Close", (*) => (closedA += 1, true))
    guiB.OnEvent("Close", (*) => (closedB += 1, true))
    guiA.Show "NA x40 y40 w260 h160"
    guiB.Show "NA x320 y40 w260 h160"
    try {
        targets := Shortcuts.QuitTargets(guiA.Hwnd)
        Assert targets.Length = 2 && targets[1] = guiA.Hwnd && targets[2] = guiB.Hwnd,
            "QuitTargets should collect both visible fixture windows with active first"

        Shortcuts.CloseWindow(guiA.Hwnd)
        WaitUntil(() => closedA = 1, 500)
        Assert closedA = 1 && closedB = 0, "CloseWindow should close only the targeted window"

        closedA := 0, closedB := 0
        Assert Shortcuts.QuitApp(guiA.Hwnd) = 2, "QuitApp should target both fixture windows"
        WaitUntil(() => closedA = 1 && closedB = 1, 500)
        Assert closedA = 1 && closedB = 1, "QuitApp should send WM_CLOSE to every visible window of the app"
    } finally {
        guiA.Destroy()
        guiB.Destroy()
    }
}

WaitUntil(predicate, timeoutMs) {
    deadline := A_TickCount + timeoutMs
    while !predicate() && A_TickCount < deadline
        Sleep 10
}

Assert(ok, context) {
    if !ok
        throw Error(context)
}
