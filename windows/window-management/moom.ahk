#Requires AutoHotkey v2.0
#SingleInstance Force
#Include shortcuts.ahk

if A_LineFile = A_ScriptFullPath {
    if A_Args.Length > 1 || (A_Args.Length = 1 && A_Args[1] != "--notepad-only")
        throw Error("Usage: moom.ahk [--notepad-only]")
    Moom.Start(A_Args.Length = 1)
}

class Moom {
    static Gap := 0  ; Logical pixels. Fill always uses the entire work area.
    static Nudge := 50
    static Last := false
    static LWinDown := false
    static RWinDown := false
    static KbmPid := 0
    static ReconnectFn := false

    ; Grid boundaries are zero-based: left, top, right, bottom.
    static Cells := Map(
        "half-left", [0, 0, 6, 8], "half-right", [6, 0, 12, 8],
        "half-top", [0, 0, 12, 4], "half-bottom", [0, 4, 12, 8],
        "narrow-left", [0, 0, 5, 8], "narrow-right", [7, 0, 12, 8],
        "wide-left", [0, 0, 7, 8], "wide-right", [5, 0, 12, 8],
        "center", [2, 0, 10, 8], "threequarter", [0, 0, 9, 8],
        "quarter-tl", [0, 0, 6, 4], "quarter-tr", [6, 0, 12, 4],
        "quarter-bl", [0, 4, 6, 8], "quarter-br", [6, 4, 12, 8],
        "fill", [0, 0, 12, 8]
    )
    static Corners := Map("corner-tl", [0, 0], "corner-tr", [1, 0],
        "corner-bl", [0, 1], "corner-br", [1, 1])
    static Nudges := Map("nudge-left", [-1, 0], "nudge-right", [1, 0],
        "nudge-up", [0, -1], "nudge-down", [0, 1])

    static Start(notepadOnly) {
        SetWinDelay -1
        try ProcessSetPriority "High"
        A_MenuMaskKey := "vkE8"
        A_IconTip := notepadOnly ? "Moom keys for Windows (Notepad trial)" : "Moom keys for Windows"

        ; Track physical Win key edges directly so Moom and Shortcuts keep Win
        ; separate from physical Ctrl even while Win is remapped to LCtrl.
        if notepadOnly {
            HotIf
            Hotkey "~*LWin", (*) => (this.LWinDown := true), "P1"
            Hotkey "~*LWin up", (*) => (this.LWinDown := false), "P1"
            Hotkey "~*RWin", (*) => (this.RWinDown := true), "P1"
            Hotkey "~*RWin up", (*) => (this.RWinDown := false), "P1"
        } else {
            Shortcuts.RegisterWinRemap(this)
        }

        for mods, bindings in this.Bindings() {
            HotIf this.Match.Bind(this, mods, notepadOnly)
            for key, action in bindings
                Hotkey "*!" key, this.Handle.Bind(this, action, key)
        }
        if !notepadOnly
            Shortcuts.Register(this)
        HotIf
        this.TakeKeyboardPrecedence()
        this.KbmPid := ProcessExist("PowerToys.KeyboardManagerEngine.exe")
        this.ReconnectFn := this.ReconnectIfIdle.Bind(this)
        ; Reclaim top hook order after boot or if another hook engine starts.
        SetTimer this.WatchPowerToys.Bind(this), 2500
        this.ScheduleReconnect(5000)
        A_TrayMenu.Add("Reconnect keyboard shortcuts", (*) => this.TakeKeyboardPrecedence())
    }

    static TakeKeyboardPrecedence() {
        this.LWinDown := false
        this.RWinDown := false
        Shortcuts.ResetState()
        InstallKeybdHook true, true
        Shortcuts.ReinstallWinHook()
    }

    static WatchPowerToys() {
        pid := ProcessExist("PowerToys.KeyboardManagerEngine.exe")
        if pid != this.KbmPid {
            this.KbmPid := pid
            if pid
                this.ScheduleReconnect(1500)
        }
    }

    static ScheduleReconnect(delayMs) {
        if this.ReconnectFn
            SetTimer this.ReconnectFn, -delayMs
    }

    static ReconnectIfIdle() {
        if this.AnyModifierDown() {
            this.ScheduleReconnect(500)
            return
        }
        this.TakeKeyboardPrecedence()
    }

    static AnyModifierDown() {
        return this.WinPressed() || GetKeyState("Ctrl", "P") || GetKeyState("Alt", "P") || GetKeyState("Shift", "P")
    }

