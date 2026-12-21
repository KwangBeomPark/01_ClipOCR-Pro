; Headless regression checks used by local builds and CI.

RunInternalHealthCheck() {
    errors := []
    try {
        RunHealthCheckSuite(errors)
    } catch as e {
        errors.Push("unhandled error: " DescribeThrown(e))
    }
    WriteHealthCheckLog(errors)
    return errors.Length == 0 ? 0 : 1
}

; Every check runs in isolation so one exception is recorded as a failure instead of aborting
; the rest of the suite.
RunHealthCheckSuite(errors) {
    Check(probe, message) {
        try {
            if !probe()
                errors.Push(message)
        } catch as e {
            errors.Push(message ": " ShortErrorMessage(e.Message))
        }
    }

    Check(() => CompareSemanticVersions("1.10.0", "1.9.9") == 1, "semantic version comparison")
    Check(() => ExtractSemanticVersion("Release v2.3.4") == "2.3.4", "semantic version extraction")
    Check(() => NormalizeJpegQuality(80) == 80 && NormalizeJpegQuality(85) == 90, "JPG quality normalization")
    Check(() => NormalizeClipBorderColor("#e53935") == "E53935"
        && NormalizeClipBorderColor("invalid") == "000000"
        && NormalizeClipBorderWidth(3) == 3 && NormalizeClipBorderWidth(9) == 1
        && NormalizeOutputImageBorder(1) && NormalizeOutputImageBorder("true")
        && !NormalizeOutputImageBorder(0) && !NormalizeOutputImageBorder("0")
        && !NormalizeOutputImageBorder("invalid")
        && NormalizeOutputImageBorderWidth(0) == 0 && NormalizeOutputImageBorderWidth(5) == 5
        && NormalizeOutputImageBorderWidth(9) == 1 && NormalizeOutputImageBorderWidth("bad") == 1
        && GetOutputImageBorderWidthIndex(0) == 1 && GetOutputImageBorderWidthIndex(1) == 2
        && GetOutputImageBorderWidthFromLabel("None (0 px)") == 0
        && GetOutputImageBorderWidthFromLabel("3 px") == 3
        && ResolveOutputImageBorderWidth(true, "0", true, "1") == 0
        && ResolveOutputImageBorderWidth(true, "3", true, "0") == 3
        && ResolveOutputImageBorderWidth(false, "", true, "0") == 0
        && ResolveOutputImageBorderWidth(false, "", true, "1") == 1
        && ResolveOutputImageBorderWidth(false, "", false, "") == 1
        && CheckOutputBorderSummaryLocalization(),
        "clip border color, width, and output border normalization")
    Check(() => NormalizeSaveImageFormat("JPG") == "jpg" && NormalizeSaveImageFormat("gif") == "png",
        "save image format normalization")
    Check(() => GetImageSavePresetOptions().Length == 4 && GetImageSavePresetIndex("png", 90) == 1
        && GetImageSavePresetIndex("jpg", 80) == 3, "image save presets")
    Check(() => NormalizeSuiteBoolean("True", false) && !NormalizeSuiteBoolean("0", true)
        && NormalizeSuiteBoolean("invalid", true), "Suite boolean normalization")
    Check(() => !ResolveBooleanSetting(true, "0", true, "True", true)
        && !ResolveBooleanSetting(false, "", true, "False", true)
        && ResolveBooleanSetting(false, "", false, "", true), "local and Suite boolean precedence")
    Check(() => IsCaptureHotkeySupported("Win+Drag") && IsCaptureHotkeySupported("#LButton")
        && !IsCaptureHotkeySupported("Alt+F4") && NormalizeCaptureHotkey("Alt+F4") == "#LButton",
        "capture hotkey validation")
    Check(() => GetSettingSection("SaveImageFormat") == "Image"
        && GetSettingSection("OutputImageBorder") == "Image"
        && GetSettingSection("OutputImageBorderColor") == "Image"
        && GetSettingSection("OutputImageBorderWidth") == "Image"
        && GetSettingSection("ClipToolbarEnabled") == "General"
        && GetSettingSection("FreezeCapture") == "General"
        && GetSettingSection("TranslateLang") == "Translation"
        && GetSettingSection("OcrEngine") == "OCR"
        && GetSettingSection("MigratedFromRegistry") == "System"
        && GetSettingSection("SaveFolder") == "General", "SettingsManager section mapping")
    Check(() => NormalizeClipToolbarEnabled(1) && NormalizeClipToolbarEnabled("true")
        && NormalizeClipToolbarEnabled("invalid") && !NormalizeClipToolbarEnabled(0)
        && !NormalizeClipToolbarEnabled("0") && !NormalizeClipToolbarEnabled("false"),
        "clip toolbar enabled normalization")
    Check(() => NormalizeFreezeOnCapture(1) && NormalizeFreezeOnCapture("true")
        && NormalizeFreezeOnCapture("invalid") && !NormalizeFreezeOnCapture(0)
        && !NormalizeFreezeOnCapture("0") && !NormalizeFreezeOnCapture("false"),
        "freeze capture enabled normalization")
    Check(() => CheckFreezeCaptureSupport(), "freeze capture bounds, negative-origin crop, and setting persistence")
    Check(() => CheckManualTextsCoverage(), "6-language manual documents toolbar, borders, and shortcuts")
    Check(() => IsTextTranslateHotkeySupported("#CapsLock") && IsTextTranslateHotkeySupported("^!CapsLock"),
        "translation hotkey validation")
    Check(() => IsValidTextTranslateFontSize(8) && IsValidTextTranslateFontSize(18)
        && !IsValidTextTranslateFontSize(19) && !IsValidTextTranslateFontSize("x")
        && NormalizeTextTranslateFontSize("x") == 10 && NormalizeTextTranslateFontSize(12) == 12,
        "translation font size bounds")
    Check(() => (items := GetTextTranslationPopupLangItems()) && items.Length > 1 && items[1] == "ORIGINAL",
        "translation popup language list starts with ORIGINAL")
    Check(() => TrimUnicodeWhitespace(Chr(0x00A0) Chr(0x3000) "  ") == ""
        && TrimUnicodeWhitespace(Chr(0x00A0) "ok" Chr(0x3000)) == "ok", "unicode whitespace trimming")
    Check(() => NormalizeOcrEngine("WINDOWS") == "windows"
        && NormalizeOcrEngine("RAPIDOCR") == "rapidocr"
        && NormalizeOcrEngine("unknown") == "auto",
        "OCR engine normalization")
    Check(() => NormalizeOcrLanguages("ko_kr;EN-us;ko-KR") == "ko-KR,en-US"
        && NormalizeOcrLanguages("zh-hans-cn, SR-cyrl") == "zh-Hans-CN,sr-Cyrl"
        && NormalizeOcrLanguages("invalid") == "" && ResolveOcrLanguages("invalid") == "ko-KR,en-US",
        "OCR language normalization")
    Check(() => GetTesseractLanguageCode("ko-KR") == "kor" && GetTesseractLanguageCode("en-US") == "eng"
        && GetTesseractLanguageCode("ja-JP") == "jpn" && GetTesseractLanguageCode("zh-Hant-TW") == "chi_tra"
        && GetTesseractLanguageCode("zh-CN") == "chi_sim" && GetTesseractLanguageCode("zh-Hans-HK") == "chi_sim"
        && GetTesseractLanguageCode("fa-IR") == "fas" && GetTesseractLanguageCode("nb-NO") == "nor"
        && GetTesseractLanguageCode("de") == "deu" && GetTesseractLanguageCode("kor") == "kor"
        && GetTesseractLanguageCode("xx") == "xx", "Tesseract language mapping")
    Check(() => NormalizeOcrText("a`r`nb`nc`r") == "a`r`nb`r`nc", "OCR text line endings")
    Check(() => InStr(GetOcrUserFailureMessage("NO_LANGUAGE"), "Full package") > 0,
        "OCR recovery guidance")
    Check(() => InStr(GetOcrUserFailureMessage("Portable RapidOCR is not installed"), "Auto") > 0,
        "RapidOCR missing-runtime guidance")
    Check(() => FileExist(PrepareWindowsOcrHelper()), "embedded Windows OCR helper")
    Check(() => FileExist(PrepareRapidOcrHelper()), "embedded RapidOCR helper")

    tessFixtureRoot := A_Temp "\clipocr_tessdata_" DllCall("GetCurrentProcessId")
    try {
        DirCreate(tessFixtureRoot)
        FileAppend("fixture", tessFixtureRoot "\kor.traineddata", "UTF-8-RAW")
        FileAppend("fixture", tessFixtureRoot "\eng.traineddata", "UTF-8-RAW")
        resolvedTessFixture := ResolveTesseractLanguages("ko-KR,en-US,pl-PL", tessFixtureRoot)
        Check(() => resolvedTessFixture.value == "kor+eng" && resolvedTessFixture.missing.Length == 1,
            "Tesseract language data resolution")
    } catch as e {
        errors.Push("Tesseract fixtures: " ShortErrorMessage(e.Message))
    } finally {
        try {
            if DirExist(tessFixtureRoot)
                DirDelete(tessFixtureRoot, true)
        }
    }

    saveFixtureRoot := A_Temp "\clipocr_settings_" DllCall("GetCurrentProcessId")
    localSaveFixture := saveFixtureRoot "\local"
    suiteSaveFixture := saveFixtureRoot "\suite"
    SaveFolderResolvesTo(localFound, localValue, suiteFound, suiteValue, folder, source) {
        resolution := ResolveSaveFolderSetting(localFound, localValue, suiteFound, suiteValue)
        return resolution.folder == folder && resolution.source == source
    }
    try {
        DirCreate(localSaveFixture)
        DirCreate(suiteSaveFixture)
        Check(() => SaveFolderResolvesTo(true, localSaveFixture, true, suiteSaveFixture, localSaveFixture, "local"),
            "explicit save folder precedence")
        Check(() => SaveFolderResolvesTo(false, "", true, suiteSaveFixture, suiteSaveFixture, "suite"),
            "Suite save folder fallback")
        Check(() => SaveFolderResolvesTo(true, "", true, suiteSaveFixture, "", "local"),
            "explicit Desktop save preference")
        Check(() => SaveFolderResolvesTo(false, "", false, "", "", "desktop"), "Desktop save fallback")
    } catch as e {
        errors.Push("save folder fixtures: " ShortErrorMessage(e.Message))
    } finally {
        try {
            if DirExist(saveFixtureRoot)
                DirDelete(saveFixtureRoot, true)
        }
    }

    fixtureHash := "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
    fixtureJson := '{"tag_name":"v9.8.7","name":"Release v9.8.7","html_url":"https://github.com/KwangBeomPark/01_ClipOCR-Pro/releases/tag/v9.8.7","body":"Release v9.8.7\r\n\r\nCommit: abcdef\r\n- Added instant OCR shortcut\r\n- Added \"Ctrl+Y\" redo support\r\n- Improved zoom quality\r\n- Extra line skipped","assets":[{"name":"App01_ClipOCR-Pro_Setup_v9.8.7.exe","size":1569280,"digest":"sha256:'
    fixtureJson .= fixtureHash
    fixtureJson .= '","browser_download_url":"https://github.com/KwangBeomPark/01_ClipOCR-Pro/releases/download/v9.8.7/App01_ClipOCR-Pro_Setup_v9.8.7.exe"}]}'
    Check(() => (releaseInfo := ParseGithubLatestRelease(fixtureJson)) && IsObject(releaseInfo)
        && releaseInfo.version == "9.8.7" && releaseInfo.assetName == "App01_ClipOCR-Pro_Setup_v9.8.7.exe"
        && releaseInfo.assetSize == 1569280 && releaseInfo.sha256 == fixtureHash
        && InStr(releaseInfo.releaseNotes, "Added instant OCR shortcut") > 0
        && InStr(releaseInfo.releaseNotes, 'Added "Ctrl+Y" redo support') > 0
        && InStr(releaseInfo.releaseNotes, "Extra line skipped") == 0
        && InStr(releaseInfo.releaseNotes, "Commit:") == 0, "GitHub release parsing and notes summary")
    Check(() => FormatReleaseNotesSummary("Release v1.0.0`nCommit: 1234`nSigned: yes`nTimestamp: rfc3161") == "",
        "Release notes metadata-only fallback")
    Check(() => (pubSummary := FormatReleaseNotesSummary("Release v1.7.6`n`n- Add instant OCR shortcut`n- Add wheel zoom and opacity`n`nCommit: abcdef`nSigned: yes`nTimestamp: rfc3161")) != ""
        && InStr(pubSummary, "Add instant OCR shortcut") > 0 && InStr(pubSummary, "Commit:") == 0,
        "Release notes summary matches publish.ps1 format")
    Check(() => GetSettingSection("QuickStartShown") == "System" && !ShouldShowQuickStartCard(),
        "Quick start card CLI guard and setting section")
    Check(() => JoinOcrTextLines("Line 1`r`n`r`n  Line 2`t`nLine 3 ") == "Line 1 Line 2 Line 3"
        && JoinOcrTextLines("   `r`n  ") == "", "OCR Join Lines normalization")
    Check(() => CheckSelectAreaEarlyExits(), "SelectArea early cancel and not_pressed exits")
    Check(() => CheckTopmostMsgBoxOptions(), "Topmost MsgBox options and owner binding")

    hashFixture := A_Temp "\clipocr_health_" DllCall("GetCurrentProcessId") ".txt"
    try {
        FileAppend("abc", hashFixture, "UTF-8-RAW")
        Check(() => GetFileSha256(hashFixture) == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
            "SHA-256 calculation")
    } catch as e {
        errors.Push("SHA-256 fixture: " ShortErrorMessage(e.Message))
    } finally {
        try {
            if FileExist(hashFixture)
                FileDelete(hashFixture)
        }
    }

    formatToken := 0
    formatBitmap := 0
    formatGraphics := 0
    pngFixture := A_Temp "\clipocr_health_" DllCall("GetCurrentProcessId") ".png"
    jpgFixture := A_Temp "\clipocr_health_" DllCall("GetCurrentProcessId") ".jpg"
    try {
        formatToken := Gdip_Startup()
        formatBitmap := Gdip_CreateBitmap(64, 64)
        formatGraphics := Gdip_GraphicsFromImage(formatBitmap)
        Gdip_GraphicsClear(formatGraphics, 0xFFF4F4F4)
        Check(() => SafeSaveBitmapToFile(formatBitmap, pngFixture, 100) && FileGetSize(pngFixture) > 0,
            "PNG lossless save")
        Check(() => SafeSaveBitmapToFile(formatBitmap, jpgFixture, 90) && FileGetSize(jpgFixture) > 0,
            "JPG quality save")
    } catch as e {
        errors.Push("image format fixture: " ShortErrorMessage(e.Message))
    } finally {
        if formatGraphics
            try Gdip_DeleteGraphics(formatGraphics)
        if formatBitmap
            try Gdip_DisposeImage(formatBitmap)
        if formatToken
            try Gdip_Shutdown(formatToken)
        try {
            if FileExist(pngFixture)
                FileDelete(pngFixture)
            if FileExist(jpgFixture)
                FileDelete(jpgFixture)
        }
    }
    Check(() => CheckSettingsSetterFailure(), "settings setters keep runtime state after failed save")
    Check(() => CheckClipToolbarPersistence(), "clip toolbar persistence and T/hide sync")
    Check(() => CheckClipWinBorderGeometry(), "floating clip border geometry across resize and restore")
    Check(() => CheckOcrPopupLayout(), "OCR popup starts on ORIGINAL with non-overlapping layout")
    Check(() => CheckOcrPopupLangMapping(), "OCR popup language dropdown maps Tesseract and custom tags safely")
    Check(() => CheckOcrAsyncEdgeCases(), "OCR extraction gating and mid-flight popup closing stay leak-free")
    Check(() => CheckOcrLazyInputIsolation(), "OCR prepares engine-specific images lazily without blocking fallbacks")
    Check(() => CheckOcrInputPreprocessing(), "OCR input preprocessing scales small captures and pads uniform borders")
    Check(() => CheckAnnotationTools(), "annotation number pin, mosaic alpha integrity, and DPI coordinate mapping")
    Check(() => CheckEditToolStyleSettings(), "edit tool style colors, WCAG contrast, INI reload, and live preview rendering")
    Check(() => CheckClipboardAndOutputQuality(), "1:1 output bitmap fidelity and lossless PNG/DIB clipboard encoding")
    Check(() => CheckCaptureAndTranslationReliability(), "capture UX strings, async HTTP polling cancellation, and stale popup generation guards")
}

CheckOutputBorderSummaryLocalization() {
    global MANUAL_LANG
    oldLang := MANUAL_LANG
    try {
        MANUAL_LANG := "en"
        if (GetOutputBorderSummaryText("000000", 1) != "Border: Black 1px"
            || GetOutputBorderSummaryText("CCCCCC", 2) != "Border: Light Gray 2px"
            || GetOutputBorderSummaryText("000000", 0) != "Border: Off")
            return false
        MANUAL_LANG := "ko"
        if (GetOutputBorderSummaryText("000000", 1) != "테두리: Black 1px"
            || GetOutputBorderSummaryText("000000", 0) != "테두리: 없음")
            return false
        return true
    } finally {
        MANUAL_LANG := oldLang
    }
}

CheckManualTextsCoverage() {
    for _, lang in ["ko", "en", "pl", "de", "fr", "es"] {
        txt := GetManualText(lang)
        hasRedo := (lang == "de") ? InStr(txt, "Strg + Y") : InStr(txt, "Ctrl + Y")
        if (!InStr(txt, "Copied / Saved Border") || !InStr(txt, "Floating Window Border")
            || !InStr(txt, "(T)") || !InStr(txt, "Win + Shift") || !hasRedo
            || !InStr(txt, "Freeze screen on capture"))
            return false
    }
    return true
}

CheckClipToolbarPersistence() {
    global CONFIG_DIR, CONFIG_FILE, REG_PATH, CLIP_TOOLBAR_ENABLED, CLIP_TOOLBAR_PREF_DIRTY, DASHBOARD_TOOLBAR_SYNC_FN
    oldDir := CONFIG_DIR
    oldFile := CONFIG_FILE
    hasReg := IsSet(REG_PATH)
    oldReg := hasReg ? REG_PATH : ""
    oldEnabled := CLIP_TOOLBAR_ENABLED
    oldDirty := CLIP_TOOLBAR_PREF_DIRTY
    oldSyncFn := DASHBOARD_TOOLBAR_SYNC_FN
    fixtureDir := A_Temp "\clipocr-toolbar-pref-" DllCall("GetCurrentProcessId") "-" A_TickCount
    CONFIG_DIR := fixtureDir
    CONFIG_FILE := CONFIG_DIR "\config.ini"
    locked := 0
    try {
        REG_PATH := "HKCU\Software\ClipOCR-Health-Fixture-NoUserSettings"
        CLIP_TOOLBAR_ENABLED := true
        CLIP_TOOLBAR_PREF_DIRTY := false
        syncCalls := 0
        DASHBOARD_TOOLBAR_SYNC_FN := () => (syncCalls++)
        if !SetClipToolbarEnabled(false) || CLIP_TOOLBAR_ENABLED || CLIP_TOOLBAR_PREF_DIRTY
            return false
        if (!TryReadLocalSetting("ClipToolbarEnabled", &savedVal) || savedVal != "0")
            return false
        if !ToggleClipToolbar() || !CLIP_TOOLBAR_ENABLED || CLIP_TOOLBAR_PREF_DIRTY || syncCalls != 1
            return false
        if (!TryReadLocalSetting("ClipToolbarEnabled", &savedVal) || savedVal != "1")
            return false
        if !ToggleClipToolbar(false) || CLIP_TOOLBAR_ENABLED || CLIP_TOOLBAR_PREF_DIRTY || syncCalls != 2
            return false
        if (!TryReadLocalSetting("ClipToolbarEnabled", &savedVal) || savedVal != "0")
            return false
        ; When config.ini is locked, ToggleClipToolbar updates runtime state so the user is not stuck,
        ; marks CLIP_TOOLBAR_PREF_DIRTY so a later Settings Save retries persistence, and invokes sync callback.
        locked := FileOpen(CONFIG_FILE, "r-wd")
        if (ToggleClipToolbar(true) || !CLIP_TOOLBAR_ENABLED || !CLIP_TOOLBAR_PREF_DIRTY || syncCalls != 3)
            return false
        locked.Close(), locked := 0
        if !SetClipToolbarEnabled(true) || CLIP_TOOLBAR_PREF_DIRTY
            return false
        if (!TryReadLocalSetting("ClipToolbarEnabled", &savedVal) || savedVal != "1")
            return false

        ; Checkbox double-toggle back to live value clears edited state, so a subsequent failed hide (×)
        ; still syncs the checkbox to 0 and Settings Save persists 0 instead of re-enabling the toolbar.
        fakeChk := { Value: 1 }
        dlgEdited := false
        DASHBOARD_TOOLBAR_SYNC_FN := () => SyncClipToolbarCheckboxState(fakeChk, &dlgEdited, CLIP_TOOLBAR_ENABLED)
        fakeChk.Value := 0
        dlgEdited := (!!fakeChk.Value != !!CLIP_TOOLBAR_ENABLED)
        if !dlgEdited
            return false
        fakeChk.Value := 1
        dlgEdited := (!!fakeChk.Value != !!CLIP_TOOLBAR_ENABLED)
        if dlgEdited
            return false
        locked := FileOpen(CONFIG_FILE, "r-wd")
        if (ToggleClipToolbar(false) || CLIP_TOOLBAR_ENABLED || !CLIP_TOOLBAR_PREF_DIRTY || fakeChk.Value != 0)
            return false
        locked.Close(), locked := 0
        if !ShouldSaveClipToolbarSetting(fakeChk.Value, CLIP_TOOLBAR_ENABLED, CLIP_TOOLBAR_PREF_DIRTY)
            return false
        if !SetClipToolbarEnabled(fakeChk.Value) || CLIP_TOOLBAR_ENABLED || CLIP_TOOLBAR_PREF_DIRTY
            return false
        if (!TryReadLocalSetting("ClipToolbarEnabled", &savedVal) || savedVal != "0")
            return false

        ; Interleaved case: uncheck in Settings (1->0), hide via × while locked (runtime=0, dirty=true) -> agrees so edited clears;
        ; if user explicitly re-checks (0->1), Settings Save persists 1 (WYSIWYG).
        if !SetClipToolbarEnabled(true)
            return false
        fakeChk.Value := 0
        dlgEdited := (!!fakeChk.Value != !!CLIP_TOOLBAR_ENABLED)
        locked := FileOpen(CONFIG_FILE, "r-wd")
        if (ToggleClipToolbar(false) || CLIP_TOOLBAR_ENABLED || !CLIP_TOOLBAR_PREF_DIRTY || dlgEdited)
            return false
        locked.Close(), locked := 0
        fakeChk.Value := 1
        dlgEdited := (!!fakeChk.Value != !!CLIP_TOOLBAR_ENABLED)
        if (!dlgEdited || !ShouldSaveClipToolbarSetting(fakeChk.Value, CLIP_TOOLBAR_ENABLED, CLIP_TOOLBAR_PREF_DIRTY))
            return false
        if !SetClipToolbarEnabled(fakeChk.Value) || !CLIP_TOOLBAR_ENABLED || CLIP_TOOLBAR_PREF_DIRTY
            return false
        if (!TryReadLocalSetting("ClipToolbarEnabled", &savedVal) || savedVal != "1")
            return false
        return true
    } finally {
        if locked
            locked.Close()
        CONFIG_DIR := oldDir
        CONFIG_FILE := oldFile
        if hasReg
            REG_PATH := oldReg
        else
            REG_PATH := unset
        CLIP_TOOLBAR_ENABLED := oldEnabled
        CLIP_TOOLBAR_PREF_DIRTY := oldDirty
        DASHBOARD_TOOLBAR_SYNC_FN := oldSyncFn
        try {
            if DirExist(fixtureDir)
                DirDelete(fixtureDir, true)
        }
    }
}

