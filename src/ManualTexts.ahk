; Localized UI string table, manual dialog, and 6-language manual content.
; Function-only module (no auto-execute code) included by src/ClipOCR-Pro.ahk.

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
    t["border_on"] := Map(
        "ko", "테두리: {color} {w}px",
        "en", "Border: {color} {w}px",
        "pl", "Obramowanie: {color} {w}px",
        "de", "Rahmen: {color} {w}px",
        "fr", "Bordure : {color} {w}px",
        "es", "Borde: {color} {w}px")
    t["border_off"] := Map(
        "ko", "테두리: 없음",
        "en", "Border: Off",
        "pl", "Obramowanie: Brak",
        "de", "Rahmen: Aus",
        "fr", "Bordure : Aucune",
        "es", "Borde: Ninguno")
    return t
}

; ── First-run 3-line Quick Start card ──
ShowQuickStartCard() {
    global APP_NAME

    lang := GetUILang()
    if (lang == "ko") {
        titleText := "📸 " APP_NAME " 빠른 시작"
        lines := [
            "1. Win+드래그 — 화면 캡처·고정 (Win+Shift+드래그: 즉시 OCR)",
            "2. 미니 툴바 / 우클릭 — OCR·주석·모자이크 (Ctrl/Alt+휠: 확대·투명도)",
            "3. Win+CapsLock — 선택 텍스트 번역 (Ctrl+Z/Y: 실행취소·다시실행)"
        ]
        okLabel := "확인 (다시 보지 않기)"
        saveFailMsg := "⚠️ 시작 카드 상태를 저장하지 못했습니다. 다음 실행에 다시 표시될 수 있습니다."
    } else if (lang == "pl") {
        titleText := "📸 " APP_NAME " — Szybki start"
        lines := [
            "1. Win+przeciągnięcie — zrzut (Win+Shift: szybki OCR)",
            "2. Mini pasek / PPM — OCR, adnotacje, mozaika (Ctrl/Alt+kółko)",
            "3. Win+CapsLock — tłumaczenie tekstu (Ctrl+Z/Y: cofnij/ponów)"
        ]
        okLabel := "OK (nie pokazuj ponownie)"
        saveFailMsg := "⚠️ Nie udało się zapisać stanu karty startowej."
    } else {
        titleText := "📸 " APP_NAME " — Quick Start"
        lines := [
            "1. Win+Drag — capture & pin (Win+Shift+Drag: instant OCR)",
            "2. Mini toolbar / Right-click — OCR, markup (Ctrl/Alt+Wheel: zoom/opacity)",
            "3. Win+CapsLock — translate text (Ctrl+Z/Y: undo/redo)"
        ]
        okLabel := "OK (Don't show again)"
        saveFailMsg := "⚠️ Could not save Quick Start state; it may appear again on next launch."
    }

    cardW := 560
    cardH := 214
    QsGui := Gui("+AlwaysOnTop +ToolWindow +Border +OwnDialogs -DPIScale", APP_NAME " Quick Start")
    QsGui.BackColor := "1E1E24"
    QsGui.SetFont("s9", "Segoe UI")

    hdr := QsGui.Add("Text", "x18 y14 w524 h24 +BackgroundTrans cFFFFFF", titleText)
    hdr.SetFont("s11 Bold", "Segoe UI")
    QsGui.Add("Text", "x18 y44 w524 h1 Background3F3F46", "")

    QsGui.Add("Text", "x18 y56 w524 h28 +BackgroundTrans cE0E0E0", lines[1])
    QsGui.Add("Text", "x18 y88 w524 h28 +BackgroundTrans cE0E0E0", lines[2])
    QsGui.Add("Text", "x18 y120 w524 h28 +BackgroundTrans cE0E0E0", lines[3])

    OkBtn := QsGui.Add("Button", "x368 y164 w174 h30 Default", okLabel)

    CloseQuickStart(*) {
        if !SafeWriteLocalSetting("1", "QuickStartShown")
            ShowTimedTooltip(saveFailMsg, 3500)
        try QsGui.Destroy()
    }
    OkBtn.OnEvent("Click", CloseQuickStart)
    QsGui.OnEvent("Close", CloseQuickStart)
    QsGui.OnEvent("Escape", CloseQuickStart)

    pos := GetCenteredPositionOnMouseMonitor(cardW, cardH)
    QsGui.Show("x" pos.x " y" pos.y " w" cardW " h" cardH)
}

