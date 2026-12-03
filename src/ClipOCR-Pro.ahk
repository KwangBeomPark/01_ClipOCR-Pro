#Requires AutoHotkey v2.0
; The default warning categories go to stdout (captured by build.ps1, which treats any warning as a
; failure) instead of a dialog that would hang headless runs.
#Warn VarUnset, StdOut
#Warn Unreachable, StdOut
; Single-instance enforcement happens in ReplacePreviousInstance() for interactive launches only,
; so --health-check and --ocr-file never terminate a running tray instance.
#SingleInstance Off
;@Ahk2Exe-SetMainIcon ..\assets\ClipOCR-Pro.ico
;@Ahk2Exe-SetVersion 1.7.4.0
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

; ── App metadata ──
global APP_NAME := "ClipOCR-Pro"
global APP_VERSION := "1.7.4"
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
global bmcBtnPath := APP_TEMP_DIR "\bmc_btn.png"
global githubIconPath := ""

; Default runtime/setting globals initialized before CLI handlers (--health-check exits early at line 58).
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
global SELECTED_TRANSLATE_STATE := { seq: 0, req: 0, sourceText: "", copyInProgress: false, timerFn: 0 }
global MAIL_SIZE_CHECK_RUNNING := false
global CLIPBOARD_OP_IN_PROGRESS := false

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

if !pToken := Gdip_Startup() {
    MsgBox "GDI+ failed to start."
    ExitApp
}

OnExit AppCleanup

