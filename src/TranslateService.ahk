; Google text & image translation requests, polling, consent, language/hotkey options, and translation popup.
; Function-only module (no auto-execute code) included by src/ClipOCR-Pro.ahk.

/**
 * 플로팅 창의 우클릭 메뉴에서 특정 타겟 언어를 선택하여 구글 이미지 번역을 실행하는 함수
 * Triggers Google Image Translation with a user-selected target language from the context menu.
 * @param {String} targetLang - 타겟 언어 코드 (ko, en, pl 등) / Target language code
 * @returns {None}
 */
GoogleImageTranslate(targetLang) {
    global RightClickedHwnd, CLIPBOARD_OP_IN_PROGRESS
    if !ClipWins.Has(RightClickedHwnd)
        return
    if !IsTextTranslateLangSupported(targetLang)
        targetLang := "ko"
    if !EnsureTranslationConsent()
        return
    if CLIPBOARD_OP_IN_PROGRESS {
        ToolTip("⚠️ 다른 클립보드 작업이 진행 중입니다. 잠시 후 다시 시도하세요.`r`n⚠️ The clipboard is busy. Try again in a moment.")
        SetTimer(() => ToolTip(), -3000)
        return
    }

    ; A second translation within the restore delay keeps the user's original clipboard, not the first image.
    pending := PendingImagePaste()
    SetTimer(RestoreImagePasteClipboard, 0)
    if (IsObject(pending.backup) && DllCall("GetClipboardSequenceNumber", "UInt") == pending.seq) {
        clipBackup := pending.backup, backupSeq := pending.seq
    } else {
        pending.backup := ""
        ; The number must not move during the backup. Reading may render delayed data once, so try again.
        loop 3 {
            backupSeq := DllCall("GetClipboardSequenceNumber", "UInt")
            clipBackup := SafeClipboardBackup()
        } until DllCall("GetClipboardSequenceNumber", "UInt") == backupSeq
    }
    if !clipBackup.ok {
        ToolTip("⚠️ 클립보드를 백업하지 못했습니다.`r`n⚠️ Could not back up clipboard.")
        SetTimer(() => ToolTip(), -3000)
        return
    }

    pBitmap := ClipWins[RightClickedHwnd].pBitmap
    imageSeq := 0
    cleared := false
    try {
        SetBitmapToClipboardLossless(pBitmap, &imageSeq, backupSeq, &cleared) ; throws when the clipboard cannot be written
        if !imageSeq
            throw Error("Clipboard changed")
        pending.backup := clipBackup, pending.seq := imageSeq, pending.tries := 0
        Run("https://translate.google.com/?sl=auto&tl=" UriEncode(targetLang) "&op=images")
        ToolTip("🌐 구글 번역(이미지) 열기 중...`r`n🌐 Opening Google Image Translation...")
        AutoPasteToGoogleTranslate(imageSeq)
    } catch as e {
        if imageSeq
            RestoreImagePasteClipboard()
        else if cleared {
            ; Only undo our own write: anything another program put there since is the user's newer copy.
            pending.backup := ""
            clipSeq := DllCall("GetClipboardSequenceNumber", "UInt")
            if (DllCall("User32\GetClipboardOwner", "Ptr") == A_ScriptHwnd) {
                pending.backup := clipBackup, pending.seq := clipSeq, pending.tries := 0
                RestoreImagePasteClipboard()
            }
        } else if IsObject(pending.backup)
            SetTimer(RestoreImagePasteClipboard, -60000) ; nothing was written: the first image is still there
        ToolTip("⚠️ 이미지 번역 실행 실패: " ShortErrorMessage(e.Message) "`r`n⚠️ Image translation failed.")
        SetTimer(() => ToolTip(), -3500)
    }
}

/**
 * 이미지 번역 동안 보관하는 원래 클립보드 (backup: 백업, seq: 그림을 넣은 직후의 클립보드 번호)
 * The user's clipboard held while the captured image is on the clipboard.
 */
PendingImagePaste() {
    static state := { backup: "", seq: 0, tries: 0 }
    return state
}

/**
 * 그림이 아직 클립보드에 있을 때만 원래 내용으로 되돌린다. 그사이 다른 것을 복사했으면 건드리지 않는다.
 * 60초 뒤, 앱의 다른 클립보드 작업을 시작하기 직전, 앱을 끝낼 때 부른다.
 * Puts the user's clipboard back only while our image is still on it. Called after 60 seconds,
 * right before another clipboard operation of this app, and on exit.
 * @returns {Boolean} false while the clipboard is busy and the user's content is still waiting
 */
RestoreImagePasteClipboard(*) {
    prevCritical := Critical("On") ; a new translation must not replace the pending backup halfway through
    try {
        pending := PendingImagePaste()
        if !IsObject(pending.backup)
            return true
        result := RestoreClipboardIfUnchanged(pending.backup, pending.seq)
        ; Another program may hold the clipboard for a moment: try again while our image is still there.
        if (result == "failed" && DllCall("GetClipboardSequenceNumber", "UInt") == pending.seq) {
            pending.tries += 1
            SetTimer(RestoreImagePasteClipboard, pending.tries > 5 ? -30000 : -2000)
            return false
        }
        pending.backup := ""
        return true
    } finally {
        Critical(prevCritical)
    }
}

/**
 * 종료할 때는 타이머가 더 돌지 않으므로 그 자리에서 잠깐 다시 시도한다.
 * Timers no longer run on exit, so retry briefly in place.
 */
RestoreImagePasteClipboardOnExit() {
    loop 5 {
        if RestoreImagePasteClipboard()
            return
        Sleep(100)
    }
}

/**
 * 페이지가 그려지고 약 1초 동안 바뀌지 않을 때까지 기다린다 (최소 minMs, 최대 maxMs).
 * Waits until the page is painted and has stayed the same for about a second.
 * @returns {String} "ready", "timeout" or "inactive" (the user switched to another window)
 */
