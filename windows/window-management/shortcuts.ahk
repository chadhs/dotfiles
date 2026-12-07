#Requires AutoHotkey v2.0

if A_LineFile = A_ScriptFullPath
    throw Error("Run moom.ahk instead; it loads shortcuts.ahk with shared modifier tracking.")

class Shortcuts {
    static Register(host) {
        ; Ctrl+Win+Shift+4 launches Snipping Tool directly via URI so PowerToys cannot interfere.
        HotIf host.Match.Bind(host, 11, false)
        Hotkey "*^+4", this.HandleSnippingTool.Bind(this)

        ; Win+E archives the selected email in Outlook. Use *e so repeated presses
        ; while holding Left Win still match after Send "{Backspace}" releases LCtrl.
        HotIf this.MatchOutlookArchive.Bind(this, host)
        Hotkey "*e", this.HandleOutlookArchive.Bind(this)
    }

    static MatchOutlookArchive(host, *) {
        if !(host.LWinDown || host.RWinDown)
            return false
        if !(WinActive("ahk_exe OUTLOOK.EXE") || WinActive("ahk_exe olk.exe"))
            return false
        return host.Modifiers(true, GetKeyState("Ctrl", "P"),
            GetKeyState("Alt", "P"), GetKeyState("Shift", "P")) = 1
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
}