    static Bindings() {
        ; Modifier bits: Win=1, Ctrl=2, Alt=4, Shift=8.
        return Map(
            5, Map("left", "nudge-left", "right", "nudge-right", "up", "nudge-up", "down", "nudge-down",
                "q", "corner-tl", "w", "corner-tr", "z", "corner-bl", "x", "corner-br"),
            6, Map("left", "display-prev", "right", "display-next"),
            7, Map("left", "half-left", "right", "half-right", "up", "half-top", "down", "half-bottom",
                "q", "quarter-tl", "w", "quarter-tr", "z", "quarter-bl", "x", "quarter-br",
                "m", "center", "b", "threequarter", "f", "fill", "r", "revert"),
            13, Map("left", "narrow-left", "right", "narrow-right"),
            15, Map("left", "wide-left", "right", "wide-right")
        )
    }

    static Match(mods, notepadOnly, *) {
        if notepadOnly && !WinActive("ahk_exe notepad.exe")
            return false
        return this.Modifiers(this.WinPressed(), GetKeyState("Ctrl", "P"),
            GetKeyState("Alt", "P"), GetKeyState("Shift", "P")) = mods
    }

    static WinPressed() => this.LWinDown || this.RWinDown || GetKeyState("LWin", "P") || GetKeyState("RWin", "P")

    static Modifiers(win, ctrl, alt, shift) => win + 2 * ctrl + 4 * alt + 8 * shift

    static Handle(action, key, *) {
        static hideError := () => ToolTip()
        try {
            id := WinActive("A")
            if id && !(WinGetClass(id) ~= "^(Progman|WorkerW|Shell_TrayWnd|Shell_SecondaryTrayWnd)$")
                this.Apply(id, action)
        } catch TargetError {
            return  ; The window closed before we could move it.
        } catch Error as err {
            ToolTip "Moom: " err.Message
            SetTimer hideError, -2500
        } finally {
            ; Only nudges repeat while the key is held, as in Omarchy.
            if !this.Nudges.Has(action)
                KeyWait key
        }
    }

    static Apply(id, action) {
        ; WinGetPos, GetMonitorInfo and DWM must all use physical pixels.
        oldDpi := DllCall("user32\SetThreadDpiAwarenessContext", "ptr", -4, "ptr")
        if !oldDpi
            throw OSError()
        try return this.ApplyPhysical(id, action)
        finally DllCall("user32\SetThreadDpiAwarenessContext", "ptr", oldDpi, "ptr")
    }

    static ApplyPhysical(id, action) {
        pid := WinGetPID(id)
        state := WinGetMinMax(id)
        if state = -1 || DllCall("user32\IsHungAppWindow", "ptr", id, "int")
            return false

        if action = "revert" {
            last := this.Last
            if !last || last.Id != id || last.Pid != pid
                return false
            if state = 1
                WinRestore id
            rect := last.Rect
            ; A monitor may have been unplugged since the placement.
            info := this.MonitorInfo(last.Monitor)
            if !info
                rect := this.Confine(rect, this.MonitorInfo(this.WindowMonitor(id)).Work, true)
            this.Move(id, rect)
            if last.Maximized
                WinMaximize id
            this.Last := false
            return true
        }

        monitor := this.WindowMonitor(id)
        source := this.MonitorInfo(monitor)
        transfer := action = "display-prev" || action = "display-next"
        if transfer {
            destination := this.NextMonitor(monitor, action = "display-next" ? 1 : -1)
            if !destination
                return false
        }

        if state = 1
            WinRestore id
        before := this.WindowFrame(id)
        if transfer {
            target := this.Transfer(before, source, destination)
        } else if this.Cells.Has(action) {
            gap := action = "fill" ? 0 : Round(this.Gap * source.Scale)
            target := this.GridRect(source.Work, this.Cells[action], gap)
        } else if this.Corners.Has(action) {
            target := this.Corner(before, source.Work, this.Corners[action]*)
        } else {
            dx := this.Nudges[action][1] * Round(this.Nudge * source.Scale)
            dy := this.Nudges[action][2] * Round(this.Nudge * source.Scale)
            target := this.Confine([before[1] + dx, before[2] + dy, before[3], before[4]], source.Work)
        }

        if state = 0 && this.SameRect(before, target)
            return false
        try {
            this.Move(id, target)
            if transfer && source.Scale != destination.Scale
                this.Move(id, target)  ; Recalculate borders after the DPI change.
        } catch Error as err {
            if state = 1
                try WinMaximize id
            throw err
        }
        if state = 1 && transfer
            WinMaximize id
        this.Last := {Id: id, Pid: pid, Monitor: monitor, Rect: before, Maximized: state = 1}
        return true
    }

