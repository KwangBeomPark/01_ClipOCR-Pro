*Read this in other languages: [English](README.md), [한국어](README.ko.md), [Polski](README.pl.md)*

# 📸 ClipOCR-Pro: Office Screen Capture, Multi-Language OCR & Translation Assistant

**[📘 One-page guide](#one-page-guide)** · **[🎬 1-minute demo](#see-it-in-action)** · **[⬇️ Download the manual (PPT)](https://raw.githubusercontent.com/KwangBeomPark/01_ClipOCR-Pro/main/docs/manual/ClipOCR-Pro_Manual.en.pptx)**

<p align="center">
  <img src="./assets/clipocr_infographic.svg" width="950" alt="ClipOCR-Pro Technical Architecture and Key Performance Pipeline">
</p>

> **Practical Evidence Capture · On-Device OCR · Multilingual Translation (EN/KO/PL)**

**ClipOCR-Pro** is a lightweight desktop assistant built to streamline daily office operations for teams handling document review, system reconciliation, and cross-border communication.

In routine administration, finance, and operations work, team members frequently take screenshots of ERP systems, banking confirmations, and scanned receipts to explain issues, compare figures, and prepare internal guides. ClipOCR-Pro allows team members to quickly capture screen areas, read text directly from images via on-device OCR without tedious manual retyping, and translate text across languages (English, Korean, Polish) to support smooth collaboration across multinational teams.

## One-Page Guide

<p align="center">
  <a href="https://raw.githubusercontent.com/KwangBeomPark/01_ClipOCR-Pro/main/docs/manual/ClipOCR-Pro_Manual.en.pptx"><img src="./docs/manual/manual.en.png" width="926" alt="ClipOCR-Pro one-page guide: capture with Win+drag, instant OCR with Win+Shift+drag, translate text with Win+CapsLock, translate images from the right-click menu"></a>
</p>

*Click the picture to download the two-slide PowerPoint manual with the demo (about 2.4 MB). Other languages:* [한국어](https://raw.githubusercontent.com/KwangBeomPark/01_ClipOCR-Pro/main/docs/manual/ClipOCR-Pro_Manual.ko.pptx) · [Polski](https://raw.githubusercontent.com/KwangBeomPark/01_ClipOCR-Pro/main/docs/manual/ClipOCR-Pro_Manual.pl.pptx)

## See It in Action

<p align="center">
  <img src="./assets/clipocr-demo.en.gif" width="926" alt="ClipOCR-Pro demo with subtitles: capturing and marking up the screen, arranging several captures, instant OCR, image translation, and text translation">
</p>

*About one minute, recorded with a sample invoice; waiting times are sped up. OCR runs on your PC; an image or text goes to Google only when you run a translation. If your browser asks for clipboard access on Google Translate, allow it and press Ctrl+V once more; after that, images are pasted automatically.*

## Core Features

- **📸 Screen Area Capture**: Capture any selected area with a hotkey and keep it as a floating always-on-top reference window.
- **❄️ Freeze Screen on Capture**: The screen is paused as the drag starts, so moving content is captured as seen (on by default; switch it off in `Settings → General`).
- **🖍️ Quick Annotation & Edit Tools**: Mark captured images with customizable outline boxes, highlights, anti-aliased arrows, numbered pins, text notes, and mosaic masking. Customize unified or per-tool colors, line width, pin radius, and text size/bold in `Settings → Edit Tools` with live preview.
- **🧰 Mini Toolbar**: A toolbar below the active capture gives one-click OCR, seven drawing tools, undo/redo, and copy. Drawing tools stay active until clicked again or `Esc` is pressed; toggle the toolbar with `T`.
- **🌐 Selected Text Translation**: Translate selected text using the configured translation workflow.
- **🖼️ Image Translation Workflow**: Send captured images to Google Image Translation when needed for email attachments, scanned documents, and overseas evidence.
- **🔤 Local OCR**: Extract text from a floating capture without uploading the image. Auto mode uses offline local RapidOCR PP-OCRv5 (when installed) for Korean, Windows OCR for Polish/English/other languages and fallback, optional portable Tesseract, and lets you switch OCR languages inside the result popup. `Win + Shift + Drag` extracts text directly without opening a floating window.
- **📐 Image Resize & Copy**: Resize captured images to a configured width from 400 to 1600 px before pasting them into documents, emails, or reports.
- **📧 Outlook Web Mail Estimate**: Estimate the attachment-free message size in MB from copied body data plus conservative subject, header, and encoding allowances.
- **🖥️ Multi-Monitor Support**: Use capture and floating windows across multi-monitor office environments.

---

## 🚀 Download & Quick Start

**ClipOCR-Pro** is distributed as a **one-click per-user installer** that installs cleanly without administrator (UAC) privileges.

### 📥 For General Users (One-Click Installer)

1. Go to the **[Releases](https://github.com/KwangBeomPark/01_ClipOCR-Pro/releases)** tab on the right side of the GitHub repository.
2. Download the current release installer: **`App01_ClipOCR-Pro_Setup_vX.Y.Z.exe`** (previous releases retain their original asset names; the optional administrator-provided Full OCR ZIP remains a separate local/internal package).
3. Run the downloaded installer to install into `%LOCALAPPDATA%\Programs\ClipOCR` (no UAC admin prompt required).
4. A Start Menu shortcut is created automatically (a Desktop shortcut is optional during installation), and the ClipOCR-Pro icon appears in the Windows system tray ready to use.

If no release file is available yet, please build or run the source using AutoHotkey v2.

### 🛠️ For Power Users & Developers (Custom Build)

1. Install [AutoHotkey v2](https://www.autohotkey.com/) with Ahk2Exe (and Inno Setup 6 to produce the Setup installer).
2. Clone this repository and customize the source as needed.
3. Run `./scripts/build.ps1`. It runs source and compiled health checks, then writes the installer, SHA-256 list, and build manifest to `dist/`. It never commits, pushes, tags, or publishes. On a PC where Windows Smart App Control is enabled, an unsigned executable cannot run its compiled health check unless signed by a trusted CA; pass `-CertificateThumbprint '' -CertificatePath '' -SkipCompiledHealthCheck` for local unsigned development builds (`publish.ps1` refuses such builds). Local output is restricted to `build/`, `dist/`, and `out/`.
4. Maintainers prepare a verified, Certum-signed local release set via `./scripts/release.ps1` from a clean `main`, push the reviewed commit separately, and publish that existing signed set via `./scripts/publish.ps1` (which verifies signatures, SHA-256, and commit provenance before publishing and never rebuilds, re-signs, commits, or pushes). Before publishing, verify fresh installation, upgrade over a running instance, abort-before-replace when the executable is locked (preserving the existing app and settings), and uninstall preserving user settings.
5. If `./scripts/static-check.ps1` reports files that are not LF-normalized (older clones made with `core.autocrlf=true`), run `./scripts/normalize-eol.ps1` to renormalize line endings safely.

`./scripts/build.ps1 -TesseractDirectory C:\Approved\Tesseract` additionally creates the optional local Full OCR ZIP after verifying `tesseract.exe`, `tessdata\kor.traineddata`, and `tessdata\eng.traineddata`. The repository and Light installer never bundle or download an unofficial OCR binary. See [OCR packaging](docs/OCR_PACKAGING.md).

Release signing selects the code-signing certificate from the Windows certificate store by SHA-1 thumbprint (`CLIPOCR_SIGN_CERT_THUMBPRINT`) and requires an RFC 3161 timestamp server (`CLIPOCR_TIMESTAMP_SERVER`, for Certum `http://time.certum.pl`) using `signtool.exe` (`CLIPOCR_SIGNTOOL_PATH`). `publish.ps1` requires a valid RFC 3161 timestamped signature issued by the release CA (`CN=Certum Code Signing*`, override via `CLIPOCR_RELEASE_SIGNER_ISSUER`) and rejects self-signed or unsigned builds. Signed releases are built and verified in a unique stage before promotion, and previous official outputs are preserved in `build/release-history`.

---

## 💼 Practical Business Use Cases

- **Settlement and supporting document review**: Capture key areas from invoices, ERP screens, Excel sheets, and evidence files so approvers can verify details quickly.
- **Overseas email and document translation**: Translate selected text or use image translation for foreign-language attachments and scanned documents.
- **Multi-source comparison**: Keep ERP, Excel, emails, screenshots, and supporting documents visible at the same time for reconciliation or review.
- **Report preparation**: Keep reference images floating on top while drafting reports, emails, or internal explanations.
- **Meetings and training**: Capture a part of a manual, annotate it, minimize/restore it, and explain the process clearly.
- **Email attachment optimization**: Resize captured images before pasting them into emails or documents to reduce file size and improve readability.

---

## 📖 User Guide

✔ **Capture Window**: Capture a selected screen area and keep it as an always-on-top floating image.  
✔ **Annotation**: Add customizable outline boxes, highlights, arrows, numbered pins, text notes, and mosaic masking to captured images.  
✔ **Translation**: Translate selected text or use image translation workflows when working with foreign-language documents.  
✔ **Copy / Save / Resize**: Copy, save, resize, or reuse captured images based on app settings.  
✔ **Window Management**: Minimize, restore, align, resize, or close floating capture windows using shortcuts.

> Selected text translation and image translation use Google Translate services, so review sensitive company or personal information before sending it.

---

## ⌨️ Main Shortcuts

| Shortcut | Function |
|---------|----------|
| `Win + Drag` | Capture a screen area and keep it floating on top; automatic clipboard copy follows the General setting |
| `Win + Shift + Drag` | Extract text from the selected area with local OCR, without opening a floating window |
| `Win + CapsLock` | Translate selected text using the configured Google Translate workflow (always active; a hotkey chosen in Preferences is added alongside it, not substituted) |
| `Ctrl + Win + 0` inside an Outlook web mail body | Show a conservative attachment-free body and subject/header estimate in MB |
| Right-click on floating window | Open image translation, annotation, copy/save, and window management menu |
| Right-click → `Extract Text (Local OCR)` | Extract text locally and open a copyable result window; no translation consent or external upload is involved |
| `T` on floating window | Show or hide the mini toolbar (the choice is saved) |
| `Ctrl + Wheel`, `Alt + Wheel` over floating window | Zoom 50–200%, adjust opacity 30–100% |
| Double-click on floating window | Minimize or restore the floating image |
| `Ctrl + C` on floating window | Copy the floating image |
| `Ctrl + 0` on floating window | Save Original Size as the default and immediately copy the current image at its original dimensions |
| `Ctrl + 1` through `Ctrl + 7` on floating window | Set width from 400 to 1600 px and immediately copy the current image |
| `Ctrl + S` on floating window | Save a JPG or PNG to the configured folder using the current width, format, and quality settings |
| Right-click → `Image Quality & Size` | Choose PNG or a JPG 90/80/70 preset and remember the last selection across restarts |
| `Shift + Drag`, `Ctrl + Drag`, `Alt + Drag`, `Shift + Alt + Drag`, `Ctrl + Alt + Click`, `Shift + Ctrl + Click`, `Ctrl + Z`, `Ctrl + Y` on floating window | Box outline, yellow highlight, green highlight, arrow, auto-incrementing number pin, text markup, undo, redo (customize colors, line width, pin size, and text size in Settings → `Edit Tools`) |
| Right-click menu → Arrow / Number Pin / Mosaic | Draw a directional arrow, stamp auto-incrementing numbered pins, or pixelate an area to mask sensitive information |
| `Esc` on floating window | Cancel the current drag or release the active drawing tool; when idle, close the current window |
| `Ctrl + ↑`, `Ctrl + ↓`, `Ctrl + ←`, `Ctrl + Esc` on floating window | Minimize all, restore all, cascade all (each press moves to the next monitor), close all |

---

## ⚙️ Settings Storage & Updates

ClipOCR-Pro stores per-user configuration data in an INI file inside its `UserSetting` subfolder (legacy values under `HKCU\Software\ScreenClipTool` are migrated automatically on first launch).

```text
%LOCALAPPDATA%\Programs\ClipOCR\UserSetting\config.ini
```

Current settings include clipboard image size, automatic clipboard copy, file-save preset, floating window border and separate copied/saved image border (color and thickness each), mini toolbar visibility, freeze screen on capture, `Edit Tools` annotation styles (unified/per-tool colors, line width, pin radius, text size and bold), save folder, translation options, local OCR engine/languages, UI language, and the one-time translation consent flag. Auto OCR defaults to `ko-KR,en-US`: when Korean is primary it tries local RapidOCR PP-OCRv5 → Windows OCR → portable Tesseract → remaining fallback languages; for other primary languages it tries Windows OCR → portable Tesseract → RapidOCR → remaining fallback languages. App-local settings always take precedence over managed Suite defaults.

When an administrator enables the optional `PL_Suite\ClipOCR` integration, ClipOCR-Pro can read managed defaults for capture behavior and the explicit `Ctrl + S` save folder. Existing values under the app-owned path above always win, and the Suite registry is never written by the app. Translation consent remains app-local. Managed folders are never used to save captures automatically.

Opening the About tab checks the latest GitHub release. `Download & Update` is enabled only when a newer version exists. When clicked, running from source or a release with no downloadable Setup/EXE asset carrying GitHub verification metadata opens the release page instead. Otherwise, after confirmation, the compiled app downloads the selected asset (preferring a verifiable Setup installer and falling back to a verifiable standalone EXE) to a staging folder and always verifies its size and SHA-256 digest (comparing embedded version when readable for Setup, and requiring a matching embedded version for standalone EXE); if post-download verification fails, it shows an error without installing. On success, Setup updates launch the verified installer and exit, while standalone EXE updates replace the executable via the update helper and restart. Save or copy any open capture windows first. Unhandled runtime errors are appended to `%TEMP%\ClipOCR-Pro\error.log` (rolled over at 256 KB; message, source location, and call stack only) so they can be attached to a support request.

Every push and pull request runs repository policy checks and the Windows build workflow with checksum-pinned official AutoHotkey and Ahk2Exe tools. CI publishes test artifacts only; it has no release permission.

Standard installation layout:

```text
Standard Installer:
%LOCALAPPDATA%\Programs\ClipOCR\ClipOCR-Pro.exe
%LOCALAPPDATA%\Programs\ClipOCR\UserSetting\config.ini

Optional Local Full OCR Package (beside ClipOCR-Pro.exe):
ocr\tesseract.exe
ocr\tessdata\kor.traineddata
ocr\tessdata\eng.traineddata
```

If a team needs shared defaults, deploy the separate `PL_Suite` registry contract according to company policy. Do not copy personal consent or runtime data into the managed defaults.

---

## 🔐 Security & Privacy

- ClipOCR-Pro runs locally on Windows.
- Local OCR input and output stay on the PC. Windows OCR requires a matching installed Windows language; the optional local Full OCR package provides an approved `kor+eng` portable Tesseract fallback for locked-down English Windows PCs.
- Local capture, annotation, copy, save, and resize actions are handled on the user's PC.
- Outlook web mail estimates are calculated only from the local clipboard and do not send message content externally. Actual sent size may differ.
- When translation features are used, selected text or images may be processed through external translation services such as Google Translate, depending on the configured workflow.
- Before the first translation, a one-time consent notice is shown so users can confirm that no sensitive data is being sent to an external service.
- The app downloads no external images at runtime: the GitHub icon is bundled inside the executable and the support link uses plain text — safe on restricted corporate networks.
- The Mosaic annotation tool can pixelate account numbers, names, or other sensitive areas before a capture is shared.
- Avoid translating or storing passwords, API keys, personal credentials, confidential financial data, or highly sensitive documents through external services.
- Review exported settings before distributing them to colleagues, especially if they contain workflow-specific values.

---

## 👨‍💼 Project Background

I am **not a professional developer, but a finance practitioner working with real business operations.**

I started this project to reduce repetitive office tasks such as screen capture, selected text translation, document organization, and information sharing. What began as a small automation script gradually evolved into a practical productivity tool for real office workflows.

ClipOCR-Pro reflects a hands-on approach: identify repetitive work, automate the practical pain points, and make the result simple enough for non-developers to use.

---

## 💻 Environment & License

- **Environment**: Windows 10 / 11 (installed via Setup executable, or run from source with AutoHotkey v2)
- **macOS**: Not supported
- **License**: MIT License. Includes GDI+ wrapper by Tariq Porter (tic).

---

## ☕ Support This Project

If this tool has helped reduce repetitive work or improved your productivity, your support is a great motivation for creating more practical office automation tools.

<p align="center">
  <a href="https://www.buymeacoffee.com/KBPark_Bob">
    <img
      src="https://cdn.buymeacoffee.com/buttons/v2/default-yellow.png"
      width="220"
      alt="Buy Me A Coffee">
  </a>
</p>

User settings backup & restore: [User Data Guide](docs/USER_DATA.md) · [Manage-UserData.ps1](scripts/Manage-UserData.ps1) · Architecture & code map: [CODE_MAP](docs/CODE_MAP.md)
