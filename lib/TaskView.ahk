/************************************************************************
 * @description Snap Drag & Resize (High Refresh Rate Optimized)
 * @author Melo (melo@meloprofessional.com)
 * @date 2026/12/15
 * @version 1.0.0
 ***********************************************************************/

#Requires AutoHotkey v2.0

global TaskViewExclusionProcess := [
    "blender.exe",
    "acad.exe"
]

global TaskViewDoubleClickWindow := 300
global TaskViewLastMiddleClickTime := 0

if !IsSet(Snippets) {
    Snippets := {
        TaskView: true,
        SnapWindow: false,
        KDE_Drag: false
    }
} else if !Snippets.HasOwnProp("TaskView") {
    Snippets.TaskView := true
}

TaskViewTryTrigger() {
    global TaskViewLastMiddleClickTime, TaskViewDoubleClickWindow
    currentTime := A_TickCount

    if (currentTime - TaskViewLastMiddleClickTime <= TaskViewDoubleClickWindow) {
        TaskViewLastMiddleClickTime := 0
        if IsTaskViewExcluded()
            return false
        KeyWait "MButton"
        Send "{Blind}{LWin down}{Tab}{LWin up}"
		SoundPlayWin(A_ScriptDir "\assets\audios\whoosh.wav")
        return true
    }

    TaskViewLastMiddleClickTime := currentTime
    return false
}

IsTaskViewExcluded() {
    global TaskViewExclusionProcess
    for exeName in TaskViewExclusionProcess {
        if WinActive("ahk_exe " exeName)
            return true
    }
    return false
}

; Case 1: Only TaskView is active (SnapWindow and KDE_Drag are both off)
#HotIf Snippets.TaskView && !(Snippets.SnapWindow || Snippets.KDE_Drag)
~MButton:: {
    TaskViewTryTrigger()
}
#HotIf

#HotIf Snippets.TaskView && !WinActive("ahk_class XamlExplorerHostIslandWindow")
~#Tab::{
	SoundPlayWin(A_ScriptDir "\assets\audios\whoosh.wav")
	}
#HotIf