AppCleanup(*) {
    global pToken, TEMP_FILES
    try CleanupActiveOcrResources()
    try Gdip_Shutdown(pToken)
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
global UNDO_MAX := 5            ; Maximum undo steps
global MAIL_COPY_TIMEOUT_SECONDS := 3
global MAIL_SUBJECT_ALLOWANCE_BYTES := 8 * 1024
global MAIL_HEADER_ALLOWANCE_BYTES := 64 * 1024
global MAIL_ENCODING_FACTOR := 1.37

; ── User settings: keep the Registry path name for backward compatibility ──
global CLIP_WIDTH := 1000
global COPY_OUTLINE_ENABLED := false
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
global ANNOTATION_MODE := ""
global ANNOTATION_TARGET_HWND := 0
global TEXT_SOURCE_LAST_HWND := 0
global TEMP_FILES := []
global ENABLE_BMC_AUTO_DOWNLOAD := false
global UPDATE_CHECK_STATE := { status: "idle", latestVersion: "", releaseUrl: GITHUB_RELEASES_URL,
    downloadUrl: "", assetName: "", assetSize: 0, sha256: "", lastError: "", request: 0, startedTick: 0,
    statusCtrl: 0, detailCtrl: 0, updateBtn: 0, dashboardHwnd: 0 }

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

; Copied and saved images do not add an outline; border styling applies only to floating clip windows.
COPY_OUTLINE_ENABLED := false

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
TRAY_TEXT_TRANSLATE_ITEM := "🌐 Translate Selected Text (" GetTextTranslateHotkeyLabel(TEXT_TRANSLATE_HOTKEY) ")"
Tray.Add(TRAY_TEXT_TRANSLATE_ITEM, (*) => TranslateSelectedText(true))
Tray.Add("⚙️ Preferences & About", (*) => ShowDashboardDialog())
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

; bmcBtnPath is defined with the global asset paths near the top of the script.

; Do not auto-download external images by default in corporate security environments.
if ENABLE_BMC_AUTO_DOWNLOAD
    SetTimer(DownloadBmcButton, -100)

DownloadBmcButton() {
    global bmcBtnPath, APP_TEMP_DIR
    if !FileExist(bmcBtnPath) {
        try {
            if !DirExist(APP_TEMP_DIR)
                DirCreate(APP_TEMP_DIR)
            Download("https://cdn.buymeacoffee.com/buttons/v2/default-yellow.png", bmcBtnPath)
        }
    }
}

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
for presetIndex, preset in GetImageSavePresetOptions()
    ImagePresetMenu.Add(preset.label, BindImageSavePreset(presetIndex))
UpdateImageSavePresetMenu()
ClipMenu.Add("🖼️ 15. Image Quality && Size", ImagePresetMenu)
ClipMenu.Add() ; Separator
ClipMenu.Add("📐 16. Sort All Clips (Ctrl+Left)", (*) => SCW_SortCascade())
ClipMenu.Add("🔽 17. Minimize All (Ctrl+Up)", (*) => SCW_MinimizeAll())
ClipMenu.Add("🔼 18. Restore All (Ctrl+Down)", (*) => SCW_RestoreAll())
ClipMenu.Add("❌ 19. Close All Clips (Ctrl+Esc)", (*) => SCW_CloseAll())
ClipMenu.Add("⚙️ 20. Preferences & About", (*) => ShowDashboardDialog())

; ── Startup welcome tooltip ──
ToolTip(UIText("startup_ready", Map("app", APP_NAME, "hotkey", GetTextTranslateHotkeyLabel(TEXT_TRANSLATE_HOTKEY))))
SetTimer(() => ToolTip(), -4000)

SetTimer(TrackLastTextSourceWindow, 250)
; Ensure the keyboard hook is active so physical LCtrl/RAlt queries ignore synthetic AltGr LCtrl.
InstallKeybdHook()
ApplyCaptureHotkey()
ApplyTextTranslateHotkey()

; Optional support/QA entry point: open the settings window directly.
if (A_Args.Length > 0 && A_Args[1] == "--settings")
    SetTimer(ShowDashboardDialog, -100)

; ── Register capture-window mouse message handlers once (they dispatch by hwnd) ──
OnMessage(0x0201, WM_LBUTTONDOWN)     ; WM_LBUTTONDOWN
OnMessage(0x0203, WM_LBUTTONDOWN)     ; WM_LBUTTONDBLCLK (double click)
OnMessage(0x0204, WM_RBUTTONDOWN)     ; WM_RBUTTONDOWN (right click)

; Hotkeys
$^#0:: EstimateOutlookWebMailSize()

#HotIf CAPTURE_IN_PROGRESS
Esc:: CancelActiveCapture()
#HotIf

#HotIf !CAPTURE_IN_PROGRESS && WinActive("ScreenClippingWindow ahk_class AutoHotkeyGUI")
^c:: SCW_Win2Clipboard()
^s:: SCW_Win2File()
^z:: SCW_Undo()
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

CancelActiveCapture(*) {
    global CAPTURE_CANCELLED
    CAPTURE_CANCELLED := true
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

        pBitmap := Gdip_BitmapFromScreen(Area.X "|" Area.Y "|" Area.W "|" Area.H)
        if !pBitmap {
            ToolTip(UIText("capture_failed"))
            SetTimer(() => ToolTip(), -3000)
            return
        }

        hwnd := CreateClipWin(pBitmap, Area.X, Area.Y)

        if clipToClipboard {
            WinActivate("ahk_id " hwnd)
            SCW_Win2Clipboard()
        }
    } finally {
        CAPTURE_CANCELLED := false
        CAPTURE_IN_PROGRESS := false
    }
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

NormalizeCopyOutline(value) {
    value := Trim(String(value))
    if (value == "0")
        return false
    if (value == "1")
        return true
    return false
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

ClipboardHasHtmlFormat() {
    htmlFormat := DllCall("RegisterClipboardFormat", "Str", "HTML Format", "UInt")
    return htmlFormat && DllCall("IsClipboardFormatAvailable", "UInt", htmlFormat)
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

; ── UI localization ──
; Core runtime tooltips follow the Manual language preference (MANUAL_LANG).
; This is an incremental pass: only high-frequency messages are localized here.
GetDefaultUILang() {
    ; Derive a sensible default UI language from the Windows UI locale.
    switch A_Language {
        case "0412": return "ko"
        case "0415": return "pl"
        case "0407", "0807", "0c07": return "de"
        case "040c", "080c", "0c0c", "100c": return "fr"
        case "040a", "080a", "0c0a": return "es"
        default: return "en"
    }
}

GetUILang() {
    global MANUAL_LANG
    return MANUAL_LANG
}

UIText(key, replacements := 0) {
    static table := BuildUIStringTable()
    if !table.Has(key)
        return key
    entry := table[key]
    lang := GetUILang()
    text := entry.Has(lang) ? entry[lang] : entry["en"]
    if IsObject(replacements) {
        for name, value in replacements
            text := StrReplace(text, "{" name "}", String(value))
    }
    return text
}

BuildUIStringTable() {
    t := Map()
    t["startup_ready"] := Map(
        "ko", "📸 {app} 준비 완료!`r`nWin+왼쪽 드래그: 캡처`r`n{hotkey}: 선택 텍스트 번역",
        "en", "📸 {app} Ready!`r`nWin+Left-Drag: Capture`r`n{hotkey}: Translate selected text",
        "pl", "📸 {app} gotowe!`r`nWin+lewe przeciągnięcie: przechwyć`r`n{hotkey}: przetłumacz zaznaczony tekst",
        "de", "📸 {app} bereit!`r`nWin+Linksziehen: Aufnahme`r`n{hotkey}: markierten Text übersetzen",
        "fr", "📸 {app} prêt !`r`nWin+clic gauche glissé : capturer`r`n{hotkey} : traduire le texte sélectionné",
        "es", "📸 {app} listo!`r`nWin+arrastrar izq.: capturar`r`n{hotkey}: traducir texto seleccionado")
    t["capture_drag_prompt"] := Map(
        "ko", "🖱️ 마우스 왼쪽 버튼으로 캡처할 영역을 드래그하세요 (Esc 취소)",
        "en", "🖱️ Drag with the left mouse button to capture (Esc to cancel)",
        "pl", "🖱️ Przeciągnij lewym przyciskiem myszy, aby przechwycić (Esc anuluje)",
        "de", "🖱️ Mit linker Maustaste Bereich zum Aufnehmen ziehen (Esc: Abbruch)",
        "fr", "🖱️ Glissez avec le bouton gauche pour capturer (Échap annuler)",
        "es", "🖱️ Arrastra con el botón izquierdo para capturar (Esc cancela)")
    t["capture_drag_hint"] := Map(
        "ko", "📸 Win + 왼쪽 버튼을 누른 채 영역을 드래그하세요.",
        "en", "📸 Hold Win + Left button and drag an area to capture.",
        "pl", "📸 Przytrzymaj Win + lewy przycisk i przeciągnij obszar.",
        "de", "📸 Win + linke Taste gedrückt halten und Bereich ziehen.",
        "fr", "📸 Maintenez Win + bouton gauche et faites glisser une zone.",
        "es", "📸 Mantén Win + botón izquierdo y arrastra un área.")
    t["capture_timeout"] := Map(
        "ko", "⏱️ 캡처 대기 시간이 초과되어 취소되었습니다.",
        "en", "⏱️ Capture cancelled after waiting too long.",
        "pl", "⏱️ Przekroczono czas oczekiwania na przechwycenie.",
        "de", "⏱️ Aufnahme wegen Zeitüberschreitung abgebrochen.",
        "fr", "⏱️ Capture annulée après expiration du délai.",
        "es", "⏱️ Captura cancelada por tiempo de espera agotado.")
    t["capture_failed"] := Map(
        "ko", "⚠️ 화면 캡처에 실패했습니다.",
        "en", "⚠️ Screen capture failed.",
        "pl", "⚠️ Przechwytywanie ekranu nie powiodło się.",
        "de", "⚠️ Bildschirmaufnahme fehlgeschlagen.",
        "fr", "⚠️ Échec de la capture d'écran.",
        "es", "⚠️ Error en la captura de pantalla.")
    t["copy_ok"] := Map(
        "ko", "✅ 클립보드 복사 완료: {w}×{h}`r`n{format} 예상 {size} ({quality})",
        "en", "✅ Copied to clipboard: {w}×{h}`r`nEst. {format} {size} ({quality})",
        "pl", "✅ Skopiowano do schowka: {w}×{h}`r`nSzac. {format} {size} ({quality})",
        "de", "✅ In Zwischenablage kopiert: {w}×{h}`r`nGesch. {format} {size} ({quality})",
        "fr", "✅ Copié dans le presse-papiers : {w}×{h}`r`n{format} est. {size} ({quality})",
        "es", "✅ Copiado al portapapeles: {w}×{h}`r`n{format} est. {size} ({quality})")
    t["copy_savewarn"] := Map(
        "ko", "`r`n⚠️ 가로폭 설정을 저장하지 못했습니다.",
        "en", "`r`n⚠️ Could not save the width setting.",
        "pl", "`r`n⚠️ Nie udało się zapisać ustawienia szerokości.",
        "de", "`r`n⚠️ Breiteneinstellung konnte nicht gespeichert werden.",
        "fr", "`r`n⚠️ Impossible d'enregistrer le réglage de largeur.",
        "es", "`r`n⚠️ No se pudo guardar el ajuste de ancho.")
    t["size_unknown"] := Map(
        "ko", "확인 불가", "en", "unknown", "pl", "nieznany",
        "de", "unbekannt", "fr", "inconnu", "es", "desconocido")
    t["lossless"] := Map(
        "ko", "무손실", "en", "lossless", "pl", "bezstratny",
        "de", "verlustfrei", "fr", "sans perte", "es", "sin pérdida")
    t["copy_failed"] := Map(
        "ko", "⚠️ 클립보드 복사 실패: {error}",
        "en", "⚠️ Copy to clipboard failed: {error}",
        "pl", "⚠️ Kopiowanie do schowka nie powiodło się: {error}",
        "de", "⚠️ Kopieren in die Zwischenablage fehlgeschlagen: {error}",
        "fr", "⚠️ Échec de la copie dans le presse-papiers : {error}",
        "es", "⚠️ Error al copiar al portapapeles: {error}")
    t["save_ok"] := Map(
        "ko", "✅ {format} 저장 완료: {w}×{h} | {size}`r`n{path}",
        "en", "✅ {format} saved: {w}×{h} | {size}`r`n{path}",
        "pl", "✅ Zapisano {format}: {w}×{h} | {size}`r`n{path}",
        "de", "✅ {format} gespeichert: {w}×{h} | {size}`r`n{path}",
        "fr", "✅ {format} enregistré : {w}×{h} | {size}`r`n{path}",
        "es", "✅ {format} guardado: {w}×{h} | {size}`r`n{path}")
    t["save_failed"] := Map(
        "ko", "⚠️ 파일 저장 실패: {error}",
        "en", "⚠️ File save failed: {error}",
        "pl", "⚠️ Zapis pliku nie powiódł się: {error}",
        "de", "⚠️ Speichern der Datei fehlgeschlagen: {error}",
        "fr", "⚠️ Échec de l'enregistrement du fichier : {error}",
        "es", "⚠️ Error al guardar el archivo: {error}")
    t["translating"] := Map(
        "ko", "🌐 번역 중...", "en", "🌐 Translating...", "pl", "🌐 Tłumaczenie...",
        "de", "🌐 Übersetze...", "fr", "🌐 Traduction...", "es", "🌐 Traduciendo...")
    t["translate_failed"] := Map(
        "ko", "❌ 번역 실패: {error}",
        "en", "❌ Translation failed: {error}",
        "pl", "❌ Tłumaczenie nie powiodło się: {error}",
        "de", "❌ Übersetzung fehlgeschlagen: {error}",
        "fr", "❌ Échec de la traduction : {error}",
        "es", "❌ Error de traducción: {error}")
    return t
}

/**
 * 플로팅 창의 우클릭 메뉴에서 특정 타겟 언어를 선택하여 구글 이미지 번역을 실행하는 함수
 * Triggers Google Image Translation with a user-selected target language from the context menu.
 * @param {String} targetLang - 타겟 언어 코드 (ko, en, pl 등) / Target language code
 * @returns {None}
 */
GoogleImageTranslate(targetLang) {
    global RightClickedHwnd
    if !ClipWins.Has(RightClickedHwnd)
        return
    if !IsTextTranslateLangSupported(targetLang)
        targetLang := "ko"
    if !EnsureTranslationConsent()
        return

    clipBackup := SafeClipboardBackup()
    if !clipBackup.ok {
        ToolTip("⚠️ 클립보드를 백업하지 못했습니다.`r`n⚠️ Could not back up clipboard.")
        SetTimer(() => ToolTip(), -3000)
        return
    }

    pBitmap := ClipWins[RightClickedHwnd].pBitmap
    try {
        Gdip_SetBitmapToClipboard(pBitmap)
        Run("https://translate.google.com/?sl=auto&tl=" UriEncode(targetLang) "&op=images")
        ToolTip("🌐 구글 번역(이미지) 열기 중...`r`n🌐 Opening Google Image Translation...")
        AutoPasteToGoogleTranslate(clipBackup)
    } catch as e {
        SafeClipboardRestore(clipBackup)
        ToolTip("⚠️ 이미지 번역 실행 실패: " ShortErrorMessage(e.Message) "`r`n⚠️ Image translation failed.")
        SetTimer(() => ToolTip(), -3500)
    }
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
 * @returns {None}
 */
AutoPasteToGoogleTranslate(clipBackup := "") {
    SetTimer(_DoPaste, -1000)

    _DoPaste() {
        global ClipWins
        ; Multilingual browser title patterns.
        patterns := ["Google Translate", "Google 번역", "Tłumacz Google", "translate.google"]
        hwndTarget := 0
        loweredClips := []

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

            Sleep(1500) ; Wait for page loading (1.5 seconds)

            ; Click the browser center to ensure page focus before pasting.
            WinGetPos(&winX, &winY, &winW, &winH, "ahk_id " hwndTarget)
            CoordMode("Mouse", "Screen")
            Click(winX + winW // 2, winY + winH // 2)
            Send("^v")
            Sleep(300)

            ToolTip("✅ 이미지 붙여넣기 완료!`r`n✅ Image pasted to Google Translate!")
            SetTimer(() => ToolTip(), -3000)
        } catch as e {
            ToolTip("⚠️ 이미지 붙여넣기 실패: " ShortErrorMessage(e.Message) "`r`n⚠️ Image paste failed.")
            SetTimer(() => ToolTip(), -4000)
        } finally {
            for _, clipHwnd in loweredClips {
                if WinExist("ahk_id " clipHwnd)
                    try WinSetAlwaysOnTop(true, "ahk_id " clipHwnd)
            }
            SafeClipboardRestore(clipBackup)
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

    ; YesNo + warning icon + MB_TOPMOST (0x40000) so the notice is not hidden behind always-on-top windows.
    result := MsgBox(message, APP_NAME " - 번역 개인정보 안내 / Translation Privacy Notice", "YesNo Icon! 0x40000")
    if (result != "Yes")
        return false

    TRANSLATE_CONSENT := true
    ; Consent is app-local; a failed save still permits this explicitly approved session.
    if !SafeRegWriteString(1, REG_PATH, "TranslateConsent")
        MsgBox("Translation consent could not be saved. You will be asked again after restarting the app.", APP_NAME, 262160)
    return true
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

ShowTextTranslationPopup(sourceText, translatedText, httpFactory := 0) {
    global TextTranslatePopupHwnd, TEXT_TRANSLATE_LANG, TEXT_TRANSLATE_FONT_SIZE

    if (TextTranslatePopupHwnd && WinExist("ahk_id " TextTranslatePopupHwnd))
        WinClose("ahk_id " TextTranslatePopupHwnd)

    PopGui := Gui("+AlwaysOnTop +ToolWindow +Border +Resize -DPIScale +MinSize320x200", "Translation by Google")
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

SelectArea(waitForPress := false) {
    global CAPTURE_CANCELLED
    EnsurePerMonitorDpiAwareness()
    CoordMode("Mouse", "Screen")
    CatchGui := 0
    SelGui := 0
    escCancelled := false
    MX := 0
    MY := 0
    MXend := 0
    MYend := 0

    try {
        if (waitForPress) {
            vx := SysGet(76), vy := SysGet(77), vw := SysGet(78), vh := SysGet(79)
            if (vw <= 0 || vh <= 0)
                vx := 0, vy := 0, vw := A_ScreenWidth, vh := A_ScreenHeight
            CatchGui := Gui("+AlwaysOnTop -Caption +ToolWindow -DPIScale")
            CatchGui.BackColor := "000000"
            WinSetTransparent(1, CatchGui.Hwnd)
            CatchGui.Show("x" vx " y" vy " w" vw " h" vh " NA")

            ToolTip(UIText("capture_drag_prompt"))
            waitStart := DllCall("GetTickCount64", "Int64")
            pressed := false
            loop {
                if (CAPTURE_CANCELLED || GetKeyState("Esc", "P")) {
                    escCancelled := true
                    return { X: 0, Y: 0, W: 0, H: 0, reason: "esc" }
                }
                if GetKeyState("RButton", "P") {
                    KeyWait("RButton", "T2")
                    return { X: 0, Y: 0, W: 0, H: 0, reason: "esc" }
                }
                if GetKeyState("LButton", "P") {
                    pressed := true
                    break
                }
                if (DllCall("GetTickCount64", "Int64") - waitStart >= 15000)
                    break
                Sleep(10)
            }
            ToolTip()
            if !pressed
                return { X: 0, Y: 0, W: 0, H: 0, reason: "timeout" }
        } else if (CAPTURE_CANCELLED || GetKeyState("Esc", "P")) {
            escCancelled := true
            return { X: 0, Y: 0, W: 0, H: 0, reason: "esc" }
        } else if !GetKeyState("LButton", "P") {
            return { X: 0, Y: 0, W: 0, H: 0, reason: "not_pressed" }
        }

        MouseGetPos(&MX, &MY)
        SelGui := Gui("+AlwaysOnTop -Caption +Border +ToolWindow +E0x20 -DPIScale")
        WinSetTransparent(80, SelGui.Hwnd)
        SelGui.BackColor := "Yellow"

        loop {
            if (CAPTURE_CANCELLED || GetKeyState("Esc", "P")) {
                escCancelled := true
                return { X: 0, Y: 0, W: 0, H: 0, reason: "esc" }
            }
            if !GetKeyState("LButton", "P")
                break
            Sleep(10)
            if (CAPTURE_CANCELLED || GetKeyState("Esc", "P")) {
                escCancelled := true
                return { X: 0, Y: 0, W: 0, H: 0, reason: "esc" }
            }
            MouseGetPos(&MXend, &MYend)
            selW := Abs(MX - MXend)
            selH := Abs(MY - MYend)
            selX := (MX < MXend) ? MX : MXend
            selY := (MY < MYend) ? MY : MYend
            if (selW > 0 && selH > 0)
                SelGui.Show("x" selX " y" selY " w" selW " h" selH " NA")
        }

        if (CAPTURE_CANCELLED || GetKeyState("Esc", "P")) {
            escCancelled := true
            return { X: 0, Y: 0, W: 0, H: 0, reason: "esc" }
        }

        MouseGetPos(&MXend, &MYend)
        X := (MX < MXend) ? MX : MXend
        Y := (MY < MYend) ? MY : MYend
        W := Abs(MX - MXend)
        H := Abs(MY - MYend)
        return { X: X, Y: Y, W: W, H: H, reason: (W >= 10 && H >= 10) ? "ok" : "too_small" }
    } finally {
        if (waitForPress)
            ToolTip()
        if IsObject(SelGui)
            try SelGui.Destroy()
        if IsObject(CatchGui)
            try CatchGui.Destroy()
        ; Keep CAPTURE_IN_PROGRESS active until physical Esc is released so held Esc key-repeat
        ; does not close existing floating clip windows via SCW_CloseWin().
        if escCancelled {
            while GetKeyState("Esc", "P")
                Sleep(15)
        }
    }
}

DrawRectPreview(bgColor, hasBorder := true) {
    EnsurePerMonitorDpiAwareness()
    CoordMode("Mouse", "Screen")
    MouseGetPos(&screenStartX, &screenStartY)
    options := "+AlwaysOnTop -Caption +ToolWindow +E0x20 -DPIScale" . (hasBorder ? " +Border" : "")
    PreviewGui := Gui(options)
    WinSetTransparent(100, PreviewGui.Hwnd)
    PreviewGui.BackColor := bgColor

    x := 0, y := 0, w := 0, h := 0
    loop {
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
    PreviewGui.Destroy()
    MouseGetPos(&sMXend, &sMYend)
    w := Abs(screenStartX - sMXend)
    h := Abs(screenStartY - sMYend)
    x := (screenStartX < sMXend) ? screenStartX : sMXend
    y := (screenStartY < sMYend) ? screenStartY : sMYend
    return { x: x, y: y, w: w, h: h }
}

; Rubber-band preview that also preserves drag direction (start -> end) for arrows.
DrawVectorPreview(bgColor := "Red") {
    EnsurePerMonitorDpiAwareness()
    CoordMode("Mouse", "Screen")
    MouseGetPos(&sx, &sy)
    PreviewGui := Gui("+AlwaysOnTop -Caption +ToolWindow +E0x20 -DPIScale +Border")
    WinSetTransparent(120, PreviewGui.Hwnd)
    PreviewGui.BackColor := bgColor

    ex := sx, ey := sy
    loop {
        if !GetKeyState("LButton", "P")
            break
        Sleep(10)
        MouseGetPos(&ex, &ey)
        x := Min(sx, ex), y := Min(sy, ey)
        w := Abs(sx - ex), h := Abs(sy - ey)
        if (w > 0 && h > 0)
            PreviewGui.Show("x" x " y" y " w" w " h" h " NA")
    }
    PreviewGui.Destroy()
    MouseGetPos(&ex, &ey)
    return { x1: sx, y1: sy, x2: ex, y2: ey }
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
    Pic := ClipGui.Add("Picture", "x" b " y" b " w" W " h" H, "HBITMAP:*" hBitmap)
    DllCall("DeleteObject", "ptr", hBitmap)

    ; Add a tiny close button in the top right
    CloseBtnSize := 16
    CloseBtnX := W + b - CloseBtnSize
    CloseBtnY := b
    CloseBtn := ClipGui.Add("Text", "x" CloseBtnX " y" CloseBtnY " w" CloseBtnSize " h" CloseBtnSize " Center +BackgroundTrans cWhite +0x200",
        "×")
    CloseBtn.SetFont("s14 Bold")
    CloseBtn.OnEvent("Click", (*) => CloseClipWin(ClipGui))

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

    hwnd := ClipGui.Hwnd
    ClipWins[hwnd] := { pBitmap: pBitmap, w: W, h: H, borderW: b, gui: ClipGui, IsMinimized: false, id: assignedId, NumText: NumText,
        NumBg: NumBg, closeBtn: CloseBtn,
        picCtrl: Pic, UndoStack: [], UndoSeqStack: [], AnnotSeq: 1, bitmapRevision: 0, orgX: x - b, orgY: y - b }

    ; Mouse message handlers (WM_LBUTTONDOWN/DBLCLK/RBUTTONDOWN) are registered once at startup.

    ClipGui.OnEvent("Close", (*) => CloseClipWin(ClipGui))

    UpdateTrayTip()
    return hwnd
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

    winInfo.gui.BackColor := WINDOW_BORDER_COLOR
    winInfo.picCtrl.Move(newB, newB, winInfo.w, winInfo.h)
    if (winInfo.HasProp("closeBtn") && IsObject(winInfo.closeBtn))
        winInfo.closeBtn.Move(winInfo.w + newB - 16, newB, 16, 16)

    winInfo.orgX := newX
    winInfo.orgY := newY
    winInfo.borderW := newB

    if !winInfo.IsMinimized
        WinMove(newX, newY, winInfo.w + newB * 2, winInfo.h + newB * 2, "ahk_id " hwnd)
    WinRedraw("ahk_id " hwnd)
}

UpdateAllClipWinBorders() {
    global ClipWins
    for hwnd, winInfo in ClipWins {
        try UpdateClipWinBorder(hwnd, winInfo)
    }
}

MinimizeClipWin(hwnd, winInfo) {
    global MINI_SIZE, MINI_OPACITY
    if winInfo.IsMinimized
        return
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
    WinMove(winInfo.orgX, winInfo.orgY, winInfo.w + b * 2, winInfo.h + b * 2, "ahk_id " hwnd)
    WinSetTransparent("Off", "ahk_id " hwnd)
    winInfo.NumText.Visible := false
    winInfo.NumBg.Visible := false
    winInfo.IsMinimized := false
}

CloseClipWin(guiObj) {
    prevCritical := Critical("On")
    winInfo := 0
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

    if IsObject(winInfo) {
        try {
            for _, bmp in winInfo.UndoStack
                try Gdip_DisposeImage(bmp)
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

WM_LBUTTONDOWN(wParam, lParam, msg, hwnd) {
    global ANNOTATION_MODE, ANNOTATION_TARGET_HWND
    if !ClipWins.Has(hwnd)
        return

    static LastClickTime := 0
    static LastClickHwnd := 0

    winInfo := ClipWins[hwnd]

    if (ANNOTATION_MODE != "" && hwnd == ANNOTATION_TARGET_HWND) {
        mode := ANNOTATION_MODE
        ANNOTATION_MODE := ""
        ANNOTATION_TARGET_HWND := 0
        SetTimer(ClearAnnotationMode, 0)
        ToolTip()
        SCW_ApplyAnnotation(hwnd, mode)
        return
    }

    ; --- Drawing modes (Shift: box outline, Ctrl: yellow, Alt: green, Shift+Ctrl: text, Shift+Alt: arrow, Ctrl+Alt: number pin) ---
    lShift := GetKeyState("LShift", "P")
    rShift := GetKeyState("RShift", "P")
    lCtrl := GetKeyState("LCtrl", "P")
    rCtrl := GetKeyState("RCtrl", "P")
    lAlt := GetKeyState("LAlt", "P")
    rAlt := GetKeyState("RAlt", "P")
    if (lShift || rShift || lCtrl || rCtrl || lAlt || rAlt) {
        layoutHasAltGr := (rAlt && lCtrl && !lAlt && !rCtrl) ? GetActiveKeyboardLayoutHasAltGr() : false
        modMode := ResolveClipModifierAnnotationMode(lShift, rShift, lCtrl, rCtrl, lAlt, rAlt, layoutHasAltGr)
        if (modMode != "")
            SCW_ApplyAnnotation(hwnd, modMode)
        return
    }
    isDoubleClick := (msg == 0x0203) || (hwnd == LastClickHwnd && A_TickCount - LastClickTime < DllCall(
        "GetDoubleClickTime"))

    ; Detect double-click.
    if isDoubleClick {
        LastClickTime := 0 ; Reset

        if winInfo.IsMinimized
            RestoreClipWin(hwnd, winInfo)
        else
            MinimizeClipWin(hwnd, winInfo)
        return
    }

    LastClickTime := A_TickCount
    LastClickHwnd := hwnd

    ; Move window when clicking anywhere
    PostMessage 0xA1, 2, , , "ahk_id " hwnd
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
        winInfo.picCtrl.Value := "HBITMAP:*" hBitmap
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
        }
    } finally {
        DllCall("DeleteObject", "ptr", hBitmap)
        Critical(prevCritical)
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

SCW_ApplyAnnotation(hwnd, mode) {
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

        ; Prompt for text annotation
        ib := InputBox("Enter the text to display on the image:`n(The text will be placed at the clicked location)", "Add Text Annotation", "X" pos.x " Y" pos.y " w320 h130")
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
    if (isRectMode && (rect.w <= 0 || rect.h <= 0))
        return
    if (mode == "Arrow") {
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
        if (Sqrt((ax2 - ax1) ** 2 + (ay2 - ay1) ** 2) < 4)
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

StartAnnotationMode(mode) {
    global ANNOTATION_MODE, ANNOTATION_TARGET_HWND, RightClickedHwnd
    if !ClipWins.Has(RightClickedHwnd)
        return

    ANNOTATION_MODE := mode
    ANNOTATION_TARGET_HWND := RightClickedHwnd
    WinActivate("ahk_id " ANNOTATION_TARGET_HWND)
    if (mode == "Text" || mode == "Number")
        ToolTip("✍️ 주석을 추가할 위치를 마우스로 클릭하세요.`r`n✍️ Click on the clip to place it.")
    else
        ToolTip("📝 마우스로 영역을 드래그하세요.`r`n📝 Drag an area on the clip.")
    SetTimer(ClearAnnotationMode, 0)
    SetTimer(ClearAnnotationMode, -10000)
}

ClearAnnotationMode() {
    global ANNOTATION_MODE, ANNOTATION_TARGET_HWND
    ANNOTATION_MODE := ""
    ANNOTATION_TARGET_HWND := 0
    ToolTip()
}

SCW_Win2Clipboard() {
    hwnd := WinExist("A")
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

SCW_Win2File() {
    hwnd := WinExist("A")
    if !ClipWins.Has(hwnd)
        return

    SaveBitmapToDesktop(ClipWins[hwnd].pBitmap)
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

SetBitmapToClipboardLossless(pBitmap, &outSeq := 0) {
    outSeq := 0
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
        if !DllCall("EmptyClipboard", "Int")
            throw Error("Could not empty clipboard")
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

CopyBitmapToClipboard(pBitmap, settingsSaved := true) {
    global CLIP_WIDTH, SAVE_IMAGE_FORMAT, JPG_QUALITY
    pOutput := 0
    try {
        if !pBitmap
            throw Error("Invalid bitmap")

        pOutput := CreateOutputBitmap(pBitmap, CLIP_WIDTH, false)
        if !pOutput
            throw Error("Could not prepare image")

        SetBitmapToClipboardLossless(pOutput)
        finalW := Gdip_GetImageWidth(pOutput)
        finalH := Gdip_GetImageHeight(pOutput)
        estimatedBytes := GetEstimatedImageSize(pOutput, SAVE_IMAGE_FORMAT, JPG_QUALITY)
        sizeText := estimatedBytes >= 0 ? Format("{:.2f} MB", estimatedBytes / 1048576) : UIText("size_unknown")
        formatText := StrUpper(SAVE_IMAGE_FORMAT)
        qualityText := SAVE_IMAGE_FORMAT == "jpg" ? JPG_QUALITY "%" : UIText("lossless")
        saveWarning := settingsSaved ? "" : UIText("copy_savewarn")
        ToolTip(UIText("copy_ok", Map("w", finalW, "h", finalH, "format", formatText, "size", sizeText,
            "quality", qualityText)) saveWarning)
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
    global CLIP_WIDTH, SAVE_IMAGE_FORMAT, JPG_QUALITY
    pOutput := 0
    try {
        if !pBitmap
            throw Error("Invalid bitmap")
        pOutput := CreateOutputBitmap(pBitmap, CLIP_WIDTH, false)
        if !pOutput
            throw Error("Could not prepare image")
        TodayDate := FormatTime(, "yyyy-MM-dd_HHmmss")
        FileOut := GetUniqueFilePath(GetSaveFolder(), TodayDate, SAVE_IMAGE_FORMAT)
        if !SafeSaveBitmapToFile(pOutput, FileOut, JPG_QUALITY)
            throw Error("Could not save image file")
        finalW := Gdip_GetImageWidth(pOutput)
        finalH := Gdip_GetImageHeight(pOutput)
        fileBytes := FileGetSize(FileOut)
        ToolTip(UIText("save_ok", Map("format", StrUpper(SAVE_IMAGE_FORMAT), "w", finalW, "h", finalH,
            "size", Format("{:.2f} MB", fileBytes / 1048576), "path", FileOut)))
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

ExtractTextFromRightClickedClip(*) {
    global RightClickedHwnd, ClipWins, OCR_ENGINE, OCR_LANGUAGES, OCR_EXTRACT_SEQ
    if !ClipWins.Has(RightClickedHwnd)
        return
    requestId := ++OCR_EXTRACT_SEQ
    srcBitmap := ClipWins[RightClickedHwnd].pBitmap
    if !srcBitmap {
        if (requestId == OCR_EXTRACT_SEQ) {
            ToolTip(GetOcrUserFailureMessage("Captured image bitmap is unavailable."))
            SetTimer(() => ToolTip(), -4500)
        }
        return
    }
    srcW := Gdip_GetImageWidth(srcBitmap)
    srcH := Gdip_GetImageHeight(srcBitmap)
    popupBitmap := (srcW >= 1 && srcH >= 1) ? Gdip_CloneBitmapArea(srcBitmap, 0, 0, srcW, srcH) : 0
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

TrimUnicodeWhitespace(text) {
    return RegExReplace(String(text), "(*UCP)^\s+|\s+$", "")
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
        closeBtn := resultGui.Add("Button", "x135 y388 w90 h30", "Close")

        sourceText := text
        activeSourceText := sourceText
        activeIsSelection := false
        currentText := { Value: sourceText }
        lastOcrLangIndex := initialOcrLangIndex
        lastLangIndex := 1 ; 1 = ORIGINAL
        translationCache := Map()

        IsPopupAlive() {
            return isAlive && popupHwnd && WinExist("ahk_id " popupHwnd)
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
                    targetSource := TrimUnicodeWhitespace(sourceText)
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
            closeBtn.Move(m + 120, btnY, 90, btnH)
        }

        copyBtn.OnEvent("Click", CopyResult)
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
            if (winInfo.HasProp("UndoSeqStack") && winInfo.UndoSeqStack.Length > 0)
                winInfo.AnnotSeq := winInfo.UndoSeqStack.Pop()
            oldBitmap := winInfo.pBitmap
            winInfo.pBitmap := popped
            try Gdip_DisposeImage(oldBitmap)
        } else {
            ToolTip("⚠️ 되돌릴 작업이 없습니다.`r`n⚠️ Nothing to undo.")
            SetTimer(() => ToolTip(), -2000)
        }
    } finally {
        Critical(prevCritical)
    }
}

SCW_CloseWin() {
    hwnd := WinExist("A")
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

; ── Shared resize and optional-outline pipeline for clipboard/save output ──
CreateOutputBitmap(pBitmap, targetWidth, addOutline) {
    if !pBitmap
        return 0
    w := Gdip_GetImageWidth(pBitmap)
    h := Gdip_GetImageHeight(pBitmap)
    if (w <= 0 || h <= 0)
        return 0

    targetWidth := NormalizeClipWidth(targetWidth)
    outputW := targetWidth == 0 ? w : targetWidth
    outputH := Max(1, Round(h * outputW / w))
    if (outputW == w && outputH == h && !addOutline)
        return Gdip_CloneBitmapArea(pBitmap, 0, 0, w, h)

    pNew := Gdip_CreateBitmap(outputW, outputH)
    if !pNew
        return 0
    pGraphics := Gdip_GraphicsFromImage(pNew)
    if !pGraphics {
        Gdip_DisposeImage(pNew)
        return 0
    }

    Gdip_SetInterpolationMode(pGraphics, 7) ; 7 = HighQualityBicubic
    DllCall("gdiplus\GdipSetPixelOffsetMode", "UPtr", pGraphics, "Int", 4) ; Half
    Gdip_SetCompositingMode(pGraphics, 1) ; 1 = SourceCopy
    if DrawResizedImageWithEdgeWrap(pGraphics, pBitmap, outputW, outputH, w, h) != 0 {
        Gdip_DeleteGraphics(pGraphics)
        Gdip_DisposeImage(pNew)
        return 0
    }
    DllCall("gdiplus\GdipSetPixelOffsetMode", "UPtr", pGraphics, "Int", 0)

    if addOutline {
        pPen := Gdip_CreatePen("0xFF000000", 1)
        if !pPen {
            Gdip_DeleteGraphics(pGraphics)
            Gdip_DisposeImage(pNew)
            return 0
        }
        Gdip_DrawRectangle(pGraphics, pPen, 0, 0, outputW - 1, outputH - 1)
        Gdip_DeletePen(pPen)
    }
    Gdip_DeleteGraphics(pGraphics)
    return pNew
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

SetCopyOutline(enabled) {
    global COPY_OUTLINE_ENABLED, REG_PATH
    value := enabled ? true : false
    if !SafeRegWriteString(value ? 1 : 0, REG_PATH, "CopyOutline")
        return false
    COPY_OUTLINE_ENABLED := value
    return true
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
    preset := presets[presetIndex]
    formatSaved := SetSaveImageFormat(preset.format)
    qualitySaved := SetJpegQuality(preset.quality)
    UpdateImageSavePresetMenu()

    if showFeedback {
        saveWarning := (formatSaved && qualitySaved) ? "" : "`r`n⚠️ Could not save this preset."
        ToolTip("✅ Image preset: " preset.label saveWarning)
        SetTimer(() => ToolTip(), -3000)
    }
    return formatSaved && qualitySaved
}

UpdateImageSavePresetMenu() {
    global ImagePresetMenu, SAVE_IMAGE_FORMAT, JPG_QUALITY
    if !IsObject(ImagePresetMenu)
        return
    presets := GetImageSavePresetOptions()
    for _, preset in presets
        try ImagePresetMenu.Uncheck(preset.label)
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

AttachGithubUpdateControls(statusCtrl, detailCtrl, updateBtn, dashboardHwnd) {
    global UPDATE_CHECK_STATE
    UPDATE_CHECK_STATE.statusCtrl := statusCtrl
    UPDATE_CHECK_STATE.detailCtrl := detailCtrl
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
            UPDATE_CHECK_STATE.detailCtrl.Value := "No verified EXE asset was found. Open the release page."
        } else if (UPDATE_CHECK_STATE.status == "downloading") {
            UPDATE_CHECK_STATE.statusCtrl.Value := "Downloading v" UPDATE_CHECK_STATE.latestVersion "..."
            UPDATE_CHECK_STATE.detailCtrl.Value := "The app will restart after verification."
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
    }
}

DownloadAndInstallGithubUpdate(*) {
    global UPDATE_CHECK_STATE, APP_NAME, APP_TEMP_DIR
    if (UPDATE_CHECK_STATE.status == "manual_update") {
        if IsTrustedGithubReleaseUrl(UPDATE_CHECK_STATE.releaseUrl)
            try Run(UPDATE_CHECK_STATE.releaseUrl)
        return
    }
    if (UPDATE_CHECK_STATE.status != "update")
        return

    if !A_IsCompiled {
        MsgBox("Automatic replacement is available in the compiled app.`r`nThe GitHub release page will open instead.",
            APP_NAME, "Iconi")
        if IsTrustedGithubReleaseUrl(UPDATE_CHECK_STATE.releaseUrl)
            try Run(UPDATE_CHECK_STATE.releaseUrl)
        return
    }

    answer := MsgBox("The update will close all floating capture windows.`r`nSave or copy anything you still need before continuing.`r`n`r`nDownload, verify, and install v"
        UPDATE_CHECK_STATE.latestVersion " now?", APP_NAME " Update", "YesNo Icon! Default2")
    if (answer != "Yes")
        return

    UPDATE_CHECK_STATE.status := "downloading"
    UPDATE_CHECK_STATE.lastError := ""
    RenderGithubUpdateState()
    Sleep(50)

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
            Run(stagedPath)
            ExitApp
        }
        if !LaunchUpdateHelper(stagedPath, A_ScriptFullPath, UPDATE_CHECK_STATE.sha256)
            throw Error("Could not start the update helper.")
        ExitApp
    } catch as e {
        try {
            if FileExist(stagedPath)
                FileDelete(stagedPath)
        }
        UPDATE_CHECK_STATE.status := "error"
        UPDATE_CHECK_STATE.lastError := "Update failed: " ShortErrorMessage(e.Message, 90)
        RenderGithubUpdateState()
        MsgBox(UPDATE_CHECK_STATE.lastError "`r`n`r`nYou can still download the release manually from GitHub.",
            APP_NAME " Update", "Iconx")
    }
}

ParseGithubLatestRelease(jsonText) {
    global GITHUB_RELEASES_URL
    tagName := ""
    releaseName := ""
    releaseUrl := GITHUB_RELEASES_URL
    tagPattern := '"tag_name"\s*:\s*"([^"]+)"'
    namePattern := '"name"\s*:\s*"([^"]+)"'
    urlPattern := '"html_url"\s*:\s*"([^"]+)"'

    if RegExMatch(jsonText, tagPattern, &tagMatch)
        tagName := DecodeGithubJsonString(tagMatch[1])
    if RegExMatch(jsonText, namePattern, &nameMatch)
        releaseName := DecodeGithubJsonString(nameMatch[1])
    if RegExMatch(jsonText, urlPattern, &urlMatch) {
        candidateUrl := DecodeGithubJsonString(urlMatch[1])
        if IsTrustedGithubReleaseUrl(candidateUrl)
            releaseUrl := candidateUrl
    }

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
            assetName: asset.name, assetSize: asset.size, sha256: asset.sha256 }
    }
    return { version: version, releaseUrl: releaseUrl, downloadUrl: "", assetName: "", assetSize: 0, sha256: "" }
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

    file := 0
    try {
        file := FileOpen(filePath, "r")
        header := Buffer(2, 0)
        if (!IsObject(file) || file.RawRead(header, 2) != 2 || NumGet(header, 0, "UShort") != 0x5A4D)
            return "The downloaded file is not a valid Windows executable."
    } catch {
        return "The downloaded executable could not be inspected."
    } finally {
        if IsObject(file)
            try file.Close()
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
    file := 0
    if !DllCall("advapi32\CryptAcquireContextW", "Ptr*", &hProvider, "Ptr", 0, "Ptr", 0, "UInt", 24,
        "UInt", 0xF0000000)
        return ""

    try {
        if !DllCall("advapi32\CryptCreateHash", "Ptr", hProvider, "UInt", 0x800C, "Ptr", 0, "UInt", 0, "Ptr*", &hHash)
            return ""
        file := FileOpen(filePath, "r")
        if !IsObject(file)
            return ""
        chunk := Buffer(1024 * 1024, 0)
        Loop {
            bytesRead := file.RawRead(chunk, chunk.Size)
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
        if IsObject(file)
            try file.Close()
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

SaveDashboardSettings(StartupChk, WidthCombo, PresetCombo, BorderColorCombo, BorderWidthCombo, initialBorderColor,
    initialBorderWidth, AutoClipboardChk, initialAutoClipboard, FontSizeEdit, HotkeyCombo, LangCombo, LV_ImageLangs,
    SaveFolderEdit, saveFolderChosen, OcrEngineCombo, initialOcrEngine, OcrLanguagesEdit, initialOcrLanguages,
    annotationCfg := "") {
    global IMAGE_TRANSLATE_LANGS, REG_PATH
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
    global APP_NAME, APP_VERSION, DashboardHwnd, CLIP_WIDTH, WINDOW_BORDER_WIDTH, WINDOW_BORDER_COLOR, AUTO_CLIPBOARD, SAVE_IMAGE_FORMAT, JPG_QUALITY, TEXT_TRANSLATE_LANG, TEXT_TRANSLATE_HOTKEY, TEXT_TRANSLATE_FONT_SIZE, IMAGE_TRANSLATE_LANGS, OCR_ENGINE, OCR_LANGUAGES, bmcBtnPath, ENABLE_BMC_AUTO_DOWNLOAD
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
    DashGui := Gui("-Caption +AlwaysOnTop +ToolWindow +Border -DPIScale", APP_NAME " Settings")
    DashGui.BackColor := "1E1E24"
    DashGui.SetFont("s9", "Segoe UI")

    ; --- Title bar ---
    DashGui.Add("Text", "x0 y0 w780 h45 Background141416", "")
    TitleTxt := DashGui.Add("Text", "x15 y12 w350 h25 +BackgroundTrans cWhite", "⚙️ " APP_NAME " Settings")
    TitleTxt.SetFont("s11 Bold", "Segoe UI")
    CloseBtn := DashGui.Add("Text", "x745 y10 w25 h25 Center +0x200 +BackgroundTrans cGray", "×")
    CloseBtn.SetFont("s16 Bold")

    DestroyDash(*) {
        global DashboardHwnd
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

    GenPanel.Push(DashGui.Add("Text", "x180 y166 w190 h22 +BackgroundTrans cCCCCCC", "Clip Border (Color / Size)"))
    initialBorderColor := WINDOW_BORDER_COLOR
    BorderColorCombo := DashGui.Add("DropDownList", "x380 y162 w230 Choose" GetClipBorderColorIndex(WINDOW_BORDER_COLOR),
        GetClipBorderColorLabels())
    GenPanel.Push(BorderColorCombo)
    initialBorderWidth := WINDOW_BORDER_WIDTH
    BorderWidthCombo := DashGui.Add("DropDownList", "x620 y162 w140 Choose" GetClipBorderWidthIndex(WINDOW_BORDER_WIDTH),
        GetClipBorderWidthLabels())
    GenPanel.Push(BorderWidthCombo)

    initialAutoClipboard := AUTO_CLIPBOARD
    AutoClipboardChk := DashGui.Add("CheckBox", "x180 y198 w380 h26 Background1E1E24 cCCCCCC" (AUTO_CLIPBOARD ? " Checked" : ""),
        " Auto-copy new captures to clipboard")
    GenPanel.Push(AutoClipboardChk)

    ; Save location (Ctrl+S destination)
    GenPanel.Push(DashGui.Add("Text", "x180 y236 w580 h1 Background3F3F46", ""))
    lblSave := DashGui.Add("Text", "x180 y250 w580 h22 +BackgroundTrans cFFFFFF", "Save to File (Ctrl+S)")
    lblSave.SetFont("s10 Bold")
    GenPanel.Push(lblSave)
    GenPanel.Push(DashGui.Add("Text", "x180 y282 w110 h22 +BackgroundTrans cCCCCCC", "Save Folder"))
    initialSaveFolder := GetSaveFolder()
    saveFolderChosen := false
    SaveFolderEdit := DashGui.Add("Edit", "x295 y278 w305 h24 ReadOnly", initialSaveFolder)
    GenPanel.Push(SaveFolderEdit)
    BrowseSaveBtn := DashGui.Add("Button", "x610 y277 w150 h26", "📁 Browse…")
    GenPanel.Push(BrowseSaveBtn)

    BrowseSaveFolder(*) {
        selected := DirSelect("*" GetSaveFolder(), 3, "Choose a folder to save captured images")
        if (selected != "") {
            SaveFolderEdit.Value := selected
            saveFolderChosen := true
        }
    }
    BrowseSaveBtn.OnEvent("Click", BrowseSaveFolder)

    GenPanel.Push(DashGui.Add("Text", "x180 y320 w580 h1 Background3F3F46", ""))

    lbl2 := DashGui.Add("Text", "x180 y334 w580 h22 +BackgroundTrans cFFFFFF", "System Settings")
    lbl2.SetFont("s10 Bold")
    GenPanel.Push(lbl2)
    GenPanel.Push(DashGui.Add("Text", "x180 y364 w580 h58 Background2A2D3C", ""))
    isStartup := IsStartupEnabled()
    StartupChk := DashGui.Add("CheckBox", "x195 y372 w550 h24 Background2A2D3C cWhite" (isStartup ? " Checked" : ""), "  Run app when Windows starts")
    StartupChk.SetFont("s10 Bold", "Segoe UI")
    GenPanel.Push(StartupChk)
    GenPanel.Push(DashGui.Add("Text", "x198 y398 w540 h18 Background2A2D3C cA0A0A0", "Creates a Startup folder shortcut after Save and Close."))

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

    AbtPanel.Push(DashGui.Add("Text", "x180 y120 w580 h78 Background27272A", ""))
    UpdateStatusText := DashGui.Add("Text", "x195 y133 w300 h22 +BackgroundTrans cFFFFFF", "Update status: Not checked")
    UpdateStatusText.SetFont("s10 Bold", "Segoe UI")
    UpdateDetailText := DashGui.Add("Text", "x195 y160 w300 h20 +BackgroundTrans cA0A0A0", "Current version: v" APP_VERSION)
    CheckUpdateBtn := DashGui.Add("Button", "x505 y137 w105 h32", "Check Again")
    ViewUpdateBtn := DashGui.Add("Button", "x610 y137 w135 h32 Disabled", "Download && Update")
    AbtPanel.Push(UpdateStatusText)
    AbtPanel.Push(UpdateDetailText)
    AbtPanel.Push(CheckUpdateBtn)
    AbtPanel.Push(ViewUpdateBtn)

    AbtPanel.Push(DashGui.Add("Text", "x180 y210 w580 h1 Background3F3F46", ""))

    AbtPanel.Push(DashGui.Add("Text", "x180 y222 w580 h82 Background27272A", ""))

    lbl6 := DashGui.Add("Text", "x195 y230 w550 h20 +BackgroundTrans cWhite", "👤 Developer Info")
    lbl6.SetFont("s10 Bold")
    AbtPanel.Push(lbl6)
    AbtPanel.Push(DashGui.Add("Text", "x195 y255 w430 h20 +BackgroundTrans cCCCCCC", "Kwang Beom Park (Bob)"))
    AbtPanel.Push(DashGui.Add("Text", "x195 y278 w430 h20 +BackgroundTrans cA0A0A0", "A finance professional passionate about office automation and daily productivity."))

    githubLoaded := false
    if FileExist(githubIconPath) {
        try {
            GithubPic := DashGui.Add("Picture", "x680 y238 w48 h48 +BackgroundTrans", githubIconPath)
            GithubPic.OnEvent("Click", (*) => Run("https://github.com/KwangBeomPark"))
            AbtPanel.Push(GithubPic)
            githubLoaded := true
        }
    }

    if !githubLoaded {
        GithubLink := DashGui.Add("Link", "x665 y255 w80 h30 Center Background27272A", '<a href="https://github.com/KwangBeomPark" id="github">GitHub</a>')
        AbtPanel.Push(GithubLink)
    }

    AbtPanel.Push(DashGui.Add("Text", "x180 y316 w580 h104 Background2D2D35", ""))
    AbtPanel.Push(DashGui.Add("Text", "x195 y326 w550 h20 +BackgroundTrans cFFDD00", "☕ Support This Project"))
    AbtPanel.Push(DashGui.Add("Text", "x195 y350 w550 h28 +BackgroundTrans cE0E0E0", "If this tool helps reduce repetitive work, your support will encourage me to continue building more tools."))

    if (ENABLE_BMC_AUTO_DOWNLOAD && FileExist(bmcBtnPath)) {
        BmcPic := DashGui.Add("Picture", "x382 y378 w176 h36 +BackgroundTrans", bmcBtnPath)
        BmcPic.OnEvent("Click", (*) => Run("https://www.buymeacoffee.com/KBPark_Bob"))
        AbtPanel.Push(BmcPic)
    } else {
        BmcLink := DashGui.Add("Link", "x195 y382 w550 h28 Center Background2D2D35 cYellow", '<a href="https://www.buymeacoffee.com/KBPark_Bob">☕ Click here to Support</a>')
        AbtPanel.Push(BmcLink)
    }

    AttachGithubUpdateControls(UpdateStatusText, UpdateDetailText, ViewUpdateBtn, DashGui.Hwnd)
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
            initialBorderColor, initialBorderWidth, AutoClipboardChk, initialAutoClipboard, FontSizeEdit,
            HotkeyCombo, LangCombo, LV_ImageLangs, SaveFolderEdit, saveFolderChosen, OcrEngineCombo,
            initialOcrEngine, OcrLanguagesEdit, initialOcrLanguages, editCfgToSave)
        if (problems.Length == 0) {
            ShowTimedTooltip("✅ All settings saved.", 1500)
            DestroyDash()
        } else {
            ; Sync initial baselines with any settings that succeeded before keeping the dialog open for retry.
            initialAutoClipboard := AUTO_CLIPBOARD
            initialBorderColor := WINDOW_BORDER_COLOR
            initialBorderWidth := WINDOW_BORDER_WIDTH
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

; ── Manual dialog ──
global ManualHwnd := 0

ShowManualDialog() {
    global ManualHwnd, MANUAL_LANG, REG_PATH

    if (ManualHwnd && WinExist("ahk_id " ManualHwnd)) {
        WinGetPos(, , &manualW, &manualH, "ahk_id " ManualHwnd)
        manualPos := GetCenteredPositionOnMouseMonitor(manualW, manualH)
        WinMove(manualPos.x, manualPos.y, , , "ahk_id " ManualHwnd)
        WinActivate("ahk_id " ManualHwnd)
        return
    }

    ManGui := Gui("+AlwaysOnTop +ToolWindow +Border +Resize -DPIScale +MinSize480x800", "📖 App Manual")
    ManGui.BackColor := "FFFFFF"
    ManGui.SetFont("s9", "Segoe UI")

    ; ── Language dropdown ──
    ManGui.Add("Text", "x14 y12 w70 h22 cBlack", "Language:")
    ManGui.SetFont("s9", "Segoe UI")
    langList := ["KR 한국어", "US English", "PL Polski", "DE Deutsch", "FR Français", "ES Español"]

    defaultIndex := 2 ; Default to English (Choose2)
    if (MANUAL_LANG == "ko")
        defaultIndex := 1
    else if (MANUAL_LANG == "pl")
        defaultIndex := 3
    else if (MANUAL_LANG == "de")
        defaultIndex := 4
    else if (MANUAL_LANG == "fr")
        defaultIndex := 5
    else if (MANUAL_LANG == "es")
        defaultIndex := 6

    LangDDL := ManGui.Add("DropDownList", "x90 y9 w140 Choose" defaultIndex, langList)

    ; ── Manual text area ──
    ManEdit := ManGui.Add("Edit", "x14 y42 w552 h800 ReadOnly +Multi +VScroll", GetManualText(MANUAL_LANG))

    ; ── Bottom Close button ──
    CloseMBtn := ManGui.Add("Button", "x240 y852 w100 h32", "Close")
    CloseMBtn.SetFont("s9", "Segoe UI")

    ; Language-change event
    OnManualLangChange(*) {
        global MANUAL_LANG
        selected := LangDDL.Text
        if InStr(selected, "한국어")
            lang := "ko"
        else if InStr(selected, "Polski")
            lang := "pl"
        else if InStr(selected, "Deutsch")
            lang := "de"
        else if InStr(selected, "Français")
            lang := "fr"
        else if InStr(selected, "Español")
            lang := "es"
        else
            lang := "en"

        if !SafeRegWriteString(lang, REG_PATH, "ManualLang") {
            for index, code in ["ko", "en", "pl", "de", "fr", "es"] {
                if code == MANUAL_LANG {
                    LangDDL.Choose(index)
                    break
                }
            }
            MsgBox("The language preference could not be saved. Your previous language was kept.", APP_NAME, 262160)
            return
        }
        MANUAL_LANG := lang
        ManEdit.Value := GetManualText(lang)
    }
    LangDDL.OnEvent("Change", OnManualLangChange)

    DestroyManual(*) {
        global ManualHwnd := 0
        ManGui.Destroy()
    }

    CloseMBtn.OnEvent("Click", DestroyManual)
    ManGui.OnEvent("Close", DestroyManual)
    ManGui.OnEvent("Escape", DestroyManual)

    ; Resize handler
    OnManualResize(thisGui, MinMax, Width, Height) {
        if (MinMax == -1)
            return
        m := 14
        LangDDL.Move(90, 9, 140)
        ManEdit.Move(m, 42, Width - m * 2, Height - 42 - 50)
        CloseMBtn.Move((Width - 100) // 2, Height - 42, 100, 32)
    }
    ManGui.OnEvent("Size", OnManualResize)

    manualPos := GetCenteredPositionOnMouseMonitor(580, 894)
    ManGui.Show("x" manualPos.x " y" manualPos.y " w580 h894")
    ManualHwnd := ManGui.Hwnd
}

GetManualText(lang) {
    if (lang == "ko") {
        return "
        (
            📖 ScreenClip Tool 사용 설명서
            ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
            
            🚀 빠른 시작
            ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
            
            1. 📸 화면 캡처  (Win + 마우스 드래그)
               - Win 키를 누른 채 마우스 왼쪽 버튼으로 영역을 드래그합니다.
               - 선택한 영역이 항상-위 플로팅 창으로 표시되며, 자동 복사 설정에 따라 클립보드에 복사됩니다.
            
            2. 🌐 선택 텍스트 번역  (Win + CapsLock)
               - 번역할 텍스트를 선택한 후 Win + CapsLock을 누릅니다.
               - 번역 결과 창에서 언어 콤보박스로 EN, KO, PL 등 원하는 언어로 전환 가능합니다.
               - Settings에서 단축키와 기본 번역 언어를 변경할 수 있습니다.
               - 최초 사용 시 외부 서비스(Google 번역) 전송에 대한 동의 안내가 1회 표시됩니다.
            
            3. 📧 Outlook 웹메일 용량 추정  (Ctrl + Win + 0)
               - 작성 중인 메일 본문 안을 클릭한 상태에서 실행합니다.
               - 첨부파일을 제외한 본문+제목/헤더의 보수적 예상 크기를 MB로 표시합니다.
            
            
            📸 캡처 창 기능
            ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
            
            • 더블클릭: 축소/복원 (미니 사이즈 ↔ 원래 크기)
            • 드래그: 창 이동
            • 우클릭: 컨텍스트 메뉴
              🔤 Extract Text (Local OCR): 이미지를 외부로 보내지 않고 텍스트 추출
            
              ▢ Shift + 드래그: 테두리 박스 그리기 (색·굵기는 설정 → Edit Tools에서 변경 가능)
              🟨 Ctrl + 드래그: 노란 형광펜 하이라이트
              🟩 Alt + 드래그: 초록 형광펜 하이라이트
              ➡️ Shift + Alt + 드래그: 드래그 방향으로 화살표 그리기 (우클릭 메뉴 → Arrow)
              🔢 Ctrl + Alt + 클릭: 클릭 위치에 번호 핀 표시 (1, 2, 3… 자동 증가, 우클릭 메뉴 → Number Pin)
              🌫️ 우클릭 메뉴 → Mosaic: 드래그 영역을 모자이크 처리 (민감정보 가리기)
              ✍️ Shift + Ctrl + 클릭: 텍스트 주석 추가 (색·크기·굵기는 설정 → Edit Tools)
              ↩️ Ctrl + Z: 그리기 실행 취소

              📋 Ctrl + C: 클립보드에 이미지 복사
              📐 Ctrl + 0: Original Size로 설정 후 원본 크기 복사
              📐 Ctrl + 1~7: 가로 400~1600px로 설정 후 즉시 복사
              💾 Ctrl + S: 현재 출력 설정으로 저장 폴더에 JPG/PNG 저장 (기본: 바탕화면)
              Esc: 현재 캡처 창 닫기
              Ctrl + Esc: 모든 캡처 창 닫기
            
            
            🪟 창 관리
            ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
            
            • Ctrl + ←: 모든 캡처 창 모니터별 정렬
            • Ctrl + ↑: 모든 캡처 창 축소
            • Ctrl + ↓: 모든 캡처 창 복원
            
            
            ⚙️ 설정 (Settings)
            ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
            
            • 클립보드 이미지 크기: Original Size 또는 400~1600px
            • 파일 저장 프리셋: PNG(Doc/Pic 100%), JPG 90%(Doc 83%·Pic 70%), JPG 80%(65%·50%), JPG 70%(50%·35%)
            • 플로팅 캡처 창 테두리: General 탭에서 색상(6종) 및 두께(1~5px) 선택
            • 저장 폴더(Ctrl+S): General 탭에서 이미지 저장 위치 선택 (기본: 바탕화면)
            • About 탭: GitHub 최신 버전 확인, 검증된 EXE 다운로드 및 자동 재시작
            • 번역 단축키: Win+CapsLock 등 5가지 옵션
            • 번역 결과 언어: 한국어, 영어, 폴란드어 등 유럽 언어 49개 지원
            • 로컬 OCR: Auto/Windows/Tesseract 엔진 및 BCP 47 언어 순서 설정
        )"
    }

    if (lang == "pl") {
        return "
        (
            📖 ScreenClip Tool — Instrukcja obsługi
            ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
            
            🚀 Szybki start
            ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
            
            1. 📸 Przechwytywanie ekranu  (Win + przeciągnij myszą)
               - Przytrzymaj klawisz Win i przeciągnij lewym przyciskiem myszy.
               - Zaznaczony obszar pojawi się jako okno pływające; kopiowanie zależy od ustawienia automatycznego kopiowania.
            
            2. 🌐 Tłumaczenie zaznaczonego tekstu  (Win + CapsLock)
               - Zaznacz tekst, a następnie naciśnij Win + CapsLock.
               - W oknie tłumaczenia możesz zmienić język docelowy (EN, KO, PL itp.).
               - Skrót klawiszowy i domyślny język można zmienić w Ustawieniach.
            
            3. 📧 Szacowanie rozmiaru poczty Outlook  (Ctrl + Win + 0)
               - Kliknij treść tworzonej wiadomości przed użyciem skrótu.
               - Pokazuje ostrożny szacunek MB bez załączników.
            
            
            📸 Funkcje okna przechwytywania
            ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
            
            • Podwójne kliknięcie: minimalizuj/przywróć
            • Przeciąganie: przesuń okno
            • Prawy przycisk myszy: menu kontekstowe
              🔤 Extract Text (Local OCR): rozpoznaj tekst lokalnie bez wysyłania obrazu
            
              ▢ Shift + przeciągnij: ramka (kolor i grubość w Ustawienia → Edit Tools)
              🟨 Ctrl + przeciągnij: żółte podświetlenie
              🟩 Alt + przeciągnij: zielone podświetlenie
              ➡️ Shift + Alt + przeciągnij: strzałka (lub menu → Arrow)
              🔢 Ctrl + Alt + kliknięcie: znacznik numeru 1, 2, 3… (lub menu → Number Pin)
              🌫️ Menu → Mosaic: zamazanie obszaru mozaiką
              ✍️ Shift + Ctrl + kliknięcie: adnotacja tekstowa (kolor, rozmiar i pogrubienie w Edit Tools)
              ↩️ Ctrl + Z: cofnij rysowanie
            
              📋 Ctrl + C: kopiuj do schowka
              📐 Ctrl + 0: ustaw oryginalny rozmiar i skopiuj
              📐 Ctrl + 1~7: ustaw szerokość 400~1600 px i skopiuj
              💾 Ctrl + S: zapisz JPG/PNG w ustawionym folderze
              Esc: zamknij bieżące okno
              Ctrl + Esc: zamknij wszystkie okna
            
            
            🪟 Zarządzanie oknami
            ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
            
            • Ctrl + ←: sortuj okna kaskadowo
            • Ctrl + ↑: minimalizuj wszystkie
            • Ctrl + ↓: przywróć wszystkie
            
            
            ⚙️ Ustawienia
            ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
            
            • Rozmiar obrazu: oryginalny lub szerokość 400~1600 px
            • Ustawienie zapisu: PNG 100% lub JPG 90/80/70% z szacunkami Doc/Pic
            • Obramowanie pływającego okna: wybór koloru (6 opcji) i grubości (1~5 px) na karcie General
            • Karta About: sprawdzanie, pobieranie i instalacja aktualizacji GitHub
            • Skrót do tłumaczenia: 5 opcji
            • Język tłumaczenia: 49 języków europejskich
            • Lokalny OCR: wybór silnika Auto/Windows/Tesseract i kolejności języków
        )"
    }

    if (lang == "de") {
        return "
        (
            📖 ScreenClip Tool — Benutzerhandbuch
            ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
            
            🚀 Schnellstart
            ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
            
            1. 📸 Bildschirmaufnahme  (Win + Maus ziehen)
               - Halten Sie Win gedrückt und ziehen Sie mit der linken Maustaste.
               - Der Bereich erscheint als schwebendes Fenster; das Kopieren folgt der Auto-Kopieren-Einstellung.
            
            2. 🌐 Markierten Text übersetzen  (Win + CapsLock)
               - Wählen Sie Text aus und drücken Sie Win + CapsLock.
               - Im Übersetzungsfenster können Sie die Zielsprache wechseln (EN, KO, PL usw.).
               - Tastenkürzel und Standardsprache können in den Einstellungen geändert werden.
            
            3. 📧 Outlook-Mailgröße schätzen  (Strg + Win + 0)
               - Klicken Sie vor dem Start in den Nachrichtentext.
               - Zeigt eine konservative MB-Schätzung ohne Anhänge.
            
            
            📸 Funktionen des Aufnahmefensters
            ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
            
            • Doppelklick: Minimieren/Wiederherstellen
            • Ziehen: Fenster verschieben
            • Rechtsklick: Kontextmenü
              🔤 Extract Text (Local OCR): Text lokal erkennen, ohne das Bild hochzuladen
            
              ▢ Shift + Ziehen: Rahmen zeichnen (Farbe & Breite unter Einstellungen → Edit Tools)
              🟨 Strg + Ziehen: Gelbe Hervorhebung
              🟩 Alt + Ziehen: Grüne Hervorhebung
              ➡️ Shift + Alt + Ziehen: Pfeil zeichnen (oder Rechtsklick → Arrow)
              🔢 Strg + Alt + Klick: Nummern-Pin 1, 2, 3… (oder Rechtsklick → Number Pin)
              🌫️ Rechtsklick → Mosaic: Bereich verpixeln
              ✍️ Shift + Strg + Klick: Textkommentar (Farbe, Größe & Fett unter Edit Tools)
              ↩️ Strg + Z: Zeichnung rückgängig machen
            
              📋 Strg + C: In Zwischenablage kopieren
              📐 Strg + 0: Originalgröße einstellen und kopieren
              📐 Strg + 1~7: 400~1600 px einstellen und kopieren
              💾 Strg + S: JPG/PNG im ausgewählten Ordner speichern
              Esc: Aktuelles Fenster schließen
              Strg + Esc: Alle Fenster schließen
            
            
            🪟 Fensterverwaltung
            ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
            
            • Strg + ←: Kaskadiert sortieren
            • Strg + ↑: Alle minimieren
            • Strg + ↓: Alle wiederherstellen
            
            
            ⚙️ Einstellungen
            ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
            
            • Bildgröße: Originalgröße oder 400~1600 px Breite
            • Speicherprofil: PNG 100% oder JPG 90/80/70% mit Doc/Pic-Schätzwerten
            • Rahmen des schwebenden Aufnahmefensters: Farbe (6 Optionen) und Breite (1~5 px) unter General
            • About-Tab: GitHub-Updates prüfen, herunterladen und installieren
            • Übersetzungs-Tastenkürzel: 5 Optionen
            • Übersetzungssprache: 49 europäische Sprachen
            • Lokale OCR: Auto/Windows/Tesseract und Sprachreihenfolge auswählen
        )"
    }

    if (lang == "fr") {
        return "
        (
            📖 ScreenClip Tool — Manuel d'utilisation
            ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
            
            🚀 Démarrage rapide
            ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
            
            1. 📸 Capture d'écran  (Win + glisser la souris)
               - Maintenez Win et glissez avec le bouton gauche de la souris.
               - La zone s'affiche en fenêtre flottante ; la copie suit le réglage de copie automatique.
            
            2. 🌐 Traduire le texte sélectionné  (Win + CapsLock)
               - Sélectionnez du texte, puis appuyez sur Win + CapsLock.
               - Dans la fenêtre de traduction, changez la langue cible (EN, KO, PL, etc.).
               - Le raccourci et la langue par défaut sont modifiables dans les Paramètres.
            
            3. 📧 Estimer la taille du mail Outlook  (Ctrl + Win + 0)
               - Cliquez dans le corps du message avant d'utiliser le raccourci.
               - Affiche une estimation prudente en Mo, pièces jointes exclues.
            
            
            📸 Fonctions de la fenêtre de capture
            ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
            
            • Double-clic : minimiser/restaurer
            • Glisser : déplacer la fenêtre
            • Clic droit : menu contextuel
              🔤 Extract Text (Local OCR) : reconnaître le texte localement, sans envoyer l'image
            
              ▢ Shift + glisser : cadre (couleur et épaisseur dans Paramètres → Edit Tools)
              🟨 Ctrl + glisser : surlignage jaune
              🟩 Alt + glisser : surlignage vert
              ➡️ Shift + Alt + glisser : flèche (ou clic droit → Arrow)
              🔢 Ctrl + Alt + clic : repère numéroté 1, 2, 3… (ou clic droit → Number Pin)
              🌫️ Clic droit → Mosaic : pixelliser une zone
              ✍️ Shift + Ctrl + clic : annotation texte (couleur, taille et gras dans Edit Tools)
              ↩️ Ctrl + Z : annuler le dessin
            
              📋 Ctrl + C : copier dans le presse-papiers
              📐 Ctrl + 0 : taille originale et copie
              📐 Ctrl + 1~7 : régler 400~1600 px et copier
              💾 Ctrl + S : enregistrer en JPG/PNG dans le dossier choisi
              Esc : fermer la fenêtre actuelle
              Ctrl + Esc : fermer toutes les fenêtres
            
            
            🪟 Gestion des fenêtres
            ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
            
            • Ctrl + ← : trier en cascade
            • Ctrl + ↑ : tout minimiser
            • Ctrl + ↓ : tout restaurer
            
            
            ⚙️ Paramètres
            ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
            
            • Taille de l'image : originale ou largeur 400~1600 px
            • Profil : PNG 100 % ou JPG 90/80/70 % avec estimations Doc/Pic
            • Bordure de la fenêtre flottante : couleur (6 choix) et épaisseur (1~5 px) dans General
            • Onglet About : vérifier, télécharger et installer les mises à jour GitHub
            • Raccourci de traduction : 5 options
            • Langue de traduction : 49 langues européennes
            • OCR local : choix du moteur Auto/Windows/Tesseract et de l'ordre des langues
        )"
    }

    if (lang == "es") {
        return "
        (
            📖 ScreenClip Tool — Manual de usuario
            ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
            
            🚀 Inicio rápido
            ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
            
            1. 📸 Captura de pantalla  (Win + arrastrar ratón)
               - Mantenga Win pulsado y arrastre con el botón izquierdo del ratón.
               - El área aparece como ventana flotante; la copia depende del ajuste de copia automática.
            
            2. 🌐 Traducir texto seleccionado  (Win + CapsLock)
               - Seleccione el texto y pulse Win + CapsLock.
               - En la ventana de traducción, cambie el idioma de destino (EN, KO, PL, etc.).
               - El atajo y el idioma predeterminado se pueden cambiar en Configuración.
            
            3. 📧 Estimar el tamaño del correo de Outlook  (Ctrl + Win + 0)
               - Haga clic en el cuerpo del mensaje antes de usar el atajo.
               - Muestra una estimación prudente en MB sin archivos adjuntos.
            
            
            📸 Funciones de la ventana de captura
            ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
            
            • Doble clic: minimizar/restaurar
            • Arrastrar: mover la ventana
            • Clic derecho: menú contextual
              🔤 Extract Text (Local OCR): reconocer texto localmente sin enviar la imagen
            
              ▢ Shift + arrastrar: recuadro (color y grosor en Configuración → Edit Tools)
              🟨 Ctrl + arrastrar: resaltado amarillo
              🟩 Alt + arrastrar: resaltado verde
              ➡️ Shift + Alt + arrastrar: flecha (o clic derecho → Arrow)
              🔢 Ctrl + Alt + clic: marcador numerado 1, 2, 3… (o clic derecho → Number Pin)
              🌫️ Clic derecho → Mosaic: pixelar un área
              ✍️ Shift + Ctrl + clic: nota de texto (color, tamaño y negrita en Edit Tools)
              ↩️ Ctrl + Z: deshacer dibujo
            
              📋 Ctrl + C: copiar al portapapeles
              📐 Ctrl + 0: tamaño original y copiar
              📐 Ctrl + 1~7: ajustar 400~1600 px y copiar
              💾 Ctrl + S: guardar JPG/PNG en la carpeta elegida
              Esc: cerrar ventana actual
              Ctrl + Esc: cerrar todas las ventanas
            
            
            🪟 Gestión de ventanas
            ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
            
            • Ctrl + ←: ordenar en cascada
            • Ctrl + ↑: minimizar todas
            • Ctrl + ↓: restaurar todas
            
            
            ⚙️ Configuración
            ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
            
            • Tamaño de imagen: original o ancho 400~1600 px
            • Perfil: PNG 100% o JPG 90/80/70% con estimaciones Doc/Pic
            • Borde de la ventana flotante: color (6 opciones) y grosor (1~5 px) en General
            • Pestaña About: buscar, descargar e instalar actualizaciones de GitHub
            • Atajo de traducción: 5 opciones
            • Idioma de traducción: 49 idiomas europeos
            • OCR local: motor Auto/Windows/Tesseract y orden de idiomas
        )"
    }

    ; Default: English
    return "
    (
        📖 ScreenClip Tool — User Manual
        ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
        
        🚀 Quick Start
        ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
        
        1. 📸 Screen Capture  (Win + Mouse Drag)
           - Hold Win and drag with the left mouse button.
           - The selected area appears as an always-on-top floating window; clipboard copy follows the Auto-copy setting.
        
        2. 🌐 Translate Selected Text  (Win + CapsLock)
           - Select text, then press Win + CapsLock.
           - In the translation window, switch target language (EN, KO, PL, etc.) via the combo box.
           - The hotkey and default language can be changed in Settings.
           - On first use, a one-time consent notice about sending data to an external service (Google Translate) is shown.
        
        3. 📧 Estimate Outlook Web Mail Size  (Ctrl + Win + 0)
           - Click inside the message body before using the hotkey.
           - Shows a conservative MB estimate excluding attachments.
        
        
        📸 Capture Window Features
        ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
        
        • Double-click: Minimize/Restore (mini size ↔ original)
        • Drag: Move window
        • Right-click: Context menu
          🔤 Extract Text (Local OCR): recognize text locally without uploading the image
        
          ▢ Shift + Drag: Draw a box outline (customize color & width in Settings → Edit Tools)
          🟨 Ctrl + Drag: Yellow highlight
          🟩 Alt + Drag: Green highlight
          ➡️ Shift + Alt + Drag: Draw an arrow in the drag direction (or right-click menu → Arrow)
          🔢 Ctrl + Alt + Click: Stamp a numbered pin where you click (1, 2, 3… auto-increment, or right-click menu → Number Pin)
          🌫️ Right-click menu → Mosaic: Pixelate the dragged area (mask sensitive info)
          ✍️ Shift + Ctrl + Click: Add text markup (customize color, size & bold in Settings → Edit Tools)
          ↩️ Ctrl + Z: Undo drawing

          📋 Ctrl + C: Copy image to clipboard
          📐 Ctrl + 0: Set Original Size and copy at original dimensions
          📐 Ctrl + 1~7: Set width to 400~1600 px and copy immediately
          💾 Ctrl + S: Save a JPG/PNG to the selected folder with current output settings (default: Desktop)
          Esc: Close current capture window
          Ctrl + Esc: Close all capture windows
        
        
        🪟 Window Management
        ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
        
        • Ctrl + ←: Cascade-sort all clips across monitors
        • Ctrl + ↑: Minimize all clips
        • Ctrl + ↓: Restore all clips
        
        
        ⚙️ Settings
        ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
        
        • Clipboard image size: Original Size or 400~1600 px width
        • File-save preset: PNG (Doc/Pic 100%), JPG 90% (Doc 83%·Pic 70%), JPG 80% (65%·50%), JPG 70% (50%·35%)
        • Floating capture window border: choose color (6 presets) and thickness (1~5 px) on General
        • Save folder (Ctrl+S): Choose the image save location on the General tab (default: Desktop)
        • About tab: Check GitHub, download a verified EXE, install, and restart
        • Translation hotkey: 5 options available
        • Translation language: 49 European languages supported
        • Local OCR: choose Auto/Windows/Tesseract and the BCP 47 language order
    )"
}
