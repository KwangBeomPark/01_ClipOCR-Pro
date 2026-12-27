#Requires AutoHotkey v2.0
; The default warning categories go to stdout (captured by build.ps1, which treats any warning as a
; failure) instead of a dialog that would hang headless runs.
#Warn VarUnset, StdOut
#Warn Unreachable, StdOut
#Warn LocalSameAsGlobal, StdOut
; Single-instance enforcement happens in ReplacePreviousInstance() for interactive launches only,
; so --health-check and --ocr-file never terminate a running tray instance.
#SingleInstance Off
;@Ahk2Exe-SetMainIcon ..\assets\ClipOCR-Pro.ico
;@Ahk2Exe-SetVersion 1.8.2.0
; CLI modes exit before any window or hotkey exists and must never show a dialog: this runs before
; the includes and globals so an error anywhere in startup ends the process with a FAIL line.
global CLI_MODE := (A_Args.Length > 0 && (A_Args[1] == "--health-check" || A_Args[1] == "--ocr-file")) ? A_Args[1] : ""
if (CLI_MODE != "")
    EnterCliMode()
#Include Gdip_All.ahk
#Include SuiteRegistry.ahk
#Include OcrService.ahk
#Include HealthCheck.ahk
#Include SettingsManager.ahk
#Include ClipboardSafety.ahk
#Include AnnotationTools.ahk
#Include TranslateService.ahk
#Include DashboardDialog.ahk
#Include ManualTexts.ahk

; ── App metadata ──
global APP_NAME := "ClipOCR-Pro"
global APP_VERSION := "1.8.2"
global APP_ICON_PATH := A_IsCompiled ? A_ScriptFullPath : A_ScriptDir "\..\assets\ClipOCR-Pro.ico"
global APP_SOURCE_ICON_PATH := A_ScriptDir "\..\assets\ClipOCR-Pro.ico"
global GITHUB_RELEASES_URL := "https://github.com/KwangBeomPark/01_ClipOCR-Pro/releases"
global GITHUB_LATEST_RELEASE_API := "https://api.github.com/repos/KwangBeomPark/01_ClipOCR-Pro/releases/latest"
; Translation popup font-size bounds, shared by dialog validation and settings normalization
; (defined here because the health check probes them before the settings section runs).
global TEXT_TRANSLATE_FONT_SIZE_MIN := 8
global TEXT_TRANSLATE_FONT_SIZE_MAX := 18
global TEXT_TRANSLATE_FONT_SIZE_DEFAULT := 10
global ANNOTATION_COLOR_DEFAULT := "FF0000"
global ANNOTATION_LINE_WIDTH_MIN := 1
global ANNOTATION_LINE_WIDTH_MAX := 10
global ANNOTATION_LINE_WIDTH_DEFAULT := 3
global ANNOTATION_PIN_RADIUS_MIN := 10
global ANNOTATION_PIN_RADIUS_MAX := 30
global ANNOTATION_PIN_RADIUS_DEFAULT := 15
global ANNOTATION_TEXT_SIZE_MIN := 8
global ANNOTATION_TEXT_SIZE_MAX := 48
global ANNOTATION_TEXT_SIZE_DEFAULT := 14

; ── Global asset paths and initialization ──
; Keep app-owned temp files in a dedicated subfolder instead of the shared Temp root.
global APP_TEMP_DIR := GetAppTempDir()
global githubIconPath := ""

; Default runtime/setting globals initialized before CLI handlers (--health-check exits early below).
global REG_PATH := "HKCU\Software\ScreenClipTool"
global TEXT_TRANSLATE_MAX_CHARS := 5000 ; Safe maximum length for Google Text Translation GET requests
global TEXT_TRANSLATE_LANG := "ko"
global TEXT_TRANSLATE_FONT_SIZE := TEXT_TRANSLATE_FONT_SIZE_DEFAULT
global ANNOTATION_SYNC_COLOR := true
global ANNOTATION_COMMON_COLOR := ANNOTATION_COLOR_DEFAULT
global ANNOTATION_BOX_COLOR := ANNOTATION_COLOR_DEFAULT
global ANNOTATION_ARROW_COLOR := ANNOTATION_COLOR_DEFAULT
global ANNOTATION_NUMBER_BG_COLOR := ANNOTATION_COLOR_DEFAULT
global ANNOTATION_TEXT_COLOR := ANNOTATION_COLOR_DEFAULT
global ANNOTATION_BORDER_WIDTH := ANNOTATION_LINE_WIDTH_DEFAULT ; Box & arrow line width (px)
global ANNOTATION_NUMBER_PIN_RADIUS := ANNOTATION_PIN_RADIUS_DEFAULT
global ANNOTATION_TEXT_FONT_SIZE := ANNOTATION_TEXT_SIZE_DEFAULT
global ANNOTATION_TEXT_BOLD := true
global MANUAL_LANG := GetDefaultUILang() ; Also used as the general UI language for core tooltips
global TRANSLATE_CONSENT := false ; One-time consent before sending data to external translation services
global TextTranslatePopupHwnd := 0
global CAPTURE_IN_PROGRESS := false
global CAPTURE_CANCELLED := false
global CAPTURE_RELEASE := { recorded: false, x: 0, y: 0, armed: false }
global CAPTURE_HOOK_HANDLE := 0
global CAPTURE_HOOK_CB := 0
global SELECTED_TRANSLATE_STATE := { seq: 0, req: 0, sourceText: "", copyInProgress: false, timerFn: 0 }
global MAIL_SIZE_CHECK_RUNNING := false
global CLIPBOARD_OP_IN_PROGRESS := false
global CLIP_TOOLBAR_GUI := 0
global CLIP_TOOLBAR_HWND := 0
global CLIP_TOOLBAR_TARGET_HWND := 0
global CLIP_TOOLBAR_ENABLED := true
global FREEZE_ON_CAPTURE := true
global CLIP_TOOLBAR_PREF_DIRTY := false
global DASHBOARD_TOOLBAR_SYNC_FN := 0
global CLIP_TOOLBAR_DEFER_HWND := 0
global CLIP_SIZEMOVE_HWND := 0
global CLIP_LAST_CLICK := { hwnd: 0, tick: 0, mouseX: 0, mouseY: 0, winX: 0, winY: 0 }
global CLIP_TOOLBAR_BTNS := Map()
global CLIP_TOOLBAR_HOVER_HWND := 0
global ANNOTATION_MODE := ""
global ANNOTATION_TARGET_HWND := 0
global ANNOTATION_STICKY := false
global ANNOTATION_MODAL_OWNER_HWND := 0
global ANNOTATION_DRAG_ACTIVE := false
global ANNOTATION_DRAG_CANCELLED := false
global OUTPUT_IMAGE_BORDER_COLOR := "000000"
global OUTPUT_IMAGE_BORDER_WIDTH := 1

; Callable before the globals above exist (CLI error handlers run that early).
GetAppTempDir() {
    return A_Temp "\ClipOCR-Pro"
}

; Headless build/CI check for version parsing, release-asset parsing, hashing, and quality settings.
if (CLI_MODE == "--health-check")
    ExitApp(RunInternalHealthCheck())

if (CLI_MODE == "") {
    ReplacePreviousInstance()
    ; Interactive mode keeps AutoHotkey's error dialog but also records the error for support.
    OnError(LogUnhandledError)
}

; Appends "time version mode: message (file:line)" plus the call stack (file/line/function only, no
; runtime values) to %TEMP%\ClipOCR-Pro\error.log, rolling the file over at 256 KB.
LogUnhandledError(thrown, mode) {
    global APP_TEMP_DIR, APP_VERSION
    try {
        if !DirExist(APP_TEMP_DIR)
            DirCreate(APP_TEMP_DIR)
        logPath := APP_TEMP_DIR "\error.log"
        ; A failed rollover (previous log held open) must not cost the entry itself.
        if (FileExist(logPath) && FileGetSize(logPath) > 256 * 1024)
            try FileMove(logPath, logPath ".1", 1)
        entry := FormatTime(, "yyyy-MM-dd HH:mm:ss") " v" APP_VERSION " " mode ": " DescribeThrown(thrown)
        if (IsObject(thrown) && thrown.HasProp("Stack") && thrown.Stack != "")
            entry .= "`n" RTrim(thrown.Stack, "`r`n")
        FileAppend(entry "`n", logPath, "UTF-8")
    }
    return 0
}

EnterCliMode() {
    OnError(HandleCliError)
    ; Retitle the hidden main window so the title-based fallback in ReplacePreviousInstance() (kept
    ; for instances of older builds) never matches this process.
    DetectHiddenWindows(true)
    try WinSetTitle("ClipOCR-Pro CLI " A_ScriptHwnd, "ahk_id " A_ScriptHwnd)
    DetectHiddenWindows(false)
}

; "Message (File:Line)" for Error objects, the raw value otherwise.
DescribeThrown(thrown) {
    return IsObject(thrown) ? thrown.Message " (" thrown.File ":" thrown.Line ")" : String(thrown)
}

; Last-resort handler for CLI modes: report through the mode's own channel and exit 1 instead of
; showing the error dialog that would hang a headless run.
HandleCliError(thrown, mode) {
    message := "unhandled error: " DescribeThrown(thrown)
    if (CLI_MODE == "--health-check") {
        try WriteHealthCheckLog([message])
    } else {
        try FileAppend("FAIL: " message "`n", "*")
        try WriteOcrCliResult({ ok: false, engine: "", language: "", text: "", error: message })
    }
    ExitApp(1)
}

; Writes an --ocr-file result to CLIPOCR_OCR_OUTPUT as "OK|engine|language" + text or "ERROR|message".
WriteOcrCliResult(result) {
    output := result.ok ? "OK|" result.engine "|" result.language "`r`n" result.text : "ERROR|" result.error "`r`n"
    outputPath := Trim(EnvGet("CLIPOCR_OCR_OUTPUT"))
    if (outputPath != "") {
        try FileDelete(outputPath)
        FileAppend(output, outputPath, "UTF-8")
    }
}

; Equivalent of #SingleInstance Force for interactive launches, run before any startup work so
; teardown of the old instance overlaps with initialization. A named mutex serializes starters:
; a concurrently launched instance pumps messages while it waits, so it honors the exit request
; from the instance that won the mutex instead of both instances killing each other.
ReplacePreviousInstance() {
    static WAIT_OBJECT_0 := 0, WAIT_ABANDONED := 0x80, ID_FILE_EXIT := 65307, WM_COMMAND := 0x0111
    static INTERACTIVE_PROP := "ClipOCR-Pro.Interactive"
    mutex := DllCall("CreateMutexW", "Ptr", 0, "Int", false, "Str", "Local\ClipOCR-Pro.Startup", "Ptr")
    acquired := false
    deadline := A_TickCount + 5000
    while (mutex && !acquired && A_TickCount < deadline) {
        waitResult := DllCall("WaitForSingleObject", "Ptr", mutex, "UInt", 0, "UInt")
        acquired := (waitResult == WAIT_OBJECT_0 || waitResult == WAIT_ABANDONED)
        if !acquired
            Sleep(50)
    }
    ; Mark this instance as interactive so later starters target it regardless of its window title.
    DllCall("SetPropW", "Ptr", A_ScriptHwnd, "Str", INTERACTIVE_PROP, "Ptr", 1)
    previousDetect := A_DetectHiddenWindows
    DetectHiddenWindows(true)
    try {
        targets := []
        for hwnd in WinGetList("ahk_class AutoHotkey") {
            if (hwnd == A_ScriptHwnd)
                continue
            ; Only windows that carry the interactive marker are targets. The title match is a
            ; deliberately permanent fallback for instances of builds that predate the marker running
            ; from this exact path (users skip versions); it is anchored to AutoHotkey's own title
            ; format so a different script whose path merely starts with ours is never matched, and
            ; CLI processes of this build retitle their window so they never match either way.
            title := ""
            try title := WinGetTitle("ahk_id " hwnd)
            legacyPrefix := A_ScriptFullPath " - AutoHotkey"
            legacyTitle := (title = A_ScriptFullPath) || (SubStr(title, 1, StrLen(legacyPrefix)) = legacyPrefix)
            if (!DllCall("GetPropW", "Ptr", hwnd, "Str", INTERACTIVE_PROP, "Ptr") && !legacyTitle)
                continue
            pid := 0
            try pid := WinGetPID("ahk_id " hwnd)
            try PostMessage(WM_COMMAND, ID_FILE_EXIT, 0, , "ahk_id " hwnd)
            targets.Push({ hwnd: hwnd, pid: pid })
        }
        ; One shared deadline for every stale instance. Whatever is still alive afterwards is stuck
        ; in a blocking call and is ended rather than left running with the same hotkeys and tray icon.
        waitDeadline := A_TickCount + 5000
        for _, target in targets {
            remaining := Max(0, waitDeadline - A_TickCount) / 1000
            if (!WinWaitClose("ahk_id " target.hwnd, , remaining) && target.pid)
                try ProcessClose(target.pid)
        }
    } finally {
        DetectHiddenWindows(previousDetect)
        if acquired
            DllCall("ReleaseMutex", "Ptr", mutex)
        if mutex
            DllCall("CloseHandle", "Ptr", mutex)
    }
}

; Use the bundled GitHub icon asset instead of downloading one at runtime.
githubIconPath := PrepareBundledGithubIcon()

PrepareBundledGithubIcon() {
    global APP_TEMP_DIR
    ; Source run: load directly from the repository assets folder when available.
    sourceAsset := A_ScriptDir "\..\assets\github_icon.png"
    if (!A_IsCompiled && FileExist(sourceAsset))
        return sourceAsset
    ; Compiled run (or missing source): extract the embedded copy into the app temp folder.
    ; Overwriting every launch guarantees the loaded file is always our trusted asset.
    try {
        if !DirExist(APP_TEMP_DIR)
            DirCreate(APP_TEMP_DIR)
        FileInstall("..\assets\github_icon.png", APP_TEMP_DIR "\github_icon.png", 1)
        if FileExist(APP_TEMP_DIR "\github_icon.png")
            return APP_TEMP_DIR "\github_icon.png"
    }
    return ""
}

PrepareWindowsOcrHelper() {
    global APP_TEMP_DIR
    sourceHelper := A_ScriptDir "\..\scripts\Invoke-WindowsOcr.ps1"
    if (!A_IsCompiled && FileExist(sourceHelper))
        return sourceHelper
    try {
        if !DirExist(APP_TEMP_DIR)
            DirCreate(APP_TEMP_DIR)
        targetHelper := APP_TEMP_DIR "\Invoke-WindowsOcr.ps1"
        FileInstall("..\scripts\Invoke-WindowsOcr.ps1", APP_TEMP_DIR "\Invoke-WindowsOcr.ps1", 1)
        return FileExist(targetHelper) ? targetHelper : ""
    }
    return ""
}

PrepareRapidOcrHelper() {
    global APP_TEMP_DIR
    sourceHelper := A_ScriptDir "\..\scripts\Invoke-RapidOcr.py"
    if (!A_IsCompiled && FileExist(sourceHelper))
        return sourceHelper
    try {
        if !DirExist(APP_TEMP_DIR)
            DirCreate(APP_TEMP_DIR)
        targetHelper := APP_TEMP_DIR "\Invoke-RapidOcr.py"
        FileInstall("..\scripts\Invoke-RapidOcr.py", APP_TEMP_DIR "\Invoke-RapidOcr.py", 1)
        return FileExist(targetHelper) ? targetHelper : ""
    }
    return ""
}

; ── Per-Monitor DPI Aware V2: fixes scaling mismatches across monitors ──
; Use physical pixels for all coordinates so capture remains accurate across mixed-DPI monitors.
EnsurePerMonitorDpiAwareness() {
    try DllCall("SetThreadDpiAwarenessContext", "ptr", -4, "ptr")
}

EnsurePerMonitorDpiAwareness()

if !APP_GDIP_TOKEN := Gdip_Startup() {
    MsgBox("GDI+ failed to start.", APP_NAME, "Iconx 0x40000")
    ExitApp
}

OnExit AppCleanup

AppCleanup(*) {
    global APP_GDIP_TOKEN, TEMP_FILES, CLIP_TOOLBAR_GUI
    try DisarmCaptureReleaseTracking()
    try CleanupActiveOcrResources()
    try RestoreImagePasteClipboardOnExit()
    try {
        if IsObject(CLIP_TOOLBAR_GUI)
            CLIP_TOOLBAR_GUI.Destroy()
    }
    try Gdip_Shutdown(APP_GDIP_TOKEN)
    try {
        for _, filePath in TEMP_FILES {
            if FileExist(filePath)
                FileDelete(filePath)
        }
    }
}

; ── UI and behavior constants ──
global MINI_SIZE := 80          ; Minimized window size (px)
global MINI_OPACITY := 128      ; Minimized opacity (0-255)
global WINDOW_BORDER_WIDTH := 1 ; Floating capture window border width (px)
global WINDOW_BORDER_COLOR := "000000" ; Floating capture window border color (RGB hex)
global UNDO_MAX := 10           ; Maximum undo/redo steps
global MAIL_COPY_TIMEOUT_SECONDS := 3
global MAIL_SUBJECT_ALLOWANCE_BYTES := 8 * 1024
global MAIL_HEADER_ALLOWANCE_BYTES := 64 * 1024
global MAIL_ENCODING_FACTOR := 1.37

; ── User settings: keep the Registry path name for backward compatibility ──
global CLIP_WIDTH := 1000
global SAVE_IMAGE_FORMAT := "png" ; Ctrl+S output format: jpg or png
global JPG_QUALITY := 90 ; Ctrl+S JPG save and size-estimate quality
global TEXT_TRANSLATE_HOTKEY := "#CapsLock"
global IMAGE_TRANSLATE_LANGS := "ko,en,pl"
global SAVE_FOLDER := "" ; Ctrl+S save destination; empty means Desktop (backward compatible)
global SAVE_FOLDER_SOURCE := "desktop"
global AUTO_CLIPBOARD := true
global CAPTURE_HOTKEY := "#LButton"
global OCR_ENGINE := "auto"
global OCR_LANGUAGES := "ko-KR,en-US"

; ── Runtime state ──
global TRAY_TEXT_TRANSLATE_ITEM := ""
global OcrResultPopupHwnd := 0
global OCR_EXTRACT_SEQ := 0
global DashboardHwnd := 0
global ManualHwnd := 0
global TEXT_SOURCE_LAST_HWND := 0
global TEMP_FILES := []
global UPDATE_CHECK_STATE := { status: "idle", latestVersion: "", releaseUrl: GITHUB_RELEASES_URL,
    downloadUrl: "", assetName: "", assetSize: 0, sha256: "", releaseNotes: "", lastError: "", request: 0,
    startedTick: 0, statusCtrl: 0, detailCtrl: 0, notesCtrl: 0, updateBtn: 0, dashboardHwnd: 0 }

; One-time migration: import legacy registry settings into UserSetting\config.ini if available.
try EnsureSettingsMigration()
catch Error as err {
    MsgBox("Settings migration could not be completed. Your existing settings were preserved.`nCheck that the settings folder is writable, then restart ClipOCR-Pro.`n`n" err.Message, "Settings Migration Failed", 262160)
    ExitApp()
}
CleanLegacyShortcuts()

if TryReadLocalSetting("ClipboardWidth", &savedWidth)
    CLIP_WIDTH := NormalizeClipWidth(savedWidth)
else
    CLIP_WIDTH := 1000

if TryReadLocalSetting("ClipBorderColor", &savedBorderColor)
    WINDOW_BORDER_COLOR := NormalizeClipBorderColor(savedBorderColor)
else
    WINDOW_BORDER_COLOR := "000000"

if TryReadLocalSetting("ClipBorderWidth", &savedBorderWidth)
    WINDOW_BORDER_WIDTH := NormalizeClipBorderWidth(savedBorderWidth)
else
    WINDOW_BORDER_WIDTH := 1

if TryReadLocalSetting("JpegQuality", &savedQuality)
    JPG_QUALITY := NormalizeJpegQuality(savedQuality)
else
    JPG_QUALITY := 90

if TryReadLocalSetting("SaveImageFormat", &savedFormat)
    SAVE_IMAGE_FORMAT := NormalizeSaveImageFormat(savedFormat)
else
    SAVE_IMAGE_FORMAT := "png"

if TryReadLocalSetting("OutputImageBorderColor", &savedOutputBorderColor)
    OUTPUT_IMAGE_BORDER_COLOR := NormalizeClipBorderColor(savedOutputBorderColor)
else
    OUTPUT_IMAGE_BORDER_COLOR := "000000"

hasOutputBorderWidth := TryReadLocalSetting("OutputImageBorderWidth", &savedOutputBorderWidth)
hasLegacyOutputBorder := false
savedLegacyOutputBorder := ""
if !hasOutputBorderWidth
    hasLegacyOutputBorder := TryReadLocalSetting("OutputImageBorder", &savedLegacyOutputBorder)
OUTPUT_IMAGE_BORDER_WIDTH := ResolveOutputImageBorderWidth(hasOutputBorderWidth, savedOutputBorderWidth,
    hasLegacyOutputBorder, savedLegacyOutputBorder)

if (TryReadLocalSetting("TranslateLang", &savedLang) && IsTextTranslateLangSupported(savedLang))
    TEXT_TRANSLATE_LANG := savedLang
else
    TEXT_TRANSLATE_LANG := "ko"

if (TryReadLocalSetting("TranslateHotkey", &savedHotkey) && IsTextTranslateHotkeySupported(savedHotkey))
    TEXT_TRANSLATE_HOTKEY := savedHotkey
else
    TEXT_TRANSLATE_HOTKEY := "#CapsLock"

if TryReadLocalSetting("TextTranslateFontSize", &savedFontSize)
    TEXT_TRANSLATE_FONT_SIZE := NormalizeTextTranslateFontSize(savedFontSize)
else
    TEXT_TRANSLATE_FONT_SIZE := 10

if TryReadLocalSetting("ImageTranslateLangs", &savedImageLangs)
    IMAGE_TRANSLATE_LANGS := NormalizeLangCodeList(savedImageLangs)
else
    IMAGE_TRANSLATE_LANGS := NormalizeLangCodeList(IMAGE_TRANSLATE_LANGS)

if (TryReadLocalSetting("ManualLang", &savedManualLang) && (savedManualLang == "ko" || savedManualLang == "en" || savedManualLang == "pl" || savedManualLang == "de" || savedManualLang == "fr" || savedManualLang == "es"))
    MANUAL_LANG := savedManualLang
else
    MANUAL_LANG := GetDefaultUILang()

if TryReadLocalSetting("TranslateConsent", &savedConsent)
    TRANSLATE_CONSENT := (Trim(String(savedConsent)) == "1")
else
    TRANSLATE_CONSENT := false

LoadAnnotationSettings()

localSaveFound := TryReadLocalSetting("SaveFolder", &localSaveFolder)
suiteSaveFound := false
suiteSaveFolder := ""
if !localSaveFound
    suiteSaveFound := Suite_TryGetCommonSetting("ClipOCR", "CaptureOutputDir", &suiteSaveFolder)
resolvedSaveFolder := ResolveSaveFolderSetting(localSaveFound, localSaveFolder, suiteSaveFound, suiteSaveFolder)
SAVE_FOLDER := resolvedSaveFolder.folder
SAVE_FOLDER_SOURCE := resolvedSaveFolder.source

localAutoFound := TryReadLocalSetting("AutoClipboard", &localAutoClipboard)
suiteAutoFound := false
suiteAutoClipboard := ""
if !localAutoFound
    suiteAutoFound := Suite_TryGetAppSetting("ClipOCR", "AutoClipboard", &suiteAutoClipboard)
AUTO_CLIPBOARD := ResolveBooleanSetting(localAutoFound, localAutoClipboard, suiteAutoFound, suiteAutoClipboard, true)

if TryReadLocalSetting("ClipToolbarEnabled", &savedToolbarEnabled)
    CLIP_TOOLBAR_ENABLED := NormalizeClipToolbarEnabled(savedToolbarEnabled)
else
    CLIP_TOOLBAR_ENABLED := true

if TryReadLocalSetting("FreezeCapture", &savedFreezeCapture)
    FREEZE_ON_CAPTURE := NormalizeFreezeOnCapture(savedFreezeCapture)
else
    FREEZE_ON_CAPTURE := true

localCaptureFound := TryReadLocalSetting("CaptureHotkey", &localCaptureHotkey)
suiteCaptureFound := false
suiteCaptureHotkey := ""
if !localCaptureFound
    suiteCaptureFound := Suite_TryGetAppSetting("ClipOCR", "CaptureHotkey", &suiteCaptureHotkey)
captureHotkeyValue := localCaptureFound ? localCaptureHotkey : (suiteCaptureFound ? suiteCaptureHotkey : "Win+Drag")
CAPTURE_HOTKEY := NormalizeCaptureHotkey(captureHotkeyValue)

localOcrEngineFound := TryReadLocalSetting("OcrEngine", &localOcrEngine)
suiteOcrEngineFound := false
suiteOcrEngine := ""
if !localOcrEngineFound
    suiteOcrEngineFound := Suite_TryGetAppSetting("ClipOCR", "OcrEngine", &suiteOcrEngine)
OCR_ENGINE := NormalizeOcrEngine(localOcrEngineFound ? localOcrEngine : (suiteOcrEngineFound ? suiteOcrEngine : "auto"))

localOcrLanguagesFound := TryReadLocalSetting("OcrLanguages", &localOcrLanguages)
suiteOcrLanguagesFound := false
suiteOcrLanguages := ""
if !localOcrLanguagesFound
    suiteOcrLanguagesFound := Suite_TryGetAppSetting("ClipOCR", "OcrLanguages", &suiteOcrLanguages)
OCR_LANGUAGES := ResolveOcrLanguages(localOcrLanguagesFound ? localOcrLanguages
    : (suiteOcrLanguagesFound ? suiteOcrLanguages : DEFAULT_OCR_LANGUAGES))

; Support/QA entry point for testing the exact source and compiled OCR paths without UI automation.
if (CLI_MODE == "--ocr-file") {
    if (A_Args.Length > 1) {
        cliLanguages := A_Args.Length > 2 ? A_Args[3] : OCR_LANGUAGES
        cliEngine := A_Args.Length > 3 ? A_Args[4] : OCR_ENGINE
        cliResult := RunOcrOnFile(A_Args[2], cliEngine, cliLanguages)
    } else {
        ; A malformed CLI call must still exit here; falling through would start a second tray instance.
        cliResult := { ok: false, engine: "", language: "", text: "", error: "usage: --ocr-file <image> [languages] [engine]" }
    }
    WriteOcrCliResult(cliResult)
    ExitApp(cliResult.ok ? 0 : 2)
}

