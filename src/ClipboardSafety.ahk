; Clipboard lock, backup/restore, owner compatibility, Outlook mail size, and lossless image clipboard helpers.
; Function-only module (no auto-execute code) included by src/ClipOCR-Pro.ahk.

OpenClipboardWithRetry(retries := 6, delayMs := 20) {
    loop retries {
        if DllCall("OpenClipboard", "Ptr", A_ScriptHwnd, "Int")
            return true
        if (A_Index < retries)
            Sleep(delayMs)
    }
    return false
}

IsUnsupportedRestoreClipboardFormat(fmt) {
    return (fmt >= 0x80 && fmt <= 0x8E) || (fmt >= 0x200 && fmt <= 0x3FF)
}

DisposeClipboardBackup(clipBackup) {
    if (!IsObject(clipBackup) || !clipBackup.HasProp("entries") || !IsObject(clipBackup.entries))
        return
    for _, entry in clipBackup.entries {
        if (!IsObject(entry) || !entry.HasProp("kind"))
            continue
        if (entry.kind == "hbitmap" && entry.HasProp("handle") && entry.handle) {
            try DllCall("Gdi32\DeleteObject", "Ptr", entry.handle)
            entry.handle := 0
        } else if (entry.kind == "hemf" && entry.HasProp("handle") && entry.handle) {
            try DllCall("Gdi32\DeleteEnhMetaFile", "Ptr", entry.handle)
            entry.handle := 0
        } else if (entry.kind == "hmfp" && entry.HasProp("handle") && entry.handle) {
            try DllCall("Gdi32\DeleteMetaFile", "Ptr", entry.handle)
            entry.handle := 0
        }
    }
}

CaptureClipboardEntriesLocked(&outEntries, maxTotalBytes := 134217728) {
    outEntries := []
    totalBytes := 0
    fmt := 0
    try {
        loop {
            DllCall("Kernel32\SetLastError", "UInt", 0)
            fmt := DllCall("User32\EnumClipboardFormats", "UInt", fmt, "UInt")
            if !fmt {
                if (A_LastError != 0) {
                    DisposeClipboardBackup({ ok: true, entries: outEntries })
                    return { ok: false, reason: "enum_failed" }
                }
                break
            }
            if IsUnsupportedRestoreClipboardFormat(fmt) {
                DisposeClipboardBackup({ ok: true, entries: outEntries })
                return { ok: false, reason: "incomplete_backup" }
            }
            hData := DllCall("User32\GetClipboardData", "UInt", fmt, "Ptr")
            if !hData {
                DisposeClipboardBackup({ ok: true, entries: outEntries })
                return { ok: false, reason: "incomplete_backup" }
            }

            if (fmt == 2) {
                hBmpCopy := DllCall("User32\CopyImage", "Ptr", hData, "UInt", 0, "Int", 0, "Int", 0, "UInt", 0x2000, "Ptr")
                if !hBmpCopy
                    hBmpCopy := DllCall("User32\CopyImage", "Ptr", hData, "UInt", 0, "Int", 0, "Int", 0, "UInt", 0, "Ptr")
                if !hBmpCopy {
                    DisposeClipboardBackup({ ok: true, entries: outEntries })
                    return { ok: false, reason: "incomplete_backup" }
                }
                outEntries.Push({ fmt: 2, kind: "hbitmap", handle: hBmpCopy })
                continue
            }
            if (fmt == 14) {
                hEmfCopy := DllCall("Gdi32\CopyEnhMetaFileW", "Ptr", hData, "Ptr", 0, "Ptr")
                if !hEmfCopy {
                    DisposeClipboardBackup({ ok: true, entries: outEntries })
                    return { ok: false, reason: "incomplete_backup" }
                }
                outEntries.Push({ fmt: 14, kind: "hemf", handle: hEmfCopy })
                continue
            }
            if (fmt == 3) {
                mfpMinSize := (A_PtrSize == 8) ? 24 : 16
                mfpSz := DllCall("Kernel32\GlobalSize", "Ptr", hData, "UPtr")
                if (mfpSz < mfpMinSize) {
                    DisposeClipboardBackup({ ok: true, entries: outEntries })
                    return { ok: false, reason: "incomplete_backup" }
                }
                pMfp := DllCall("Kernel32\GlobalLock", "Ptr", hData, "Ptr")
                if !pMfp {
                    DisposeClipboardBackup({ ok: true, entries: outEntries })
                    return { ok: false, reason: "incomplete_backup" }
                }
                mm := 0, xExt := 0, yExt := 0, hMF := 0
                try {
                    mm := NumGet(pMfp, 0, "Int")
                    xExt := NumGet(pMfp, 4, "Int")
                    yExt := NumGet(pMfp, 8, "Int")
                    hMF := NumGet(pMfp, A_PtrSize == 8 ? 16 : 12, "Ptr")
                } finally {
                    DllCall("Kernel32\GlobalUnlock", "Ptr", hData)
                }
                if !hMF {
                    DisposeClipboardBackup({ ok: true, entries: outEntries })
                    return { ok: false, reason: "incomplete_backup" }
                }
                hMfCopy := DllCall("Gdi32\CopyMetaFileW", "Ptr", hMF, "Ptr", 0, "Ptr")
                if !hMfCopy {
                    DisposeClipboardBackup({ ok: true, entries: outEntries })
                    return { ok: false, reason: "incomplete_backup" }
                }
                outEntries.Push({ fmt: 3, kind: "hmfp", mm: mm, xExt: xExt, yExt: yExt, handle: hMfCopy })
                continue
            }
            if (fmt == 9) {
                cnt := DllCall("Gdi32\GetPaletteEntries", "Ptr", hData, "UInt", 0, "UInt", 0, "Ptr", 0, "UInt")
                if (!cnt || cnt > 65535) {
                    DisposeClipboardBackup({ ok: true, entries: outEntries })
                    return { ok: false, reason: "incomplete_backup" }
                }
                logPal := Buffer(4 + cnt * 4, 0)
                NumPut("UShort", 0x0300, logPal, 0)
                NumPut("UShort", cnt, logPal, 2)
                got := DllCall("Gdi32\GetPaletteEntries", "Ptr", hData, "UInt", 0, "UInt", cnt, "Ptr", logPal.Ptr + 4, "UInt")
                if (got != cnt) {
                    DisposeClipboardBackup({ ok: true, entries: outEntries })
                    return { ok: false, reason: "incomplete_backup" }
                }
                outEntries.Push({ fmt: 9, kind: "hpalette", data: logPal })
                continue
            }

            sz := DllCall("Kernel32\GlobalSize", "Ptr", hData, "UPtr")
            if (!sz || (totalBytes + sz > maxTotalBytes)) {
                DisposeClipboardBackup({ ok: true, entries: outEntries })
                return { ok: false, reason: "incomplete_backup" }
            }
            pData := DllCall("Kernel32\GlobalLock", "Ptr", hData, "Ptr")
            if !pData {
                DisposeClipboardBackup({ ok: true, entries: outEntries })
                return { ok: false, reason: "incomplete_backup" }
            }
            copyBuf := ""
            try {
                copyBuf := Buffer(sz)
                DllCall("Kernel32\RtlMoveMemory", "Ptr", copyBuf.Ptr, "Ptr", pData, "UPtr", sz)
            } finally {
                DllCall("Kernel32\GlobalUnlock", "Ptr", hData)
            }
            outEntries.Push({ fmt: fmt, kind: "hglobal", data: copyBuf })
            totalBytes += sz
        }
    } catch as capErr {
        DisposeClipboardBackup({ ok: true, entries: outEntries })
        throw capErr
    }
    return { ok: true, reason: "ok" }
}

