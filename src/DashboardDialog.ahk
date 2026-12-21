; Preferences & About dashboard dialog, panel switching, and settings persistence.
; Function-only module (no auto-execute code) included by src/ClipOCR-Pro.ahk.

SwitchDashboardPanel(tabIndex, tabBtns, panels) {
    for idx, btn in tabBtns {
        btn.Opt("cGray +BackgroundTrans")
        btn.Redraw()
        for ctrl in panels[idx]
            ctrl.Visible := false
    }
    if (tabIndex >= 1 && tabIndex <= tabBtns.Length) {
        tabBtns[tabIndex].Opt("cWhite -BackgroundTrans Background3F3F46")
        tabBtns[tabIndex].Redraw()
        for ctrl in panels[tabIndex]
            ctrl.Visible := true
    }
}

ShouldSaveClipToolbarSetting(chkVal, runtimeVal, isDirty) {
    return (!!chkVal != !!runtimeVal) || !!isDirty
}

SyncClipToolbarCheckboxState(chk, &userEdited, runtimeVal) {
    if !userEdited
        chk.Value := runtimeVal ? 1 : 0
    else if (!!chk.Value == !!runtimeVal)
        userEdited := false
}

SaveDashboardSettings(StartupChk, WidthCombo, PresetCombo, BorderColorCombo, BorderWidthCombo, initialBorderColor,
    initialBorderWidth, OutputBorderColorCombo, OutputBorderWidthCombo, initialOutputBorderColor,
    initialOutputBorderWidth, AutoClipboardChk, initialAutoClipboard, ClipToolbarChk, FreezeCaptureChk,
    FontSizeEdit, HotkeyCombo, LangCombo, LV_ImageLangs, SaveFolderEdit, saveFolderChosen, OcrEngineCombo,
    initialOcrEngine, OcrLanguagesEdit, initialOcrLanguages, annotationCfg := "") {
    global IMAGE_TRANSLATE_LANGS, REG_PATH, CLIP_TOOLBAR_ENABLED, CLIP_TOOLBAR_PREF_DIRTY, FREEZE_ON_CAPTURE
    ; Returns the list of settings that could not be saved (empty means everything succeeded).
    problems := []

    ; Suite-backed settings are written locally only when the user changed them here, so an
    ; unrelated Save never pins a managed default (and an explicit Desktop choice is still persisted).
    if saveFolderChosen {
        if !SetSaveFolder(SaveFolderEdit.Value)
            problems.Push("Save folder / 저장 폴더")
    }

    if (AutoClipboardChk.Value != initialAutoClipboard) {
        if !SetAutoClipboard(AutoClipboardChk.Value)
            problems.Push("Auto-copy / 자동 복사")
    }

    if ShouldSaveClipToolbarSetting(ClipToolbarChk.Value, CLIP_TOOLBAR_ENABLED, CLIP_TOOLBAR_PREF_DIRTY) {
        if !SetClipToolbarEnabled(ClipToolbarChk.Value)
            problems.Push("Mini toolbar / 하단 미니 툴바")
    }

    if (!!FreezeCaptureChk.Value != !!FREEZE_ON_CAPTURE) {
        if !SetFreezeOnCapture(FreezeCaptureChk.Value)
            problems.Push("Freeze screen on capture / 캡처 시 화면 정지")
    }

    selectedOcrEngine := GetOcrEngineByLabel(OcrEngineCombo.Text)
    if (selectedOcrEngine != initialOcrEngine) {
        if !SetOcrEngine(selectedOcrEngine)
            problems.Push("OCR engine / OCR 엔진")
    }
    ; Input validity is established by ValidateDashboardInputs before this function runs.
    normalizedOcrLanguages := NormalizeOcrLanguages(OcrLanguagesEdit.Value)
    if (normalizedOcrLanguages != initialOcrLanguages) {
        if !SetOcrLanguages(normalizedOcrLanguages)
            problems.Push("OCR languages / OCR 언어")
    }

    if !(StartupChk.Value ? EnableStartup() : DisableStartup())
        problems.Push("Run at startup / 시작 프로그램")

    if !SetClipWidth(GetClipWidthFromLabel(WidthCombo.Text))
        problems.Push("Clip width / 클립 너비")
    selectedPreset := GetImageSavePresetFromLabel(PresetCombo.Text)
    if !SetSaveImageFormat(selectedPreset.format)
        problems.Push("Image format / 이미지 형식")
    if !SetJpegQuality(selectedPreset.quality)
        problems.Push("Image quality / 이미지 품질")
    UpdateImageSavePresetMenu()
    selectedBorderColor := GetClipBorderColorFromLabel(BorderColorCombo.Text)
    selectedBorderWidth := GetClipBorderWidthFromLabel(BorderWidthCombo.Text)
    borderChanged := false
    if (selectedBorderColor != initialBorderColor) {
        if !SetClipBorderColor(selectedBorderColor, false)
            problems.Push("Clip border color / 캡처 창 테두리 색상")
        else
            borderChanged := true
    }
    if (selectedBorderWidth != initialBorderWidth) {
        if !SetClipBorderWidth(selectedBorderWidth, false)
            problems.Push("Clip border size / 캡처 창 테두리 두께")
        else
            borderChanged := true
    }
    if borderChanged
        UpdateAllClipWinBorders()
    selectedOutputBorderColor := GetClipBorderColorFromLabel(OutputBorderColorCombo.Text)
    selectedOutputBorderWidth := GetOutputImageBorderWidthFromLabel(OutputBorderWidthCombo.Text)
    if (selectedOutputBorderColor != initialOutputBorderColor) {
        if !SetOutputImageBorderColor(selectedOutputBorderColor)
            problems.Push("Copied/saved border color / 복사·저장 테두리 색상")
    }
    if (selectedOutputBorderWidth != initialOutputBorderWidth) {
        if !SetOutputImageBorderWidth(selectedOutputBorderWidth)
            problems.Push("Copied/saved border size / 복사·저장 테두리 두께")
    }
    if IsObject(annotationCfg) {
        if !SaveAnnotationSettings(annotationCfg)
            problems.Push("Edit tool style / 편집 도구 스타일")
    }
    if !SetTextTranslateFontSize(FontSizeEdit.Value)
        problems.Push("Translate font size / 번역 글꼴 크기")
    if !SetTextTranslateHotkey(GetTextTranslateHotkeyByLabel(HotkeyCombo.Text))
        problems.Push("Translation hotkey / 번역 단축키")
    if !SetTextTranslateLang(GetTextTranslateLangCodeByLabel(LangCombo.Text))
        problems.Push("Target language / 번역 언어")

    selectedCodes := []
    row := 0
    Loop {
        row := LV_ImageLangs.GetNext(row, "Checked")
        if not row
            break
        label := LV_ImageLangs.GetText(row)
        selectedCodes.Push(GetTextTranslateLangCodeByLabel(label))
    }

    newImageLangs := ""
    for i, code in selectedCodes
        newImageLangs .= (i == 1 ? "" : ",") code
    newImageLangs := NormalizeLangCodeList(newImageLangs)
    if !SafeRegWriteString(newImageLangs, REG_PATH, "ImageTranslateLangs")
        problems.Push("Image translate languages / 이미지 번역 언어")
    else
        IMAGE_TRANSLATE_LANGS := newImageLangs
    UpdateImageTranslateMenu()

    return problems
}