; ── System tray icon and menu customization ──
try {
    if FileExist(APP_ICON_PATH)
        TraySetIcon(APP_ICON_PATH)
    else if FileExist(APP_SOURCE_ICON_PATH)
        TraySetIcon(APP_SOURCE_ICON_PATH)
    else
        TraySetIcon("shell32.dll", 260) ; Scissors icon fallback
} catch {
    ; Ignore failures and keep the default icon.
}
A_IconTip := APP_NAME
Tray := A_TrayMenu
Tray.Delete()
Tray.Add("📸 Capture (Win+Left-Drag)", StartTrayCapture)
Tray.Add("🔤 Instant OCR (Win+Shift+Drag)", (*) => InstantOcrCapture(true))
TRAY_TEXT_TRANSLATE_ITEM := "🌐 Translate Selected Text (" GetTextTranslateHotkeyLabel(TEXT_TRANSLATE_HOTKEY) ")"
Tray.Add(TRAY_TEXT_TRANSLATE_ITEM, (*) => TranslateSelectedText(true))
Tray.Add("⚙️ Preferences && About", (*) => ShowDashboardDialog())
Tray.Add()
Tray.Add("📐 Sort All Clips (Ctrl+Left)", (*) => SCW_SortCascade())
Tray.Add("🔽 Minimize All (Ctrl+Up)", (*) => SCW_MinimizeAll())
Tray.Add("🔼 Restore All (Ctrl+Down)", (*) => SCW_RestoreAll())
Tray.Add("❌ Close All Clips (Ctrl+Esc)", (*) => SCW_CloseAll())
Tray.Add()
Tray.Add("🔄 Reload Script", (*) => Reload())
Tray.Add("🚪 Exit App", (*) => ExitApp())

; ── Capture window and context-menu state ──
global ClipWins := Map()
global RightClickedHwnd := 0
global ClipMenu := Menu()

; Google Image Translation submenu for target-language selection.
global ImgTransMenu := Menu()

UpdateImageTranslateMenu() {
    global ImgTransMenu, IMAGE_TRANSLATE_LANGS
    ImgTransMenu.Delete()
    IMAGE_TRANSLATE_LANGS := NormalizeLangCodeList(IMAGE_TRANSLATE_LANGS)

    langArray := StrSplit(IMAGE_TRANSLATE_LANGS, ",")
    if (langArray.Length == 0)
        langArray := ["ko"]

    options := GetTextTranslateLangOptions()

    for _, code in langArray {
        code := Trim(code)
        if (code == "")
            continue

        label := "🌐 Translate to " code
        for _, opt in options {
            if (opt.code == code) {
                label := "🌐 Translate to " opt.label
                break
            }
        }

        ; Bind through a local-scope function for lambda closure safety.
        BindGoogleImageTranslate(c) {
            return (*) => GoogleImageTranslate(c)
        }

        ImgTransMenu.Add(label, BindGoogleImageTranslate(code))
    }
}

UpdateImageTranslateMenu()

ClipMenu.Add("🔤 1. Extract Text (Local OCR)", ExtractTextFromRightClickedClip)
ClipMenu.Add("🌐 2. Google Translate (Image)", ImgTransMenu)
ClipMenu.Add() ; Separator

ClipMenu.Add("▢ 3. Box Outline (Shift+Drag)", MenuHandler)
ClipMenu.Add("🟨 4. Yellow Highlight (Ctrl+Drag)", MenuHandler)
ClipMenu.Add("🟩 5. Green Highlight (Alt+Drag)", MenuHandler)
ClipMenu.Add("➡️ 6. Arrow (Shift+Alt+Drag)", MenuHandler)
ClipMenu.Add("🔢 7. Number Pin (Ctrl+Alt+Click)", MenuHandler)
ClipMenu.Add("🌫️ 8. Mosaic (Drag)", MenuHandler)
ClipMenu.Add("✍️ 9. Text Markup (Shift+Ctrl+Click)", MenuHandler)
ClipMenu.Add("↩️ 10. Undo Draw (Ctrl+Z)", MenuHandler)
ClipMenu.Add() ; Separator

ClipMenu.Add("📋 11. Copy to Clipboard (Ctrl+C)", MenuHandler)
ClipMenu.Add("💾 12. Save to File (Ctrl+S)", MenuHandler)
ClipMenu.Add("🎨 13. Copy To Paint", MenuHandler)
ClipMenu.Add() ; Separator

; 14. Clipboard width submenu
WidthMenu := Menu()
WidthMenu.Add("Original Size (Ctrl+0)", (*) => SetClipWidth(0))
WidthMenu.Add()
WidthMenu.Add("400 px (Ctrl+1)", (*) => SetClipWidth(400))
WidthMenu.Add("600 px (Ctrl+2)", (*) => SetClipWidth(600))
WidthMenu.Add("800 px (Ctrl+3)", (*) => SetClipWidth(800))
WidthMenu.Add("1000 px (Ctrl+4)", (*) => SetClipWidth(1000))
WidthMenu.Add("1200 px (Ctrl+5)", (*) => SetClipWidth(1200))
WidthMenu.Add("1400 px (Ctrl+6)", (*) => SetClipWidth(1400))
WidthMenu.Add("1600 px (Ctrl+7)", (*) => SetClipWidth(1600))
UpdateWidthMenu()

ClipMenu.Add("⚙️ 14. Clipboard Width", WidthMenu)

; 15. Persisted image format/quality preset submenu
global ImagePresetMenu := Menu()
for initPresetIndex, initPreset in GetImageSavePresetOptions()
    ImagePresetMenu.Add(initPreset.label, BindImageSavePreset(initPresetIndex))
UpdateImageSavePresetMenu()
ClipMenu.Add("🖼️ 15. Image Quality && Size", ImagePresetMenu)
ClipMenu.Add() ; Separator
ClipMenu.Add("📐 16. Sort All Clips (Ctrl+Left)", (*) => SCW_SortCascade())
ClipMenu.Add("🔽 17. Minimize All (Ctrl+Up)", (*) => SCW_MinimizeAll())
ClipMenu.Add("🔼 18. Restore All (Ctrl+Down)", (*) => SCW_RestoreAll())
ClipMenu.Add("❌ 19. Close All Clips (Ctrl+Esc)", (*) => SCW_CloseAll())
ClipMenu.Add("⚙️ 20. Preferences && About", (*) => ShowDashboardDialog())

; ── Startup welcome tooltip (skipped on first launch when the Quick Start card is shown) ──
showQuickStart := ShouldShowQuickStartCard()
if !showQuickStart {
    ToolTip(UIText("startup_ready", Map("app", APP_NAME, "hotkey", GetTextTranslateHotkeyLabel(TEXT_TRANSLATE_HOTKEY))))
    SetTimer(() => ToolTip(), -4000)
}

SetTimer(TrackLastTextSourceWindow, 250)
; Ensure the keyboard hook is active so physical LCtrl/RAlt queries ignore synthetic AltGr LCtrl.
InstallKeybdHook()
ApplyCaptureHotkey()
ApplyTextTranslateHotkey()

; Optional support/QA entry point: open the settings window directly.
if (A_Args.Length > 0 && A_Args[1] == "--settings")
    SetTimer(ShowDashboardDialog, -100)
else if showQuickStart
    SetTimer(ShowQuickStartCard, -300)

; ── Register capture-window mouse and lifecycle handlers once (they dispatch by hwnd) ──
OnMessage(0x0201, WM_LBUTTONDOWN)     ; WM_LBUTTONDOWN
OnMessage(0x0203, WM_LBUTTONDOWN)     ; WM_LBUTTONDBLCLK (double click)
OnMessage(0x0204, WM_RBUTTONDOWN)     ; WM_RBUTTONDOWN (right click)
OnMessage(0x0006, WM_ACTIVATE)        ; WM_ACTIVATE (sync floating mini toolbar)
OnMessage(0x0231, WM_ENTERSIZEMOVE)   ; WM_ENTERSIZEMOVE (suppress deferred toolbar during drag)
OnMessage(0x0232, WM_EXITSIZEMOVE)    ; WM_EXITSIZEMOVE (reposition mini toolbar after drag)
OnMessage(0x0200, WM_MOUSEMOVE_TOOLBAR) ; WM_MOUSEMOVE (mini toolbar hover tooltips)

; Hotkeys
$^#0:: EstimateOutlookWebMailSize()

#HotIf !CAPTURE_IN_PROGRESS
+#LButton:: InstantOcrCapture(false)
#HotIf

#HotIf IsClipWindowHotkeyAllowed() && IsMouseOverClipWin()
^WheelUp:: SCW_AdjustZoom(10)
^WheelDown:: SCW_AdjustZoom(-10)
!WheelUp:: SCW_AdjustOpacity(10)
!WheelDown:: SCW_AdjustOpacity(-10)
#HotIf

#HotIf CAPTURE_IN_PROGRESS
Esc:: CancelActiveCapture()
#HotIf

#HotIf ANNOTATION_DRAG_ACTIVE
*Esc:: CancelActiveAnnotationDrag()
#HotIf

#HotIf IsClipWindowHotkeyAllowed() && WinActive("ScreenClippingWindow ahk_class AutoHotkeyGUI")
^c:: SCW_Win2Clipboard()
^s:: SCW_Win2File()
^z:: SCW_Undo()
^y:: SCW_Redo()
t:: ToggleClipToolbar()
^0:: SCW_SetWidthAndCopy(0)
^1:: SCW_SetWidthAndCopy(400)
^2:: SCW_SetWidthAndCopy(600)
^3:: SCW_SetWidthAndCopy(800)
^4:: SCW_SetWidthAndCopy(1000)
^5:: SCW_SetWidthAndCopy(1200)
^6:: SCW_SetWidthAndCopy(1400)
^7:: SCW_SetWidthAndCopy(1600)
^Left:: SCW_SortCascade()
^Up:: SCW_MinimizeAll()
^Down:: SCW_RestoreAll()
Esc:: SCW_CloseWin()
^Esc:: SCW_CloseAll() ; Ctrl+Esc -> close all
#HotIf

IsClipWindowHotkeyAllowed() {
    global CAPTURE_IN_PROGRESS, ANNOTATION_DRAG_ACTIVE
    return !CAPTURE_IN_PROGRESS && !ANNOTATION_DRAG_ACTIVE
}

CancelActiveCapture(*) {
    global CAPTURE_CANCELLED
    CAPTURE_CANCELLED := true
}

RecordCaptureReleasePos(x, y) {
    global CAPTURE_RELEASE
    if (!CAPTURE_RELEASE.armed || CAPTURE_RELEASE.recorded)
        return false
    CAPTURE_RELEASE.x := x
    CAPTURE_RELEASE.y := y
    CAPTURE_RELEASE.recorded := true
    return true
}

CaptureReleaseMouseHookProc(nCode, wParam, lParam) {
    code := (nCode << 32) >> 32 ; CallbackCreate passes 32-bit signed int nCode zero-extended on 64-bit
    if (code == 0 && wParam == 0x0202 && lParam) ; HC_ACTION + WM_LBUTTONUP (per-monitor-aware screen coords in MSLLHOOKSTRUCT.pt)
        RecordCaptureReleasePos(NumGet(lParam, 0, "Int"), NumGet(lParam, 4, "Int"))
    return DllCall("user32\CallNextHookEx", "Ptr", 0, "Int", code, "UPtr", wParam, "Ptr", lParam, "Ptr")
}

InstallCaptureReleaseHook() {
    global CAPTURE_HOOK_HANDLE, CAPTURE_HOOK_CB
    if CAPTURE_HOOK_HANDLE
        return true
    cb := CallbackCreate(CaptureReleaseMouseHookProc, "Fast", 3)
    if !cb
        return false
    hMod := DllCall("kernel32\GetModuleHandleW", "Ptr", 0, "Ptr")
    hHook := DllCall("user32\SetWindowsHookExW", "Int", 14, "Ptr", cb, "Ptr", hMod, "UInt", 0, "Ptr") ; WH_MOUSE_LL
    if !hHook {
        CallbackFree(cb)
        return false
    }
    CAPTURE_HOOK_CB := cb
    CAPTURE_HOOK_HANDLE := hHook
    return true
}

UninstallCaptureReleaseHook() {
    global CAPTURE_HOOK_HANDLE, CAPTURE_HOOK_CB
    ok := true
    if CAPTURE_HOOK_HANDLE {
        if DllCall("user32\UnhookWindowsHookEx", "Ptr", CAPTURE_HOOK_HANDLE, "Int") {
            CAPTURE_HOOK_HANDLE := 0
        } else {
            ok := false
            if (A_LastError == 1404) ; ERROR_INVALID_HOOK_HANDLE
                CAPTURE_HOOK_HANDLE := 0
        }
    }
    if (!CAPTURE_HOOK_HANDLE && CAPTURE_HOOK_CB) {
        CallbackFree(CAPTURE_HOOK_CB)
        CAPTURE_HOOK_CB := 0
    }
    return ok
}

ArmCaptureReleaseTracking() {
    global CAPTURE_RELEASE
    CAPTURE_RELEASE := { recorded: false, x: 0, y: 0, armed: true }
    return InstallCaptureReleaseHook()
}

DisarmCaptureReleaseTracking() {
    global CAPTURE_RELEASE
    CAPTURE_RELEASE := { recorded: false, x: 0, y: 0, armed: false }
    return UninstallCaptureReleaseHook()
}

CancelActiveAnnotationDrag(*) {
    global ANNOTATION_DRAG_CANCELLED
    ANNOTATION_DRAG_CANCELLED := true
}

StartConfiguredCapture(*) {
    global AUTO_CLIPBOARD
    ScreenClip2Win(AUTO_CLIPBOARD ? 1 : 0, false)
}

StartTrayCapture(*) {
    global AUTO_CLIPBOARD
    ScreenClip2Win(AUTO_CLIPBOARD ? 1 : 0, true)
}

ApplyCaptureHotkey() {
    global CAPTURE_HOTKEY
    try {
        Hotkey(CAPTURE_HOTKEY, StartConfiguredCapture, "On")
        return true
    } catch as e {
        ToolTip("⚠️ 캡처 단축키 설정 실패: " e.Message)
        SetTimer(() => ToolTip(), -3000)
        return false
    }
}

/**
 * 지정한 화면 영역을 캡처하여 항상-위 플로팅 이미지 창을 생성하는 핵심 함수
 * Captures a selected screen area and displays it in a floating always-on-top window.
 * @param {Integer} clipToClipboard - 1인 경우 클립보드로 자동 복사 수행 / Auto-copy to clipboard if 1
 * @param {Boolean} fromTray - 트레이 메뉴에서 시작한 경우 true (클릭 대기 오버레이 사용) / True when launched from tray menu
 * @returns {None}
 */
ScreenClip2Win(clipToClipboard := 0, fromTray := false) {
    global CAPTURE_IN_PROGRESS, CAPTURE_CANCELLED
    if CAPTURE_IN_PROGRESS
        return
    CAPTURE_IN_PROGRESS := true
    CAPTURE_CANCELLED := false
    Area := 0
    pBitmap := 0
    bitmapTransferred := false
    try {
        EnsurePerMonitorDpiAwareness()
        Area := SelectArea(fromTray)
        if (Area.reason == "esc")
            return
        if (Area.reason == "timeout") {
            ShowTimedTooltip(UIText("capture_timeout"), 2200)
            return
        }
        if (Area.reason != "ok" || Area.W < 10 || Area.H < 10) {
            ShowTimedTooltip(UIText("capture_drag_hint"), 2200)
            return
        }

        if (Area.HasProp("pBitmap") && Area.pBitmap) {
            pBitmap := Area.pBitmap
            Area.pBitmap := 0
        } else {
            pBitmap := Gdip_BitmapFromScreen(Area.X "|" Area.Y "|" Area.W "|" Area.H)
        }
        if !pBitmap {
            ToolTip(UIText("capture_failed"))
            SetTimer(() => ToolTip(), -3000)
            return
        }

        hwnd := CreateClipWin(pBitmap, Area.X, Area.Y)
        if hwnd
            bitmapTransferred := true

        if clipToClipboard {
            WinActivate("ahk_id " hwnd)
            SCW_Win2Clipboard()
        }
    } finally {
        if (IsObject(Area) && Area.HasProp("pBitmap") && Area.pBitmap)
            try Gdip_DisposeImage(Area.pBitmap)
        if (pBitmap && !bitmapTransferred)
            try Gdip_DisposeImage(pBitmap)
        CAPTURE_CANCELLED := false
        CAPTURE_IN_PROGRESS := false
    }
}

InstantOcrCapture(fromTray := false) {
    global CAPTURE_IN_PROGRESS, CAPTURE_CANCELLED
    if CAPTURE_IN_PROGRESS
        return
    CAPTURE_IN_PROGRESS := true
    CAPTURE_CANCELLED := false
    Area := 0
    pBitmap := 0
    ocrReady := false
    try {
        EnsurePerMonitorDpiAwareness()
        Area := SelectArea(fromTray)
        if (Area.reason == "esc")
            return
        if (Area.reason == "timeout") {
            ShowTimedTooltip(UIText("capture_timeout"), 2200)
            return
        }
        if (Area.reason != "ok" || Area.W < 10 || Area.H < 10) {
            ShowTimedTooltip(UIText("capture_drag_hint"), 2200)
            return
        }
        if (Area.HasProp("pBitmap") && Area.pBitmap) {
            pBitmap := Area.pBitmap
            Area.pBitmap := 0
        } else {
            pBitmap := Gdip_BitmapFromScreen(Area.X "|" Area.Y "|" Area.W "|" Area.H)
        }
        if !pBitmap {
            ToolTip(UIText("capture_failed"))
            SetTimer(() => ToolTip(), -3000)
            return
        }
        ocrReady := true
    } finally {
        if (IsObject(Area) && Area.HasProp("pBitmap") && Area.pBitmap)
            try Gdip_DisposeImage(Area.pBitmap)
        if (pBitmap && !ocrReady)
            try Gdip_DisposeImage(pBitmap)
        CAPTURE_CANCELLED := false
        CAPTURE_IN_PROGRESS := false
    }
    ; Run OCR after releasing CAPTURE_IN_PROGRESS so the capture guard never blocks the popup.
    RunClipOcrExtraction(pBitmap, true)
}

NormalizeClipWidth(value) {
    try {
        width := Integer(value)
    } catch {
        return 1000
    }

    for _, allowed in [0, 400, 600, 800, 1000, 1200, 1400, 1600] {
        if (width == allowed)
            return allowed
    }
    return 1000
}

NormalizeJpegQuality(value) {
    try {
        quality := Integer(value)
    } catch {
        return 90
    }

    for _, allowed in [70, 80, 90] {
        if (quality == allowed)
            return allowed
    }
    return 90
}

NormalizeSaveImageFormat(value) {
    value := StrLower(Trim(String(value)))
    return (value == "jpg") ? "jpg" : "png"
}

; Stored values outside the practical range fall back to the default; the dialog rejects such input
; up front via IsValidTextTranslateFontSize so nothing is replaced silently.
NormalizeTextTranslateFontSize(value) {
    global TEXT_TRANSLATE_FONT_SIZE_DEFAULT
    return IsValidTextTranslateFontSize(value) ? Integer(value) : TEXT_TRANSLATE_FONT_SIZE_DEFAULT
}

IsValidTextTranslateFontSize(value) {
    global TEXT_TRANSLATE_FONT_SIZE_MIN, TEXT_TRANSLATE_FONT_SIZE_MAX
    try
        fontSize := Integer(value)
    catch
        return false
    return fontSize >= TEXT_TRANSLATE_FONT_SIZE_MIN && fontSize <= TEXT_TRANSLATE_FONT_SIZE_MAX
}

NormalizeLangCodeList(csvText, defaultCsv := "ko,en,pl") {
    result := []
    seen := Map()

    AddCode(code) {
        code := StrLower(Trim(code))
        if (code == "" || seen.Has(code) || !IsTextTranslateLangSupported(code))
            return
        seen[code] := true
        result.Push(code)
    }

    for _, code in StrSplit(String(csvText), ",")
        AddCode(code)

    if (result.Length == 0) {
        for _, code in StrSplit(defaultCsv, ",")
            AddCode(code)
    }

    if (result.Length == 0)
        result.Push("ko")

    normalized := ""
    for index, code in result
        normalized .= (index == 1 ? "" : ",") code
    return normalized
}

ShowTimedTooltip(message, durationMs := 5000) {
    ToolTip(message)
    SetTimer(() => ToolTip(), -durationMs)
}

; Returns a non-existing file path, appending _2, _3 ... on collision to avoid silent overwrite.
GetUniqueFilePath(dir, baseName, ext) {
    candidate := dir "\" baseName "." ext
    if !FileExist(candidate)
        return candidate
    index := 2
    loop {
        candidate := dir "\" baseName "_" index "." ext
        if !FileExist(candidate)
            return candidate
        index++
    }
}

; ── Ctrl+S save destination (local explicit value, then Suite default, then Desktop) ──
ResolveSaveFolderSetting(localFound, localValue, suiteFound, suiteValue) {
    if localFound {
        localPath := Trim(String(localValue))
        ; Blank or invalid local values deliberately fall back to Desktop, never to Suite.
        return { folder: (localPath != "" && DirExist(localPath)) ? localPath : "", source: "local" }
    }

    if suiteFound {
        suitePath := Trim(String(suiteValue))
        if (suitePath != "" && DirExist(suitePath))
            return { folder: suitePath, source: "suite" }
    }
    return { folder: "", source: "desktop" }
}

GetSaveFolder() {
    global SAVE_FOLDER
    if (SAVE_FOLDER != "" && DirExist(SAVE_FOLDER))
        return SAVE_FOLDER
    return A_Desktop
}

SetSaveFolder(folder) {
    global SAVE_FOLDER, SAVE_FOLDER_SOURCE, REG_PATH
    folder := Trim(String(folder))
    ; Store the Desktop path as empty so the default keeps following the user's Desktop.
    value := (folder == "" || folder == A_Desktop) ? "" : folder
    if !SafeRegWriteString(value, REG_PATH, "SaveFolder")
        return false
    SAVE_FOLDER := value
    SAVE_FOLDER_SOURCE := "local"
    return true
}

SetAutoClipboard(enabled) {
    global AUTO_CLIPBOARD, REG_PATH
    value := !!enabled
    if !SafeRegWriteString(value ? 1 : 0, REG_PATH, "AutoClipboard")
        return false
    AUTO_CLIPBOARD := value
    return true
}

NormalizeClipToolbarEnabled(value) {
    return NormalizeSuiteBoolean(value, true)
}

SetClipToolbarEnabled(enabled, applyUi := true) {
    global CLIP_TOOLBAR_ENABLED, CLIP_TOOLBAR_PREF_DIRTY, REG_PATH, ClipWins
    value := !!enabled
    if !SafeRegWriteString(value ? 1 : 0, REG_PATH, "ClipToolbarEnabled")
        return false
    CLIP_TOOLBAR_ENABLED := value
    CLIP_TOOLBAR_PREF_DIRTY := false
    if applyUi {
        if value {
            hwnd := WinExist("A")
            if (hwnd && IsSet(ClipWins) && ClipWins.Has(hwnd))
                ShowClipToolbarFor(hwnd)
        } else {
            HideClipToolbar()
        }
    }
    return true
}

NormalizeFreezeOnCapture(value) {
    return NormalizeSuiteBoolean(value, true)
}

SetFreezeOnCapture(enabled) {
    global FREEZE_ON_CAPTURE, REG_PATH
    value := !!enabled
    if !SafeRegWriteString(value ? 1 : 0, REG_PATH, "FreezeCapture")
        return false
    FREEZE_ON_CAPTURE := value
    return true
}

SetOcrEngine(engine) {
    global OCR_ENGINE, REG_PATH
    value := NormalizeOcrEngine(engine)
    if !SafeRegWriteString(value, REG_PATH, "OcrEngine")
        return false
    OCR_ENGINE := value
    return true
}

SetOcrLanguages(languages) {
    global OCR_LANGUAGES, REG_PATH
    normalized := NormalizeOcrLanguages(languages)
    if (normalized == "")
        return false
    if !SafeRegWriteString(normalized, REG_PATH, "OcrLanguages")
        return false
    OCR_LANGUAGES := normalized
    return true
}

SafeSaveBitmapToFile(pBitmap, filePath, quality := 75) {
    if (!pBitmap || filePath == "")
        return false
    try {
        SplitPath(filePath, , , &extension)
        if RegExMatch(extension, "i)^(jpg|jpeg|jpe|jfif)$")
            result := SaveJpegBitmapToFile(pBitmap, filePath, quality)
        else
            result := Gdip_SaveBitmapToFile(pBitmap, filePath)
        return (result == 0 && FileExist(filePath))
    } catch {
        return false
    }
}

FindImageEncoder(mimeType) {
    DllCall("gdiplus\GdipGetImageEncodersSize", "UInt*", &encoderCount := 0, "UInt*", &encoderSize := 0)
    if (!encoderCount || !encoderSize)
        return 0

    codecInfo := Buffer(encoderSize, 0)
    DllCall("gdiplus\GdipGetImageEncoders", "UInt", encoderCount, "UInt", encoderSize, "UPtr", codecInfo.Ptr)
    loop encoderCount {
        offset := (48 + 7 * A_PtrSize) * (A_Index - 1)
        mimePtr := NumGet(codecInfo, offset + 32 + 4 * A_PtrSize, "UPtr")
        if (mimePtr && StrGet(mimePtr, "UTF-16") == mimeType)
            return { buffer: codecInfo, pCodec: codecInfo.Ptr + offset }
    }
    return 0
}

SaveJpegBitmapToFile(pBitmap, filePath, quality := 85) {
    quality := Max(0, Min(100, Integer(quality)))
    encoder := FindImageEncoder("image/jpeg")
    if !IsObject(encoder)
        return -3

    qualityValue := Buffer(4, 0)
    NumPut("UInt", quality, qualityValue)
    encoderParams := Buffer(24 + 2 * A_PtrSize, 0)
    NumPut("UPtr", 1, encoderParams, 0)
    DllCall("ole32\CLSIDFromString", "WStr", "{1D5BE4B5-FA4A-452D-9CDD-5DB35105E7EB}",
        "UPtr", encoderParams.Ptr + A_PtrSize, "HRESULT")
    NumPut("UInt", 1, encoderParams, 16 + A_PtrSize)
    NumPut("UInt", 4, encoderParams, 20 + A_PtrSize)
    NumPut("UPtr", qualityValue.Ptr, encoderParams, 24 + A_PtrSize)

    return DllCall("gdiplus\GdipSaveImageToFile", "UPtr", pBitmap, "UPtr", StrPtr(filePath),
        "UPtr", encoder.pCodec, "UPtr", encoderParams.Ptr)
}