WaitForClipboardTextChange(sequenceBefore, timeoutSeconds) {
    deadline := DllCall("GetTickCount64", "Int64") + Round(timeoutSeconds * 1000)
    loop {
        if (DllCall("GetClipboardSequenceNumber", "UInt") != sequenceBefore
            && (DllCall("IsClipboardFormatAvailable", "UInt", 13)
                || DllCall("IsClipboardFormatAvailable", "UInt", 1)
                || DllCall("IsClipboardFormatAvailable", "UInt", 7)))
            return true
        if (DllCall("GetTickCount64", "Int64") >= deadline)
            return false
        Sleep(15)
    }
}

BackupAndClearClipboardLocked(sourceHwnd, &clipSaved, &seqAfterClear, requireActive := true, expectedSeq := -1) {
    clipSaved := { ok: false, data: "" }
    seqAfterClear := 0
    if (requireActive && WinExist("A") != sourceHwnd)
        return { ok: false, reason: "focus_lost" }

    prevCritical := Critical("On")
    clipOpened := false
    try {
        if !OpenClipboardWithRetry()
            return { ok: false, reason: "lock_failed" }
        clipOpened := true
        if (requireActive && WinExist("A") != sourceHwnd)
            return { ok: false, reason: "focus_lost" }
        if (expectedSeq >= 0 && DllCall("GetClipboardSequenceNumber", "UInt") != expectedSeq)
            return { ok: false, reason: "changed" }

        entries := []
        capRes := CaptureClipboardEntriesLocked(&entries)
        if !capRes.ok
            return capRes

        if (requireActive && WinExist("A") != sourceHwnd) {
            DisposeClipboardBackup({ ok: true, entries: entries })
            return { ok: false, reason: "focus_lost" }
        }
        if !DllCall("EmptyClipboard", "Int") {
            DisposeClipboardBackup({ ok: true, entries: entries })
            return { ok: false, reason: "empty_failed" }
        }
        seqAfterClear := DllCall("GetClipboardSequenceNumber", "UInt")
        clipSaved := { ok: true, entries: entries, data: "" }
        return { ok: true, reason: "ok" }
    } finally {
        if clipOpened
            try DllCall("CloseClipboard")
        Critical(prevCritical)
    }
}

ValidateLockedClipboardSource(sourceHwnd, sourcePid, seqAfterClear, checkActive := true) {
    seqNow := DllCall("GetClipboardSequenceNumber", "UInt")
    if (seqNow == seqAfterClear)
        return { ok: false, foreign: false, reason: "unchanged", seq: seqAfterClear }
    ownerHwnd := DllCall("GetClipboardOwner", "Ptr")
    if !IsClipboardOwnerCompatible(ownerHwnd, sourceHwnd, sourcePid)
        return { ok: false, foreign: true, reason: "foreign_owner", seq: seqNow }
    if (checkActive && WinExist("A") != sourceHwnd)
        return { ok: false, foreign: false, reason: "focus_lost", seq: seqNow }
    return { ok: true, foreign: false, reason: "ok", seq: seqNow }
}