ShowDashboardDialog(initialTab := 1) {
    global APP_NAME, APP_VERSION, DashboardHwnd, CLIP_WIDTH, WINDOW_BORDER_WIDTH, WINDOW_BORDER_COLOR, OUTPUT_IMAGE_BORDER_COLOR, OUTPUT_IMAGE_BORDER_WIDTH, AUTO_CLIPBOARD, CLIP_TOOLBAR_ENABLED, FREEZE_ON_CAPTURE, DASHBOARD_TOOLBAR_SYNC_FN, SAVE_IMAGE_FORMAT, JPG_QUALITY, TEXT_TRANSLATE_LANG, TEXT_TRANSLATE_HOTKEY, TEXT_TRANSLATE_FONT_SIZE, IMAGE_TRANSLATE_LANGS, OCR_ENGINE, OCR_LANGUAGES
    global ANNOTATION_SYNC_COLOR, ANNOTATION_COMMON_COLOR, ANNOTATION_BOX_COLOR, ANNOTATION_ARROW_COLOR
    global ANNOTATION_NUMBER_BG_COLOR, ANNOTATION_TEXT_COLOR, ANNOTATION_BORDER_WIDTH
    global ANNOTATION_NUMBER_PIN_RADIUS, ANNOTATION_TEXT_FONT_SIZE, ANNOTATION_TEXT_BOLD
    global ANNOTATION_COLOR_DEFAULT, ANNOTATION_LINE_WIDTH_DEFAULT, ANNOTATION_PIN_RADIUS_DEFAULT, ANNOTATION_TEXT_SIZE_DEFAULT
    global ANNOTATION_LINE_WIDTH_MIN, ANNOTATION_LINE_WIDTH_MAX, ANNOTATION_PIN_RADIUS_MIN, ANNOTATION_PIN_RADIUS_MAX
    global ANNOTATION_TEXT_SIZE_MIN, ANNOTATION_TEXT_SIZE_MAX

    if (DashboardHwnd && WinExist("ahk_id " DashboardHwnd)) {
        WinActivate("ahk_id " DashboardHwnd)
        return
    }

    editPreviewToken := 0
    DashGui := Gui("-Caption +AlwaysOnTop +ToolWindow +Border +OwnDialogs -DPIScale", APP_NAME " Settings")
    DashGui.BackColor := "1E1E24"
    DashGui.SetFont("s9", "Segoe UI")

    ; --- Title bar ---
    DashGui.Add("Text", "x0 y0 w780 h45 Background141416", "")
    TitleTxt := DashGui.Add("Text", "x15 y12 w350 h25 +BackgroundTrans cWhite", "⚙️ " APP_NAME " Settings")
    TitleTxt.SetFont("s11 Bold", "Segoe UI")
    CloseBtn := DashGui.Add("Text", "x745 y10 w25 h25 Center +0x200 +BackgroundTrans cGray", "×")
    CloseBtn.SetFont("s16 Bold")

    DestroyDash(*) {
        global DashboardHwnd, DASHBOARD_TOOLBAR_SYNC_FN
        DASHBOARD_TOOLBAR_SYNC_FN := 0
        try DetachGithubUpdateControls(DashGui.Hwnd)
        if editPreviewToken {
            try Gdip_Shutdown(editPreviewToken)
            editPreviewToken := 0
        }
        DashboardHwnd := 0
        DashGui.Destroy()
    }
    CloseBtn.OnEvent("Click", DestroyDash)

    ; --- Left sidebar ---
    DashGui.Add("Text", "x0 y45 w160 h525 Background27272A", "") ; Sidebar background

    ; Tab buttons
    TabGenBtn := DashGui.Add("Text", "x10 y60 w140 h40 +0x200 Center +BackgroundTrans cWhite Background3F3F46", "⚙️ General")
    TabGenBtn.SetFont("s10 Bold", "Segoe UI")

    TabEditBtn := DashGui.Add("Text", "x10 y110 w140 h40 +0x200 Center +BackgroundTrans cGray", "✏️ Edit Tools")
    TabEditBtn.SetFont("s10 Bold", "Segoe UI")

    TabTrnBtn := DashGui.Add("Text", "x10 y160 w140 h40 +0x200 Center +BackgroundTrans cGray", "🌐 Translate && OCR")
    TabTrnBtn.SetFont("s10 Bold", "Segoe UI")

    TabAbtBtn := DashGui.Add("Text", "x10 y210 w140 h40 +0x200 Center +BackgroundTrans cGray", "ℹ️ About")
    TabAbtBtn.SetFont("s10 Bold", "Segoe UI")

    ManualBtn := DashGui.Add("Text", "x10 y520 w140 h32 BackgroundFFDD00 c1E1E24 Center +0x200", "📖 Manual")
    ManualBtn.SetFont("s10 Bold", "Segoe UI")
    ManualBtn.OnEvent("Click", (*) => ShowManualDialog())

    ; --- Right content container ---

    ; 1. General Panel
    GenPanel := []
    lbl1 := DashGui.Add("Text", "x180 y60 w580 h22 +BackgroundTrans cFFFFFF", "Capture && Image Defaults")
    lbl1.SetFont("s10 Bold")
    GenPanel.Push(lbl1)

    GenPanel.Push(DashGui.Add("Text", "x180 y94 w180 h22 +BackgroundTrans cCCCCCC", "Clipboard Image Width"))
    WidthCombo := DashGui.Add("DropDownList", "x380 y90 w210 Choose" GetClipWidthIndex(CLIP_WIDTH), GetClipWidthLabels())
    GenPanel.Push(WidthCombo)

    GenPanel.Push(DashGui.Add("Text", "x180 y130 w190 h22 +BackgroundTrans cCCCCCC", "Image Quality && Size"))
    PresetCombo := DashGui.Add("DropDownList", "x380 y126 w380 Choose" GetImageSavePresetIndex(SAVE_IMAGE_FORMAT,
        JPG_QUALITY), GetImageSavePresetLabels())
    GenPanel.Push(PresetCombo)

    GenPanel.Push(DashGui.Add("Text", "x180 y166 w190 h22 +BackgroundTrans cCCCCCC", "Floating Window Border"))
    initialBorderColor := WINDOW_BORDER_COLOR
    BorderColorCombo := DashGui.Add("DropDownList", "x380 y162 w230 Choose" GetClipBorderColorIndex(WINDOW_BORDER_COLOR),
        GetClipBorderColorLabels())
    GenPanel.Push(BorderColorCombo)
    initialBorderWidth := WINDOW_BORDER_WIDTH
    BorderWidthCombo := DashGui.Add("DropDownList", "x620 y162 w140 Choose" GetClipBorderWidthIndex(WINDOW_BORDER_WIDTH),
        GetClipBorderWidthLabels())
    GenPanel.Push(BorderWidthCombo)

    GenPanel.Push(DashGui.Add("Text", "x180 y202 w190 h22 +BackgroundTrans cCCCCCC", "Copied / Saved Border"))
    initialOutputBorderColor := OUTPUT_IMAGE_BORDER_COLOR
    OutputBorderColorCombo := DashGui.Add("DropDownList", "x380 y198 w230 Choose" GetClipBorderColorIndex(OUTPUT_IMAGE_BORDER_COLOR),
        GetClipBorderColorLabels())
    GenPanel.Push(OutputBorderColorCombo)
    initialOutputBorderWidth := NormalizeOutputImageBorderWidth(OUTPUT_IMAGE_BORDER_WIDTH)
    OutputBorderWidthCombo := DashGui.Add("DropDownList", "x620 y198 w140 Choose" GetOutputImageBorderWidthIndex(initialOutputBorderWidth),
        GetOutputImageBorderWidthLabels())
    GenPanel.Push(OutputBorderWidthCombo)
    SyncOutputBorderColorState(*) {
        OutputBorderColorCombo.Enabled := (GetOutputImageBorderWidthFromLabel(OutputBorderWidthCombo.Text) > 0)
    }
    OutputBorderWidthCombo.OnEvent("Change", SyncOutputBorderColorState)
    SyncOutputBorderColorState()

    initialAutoClipboard := AUTO_CLIPBOARD
    AutoClipboardChk := DashGui.Add("CheckBox", "x180 y234 w310 h26 Background1E1E24 cCCCCCC" (AUTO_CLIPBOARD ? " Checked" : ""),
        " Auto-copy new captures to clipboard")
    GenPanel.Push(AutoClipboardChk)

    FreezeCaptureChk := DashGui.Add("CheckBox", "x500 y234 w260 h26 Background1E1E24 cCCCCCC" (FREEZE_ON_CAPTURE ? " Checked" : ""),
        " Freeze screen on capture")
    GenPanel.Push(FreezeCaptureChk)

    clipToolbarUserEdited := false
    ClipToolbarChk := DashGui.Add("CheckBox", "x180 y262 w580 h26 Background1E1E24 cCCCCCC" (CLIP_TOOLBAR_ENABLED ? " Checked" : ""),
        " Show bottom mini toolbar on active clip (T)")
    ClipToolbarChk.OnEvent("Click", (*) => (clipToolbarUserEdited := (!!ClipToolbarChk.Value != !!CLIP_TOOLBAR_ENABLED)))
    SyncDashboardClipToolbar(*) {
        SyncClipToolbarCheckboxState(ClipToolbarChk, &clipToolbarUserEdited, CLIP_TOOLBAR_ENABLED)
    }
    DASHBOARD_TOOLBAR_SYNC_FN := SyncDashboardClipToolbar
    GenPanel.Push(ClipToolbarChk)

    ; Save location (Ctrl+S destination)
    GenPanel.Push(DashGui.Add("Text", "x180 y296 w580 h1 Background3F3F46", ""))
    lblSave := DashGui.Add("Text", "x180 y308 w580 h22 +BackgroundTrans cFFFFFF", "Save to File (Ctrl+S)")
    lblSave.SetFont("s10 Bold")
    GenPanel.Push(lblSave)
    GenPanel.Push(DashGui.Add("Text", "x180 y340 w110 h22 +BackgroundTrans cCCCCCC", "Save Folder"))
    initialSaveFolder := GetSaveFolder()
    saveFolderChosen := false
    SaveFolderEdit := DashGui.Add("Edit", "x295 y336 w305 h28 ReadOnly", initialSaveFolder)
    GenPanel.Push(SaveFolderEdit)
    BrowseSaveBtn := DashGui.Add("Button", "x610 y335 w150 h28", "📁 Browse…")
    GenPanel.Push(BrowseSaveBtn)

    BrowseSaveFolder(*) {
        DashGui.Opt("+OwnDialogs")
        selected := DirSelect("*" GetSaveFolder(), 3, "Choose a folder to save captured images")
        if (selected != "") {
            SaveFolderEdit.Value := selected
            saveFolderChosen := true
        }
    }
    BrowseSaveBtn.OnEvent("Click", BrowseSaveFolder)

    GenPanel.Push(DashGui.Add("Text", "x180 y376 w580 h1 Background3F3F46", ""))

    lbl2 := DashGui.Add("Text", "x180 y388 w580 h22 +BackgroundTrans cFFFFFF", "System Settings")
    lbl2.SetFont("s10 Bold")
    GenPanel.Push(lbl2)
    GenPanel.Push(DashGui.Add("Text", "x180 y418 w580 h62 Background2A2D3C", ""))
    isStartup := IsStartupEnabled()
    StartupChk := DashGui.Add("CheckBox", "x195 y426 w550 h26 Background2A2D3C cWhite" (isStartup ? " Checked" : ""), "  Run app when Windows starts")
    StartupChk.SetFont("s10 Bold", "Segoe UI")
    GenPanel.Push(StartupChk)
    GenPanel.Push(DashGui.Add("Text", "x198 y454 w540 h20 Background2A2D3C cA0A0A0", "Creates a Startup folder shortcut after Save and Close."))

    ; 2. Edit Tools Panel (Annotation colors, sizes, and live preview)
    EditPanel := []
    editState := {
        syncColor: ANNOTATION_SYNC_COLOR,
        commonColor: ANNOTATION_COMMON_COLOR,
        boxColor: ANNOTATION_BOX_COLOR,
        arrowColor: ANNOTATION_ARROW_COLOR,
        numberBgColor: ANNOTATION_NUMBER_BG_COLOR,
        textColor: ANNOTATION_TEXT_COLOR,
        lineWidth: ANNOTATION_BORDER_WIDTH,
        pinRadius: ANNOTATION_NUMBER_PIN_RADIUS,
        textFontSize: ANNOTATION_TEXT_FONT_SIZE,
        textBold: ANNOTATION_TEXT_BOLD
    }

    lblEditColors := DashGui.Add("Text", "x180 y60 w580 h22 +BackgroundTrans cFFFFFF", "Annotation Colors")
    lblEditColors.SetFont("s10 Bold")
    EditPanel.Push(lblEditColors)

    AnnotSyncColorChk := DashGui.Add("CheckBox", "x180 y88 w265 h24 Background1E1E24 cWhite" (editState.syncColor ? " Checked" : ""),
        " Use same color for all tools")
    EditPanel.Push(AnnotSyncColorChk)

    colorRows := Map()
    BuildEditColorRow(key, labelText, yPos, isCommon := false) {
        if !isCommon
            EditPanel.Push(DashGui.Add("Text", "x180 y" (yPos + 3) " w265 h22 +BackgroundTrans cCCCCCC", labelText))
        curHex := editState.%key%
        swatch := DashGui.Add("Text", "x452 y" (yPos + 2) " w22 h20 +Border Background" curHex, "")
        ddl := DashGui.Add("DropDownList", "x480 y" yPos " w175 Choose" GetAnnotationColorIndex(curHex),
            GetAnnotationColorPresetLabels(curHex))
        pickBtn := DashGui.Add("Button", "x662 y" (yPos - 1) " w98 h25", "🎨 Pick…")
        EditPanel.Push(swatch)
        EditPanel.Push(ddl)
        EditPanel.Push(pickBtn)
        rowObj := { key: key, swatch: swatch, ddl: ddl, pickBtn: pickBtn, isCommon: isCommon }
        colorRows[key] := rowObj
        return rowObj
    }

    BuildEditColorRow("commonColor", "", 87, true)
    BuildEditColorRow("boxColor", "▢ Box Outline (Shift+Drag)", 120)
    BuildEditColorRow("arrowColor", "➡️ Arrow (Shift+Alt+Drag)", 150)
    BuildEditColorRow("numberBgColor", "🔢 Number Pin Bg (Ctrl+Alt+Click)", 180)
    BuildEditColorRow("textColor", "✍️ Text Markup (Shift+Ctrl+Click)", 210)

    EditPanel.Push(DashGui.Add("Text", "x180 y244 w580 h1 Background3F3F46", ""))
    lblEditSizes := DashGui.Add("Text", "x180 y254 w580 h22 +BackgroundTrans cFFFFFF", "Sizes && Thickness")
    lblEditSizes.SetFont("s10 Bold")
    EditPanel.Push(lblEditSizes)

    EditPanel.Push(DashGui.Add("Text", "x180 y285 w112 h22 +BackgroundTrans cCCCCCC", "Line Width (px)"))
    AnnotLineWidthEdit := DashGui.Add("Edit", "x295 y281 w58 h24 Number", editState.lineWidth)
    EditPanel.Push(AnnotLineWidthEdit)
    EditPanel.Push(DashGui.Add("Text", "x360 y285 w90 h22 +BackgroundTrans cA0A0A0", "(1–10 Box/Arrow)"))

    EditPanel.Push(DashGui.Add("Text", "x465 y285 w102 h22 +BackgroundTrans cCCCCCC", "Pin Radius (px)"))
    AnnotPinRadiusEdit := DashGui.Add("Edit", "x570 y281 w58 h24 Number", editState.pinRadius)
    EditPanel.Push(AnnotPinRadiusEdit)
    EditPanel.Push(DashGui.Add("Text", "x635 y285 w90 h22 +BackgroundTrans cA0A0A0", "(10–30)"))

    EditPanel.Push(DashGui.Add("Text", "x180 y319 w112 h22 +BackgroundTrans cCCCCCC", "Text Size (px)"))
    AnnotTextSizeEdit := DashGui.Add("Edit", "x295 y315 w58 h24 Number", editState.textFontSize)
    EditPanel.Push(AnnotTextSizeEdit)
    EditPanel.Push(DashGui.Add("Text", "x360 y319 w90 h22 +BackgroundTrans cA0A0A0", "(8–48)"))

    AnnotTextBoldChk := DashGui.Add("CheckBox", "x465 y316 w280 h24 Background1E1E24 cCCCCCC" (editState.textBold ? " Checked" : ""),
        " Bold text (Malgun Gothic)")
    EditPanel.Push(AnnotTextBoldChk)

    EditPanel.Push(DashGui.Add("Text", "x180 y350 w580 h1 Background3F3F46", ""))
    lblEditPrev := DashGui.Add("Text", "x180 y360 w260 h22 +BackgroundTrans cFFFFFF", "Live Preview")
    lblEditPrev.SetFont("s10 Bold")
    EditPanel.Push(lblEditPrev)

    AnnotResetBtn := DashGui.Add("Button", "x630 y356 w130 h26", "↺ Reset Defaults")
    EditPanel.Push(AnnotResetBtn)

    EditPreviewPic := DashGui.Add("Picture", "x180 y390 w580 h104 +Border BackgroundF4F6FA", "")
    EditPanel.Push(EditPreviewPic)

    SetEditRowColorUI(rowObj, hexVal) {
        norm := NormalizeHexColor(hexVal, ANNOTATION_COLOR_DEFAULT)
        rowObj.ddl.Delete()
        rowObj.ddl.Add(GetAnnotationColorPresetLabels(norm))
        rowObj.ddl.Choose(GetAnnotationColorIndex(norm))
        rowObj.swatch.Opt("Background" norm)
        rowObj.swatch.Redraw()
    }

    RefreshEditPreview(*) {
        previewCfg := {
            syncColor: editState.syncColor,
            commonColor: editState.commonColor,
            boxColor: editState.boxColor,
            arrowColor: editState.arrowColor,
            numberBgColor: editState.numberBgColor,
            textColor: editState.textColor,
            lineWidth: NormalizeAnnotationLineWidth(AnnotLineWidthEdit.Value),
            pinRadius: NormalizeAnnotationPinRadius(AnnotPinRadiusEdit.Value),
            textFontSize: NormalizeAnnotationTextSize(AnnotTextSizeEdit.Value),
            textBold: AnnotTextBoldChk.Value ? true : false
        }
        if !editPreviewToken {
            try editPreviewToken := Gdip_Startup()
            catch
                return
        }
        if !editPreviewToken
            return
        pPrevBmp := RenderAnnotationStylePreviewBitmap(580, 104, previewCfg)
        if !pPrevBmp
            return
        hPrevBmp := 0
        try {
            hPrevBmp := Gdip_CreateHBITMAPFromBitmap(pPrevBmp)
            if hPrevBmp
                EditPreviewPic.Value := "HBITMAP:*" hPrevBmp
        } finally {
            if hPrevBmp
                try DllCall("Gdi32\DeleteObject", "Ptr", hPrevBmp)
            try Gdip_DisposeImage(pPrevBmp)
        }
    }

    UpdateEditColorControlsState(*) {
        syncOn := AnnotSyncColorChk.Value ? true : false
        editState.syncColor := syncOn
        commonRow := colorRows["commonColor"]
        commonRow.ddl.Enabled := syncOn
        commonRow.pickBtn.Enabled := syncOn
        commonRow.swatch.Opt("Background" editState.commonColor)
        commonRow.swatch.Redraw()

        for _, toolKey in ["boxColor", "arrowColor", "numberBgColor", "textColor"] {
            rObj := colorRows[toolKey]
            rObj.ddl.Enabled := !syncOn
            rObj.pickBtn.Enabled := !syncOn
            shownHex := syncOn ? editState.commonColor : editState.%toolKey%
            rObj.swatch.Opt("Background" shownHex)
            rObj.swatch.Redraw()
        }
        RefreshEditPreview()
    }

    BindEditColorEvents(rowObj) {
        OnDdlChange(*) {
            picked := GetAnnotationColorFromLabel(rowObj.ddl.Text, editState.%rowObj.key%)
            editState.%rowObj.key% := picked
            rowObj.swatch.Opt("Background" picked)
            rowObj.swatch.Redraw()
            UpdateEditColorControlsState()
        }
        OnPickColor(*) {
            if (!rowObj.isCommon && editState.syncColor)
                return
            if (rowObj.isCommon && !editState.syncColor)
                return
            picked := ShowWin32ColorPicker(DashGui.Hwnd, editState.%rowObj.key%)
            if (picked == "")
                return
            editState.%rowObj.key% := picked
            SetEditRowColorUI(rowObj, picked)
            UpdateEditColorControlsState()
        }
        rowObj.ddl.OnEvent("Change", OnDdlChange)
        rowObj.pickBtn.OnEvent("Click", OnPickColor)
        rowObj.swatch.OnEvent("Click", OnPickColor)
    }

    for _, rowObj in colorRows
        BindEditColorEvents(rowObj)

    AnnotSyncColorChk.OnEvent("Click", UpdateEditColorControlsState)
    AnnotLineWidthEdit.OnEvent("Change", RefreshEditPreview)
    AnnotPinRadiusEdit.OnEvent("Change", RefreshEditPreview)
    AnnotTextSizeEdit.OnEvent("Change", RefreshEditPreview)
    AnnotTextBoldChk.OnEvent("Click", RefreshEditPreview)

    ResetEditDefaults(*) {
        editState.syncColor := true
        editState.commonColor := ANNOTATION_COLOR_DEFAULT
        editState.boxColor := ANNOTATION_COLOR_DEFAULT
        editState.arrowColor := ANNOTATION_COLOR_DEFAULT
        editState.numberBgColor := ANNOTATION_COLOR_DEFAULT
        editState.textColor := ANNOTATION_COLOR_DEFAULT
        editState.lineWidth := ANNOTATION_LINE_WIDTH_DEFAULT
        editState.pinRadius := ANNOTATION_PIN_RADIUS_DEFAULT
        editState.textFontSize := ANNOTATION_TEXT_SIZE_DEFAULT
        editState.textBold := true

        AnnotSyncColorChk.Value := 1
        for _, rowObj in colorRows
            SetEditRowColorUI(rowObj, ANNOTATION_COLOR_DEFAULT)
        AnnotLineWidthEdit.Value := ANNOTATION_LINE_WIDTH_DEFAULT
        AnnotPinRadiusEdit.Value := ANNOTATION_PIN_RADIUS_DEFAULT
        AnnotTextSizeEdit.Value := ANNOTATION_TEXT_SIZE_DEFAULT
        AnnotTextBoldChk.Value := 1
        UpdateEditColorControlsState()
    }
    AnnotResetBtn.OnEvent("Click", ResetEditDefaults)
    UpdateEditColorControlsState()

    ; 3. Translation Panel
    TrnPanel := []
    lbl3 := DashGui.Add("Text", "x180 y60 w580 h22 +BackgroundTrans cFFFFFF", "Text Translation Default")
    lbl3.SetFont("s10 Bold")
    TrnPanel.Push(lbl3)

    TrnPanel.Push(DashGui.Add("Text", "x180 y90 w180 h22 +BackgroundTrans cCCCCCC", "Translation Hotkey"))
    HotkeyCombo := DashGui.Add("DropDownList", "x360 y86 w390 Choose" GetTextTranslateHotkeyIndex(TEXT_TRANSLATE_HOTKEY), GetTextTranslateHotkeyLabels())
    TrnPanel.Push(HotkeyCombo)

    TrnPanel.Push(DashGui.Add("Text", "x180 y126 w180 h22 +BackgroundTrans cCCCCCC", "Target Language"))
    LangCombo := DashGui.Add("DropDownList", "x360 y122 w235 Choose" GetTextTranslateLangIndex(TEXT_TRANSLATE_LANG), GetTextTranslateLangLabels())
    TrnPanel.Push(LangCombo)
    TrnPanel.Push(DashGui.Add("Text", "x608 y126 w65 h22 +BackgroundTrans cCCCCCC", "Font Size"))
    FontSizeEdit := DashGui.Add("Edit", "x675 y122 w75 h24 Number", TEXT_TRANSLATE_FONT_SIZE)
    TrnPanel.Push(FontSizeEdit)

    TrnPanel.Push(DashGui.Add("Text", "x180 y162 w580 h1 Background3F3F46", ""))

    lbl4 := DashGui.Add("Text", "x180 y176 w580 h22 +BackgroundTrans cFFFFFF", "Image Translate Menu Languages (Multi-select)")
    lbl4.SetFont("s10 Bold")
    TrnPanel.Push(lbl4)
    LV_ImageLangs := DashGui.Add("ListView", "x180 y206 w470 h195 +Checked -Hdr Background2D2D35 cE0E0E0", ["Language"])
    LV_ImageLangs.SetFont("s9", "Segoe UI")
    TrnPanel.Push(LV_ImageLangs)

    UpBtn := DashGui.Add("Button", "x660 y206 w100 h30", "▲ Up")
    DownBtn := DashGui.Add("Button", "x660 y246 w100 h30", "▼ Down")
    TrnPanel.Push(UpBtn)
    TrnPanel.Push(DownBtn)

    langArray := StrSplit(IMAGE_TRANSLATE_LANGS, ",")
    options := GetTextTranslateLangOptions()

    ; 1. Add saved languages first, preserving checked order.
    for _, code in langArray {
        code := Trim(code)
        if (code == "")
            continue
        for idx, opt in options {
            if (opt.code == code) {
                LV_ImageLangs.Add("Check", opt.label)
                options.RemoveAt(idx)
                break
            }
        }
    }

    ; 2. Append remaining languages unchecked.
    for _, opt in options {
        LV_ImageLangs.Add("", opt.label)
    }

    ; --- List item up/down movement helpers ---
    IsRowChecked(r) {
        curr := 0
        Loop {
            curr := LV_ImageLangs.GetNext(curr, "Checked")
            if (!curr)
                return false
            if (curr == r)
                return true
        }
        return false
    }

    MoveItemUp(*) {
        row := LV_ImageLangs.GetNext(0, "Focused")
        if (row > 1) {
            txt1 := LV_ImageLangs.GetText(row)
            chk1 := IsRowChecked(row)

            txt2 := LV_ImageLangs.GetText(row - 1)
            chk2 := IsRowChecked(row - 1)

            LV_ImageLangs.Modify(row, (chk2 ? "Check" : "-Check") " -Select", txt2)
            LV_ImageLangs.Modify(row - 1, (chk1 ? "Check" : "-Check") " Select Focus", txt1)
        }
    }

    MoveItemDown(*) {
        row := LV_ImageLangs.GetNext(0, "Focused")
        if (row > 0 && row < LV_ImageLangs.GetCount()) {
            txt1 := LV_ImageLangs.GetText(row)
            chk1 := IsRowChecked(row)

            txt2 := LV_ImageLangs.GetText(row + 1)
            chk2 := IsRowChecked(row + 1)

            LV_ImageLangs.Modify(row, (chk2 ? "Check" : "-Check") " -Select", txt2)
            LV_ImageLangs.Modify(row + 1, (chk1 ? "Check" : "-Check") " Select Focus", txt1)
        }
    }

    UpBtn.OnEvent("Click", MoveItemUp)
    DownBtn.OnEvent("Click", MoveItemDown)

    TrnPanel.Push(DashGui.Add("Text", "x180 y416 w580 h1 Background3F3F46", ""))
    ocrTitle := DashGui.Add("Text", "x180 y426 w580 h22 +BackgroundTrans cFFFFFF", "Local OCR (no external upload)")
    ocrTitle.SetFont("s10 Bold")
    TrnPanel.Push(ocrTitle)
    TrnPanel.Push(DashGui.Add("Text", "x180 y456 w90 h22 +BackgroundTrans cCCCCCC", "Engine"))
    initialOcrEngine := OCR_ENGINE
    OcrEngineCombo := DashGui.Add("DropDownList", "x270 y452 w260 Choose" GetOcrEngineIndex(OCR_ENGINE), GetOcrEngineLabels())
    TrnPanel.Push(OcrEngineCombo)
    TrnPanel.Push(DashGui.Add("Text", "x540 y456 w75 h22 +BackgroundTrans cCCCCCC", "Languages"))
    initialOcrLanguages := OCR_LANGUAGES
    OcrLanguagesEdit := DashGui.Add("Edit", "x615 y452 w145 h24", OCR_LANGUAGES)
    TrnPanel.Push(OcrLanguagesEdit)

    ; 3. About Panel
    AbtPanel := []
    lbl5 := DashGui.Add("Text", "x180 y60 w430 h25 +BackgroundTrans cWhite", APP_NAME)
    lbl5.SetFont("s10 Bold")
    AbtPanel.Push(lbl5)

    AbtPanel.Push(DashGui.Add("Text", "x180 y90 w580 h20 +BackgroundTrans cGray", "Version " APP_VERSION " • Capture, Local OCR, Annotation & Translation"))

    AbtPanel.Push(DashGui.Add("Text", "x180 y120 w580 h140 Background27272A", ""))
    UpdateStatusText := DashGui.Add("Text", "x195 y131 w300 h22 +BackgroundTrans cFFFFFF", "Update status: Not checked")
    UpdateStatusText.SetFont("s10 Bold", "Segoe UI")
    UpdateDetailText := DashGui.Add("Text", "x195 y156 w300 h20 +BackgroundTrans cA0A0A0", "Current version: v" APP_VERSION)
    CheckUpdateBtn := DashGui.Add("Button", "x505 y135 w105 h32", "Check Again")
    ViewUpdateBtn := DashGui.Add("Button", "x610 y135 w135 h32 Disabled", "Download && Update")
    AbtPanel.Push(DashGui.Add("Text", "x195 y181 w550 h1 Background3F3F46", ""))
    UpdateNotesText := DashGui.Add("Text", "x195 y188 w550 h64 +BackgroundTrans cCCCCCC", "Click 'Check Again' to check GitHub for updates and release highlights.")
    AbtPanel.Push(UpdateStatusText)
    AbtPanel.Push(UpdateDetailText)
    AbtPanel.Push(UpdateNotesText)
    AbtPanel.Push(CheckUpdateBtn)
    AbtPanel.Push(ViewUpdateBtn)

    AbtPanel.Push(DashGui.Add("Text", "x180 y270 w580 h1 Background3F3F46", ""))

    AbtPanel.Push(DashGui.Add("Text", "x180 y280 w580 h82 Background27272A", ""))

    lbl6 := DashGui.Add("Text", "x195 y288 w550 h20 +BackgroundTrans cWhite", "👤 Developer Info")
    lbl6.SetFont("s10 Bold")
    AbtPanel.Push(lbl6)
    AbtPanel.Push(DashGui.Add("Text", "x195 y313 w430 h20 +BackgroundTrans cCCCCCC", "Kwang Beom Park (Bob)"))
    AbtPanel.Push(DashGui.Add("Text", "x195 y336 w430 h20 +BackgroundTrans cA0A0A0", "A finance professional passionate about office automation and daily productivity."))

    githubLoaded := false
    if FileExist(githubIconPath) {
        try {
            GithubPic := DashGui.Add("Picture", "x680 y296 w48 h48 +BackgroundTrans", githubIconPath)
            GithubPic.OnEvent("Click", (*) => Run("https://github.com/KwangBeomPark"))
            AbtPanel.Push(GithubPic)
            githubLoaded := true
        }
    }

    if !githubLoaded {
        GithubLink := DashGui.Add("Link", "x665 y313 w80 h30 Center Background27272A", '<a href="https://github.com/KwangBeomPark" id="github">GitHub</a>')
        AbtPanel.Push(GithubLink)
    }

    AbtPanel.Push(DashGui.Add("Text", "x180 y374 w580 h104 Background2D2D35", ""))
    AbtPanel.Push(DashGui.Add("Text", "x195 y384 w550 h20 +BackgroundTrans cFFDD00", "☕ Support This Project"))
    AbtPanel.Push(DashGui.Add("Text", "x195 y408 w550 h28 +BackgroundTrans cE0E0E0", "If this tool helps reduce repetitive work, your support will encourage me to continue building more tools."))

    BmcLink := DashGui.Add("Link", "x195 y440 w550 h28 Center Background2D2D35 cYellow", '<a href="https://www.buymeacoffee.com/KBPark_Bob">☕ Click here to Support</a>')
    AbtPanel.Push(BmcLink)

    AttachGithubUpdateControls(UpdateStatusText, UpdateDetailText, ViewUpdateBtn, DashGui.Hwnd, UpdateNotesText)
    CheckUpdateBtn.OnEvent("Click", (*) => StartGithubUpdateCheck(true))
    ViewUpdateBtn.OnEvent("Click", DownloadAndInstallGithubUpdate)

    tabBtns := [TabGenBtn, TabEditBtn, TabTrnBtn, TabAbtBtn]
    panels := [GenPanel, EditPanel, TrnPanel, AbtPanel]

    ShowAboutPanel(*) {
        SwitchDashboardPanel(4, tabBtns, panels)
        StartGithubUpdateCheck()
    }

    TabGenBtn.OnEvent("Click", (*) => SwitchDashboardPanel(1, tabBtns, panels))
    TabEditBtn.OnEvent("Click", (*) => (SwitchDashboardPanel(2, tabBtns, panels), RefreshEditPreview()))
    TabTrnBtn.OnEvent("Click", (*) => SwitchDashboardPanel(3, tabBtns, panels))
    TabAbtBtn.OnEvent("Click", ShowAboutPanel)

    ; --- Shared bottom buttons ---
    DashGui.Add("Text", "x160 y510 w620 h1 Background3F3F46", "") ; Top border divider
    SaveBtn := DashGui.Add("Button", "x550 y525 w100 h32", "Save && Close")
    CancelBtn := DashGui.Add("Button", "x660 y525 w100 h32", "Cancel")

    ; Free-text fields are validated before anything is persisted, so a rejected field never closes
    ; the dialog with the other settings half-applied. Returns the first offending field or "".
    ValidateDashboardInputs() {
        if !IsValidAnnotationLineWidth(AnnotLineWidthEdit.Value)
            return { control: AnnotLineWidthEdit, panel: 2,
                message: Format("⚠️ Line width must be between {1} and {2} px.`r`n⚠️ 선 굵기는 {1}–{2} px 사이여야 합니다.",
                    ANNOTATION_LINE_WIDTH_MIN, ANNOTATION_LINE_WIDTH_MAX) }
        if !IsValidAnnotationPinRadius(AnnotPinRadiusEdit.Value)
            return { control: AnnotPinRadiusEdit, panel: 2,
                message: Format("⚠️ Number pin radius must be between {1} and {2} px.`r`n⚠️ 번호 핀 반지름은 {1}–{2} px 사이여야 합니다.",
                    ANNOTATION_PIN_RADIUS_MIN, ANNOTATION_PIN_RADIUS_MAX) }
        if !IsValidAnnotationTextSize(AnnotTextSizeEdit.Value)
            return { control: AnnotTextSizeEdit, panel: 2,
                message: Format("⚠️ Annotation text size must be between {1} and {2} px.`r`n⚠️ 텍스트 글꼴 크기는 {1}–{2} px 사이여야 합니다.",
                    ANNOTATION_TEXT_SIZE_MIN, ANNOTATION_TEXT_SIZE_MAX) }
        if (NormalizeOcrLanguages(OcrLanguagesEdit.Value) == "")
            return { control: OcrLanguagesEdit, panel: 3,
                message: "⚠️ OCR languages: use BCP 47 tags such as ko-KR,en-US`r`n⚠️ OCR 언어는 ko-KR,en-US 같은 BCP 47 태그로 입력하세요." }
        if !IsValidTextTranslateFontSize(FontSizeEdit.Value)
            return { control: FontSizeEdit, panel: 3,
                message: Format("⚠️ Translate font size must be between {1} and {2}.`r`n⚠️ 번역 글꼴 크기는 {1}–{2} 사이여야 합니다.",
                    TEXT_TRANSLATE_FONT_SIZE_MIN, TEXT_TRANSLATE_FONT_SIZE_MAX) }
        return ""
    }

    SaveAllSettings(*) {
        invalid := ValidateDashboardInputs()
        if IsObject(invalid) {
            SwitchDashboardPanel(invalid.panel, tabBtns, panels)
            try invalid.control.Focus()
            ShowTimedTooltip(invalid.message, 4000)
            return
        }
        editCfgToSave := {
            syncColor: AnnotSyncColorChk.Value ? true : false,
            commonColor: editState.commonColor,
            boxColor: editState.boxColor,
            arrowColor: editState.arrowColor,
            numberBgColor: editState.numberBgColor,
            textColor: editState.textColor,
            lineWidth: Integer(Trim(AnnotLineWidthEdit.Value)),
            pinRadius: Integer(Trim(AnnotPinRadiusEdit.Value)),
            textFontSize: Integer(Trim(AnnotTextSizeEdit.Value)),
            textBold: AnnotTextBoldChk.Value ? true : false
        }
        problems := SaveDashboardSettings(StartupChk, WidthCombo, PresetCombo, BorderColorCombo, BorderWidthCombo,
            initialBorderColor, initialBorderWidth, OutputBorderColorCombo, OutputBorderWidthCombo,
            initialOutputBorderColor, initialOutputBorderWidth, AutoClipboardChk, initialAutoClipboard, ClipToolbarChk,
            FreezeCaptureChk, FontSizeEdit, HotkeyCombo, LangCombo, LV_ImageLangs, SaveFolderEdit, saveFolderChosen,
            OcrEngineCombo, initialOcrEngine, OcrLanguagesEdit, initialOcrLanguages, editCfgToSave)
        if (problems.Length == 0) {
            ShowTimedTooltip("✅ All settings saved.", 1500)
            DestroyDash()
        } else {
            ; Sync initial baselines with any settings that succeeded before keeping the dialog open for retry.
            initialAutoClipboard := AUTO_CLIPBOARD
            if (!!ClipToolbarChk.Value == !!CLIP_TOOLBAR_ENABLED)
                clipToolbarUserEdited := false
            initialBorderColor := WINDOW_BORDER_COLOR
            initialBorderWidth := WINDOW_BORDER_WIDTH
            initialOutputBorderColor := OUTPUT_IMAGE_BORDER_COLOR
            initialOutputBorderWidth := OUTPUT_IMAGE_BORDER_WIDTH
            initialOcrEngine := OCR_ENGINE
            initialOcrLanguages := OCR_LANGUAGES
            saveFolderFailed := false
            detail := ""
            for _, problem in problems {
                detail .= "`r`n• " problem
                if InStr(problem, "Save folder")
                    saveFolderFailed := true
            }
            if (saveFolderChosen && !saveFolderFailed)
                saveFolderChosen := false
            ShowTimedTooltip("⚠️ Some settings could not be saved / 일부 설정을 저장하지 못했습니다:" detail, 5000)
        }
    }

    SaveBtn.OnEvent("Click", SaveAllSettings)
    CancelBtn.OnEvent("Click", DestroyDash)

    DashGui.OnEvent("Close", DestroyDash)
    DashGui.OnEvent("Escape", DestroyDash)

    ; Initial tab setup
    startTab := (initialTab >= 1 && initialTab <= 4) ? initialTab : 1
    SwitchDashboardPanel(startTab, tabBtns, panels)
    if (startTab == 4)
        StartGithubUpdateCheck()

    settingsPos := GetCenteredPositionOnMouseMonitor(780, 570)
    DashGui.Show("x" settingsPos.x " y" settingsPos.y " w780 h570")
    DashboardHwnd := DashGui.Hwnd
}