ShortErrorMessage(message, maxLen := 120) {
    message := Trim(String(message))
    if (message == "")
        message := "Unknown error"
    message := StrReplace(message, "`r`n", " ")
    message := StrReplace(message, "`n", " ")
    message := StrReplace(message, "`r", " ")
    if (StrLen(message) > maxLen)
        message := SubStr(message, 1, maxLen) "..."
    return message
}

GetCenteredPositionOnMouseMonitor(windowW, windowH) {
    CoordMode("Mouse", "Screen")
    MouseGetPos(&mx, &my)

    workLeft := 0, workTop := 0, workRight := A_ScreenWidth, workBottom := A_ScreenHeight
    try MonitorGetWorkArea(1, &workLeft, &workTop, &workRight, &workBottom)

    loop MonitorGetCount() {
        MonitorGet(A_Index, &monitorLeft, &monitorTop, &monitorRight, &monitorBottom)
        if (mx >= monitorLeft && mx < monitorRight && my >= monitorTop && my < monitorBottom) {
            MonitorGetWorkArea(A_Index, &workLeft, &workTop, &workRight, &workBottom)
            break
        }
    }

    centeredX := workLeft + (workRight - workLeft - windowW) // 2
    centeredY := workTop + (workBottom - workTop - windowH) // 2
    return {
        x: Max(workLeft, centeredX),
        y: Max(workTop, centeredY)
    }
}

GetPopupPositionNearMouse(popupW, popupH) {
    CoordMode("Mouse", "Screen")
    MouseGetPos(&mx, &my)
    workLeft := 0, workTop := 0, workRight := A_ScreenWidth, workBottom := A_ScreenHeight
    loop MonitorGetCount() {
        MonitorGetWorkArea(A_Index, &mLeft, &mTop, &mRight, &mBottom)
        if (mx >= mLeft && mx <= mRight && my >= mTop && my <= mBottom) {
            workLeft := mLeft, workTop := mTop, workRight := mRight, workBottom := mBottom
            break
        }
    }

    xMax := Max(workLeft, workRight - popupW)
    yMax := Max(workTop, workBottom - popupH)
    return {
        x: Min(Max(mx + 16, workLeft), xMax),
        y: Min(Max(my + 16, workTop), yMax)
    }
}

GetVirtualScreenBounds() {
    EnsurePerMonitorDpiAwareness()
    minL := 0, minT := 0, maxR := 0, maxB := 0
    found := false
    try {
        cnt := MonitorGetCount()
        loop cnt {
            MonitorGet(A_Index, &l, &t, &r, &b)
            if !found {
                minL := l, minT := t, maxR := r, maxB := b
                found := true
            } else {
                minL := Min(minL, l), minT := Min(minT, t)
                maxR := Max(maxR, r), maxB := Max(maxB, b)
            }
        }
    }
    if (found && maxR > minL && maxB > minT)
        return { x: minL, y: minT, w: maxR - minL, h: maxB - minT }
    vx := SysGet(76), vy := SysGet(77), vw := SysGet(78), vh := SysGet(79)
    if (vw > 0 && vh > 0)
        return { x: vx, y: vy, w: vw, h: vh }
    return { x: 0, y: 0, w: A_ScreenWidth, h: A_ScreenHeight }
}

DisposeFrozenScreenSnapshot(&frozen) {
    if !IsObject(frozen)
        return
    ; Dispose GDI+ bitmap BEFORE deleting the source HBITMAP so GDI+ never reads freed DIB memory.
    if (frozen.HasProp("pBitmap") && frozen.pBitmap) {
        try Gdip_DisposeImage(frozen.pBitmap)
        frozen.pBitmap := 0
    }
    if (frozen.HasProp("hbm") && frozen.hbm) {
        try DllCall("gdi32\DeleteObject", "Ptr", frozen.hbm, "Int")
        frozen.hbm := 0
    }
    frozen := 0
}

CaptureVirtualScreenSnapshot() {
    EnsurePerMonitorDpiAwareness()
    bounds := GetVirtualScreenBounds()
    if (bounds.w <= 0 || bounds.h <= 0)
        return 0
    chdc := 0, hbm := 0, pBits := 0, obm := 0, hhdc := 0, pBmp := 0
    handedOff := false
    try {
        chdc := DllCall("gdi32\CreateCompatibleDC", "Ptr", 0, "Ptr")
        if !chdc
            return 0
        hbm := CreateDIBSection(bounds.w, bounds.h, chdc, 32, &pBits)
        if (!hbm || !pBits)
            return 0
        obm := DllCall("gdi32\SelectObject", "Ptr", chdc, "Ptr", hbm, "Ptr")
        if (!obm || obm == -1) {
            obm := 0
            return 0
        }
        hhdc := DllCall("user32\GetDC", "Ptr", 0, "Ptr")
        if !hhdc
            return 0
        bltOk := DllCall("gdi32\BitBlt", "Ptr", chdc, "Int", 0, "Int", 0, "Int", bounds.w, "Int", bounds.h,
            "Ptr", hhdc, "Int", bounds.x, "Int", bounds.y, "UInt", 0x00CC0020, "Int")
        if DllCall("user32\ReleaseDC", "Ptr", 0, "Ptr", hhdc, "Int")
            hhdc := 0
        selRes := DllCall("gdi32\SelectObject", "Ptr", chdc, "Ptr", obm, "Ptr")
        if (selRes && selRes != -1)
            obm := 0
        if (!obm && DllCall("gdi32\DeleteDC", "Ptr", chdc, "Int"))
            chdc := 0
        if (!bltOk || obm != 0)
            return 0
        DllCall("gdi32\GdiFlush")
        ; Standard bottom-up 32bpp DIB: scan0 points to top row (last row in memory) with negative stride.
        stride := bounds.w * 4
        scan0 := pBits + (bounds.h - 1) * stride
        st := DllCall("gdiplus\GdipCreateBitmapFromScan0", "Int", bounds.w, "Int", bounds.h,
            "Int", -stride, "Int", 0x22009, "Ptr", scan0, "Ptr*", &pBmp, "Int")
        if (st != 0 || !pBmp)
            return 0
        handedOff := true
        return { pBitmap: pBmp, hbm: hbm, x: bounds.x, y: bounds.y, w: bounds.w, h: bounds.h }
    } finally {
        if hhdc
            try DllCall("user32\ReleaseDC", "Ptr", 0, "Ptr", hhdc, "Int")
        if (chdc && obm) {
            try {
                selRetry := DllCall("gdi32\SelectObject", "Ptr", chdc, "Ptr", obm, "Ptr")
                if (selRetry && selRetry != -1)
                    obm := 0
            }
        }
        if (chdc && !obm)
            try DllCall("gdi32\DeleteDC", "Ptr", chdc, "Int")
        if !handedOff {
            if pBmp
                try Gdip_DisposeImage(pBmp)
            if (hbm && !obm)
                try DllCall("gdi32\DeleteObject", "Ptr", hbm, "Int")
        }
    }
}

CropFrozenScreenBitmap(pFrozen, areaX, areaY, areaW, areaH, originX, originY) {
    if (!pFrozen || areaW <= 0 || areaH <= 0)
        return 0
    bmpW := Gdip_GetImageWidth(pFrozen)
    bmpH := Gdip_GetImageHeight(pFrozen)
    if (bmpW <= 0 || bmpH <= 0)
        return 0
    left := Max(0, Min(bmpW, areaX - originX))
    top := Max(0, Min(bmpH, areaY - originY))
    right := Max(0, Min(bmpW, areaX + areaW - originX))
    bottom := Max(0, Min(bmpH, areaY + areaH - originY))
    cw := right - left
    ch := bottom - top
    if (cw <= 0 || ch <= 0)
        return 0
    ; Always copy into a newly owned GDI+ bitmap: Gdip_CloneBitmapArea on a Scan0-backed bitmap
    ; can share the caller's DIB buffer for a full-bounds crop and crash once hbm is deleted.
    pOut := 0, g := 0, handedOff := false
    try {
        pOut := Gdip_CreateBitmap(cw, ch, 0x22009)
        if !pOut
            return 0
        g := Gdip_GraphicsFromImage(pOut)
        if !g
            return 0
        Gdip_SetCompositingMode(g, 1) ; CompositingModeSourceCopy
        Gdip_SetInterpolationMode(g, 5) ; InterpolationModeNearestNeighbor
        DllCall("gdiplus\GdipSetPixelOffsetMode", "Ptr", g, "Int", 4, "Int") ; PixelOffsetModeHalf
        drawStatus := DllCall("gdiplus\GdipDrawImageRectRectI", "Ptr", g, "Ptr", pFrozen,
            "Int", 0, "Int", 0, "Int", cw, "Int", ch,
            "Int", left, "Int", top, "Int", cw, "Int", ch,
            "Int", 2, "Ptr", 0, "Ptr", 0, "Ptr", 0, "Int") ; UnitPixel = 2
        if (drawStatus != 0)
            return 0
        handedOff := true
        return pOut
    } finally {
        if g
            try Gdip_DeleteGraphics(g)
        if (!handedOff && pOut)
            try Gdip_DisposeImage(pOut)
    }
}

SelectArea(waitForPress := false) {
    global CAPTURE_CANCELLED, CAPTURE_RELEASE, FREEZE_ON_CAPTURE
    EnsurePerMonitorDpiAwareness()
    CoordMode("Mouse", "Screen")
    CatchGui := 0
    FreezeGui := 0
    SelGui := 0
    frozen := 0
    escCancelled := false
    sizeTipShown := false
    MX := 0
    MY := 0
    MXend := 0
    MYend := 0

    try {
        DisarmCaptureReleaseTracking()
        if (waitForPress) {
            bounds := GetVirtualScreenBounds()
            CatchGui := Gui("+AlwaysOnTop -Caption +ToolWindow -DPIScale")
            CatchGui.BackColor := "000000"
            WinSetTransparent(1, CatchGui.Hwnd)
            CatchGui.Show("x" bounds.x " y" bounds.y " w" bounds.w " h" bounds.h " NA")

            ToolTip(UIText("capture_drag_prompt"))
            waitStart := DllCall("GetTickCount64", "Int64")
            pressed := false
            loop {
                if (CAPTURE_CANCELLED || GetKeyState("Esc", "P")) {
                    escCancelled := true
                    return { X: 0, Y: 0, W: 0, H: 0, reason: "esc", pBitmap: 0 }
                }
                if GetKeyState("RButton", "P") {
                    KeyWait("RButton", "T2")
                    return { X: 0, Y: 0, W: 0, H: 0, reason: "esc", pBitmap: 0 }
                }
                if GetKeyState("LButton", "P") {
                    pressed := true
                    break
                }
                if (DllCall("GetTickCount64", "Int64") - waitStart >= 15000)
                    break
                Sleep(10)
            }
            if !pressed {
                ToolTip()
                return { X: 0, Y: 0, W: 0, H: 0, reason: "timeout", pBitmap: 0 }
            }
            MouseGetPos(&MX, &MY)
            ArmCaptureReleaseTracking()
            ToolTip()
            if FREEZE_ON_CAPTURE {
                if IsObject(CatchGui) {
                    try CatchGui.Destroy()
                    CatchGui := 0
                }
                try DllCall("dwmapi\DwmFlush")
                Sleep(16)
            }
        } else if (CAPTURE_CANCELLED || GetKeyState("Esc", "P")) {
            escCancelled := true
            return { X: 0, Y: 0, W: 0, H: 0, reason: "esc", pBitmap: 0 }
        } else if !GetKeyState("LButton", "P") {
            return { X: 0, Y: 0, W: 0, H: 0, reason: "not_pressed", pBitmap: 0 }
        } else {
            MouseGetPos(&MX, &MY)
            ArmCaptureReleaseTracking()
        }

        if FREEZE_ON_CAPTURE {
            try frozen := CaptureVirtualScreenSnapshot()
            catch
                frozen := 0
            Sleep(-1) ; pump any queued WH_MOUSE_LL WM_LBUTTONUP that arrived during BitBlt
            if (IsObject(frozen) && !(CAPTURE_CANCELLED || GetKeyState("Esc", "P") || CAPTURE_RELEASE.recorded || !GetKeyState("LButton", "P"))) {
                try {
                    FreezeGui := Gui("+AlwaysOnTop -Caption +ToolWindow -DPIScale")
                    FreezeGui.MarginX := 0
                    FreezeGui.MarginY := 0
                    FreezeGui.Add("Picture", "x0 y0 w" frozen.w " h" frozen.h, "HBITMAP:*" frozen.hbm)
                    Sleep(-1) ; pump any WM_LBUTTONUP / Esc that arrived during Add("Picture")
                    if (CAPTURE_CANCELLED || GetKeyState("Esc", "P") || CAPTURE_RELEASE.recorded || !GetKeyState("LButton", "P")) {
                        try FreezeGui.Destroy()
                        FreezeGui := 0
                    } else {
                        FreezeGui.Show("x" frozen.x " y" frozen.y " w" frozen.w " h" frozen.h " NA")
                        WinGetPos(&ax, &ay, &aw, &ah, "ahk_id " FreezeGui.Hwnd)
                        if (ax != frozen.x || ay != frozen.y || aw != frozen.w || ah != frozen.h) {
                            WinMove(frozen.x, frozen.y, frozen.w, frozen.h, "ahk_id " FreezeGui.Hwnd)
                            WinGetPos(&ax, &ay, &aw, &ah, "ahk_id " FreezeGui.Hwnd)
                            if (ax != frozen.x || ay != frozen.y || aw != frozen.w || ah != frozen.h)
                                throw Error("FreezeGui bounds mismatch")
                        }
                    }
                } catch {
                    if IsObject(FreezeGui) {
                        try FreezeGui.Destroy()
                        FreezeGui := 0
                    }
                    DisposeFrozenScreenSnapshot(&frozen)
                }
            }
            if (CAPTURE_CANCELLED || GetKeyState("Esc", "P")) {
                escCancelled := true
                return { X: 0, Y: 0, W: 0, H: 0, reason: "esc", pBitmap: 0 }
            }
        }

        selOpts := "+AlwaysOnTop -Caption +Border +ToolWindow +E0x20 -DPIScale" . (IsObject(FreezeGui) ? " +Owner" FreezeGui.Hwnd : "")
        SelGui := Gui(selOpts)
        WinSetTransparent(80, SelGui.Hwnd)
        SelGui.BackColor := "Yellow"

        lastTipX := ""
        lastTipY := ""
        loop {
            if (CAPTURE_CANCELLED || GetKeyState("Esc", "P")) {
                escCancelled := true
                return { X: 0, Y: 0, W: 0, H: 0, reason: "esc", pBitmap: 0 }
            }
            if (CAPTURE_RELEASE.recorded || !GetKeyState("LButton", "P"))
                break
            Sleep(10)
            if (CAPTURE_CANCELLED || GetKeyState("Esc", "P")) {
                escCancelled := true
                return { X: 0, Y: 0, W: 0, H: 0, reason: "esc", pBitmap: 0 }
            }
            MouseGetPos(&MXend, &MYend)
            selW := Abs(MX - MXend)
            selH := Abs(MY - MYend)
            selX := (MX < MXend) ? MX : MXend
            selY := (MY < MYend) ? MY : MYend
            if (selW > 0 && selH > 0) {
                SelGui.Show("x" selX " y" selY " w" selW " h" selH " NA")
                if (MXend !== lastTipX || MYend !== lastTipY) {
                    lastTipX := MXend
                    lastTipY := MYend
                    sizeTipShown := true
                    ToolTip(selW " × " selH, , , 2)
                }
            } else if (lastTipX !== "" || lastTipY !== "") {
                SelGui.Hide()
                ToolTip(, , , 2)
                lastTipX := ""
                lastTipY := ""
            }
        }

        if !CAPTURE_RELEASE.recorded
            Sleep(-1)

        if (CAPTURE_CANCELLED || GetKeyState("Esc", "P")) {
            escCancelled := true
            return { X: 0, Y: 0, W: 0, H: 0, reason: "esc", pBitmap: 0 }
        }

        if CAPTURE_RELEASE.recorded {
            MXend := CAPTURE_RELEASE.x
            MYend := CAPTURE_RELEASE.y
        } else {
            MouseGetPos(&MXend, &MYend)
        }
        X := (MX < MXend) ? MX : MXend
        Y := (MY < MYend) ? MY : MYend
        W := Abs(MX - MXend)
        H := Abs(MY - MYend)
        isOk := (W >= 10 && H >= 10)
        croppedBmp := (isOk && IsObject(frozen) && frozen.pBitmap) ? CropFrozenScreenBitmap(frozen.pBitmap, X, Y, W, H, frozen.x, frozen.y) : 0
        return { X: X, Y: Y, W: W, H: H, reason: isOk ? "ok" : "too_small", pBitmap: croppedBmp }
    } finally {
        DisarmCaptureReleaseTracking()
        if waitForPress
            ToolTip()
        if sizeTipShown
            ToolTip(, , , 2)
        if IsObject(SelGui)
            try SelGui.Destroy()
        if IsObject(FreezeGui)
            try FreezeGui.Destroy()
        if IsObject(CatchGui)
            try CatchGui.Destroy()
        DisposeFrozenScreenSnapshot(&frozen)
        ; Keep CAPTURE_IN_PROGRESS active until physical Esc is released so held Esc key-repeat
        ; does not close existing floating clip windows via SCW_CloseWin().
        if escCancelled {
            while GetKeyState("Esc", "P")
                Sleep(15)
        }
    }
}

/**
 * 플로팅 캡처 창 GUI를 생성하고 화면에 표시하는 함수
 * Creates and displays the borderless floating clipping window GUI.
 * @param {Integer} pBitmap - GDI+ 비트맵 포인터 / GDI+ bitmap pointer
 * @param {Integer} x - 시작 X 좌표 / Start X screen coordinate
 * @param {Integer} y - 시작 Y 좌표 / Start Y screen coordinate
 * @returns {Integer} 생성된 GUI 윈도우의 HWND / The created window's HWND handle
 */
CreateClipWin(pBitmap, x, y) {
    global WINDOW_BORDER_WIDTH, WINDOW_BORDER_COLOR, ClipWins
    EnsurePerMonitorDpiAwareness()
    b := WINDOW_BORDER_WIDTH
    ClipGui := Gui("-Caption +ToolWindow +AlwaysOnTop +OwnDialogs -DPIScale", "ScreenClippingWindow")
    ClipGui.MarginX := 0
    ClipGui.MarginY := 0
    ClipGui.BackColor := WINDOW_BORDER_COLOR ; Floating capture window border color

    W := Gdip_GetImageWidth(pBitmap)
    H := Gdip_GetImageHeight(pBitmap)

    hBitmap := Gdip_CreateHBITMAPFromBitmap(pBitmap)
    Pic := ClipGui.Add("Picture", "x" b " y" b " w" W " h" H " +0x40", "HBITMAP:*" hBitmap)
    DllCall("DeleteObject", "ptr", hBitmap)

    ; Add a tiny close button in the top right
    CloseBtnSize := 16
    CloseBtnX := W + b - CloseBtnSize
    CloseBtnY := b
    CloseBtn := ClipGui.Add("Text", "x" CloseBtnX " y" CloseBtnY " w" CloseBtnSize " h" CloseBtnSize " Center +BackgroundTrans cWhite +0x200",
        "×")
    CloseBtn.SetFont("s14 Bold")
    CloseBtn.OnEvent("Click", (*) => CloseClipWin(ClipGui))
    if (W < 24 || H < 24)
        CloseBtn.Visible := false

    ; Find the lowest available number.
    assignedId := 1
    loop {
        inUse := false
        for h, info in ClipWins {
            if (info.HasProp("id") && info.id == assignedId) {
                inUse := true
                break
            }
        }
        if (!inUse)
            break
        assignedId++
    }

    ; Add a slightly smaller black layer behind the number for readability.
    NumBg := ClipGui.Add("Text", "x15 y15 w50 h50 Background222222 Hidden", "")

    ; Number shown while minimized.
    ; Keep the AHK Text control fully transparent and use GUI opacity for visibility.
    NumText := ClipGui.Add("Text", "x0 y0 w80 h80 Center 0x200 +BackgroundTrans cYellow Hidden", assignedId)
    NumText.SetFont("s24 Bold", "Verdana")

    ClipGui.Show("x" (x - b) " y" (y - b) " w" (W + b * 2) " h" (H + b * 2) " NA"
    )

    ClipGui.OnEvent("Close", (*) => CloseClipWin(ClipGui))
    hwnd := ClipGui.Hwnd
    ClipWins[hwnd] := { pBitmap: pBitmap, w: W, h: H, scalePct: 100, opacityPct: 100, borderW: b, gui: ClipGui,
        IsMinimized: false, id: assignedId, NumText: NumText, NumBg: NumBg, closeBtn: CloseBtn, picCtrl: Pic,
        UndoStack: [], UndoSeqStack: [], RedoStack: [], RedoSeqStack: [], AnnotSeq: 1, bitmapRevision: 0,
        orgX: x - b, orgY: y - b }

    ; Mouse message handlers (WM_LBUTTONDOWN/DBLCLK/RBUTTONDOWN) are registered once at startup.
    try UpdateTrayTip()
    return hwnd
}

ClampClipScalePct(pct) {
    try n := Number(pct)
    catch
        return 100
    stepped := Round(n / 10) * 10
    return Max(50, Min(200, Integer(stepped)))
}

ClampClipOpacityPct(pct) {
    try n := Number(pct)
    catch
        return 100
    stepped := Round(n / 10) * 10
    return Max(30, Min(100, Integer(stepped)))
}

GetClipDisplaySize(origW, origH, scalePct := 100) {
    clamped := ClampClipScalePct(scalePct)
    if (clamped == 100)
        return { w: origW, h: origH, actualPct: 100, clampedAtMin: false }
    scale := clamped / 100.0
    minSide := Min(origW, origH)
    clampedAtMin := false
    if (minSide > 0 && minSide * scale < 10) {
        scale := Min(1.0, 10.0 / minSide)
        clampedAtMin := true
    }
    return {
        w: Max(1, Round(origW * scale)),
        h: Max(1, Round(origH * scale)),
        actualPct: clampedAtMin ? Round(scale * 100) : clamped,
        clampedAtMin: clampedAtMin
    }
}

ApplyClipOpacity(hwnd, opacityPct) {
    clamped := ClampClipOpacityPct(opacityPct)
    if (clamped >= 100)
        WinSetTransparent("Off", "ahk_id " hwnd)
    else
        WinSetTransparent(Round(clamped * 2.55), "ahk_id " hwnd)
}

IsMouseOverClipWin() {
    global ClipWins
    MouseGetPos(, , &hoverHwnd)
    return hoverHwnd && ClipWins.Has(hoverHwnd)
}

GetWheelTargetClipHwnd(targetHwnd := 0) {
    global ClipWins
    if (targetHwnd && ClipWins.Has(targetHwnd))
        return targetHwnd
    MouseGetPos(, , &hoverHwnd)
    if (hoverHwnd && ClipWins.Has(hoverHwnd))
        return hoverHwnd
    activeHwnd := WinExist("A")
    return (activeHwnd && ClipWins.Has(activeHwnd)) ? activeHwnd : 0
}

SCW_AdjustZoom(deltaPct, targetHwnd := 0) {
    global ClipWins, WINDOW_BORDER_WIDTH, CLI_MODE, CLIP_TOOLBAR_TARGET_HWND
    hwnd := GetWheelTargetClipHwnd(targetHwnd)
    if !hwnd
        return false
    winInfo := ClipWins[hwnd]
    if winInfo.IsMinimized
        return false
    curScale := winInfo.HasProp("scalePct") ? winInfo.scalePct : 100
    prevDisp := GetClipDisplaySize(winInfo.w, winInfo.h, curScale)
    newScale := ClampClipScalePct(curScale + deltaPct)
    disp := GetClipDisplaySize(winInfo.w, winInfo.h, newScale)
    tooltipLabel := "🔍 " disp.actualPct "%" (disp.clampedAtMin ? " (min)" : "")
    if (newScale == curScale || (disp.w == prevDisp.w && disp.h == prevDisp.h)) {
        if (CLI_MODE == "")
            ShowTimedTooltip(tooltipLabel, 900)
        return true
    }
    b := winInfo.HasProp("borderW") ? winInfo.borderW : WINDOW_BORDER_WIDTH
    winInfo.scalePct := newScale
    winInfo.picCtrl.Move(b, b, disp.w, disp.h)
    if (winInfo.HasProp("closeBtn") && IsObject(winInfo.closeBtn)) {
        if (disp.w < 24 || disp.h < 24) {
            winInfo.closeBtn.Visible := false
        } else {
            winInfo.closeBtn.Move(disp.w + b - 16, b, 16, 16)
            winInfo.closeBtn.Visible := true
        }
    }
    WinMove(, , disp.w + b * 2, disp.h + b * 2, "ahk_id " hwnd)
    WinRedraw("ahk_id " hwnd)
    if (CLIP_TOOLBAR_TARGET_HWND == hwnd)
        ShowClipToolbarFor(hwnd)
    if (CLI_MODE == "")
        ShowTimedTooltip(tooltipLabel, 900)
    return true
}

SCW_AdjustOpacity(deltaPct, targetHwnd := 0) {
    global ClipWins, CLI_MODE
    hwnd := GetWheelTargetClipHwnd(targetHwnd)
    if !hwnd
        return false
    winInfo := ClipWins[hwnd]
    if winInfo.IsMinimized
        return false
    curOpacity := winInfo.HasProp("opacityPct") ? winInfo.opacityPct : 100
    newOpacity := ClampClipOpacityPct(curOpacity + deltaPct)
    winInfo.opacityPct := newOpacity
    ApplyClipOpacity(hwnd, newOpacity)
    if (CLI_MODE == "")
        ShowTimedTooltip("👁️ " newOpacity "%", 900)
    return true
}