WaitForPagePaint(hwnd, minMs := 1500, maxMs := 8000) {
    started := A_TickCount
    previous := ""
    sameCount := 0
    awayCount := 0
    loop {
        Sleep(300)
        elapsed := A_TickCount - started
        ; A notification may take the focus for a moment; about a second away means the user left.
        if !WinActive("ahk_id " hwnd) {
            awayCount += 1
            if (awayCount >= 4 || elapsed >= maxMs)
                return "inactive"
            sameCount := 0
            continue
        }
        awayCount := 0
        if (elapsed >= maxMs)
            return "timeout"
        try sample := SampleWindowBody(hwnd)
        catch
            continue
        sameCount := (sample.painted && IsSameSample(sample.levels, previous)) ? sameCount + 1 : 0
        previous := sample.levels
        if (elapsed >= minMs && sameCount >= 3)
            return "ready"
    }
}

/**
 * 창 가운데 부분을 작게 줄여 밝기 목록으로 만든다. 제목·주소줄과 아래쪽 안내 자리는 뺀다.
 * Samples the middle of a window as a small grid of brightness levels.
 */
SampleWindowBody(hwnd) {
    static cols := 32, rows := 18
    WinGetPos(&winX, &winY, &winW, &winH, "ahk_id " hwnd)
    area := (winX + winW // 10) "|" (winY + winH * 3 // 10) "|" (winW * 8 // 10) "|" (winH // 2)
    pScreen := 0, pSmall := 0, graphics := 0
    levels := [], low := 255, high := 0
    try {
        pScreen := Gdip_BitmapFromScreen(area)
        if (pScreen <= 0)
            throw Error("Screen sample failed")
        pSmall := Gdip_CreateBitmap(cols, rows)
        graphics := Gdip_GraphicsFromImage(pSmall)
        Gdip_SetInterpolationMode(graphics, 6) ; HighQualityBilinear averages every source pixel
        Gdip_DrawImage(graphics, pScreen, 0, 0, cols, rows, 0, 0, winW * 8 // 10, winH // 2)
        loop rows {
            y := A_Index - 1
            loop cols {
                argb := Gdip_GetPixel(pSmall, A_Index - 1, y)
                level := (((argb >> 16) & 0xFF) * 3 + ((argb >> 8) & 0xFF) * 6 + (argb & 0xFF)) // 10
                levels.Push(level)
                low := Min(low, level), high := Max(high, level)
            }
        }
    } finally {
        if graphics
            Gdip_DeleteGraphics(graphics)
        if pSmall
            Gdip_DisposeImage(pSmall)
        if (pScreen > 0)
            Gdip_DisposeImage(pScreen)
    }
    return { levels: levels, painted: high - low > 24 }
}

IsSameSample(levels, previous) {
    if (!IsObject(previous) || previous.Length != levels.Length)
        return false
    for i, level in levels {
        if (Abs(level - previous[i]) > 6)
            return false
    }
    return true
}

/**
 * 안내를 브라우저 창 왼쪽 아래에 띄운다. 권한 창(왼쪽 위)과 번역 결과를 가리지 않는다.
 * Shows a tip at the bottom left of the browser, clear of the permission prompt and the result.
 */
ShowBrowserTip(hwnd, message, durationMs := 0) {
    WinGetPos(&winX, &winY, , &winH, "ahk_id " hwnd)
    prevCoord := CoordMode("ToolTip", "Screen")
    try ToolTip(message, winX + 16, winY + winH - 64)
    finally CoordMode("ToolTip", prevCoord)
    if durationMs
        SetTimer(() => ToolTip(), -durationMs)
}

IsGoogleTranslateWindow(hwnd, patterns) {
    if !hwnd
        return false
    try {
        title := WinGetTitle("ahk_id " hwnd)
    } catch {
        return false
    }
    for _, pattern in patterns {
        if InStr(title, pattern)
            return true
    }
    return false
}

/**
 * 구글 번역 브라우저 창을 감지하고 활성화한 후 클립보드의 이미지를 자동으로 붙여넣는(Ctrl+V) RPA 루틴
 * Detects the active browser translation tab and automates clipboard paste (Ctrl+V) inputs.
 * 브라우저가 클립보드 접근을 물으면 첫 붙여넣기는 실패하므로, 다시 붙여넣을 수 있게 그림을 60초 남겨 둔다.
 * The first paste fails while the browser asks for clipboard access, so the image stays for 60 seconds.
 * @param {Integer} imageSeq - 그림을 넣은 직후의 클립보드 번호 / Clipboard sequence number of our image
 * @returns {None}
 */
AutoPasteToGoogleTranslate(imageSeq) {
    SetTimer(_DoPaste, -1000)

    _DoPaste() {
        global ClipWins
        ; Multilingual browser title patterns.
        patterns := ["Google Translate", "Google 번역", "Tłumacz Google", "translate.google"]
        hwndTarget := 0
        loweredClips := []
        pending := PendingImagePaste()
        ; A newer translation took over, or the user already copied something else.
        if (pending.seq != imageSeq || DllCall("GetClipboardSequenceNumber", "UInt") != imageSeq) {
            if (pending.seq == imageSeq)
                RestoreImagePasteClipboard()
            return
        }
        keepImageMs := 60000

        try {
            activeHwnd := WinExist("A")
            if IsGoogleTranslateWindow(activeHwnd, patterns)
                hwndTarget := activeHwnd

            ; Wait up to 5 seconds for the browser window.
            loop 10 {
                if hwndTarget
                    break
                for _, pattern in patterns {
                    if hwnd := WinExist(pattern) {
                        hwndTarget := hwnd
                        break
                    }
                }
                if hwndTarget
                    break
                Sleep(500)
            }

            if !hwndTarget {
                keepImageMs := 0
                ToolTip(
                    "⚠️ 브라우저를 찾을 수 없습니다. 이미지 번역을 다시 실행해 주세요.`r`n⚠️ Browser not found. Please try image translation again.")
                SetTimer(() => ToolTip(), -4000)
                return
            }

            ; Disable AlwaysOnTop on all capture windows and send them to the bottom of the z-order.
            for clipHwnd, _ in ClipWins {
                try {
                    WinSetAlwaysOnTop(false, "ahk_id " clipHwnd)
                    loweredClips.Push(clipHwnd)
                    ; HWND_BOTTOM=1, SWP_NOMOVE|SWP_NOSIZE|SWP_NOACTIVATE=0x0013
                    DllCall("SetWindowPos", "ptr", clipHwnd, "ptr", 1, "int", 0, "int", 0, "int", 0, "int", 0,
                        "uint", 0x0013)
                }
            }

            try {
                WinActivate("ahk_id " hwndTarget)
                WinWaitActive("ahk_id " hwndTarget, , 3)
            }
            if !WinActive("ahk_id " hwndTarget)
                throw Error("Browser activation failed")
            if !IsGoogleTranslateWindow(WinExist("A"), patterns)
                throw Error("Active window is not Google Translate")

            ShowBrowserTip(hwndTarget,
                "🌐 페이지가 열리기를 기다리는 중...`r`n🌐 Waiting for the page to open...")
            if (WaitForPagePaint(hwndTarget) == "inactive" || !WinActive("ahk_id " hwndTarget))
                throw Error("Another window is in front")
            if !IsGoogleTranslateWindow(WinExist("A"), patterns)
                throw Error("Active window is not Google Translate")
            ; Never paste something the user copied while the page was loading.
            if (DllCall("GetClipboardSequenceNumber", "UInt") != imageSeq)
                throw Error("Clipboard changed")

            ; Click the browser center to ensure page focus before pasting.
            WinGetPos(&winX, &winY, &winW, &winH, "ahk_id " hwndTarget)
            CoordMode("Mouse", "Screen")
            Click(winX + winW // 2, winY + winH // 2)
            ; The click may have hit something else, or the user may have copied meanwhile: check once more.
            if !IsGoogleTranslateWindow(WinExist("A"), patterns)
                throw Error("Active window is not Google Translate")
            if (DllCall("GetClipboardSequenceNumber", "UInt") != imageSeq)
                throw Error("Clipboard changed")
            Send("^v")
            Sleep(300)

            ShowBrowserTip(hwndTarget,
                "📋 그림을 보냈습니다. 번역이 안 보이면 브라우저에서 [허용]을 누르고 Ctrl+V를 한 번 더 누르세요.`r`n"
                . "📋 Image sent. No translation? Click [Allow] in the browser, then press Ctrl+V again.", 10000)
        } catch as e {
            if (DllCall("GetClipboardSequenceNumber", "UInt") == imageSeq)
                ToolTip("⚠️ 자동으로 붙여넣지 못했습니다. Google 번역 창에서 Ctrl+V를 누르세요. (" ShortErrorMessage(e.Message)
                    ")`r`n⚠️ Could not paste automatically. Press Ctrl+V in the Google Translate window.")
            else
                ToolTip("⚠️ 이미지 붙여넣기 실패: " ShortErrorMessage(e.Message) "`r`n⚠️ Image paste failed.")
            SetTimer(() => ToolTip(), -6000)
        } finally {
            for _, clipHwnd in loweredClips {
                if WinExist("ahk_id " clipHwnd)
                    try WinSetAlwaysOnTop(true, "ahk_id " clipHwnd)
            }
            if (pending.seq == imageSeq) {
                if keepImageMs
                    SetTimer(RestoreImagePasteClipboard, -keepImageMs)
                else
                    RestoreImagePasteClipboard()
            }
        }
    }
}

TrackLastTextSourceWindow() {
    global TEXT_SOURCE_LAST_HWND
    hwnd := WinExist("A")
    if !IsTextSourceWindow(hwnd)
        return
    TEXT_SOURCE_LAST_HWND := hwnd
}

IsTextSourceWindow(hwnd) {
    if !hwnd
        return false

    try className := WinGetClass("ahk_id " hwnd)
    catch
        return false

    if (className == "AutoHotkeyGUI" || className == "#32768" || className == "Shell_TrayWnd"
        || className == "NotifyIconOverflowWindow" || className == "WorkerW" || className == "Progman")
        return false

    return true
}

GetCopySourceHwnd(fromTray := false) {
    global TEXT_SOURCE_LAST_HWND
    activeHwnd := WinExist("A")
    if (!fromTray && IsTextSourceWindow(activeHwnd))
        return activeHwnd
    if (IsTextSourceWindow(TEXT_SOURCE_LAST_HWND) && WinExist("ahk_id " TEXT_SOURCE_LAST_HWND))
        return TEXT_SOURCE_LAST_HWND
    return IsTextSourceWindow(activeHwnd) ? activeHwnd : 0
}

/**
 * 외부 번역 서비스로 데이터를 전송하기 전에 최초 1회 개인정보 동의를 확인하는 함수
 * Shows a one-time privacy notice before any translation feature sends data to Google.
 * @returns {Integer} 사용자가 동의(또는 이전에 동의)했으면 true, 취소하면 false / True if consented
 */
EnsureTranslationConsent() {
    global TRANSLATE_CONSENT, REG_PATH, APP_NAME
    if TRANSLATE_CONSENT
        return true

    message := "번역 기능은 선택한 텍스트 또는 캡처 이미지를 외부 서비스(Google 번역)로 전송합니다.`r`n"
        . "계좌번호, 급여, 비밀번호, 개인정보, 내부 시스템 화면 등 민감정보가 포함되지 않았는지 먼저 확인하세요.`r`n`r`n"
        . "This feature sends the selected text or captured image to an external service (Google Translate).`r`n"
        . "Make sure it contains no sensitive data such as account numbers, salaries, passwords, or internal screens.`r`n`r`n"
        . "번역을 계속 사용하시겠습니까?  /  Continue using translation?"

    ; Always show above always-on-top app windows and bind Owner when triggered from an app GUI.
    result := ShowTopmostMsgBox(message, APP_NAME " - 번역 개인정보 안내 / Translation Privacy Notice", "YesNo Icon!")
    if (result != "Yes")
        return false

    TRANSLATE_CONSENT := true
    ; Consent is app-local; a failed save still permits this explicitly approved session.
    if !SafeRegWriteString(1, REG_PATH, "TranslateConsent")
        ShowTopmostMsgBox("Translation consent could not be saved. You will be asked again after restarting the app.", APP_NAME, "Iconx")
    return true
}

StopSelectedTextTranslation() {
    global SELECTED_TRANSLATE_STATE
    if SELECTED_TRANSLATE_STATE.timerFn {
        try SetTimer(SELECTED_TRANSLATE_STATE.timerFn, 0)
        SELECTED_TRANSLATE_STATE.timerFn := 0
    }
    if IsObject(SELECTED_TRANSLATE_STATE.req) {
        AbortGoogleTranslateRequest(SELECTED_TRANSLATE_STATE.req)
        SELECTED_TRANSLATE_STATE.req := 0
    }
}

TranslateSelectedText(fromTray := false, httpFactory := 0, clipOps := 0) {
    global TEXT_TRANSLATE_LANG, TEXT_TRANSLATE_MAX_CHARS, SELECTED_TRANSLATE_STATE
    global CLIPBOARD_OP_IN_PROGRESS, MAIL_SIZE_CHECK_RUNNING
    if (SELECTED_TRANSLATE_STATE.copyInProgress || CLIPBOARD_OP_IN_PROGRESS || MAIL_SIZE_CHECK_RUNNING)
        return
    sourceHwnd := (IsObject(clipOps) && clipOps.HasProp("getSourceHwnd"))
        ? clipOps.getSourceHwnd.Call(fromTray)
        : GetCopySourceHwnd(fromTray)
    if !sourceHwnd {
        ShowTimedTooltip("⚠️ 텍스트를 복사할 대상 창이 없습니다.`r`n⚠️ No active target window to copy text from.", 2500)
        return
    }
    if !EnsureTranslationConsent()
        return

    sourcePid := 0
    if !IsObject(clipOps) {
        try sourcePid := WinGetPID("ahk_id " sourceHwnd)
        if !sourcePid {
            ShowTimedTooltip("⚠️ 대상 창 프로세스를 확인할 수 없어 복사를 취소했습니다.`r`n⚠️ Could not verify target window process.", 2500)
            return
        }
    }

    ; The backup below must hold the user's own clipboard, not the image of an image translation.
    if !RestoreImagePasteClipboard() {
        ToolTip("⚠️ 다른 클립보드 작업이 진행 중입니다. 잠시 후 다시 시도하세요.`r`n⚠️ The clipboard is busy. Try again in a moment.")
        SetTimer(() => ToolTip(), -3000)
        return
    }

    ; Invalidate any previous in-flight translation immediately before activating sourceHwnd,
    ; so an old response cannot pop up and steal focus during Ctrl+C.
    StopSelectedTextTranslation()
    mySeq := ++SELECTED_TRANSLATE_STATE.seq
    ToolTip()

    SELECTED_TRANSLATE_STATE.copyInProgress := true
    CLIPBOARD_OP_IN_PROGRESS := true
    sourceText := ""
    copyOk := false
    try {
        clipSaved := { ok: false, data: "" }
        seqAfterClear := 0
        clipboardTouched := false
        restoreExpectedSeq := 0
        foreignClipboardChange := false

        try {
            if !IsObject(clipOps) {
                WinActivate("ahk_id " sourceHwnd)
                if (!WinWaitActive("ahk_id " sourceHwnd, , 0.6) || WinExist("A") != sourceHwnd) {
                    ShowTimedTooltip("⚠️ 대상 창을 활성화하지 못했습니다.`r`n⚠️ Could not activate the target window.", 2500)
                    return
                }
                Sleep(80)
                if (WinExist("A") != sourceHwnd) {
                    ShowTimedTooltip("⚠️ 대상 창 포커스가 바뀌어 복사를 취소했습니다.`r`n⚠️ Target window lost focus before copy.", 2500)
                    return
                }
            }

            clearRes := (IsObject(clipOps) && clipOps.HasProp("backupAndClear"))
                ? clipOps.backupAndClear.Call(sourceHwnd, &clipSaved, &seqAfterClear)
                : BackupAndClearClipboardLocked(sourceHwnd, &clipSaved, &seqAfterClear)
            if !clearRes.ok {
                if (clearRes.reason == "focus_lost")
                    ShowTimedTooltip("⚠️ 대상 창 포커스가 바뀌어 복사를 취소했습니다.`r`n⚠️ Target window lost focus before copy.", 2500)
                else if (clearRes.reason == "incomplete_backup")
                    ShowTimedTooltip("⚠️ 현재 클립보드 형식을 안전하게 백업할 수 없어 복사를 취소했습니다.`r`n⚠️ Cancelled because existing clipboard formats cannot be backed up.", 3000)
                else
                    ShowTimedTooltip("⚠️ 클립보드를 준비하지 못했습니다.`r`n⚠️ Could not prepare clipboard for copy.", 3000)
                return
            }

            clipboardTouched := true
            restoreExpectedSeq := seqAfterClear

            if (IsObject(clipOps) && clipOps.HasProp("waitCopy")) {
                copiedReady := clipOps.waitCopy.Call(sourceHwnd, seqAfterClear)
            } else {
                if (WinExist("A") != sourceHwnd) {
                    ShowTimedTooltip("⚠️ 대상 창 포커스가 바뀌어 복사를 취소했습니다.`r`n⚠️ Target window lost focus before copy.", 2500)
                    return
                }
                if (DllCall("GetClipboardSequenceNumber", "UInt") != seqAfterClear) {
                    foreignClipboardChange := true
                    ShowTimedTooltip("⚠️ 복사 전 클립보드가 변경되어 번역을 취소했습니다.`r`n⚠️ Cancelled because clipboard changed before copy.", 2500)
                    return
                }
                Send("^c")
                copiedReady := WaitForClipboardTextChange(seqAfterClear, 0.7)
                if (!copiedReady && DllCall("GetClipboardSequenceNumber", "UInt") == seqAfterClear) {
                    Sleep(80)
                    if (WinExist("A") == sourceHwnd && DllCall("GetClipboardSequenceNumber", "UInt") == seqAfterClear) {
                        SendInput("^c")
                        copiedReady := WaitForClipboardTextChange(seqAfterClear, 0.8)
                    }
                }
            }

            readRes := (IsObject(clipOps) && clipOps.HasProp("readLocked"))
                ? clipOps.readLocked.Call(sourceHwnd, sourcePid, seqAfterClear)
                : ReadClipboardTextLocked(sourceHwnd, sourcePid, seqAfterClear)
            if (!readRes.lockFailed && !readRes.foreign)
                restoreExpectedSeq := readRes.seq

            if (!copiedReady || !readRes.ok) {
                if readRes.foreign {
                    foreignClipboardChange := true
                    ShowTimedTooltip("⚠️ 대상 창 포커스가 바뀌거나 다른 앱이 클립보드를 변경해 번역을 취소했습니다.`r`n⚠️ Cancelled because focus or clipboard changed.", 2500)
                } else if (readRes.reason == "focus_lost") {
                    ShowTimedTooltip("⚠️ 대상 창 포커스가 바뀌어 복사를 취소했습니다.`r`n⚠️ Target window lost focus before reading.", 2500)
                } else {
                    ShowTimedTooltip("⚠️ 선택 텍스트를 복사하지 못했습니다.`r`n텍스트를 선택한 앱이 활성화되어 있는지 확인하세요.", 2500)
                }
                return
            }

            sourceText := readRes.text
            copyOk := true
        } finally {
            if (clipboardTouched && !foreignClipboardChange) {
                restoreStatus := (IsObject(clipOps) && clipOps.HasProp("restoreLocked"))
                    ? clipOps.restoreLocked.Call(clipSaved, restoreExpectedSeq)
                    : RestoreClipboardIfUnchanged(clipSaved, restoreExpectedSeq)
                if (restoreStatus == "failed")
                    ShowTimedTooltip("⚠️ 원래 클립보드를 복원하지 못했습니다.`r`n⚠️ Could not restore original clipboard.", 3000)
                else if (restoreStatus == "partial")
                    ShowTimedTooltip("⚠️ 일부 특수 클립보드 형식을 제외한 내용만 복원되었습니다.`r`n⚠️ Original clipboard was partially restored.", 3000)
                else if (restoreStatus == "changed")
                    ShowTimedTooltip("⚠️ 클립보드가 변경되어 원래 내용을 복원하지 않았습니다.`r`n⚠️ Original clipboard was not restored because clipboard changed.", 3000)
            }
            DisposeClipboardBackup(clipSaved)
            clipSaved := { ok: false, data: "" }
        }
    } finally {
        SELECTED_TRANSLATE_STATE.copyInProgress := false
        CLIPBOARD_OP_IN_PROGRESS := false
    }

    if (!copyOk || SELECTED_TRANSLATE_STATE.seq != mySeq)
        return

    if (sourceText == "") {
        ToolTip("⚠️ 선택된 텍스트가 없습니다.`r`n⚠️ No selected text.")
        SetTimer(() => ToolTip(), -2500)
        return
    }

    if (StrLen(sourceText) > TEXT_TRANSLATE_MAX_CHARS) {
        ToolTip("⚠️ 선택 텍스트가 너무 깁니다. " TEXT_TRANSLATE_MAX_CHARS "자 이하만 번역합니다.`r`n⚠️ Selected text is too long.")
        SetTimer(() => ToolTip(), -3500)
        return
    }

    ToolTip(UIText("translating"))
    prevCritical := Critical("On")
    try {
        if (SELECTED_TRANSLATE_STATE.seq != mySeq)
            return
        reqState := StartGoogleTranslateRequest(sourceText, TEXT_TRANSLATE_LANG, 30000, httpFactory)
        if (SELECTED_TRANSLATE_STATE.seq != mySeq) {
            AbortGoogleTranslateRequest(reqState)
            return
        }

        myReq := reqState
        mySource := sourceText
        SELECTED_TRANSLATE_STATE.req := myReq
        SELECTED_TRANSLATE_STATE.sourceText := mySource
        PollSelectedTranslate(*) {
            if (SELECTED_TRANSLATE_STATE.seq != mySeq || SELECTED_TRANSLATE_STATE.req != myReq) {
                try SetTimer(PollSelectedTranslate, 0)
                AbortGoogleTranslateRequest(myReq)
                return
            }
            res := PollGoogleTranslateRequest(myReq)
            prevPollCrit := Critical("On")
            try {
                if (SELECTED_TRANSLATE_STATE.seq != mySeq || SELECTED_TRANSLATE_STATE.req != myReq) {
                    try SetTimer(PollSelectedTranslate, 0)
                    AbortGoogleTranslateRequest(myReq)
                    return
                }
                if (res.status == "pending")
                    return
                StopSelectedTextTranslation()
                if (SELECTED_TRANSLATE_STATE.seq != mySeq)
                    return
                if (res.status == "ok") {
                    ToolTip()
                    ShowTextTranslationPopup(mySource, res.text, httpFactory)
                } else {
                    ToolTip(UIText("translate_failed", Map("error", ShortErrorMessage(res.error))))
                    SetTimer(() => ToolTip(), -3500)
                }
            } finally {
                Critical(prevPollCrit)
            }
        }
        SELECTED_TRANSLATE_STATE.timerFn := PollSelectedTranslate
        SetTimer(PollSelectedTranslate, 25)
    } catch as e {
        if (SELECTED_TRANSLATE_STATE.seq == mySeq) {
            ToolTip(UIText("translate_failed", Map("error", ShortErrorMessage(e.Message))))
            SetTimer(() => ToolTip(), -3500)
        }
    } finally {
        Critical(prevCritical)
    }
}

StartGoogleTranslateRequest(text, targetLang, timeoutMs := 30000, httpFactory := 0) {
    global TEXT_TRANSLATE_MAX_CHARS
    if !IsTextTranslateLangSupported(targetLang)
        targetLang := "ko"
    if (Trim(text) == "")
        throw Error("No text to translate")
    if (StrLen(text) > TEXT_TRANSLATE_MAX_CHARS)
        throw Error("Text is too long. Max " TEXT_TRANSLATE_MAX_CHARS " characters.")

    url := "https://translate.googleapis.com/translate_a/single?client=gtx&sl=auto&tl="
        . targetLang . "&dt=t&q=" . UriEncode(text)

    http := IsObject(httpFactory) ? httpFactory() : ComObject("WinHttp.WinHttpRequest.5.1")
    ; (resolve, connect, send, receive) in ms — tolerant of corporate proxies and slow links.
    http.SetTimeouts(5000, 5000, 5000, 15000)
    http.Open("GET", url, true)
    http.SetRequestHeader("User-Agent", "Mozilla/5.0")
    http.Send()
    return { http: http, startedTick: DllCall("GetTickCount64", "Int64"), timeoutMs: timeoutMs, done: false }
}

AbortGoogleTranslateRequest(reqState) {
    if (IsObject(reqState) && !reqState.done) {
        reqState.done := true
        try reqState.http.Abort()
    }
}

PollGoogleTranslateRequest(reqState) {
    if (!IsObject(reqState) || reqState.done)
        return { status: "error", text: "", error: "Translation cancelled" }

    ready := false
    try {
        ready := !!reqState.http.WaitForResponse(0)
    } catch as e {
        AbortGoogleTranslateRequest(reqState)
        return { status: "error", text: "", error: e.Message }
    }

    if !ready {
        if ((DllCall("GetTickCount64", "Int64") - reqState.startedTick) >= reqState.timeoutMs) {
            AbortGoogleTranslateRequest(reqState)
            return { status: "error", text: "", error: "Translation timed out" }
        }
        return { status: "pending", text: "", error: "" }
    }

    reqState.done := true
    try {
        statusCode := reqState.http.Status
        if (statusCode != 200)
            return { status: "error", text: "", error: "HTTP " statusCode }
        result := ParseGoogleTranslateResponse(reqState.http.ResponseText)
        if (result == "")
            return { status: "error", text: "", error: "Empty result" }
        return { status: "ok", text: result, error: "" }
    } catch as e {
        return { status: "error", text: "", error: e.Message }
    }
}

AwaitWinHttpResponse(http, cancelFn := 0, timeoutMs := 30000) {
    reqState := { http: http, startedTick: DllCall("GetTickCount64", "Int64"), timeoutMs: timeoutMs, done: false }
    loop {
        if (IsObject(cancelFn) && cancelFn()) {
            AbortGoogleTranslateRequest(reqState)
            throw Error("Translation cancelled")
        }
        ready := false
        try {
            ready := !!http.WaitForResponse(0)
        } catch as e {
            AbortGoogleTranslateRequest(reqState)
            throw e
        }
        if ready {
            reqState.done := true
            return true
        }
        if ((DllCall("GetTickCount64", "Int64") - reqState.startedTick) >= timeoutMs) {
            AbortGoogleTranslateRequest(reqState)
            throw Error("Translation timed out")
        }
        Sleep(15)
    }
}

TranslateTextViaGoogle(text, targetLang, cancelFn := 0, timeoutMs := 30000, httpFactory := 0) {
    reqState := StartGoogleTranslateRequest(text, targetLang, timeoutMs, httpFactory)
    AwaitWinHttpResponse(reqState.http, cancelFn, timeoutMs)

    if (reqState.http.Status != 200)
        throw Error("HTTP " reqState.http.Status)

    result := ParseGoogleTranslateResponse(reqState.http.ResponseText)
    if (result == "")
        throw Error("Empty result")

    return result
}

ParseGoogleTranslateResponse(json) {
    if (SubStr(json, 1, 3) != "[[[")
        return ""

    pos := 4
    len := StrLen(json)
    text := ""

    while (pos <= len) {
        ; Append only the first string in each translation result array.
        char := SubStr(json, pos, 1)
        if (char == "`"") {
            pos++
            str := ""
            while (pos <= len) {
                c := SubStr(json, pos, 1)
                if (c == "\") {
                    str .= "\" . SubStr(json, pos + 1, 1)
                    pos += 2
                } else if (c == "`"") {
                    pos++
                    break
                } else {
                    str .= c
                    pos++
                }
            }
            text .= JsonUnescape(str)

            ; Skip source text and pronunciation data within the same sentence segment.
            bracketCount := 1
            inString := false
            while (pos <= len && bracketCount > 0) {
                c := SubStr(json, pos, 1)
                if (inString) {
                    if (c == "\")
                        pos += 2
                    else if (c == "`"") {
                        inString := false
                        pos++
                    } else {
                        pos++
                    }
                } else {
                    if (c == "`"") {
                        inString := true
                        pos++
                    } else if (c == "[") {
                        bracketCount++
                        pos++
                    } else if (c == "]") {
                        bracketCount--
                        pos++
                    } else {
                        pos++
                    }
                }
            }
        } else {
            if (char == "]") {
                break
            }
            pos++
        }

        ; Move to the next translation segment.
        nextSegFound := false
        while (pos <= len) {
            c := SubStr(json, pos, 1)
            if (c == "[") {
                pos++
                nextSegFound := true
                break
            } else if (c == "]") {
                break 2
            }
            pos++
        }
        if (!nextSegFound)
            break
    }
    return text
}

JsonUnescape(text) {
    out := "", i := 1
    while (i <= StrLen(text)) {
        ch := SubStr(text, i, 1)
        if (ch != "\") {
            out .= ch, i++
            continue
        }

        i++, esc := SubStr(text, i, 1)
        if (esc == "n")
            out .= "`n"
        else if (esc == "r")
            out .= "`r"
        else if (esc == "t")
            out .= A_Tab
        else if (esc == "b")
            out .= Chr(8)
        else if (esc == "f")
            out .= Chr(12)
        else if (esc == "u") {
            hex := SubStr(text, i + 1, 4)
            if RegExMatch(hex, "^[0-9A-Fa-f]{4}$")
                out .= Chr(Integer("0x" hex)), i += 4
        } else {
            out .= esc
        }
        i++
    }
    return out
}

GetTextTranslationPopupLangItems() {
    langItems := ["ORIGINAL"]
    for _, label in GetTextTranslateLangLabels()
        langItems.Push(label)
    return langItems
}

ShowTextTranslationPopup(sourceText, translatedText, httpFactory := 0) {
    global TextTranslatePopupHwnd, TEXT_TRANSLATE_LANG, TEXT_TRANSLATE_FONT_SIZE

    if (TextTranslatePopupHwnd && WinExist("ahk_id " TextTranslatePopupHwnd))
        WinClose("ahk_id " TextTranslatePopupHwnd)

    PopGui := Gui("+AlwaysOnTop +ToolWindow +Border +Resize +OwnDialogs -DPIScale +MinSize320x200", "Translation by Google")
    PopGui.BackColor := "1E1E24"
    PopGui.SetFont("s10", "Segoe UI")

    ; ── Top area: title and temporary translation-language selector ──
    TitleLabel := PopGui.Add("Text", "x14 y12 w220 h22 +BackgroundTrans cFFFFFF", "🌐 Translation by Google")
    TitleLabel.SetFont("s10 Bold", "Segoe UI")

    LangCombo := PopGui.Add("DropDownList", "x250 y9 w156 Choose" GetTextTranslateLangIndex(TEXT_TRANSLATE_LANG) + 1,
        GetTextTranslationPopupLangItems())

    ; ── Divider ──
    SepLine := PopGui.Add("Text", "x14 y38 w392 h1 Background3F3F46", "")

    ; ── Translation result text box (single read-only multiline control with scroll) ──
    ResultEdit := PopGui.Add("Edit", "x14 y46 w392 h164 ReadOnly +Multi +VScroll", translatedText)
    ResultEdit.SetFont("s" TEXT_TRANSLATE_FONT_SIZE, "Segoe UI")

    ; ── Bottom buttons ──
    CopyBtn := PopGui.Add("Button", "x218 y220 w90 h30", "Copy")
    CloseBtn := PopGui.Add("Button", "x316 y220 w90 h30", "Close")

    ; Store the currently displayed text and request state shared by internal events.
    currentText := { Value: translatedText }
    popupState := { alive: true, requestSeq: 0, activeReq: 0, timerFn: 0, launchTimerFn: 0 }

    StopPopupTranslation() {
        if popupState.launchTimerFn {
            try SetTimer(popupState.launchTimerFn, 0)
            popupState.launchTimerFn := 0
        }
        if popupState.timerFn {
            try SetTimer(popupState.timerFn, 0)
            popupState.timerFn := 0
        }
        if IsObject(popupState.activeReq) {
            AbortGoogleTranslateRequest(popupState.activeReq)
            popupState.activeReq := 0
        }
    }

    LaunchPopupTranslation(reqSeq, targetLang) {
        if (!popupState.alive || popupState.requestSeq != reqSeq)
            return
        popupState.launchTimerFn := 0
        reqState := 0
        try {
            reqState := StartGoogleTranslateRequest(sourceText, targetLang, 30000, httpFactory)

            prevCrit2 := Critical("On")
            try {
                if (!popupState.alive || popupState.requestSeq != reqSeq) {
                    AbortGoogleTranslateRequest(reqState)
                    return
                }

                myReq := reqState
                popupState.activeReq := myReq
                PollPopupTranslation(*) {
                    if (!popupState.alive || popupState.requestSeq != reqSeq || popupState.activeReq != myReq) {
                        try SetTimer(PollPopupTranslation, 0)
                        AbortGoogleTranslateRequest(myReq)
                        return
                    }
                    res := PollGoogleTranslateRequest(myReq)
                    prevPollCrit := Critical("On")
                    try {
                        if (!popupState.alive || popupState.requestSeq != reqSeq || popupState.activeReq != myReq) {
                            try SetTimer(PollPopupTranslation, 0)
                            AbortGoogleTranslateRequest(myReq)
                            return
                        }
                        if (res.status == "pending")
                            return
                        StopPopupTranslation()
                        if (!popupState.alive || popupState.requestSeq != reqSeq)
                            return
                        if (res.status == "ok") {
                            currentText.Value := res.text
                            ResultEdit.Value := res.text
                            CopyBtn.Enabled := true
                        } else {
                            currentText.Value := ""
                            ResultEdit.Value := "❌ Translation failed: " ShortErrorMessage(res.error)
                            CopyBtn.Enabled := false
                        }
                    } finally {
                        Critical(prevPollCrit)
                    }
                }
                popupState.timerFn := PollPopupTranslation
                SetTimer(PollPopupTranslation, 25)
            } finally {
                Critical(prevCrit2)
            }
        } catch as e {
            prevCrit3 := Critical("On")
            try {
                if (popupState.alive && popupState.requestSeq == reqSeq) {
                    currentText.Value := ""
                    ResultEdit.Value := "❌ Translation failed: " ShortErrorMessage(e.Message)
                    CopyBtn.Enabled := false
                }
            } finally {
                Critical(prevCrit3)
            }
        }
    }

    ; ── ComboBox change triggers non-blocking timer-polled retranslation ──
    OnLangChange(*) {
        launchFn := 0
        prevCrit1 := Critical("On")
        try {
            if !popupState.alive
                return
            selectedLabel := LangCombo.Text
            StopPopupTranslation()
            reqSeq := ++popupState.requestSeq

            if (selectedLabel == "ORIGINAL") {
                currentText.Value := sourceText
                ResultEdit.Value := sourceText
                CopyBtn.Enabled := true
                return
            }

            targetLang := GetTextTranslateLangCodeByLabel(selectedLabel)
            SetTextTranslateLang(targetLang)
            if (!popupState.alive || popupState.requestSeq != reqSeq)
                return
            CopyBtn.Enabled := false
            currentText.Value := ""
            ResultEdit.Value := UIText("translating")

            launchFn := LaunchPopupTranslation.Bind(reqSeq, targetLang)
            popupState.launchTimerFn := launchFn
        } finally {
            Critical(prevCrit1)
        }
        if (launchFn && popupState.alive && popupState.launchTimerFn == launchFn)
            SetTimer(launchFn, -1)
    }
    LangCombo.OnEvent("Change", OnLangChange)

    ; ── Copy button ──
    CopyTranslated(*) {
        if !CopyBtn.Enabled
            return
        A_Clipboard := currentText.Value
        ToolTip("✅ 번역 결과 복사 완료`r`n✅ Translation copied.")
        SetTimer(() => ToolTip(), -1500)
    }

    ; ── Close handling ──
    DestroyPopup(*) {
        global TextTranslatePopupHwnd
        prevDestroyCrit := Critical("On")
        try {
            TextTranslatePopupHwnd := 0
            popupState.alive := false
            popupState.requestSeq++
            StopPopupTranslation()
            try PopGui.Destroy()
        } finally {
            Critical(prevDestroyCrit)
        }
    }

    CopyBtn.OnEvent("Click", CopyTranslated)
    CloseBtn.OnEvent("Click", DestroyPopup)
    PopGui.OnEvent("Close", DestroyPopup)
    PopGui.OnEvent("Escape", DestroyPopup)

    ; ── Resize handler: dynamically adjust control positions and sizes ──
    OnPopupResize(thisGui, MinMax, Width, Height) {
        if (MinMax == -1)  ; Skip resizing while minimized.
            return
        m := 14
        LangCombo.Move(Width - 170, 9, 156)
        SepLine.Move(m, 38, Width - m * 2)
        ResultEdit.Move(m, 46, Width - m * 2, Height - 46 - 50)
        CopyBtn.Move(Width - 202, Height - 40, 90, 30)
        CloseBtn.Move(Width - 104, Height - 40, 90, 30)
    }
    PopGui.OnEvent("Size", OnPopupResize)

    ; ── Show near the mouse cursor with dynamic size based on text length ──
    sizeFactor := Max(1.0, TEXT_TRANSLATE_FONT_SIZE / 10)
    popupW := Round(630 * sizeFactor)
    txtLen := Max(StrLen(sourceText), StrLen(translatedText))

    if (txtLen < 400)
        popupH := 540
    else if (txtLen < 1200)
        popupH := 1080
    else
        popupH := 1620

    ; Prevent the popup from becoming too large relative to the primary monitor.
    if (popupH > A_ScreenHeight - 80)
        popupH := A_ScreenHeight - 80

    popupPos := GetPopupPositionNearMouse(popupW, popupH)
    PopGui.Show("x" popupPos.x " y" popupPos.y " w" popupW " h" popupH)
    OnPopupResize(PopGui, 0, popupW, popupH)
    TextTranslatePopupHwnd := PopGui.Hwnd
}

GetTextTranslateLangOptions() {
    static options := 0
    if !options {
        options := [{ label: "Korean (ko)", code: "ko" }, { label: "English (en)", code: "en" }, { label: "Polish (pl)", code: "pl" }, { label: "Albanian (sq)", code: "sq" }, { label: "Armenian (hy)", code: "hy" }, { label: "Azerbaijani (az)", code: "az" }, { label: "Basque (eu)", code: "eu" }, { label: "Belarusian (be)", code: "be" }, { label: "Bosnian (bs)", code: "bs" }, { label: "Bulgarian (bg)", code: "bg" }, { label: "Catalan (ca)", code: "ca" }, { label: "Corsican (co)", code: "co" }, { label: "Croatian (hr)", code: "hr" }, { label: "Czech (cs)", code: "cs" }, { label: "Danish (da)", code: "da" }, { label: "Dutch (nl)", code: "nl" }, { label: "Esperanto (eo)", code: "eo" }, { label: "Estonian (et)", code: "et" }, { label: "Finnish (fi)", code: "fi" }, { label: "French (fr)", code: "fr" }, { label: "Frisian (fy)", code: "fy" }, { label: "Galician (gl)", code: "gl" }, { label: "Georgian (ka)", code: "ka" }, { label: "German (de)", code: "de" }, { label: "Greek (el)", code: "el" }, { label: "Hungarian (hu)", code: "hu" }, { label: "Icelandic (is)", code: "is" }, { label: "Irish (ga)", code: "ga" }, { label: "Italian (it)", code: "it" }, { label: "Latin (la)", code: "la" }, { label: "Latvian (lv)", code: "lv" }, { label: "Lithuanian (lt)", code: "lt" }, { label: "Luxembourgish (lb)", code: "lb" }, { label: "Macedonian (mk)", code: "mk" }, { label: "Maltese (mt)", code: "mt" }, { label: "Norwegian (no)", code: "no" }, { label: "Portuguese (pt)", code: "pt" }, { label: "Romanian (ro)", code: "ro" }, { label: "Russian (ru)", code: "ru" }, { label: "Scots Gaelic (gd)", code: "gd" }, { label: "Serbian (sr)", code: "sr" }, { label: "Slovak (sk)", code: "sk" }, { label: "Slovenian (sl)", code: "sl" }, { label: "Spanish (es)", code: "es" }, { label: "Swedish (sv)", code: "sv" }, { label: "Turkish (tr)", code: "tr" }, { label: "Ukrainian (uk)", code: "uk" }, { label: "Welsh (cy)", code: "cy" }, { label: "Yiddish (yi)", code: "yi" }
        ]
    }
    return options.Clone()
}

GetTextTranslateLangLabels() {
    labels := []
    for _, option in GetTextTranslateLangOptions()
        labels.Push(option.label)
    return labels
}

IsTextTranslateLangSupported(lang) {
    for _, option in GetTextTranslateLangOptions() {
        if (option.code == lang)
            return true
    }
    return false
}

GetTextTranslateLangIndex(lang) {
    for index, option in GetTextTranslateLangOptions() {
        if (option.code == lang)
            return index
    }
    return 1
}

GetTextTranslateLangCodeByLabel(label) {
    for _, option in GetTextTranslateLangOptions() {
        if (option.label == label)
            return option.code
    }
    return "ko"
}

SetTextTranslateLang(lang) {
    global TEXT_TRANSLATE_LANG, REG_PATH
    if !IsTextTranslateLangSupported(lang)
        lang := "ko"
    if !SafeRegWriteString(lang, REG_PATH, "TranslateLang")
        return false
    TEXT_TRANSLATE_LANG := lang
    return true
}

SetTextTranslateFontSize(fontSize) {
    global TEXT_TRANSLATE_FONT_SIZE, REG_PATH
    fontSize := NormalizeTextTranslateFontSize(fontSize)
    if !SafeRegWriteString(fontSize, REG_PATH, "TextTranslateFontSize")
        return false
    TEXT_TRANSLATE_FONT_SIZE := fontSize
    return true
}

GetTextTranslateHotkeyOptions() {
    return [{ label: "Win + CapsLock", hotkey: "#CapsLock" }, { label: "Win + Shift + CapsLock", hotkey: "#+CapsLock" }, { label: "Win + Alt + CapsLock", hotkey: "#!CapsLock" }, { label: "Ctrl + Alt + CapsLock", hotkey: "^!CapsLock" }, { label: "Ctrl + Shift + CapsLock", hotkey: "^+CapsLock" }
    ]
}

GetTextTranslateHotkeyLabels() {
    labels := []
    for _, option in GetTextTranslateHotkeyOptions()
        labels.Push(option.label)
    return labels
}

IsTextTranslateHotkeySupported(hotkey) {
    for _, option in GetTextTranslateHotkeyOptions() {
        if (option.hotkey == hotkey)
            return true
    }
    return false
}

GetTextTranslateHotkeyIndex(hotkey) {
    for index, option in GetTextTranslateHotkeyOptions() {
        if (option.hotkey == hotkey)
            return index
    }
    return 1
}

GetTextTranslateHotkeyLabel(hotkey) {
    for _, option in GetTextTranslateHotkeyOptions() {
        if (option.hotkey == hotkey)
            return option.label
    }
    return "Win + CapsLock"
}

GetTextTranslateHotkeyByLabel(label) {
    for _, option in GetTextTranslateHotkeyOptions() {
        if (option.label == label)
            return option.hotkey
    }
    return "#CapsLock"
}