ReadClipboardTextLocked(sourceHwnd, sourcePid, seqAfterClear, requireActive := true) {
    prevCritical := Critical("On")
    clipOpened := false
    try {
        if !OpenClipboardWithRetry()
            return { ok: false, foreign: false, lockFailed: true, reason: "lock_failed", text: "", seq: seqAfterClear }
        clipOpened := true

        srcCheck := ValidateLockedClipboardSource(sourceHwnd, sourcePid, seqAfterClear, requireActive)
        if !srcCheck.ok
            return { ok: false, foreign: srcCheck.foreign, lockFailed: false, reason: srcCheck.reason, text: "", seq: srcCheck.seq }

        rawText := ""
        gotText := false
        hData := DllCall("GetClipboardData", "UInt", 13, "Ptr") ; CF_UNICODETEXT
        if (hData && DllCall("GlobalSize", "Ptr", hData, "UPtr") > 0) {
            pData := DllCall("GlobalLock", "Ptr", hData, "Ptr")
            if pData {
                try {
                    rawText := StrGet(pData, "UTF-16")
                    gotText := true
                } finally {
                    DllCall("GlobalUnlock", "Ptr", hData)
                }
            }
        } else {
            hAnsi := DllCall("GetClipboardData", "UInt", 1, "Ptr") ; CF_TEXT fallback
            if (hAnsi && DllCall("GlobalSize", "Ptr", hAnsi, "UPtr") > 0) {
                pAnsi := DllCall("GlobalLock", "Ptr", hAnsi, "Ptr")
                if pAnsi {
                    try {
                        rawText := StrGet(pAnsi, "CP0")
                        gotText := true
                    } finally {
                        DllCall("GlobalUnlock", "Ptr", hAnsi)
                    }
                }
            }
        }

        ; Capture sequence AFTER GetClipboardData so delayed-rendering increments are absorbed.
        finalSeq := DllCall("GetClipboardSequenceNumber", "UInt")
        if !gotText
            return { ok: false, foreign: false, lockFailed: false, reason: "no_text", text: "", seq: finalSeq }
        return { ok: true, foreign: false, lockFailed: false, reason: "ok", text: Trim(rawText, "`r`n `t"), seq: finalSeq }
    } finally {
        if clipOpened
            try DllCall("CloseClipboard")
        Critical(prevCritical)
    }
}

ReadClipboardHtmlPackageSizeLocked(sourceHwnd, sourcePid, seqAfterClear) {
    prevCritical := Critical("On")
    clipOpened := false
    try {
        if !OpenClipboardWithRetry()
            return { ok: false, foreign: false, lockFailed: true, reason: "lock_failed", size: 0, seq: seqAfterClear }
        clipOpened := true

        srcCheck := ValidateLockedClipboardSource(sourceHwnd, sourcePid, seqAfterClear, true)
        if !srcCheck.ok
            return { ok: false, foreign: srcCheck.foreign, lockFailed: false, reason: srcCheck.reason, size: 0, seq: srcCheck.seq }

        htmlFormat := DllCall("RegisterClipboardFormatW", "WStr", "HTML Format", "UInt")
        if (!htmlFormat || !DllCall("IsClipboardFormatAvailable", "UInt", htmlFormat, "Int"))
            return { ok: false, foreign: false, lockFailed: false, reason: "no_html", size: 0, seq: srcCheck.seq }

        totalBytes := 0
        fmt := 0
        loop {
            DllCall("Kernel32\SetLastError", "UInt", 0)
            fmt := DllCall("User32\EnumClipboardFormats", "UInt", fmt, "UInt")
            if !fmt {
                if (A_LastError != 0)
                    return { ok: false, foreign: false, lockFailed: false, reason: "enum_failed", size: 0, seq: srcCheck.seq }
                break
            }
            if (fmt == 2 || fmt == 3 || fmt == 9 || fmt == 14 || IsUnsupportedRestoreClipboardFormat(fmt))
                continue
            hData := DllCall("GetClipboardData", "UInt", fmt, "Ptr")
            if hData
                totalBytes += 8 + DllCall("GlobalSize", "Ptr", hData, "UPtr")
        }
        if (totalBytes > 0)
            totalBytes += 4

        finalSeq := DllCall("GetClipboardSequenceNumber", "UInt")
        if (totalBytes <= 0)
            return { ok: false, foreign: false, lockFailed: false, reason: "empty", size: 0, seq: finalSeq }
        return { ok: true, foreign: false, lockFailed: false, reason: "ok", size: totalBytes, seq: finalSeq }
    } finally {
        if clipOpened
            try DllCall("CloseClipboard")
        Critical(prevCritical)
    }
}

PlaceClipboardRawBytesLocked(fmt, srcPtr, sz) {
    if (IsUnsupportedRestoreClipboardFormat(fmt) || sz <= 0 || !srcPtr)
        return false
    hMem := DllCall("GlobalAlloc", "UInt", 0x0042, "UPtr", sz, "Ptr")
    if !hMem
        return false
    pMem := DllCall("GlobalLock", "Ptr", hMem, "Ptr")
    if pMem {
        DllCall("RtlMoveMemory", "Ptr", pMem, "Ptr", srcPtr, "UPtr", sz)
        DllCall("GlobalUnlock", "Ptr", hMem)
        if DllCall("SetClipboardData", "UInt", fmt, "Ptr", hMem, "Ptr")
            return true
    }
    try DllCall("GlobalFree", "Ptr", hMem)
    return false
}

