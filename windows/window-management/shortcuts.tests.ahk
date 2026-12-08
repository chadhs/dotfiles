#Requires AutoHotkey v2.0
#Include moom.ahk

try {
    TestModifiers()
    TestWindowClassification()
    TestClipboardHistoryInput()
    TestCloseAndQuitWindows()
    Shortcuts.Register(Moom)
    FileAppend "Shortcuts modifier matching, classification, clipboard input, close/quit, and hotkey registration passed.`n", "*"
    ExitApp 0
} catch Error as err {
    FileAppend err.Message "`n" err.Stack "`n", "**"
    ExitApp 1
}

TestModifiers() {
    Moom.LWinDown := false
    Moom.RWinDown := false
    Assert !Shortcuts.MatchWinOnly(Moom), "MatchWinOnly should be false when Win is up"
    Moom.LWinDown := true
    Assert Shortcuts.MatchWinOnly(Moom), "MatchWinOnly should be true when LWin is tracked down"
    Assert Moom.Modifiers(Moom.WinPressed(), 1, 0, 1) = 11, "Ctrl+Win+Shift should resolve to 11 for Snipping Tool"
    Assert Moom.Modifiers(Moom.WinPressed(), 0, 1, 0) = 5, "Win+Alt should resolve to 5 for Clipboard History"
    Assert Moom.Modifiers(Moom.WinPressed(), 0, 0, 0) = 1, "Win alone should resolve to 1 for Win+E/W/Q"
    Moom.LWinDown := false
    Moom.RWinDown := true
    Assert Shortcuts.MatchWinOnly(Moom), "MatchWinOnly should be true when RWin is tracked down"
    Moom.RWinDown := false
    Assert !Moom.Bindings()[5].Has("c"), "Win+Alt+C should stay free in Moom for Clipboard History"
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

TestClipboardHistoryInput() {
    clipEvents := Shortcuts.ClipboardHistoryEvents()
    Assert clipEvents.Length >= 6, "ClipboardHistoryEvents should include mask keys and LWin+V"
    Assert clipEvents[-4][1] = 0x5B && clipEvents[-3][1] = 0x56 && clipEvents[-2][1] = 0x56 && clipEvents[-1][1] = 0x5B,
        "ClipboardHistoryEvents should end with LWin+V press and release"
    buf := Shortcuts.BuildKeyInputs(clipEvents, Shortcuts.PowerToysShortcutFlag, &inputSize)
    extraOffset := A_PtrSize = 8 ? 24 : 16
    Assert inputSize = (A_PtrSize = 8 ? 40 : 28) && buf.Size = clipEvents.Length * inputSize,
        "INPUT struct size should match Win32 ABI"
    lastStart := (clipEvents.Length - 4) * inputSize
    Assert NumGet(buf, lastStart, "uint") = 1 && NumGet(buf, lastStart + A_PtrSize, "ushort") = 0x5B && NumGet(buf, lastStart + A_PtrSize + 4, "uint") = 1,
        "LWin event should be extended keydown"
    Assert NumGet(buf, lastStart + extraOffset, "uptr") = 0x101 && NumGet(buf, lastStart + inputSize + extraOffset, "uptr") = 0x101,
        "Events should carry PowerToys shortcut flag 0x101"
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
