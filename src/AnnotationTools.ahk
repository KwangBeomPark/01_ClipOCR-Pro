; Drag previews, AltGr-safe modifier resolution, annotation rendering/commit/mosaic, and Edit Tools settings.
; Function-only module (no auto-execute code) included by src/ClipOCR-Pro.ahk.

DrawRectPreview(bgColor, hasBorder := true) {
    global ANNOTATION_DRAG_ACTIVE, ANNOTATION_DRAG_CANCELLED
    EnsurePerMonitorDpiAwareness()
    CoordMode("Mouse", "Screen")
    MouseGetPos(&screenStartX, &screenStartY)
    options := "+AlwaysOnTop -Caption +ToolWindow +E0x20 -DPIScale" . (hasBorder ? " +Border" : "")
    PreviewGui := Gui(options)
    WinSetTransparent(100, PreviewGui.Hwnd)
    PreviewGui.BackColor := bgColor

    x := 0, y := 0, w := 0, h := 0, cancelled := false
    ANNOTATION_DRAG_CANCELLED := false
    ANNOTATION_DRAG_ACTIVE := true
    try {
        loop {
            if (ANNOTATION_DRAG_CANCELLED || GetKeyState("Esc", "P")) {
                cancelled := true
                break
            }
            if !GetKeyState("LButton", "P")
                break
            Sleep(10)
            MouseGetPos(&sMXend, &sMYend)

            w := Abs(screenStartX - sMXend)
            h := Abs(screenStartY - sMYend)
            x := (screenStartX < sMXend) ? screenStartX : sMXend
            y := (screenStartY < sMYend) ? screenStartY : sMYend
            if (w > 0 && h > 0)
                PreviewGui.Show("x" x " y" y " w" w " h" h " NA")
        }
        if cancelled
            return { x: 0, y: 0, w: 0, h: 0, cancelled: true }
        MouseGetPos(&sMXend, &sMYend)
        w := Abs(screenStartX - sMXend)
        h := Abs(screenStartY - sMYend)
        x := (screenStartX < sMXend) ? screenStartX : sMXend
        y := (screenStartY < sMYend) ? screenStartY : sMYend
        return { x: x, y: y, w: w, h: h, cancelled: false }
    } finally {
        try PreviewGui.Destroy()
        if cancelled {
            while GetKeyState("Esc", "P")
                Sleep(15)
        }
        ANNOTATION_DRAG_ACTIVE := false
        ANNOTATION_DRAG_CANCELLED := false
    }
}

; Rubber-band preview that also preserves drag direction (start -> end) for arrows.
DrawVectorPreview(bgColor := "Red") {
    global ANNOTATION_DRAG_ACTIVE, ANNOTATION_DRAG_CANCELLED
    EnsurePerMonitorDpiAwareness()
    CoordMode("Mouse", "Screen")
    MouseGetPos(&sx, &sy)
    PreviewGui := Gui("+AlwaysOnTop -Caption +ToolWindow +E0x20 -DPIScale +Border")
    WinSetTransparent(120, PreviewGui.Hwnd)
    PreviewGui.BackColor := bgColor

    ex := sx, ey := sy, cancelled := false
    ANNOTATION_DRAG_CANCELLED := false
    ANNOTATION_DRAG_ACTIVE := true
    try {
        loop {
            if (ANNOTATION_DRAG_CANCELLED || GetKeyState("Esc", "P")) {
                cancelled := true
                break
            }
            if !GetKeyState("LButton", "P")
                break
            Sleep(10)
            MouseGetPos(&ex, &ey)
            x := Min(sx, ex), y := Min(sy, ey)
            w := Abs(sx - ex), h := Abs(sy - ey)
            if (w > 0 && h > 0)
                PreviewGui.Show("x" x " y" y " w" w " h" h " NA")
        }
        if cancelled
            return { x1: 0, y1: 0, x2: 0, y2: 0, cancelled: true }
        MouseGetPos(&ex, &ey)
        return { x1: sx, y1: sy, x2: ex, y2: ey, cancelled: false }
    } finally {
        try PreviewGui.Destroy()
        if cancelled {
            while GetKeyState("Esc", "P")
                Sleep(15)
        }
        ANNOTATION_DRAG_ACTIVE := false
        ANNOTATION_DRAG_CANCELLED := false
    }
}

KeyboardLayoutHasAltGr(hkl := 0) {
    static layoutCache := Map()
    static probeVks := [0x30, 0x31, 0x32, 0x33, 0x34, 0x35, 0x36, 0x37, 0x38, 0x39,
        0x41, 0x42, 0x43, 0x44, 0x45, 0x46, 0x47, 0x48, 0x49, 0x4A, 0x4B, 0x4C, 0x4D,
        0x4E, 0x4F, 0x50, 0x51, 0x52, 0x53, 0x54, 0x55, 0x56, 0x57, 0x58, 0x59, 0x5A,
        0xBA, 0xBB, 0xBC, 0xBD, 0xBE, 0xBF, 0xC0, 0xDB, 0xDC, 0xDD, 0xDE, 0xE2]
    if !hkl
        hkl := DllCall("User32\GetKeyboardLayout", "UInt", 0, "Ptr")
    if !hkl
        return false
    if layoutCache.Has(hkl)
        return layoutCache[hkl]

    ks := Buffer(256, 0)
    NumPut("UChar", 0x80, ks, 0x11) ; VK_CONTROL
    NumPut("UChar", 0x80, ks, 0x12) ; VK_MENU
    outBuf := Buffer(16, 0)
    hasAltGr := false
    for _, vk in probeVks {
        sc := DllCall("User32\MapVirtualKeyExW", "UInt", vk, "UInt", 0, "Ptr", hkl, "UInt")
        ; Flag 4 preserves dead-key state while checking whether Ctrl+Alt produces any character on this layout.
        rc := DllCall("User32\ToUnicodeEx", "UInt", vk, "UInt", sc, "Ptr", ks.Ptr, "Ptr", outBuf.Ptr, "Int", 8, "UInt", 4, "Ptr", hkl, "Int")
        if (rc != 0) {
            hasAltGr := true
            break
        }
    }
    layoutCache[hkl] := hasAltGr
    return hasAltGr
}

GetActiveKeyboardLayoutHasAltGr() {
    fgHwnd := WinExist("A")
    fgTid := fgHwnd ? DllCall("User32\GetWindowThreadProcessId", "Ptr", fgHwnd, "UInt*", 0, "UInt") : 0
    hkl := fgTid ? DllCall("User32\GetKeyboardLayout", "UInt", fgTid, "Ptr") : 0
    if !hkl
        hkl := DllCall("User32\GetKeyboardLayout", "UInt", 0, "Ptr")
    return KeyboardLayoutHasAltGr(hkl)
}