CheckFreezeCaptureSupport() {
    global CONFIG_DIR, CONFIG_FILE, REG_PATH, FREEZE_ON_CAPTURE
    bounds := GetVirtualScreenBounds()
    if (bounds.w <= 0 || bounds.h <= 0)
        return false

    token := 0, pSrc := 0, gSrc := 0, bRed := 0, pCrop := 0, pClamp := 0, pOutside := 0
    snap1 := 0, snap2 := 0, pLiveCrop := 0, pLiveFull := 0, hLiveFull := 0
    try {
        token := Gdip_Startup()
        if !token
            return false
        pSrc := Gdip_CreateBitmap(60, 40)
        gSrc := pSrc ? Gdip_GraphicsFromImage(pSrc) : 0
        bRed := Gdip_BrushCreateSolid(0xFFFF0000)
        if (!pSrc || !gSrc || !bRed)
            return false
        Gdip_GraphicsClear(gSrc, 0xFF112233)
        Gdip_FillRectangle(gSrc, bRed, 10, 10, 20, 15)
        Gdip_DeleteGraphics(gSrc), gSrc := 0

        ; Simulate secondary monitor at negative origin (-1920, -1080).
        pCrop := CropFrozenScreenBitmap(pSrc, -1910, -1070, 20, 15, -1920, -1080)
        if !pCrop
            return false
        pixFmt := 0
        DllCall("gdiplus\GdipGetImagePixelFormat", "UPtr", pCrop, "Int*", &pixFmt)
        pix := Gdip_GetPixel(pCrop, 5, 5)
        if (Gdip_GetImageWidth(pCrop) != 20 || Gdip_GetImageHeight(pCrop) != 15
            || (pix & 0xFFFFFF) != 0xFF0000 || pixFmt != 0x22009)
            return false

        ; Out-of-bounds partial crop clamps cleanly; fully outside returns 0.
        pClamp := CropFrozenScreenBitmap(pSrc, -1930, -1090, 20, 20, -1920, -1080)
        if (!pClamp || Gdip_GetImageWidth(pClamp) != 10 || Gdip_GetImageHeight(pClamp) != 10)
            return false
        pOutside := CropFrozenScreenBitmap(pSrc, 500, 500, 20, 20, -1920, -1080)
        if pOutside
            return false

        ; End-to-end CaptureVirtualScreenSnapshot (Scan0 DIB) -> crop -> dispose -> GDI handle check.
        snap1 := CaptureVirtualScreenSnapshot()
        if (!IsObject(snap1) || !snap1.pBitmap || !snap1.hbm || snap1.w != bounds.w || snap1.h != bounds.h)
            return false
        snapFmt := 0
        DllCall("gdiplus\GdipGetImagePixelFormat", "UPtr", snap1.pBitmap, "Int*", &snapFmt)
        if (snapFmt != 0x22009)
            return false
        fullW := snap1.w
        fullH := snap1.h
        cropW := Min(16, fullW)
        cropH := Min(16, fullH)
        pLiveCrop := CropFrozenScreenBitmap(snap1.pBitmap, snap1.x, snap1.y, cropW, cropH, snap1.x, snap1.y)
        pLiveFull := CropFrozenScreenBitmap(snap1.pBitmap, snap1.x, snap1.y, fullW, fullH, snap1.x, snap1.y)
        if (!pLiveCrop || !pLiveFull)
            return false
        DisposeFrozenScreenSnapshot(&snap1)
        if (snap1 != 0)
            return false
        if (Gdip_GetImageWidth(pLiveCrop) != cropW || Gdip_GetImageHeight(pLiveCrop) != cropH)
            return false
        if (Gdip_GetImageWidth(pLiveFull) != fullW || Gdip_GetImageHeight(pLiveFull) != fullH)
            return false
        _ := Gdip_GetPixel(pLiveCrop, 0, 0) ; must stay readable after source pBitmap and HBITMAP are freed
        _ := Gdip_GetPixel(pLiveFull, 0, 0) ; full-bounds crop must NOT alias freed DIB buffer (0xC0000005 regression)
        _ := Gdip_GetPixel(pLiveFull, fullW - 1, fullH - 1)
        hLiveFull := Gdip_CreateHBITMAPFromBitmap(pLiveFull)
        if !hLiveFull
            return false
        DllCall("gdi32\DeleteObject", "Ptr", hLiveFull, "Int"), hLiveFull := 0
        Gdip_DisposeImage(pLiveFull), pLiveFull := 0
        Gdip_DisposeImage(pLiveCrop), pLiveCrop := 0

        hProc := DllCall("kernel32\GetCurrentProcess", "Ptr")
        gdiAfter1 := DllCall("user32\GetGuiResources", "Ptr", hProc, "UInt", 0, "UInt")
        snap2 := CaptureVirtualScreenSnapshot()
        if (!IsObject(snap2) || !snap2.pBitmap || !snap2.hbm)
            return false
        DisposeFrozenScreenSnapshot(&snap2)
        DisposeFrozenScreenSnapshot(&snap2) ; idempotent second call
        if (snap2 != 0)
            return false
        gdiAfter2 := DllCall("user32\GetGuiResources", "Ptr", hProc, "UInt", 0, "UInt")
        if (gdiAfter2 != gdiAfter1)
            return false
    } finally {
        if hLiveFull
            try DllCall("gdi32\DeleteObject", "Ptr", hLiveFull, "Int")
        if pLiveFull
            try Gdip_DisposeImage(pLiveFull)
        if pLiveCrop
            try Gdip_DisposeImage(pLiveCrop)
        DisposeFrozenScreenSnapshot(&snap2)
        DisposeFrozenScreenSnapshot(&snap1)
        if pOutside
            try Gdip_DisposeImage(pOutside)
        if pClamp
            try Gdip_DisposeImage(pClamp)
        if pCrop
            try Gdip_DisposeImage(pCrop)
        if bRed
            try Gdip_DeleteBrush(bRed)
        if gSrc
            try Gdip_DeleteGraphics(gSrc)
        if pSrc
            try Gdip_DisposeImage(pSrc)
        if token
            try Gdip_Shutdown(token)
    }

    oldDir := CONFIG_DIR
    oldFile := CONFIG_FILE
    hasReg := IsSet(REG_PATH), oldReg := hasReg ? REG_PATH : ""
    oldFreeze := FREEZE_ON_CAPTURE
    fixtureDir := A_Temp "\clipocr-freeze-pref-" DllCall("GetCurrentProcessId") "-" A_TickCount
    CONFIG_DIR := fixtureDir
    CONFIG_FILE := CONFIG_DIR "\config.ini"
    try {
        REG_PATH := "HKCU\Software\ClipOCR-Health-Fixture-NoUserSettings"
        FREEZE_ON_CAPTURE := true
        if !SetFreezeOnCapture(false) || FREEZE_ON_CAPTURE
            return false
        if (!TryReadLocalSetting("FreezeCapture", &savedVal) || savedVal != "0")
            return false
        if !SetFreezeOnCapture(true) || !FREEZE_ON_CAPTURE
            return false
        if (!TryReadLocalSetting("FreezeCapture", &savedVal) || savedVal != "1")
            return false

        ; Scoped WH_MOUSE_LL release tracking: MSLLHOOKSTRUCT.pt parsing, filtering, and lifecycle.
        global CAPTURE_RELEASE, CAPTURE_HOOK_HANDLE, CAPTURE_HOOK_CB
        oldRel := CAPTURE_RELEASE
        try {
            if !DisarmCaptureReleaseTracking()
                return false
            if (CAPTURE_RELEASE.armed || CAPTURE_RELEASE.recorded || CAPTURE_HOOK_HANDLE != 0 || CAPTURE_HOOK_CB != 0)
                return false
            buf := Buffer(32, 0)
            NumPut("Int", -1500, "Int", 420, buf)
            CaptureReleaseMouseHookProc(0, 0x0202, buf.Ptr) ; unarmed call ignored
            if CAPTURE_RELEASE.recorded
                return false
            if (!ArmCaptureReleaseTracking() || !CAPTURE_HOOK_HANDLE || !CAPTURE_HOOK_CB)
                return false
            CaptureReleaseMouseHookProc(0, 0x0200, buf.Ptr) ; WM_MOUSEMOVE ignored
            if CAPTURE_RELEASE.recorded
                return false
            CaptureReleaseMouseHookProc(-1, 0x0202, buf.Ptr) ; nCode < 0 ignored
            if CAPTURE_RELEASE.recorded
                return false
            DllCall(CAPTURE_HOOK_CB, "UInt", 0xFFFFFFFF, "UPtr", 0x0202, "Ptr", buf.Ptr, "Ptr") ; 32-bit zero-extended -1 via native thunk ignored
            if CAPTURE_RELEASE.recorded
                return false
            DllCall(CAPTURE_HOOK_CB, "Int", 0, "UPtr", 0x0202, "Ptr", buf.Ptr, "Ptr") ; HC_ACTION + WM_LBUTTONUP via native thunk recorded
            if (!CAPTURE_RELEASE.recorded || CAPTURE_RELEASE.x != -1500 || CAPTURE_RELEASE.y != 420)
                return false
            NumPut("Int", 999, "Int", 888, buf)
            CaptureReleaseMouseHookProc(0, 0x0202, buf.Ptr) ; first release wins
            if (CAPTURE_RELEASE.x != -1500 || CAPTURE_RELEASE.y != 420)
                return false
            if !DisarmCaptureReleaseTracking()
                return false
            if (CAPTURE_HOOK_HANDLE != 0 || CAPTURE_HOOK_CB != 0 || CAPTURE_RELEASE.armed)
                return false
            if !UninstallCaptureReleaseHook() ; idempotent second call
                return false
        } finally {
            try DisarmCaptureReleaseTracking()
            CAPTURE_RELEASE := oldRel
        }
        return true
    } finally {
        CONFIG_DIR := oldDir
        CONFIG_FILE := oldFile
        if hasReg
            REG_PATH := oldReg
        else
            REG_PATH := unset
        FREEZE_ON_CAPTURE := oldFreeze
        try {
            if DirExist(fixtureDir)
                DirDelete(fixtureDir, true)
        }
    }
}

CheckSettingsSetterFailure() {
    global CONFIG_DIR, CONFIG_FILE, REG_PATH, SAVE_FOLDER, SAVE_FOLDER_SOURCE, AUTO_CLIPBOARD, CLIP_TOOLBAR_ENABLED, FREEZE_ON_CAPTURE
    global OCR_ENGINE, OCR_LANGUAGES, CLIP_WIDTH, JPG_QUALITY
    global WINDOW_BORDER_COLOR, WINDOW_BORDER_WIDTH, OUTPUT_IMAGE_BORDER_COLOR, OUTPUT_IMAGE_BORDER_WIDTH
    global SAVE_IMAGE_FORMAT, TEXT_TRANSLATE_LANG, TEXT_TRANSLATE_FONT_SIZE
    oldDir := CONFIG_DIR
    oldFile := CONFIG_FILE
    hasReg := IsSet(REG_PATH), oldReg := hasReg ? REG_PATH : ""
    hasSaveFolder := IsSet(SAVE_FOLDER), oldSaveFolder := hasSaveFolder ? SAVE_FOLDER : ""
    hasSaveSrc := IsSet(SAVE_FOLDER_SOURCE), oldSaveSrc := hasSaveSrc ? SAVE_FOLDER_SOURCE : ""
    hasAuto := IsSet(AUTO_CLIPBOARD), oldAuto := hasAuto ? AUTO_CLIPBOARD : true
    oldToolbarEnabled := CLIP_TOOLBAR_ENABLED
    oldFreezeOnCapture := FREEZE_ON_CAPTURE
    hasOcrEng := IsSet(OCR_ENGINE), oldOcrEng := hasOcrEng ? OCR_ENGINE : "auto"
    hasOcrLangs := IsSet(OCR_LANGUAGES), oldOcrLangs := hasOcrLangs ? OCR_LANGUAGES : ""
    hasClipW := IsSet(CLIP_WIDTH), oldClipW := hasClipW ? CLIP_WIDTH : 1000
    hasWinBColor := IsSet(WINDOW_BORDER_COLOR), oldWinBColor := hasWinBColor ? WINDOW_BORDER_COLOR : "000000"
    hasWinBW := IsSet(WINDOW_BORDER_WIDTH), oldWinBW := hasWinBW ? WINDOW_BORDER_WIDTH : 1
    oldOutBColor := OUTPUT_IMAGE_BORDER_COLOR
    oldOutBW := OUTPUT_IMAGE_BORDER_WIDTH
    hasJpgQ := IsSet(JPG_QUALITY), oldJpgQ := hasJpgQ ? JPG_QUALITY : 90
    hasSaveFmt := IsSet(SAVE_IMAGE_FORMAT), oldSaveFmt := hasSaveFmt ? SAVE_IMAGE_FORMAT : "png"
    oldTrnLang := TEXT_TRANSLATE_LANG
    oldTrnFont := TEXT_TRANSLATE_FONT_SIZE
    CONFIG_DIR := A_Temp "\clipocr-settings-failure-" DllCall("GetCurrentProcessId") "-" A_TickCount
    CONFIG_FILE := CONFIG_DIR "\config.ini"
    locked := 0
    try {
        REG_PATH := "HKCU\Software\ClipOCR-Health-Fixture-NoUserSettings"
        SettingsWriteIniValues(CONFIG_FILE, [{Section: "General", Key: "Fixture", Value: "original"}])
        original := FileRead(CONFIG_FILE, "UTF-16")
        SAVE_FOLDER := "old"
        SAVE_FOLDER_SOURCE := "local"
        AUTO_CLIPBOARD := true
        CLIP_TOOLBAR_ENABLED := true
        FREEZE_ON_CAPTURE := true
        OCR_ENGINE := "auto"
        OCR_LANGUAGES := "en-US"
        CLIP_WIDTH := 1200
        WINDOW_BORDER_COLOR := "000000"
        WINDOW_BORDER_WIDTH := 1
        OUTPUT_IMAGE_BORDER_COLOR := "000000"
        OUTPUT_IMAGE_BORDER_WIDTH := 0
        JPG_QUALITY := 90
        SAVE_IMAGE_FORMAT := "png"
        TEXT_TRANSLATE_LANG := "ko"
        TEXT_TRANSLATE_FONT_SIZE := 10
        locked := FileOpen(CONFIG_FILE, "r-wd")
        if SetSaveFolder("new") || SAVE_FOLDER != "old"
            throw Error("Save folder changed after failed persistence")
        if SetAutoClipboard(false) || !AUTO_CLIPBOARD
            throw Error("Clipboard state changed after failed persistence")
        if SetClipToolbarEnabled(false) || !CLIP_TOOLBAR_ENABLED
            throw Error("Clip toolbar state changed after failed persistence")
        if SetFreezeOnCapture(false) || !FREEZE_ON_CAPTURE
            throw Error("Freeze capture state changed after failed persistence")
        if SetOcrEngine("windows") || OCR_ENGINE != "auto"
            throw Error("OCR engine changed after failed persistence")
        if SetOcrLanguages("ko-KR") || OCR_LANGUAGES != "en-US"
            throw Error("OCR languages changed after failed persistence")
        if SetClipWidth(800) || CLIP_WIDTH != 1200
            throw Error("Clipboard width changed after failed persistence")
        if SetClipBorderColor("E53935") || WINDOW_BORDER_COLOR != "000000"
            throw Error("Clip border color changed after failed persistence")
        if SetClipBorderWidth(3) || WINDOW_BORDER_WIDTH != 1
            throw Error("Clip border width changed after failed persistence")
        if SetOutputImageBorderColor("1E88E5") || OUTPUT_IMAGE_BORDER_COLOR != "000000"
            throw Error("Output image border color changed after failed persistence")
        if SetOutputImageBorderWidth(2) || OUTPUT_IMAGE_BORDER_WIDTH != 0
            throw Error("Output image border width changed after failed persistence")
        if SetJpegQuality(70) || JPG_QUALITY != 90
            throw Error("JPEG quality changed after failed persistence")
        if SetSaveImageFormat("jpg") || SAVE_IMAGE_FORMAT != "png"
            throw Error("Image format changed after failed persistence")
        if SetTextTranslateLang("en") || TEXT_TRANSLATE_LANG != "ko"
            throw Error("Translation language changed after failed persistence")
        if SetTextTranslateFontSize(12) || TEXT_TRANSLATE_FONT_SIZE != 10
            throw Error("Translation font changed after failed persistence")
        return FileRead(CONFIG_FILE, "UTF-16") == original
    } finally {
        if locked
            locked.Close()
        CONFIG_DIR := oldDir
        CONFIG_FILE := oldFile
        if hasReg
            REG_PATH := oldReg
        else
            REG_PATH := unset
        if hasSaveFolder
            SAVE_FOLDER := oldSaveFolder
        else
            SAVE_FOLDER := unset
        if hasSaveSrc
            SAVE_FOLDER_SOURCE := oldSaveSrc
        else
            SAVE_FOLDER_SOURCE := unset
        if hasAuto
            AUTO_CLIPBOARD := oldAuto
        else
            AUTO_CLIPBOARD := unset
        CLIP_TOOLBAR_ENABLED := oldToolbarEnabled
        FREEZE_ON_CAPTURE := oldFreezeOnCapture
        if hasOcrEng
            OCR_ENGINE := oldOcrEng
        else
            OCR_ENGINE := unset
        if hasOcrLangs
            OCR_LANGUAGES := oldOcrLangs
        else
            OCR_LANGUAGES := unset
        if hasClipW
            CLIP_WIDTH := oldClipW
        else
            CLIP_WIDTH := unset
        if hasWinBColor
            WINDOW_BORDER_COLOR := oldWinBColor
        else
            WINDOW_BORDER_COLOR := unset
        if hasWinBW
            WINDOW_BORDER_WIDTH := oldWinBW
        else
            WINDOW_BORDER_WIDTH := unset
        OUTPUT_IMAGE_BORDER_COLOR := oldOutBColor
        OUTPUT_IMAGE_BORDER_WIDTH := oldOutBW
        if hasJpgQ
            JPG_QUALITY := oldJpgQ
        else
            JPG_QUALITY := unset
        if hasSaveFmt
            SAVE_IMAGE_FORMAT := oldSaveFmt
        else
            SAVE_IMAGE_FORMAT := unset
        TEXT_TRANSLATE_LANG := oldTrnLang
        TEXT_TRANSLATE_FONT_SIZE := oldTrnFont
        ; Retain the unique fixture as inspection evidence.
    }
}

CheckClipWinBorderGeometry() {
    global WINDOW_BORDER_WIDTH, WINDOW_BORDER_COLOR, ClipWins, MINI_SIZE, MINI_OPACITY
    hasBorderW := IsSet(WINDOW_BORDER_WIDTH)
    hasBorderColor := IsSet(WINDOW_BORDER_COLOR)
    hasClipWins := IsSet(ClipWins)
    hasMiniSize := IsSet(MINI_SIZE)
    hasMiniOpacity := IsSet(MINI_OPACITY)
    oldBorderW := hasBorderW ? WINDOW_BORDER_WIDTH : 1
    oldBorderColor := hasBorderColor ? WINDOW_BORDER_COLOR : "000000"
    if !hasClipWins
        ClipWins := Map()
    if !hasMiniSize
        MINI_SIZE := 80
    if !hasMiniOpacity
        MINI_OPACITY := 128

    token := 0, bmp1 := 0, bmp2 := 0, hwnd1 := 0, hwnd2 := 0
    try {
        try DllCall("SetThreadDpiAwarenessContext", "ptr", -4, "ptr")
        token := Gdip_Startup()
        WINDOW_BORDER_WIDTH := 1
        WINDOW_BORDER_COLOR := "000000"
        bmp1 := Gdip_CreateBitmap(40, 30)
        bmp2 := Gdip_CreateBitmap(40, 30)
        hwnd1 := CreateClipWin(bmp1, 100, 120)
        bmp1 := 0 ; owned by ClipWins[hwnd1]
        hwnd2 := CreateClipWin(bmp2, 220, 140)
        bmp2 := 0 ; owned by ClipWins[hwnd2]

        MinimizeClipWin(hwnd2, ClipWins[hwnd2])
        if !ClipWins[hwnd2].IsMinimized
            return false

        WINDOW_BORDER_WIDTH := 5
        WINDOW_BORDER_COLOR := "E53935"
        UpdateAllClipWinBorders()

        ; Normal window keeps image top-left at (100, 120) -> window at (95, 115), size (50, 40)
        WinGetPos(&x1, &y1, &w1, &h1, "ahk_id " hwnd1)
        ClipWins[hwnd1].picCtrl.GetPos(&px1, &py1)
        ClipWins[hwnd1].closeBtn.GetPos(&cx1, &cy1)
        if (x1 + px1 != 100 || y1 + py1 != 120 || w1 != 50 || h1 != 40 || cx1 != 40 + 5 - 16 || cy1 != 5)
            return false

        ; Minimized window restored after border change keeps image top-left at (220, 140)
        SCW_RestoreAll()
        WinGetPos(&x2, &y2, &w2, &h2, "ahk_id " hwnd2)
        ClipWins[hwnd2].picCtrl.GetPos(&px2, &py2)
        if (x2 + px2 != 220 || y2 + py2 != 140 || w2 != 50 || h2 != 40)
            return false

        ; Switch back 5 -> 1 px while minimized via SCW_MinimizeAll / RestoreClipWin path
        SCW_MinimizeAll()
        WINDOW_BORDER_WIDTH := 1
        WINDOW_BORDER_COLOR := "000000"
        UpdateAllClipWinBorders()
        RestoreClipWin(hwnd1, ClipWins[hwnd1])
        RestoreClipWin(hwnd2, ClipWins[hwnd2])
        WinGetPos(&rx1, &ry1, &rw1, &rh1, "ahk_id " hwnd1)
        ClipWins[hwnd1].picCtrl.GetPos(&rpx1, &rpy1)
        ClipWins[hwnd1].closeBtn.GetPos(&rcx1, &rcy1)
        WinGetPos(&rx2, &ry2, &rw2, &rh2, "ahk_id " hwnd2)
        ClipWins[hwnd2].picCtrl.GetPos(&rpx2, &rpy2)
        ClipWins[hwnd2].closeBtn.GetPos(&rcx2, &rcy2)
        return (rx1 + rpx1 == 100 && ry1 + rpy1 == 120 && rw1 == 42 && rh1 == 32 && rcx1 == 25 && rcy1 == 1
            && rx2 + rpx2 == 220 && ry2 + rpy2 == 140 && rw2 == 42 && rh2 == 32 && rcx2 == 25 && rcy2 == 1)
    } finally {
        if (hwnd1 && ClipWins.Has(hwnd1))
            try CloseClipWin(ClipWins[hwnd1].gui)
        if (hwnd2 && ClipWins.Has(hwnd2))
            try CloseClipWin(ClipWins[hwnd2].gui)
        if bmp1
            try Gdip_DisposeImage(bmp1)
        if bmp2
            try Gdip_DisposeImage(bmp2)
        if token
            try Gdip_Shutdown(token)
        WINDOW_BORDER_WIDTH := oldBorderW
        WINDOW_BORDER_COLOR := oldBorderColor
    }
}