; ── Manual dialog ──
ShowManualDialog() {
    global ManualHwnd, MANUAL_LANG, REG_PATH

    if (ManualHwnd && WinExist("ahk_id " ManualHwnd)) {
        WinGetPos(, , &manualW, &manualH, "ahk_id " ManualHwnd)
        manualPos := GetCenteredPositionOnMouseMonitor(manualW, manualH)
        WinMove(manualPos.x, manualPos.y, , , "ahk_id " ManualHwnd)
        WinActivate("ahk_id " ManualHwnd)
        return
    }

    ManGui := Gui("+AlwaysOnTop +ToolWindow +Border +Resize +OwnDialogs -DPIScale +MinSize480x800", "📖 App Manual")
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
            ShowTopmostMsgBox("The language preference could not be saved. Your previous language was kept.", APP_NAME, "Iconx", ManualHwnd)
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
            📖 ClipOCR-Pro 사용 설명서
            ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

            🚀 빠른 시작
            ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

            1. 📸 화면 캡처  (Win + 마우스 드래그)
               - Win 키를 누른 채 마우스 왼쪽 버튼으로 영역을 드래그합니다.
               - 선택한 영역이 항상-위 플로팅 창으로 표시되며, 자동 복사 설정에 따라 클립보드에 복사됩니다.
               - Win + Shift + 드래그: 캡처 창 없이 즉시 로컬 OCR 텍스트 추출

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
            • Ctrl + 마우스 휠 / Alt + 마우스 휠: 확대·축소 (50~200%, 최소 10px) / 투명도 조절 (30~100%)
            • T 키: 하단 미니 툴바 켜기/끄기 (툴바 × 버튼으로 숨기기 · 설정 → General에서도 변경·저장)
              - 하단 툴바의 그리기 도구 7종은 클릭 시 연속 모드 ON (다시 클릭 또는 Esc로 해제)
            • 우클릭: 컨텍스트 메뉴
              🔤 Extract Text (Local OCR): 이미지를 외부로 보내지 않고 텍스트 추출

              ▢ Shift + 드래그: 테두리 박스 그리기 (색·굵기는 설정 → Edit Tools에서 변경 가능)
              🟨 Ctrl + 드래그: 노란 형광펜 하이라이트
              🟩 Alt + 드래그: 초록 형광펜 하이라이트
              ➡️ Shift + Alt + 드래그: 드래그 방향으로 화살표 그리기 (우클릭 메뉴 → Arrow)
              🔢 Ctrl + Alt + 클릭: 클릭 위치에 번호 핀 표시 (1, 2, 3… 자동 증가, 우클릭 메뉴 → Number Pin)
              🌫️ 우클릭 메뉴 → Mosaic: 드래그 영역을 모자이크 처리 (민감정보 가리기)
              ✍️ Shift + Ctrl + 클릭: 텍스트 주석 추가 (색·크기·굵기는 설정 → Edit Tools)
              ↩️ Ctrl + Z / ↪️ Ctrl + Y: 그리기 실행 취소 / 다시 실행

              📋 Ctrl + C: 클립보드에 이미지 복사
              📐 Ctrl + 0: Original Size로 설정 후 원본 크기 복사
              📐 Ctrl + 1~7: 가로 400~1600px로 설정 후 즉시 복사
              💾 Ctrl + S: 현재 출력 설정으로 저장 폴더에 JPG/PNG 저장 (기본: 바탕화면)
              Esc: 드래그 취소 또는 활성 도구 해제 → 대기 상태에서 현재 캡처 창 닫기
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
            • 플로팅 캡처 창 테두리(Floating Window Border): General 탭에서 색상(6종) 및 두께(1~5px) 선택
            • 복사/저장 이미지 테두리(Copied / Saved Border): General 탭에서 별도 색상 및 두께(없음 0px 또는 1~5px, 기본 검정 1px) 선택
            • 하단 미니 툴바 표시(T): General 탭에서 켜기/끄기 가능 (T 키·× 버튼과 자동 저장 연동)
            • 캡처 시 화면 정지(Freeze screen on capture): General 탭에서 켜기/끄기 (기본 켜짐, 드래그 시작 시점 화면 정지)
            • 저장 폴더(Ctrl+S): General 탭에서 이미지 저장 위치 선택 (기본: 바탕화면)
            • About 탭: GitHub 최신 버전 확인 및 검증된 설치 파일(Setup/EXE) 다운로드·실행
            • 번역 단축키: Win+CapsLock 등 5가지 옵션
            • 번역 결과 언어: 한국어, 영어, 폴란드어 등 유럽 언어 49개 지원
            • 로컬 OCR: Auto/RapidOCR/Windows/Tesseract 엔진 및 BCP 47 언어 순서 설정
        )"
    }

    if (lang == "pl") {
        return "
        (
            📖 ClipOCR-Pro — Instrukcja obsługi
            ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

            🚀 Szybki start
            ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

            1. 📸 Przechwytywanie ekranu  (Win + przeciągnij myszą)
               - Przytrzymaj klawisz Win i przeciągnij lewym przyciskiem myszy.
               - Zaznaczony obszar pojawi się jako okno pływające; kopiowanie zależy od ustawienia automatycznego kopiowania.
               - Win + Shift + przeciągnij: natychmiastowy lokalny OCR bez okna pływającego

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
            • Ctrl + kółko / Alt + kółko: powiększenie (50~200%, min. 10 px) / przezroczystość (30~100%)
            • Klawisz T: pokaż/ukryj dolny mini pasek (× na pasku ukrywa; również w Ustawienia → General)
              - 7 narzędzi rysowania na pasku działa w trybie ciągłym (kliknij ponownie lub Esc, aby wyłączyć)
            • Prawy przycisk myszy: menu kontekstowe
              🔤 Extract Text (Local OCR): rozpoznaj tekst lokalnie bez wysyłania obrazu

              ▢ Shift + przeciągnij: ramka (kolor i grubość w Ustawienia → Edit Tools)
              🟨 Ctrl + przeciągnij: żółte podświetlenie
              🟩 Alt + przeciągnij: zielone podświetlenie
              ➡️ Shift + Alt + przeciągnij: strzałka (lub menu → Arrow)
              🔢 Ctrl + Alt + kliknięcie: znacznik numeru 1, 2, 3… (lub menu → Number Pin)
              🌫️ Menu → Mosaic: zamazanie obszaru mozaiką
              ✍️ Shift + Ctrl + kliknięcie: adnotacja tekstowa (kolor, rozmiar i pogrubienie w Edit Tools)
              ↩️ Ctrl + Z / ↪️ Ctrl + Y: cofnij / ponów rysowanie

              📋 Ctrl + C: kopiuj do schowka
              📐 Ctrl + 0: ustaw oryginalny rozmiar i skopiuj
              📐 Ctrl + 1~7: ustaw szerokość 400~1600 px i skopiuj
              💾 Ctrl + S: zapisz JPG/PNG w ustawionym folderze
              Esc: anuluj przeciąganie lub wyłącz aktywne narzędzie → w spoczynku zamknij bieżące okno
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
            • Obramowanie okna (Floating Window Border): kolor (6 opcji) i grubość (1~5 px) na karcie General
            • Obramowanie kopii/zapisu (Copied / Saved Border): osobny kolor i grubość (Brak 0 px lub 1~5 px, domyślnie Black 1 px) na karcie General
            • Dolny mini pasek (T): włączanie/wyłączanie na karcie General (synchronizacja z T i ×)
            • Zatrzymanie ekranu (Freeze screen on capture): włącz/wyłącz na karcie General (domyślnie WŁ.)
            • Karta About: sprawdzanie aktualizacji GitHub i uruchamianie zweryfikowanego instalatora (Setup/EXE)
            • Skrót do tłumaczenia: 5 opcji
            • Język tłumaczenia: 49 języków europejskich
            • Lokalny OCR: wybór silnika Auto/RapidOCR/Windows/Tesseract i kolejności języków
        )"
    }

    if (lang == "de") {
        return "
        (
            📖 ClipOCR-Pro — Benutzerhandbuch
            ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

            🚀 Schnellstart
            ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

            1. 📸 Bildschirmaufnahme  (Win + Maus ziehen)
               - Halten Sie Win gedrückt und ziehen Sie mit der linken Maustaste.
               - Der Bereich erscheint als schwebendes Fenster; das Kopieren folgt der Auto-Kopieren-Einstellung.
               - Win + Shift + Ziehen: sofortige lokale OCR ohne schwebendes Fenster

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
            • Strg + Mausrad / Alt + Mausrad: Zoom (50~200%, mind. 10 px) / Transparenz (30~100%)
            • Taste T: Untere Mini-Symbolleiste ein-/ausblenden (× auf der Leiste blendet aus; auch unter Einstellungen → General)
              - Alle 7 Zeichenwerkzeuge der Leiste bleiben im Dauermodus aktiv (erneut klicken oder Esc zum Beenden)
            • Rechtsklick: Kontextmenü
              🔤 Extract Text (Local OCR): Text lokal erkennen, ohne das Bild hochzuladen

              ▢ Shift + Ziehen: Rahmen zeichnen (Farbe & Breite unter Einstellungen → Edit Tools)
              🟨 Strg + Ziehen: Gelbe Hervorhebung
              🟩 Alt + Ziehen: Grüne Hervorhebung
              ➡️ Shift + Alt + Ziehen: Pfeil zeichnen (oder Rechtsklick → Arrow)
              🔢 Strg + Alt + Klick: Nummern-Pin 1, 2, 3… (oder Rechtsklick → Number Pin)
              🌫️ Rechtsklick → Mosaic: Bereich verpixeln
              ✍️ Shift + Strg + Klick: Textkommentar (Farbe, Größe & Fett unter Edit Tools)
              ↩️ Strg + Z / ↪️ Strg + Y: Zeichnung rückgängig machen / wiederherstellen

              📋 Strg + C: In Zwischenablage kopieren
              📐 Strg + 0: Originalgröße einstellen und kopieren
              📐 Strg + 1~7: 400~1600 px einstellen und kopieren
              💾 Strg + S: JPG/PNG im ausgewählten Ordner speichern
              Esc: Ziehen abbrechen oder aktives Werkzeug lösen → sonst aktuelles Fenster schließen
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
            • Fensterrahmen (Floating Window Border): Farbe (6 Optionen) und Breite (1~5 px) unter General
            • Kopier-/Speicherrahmen (Copied / Saved Border): eigene Farbe & Breite (Aus 0 px oder 1~5 px, Standard Black 1 px) unter General
            • Untere Mini-Symbolleiste (T): unter General ein-/ausschalten (wird mit T und × gespeichert)
            • Bildschirm einfrieren (Freeze screen on capture): unter General ein-/ausschalten (Standard EIN)
            • About-Tab: GitHub-Updates prüfen und verifizierten Installer (Setup/EXE) starten
            • Übersetzungs-Tastenkürzel: 5 Optionen
            • Übersetzungssprache: 49 europäische Sprachen
            • Lokale OCR: Auto/RapidOCR/Windows/Tesseract und Sprachreihenfolge auswählen
        )"
    }

    if (lang == "fr") {
        return "
        (
            📖 ClipOCR-Pro — Manuel d'utilisation
            ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

            🚀 Démarrage rapide
            ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

            1. 📸 Capture d'écran  (Win + glisser la souris)
               - Maintenez Win et glissez avec le bouton gauche de la souris.
               - La zone s'affiche en fenêtre flottante ; la copie suit le réglage de copie automatique.
               - Win + Shift + glisser : OCR local instantané sans fenêtre flottante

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
            • Ctrl + molette / Alt + molette : zoom (50~200 %, min. 10 px) / opacité (30~100 %)
            • Touche T : afficher/masquer la mini-barre inférieure (× sur la barre la masque ; aussi dans Paramètres → General)
              - Les 7 outils de dessin de la barre restent actifs en mode continu (recliquer ou Échap pour quitter)
            • Clic droit : menu contextuel
              🔤 Extract Text (Local OCR) : reconnaître le texte localement, sans envoyer l'image

              ▢ Shift + glisser : cadre (couleur et épaisseur dans Paramètres → Edit Tools)
              🟨 Ctrl + glisser : surlignage jaune
              🟩 Alt + glisser : surlignage vert
              ➡️ Shift + Alt + glisser : flèche (ou clic droit → Arrow)
              🔢 Ctrl + Alt + clic : repère numéroté 1, 2, 3… (ou clic droit → Number Pin)
              🌫️ Clic droit → Mosaic : pixelliser une zone
              ✍️ Shift + Ctrl + clic : annotation texte (couleur, taille et gras dans Edit Tools)
              ↩️ Ctrl + Z / ↪️ Ctrl + Y : annuler / rétablir le dessin

              📋 Ctrl + C : copier dans le presse-papiers
              📐 Ctrl + 0 : taille originale et copie
              📐 Ctrl + 1~7 : régler 400~1600 px et copier
              💾 Ctrl + S : enregistrer en JPG/PNG dans le dossier choisi
              Échap : annuler le glissement ou quitter l'outil actif → sinon fermer la fenêtre actuelle
              Ctrl + Échap : fermer toutes les fenêtres


            🪟 Gestion des fenêtres
            ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

            • Ctrl + ← : trier en cascade
            • Ctrl + ↑ : tout minimiser
            • Ctrl + ↓ : tout restaurer


            ⚙️ Paramètres
            ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

            • Taille de l'image : originale ou largeur 400~1600 px
            • Profil : PNG 100 % ou JPG 90/80/70 % avec estimations Doc/Pic
            • Bordure de fenêtre (Floating Window Border) : couleur (6 choix) et épaisseur (1~5 px) dans General
            • Bordure copiée/enregistrée (Copied / Saved Border) : couleur et épaisseur dédiées (Aucune 0 px ou 1~5 px, défaut Black 1 px) dans General
            • Mini-barre inférieure (T) : activer/désactiver dans General (synchronisé avec T et ×)
            • Figer l'écran (Freeze screen on capture) : activer/désactiver dans General (activé par défaut)
            • Onglet About : vérifier les mises à jour GitHub et lancer l'installeur vérifié (Setup/EXE)
            • Raccourci de traduction : 5 options
            • Langue de traduction : 49 langues européennes
            • OCR local : choix du moteur Auto/RapidOCR/Windows/Tesseract et de l'ordre des langues
        )"
    }

    if (lang == "es") {
        return "
        (
            📖 ClipOCR-Pro — Manual de usuario
            ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

            🚀 Inicio rápido
            ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

            1. 📸 Captura de pantalla  (Win + arrastrar ratón)
               - Mantenga Win pulsado y arrastre con el botón izquierdo del ratón.
               - El área aparece como ventana flotante; la copia depende del ajuste de copia automática.
               - Win + Shift + arrastrar: OCR local instantáneo sin ventana flotante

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
            • Ctrl + rueda / Alt + rueda: zoom (50~200%, mín. 10 px) / opacidad (30~100%)
            • Tecla T: mostrar/ocultar la mini barra inferior (× en la barra la oculta; también en Configuración → General)
              - Las 7 herramientas de dibujo de la barra quedan en modo continuo (vuelva a pulsar o Esc para salir)
            • Clic derecho: menú contextual
              🔤 Extract Text (Local OCR): reconocer texto localmente sin enviar la imagen

              ▢ Shift + arrastrar: recuadro (color y grosor en Configuración → Edit Tools)
              🟨 Ctrl + arrastrar: resaltado amarillo
              🟩 Alt + arrastrar: resaltado verde
              ➡️ Shift + Alt + arrastrar: flecha (o clic derecho → Arrow)
              🔢 Ctrl + Alt + clic: marcador numerado 1, 2, 3… (o clic derecho → Number Pin)
              🌫️ Clic derecho → Mosaic: pixelar un área
              ✍️ Shift + Ctrl + clic: nota de texto (color, tamaño y negrita en Edit Tools)
              ↩️ Ctrl + Z / ↪️ Ctrl + Y: deshacer / rehacer dibujo

              📋 Ctrl + C: copiar al portapapeles
              📐 Ctrl + 0: tamaño original y copiar
              📐 Ctrl + 1~7: ajustar 400~1600 px y copiar
              💾 Ctrl + S: guardar JPG/PNG en la carpeta elegida
              Esc: cancelar arrastre o soltar herramienta activa → en reposo cierra la ventana actual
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
            • Borde de ventana (Floating Window Border): color (6 opciones) y grosor (1~5 px) en General
            • Borde al copiar/guardar (Copied / Saved Border): color y grosor propios (Ninguno 0 px o 1~5 px, por defecto Black 1 px) en General
            • Mini barra inferior (T): activar/desactivar en General (se guarda con T y ×)
            • Congelar pantalla (Freeze screen on capture): activar/desactivar en General (activado por defecto)
            • Pestaña About: buscar actualizaciones de GitHub y ejecutar el instalador verificado (Setup/EXE)
            • Atajo de traducción: 5 opciones
            • Idioma de traducción: 49 idiomas europeos
            • OCR local: motor Auto/RapidOCR/Windows/Tesseract y orden de idiomas
        )"
    }

    ; Default: English
    return "
    (
        📖 ClipOCR-Pro — User Manual
        ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

        🚀 Quick Start
        ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

        1. 📸 Screen Capture  (Win + Mouse Drag)
           - Hold Win and drag with the left mouse button.
           - The selected area appears as an always-on-top floating window; clipboard copy follows the Auto-copy setting.
           - Win + Shift + Drag: instant local OCR without opening a floating clip window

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
        • Ctrl + Wheel / Alt + Wheel: Zoom (50~200%, min 10 px) / Opacity (30~100%)
        • T key: Show/hide bottom mini toolbar (toolbar × hides it; also in Settings → General)
          - All 7 drawing tools on the toolbar stay in continuous mode (click again or press Esc to exit)
        • Right-click: Context menu
          🔤 Extract Text (Local OCR): recognize text locally without uploading the image

          ▢ Shift + Drag: Draw a box outline (customize color & width in Settings → Edit Tools)
          🟨 Ctrl + Drag: Yellow highlight
          🟩 Alt + Drag: Green highlight
          ➡️ Shift + Alt + Drag: Draw an arrow in the drag direction (or right-click menu → Arrow)
          🔢 Ctrl + Alt + Click: Stamp a numbered pin where you click (1, 2, 3… auto-increment, or right-click menu → Number Pin)
          🌫️ Right-click menu → Mosaic: Pixelate the dragged area (mask sensitive info)
          ✍️ Shift + Ctrl + Click: Add text markup (customize color, size & bold in Settings → Edit Tools)
          ↩️ Ctrl + Z / ↪️ Ctrl + Y: Undo / Redo drawing

          📋 Ctrl + C: Copy image to clipboard
          📐 Ctrl + 0: Set Original Size and copy at original dimensions
          📐 Ctrl + 1~7: Set width to 400~1600 px and copy immediately
          💾 Ctrl + S: Save a JPG/PNG to the selected folder with current output settings (default: Desktop)
          Esc: Cancel active drag or exit active drawing tool → when idle, close current clip window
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
        • Floating Window Border: choose color (6 presets) and thickness (1~5 px) on General
        • Copied / Saved Border: choose independent color and thickness (None 0 px or 1~5 px, default Black 1 px) on General
        • Bottom mini toolbar (T): enable/disable on General (synced and saved with T key and × button)
        • Freeze screen on capture: enable/disable on General (default ON; pauses screen as drag starts)
        • Save folder (Ctrl+S): Choose the image save location on the General tab (default: Desktop)
        • About tab: Check GitHub updates and launch the verified installer (Setup/EXE)
        • Translation hotkey: 5 options available
        • Translation language: 49 European languages supported
        • Local OCR: choose Auto/RapidOCR/Windows/Tesseract and the BCP 47 language order
    )"
}