PlaceClipboardEntryLocked(entry) {
    if (!IsObject(entry) || !entry.HasProp("fmt") || IsUnsupportedRestoreClipboardFormat(entry.fmt))
        return false
    kind := entry.HasProp("kind") ? entry.kind : "hglobal"
    if (kind == "hglobal")
        return (entry.HasProp("data") && IsObject(entry.data))
            ? PlaceClipboardRawBytesLocked(entry.fmt, entry.data.Ptr, entry.data.Size)
            : false
    if (kind == "hbitmap") {
        if (!entry.HasProp("handle") || !entry.handle)
            return false
        ; Always place a device-dependent bitmap. A DIB section's pixels live in this process,
        ; so other apps could no longer paste it after ClipOCR-Pro exits.
        hFresh := DllCall("User32\CopyImage", "Ptr", entry.handle, "UInt", 0, "Int", 0, "Int", 0, "UInt", 0, "Ptr")
        if !hFresh
            return false
        if DllCall("SetClipboardData", "UInt", 2, "Ptr", hFresh, "Ptr")
            return true
        try DllCall("Gdi32\DeleteObject", "Ptr", hFresh)
        return false
    }
    if (kind == "hemf") {
        if (!entry.HasProp("handle") || !entry.handle)
            return false
        hFresh := DllCall("Gdi32\CopyEnhMetaFileW", "Ptr", entry.handle, "Ptr", 0, "Ptr")
        if !hFresh
            return false
        if DllCall("SetClipboardData", "UInt", 14, "Ptr", hFresh, "Ptr")
            return true
        try DllCall("Gdi32\DeleteEnhMetaFile", "Ptr", hFresh)
        return false
    }
    if (kind == "hmfp") {
        if (!entry.HasProp("handle") || !entry.handle)
            return false
        hMfFresh := DllCall("Gdi32\CopyMetaFileW", "Ptr", entry.handle, "Ptr", 0, "Ptr")
        if !hMfFresh
            return false
        mfpSize := (A_PtrSize == 8) ? 24 : 16
        hMfpMem := DllCall("GlobalAlloc", "UInt", 0x0042, "UPtr", mfpSize, "Ptr")
        if !hMfpMem {
            try DllCall("Gdi32\DeleteMetaFile", "Ptr", hMfFresh)
            return false
        }
        pMfpMem := DllCall("GlobalLock", "Ptr", hMfpMem, "Ptr")
        if !pMfpMem {
            try DllCall("GlobalFree", "Ptr", hMfpMem)
            try DllCall("Gdi32\DeleteMetaFile", "Ptr", hMfFresh)
            return false
        }
        NumPut("Int", entry.mm, pMfpMem, 0)
        NumPut("Int", entry.xExt, pMfpMem, 4)
        NumPut("Int", entry.yExt, pMfpMem, 8)
        NumPut("Ptr", hMfFresh, pMfpMem, A_PtrSize == 8 ? 16 : 12)
        DllCall("GlobalUnlock", "Ptr", hMfpMem)
        if DllCall("SetClipboardData", "UInt", 3, "Ptr", hMfpMem, "Ptr")
            return true
        try DllCall("GlobalFree", "Ptr", hMfpMem)
        try DllCall("Gdi32\DeleteMetaFile", "Ptr", hMfFresh)
        return false
    }
    if (kind == "hpalette") {
        if (!entry.HasProp("data") || !IsObject(entry.data) || entry.data.Size < 8)
            return false
        hPal := DllCall("Gdi32\CreatePalette", "Ptr", entry.data.Ptr, "Ptr")
        if !hPal
            return false
        if DllCall("SetClipboardData", "UInt", 9, "Ptr", hPal, "Ptr")
            return true
        try DllCall("Gdi32\DeleteObject", "Ptr", hPal)
        return false
    }
    return false
}

CloseClipboardAndCaptureOwnedSeq(&clipOpened) {
    if clipOpened {
        clipOpened := false
        try DllCall("CloseClipboard")
    }
    reopened := OpenClipboardWithRetry(6, 15)
    if !reopened
        return 0
    try {
        if (DllCall("User32\GetClipboardOwner", "Ptr") != A_ScriptHwnd)
            return 0
        return DllCall("GetClipboardSequenceNumber", "UInt")
    } finally {
        try DllCall("CloseClipboard")
    }
}

RestoreClipboardIfUnchanged(clipBackup, expectedSeq, &outSeq := 0) {
    outSeq := 0
    if (!IsObject(clipBackup) || !clipBackup.ok)
        return "failed"

    prevCritical := Critical("On")
    clipOpened := false
    try {
        if !OpenClipboardWithRetry()
            return "failed"
        clipOpened := true
        seqNow := DllCall("GetClipboardSequenceNumber", "UInt")
        if (seqNow != expectedSeq)
            return "changed"
        if !DllCall("EmptyClipboard", "Int")
            return "failed"

        restoredCount := 0
        skippedOrFailed := 0
        if (clipBackup.HasProp("entries") && IsObject(clipBackup.entries)) {
            for _, entry in clipBackup.entries {
                if PlaceClipboardEntryLocked(entry)
                    restoredCount += 1
                else
                    skippedOrFailed += 1
            }
        } else {
            buf := clipBackup.HasProp("data") ? clipBackup.data : 0
            if (IsObject(buf) && buf.Size >= 4) {
                off := 0
                while (off + 4 <= buf.Size) {
                    fmt := NumGet(buf, off, "UInt")
                    off += 4
                    if (fmt == 0)
                        break
                    if (off + 4 > buf.Size)
                        break
                    sz := NumGet(buf, off, "UInt")
                    off += 4
                    if (off + sz > buf.Size)
                        break
                    if PlaceClipboardRawBytesLocked(fmt, buf.Ptr + off, sz)
                        restoredCount += 1
                    else
                        skippedOrFailed += 1
                    off += sz
                }
            }
        }
        if (skippedOrFailed > 0) {
            if (restoredCount > 0) {
                outSeq := CloseClipboardAndCaptureOwnedSeq(&clipOpened)
                return "partial"
            }
            return "failed"
        }
        outSeq := CloseClipboardAndCaptureOwnedSeq(&clipOpened)
        return "restored"
    } catch {
        return "failed"
    } finally {
        if clipOpened
            try DllCall("CloseClipboard")
        Critical(prevCritical)
    }
}

