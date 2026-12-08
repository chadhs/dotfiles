#Requires AutoHotkey v2.0
#Include moom.ahk

try {
    TestGeometry()
    TestWinTracking()
    TestShortcuts()
    TestOmarchyBindings()
    TestWindows()
    Moom.Start(false)
    FileAppend "Moom geometry, window moves, revert, shortcuts, and hotkey registration passed.`n", "*"
    ExitApp 0
} catch Error as err {
    FileAppend err.Message "`n" err.Stack "`n", "**"
    ExitApp 1
}

TestGeometry() {
    work := [-2560, 48, 2560, 1392]
    for action, rect in Map(
        "half-left", [-2560, 48, 1280, 1392], "half-right", [-1280, 48, 1280, 1392],
        "half-top", [-2560, 48, 2560, 696], "half-bottom", [-2560, 744, 2560, 696],
        "narrow-left", [-2560, 48, 1067, 1392], "narrow-right", [-1066, 48, 1066, 1392],
        "wide-left", [-2560, 48, 1494, 1392], "wide-right", [-1493, 48, 1493, 1392],
        "center", [-2133, 48, 1707, 1392], "threequarter", [-2560, 48, 1920, 1392],
        "quarter-tl", [-2560, 48, 1280, 696], "quarter-tr", [-1280, 48, 1280, 696],
        "quarter-bl", [-2560, 744, 1280, 696], "quarter-br", [-1280, 744, 1280, 696],
        "fill", work
    )
        AssertRect Moom.GridRect(work, Moom.Cells[action]), rect, action

    AssertRect Moom.GridRect(work, Moom.Cells["half-left"], 16), [-2544, 64, 1256, 1360], "grid gap"
    AssertRect Moom.Corner([-100, 20, 500, 300], work, 1, 1), [-500, 1140, 500, 300], "size-preserving corner"
    AssertRect Moom.Confine([-3000, 1300, 500, 300], work), [-2560, 1140, 500, 300], "confined move"
    dest := {Work: [0, 0, 1920, 1080], Scale: 1}
    AssertRect Moom.Transfer([-2410, 198, 750, 600], {Work: work, Scale: 1.5}, dest),
        [100, 100, 500, 400], "logical size on a different-scale display"

    bindings := Moom.Bindings()
    Assert bindings[Moom.Modifiers(true, false, true, false)]["left"] = "nudge-left", "Win+Alt+Left"
    Assert bindings[Moom.Modifiers(false, true, true, false)]["left"] = "display-prev", "Ctrl+Alt+Left"
    Assert bindings[Moom.Modifiers(true, true, true, false)]["left"] = "half-left", "Win+Ctrl+Alt+Left"
    Assert bindings[Moom.Modifiers(true, false, true, true)]["left"] = "narrow-left", "Win+Shift+Alt+Left"
    Assert bindings[Moom.Modifiers(true, true, true, true)]["left"] = "wide-left", "Win+Ctrl+Shift+Alt+Left"
}

TestWinTracking() {
    Moom.LWinDown := false
    Moom.RWinDown := false
    Assert !Moom.WinPressed(), "WinPressed should start false when Win keys are up"
    Moom.LWinDown := true
    Assert Moom.WinPressed(), "WinPressed should stay true when PowerToys suppresses LWin"
    Assert Moom.Modifiers(Moom.WinPressed(), 1, 1, 0) = 7, "LWin+Ctrl+Alt should resolve to half-* (7), not display-* (6)"
    Moom.TakeKeyboardPrecedence()
    Assert !Moom.LWinDown && !Moom.RWinDown, "TakeKeyboardPrecedence should clear tracked Win state"
    Moom.LWinDown := true
    Assert Moom.AnyModifierDown(), "AnyModifierDown should detect tracked LWin"
    Assert Moom.Modifiers(Moom.WinPressed(), 1, 0, 1) = 11, "Ctrl+Win+Shift should resolve to 11 for Snipping Tool"
    Assert Moom.Modifiers(Moom.WinPressed(), 0, 0, 0) = 1, "Win alone should resolve to 1 for Outlook archive"
    Moom.LWinDown := false
}