ResolveClipModifierAnnotationMode(lShift, rShift, lCtrl, rCtrl, lAlt, rAlt, layoutHasAltGr := false) {
    shiftDown := !!(lShift || rShift)
    altDown := !!(lAlt || rAlt)
    ; On layouts with an AltGr key (e.g. UK/Polish/German), pressing AltGr alone makes Windows
    ; synthesize LCtrl + RAlt (recorded by AutoHotkey's hook too). Filter that synthetic LCtrl
    ; only when the active keyboard layout actually defines AltGr; on US/Korean layouts, LCtrl+RAlt
    ; remains an explicit Ctrl+Alt chord.
    isAltGrSyntheticCtrl := !!(layoutHasAltGr && rAlt && !lAlt && !rCtrl)
    ctrlDown := !!(lCtrl || rCtrl) && !isAltGrSyntheticCtrl

    if (shiftDown && ctrlDown && altDown)
        return ""
    if (shiftDown && ctrlDown)
        return "Text"
    if (shiftDown && altDown)
        return "Arrow"
    if (ctrlDown && altDown)
        return "Number"
    if shiftDown
        return "Red"
    if ctrlDown
        return "Yellow"
    if altDown
        return "Green"
    return ""
}

ResolveClipClickAction(hasAnyModifier, modMode, annotMode, annotTargetHwnd, clipHwnd, isSticky) {
    if hasAnyModifier {
        if (modMode != "")
            return { action: "annotate", mode: modMode, consumeMode: false, clearModeOnCancel: false }
        return { action: "noop", mode: "", consumeMode: false, clearModeOnCancel: false }
    }
    if (annotMode != "" && clipHwnd == annotTargetHwnd)
        return { action: "annotate", mode: annotMode, consumeMode: !isSticky, clearModeOnCancel: true }
    return { action: "window", mode: "", consumeMode: false, clearModeOnCancel: false }
}

GetControlScreenRect(ctrlHwnd, &left := 0, &top := 0, &width := 0, &height := 0) {
    rectBuf := Buffer(16, 0)
    if !DllCall("GetWindowRect", "Ptr", ctrlHwnd, "Ptr", rectBuf.Ptr, "Int")
        return false
    l := NumGet(rectBuf, 0, "Int")
    t := NumGet(rectBuf, 4, "Int")
    r := NumGet(rectBuf, 8, "Int")
    b := NumGet(rectBuf, 12, "Int")
    w := r - l
    h := b - t
    if (w <= 0 || h <= 0)
        return false
    left := l, top := t, width := w, height := h
    return true
}

MapScreenPointToBitmap(screenX, screenY, picX, picY, picW, picH, bmpW, bmpH) {
    if (bmpW <= 0 || bmpH <= 0)
        return { x: 0, y: 0 }
    scaleX := (picW > 0) ? (bmpW / picW) : 1.0
    scaleY := (picH > 0) ? (bmpH / picH) : 1.0
    return {
        x: Max(0, Min(bmpW - 1, Floor((screenX - picX) * scaleX))),
        y: Max(0, Min(bmpH - 1, Floor((screenY - picY) * scaleY)))
    }
}

MapScreenRectToBitmap(screenX, screenY, screenW, screenH, picX, picY, picW, picH, bmpW, bmpH) {
    if (bmpW <= 0 || bmpH <= 0 || screenW <= 0 || screenH <= 0)
        return { x: 0, y: 0, w: 0, h: 0 }
    scaleX := (picW > 0) ? (bmpW / picW) : 1.0
    scaleY := (picH > 0) ? (bmpH / picH) : 1.0
    left := Max(0, Min(bmpW, Floor((screenX - picX) * scaleX)))
    top := Max(0, Min(bmpH, Floor((screenY - picY) * scaleY)))
    right := Max(0, Min(bmpW, Ceil((screenX + screenW - picX) * scaleX)))
    bottom := Max(0, Min(bmpH, Ceil((screenY + screenH - picY) * scaleY)))
    return {
        x: left,
        y: top,
        w: Max(0, right - left),
        h: Max(0, bottom - top)
    }
}

CommitClipBitmapUpdate(winInfo, nextBitmap, recordUndo := false, nextSeq := -1, expectedRevision := -1) {
    global UNDO_MAX, ClipWins
    if !nextBitmap
        throw Error("Invalid bitmap")
    hBitmap := Gdip_CreateHBITMAPFromBitmap(nextBitmap)
    if !hBitmap
        throw Error("Could not refresh image")
    prevCritical := Critical("On")
    try {
        try {
            hwnd := winInfo.gui.Hwnd
        } catch {
            throw Error("Clip window was closed")
        }
        if !ClipWins.Has(hwnd)
            throw Error("Clip window was closed")
        curRev := winInfo.HasProp("bitmapRevision") ? winInfo.bitmapRevision : 0
        if (expectedRevision >= 0 && curRev != expectedRevision)
            throw Error("Clip image changed during annotation")
        winInfo.picCtrl.Value := "*w0 *h0 HBITMAP:*" hBitmap
        winInfo.bitmapRevision := curRev + 1
        if recordUndo {
            prevBitmap := winInfo.pBitmap
            prevSeq := winInfo.AnnotSeq
            if !winInfo.HasProp("UndoSeqStack")
                winInfo.UndoSeqStack := []
            winInfo.UndoStack.Push(prevBitmap)
            winInfo.UndoSeqStack.Push(prevSeq)
            winInfo.pBitmap := nextBitmap
            if (nextSeq >= 0)
                winInfo.AnnotSeq := nextSeq
            if (winInfo.UndoStack.Length > UNDO_MAX) {
                oldest := winInfo.UndoStack.RemoveAt(1)
                try Gdip_DisposeImage(oldest)
                if (winInfo.UndoSeqStack.Length > UNDO_MAX)
                    winInfo.UndoSeqStack.RemoveAt(1)
            }
            if winInfo.HasProp("RedoStack") {
                for _, staleRedoBmp in winInfo.RedoStack
                    try Gdip_DisposeImage(staleRedoBmp)
                winInfo.RedoStack := []
            }
            if winInfo.HasProp("RedoSeqStack")
                winInfo.RedoSeqStack := []
        }
    } finally {
        DllCall("DeleteObject", "ptr", hBitmap)
        Critical(prevCritical)
    }
    if recordUndo {
        try UpdateClipToolbarState()
    }
}

ApplyMosaicRegion(pGraphics, pBitmap, rx, ry, rw, rh) {
    if (rw < 1 || rh < 1)
        return
    region := Gdip_CloneBitmapArea(pBitmap, rx, ry, rw, rh)
    if !region
        throw Error("Could not extract mosaic region")
    small := 0, gSmall := 0, imageAttr := 0
    try {
        blockSize := Max(6, Min(14, Round(Min(rw, rh) / 3)))
        smallW := Max(1, Round(rw / blockSize))
        smallH := Max(1, Round(rh / blockSize))
        small := Gdip_CreateBitmap(smallW, smallH)
        if !small
            throw Error("Could not create mosaic downsample bitmap")
        gSmall := Gdip_GraphicsFromImage(small)
        if !gSmall
            throw Error("Could not prepare mosaic downsample surface")
        status := DllCall("gdiplus\GdipCreateImageAttributes", "UPtr*", &imageAttr)
        if (status != 0 || !imageAttr)
            throw Error("Could not create mosaic image attributes")
        status := DllCall("gdiplus\GdipSetImageAttributesWrapMode", "UPtr", imageAttr, "Int", 3, "UInt", 0, "Int", 0)
        if (status != 0)
            throw Error("Could not configure mosaic wrap mode")

        Gdip_SetInterpolationMode(gSmall, 7) ; average colors while downscaling
        DllCall("gdiplus\GdipSetPixelOffsetMode", "UPtr", gSmall, "Int", 4) ; Half
        Gdip_SetCompositingMode(gSmall, 1) ; SourceCopy
        status := DllCall("gdiplus\GdipDrawImageRectRect", "UPtr", gSmall, "UPtr", region,
            "Float", 0, "Float", 0, "Float", smallW, "Float", smallH,
            "Float", 0, "Float", 0, "Float", rw, "Float", rh,
            "Int", 2, "UPtr", imageAttr, "UPtr", 0, "UPtr", 0)
        if (status != 0)
            throw Error("Mosaic downsample failed with status " status)
        Gdip_DeleteGraphics(gSmall), gSmall := 0

        Gdip_SetInterpolationMode(pGraphics, 5) ; NearestNeighbor -> blocky mosaic
        DllCall("gdiplus\GdipSetPixelOffsetMode", "UPtr", pGraphics, "Int", 4) ; Half
        Gdip_SetCompositingMode(pGraphics, 1) ; SourceCopy -> replace pixels cleanly
        status := DllCall("gdiplus\GdipDrawImageRectRect", "UPtr", pGraphics, "UPtr", small,
            "Float", rx, "Float", ry, "Float", rw, "Float", rh,
            "Float", 0, "Float", 0, "Float", smallW, "Float", smallH,
            "Int", 2, "UPtr", imageAttr, "UPtr", 0, "UPtr", 0)
        if (status != 0)
            throw Error("Mosaic render failed with status " status)
    } finally {
        try DllCall("gdiplus\GdipSetPixelOffsetMode", "UPtr", pGraphics, "Int", 0)
        try Gdip_SetCompositingMode(pGraphics, 0)
        if imageAttr
            try Gdip_DisposeImageAttributes(imageAttr)
        if gSmall
            try Gdip_DeleteGraphics(gSmall)
        if small
            try Gdip_DisposeImage(small)
        try Gdip_DisposeImage(region)
    }
}

SCW_ApplyAnnotation(hwnd, mode, clearModeOnCancel := true) {
    global ANNOTATION_MODAL_OWNER_HWND, CLI_MODE
    EnsurePerMonitorDpiAwareness()
    if !ClipWins.Has(hwnd)
        return

    winInfo := ClipWins[hwnd]
    try WinGetPos(&winX, &winY, , , "ahk_id " hwnd)
    catch
        return

    if (mode == "Text") {
        ; Capture mouse position before opening InputBox
        CoordMode("Mouse", "Screen")
        MouseGetPos(&clickX, &clickY)

        ; Prevent dialog from opening behind the always-on-top window
        winInfo.gui.Opt("+OwnDialogs")

        ; Calculate position near the mouse
        pos := GetPopupPositionNearMouse(320, 130)

        ; Prompt for text annotation (guard WM_ACTIVATE only when focus moves from this clip to its owned InputBox)
        ANNOTATION_MODAL_OWNER_HWND := hwnd
        try {
            ib := InputBox("Enter the text to display on the image:`n(The text will be placed at the clicked location)", "Add Text Annotation", "X" pos.x " Y" pos.y " w320 h130")
        } finally {
            ANNOTATION_MODAL_OWNER_HWND := 0
        }
        if (CLI_MODE == "" && !WinActive("ahk_id " hwnd))
            HideClipToolbar()
        if (ib.Result != "OK" || ib.Value == "")
            return
        textVal := ib.Value
    }
    else if (mode == "Number") {
        ; Click-based like Text, but stamps an auto-incrementing numbered pin.
        CoordMode("Mouse", "Screen")
        MouseGetPos(&clickX, &clickY)
    }
    else if (mode == "Red")
        rect := DrawRectPreview(GetEffectiveAnnotationColor("Box"))
    else if (mode == "Yellow")
        rect := DrawRectPreview("Yellow", false)
    else if (mode == "Green")
        rect := DrawRectPreview("Lime", false)
    else if (mode == "Mosaic")
        rect := DrawRectPreview("Gray")
    else if (mode == "Arrow")
        vec := DrawVectorPreview(GetEffectiveAnnotationColor("Arrow"))
    else
        return

    isRectMode := (mode == "Red" || mode == "Yellow" || mode == "Green" || mode == "Mosaic")
    if isRectMode {
        if (rect.HasProp("cancelled") && rect.cancelled) {
            if clearModeOnCancel
                ClearAnnotationMode()
            return
        }
        if (rect.w <= 0 || rect.h <= 0)
            return
    }
    if (mode == "Arrow") {
        if (vec.HasProp("cancelled") && vec.cancelled) {
            if clearModeOnCancel
                ClearAnnotationMode()
            return
        }
        vdx := vec.x2 - vec.x1, vdy := vec.y2 - vec.y1
        if (Sqrt(vdx * vdx + vdy * vdy) < 6)
            return
    }

    winInfo := ClipWins.Get(hwnd, 0)
    if (!IsObject(winInfo) || !WinExist("ahk_id " hwnd))
        return
    try WinGetPos(&winX, &winY, , , "ahk_id " hwnd)
    catch
        return

    picOffsetX := winInfo.HasProp("borderW") ? winInfo.borderW : WINDOW_BORDER_WIDTH
    picOffsetY := picOffsetX
    try winInfo.picCtrl.GetPos(&picOffsetX, &picOffsetY)
    ctrlOk := false
    try ctrlOk := GetControlScreenRect(winInfo.picCtrl.Hwnd, &picX, &picY, &picW, &picH)
    if !ctrlOk {
        picX := winX + picOffsetX
        picY := winY + picOffsetY
        picW := winInfo.w
        picH := winInfo.h
    }

    if (mode == "Text" || mode == "Number") {
        mappedPt := MapScreenPointToBitmap(clickX, clickY, picX, picY, picW, picH, winInfo.w, winInfo.h)
        rectX := mappedPt.x
        rectY := mappedPt.y
    } else if (isRectMode) {
        mappedRect := MapScreenRectToBitmap(rect.x, rect.y, rect.w, rect.h, picX, picY, picW, picH, winInfo.w, winInfo.h)
        if (mappedRect.w <= 0 || mappedRect.h <= 0)
            return
        rectX := mappedRect.x
        rectY := mappedRect.y
        rectW := mappedRect.w
        rectH := mappedRect.h
    } else if (mode == "Arrow") {
        pt1 := MapScreenPointToBitmap(vec.x1, vec.y1, picX, picY, picW, picH, winInfo.w, winInfo.h)
        pt2 := MapScreenPointToBitmap(vec.x2, vec.y2, picX, picY, picW, picH, winInfo.w, winInfo.h)
        ax1 := pt1.x, ay1 := pt1.y
        ax2 := pt2.x, ay2 := pt2.y
        if (Sqrt((ax2 - ax1) ** 2 + (ay2 - ay1) ** 2) < 2)
            return
    }

    workBitmap := 0, pGraphics := 0, pPen := 0, pBrush := 0
    seq := 1
    cloneRev := 0
    try {
        prevCritical := Critical("On")
        try {
            winInfo := ClipWins.Get(hwnd, 0)
            if !IsObject(winInfo)
                return
            seq := winInfo.AnnotSeq
            cloneRev := winInfo.HasProp("bitmapRevision") ? winInfo.bitmapRevision : 0
            workBitmap := Gdip_CloneBitmapArea(winInfo.pBitmap, 0, 0, winInfo.w, winInfo.h)
        } finally {
            Critical(prevCritical)
        }
        if !workBitmap
            throw Error("Could not create annotation working image")

        pGraphics := Gdip_GraphicsFromImage(workBitmap)
        if !pGraphics
            throw Error("Could not prepare drawing surface")

        if (mode == "Text") {
            textColorHex := GetEffectiveAnnotationColor("Text")
            textSize := NormalizeAnnotationTextSize(ANNOTATION_TEXT_FONT_SIZE)
            DrawTextAnnotation(pGraphics, textVal, rectX, rectY, Max(1, winInfo.w - rectX), Max(1, winInfo.h - rectY),
                textColorHex, textSize, ANNOTATION_TEXT_BOLD)
        } else if (mode == "Red") {
            boxColorHex := GetEffectiveAnnotationColor("Box")
            lineW := NormalizeAnnotationLineWidth(ANNOTATION_BORDER_WIDTH)
            pPen := Gdip_CreatePen(HexColorToArgb(boxColorHex), lineW)
            if !pPen
                throw Error("Could not create pen")
            status := Gdip_DrawRectangle(pGraphics, pPen, rectX, rectY, rectW, rectH)
            if (status != 0)
                throw Error("Gdip_DrawRectangle failed with status " status)
        } else if (mode == "Yellow") {
            pBrush := Gdip_BrushCreateSolid("0x77FFFF00")
            if !pBrush
                throw Error("Could not create brush")
            status := Gdip_FillRectangle(pGraphics, pBrush, rectX, rectY, rectW, rectH)
            if (status != 0)
                throw Error("Gdip_FillRectangle failed with status " status)
        } else if (mode == "Green") {
            pBrush := Gdip_BrushCreateSolid("0x7700FF00")
            if !pBrush
                throw Error("Could not create brush")
            status := Gdip_FillRectangle(pGraphics, pBrush, rectX, rectY, rectW, rectH)
            if (status != 0)
                throw Error("Gdip_FillRectangle failed with status " status)
        } else if (mode == "Number") {
            pinBgHex := GetEffectiveAnnotationColor("Number")
            pinRadius := NormalizeAnnotationPinRadius(ANNOTATION_NUMBER_PIN_RADIUS)
            DrawNumberPinAnnotation(pGraphics, rectX, rectY, seq, pinBgHex, pinRadius)
        } else if (mode == "Mosaic") {
            ; Clamp the region to the image bounds before pixelating.
            rx := Max(0, rectX)
            ry := Max(0, rectY)
            rRight := Min(winInfo.w, rectX + rectW)
            rBottom := Min(winInfo.h, rectY + rectH)
            rw := rRight - rx
            rh := rBottom - ry
            ApplyMosaicRegion(pGraphics, workBitmap, rx, ry, rw, rh)
        } else if (mode == "Arrow") {
            arrowColorHex := GetEffectiveAnnotationColor("Arrow")
            lineW := NormalizeAnnotationLineWidth(ANNOTATION_BORDER_WIDTH)
            DrawArrowAnnotation(pGraphics, ax1, ay1, ax2, ay2, arrowColorHex, lineW)
        }

        Gdip_DeleteGraphics(pGraphics), pGraphics := 0
        nextSeq := (mode == "Number") ? (seq + 1) : -1
        CommitClipBitmapUpdate(winInfo, workBitmap, true, nextSeq, cloneRev)
        workBitmap := 0
    } catch as e {
        ToolTip("⚠️ 주석 그리기 실패: " ShortErrorMessage(e.Message) "`r`n⚠️ Annotation failed.")
        SetTimer(() => ToolTip(), -2500)
    } finally {
        if pPen
            Gdip_DeletePen(pPen)
        if pBrush
            Gdip_DeleteBrush(pBrush)
        if pGraphics
            Gdip_DeleteGraphics(pGraphics)
        if workBitmap
            Gdip_DisposeImage(workBitmap)
    }
}

HideAnnotationHintTip() {
    ToolTip()
}

StartAnnotationMode(mode, targetHwnd := 0, sticky := false) {
    global ANNOTATION_MODE, ANNOTATION_TARGET_HWND, ANNOTATION_STICKY, RightClickedHwnd, CLI_MODE
    hwnd := targetHwnd ? targetHwnd : RightClickedHwnd
    if !ClipWins.Has(hwnd)
        return

    SetTimer(HideAnnotationHintTip, 0)
    SetTimer(ClearAnnotationMode, 0)
    ANNOTATION_MODE := mode
    ANNOTATION_TARGET_HWND := hwnd
    ANNOTATION_STICKY := !!sticky
    if (CLI_MODE == "" && !WinActive("ahk_id " ANNOTATION_TARGET_HWND))
        WinActivate("ahk_id " ANNOTATION_TARGET_HWND)
    UpdateClipToolbarState()
    if (ANNOTATION_STICKY) {
        if (CLI_MODE == "") {
            if (mode == "Text" || mode == "Number")
                ToolTip("✍️ 연속 찍기 ON — 클릭마다 추가 (Esc 또는 버튼 재클릭으로 종료)`r`n✍️ Continuous mode ON — Click to add (Esc or click button to exit)")
            else
                ToolTip("📝 연속 그리기 ON — 드래그할 때마다 추가 (Esc 또는 버튼 재클릭으로 종료)`r`n📝 Continuous draw ON — Drag to draw (Esc or click button to exit)")
            SetTimer(HideAnnotationHintTip, -2600)
        }
    } else {
        if (CLI_MODE == "") {
            if (mode == "Text" || mode == "Number")
                ToolTip("✍️ 주석을 추가할 위치를 마우스로 클릭하세요.`r`n✍️ Click on the clip to place it.")
            else
                ToolTip("📝 마우스로 영역을 드래그하세요.`r`n📝 Drag an area on the clip.")
        }
        SetTimer(ClearAnnotationMode, -10000)
    }
}

ClearAnnotationMode() {
    global ANNOTATION_MODE, ANNOTATION_TARGET_HWND, ANNOTATION_STICKY
    SetTimer(HideAnnotationHintTip, 0)
    SetTimer(ClearAnnotationMode, 0)
    ANNOTATION_MODE := ""
    ANNOTATION_TARGET_HWND := 0
    ANNOTATION_STICKY := false
    ToolTip()
    UpdateClipToolbarState()
}

; ── Edit Tools (Annotation Style) helpers, drawing & persistence ──
NormalizeHexColor(value, fallback := "FF0000") {
    cleaned := StrUpper(RegExReplace(Trim(String(value)), "^#"))
    if RegExMatch(cleaned, "^[0-9A-F]{6}$")
        return cleaned
    fb := StrUpper(RegExReplace(Trim(String(fallback)), "^#"))
    return RegExMatch(fb, "^[0-9A-F]{6}$") ? fb : "FF0000"
}

HexColorToArgb(hexColor, alphaHex := "FF") {
    alpha := StrUpper(Trim(String(alphaHex)))
    if !RegExMatch(alpha, "^[0-9A-F]{2}$")
        alpha := "FF"
    return Integer("0x" alpha NormalizeHexColor(hexColor))
}

HexColorToColorRef(hexColor) {
    h := NormalizeHexColor(hexColor)
    r := Integer("0x" SubStr(h, 1, 2))
    g := Integer("0x" SubStr(h, 3, 2))
    b := Integer("0x" SubStr(h, 5, 2))
    return (b << 16) | (g << 8) | r
}

ColorRefToHexColor(colorRef) {
    val := Integer(colorRef)
    r := val & 0xFF
    g := (val >> 8) & 0xFF
    b := (val >> 16) & 0xFF
    return Format("{:02X}{:02X}{:02X}", r, g, b)
}

GetWcagRelativeLuminance(hexColor) {
    h := NormalizeHexColor(hexColor)
    sR := Integer("0x" SubStr(h, 1, 2)) / 255.0
    sG := Integer("0x" SubStr(h, 3, 2)) / 255.0
    sB := Integer("0x" SubStr(h, 5, 2)) / 255.0
    linR := (sR <= 0.04045) ? (sR / 12.92) : (((sR + 0.055) / 1.055) ** 2.4)
    linG := (sG <= 0.04045) ? (sG / 12.92) : (((sG + 0.055) / 1.055) ** 2.4)
    linB := (sB <= 0.04045) ? (sB / 12.92) : (((sB + 0.055) / 1.055) ** 2.4)
    return 0.2126 * linR + 0.7152 * linG + 0.0722 * linB
}

GetWcagContrastRatio(hex1, hex2) {
    l1 := GetWcagRelativeLuminance(hex1)
    l2 := GetWcagRelativeLuminance(hex2)
    hi := Max(l1, l2)
    lo := Min(l1, l2)
    return (hi + 0.05) / (lo + 0.05)
}

GetContrastTextHexColor(bgHex) {
    ; Keep crisp white digits when contrast meets WCAG AA large/bold text (>= 3.0:1, e.g. Red/Blue/Green/Purple/Black);
    ; otherwise pick whichever of dark (#111111) or white (#FFFFFF) gives higher WCAG contrast (e.g. Orange -> #111111 6.69:1).
    whiteRatio := GetWcagContrastRatio(bgHex, "FFFFFF")
    if (whiteRatio >= 3.0)
        return "FFFFFF"
    darkRatio := GetWcagContrastRatio(bgHex, "111111")
    return (darkRatio >= whiteRatio) ? "111111" : "FFFFFF"
}

GetAnnotationColorPresets() {
    return [
        { label: "Red (#FF0000)", color: "FF0000" },
        { label: "Orange (#FF6D00)", color: "FF6D00" },
        { label: "Blue (#1E88E5)", color: "1E88E5" },
        { label: "Green (#2E7D32)", color: "2E7D32" },
        { label: "Purple (#8E24AA)", color: "8E24AA" },
        { label: "Yellow (#FFEB3B)", color: "FFEB3B" },
        { label: "Black (#111111)", color: "111111" },
        { label: "White (#FFFFFF)", color: "FFFFFF" }
    ]
}

GetAnnotationColorPresetLabels(currentHex := "") {
    labels := []
    presets := GetAnnotationColorPresets()
    found := false
    norm := (currentHex != "") ? NormalizeHexColor(currentHex) : ""
    for _, opt in presets {
        labels.Push(opt.label)
        if (norm != "" && opt.color == norm)
            found := true
    }
    if (norm != "" && !found)
        labels.Push("Custom (#" norm ")")
    return labels
}

GetAnnotationColorIndex(hexColor) {
    norm := NormalizeHexColor(hexColor)
    presets := GetAnnotationColorPresets()
    for idx, opt in presets {
        if (opt.color == norm)
            return idx
    }
    return presets.Length + 1
}

GetAnnotationColorFromLabel(label, fallback := "FF0000") {
    if RegExMatch(String(label), "#([0-9A-Fa-f]{6})", &m)
        return NormalizeHexColor(m[1], fallback)
    return NormalizeHexColor(fallback)
}

IsValidAnnotationLineWidth(value) {
    global ANNOTATION_LINE_WIDTH_MIN, ANNOTATION_LINE_WIDTH_MAX
    trimmed := Trim(String(value))
    if !RegExMatch(trimmed, "^\d+$")
        return false
    w := Integer(trimmed)
    return (w >= ANNOTATION_LINE_WIDTH_MIN && w <= ANNOTATION_LINE_WIDTH_MAX)
}

NormalizeAnnotationLineWidth(value) {
    global ANNOTATION_LINE_WIDTH_DEFAULT
    return IsValidAnnotationLineWidth(value) ? Integer(Trim(String(value))) : ANNOTATION_LINE_WIDTH_DEFAULT
}

IsValidAnnotationPinRadius(value) {
    global ANNOTATION_PIN_RADIUS_MIN, ANNOTATION_PIN_RADIUS_MAX
    trimmed := Trim(String(value))
    if !RegExMatch(trimmed, "^\d+$")
        return false
    r := Integer(trimmed)
    return (r >= ANNOTATION_PIN_RADIUS_MIN && r <= ANNOTATION_PIN_RADIUS_MAX)
}

NormalizeAnnotationPinRadius(value) {
    global ANNOTATION_PIN_RADIUS_DEFAULT
    return IsValidAnnotationPinRadius(value) ? Integer(Trim(String(value))) : ANNOTATION_PIN_RADIUS_DEFAULT
}

IsValidAnnotationTextSize(value) {
    global ANNOTATION_TEXT_SIZE_MIN, ANNOTATION_TEXT_SIZE_MAX
    trimmed := Trim(String(value))
    if !RegExMatch(trimmed, "^\d+$")
        return false
    sz := Integer(trimmed)
    return (sz >= ANNOTATION_TEXT_SIZE_MIN && sz <= ANNOTATION_TEXT_SIZE_MAX)
}

NormalizeAnnotationTextSize(value) {
    global ANNOTATION_TEXT_SIZE_DEFAULT
    return IsValidAnnotationTextSize(value) ? Integer(Trim(String(value))) : ANNOTATION_TEXT_SIZE_DEFAULT
}

GetNumberPinFontSize(radius, seq) {
    r := NormalizeAnnotationPinRadius(radius)
    base := Max(8, Round(r * 0.87))
    if (seq >= 100)
        return Max(7, Round(base * 0.68))
    if (seq >= 10)
        return Max(7, Round(base * 0.82))
    return base
}

GetEffectiveAnnotationColor(toolKey, styleCfg := "") {
    global ANNOTATION_SYNC_COLOR, ANNOTATION_COMMON_COLOR, ANNOTATION_BOX_COLOR
    global ANNOTATION_ARROW_COLOR, ANNOTATION_NUMBER_BG_COLOR, ANNOTATION_TEXT_COLOR, ANNOTATION_COLOR_DEFAULT
    if IsObject(styleCfg) {
        if styleCfg.syncColor
            return NormalizeHexColor(styleCfg.commonColor, ANNOTATION_COLOR_DEFAULT)
        switch toolKey {
            case "Box":
                return NormalizeHexColor(styleCfg.boxColor, ANNOTATION_COLOR_DEFAULT)
            case "Arrow":
                return NormalizeHexColor(styleCfg.arrowColor, ANNOTATION_COLOR_DEFAULT)
            case "Number":
                return NormalizeHexColor(styleCfg.numberBgColor, ANNOTATION_COLOR_DEFAULT)
            case "Text":
                return NormalizeHexColor(styleCfg.textColor, ANNOTATION_COLOR_DEFAULT)
            default:
                return NormalizeHexColor(styleCfg.commonColor, ANNOTATION_COLOR_DEFAULT)
        }
    }
    if ANNOTATION_SYNC_COLOR
        return NormalizeHexColor(ANNOTATION_COMMON_COLOR, ANNOTATION_COLOR_DEFAULT)
    switch toolKey {
        case "Box":
            return NormalizeHexColor(ANNOTATION_BOX_COLOR, ANNOTATION_COLOR_DEFAULT)
        case "Arrow":
            return NormalizeHexColor(ANNOTATION_ARROW_COLOR, ANNOTATION_COLOR_DEFAULT)
        case "Number":
            return NormalizeHexColor(ANNOTATION_NUMBER_BG_COLOR, ANNOTATION_COLOR_DEFAULT)
        case "Text":
            return NormalizeHexColor(ANNOTATION_TEXT_COLOR, ANNOTATION_COLOR_DEFAULT)
        default:
            return NormalizeHexColor(ANNOTATION_COMMON_COLOR, ANNOTATION_COLOR_DEFAULT)
    }
}

DrawArrowAnnotation(pGraphics, ax1, ay1, ax2, ay2, colorHex, lineWidth) {
    pPen := 0
    try {
        lineW := NormalizeAnnotationLineWidth(lineWidth)
        pPen := Gdip_CreatePen(HexColorToArgb(colorHex), lineW)
        if !pPen
            throw Error("Could not create arrow pen")
        ; Round caps/joins plus anti-aliasing keep diagonal arrowheads crisp at any thickness.
        try DllCall("gdiplus\GdipSetPenStartCap", "Ptr", pPen, "Int", 2)
        try DllCall("gdiplus\GdipSetPenEndCap", "Ptr", pPen, "Int", 2)
        try DllCall("gdiplus\GdipSetPenLineJoin", "Ptr", pPen, "Int", 2)
        Gdip_SetSmoothingMode(pGraphics, 4)

        status := Gdip_DrawLine(pGraphics, pPen, ax1, ay1, ax2, ay2)
        if (status != 0)
            throw Error("Gdip_DrawLine failed with status " status)
        adx := ax2 - ax1, ady := ay2 - ay1
        alen := Sqrt(adx * adx + ady * ady)
        if (alen >= 2) {
            ux := adx / alen, uy := ady / alen
            headLen := Min(Max(12, lineW * 5), alen * 0.6)
            headW := headLen * 0.6
            bx := ax2 - ux * headLen, by := ay2 - uy * headLen
            perpX := -uy, perpY := ux
            wing1X := bx + perpX * headW, wing1Y := by + perpY * headW
            wing2X := bx - perpX * headW, wing2Y := by - perpY * headW
            headPts := wing1X "," wing1Y "|" ax2 "," ay2 "|" wing2X "," wing2Y
            status := Gdip_DrawLines(pGraphics, pPen, headPts)
            if (status != 0)
                throw Error("Gdip_DrawLines failed with status " status)
        }
    } finally {
        try Gdip_SetSmoothingMode(pGraphics, 0)
        if pPen
            try Gdip_DeletePen(pPen)
    }
}

DrawNumberPinAnnotation(pGraphics, centerX, centerY, seq, bgHex, radius) {
    pBrush := 0
    pRingPen := 0
    try {
        r := NormalizeAnnotationPinRadius(radius)
        normBg := NormalizeHexColor(bgHex)
        pBrush := Gdip_BrushCreateSolid(HexColorToArgb(normBg))
        if !pBrush
            throw Error("Could not create number pin brush")
        Gdip_SetSmoothingMode(pGraphics, 4)
        status := Gdip_FillEllipse(pGraphics, pBrush, centerX - r, centerY - r, r * 2, r * 2)
        if (status != 0)
            throw Error("Gdip_FillEllipse failed with status " status)
        ; Add a subtle dark outline for very bright pin fills (e.g. white) so pins stay visible on light captures.
        if (GetWcagRelativeLuminance(normBg) >= 0.85) {
            pRingPen := Gdip_CreatePen(0xFF333333, 1.5)
            if pRingPen
                Gdip_DrawEllipse(pGraphics, pRingPen, centerX - r, centerY - r, r * 2, r * 2)
        }
        Gdip_SetSmoothingMode(pGraphics, 0)

        textHex := GetContrastTextHexColor(normBg)
        fontSize := GetNumberPinFontSize(r, seq)
        textOpts := "x" (centerX - r) " y" (centerY - r) " cFF" textHex " s" fontSize " Bold Center vCenter"
        status := Gdip_TextToGraphics(pGraphics, String(seq), textOpts, "Malgun Gothic", r * 2, r * 2)
        if (status != 0)
            status := Gdip_TextToGraphics(pGraphics, String(seq), textOpts, "Arial", r * 2, r * 2)
        if (status != 0)
            throw Error("Gdip_TextToGraphics failed with status " status)
    } finally {
        try Gdip_SetSmoothingMode(pGraphics, 0)
        if pRingPen
            try Gdip_DeletePen(pRingPen)
        if pBrush
            try Gdip_DeleteBrush(pBrush)
    }
}

DrawTextAnnotation(pGraphics, textVal, x, y, maxW, maxH, colorHex, fontSize, isBold := true) {
    normColor := NormalizeHexColor(colorHex)
    sz := NormalizeAnnotationTextSize(fontSize)
    opts := "x" x " y" y " cFF" normColor " s" sz (isBold ? " Bold" : "")
    status := Gdip_TextToGraphics(pGraphics, textVal, opts, "Malgun Gothic", Max(1, maxW), Max(1, maxH))
    if (status != 0)
        status := Gdip_TextToGraphics(pGraphics, textVal, opts, "Arial", Max(1, maxW), Max(1, maxH))
    if (status != 0)
        throw Error("Gdip_TextToGraphics failed with status " status)
}

ShowWin32ColorPicker(ownerHwnd, initialHex) {
    static customColors := Buffer(64, 0)
    ccSize := (A_PtrSize == 8) ? 72 : 36
    cc := Buffer(ccSize, 0)
    NumPut("UInt", ccSize, cc, 0)
    NumPut("Ptr", ownerHwnd, cc, A_PtrSize == 8 ? 8 : 4)
    NumPut("UInt", HexColorToColorRef(initialHex), cc, A_PtrSize == 8 ? 24 : 12)
    NumPut("Ptr", customColors.Ptr, cc, A_PtrSize == 8 ? 32 : 16)
    NumPut("UInt", 0x00000103, cc, A_PtrSize == 8 ? 40 : 20) ; CC_RGBINIT | CC_FULLOPEN | CC_ANYCOLOR
    if !DllCall("Comdlg32\ChooseColorW", "Ptr", cc.Ptr, "Int")
        return ""
    pickedRef := NumGet(cc, A_PtrSize == 8 ? 24 : 12, "UInt")
    return ColorRefToHexColor(pickedRef)
}

LoadAnnotationSettings() {
    global ANNOTATION_SYNC_COLOR, ANNOTATION_COMMON_COLOR, ANNOTATION_BOX_COLOR
    global ANNOTATION_ARROW_COLOR, ANNOTATION_NUMBER_BG_COLOR, ANNOTATION_TEXT_COLOR
    global ANNOTATION_BORDER_WIDTH, ANNOTATION_NUMBER_PIN_RADIUS, ANNOTATION_TEXT_FONT_SIZE, ANNOTATION_TEXT_BOLD
    global ANNOTATION_COLOR_DEFAULT, ANNOTATION_LINE_WIDTH_DEFAULT, ANNOTATION_PIN_RADIUS_DEFAULT, ANNOTATION_TEXT_SIZE_DEFAULT

    if TryReadLocalSetting("AnnotSyncColor", &savedAnnotSync)
        ANNOTATION_SYNC_COLOR := (Trim(String(savedAnnotSync)) != "0")
    else
        ANNOTATION_SYNC_COLOR := true

    if TryReadLocalSetting("AnnotCommonColor", &savedAnnotCommon)
        ANNOTATION_COMMON_COLOR := NormalizeHexColor(savedAnnotCommon, ANNOTATION_COLOR_DEFAULT)
    else
        ANNOTATION_COMMON_COLOR := ANNOTATION_COLOR_DEFAULT

    if TryReadLocalSetting("AnnotBoxColor", &savedAnnotBox)
        ANNOTATION_BOX_COLOR := NormalizeHexColor(savedAnnotBox, ANNOTATION_COLOR_DEFAULT)
    else
        ANNOTATION_BOX_COLOR := ANNOTATION_COLOR_DEFAULT

    if TryReadLocalSetting("AnnotArrowColor", &savedAnnotArrow)
        ANNOTATION_ARROW_COLOR := NormalizeHexColor(savedAnnotArrow, ANNOTATION_COLOR_DEFAULT)
    else
        ANNOTATION_ARROW_COLOR := ANNOTATION_COLOR_DEFAULT

    if TryReadLocalSetting("AnnotNumberBgColor", &savedAnnotNumBg)
        ANNOTATION_NUMBER_BG_COLOR := NormalizeHexColor(savedAnnotNumBg, ANNOTATION_COLOR_DEFAULT)
    else
        ANNOTATION_NUMBER_BG_COLOR := ANNOTATION_COLOR_DEFAULT

    if TryReadLocalSetting("AnnotTextColor", &savedAnnotTextColor)
        ANNOTATION_TEXT_COLOR := NormalizeHexColor(savedAnnotTextColor, ANNOTATION_COLOR_DEFAULT)
    else
        ANNOTATION_TEXT_COLOR := ANNOTATION_COLOR_DEFAULT

    if TryReadLocalSetting("AnnotLineWidth", &savedAnnotLineW)
        ANNOTATION_BORDER_WIDTH := NormalizeAnnotationLineWidth(savedAnnotLineW)
    else
        ANNOTATION_BORDER_WIDTH := ANNOTATION_LINE_WIDTH_DEFAULT

    if TryReadLocalSetting("AnnotNumberPinRadius", &savedAnnotPinR)
        ANNOTATION_NUMBER_PIN_RADIUS := NormalizeAnnotationPinRadius(savedAnnotPinR)
    else
        ANNOTATION_NUMBER_PIN_RADIUS := ANNOTATION_PIN_RADIUS_DEFAULT

    if TryReadLocalSetting("AnnotTextFontSize", &savedAnnotTextSz)
        ANNOTATION_TEXT_FONT_SIZE := NormalizeAnnotationTextSize(savedAnnotTextSz)
    else
        ANNOTATION_TEXT_FONT_SIZE := ANNOTATION_TEXT_SIZE_DEFAULT

    if TryReadLocalSetting("AnnotTextBold", &savedAnnotBold)
        ANNOTATION_TEXT_BOLD := (Trim(String(savedAnnotBold)) != "0")
    else
        ANNOTATION_TEXT_BOLD := true
}

SaveAnnotationSettings(cfg) {
    global CONFIG_DIR, CONFIG_FILE
    global ANNOTATION_SYNC_COLOR, ANNOTATION_COMMON_COLOR, ANNOTATION_BOX_COLOR
    global ANNOTATION_ARROW_COLOR, ANNOTATION_NUMBER_BG_COLOR, ANNOTATION_TEXT_COLOR
    global ANNOTATION_BORDER_WIDTH, ANNOTATION_NUMBER_PIN_RADIUS, ANNOTATION_TEXT_FONT_SIZE, ANNOTATION_TEXT_BOLD
    global ANNOTATION_COLOR_DEFAULT

    syncVal := cfg.syncColor ? true : false
    commonVal := NormalizeHexColor(cfg.commonColor, ANNOTATION_COLOR_DEFAULT)
    boxVal := NormalizeHexColor(cfg.boxColor, ANNOTATION_COLOR_DEFAULT)
    arrowVal := NormalizeHexColor(cfg.arrowColor, ANNOTATION_COLOR_DEFAULT)
    numBgVal := NormalizeHexColor(cfg.numberBgColor, ANNOTATION_COLOR_DEFAULT)
    textColorVal := NormalizeHexColor(cfg.textColor, ANNOTATION_COLOR_DEFAULT)
    lineWVal := NormalizeAnnotationLineWidth(cfg.lineWidth)
    pinRVal := NormalizeAnnotationPinRadius(cfg.pinRadius)
    textSzVal := NormalizeAnnotationTextSize(cfg.textFontSize)
    boldVal := cfg.textBold ? true : false

    changes := [
        { Section: "Annotation", Key: "AnnotSyncColor", Value: syncVal ? "1" : "0" },
        { Section: "Annotation", Key: "AnnotCommonColor", Value: commonVal },
        { Section: "Annotation", Key: "AnnotBoxColor", Value: boxVal },
        { Section: "Annotation", Key: "AnnotArrowColor", Value: arrowVal },
        { Section: "Annotation", Key: "AnnotNumberBgColor", Value: numBgVal },
        { Section: "Annotation", Key: "AnnotTextColor", Value: textColorVal },
        { Section: "Annotation", Key: "AnnotLineWidth", Value: String(lineWVal) },
        { Section: "Annotation", Key: "AnnotNumberPinRadius", Value: String(pinRVal) },
        { Section: "Annotation", Key: "AnnotTextFontSize", Value: String(textSzVal) },
        { Section: "Annotation", Key: "AnnotTextBold", Value: boldVal ? "1" : "0" }
    ]
    try {
        if !DirExist(CONFIG_DIR)
            DirCreate(CONFIG_DIR)
        SettingsWriteIniValues(CONFIG_FILE, changes)
    } catch {
        return false
    }

    ANNOTATION_SYNC_COLOR := syncVal
    ANNOTATION_COMMON_COLOR := commonVal
    ANNOTATION_BOX_COLOR := boxVal
    ANNOTATION_ARROW_COLOR := arrowVal
    ANNOTATION_NUMBER_BG_COLOR := numBgVal
    ANNOTATION_TEXT_COLOR := textColorVal
    ANNOTATION_BORDER_WIDTH := lineWVal
    ANNOTATION_NUMBER_PIN_RADIUS := pinRVal
    ANNOTATION_TEXT_FONT_SIZE := textSzVal
    ANNOTATION_TEXT_BOLD := boldVal
    return true
}

RenderAnnotationStylePreviewBitmap(w, h, styleCfg) {
    pBmp := 0, pG := 0, bBg := 0, pGrid := 0, pBoxPen := 0
    try {
        pBmp := Gdip_CreateBitmap(w, h)
        if !pBmp
            return 0
        pG := Gdip_GraphicsFromImage(pBmp)
        if !pG
            throw Error("Could not create preview graphics")

        bBg := Gdip_BrushCreateSolid(0xFFF4F6FA)
        Gdip_SetCompositingMode(pG, 1)
        Gdip_FillRectangle(pG, bBg, 0, 0, w, h)
        Gdip_SetCompositingMode(pG, 0)

        pGrid := Gdip_CreatePen(0xFFE3E7F0, 1)
        if pGrid {
            gx := 20
            while (gx < w) {
                Gdip_DrawLine(pG, pGrid, gx, 0, gx, h)
                gx += 20
            }
            gy := 20
            while (gy < h) {
                Gdip_DrawLine(pG, pGrid, 0, gy, w, gy)
                gy += 20
            }
        }

        lineW := NormalizeAnnotationLineWidth(styleCfg.lineWidth)
        boxHex := GetEffectiveAnnotationColor("Box", styleCfg)
        arrowHex := GetEffectiveAnnotationColor("Arrow", styleCfg)
        numHex := GetEffectiveAnnotationColor("Number", styleCfg)
        textHex := GetEffectiveAnnotationColor("Text", styleCfg)
        pinR := NormalizeAnnotationPinRadius(styleCfg.pinRadius)
        textSz := NormalizeAnnotationTextSize(styleCfg.textFontSize)

        pBoxPen := Gdip_CreatePen(HexColorToArgb(boxHex), lineW)
        if pBoxPen
            Gdip_DrawRectangle(pG, pBoxPen, 14, 20, 82, h - 40)

        DrawArrowAnnotation(pG, 110, h - 22, 180, 22, arrowHex, lineW)

        centerY := Round(h / 2)
        pin1X := 218
        pin2X := pin1X + Max(36, pinR * 2 + 6)
        DrawNumberPinAnnotation(pG, pin1X, centerY, 1, numHex, pinR)
        DrawNumberPinAnnotation(pG, pin2X, centerY, 12, numHex, pinR)

        sampleText := "Sample 한글"
        textX := pin2X + pinR + 12
        availW := Max(80, w - textX - 8)
        availH := Max(24, h - 12)
        drawTextSz := textSz
        measuredH := drawTextSz * 1.4
        boldOpt := styleCfg.textBold ? " Bold" : ""
        while (drawTextSz > 8) {
            mOpts := "x" textX " y0 cFF" textHex " s" drawTextSz boldOpt " NoWrap"
            mRes := Gdip_TextToGraphics(pG, sampleText, mOpts, "Malgun Gothic", availW, availH, 1)
            if (IsNumber(mRes))
                mRes := Gdip_TextToGraphics(pG, sampleText, mOpts, "Arial", availW, availH, 1)
            if (!IsNumber(mRes)) {
                mParts := StrSplit(String(mRes), "|")
                if (mParts.Length >= 5
                    && Integer(mParts[5]) >= StrLen(sampleText)
                    && Number(mParts[3]) <= availW
                    && Number(mParts[4]) <= availH) {
                    measuredH := Number(mParts[4])
                    break
                }
            }
            drawTextSz -= 2
        }
        textY := Max(4, Round((h - measuredH) / 2))
        DrawTextAnnotation(pG, sampleText, textX, textY, availW, availH, textHex, drawTextSz, styleCfg.textBold)

        outBmp := pBmp
        pBmp := 0
        return outBmp
    } catch {
        return 0
    } finally {
        if pBoxPen
            try Gdip_DeletePen(pBoxPen)
        if pGrid
            try Gdip_DeletePen(pGrid)
        if bBg
            try Gdip_DeleteBrush(bBg)
        if pG
            try Gdip_DeleteGraphics(pG)
        if pBmp
            try Gdip_DisposeImage(pBmp)
    }
}