SafeClipboardBackup() {
    try {
        return { ok: true, data: ClipboardAll() }
    } catch {
        return { ok: false, data: "" }
    }
}

SafeClipboardRestore(clipBackup) {
    try {
        if clipBackup.ok {
            A_Clipboard := clipBackup.data
            return true
        }
    } catch {
        ; If the clipboard is locked, ignore only the restore failure and keep the app running.
    }
    return false
}

EstimateOutlookWebMailSize() {
    global MAIL_SIZE_CHECK_RUNNING, CLIPBOARD_OP_IN_PROGRESS, SELECTED_TRANSLATE_STATE, MAIL_COPY_TIMEOUT_SECONDS

    if MAIL_SIZE_CHECK_RUNNING {
        ShowTimedTooltip("A mail size estimate is already running.")
        return
    }
    if (CLIPBOARD_OP_IN_PROGRESS || SELECTED_TRANSLATE_STATE.copyInProgress) {
        ShowTimedTooltip("Another clipboard operation is already running.")
        return
    }

    sourceHwnd := WinExist("A")
    if !IsOutlookWebMailContext(sourceHwnd) {
        ShowTimedTooltip("Open an Outlook web mail compose window and try again.")
        return
    }

    sourcePid := 0
    try sourcePid := WinGetPID("ahk_id " sourceHwnd)
    if !sourcePid {
        ShowTimedTooltip("Could not identify the active Outlook window process.")
        return
    }

    ; The backup below must hold the user's own clipboard, not the image of an image translation.
    if !RestoreImagePasteClipboard() {
        ShowTimedTooltip("The clipboard is busy. Try again in a moment.")
        return
    }

    MAIL_SIZE_CHECK_RUNNING := true
    CLIPBOARD_OP_IN_PROGRESS := true
    Critical("On")
    clipBackup := { ok: false, data: "" }
    restoreRequired := false
    skipRestore := false
    expectedRestoreSeq := 0
    restoreStatus := "skipped"
    copiedBody := false
    message := ""

    try {
        clearRes := BackupAndClearClipboardLocked(sourceHwnd, &clipBackup, &expectedRestoreSeq)
        if !clearRes.ok {
            if (clearRes.reason == "focus_lost")
                throw Error("The Outlook window changed before copying.")
            if (clearRes.reason == "incomplete_backup")
                throw Error("Existing clipboard formats could not be safely backed up.")
            throw Error("Could not back up the clipboard.")
        }
        restoreRequired := true

        if (WinExist("A") != sourceHwnd)
            throw Error("The Outlook window changed before selecting the message body.")

        Send("^a")
        Sleep(80)

        if !WinActive("ahk_id " sourceHwnd)
            throw Error("The Outlook window changed before the message body was copied.")

        sequenceBeforeCopy := expectedRestoreSeq
        if (DllCall("GetClipboardSequenceNumber", "UInt") != sequenceBeforeCopy) {
            skipRestore := true
            throw Error("Clipboard changed before copying the message body.")
        }
        Send("^c")
        copiedChange := WaitForClipboardChange(sequenceBeforeCopy, MAIL_COPY_TIMEOUT_SECONDS)
        if copiedChange
            Sleep(150)

        mailRead := ReadClipboardHtmlPackageSizeLocked(sourceHwnd, sourcePid, sequenceBeforeCopy)
        if (!mailRead.lockFailed && !mailRead.foreign)
            expectedRestoreSeq := mailRead.seq

        if mailRead.foreign {
            skipRestore := true
            throw Error("Clipboard changed by another application.")
        }
        if !mailRead.ok {
            if (mailRead.reason == "focus_lost")
                throw Error("The Outlook window changed while reading the message body.")
            if (mailRead.reason == "no_html")
                throw Error("Click inside the message body and try again.")
            if !copiedChange
                throw Error("Could not copy the message body within 3 seconds.")
            throw Error("The copied message body is empty.")
        }

        estimatedBytes := CalculateOutlookWebMailBytes(mailRead.size)
        estimatedMb := estimatedBytes / 1048576
        message := "Outlook web mail estimate: ~" Format("{:.2f}", estimatedMb) " MB"
        message .= "`r`nBody + subject/header allowance, attachments excluded"
        message .= "`r`nActual sent size may differ."
        copiedBody := true
    } catch as e {
        message := "Mail size estimate failed: " ShortErrorMessage(e.Message)
    } finally {
        if (restoreRequired && !skipRestore)
            restoreStatus := RestoreClipboardIfUnchanged(clipBackup, expectedRestoreSeq)
        DisposeClipboardBackup(clipBackup)
        clipBackup := { ok: false, data: "" }

        if (copiedBody && WinActive("ahk_id " sourceHwnd))
            Send("{Right}")

        MAIL_SIZE_CHECK_RUNNING := false
        CLIPBOARD_OP_IN_PROGRESS := false
        Critical("Off")
    }

    if (restoreRequired && !skipRestore && (restoreStatus == "failed" || restoreStatus == "changed" || restoreStatus == "partial"))
        message .= (restoreStatus == "partial")
            ? "`r`nWarning: Some special clipboard formats could not be restored."
            : "`r`nWarning: The original clipboard could not be restored."
    ShowTimedTooltip(message, (restoreStatus == "restored" || restoreStatus == "skipped") ? 5000 : 7000)
}