GetClipToolbarButtonSpecs() {
    return [
        { txt: "OCR", w: 36, act: "ocr", col: "E2E8F0", font: "s8 Bold", tip: "텍스트 추출 · Extract Text" },
        { txt: "□", w: 26, act: "Red", col: "FF5252", font: "s11 Bold", tip: "빨간 박스 · Red Box (Shift+Drag)", sepBefore: true },
        { txt: "█", w: 26, act: "Yellow", col: "FACC15", font: "s9", tip: "노란 형광 · Yellow Highlight (Ctrl+Drag)" },
        { txt: "█", w: 26, act: "Green", col: "4ADE80", font: "s9", tip: "초록 형광 · Green Highlight (Alt+Drag)" },
        { txt: "➡", w: 26, act: "Arrow", col: "FB923C", font: "s10", tip: "화살표 · Arrow (Shift+Alt+Drag)" },
        { txt: "①", w: 26, act: "Number", col: "38BDF8", font: "s10 Bold", tip: "번호 핀 · Number Pin (Ctrl+Alt+Click)" },
        { txt: "▒", w: 26, act: "Mosaic", col: "CBD5E1", font: "s10", tip: "모자이크 · Mosaic" },
        { txt: "A", w: 26, act: "Text", col: "C084FC", font: "s10 Bold", tip: "텍스트 · Text Markup (Shift+Ctrl+Click)" },
        { txt: "↩", w: 26, act: "undo", col: "FFFFFF", font: "s10", tip: "실행 취소 · Undo (Ctrl+Z)", sepBefore: true },
        { txt: "↪", w: 26, act: "redo", col: "FFFFFF", font: "s10", tip: "다시 실행 · Redo (Ctrl+Y)" },
        { txt: "📋", w: 26, act: "copy", col: "FFFFFF", font: "s9", tip: "복사 · Copy (Ctrl+C)", sepBefore: true },
        { txt: "×", w: 22, act: "hide", col: "A1A1AA", font: "s10 Bold", tip: "툴바 숨기기 · Hide Toolbar (T)" }
    ]
}

EnsureClipToolbarGui() {
    global CLIP_TOOLBAR_GUI, CLIP_TOOLBAR_HWND, CLIP_TOOLBAR_BTNS
    if (IsObject(CLIP_TOOLBAR_GUI) && CLIP_TOOLBAR_HWND && DllCall("User32\IsWindow", "Ptr", CLIP_TOOLBAR_HWND, "Int"))
        return CLIP_TOOLBAR_GUI

    HideClipToolbarHoverTip()
    CLIP_TOOLBAR_BTNS := Map()

    tb := Gui("+AlwaysOnTop -Caption +ToolWindow +Border -DPIScale +E0x08000000", "ClipOCRToolbar")
    tb.BackColor := "1E1E24"
    tb.SetFont("s9", "Segoe UI")
    tb.MarginX := 0
    tb.MarginY := 0

    btns := GetClipToolbarButtonSpecs()

    BindToolbarAction(actName) {
        return (*) => HandleClipToolbarAction(actName)
    }

    xPos := 4
    for _, spec in btns {
        if (spec.HasProp("sepBefore") && spec.sepBefore) {
            xPos += 2
            tb.Add("Text", "x" xPos " y6 w1 h18 Background3F3F46", "")
            xPos += 6
        }
        initOpt := "Background2D2D35 c" spec.col
        ctrl := tb.Add("Text", "x" xPos " y3 w" spec.w " h24 Center +0x200 " initOpt, spec.txt)
        ctrl.SetFont(spec.font, "Segoe UI")
        ctrl.OnEvent("Click", BindToolbarAction(spec.act))
        CLIP_TOOLBAR_BTNS[ctrl.Hwnd] := { act: spec.act, tip: spec.tip, col: spec.col, ctrl: ctrl, visualOpt: initOpt }
        xPos += spec.w + 3
    }
    tb.tbWidth := xPos + 1
    tb.tbHeight := 30
    CLIP_TOOLBAR_GUI := tb
    CLIP_TOOLBAR_HWND := tb.Hwnd
    UpdateClipToolbarState()
    return tb
}

UpdateClipToolbarState() {
    global CLIP_TOOLBAR_BTNS, CLIP_TOOLBAR_HWND, CLIP_TOOLBAR_TARGET_HWND, ClipWins
    global ANNOTATION_STICKY, ANNOTATION_MODE, ANNOTATION_TARGET_HWND
    prevCritical := Critical("On")
    try {
        tbHwnd := CLIP_TOOLBAR_HWND
        if (!tbHwnd || !DllCall("User32\IsWindow", "Ptr", tbHwnd, "Int"))
            return
        targetHwnd := CLIP_TOOLBAR_TARGET_HWND
        winInfo := (targetHwnd != 0 && ClipWins.Has(targetHwnd)) ? ClipWins[targetHwnd] : 0
        hasTarget := IsObject(winInfo)
        canUndo := hasTarget && (winInfo.UndoStack.Length > 0)
        canRedo := hasTarget && winInfo.HasProp("RedoStack") && (winInfo.RedoStack.Length > 0)
        activeMode := (hasTarget && ANNOTATION_MODE != "" && ANNOTATION_TARGET_HWND == targetHwnd) ? ANNOTATION_MODE : ""
        isStickyActive := (ANNOTATION_STICKY && activeMode != "")

        for _, info in CLIP_TOOLBAR_BTNS {
            act := info.act
            if (act == "undo")
                opt := "Background2D2D35 c" (canUndo ? info.col : "52525B")
            else if (act == "redo")
                opt := "Background2D2D35 c" (canRedo ? info.col : "52525B")
            else if (isStickyActive && act == activeMode)
                opt := (act == "Number") ? "Background1D4ED8 cFFFFFF" : ("Background1E3A8A c" info.col)
            else if (activeMode != "" && act == activeMode)
                opt := "Background475569 c" info.col
            else
                opt := "Background2D2D35 c" info.col

            if (info.visualOpt != opt) {
                try {
                    info.ctrl.Opt(opt)
                    info.ctrl.Redraw()
                    info.visualOpt := opt
                }
            }
        }
    } finally {
        Critical(prevCritical)
    }
}

HideClipToolbarHoverTip() {
    global CLIP_TOOLBAR_HOVER_HWND
    SetTimer(PollClipToolbarHover, 0)
    if CLIP_TOOLBAR_HOVER_HWND {
        CLIP_TOOLBAR_HOVER_HWND := 0
        ToolTip(, , , 3)
    }
}

PollClipToolbarHover() {
    global CLIP_TOOLBAR_HWND, CLIP_TOOLBAR_BTNS
    if (!CLIP_TOOLBAR_HWND || !DllCall("User32\IsWindow", "Ptr", CLIP_TOOLBAR_HWND, "Int")
        || !DllCall("User32\IsWindowVisible", "Ptr", CLIP_TOOLBAR_HWND, "Int")) {
        HideClipToolbarHoverTip()
        return
    }
    mWin := 0, mCtrl := 0
    try MouseGetPos(, , &mWin, &mCtrl, 2)
    if (mWin != CLIP_TOOLBAR_HWND || !CLIP_TOOLBAR_BTNS.Has(mCtrl))
        HideClipToolbarHoverTip()
}

WM_MOUSEMOVE_TOOLBAR(wParam, lParam, msg, hwnd) {
    global CLIP_TOOLBAR_HWND, CLIP_TOOLBAR_BTNS, CLIP_TOOLBAR_HOVER_HWND, CLI_MODE
    if (CLI_MODE != "" || !CLIP_TOOLBAR_HWND || !CLIP_TOOLBAR_BTNS.Has(hwnd))
        return
    if (CLIP_TOOLBAR_HOVER_HWND == hwnd)
        return
    info := CLIP_TOOLBAR_BTNS[hwnd]
    CLIP_TOOLBAR_HOVER_HWND := hwnd
    try {
        WinGetPos(&tbX, &tbY, &tbW, &tbH, "ahk_id " CLIP_TOOLBAR_HWND)
        bx := tbX, by := tbY, bw := 0, bh := 0
        GetControlScreenRect(hwnd, &bx, &by, &bw, &bh)
        wa := GetMonitorWorkAreaForWindow(CLIP_TOOLBAR_HWND)
        tipY := tbY - 26
        if (tipY < wa.top)
            tipY := tbY + tbH + 4
        prevCoord := CoordMode("ToolTip", "Screen")
        try ToolTip(info.tip, bx, tipY, 3)
        finally CoordMode("ToolTip", prevCoord)
    }
    SetTimer(PollClipToolbarHover, 150)
}

HandleClipToolbarAction(actName) {
    global CLIP_TOOLBAR_TARGET_HWND, ClipWins, ANNOTATION_STICKY, ANNOTATION_MODE, ANNOTATION_TARGET_HWND
    HideClipToolbarHoverTip()
    if (actName == "hide") {
        ToggleClipToolbar(false)
        return
    }
    hwnd := CLIP_TOOLBAR_TARGET_HWND
    if (!hwnd || !ClipWins.Has(hwnd)) {
        HideClipToolbar()
        return
    }
    if (actName == "ocr") {
        if ANNOTATION_STICKY
            ClearAnnotationMode()
        ExtractTextFromClipHwnd(hwnd)
    } else if (actName == "undo") {
        SCW_Undo(hwnd)
    } else if (actName == "redo") {
        SCW_Redo(hwnd)
    } else if (actName == "copy") {
        SCW_Win2Clipboard(hwnd)
    } else {
        if (ANNOTATION_STICKY && ANNOTATION_MODE == actName && ANNOTATION_TARGET_HWND == hwnd)
            ClearAnnotationMode()
        else
            StartAnnotationMode(actName, hwnd, true)
    }
}

GetMonitorWorkAreaForWindow(hwnd) {
    workLeft := 0, workTop := 0, workRight := A_ScreenWidth, workBottom := A_ScreenHeight
    ; MONITOR_DEFAULTTONEAREST = 2: picks the monitor with the largest overlap with hwnd.
    hMon := DllCall("User32\MonitorFromWindow", "Ptr", hwnd, "UInt", 2, "Ptr")
    if hMon {
        mi := Buffer(40, 0)
        NumPut("UInt", 40, mi, 0)
        if DllCall("User32\GetMonitorInfoW", "Ptr", hMon, "Ptr", mi.Ptr, "Int") {
            workLeft := NumGet(mi, 20, "Int")
            workTop := NumGet(mi, 24, "Int")
            workRight := NumGet(mi, 28, "Int")
            workBottom := NumGet(mi, 32, "Int")
        }
    }
    return { left: workLeft, top: workTop, right: workRight, bottom: workBottom }
}

ShowClipToolbarFor(hwnd) {
    global CLI_MODE, CLIP_TOOLBAR_ENABLED, CLIP_TOOLBAR_TARGET_HWND, CLIP_TOOLBAR_DEFER_HWND, ClipWins, ANNOTATION_TARGET_HWND
    if (CLIP_TOOLBAR_DEFER_HWND == hwnd) {
        CLIP_TOOLBAR_DEFER_HWND := 0
        SetTimer(ShowDeferredClipToolbar, 0)
    }
    if (CLI_MODE != "" || !CLIP_TOOLBAR_ENABLED || !hwnd || !ClipWins.Has(hwnd)) {
        HideClipToolbar()
        return
    }
    winInfo := ClipWins[hwnd]
    if winInfo.IsMinimized {
        HideClipToolbar()
        return
    }
    try WinGetPos(&wx, &wy, &ww, &wh, "ahk_id " hwnd)
    catch
        return

    tb := EnsureClipToolbarGui()
    tbClientW := tb.tbWidth
    tbClientH := tb.tbHeight
    borderPadX := DllCall("User32\GetSystemMetrics", "Int", 5, "Int") * 2 ; SM_CXBORDER * 2
    borderPadY := DllCall("User32\GetSystemMetrics", "Int", 6, "Int") * 2 ; SM_CYBORDER * 2
    outerW := tbClientW + borderPadX
    outerH := tbClientH + borderPadY

    wa := GetMonitorWorkAreaForWindow(hwnd)
    tx := Min(Max(wx, wa.left), Max(wa.left, wa.right - outerW))
    ty := wy + wh + 4
    if (ty + outerH > wa.bottom)
        ty := wy - outerH - 4
    ty := Min(Max(ty, wa.top), Max(wa.top, wa.bottom - outerH))

    CLIP_TOOLBAR_TARGET_HWND := hwnd
    if (ANNOTATION_TARGET_HWND && ANNOTATION_TARGET_HWND != hwnd)
        ClearAnnotationMode()
    UpdateClipToolbarState()
    tb.Show("x" tx " y" ty " w" tbClientW " h" tbClientH " NA")
}

HideClipToolbar() {
    global CLIP_TOOLBAR_GUI, CLIP_TOOLBAR_TARGET_HWND, CLIP_TOOLBAR_DEFER_HWND, ANNOTATION_STICKY
    HideClipToolbarHoverTip()
    CLIP_TOOLBAR_DEFER_HWND := 0
    SetTimer(ShowDeferredClipToolbar, 0)
    CLIP_TOOLBAR_TARGET_HWND := 0
    if ANNOTATION_STICKY
        ClearAnnotationMode()
    if IsObject(CLIP_TOOLBAR_GUI)
        try CLIP_TOOLBAR_GUI.Hide()
}

ToggleClipToolbar(forceState := -1) {
    global CLIP_TOOLBAR_ENABLED, CLIP_TOOLBAR_PREF_DIRTY, DASHBOARD_TOOLBAR_SYNC_FN, CLI_MODE, ClipWins
    nextState := (forceState == -1) ? !CLIP_TOOLBAR_ENABLED : (forceState ? true : false)
    saved := SetClipToolbarEnabled(nextState, false)
    if !saved {
        CLIP_TOOLBAR_ENABLED := nextState
        CLIP_TOOLBAR_PREF_DIRTY := true
    }
    if IsObject(DASHBOARD_TOOLBAR_SYNC_FN)
        try DASHBOARD_TOOLBAR_SYNC_FN()

    if CLIP_TOOLBAR_ENABLED {
        hwnd := WinExist("A")
        if (hwnd && IsSet(ClipWins) && ClipWins.Has(hwnd))
            ShowClipToolbarFor(hwnd)
        if (CLI_MODE == "") {
            msg := "🧰 Mini toolbar ON (T)" . (saved ? "" : "`r`n⚠️ Could not save toolbar preference.")
            ShowTimedTooltip(msg, saved ? 1400 : 2800)
        }
    } else {
        HideClipToolbar()
        if (CLI_MODE == "") {
            msg := "🧰 Mini toolbar OFF (press T on clip to show)" . (saved ? "" : "`r`n⚠️ Could not save toolbar preference.")
            ShowTimedTooltip(msg, saved ? 1800 : 2800)
        }
    }
    return saved
}

ShowDeferredClipToolbar() {
    global CLIP_TOOLBAR_DEFER_HWND, CLIP_SIZEMOVE_HWND, ClipWins
    hwnd := CLIP_TOOLBAR_DEFER_HWND
    CLIP_TOOLBAR_DEFER_HWND := 0
    if (!hwnd || !ClipWins.Has(hwnd) || CLIP_SIZEMOVE_HWND == hwnd)
        return
    if WinActive("ahk_id " hwnd)
        ShowClipToolbarFor(hwnd)
}

WM_ACTIVATE(wParam, lParam, msg, hwnd) {
    global ClipWins, CLIP_TOOLBAR_HWND, CLIP_TOOLBAR_TARGET_HWND, CLIP_TOOLBAR_ENABLED, CLIP_TOOLBAR_DEFER_HWND, CLIP_SIZEMOVE_HWND, ANNOTATION_MODAL_OWNER_HWND
    if !ClipWins.Has(hwnd)
        return
    activeState := wParam & 0xFFFF
    if (activeState > 0) {
        ; WA_CLICKACTIVE (2): defer toolbar show briefly so WM_LBUTTONDOWN -> drag starts with zero delay.
        if (activeState == 2 && CLIP_TOOLBAR_ENABLED) {
            CLIP_TOOLBAR_DEFER_HWND := hwnd
            SetTimer(ShowDeferredClipToolbar, -15)
        } else {
            CLIP_TOOLBAR_DEFER_HWND := 0
            SetTimer(ShowDeferredClipToolbar, 0)
            ShowClipToolbarFor(hwnd)
        }
    } else {
        ResetClipLastClickState(hwnd)
        if (CLIP_SIZEMOVE_HWND == hwnd)
            CLIP_SIZEMOVE_HWND := 0
        if (CLIP_TOOLBAR_DEFER_HWND == hwnd) {
            CLIP_TOOLBAR_DEFER_HWND := 0
            SetTimer(ShowDeferredClipToolbar, 0)
        }
        if (CLIP_TOOLBAR_TARGET_HWND == hwnd) {
            otherHwnd := lParam
            ; Keep toolbar/sticky mode only when focus moves from this clip to its own modal InputBox (GW_OWNER = 4).
            isOwnedModal := (ANNOTATION_MODAL_OWNER_HWND == hwnd && otherHwnd != 0
                && DllCall("User32\GetWindow", "Ptr", otherHwnd, "UInt", 4, "Ptr") == hwnd)
            if (!isOwnedModal && !ClipWins.Has(otherHwnd) && otherHwnd != CLIP_TOOLBAR_HWND)
                HideClipToolbar()
        }
    }
}

WM_ENTERSIZEMOVE(wParam, lParam, msg, hwnd) {
    global ClipWins, CLIP_SIZEMOVE_HWND, CLIP_TOOLBAR_DEFER_HWND
    if !ClipWins.Has(hwnd)
        return
    CLIP_SIZEMOVE_HWND := hwnd
    if (CLIP_TOOLBAR_DEFER_HWND == hwnd) {
        CLIP_TOOLBAR_DEFER_HWND := 0
        SetTimer(ShowDeferredClipToolbar, 0)
    }
}

WM_EXITSIZEMOVE(wParam, lParam, msg, hwnd) {
    global ClipWins, CLIP_TOOLBAR_TARGET_HWND, CLIP_SIZEMOVE_HWND, CLIP_LAST_CLICK
    if !ClipWins.Has(hwnd)
        return
    if (CLIP_SIZEMOVE_HWND == hwnd)
        CLIP_SIZEMOVE_HWND := 0
    if (CLIP_LAST_CLICK.hwnd == hwnd) {
        try {
            WinGetPos(&curX, &curY, , , "ahk_id " hwnd)
            if (curX != CLIP_LAST_CLICK.winX || curY != CLIP_LAST_CLICK.winY)
                ResetClipLastClickState(hwnd)
        }
    }
    if (CLIP_TOOLBAR_TARGET_HWND == hwnd || WinActive("ahk_id " hwnd))
        ShowClipToolbarFor(hwnd)
}

UpdateClipWinBorder(hwnd, winInfo) {
    global WINDOW_BORDER_WIDTH, WINDOW_BORDER_COLOR
    newB := WINDOW_BORDER_WIDTH
    oldB := winInfo.HasProp("borderW") ? winInfo.borderW : newB
    delta := newB - oldB

    if !winInfo.IsMinimized {
        WinGetPos(&curX, &curY, , , "ahk_id " hwnd)
        newX := curX - delta
        newY := curY - delta
    } else {
        newX := winInfo.orgX - delta
        newY := winInfo.orgY - delta
    }

    disp := GetClipDisplaySize(winInfo.w, winInfo.h, winInfo.HasProp("scalePct") ? winInfo.scalePct : 100)
    winInfo.gui.BackColor := WINDOW_BORDER_COLOR
    winInfo.picCtrl.Move(newB, newB, disp.w, disp.h)
    if (winInfo.HasProp("closeBtn") && IsObject(winInfo.closeBtn)) {
        if (disp.w < 24 || disp.h < 24) {
            winInfo.closeBtn.Visible := false
        } else {
            winInfo.closeBtn.Move(disp.w + newB - 16, newB, 16, 16)
            winInfo.closeBtn.Visible := true
        }
    }

    winInfo.orgX := newX
    winInfo.orgY := newY
    winInfo.borderW := newB

    if !winInfo.IsMinimized
        WinMove(newX, newY, disp.w + newB * 2, disp.h + newB * 2, "ahk_id " hwnd)
    WinRedraw("ahk_id " hwnd)
}

UpdateAllClipWinBorders() {
    global ClipWins
    for hwnd, winInfo in ClipWins {
        try UpdateClipWinBorder(hwnd, winInfo)
    }
}

MinimizeClipWin(hwnd, winInfo) {
    global MINI_SIZE, MINI_OPACITY, CLIP_TOOLBAR_TARGET_HWND
    if winInfo.IsMinimized
        return
    if (CLIP_TOOLBAR_TARGET_HWND == hwnd)
        HideClipToolbar()
    WinGetPos(&oX, &oY, , , "ahk_id " hwnd)
    winInfo.orgX := oX
    winInfo.orgY := oY
    WinMove(, , MINI_SIZE, MINI_SIZE, "ahk_id " hwnd)
    WinSetTransparent(MINI_OPACITY, "ahk_id " hwnd)
    winInfo.NumBg.Visible := true
    winInfo.NumText.Visible := true
    winInfo.NumText.Redraw()
    winInfo.IsMinimized := true
}

RestoreClipWin(hwnd, winInfo) {
    global WINDOW_BORDER_WIDTH
    if !winInfo.IsMinimized
        return
    b := winInfo.HasProp("borderW") ? winInfo.borderW : WINDOW_BORDER_WIDTH
    disp := GetClipDisplaySize(winInfo.w, winInfo.h, winInfo.HasProp("scalePct") ? winInfo.scalePct : 100)
    WinMove(winInfo.orgX, winInfo.orgY, disp.w + b * 2, disp.h + b * 2, "ahk_id " hwnd)
    ApplyClipOpacity(hwnd, winInfo.HasProp("opacityPct") ? winInfo.opacityPct : 100)
    winInfo.NumText.Visible := false
    winInfo.NumBg.Visible := false
    winInfo.IsMinimized := false
    if (WinExist("A") == hwnd)
        ShowClipToolbarFor(hwnd)
}

CloseClipWin(guiObj) {
    global CLIP_TOOLBAR_TARGET_HWND, CLIP_TOOLBAR_DEFER_HWND, CLIP_SIZEMOVE_HWND, ANNOTATION_TARGET_HWND
    prevCritical := Critical("On")
    winInfo := 0
    hwnd := 0
    try {
        hwnd := guiObj.Hwnd
        if ClipWins.Has(hwnd) {
            winInfo := ClipWins[hwnd]
            ClipWins.Delete(hwnd)
        }
    } catch {
    } finally {
        Critical(prevCritical)
    }

    if hwnd {
        ResetClipLastClickState(hwnd)
        if (CLIP_SIZEMOVE_HWND == hwnd)
            CLIP_SIZEMOVE_HWND := 0
        if (CLIP_TOOLBAR_DEFER_HWND == hwnd) {
            CLIP_TOOLBAR_DEFER_HWND := 0
            SetTimer(ShowDeferredClipToolbar, 0)
        }
    }
    if (hwnd && ANNOTATION_TARGET_HWND == hwnd)
        ClearAnnotationMode()
    if (hwnd && CLIP_TOOLBAR_TARGET_HWND == hwnd)
        HideClipToolbar()

    if IsObject(winInfo) {
        try {
            for _, bmp in winInfo.UndoStack
                try Gdip_DisposeImage(bmp)
            if winInfo.HasProp("RedoStack") {
                for _, rbmp in winInfo.RedoStack
                    try Gdip_DisposeImage(rbmp)
            }
            try Gdip_DisposeImage(winInfo.pBitmap)
        }
    }
    try guiObj.Destroy()
    UpdateTrayTip()
}

UpdateTrayTip() {
    global APP_NAME
    cnt := ClipWins.Count
    A_IconTip := APP_NAME . (cnt > 0 ? " (" cnt " clip" (cnt > 1 ? "s" : "") ")" : "")
}

ResetClipLastClickState(targetHwnd := 0) {
    global CLIP_LAST_CLICK
    if (targetHwnd == 0 || CLIP_LAST_CLICK.hwnd == targetHwnd)
        CLIP_LAST_CLICK := { hwnd: 0, tick: 0, mouseX: 0, mouseY: 0, winX: 0, winY: 0 }
}