TestShortcuts() {
    Moom.LWinDown := false
    Moom.RWinDown := false
    Assert !Shortcuts.MatchWinOnly(Moom), "MatchWinOnly should be false when Win is up"
    Moom.LWinDown := true
    Assert Shortcuts.MatchWinOnly(Moom), "MatchWinOnly should be true when LWin is tracked down"
    Moom.LWinDown := false
    Moom.RWinDown := true
    Assert Shortcuts.MatchWinOnly(Moom), "MatchWinOnly should be true when RWin is tracked down"
    Moom.RWinDown := false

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

TestOmarchyBindings() {
    lua := FileRead(A_ScriptDir "\..\..\omarchy\hypr\bindings.lua")
    bindings := Moom.Bindings()
    modifiers := Map("SUPER", 1, "CTRL", 2, "ALT", 4, "SHIFT", 8)
    pos := 1, matched := 0, count := 0
    for _, keys in bindings
        count += keys.Count

    while pos := RegExMatch(lua, 'm)^o\.(?:re)?bind\("([^"]+)", "Moom: [^"]+", moom\("([^"]+)"\)', &bind, pos) {
        pos += bind.Len
        parts := StrSplit(bind[1], " + "), mask := 0, key := StrLower(parts.Pop())
        for mod in parts
            mask |= modifiers[mod]
        Assert bindings.Has(mask) && bindings[mask].Has(key) && bindings[mask][key] = bind[2],
            "Windows binding differs from Omarchy: " bind[1]
        matched += 1
    }
    Assert matched > 0 && matched = count, "Moom key count differs from Omarchy"
}

TestWindows() {
    old := DllCall("user32\SetThreadDpiAwarenessContext", "ptr", -4, "ptr")
    Assert old, "Cannot set per-monitor DPI awareness"
    SetWinDelay -1
    fixture := Gui("+Resize", "Moom test window")
    fixture.Add "Text",, "Temporary window for the Moom geometry test."
    fixture.Show "NA w440 h260"
    try {
        id := fixture.Hwnd
        displays := Moom.Monitors()
        Assert displays.Length >= 1, "No displays found"
        for display in displays {
            area := display.Work
            Moom.Move id, [area[1] + 100, area[2] + 100, 550, 320]
            before := Moom.WindowFrame(id)
            Assert Moom.WindowMonitor(id) = display.Handle, "Fixture on wrong display"

            for action in ["half-left", "half-right", "center", "fill"] {
                Assert Moom.Apply(id, action), "Failed to apply " action
                AssertRect Moom.WindowFrame(id), Moom.GridRect(area, Moom.Cells[action]), action
                Assert Moom.Apply(id, "revert"), "Revert " action
                AssertRect Moom.WindowFrame(id), before, "Restore prior frame"
            }
            Assert Moom.Apply(id, "nudge-right"), "Failed to nudge right"
            AssertRect Moom.WindowFrame(id), [before[1] + Round(50 * display.Scale), before[2], before[3], before[4]],
                "DPI-scaled nudge"
            Assert Moom.Apply(id, "corner-br"), "Failed to move to corner"
            AssertRect Moom.WindowFrame(id), Moom.Corner(before, area, 1, 1), "Corner preserves size"

            WinMaximize id
            Assert Moom.Apply(id, "half-left"), "Place a maximized window"
            Assert WinGetMinMax(id) = 0, "Placement should leave a normal window"
            Assert Moom.Apply(id, "revert"), "Revert to maximized"
            Assert WinGetMinMax(id) = 1, "Revert should restore maximized state"
            WinRestore id
        }
        if displays.Length > 1 {
            Assert Moom.WindowMonitor(id) = displays[-1].Handle, "Fixture on last monitor"
            Assert Moom.Apply(id, "display-next"), "Move to next monitor"
            Assert Moom.WindowMonitor(id) = displays[1].Handle, "Next monitor wraps to first"
            Assert Moom.Apply(id, "display-prev"), "Move to previous monitor"
            Assert Moom.WindowMonitor(id) = displays[-1].Handle, "Previous monitor wraps to last"
            Assert Moom.Apply(id, "revert"), "Revert monitor move"
            Assert Moom.WindowMonitor(id) = displays[1].Handle, "Revert should restore prior monitor"
        }
        FileAppend "Displays tested: " displays.Length "`n", "*"
    } finally {
        fixture.Destroy()
        DllCall("user32\SetThreadDpiAwarenessContext", "ptr", old, "ptr")
    }
}

Assert(ok, context) {
    if !ok
        throw Error(context)
}

AssertRect(actual, expected, context) {
    FormatRect(rect) => Format("({1}, {2}, {3}, {4})", rect*)
    Assert Moom.SameRect(actual, expected), context ": wanted " FormatRect(expected) ", got " FormatRect(actual)
}
