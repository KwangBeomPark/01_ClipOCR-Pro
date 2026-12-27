*Przeczytaj w innych językach: [English](README.md), [한국어](README.ko.md), [Polski](README.pl.md)*

# 📸 ClipOCR-Pro: Przechwytywanie ekranu, wielojęzyczny OCR i asystent tłumaczeń

**[📘 Instrukcja na jednej stronie](#instrukcja-na-jednej-stronie)** · **[🎬 Pokaz (1 minuta)](#zobacz-jak-to-działa)** · **[⬇️ Pobierz instrukcję (PPT)](https://raw.githubusercontent.com/KwangBeomPark/01_ClipOCR-Pro/main/docs/manual/ClipOCR-Pro_Manual.pl.pptx)**

<p align="center">
  <img src="./assets/clipocr_infographic.svg" width="950" alt="ClipOCR-Pro - Architektura techniczna i kluczowa wydajność">
</p>

> **Wygodne zrzuty dowodów · Lokalny OCR bez chmury · Szybkie tłumaczenia (PL/EN/KO)**

**ClipOCR-Pro** to poręczne narzędzie wspierające codzienne operacje biurowe, przeznaczone dla zespołów zajmujących się weryfikacją dokumentów, uzgadnianiem danych oraz współpracą międzynarodową.

W codziennej pracy administracyjnej i finansowej pracownicy często tworzą zrzuty ekranów ERP, potwierdzeń bankowych i faktur, aby wyjaśniać wątpliwości, porównywać kwoty lub przygotowywać instrukcje. Program pozwala szybko zaznaczyć obszar, odczytać tekst z obrazu (OCR) bez konieczności ręcznego przepisywania oraz przetłumaczyć treść (polski, angielski, koreański), ułatwiając codzienną pracę zespołową.

## Instrukcja na jednej stronie

<p align="center">
  <a href="https://raw.githubusercontent.com/KwangBeomPark/01_ClipOCR-Pro/main/docs/manual/ClipOCR-Pro_Manual.pl.pptx"><img src="./docs/manual/manual.pl.png" width="926" alt="Instrukcja ClipOCR-Pro na jednej stronie: zrzut Win+przeciągnięcie, szybkie OCR Win+Shift+przeciągnięcie, tłumaczenie tekstu Win+CapsLock, tłumaczenie obrazu z menu prawego przycisku myszy"></a>
</p>

*Kliknij obraz, aby pobrać dwustronicową instrukcję PowerPoint z pokazem (około 2,4 MB). Inne języki:* [한국어](https://raw.githubusercontent.com/KwangBeomPark/01_ClipOCR-Pro/main/docs/manual/ClipOCR-Pro_Manual.ko.pptx) · [English](https://raw.githubusercontent.com/KwangBeomPark/01_ClipOCR-Pro/main/docs/manual/ClipOCR-Pro_Manual.en.pptx)

## Zobacz, jak to działa

<p align="center">
  <img src="./assets/clipocr-demo.pl.gif" width="926" alt="Demo ClipOCR-Pro z polskimi napisami: zrzut ekranu i oznaczenia, układanie kilku zrzutów, szybki OCR, tłumaczenie obrazu i tekstu">
</p>

*Około minuty, nagranie na przykładowej fakturze, z polskimi napisami; czas oczekiwania przyspieszono. OCR działa na Twoim komputerze; obraz lub tekst trafia do Google tylko wtedy, gdy uruchomisz tłumaczenie. Jeśli przeglądarka zapyta o dostęp do schowka w Tłumaczu Google, zezwól na niego i jeszcze raz naciśnij Ctrl+V; potem obrazy będą wklejane automatycznie.*

## Główne funkcje

- **📸 Przechwytywanie obszaru ekranu**: Zaznacz dowolny obszar za pomocą skrótu klawiszowego i zachowaj go jako pływające okno referencyjne zawsze na wierzchu.
- **❄️ Zatrzymanie ekranu podczas przechwytywania**: Ekran jest zatrzymywany w chwili rozpoczęcia przeciągania, dzięki czemu można uchwycić ruchome treści (domyślnie włączone; wyłączysz w `Ustawienia → General`).
- **🖍️ Szybkie adnotacje i Edit Tools**: Dodawaj ramki, zakreślenia, wygładzone strzałki, numerowane znaczniki, notatki tekstowe oraz mozaikę (zamazywanie) dla danych wrażliwych. W `Ustawienia → Edit Tools` dostosujesz wspólny lub osobny kolor narzędzi, grubość linii, promień znaczników oraz rozmiar i pogrubienie tekstu z podglądem na żywo.
- **🧰 Mini pasek narzędzi**: Pasek pod aktywnym zrzutem udostępnia jednym kliknięciem OCR, siedem narzędzi rysowania, cofanie/ponawianie i kopiowanie. Narzędzie pozostaje aktywne do ponownego kliknięcia lub naciśnięcia `Esc`; klawisz `T` pokazuje lub ukrywa pasek.
- **🌐 Tłumaczenie zaznaczonego tekstu**: Błyskawicznie tłumacz zaznaczony tekst przy użyciu skonfigurowanego przepływu pracy Google Translate.
- **🖼️ Tłumaczenie obrazów**: Wysyłaj zrzuty do Tłumacza Obrazów Google w przypadku zagranicznych faktur, skanów i załączników.
- **🔤 Lokalne OCR**: Wyodrębniaj tekst bezpośrednio z pływającego zrzutu bez wysyłania obrazu na zewnątrz. Tryb automatyczny używa lokalnego RapidOCR PP-OCRv5 (gdy zainstalowany) dla języka koreańskiego, Windows OCR dla języka polskiego, angielskiego i innych oraz opcjonalnie przenośnego Tesseract, a w oknie wyników pozwala przełączyć język OCR. `Win + Shift + przeciągnięcie` odczytuje tekst od razu, bez otwierania pływającego okna.
- **📐 Zmiana rozmiaru i kopiowanie**: Dopasuj szerokość zrzutu (od 400 do 1600 px) przed wklejeniem do wiadomości e-mail lub raportu.
- **📧 Szacowanie rozmiaru wiadomości Outlook Web**: Oszacuj rozmiar tworzonej wiadomości w MB bez załączników na podstawie zawartości schowka oraz nagłówków.
- **🖥️ Obsługa wielu monitorów**: Pełne wsparcie dla konfiguracji wielomonitorowych w środowisku biurowym.

---

## 🚀 Pobieranie i instalacja

**ClipOCR-Pro** jest dostarczany jako wygodny instalator **One-Click Installer**, niewymagający uprawnień administratora (UAC).

### 📥 Dla użytkowników (Instalacja jednym kliknięciem)

1. Przejdź do zakładki **[Releases](https://github.com/KwangBeomPark/01_ClipOCR-Pro/releases)** w repozytorium GitHub.
2. Pobierz plik instalacyjny bieżącego wydania: **`App01_ClipOCR-Pro_Setup_vX.Y.Z.exe`** (opcjonalny pakiet Full OCR ZIP dla administratorów pozostaje odrębnym pakietem lokalnym).
3. Uruchom pobrany plik instalacyjny (domyślna ścieżka instalacji: `%LOCALAPPDATA%\Programs\ClipOCR`, bez uprawnień administratora UAC).
4. Skrót w menu Start tworzony jest automatycznie (skrót na pulpicie można wybrać podczas instalacji), a ikona aplikacji w zasobniku systemowym Windows (Tray) będzie gotowa do użycia.

### 🛠️ Dla zaawansowanych użytkowników i programistów (Kompilacja ze źródeł)

1. Zainstaluj [AutoHotkey v2](https://www.autohotkey.com/) wraz z Ahk2Exe (oraz Inno Setup 6 do utworzenia instalatora).
2. Sklonuj to repozytorium na dysk lokalny.
3. Uruchom `./scripts/build.ps1`, aby wykonać testy statyczne i przygotować kompilację w `dist/`. Przy włączonej funkcji Windows Smart App Control do lokalnej kompilacji bez podpisu użyj `-CertificateThumbprint '' -CertificatePath '' -SkipCompiledHealthCheck`.
4. Opiekunowie przygotowują zweryfikowany, podpisany certyfikatem Certum (znacznik czasu RFC 3161) zestaw wydania przez `./scripts/release.ps1` z czystej gałęzi `main`, oddzielnie wysyłają zatwierdzony commit, a następnie publikują gotowy zestaw przez `./scripts/publish.ps1`. Przed publikacją należy zweryfikować czystą instalację, aktualizację działającej aplikacji, przerwanie przed podmianą przy zablokowanym pliku wykonywalnym (z zachowaniem dotychczasowej aplikacji i ustawień) oraz zachowanie ustawień po odinstalowaniu.
5. Opcjonalny lokalny pakiet Full OCR ZIP można zbudować przez `./scripts/build.ps1 -TesseractDirectory C:\Approved\Tesseract` — szczegóły w [OCR Packaging](docs/OCR_PACKAGING.md).

---

## ⌨️ Główne skróty klawiszowe

| Skrót | Funkcja |
| :--- | :--- |
| `Win + Przeciągnięcie myszą` | Przechwycenie wybranego obszaru ekranu i wyświetlenie go w oknie na wierzchu |
| `Win + Shift + Przeciągnięcie myszą` | Natychmiastowe lokalne OCR zaznaczonego obszaru bez otwierania pływającego okna |
| `Win + CapsLock` | Tłumaczenie zaznaczonego tekstu (Google Translate) |
| `Ctrl + Win + 0` w treści Outlook Web | Szacowanie rozmiaru wiadomości (MB) bez załączników |
| Prawy przycisk myszy na pływającym oknie | Menu kontekstowe (tłumaczenie obrazu, adnotacje, kopiowanie, zapis, opcje) |
| Prawy przycisk → `Extract Text (Local OCR)` | Lokalne wyodrębnienie tekstu i otwarcie okna wyników z możliwością kopiowania |
| `T` na oknie | Pokaż / ukryj mini pasek narzędzi (wybór jest zapisywany) |
| `Ctrl + kółko`, `Alt + kółko` nad oknem | Powiększenie 50–200%, krycie 30–100% |
| Podwójne kliknięcie na oknie | Zminimalizuj / przywróć pływające okno |
| `Ctrl + C` na oknie | Skopiuj obraz do schowka |
| `Ctrl + 0` na oknie | Zapisz oryginalny rozmiar jako domyślny i skopiuj obraz |
| `Ctrl + 1`–`Ctrl + 7` na oknie | Ustaw szerokość 400–1600 px i natychmiast skopiuj obraz |
| `Ctrl + S` na oknie | Zapisz JPG lub PNG w wybranym folderze (domyślnie Pulpit) |
| `Shift + Drag`, `Ctrl + Drag`, `Alt + Drag`, `Shift + Alt + Drag`, `Ctrl + Alt + Click`, `Shift + Ctrl + Click`, `Ctrl + Z`, `Ctrl + Y` | Ramka, żółte zakreślenie, zielone zakreślenie, strzałka, znacznik numeru (1, 2, 3…), tekst, cofnięcie, ponowienie (style w `Ustawienia → Edit Tools`) |
| Menu prawego przycisku → Arrow / Number Pin / Mosaic | Strzałka kierunkowa, automatycznie numerowany znacznik lub mozaika |
| `Esc` na oknie | Anuluj przeciąganie lub wyłącz aktywne narzędzie; w spoczynku zamknij bieżące okno |
| `Ctrl + ↑`, `Ctrl + ↓`, `Ctrl + ←`, `Ctrl + Esc` | Minimalizuj wszystkie, przywróć wszystkie, ułóż kaskadowo (kolejne naciśnięcie: następny monitor), zamknij wszystkie |

---

## ⚙️ Ustawienia i aktualizacje

Ustawienia użytkownika są zapisywane w pliku INI wewnątrz folderu `UserSetting`:

```text
%LOCALAPPDATA%\Programs\ClipOCR\UserSetting\config.ini
```

Obejmują one m.in. szerokość obrazu, format/jakość zapisu, obramowanie okna i osobne obramowanie kopiowanego/zapisywanego obrazu, widoczność mini paska, zatrzymanie ekranu podczas przechwytywania, style `Edit Tools` (kolory, grubość linii, promień znaczników, rozmiar i pogrubienie tekstu), folder zapisu, język tłumaczenia oraz silnik/języki lokalnego OCR. Zakładka `About` sprawdza najnowsze wydanie GitHub: po kliknięciu `Download & Update` uruchomienia ze źródeł oraz wydania bez możliwego do zweryfikowania zasobu Setup/EXE (z metadanymi rozmiaru i SHA-256; najpierw sprawdzany jest Setup, a w razie braku metadanych samodzielny EXE) otwierają stronę wydania. W pozostałych przypadkach po potwierdzeniu aplikacja pobiera zasób i zawsze weryfikuje rozmiar oraz sumę SHA-256 (dla Setup porównuje wbudowaną wersję, jeśli można ją odczytać; dla samodzielnego EXE wymaga zgodnej wersji) — nieudana weryfikacja po pobraniu wyświetla błąd bez instalacji, a po sukcesie uruchamiany jest zweryfikowany instalator Setup (lub pomocnik aktualizacji dla samodzielnego EXE).

---

## 🔒 Bezpieczeństwo i prywatność

- Funkcja **Lokalnego OCR** oraz przechwytywanie, adnotacje, kopiowanie i zapis działają całkowicie lokalnie bez wysyłania obrazów na zewnątrz.
- Aplikacja nie pobiera w czasie działania żadnych zewnętrznych obrazów (ikona GitHub jest wbudowana w plik wykonywalny, a link wsparcia jest zwykłym tekstem).
- Tłumaczenie zaznaczonego tekstu oraz tłumaczenie obrazów korzysta z usług Google Translate (przy pierwszym użyciu wyświetlane jest jednorazowe potwierdzenie) — należy zachować ostrożność przy poufnych danych firmowych.
- Narzędzie **Mosaic** pozwala zamazać numery kont, nazwiska lub inne dane wrażliwe przed udostępnieniem zrzutu.

---

## 💻 Środowisko i licencja

- **Środowisko**: Windows 10 / 11 (instalator Setup lub uruchomienie ze źródeł przez AutoHotkey v2) · **macOS**: nieobsługiwany
- **Licencja**: MIT License ([LICENSE](LICENSE)). Zawiera bibliotekę GDI+ autorstwa Tariqa Portera (tic).

Kopia zapasowa i przywracanie ustawień: [User Data Guide](docs/USER_DATA.md) · [Manage-UserData.ps1](scripts/Manage-UserData.ps1) · Mapa kodu: [CODE_MAP](docs/CODE_MAP.md)