IsClipDoubleClickCandidate(msg, hwnd, nowTick, mouseX, mouseY, winX, winY, lastClick, dblClickMs, dblClickW, dblClickH) {
    if (msg != 0x0201 && msg != 0x0203)
        return false
    if (!IsObject(lastClick) || lastClick.hwnd != hwnd || lastClick.tick <= 0)
        return false
    elapsed := nowTick - lastClick.tick
    if (elapsed < 0 || elapsed > dblClickMs)
        return false
    if (winX != lastClick.winX || winY != lastClick.winY)
        return false
    maxDx := Max(2, dblClickW // 2)
    maxDy := Max(2, dblClickH // 2)
    return Abs(mouseX - lastClick.mouseX) <= maxDx && Abs(mouseY - lastClick.mouseY) <= maxDy
}

; Disambiguates a double-click candidate on button-down so dragging never triggers accidental minimize:
; switches to "drag" as soon as the cursor moves past OS drag thresholds while LButton is held,
; confirms "click" only when released in place within dblClickMs, or "cancel" on window close / Esc (closes clip) / RButton / long hold.
WaitForClipDoubleClickOrDrag(hwnd, startX, startY, dragX, dragY, maxHoldMs := 500) {
    global ClipWins
    downTick := DllCall("GetTickCount64", "Int64")
    prevCoord := CoordMode("Mouse", "Screen")
    try {
        while GetKeyState("LButton") {
            if (!ClipWins.Has(hwnd) || !WinExist("ahk_id " hwnd)
                || GetKeyState("Esc", "P") || GetKeyState("RButton"))
                return "cancel"
            MouseGetPos(&curX, &curY)
            if (Abs(curX - startX) >= dragX || Abs(curY - startY) >= dragY)
                return "drag"
            Sleep(10)
        }
        return (DllCall("GetTickCount64", "Int64") - downTick <= maxHoldMs) ? "click" : "cancel"
    } finally {
        CoordMode("Mouse", prevCoord)
    }
}

WM_LBUTTONDOWN(wParam, lParam, msg, hwnd) {
    global ANNOTATION_MODE, ANNOTATION_TARGET_HWND, ANNOTATION_STICKY, CLIP_LAST_CLICK
    if !ClipWins.Has(hwnd)
        return

    winInfo := ClipWins[hwnd]

    ; --- Explicit modifier shortcuts (Shift: box, Ctrl: yellow, Alt: green, Shift+Ctrl: text, Shift+Alt: arrow, Ctrl+Alt: number pin) ---
    ; Checked before sticky mode so an explicit chord runs once without losing the active toolbar tool.
    lShift := GetKeyState("LShift", "P")
    rShift := GetKeyState("RShift", "P")
    lCtrl := GetKeyState("LCtrl", "P")
    rCtrl := GetKeyState("RCtrl", "P")
    lAlt := GetKeyState("LAlt", "P")
    rAlt := GetKeyState("RAlt", "P")
    hasAnyModifier := !!(lShift || rShift || lCtrl || rCtrl || lAlt || rAlt)
    modMode := ""
    if hasAnyModifier {
        layoutHasAltGr := (rAlt && lCtrl && !lAlt && !rCtrl) ? GetActiveKeyboardLayoutHasAltGr() : false
        modMode := ResolveClipModifierAnnotationMode(lShift, rShift, lCtrl, rCtrl, lAlt, rAlt, layoutHasAltGr)
    }

    clickPlan := ResolveClipClickAction(hasAnyModifier, modMode, ANNOTATION_MODE, ANNOTATION_TARGET_HWND, hwnd, ANNOTATION_STICKY)
    if (clickPlan.action == "noop") {
        ResetClipLastClickState(hwnd)
        return
    }
    if (clickPlan.action == "annotate") {
        ResetClipLastClickState(hwnd)
        if clickPlan.consumeMode {
            ANNOTATION_MODE := ""
            ANNOTATION_TARGET_HWND := 0
            ANNOTATION_STICKY := false
            SetTimer(ClearAnnotationMode, 0)
            UpdateClipToolbarState()
        }
        ToolTip()
        SCW_ApplyAnnotation(hwnd, clickPlan.mode, clickPlan.clearModeOnCancel)
        return
    }

    EnsurePerMonitorDpiAwareness()
    prevCoord := CoordMode("Mouse", "Screen")
    try MouseGetPos(&clickX, &clickY)
    finally CoordMode("Mouse", prevCoord)

    curWinX := 0, curWinY := 0
    try WinGetPos(&curWinX, &curWinY, , , "ahk_id " hwnd)
    nowTick := DllCall("GetTickCount64", "Int64")
    dblClickMs := DllCall("User32\GetDoubleClickTime", "UInt")
    dblClickW := DllCall("User32\GetSystemMetrics", "Int", 36, "Int") ; SM_CXDOUBLECLK
    dblClickH := DllCall("User32\GetSystemMetrics", "Int", 37, "Int") ; SM_CYDOUBLECLK

    if IsClipDoubleClickCandidate(msg, hwnd, nowTick, clickX, clickY, curWinX, curWinY, CLIP_LAST_CLICK, dblClickMs, dblClickW, dblClickH) {
        ResetClipLastClickState()
        dragX := Max(2, DllCall("User32\GetSystemMetrics", "Int", 68, "Int")) ; SM_CXDRAG
        dragY := Max(2, DllCall("User32\GetSystemMetrics", "Int", 69, "Int")) ; SM_CYDRAG
        outcome := WaitForClipDoubleClickOrDrag(hwnd, clickX, clickY, dragX, dragY, dblClickMs)
        if (outcome == "click") {
            if ClipWins.Has(hwnd) {
                winInfo := ClipWins[hwnd]
                if winInfo.IsMinimized
                    RestoreClipWin(hwnd, winInfo)
                else
                    MinimizeClipWin(hwnd, winInfo)
            }
            return
        }
        if (outcome == "drag" && ClipWins.Has(hwnd))
            PostMessage 0xA1, 2, , , "ahk_id " hwnd
        return
    }

    CLIP_LAST_CLICK := { hwnd: hwnd, tick: nowTick, mouseX: clickX, mouseY: clickY, winX: curWinX, winY: curWinY }

    ; Move window when clicking anywhere
    PostMessage 0xA1, 2, , , "ahk_id " hwnd
}

SCW_Win2Clipboard(targetHwnd := 0) {
    hwnd := targetHwnd ? targetHwnd : WinExist("A")
    if !ClipWins.Has(hwnd)
        return

    CopyBitmapToClipboard(ClipWins[hwnd].pBitmap)
}

SCW_SetWidthAndCopy(width) {
    hwnd := WinExist("A")
    if !ClipWins.Has(hwnd)
        return

    settingsSaved := SetClipWidth(width)
    CopyBitmapToClipboard(ClipWins[hwnd].pBitmap, settingsSaved)
}

SCW_Win2File(targetHwnd := 0) {
    hwnd := targetHwnd ? targetHwnd : WinExist("A")
    if !ClipWins.Has(hwnd)
        return

    SaveBitmapToDesktop(ClipWins[hwnd].pBitmap)
}

CopyBitmapToClipboard(pBitmap, settingsSaved := true) {
    global CLIP_WIDTH, SAVE_IMAGE_FORMAT, JPG_QUALITY, OUTPUT_IMAGE_BORDER_COLOR, OUTPUT_IMAGE_BORDER_WIDTH
    pOutput := 0
    try {
        if !pBitmap
            throw Error("Invalid bitmap")

        pOutput := CreateOutputBitmap(pBitmap, CLIP_WIDTH, OUTPUT_IMAGE_BORDER_WIDTH > 0, OUTPUT_IMAGE_BORDER_COLOR, OUTPUT_IMAGE_BORDER_WIDTH)
        if !pOutput
            throw Error("Could not prepare image")

        SetBitmapToClipboardLossless(pOutput)
        finalW := Gdip_GetImageWidth(pOutput)
        finalH := Gdip_GetImageHeight(pOutput)
        estimatedBytes := GetEstimatedImageSize(pOutput, SAVE_IMAGE_FORMAT, JPG_QUALITY)
        sizeText := estimatedBytes >= 0 ? Format("{:.2f} MB", estimatedBytes / 1048576) : UIText("size_unknown")
        formatText := StrUpper(SAVE_IMAGE_FORMAT)
        qualityText := SAVE_IMAGE_FORMAT == "jpg" ? JPG_QUALITY "%" : UIText("lossless")
        borderSummary := GetOutputBorderSummaryText(OUTPUT_IMAGE_BORDER_COLOR, OUTPUT_IMAGE_BORDER_WIDTH)
        saveWarning := settingsSaved ? "" : UIText("copy_savewarn")
        ToolTip(UIText("copy_ok", Map("w", finalW, "h", finalH, "format", formatText, "size", sizeText,
            "quality", qualityText)) " | " borderSummary saveWarning)
        SetTimer(() => ToolTip(), -3000)
    } catch as e {
        ToolTip(UIText("copy_failed", Map("error", ShortErrorMessage(e.Message))))
        SetTimer(() => ToolTip(), -3500)
    } finally {
        if pOutput
            Gdip_DisposeImage(pOutput)
    }
}

SaveBitmapToDesktop(pBitmap) {
    global CLIP_WIDTH, SAVE_IMAGE_FORMAT, JPG_QUALITY, OUTPUT_IMAGE_BORDER_COLOR, OUTPUT_IMAGE_BORDER_WIDTH
    pOutput := 0
    try {
        if !pBitmap
            throw Error("Invalid bitmap")
        pOutput := CreateOutputBitmap(pBitmap, CLIP_WIDTH, OUTPUT_IMAGE_BORDER_WIDTH > 0, OUTPUT_IMAGE_BORDER_COLOR, OUTPUT_IMAGE_BORDER_WIDTH)
        if !pOutput
            throw Error("Could not prepare image")
        TodayDate := FormatTime(, "yyyy-MM-dd_HHmmss")
        FileOut := GetUniqueFilePath(GetSaveFolder(), TodayDate, SAVE_IMAGE_FORMAT)
        if !SafeSaveBitmapToFile(pOutput, FileOut, JPG_QUALITY)
            throw Error("Could not save image file")
        finalW := Gdip_GetImageWidth(pOutput)
        finalH := Gdip_GetImageHeight(pOutput)
        fileBytes := FileGetSize(FileOut)
        borderSummary := GetOutputBorderSummaryText(OUTPUT_IMAGE_BORDER_COLOR, OUTPUT_IMAGE_BORDER_WIDTH)
        ToolTip(UIText("save_ok", Map("format", StrUpper(SAVE_IMAGE_FORMAT), "w", finalW, "h", finalH,
            "size", Format("{:.2f} MB", fileBytes / 1048576), "path", FileOut)) "`r`n" borderSummary)
        SetTimer(() => ToolTip(), -3000)
    } catch as e {
        ToolTip(UIText("save_failed", Map("error", ShortErrorMessage(e.Message))))
        SetTimer(() => ToolTip(), -3500)
    } finally {
        if pOutput
            Gdip_DisposeImage(pOutput)
    }
}

CopyBitmapToPaint(pBitmap) {
    global TEMP_FILES
    try {
        if !pBitmap
            throw Error("Invalid bitmap")
        tempFile := A_Temp "\clipocr_pro_paint_" A_Now "_" A_TickCount ".png"
        if !SafeSaveBitmapToFile(pBitmap, tempFile)
            throw Error("Could not save temporary image")
        TEMP_FILES.Push(tempFile)
        Run("mspaint.exe `"" tempFile "`"")
    } catch as e {
        if IsSet(tempFile)
            try FileDelete(tempFile)
        ToolTip("⚠️ Paint 실행 실패: " ShortErrorMessage(e.Message) "`r`n⚠️ Could not open Paint.")
        SetTimer(() => ToolTip(), -3500)
    }
}

DetectOcrUniformEdgeColor(pBitmap, &outArgb) {
    outArgb := 0
    if !pBitmap
        return false
    w := Gdip_GetImageWidth(pBitmap)
    h := Gdip_GetImageHeight(pBitmap)
    if (w < 2 || h < 2)
        return false
    x1 := (w - 1) // 3
    x2 := (2 * (w - 1)) // 3
    y1 := (h - 1) // 3
    y2 := (2 * (h - 1)) // 3
    points := [
        [0, 0], [x1, 0], [x2, 0], [w - 1, 0],
        [0, h - 1], [x1, h - 1], [x2, h - 1], [w - 1, h - 1],
        [0, y1], [0, y2], [w - 1, y1], [w - 1, y2]
    ]
    samples := []
    for _, pt in points {
        px := Gdip_GetPixel(pBitmap, pt[1], pt[2])
        a := (px >> 24) & 0xFF
        if (a < 200)
            return false
        samples.Push({ r: (px >> 16) & 0xFF, g: (px >> 8) & 0xFF, b: px & 0xFF })
    }
    bestCount := 0
    bestR := 0, bestG := 0, bestB := 0
    for _, base in samples {
        cnt := 0, sumR := 0, sumG := 0, sumB := 0
        for _, other in samples {
            if (Abs(other.r - base.r) <= 16 && Abs(other.g - base.g) <= 16 && Abs(other.b - base.b) <= 16) {
                cnt++
                sumR += other.r
                sumG += other.g
                sumB += other.b
            }
        }
        if (cnt > bestCount) {
            bestCount := cnt
            bestR := Round(sumR / cnt)
            bestG := Round(sumG / cnt)
            bestB := Round(sumB / cnt)
        }
    }
    if (bestCount < 9)
        return false
    outArgb := 0xFF000000 | (bestR << 16) | (bestG << 8) | bestB
    return true
}

DrawOcrScaledBitmap(pBitmap, sourceW, sourceH, scaledW, scaledH, pad := 0, padColor := 0) {
    outputW := scaledW + pad * 2
    outputH := scaledH + pad * 2
    output := 0
    graphics := 0
    imgAttr := 0
    succeeded := false
    try {
        output := Gdip_CreateBitmap(outputW, outputH)
        if !output
            return 0
        graphics := Gdip_GraphicsFromImage(output)
        if !graphics
            return 0
        if (pad > 0)
            Gdip_GraphicsClear(graphics, padColor)
        Gdip_SetCompositingMode(graphics, 1) ; CompositingModeSourceCopy
        Gdip_SetInterpolationMode(graphics, 7) ; HighQualityBicubic
        DllCall("gdiplus\GdipSetPixelOffsetMode", "UPtr", graphics, "Int", 4) ; PixelOffsetModeHalf
        if (DllCall("gdiplus\GdipCreateImageAttributes", "UPtr*", &imgAttr) == 0 && imgAttr)
            DllCall("gdiplus\GdipSetImageAttributesWrapMode", "UPtr", imgAttr, "Int", 3, "UInt", 0, "Int", 0) ; WrapModeTileFlipXY
        drawStatus := DllCall("gdiplus\GdipDrawImageRectRect"
            , "UPtr", graphics, "UPtr", pBitmap
            , "Float", pad, "Float", pad, "Float", scaledW, "Float", scaledH
            , "Float", 0, "Float", 0, "Float", sourceW, "Float", sourceH
            , "Int", 2, "UPtr", imgAttr, "UPtr", 0, "UPtr", 0)
        if (drawStatus != 0)
            throw Error("Could not prepare OCR input bitmap")
        succeeded := true
        return output
    } catch {
        return 0
    } finally {
        if imgAttr
            try Gdip_DisposeImageAttributes(imgAttr)
        if graphics
            try Gdip_DeleteGraphics(graphics)
        if (!succeeded && output)
            try Gdip_DisposeImage(output)
    }
}

CreateOcrRawBitmap(pBitmap, maxDimension := 2600) {
    if (!pBitmap || !IsNumber(maxDimension))
        return 0
    maxDimension := Integer(Floor(maxDimension))
    if (maxDimension < 1)
        return 0
    sourceW := Gdip_GetImageWidth(pBitmap)
    sourceH := Gdip_GetImageHeight(pBitmap)
    if (sourceW < 1 || sourceH < 1)
        return 0
    if (sourceW <= maxDimension && sourceH <= maxDimension)
        return Gdip_CloneBitmapArea(pBitmap, 0, 0, sourceW, sourceH)
    scale := Min(maxDimension / sourceW, maxDimension / sourceH)
    scaledW := Max(1, Min(maxDimension, Round(sourceW * scale)))
    scaledH := Max(1, Min(maxDimension, Round(sourceH * scale)))
    return DrawOcrScaledBitmap(pBitmap, sourceW, sourceH, scaledW, scaledH)
}

CreateOcrInputBitmap(pBitmap, maxDimension := 2600) {
    static MAX_UPSCALE_SOURCE_PIXELS := 750000
    static QUIET_ZONE_PADDING := 20
    if (!pBitmap || !IsNumber(maxDimension))
        return 0
    maxDimension := Integer(Floor(maxDimension))
    if (maxDimension < 1)
        return 0
    sourceW := Gdip_GetImageWidth(pBitmap)
    sourceH := Gdip_GetImageHeight(pBitmap)
    if (sourceW < 1 || sourceH < 1)
        return 0

    padColor := 0
    pad := 0
    if (sourceW > maxDimension || sourceH > maxDimension) {
        scale := Min(maxDimension / sourceW, maxDimension / sourceH)
        scaledW := Max(1, Min(maxDimension, Round(sourceW * scale)))
        scaledH := Max(1, Min(maxDimension, Round(sourceH * scale)))
    } else {
        desiredPad := DetectOcrUniformEdgeColor(pBitmap, &padColor) ? QUIET_ZONE_PADDING : 0
        if (sourceW * sourceH <= MAX_UPSCALE_SOURCE_PIXELS && sourceW * 2 <= maxDimension && sourceH * 2 <= maxDimension) {
            scaledW := sourceW * 2
            scaledH := sourceH * 2
        } else {
            scaledW := sourceW
            scaledH := sourceH
        }
        pad := Max(0, Min(desiredPad, (maxDimension - Max(scaledW, scaledH)) // 2))
        if (scaledW == sourceW && scaledH == sourceH && pad == 0)
            return Gdip_CloneBitmapArea(pBitmap, 0, 0, sourceW, sourceH)
    }
    return DrawOcrScaledBitmap(pBitmap, sourceW, sourceH, scaledW, scaledH, pad, padColor)
}

RunOcrOnBitmap(pBitmap, engine, languages, cancelState := 0, tesseractRawPath := "") {
    global APP_TEMP_DIR
    static seq := 0
    if !pBitmap
        return { ok: false, engine: "Local OCR", language: "", text: "", error: "Captured image bitmap is unavailable.", noText: false }
    engine := NormalizeOcrEngine(engine)
    languages := ResolveOcrLanguages(languages)
    id := DllCall("GetCurrentProcessId") "_" A_TickCount "_" (++seq)
    rawState := { path: "", attempted: false }
    procState := { path: "", attempted: false }

    PrepareOcrImageFile(prefix, builderFn, stateObj) {
        if !stateObj.attempted {
            stateObj.attempted := true
            candidate := APP_TEMP_DIR "\" prefix "_" id ".png"
            if !DirExist(APP_TEMP_DIR)
                DirCreate(APP_TEMP_DIR)
            bmp := builderFn(pBitmap)
            if !bmp
                throw Error("Could not prepare the captured image for OCR.")
            RegisterOcrTempFile(candidate)
            saved := false
            try {
                saved := SafeSaveBitmapToFile(bmp, candidate)
            } finally {
                try Gdip_DisposeImage(bmp)
                if !saved
                    DeleteOcrTempFile(candidate)
            }
            if !saved
                throw Error("Could not save the captured image for OCR.")
            stateObj.path := candidate
        }
        if (stateObj.path == "")
            throw Error("Prepared OCR image is unavailable.")
        return stateObj.path
    }

    provider := {
        GetRawPath: (*) => PrepareOcrImageFile("ocr_raw", CreateOcrRawBitmap, rawState),
        GetProcessedPath: (*) => PrepareOcrImageFile("ocr_input", CreateOcrInputBitmap, procState)
    }
    if (tesseractRawPath != "")
        provider.GetTesseractPath := (*) => tesseractRawPath
    try {
        return RunLocalOcr(provider, engine, languages, "", cancelState)
    } catch as e {
        return { ok: false, engine: "Local OCR", language: "", text: "", error: ShortErrorMessage(e.Message), noText: false }
    } finally {
        DeleteOcrTempFile(rawState.path)
        DeleteOcrTempFile(procState.path)
    }
}

RunOcrOnFile(filePath, engine, languages) {
    if !FileExist(filePath)
        return { ok: false, engine: "Local OCR", language: "", text: "", error: "Image file was not found.", noText: false }
    isTiff := RegExMatch(filePath, "i)\.tiff?$") != 0
    if (NormalizeOcrEngine(engine) == "tesseract" && isTiff)
        return RunLocalOcr(filePath, "tesseract", languages)
    pBitmap := Gdip_CreateBitmapFromFile(filePath)
    if (!pBitmap || pBitmap == -1 || pBitmap == -2)
        return { ok: false, engine: "Local OCR", language: "", text: "", error: "Could not load image file for OCR.", noText: false }
    try {
        return RunOcrOnBitmap(pBitmap, engine, languages, 0, isTiff ? filePath : "")
    } finally {
        try Gdip_DisposeImage(pBitmap)
    }
}

ApplyClipOcrExtractionResult(requestId, result, fallbackLanguages, popupBitmap, showFn := 0) {
    global OCR_EXTRACT_SEQ
    if (requestId != OCR_EXTRACT_SEQ) {
        if popupBitmap
            try Gdip_DisposeImage(popupBitmap)
        return false
    }
    if !IsObject(showFn)
        ToolTip()
    transferred := false
    try {
        if result.ok {
            transferred := true
            if IsObject(showFn)
                showFn(result.text, result.engine, result.language, result.error, popupBitmap, fallbackLanguages)
            else
                ShowOcrResultPopup(result.text, result.engine, result.language, result.error, 0, popupBitmap, 0, fallbackLanguages)
            return true
        }
        recoverableWarn := ""
        if (result.HasProp("noText") && result.noText)
            recoverableWarn := "No text detected — switch OCR language to retry"
        else if (InStr(result.error, "NO_LANGUAGE") || InStr(result.error, "language data is missing"))
            recoverableWarn := "Selected OCR language unavailable — switch OCR language to retry"
        if (recoverableWarn != "") {
            shownEngine := result.engine != "" ? result.engine : "Local OCR"
            shownLang := result.language != "" ? result.language : StrSplit(ResolveOcrLanguages(fallbackLanguages), ",")[1]
            transferred := true
            if IsObject(showFn)
                showFn("", shownEngine, shownLang, recoverableWarn, popupBitmap, fallbackLanguages)
            else
                ShowOcrResultPopup("", shownEngine, shownLang, recoverableWarn, 0, popupBitmap, 0, fallbackLanguages)
            return true
        }
        throw Error(result.error)
    } catch as e {
        if (!transferred && popupBitmap)
            try Gdip_DisposeImage(popupBitmap)
        if (!IsObject(showFn) && requestId == OCR_EXTRACT_SEQ) {
            ToolTip(GetOcrUserFailureMessage(e.Message))
            SetTimer(() => ToolTip(), -4500)
        }
        return false
    }
}

RunClipOcrExtraction(srcBitmap, takeOwnership := false) {
    global OCR_ENGINE, OCR_LANGUAGES, OCR_EXTRACT_SEQ
    requestId := ++OCR_EXTRACT_SEQ
    if !srcBitmap {
        if (requestId == OCR_EXTRACT_SEQ) {
            ToolTip(GetOcrUserFailureMessage("Captured image bitmap is unavailable."))
            SetTimer(() => ToolTip(), -4500)
        }
        return
    }
    popupBitmap := 0
    if takeOwnership {
        popupBitmap := srcBitmap
    } else {
        srcW := Gdip_GetImageWidth(srcBitmap)
        srcH := Gdip_GetImageHeight(srcBitmap)
        popupBitmap := (srcW >= 1 && srcH >= 1) ? Gdip_CloneBitmapArea(srcBitmap, 0, 0, srcW, srcH) : 0
    }
    if !popupBitmap {
        if (requestId == OCR_EXTRACT_SEQ) {
            ToolTip(GetOcrUserFailureMessage("Could not prepare the captured image for OCR."))
            SetTimer(() => ToolTip(), -4500)
        }
        return
    }
    try {
        ToolTip("🔤 Extracting text locally…")
        result := RunOcrOnBitmap(popupBitmap, OCR_ENGINE, OCR_LANGUAGES)
        ApplyClipOcrExtractionResult(requestId, result, OCR_LANGUAGES, popupBitmap)
    } catch as e {
        if popupBitmap
            try Gdip_DisposeImage(popupBitmap)
        if (requestId == OCR_EXTRACT_SEQ) {
            ToolTip()
            ToolTip(GetOcrUserFailureMessage(e.Message))
            SetTimer(() => ToolTip(), -4500)
        }
    }
}

ExtractTextFromClipHwnd(hwnd) {
    global ClipWins
    if (!hwnd || !ClipWins.Has(hwnd))
        return
    RunClipOcrExtraction(ClipWins[hwnd].pBitmap, false)
}

ExtractTextFromRightClickedClip(*) {
    global RightClickedHwnd
    ExtractTextFromClipHwnd(RightClickedHwnd)
}

TrimUnicodeWhitespace(text) {
    return RegExReplace(String(text), "(*UCP)^\s+|\s+$", "")
}

JoinOcrTextLines(text) {
    return TrimUnicodeWhitespace(RegExReplace(String(text), "(*UCP)\s+", " "))
}

GetOcrPopupLangOptions(configuredLanguages := "", detectedLanguage := "", engine := "") {
    options := [
        { label: "한국어 (ko)", code: "ko-KR", baseLang: "ko" },
        { label: "Polski (pl)", code: "pl-PL", baseLang: "pl" },
        { label: "English (en)", code: "en-US", baseLang: "en" }
    ]
    seenTags := Map("ko-kr", true, "ko", true, "pl-pl", true, "pl", true, "en-us", true, "en", true)
    AddCustomTags(rawList) {
        norm := NormalizeOcrLanguages(rawList)
        if (norm == "")
            return
        for _, tag in StrSplit(norm, ",") {
            tagKey := StrLower(tag)
            if (tagKey != "" && !seenTags.Has(tagKey)) {
                seenTags[tagKey] := true
                options.Push({ label: tag, code: tag, baseLang: GetBaseOcrLanguage(tag) })
            }
        }
    }
    AddCustomTags(configuredLanguages)
    if (engine != "Tesseract")
        AddCustomTags(detectedLanguage)
    return options
}

GetOcrPopupLangIndex(options, detectedLanguage, configuredLanguages := "", engine := "") {
    MatchTag(tagList) {
        norm := NormalizeOcrLanguages(tagList)
        firstTag := norm != "" ? StrSplit(norm, ",")[1] : ""
        firstBase := GetBaseOcrLanguage(firstTag)
        if (firstTag != "") {
            for index, opt in options {
                if (StrLower(opt.code) == StrLower(firstTag))
                    return index
            }
            for index, opt in options {
                if (opt.baseLang == firstBase)
                    return index
            }
        }
        return 0
    }

    if (engine != "Tesseract") {
        idx := MatchTag(detectedLanguage)
        if idx
            return idx
    } else {
        for _, rawTess in StrSplit(StrLower(Trim(String(detectedLanguage))), "+") {
            tessCode := Trim(rawTess)
            if (tessCode == "")
                continue
            for index, opt in options {
                if (GetTesseractLanguageCode(opt.code) == tessCode)
                    return index
            }
        }
    }

    idx := MatchTag(configuredLanguages)
    return idx ? idx : 1
}

FormatOcrPopupDetails(engine, language, warning := "") {
    details := engine (language != "" ? " · " language : "")
    if (warning != "")
        details .= " · " warning
    return details
}

ShowOcrResultPopup(text, engine, language, warning := "", translateFn := 0, sourceBitmap := 0, reOcrFn := 0, configuredLanguages := "") {
    global OcrResultPopupHwnd, APP_NAME, OCR_LANGUAGES
    ownedBitmap := sourceBitmap
    resultGui := 0
    popupHwnd := 0
    onMsgAttached := false
    wmCommandHandler := 0
    transTimerFn := 0
    transPollTimerFn := 0
    transReqSeq := 0
    activeTransReq := 0
    activeTransMeta := 0
    ocrTimerFn := 0
    pendingRequest := 0
    pendingOcrRequest := 0
    activeOcrCancel := 0
    isBusy := false
    inFlight := false
    isAlive := true

    DisposeOwnedBitmap() {
        bmp := ownedBitmap
        ownedBitmap := 0
        if bmp
            try Gdip_DisposeImage(bmp)
    }

    StopOcrTranslationPoll(resetBusy := false) {
        if transPollTimerFn {
            try SetTimer(transPollTimerFn, 0)
            transPollTimerFn := 0
        }
        if IsObject(activeTransReq) {
            AbortGoogleTranslateRequest(activeTransReq)
            activeTransReq := 0
            inFlight := false
        }
        activeTransMeta := 0
        if resetBusy
            isBusy := false
    }

    CleanupPopupState(*) {
        global OcrResultPopupHwnd
        transReqSeq++
        if transTimerFn
            try SetTimer(transTimerFn, 0)
        StopOcrTranslationPoll(true)
        if ocrTimerFn
            try SetTimer(ocrTimerFn, 0)
        if IsObject(activeOcrCancel)
            activeOcrCancel.cancelled := true
        pendingRequest := 0
        pendingOcrRequest := 0
        isAlive := false
        if (popupHwnd && OcrResultPopupHwnd == popupHwnd)
            OcrResultPopupHwnd := 0
        if (onMsgAttached && wmCommandHandler) {
            try OnMessage(0x0111, wmCommandHandler, 0)
            onMsgAttached := false
        }
        if !inFlight
            DisposeOwnedBitmap()
        if IsObject(resultGui) {
            try resultGui.Destroy()
            resultGui := 0
        }
    }

    try {
        if (OcrResultPopupHwnd && WinExist("ahk_id " OcrResultPopupHwnd))
            try WinClose("ahk_id " OcrResultPopupHwnd)

        effectiveConfigured := (configuredLanguages != "") ? configuredLanguages : (IsSet(OCR_LANGUAGES) ? OCR_LANGUAGES : "")
        ocrLangOptions := GetOcrPopupLangOptions(effectiveConfigured, language, engine)
        ocrLangLabels := []
        for _, opt in ocrLangOptions
            ocrLangLabels.Push(opt.label)
        initialOcrLangIndex := GetOcrPopupLangIndex(ocrLangOptions, language, effectiveConfigured, engine)
        hasReOcrSource := (ownedBitmap != 0) || IsObject(reOcrFn)

        resultGui := Gui("+AlwaysOnTop +OwnDialogs +Resize +MinSize520x320", APP_NAME " — Local OCR")
        resultGui.SetFont("s9", "Segoe UI")
        ocrLabel := resultGui.Add("Text", "x15 y14 w54 h22", "🔤 OCR")
        ocrLangCombo := resultGui.Add("DropDownList", "x73 y10 w130 Choose" initialOcrLangIndex (hasReOcrSource ? "" : " Disabled"), ocrLangLabels)
        langLabel := resultGui.Add("Text", "x440 y14 w24 h22 Right", "🌐")
        langCombo := resultGui.Add("DropDownList", "x470 y10 w165 Choose1", GetTextTranslationPopupLangItems())
        baseDetails := FormatOcrPopupDetails(engine, language, warning)
        detailsText := resultGui.Add("Text", "x15 y40 w620 h28 c666666", baseDetails)
        resultEdit := resultGui.Add("Edit", "x15 y74 w620 h304 ReadOnly Multi WantTab", text)
        copyBtn := resultGui.Add("Button", "x15 y388 w110 h30 Default", "Copy Text")
        joinBtn := resultGui.Add("Button", "x135 y388 w105 h30", "Join Lines")
        closeBtn := resultGui.Add("Button", "x250 y388 w90 h30", "Close")

        sourceText := text
        activeSourceText := sourceText
        activeIsSelection := false
        currentText := { Value: sourceText }
        isSingleLine := false
        unjoinedText := ""
        lastOcrLangIndex := initialOcrLangIndex
        lastLangIndex := 1 ; 1 = ORIGINAL
        translationCache := Map()

        IsPopupAlive() {
            return isAlive && popupHwnd && WinExist("ahk_id " popupHwnd)
        }

        ResetJoinLinesState() {
            isSingleLine := false
            unjoinedText := ""
            try joinBtn.Text := "Join Lines"
        }

        UpdateDetailsLabel(isSelection := false) {
            try detailsText.Value := isSelection ? (baseDetails " · Selected text") : baseDetails
        }

        SetPopupBusyControls(enabled) {
            if !IsPopupAlive()
                return
            if hasReOcrSource
                try ocrLangCombo.Enabled := enabled
            try langCombo.Enabled := enabled
            try copyBtn.Enabled := enabled
            try joinBtn.Enabled := enabled
        }

        ScheduleOcrReRun(*) {
            if (isBusy || !hasReOcrSource || !IsPopupAlive())
                return
            selectedIndex := ocrLangCombo.Value
            if (selectedIndex < 1 || selectedIndex > ocrLangOptions.Length || selectedIndex == lastOcrLangIndex)
                return
            opt := ocrLangOptions[selectedIndex]
            pendingOcrRequest := { index: selectedIndex, code: opt.code, label: opt.label }
            isBusy := true
            SetPopupBusyControls(false)
            SetTimer(ExecutePendingOcrReRun, -1)
        }

        ExecutePendingOcrReRun() {
            global OCR_ENGINE
            req := pendingOcrRequest
            pendingOcrRequest := 0
            inFlight := true
            cancelToken := { cancelled: false }
            activeOcrCancel := cancelToken
            try {
                if (!IsObject(req) || !IsPopupAlive() || cancelToken.cancelled)
                    return
                resultEdit.Value := "🔤 Re-running local OCR…"
                engineSetting := IsSet(OCR_ENGINE) ? OCR_ENGINE : "auto"
                ocrRes := IsObject(reOcrFn)
                    ? (reOcrFn.MaxParams >= 2 ? reOcrFn(req.code, cancelToken) : reOcrFn(req.code))
                    : RunOcrOnBitmap(ownedBitmap, engineSetting, req.code, cancelToken)
                if (!IsPopupAlive() || cancelToken.cancelled || (IsObject(ocrRes) && ocrRes.HasProp("cancelled") && ocrRes.cancelled))
                    return

                if ocrRes.ok {
                    lastOcrLangIndex := req.index
                    sourceText := ocrRes.text
                    activeSourceText := sourceText
                    activeIsSelection := false
                    currentText.Value := sourceText
                    resultEdit.Value := sourceText
                    ResetJoinLinesState()
                    translationCache := Map()
                    lastLangIndex := 1
                    try langCombo.Choose(1)
                    resEngine := (ocrRes.HasProp("engine") && ocrRes.engine != "") ? ocrRes.engine : "Local OCR"
                    resLang := (ocrRes.HasProp("language") && ocrRes.language != "") ? ocrRes.language : req.code
                    resWarn := ocrRes.HasProp("error") ? ocrRes.error : ""
                    baseDetails := FormatOcrPopupDetails(resEngine, resLang, resWarn)
                    UpdateDetailsLabel(false)
                } else if (ocrRes.HasProp("noText") && ocrRes.noText) {
                    lastOcrLangIndex := req.index
                    sourceText := ""
                    activeSourceText := ""
                    activeIsSelection := false
                    currentText.Value := ""
                    resultEdit.Value := ""
                    ResetJoinLinesState()
                    translationCache := Map()
                    lastLangIndex := 1
                    try langCombo.Choose(1)
                    resEngine := (ocrRes.HasProp("engine") && ocrRes.engine != "") ? ocrRes.engine : "Local OCR"
                    resLang := (ocrRes.HasProp("language") && ocrRes.language != "") ? ocrRes.language : req.code
                    baseDetails := FormatOcrPopupDetails(resEngine, resLang, "No text detected")
                    UpdateDetailsLabel(false)
                } else {
                    errMsg := ocrRes.HasProp("error") ? ocrRes.error : "Local OCR failed."
                    try ocrLangCombo.Choose(lastOcrLangIndex)
                    try resultEdit.Value := currentText.Value
                    ShowTimedTooltip(GetOcrUserFailureMessage(errMsg), 3500)
                }
            } catch as e {
                if (IsPopupAlive() && !cancelToken.cancelled) {
                    try ocrLangCombo.Choose(lastOcrLangIndex)
                    try resultEdit.Value := currentText.Value
                    ShowTimedTooltip(GetOcrUserFailureMessage(e.Message), 3500)
                }
            } finally {
                if (activeOcrCancel == cancelToken)
                    activeOcrCancel := 0
                pendingOcrRequest := 0
                inFlight := false
                isBusy := false
                if IsPopupAlive()
                    SetPopupBusyControls(true)
                else
                    DisposeOwnedBitmap()
            }
        }
        ocrTimerFn := ExecutePendingOcrReRun

        CancelOcrReRun(*) {
            if (isBusy || !IsPopupAlive())
                return
            SetTimer(ExecutePendingOcrReRun, 0)
            pendingOcrRequest := 0
            try ocrLangCombo.Choose(lastOcrLangIndex)
        }

        ScheduleOcrLangChange(*) {
            global TEXT_TRANSLATE_MAX_CHARS
            if (isBusy || !IsPopupAlive())
                return

            selectedIndex := langCombo.Value
            selectedLabel := langCombo.Text
            if (selectedLabel == "" || selectedIndex == lastLangIndex)
                return

            if (selectedLabel == "ORIGINAL") {
                lastLangIndex := 1
                activeSourceText := sourceText
                activeIsSelection := false
                currentText.Value := sourceText
                resultEdit.Value := sourceText
                ResetJoinLinesState()
                UpdateDetailsLabel(false)
                return
            }

            ; Snapshot selection synchronously at commit time so clicking elsewhere cannot expand scope to full text.
            if (lastLangIndex == 1) {
                selStart := Buffer(4, 0), selEnd := Buffer(4, 0)
                readOk := true
                hasSelectionRange := false
                rawSelected := ""
                try {
                    SendMessage(0x00B0, selStart.Ptr, selEnd.Ptr, resultEdit.Hwnd)
                    hasSelectionRange := (NumGet(selStart, 0, "UInt") != NumGet(selEnd, 0, "UInt"))
                    if hasSelectionRange
                        rawSelected := EditGetSelectedText(resultEdit)
                } catch {
                    readOk := false
                }
                if !readOk {
                    try langCombo.Choose(lastLangIndex)
                    ShowTimedTooltip("⚠️ 선택한 텍스트를 읽지 못했습니다.`r`n⚠️ Could not read the selected text.", 2500)
                    return
                }
                if hasSelectionRange {
                    selectedPart := TrimUnicodeWhitespace(rawSelected)
                    if (selectedPart == "") {
                        try langCombo.Choose(lastLangIndex)
                        ShowTimedTooltip("⚠️ 공백이 아닌 텍스트를 선택해 주세요.`r`n⚠️ Select non-whitespace text to translate.", 2500)
                        return
                    }
                    targetSource := selectedPart
                    isSelection := true
                } else {
                    targetSource := TrimUnicodeWhitespace(isSingleLine ? currentText.Value : sourceText)
                    isSelection := false
                }
            } else {
                targetSource := TrimUnicodeWhitespace(activeSourceText)
                isSelection := activeIsSelection
            }

            if (targetSource == "") {
                try langCombo.Choose(lastLangIndex)
                ShowTimedTooltip("⚠️ 번역할 텍스트가 없습니다.`r`n⚠️ No text to translate.", 2500)
                return
            }

            cacheKey := selectedLabel Chr(0x1F) targetSource
            if translationCache.Has(cacheKey) {
                lastLangIndex := selectedIndex
                activeSourceText := targetSource
                activeIsSelection := isSelection
                currentText.Value := translationCache[cacheKey]
                resultEdit.Value := translationCache[cacheKey]
                ResetJoinLinesState()
                UpdateDetailsLabel(isSelection)
                return
            }

            if (StrLen(targetSource) > TEXT_TRANSLATE_MAX_CHARS) {
                try langCombo.Choose(lastLangIndex)
                ShowTimedTooltip("⚠️ 텍스트가 " TEXT_TRANSLATE_MAX_CHARS "자를 초과합니다. 일부만 드래그해 선택한 뒤 언어를 다시 선택해 주세요.`r`n⚠️ Text exceeds " TEXT_TRANSLATE_MAX_CHARS " chars. Select a shorter part and choose a language again.", 3500)
                return
            }

            pendingRequest := { index: selectedIndex, label: selectedLabel, source: targetSource,
                isSelection: isSelection, cacheKey: cacheKey }
            isBusy := true
            SetPopupBusyControls(false)
            SetTimer(ExecutePendingOcrTranslation, -1)
        }

        ExecutePendingOcrTranslation() {
            req := pendingRequest
            pendingRequest := 0
            inFlight := true
            startedAsync := false
            try {
                if (!IsObject(req) || !IsPopupAlive())
                    return

                try resultGui.Opt("+OwnDialogs")
                if !EnsureTranslationConsent() {
                    if IsPopupAlive()
                        try langCombo.Choose(lastLangIndex)
                    return
                }
                if !IsPopupAlive()
                    return

                targetLang := GetTextTranslateLangCodeByLabel(req.label)
                resultEdit.Value := UIText("translating")
                if IsObject(translateFn) {
                    translatedText := translateFn(req.source, targetLang)
                    if !IsPopupAlive()
                        return

                    translationCache[req.cacheKey] := translatedText
                    lastLangIndex := req.index
                    activeSourceText := req.source
                    activeIsSelection := req.isSelection
                    currentText.Value := translatedText
                    resultEdit.Value := translatedText
                    ResetJoinLinesState()
                    UpdateDetailsLabel(req.isSelection)
                    return
                }

                StopOcrTranslationPoll(false)
                prevCritical := Critical("On")
                try {
                    myTransSeq := ++transReqSeq
                    if !IsPopupAlive()
                        return
                    myTransReq := StartGoogleTranslateRequest(req.source, targetLang, 30000)
                    if (!IsPopupAlive() || transReqSeq != myTransSeq) {
                        AbortGoogleTranslateRequest(myTransReq)
                        return
                    }
                    myTransMeta := req
                    activeTransReq := myTransReq
                    activeTransMeta := myTransMeta
                    PollOcrTranslation(*) {
                        if (!IsPopupAlive() || transReqSeq != myTransSeq || activeTransReq != myTransReq) {
                            try SetTimer(PollOcrTranslation, 0)
                            AbortGoogleTranslateRequest(myTransReq)
                            if !IsPopupAlive()
                                DisposeOwnedBitmap()
                            return
                        }
                        res := PollGoogleTranslateRequest(myTransReq)
                        prevPollCrit := Critical("On")
                        try {
                            if (!IsPopupAlive() || transReqSeq != myTransSeq || activeTransReq != myTransReq) {
                                try SetTimer(PollOcrTranslation, 0)
                                AbortGoogleTranslateRequest(myTransReq)
                                if !IsPopupAlive()
                                    DisposeOwnedBitmap()
                                return
                            }
                            if (res.status == "pending")
                                return

                            StopOcrTranslationPoll(false)
                            if (!IsPopupAlive() || transReqSeq != myTransSeq) {
                                isBusy := false
                                DisposeOwnedBitmap()
                                return
                            }

                            if (res.status == "ok") {
                                translationCache[myTransMeta.cacheKey] := res.text
                                lastLangIndex := myTransMeta.index
                                activeSourceText := myTransMeta.source
                                activeIsSelection := myTransMeta.isSelection
                                currentText.Value := res.text
                                resultEdit.Value := res.text
                                ResetJoinLinesState()
                                UpdateDetailsLabel(myTransMeta.isSelection)
                            } else {
                                try langCombo.Choose(lastLangIndex)
                                try resultEdit.Value := currentText.Value
                                ShowTimedTooltip(UIText("translate_failed", Map("error", ShortErrorMessage(res.error))), 3500)
                            }
                            isBusy := false
                            SetPopupBusyControls(true)
                        } finally {
                            Critical(prevPollCrit)
                        }
                    }
                    transPollTimerFn := PollOcrTranslation
                    startedAsync := true
                    SetTimer(PollOcrTranslation, 25)
                } finally {
                    Critical(prevCritical)
                }
            } catch as e {
                if IsPopupAlive() {
                    try langCombo.Choose(lastLangIndex)
                    try resultEdit.Value := currentText.Value
                    ShowTimedTooltip(UIText("translate_failed", Map("error", ShortErrorMessage(e.Message))), 3500)
                }
            } finally {
                if !startedAsync {
                    pendingRequest := 0
                    inFlight := false
                    isBusy := false
                    if IsPopupAlive()
                        SetPopupBusyControls(true)
                    else
                        DisposeOwnedBitmap()
                }
            }
        }
        transTimerFn := ExecutePendingOcrTranslation

        CancelOcrLangChange(*) {
            if (isBusy || !IsPopupAlive())
                return
            SetTimer(ExecutePendingOcrTranslation, 0)
            pendingRequest := 0
            try langCombo.Choose(lastLangIndex)
        }

        OnOcrWmCommand(wParam, lParam, msg, hwnd) {
            if (!IsPopupAlive() || hwnd != popupHwnd)
                return
            notifyCode := (wParam >> 16) & 0xFFFF
            if (lParam == langCombo.Hwnd) {
                if (notifyCode == 9)        ; CBN_SELENDOK: synchronous snapshot before any later click
                    ScheduleOcrLangChange()
                else if (notifyCode == 10)  ; CBN_SELENDCANCEL
                    CancelOcrLangChange()
            } else if (lParam == ocrLangCombo.Hwnd) {
                if (notifyCode == 9)
                    ScheduleOcrReRun()
                else if (notifyCode == 10)
                    CancelOcrReRun()
            }
        }
        wmCommandHandler := OnOcrWmCommand

        ToggleJoinLines(*) {
            global CLI_MODE
            if (isBusy || !IsPopupAlive())
                return
            if !isSingleLine {
                if !RegExMatch(currentText.Value, "[\r\n]") {
                    if (CLI_MODE == "")
                        ShowTimedTooltip("ℹ️ Already a single line.", 1200)
                    return
                }
                joined := JoinOcrTextLines(currentText.Value)
                unjoinedText := currentText.Value
                currentText.Value := joined
                resultEdit.Value := joined
                isSingleLine := true
                joinBtn.Text := "Restore Lines"
            } else {
                currentText.Value := unjoinedText
                resultEdit.Value := unjoinedText
                ResetJoinLinesState()
            }
        }

        CopyResult(*) {
            if (isBusy || !IsPopupAlive())
                return
            A_Clipboard := currentText.Value
            ToolTip(lastLangIndex == 1 ? "✅ OCR text copied." : "✅ 번역 결과 복사 완료`r`n✅ Translation copied.")
            SetTimer(() => ToolTip(), -1500)
        }

        ResizeResult(guiObj, minMax, width, height) {
            if (minMax == -1 || !isAlive)
                return
            m := 15
            ocrLabelW := 54
            ocrComboW := 130
            comboW := 165
            labelW := 24
            gap := 6
            comboX := width - m - comboW
            labelX := comboX - gap - labelW
            btnH := 30
            btnY := height - 12 - btnH
            editTop := 74
            editH := Max(100, btnY - 10 - editTop)

            ocrLabel.Move(m, 14, ocrLabelW, 22)
            ocrLangCombo.Move(m + ocrLabelW + 4, 10, ocrComboW)
            langLabel.Move(labelX, 14, labelW, 22)
            langCombo.Move(comboX, 10, comboW)
            detailsText.Move(m, 40, Max(280, width - m * 2), 28)
            resultEdit.Move(m, editTop, Max(280, width - m * 2), editH)
            copyBtn.Move(m, btnY, 110, btnH)
            joinBtn.Move(m + 120, btnY, 105, btnH)
            closeBtn.Move(m + 235, btnY, 90, btnH)
        }

        copyBtn.OnEvent("Click", CopyResult)
        joinBtn.OnEvent("Click", ToggleJoinLines)
        closeBtn.OnEvent("Click", CleanupPopupState)
        resultGui.OnEvent("Close", CleanupPopupState)
        resultGui.OnEvent("Escape", CleanupPopupState)
        resultGui.OnEvent("Size", ResizeResult)
        resultGui.Show("w650 h430")
        popupHwnd := resultGui.Hwnd
        OcrResultPopupHwnd := popupHwnd
        OnMessage(0x0111, OnOcrWmCommand)
        onMsgAttached := true
        resultGui.GetClientPos(, , &initW, &initH)
        ResizeResult(resultGui, 0, initW, initH)
    } catch as e {
        CleanupPopupState()
        throw e
    }
}

SCW_Undo(targetHwnd := 0) {
    global UNDO_MAX, CLI_MODE
    hwnd := targetHwnd ? targetHwnd : WinExist("A")
    if !ClipWins.Has(hwnd)
        return
    prevCritical := Critical("On")
    try {
        if !ClipWins.Has(hwnd)
            return
        winInfo := ClipWins[hwnd]
        if (winInfo.UndoStack.Length > 0) {
            popped := winInfo.UndoStack[winInfo.UndoStack.Length]
            CommitClipBitmapUpdate(winInfo, popped, false)
            winInfo.UndoStack.Pop()
            oldSeq := winInfo.AnnotSeq
            if (winInfo.HasProp("UndoSeqStack") && winInfo.UndoSeqStack.Length > 0)
                winInfo.AnnotSeq := winInfo.UndoSeqStack.Pop()
            oldBitmap := winInfo.pBitmap
            winInfo.pBitmap := popped
            if !winInfo.HasProp("RedoStack")
                winInfo.RedoStack := []
            if !winInfo.HasProp("RedoSeqStack")
                winInfo.RedoSeqStack := []
            winInfo.RedoStack.Push(oldBitmap)
            winInfo.RedoSeqStack.Push(oldSeq)
            if (winInfo.RedoStack.Length > UNDO_MAX) {
                oldestRedo := winInfo.RedoStack.RemoveAt(1)
                try Gdip_DisposeImage(oldestRedo)
                if (winInfo.RedoSeqStack.Length > UNDO_MAX)
                    winInfo.RedoSeqStack.RemoveAt(1)
            }
        } else if (CLI_MODE == "") {
            ToolTip("⚠️ 되돌릴 작업이 없습니다.`r`n⚠️ Nothing to undo.")
            SetTimer(() => ToolTip(), -2000)
        }
    } finally {
        Critical(prevCritical)
    }
    UpdateClipToolbarState()
}

SCW_Redo(targetHwnd := 0) {
    global UNDO_MAX, CLI_MODE
    hwnd := targetHwnd ? targetHwnd : WinExist("A")
    if !ClipWins.Has(hwnd)
        return
    prevCritical := Critical("On")
    try {
        if !ClipWins.Has(hwnd)
            return
        winInfo := ClipWins[hwnd]
        if (winInfo.HasProp("RedoStack") && winInfo.RedoStack.Length > 0) {
            popped := winInfo.RedoStack[winInfo.RedoStack.Length]
            CommitClipBitmapUpdate(winInfo, popped, false)
            winInfo.RedoStack.Pop()
            oldSeq := winInfo.AnnotSeq
            if (winInfo.HasProp("RedoSeqStack") && winInfo.RedoSeqStack.Length > 0)
                winInfo.AnnotSeq := winInfo.RedoSeqStack.Pop()
            oldBitmap := winInfo.pBitmap
            winInfo.pBitmap := popped
            if !winInfo.HasProp("UndoSeqStack")
                winInfo.UndoSeqStack := []
            winInfo.UndoStack.Push(oldBitmap)
            winInfo.UndoSeqStack.Push(oldSeq)
            if (winInfo.UndoStack.Length > UNDO_MAX) {
                oldestUndo := winInfo.UndoStack.RemoveAt(1)
                try Gdip_DisposeImage(oldestUndo)
                if (winInfo.UndoSeqStack.Length > UNDO_MAX)
                    winInfo.UndoSeqStack.RemoveAt(1)
            }
        } else if (CLI_MODE == "") {
            ToolTip("⚠️ 다시 실행할 작업이 없습니다.`r`n⚠️ Nothing to redo.")
            SetTimer(() => ToolTip(), -2000)
        }
    } finally {
        Critical(prevCritical)
    }
    UpdateClipToolbarState()
}

SCW_CloseWin(targetHwnd := 0) {
    global ANNOTATION_MODE, ANNOTATION_TARGET_HWND
    hwnd := targetHwnd ? targetHwnd : WinExist("A")
    if (ANNOTATION_MODE != "" && ANNOTATION_TARGET_HWND == hwnd) {
        ClearAnnotationMode()
        return
    }
    if ClipWins.Has(hwnd) {
        CloseClipWin(ClipWins[hwnd].gui)
    }
}

WM_RBUTTONDOWN(wParam, lParam, msg, hwnd) {
    if !ClipWins.Has(hwnd)
        return
    global RightClickedHwnd := hwnd

    if (ClipWins[hwnd].UndoStack.Length > 0)
        ClipMenu.Enable("↩️ 10. Undo Draw (Ctrl+Z)")
    else
        ClipMenu.Disable("↩️ 10. Undo Draw (Ctrl+Z)")

    ClipMenu.Show()
}

MenuHandler(ItemName, ItemPos, MyMenu) {
    global RightClickedHwnd
    if !ClipWins.Has(RightClickedHwnd)
        return

    pBitmap := ClipWins[RightClickedHwnd].pBitmap

    if (InStr(ItemName, "Box Outline") || InStr(ItemName, "Red Box")) {
        StartAnnotationMode("Red")
    }
    else if InStr(ItemName, "Yellow Highlight") {
        StartAnnotationMode("Yellow")
    }
    else if InStr(ItemName, "Green Highlight") {
        StartAnnotationMode("Green")
    }
    else if InStr(ItemName, "Arrow") {
        StartAnnotationMode("Arrow")
    }
    else if InStr(ItemName, "Number Pin") {
        StartAnnotationMode("Number")
    }
    else if InStr(ItemName, "Mosaic") {
        StartAnnotationMode("Mosaic")
    }
    else if InStr(ItemName, "Text Markup") {
        StartAnnotationMode("Text")
    }
    else if InStr(ItemName, "Copy To Paint") {
        CopyBitmapToPaint(pBitmap)
    }
    else if InStr(ItemName, "Save to File") {
        SaveBitmapToDesktop(pBitmap)
    }
    else if InStr(ItemName, "Copy to Clipboard") {
        CopyBitmapToClipboard(pBitmap)
    }
    else if InStr(ItemName, "Undo Draw") {
        SCW_Undo(RightClickedHwnd)
    }
}

; ── Shared resize pipeline for clipboard/save output ──
CreateOutputBitmap(pBitmap, targetWidth, addBorder := false, borderColorHex := "000000", borderWidth := 1) {
    if !pBitmap
        return 0
    w := Gdip_GetImageWidth(pBitmap)
    h := Gdip_GetImageHeight(pBitmap)
    if (w <= 0 || h <= 0)
        return 0

    targetWidth := NormalizeClipWidth(targetWidth)
    outputW := targetWidth == 0 ? w : targetWidth
    outputH := Max(1, Round(h * outputW / w))
    if (outputW == w && outputH == h) {
        pContent := Gdip_CloneBitmapArea(pBitmap, 0, 0, w, h)
        if !pContent
            return 0
    } else {
        pContent := Gdip_CreateBitmap(outputW, outputH)
        if !pContent
            return 0
        pGraphics := Gdip_GraphicsFromImage(pContent)
        if !pGraphics {
            Gdip_DisposeImage(pContent)
            return 0
        }

        Gdip_SetInterpolationMode(pGraphics, 7) ; 7 = HighQualityBicubic
        DllCall("gdiplus\GdipSetPixelOffsetMode", "UPtr", pGraphics, "Int", 4) ; Half
        Gdip_SetCompositingMode(pGraphics, 1) ; 1 = SourceCopy
        drawStatus := DrawResizedImageWithEdgeWrap(pGraphics, pBitmap, outputW, outputH, w, h)
        DllCall("gdiplus\GdipSetPixelOffsetMode", "UPtr", pGraphics, "Int", 0)
        Gdip_DeleteGraphics(pGraphics)
        if (drawStatus != 0) {
            Gdip_DisposeImage(pContent)
            return 0
        }
    }

    bw := NormalizeOutputImageBorderWidth(borderWidth)
    if (!NormalizeOutputImageBorder(addBorder) || bw <= 0)
        return pContent

    borderArgb := HexColorToArgb(NormalizeClipBorderColor(borderColorHex), "FF")
    pFramed := Gdip_CreateBitmap(outputW + bw * 2, outputH + bw * 2)
    if !pFramed {
        Gdip_DisposeImage(pContent)
        return 0
    }
    pFrameGraphics := Gdip_GraphicsFromImage(pFramed)
    if !pFrameGraphics {
        Gdip_DisposeImage(pFramed)
        Gdip_DisposeImage(pContent)
        return 0
    }
    clearStatus := Gdip_GraphicsClear(pFrameGraphics, borderArgb)
    Gdip_DeleteGraphics(pFrameGraphics)
    if (clearStatus != 0) {
        Gdip_DisposeImage(pFramed)
        Gdip_DisposeImage(pContent)
        return 0
    }

    ; Copy raw 32bpp ARGB rows directly so semi-transparent pixels stay bit-exact without premultiplication loss.
    ok := false
    srcLocked := false
    dstLocked := false
    srcStride := 0, srcScan0 := 0, srcData := 0
    dstStride := 0, dstScan0 := 0, dstData := 0
    try {
        srcLocked := (Gdip_LockBits(pContent, 0, 0, outputW, outputH, &srcStride, &srcScan0, &srcData, 1, 0x26200A) == 0)
        dstLocked := (srcLocked && Gdip_LockBits(pFramed, bw, bw, outputW, outputH, &dstStride, &dstScan0, &dstData, 2, 0x26200A) == 0)
        if (srcLocked && dstLocked) {
            rowBytes := outputW * 4
            loop outputH {
                yIdx := A_Index - 1
                DllCall("RtlMoveMemory", "Ptr", dstScan0 + yIdx * dstStride, "Ptr", srcScan0 + yIdx * srcStride, "UPtr", rowBytes)
            }
            ok := true
        }
    } finally {
        if dstLocked
            Gdip_UnlockBits(pFramed, &dstData)
        if srcLocked
            Gdip_UnlockBits(pContent, &srcData)
        Gdip_DisposeImage(pContent)
        if (!ok && pFramed) {
            Gdip_DisposeImage(pFramed)
            pFramed := 0
        }
    }
    return pFramed
}

DrawResizedImageWithEdgeWrap(pGraphics, pBitmap, destW, destH, sourceW, sourceH) {
    imageAttr := 0
    status := DllCall("gdiplus\GdipCreateImageAttributes", "UPtr*", &imageAttr)
    if (status != 0 || !imageAttr)
        return Gdip_DrawImage(pGraphics, pBitmap, 0, 0, destW, destH, 0, 0, sourceW, sourceH)

    try {
        ; TileFlipXY extends edge pixels for high-quality resizing without transparent seams.
        status := DllCall("gdiplus\GdipSetImageAttributesWrapMode", "UPtr", imageAttr, "Int", 3, "UInt", 0, "Int", 0)
        if (status != 0)
            return status
        return DllCall("gdiplus\GdipDrawImageRectRect", "UPtr", pGraphics, "UPtr", pBitmap,
            "Float", 0, "Float", 0, "Float", destW, "Float", destH,
            "Float", 0, "Float", 0, "Float", sourceW, "Float", sourceH,
            "Int", 2, "UPtr", imageAttr, "UPtr", 0, "UPtr", 0)
    } finally {
        Gdip_DisposeImageAttributes(imageAttr)
    }
}

GetEstimatedImageSize(pBitmap, format, quality) {
    if !pBitmap
        return -1

    format := NormalizeSaveImageFormat(format)
    estimateDir := GetAppTempDir()
    estimateFile := estimateDir "\image_estimate_" DllCall("GetCurrentProcessId") "_" A_TickCount "." format
    try {
        if !DirExist(estimateDir)
            DirCreate(estimateDir)
        if !SafeSaveBitmapToFile(pBitmap, estimateFile, quality)
            return -1
        return FileGetSize(estimateFile)
    } catch {
        return -1
    } finally {
        try {
            if FileExist(estimateFile)
                FileDelete(estimateFile)
        }
    }
}

UriEncode(Uri) {
    buf := Buffer(StrPut(Uri, "UTF-8"), 0)
    StrPut(Uri, buf, "UTF-8")
    Res := ""
    loop buf.Size - 1 {
        Code := NumGet(buf, A_Index - 1, "UChar")
        if (Code >= 0x30 && Code <= 0x39 || Code >= 0x41 && Code <= 0x5A || Code >= 0x61 && Code <= 0x7A || InStr(
            "-._~", Chr(Code)))
            Res .= Chr(Code)
        else
            Res .= Format("%{:02X}", Code)
    }
    return Res
}

; ── Clipboard-width menu update and persistence ──
SetClipWidth(width) {
    global CLIP_WIDTH, REG_PATH
    width := NormalizeClipWidth(width)
    saved := SafeRegWriteString(width, REG_PATH, "ClipboardWidth")
    if !saved
        return false
    CLIP_WIDTH := width
    UpdateWidthMenu()
    return saved
}

GetClipBorderColorOptions() {
    return [
        { label: "Black (#000000)", color: "000000" },
        { label: "Dark Gray (#666666)", color: "666666" },
        { label: "Light Gray (#CCCCCC)", color: "CCCCCC" },
        { label: "Red (#E53935)", color: "E53935" },
        { label: "Blue (#1E88E5)", color: "1E88E5" },
        { label: "Green (#43A047)", color: "43A047" }
    ]
}

GetClipBorderColorLabels() {
    labels := []
    for _, opt in GetClipBorderColorOptions()
        labels.Push(opt.label)
    return labels
}

NormalizeClipBorderColor(value) {
    cleaned := StrUpper(RegExReplace(Trim(String(value)), "^#"))
    for _, opt in GetClipBorderColorOptions() {
        if (opt.color == cleaned)
            return opt.color
    }
    return "000000"
}

GetClipBorderColorIndex(color) {
    normalized := NormalizeClipBorderColor(color)
    for idx, opt in GetClipBorderColorOptions() {
        if (opt.color == normalized)
            return idx
    }
    return 1
}

GetClipBorderColorFromLabel(label) {
    for _, opt in GetClipBorderColorOptions() {
        if (opt.label == label)
            return opt.color
    }
    return "000000"
}

GetClipBorderWidthOptions() {
    return [
        { label: "1 px", width: 1 },
        { label: "2 px", width: 2 },
        { label: "3 px", width: 3 },
        { label: "4 px", width: 4 },
        { label: "5 px", width: 5 }
    ]
}

GetClipBorderWidthLabels() {
    labels := []
    for _, opt in GetClipBorderWidthOptions()
        labels.Push(opt.label)
    return labels
}

NormalizeClipBorderWidth(value) {
    try width := Integer(value)
    catch
        return 1
    return (width >= 1 && width <= 5) ? width : 1
}

GetClipBorderWidthIndex(width) {
    return NormalizeClipBorderWidth(width)
}

GetClipBorderWidthFromLabel(label) {
    if RegExMatch(label, "^(\d+)", &m)
        return NormalizeClipBorderWidth(m[1])
    return 1
}

SetClipBorderColor(color, updateWindows := true) {
    global WINDOW_BORDER_COLOR, REG_PATH
    value := NormalizeClipBorderColor(color)
    if !SafeRegWriteString(value, REG_PATH, "ClipBorderColor")
        return false
    WINDOW_BORDER_COLOR := value
    if updateWindows
        UpdateAllClipWinBorders()
    return true
}

SetClipBorderWidth(width, updateWindows := true) {
    global WINDOW_BORDER_WIDTH, REG_PATH
    value := NormalizeClipBorderWidth(width)
    if !SafeRegWriteString(value, REG_PATH, "ClipBorderWidth")
        return false
    WINDOW_BORDER_WIDTH := value
    if updateWindows
        UpdateAllClipWinBorders()
    return true
}

NormalizeOutputImageBorder(value) {
    return NormalizeSuiteBoolean(value, false)
}

GetOutputImageBorderWidthOptions() {
    return [
        { label: "None (0 px)", width: 0 },
        { label: "1 px", width: 1 },
        { label: "2 px", width: 2 },
        { label: "3 px", width: 3 },
        { label: "4 px", width: 4 },
        { label: "5 px", width: 5 }
    ]
}

GetOutputImageBorderWidthLabels() {
    labels := []
    for _, opt in GetOutputImageBorderWidthOptions()
        labels.Push(opt.label)
    return labels
}

NormalizeOutputImageBorderWidth(value) {
    try width := Integer(value)
    catch
        return 1
    return (width >= 0 && width <= 5) ? width : 1
}

GetOutputImageBorderWidthIndex(width) {
    return NormalizeOutputImageBorderWidth(width) + 1
}

GetOutputImageBorderWidthFromLabel(label) {
    if RegExMatch(label, "(\d+)\s*px", &m)
        return NormalizeOutputImageBorderWidth(m[1])
    if InStr(label, "None")
        return 0
    return 1
}

GetClipBorderColorName(colorHex) {
    normalized := NormalizeClipBorderColor(colorHex)
    for _, opt in GetClipBorderColorOptions() {
        if (opt.color == normalized)
            return Trim(RegExReplace(opt.label, "\s*\(#[^)]+\)$"))
    }
    return "Black"
}

ResolveOutputImageBorderWidth(hasWidth, widthVal, hasLegacy, legacyVal) {
    if hasWidth
        return NormalizeOutputImageBorderWidth(widthVal)
    if hasLegacy
        return NormalizeOutputImageBorder(legacyVal) ? 1 : 0
    return 1
}

GetOutputBorderSummaryText(colorHex, width) {
    bw := NormalizeOutputImageBorderWidth(width)
    if (bw <= 0)
        return UIText("border_off")
    return UIText("border_on", Map("color", GetClipBorderColorName(colorHex), "w", bw))
}

SetOutputImageBorderColor(color) {
    global OUTPUT_IMAGE_BORDER_COLOR, REG_PATH
    value := NormalizeClipBorderColor(color)
    if !SafeRegWriteString(value, REG_PATH, "OutputImageBorderColor")
        return false
    OUTPUT_IMAGE_BORDER_COLOR := value
    return true
}

SetOutputImageBorderWidth(width) {
    global OUTPUT_IMAGE_BORDER_WIDTH, REG_PATH
    value := NormalizeOutputImageBorderWidth(width)
    if !SafeRegWriteString(value, REG_PATH, "OutputImageBorderWidth")
        return false
    OUTPUT_IMAGE_BORDER_WIDTH := value
    return true
}

SetJpegQuality(quality) {
    global JPG_QUALITY, REG_PATH
    value := NormalizeJpegQuality(quality)
    if !SafeRegWriteString(value, REG_PATH, "JpegQuality")
        return false
    JPG_QUALITY := value
    return true
}

SetSaveImageFormat(format) {
    global SAVE_IMAGE_FORMAT, REG_PATH
    value := NormalizeSaveImageFormat(format)
    if !SafeRegWriteString(value, REG_PATH, "SaveImageFormat")
        return false
    SAVE_IMAGE_FORMAT := value
    return true
}

BindImageSavePreset(presetIndex) {
    return (*) => ApplyImageSavePreset(presetIndex)
}

ApplyImageSavePreset(presetIndex, showFeedback := true) {
    presets := GetImageSavePresetOptions()
    if (presetIndex < 1 || presetIndex > presets.Length)
        presetIndex := 1
    chosenPreset := presets[presetIndex]
    formatSaved := SetSaveImageFormat(chosenPreset.format)
    qualitySaved := SetJpegQuality(chosenPreset.quality)
    UpdateImageSavePresetMenu()

    if showFeedback {
        saveWarning := (formatSaved && qualitySaved) ? "" : "`r`n⚠️ Could not save this preset."
        ToolTip("✅ Image preset: " chosenPreset.label saveWarning)
        SetTimer(() => ToolTip(), -3000)
    }
    return formatSaved && qualitySaved
}

UpdateImageSavePresetMenu() {
    global ImagePresetMenu, SAVE_IMAGE_FORMAT, JPG_QUALITY
    if !IsObject(ImagePresetMenu)
        return
    presets := GetImageSavePresetOptions()
    for _, presetOpt in presets
        try ImagePresetMenu.Uncheck(presetOpt.label)
    selectedIndex := GetImageSavePresetIndex(SAVE_IMAGE_FORMAT, JPG_QUALITY)
    try ImagePresetMenu.Check(presets[selectedIndex].label)
}

UpdateWidthMenu() {
    global CLIP_WIDTH
    for _, width in GetClipWidths()
        WidthMenu.Uncheck(GetClipWidthMenuLabel(width))
    WidthMenu.Check(GetClipWidthMenuLabel(CLIP_WIDTH))
}

GetClipWidths() {
    return [0, 400, 600, 800, 1000, 1200, 1400, 1600]
}

GetClipWidthShortcutNumber(width) {
    if (width == 0)
        return 0
    return width // 200 - 1
}

GetClipWidthMenuLabel(width) {
    if (width == 0)
        return "Original Size (Ctrl+0)"
    return width " px (Ctrl+" GetClipWidthShortcutNumber(width) ")"
}

GetClipWidthLabels() {
    labels := []
    for _, width in GetClipWidths()
        labels.Push(GetClipWidthMenuLabel(width))
    return labels
}

GetClipWidthIndex(width) {
    width := NormalizeClipWidth(width)
    for index, value in GetClipWidths() {
        if (width == value)
            return index
    }
    return 5
}

GetClipWidthFromLabel(label) {
    if InStr(label, "Original Size")
        return 0
    if RegExMatch(label, "^(\d+)", &match)
        return NormalizeClipWidth(match[1])
    return 1000
}

GetImageSavePresetOptions() {
    ; Ratios are quick planning estimates. The real tooltip estimate remains authoritative.
    return [{ label: "PNG Lossless — Size Doc 100% · Pic 100%", format: "png", quality: 90 },
        { label: "JPG 90% High — Size Doc 83% · Pic 70%", format: "jpg", quality: 90 },
        { label: "JPG 80% Medium — Size Doc 65% · Pic 50%", format: "jpg", quality: 80 },
        { label: "JPG 70% Low — Size Doc 50% · Pic 35%", format: "jpg", quality: 70 }]
}

GetImageSavePresetLabels() {
    labels := []
    for _, option in GetImageSavePresetOptions()
        labels.Push(option.label)
    return labels
}

GetImageSavePresetIndex(format, quality) {
    format := NormalizeSaveImageFormat(format)
    quality := NormalizeJpegQuality(quality)
    for index, option in GetImageSavePresetOptions() {
        if (option.format == format && (format == "png" || option.quality == quality))
            return index
    }
    return 1
}

GetImageSavePresetFromLabel(label) {
    for _, option in GetImageSavePresetOptions() {
        if (option.label == label)
            return option
    }
    return GetImageSavePresetOptions()[1]
}

RunTextTranslateHotkey(*) {
    TranslateSelectedText(false)
}

ApplyTextTranslateHotkey() {
    global TEXT_TRANSLATE_HOTKEY
    try {
        ; Win+CapsLock is the documented default and stays registered even when an alternative is chosen.
        Hotkey("#CapsLock", RunTextTranslateHotkey, "On")
        if (TEXT_TRANSLATE_HOTKEY != "#CapsLock")
            Hotkey(TEXT_TRANSLATE_HOTKEY, RunTextTranslateHotkey, "On")
        return true
    } catch as e {
        ToolTip("⚠️ 번역 단축키 설정 실패: " e.Message)
        SetTimer(() => ToolTip(), -3000)
        return false
    }
}

SetTextTranslateHotkey(hotkey) {
    global TEXT_TRANSLATE_HOTKEY, REG_PATH
    if !IsTextTranslateHotkeySupported(hotkey)
        hotkey := "#CapsLock"

    oldHotkey := TEXT_TRANSLATE_HOTKEY
    if (oldHotkey != hotkey) {
        if (oldHotkey != "#CapsLock")
            try Hotkey(oldHotkey, "Off")
        TEXT_TRANSLATE_HOTKEY := hotkey
        if !ApplyTextTranslateHotkey() {
            TEXT_TRANSLATE_HOTKEY := oldHotkey
            try ApplyTextTranslateHotkey()
            return false
        }
    }

    saved := SafeRegWriteString(hotkey, REG_PATH, "TranslateHotkey")
    if !saved && oldHotkey != hotkey {
        if hotkey != "#CapsLock"
            try Hotkey(hotkey, "Off")
        TEXT_TRANSLATE_HOTKEY := oldHotkey
        try ApplyTextTranslateHotkey()
    }
    UpdateTrayTextTranslateMenuLabel()
    return saved
}

UpdateTrayTextTranslateMenuLabel() {
    global Tray, TRAY_TEXT_TRANSLATE_ITEM, TEXT_TRANSLATE_HOTKEY
    newItem := "🌐 Translate Selected Text (" GetTextTranslateHotkeyLabel(TEXT_TRANSLATE_HOTKEY) ")"
    try Tray.Rename(TRAY_TEXT_TRANSLATE_ITEM, newItem)
    TRAY_TEXT_TRANSLATE_ITEM := newItem
}

ShouldShowQuickStartCard() {
    global CLI_MODE
    if (CLI_MODE != "")
        return false
    if (A_Args.Length > 0 && A_Args[1] == "--settings")
        return false
    if (TryReadLocalSetting("QuickStartShown", &qsVal) && qsVal == "1")
        return false
    return true
}

AttachGithubUpdateControls(statusCtrl, detailCtrl, updateBtn, dashboardHwnd, notesCtrl := 0) {
    global UPDATE_CHECK_STATE
    UPDATE_CHECK_STATE.statusCtrl := statusCtrl
    UPDATE_CHECK_STATE.detailCtrl := detailCtrl
    UPDATE_CHECK_STATE.notesCtrl := notesCtrl
    UPDATE_CHECK_STATE.updateBtn := updateBtn
    UPDATE_CHECK_STATE.dashboardHwnd := dashboardHwnd
    RenderGithubUpdateState()
}

DetachGithubUpdateControls(dashboardHwnd) {
    global UPDATE_CHECK_STATE
    if (UPDATE_CHECK_STATE.dashboardHwnd != dashboardHwnd)
        return
    UPDATE_CHECK_STATE.statusCtrl := 0
    UPDATE_CHECK_STATE.detailCtrl := 0
    UPDATE_CHECK_STATE.notesCtrl := 0
    UPDATE_CHECK_STATE.updateBtn := 0
    UPDATE_CHECK_STATE.dashboardHwnd := 0
}

StartGithubUpdateCheck(force := false) {
    global UPDATE_CHECK_STATE, GITHUB_LATEST_RELEASE_API, GITHUB_RELEASES_URL, APP_NAME, APP_VERSION

    if (UPDATE_CHECK_STATE.status == "checking" && !force) {
        RenderGithubUpdateState()
        return
    }
    if (!force && UPDATE_CHECK_STATE.status != "idle") {
        RenderGithubUpdateState()
        return
    }

    if (UPDATE_CHECK_STATE.status == "checking" && IsObject(UPDATE_CHECK_STATE.request))
        try UPDATE_CHECK_STATE.request.Abort()

    UPDATE_CHECK_STATE.status := "checking"
    UPDATE_CHECK_STATE.latestVersion := ""
    UPDATE_CHECK_STATE.releaseUrl := GITHUB_RELEASES_URL
    UPDATE_CHECK_STATE.downloadUrl := ""
    UPDATE_CHECK_STATE.assetName := ""
    UPDATE_CHECK_STATE.assetSize := 0
    UPDATE_CHECK_STATE.sha256 := ""
    UPDATE_CHECK_STATE.releaseNotes := ""
    UPDATE_CHECK_STATE.lastError := ""
    UPDATE_CHECK_STATE.startedTick := A_TickCount
    RenderGithubUpdateState()

    try {
        request := ComObject("WinHttp.WinHttpRequest.5.1")
        request.SetTimeouts(3000, 3000, 5000, 5000)
        request.Open("GET", GITHUB_LATEST_RELEASE_API, true)
        request.SetRequestHeader("User-Agent", APP_NAME "/" APP_VERSION)
        request.SetRequestHeader("Accept", "application/vnd.github+json")
        request.Send()
        UPDATE_CHECK_STATE.request := request
        SetTimer(PollGithubUpdateCheck, 200)
    } catch {
        FinishGithubUpdateCheckError()
    }
}

PollGithubUpdateCheck() {
    global UPDATE_CHECK_STATE, APP_VERSION
    if (UPDATE_CHECK_STATE.status != "checking") {
        SetTimer(PollGithubUpdateCheck, 0)
        return
    }

    if (A_TickCount - UPDATE_CHECK_STATE.startedTick > 15000) {
        if IsObject(UPDATE_CHECK_STATE.request)
            try UPDATE_CHECK_STATE.request.Abort()
        FinishGithubUpdateCheckError()
        return
    }

    try {
        if !UPDATE_CHECK_STATE.request.WaitForResponse(0)
            return
        if (UPDATE_CHECK_STATE.request.Status != 200) {
            FinishGithubUpdateCheckError()
            return
        }

        releaseInfo := ParseGithubLatestRelease(UPDATE_CHECK_STATE.request.ResponseText)
        if !IsObject(releaseInfo) {
            FinishGithubUpdateCheckError()
            return
        }

        UPDATE_CHECK_STATE.latestVersion := releaseInfo.version
        UPDATE_CHECK_STATE.releaseUrl := releaseInfo.releaseUrl
        UPDATE_CHECK_STATE.downloadUrl := releaseInfo.downloadUrl
        UPDATE_CHECK_STATE.assetName := releaseInfo.assetName
        UPDATE_CHECK_STATE.assetSize := releaseInfo.assetSize
        UPDATE_CHECK_STATE.sha256 := releaseInfo.sha256
        UPDATE_CHECK_STATE.releaseNotes := releaseInfo.HasProp("releaseNotes") ? releaseInfo.releaseNotes : ""
        if (CompareSemanticVersions(releaseInfo.version, APP_VERSION) > 0)
            UPDATE_CHECK_STATE.status := releaseInfo.downloadUrl != "" ? "update" : "manual_update"
        else
            UPDATE_CHECK_STATE.status := "current"
        UPDATE_CHECK_STATE.request := 0
        SetTimer(PollGithubUpdateCheck, 0)
        RenderGithubUpdateState()
    } catch {
        ; Async requests can report a temporary timeout until the response is ready.
    }
}

FinishGithubUpdateCheckError(message := "") {
    global UPDATE_CHECK_STATE
    SetTimer(PollGithubUpdateCheck, 0)
    UPDATE_CHECK_STATE.status := "error"
    UPDATE_CHECK_STATE.lastError := ShortErrorMessage(message)
    UPDATE_CHECK_STATE.request := 0
    RenderGithubUpdateState()
}

RenderGithubUpdateState() {
    global UPDATE_CHECK_STATE, APP_VERSION
    if (!IsObject(UPDATE_CHECK_STATE.statusCtrl) || !IsObject(UPDATE_CHECK_STATE.detailCtrl)
        || !IsObject(UPDATE_CHECK_STATE.updateBtn))
        return

    try {
        if (UPDATE_CHECK_STATE.status == "checking") {
            UPDATE_CHECK_STATE.statusCtrl.Value := "Checking for updates..."
            UPDATE_CHECK_STATE.detailCtrl.Value := "Current version: v" APP_VERSION
        } else if (UPDATE_CHECK_STATE.status == "update") {
            UPDATE_CHECK_STATE.statusCtrl.Value := "Update available: v" UPDATE_CHECK_STATE.latestVersion
            UPDATE_CHECK_STATE.detailCtrl.Value := "Download is verified with GitHub's SHA-256 digest."
        } else if (UPDATE_CHECK_STATE.status == "manual_update") {
            UPDATE_CHECK_STATE.statusCtrl.Value := "Update available: v" UPDATE_CHECK_STATE.latestVersion
            UPDATE_CHECK_STATE.detailCtrl.Value := "No verified update. Open the release page."
        } else if (UPDATE_CHECK_STATE.status == "downloading") {
            UPDATE_CHECK_STATE.statusCtrl.Value := "Downloading v" UPDATE_CHECK_STATE.latestVersion "..."
            UPDATE_CHECK_STATE.detailCtrl.Value := "Verifying download before launching the update."
        } else if (UPDATE_CHECK_STATE.status == "current") {
            UPDATE_CHECK_STATE.statusCtrl.Value := "You're up to date"
            UPDATE_CHECK_STATE.detailCtrl.Value := "Current v" APP_VERSION "  •  Latest v" UPDATE_CHECK_STATE.latestVersion
        } else if (UPDATE_CHECK_STATE.status == "error") {
            UPDATE_CHECK_STATE.statusCtrl.Value := "Update check unavailable"
            UPDATE_CHECK_STATE.detailCtrl.Value := UPDATE_CHECK_STATE.lastError != "" ? UPDATE_CHECK_STATE.lastError : "Check your network connection and try again."
        } else {
            UPDATE_CHECK_STATE.statusCtrl.Value := "Update status: Not checked"
            UPDATE_CHECK_STATE.detailCtrl.Value := "Current version: v" APP_VERSION
        }
        UPDATE_CHECK_STATE.updateBtn.Enabled := (UPDATE_CHECK_STATE.status == "update" || UPDATE_CHECK_STATE.status == "manual_update")
        if IsObject(UPDATE_CHECK_STATE.notesCtrl) {
            if (UPDATE_CHECK_STATE.status == "update" || UPDATE_CHECK_STATE.status == "manual_update") {
                UPDATE_CHECK_STATE.notesCtrl.Value := UPDATE_CHECK_STATE.releaseNotes != ""
                    ? UPDATE_CHECK_STATE.releaseNotes
                    : "Release notes: open the GitHub release page for full details."
            } else if (UPDATE_CHECK_STATE.status == "current") {
                UPDATE_CHECK_STATE.notesCtrl.Value := UPDATE_CHECK_STATE.releaseNotes != ""
                    ? UPDATE_CHECK_STATE.releaseNotes
                    : "You are running the latest published release."
            } else if (UPDATE_CHECK_STATE.status == "checking" || UPDATE_CHECK_STATE.status == "downloading") {
                UPDATE_CHECK_STATE.notesCtrl.Value := ""
            } else {
                UPDATE_CHECK_STATE.notesCtrl.Value := "Click 'Check Again' to check GitHub for updates and release highlights."
            }
        }
    }
}

IsUsableDialogOwner(hwnd) {
    if !hwnd
        return false
    return DllCall("User32\IsWindow", "Ptr", hwnd, "Int") != 0
        && DllCall("User32\IsWindowVisible", "Ptr", hwnd, "Int") != 0
        && DllCall("User32\IsIconic", "Ptr", hwnd, "Int") == 0
}

GetActiveAppDialogOwner(preferredHwnd := 0) {
    global DashboardHwnd, OcrResultPopupHwnd, TextTranslatePopupHwnd, ManualHwnd, ClipWins
    if IsUsableDialogOwner(preferredHwnd)
        return preferredHwnd
    activeHwnd := WinExist("A")
    if !IsUsableDialogOwner(activeHwnd)
        return 0
    if ((IsSet(DashboardHwnd) && activeHwnd == DashboardHwnd)
        || (IsSet(OcrResultPopupHwnd) && activeHwnd == OcrResultPopupHwnd)
        || (IsSet(TextTranslatePopupHwnd) && activeHwnd == TextTranslatePopupHwnd)
        || (IsSet(ManualHwnd) && activeHwnd == ManualHwnd)
        || (IsSet(ClipWins) && ClipWins.Has(activeHwnd)))
        return activeHwnd
    return 0
}

BuildTopmostMsgBoxOptions(options := "", ownerHwnd := 0) {
    opts := Trim(RegExReplace(String(options), "i)(?:^|\s)Owner\S*", ""))
    numericFlags := 0
    for _, tok in StrSplit(opts, [" ", "`t"]) {
        if (tok == "")
            continue
        if RegExMatch(tok, "i)^(?:0x[0-9a-f]+|\d+)$") {
            try numericFlags |= Integer(tok)
        }
    }
    if !(numericFlags & 0x40000)
        opts := (opts != "" ? opts " " : "") "0x40000" ; MB_TOPMOST
    if !(numericFlags & 0x10000)
        opts := (opts != "" ? opts " " : "") "0x10000" ; MB_SETFOREGROUND
    owner := GetActiveAppDialogOwner(ownerHwnd)
    if owner
        opts .= " Owner" owner
    return opts
}

ShowTopmostMsgBox(text, title := "", options := "", ownerHwnd := 0) {
    return MsgBox(text, title, BuildTopmostMsgBoxOptions(options, ownerHwnd))
}

DownloadAndInstallGithubUpdate(*) {
    global UPDATE_CHECK_STATE, APP_NAME, APP_TEMP_DIR
    ownerHwnd := UPDATE_CHECK_STATE.dashboardHwnd
    if (UPDATE_CHECK_STATE.status == "manual_update") {
        if IsTrustedGithubReleaseUrl(UPDATE_CHECK_STATE.releaseUrl)
            try Run(UPDATE_CHECK_STATE.releaseUrl)
        return
    }
    if (UPDATE_CHECK_STATE.status != "update")
        return

    if !A_IsCompiled {
        ShowTopmostMsgBox("Automatic replacement is available in the compiled app.`r`nThe GitHub release page will open instead.",
            APP_NAME, "Iconi", ownerHwnd)
        if IsTrustedGithubReleaseUrl(UPDATE_CHECK_STATE.releaseUrl)
            try Run(UPDATE_CHECK_STATE.releaseUrl)
        return
    }

    answer := ShowTopmostMsgBox("The update will close all floating capture windows.`r`nSave or copy anything you still need before continuing.`r`n`r`nDownload, verify, and install v"
        UPDATE_CHECK_STATE.latestVersion " now?", APP_NAME " Update", "YesNo Icon! Default2", ownerHwnd)
    if (answer != "Yes")
        return

    UPDATE_CHECK_STATE.status := "downloading"
    UPDATE_CHECK_STATE.lastError := ""
    RenderGithubUpdateState()
    Sleep(50)

    hiddenDashHwnd := 0
    updateDir := APP_TEMP_DIR "\updates"
    stagedPath := updateDir "\" UPDATE_CHECK_STATE.assetName
    try {
        if !DirExist(updateDir)
            DirCreate(updateDir)
        if FileExist(stagedPath)
            FileDelete(stagedPath)
        Download(UPDATE_CHECK_STATE.downloadUrl, stagedPath)
        validationError := ValidateDownloadedUpdate(stagedPath, UPDATE_CHECK_STATE)
        if (validationError != "")
            throw Error(validationError)
        if (InStr(UPDATE_CHECK_STATE.assetName, "Setup")) {
            if IsUsableDialogOwner(ownerHwnd) {
                try {
                    WinHide("ahk_id " ownerHwnd)
                    hiddenDashHwnd := ownerHwnd
                }
            }
            Run(stagedPath)
            ExitApp
        }
        if !LaunchUpdateHelper(stagedPath, A_ScriptFullPath, UPDATE_CHECK_STATE.sha256)
            throw Error("Could not start the update helper.")
        ExitApp
    } catch as e {
        if (hiddenDashHwnd && DllCall("User32\IsWindow", "Ptr", hiddenDashHwnd, "Int"))
            try WinShow("ahk_id " hiddenDashHwnd)
        try {
            if FileExist(stagedPath)
                FileDelete(stagedPath)
        }
        UPDATE_CHECK_STATE.status := "error"
        UPDATE_CHECK_STATE.lastError := "Update failed: " ShortErrorMessage(e.Message, 90)
        RenderGithubUpdateState()
        ShowTopmostMsgBox(UPDATE_CHECK_STATE.lastError "`r`n`r`nYou can still download the release manually from GitHub.",
            APP_NAME " Update", "Iconx", ownerHwnd)
    }
}

FormatReleaseNotesSummary(rawBody, maxLines := 3, maxChars := 140) {
    if (rawBody == "")
        return ""
    norm := StrReplace(StrReplace(rawBody, "`r`n", "`n"), "`r", "`n")
    kept := []
    for _, rawLine in StrSplit(norm, "`n") {
        line := Trim(rawLine)
        if (line == "" || RegExMatch(line, "^[-=_*]{3,}$"))
            continue
        if RegExMatch(line, "i)^(?:Release\s+v?\d+\.\d+|Commit:|Signed:|Timestamp:|Signer:|Issuer:|Provenance:|Waivers:)")
            continue
        line := RegExReplace(line, "^(?:#+\s*|[-*•]+\s*)")
        line := RegExReplace(line, "\s+", " ")
        line := Trim(line)
        if (line == "")
            continue
        if (StrLen(line) > 40)
            line := SubStr(line, 1, 37) "..."
        kept.Push("• " line)
        if (kept.Length >= maxLines)
            break
    }
    if (kept.Length == 0)
        return ""
    summary := ""
    for idx, item in kept
        summary .= (idx == 1 ? "" : "`r`n") item
    if (StrLen(summary) > maxChars)
        summary := SubStr(summary, 1, maxChars - 3) "..."
    return summary
}

ParseGithubLatestRelease(jsonText) {
    global GITHUB_RELEASES_URL
    tagName := ""
    releaseName := ""
    releaseUrl := GITHUB_RELEASES_URL
    releaseNotes := ""
    tagPattern := '"tag_name"\s*:\s*"([^"]+)"'
    namePattern := '"name"\s*:\s*"([^"]+)"'
    urlPattern := '"html_url"\s*:\s*"([^"]+)"'
    bodyPattern := '"body"\s*:\s*"((?:\\.|[^"\\])*)"'

    if RegExMatch(jsonText, tagPattern, &tagMatch)
        tagName := DecodeGithubJsonString(tagMatch[1])
    if RegExMatch(jsonText, namePattern, &nameMatch)
        releaseName := DecodeGithubJsonString(nameMatch[1])
    if RegExMatch(jsonText, urlPattern, &urlMatch) {
        candidateUrl := DecodeGithubJsonString(urlMatch[1])
        if IsTrustedGithubReleaseUrl(candidateUrl)
            releaseUrl := candidateUrl
    }
    if RegExMatch(jsonText, bodyPattern, &bodyMatch)
        releaseNotes := FormatReleaseNotesSummary(JsonUnescape(bodyMatch[1]))

    version := ExtractSemanticVersion(tagName)
    if (version == "")
        version := ExtractSemanticVersion(releaseName)
    if (version == "" && RegExMatch(jsonText, "i)ClipOCR-Pro_v(\d+\.\d+\.\d+)\.(?:exe|zip)", &assetMatch))
        version := assetMatch[1]
    if (version == "")
        return 0
    asset := FindGithubReleaseAsset(jsonText, version)
    if IsObject(asset) {
        return { version: version, releaseUrl: releaseUrl, downloadUrl: asset.downloadUrl,
            assetName: asset.name, assetSize: asset.size, sha256: asset.sha256, releaseNotes: releaseNotes }
    }
    return { version: version, releaseUrl: releaseUrl, downloadUrl: "", assetName: "", assetSize: 0, sha256: "",
        releaseNotes: releaseNotes }
}

FindGithubReleaseAsset(jsonText, version) {
    escapedVersion := StrReplace(version, ".", "\.")
    candidateNames := [
        "App01_ClipOCR-Pro_Setup_v" version ".exe",
        "App01_ClipOCR-Setup_v" version ".exe",
        "ClipOCR-Setup.v" version ".exe",
        "ClipOCR-Pro.v" version ".exe"
    ]

    for candidateName in candidateNames {
        escapedName := StrReplace(candidateName, ".", "\.")
        assetPattern := '"name"\s*:\s*"' escapedName '"'
        assetPos := RegExMatch(jsonText, assetPattern)
        if !assetPos
            continue

        ; All remaining release-asset fields follow name in GitHub's asset object.
        assetJson := SubStr(jsonText, assetPos, 8000)
        if !RegExMatch(assetJson, '"size"\s*:\s*(\d+)', &sizeMatch)
            continue
        if !RegExMatch(assetJson, '"digest"\s*:\s*"sha256:([0-9a-fA-F]{64})"', &digestMatch)
            continue
        if !RegExMatch(assetJson, '"browser_download_url"\s*:\s*"([^"]+)"', &downloadMatch)
            continue

        downloadUrl := DecodeGithubJsonString(downloadMatch[1])
        assetSize := Integer(sizeMatch[1])
        if (!IsTrustedGithubAssetUrl(downloadUrl, version, candidateName) || assetSize < 100000 || assetSize > 100 * 1024 * 1024)
            continue
        return { name: candidateName, size: assetSize, sha256: StrLower(digestMatch[1]), downloadUrl: downloadUrl }
    }
    return 0
}

DecodeGithubJsonString(value) {
    value := StrReplace(value, "\/", "/")
    return StrReplace(value, "\u0026", "&")
}

ExtractSemanticVersion(value) {
    if RegExMatch(value, "i)(?:^|[^\d])v?(\d+)\.(\d+)\.(\d+)(?:[^\d]|$)", &match)
        return Integer(match[1]) "." Integer(match[2]) "." Integer(match[3])
    return ""
}

CompareSemanticVersions(leftVersion, rightVersion) {
    leftParts := StrSplit(leftVersion, ".")
    rightParts := StrSplit(rightVersion, ".")
    loop 3 {
        leftValue := Integer(leftParts[A_Index])
        rightValue := Integer(rightParts[A_Index])
        if (leftValue > rightValue)
            return 1
        if (leftValue < rightValue)
            return -1
    }
    return 0
}

IsTrustedGithubReleaseUrl(url) {
    return RegExMatch(url, "i)^https://github\.com/KwangBeomPark/(?:01_)?ClipOCR-Pro/releases(?:/|$)") > 0
}

IsTrustedGithubAssetUrl(url, version, assetName := "") {
    if (assetName != "") {
        expectedUrl := "https://github.com/KwangBeomPark/01_ClipOCR-Pro/releases/download/v" version "/" assetName
        if (StrLower(url) == StrLower(expectedUrl))
            return true
    }
    return RegExMatch(url, "i)^https://github\.com/KwangBeomPark/01_ClipOCR-Pro/releases/download/v" StrReplace(version, ".", "\.") "/[A-Za-z0-9._-]+\.exe$") > 0
}

ValidateDownloadedUpdate(filePath, releaseInfo) {
    if !FileExist(filePath)
        return "The downloaded file is missing."
    try {
        if (FileGetSize(filePath) != releaseInfo.assetSize)
            return "The downloaded file size does not match GitHub."
    } catch {
        return "The downloaded file size could not be verified."
    }

    fHandle := 0
    try {
        fHandle := FileOpen(filePath, "r")
        header := Buffer(2, 0)
        if (!IsObject(fHandle) || fHandle.RawRead(header, 2) != 2 || NumGet(header, 0, "UShort") != 0x5A4D)
            return "The downloaded file is not a valid Windows executable."
    } catch {
        return "The downloaded executable could not be inspected."
    } finally {
        if IsObject(fHandle)
            try fHandle.Close()
    }

    isSetup := InStr(releaseInfo.assetName, "Setup") > 0
    if (!isSetup) {
        try downloadedVersion := ExtractSemanticVersion(FileGetVersion(filePath))
        catch
            return "The downloaded executable has no readable version."
        if (downloadedVersion != releaseInfo.latestVersion)
            return "The downloaded executable version does not match the release."
    } else {
        try {
            rawVer := FileGetVersion(filePath)
            if (rawVer != "") {
                downloadedVersion := ExtractSemanticVersion(rawVer)
                if (downloadedVersion != "" && downloadedVersion != releaseInfo.latestVersion)
                    return "The downloaded executable version does not match the release."
            }
        }
    }

    actualHash := GetFileSha256(filePath)
    if (actualHash == "" || StrLower(actualHash) != StrLower(releaseInfo.sha256))
        return "SHA-256 verification failed. The file was not installed."
    return ""
}

GetFileSha256(filePath) {
    hProvider := 0
    hHash := 0
    fHandle := 0
    if !DllCall("advapi32\CryptAcquireContextW", "Ptr*", &hProvider, "Ptr", 0, "Ptr", 0, "UInt", 24,
        "UInt", 0xF0000000)
        return ""

    try {
        if !DllCall("advapi32\CryptCreateHash", "Ptr", hProvider, "UInt", 0x800C, "Ptr", 0, "UInt", 0, "Ptr*", &hHash)
            return ""
        fHandle := FileOpen(filePath, "r")
        if !IsObject(fHandle)
            return ""
        chunk := Buffer(1024 * 1024, 0)
        Loop {
            bytesRead := fHandle.RawRead(chunk, chunk.Size)
            if !bytesRead
                break
            if !DllCall("advapi32\CryptHashData", "Ptr", hHash, "Ptr", chunk.Ptr, "UInt", bytesRead, "UInt", 0)
                return ""
        }

        hashLength := 32
        hashBytes := Buffer(hashLength, 0)
        if !DllCall("advapi32\CryptGetHashParam", "Ptr", hHash, "UInt", 2, "Ptr", hashBytes.Ptr, "UInt*", &hashLength,
            "UInt", 0)
            return ""
        result := ""
        Loop hashLength
            result .= Format("{:02x}", NumGet(hashBytes, A_Index - 1, "UChar"))
        return result
    } catch {
        return ""
    } finally {
        if IsObject(fHandle)
            try fHandle.Close()
        if hHash
            DllCall("advapi32\CryptDestroyHash", "Ptr", hHash)
        if hProvider
            DllCall("advapi32\CryptReleaseContext", "Ptr", hProvider, "UInt", 0)
    }
}

CanWriteToFolder(folder) {
    probePath := folder "\.clipocr_update_probe_" DllCall("GetCurrentProcessId") "_" A_TickCount ".tmp"
    try {
        FileAppend("probe", probePath, "UTF-8")
        FileDelete(probePath)
        return true
    } catch {
        try {
            if FileExist(probePath)
                FileDelete(probePath)
        }
        return false
    }
}

LaunchUpdateHelper(sourcePath, targetPath, expectedHash) {
    global APP_TEMP_DIR
    SplitPath(targetPath, , &targetDir)
    helperPath := APP_TEMP_DIR "\update_clipocr.ps1"
    logPath := APP_TEMP_DIR "\update.log"
    helperLines := [
        "param(",
        "    [Parameter(Mandatory=$true)][int]$ParentProcessId,",
        "    [Parameter(Mandatory=$true)][string]$Source,",
        "    [Parameter(Mandatory=$true)][string]$Target,",
        "    [Parameter(Mandatory=$true)][string]$ExpectedHash,",
        "    [Parameter(Mandatory=$true)][string]$LogPath",
        ")",
        "$ErrorActionPreference = 'Stop'",
        "$replacement = $null",
        "$backup = $Target + '.previous'",
        "try {",
        "    Wait-Process -Id $ParentProcessId -Timeout 30 -ErrorAction SilentlyContinue",
        "    if (Get-Process -Id $ParentProcessId -ErrorAction SilentlyContinue) {",
        "        throw 'The running app did not close in time.'",
        "    }",
        "    $actualHash = (Get-FileHash -LiteralPath $Source -Algorithm SHA256).Hash.ToLowerInvariant()",
        "    if ($actualHash -ne $ExpectedHash.ToLowerInvariant()) {",
        "        throw 'The staged update hash changed before installation.'",
        "    }",
        "    $targetDirectory = [IO.Path]::GetDirectoryName($Target)",
        "    $replacement = Join-Path $targetDirectory ('.clipocr_' + [guid]::NewGuid().ToString('N') + '.exe')",
        "    Copy-Item -LiteralPath $Source -Destination $replacement -Force",
        "    if (Test-Path -LiteralPath $Target) {",
        "        Copy-Item -LiteralPath $Target -Destination $backup -Force",
        "    }",
        "    try {",
        "        Copy-Item -LiteralPath $replacement -Destination $Target -Force",
        "    } catch {",
        "        if (Test-Path -LiteralPath $backup) {",
        "            Copy-Item -LiteralPath $backup -Destination $Target -Force",
        "        }",
        "        throw",
        "    }",
        "    Start-Process -FilePath $Target",
        "    Remove-Item -LiteralPath $Source -Force -ErrorAction SilentlyContinue",
        "    Set-Content -LiteralPath $LogPath -Value ('Updated successfully at ' + (Get-Date).ToString('s')) -Encoding UTF8",
        "} catch {",
        "    Add-Content -LiteralPath $LogPath -Value ((Get-Date).ToString('s') + ' Update failed: ' + $_.Exception.Message) -Encoding UTF8",
        "    Add-Type -AssemblyName PresentationFramework",
        "    [System.Windows.MessageBox]::Show('ClipOCR-Pro could not finish the update. The previous app file was preserved. See: ' + $LogPath, 'ClipOCR-Pro Update') | Out-Null",
        "    exit 1",
        "} finally {",
        "    if ($replacement -and (Test-Path -LiteralPath $replacement)) {",
        "        Remove-Item -LiteralPath $replacement -Force -ErrorAction SilentlyContinue",
        "    }",
        "}",
        "Remove-Item -LiteralPath $PSCommandPath -Force -ErrorAction SilentlyContinue"
    ]
    helperScript := ""
    for index, line in helperLines
        helperScript .= (index == 1 ? "" : "`r`n") line

    try {
        if !DirExist(APP_TEMP_DIR)
            DirCreate(APP_TEMP_DIR)
        if FileExist(helperPath)
            FileDelete(helperPath)
        FileAppend(helperScript, helperPath, "UTF-8")
        command := 'powershell.exe -NoProfile -ExecutionPolicy Bypass -File "' helperPath '" -ParentProcessId '
            DllCall("GetCurrentProcessId") ' -Source "' sourcePath '" -Target "' targetPath '" -ExpectedHash "'
            expectedHash '" -LogPath "' logPath '"'
        if CanWriteToFolder(targetDir)
            Run(command, , "Hide")
        else
            Run("*RunAs " command)
        return true
    } catch {
        return false
    }
}

SCW_MinimizeAll() {
    for hwnd, winInfo in ClipWins
        MinimizeClipWin(hwnd, winInfo)
}

SCW_RestoreAll() {
    for hwnd, winInfo in ClipWins
        RestoreClipWin(hwnd, winInfo)
}

SCW_CloseAll() {
    ; Iterate the map and close all windows.
    targetHwnds := []
    for hwnd, info in ClipWins
        targetHwnds.Push(info.gui)

    for guiObj in targetHwnds
        CloseClipWin(guiObj)

    ToolTip("✅ 모든 캡처 창 닫기 완료`r`n✅ All clips closed.")
    SetTimer(() => ToolTip(), -2000)
}

/**
 * 활성화된 모든 플로팅 캡처 창을 모니터상에 순차 정렬(계단식 캐스케이드) 배치하는 알고리즘 함수
 * Cascade-sorts all active floating capture windows neatly across connected monitors.
 * @returns {None}
 */
SCW_SortCascade() {
    static currentMonitor := 0  ; Monitor toggle state

    arr := []
    for hwnd, winInfo in ClipWins {
        arr.Push(winInfo)
    }

    n := arr.Length
    if (n == 0)
        return

    ; Check monitor count and cycle the target monitor.
    monCount := MonitorGetCount()
    currentMonitor := Mod(currentMonitor, monCount) + 1  ; 1 → 2 → ... → 1

    ; Get the top-left coordinates of the selected monitor.
    MonitorGet(currentMonitor, &monLeft, &monTop)

    ; Sort by ID using bubble sort.
    loop n {
        i := 1
        while (i < n) {
            if (arr[i].id > arr[i + 1].id) {
                temp := arr[i]
                arr[i] := arr[i + 1]
                arr[i + 1] := temp
            }
            i++
        }
    }

    ; Cascade windows from the selected monitor's top-left corner.
    for index, winInfo in arr {
        x := monLeft + (n - index) * MINI_SIZE
        y := monTop + (index - 1) * MINI_SIZE
        WinMove(x, y, , , winInfo.gui.Hwnd)
        WinMoveTop("ahk_id " winInfo.gui.Hwnd)
    }
    global CLIP_TOOLBAR_TARGET_HWND
    if (CLIP_TOOLBAR_TARGET_HWND && ClipWins.Has(CLIP_TOOLBAR_TARGET_HWND))
        ShowClipToolbarFor(CLIP_TOOLBAR_TARGET_HWND)

    ToolTip("📐 모니터 " currentMonitor "/" monCount " 정렬`r`n📐 Sorted to Monitor " currentMonitor "/" monCount)
    SetTimer(() => ToolTip(), -1500)
}

; ── Windows startup auto-run helpers ──
GetStartupShortcutPath() {
    return A_Startup "\ClipOCR-Pro.lnk"
}

HasLegacyStartupRegistry() {
    static regKey := "HKCU\Software\Microsoft\Windows\CurrentVersion\Run"
    try {
        val := RegRead(regKey, "ScreenClipTool")
        return (val != "")
    } catch {
        return false
    }
}

DeleteLegacyStartupRegistry() {
    static regKey := "HKCU\Software\Microsoft\Windows\CurrentVersion\Run"
    try RegDelete(regKey, "ScreenClipTool")
    try RegDelete(regKey, "ClipOCR-Pro")
    try RegDelete(regKey, "ClipOCR")
}

CleanLegacyShortcuts() {
    legacyPaths := [
        A_Startup "\ScreenClipTool.lnk",
        A_Startup "\App03_ClipOCR-Pro.lnk",
        A_Startup "\App01_ClipOCR-Pro.lnk",
        A_Desktop "\ScreenClipTool.lnk",
        A_Desktop "\App03_ClipOCR-Pro.lnk",
        A_Desktop "\App01_ClipOCR-Pro.lnk",
        A_Programs "\ScreenClipTool.lnk",
        A_Programs "\ClipOCR-Pro.lnk"
    ]
    for p in legacyPaths {
        try {
            if FileExist(p)
                FileDelete(p)
        }
    }
    DeleteLegacyStartupRegistry()
}

IsStartupEnabled() {
    return (FileExist(GetStartupShortcutPath()) != "" || HasLegacyStartupRegistry())
}

EnableStartup() {
    global APP_NAME, APP_ICON_PATH, APP_SOURCE_ICON_PATH

    linkPath := GetStartupShortcutPath()
    targetPath := A_IsCompiled ? A_ScriptFullPath : A_AhkPath
    shortcutArgs := A_IsCompiled ? "" : ('"' A_ScriptFullPath '"')

    if (targetPath == "")
        return false

    iconPath := ""
    if FileExist(APP_ICON_PATH)
        iconPath := APP_ICON_PATH
    else if FileExist(APP_SOURCE_ICON_PATH)
        iconPath := APP_SOURCE_ICON_PATH

    try {
        DirCreate(A_Startup)
        if FileExist(linkPath)
            FileDelete(linkPath)
        FileCreateShortcut(targetPath, linkPath, A_ScriptDir, shortcutArgs, APP_NAME, iconPath)
        CleanLegacyShortcuts()
        return (FileExist(linkPath) != "")
    } catch {
        return false
    }
}

DisableStartup() {
    linkPath := GetStartupShortcutPath()
    try {
        if FileExist(linkPath)
            FileDelete(linkPath)
    }
    CleanLegacyShortcuts()
    return !IsStartupEnabled()
}
