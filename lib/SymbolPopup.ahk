/************************************************************************
 * @description Symbols on a Popup
 * @author Melo (melo@meloprofessional.com), PJ
 * @date 2026/12/15
 * @version 1.4.0
 ***********************************************************************/

if !IsSet(Snippets) {
    global Snippets := { SymbolPopup: true }
} else if !Snippets.HasOwnProp("SymbolPopup") {
    Snippets.SymbolPopup := true
}

; ==============================================================================
; 1. SYMBOL POPUP HOTKEY TRIGGERS (ACTIVE WHILE POPUP IS OPEN)
; ==============================================================================

#HotIf (SymbolPopupManager.IsEnabled() && SymbolPopupManager.isOpen)
Left:: SymbolPopupManager.MoveHighlight(-1)
Right:: SymbolPopupManager.MoveHighlight(1)
Enter::
NumpadEnter:: SymbolPopupManager.ConfirmSelection()
Escape:: SymbolPopupManager.Close()
~*LButton::
~*RButton::
~*MButton:: SymbolPopupManager.HandleMouseClick()
#HotIf

; ==============================================================================
; 2. SYMBOL POPUP MANAGER CLASS (OPTION 2: INPUTHOOK SUPPRESSION ON HOLD)
; ==============================================================================

class SymbolPopupManager {

    ; CUSTOM SETTINGS
    static holdDelayMs := 250
    static offsetX := 0          ; shift from caret center (+ right, - left)
    static gapAbove := 15        ; gap between caret and popup when shown above
    static gapBelowCaret := 30   ; gap below the caret when shown below
    static gapBelowMouse := 30   ; same, when no caret is found (mouse fallback)
    static edgeMargin := 10      ; minimum distance from the screen edges

	; SCRIPT ENVIRONMENT
    static popupGui := 0
    static cells := []
    static currentIndex := 1
    static isOpen := false
    static currentTheme := ""
    static lastHKL := 0
    static heldVK := 0
    static heldKeyNum := ""
    static heldIndex := 0
    static suppressedKeySpec := ""
    static initialCharTyped := false
    static targetHwnd := 0
    static hook := 0
    static hookStarted := false
    static _showFn := ObjBindMethod(SymbolPopupManager, "ShowFromTimer")

    static items := [
        {num: "1", sym: "!"},
        {num: "2", sym: "@"},
        {num: "3", sym: "#"},
        {num: "4", sym: "$"},
        {num: "5", sym: "%"},
        {num: "6", sym: "^"},
        {num: "7", sym: "&"},
        {num: "8", sym: "*"},
        {num: "9", sym: "("},
        {num: "0", sym: ")"}
    ]

    static themes := {
        Dark: {
            Bg: "1E1E1E",
            CellBg: "2D2D30",
            SymText: "FFFFFF",
            NumText: "999999",
            ActiveBg: "0078D4",
            ActiveSym: "FFFFFF",
            ActiveNum: "E0E0E0"
        },
        Light: {
            Bg: "F3F3F3",
            CellBg: "FFFFFF",
            SymText: "1A1A1A",
            NumText: "666666",
            ActiveBg: "0067C0",
            ActiveSym: "FFFFFF",
            ActiveNum: "E6F2FA"
        }
    }

    static __New() {
        this._InitHook()
        if this.IsEnabled()
            this.EnsureStarted()
    }

    static IsEnabled() {
        enabled := IsSet(Snippets) && Snippets.HasOwnProp("SymbolPopup") && Snippets.SymbolPopup
        if !enabled {
            this._ClearSuppression()
            this._CancelHoldState()
            if this.isOpen
                this.Close()
            if this.hookStarted {
                this.hook.Stop()
                this.hookStarted := false
            }
        } else {
            this.EnsureStarted()
        }
        return enabled
    }

    static _InitHook() {
        if this.hook
            return
        this.hook := InputHook("V L0")
        this.hook.KeyOpt("{All}", "N")
        this.hook.OnKeyDown := ObjBindMethod(SymbolPopupManager, "_OnKeyDown")
        this.hook.OnKeyUp := ObjBindMethod(SymbolPopupManager, "_OnKeyUp")
    }

    static EnsureStarted() {
        this._InitHook()
        if !this.hookStarted {
            this.hook.Start()
            this.hookStarted := true
        }
    }

    static _ClearSuppression() {
        if (this.suppressedKeySpec != "" && this.hook) {
            try this.hook.KeyOpt(this.suppressedKeySpec, "-S")
        }
        this.suppressedKeySpec := ""
    }

    static _CancelHoldState() {
        SetTimer(this._showFn, 0)
        this.heldVK := 0
        this.heldKeyNum := ""
        this.heldIndex := 0
        this.initialCharTyped := false
    }

    static _VkToIndex(vk) {
        if (vk >= 0x31 && vk <= 0x39)
            return vk - 0x30
        if (vk = 0x30)
            return 10
        return 0
    }