CheckOcrPopupLayout() {
    global OcrResultPopupHwnd, TRANSLATE_CONSENT, TEXT_TRANSLATE_MAX_CHARS, MANUAL_LANG, OCR_ENGINE, OCR_LANGUAGES
    if !IsSet(OcrResultPopupHwnd)
        OcrResultPopupHwnd := 0
    oldHwnd := OcrResultPopupHwnd
    oldConsent := IsSet(TRANSLATE_CONSENT) ? TRANSLATE_CONSENT : false
    oldMaxChars := IsSet(TEXT_TRANSLATE_MAX_CHARS) ? TEXT_TRANSLATE_MAX_CHARS : 5000
    oldManualLang := IsSet(MANUAL_LANG) ? MANUAL_LANG : "en"
    oldOcrEngine := IsSet(OCR_ENGINE) ? OCR_ENGINE : "auto"
    oldOcrLangs := IsSet(OCR_LANGUAGES) ? OCR_LANGUAGES : "ko-KR,en-US"
    TRANSLATE_CONSENT := true
    TEXT_TRANSLATE_MAX_CHARS := 5000
    MANUAL_LANG := "en"
    OCR_ENGINE := "auto"
    OCR_LANGUAGES := "ko-KR,en-US"
    try {
        try DllCall("SetThreadDpiAwarenessContext", "ptr", -4, "ptr")
        translateCalls := 0
        lastTranslatedSource := ""
        reOcrCalls := 0
        lastReOcrLang := ""
        MockTranslate(src, lang) {
            translateCalls++
            lastTranslatedSource := src
            return "mock:" lang ":" src
        }
        MockReOcr(langCode) {
            reOcrCalls++
            lastReOcrLang := langCode
            return { ok: true, engine: "Windows OCR", language: langCode, text: "Mock PL " langCode, error: "" }
        }
        ShowOcrResultPopup("Hello OCR test", "Windows OCR", "en-US", "", MockTranslate, 0, MockReOcr)
        if (!OcrResultPopupHwnd || !WinExist("ahk_id " OcrResultPopupHwnd))
            return false

        g := GuiFromHwnd(OcrResultPopupHwnd)
        if !IsObject(g)
            return false

        textCtrls := []
        ddlCtrls := []
        editCtrl := 0
        btnCtrls := []
        for ctrl in g {
            if (ctrl.Type == "Text")
                textCtrls.Push(ctrl)
            else if (ctrl.Type == "DDL")
                ddlCtrls.Push(ctrl)
            else if (ctrl.Type == "Edit")
                editCtrl := ctrl
            else if (ctrl.Type == "Button")
                btnCtrls.Push(ctrl)
        }
        if (textCtrls.Length < 3 || ddlCtrls.Length < 2 || !IsObject(editCtrl) || btnCtrls.Length < 3)
            return false

        ocrLabelCtrl := textCtrls[1]
        labelCtrl := textCtrls[2]
        detailsCtrl := textCtrls[3]
        ocrLangCtrl := ddlCtrls[1]
        langCtrl := ddlCtrls[2]
        copyCtrl := 0, joinCtrl := 0, closeCtrl := 0
        for _, b in btnCtrls {
            if (b.Text == "Copy Text")
                copyCtrl := b
            else if (b.Text == "Join Lines")
                joinCtrl := b
            else if (b.Text == "Close")
                closeCtrl := b
        }
        if (!IsObject(copyCtrl) || !IsObject(joinCtrl) || !IsObject(closeCtrl)
            || btnCtrls[1] != copyCtrl || btnCtrls[2] != joinCtrl || btnCtrls[3] != closeCtrl)
            return false
        if (ocrLangCtrl.Text != "English (en)" || langCtrl.Text != "ORIGINAL" || editCtrl.Value != "Hello OCR test")
            return false

        InBounds(ctrl, cw, ch) {
            ctrl.GetPos(&x, &y, &w, &h)
            return (x >= 0 && y >= 0 && x + w <= cw && y + h <= ch)
        }

        CheckBoundsAndOverlap() {
            g.GetClientPos(, , &cw, &ch)
            for _, c in [ocrLabelCtrl, ocrLangCtrl, labelCtrl, langCtrl, detailsCtrl, editCtrl, copyCtrl, joinCtrl, closeCtrl] {
                if !InBounds(c, cw, ch)
                    return false
            }
            ocrLabelCtrl.GetPos(&olx, &oly, &olw, &olh)
            ocrLangCtrl.GetPos(&ocx, &ocy, &ocw, &och)
            labelCtrl.GetPos(&lx, &ly, &lw, &lh)
            langCtrl.GetPos(&cx, &cy, &cw2, &ch2)
            detailsCtrl.GetPos(&dx, &dy, &dw, &dh)
            editCtrl.GetPos(&ex, &ey, &ew, &eh)
            copyCtrl.GetPos(&bx, &by, &bw, &bh)
            joinCtrl.GetPos(&jx, &jy, &jw, &jh)
            closeCtrl.GetPos(&clx, &cly, &clw, &clh)
            return (olx + olw < ocx) && (ocx + ocw < lx) && (lx + lw < cx)
                && (oly + olh < dy) && (ocy + och < dy) && (ly + lh < dy) && (cy + ch2 < dy)
                && (dy + dh < ey) && (ey + eh < by) && (bx + bw < jx) && (jx + jw < clx)
        }

        g.GetClientPos(, , &initW, &initH)
        if !CheckBoundsAndOverlap()
            return false

        g.Show("w520 h320")
        Sleep(30)
        g.GetClientPos(, , &minW, &minH)
        if (minW != 520 || minH != 320 || !CheckBoundsAndOverlap())
            return false

        ; Opening OCR language dropdown and navigating with Up + Esc must cancel back to English (en) with 0 re-OCR calls.
        SendMessage(0x014F, 1, 0, ocrLangCtrl.Hwnd)
        Sleep(20)
        if (SendMessage(0x0157, 0, 0, ocrLangCtrl.Hwnd) != 1)
            return false
        SendMessage(0x0100, 0x26, 0, ocrLangCtrl.Hwnd)
        Sleep(20)
        if (ocrLangCtrl.Value != 2)
            return false
        SendMessage(0x0100, 0x1B, 0, ocrLangCtrl.Hwnd)
        Sleep(30)
        if !(WinExist("ahk_id " OcrResultPopupHwnd)
            && SendMessage(0x0157, 0, 0, ocrLangCtrl.Hwnd) == 0
            && ocrLangCtrl.Text == "English (en)"
            && editCtrl.Value == "Hello OCR test"
            && reOcrCalls == 0
            && translateCalls == 0)
            return false

        ; Opening translation dropdown and navigating with Down + Esc must cancel back to ORIGINAL with 0 translations.
        SendMessage(0x014F, 1, 0, langCtrl.Hwnd)
        Sleep(20)
        if (SendMessage(0x0157, 0, 0, langCtrl.Hwnd) != 1)
            return false
        SendMessage(0x0100, 0x28, 0, langCtrl.Hwnd)
        Sleep(20)
        if (langCtrl.Value <= 1)
            return false
        SendMessage(0x0100, 0x1B, 0, langCtrl.Hwnd)
        Sleep(30)
        if !(WinExist("ahk_id " OcrResultPopupHwnd)
            && SendMessage(0x0157, 0, 0, langCtrl.Hwnd) == 0
            && langCtrl.Text == "ORIGINAL"
            && editCtrl.Value == "Hello OCR test"
            && translateCalls == 0)
            return false

        ; Full-text commit: open dropdown, Down to Korean (ko), Enter -> mock translation applied.
        SendMessage(0x014F, 1, 0, langCtrl.Hwnd)
        Sleep(20)
        SendMessage(0x0100, 0x28, 0, langCtrl.Hwnd)
        Sleep(20)
        SendMessage(0x0100, 0x0D, 0, langCtrl.Hwnd)
        Sleep(60)
        if !(translateCalls == 1 && lastTranslatedSource == "Hello OCR test" && editCtrl.Value == "mock:ko:Hello OCR test")
            return false

        ; Return to ORIGINAL, select "OCR" (indices 6..9), then switch to Korean (ko) -> selected-text translation applied.
        SendMessage(0x014F, 1, 0, langCtrl.Hwnd)
        Sleep(20)
        SendMessage(0x0100, 0x26, 0, langCtrl.Hwnd)
        Sleep(20)
        SendMessage(0x0100, 0x0D, 0, langCtrl.Hwnd)
        Sleep(40)
        if !(langCtrl.Text == "ORIGINAL" && editCtrl.Value == "Hello OCR test")
            return false

        SendMessage(0x00B1, 6, 9, editCtrl.Hwnd)
        Sleep(20)
        SendMessage(0x014F, 1, 0, langCtrl.Hwnd)
        Sleep(20)
        SendMessage(0x0100, 0x28, 0, langCtrl.Hwnd)
        Sleep(20)
        SendMessage(0x0100, 0x0D, 0, langCtrl.Hwnd)
        Sleep(60)
        if !(translateCalls == 2
            && lastTranslatedSource == "OCR"
            && editCtrl.Value == "mock:ko:OCR"
            && InStr(detailsCtrl.Value, "Selected text") > 0)
            return false

        ; Re-run local OCR on Polski (pl) without requiring translation consent; resets translation dropdown to ORIGINAL.
        TRANSLATE_CONSENT := false
        SendMessage(0x014F, 1, 0, ocrLangCtrl.Hwnd)
        Sleep(20)
        SendMessage(0x0100, 0x26, 0, ocrLangCtrl.Hwnd)
        Sleep(20)
        SendMessage(0x0100, 0x0D, 0, ocrLangCtrl.Hwnd)
        Sleep(60)
        if !(reOcrCalls == 1
            && lastReOcrLang == "pl-PL"
            && ocrLangCtrl.Text == "Polski (pl)"
            && editCtrl.Value == "Mock PL pl-PL"
            && langCtrl.Text == "ORIGINAL"
            && translateCalls == 2
            && InStr(detailsCtrl.Value, "pl-PL") > 0
            && !InStr(detailsCtrl.Value, "Selected text"))
            return false

        ; Single-line text with double spaces ("A  B") must remain untouched when Join Lines is clicked.
        ShowOcrResultPopup("A  B", "Windows OCR", "en-US", "", MockTranslate, 0, MockReOcr)
        gSingle := GuiFromHwnd(OcrResultPopupHwnd)
        if !IsObject(gSingle)
            return false
        editS := 0, joinS := 0
        for ctrl in gSingle {
            if (ctrl.Type == "Edit")
                editS := ctrl
            else if (ctrl.Type == "Button" && ctrl.Text == "Join Lines")
                joinS := ctrl
        }
        if (!IsObject(editS) || !IsObject(joinS))
            return false
        SendMessage(0x00F5, 0, 0, joinS.Hwnd)
        Sleep(25)
        if (editS.Value != "A  B" || joinS.Text != "Join Lines")
            return false

        ; Join Lines / Restore Lines toggle on multi-line OCR text.
        ShowOcrResultPopup("Line A`r`n`r`n  Line B", "Windows OCR", "en-US", "", MockTranslate, 0, MockReOcr)
        g2 := GuiFromHwnd(OcrResultPopupHwnd)
        if !IsObject(g2)
            return false
        edit2 := 0, join2 := 0
        for ctrl in g2 {
            if (ctrl.Type == "Edit")
                edit2 := ctrl
            else if (ctrl.Type == "Button" && ctrl.Text == "Join Lines")
                join2 := ctrl
        }
        if (!IsObject(edit2) || !IsObject(join2))
            return false
        SendMessage(0x00F5, 0, 0, join2.Hwnd) ; BM_CLICK -> Join Lines
        Sleep(30)
        if (edit2.Value != "Line A Line B" || join2.Text != "Restore Lines")
            return false
        SendMessage(0x00F5, 0, 0, join2.Hwnd) ; BM_CLICK -> Restore Lines
        Sleep(30)
        return (edit2.Value == "Line A`n`n  Line B" || edit2.Value == "Line A`r`n`r`n  Line B") && (join2.Text == "Join Lines")
    } finally {
        if (OcrResultPopupHwnd && WinExist("ahk_id " OcrResultPopupHwnd))
            try WinClose("ahk_id " OcrResultPopupHwnd)
        OcrResultPopupHwnd := oldHwnd
        TRANSLATE_CONSENT := oldConsent
        TEXT_TRANSLATE_MAX_CHARS := oldMaxChars
        MANUAL_LANG := oldManualLang
        OCR_ENGINE := oldOcrEngine
        OCR_LANGUAGES := oldOcrLangs
    }
}

CheckTopmostMsgBoxOptions() {
    g := Gui("-Caption +AlwaysOnTop +ToolWindow +OwnDialogs -DPIScale", "ProbeOwner")
    try {
        g.Show("x-2000 y-2000 w100 h50 NA")
        hwnd := g.Hwnd
        opts1 := BuildTopmostMsgBoxOptions("YesNo Icon! Default2", hwnd)
        if !(InStr(opts1, "YesNo Icon! Default2") && InStr(opts1, "0x40000") && InStr(opts1, "0x10000") && InStr(opts1, "Owner" hwnd))
            return false
        ; Combined bitmask 0x50010 already has MB_TOPMOST (0x40000) + MB_SETFOREGROUND (0x10000).
        opts2 := BuildTopmostMsgBoxOptions("0x50010 Owner0x999999 Owner123", hwnd)
        if (InStr(opts2, "0x40000") || InStr(opts2, "0x10000")
            || RegExMatch(opts2, "i)(?:^|\s)Owner(?:123|0x999999)(?:\s|$)")
            || !RegExMatch(opts2, "(?:^|\s)Owner" hwnd "(?:\s|$)"))
            return false
        ; Hidden owner must not be attached as Owner<hwnd>.
        g.Hide()
        optsHidden := BuildTopmostMsgBoxOptions("Icon!", hwnd)
        if InStr(optsHidden, "Owner" hwnd)
            return false
        return true
    } finally {
        try g.Destroy()
    }
}

CheckSelectAreaEarlyExits() {
    global CAPTURE_CANCELLED
    oldCancelled := IsSet(CAPTURE_CANCELLED) ? CAPTURE_CANCELLED : false
    try {
        CAPTURE_CANCELLED := true
        resEsc := SelectArea(false)
        CAPTURE_CANCELLED := false
        resNotPressed := SelectArea(false)
        return IsObject(resEsc) && resEsc.reason == "esc"
            && IsObject(resNotPressed) && resNotPressed.reason == "not_pressed"
    } finally {
        CAPTURE_CANCELLED := oldCancelled
    }
}

CheckOcrPopupLangMapping() {
    optsTess1 := GetOcrPopupLangOptions("pl-PL", "pol", "Tesseract")
    if (optsTess1.Length != 3 || GetOcrPopupLangIndex(optsTess1, "pol", "pl-PL", "Tesseract") != 2)
        return false

    optsTess2 := GetOcrPopupLangOptions("", "pol+eng", "Tesseract")
    if (optsTess2.Length != 3 || GetOcrPopupLangIndex(optsTess2, "pol+eng", "", "Tesseract") != 2)
        return false

    ; Missing kor in ko-KR,pl-PL,en-US yields pol+eng -> must select Polski (pl), not fallback Korean.
    optsTess3 := GetOcrPopupLangOptions("ko-KR,pl-PL,en-US", "pol+eng", "Tesseract")
    if (optsTess3.Length != 3 || GetOcrPopupLangIndex(optsTess3, "pol+eng", "ko-KR,pl-PL,en-US", "Tesseract") != 2)
        return false

    ; Distinct Chinese scripts sharing base language 'zh' must both be preserved and mapped accurately.
    optsZh := GetOcrPopupLangOptions("zh-Hans-CN,zh-Hant-TW", "chi_tra+chi_sim", "Tesseract")
    if (optsZh.Length != 5 || optsZh[4].code != "zh-Hans-CN" || optsZh[5].code != "zh-Hant-TW")
        return false
    if (GetOcrPopupLangIndex(optsZh, "chi_tra+chi_sim", "zh-Hans-CN,zh-Hant-TW", "Tesseract") != 5)
        return false

    optsCustom := GetOcrPopupLangOptions("ja-JP,en-US", "en-US", "Windows OCR")
    return (optsCustom.Length == 4
        && optsCustom[4].code == "ja-JP"
        && GetOcrPopupLangIndex(optsCustom, "en-US", "ja-JP,en-US", "Windows OCR") == 3)
}

CheckOcrAsyncEdgeCases() {
    global OcrResultPopupHwnd, OCR_EXTRACT_SEQ, OCR_ENGINE, OCR_LANGUAGES
    if !IsSet(OcrResultPopupHwnd)
        OcrResultPopupHwnd := 0
    if !IsSet(OCR_EXTRACT_SEQ)
        OCR_EXTRACT_SEQ := 0
    oldHwnd := OcrResultPopupHwnd
    oldSeq := OCR_EXTRACT_SEQ
    oldEngine := IsSet(OCR_ENGINE) ? OCR_ENGINE : "auto"
    oldLangs := IsSet(OCR_LANGUAGES) ? OCR_LANGUAGES : "ko-KR,en-US"
    OCR_ENGINE := "auto"
    OCR_LANGUAGES := "ko-KR,en-US"

    token := 0
    freshBmp := 0
    noLangBmp := 0
    tessMissingBmp := 0
    try {
        try DllCall("SetThreadDpiAwarenessContext", "ptr", -4, "ptr")
        token := Gdip_Startup()
        if !token
            return false

        OCR_EXTRACT_SEQ := 10
        staleBmp := Gdip_CreateBitmap(12, 12)
        freshBmp := Gdip_CreateBitmap(12, 12)
        noLangBmp := Gdip_CreateBitmap(12, 12)
        tessMissingBmp := Gdip_CreateBitmap(12, 12)
        if (!staleBmp || !freshBmp || !noLangBmp || !tessMissingBmp) {
            if staleBmp
                try Gdip_DisposeImage(staleBmp)
            return false
        }

        spyCalls := 0
        lastShownText := ""
        lastShownWarn := ""
        SpyShow(txt, eng, lang, warn, bmp, cfgLangs) {
            spyCalls++
            lastShownText := txt
            lastShownWarn := warn
            if (bmp == freshBmp)
                freshBmp := 0
            else if (bmp == noLangBmp)
                noLangBmp := 0
            else if (bmp == tessMissingBmp)
                tessMissingBmp := 0
            if bmp
                try Gdip_DisposeImage(bmp)
        }

        if ApplyClipOcrExtractionResult(9, { ok: true, engine: "RapidOCR", language: "ko", text: "stale", error: "" }, "ko-KR", staleBmp, SpyShow)
            return false
        if (spyCalls != 0)
            return false

        if !ApplyClipOcrExtractionResult(10, { ok: true, engine: "Windows OCR", language: "pl", text: "fresh", error: "" }, "pl-PL", freshBmp, SpyShow)
            return false
        if (spyCalls != 1 || lastShownText != "fresh")
            return false

        if !ApplyClipOcrExtractionResult(10, { ok: false, engine: "RapidOCR", language: "ko-KR", text: "", error: "NO_LANGUAGE: RapidOCR model for requested language is not installed.", noText: false }, "ko-KR,en-US", noLangBmp, SpyShow)
            return false
        if (spyCalls != 2 || lastShownText != "" || !InStr(lastShownWarn, "Selected OCR language unavailable"))
            return false

        if !ApplyClipOcrExtractionResult(10, { ok: false, engine: "Tesseract", language: "", text: "", error: "Requested Tesseract language data is missing.", noText: false }, "ko-KR,en-US", tessMissingBmp, SpyShow)
            return false
        if (spyCalls != 3 || lastShownText != "" || !InStr(lastShownWarn, "Selected OCR language unavailable"))
            return false

        liveBmp := Gdip_CreateBitmap(20, 10)
        if !liveBmp
            return false
        midFlightClosed := false
        midFlightCancelFlagged := false
        CloseMidFlightReOcr(langCode, cancelToken := 0) {
            if (OcrResultPopupHwnd && WinExist("ahk_id " OcrResultPopupHwnd)) {
                WinClose("ahk_id " OcrResultPopupHwnd)
                midFlightClosed := true
            }
            if (IsObject(cancelToken) && cancelToken.HasProp("cancelled") && cancelToken.cancelled)
                midFlightCancelFlagged := true
            return { ok: true, engine: "Windows OCR", language: langCode, text: "late", error: "" }
        }
        ShowOcrResultPopup("init", "RapidOCR", "ko", "", 0, liveBmp, CloseMidFlightReOcr, "ko-KR,en-US")
        popupId := OcrResultPopupHwnd
        if (!popupId || !WinExist("ahk_id " popupId))
            return false

        g := GuiFromHwnd(popupId)
        ocrLangCtrl := 0
        for ctrl in g {
            if (ctrl.Type == "DDL") {
                ocrLangCtrl := ctrl
                break
            }
        }
        if !IsObject(ocrLangCtrl)
            return false

        SendMessage(0x014F, 1, 0, ocrLangCtrl.Hwnd)
        Sleep(20)
        SendMessage(0x0100, 0x28, 0, ocrLangCtrl.Hwnd)
        Sleep(20)
        SendMessage(0x0100, 0x0D, 0, ocrLangCtrl.Hwnd)
        Sleep(80)
        return midFlightClosed && midFlightCancelFlagged && (!OcrResultPopupHwnd || !WinExist("ahk_id " popupId))
    } finally {
        if (OcrResultPopupHwnd && WinExist("ahk_id " OcrResultPopupHwnd))
            try WinClose("ahk_id " OcrResultPopupHwnd)
        if freshBmp
            try Gdip_DisposeImage(freshBmp)
        if noLangBmp
            try Gdip_DisposeImage(noLangBmp)
        if tessMissingBmp
            try Gdip_DisposeImage(tessMissingBmp)
        if token
            try Gdip_Shutdown(token)
        OcrResultPopupHwnd := oldHwnd
        OCR_EXTRACT_SEQ := oldSeq
        OCR_ENGINE := oldEngine
        OCR_LANGUAGES := oldLangs
    }
}

CheckOcrLazyInputIsolation() {
    global ACTIVE_OCR_JOBS
    rawCalls := 0
    procCalls := 0
    tiffCalls := 0
    FailRaw(*) {
        rawCalls++
        throw Error("raw prep failed")
    }
    FailProc(*) {
        procCalls++
        throw Error("proc prep failed")
    }
    MockTiff(*) {
        tiffCalls++
        return "C:\nonexistent\sample_multipage.tif"
    }
    provider := { GetRawPath: FailRaw, GetProcessedPath: FailProc, GetTesseractPath: MockTiff }

    preCancelled := { cancelled: true }
    cancelledRes := RunLocalOcr(provider, "auto", "ko-KR", "", preCancelled)
    if (cancelledRes.ok || !cancelledRes.HasProp("cancelled") || !cancelledRes.cancelled || rawCalls != 0 || procCalls != 0)
        return false

    if (ResolveOcrInputPath(provider, "", "tesseract") != "C:\nonexistent\sample_multipage.tif"
        || tiffCalls != 1 || rawCalls != 0 || procCalls != 0)
        return false

    winOnly := RunLocalOcr(provider, "windows", "ko-KR")
    if (winOnly.ok || rawCalls != 0 || procCalls != 1 || !InStr(winOnly.error, "proc prep failed"))
        return false

    rawCalls := 0
    procCalls := 0
    autoUnknown := RunLocalOcr(provider, "auto", "xx-XX")
    if (autoUnknown.ok || rawCalls != 0 || procCalls < 1 || !InStr(autoUnknown.error, "proc prep failed"))
        return false

    jobExit := 0
    RunOcrProcessHidden(A_ComSpec " /c exit 42", &jobExit)
    if (jobExit != 42 || ACTIVE_OCR_JOBS.Count != 0)
        return false

    timedOut := false
    try {
        RunOcrProcessHidden(A_WinDir "\System32\PING.EXE -n 6 127.0.0.1", &jobExit, 200)
    } catch as e {
        timedOut := InStr(e.Message, "timed out") > 0
    }
    if (!timedOut || ACTIVE_OCR_JOBS.Count != 0)
        return false

    asyncCancel := { cancelled: false }
    cancelledMidFlight := false
    SetTimer(() => (asyncCancel.cancelled := true), -100)
    try {
        RunOcrProcessHidden(A_WinDir "\System32\PING.EXE -n 6 127.0.0.1", &jobExit, 5000, asyncCancel)
    } catch as e {
        cancelledMidFlight := InStr(e.Message, "OCR cancelled") > 0
    }
    if (!cancelledMidFlight || ACTIVE_OCR_JOBS.Count != 0)
        return false

    tmpRoot := A_Temp "\clipocr_hc_rapid_" A_TickCount "_" DllCall("GetCurrentProcessId")
    try {
        dirLatin := tmpRoot "\latin"
        dirKo := tmpRoot "\korean"
        DirCreate(dirLatin "\python")
        DirCreate(dirLatin "\models")
        DirCreate(dirKo "\python")
        DirCreate(dirKo "\models")
        FileAppend("", dirLatin "\python\python.exe")
        FileAppend("", dirLatin "\models\ch_PP-OCRv5_det_mobile.onnx")
        FileAppend("", dirLatin "\models\latin_PP-OCRv5_rec_mobile.onnx")
        FileAppend("", dirKo "\python\python.exe")
        FileAppend("", dirKo "\models\ch_PP-OCRv5_det_mobile.onnx")
        FileAppend("", dirKo "\models\korean_PP-OCRv5_rec_mobile.onnx")

        koFirst := FindPortableRapidOcr("ko-KR,en-US", [dirLatin, dirKo])
        plFirst := FindPortableRapidOcr("pl-PL,ko-KR", [dirLatin, dirKo])
        if (!IsObject(koFirst) || koFirst.root != dirKo || !IsObject(plFirst) || plFirst.root != dirLatin)
            return false
    } finally {
        try DirDelete(tmpRoot, true)
    }
    return true
}