    static GridRect(work, cells, gap := 0) {
        x := work[1] + gap, y := work[2] + gap
        w := work[3] - 2 * gap, h := work[4] - 2 * gap
        a := cells[1], b := cells[2], c := cells[3], d := cells[4]
        gutter := Floor(gap / 2)
        left := x + Ceil(w * a / 12) + (a > 0 ? gutter : 0)
        top := y + Ceil(h * b / 8) + (b > 0 ? gutter : 0)
        right := x + Ceil(w * c / 12) - (c < 12 ? gutter : 0)
        bottom := y + Ceil(h * d / 8) - (d < 8 ? gutter : 0)
        return [left, top, right - left, bottom - top]
    }

    static Corner(rect, work, right, bottom) {
        return [work[1] + (right ? Max(0, work[3] - rect[3]) : 0),
            work[2] + (bottom ? Max(0, work[4] - rect[4]) : 0), rect[3], rect[4]]
    }

    static Confine(rect, work, shrink := false) {
        w := shrink ? Min(rect[3], work[3]) : rect[3]
        h := shrink ? Min(rect[4], work[4]) : rect[4]
        return [Max(work[1], Min(rect[1], work[1] + work[3] - w)),
            Max(work[2], Min(rect[2], work[2] + work[4] - h)), w, h]
    }

    static Transfer(rect, source, destination) {
        a := source.Work, b := destination.Work, ratio := destination.Scale / source.Scale
        return this.Confine([b[1] + Round((rect[1] - a[1]) * ratio), b[2] + Round((rect[2] - a[2]) * ratio),
            Round(rect[3] * ratio), Round(rect[4] * ratio)], b, true)
    }

    static SameRect(a, b) => a[1] = b[1] && a[2] = b[2] && a[3] = b[3] && a[4] = b[4]

    static WindowMonitor(id) => DllCall("user32\MonitorFromWindow", "ptr", id, "uint", 2, "ptr")

    static MonitorInfo(handle) {
        buf := Buffer(40, 0)
        NumPut "uint", buf.Size, buf
        if !DllCall("user32\GetMonitorInfoW", "ptr", handle, "ptr", buf, "int")
            return false
        scale := 100
        DllCall("shcore\GetScaleFactorForMonitor", "ptr", handle, "int*", &scale, "int")
        return {Handle: handle, X: NumGet(buf, 4, "int"), Y: NumGet(buf, 8, "int"),
            Work: this.RectFromBuffer(buf, 20), Scale: Max(1, scale) / 100}
    }

    static Monitors() {
        monitors := []
        collect := CallbackCreate((handle, *) => this.InsertMonitor(monitors, this.MonitorInfo(handle)), "", 4)
        try {
            if !DllCall("user32\EnumDisplayMonitors", "ptr", 0, "ptr", 0, "ptr", collect, "ptr", 0, "int")
                throw OSError()
        } finally CallbackFree collect
        return monitors
    }

    static InsertMonitor(monitors, info) {
        if !info
            return 1
        for i, other in monitors {
            if info.X < other.X || (info.X = other.X && info.Y < other.Y) {
                monitors.InsertAt i, info
                return 1
            }
        }
        monitors.Push info
        return 1
    }

    static NextMonitor(handle, step) {
        monitors := this.Monitors()
        if monitors.Length < 2
            return false
        for i, monitor in monitors
            if monitor.Handle = handle
                return monitors[Mod(i - 1 + step + monitors.Length, monitors.Length) + 1]
        return false
    }

    static RectFromBuffer(buf, offset := 0) {
        x := NumGet(buf, offset, "int"), y := NumGet(buf, offset + 4, "int")
        return [x, y, NumGet(buf, offset + 8, "int") - x, NumGet(buf, offset + 12, "int") - y]
    }

    static WindowFrame(id, &outer?) {
        WinGetPos &x, &y, &w, &h, id
        outer := [x, y, w, h]
        buf := Buffer(16, 0)
        if DllCall("dwmapi\DwmGetWindowAttribute", "ptr", id, "uint", 9, "ptr", buf, "uint", buf.Size, "int") = 0 {
            visible := this.RectFromBuffer(buf)
            if visible[3] > 0 && visible[4] > 0
                return visible
        }
        return outer
    }

    static Move(id, rect) {
        visible := this.WindowFrame(id, &outer)
        if this.SameRect(visible, rect)
            return
        ; WinMove sizes the invisible resize border as well as the visible frame.
        x := rect[1] + outer[1] - visible[1], y := rect[2] + outer[2] - visible[2]
        if rect[3] = visible[3] && rect[4] = visible[4]
            WinMove x, y,,, id
        else
            WinMove x, y, rect[3] + outer[3] - visible[3], rect[4] + outer[4] - visible[4], id
    }
}