    static _OnKeyDown(ih, vk, sc, *) {
        if !this.IsEnabled()
            return

        ; Auto-repeat of currently held number key
        if (vk = this.heldVK) {
            ; Once popup is open, repeats are suppressed via KeyOpt("+S")
            return
        }

        index := this._VkToIndex(vk)

        ; If popup is already open and user presses another number key, jump highlight
        if (this.isOpen && index > 0) {
            this.currentIndex := index
            this.UpdateHighlight()
            return
        }

        ; Any other key or fast combo (like Shift+9 then Shift+0) cancels pending hold
        this._ClearSuppression()
        this._CancelHoldState()
        if this.isOpen
            this.Close()

        otherMods := GetKeyState("Ctrl") || GetKeyState("Alt") || GetKeyState("LWin") || GetKeyState("RWin")
        if (index > 0 && GetKeyState("Shift") && !otherMods) {
            this.heldVK := vk
            this.heldKeyNum := this.items[index].num
            this.heldIndex := index
            this.initialCharTyped := true
            this.targetHwnd := WinExist("A")
            SetTimer(this._showFn, -this.holdDelayMs)
        }
    }

    static _OnKeyUp(ih, vk, *) {
        if !this.IsEnabled()
            return
        if (vk = this.heldVK) {
            this._ClearSuppression()
            SetTimer(this._showFn, 0)
            this.heldVK := 0
            this.heldKeyNum := ""
            this.heldIndex := 0
        }
    }

    static ShowFromTimer() {
        if !this.IsEnabled() || !this.heldVK || (this.heldKeyNum = "")
            return

        if !GetKeyState(this.heldKeyNum, "P") {
            this._ClearSuppression()
            this._CancelHoldState()
            return
        }

        keySpec := Format("{{}vk{:02X}{}}", this.heldVK)
        this._ClearSuppression()
        this.suppressedKeySpec := keySpec
        this.hook.KeyOpt(keySpec, "+S")

        this.Show(this.heldIndex)
    }

    static HandleMouseClick() {
        if !this.IsEnabled() || !this.isOpen
            return
        MouseGetPos(, , &win)
        if (this.popupGui && win != this.popupGui.Hwnd)
            this.Close()
    }

    ; Queries Windows for the exact Shift+1..0 characters on the active keyboard layout
    static RefreshLayoutSymbols(force := false) {
        hkl := 0
        try {
            hwnd := this.targetHwnd ? this.targetHwnd : WinGetID("A")
            tid := DllCall("user32\GetWindowThreadProcessId", "Ptr", hwnd, "Ptr", 0, "UInt")
            hkl := DllCall("user32\GetKeyboardLayout", "UInt", tid, "Ptr")
        } catch {
            return
        }

        if (!hkl || (!force && hkl = this.lastHKL))
            return
        this.lastHKL := hkl

        keyState := Buffer(256, 0)
        NumPut("UChar", 0x80, keyState, 0x10) ; VK_SHIFT

        for index, item in this.items {
            vk := Ord(item.num)
            sc := DllCall("user32\MapVirtualKeyEx", "UInt", vk, "UInt", 0, "Ptr", hkl, "UInt")
            outBuf := Buffer(16, 0)

            ; Flag 0x4 prevents altering dead-key state
            res := DllCall("user32\ToUnicodeEx", "UInt", vk, "UInt", sc, "Ptr", keyState, "Ptr", outBuf, "Int", 8, "UInt", 0x4, "Ptr", hkl, "Int")

            if (res != 0) {
                ch := StrGet(outBuf, Abs(res), "UTF-16")
                if (ch != "") {
                    item.sym := ch
                    if (this.cells.Length >= index) {
                        this.cells[index].symCtrl.Value := ch
                    }
                }
            }
        }
    }

    static BuildGui() {
        this.popupGui := Gui("+AlwaysOnTop -Caption +ToolWindow +Border +E0x08000000")
        this.popupGui.MarginX := 6
        this.popupGui.MarginY := 6
        this.cells := []

        for index, item in this.items {
            xPos := 6 + (index - 1) * 44

            this.popupGui.SetFont("s13 Bold", "Segoe UI")
            symCtrl := this.popupGui.Add("Text", Format("x{} y6 w40 h24 Center +0x200 +0x80", xPos), item.sym)

            this.popupGui.SetFont("s8 Norm", "Segoe UI")
            numCtrl := this.popupGui.Add("Text", Format("x{} y30 w40 h16 Center +0x200 +0x80", xPos), item.num)

            symCtrl.OnEvent("Click", this.ClickSelect.Bind(this, index))
            numCtrl.OnEvent("Click", this.ClickSelect.Bind(this, index))

            this.cells.Push({symCtrl: symCtrl, numCtrl: numCtrl})
        }
    }