IsOutlookWebMailContext(hwnd) {
    if !hwnd
        return false

    try {
        hostProcess := StrLower(WinGetProcessName("ahk_id " hwnd))
        windowTitle := WinGetTitle("ahk_id " hwnd)
    } catch {
        return false
    }

    focusedProcess := GetFocusedWindowProcessName(hwnd)
    return IsSupportedOutlookWebMailHost(hostProcess, focusedProcess, windowTitle)
}

IsSupportedOutlookWebMailHost(hostProcess, focusedProcess, windowTitle) {
    hostProcess := StrLower(hostProcess)
    focusedProcess := StrLower(focusedProcess)
    titleHasOutlook := InStr(windowTitle, "Outlook", false) > 0

    if (hostProcess == "olk.exe" || hostProcess == "outlook.exe")
        return true
    if ((hostProcess == "msedge.exe" || hostProcess == "chrome.exe") && titleHasOutlook)
        return true
    return ((hostProcess == "msedgewebview2.exe" || focusedProcess == "msedgewebview2.exe") && titleHasOutlook)
}

CalculateOutlookWebMailBytes(clipboardBytes) {
    global MAIL_SUBJECT_ALLOWANCE_BYTES, MAIL_HEADER_ALLOWANCE_BYTES, MAIL_ENCODING_FACTOR
    clipboardBytes := Max(0, Integer(clipboardBytes))
    return Ceil((clipboardBytes + MAIL_SUBJECT_ALLOWANCE_BYTES) * MAIL_ENCODING_FACTOR
        + MAIL_HEADER_ALLOWANCE_BYTES)
}

GetFocusedWindowProcessName(activeHwnd) {
    try {
        activeThreadId := DllCall("GetWindowThreadProcessId", "Ptr", activeHwnd, "UInt*", &activePid := 0, "UInt")
        if !activeThreadId
            return ""

        guiInfo := Buffer(8 + 6 * A_PtrSize + 16, 0)
        NumPut("UInt", guiInfo.Size, guiInfo, 0)
        if !DllCall("GetGUIThreadInfo", "UInt", activeThreadId, "Ptr", guiInfo.Ptr)
            return ""

        focusHwnd := NumGet(guiInfo, 8 + A_PtrSize, "Ptr")
        if !focusHwnd
            return ""
        DllCall("GetWindowThreadProcessId", "Ptr", focusHwnd, "UInt*", &focusPid := 0)
        return focusPid ? StrLower(ProcessGetName(focusPid)) : ""
    } catch {
        return ""
    }
}

WaitForClipboardChange(sequenceBefore, timeoutSeconds) {
    deadline := A_TickCount + Round(timeoutSeconds * 1000)
    while (A_TickCount < deadline) {
        if (DllCall("GetClipboardSequenceNumber", "UInt") != sequenceBefore && ClipWait(0.1, true))
            return true
        Sleep(25)
    }
    return false
}

GetProcessParentMap() {
    parentMap := Map()
    hSnap := DllCall("CreateToolhelp32Snapshot", "UInt", 0x00000002, "UInt", 0, "Ptr")
    if (!hSnap || hSnap == -1)
        return parentMap
    try {
        structSize := (A_PtrSize == 8) ? 568 : 556
        ppidOffset := (A_PtrSize == 8) ? 32 : 24
        pe := Buffer(structSize, 0)
        NumPut("UInt", structSize, pe, 0)
        if DllCall("Process32FirstW", "Ptr", hSnap, "Ptr", pe.Ptr, "Int") {
            loop {
                pid := NumGet(pe, 8, "UInt")
                ppid := NumGet(pe, ppidOffset, "UInt")
                if pid
                    parentMap[pid] := ppid
                if !DllCall("Process32NextW", "Ptr", hSnap, "Ptr", pe.Ptr, "Int")
                    break
            }
        }
        return parentMap
    } finally {
        DllCall("CloseHandle", "Ptr", hSnap)
    }
}

GetProcessImagePath(pid) {
    if !pid
        return ""
    hProc := DllCall("Kernel32\OpenProcess", "UInt", 0x1000, "Int", 0, "UInt", pid, "Ptr")
    if !hProc
        return ""
    try {
        capChars := 1024
        buf := Buffer(capChars * 2, 0)
        sz := capChars
        if !DllCall("Kernel32\QueryFullProcessImageNameW", "Ptr", hProc, "UInt", 0, "Ptr", buf.Ptr, "UInt*", &sz, "Int")
            return ""
        return StrGet(buf.Ptr, sz, "UTF-16")
    } finally {
        DllCall("Kernel32\CloseHandle", "Ptr", hProc)
    }
}