CheckOcrInputPreprocessing() {
    token := 0
    bitmaps := []
    graphicsList := []
    brushes := []
    TrackBmp(bmp) {
        if bmp
            bitmaps.Push(bmp)
        return bmp
    }
    TrackGfx(gfx) {
        if gfx
            graphicsList.Push(gfx)
        return gfx
    }
    TrackBrush(brush) {
        if brush
            brushes.Push(brush)
        return brush
    }
    try {
        token := Gdip_Startup()
        if !token
            return false

        bmp1 := TrackBmp(Gdip_CreateBitmap(200, 60))
        g1 := TrackGfx(Gdip_GraphicsFromImage(bmp1))
        if (!bmp1 || !g1)
            return false
        Gdip_SetCompositingMode(g1, 1)
        Gdip_GraphicsClear(g1, 0xFF1E1E1E)
        edge1 := 0
        if (!DetectOcrUniformEdgeColor(bmp1, &edge1) || edge1 != 0xFF1E1E1E)
            return false
        out1 := TrackBmp(CreateOcrInputBitmap(bmp1, 2600))
        if (!out1 || Gdip_GetImageWidth(out1) != 440 || Gdip_GetImageHeight(out1) != 160
            || Gdip_GetPixel(out1, 0, 0) != 0xFF1E1E1E || Gdip_GetPixel(out1, 220, 80) != 0xFF1E1E1E)
            return false
        raw1 := TrackBmp(CreateOcrRawBitmap(bmp1, 2600))
        if (!raw1 || raw1 == bmp1 || Gdip_GetImageWidth(raw1) != 200 || Gdip_GetImageHeight(raw1) != 60
            || Gdip_GetPixel(raw1, 0, 0) != 0xFF1E1E1E)
            return false

        bmp2 := TrackBmp(Gdip_CreateBitmap(200, 60))
        g2 := TrackGfx(Gdip_GraphicsFromImage(bmp2))
        bBlack := TrackBrush(Gdip_BrushCreateSolid(0xFF000000))
        bWhite := TrackBrush(Gdip_BrushCreateSolid(0xFFFFFFFF))
        if (!bmp2 || !g2 || !bBlack || !bWhite)
            return false
        Gdip_SetCompositingMode(g2, 1)
        Gdip_FillRectangle(g2, bBlack, 0, 0, 100, 60)
        Gdip_FillRectangle(g2, bWhite, 100, 0, 100, 60)
        edge2 := 0
        if DetectOcrUniformEdgeColor(bmp2, &edge2)
            return false
        out2 := TrackBmp(CreateOcrInputBitmap(bmp2, 2600))
        if (!out2 || Gdip_GetImageWidth(out2) != 400 || Gdip_GetImageHeight(out2) != 120
            || Gdip_GetPixel(out2, 0, 60) != 0xFF000000 || Gdip_GetPixel(out2, 399, 60) != 0xFFFFFFFF)
            return false
        r199 := (Gdip_GetPixel(out2, 199, 60) >> 16) & 0xFF
        r200 := (Gdip_GetPixel(out2, 200, 60) >> 16) & 0xFF
        if (r199 >= 100 || r200 <= 155 || Abs((r199 + r200) - 255) > 4)
            return false

        bmp3 := TrackBmp(Gdip_CreateBitmap(1000, 800))
        g3 := TrackGfx(Gdip_GraphicsFromImage(bmp3))
        if (!bmp3 || !g3)
            return false
        Gdip_SetCompositingMode(g3, 1)
        Gdip_GraphicsClear(g3, 0xFFFFFFFF)
        out3 := TrackBmp(CreateOcrInputBitmap(bmp3, 2600))
        if (!out3 || Gdip_GetImageWidth(out3) != 1040 || Gdip_GetImageHeight(out3) != 840)
            return false

        bmp4 := TrackBmp(Gdip_CreateBitmap(100, 50))
        g4 := TrackGfx(Gdip_GraphicsFromImage(bmp4))
        if (!bmp4 || !g4)
            return false
        Gdip_SetCompositingMode(g4, 1)
        Gdip_GraphicsClear(g4, 0xFFFFFFFF)
        out4 := TrackBmp(CreateOcrInputBitmap(bmp4, 210.5))
        if (!out4 || Gdip_GetImageWidth(out4) != 210 || Gdip_GetImageHeight(out4) != 110)
            return false

        bmp5 := TrackBmp(Gdip_CreateBitmap(300, 150))
        g5 := TrackGfx(Gdip_GraphicsFromImage(bmp5))
        if (!bmp5 || !g5)
            return false
        Gdip_SetCompositingMode(g5, 1)
        Gdip_GraphicsClear(g5, 0xFFFFFFFF)
        out5 := TrackBmp(CreateOcrInputBitmap(bmp5, 100))
        if (!out5 || Gdip_GetImageWidth(out5) != 100 || Gdip_GetImageHeight(out5) != 50)
            return false
        raw5 := TrackBmp(CreateOcrRawBitmap(bmp5, 100))
        if (!raw5 || Gdip_GetImageWidth(raw5) != 100 || Gdip_GetImageHeight(raw5) != 50)
            return false

        bmp6 := TrackBmp(Gdip_CreateBitmap(40, 20))
        g6 := TrackGfx(Gdip_GraphicsFromImage(bmp6))
        if (!bmp6 || !g6)
            return false
        Gdip_SetCompositingMode(g6, 1)
        Gdip_GraphicsClear(g6, 0x00000000)
        edge6 := 0
        if DetectOcrUniformEdgeColor(bmp6, &edge6)
            return false
        out6 := TrackBmp(CreateOcrInputBitmap(bmp6, 2600))
        if (!out6 || Gdip_GetImageWidth(out6) != 80 || Gdip_GetImageHeight(out6) != 40
            || Gdip_GetPixel(out6, 0, 0) != 0 || Gdip_GetPixel(out6, 40, 20) != 0)
            return false

        bmpSemi := TrackBmp(Gdip_CreateBitmap(100, 50))
        gSemi := TrackGfx(Gdip_GraphicsFromImage(bmpSemi))
        bSemi := TrackBrush(Gdip_BrushCreateSolid(0x80000000))
        if (!bmpSemi || !gSemi || !bSemi)
            return false
        Gdip_SetCompositingMode(gSemi, 1)
        Gdip_GraphicsClear(gSemi, 0xFFFFFFFF)
        Gdip_FillRectangle(gSemi, bSemi, 25, 10, 50, 30)
        outSemi := TrackBmp(CreateOcrInputBitmap(bmpSemi, 2600))
        if (!outSemi || Gdip_GetImageWidth(outSemi) != 240 || Gdip_GetImageHeight(outSemi) != 140
            || Gdip_GetPixel(outSemi, 0, 0) != 0xFFFFFFFF || Gdip_GetPixel(outSemi, 120, 70) != 0x80000000)
            return false

        bmp7 := TrackBmp(Gdip_CreateBitmap(1000, 800))
        g7 := TrackGfx(Gdip_GraphicsFromImage(bmp7))
        if (!bmp7 || !g7)
            return false
        Gdip_SetCompositingMode(g7, 1)
        Gdip_FillRectangle(g7, bBlack, 0, 0, 500, 800)
        Gdip_FillRectangle(g7, bWhite, 500, 0, 500, 800)
        Gdip_SetPixel(bmp7, 500, 400, 0x01ABCDEF)
        edge7 := 0
        if DetectOcrUniformEdgeColor(bmp7, &edge7)
            return false
        out7 := TrackBmp(CreateOcrInputBitmap(bmp7, 2600))
        return (out7 && out7 != bmp7 && Gdip_GetImageWidth(out7) == 1000 && Gdip_GetImageHeight(out7) == 800
            && Gdip_GetPixel(out7, 0, 0) == 0xFF000000 && Gdip_GetPixel(out7, 999, 799) == 0xFFFFFFFF
            && Gdip_GetPixel(out7, 500, 400) == 0x01ABCDEF)
    } finally {
        for _, brush in brushes
            try Gdip_DeleteBrush(brush)
        for _, gfx in graphicsList
            try Gdip_DeleteGraphics(gfx)
        for _, bmp in bitmaps
            try Gdip_DisposeImage(bmp)
        if token
            try Gdip_Shutdown(token)
    }
}