    static GetSystemTheme() {
        try {
            isLight := RegRead("HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize", "AppsUseLightTheme")
            theme := (isLight = 1) ? this.themes.Light.Clone() : this.themes.Dark.Clone()
        } catch {
            theme := this.themes.Dark.Clone()
        }

        accentHex := this.GetWindowsAccentColor()
        if (accentHex != "") {
            theme.ActiveBg := accentHex
        }
        return theme
    }

    static GetWindowsAccentColor() {
        try {
            abgr := RegRead("HKEY_CURRENT_USER\Software\Microsoft\Windows\DWM", "AccentColor")
            r := abgr & 0xFF
            g := (abgr >> 8) & 0xFF
            b := (abgr >> 16) & 0xFF
            return Format("{:02X}{:02X}{:02X}", r, g, b)
        } catch {
            return ""
        }
    }

    static _GetMonitorBounds(x, y) {
        count := MonitorGetCount()
        loop count {
            MonitorGetWorkArea(A_Index, &left, &top, &right, &bottom)
            if (x >= left && x <= right && y >= top && y <= bottom)
                return {left: left, top: top, right: right, bottom: bottom}
        }
        primary := MonitorGetPrimary()
        MonitorGetWorkArea(primary, &left, &top, &right, &bottom)
        return {left: left, top: top, right: right, bottom: bottom}
    }

    static Show(startIndex) {
        if (!this.popupGui)
            this.BuildGui()

        this.RefreshLayoutSymbols()
        this.currentTheme := this.GetSystemTheme()
        this.popupGui.BackColor := this.currentTheme.Bg

        this.currentIndex := startIndex
        this.UpdateHighlight()

        prevCaret := A_CoordModeCaret
        prevMouse := A_CoordModeMouse
        CoordMode("Caret", "Screen")
        CoordMode("Mouse", "Screen")

        if (CaretGetPos(&targetX, &targetY)) {
            yOffsetBelow := this.gapBelowCaret
        } else {
            MouseGetPos(&targetX, &targetY)
            yOffsetBelow := this.gapBelowMouse
        }

        CoordMode("Caret", prevCaret)
        CoordMode("Mouse", prevMouse)

        mon := this._GetMonitorBounds(targetX, targetY)

        ; Caret and monitor coords are real pixels, but AHK scales the GUI size
        ; by the DPI factor. Scale every size and offset the same way.
        scale := A_ScreenDPI / 96
        baseW := 452, baseH := 54                  ; layout size at 100%
        guiW := Round(baseW * scale)               ; real size on screen
        guiH := Round(baseH * scale)
        margin := Round(this.edgeMargin * scale)
        gap := Round(this.gapAbove * scale)

        cellX := Round((6 + (startIndex - 1) * 44 + 20) * scale)   ; center of the starting cell (layout from BuildGui)
        posX := Min(Max(mon.left + margin, targetX - cellX + Round(this.offsetX * scale)), mon.right - guiW - margin)
        aboveY := targetY - guiH - gap
        belowY := targetY + Round(yOffsetBelow * scale)
        posY := (aboveY < mon.top + margin) ? Min(belowY, mon.bottom - guiH - margin) : aboveY

        this.popupGui.Show(Format("x{} y{} w{} h{} NoActivate", posX, posY, baseW, baseH))
        this.isOpen := true
    }

    static UpdateHighlight() {
        for index, cell in this.cells {
            if (index = this.currentIndex) {
                cell.symCtrl.Opt(Format("Background{} c{}", this.currentTheme.ActiveBg, this.currentTheme.ActiveSym))
                cell.numCtrl.Opt(Format("Background{} c{}", this.currentTheme.ActiveBg, this.currentTheme.ActiveNum))
            } else {
                cell.symCtrl.Opt(Format("Background{} c{}", this.currentTheme.CellBg, this.currentTheme.SymText))
                cell.numCtrl.Opt(Format("Background{} c{}", this.currentTheme.CellBg, this.currentTheme.NumText))
            }
            cell.symCtrl.Redraw()
            cell.numCtrl.Redraw()
        }
    }

    static MoveHighlight(delta) {
        total := this.items.Length
        newIndex := this.currentIndex + delta
        if (newIndex < 1)
            newIndex := total
        else if (newIndex > total)
            newIndex := 1

        this.currentIndex := newIndex
        this.UpdateHighlight()
    }

    static ClickSelect(index, *) {
        this.currentIndex := index
        this.ConfirmSelection()
    }

    static ConfirmSelection() {
        selectedChar := this.items[this.currentIndex].sym
        shouldReplaceOne := this.initialCharTyped
        win := this.targetHwnd
        this.Close()
        this._ClearSuppression()
        this._CancelHoldState()

        if (win && WinActive(win) && shouldReplaceOne)
            Send("{BS 1}{Text}" selectedChar)
        else
            Send("{Text}" selectedChar)
    }

    static Close() {
        if (this.popupGui)
            this.popupGui.Hide()
        this.isOpen := false
        this._ClearSuppression()
        this.initialCharTyped := false
    }
}