GetExeBaseName(exePath) {
    p := Trim(String(exePath))
    if (p == "")
        return ""
    lastSlash := Max(InStr(p, "\", , -1), InStr(p, "/", , -1))
    return StrLower(lastSlash ? SubStr(p, lastSlash + 1) : p)
}

GetDirectUwpChildWindowPids(parentHwnd, sourcePath := "") {
    pids := Map()
    if !parentHwnd
        return pids
    if (GetExeBaseName(sourcePath) != "applicationframehost.exe")
        return pids
    winCls := ""
    try winCls := WinGetClass("ahk_id " parentHwnd)
    if (winCls != "ApplicationFrameWindow")
        return pids

    sourcePid := 0
    DllCall("GetWindowThreadProcessId", "Ptr", parentHwnd, "UInt*", &sourcePid)
    childHwnd := DllCall("User32\GetWindow", "Ptr", parentHwnd, "UInt", 5, "Ptr") ; GW_CHILD = 5
    loop 256 {
        if !childHwnd
            break
        cPid := 0
        DllCall("GetWindowThreadProcessId", "Ptr", childHwnd, "UInt*", &cPid)
        if (cPid && cPid != sourcePid)
            pids[cPid] := true
        childHwnd := DllCall("User32\GetWindow", "Ptr", childHwnd, "UInt", 2, "Ptr") ; GW_HWNDNEXT = 2
    }
    return pids
}

IsGenericShellExe(exeName) {
    static shellExes := Map(
        "explorer.exe", true,
        "svchost.exe", true,
        "cmd.exe", true,
        "powershell.exe", true,
        "pwsh.exe", true,
        "windowsterminal.exe", true,
        "services.exe", true,
        "conhost.exe", true,
        "runtimebroker.exe", true,
        "sihost.exe", true,
        "taskhostw.exe", true,
        "wininit.exe", true
    )
    return shellExes.Has(StrLower(Trim(String(exeName))))
}

IsPidDescendantOf(childPid, ancestorPid, parentMap, maxDepth := 6) {
    if (!childPid || !ancestorPid || !IsObject(parentMap))
        return false
    if (childPid == ancestorPid)
        return true
    cur := childPid
    seen := Map()
    loop maxDepth {
        if (!parentMap.Has(cur) || seen.Has(cur))
            return false
        seen[cur] := true
        parentPid := parentMap[cur]
        if (parentPid == ancestorPid)
            return true
        if (!parentPid || parentPid == cur)
            return false
        cur := parentPid
    }
    return false
}

IsClipboardOwnerRelationshipValid(ownerPid, sourcePid, parentMap, uwpChildPids := 0, ownerPath := "", sourcePath := "") {
    if (!ownerPid || !sourcePid)
        return false
    if (ownerPid == sourcePid)
        return true
    if (IsObject(uwpChildPids) && uwpChildPids.Has(ownerPid))
        return true

    ownerBase := GetExeBaseName(ownerPath)

    ; Embedded WebView2 host processes write clipboard on behalf of their hosting window or UWP child.
    if (ownerBase == "msedgewebview2.exe") {
        if IsPidDescendantOf(ownerPid, sourcePid, parentMap, 6)
            return true
        if IsObject(uwpChildPids) {
            for cPid in uwpChildPids {
                if IsPidDescendantOf(ownerPid, cPid, parentMap, 6)
                    return true
            }
        }
    }

    ; Multi-process same-binary host/renderer browsers/apps (e.g. Chrome/Edge/Electron) excluding Windows shells.
    if (ownerPath != "" && sourcePath != "" && StrLower(ownerPath) == StrLower(sourcePath) && !IsGenericShellExe(ownerBase)) {
        if (IsPidDescendantOf(ownerPid, sourcePid, parentMap, 4) || IsPidDescendantOf(sourcePid, ownerPid, parentMap, 4))
            return true
    }

    return false
}

IsClipboardOwnerCompatible(ownerHwnd, sourceHwnd, sourcePid) {
    if !ownerHwnd
        return false
    if (sourceHwnd && ownerHwnd == sourceHwnd)
        return true
    prevDetect := A_DetectHiddenWindows
    DetectHiddenWindows(true)
    try {
        ownerPid := 0
        try ownerPid := WinGetPID("ahk_id " ownerHwnd)
        if (!ownerPid || !sourcePid)
            return false
        if (ownerPid == sourcePid)
            return true
        parentMap := GetProcessParentMap()
        ownerPath := GetProcessImagePath(ownerPid)
        sourcePath := GetProcessImagePath(sourcePid)
        uwpChildPids := GetDirectUwpChildWindowPids(sourceHwnd, sourcePath)
        return IsClipboardOwnerRelationshipValid(ownerPid, sourcePid, parentMap, uwpChildPids, ownerPath, sourcePath)
    } finally {
        DetectHiddenWindows(prevDetect)
    }
}

EncodeBitmapToPngBuffer(pBitmap) {
    if !pBitmap
        return 0
    encoder := FindImageEncoder("image/png")
    if !IsObject(encoder)
        return 0

    pStream := 0
    try {
        hr := DllCall("ole32\CreateStreamOnHGlobal", "Ptr", 0, "Int", true, "Ptr*", &pStream, "Int")
        if (hr < 0 || !pStream)
            return 0
        if (DllCall("gdiplus\GdipSaveImageToStream", "Ptr", pBitmap, "Ptr", pStream, "Ptr", encoder.pCodec, "Ptr", 0, "Int") != 0)
            return 0
        statStg := Buffer(A_PtrSize == 8 ? 80 : 72, 0)
        ComCall(12, pStream, "Ptr", statStg.Ptr, "UInt", 1) ; IStream::Stat(..., STATFLAG_NONAME)
        pngSize := NumGet(statStg, A_PtrSize == 8 ? 16 : 8, "UInt64")
        if (pngSize <= 0 || pngSize > 0x7FFFFFFF)
            return 0
        hMem := 0
        if (DllCall("ole32\GetHGlobalFromStream", "Ptr", pStream, "Ptr*", &hMem, "Int") < 0 || !hMem)
            return 0
        pSrc := DllCall("GlobalLock", "Ptr", hMem, "Ptr")
        if !pSrc
            return 0
        try {
            pngBuf := Buffer(pngSize, 0)
            DllCall("RtlMoveMemory", "Ptr", pngBuf.Ptr, "Ptr", pSrc, "UPtr", pngSize)
            return pngBuf
        } finally {
            DllCall("GlobalUnlock", "Ptr", hMem)
        }
    } finally {
        if pStream
            try ObjRelease(pStream)
    }
}

BuildDibClipboardBuffer(pBitmap) {
    if !pBitmap
        return 0
    static off1 := A_PtrSize = 8 ? 52 : 44
    static off2 := A_PtrSize = 8 ? 32 : 24
    hBitmap := Gdip_CreateHBITMAPFromBitmap(pBitmap)
    if !hBitmap
        return 0
    try {
        oi := Buffer(A_PtrSize = 8 ? 104 : 84, 0)
        if !DllCall("GetObject", "Ptr", hBitmap, "Int", oi.Size, "Ptr", oi.Ptr, "Int")
            return 0
        imgSize := NumGet(oi, off1, "UInt")
        bitsPtr := NumGet(oi, off2 - A_PtrSize, "Ptr")
        if (!bitsPtr || imgSize == 0)
            return 0
        dibBuf := Buffer(40 + imgSize, 0)
        DllCall("RtlMoveMemory", "Ptr", dibBuf.Ptr, "Ptr", oi.Ptr + off2, "UPtr", 40)
        DllCall("RtlMoveMemory", "Ptr", dibBuf.Ptr + 40, "Ptr", bitsPtr, "UPtr", imgSize)
        if (NumGet(dibBuf, 24, "Int") <= 0)
            NumPut("Int", 3780, dibBuf, 24)
        if (NumGet(dibBuf, 28, "Int") <= 0)
            NumPut("Int", 3780, dibBuf, 28)
        return dibBuf
    } finally {
        DllCall("DeleteObject", "Ptr", hBitmap)
    }
}

AllocClipboardGlobalFromBuffer(buf) {
    if (!IsObject(buf) || buf.Size <= 0)
        return 0
    hMem := DllCall("GlobalAlloc", "UInt", 0x0002, "UPtr", buf.Size, "Ptr") ; GMEM_MOVEABLE
    if !hMem
        return 0
    pDest := DllCall("GlobalLock", "Ptr", hMem, "Ptr")
    if !pDest {
        DllCall("GlobalFree", "Ptr", hMem)
        return 0
    }
    copied := false
    try {
        DllCall("RtlMoveMemory", "Ptr", pDest, "Ptr", buf.Ptr, "UPtr", buf.Size)
        copied := true
        return hMem
    } catch {
        return 0
    } finally {
        DllCall("GlobalUnlock", "Ptr", hMem)
        if !copied
            try DllCall("GlobalFree", "Ptr", hMem)
    }
}

; With expectedSeq, nothing is written when the clipboard changed since that sequence number was read.
; outCleared tells a failed caller whether the previous content is already gone.
SetBitmapToClipboardLossless(pBitmap, &outSeq := 0, expectedSeq := 0, &outCleared := false) {
    outSeq := 0
    outCleared := false
    hDib := 0
    hPng := 0
    clipOpened := false
    prevCritical := 0
    criticalEntered := false
    try {
        dibBuf := BuildDibClipboardBuffer(pBitmap)
        if !IsObject(dibBuf)
            throw Error("Could not prepare DIB clipboard data")
        hDib := AllocClipboardGlobalFromBuffer(dibBuf)
        if !hDib
            throw Error("Could not allocate DIB clipboard memory")

        pngFmt := 0
        pngBuf := EncodeBitmapToPngBuffer(pBitmap)
        if IsObject(pngBuf) {
            pngFmt := DllCall("RegisterClipboardFormatW", "WStr", "PNG", "UInt")
            if pngFmt
                hPng := AllocClipboardGlobalFromBuffer(pngBuf)
        }

        prevCritical := Critical("On")
        criticalEntered := true
        clipOpened := OpenClipboardWithRetry()
        if !clipOpened
            throw Error("Could not open clipboard")
        if (expectedSeq && DllCall("GetClipboardSequenceNumber", "UInt") != expectedSeq)
            throw Error("Clipboard changed")
        if !DllCall("EmptyClipboard", "Int")
            throw Error("Could not empty clipboard")
        outCleared := true
        if (hPng && pngFmt && DllCall("SetClipboardData", "UInt", pngFmt, "Ptr", hPng, "Ptr"))
            hPng := 0
        if !DllCall("SetClipboardData", "UInt", 8, "Ptr", hDib, "Ptr") ; CF_DIB = 8
            throw Error("Could not copy image to clipboard")
        hDib := 0
        outSeq := CloseClipboardAndCaptureOwnedSeq(&clipOpened)
    } finally {
        if clipOpened
            try DllCall("CloseClipboard")
        if criticalEntered
            Critical(prevCritical)
        if hPng
            try DllCall("GlobalFree", "Ptr", hPng)
        if hDib
            try DllCall("GlobalFree", "Ptr", hDib)
    }
}