CheckAnnotationTools() {
    global ClipWins, WINDOW_BORDER_WIDTH, WINDOW_BORDER_COLOR, UNDO_MAX, MINI_SIZE, MINI_OPACITY
    if !IsSet(MINI_SIZE)
        MINI_SIZE := 80
    if !IsSet(MINI_OPACITY)
        MINI_OPACITY := 128
    oldBorderW := IsSet(WINDOW_BORDER_WIDTH) ? WINDOW_BORDER_WIDTH : 1
    oldBorderColor := IsSet(WINDOW_BORDER_COLOR) ? WINDOW_BORDER_COLOR : "000000"
    oldUndoMax := IsSet(UNDO_MAX) ? UNDO_MAX : 5
    if !IsSet(ClipWins)
        ClipWins := Map()
    WINDOW_BORDER_WIDTH := 1
    WINDOW_BORDER_COLOR := "000000"
    UNDO_MAX := 5

    token := 0
    clipHwnd := 0
    bitmaps := []
    graphicsList := []
    brushes := []
    TrackBmp(bmp) {
        if bmp
            bitmaps.Push(bmp)
        return bmp
    }
    TrackGfx(gfx) {
        if gfx
            graphicsList.Push(gfx)
        return gfx
    }
    TrackBrush(brush) {
        if brush
            brushes.Push(brush)
        return brush
    }
    try {
        token := Gdip_Startup()
        if !token
            return false

        bmpNum := TrackBmp(Gdip_CreateBitmap(100, 100))
        gNum := TrackGfx(Gdip_GraphicsFromImage(bmpNum))
        bWhite := TrackBrush(Gdip_BrushCreateSolid(0xFFFFFFFF))
        bRed := TrackBrush(Gdip_BrushCreateSolid(0xFFFF0000))
        bBlue := TrackBrush(Gdip_BrushCreateSolid(0xFF0000FF))
        if (!bmpNum || !gNum || !bWhite || !bRed || !bBlue)
            return false

        Gdip_SetCompositingMode(gNum, 1)
        Gdip_FillRectangle(gNum, bWhite, 0, 0, 100, 100)
        Gdip_SetCompositingMode(gNum, 0)
        Gdip_SetSmoothingMode(gNum, 4)
        Gdip_FillEllipse(gNum, bRed, 35, 35, 30, 30)
        Gdip_SetSmoothingMode(gNum, 0)
        numStatus := Gdip_TextToGraphics(gNum, "1", "x35 y35 cFFFFFFFF s13 Bold Center vCenter", "Arial", 30, 30)
        if (numStatus != 0)
            return false

        foundWhiteCenter := false
        foundRedRing := false
        loop 17 {
            yy := 42 + A_Index - 1
            loop 17 {
                xx := 42 + A_Index - 1
                if (Gdip_GetPixel(bmpNum, xx, yy) == 0xFFFFFFFF) {
                    foundWhiteCenter := true
                    break 2
                }
            }
        }
        loop 6 {
            if (Gdip_GetPixel(bmpNum, 37 + A_Index - 1, 50) == 0xFFFF0000) {
                foundRedRing := true
                break
            }
        }
        if (!foundWhiteCenter || !foundRedRing)
            return false

        bmpMos := TrackBmp(Gdip_CreateBitmap(120, 60))
        gMos := TrackGfx(Gdip_GraphicsFromImage(bmpMos))
        bBlack := TrackBrush(Gdip_BrushCreateSolid(0xFF000000))
        if (!bmpMos || !gMos || !bBlack)
            return false
        Gdip_SetCompositingMode(gMos, 1)
        Gdip_FillRectangle(gMos, bWhite, 0, 0, 120, 60)
        Gdip_FillRectangle(gMos, bBlue, 9, 9, 1, 1)
        Gdip_FillRectangle(gMos, bBlue, 110, 50, 1, 1)
        loop 10 {
            by := 10 + (A_Index - 1) * 2
            loop 20 {
                bx := 10 + (A_Index - 1) * 2
                if Mod(A_Index + ((by - 10) // 2), 2) == 0
                    Gdip_FillRectangle(gMos, bBlack, bx, by, 2, 2)
            }
        }
        Gdip_SetCompositingMode(gMos, 0)

        ApplyMosaicRegion(gMos, bmpMos, 10, 10, 40, 20)
        alphaCorrupted := 0
        grayAveraged := 0
        loop 20 {
            yy := 10 + A_Index - 1
            loop 40 {
                xx := 10 + A_Index - 1
                px := Gdip_GetPixel(bmpMos, xx, yy)
                if (((px >> 24) & 0xFF) < 255)
                    alphaCorrupted++
                if (px != 0xFFFFFFFF && px != 0xFF000000)
                    grayAveraged++
            }
        }
        block00 := Gdip_GetPixel(bmpMos, 10, 10)
        blockConsistent := true
        loop 4 {
            dy := A_Index - 1
            loop 4 {
                dx := A_Index - 1
                if (Gdip_GetPixel(bmpMos, 10 + dx, 10 + dy) != block00) {
                    blockConsistent := false
                    break 2
                }
            }
        }
        if (alphaCorrupted != 0 || grayAveraged == 0 || !blockConsistent)
            return false
        if (Gdip_GetPixel(bmpMos, 9, 9) != 0xFF0000FF || Gdip_GetPixel(bmpMos, 110, 50) != 0xFF0000FF)
            return false

        ApplyMosaicRegion(gMos, bmpMos, 10, 10, 80, 12)
        loop 12 {
            yy := 10 + A_Index - 1
            loop 80 {
                xx := 10 + A_Index - 1
                if (((Gdip_GetPixel(bmpMos, xx, yy) >> 24) & 0xFF) < 255)
                    return false
            }
        }

        pt100 := MapScreenPointToBitmap(150, 220, 100, 200, 200, 100, 200, 100)
        if (pt100.x != 50 || pt100.y != 20)
            return false
        rc150 := MapScreenRectToBitmap(130, 215, 90, 60, 100, 200, 300, 150, 200, 100)
        if (rc150.x != 20 || rc150.y != 10 || rc150.w != 60 || rc150.h != 40)
            return false
        ptEdge := MapScreenPointToBitmap(399, 249, 100, 100, 300, 150, 100, 50)
        if (ptEdge.x != 99 || ptEdge.y != 49)
            return false
        pt200 := MapScreenPointToBitmap(250, 250, 100, 100, 400, 400, 200, 200)
        if (pt200.x != 75 || pt200.y != 75)
            return false

        initClip := Gdip_CreateBitmap(40, 40)
        gInit := initClip ? Gdip_GraphicsFromImage(initClip) : 0
        bInit := TrackBrush(Gdip_BrushCreateSolid(0xFF112233))
        if (!initClip || !gInit || !bInit) {
            if gInit
                try Gdip_DeleteGraphics(gInit)
            if initClip
                try Gdip_DisposeImage(initClip)
            return false
        }
        Gdip_SetCompositingMode(gInit, 1)
        Gdip_FillRectangle(gInit, bInit, 0, 0, 40, 40)
        Gdip_DeleteGraphics(gInit)
        clipHwnd := CreateClipWin(initClip, 50, 50)
        if !clipHwnd {
            try Gdip_DisposeImage(initClip)
            return false
        }
        try {
            info := ClipWins[clipHwnd]
            realPicCtrl := info.picCtrl
            failCtrl := {}
            failCtrl.DefineProp("Value", { Set: (*) => ThrowSimulatedUiError() })
            ThrowSimulatedUiError() {
                throw Error("simulated UI error")
            }

            failCommitBmp := Gdip_CreateBitmap(40, 40)
            if !failCommitBmp
                return false
            try {
                info.picCtrl := failCtrl
                failedRollback := false
                try {
                    CommitClipBitmapUpdate(info, failCommitBmp, true, 2)
                } catch as e {
                    failedRollback := InStr(e.Message, "simulated UI error") > 0
                } finally {
                    info.picCtrl := realPicCtrl
                }
            } finally {
                try Gdip_DisposeImage(failCommitBmp)
            }
            if (!failedRollback || info.pBitmap != initClip || info.AnnotSeq != 1 || info.UndoStack.Length != 0 || info.UndoSeqStack.Length != 0)
                return false

            staleBmp := Gdip_CreateBitmap(40, 40)
            if !staleBmp
                return false
            try {
                staleRejected := false
                try {
                    CommitClipBitmapUpdate(info, staleBmp, true, 2, info.bitmapRevision + 99)
                } catch as e {
                    staleRejected := InStr(e.Message, "Clip image changed") > 0
                }
            } finally {
                try Gdip_DisposeImage(staleBmp)
            }
            if (!staleRejected || info.pBitmap != initClip || info.AnnotSeq != 1 || info.UndoStack.Length != 0)
                return false

            nextClip := Gdip_CreateBitmap(40, 40)
            gNext := nextClip ? Gdip_GraphicsFromImage(nextClip) : 0
            if (!nextClip || !gNext) {
                if nextClip
                    try Gdip_DisposeImage(nextClip)
                return false
            }
            Gdip_SetCompositingMode(gNext, 1)
            Gdip_FillRectangle(gNext, bRed, 0, 0, 40, 40)
            Gdip_DeleteGraphics(gNext)
            CommitClipBitmapUpdate(info, nextClip, true, 2, info.bitmapRevision)
            if (info.pBitmap != nextClip || info.AnnotSeq != 2 || info.UndoStack.Length != 1 || info.UndoSeqStack.Length != 1 || info.bitmapRevision != 1)
                return false

            info.picCtrl := failCtrl
            failedUndo := false
            try {
                SCW_Undo(clipHwnd)
            } catch as e {
                failedUndo := InStr(e.Message, "simulated UI error") > 0
            } finally {
                info.picCtrl := realPicCtrl
            }
            if (!failedUndo || info.pBitmap != nextClip || info.AnnotSeq != 2 || info.UndoStack.Length != 1 || info.UndoSeqStack.Length != 1 || info.bitmapRevision != 1)
                return false

            SCW_Undo(clipHwnd)
            if !(info.pBitmap == initClip && info.AnnotSeq == 1 && info.UndoStack.Length == 0 && info.UndoSeqStack.Length == 0
                && info.RedoStack.Length == 1 && info.RedoSeqStack.Length == 1
                && info.bitmapRevision == 2 && Gdip_GetPixel(info.pBitmap, 10, 10) == 0xFF112233)
                return false

            ; Failed redo must roll back without corrupting either stack.
            info.picCtrl := failCtrl
            failedRedo := false
            try {
                SCW_Redo(clipHwnd)
            } catch as e {
                failedRedo := InStr(e.Message, "simulated UI error") > 0
            } finally {
                info.picCtrl := realPicCtrl
            }
            if (!failedRedo || info.pBitmap != initClip || info.AnnotSeq != 1 || info.UndoStack.Length != 0 || info.RedoStack.Length != 1)
                return false

            SCW_Redo(clipHwnd)
            if !(info.pBitmap == nextClip && info.AnnotSeq == 2 && info.UndoStack.Length == 1 && info.UndoSeqStack.Length == 1
                && info.RedoStack.Length == 0 && info.RedoSeqStack.Length == 0
                && info.bitmapRevision == 3 && Gdip_GetPixel(info.pBitmap, 10, 10) == 0xFFFF0000)
                return false

            ; Undo followed by a new commit must clear the redo stack.
            SCW_Undo(clipHwnd)
            if (info.RedoStack.Length != 1)
                return false
            thirdClip := Gdip_CreateBitmap(40, 40)
            gThird := thirdClip ? Gdip_GraphicsFromImage(thirdClip) : 0
            if (!thirdClip || !gThird) {
                if thirdClip
                    try Gdip_DisposeImage(thirdClip)
                return false
            }
            Gdip_SetCompositingMode(gThird, 1)
            Gdip_FillRectangle(gThird, bRed, 0, 0, 40, 40)
            Gdip_DeleteGraphics(gThird)
            CommitClipBitmapUpdate(info, thirdClip, true, 3, info.bitmapRevision)
            if !(info.pBitmap == thirdClip && info.AnnotSeq == 3 && info.UndoStack.Length == 1 && info.RedoStack.Length == 0 && info.RedoSeqStack.Length == 0)
                return false

            ; Zoom and opacity clamp/display helpers + minimize/restore state preservation.
            if (ClampClipScalePct(10) != 50 || ClampClipScalePct(250) != 200 || ClampClipScalePct(115) != 120
                || ClampClipOpacityPct(5) != 30 || ClampClipOpacityPct(140) != 100 || ClampClipOpacityPct(64) != 60)
                return false
            disp150 := GetClipDisplaySize(100, 80, 150)
            dispNarrow := GetClipDisplaySize(10, 200, 50)
            dispUp13 := GetClipDisplaySize(13, 200, 110)
            if (disp150.w != 150 || disp150.h != 120 || dispNarrow.w != 10 || dispNarrow.h != 200
                || !dispNarrow.clampedAtMin || dispNarrow.actualPct != 100
                || dispUp13.clampedAtMin || dispUp13.actualPct != 110)
                return false
            if (!SCW_AdjustZoom(20, clipHwnd) || info.scalePct != 120)
                return false
            if (!SCW_AdjustOpacity(-30, clipHwnd) || info.opacityPct != 70)
                return false
            MinimizeClipWin(clipHwnd, info)
            if (!info.IsMinimized || SCW_AdjustZoom(10, clipHwnd) || SCW_AdjustOpacity(-10, clipHwnd))
                return false
            RestoreClipWin(clipHwnd, info)
            if (info.IsMinimized || info.scalePct != 120 || info.opacityPct != 70)
                return false

            ; Updating bitmap while zoomed to 50% must keep the native 40x40 HBITMAP intact (no downscale blur).
            if (!SCW_AdjustZoom(-70, clipHwnd) || info.scalePct != 50)
                return false
            SCW_Undo(clipHwnd)
            info.picCtrl.GetPos(, , &zoomPicW, &zoomPicH)
            hStoredBmp := SendMessage(0x0173, 0, 0, info.picCtrl.Hwnd) ; STM_GETIMAGE IMAGE_BITMAP
            bmInfo := Buffer(32, 0)
            if (!hStoredBmp || !DllCall("GetObjectW", "Ptr", hStoredBmp, "Int", 32, "Ptr", bmInfo.Ptr))
                return false
            if (zoomPicW != 20 || zoomPicH != 20 || NumGet(bmInfo, 4, "Int") != 40 || NumGet(bmInfo, 8, "Int") != 40)
                return false

            ; Toolbar GUI reuse across hide/show, 12-button specs (incl. Text), active-tool highlight, Undo/Redo gray state, and Number sticky toggle.
            global CLIP_TOOLBAR_GUI, CLIP_TOOLBAR_HWND, CLIP_TOOLBAR_TARGET_HWND, CLIP_TOOLBAR_BTNS
            global ANNOTATION_MODE, ANNOTATION_TARGET_HWND, ANNOTATION_STICKY
            specs := GetClipToolbarButtonSpecs()
            if (specs.Length != 12)
                return false
            hasRed := false, hasYellow := false, hasGreen := false, hasNumber := false, hasText := false
            for _, sp in specs {
                if (sp.tip == "" || sp.col == "")
                    return false
                if (sp.act == "Red")
                    hasRed := true
                else if (sp.act == "Yellow")
                    hasYellow := true
                else if (sp.act == "Green")
                    hasGreen := true
                else if (sp.act == "Number")
                    hasNumber := true
                else if (sp.act == "Text")
                    hasText := true
            }
            if !(hasRed && hasYellow && hasGreen && hasNumber && hasText)
                return false

            FindToolbarBtn(actName) {
                for _, bInfo in CLIP_TOOLBAR_BTNS {
                    if (bInfo.act == actName)
                        return bInfo
                }
                return 0
            }

            ; Query real Win32 Static control text & background COLORREFs via WM_CTLCOLORSTATIC (0x0138).
            CheckToolbarBtnColors(tbHwnd, ctrlObj, expectedBgHex, expectedTextHex) {
                hdc := DllCall("Gdi32\CreateCompatibleDC", "Ptr", 0, "Ptr")
                if !hdc
                    return false
                try {
                    SendMessage(0x0138, hdc, ctrlObj.Hwnd, tbHwnd)
                    actualText := DllCall("Gdi32\GetTextColor", "Ptr", hdc, "UInt")
                    actualBg := DllCall("Gdi32\GetBkColor", "Ptr", hdc, "UInt")
                    return actualBg == HexColorToColorRef(expectedBgHex)
                        && actualText == HexColorToColorRef(expectedTextHex)
                } finally {
                    DllCall("Gdi32\DeleteDC", "Ptr", hdc)
                }
            }

            tb1 := EnsureClipToolbarGui()
            tbHwnd1 := tb1.Hwnd
            btnNum := FindToolbarBtn("Number")
            btnText := FindToolbarBtn("Text")
            btnUndo := FindToolbarBtn("undo")
            btnRedo := FindToolbarBtn("redo")
            if (CLIP_TOOLBAR_BTNS.Count != 12 || !IsObject(btnNum) || !IsObject(btnText) || !IsObject(btnUndo) || !IsObject(btnRedo))
                return false
            CLIP_TOOLBAR_TARGET_HWND := clipHwnd
            UpdateClipToolbarState()
            ; After SCW_Undo above, UndoStack is empty (gray) and RedoStack has 1 item (white).
            if (!CheckToolbarBtnColors(tbHwnd1, btnUndo.ctrl, "2D2D35", "52525B")
                || !CheckToolbarBtnColors(tbHwnd1, btnRedo.ctrl, "2D2D35", "FFFFFF"))
                return false
            ; Sticky Number toggle ON -> vivid blue highlight; click stamps a pin (enables Undo, disables Redo) while keeping sticky mode active.
            HandleClipToolbarAction("Number")
            if !(ANNOTATION_STICKY && ANNOTATION_MODE == "Number" && ANNOTATION_TARGET_HWND == clipHwnd
                && CheckToolbarBtnColors(tbHwnd1, btnNum.ctrl, "1D4ED8", "FFFFFF"))
                return false
            seqBeforeStamp := info.AnnotSeq
            WM_LBUTTONDOWN(0, 0, 0x0201, clipHwnd)
            if !(ANNOTATION_STICKY && ANNOTATION_MODE == "Number" && ANNOTATION_TARGET_HWND == clipHwnd
                && info.AnnotSeq == seqBeforeStamp + 1
                && CheckToolbarBtnColors(tbHwnd1, btnUndo.ctrl, "2D2D35", "FFFFFF")
                && CheckToolbarBtnColors(tbHwnd1, btnRedo.ctrl, "2D2D35", "52525B"))
                return false
            ; Undo/redo actions preserve sticky Number mode and flip Undo/Redo gray states accurately.
            HandleClipToolbarAction("undo")
            if !(ANNOTATION_STICKY && ANNOTATION_MODE == "Number" && info.AnnotSeq == seqBeforeStamp
                && CheckToolbarBtnColors(tbHwnd1, btnUndo.ctrl, "2D2D35", "52525B")
                && CheckToolbarBtnColors(tbHwnd1, btnRedo.ctrl, "2D2D35", "FFFFFF"))
                return false
            HandleClipToolbarAction("redo")
            if !(ANNOTATION_STICKY && ANNOTATION_MODE == "Number" && info.AnnotSeq == seqBeforeStamp + 1
                && CheckToolbarBtnColors(tbHwnd1, btnUndo.ctrl, "2D2D35", "FFFFFF")
                && CheckToolbarBtnColors(tbHwnd1, btnRedo.ctrl, "2D2D35", "52525B"))
                return false
            ; Esc (SCW_CloseWin) clears annotation mode without closing the clip window and restores idle button state.
            SCW_CloseWin(clipHwnd)
            if (ANNOTATION_STICKY || ANNOTATION_MODE != "" || !ClipWins.Has(clipHwnd)
                || !CheckToolbarBtnColors(tbHwnd1, btnNum.ctrl, "2D2D35", "38BDF8"))
                return false
            ; Re-clicking Number toggles OFF via ClearAnnotationMode.
            HandleClipToolbarAction("Number")
            HandleClipToolbarAction("Number")
            if (ANNOTATION_STICKY || ANNOTATION_MODE != "" || ANNOTATION_TARGET_HWND != 0)
                return false
            ; Switching from Number to Text / Red / Yellow keeps sticky continuous mode with deep navy highlight and clears previous button.
            global ANNOTATION_MODAL_OWNER_HWND
            btnRed := FindToolbarBtn("Red")
            btnYellow := FindToolbarBtn("Yellow")
            if (!IsObject(btnRed) || !IsObject(btnYellow))
                return false
            HandleClipToolbarAction("Number")
            HandleClipToolbarAction("Text")
            if (!ANNOTATION_STICKY || ANNOTATION_MODE != "Text" || ANNOTATION_TARGET_HWND != clipHwnd
                || !CheckToolbarBtnColors(tbHwnd1, btnText.ctrl, "1E3A8A", "C084FC")
                || !CheckToolbarBtnColors(tbHwnd1, btnNum.ctrl, "2D2D35", "38BDF8"))
                return false
            ; Modal InputBox guard: WM_ACTIVATE(0) keeps sticky Text mode ONLY when focus moves to a window owned by this clip,
            ; and clears it when focus moves to an unrelated window (0).
            ownedDlg := Gui("+ToolWindow +Owner" clipHwnd, "OwnedModalProbe")
            try {
                ANNOTATION_MODAL_OWNER_HWND := clipHwnd
                WM_ACTIVATE(0, ownedDlg.Hwnd, 0x0006, clipHwnd)
                if (!ANNOTATION_STICKY || ANNOTATION_MODE != "Text")
                    return false
                WM_ACTIVATE(0, 0, 0x0006, clipHwnd)
                if (ANNOTATION_STICKY || ANNOTATION_MODE != "")
                    return false
            } finally {
                ANNOTATION_MODAL_OWNER_HWND := 0
                try ownedDlg.Destroy()
            }
            CLIP_TOOLBAR_TARGET_HWND := clipHwnd
            HandleClipToolbarAction("Text")
            ; Re-clicking active Text button toggles OFF; clicking Red/Yellow enables sticky continuous mode for drag tools.
            HandleClipToolbarAction("Text")
            if (ANNOTATION_STICKY || ANNOTATION_MODE != "")
                return false
            HandleClipToolbarAction("Red")
            if (!ANNOTATION_STICKY || ANNOTATION_MODE != "Red"
                || !CheckToolbarBtnColors(tbHwnd1, btnRed.ctrl, "1E3A8A", "FF5252"))
                return false
            HandleClipToolbarAction("Yellow")
            if (!ANNOTATION_STICKY || ANNOTATION_MODE != "Yellow"
                || !CheckToolbarBtnColors(tbHwnd1, btnYellow.ctrl, "1E3A8A", "FACC15")
                || !CheckToolbarBtnColors(tbHwnd1, btnRed.ctrl, "2D2D35", "FF5252"))
                return false
            ; Context-menu 1-shot mode (sticky=false) gets slate highlight and survives HideClipToolbar; sticky mode clears on HideClipToolbar.
            StartAnnotationMode("Text", clipHwnd, false)
            if (ANNOTATION_STICKY || ANNOTATION_MODE != "Text"
                || !CheckToolbarBtnColors(tbHwnd1, btnText.ctrl, "475569", "C084FC"))
                return false
            HideClipToolbar()
            if (ANNOTATION_MODE != "Text")
                return false
            CLIP_TOOLBAR_TARGET_HWND := clipHwnd
            HandleClipToolbarAction("Yellow")
            HideClipToolbar()
            if (ANNOTATION_STICKY || ANNOTATION_MODE != "" || ANNOTATION_TARGET_HWND != 0)
                return false
            ; Double-click / drag lifecycle: WA_CLICKACTIVE defers toolbar show, WM_ENTERSIZEMOVE cancels deferral,
            ; WM_EXITSIZEMOVE preserves click state when unmoved and resets when moved, WM_ACTIVATE(0) resets all.
            global CLIP_LAST_CLICK, CLIP_TOOLBAR_DEFER_HWND, CLIP_SIZEMOVE_HWND, CLIP_TOOLBAR_ENABLED
            oldLastClick := CLIP_LAST_CLICK
            oldDeferHwnd := CLIP_TOOLBAR_DEFER_HWND
            oldSizeMoveHwnd := CLIP_SIZEMOVE_HWND
            oldToolbarEnabled := CLIP_TOOLBAR_ENABLED
            try {
                CLIP_TOOLBAR_ENABLED := true
                CLIP_TOOLBAR_DEFER_HWND := 0
                CLIP_SIZEMOVE_HWND := 0
                ResetClipLastClickState()

                WM_ACTIVATE(2, 0, 0x0006, clipHwnd)
                if (CLIP_TOOLBAR_DEFER_HWND != clipHwnd)
                    return false
                WM_ENTERSIZEMOVE(0, 0, 0x0231, clipHwnd)
                if (CLIP_TOOLBAR_DEFER_HWND != 0 || CLIP_SIZEMOVE_HWND != clipHwnd)
                    return false
                ; When mini toolbar is disabled, WA_CLICKACTIVE runs ShowClipToolbarFor immediately (no deferred timer).
                CLIP_TOOLBAR_ENABLED := false
                WM_ACTIVATE(2, 0, 0x0006, clipHwnd)
                if (CLIP_TOOLBAR_DEFER_HWND != 0)
                    return false
                CLIP_TOOLBAR_ENABLED := true

                WinGetPos(&liveWinX, &liveWinY, , , "ahk_id " clipHwnd)
                CLIP_LAST_CLICK := { hwnd: clipHwnd, tick: 1000, mouseX: 100, mouseY: 100, winX: liveWinX, winY: liveWinY }
                WM_EXITSIZEMOVE(0, 0, 0x0232, clipHwnd)
                if (CLIP_SIZEMOVE_HWND != 0 || CLIP_LAST_CLICK.hwnd != clipHwnd)
                    return false

                CLIP_LAST_CLICK := { hwnd: clipHwnd, tick: 1000, mouseX: 100, mouseY: 100, winX: liveWinX - 20, winY: liveWinY }
                WM_EXITSIZEMOVE(0, 0, 0x0232, clipHwnd)
                if (CLIP_LAST_CLICK.hwnd != 0)
                    return false

                CLIP_TOOLBAR_DEFER_HWND := clipHwnd
                CLIP_SIZEMOVE_HWND := clipHwnd
                CLIP_LAST_CLICK := { hwnd: clipHwnd, tick: 1000, mouseX: 100, mouseY: 100, winX: liveWinX, winY: liveWinY }
                WM_ACTIVATE(0, 0, 0x0006, clipHwnd)
                if (CLIP_LAST_CLICK.hwnd != 0 || CLIP_SIZEMOVE_HWND != 0 || CLIP_TOOLBAR_DEFER_HWND != 0)
                    return false
            } finally {
                SetTimer(ShowDeferredClipToolbar, 0)
                CLIP_LAST_CLICK := oldLastClick
                CLIP_TOOLBAR_DEFER_HWND := oldDeferHwnd
                CLIP_SIZEMOVE_HWND := oldSizeMoveHwnd
                CLIP_TOOLBAR_ENABLED := oldToolbarEnabled
            }

            ; Closing a clip window clears any active annotation mode targeting that window.
            CLIP_TOOLBAR_TARGET_HWND := clipHwnd
            HandleClipToolbarAction("Number")
            CloseClipWin(info.gui)
            clipHwnd := 0
            if (ANNOTATION_STICKY || ANNOTATION_MODE != "" || ANNOTATION_TARGET_HWND != 0)
                return false

            tb2 := EnsureClipToolbarGui()
            tbReused := (tb2.Hwnd == tbHwnd1)
            HideClipToolbar()
            try CLIP_TOOLBAR_GUI.Destroy()
            CLIP_TOOLBAR_GUI := 0
            CLIP_TOOLBAR_HWND := 0
            CLIP_TOOLBAR_TARGET_HWND := 0
            CLIP_TOOLBAR_BTNS := Map()
            if !tbReused
                return false

            ; Modifier-key shortcut resolution across non-AltGr (US/Korean) and AltGr (UK/EU) layouts.
            if (ResolveClipModifierAnnotationMode(0, 0, 0, 0, 0, 0, false) != ""
                || ResolveClipModifierAnnotationMode(1, 0, 0, 0, 0, 0, false) != "Red"
                || ResolveClipModifierAnnotationMode(0, 1, 0, 0, 0, 0, false) != "Red"
                || ResolveClipModifierAnnotationMode(0, 0, 1, 0, 0, 0, false) != "Yellow"
                || ResolveClipModifierAnnotationMode(0, 0, 0, 1, 0, 0, false) != "Yellow"
                || ResolveClipModifierAnnotationMode(0, 0, 0, 0, 1, 0, false) != "Green"
                || ResolveClipModifierAnnotationMode(0, 0, 0, 0, 0, 1, false) != "Green"
                || ResolveClipModifierAnnotationMode(1, 0, 1, 0, 0, 0, false) != "Text"
                || ResolveClipModifierAnnotationMode(1, 0, 0, 0, 1, 0, false) != "Arrow"
                || ResolveClipModifierAnnotationMode(0, 1, 0, 0, 1, 0, false) != "Arrow"
                || ResolveClipModifierAnnotationMode(1, 0, 0, 0, 0, 1, false) != "Arrow"
                || ResolveClipModifierAnnotationMode(0, 0, 1, 0, 1, 0, false) != "Number"
                || ResolveClipModifierAnnotationMode(0, 0, 1, 0, 0, 1, false) != "Number" ; Non-AltGr: LCtrl + RAlt
                || ResolveClipModifierAnnotationMode(0, 0, 0, 1, 1, 0, false) != "Number"
                || ResolveClipModifierAnnotationMode(0, 0, 0, 1, 0, 1, false) != "Number"
                || ResolveClipModifierAnnotationMode(1, 0, 1, 0, 1, 0, false) != ""
                || ResolveClipModifierAnnotationMode(1, 0, 1, 0, 0, 1, false) != ""       ; Non-AltGr: 3-key no-op
                || ResolveClipModifierAnnotationMode(0, 0, 1, 0, 0, 1, true) != "Green"   ; AltGr layout: AltGr alone
                || ResolveClipModifierAnnotationMode(1, 0, 1, 0, 0, 1, true) != "Arrow"   ; AltGr layout: Shift + AltGr
                || ResolveClipModifierAnnotationMode(0, 0, 1, 0, 1, 0, true) != "Number"  ; AltGr layout: LCtrl + LAlt
                || ResolveClipModifierAnnotationMode(0, 0, 0, 1, 0, 1, true) != "Number") ; AltGr layout: RCtrl + RAlt
                return false

            ; Click dispatch priority: modifier chord overrides sticky without clearing it; invalid 3-key chord is a no-op;
            ; sticky mode keeps active mode and clears on Esc cancel; 1-shot mode consumes before drag.
            planModOverSticky := ResolveClipClickAction(true, "Yellow", "Mosaic", 100, 100, true)
            planInvalidChord := ResolveClipClickAction(true, "", "Mosaic", 100, 100, true)
            planSticky := ResolveClipClickAction(false, "", "Red", 100, 100, true)
            planOneShot := ResolveClipClickAction(false, "", "Red", 100, 100, false)
            planOtherWin := ResolveClipClickAction(false, "", "Red", 100, 200, true)
            planIdle := ResolveClipClickAction(false, "", "", 0, 100, false)
            if (planModOverSticky.action != "annotate" || planModOverSticky.mode != "Yellow"
                || planModOverSticky.consumeMode || planModOverSticky.clearModeOnCancel
                || planInvalidChord.action != "noop"
                || planSticky.action != "annotate" || planSticky.mode != "Red"
                || planSticky.consumeMode || !planSticky.clearModeOnCancel
                || planOneShot.action != "annotate" || planOneShot.mode != "Red"
                || !planOneShot.consumeMode || !planOneShot.clearModeOnCancel
                || planOtherWin.action != "window"
                || planIdle.action != "window")
                return false

            ; Drag-active Esc hotkey guard: active annotation drag or screen capture disables clip-window close hotkeys.
            global CAPTURE_IN_PROGRESS, ANNOTATION_DRAG_ACTIVE, ANNOTATION_DRAG_CANCELLED
            oldCap := CAPTURE_IN_PROGRESS
            oldDrag := ANNOTATION_DRAG_ACTIVE
            oldDragCancel := ANNOTATION_DRAG_CANCELLED
            try {
                CAPTURE_IN_PROGRESS := false
                ANNOTATION_DRAG_ACTIVE := false
                ANNOTATION_DRAG_CANCELLED := false
                if !IsClipWindowHotkeyAllowed()
                    return false
                ANNOTATION_DRAG_ACTIVE := true
                if IsClipWindowHotkeyAllowed()
                    return false
                CancelActiveAnnotationDrag()
                if !ANNOTATION_DRAG_CANCELLED
                    return false
                ANNOTATION_DRAG_ACTIVE := false
                CAPTURE_IN_PROGRESS := true
                if IsClipWindowHotkeyAllowed()
                    return false
            } finally {
                CAPTURE_IN_PROGRESS := oldCap
                ANNOTATION_DRAG_ACTIVE := oldDrag
                ANNOTATION_DRAG_CANCELLED := oldDragCancel
            }

            ; Double-click candidate rules: both 0x0201 and 0x0203 must match hwnd, time, unchanged window pos, and cursor tolerance.
            baseClick := { hwnd: 555, tick: 1000, mouseX: 200, mouseY: 300, winX: 100, winY: 150 }
            emptyClick := { hwnd: 0, tick: 0, mouseX: 0, mouseY: 0, winX: 0, winY: 0 }
            if (!IsClipDoubleClickCandidate(0x0201, 555, 1300, 202, 298, 100, 150, baseClick, 500, 4, 4)
                || !IsClipDoubleClickCandidate(0x0203, 555, 1300, 202, 298, 100, 150, baseClick, 500, 4, 4)
                || IsClipDoubleClickCandidate(0x0203, 555, 9999, 999, 999, 0, 0, emptyClick, 500, 4, 4)
                || IsClipDoubleClickCandidate(0x0203, 555, 1300, 200, 300, 105, 150, baseClick, 500, 4, 4)
                || IsClipDoubleClickCandidate(0x0201, 555, 1300, 210, 300, 100, 150, baseClick, 500, 4, 4)
                || IsClipDoubleClickCandidate(0x0201, 555, 1300, 200, 300, 105, 150, baseClick, 500, 4, 4)
                || IsClipDoubleClickCandidate(0x0201, 555, 1501, 200, 300, 100, 150, baseClick, 500, 4, 4)
                || IsClipDoubleClickCandidate(0x0201, 555, 999, 200, 300, 100, 150, baseClick, 500, 4, 4)
                || IsClipDoubleClickCandidate(0x0201, 777, 1200, 200, 300, 100, 150, baseClick, 500, 4, 4)
                || IsClipDoubleClickCandidate(0x0201, 555, 1200, 200, 300, 100, 150, { hwnd: 555, tick: 0, mouseX: 200, mouseY: 300, winX: 100, winY: 150 }, 500, 4, 4))
                return false
            return true
        } finally {
            if (clipHwnd && ClipWins.Has(clipHwnd))
                try CloseClipWin(ClipWins[clipHwnd].gui)
        }
    } finally {
        for _, brush in brushes
            try Gdip_DeleteBrush(brush)
        for _, gfx in graphicsList
            try Gdip_DeleteGraphics(gfx)
        for _, bmp in bitmaps
            try Gdip_DisposeImage(bmp)
        if token
            try Gdip_Shutdown(token)
        WINDOW_BORDER_WIDTH := oldBorderW
        WINDOW_BORDER_COLOR := oldBorderColor
        UNDO_MAX := oldUndoMax
    }
}

CheckEditToolStyleSettings() {
    global CONFIG_DIR, CONFIG_FILE
    global ANNOTATION_SYNC_COLOR, ANNOTATION_COMMON_COLOR, ANNOTATION_BOX_COLOR
    global ANNOTATION_ARROW_COLOR, ANNOTATION_NUMBER_BG_COLOR, ANNOTATION_TEXT_COLOR
    global ANNOTATION_BORDER_WIDTH, ANNOTATION_NUMBER_PIN_RADIUS, ANNOTATION_TEXT_FONT_SIZE, ANNOTATION_TEXT_BOLD

    ; 1. Hex normalization, ARGB / Win32 COLORREF roundtrip, and WCAG contrast text color.
    if (NormalizeHexColor("#1e88e5") != "1E88E5"
        || NormalizeHexColor("bad", "2E7D32") != "2E7D32"
        || HexColorToArgb("1E88E5") != 0xFF1E88E5
        || HexColorToColorRef("1E88E5") != 0x00E5881E
        || ColorRefToHexColor(0x00E5881E) != "1E88E5"
        || GetContrastTextHexColor("FF0000") != "FFFFFF"
        || GetContrastTextHexColor("1E88E5") != "FFFFFF"
        || GetContrastTextHexColor("111111") != "FFFFFF"
        || GetContrastTextHexColor("FF6D00") != "111111" ; WCAG contrast: dark 6.69:1 vs white 2.82:1
        || GetContrastTextHexColor("FFEB3B") != "111111"
        || GetContrastTextHexColor("FFFFFF") != "111111")
        return false

    ; 2. Preset & custom label parsing.
    customLabels := GetAnnotationColorPresetLabels("12AB34")
    if (customLabels.Length != 9 || GetAnnotationColorIndex("12AB34") != 9
        || GetAnnotationColorFromLabel(customLabels[9]) != "12AB34"
        || GetAnnotationColorIndex("FF0000") != 1)
        return false

    ; 3. Size validators, normalizers, and 2-/3-digit pin font scaling.
    if (!IsValidAnnotationLineWidth(1) || !IsValidAnnotationLineWidth(10) || IsValidAnnotationLineWidth(0) || IsValidAnnotationLineWidth(11) || IsValidAnnotationLineWidth("abc")
        || !IsValidAnnotationPinRadius(10) || !IsValidAnnotationPinRadius(30) || IsValidAnnotationPinRadius(9) || IsValidAnnotationPinRadius(31)
        || !IsValidAnnotationTextSize(8) || !IsValidAnnotationTextSize(48) || IsValidAnnotationTextSize(7) || IsValidAnnotationTextSize(49)
        || NormalizeAnnotationLineWidth(99) != 3 || NormalizeAnnotationPinRadius(99) != 15 || NormalizeAnnotationTextSize(99) != 14)
        return false
    f1 := GetNumberPinFontSize(15, 1)
    f12 := GetNumberPinFontSize(15, 12)
    f120 := GetNumberPinFontSize(15, 120)
    if (f1 != 13 || !(f1 > f12 && f12 > f120 && f120 >= 7))
        return false

    ; 4. Sync vs individual effective color resolution.
    syncCfg := { syncColor: true, commonColor: "1E88E5", boxColor: "FF0000", arrowColor: "2E7D32", numberBgColor: "FFEB3B", textColor: "8E24AA" }
    splitCfg := { syncColor: false, commonColor: "1E88E5", boxColor: "FF0000", arrowColor: "2E7D32", numberBgColor: "FFEB3B", textColor: "8E24AA" }
    if (GetEffectiveAnnotationColor("Box", syncCfg) != "1E88E5"
        || GetEffectiveAnnotationColor("Arrow", syncCfg) != "1E88E5"
        || GetEffectiveAnnotationColor("Number", syncCfg) != "1E88E5"
        || GetEffectiveAnnotationColor("Text", syncCfg) != "1E88E5"
        || GetEffectiveAnnotationColor("Box", splitCfg) != "FF0000"
        || GetEffectiveAnnotationColor("Arrow", splitCfg) != "2E7D32"
        || GetEffectiveAnnotationColor("Number", splitCfg) != "FFEB3B"
        || GetEffectiveAnnotationColor("Text", splitCfg) != "8E24AA")
        return false

    ; 5. Settings section routing + isolated INI persistence roundtrip.
    for _, k in ["AnnotSyncColor", "AnnotCommonColor", "AnnotBoxColor", "AnnotArrowColor",
        "AnnotNumberBgColor", "AnnotTextColor", "AnnotLineWidth", "AnnotNumberPinRadius",
        "AnnotTextFontSize", "AnnotTextBold"] {
        if (GetSettingSection(k) != "Annotation")
            return false
    }

    oldDir := CONFIG_DIR, oldFile := CONFIG_FILE
    oldSync := ANNOTATION_SYNC_COLOR, oldCommon := ANNOTATION_COMMON_COLOR
    oldBox := ANNOTATION_BOX_COLOR, oldArrow := ANNOTATION_ARROW_COLOR
    oldNumBg := ANNOTATION_NUMBER_BG_COLOR, oldTextColor := ANNOTATION_TEXT_COLOR
    oldLineW := ANNOTATION_BORDER_WIDTH, oldPinR := ANNOTATION_NUMBER_PIN_RADIUS
    oldTextSz := ANNOTATION_TEXT_FONT_SIZE, oldBold := ANNOTATION_TEXT_BOLD
    tmpCfgDir := A_Temp "\clipocr_hc_annot_" DllCall("GetCurrentProcessId")
    try {
        CONFIG_DIR := tmpCfgDir
        CONFIG_FILE := tmpCfgDir "\config.ini"
        saveCfg := { syncColor: false, commonColor: "FF6D00", boxColor: "1E88E5", arrowColor: "2E7D32",
            numberBgColor: "FFEB3B", textColor: "8E24AA", lineWidth: 5, pinRadius: 20, textFontSize: 22, textBold: false }
        if !SaveAnnotationSettings(saveCfg)
            return false
        ; Scramble all 10 runtime globals, then reload through the production startup loader.
        ANNOTATION_SYNC_COLOR := true
        ANNOTATION_COMMON_COLOR := "000000"
        ANNOTATION_BOX_COLOR := "000000"
        ANNOTATION_ARROW_COLOR := "000000"
        ANNOTATION_NUMBER_BG_COLOR := "000000"
        ANNOTATION_TEXT_COLOR := "000000"
        ANNOTATION_BORDER_WIDTH := 1
        ANNOTATION_NUMBER_PIN_RADIUS := 10
        ANNOTATION_TEXT_FONT_SIZE := 8
        ANNOTATION_TEXT_BOLD := true
        LoadAnnotationSettings()
        if (ANNOTATION_SYNC_COLOR != false || ANNOTATION_COMMON_COLOR != "FF6D00"
            || ANNOTATION_BOX_COLOR != "1E88E5" || ANNOTATION_ARROW_COLOR != "2E7D32"
            || ANNOTATION_NUMBER_BG_COLOR != "FFEB3B" || ANNOTATION_TEXT_COLOR != "8E24AA"
            || ANNOTATION_BORDER_WIDTH != 5 || ANNOTATION_NUMBER_PIN_RADIUS != 20
            || ANNOTATION_TEXT_FONT_SIZE != 22 || ANNOTATION_TEXT_BOLD != false)
            return false
    } finally {
        CONFIG_DIR := oldDir, CONFIG_FILE := oldFile
        ANNOTATION_SYNC_COLOR := oldSync, ANNOTATION_COMMON_COLOR := oldCommon
        ANNOTATION_BOX_COLOR := oldBox, ANNOTATION_ARROW_COLOR := oldArrow
        ANNOTATION_NUMBER_BG_COLOR := oldNumBg, ANNOTATION_TEXT_COLOR := oldTextColor
        ANNOTATION_BORDER_WIDTH := oldLineW, ANNOTATION_NUMBER_PIN_RADIUS := oldPinR
        ANNOTATION_TEXT_FONT_SIZE := oldTextSz, ANNOTATION_TEXT_BOLD := oldBold
        try DirDelete(tmpCfgDir, true)
    }

    ; 6. GDI+ drawing smoke checks (short thick arrow clamp, contrast pin, Korean text, max-size preview pixels).
    editToken := 0, pCanvas := 0, gCanvas := 0, bWhiteBg := 0, pPrev := 0
    try {
        editToken := Gdip_Startup()
        if !editToken
            return false
        pCanvas := Gdip_CreateBitmap(240, 120)
        gCanvas := pCanvas ? Gdip_GraphicsFromImage(pCanvas) : 0
        bWhiteBg := Gdip_BrushCreateSolid(0xFFFFFFFF)
        if (!pCanvas || !gCanvas || !bWhiteBg)
            return false
        Gdip_SetCompositingMode(gCanvas, 1)
        Gdip_FillRectangle(gCanvas, bWhiteBg, 0, 0, 240, 120)
        Gdip_SetCompositingMode(gCanvas, 0)

        ; Short thick arrow (length 20px, lineWidth 10px): scan entire strip behind start x=40 to ensure zero overshoot.
        DrawArrowAnnotation(gCanvas, 40, 60, 60, 60, "1E88E5", 10)
        loop 81 {
            yy := 20 + A_Index - 1
            loop 24 {
                xx := 5 + A_Index - 1
                if (Gdip_GetPixel(pCanvas, xx, yy) != 0xFFFFFFFF)
                    return false
            }
        }
        foundArrowBlue := false
        loop 20 {
            px := Gdip_GetPixel(pCanvas, 40 + A_Index - 1, 60)
            if (px != 0xFFFFFFFF && ((px & 0xFF) > ((px >> 16) & 0xFF))) {
                foundArrowBlue := true
                break
            }
        }

        DrawNumberPinAnnotation(gCanvas, 130, 60, 12, "FFEB3B", 18)
        DrawTextAnnotation(gCanvas, "한글OK", 165, 45, 70, 40, "8E24AA", 14, false)

        foundYellowFill := false
        foundDarkDigit := false
        loop 28 {
            yy := 46 + A_Index - 1
            loop 28 {
                xx := 116 + A_Index - 1
                px := Gdip_GetPixel(pCanvas, xx, yy)
                if (px == 0xFFFFEB3B)
                    foundYellowFill := true
                else if (px != 0xFFFFFFFF && ((px >> 16) & 0xFF) < 60 && ((px >> 8) & 0xFF) < 60 && (px & 0xFF) < 60)
                    foundDarkDigit := true
            }
        }
        foundPurpleText := false
        loop 28 {
            yy := 45 + A_Index - 1
            loop 60 {
                xx := 165 + A_Index - 1
                px := Gdip_GetPixel(pCanvas, xx, yy)
                if (px != 0xFFFFFFFF && ((px >> 16) & 0xFF) > 100 && (px & 0xFF) > 120 && ((px >> 8) & 0xFF) < 120) {
                    foundPurpleText := true
                    break 2
                }
            }
        }
        if (!foundArrowBlue || !foundYellowFill || !foundDarkDigit || !foundPurpleText)
            return false

        ; Max-size preview check (pinRadius=30, textFontSize=48, white pin dark border + purple Korean text rendered).
        pPrev := RenderAnnotationStylePreviewBitmap(580, 104, {
            syncColor: false, commonColor: "FF0000", boxColor: "1E88E5", arrowColor: "FF6D00",
            numberBgColor: "FFFFFF", textColor: "8E24AA", lineWidth: 10, pinRadius: 30, textFontSize: 48, textBold: true
        })
        if (!pPrev || Gdip_GetImageWidth(pPrev) != 580 || Gdip_GetImageHeight(pPrev) != 104)
            return false
        foundWhitePinRing := false
        loop 10 {
            px := Gdip_GetPixel(pPrev, 185 + A_Index - 1, 52)
            if (((px >> 16) & 0xFF) < 90 && ((px >> 8) & 0xFF) < 90 && (px & 0xFF) < 90) {
                foundWhitePinRing := true
                break
            }
        }
        ; Check both the ASCII prefix ("Sample") and the Korean suffix ("한글") by measuring pixel span & right-end ink.
        minTextX := 9999
        maxTextX := -1
        loop 72 {
            yy := 16 + A_Index - 1
            loop 244 {
                xx := 330 + A_Index - 1
                px := Gdip_GetPixel(pPrev, xx, yy)
                if (((px >> 16) & 0xFF) > 100 && (px & 0xFF) > 120 && ((px >> 8) & 0xFF) < 120) {
                    if (xx < minTextX)
                        minTextX := xx
                    if (xx > maxTextX)
                        maxTextX := xx
                }
            }
        }
        ; Render a "Sample" reference at the same max-size preview geometry to prove "한글" adds width past "Sample".
        pRef := 0, gRef := 0, bRefBg := 0
        refMaxX := -1
        try {
            pRef := Gdip_CreateBitmap(580, 104)
            gRef := pRef ? Gdip_GraphicsFromImage(pRef) : 0
            bRefBg := Gdip_BrushCreateSolid(0xFFF4F6FA)
            if (!pRef || !gRef || !bRefBg)
                return false
            Gdip_SetCompositingMode(gRef, 1)
            Gdip_FillRectangle(gRef, bRefBg, 0, 0, 580, 104)
            Gdip_SetCompositingMode(gRef, 0)
            ; At pinRadius=30, pin2X=284 -> textX=326, availW=246; measure "Sample 한글" fitted size to compare against "Sample".
            fitSz := 48
            while (fitSz > 8) {
                mResRef := Gdip_TextToGraphics(gRef, "Sample 한글", "x326 y0 cFF8E24AA s" fitSz " Bold NoWrap", "Malgun Gothic", 246, 92, 1)
                if (!IsNumber(mResRef)) {
                    mPartsRef := StrSplit(String(mResRef), "|")
                    if (mPartsRef.Length >= 5 && Integer(mPartsRef[5]) >= 9 && Number(mPartsRef[3]) <= 246 && Number(mPartsRef[4]) <= 92)
                        break
                }
                fitSz -= 2
            }
            DrawTextAnnotation(gRef, "Sample", 326, 20, 246, 80, "8E24AA", fitSz, true)
            loop 72 {
                yy := 16 + A_Index - 1
                loop 244 {
                    xx := 330 + A_Index - 1
                    px := Gdip_GetPixel(pRef, xx, yy)
                    if (((px >> 16) & 0xFF) > 100 && (px & 0xFF) > 120 && ((px >> 8) & 0xFF) < 120 && xx > refMaxX)
                        refMaxX := xx
                }
            }
        } finally {
            if bRefBg
                try Gdip_DeleteBrush(bRefBg)
            if gRef
                try Gdip_DeleteGraphics(gRef)
            if pRef
                try Gdip_DisposeImage(pRef)
        }
        if (!foundWhitePinRing || minTextX > 400 || refMaxX < 0 || maxTextX <= refMaxX + 25)
            return false
        return true
    } finally {
        if pPrev
            try Gdip_DisposeImage(pPrev)
        if bWhiteBg
            try Gdip_DeleteBrush(bWhiteBg)
        if gCanvas
            try Gdip_DeleteGraphics(gCanvas)
        if pCanvas
            try Gdip_DisposeImage(pCanvas)
        if editToken
            try Gdip_Shutdown(editToken)
    }
}

CheckClipboardAndOutputQuality() {
    token := 0
    src := 0, outOrig := 0, outScaled := 0, outBorderOrig := 0, outBorderScaled := 0, outBorderOff := 0, outBorderZero := 0, decoded := 0
    gSrc := 0, bWhite := 0, bAccent := 0, pPen := 0
    pStream := 0, hMem := 0
    userClipBak := { ok: false, data: "" }
    imgTestSeq := 0
    clipTouched := false
    try {
        token := Gdip_Startup()
        if !token
            return false

        src := Gdip_CreateBitmap(64, 32)
        gSrc := src ? Gdip_GraphicsFromImage(src) : 0
        bWhite := Gdip_BrushCreateSolid(0xFFFFFFFF)
        bAccent := Gdip_BrushCreateSolid(0xFF1E88E5)
        pPen := Gdip_CreatePen(0xFF000000, 1)
        if (!src || !gSrc || !bWhite || !bAccent || !pPen)
            return false

        Gdip_SetCompositingMode(gSrc, 1)
        Gdip_FillRectangle(gSrc, bWhite, 0, 0, 64, 32)
        Gdip_DrawRectangle(gSrc, pPen, 0, 0, 63, 31)
        Gdip_FillRectangle(gSrc, bAccent, 8, 8, 24, 14)
        Gdip_DeleteGraphics(gSrc), gSrc := 0
        ; Include a semi-transparent pixel to verify LockBits preserves non-premultiplied ARGB bit-for-bit.
        Gdip_SetPixel(src, 40, 12, 0x7F118DC7)

        outOrig := CreateOutputBitmap(src, 0)
        if (!outOrig || outOrig == src || Gdip_GetImageWidth(outOrig) != 64 || Gdip_GetImageHeight(outOrig) != 32)
            return false
        loop 32 {
            yy := A_Index - 1
            loop 64 {
                xx := A_Index - 1
                if (Gdip_GetPixel(outOrig, xx, yy) != Gdip_GetPixel(src, xx, yy))
                    return false
            }
        }

        outScaled := CreateOutputBitmap(src, 400)
        if (!outScaled || Gdip_GetImageWidth(outScaled) != 400 || Gdip_GetImageHeight(outScaled) != 200)
            return false

        outBorderOrig := CreateOutputBitmap(src, 0, true, "E53935", 2)
        if (!outBorderOrig || Gdip_GetImageWidth(outBorderOrig) != 68 || Gdip_GetImageHeight(outBorderOrig) != 36)
            return false
        loop 36 {
            yy := A_Index - 1
            loop 68 {
                xx := A_Index - 1
                isFrame := (xx < 2 || xx >= 66 || yy < 2 || yy >= 34)
                expectedPx := isFrame ? 0xFFE53935 : Gdip_GetPixel(src, xx - 2, yy - 2)
                if (Gdip_GetPixel(outBorderOrig, xx, yy) != expectedPx)
                    return false
            }
        }

        outBorderScaled := CreateOutputBitmap(src, 400, true, "000000", 1)
        if (!outBorderScaled || Gdip_GetImageWidth(outBorderScaled) != 402 || Gdip_GetImageHeight(outBorderScaled) != 202)
            return false
        if (Gdip_GetPixel(outBorderScaled, 0, 0) != 0xFF000000
            || Gdip_GetPixel(outBorderScaled, 401, 0) != 0xFF000000
            || Gdip_GetPixel(outBorderScaled, 0, 201) != 0xFF000000
            || Gdip_GetPixel(outBorderScaled, 401, 201) != 0xFF000000
            || Gdip_GetPixel(outBorderScaled, 200, 0) != 0xFF000000
            || Gdip_GetPixel(outBorderScaled, 200, 201) != 0xFF000000)
            return false

        outBorderOff := CreateOutputBitmap(src, 0, "0", "E53935", 3)
        if (!outBorderOff || Gdip_GetImageWidth(outBorderOff) != 64 || Gdip_GetImageHeight(outBorderOff) != 32)
            return false

        outBorderZero := CreateOutputBitmap(src, 0, true, "000000", 0)
        if (!outBorderZero || Gdip_GetImageWidth(outBorderZero) != 64 || Gdip_GetImageHeight(outBorderZero) != 32)
            return false

        pngBuf := EncodeBitmapToPngBuffer(src)
        if (!IsObject(pngBuf) || pngBuf.Size < 24)
            return false
        sigBytes := [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]
        for idx, bVal in sigBytes {
            if (NumGet(pngBuf, idx - 1, "UChar") != bVal)
                return false
        }

        hMem := AllocClipboardGlobalFromBuffer(pngBuf)
        if !hMem
            return false
        if (DllCall("ole32\CreateStreamOnHGlobal", "Ptr", hMem, "Int", true, "Ptr*", &pStream, "Int") < 0 || !pStream)
            return false
        hMem := 0 ; owned by pStream
        if (DllCall("gdiplus\GdipCreateBitmapFromStream", "Ptr", pStream, "Ptr*", &decoded, "Int") != 0 || !decoded)
            return false
        if (Gdip_GetImageWidth(decoded) != 64 || Gdip_GetImageHeight(decoded) != 32)
            return false
        loop 32 {
            yy := A_Index - 1
            loop 64 {
                xx := A_Index - 1
                if (Gdip_GetPixel(decoded, xx, yy) != Gdip_GetPixel(src, xx, yy))
                    return false
            }
        }

        dibBuf := BuildDibClipboardBuffer(src)
        if (!IsObject(dibBuf) || dibBuf.Size != (40 + 64 * 32 * 4))
            return false
        if (NumGet(dibBuf, 0, "UInt") != 40
            || NumGet(dibBuf, 4, "Int") != 64
            || NumGet(dibBuf, 8, "Int") != 32
            || NumGet(dibBuf, 24, "Int") != 3780
            || NumGet(dibBuf, 28, "Int") != 3780)
            return false
        if (NumGet(dibBuf, 40 + ((31 - 10) * 64 + 10) * 4, "UInt") != 0xFF1E88E5
            || NumGet(dibBuf, 40 + ((31 - 0) * 64 + 0) * 4, "UInt") != 0xFF000000)
            return false

        if (EnvGet("CLIPOCR_TEST_LIVE_CLIPBOARD") == "1") {
            clrLive := BackupAndClearClipboardLocked(0, &userClipBak, &imgTestSeq, false)
            if (!clrLive.ok || !userClipBak.ok || !imgTestSeq)
                return false
            clipTouched := true
            nextImgSeq := 0
            setBmpOk := SetBitmapToClipboardIfUnchangedForTest(src, imgTestSeq, &nextImgSeq)
            if (nextImgSeq != 0)
                imgTestSeq := nextImgSeq
            if !setBmpOk
                return false
            pngFmt := DllCall("RegisterClipboardFormatW", "WStr", "PNG", "UInt")
            if (!pngFmt || !DllCall("IsClipboardFormatAvailable", "UInt", pngFmt, "Int")
                || !DllCall("IsClipboardFormatAvailable", "UInt", 8, "Int"))
                return false
            if !DllCall("OpenClipboard", "Ptr", A_ScriptHwnd, "Int")
                return false
            clipPngStream := 0, clipPngBmp := 0
            try {
                hClipPng := DllCall("GetClipboardData", "UInt", pngFmt, "Ptr")
                hClipDib := DllCall("GetClipboardData", "UInt", 8, "Ptr")
                if (!hClipPng || !hClipDib)
                    return false
                pngClipSize := DllCall("GlobalSize", "Ptr", hClipPng, "UPtr")
                dibClipSize := DllCall("GlobalSize", "Ptr", hClipDib, "UPtr")
                if (pngClipSize < pngBuf.Size || dibClipSize < dibBuf.Size)
                    return false

                pClipPng := DllCall("GlobalLock", "Ptr", hClipPng, "Ptr")
                if !pClipPng
                    return false
                pngCopyMem := 0
                try {
                    pngCopyMem := DllCall("GlobalAlloc", "UInt", 0x0002, "UPtr", pngBuf.Size, "Ptr")
                    if !pngCopyMem
                        return false
                    pCopyDest := DllCall("GlobalLock", "Ptr", pngCopyMem, "Ptr")
                    if !pCopyDest
                        return false
                    try DllCall("RtlMoveMemory", "Ptr", pCopyDest, "Ptr", pClipPng, "UPtr", pngBuf.Size)
                    finally DllCall("GlobalUnlock", "Ptr", pngCopyMem)
                    if (DllCall("ole32\CreateStreamOnHGlobal", "Ptr", pngCopyMem, "Int", true, "Ptr*", &clipPngStream, "Int") < 0 || !clipPngStream)
                        return false
                    pngCopyMem := 0
                    if (DllCall("gdiplus\GdipCreateBitmapFromStream", "Ptr", clipPngStream, "Ptr*", &clipPngBmp, "Int") != 0 || !clipPngBmp)
                        return false
                    loop 32 {
                        yy := A_Index - 1
                        loop 64 {
                            xx := A_Index - 1
                            if (Gdip_GetPixel(clipPngBmp, xx, yy) != Gdip_GetPixel(src, xx, yy))
                                return false
                        }
                    }
                } finally {
                    if clipPngBmp
                        try Gdip_DisposeImage(clipPngBmp)
                    if clipPngStream
                        try ObjRelease(clipPngStream)
                    if pngCopyMem
                        try DllCall("GlobalFree", "Ptr", pngCopyMem)
                    DllCall("GlobalUnlock", "Ptr", hClipPng)
                }

                pClipDib := DllCall("GlobalLock", "Ptr", hClipDib, "Ptr")
                if !pClipDib
                    return false
                try {
                    if (NumGet(pClipDib + 0, 0, "UInt") != 40
                        || NumGet(pClipDib + 0, 4, "Int") != 64
                        || NumGet(pClipDib + 0, 8, "Int") != 32
                        || NumGet(pClipDib + 0, 24, "Int") != 3780
                        || NumGet(pClipDib + 0, 40 + ((31 - 10) * 64 + 10) * 4, "UInt") != 0xFF1E88E5)
                        return false
                } finally {
                    DllCall("GlobalUnlock", "Ptr", hClipDib)
                }
            } finally {
                try DllCall("CloseClipboard")
            }
            liveRestRes := RestoreUserClipboardForTest(userClipBak, imgTestSeq)
            if (liveRestRes != "restored")
                return false
            clipTouched := false
        }
        return true
    } finally {
        if (clipTouched && userClipBak.ok && imgTestSeq != 0)
            try RestoreUserClipboardForTest(userClipBak, imgTestSeq)
        DisposeClipboardBackup(userClipBak)
        if decoded
            try Gdip_DisposeImage(decoded)
        if outBorderZero
            try Gdip_DisposeImage(outBorderZero)
        if outBorderOff
            try Gdip_DisposeImage(outBorderOff)
        if outBorderScaled
            try Gdip_DisposeImage(outBorderScaled)
        if outBorderOrig
            try Gdip_DisposeImage(outBorderOrig)
        if outScaled
            try Gdip_DisposeImage(outScaled)
        if outOrig
            try Gdip_DisposeImage(outOrig)
        if src
            try Gdip_DisposeImage(src)
        if pStream
            try ObjRelease(pStream)
        if hMem
            try DllCall("GlobalFree", "Ptr", hMem)
        if pPen
            try Gdip_DeletePen(pPen)
        if bAccent
            try Gdip_DeleteBrush(bAccent)
        if bWhite
            try Gdip_DeleteBrush(bWhite)
        if gSrc
            try Gdip_DeleteGraphics(gSrc)
        if token
            try Gdip_Shutdown(token)
    }
}

class MockWinHttpRequest {
    readyAfter := 1
    polls := 0
    aborted := false
    throwOnWait := false
    openedAsync := false
    sent := false
    onWaitFn := 0
    onWaitFired := false
    onSendFn := 0
    onSendFired := false
    Status := 200
    ResponseText := ""

    __New(readyAfter := 1, throwOnWait := false, responseText := '[[["안녕","hello"]]]', onWaitFn := 0, onSendFn := 0) {
        this.readyAfter := readyAfter
        this.throwOnWait := throwOnWait
        this.ResponseText := responseText
        this.onWaitFn := onWaitFn
        this.onSendFn := onSendFn
    }

    SetTimeouts(resolveMs, connectMs, sendMs, receiveMs) {
    }

    Open(method, url, isAsync := false) {
        this.openedAsync := !!isAsync
    }

    SetRequestHeader(name, value) {
    }

    Send() {
        this.sent := true
        if (IsObject(this.onSendFn) && !this.onSendFired) {
            this.onSendFired := true
            this.onSendFn.Call(this)
        }
    }

    WaitForResponse(timeout := 0) {
        this.polls++
        if (IsObject(this.onWaitFn) && !this.onWaitFired) {
            this.onWaitFired := true
            this.onWaitFn.Call(this)
        }
        if this.throwOnWait
            throw Error("simulated network failure")
        return this.polls >= this.readyAfter
    }

    Abort() {
        this.aborted := true
    }
}

CheckCaptureAndTranslationReliability() {
    ; 1. Verify all 6 languages are populated for capture feedback strings and explicit left-drag hints.
    tbl := BuildUIStringTable()
    for _, key in ["startup_ready", "capture_drag_prompt", "capture_drag_hint", "capture_timeout"] {
        if !tbl.Has(key)
            return false
        for _, lang in ["ko", "en", "pl", "de", "fr", "es"] {
            if (!tbl[key].Has(lang) || Trim(tbl[key][lang]) == "")
                return false
        }
    }
    if (InStr(tbl["startup_ready"]["ko"], "Win+왼쪽 드래그") == 0 || InStr(tbl["startup_ready"]["en"], "Win+Left-Drag") == 0)
        return false

    ; 2. Verify AwaitWinHttpResponse succeeds after pending polls without aborting.
    okHttp := MockWinHttpRequest(3, false)
    if (!AwaitWinHttpResponse(okHttp, 0, 2000) || okHttp.aborted || okHttp.polls != 3)
        return false

    ; 3. Verify TranslateTextViaGoogle uses async WinHTTP (Open(..., true)) + AwaitWinHttpResponse and parses response.
    txMock := MockWinHttpRequest(2, false, '[[["안녕","hello",null,null,10]],null,"en"]')
    txOut := TranslateTextViaGoogle("hello", "ko", 0, 2000, () => txMock)
    if (!txMock.openedAsync || !txMock.sent || txMock.polls != 2 || txOut != "안녕")
        return false

    ; 4. Verify StartGoogleTranslateRequest + PollGoogleTranslateRequest non-blocking timer primitives.
    pollMock := MockWinHttpRequest(2, false, '[[["안녕하세요","hello"]]]')
    pollReq := StartGoogleTranslateRequest("hello", "ko", 2000, () => pollMock)
    r1 := PollGoogleTranslateRequest(pollReq)
    r2 := PollGoogleTranslateRequest(pollReq)
    if (r1.status != "pending" || r2.status != "ok" || r2.text != "안녕하세요" || pollMock.aborted)
        return false

    errStatusMock := MockWinHttpRequest(1, false, "err")
    errStatusMock.Status := 503
    errStatusReq := StartGoogleTranslateRequest("hello", "ko", 2000, () => errStatusMock)
    rs := PollGoogleTranslateRequest(errStatusReq)
    if (rs.status != "error" || InStr(rs.error, "HTTP 503") == 0)
        return false

    ; 5. Verify cancellation aborts in-flight WinHTTP request cleanly.
    cancelHttp := MockWinHttpRequest(999, false)
    cancelTicks := 0
    cancelled := false
    CheckCancel(*) {
        cancelTicks++
        return cancelTicks >= 2
    }
    try {
        AwaitWinHttpResponse(cancelHttp, CheckCancel, 2000)
    } catch as e {
        cancelled := (InStr(e.Message, "cancelled") > 0)
    }
    if (!cancelled || !cancelHttp.aborted)
        return false

    ; 6. Verify timeout aborts request and surfaces timeout error.
    timeoutHttp := MockWinHttpRequest(999, false)
    timedOut := false
    try {
        AwaitWinHttpResponse(timeoutHttp, 0, 40)
    } catch as e {
        timedOut := (InStr(e.Message, "timed out") > 0)
    }
    if (!timedOut || !timeoutHttp.aborted)
        return false

    ; 7. Verify network failure aborts and propagates error.
    errHttp := MockWinHttpRequest(1, true)
    errored := false
    try {
        AwaitWinHttpResponse(errHttp, 0, 2000)
    } catch as e {
        errored := (InStr(e.Message, "simulated network failure") > 0)
    }
    if (!errored || !errHttp.aborted)
        return false

    ; 8. Verify CancelActiveCapture, GetProcessParentMap, and strict process-tree owner validation.
    global CAPTURE_CANCELLED, CONFIG_DIR, CONFIG_FILE, REG_PATH, TEXT_TRANSLATE_LANG, TextTranslatePopupHwnd
    oldCapCancel := CAPTURE_CANCELLED
    CAPTURE_CANCELLED := false
    CancelActiveCapture()
    capCancelOk := !!CAPTURE_CANCELLED
    CAPTURE_CANCELLED := oldCapCancel
    if !capCancelOk
        return false

    procParents := GetProcessParentMap()
    if !procParents.Has(DllCall("GetCurrentProcessId"))
        return false
    if IsClipboardOwnerCompatible(0, 100, 1234)
        return false
    otherGui := Gui("-Caption +ToolWindow")
    otherHwnd := otherGui.Hwnd
    try {
        if IsClipboardOwnerCompatible(otherHwnd, 999999, 1)
            return false
    } finally {
        try otherGui.Destroy()
    }

    fakeMap := Map(10, 1, 100, 10, 200, 100, 300, 200, 500, 10, 501, 500, 600, 10, 999, 10)
    fakeChildPids := Map(500, true)
    edgePath := "C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe"
    otherDirEdge := "C:\Temp\msedge.exe"
    webviewPath := "C:\Program Files (x86)\Microsoft\EdgeWebView\Application\msedgewebview2.exe"
    appFramePath := "C:\Windows\System32\ApplicationFrameHost.exe"
    uwpChildPath := "C:\Program Files\WindowsApps\Example\WinStore.App.exe"
    explorerPath := "C:\Windows\explorer.exe"
    notepadPath := "C:\Windows\System32\notepad.exe"
    codePath := "C:\Users\dev\AppData\Local\Programs\Microsoft VS Code\Code.exe"
    pythonPath := "C:\Python312\python.exe"
    wordPath := "C:\Program Files\Microsoft Office\root\Office16\WINWORD.EXE"
    helperPath := "C:\Tools\helper.exe"
    otherPath := "C:\Tools\other.exe"

    ; Same PID, UWP direct child, WebView2 descendant (of source or UWP child), same-full-path browser child/parent -> true.
    ; Generic shell, unrelated sibling, same-name different-dir binary, arbitrary child app, arbitrary ancestor -> false.
    if (!IsClipboardOwnerRelationshipValid(100, 100, fakeMap, 0, edgePath, edgePath)
        || !IsClipboardOwnerRelationshipValid(500, 100, fakeMap, fakeChildPids, uwpChildPath, appFramePath)
        || !IsClipboardOwnerRelationshipValid(300, 100, fakeMap, 0, webviewPath, "C:\Program Files\Microsoft Office\root\Office16\OUTLOOK.EXE")
        || !IsClipboardOwnerRelationshipValid(501, 100, fakeMap, fakeChildPids, webviewPath, appFramePath)
        || !IsClipboardOwnerRelationshipValid(200, 100, fakeMap, 0, edgePath, edgePath)
        || !IsClipboardOwnerRelationshipValid(100, 200, fakeMap, 0, edgePath, edgePath)
        || IsClipboardOwnerRelationshipValid(200, 100, fakeMap, 0, otherDirEdge, edgePath)
        || IsClipboardOwnerRelationshipValid(10, 100, fakeMap, 0, explorerPath, explorerPath)
        || IsClipboardOwnerRelationshipValid(600, 100, fakeMap, 0, notepadPath, notepadPath)
        || IsClipboardOwnerRelationshipValid(200, 100, fakeMap, 0, pythonPath, codePath)
        || IsClipboardOwnerRelationshipValid(100, 200, fakeMap, 0, wordPath, helperPath)
        || IsClipboardOwnerRelationshipValid(999, 100, fakeMap, 0, otherPath, edgePath))
        return false

    ; 9. Verify real ShowTextTranslationPopup GUI handles rapid consecutive switches, mid-poll preemption
    ; (delayed timer B resolving after C starts must NEVER abort C), CopyBtn gating, and WinClose.
    oldDir := CONFIG_DIR
    oldFile := CONFIG_FILE
    oldReg := REG_PATH
    oldTxLang := TEXT_TRANSLATE_LANG
    oldTxPopup := TextTranslatePopupHwnd
    tmpDir := A_Temp "\clipocr-tx-popup-" DllCall("GetCurrentProcessId") "-" A_TickCount
    TriggerLangChangeFn := 0
    SwitchToCDuringBWait(*) {
        if IsObject(TriggerLangChangeFn)
            TriggerLangChangeFn.Call(4, reqC)
    }
    reqB := MockWinHttpRequest(1, false, '[[["B-late","hello"]]]', SwitchToCDuringBWait)
    reqC := MockWinHttpRequest(2, false, '[[["C-ok","hello"]]]')
    PreemptDuringSend(*) {
        if IsObject(TriggerLangChangeFn)
            TriggerLangChangeFn.Call(4, reqPostSend)
    }
    reqSendPreempt := MockWinHttpRequest(2, false, '[[["Preempted-send","hello"]]]', 0, PreemptDuringSend)
    reqPostSend := MockWinHttpRequest(2, false, '[[["PostSend-ok","hello"]]]')
    reqD := MockWinHttpRequest(999, false, '[[["D-late","hello"]]]')
    mockQueue := [reqB, reqC, reqSendPreempt, reqPostSend, reqD]
    mockIdx := 0
    NextMockHttp() {
        mockIdx++
        return mockQueue[Min(mockIdx, mockQueue.Length)]
    }

    try {
        DirCreate(tmpDir)
        CONFIG_DIR := tmpDir
        CONFIG_FILE := tmpDir "\config.ini"
        REG_PATH := "HKCU\Software\ClipOCR-Health-Fixture-NoUserSettings"
        TEXT_TRANSLATE_LANG := "ko"

        ShowTextTranslationPopup("hello", "init", NextMockHttp)
        popHwnd := TextTranslatePopupHwnd
        if (!popHwnd || !WinExist("ahk_id " popHwnd))
            return false

        popGui := GuiFromHwnd(popHwnd)
        langCtrl := 0, editCtrl := 0, copyCtrl := 0
        for ctrl in popGui {
            if (ctrl.Type == "DDL" && !IsObject(langCtrl))
                langCtrl := ctrl
            else if (ctrl.Type == "Edit" && !IsObject(editCtrl))
                editCtrl := ctrl
            else if (ctrl.Type == "Button" && ctrl.Text == "Copy")
                copyCtrl := ctrl
        }
        if (!IsObject(langCtrl) || !IsObject(editCtrl) || !IsObject(copyCtrl))
            return false

        langId := DllCall("GetDlgCtrlID", "Ptr", langCtrl.Hwnd, "Int")
        TriggerLangChange(choiceIdx, expectedReq := 0, expectCopyEnabled := false) {
            langCtrl.Choose(choiceIdx)
            Sleep(20)
            SendMessage(0x0111, (1 << 16) | langId, langCtrl.Hwnd, popHwnd) ; WM_COMMAND CBN_SELCHANGE
            deadline := DllCall("GetTickCount64", "Int64") + 250
            loop {
                Sleep(10)
                if IsObject(expectedReq) {
                    if expectedReq.sent
                        break
                } else if expectCopyEnabled {
                    if copyCtrl.Enabled
                        break
                } else if (A_Index >= 3) {
                    break
                }
                if (DllCall("GetTickCount64", "Int64") >= deadline)
                    break
            }
        }
        TriggerLangChangeFn := TriggerLangChange

        ; Switch to B -> B's timer fires, enters WaitForResponse(0) which switches to C mid-poll!
        ; Stale B timer must abort only reqB (NOT reqC) and must leave Copy disabled until C finishes.
        TriggerLangChange(3, reqB)
        if (!reqB.openedAsync || !reqB.sent || copyCtrl.Enabled)
            return false

        deadline := DllCall("GetTickCount64", "Int64") + 1200
        while (!copyCtrl.Enabled && DllCall("GetTickCount64", "Int64") < deadline)
            Sleep(20)
        if (!reqB.aborted || reqC.aborted || !copyCtrl.Enabled || editCtrl.Value != "C-ok")
            return false

        ; Preempt DURING Send() of reqSendPreempt -> must abort reqSendPreempt and keep reqPostSend alive
        TriggerLangChange(2, reqSendPreempt)
        deadline := DllCall("GetTickCount64", "Int64") + 1200
        while (!copyCtrl.Enabled && DllCall("GetTickCount64", "Int64") < deadline)
            Sleep(20)
        if (!reqSendPreempt.aborted || reqPostSend.aborted || !copyCtrl.Enabled || editCtrl.Value != "PostSend-ok")
            return false

        ; Switch to ORIGINAL (index 1) -> synchronous reset + Copy enabled
        TriggerLangChange(1, 0, true)
        if (!copyCtrl.Enabled || editCtrl.Value != "hello")
            return false

        ; Switch to D (stays pending), then close popup mid-flight -> D must abort cleanly
        TriggerLangChange(2, reqD)
        if (!reqD.sent || copyCtrl.Enabled)
            return false
        WinClose("ahk_id " popHwnd)
        Sleep(40)
        if (!reqD.aborted || WinExist("ahk_id " popHwnd) || TextTranslatePopupHwnd != 0)
            return false

        ; 10. Verify TranslateSelectedText blocks foreign clipboard writes AND aborts on Send() preemption.
        if !CheckSelectedTextClipboardAndPreemptionGuards()
            return false

        ; 11. Verify live locked clipboard backup/clear/restore + conditional preserve + delayed rendering
        ; only when explicitly enabled via CLIPOCR_TEST_LIVE_CLIPBOARD=1.
        if (EnvGet("CLIPOCR_TEST_LIVE_CLIPBOARD") == "1") {
            if !CheckLockedClipboardAndDelayedRender()
                return false
        }

        return true
    } finally {
        if (TextTranslatePopupHwnd && WinExist("ahk_id " TextTranslatePopupHwnd))
            try WinClose("ahk_id " TextTranslatePopupHwnd)
        CONFIG_DIR := oldDir
        CONFIG_FILE := oldFile
        REG_PATH := oldReg
        TEXT_TRANSLATE_LANG := oldTxLang
        TextTranslatePopupHwnd := oldTxPopup
        try {
            if DirExist(tmpDir)
                DirDelete(tmpDir, true)
        }
    }
}

CheckSelectedTextClipboardAndPreemptionGuards() {
    global TRANSLATE_CONSENT, SELECTED_TRANSLATE_STATE, TEXT_TRANSLATE_LANG
    global CLIPBOARD_OP_IN_PROGRESS, MAIL_SIZE_CHECK_RUNNING
    oldConsent := TRANSLATE_CONSENT
    oldTxLang := TEXT_TRANSLATE_LANG
    oldClipOp := CLIPBOARD_OP_IN_PROGRESS
    oldMailCheck := MAIL_SIZE_CHECK_RUNNING
    oldState := {
        seq: SELECTED_TRANSLATE_STATE.seq,
        req: SELECTED_TRANSLATE_STATE.req,
        sourceText: SELECTED_TRANSLATE_STATE.sourceText,
        copyInProgress: SELECTED_TRANSLATE_STATE.copyInProgress,
        timerFn: SELECTED_TRANSLATE_STATE.timerFn
    }
    try {
        StopSelectedTextTranslation()
        TRANSLATE_CONSENT := true
        TEXT_TRANSLATE_LANG := "ko"
        SELECTED_TRANSLATE_STATE.copyInProgress := false
        CLIPBOARD_OP_IN_PROGRESS := false
        MAIL_SIZE_CHECK_RUNNING := false

        ; 10a. Foreign clipboard change MUST NOT start Google HTTP and MUST NOT overwrite foreign clipboard.
        foreignHttpCalls := 0
        foreignRestoreCalls := 0
        SpyForeignHttp() {
            foreignHttpCalls++
            return MockWinHttpRequest(1, false)
        }
        FakeBackupAndClear(hwnd, &saved, &seqClear) {
            saved := { ok: true, data: "" }
            seqClear := 10
            return { ok: true, reason: "ok" }
        }
        FakeRestoreForeign(saved, expectedSeq) {
            foreignRestoreCalls++
            return "restored"
        }
        foreignOps := {
            getSourceHwnd: (*) => 12345,
            backupAndClear: FakeBackupAndClear,
            waitCopy: (*) => true,
            readLocked: (*) => { ok: false, foreign: true, lockFailed: false, reason: "foreign_owner", text: "secret-foreign", seq: 99 },
            restoreLocked: FakeRestoreForeign
        }
        TranslateSelectedText(false, SpyForeignHttp, foreignOps)
        ToolTip()
        if (foreignHttpCalls != 0 || foreignRestoreCalls != 0)
            return false

        ; 10b. Compatible non-text copy (e.g. Explorer file copy) updates restore baseline to post-copy seq (30).
        nonTextRestoreSeq := 0
        nonTextHttpCalls := 0
        SpyNonTextHttp() {
            nonTextHttpCalls++
            return MockWinHttpRequest(1, false)
        }
        CaptureNonTextRestore(saved, expectedSeq) {
            nonTextRestoreSeq := expectedSeq
            return "restored"
        }
        nonTextOps := {
            getSourceHwnd: (*) => 12345,
            backupAndClear: FakeBackupAndClear,
            waitCopy: (*) => false,
            readLocked: (*) => { ok: false, foreign: false, lockFailed: false, reason: "no_text", text: "", seq: 30 },
            restoreLocked: CaptureNonTextRestore
        }
        TranslateSelectedText(false, SpyNonTextHttp, nonTextOps)
        ToolTip()
        if (nonTextHttpCalls != 0 || nonTextRestoreSeq != 30)
            return false

        ; 10c. Read lock failure MUST keep original seqAfterClear (10), never unverified seq (99).
        lockFailRestoreSeq := 0
        CaptureLockFailRestore(saved, expectedSeq) {
            lockFailRestoreSeq := expectedSeq
            return "changed"
        }
        lockFailOps := {
            getSourceHwnd: (*) => 12345,
            backupAndClear: FakeBackupAndClear,
            waitCopy: (*) => true,
            readLocked: (*) => { ok: false, foreign: false, lockFailed: true, reason: "lock_failed", text: "", seq: 99 },
            restoreLocked: CaptureLockFailRestore
        }
        TranslateSelectedText(false, SpyNonTextHttp, lockFailOps)
        ToolTip()
        if (nonTextHttpCalls != 0 || lockFailRestoreSeq != 10)
            return false

        ; 10d. Preemption DURING Send() must abort old request and must NOT overwrite newer state.
        preemptRestoreSeq := 0
        CapturePreemptRestore(saved, expectedSeq) {
            preemptRestoreSeq := expectedSeq
            return "restored"
        }
        validOps := {
            getSourceHwnd: (*) => 12345,
            backupAndClear: FakeBackupAndClear,
            waitCopy: (*) => true,
            readLocked: (*) => { ok: true, foreign: false, lockFailed: false, reason: "ok", text: "hello", seq: 20 },
            restoreLocked: CapturePreemptRestore
        }
        preemptedHttp := MockWinHttpRequest(2, false, '[[["안녕","hello"]]]', 0, (*) => (SELECTED_TRANSLATE_STATE.seq += 1))
        TranslateSelectedText(false, () => preemptedHttp, validOps)
        ToolTip()
        if (!preemptedHttp.sent || !preemptedHttp.aborted || preemptRestoreSeq != 20
            || IsObject(SELECTED_TRANSLATE_STATE.req) || SELECTED_TRANSLATE_STATE.timerFn != 0)
            return false

        ; 10e. Shared CLIPBOARD_OP_IN_PROGRESS and MAIL_SIZE_CHECK_RUNNING guards must block TranslateSelectedText cleanly.
        guardCalls := 0
        GuardSpy(*) {
            guardCalls += 1
            return 12345
        }
        CLIPBOARD_OP_IN_PROGRESS := true
        try {
            TranslateSelectedText(false, SpyNonTextHttp, { getSourceHwnd: GuardSpy })
        } finally {
            CLIPBOARD_OP_IN_PROGRESS := false
        }
        if (guardCalls != 0)
            return false

        MAIL_SIZE_CHECK_RUNNING := true
        try {
            TranslateSelectedText(false, SpyNonTextHttp, { getSourceHwnd: GuardSpy })
        } finally {
            MAIL_SIZE_CHECK_RUNNING := false
        }
        if (guardCalls != 0)
            return false

        ; 10f. Process path helpers and non-UWP child PID isolation.
        if (GetExeBaseName("C:\Program Files\Example\App.EXE") != "app.exe"
            || GetExeBaseName("helper.exe") != "helper.exe")
            return false
        selfPath := GetProcessImagePath(DllCall("GetCurrentProcessId"))
        if (selfPath == "" || SubStr(StrLower(selfPath), -4) != ".exe")
            return false
        nonUwpGui := Gui("-Caption +ToolWindow")
        nonUwpGui.Add("Text", , "child")
        try {
            nonUwpPids := GetDirectUwpChildWindowPids(nonUwpGui.Hwnd, selfPath)
            if (nonUwpPids.Count != 0)
                return false
        } finally {
            try nonUwpGui.Destroy()
        }

        return true
    } finally {
        StopSelectedTextTranslation()
        ToolTip()
        TRANSLATE_CONSENT := oldConsent
        TEXT_TRANSLATE_LANG := oldTxLang
        CLIPBOARD_OP_IN_PROGRESS := oldClipOp
        MAIL_SIZE_CHECK_RUNNING := oldMailCheck
        SELECTED_TRANSLATE_STATE.seq := oldState.seq
        SELECTED_TRANSLATE_STATE.req := oldState.req
        SELECTED_TRANSLATE_STATE.sourceText := oldState.sourceText
        SELECTED_TRANSLATE_STATE.copyInProgress := oldState.copyInProgress
        SELECTED_TRANSLATE_STATE.timerFn := oldState.timerFn
    }
}

SetBitmapToClipboardIfUnchangedForTest(pBitmap, expectedSeq, &outSeq := 0) {
    outSeq := 0
    hDib := 0
    hPng := 0
    clipOpened := false
    emptied := false
    prevCritical := 0
    criticalEntered := false
    try {
        dibBuf := BuildDibClipboardBuffer(pBitmap)
        if !IsObject(dibBuf)
            return false
        hDib := AllocClipboardGlobalFromBuffer(dibBuf)
        if !hDib
            return false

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
        if (!clipOpened || DllCall("GetClipboardSequenceNumber", "UInt") != expectedSeq)
            return false
        if !DllCall("EmptyClipboard", "Int")
            return false
        emptied := true
        if (hPng && pngFmt && DllCall("SetClipboardData", "UInt", pngFmt, "Ptr", hPng, "Ptr"))
            hPng := 0
        if !DllCall("SetClipboardData", "UInt", 8, "Ptr", hDib, "Ptr")
            return false
        hDib := 0
        outSeq := CloseClipboardAndCaptureOwnedSeq(&clipOpened)
        return outSeq != 0
    } finally {
        if (emptied && clipOpened && outSeq == 0)
            outSeq := CloseClipboardAndCaptureOwnedSeq(&clipOpened)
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

WriteClipboardTextLockedForTest(text, expectedSeq, &outSeq := 0) {
    outSeq := 0
    prevCritical := Critical("On")
    clipOpened := false
    emptied := false
    try {
        clipOpened := OpenClipboardWithRetry()
        if (!clipOpened || DllCall("GetClipboardSequenceNumber", "UInt") != expectedSeq)
            return false
        if !DllCall("EmptyClipboard", "Int")
            return false
        emptied := true
        bytes := (StrLen(text) + 1) * 2
        hMem := DllCall("GlobalAlloc", "UInt", 0x0042, "UPtr", bytes, "Ptr")
        if !hMem
            return false
        pMem := DllCall("GlobalLock", "Ptr", hMem, "Ptr")
        if !pMem {
            try DllCall("GlobalFree", "Ptr", hMem)
            return false
        }
        StrPut(text, pMem, "UTF-16")
        DllCall("GlobalUnlock", "Ptr", hMem)
        if !DllCall("SetClipboardData", "UInt", 13, "Ptr", hMem, "Ptr") {
            try DllCall("GlobalFree", "Ptr", hMem)
            return false
        }
        outSeq := CloseClipboardAndCaptureOwnedSeq(&clipOpened)
        return outSeq != 0
    } finally {
        if (emptied && clipOpened && outSeq == 0)
            outSeq := CloseClipboardAndCaptureOwnedSeq(&clipOpened)
        if clipOpened
            try DllCall("CloseClipboard")
        Critical(prevCritical)
    }
}

WriteExplicitTextAndLocaleLockedForTest(unicodeTxt, ansiTxt, localeLcid, expectedSeq, &outSeq := 0) {
    outSeq := 0
    prevCritical := Critical("On")
    clipOpened := false
    emptied := false
    try {
        clipOpened := OpenClipboardWithRetry()
        if (!clipOpened || DllCall("GetClipboardSequenceNumber", "UInt") != expectedSeq)
            return false
        if !DllCall("EmptyClipboard", "Int")
            return false
        emptied := true

        uBytes := (StrLen(unicodeTxt) + 1) * 2
        hUni := DllCall("GlobalAlloc", "UInt", 0x0042, "UPtr", uBytes, "Ptr")
        if !hUni
            return false
        pUni := DllCall("GlobalLock", "Ptr", hUni, "Ptr")
        if !pUni {
            try DllCall("GlobalFree", "Ptr", hUni)
            return false
        }
        StrPut(unicodeTxt, pUni, "UTF-16")
        DllCall("GlobalUnlock", "Ptr", hUni)
        if !DllCall("SetClipboardData", "UInt", 13, "Ptr", hUni, "Ptr") {
            try DllCall("GlobalFree", "Ptr", hUni)
            return false
        }

        aBytes := StrPut(ansiTxt, "CP0")
        hAnsi := DllCall("GlobalAlloc", "UInt", 0x0042, "UPtr", aBytes, "Ptr")
        if !hAnsi
            return false
        pAnsi := DllCall("GlobalLock", "Ptr", hAnsi, "Ptr")
        if !pAnsi {
            try DllCall("GlobalFree", "Ptr", hAnsi)
            return false
        }
        StrPut(ansiTxt, pAnsi, "CP0")
        DllCall("GlobalUnlock", "Ptr", hAnsi)
        if !DllCall("SetClipboardData", "UInt", 1, "Ptr", hAnsi, "Ptr") {
            try DllCall("GlobalFree", "Ptr", hAnsi)
            return false
        }

        hLoc := DllCall("GlobalAlloc", "UInt", 0x0042, "UPtr", 4, "Ptr")
        if !hLoc
            return false
        pLoc := DllCall("GlobalLock", "Ptr", hLoc, "Ptr")
        if !pLoc {
            try DllCall("GlobalFree", "Ptr", hLoc)
            return false
        }
        NumPut("UInt", localeLcid, pLoc, 0)
        DllCall("GlobalUnlock", "Ptr", hLoc)
        if !DllCall("SetClipboardData", "UInt", 16, "Ptr", hLoc, "Ptr") {
            try DllCall("GlobalFree", "Ptr", hLoc)
            return false
        }

        outSeq := CloseClipboardAndCaptureOwnedSeq(&clipOpened)
        return outSeq != 0
    } finally {
        if (emptied && clipOpened && outSeq == 0)
            outSeq := CloseClipboardAndCaptureOwnedSeq(&clipOpened)
        if clipOpened
            try DllCall("CloseClipboard")
        Critical(prevCritical)
    }
}

VerifyExplicitTextAndLocaleLockedForTest(expectedUnicode, expectedAnsi, expectedLocale) {
    clipOpened := false
    try {
        clipOpened := OpenClipboardWithRetry()
        if !clipOpened
            return false

        hUni := DllCall("User32\GetClipboardData", "UInt", 13, "Ptr")
        hAnsi := DllCall("User32\GetClipboardData", "UInt", 1, "Ptr")
        hLoc := DllCall("User32\GetClipboardData", "UInt", 16, "Ptr")
        if (!hUni || !hAnsi || !hLoc)
            return false

        pUni := DllCall("Kernel32\GlobalLock", "Ptr", hUni, "Ptr")
        if !pUni
            return false
        try {
            if (StrGet(pUni, "UTF-16") != expectedUnicode)
                return false
        } finally {
            DllCall("Kernel32\GlobalUnlock", "Ptr", hUni)
        }

        pAnsi := DllCall("Kernel32\GlobalLock", "Ptr", hAnsi, "Ptr")
        if !pAnsi
            return false
        try {
            if (StrGet(pAnsi, "CP0") != expectedAnsi)
                return false
        } finally {
            DllCall("Kernel32\GlobalUnlock", "Ptr", hAnsi)
        }

        pLoc := DllCall("Kernel32\GlobalLock", "Ptr", hLoc, "Ptr")
        if !pLoc
            return false
        try {
            if (NumGet(pLoc, 0, "UInt") != expectedLocale)
                return false
        } finally {
            DllCall("Kernel32\GlobalUnlock", "Ptr", hLoc)
        }

        return true
    } finally {
        if clipOpened
            try DllCall("CloseClipboard")
    }
}

WritePrivateFormatLockedForTest(fmt, val, expectedSeq, &outSeq := 0) {
    outSeq := 0
    prevCritical := Critical("On")
    clipOpened := false
    emptied := false
    try {
        clipOpened := OpenClipboardWithRetry()
        if (!clipOpened || DllCall("GetClipboardSequenceNumber", "UInt") != expectedSeq)
            return false
        if !DllCall("EmptyClipboard", "Int")
            return false
        emptied := true
        hMem := DllCall("GlobalAlloc", "UInt", 0x0042, "UPtr", 4, "Ptr")
        if !hMem
            return false
        pMem := DllCall("GlobalLock", "Ptr", hMem, "Ptr")
        if !pMem {
            try DllCall("GlobalFree", "Ptr", hMem)
            return false
        }
        NumPut("UInt", val, pMem, 0)
        DllCall("GlobalUnlock", "Ptr", hMem)
        if !DllCall("SetClipboardData", "UInt", fmt, "Ptr", hMem, "Ptr") {
            try DllCall("GlobalFree", "Ptr", hMem)
            return false
        }
        outSeq := CloseClipboardAndCaptureOwnedSeq(&clipOpened)
        return outSeq != 0
    } finally {
        if (emptied && clipOpened && outSeq == 0)
            outSeq := CloseClipboardAndCaptureOwnedSeq(&clipOpened)
        if clipOpened
            try DllCall("CloseClipboard")
        Critical(prevCritical)
    }
}

WriteOfficeGdiFormatsLockedForTest(expectedSeq, &outSeq := 0) {
    outSeq := 0
    hEmfDC := 0, hEmf := 0, hMfDC := 0, hMf := 0, hMfpMem := 0, hPal := 0
    clipOpened := false
    emptied := false
    prevCritical := Critical("On")
    try {
        hEmfDC := DllCall("Gdi32\CreateEnhMetaFileW", "Ptr", 0, "Ptr", 0, "Ptr", 0, "Ptr", 0, "Ptr")
        if !hEmfDC
            return false
        DllCall("Gdi32\Rectangle", "Ptr", hEmfDC, "Int", 0, "Int", 0, "Int", 10, "Int", 10)
        hEmf := DllCall("Gdi32\CloseEnhMetaFile", "Ptr", hEmfDC, "Ptr")
        hEmfDC := 0
        if !hEmf
            return false

        hMfDC := DllCall("Gdi32\CreateMetaFileW", "Ptr", 0, "Ptr")
        if !hMfDC
            return false
        DllCall("Gdi32\Rectangle", "Ptr", hMfDC, "Int", 0, "Int", 0, "Int", 10, "Int", 10)
        hMf := DllCall("Gdi32\CloseMetaFile", "Ptr", hMfDC, "Ptr")
        hMfDC := 0
        if !hMf
            return false

        mfpSize := (A_PtrSize == 8) ? 24 : 16
        hMfpMem := DllCall("GlobalAlloc", "UInt", 0x0042, "UPtr", mfpSize, "Ptr")
        if !hMfpMem
            return false
        pMfpMem := DllCall("GlobalLock", "Ptr", hMfpMem, "Ptr")
        if !pMfpMem
            return false
        NumPut("Int", 8, pMfpMem, 0)
        NumPut("Int", 100, pMfpMem, 4)
        NumPut("Int", 100, pMfpMem, 8)
        NumPut("Ptr", hMf, pMfpMem, A_PtrSize == 8 ? 16 : 12)
        DllCall("GlobalUnlock", "Ptr", hMfpMem)

        logPal := Buffer(12, 0)
        NumPut("UShort", 0x0300, logPal, 0)
        NumPut("UShort", 2, logPal, 2)
        NumPut("UChar", 0x11, logPal, 4), NumPut("UChar", 0x22, logPal, 5), NumPut("UChar", 0x33, logPal, 6)
        NumPut("UChar", 0x44, logPal, 8), NumPut("UChar", 0x55, logPal, 9), NumPut("UChar", 0x66, logPal, 10)
        hPal := DllCall("Gdi32\CreatePalette", "Ptr", logPal.Ptr, "Ptr")
        if !hPal
            return false

        clipOpened := OpenClipboardWithRetry()
        if (!clipOpened || DllCall("GetClipboardSequenceNumber", "UInt") != expectedSeq)
            return false
        if !DllCall("EmptyClipboard", "Int")
            return false
        emptied := true
        if !DllCall("SetClipboardData", "UInt", 14, "Ptr", hEmf, "Ptr")
            return false
        hEmf := 0
        if !DllCall("SetClipboardData", "UInt", 3, "Ptr", hMfpMem, "Ptr")
            return false
        hMfpMem := 0
        hMf := 0
        if !DllCall("SetClipboardData", "UInt", 9, "Ptr", hPal, "Ptr")
            return false
        hPal := 0

        outSeq := CloseClipboardAndCaptureOwnedSeq(&clipOpened)
        return outSeq != 0
    } finally {
        if (emptied && clipOpened && outSeq == 0)
            outSeq := CloseClipboardAndCaptureOwnedSeq(&clipOpened)
        if clipOpened
            try DllCall("CloseClipboard")
        Critical(prevCritical)
        if hEmfDC
            try {
                tmpEmf := DllCall("Gdi32\CloseEnhMetaFile", "Ptr", hEmfDC, "Ptr")
                if tmpEmf
                    DllCall("Gdi32\DeleteEnhMetaFile", "Ptr", tmpEmf)
            }
        if hMfDC
            try {
                tmpMf := DllCall("Gdi32\CloseMetaFile", "Ptr", hMfDC, "Ptr")
                if tmpMf
                    DllCall("Gdi32\DeleteMetaFile", "Ptr", tmpMf)
            }
        if hEmf
            try DllCall("Gdi32\DeleteEnhMetaFile", "Ptr", hEmf)
        if hMfpMem
            try DllCall("GlobalFree", "Ptr", hMfpMem)
        if hMf
            try DllCall("Gdi32\DeleteMetaFile", "Ptr", hMf)
        if hPal
            try DllCall("Gdi32\DeleteObject", "Ptr", hPal)
    }
}

VerifyOfficeGdiFormatsLockedForTest() {
    clipOpened := false
    try {
        clipOpened := OpenClipboardWithRetry()
        if !clipOpened
            return false
        hEmf := DllCall("User32\GetClipboardData", "UInt", 14, "Ptr")
        hMfp := DllCall("User32\GetClipboardData", "UInt", 3, "Ptr")
        hPal := DllCall("User32\GetClipboardData", "UInt", 9, "Ptr")
        if (!hEmf || !hMfp || !hPal)
            return false

        emfBits := DllCall("Gdi32\GetEnhMetaFileBits", "Ptr", hEmf, "UInt", 0, "Ptr", 0, "UInt")
        if !emfBits
            return false

        pMfp := DllCall("Kernel32\GlobalLock", "Ptr", hMfp, "Ptr")
        if !pMfp
            return false
        hMf := 0
        try hMf := NumGet(pMfp, A_PtrSize == 8 ? 16 : 12, "Ptr")
        finally DllCall("Kernel32\GlobalUnlock", "Ptr", hMfp)
        if (!hMf || !DllCall("Gdi32\GetMetaFileBitsEx", "Ptr", hMf, "UInt", 0, "Ptr", 0, "UInt"))
            return false

        palOut := Buffer(8, 0)
        gotPal := DllCall("Gdi32\GetPaletteEntries", "Ptr", hPal, "UInt", 0, "UInt", 2, "Ptr", palOut.Ptr, "UInt")
        if (gotPal != 2)
            return false
        if (NumGet(palOut, 0, "UChar") != 0x11 || NumGet(palOut, 1, "UChar") != 0x22 || NumGet(palOut, 2, "UChar") != 0x33
            || NumGet(palOut, 4, "UChar") != 0x44 || NumGet(palOut, 5, "UChar") != 0x55 || NumGet(palOut, 6, "UChar") != 0x66)
            return false
        return true
    } finally {
        if clipOpened
            try DllCall("CloseClipboard")
    }
}

WriteDistinctBitmapAndDibLockedForTest(expectedSeq, &outSeq := 0) {
    outSeq := 0
    hScreenDC := 0, hRedBmp := 0, hBlueDib := 0
    clipOpened := false
    emptied := false
    prevCritical := Critical("On")
    try {
        hScreenDC := DllCall("User32\GetDC", "Ptr", 0, "Ptr")
        if !hScreenDC
            return false

        bmi := Buffer(40, 0)
        NumPut("UInt", 40, bmi, 0)
        NumPut("Int", 4, bmi, 4)
        NumPut("Int", 4, bmi, 8)
        NumPut("UShort", 1, bmi, 12)
        NumPut("UShort", 32, bmi, 14)
        NumPut("UInt", 0, bmi, 16)
        NumPut("UInt", 64, bmi, 20)

        pRedBits := 0
        hRedBmp := DllCall("Gdi32\CreateDIBSection", "Ptr", hScreenDC, "Ptr", bmi.Ptr, "UInt", 0, "Ptr*", &pRedBits, "Ptr", 0, "UInt", 0, "Ptr")
        if (!hRedBmp || !pRedBits)
            return false
        loop 16
            NumPut("UInt", 0x80FF0000 + (A_Index - 1) * 0x00000100, pRedBits, (A_Index - 1) * 4)
        DllCall("Gdi32\GdiFlush")

        dibSize := 40 + 64
        hBlueDib := DllCall("GlobalAlloc", "UInt", 0x0042, "UPtr", dibSize, "Ptr")
        if !hBlueDib
            return false
        pBlue := DllCall("GlobalLock", "Ptr", hBlueDib, "Ptr")
        if !pBlue
            return false
        try {
            DllCall("Kernel32\RtlMoveMemory", "Ptr", pBlue, "Ptr", bmi.Ptr, "UPtr", 40)
            loop 16
                NumPut("UInt", 0xCC0000FF + (A_Index - 1) * 0x00000100, pBlue, 40 + (A_Index - 1) * 4)
        } finally {
            DllCall("Kernel32\GlobalUnlock", "Ptr", hBlueDib)
        }

        clipOpened := OpenClipboardWithRetry()
        if (!clipOpened || DllCall("GetClipboardSequenceNumber", "UInt") != expectedSeq)
            return false
        if !DllCall("EmptyClipboard", "Int")
            return false
        emptied := true
        if !DllCall("SetClipboardData", "UInt", 2, "Ptr", hRedBmp, "Ptr")
            return false
        hRedBmp := 0
        if !DllCall("SetClipboardData", "UInt", 8, "Ptr", hBlueDib, "Ptr")
            return false
        hBlueDib := 0

        outSeq := CloseClipboardAndCaptureOwnedSeq(&clipOpened)
        return outSeq != 0
    } finally {
        if (emptied && clipOpened && outSeq == 0)
            outSeq := CloseClipboardAndCaptureOwnedSeq(&clipOpened)
        if clipOpened
            try DllCall("CloseClipboard")
        Critical(prevCritical)
        if hRedBmp
            try DllCall("Gdi32\DeleteObject", "Ptr", hRedBmp)
        if hBlueDib
            try DllCall("GlobalFree", "Ptr", hBlueDib)
        if hScreenDC
            try DllCall("User32\ReleaseDC", "Ptr", 0, "Ptr", hScreenDC)
    }
}

VerifyDistinctBitmapAndDibLockedForTest() {
    hScreenDC := 0, hMemDC := 0
    clipOpened := false
    try {
        clipOpened := OpenClipboardWithRetry()
        if !clipOpened
            return false
        hBmp := DllCall("User32\GetClipboardData", "UInt", 2, "Ptr")
        hDib := DllCall("User32\GetClipboardData", "UInt", 8, "Ptr")
        if (!hBmp || !hDib)
            return false

        bm := Buffer(A_PtrSize == 8 ? 32 : 24, 0)
        if (DllCall("Gdi32\GetObjectW", "Ptr", hBmp, "Int", bm.Size, "Ptr", bm.Ptr, "Int") <= 0)
            return false
        if (NumGet(bm, 4, "Int") != 4 || NumGet(bm, 8, "Int") != 4)
            return false
        ; The restored CF_BITMAP must be a device bitmap, not a DIB section: a DIB section's pixels
        ; live in the restoring process, so other apps cannot paste it after that process exits.
        if (NumGet(bm, A_PtrSize == 8 ? 24 : 20, "Ptr") != 0)
            return false

        hScreenDC := DllCall("User32\GetDC", "Ptr", 0, "Ptr")
        hMemDC := DllCall("Gdi32\CreateCompatibleDC", "Ptr", hScreenDC, "Ptr")
        if (!hScreenDC || !hMemDC)
            return false
        bmiOut := Buffer(40, 0)
        NumPut("UInt", 40, bmiOut, 0), NumPut("Int", 4, bmiOut, 4), NumPut("Int", 4, bmiOut, 8)
        NumPut("UShort", 1, bmiOut, 12), NumPut("UShort", 32, bmiOut, 14)
        pxOut := Buffer(64, 0)
        if !DllCall("Gdi32\GetDIBits", "Ptr", hMemDC, "Ptr", hBmp, "UInt", 0, "UInt", 4, "Ptr", pxOut.Ptr, "Ptr", bmiOut.Ptr, "UInt", 0, "Int")
            return false
        loop 16 {
            if ((NumGet(pxOut, (A_Index - 1) * 4, "UInt") & 0xFFFFFF) != ((0x80FF0000 + (A_Index - 1) * 0x00000100) & 0xFFFFFF))
                return false
        }

        if (DllCall("Kernel32\GlobalSize", "Ptr", hDib, "UPtr") < 104)
            return false
        pDib := DllCall("Kernel32\GlobalLock", "Ptr", hDib, "Ptr")
        if !pDib
            return false
        try {
            if (NumGet(pDib, 0, "UInt") != 40 || NumGet(pDib, 4, "Int") != 4
                || NumGet(pDib, 8, "Int") != 4 || NumGet(pDib, 14, "UShort") != 32)
                return false
            loop 16 {
                if (NumGet(pDib, 40 + (A_Index - 1) * 4, "UInt") != (0xCC0000FF + (A_Index - 1) * 0x00000100))
                    return false
            }
        } finally {
            DllCall("Kernel32\GlobalUnlock", "Ptr", hDib)
        }
        return true
    } finally {
        if hMemDC
            try DllCall("Gdi32\DeleteDC", "Ptr", hMemDC)
        if hScreenDC
            try DllCall("User32\ReleaseDC", "Ptr", 0, "Ptr", hScreenDC)
        if clipOpened
            try DllCall("CloseClipboard")
    }
}

CheckLockedClipboardAndDelayedRender() {
    userClipSaved := { ok: false, data: "" }
    userClipRestored := false
    lastTestSeq := 0
    clrUser := BackupAndClearClipboardLocked(0, &userClipSaved, &lastTestSeq, false)
    if (!clrUser.ok || !userClipSaved.ok || !lastTestSeq)
        return false
    token := 0, bmp := 0, g := 0, brush := 0
    childPid := 0
    bakImg := { ok: false, data: "" }
    bak2 := { ok: false, data: "" }
    bakVerb := { ok: false, data: "" }
    bakGdi := { ok: false, data: "" }
    bakDistinct := { ok: false, data: "" }
    childScript := A_Temp "\clipocr_hc_delay_" DllCall("GetCurrentProcessId") ".ahk"
    readyFile := A_Temp "\clipocr_hc_delay_ready_" DllCall("GetCurrentProcessId") ".txt"
    try {
        ; 11a. PNG + CF_DIB roundtrip through BackupAndClearClipboardLocked -> RestoreClipboardIfUnchanged.
        token := Gdip_Startup()
        bmp := Gdip_CreateBitmap(16, 16)
        g := Gdip_GraphicsFromImage(bmp)
        brush := Gdip_BrushCreateSolid(0xFF1E88E5)
        Gdip_FillRectangle(g, brush, 0, 0, 16, 16)
        nextSeq := 0
        okStep := SetBitmapToClipboardIfUnchangedForTest(bmp, lastTestSeq, &nextSeq)
        if nextSeq
            lastTestSeq := nextSeq
        if !okStep
            return false

        pngFmt := DllCall("RegisterClipboardFormatW", "WStr", "PNG", "UInt")
        if (!DllCall("IsClipboardFormatAvailable", "UInt", 8) || (pngFmt && !DllCall("IsClipboardFormatAvailable", "UInt", pngFmt)))
            return false

        seqAfterClear := 0
        clrRes := BackupAndClearClipboardLocked(0, &bakImg, &seqAfterClear, false, lastTestSeq)
        if seqAfterClear
            lastTestSeq := seqAfterClear
        if (!clrRes.ok || seqAfterClear == 0 || DllCall("IsClipboardFormatAvailable", "UInt", 8))
            return false

        nextSeq := 0
        restRes := RestoreClipboardIfUnchanged(bakImg, seqAfterClear, &nextSeq)
        if nextSeq
            lastTestSeq := nextSeq
        if (restRes != "restored" || !nextSeq)
            return false
        DisposeClipboardBackup(bakImg)
        if (!DllCall("IsClipboardFormatAvailable", "UInt", 8) || (pngFmt && !DllCall("IsClipboardFormatAvailable", "UInt", pngFmt)))
            return false

        ; 11b. Conditional restore must NOT overwrite user's newer clipboard copy and must leave outSeq=0.
        nextSeq := 0
        okStep := WriteClipboardTextLockedForTest("before_copy", lastTestSeq, &nextSeq)
        if nextSeq
            lastTestSeq := nextSeq
        if !okStep
            return false
        seq2 := 0
        clr2 := BackupAndClearClipboardLocked(0, &bak2, &seq2, false, lastTestSeq)
        if seq2
            lastTestSeq := seq2
        if !clr2.ok
            return false
        nextSeq := 0
        okStep := WriteClipboardTextLockedForTest("user_newer_copy", lastTestSeq, &nextSeq)
        if nextSeq
            lastTestSeq := nextSeq
        if !okStep
            return false
        changedSeq := 999999
        if (RestoreClipboardIfUnchanged(bak2, seq2, &changedSeq) != "changed" || changedSeq != 0 || A_Clipboard != "user_newer_copy")
            return false
        DisposeClipboardBackup(bak2)

        ; 11c. RestoreClipboardIfUnchanged must report "partial" when a supported format succeeds
        ; alongside a skipped unsupported format (private format 0x200).
        okEntryBuf := Buffer(6, 0)
        StrPut("ok", okEntryBuf.Ptr, "UTF-16")
        dummyPrivBuf := Buffer(4, 0)
        NumPut("UInt", 0x12345678, dummyPrivBuf, 0)
        partialBak := { ok: true, entries: [ { fmt: 13, kind: "hglobal", data: okEntryBuf }, { fmt: 0x200, kind: "hglobal", data: dummyPrivBuf } ] }
        nextSeq := 0
        restRes := RestoreClipboardIfUnchanged(partialBak, lastTestSeq, &nextSeq)
        if nextSeq
            lastTestSeq := nextSeq
        if (restRes != "partial" || !nextSeq || A_Clipboard != "ok" || DllCall("IsClipboardFormatAvailable", "UInt", 0x200))
            return false

        ; 11d. Explicit CF_TEXT + CF_UNICODETEXT + CF_LOCALE must roundtrip verbatim without Windows re-synthesis.
        nextSeq := 0
        okStep := WriteExplicitTextAndLocaleLockedForTest("Hello", "CustomAnsi", 0x00000412, lastTestSeq, &nextSeq)
        if nextSeq
            lastTestSeq := nextSeq
        if !okStep
            return false
        seqVerbClear := 0
        clrVerb := BackupAndClearClipboardLocked(0, &bakVerb, &seqVerbClear, false, lastTestSeq)
        if seqVerbClear
            lastTestSeq := seqVerbClear
        if (!clrVerb.ok || !seqVerbClear)
            return false
        nextSeq := 0
        restRes := RestoreClipboardIfUnchanged(bakVerb, seqVerbClear, &nextSeq)
        if nextSeq
            lastTestSeq := nextSeq
        if (restRes != "restored" || !nextSeq)
            return false
        DisposeClipboardBackup(bakVerb)
        if !VerifyExplicitTextAndLocaleLockedForTest("Hello", "CustomAnsi", 0x00000412)
            return false

        ; 11e. Unsupported format (private format 0x200) must refuse before EmptyClipboard without wiping clipboard.
        nextSeq := 0
        okStep := WritePrivateFormatLockedForTest(0x200, 0xCAFEBABE, lastTestSeq, &nextSeq)
        if nextSeq
            lastTestSeq := nextSeq
        if !okStep
            return false
        badBak := { ok: false, data: "" }, badSeq := 0
        badRes := BackupAndClearClipboardLocked(0, &badBak, &badSeq, false, lastTestSeq)
        if (badRes.ok || badRes.reason != "incomplete_backup" || !DllCall("IsClipboardFormatAvailable", "UInt", 0x200))
            return false

        ; 11f. Office/Paint GDI formats (CF_ENHMETAFILE=14, CF_METAFILEPICT=3, CF_PALETTE=9) must roundtrip cleanly.
        nextSeq := 0
        okStep := WriteOfficeGdiFormatsLockedForTest(lastTestSeq, &nextSeq)
        if nextSeq
            lastTestSeq := nextSeq
        if !okStep
            return false
        seqGdiClear := 0
        clrGdi := BackupAndClearClipboardLocked(0, &bakGdi, &seqGdiClear, false, lastTestSeq)
        if seqGdiClear
            lastTestSeq := seqGdiClear
        if (!clrGdi.ok || !seqGdiClear)
            return false
        nextSeq := 0
        restRes := RestoreClipboardIfUnchanged(bakGdi, seqGdiClear, &nextSeq)
        if nextSeq
            lastTestSeq := nextSeq
        if (restRes != "restored" || !nextSeq)
            return false
        DisposeClipboardBackup(bakGdi)
        if !VerifyOfficeGdiFormatsLockedForTest()
            return false

        ; 11g. Distinct CF_BITMAP (2, red DIBSection) + CF_DIB (8, blue) must both be preserved verbatim across all 16 pixels.
        nextSeq := 0
        okStep := WriteDistinctBitmapAndDibLockedForTest(lastTestSeq, &nextSeq)
        if nextSeq
            lastTestSeq := nextSeq
        if !okStep
            return false
        seqDistClear := 0
        clrDist := BackupAndClearClipboardLocked(0, &bakDistinct, &seqDistClear, false, lastTestSeq)
        if seqDistClear
            lastTestSeq := seqDistClear
        if (!clrDist.ok || !seqDistClear)
            return false
        nextSeq := 0
        restRes := RestoreClipboardIfUnchanged(bakDistinct, seqDistClear, &nextSeq)
        if nextSeq
            lastTestSeq := nextSeq
        if (restRes != "restored" || !nextSeq)
            return false
        DisposeClipboardBackup(bakDistinct)
        if !VerifyDistinctBitmapAndDibLockedForTest()
            return false

        ; 11h. Real delayed-rendering process test when running uncompiled via AutoHotkey64.exe.
        if (!A_IsCompiled && A_AhkPath != "" && FileExist(A_AhkPath)) {
            if FileExist(readyFile)
                FileDelete(readyFile)
            if FileExist(childScript)
                FileDelete(childScript)

            seqBeforeChild := lastTestSeq
            childCode := "#Requires AutoHotkey v2.0`n"
            childCode .= "expectedSeq := " lastTestSeq "`n"
            childCode .= "g := Gui()`n"
            childCode .= "g.Show('x-32000 y-32000 w1 h1 Hide')`n"
            childCode .= "OnMessage(0x0305, RenderClip)`n"
            childCode .= "RenderClip(wParam, lParam, msg, hwnd) {`n"
            childCode .= "    if (wParam != 13)`n"
            childCode .= "        return 0`n"
            childCode .= "    txt := 'Delayed안녕'`n"
            childCode .= "    bytes := (StrLen(txt) + 1) * 2`n"
            childCode .= "    hMem := DllCall('GlobalAlloc', 'UInt', 0x0042, 'UPtr', bytes, 'Ptr')`n"
            childCode .= "    pMem := DllCall('GlobalLock', 'Ptr', hMem, 'Ptr')`n"
            childCode .= "    StrPut(txt, pMem, 'UTF-16')`n"
            childCode .= "    DllCall('GlobalUnlock', 'Ptr', hMem)`n"
            childCode .= "    DllCall('SetClipboardData', 'UInt', 13, 'Ptr', hMem)`n"
            childCode .= "    return 0`n"
            childCode .= "}`n"
            childCode .= "if !DllCall('OpenClipboard', 'Ptr', g.Hwnd, 'Int')`n"
            childCode .= "    ExitApp(2)`n"
            childCode .= "if (DllCall('GetClipboardSequenceNumber', 'UInt') != expectedSeq) {`n"
            childCode .= "    DllCall('CloseClipboard')`n"
            childCode .= "    ExitApp(3)`n"
            childCode .= "}`n"
            childCode .= "DllCall('EmptyClipboard')`n"
            childCode .= "DllCall('SetClipboardData', 'UInt', 13, 'Ptr', 0)`n"
            childCode .= "DllCall('CloseClipboard')`n"
            childCode .= "FileAppend(g.Hwnd '|' DllCall('GetCurrentProcessId'), '" readyFile "', 'UTF-8')`n"
            childCode .= "SetTimer(() => ExitApp(0), -4000)`n"
            FileAppend(childCode, childScript, "UTF-8")

            Run('"' A_AhkPath '" "' childScript '"', , "Hide", &childPid)
            waitEnd := DllCall("GetTickCount64", "Int64") + 2500
            while (!FileExist(readyFile) && DllCall("GetTickCount64", "Int64") < waitEnd)
                Sleep(20)
            if !FileExist(readyFile)
                return false

            parts := StrSplit(Trim(FileRead(readyFile, "UTF-8"), "`r`n "), "|")
            if (parts.Length < 2)
                return false
            childHwnd := Integer(parts[1])

            readRes := ReadClipboardTextLocked(childHwnd, childPid, seqBeforeChild, false)
            ; A foreign owner means someone else (e.g. the user) copied meanwhile: never adopt that
            ; sequence, so the final cleanup cannot overwrite the newer copy.
            if readRes.foreign
                return false
            if (readRes.ok && readRes.seq != 0)
                lastTestSeq := readRes.seq
            if (!readRes.ok || readRes.text != "Delayed안녕")
                return false
        }

        ; Restoring the user's original clipboard is part of the verdict (also when 11h is skipped).
        finalRestRes := RestoreUserClipboardForTest(userClipSaved, lastTestSeq, [childPid])
        if (finalRestRes != "restored")
            return false
        userClipRestored := true
        return true
    } finally {
        ; Restore while the delayed-render child is still alive so its ownership can be recognized.
        if (!userClipRestored && IsObject(userClipSaved) && userClipSaved.ok && lastTestSeq != 0)
            try RestoreUserClipboardForTest(userClipSaved, lastTestSeq, [childPid])
        if childPid
            try ProcessClose(childPid)
        try {
            if FileExist(readyFile)
                FileDelete(readyFile)
        }
        try {
            if FileExist(childScript)
                FileDelete(childScript)
        }
        if brush
            try Gdip_DeleteBrush(brush)
        if g
            try Gdip_DeleteGraphics(g)
        if bmp
            try Gdip_DisposeImage(bmp)
        if token
            try Gdip_Shutdown(token)
        DisposeClipboardBackup(bakImg)
        DisposeClipboardBackup(bak2)
        DisposeClipboardBackup(bakVerb)
        DisposeClipboardBackup(bakGdi)
        DisposeClipboardBackup(bakDistinct)
        DisposeClipboardBackup(userClipSaved)
    }
}

; Restores the user's clipboard after a live test. If the sequence moved since the last recorded
; write (e.g. a reopen to capture the owned sequence failed because another app was reading),
; the backup is still restored when the clipboard owner is this health check or its child process.
; A clipboard owned by anyone else is left untouched.
RestoreUserClipboardForTest(clipBackup, expectedSeq, ownPids := "") {
    if (!IsObject(clipBackup) || !clipBackup.ok)
        return "failed"
    firstRes := RestoreClipboardIfUnchanged(clipBackup, expectedSeq)
    if (firstRes != "changed")
        return firstRes

    ownedSeq := 0
    prevCritical := Critical("On")
    clipOpened := false
    try {
        clipOpened := OpenClipboardWithRetry()
        if !clipOpened
            return "changed"
        ownerHwnd := DllCall("User32\GetClipboardOwner", "Ptr")
        if !ownerHwnd
            return "changed"
        ownerPid := 0
        DllCall("User32\GetWindowThreadProcessId", "Ptr", ownerHwnd, "UInt*", &ownerPid)
        isOurs := (ownerHwnd == A_ScriptHwnd) || (ownerPid == DllCall("GetCurrentProcessId", "UInt"))
        if (!isOurs && IsObject(ownPids)) {
            for _, ownPid in ownPids {
                if (ownPid && ownerPid == ownPid)
                    isOurs := true
            }
        }
        if !isOurs
            return "changed"
        ownedSeq := DllCall("GetClipboardSequenceNumber", "UInt")
    } finally {
        if clipOpened
            try DllCall("CloseClipboard")
        Critical(prevCritical)
    }
    return RestoreClipboardIfUnchanged(clipBackup, ownedSeq)
}

; Writes this run's verdict to %TEMP%\ClipOCR-Pro\health-check.log and echoes failures to stdout.
; The log is informational: failing to write it must never change the verdict.
WriteHealthCheckLog(errors) {
    healthDir := GetAppTempDir()
    healthLog := healthDir "\health-check.log"
    try {
        if !DirExist(healthDir)
            DirCreate(healthDir)
        if FileExist(healthLog)
            FileDelete(healthLog)
        if (errors.Length == 0)
            FileAppend("ClipOCR-Pro health check: PASS`r`n", healthLog, "UTF-8")
        for _, message in errors
            FileAppend("FAIL: " message "`r`n", healthLog, "UTF-8")
    }
    for _, message in errors
        try FileAppend("FAIL: " message "`n", "*")
}
