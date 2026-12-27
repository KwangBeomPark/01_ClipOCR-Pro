*다른 언어로 읽기: [English](README.md), [한국어](README.ko.md), [Polski](README.pl.md)*

# 📸 ClipOCR-Pro: 업무 증빙 캡처, 다국어 OCR 및 실무 번역 지원 도구

**[📘 사용법 한 장으로 보기](#한-장-사용법)** · **[🎬 1분 영상 보기](#사용-모습-보기)** · **[⬇️ 매뉴얼 PPT 받기](https://raw.githubusercontent.com/KwangBeomPark/01_ClipOCR-Pro/main/docs/manual/ClipOCR-Pro_Manual.ko.pptx)**

<p align="center">
  <img src="./assets/clipocr_infographic.svg" width="950" alt="ClipOCR-Pro 아키텍처 및 핵심 성능 파이프라인 인포그래픽">
</p>

> **실무 증빙 캡처 편의 · 온디바이스 텍스트 추출 · 다국어(한/영/폴) 즉시 번역 지원**

**ClipOCR-Pro**는 사내 업무 증빙 확인, 시스템 화면 비교·대사, 업무 가이드 작성 등 사무직 팀원들의 일상 오퍼레이션을 편리하게 개선하기 위해 개발된 실무 지원 도구입니다.

사무/재무 오퍼레이션 현장에서는 ERP 화면, 은행 전표, 스캔 영수증 등을 캡처하여 서로 대조하거나 설명해야 하는 일이 매우 잦습니다. ClipOCR-Pro는 화면 캡처 후 이미지 내 텍스트를 바로 인식(OCR)해 수기 입력 없이 재활용할 수 있게 돕고, 한국어·영어·폴란드어 등 다국어 환경에서 즉시 번역할 수 있는 기능을 제공하여 팀원들의 업무 편의성을 실질적으로 높여줍니다.

## 한 장 사용법

<p align="center">
  <a href="https://raw.githubusercontent.com/KwangBeomPark/01_ClipOCR-Pro/main/docs/manual/ClipOCR-Pro_Manual.ko.pptx"><img src="./docs/manual/manual.ko.png" width="926" alt="ClipOCR-Pro 한 장 사용법: 화면 캡처 Win+드래그, 바로 OCR Win+Shift+드래그, 텍스트 번역 Win+CapsLock, 이미지 번역은 우클릭 메뉴"></a>
</p>

*그림을 누르면 영상이 들어 있는 2장짜리 PowerPoint 파일(약 2.4MB)을 받습니다. 다른 언어:* [English](https://raw.githubusercontent.com/KwangBeomPark/01_ClipOCR-Pro/main/docs/manual/ClipOCR-Pro_Manual.en.pptx) · [Polski](https://raw.githubusercontent.com/KwangBeomPark/01_ClipOCR-Pro/main/docs/manual/ClipOCR-Pro_Manual.pl.pptx)

## 사용 모습 보기

<p align="center">
  <img src="./assets/clipocr-demo.ko.gif" width="926" alt="자막이 있는 ClipOCR-Pro 데모: 화면 캡처와 마킹, 여러 캡처 정렬, 바로 OCR, 이미지 번역, 텍스트 번역">
</p>

*예시 송장으로 녹화한 약 1분 영상이며, 기다리는 시간은 빠르게 돌렸습니다. OCR은 PC 안에서 처리되고, 번역을 실행할 때만 해당 이미지나 텍스트가 Google로 전송됩니다. Google 번역에서 브라우저가 클립보드 접근을 물으면 허용한 뒤 Ctrl+V를 한 번 더 누르세요. 그다음부터는 이미지가 자동으로 붙습니다.*

## 핵심 기능 요약

- **📸 화면 영역 캡처**: 원하는 화면 영역을 단축키로 캡처하고 항상 위에 떠 있는 참고 이미지로 활용합니다.
- **❄️ 캡처 시 화면 정지**: 드래그를 시작하는 순간 화면을 정지시켜 움직이는 내용도 보이는 그대로 캡처합니다. 기본으로 켜져 있으며 `설정 → General`에서 끌 수 있습니다.
- **🖍️ 빠른 주석 표시 및 Edit Tools**: 캡처 이미지에 테두리 박스, 형광펜, 안티앨리어싱 화살표, 번호 핀, 텍스트 주석, 모자이크(민감정보 가리기)를 추가할 수 있습니다. `설정 → Edit Tools` 탭에서 일괄/개별 색상, 선 굵기, 번호 핀 반지름, 텍스트 크기·굵기를 실시간 미리보기와 함께 조정할 수 있습니다.
- **🧰 미니 툴바**: 활성 캡처 창 아래의 툴바에서 OCR, 그리기 도구 7종, 실행 취소/다시 실행, 복사를 클릭 한 번으로 사용합니다. 그리기 도구는 다시 클릭하거나 `Esc`를 누를 때까지 유지되며, 툴바는 `T` 키로 켜고 끕니다.
- **🌐 선택 텍스트 번역**: 선택한 텍스트를 설정된 번역 워크플로우로 빠르게 번역합니다.
- **🖼️ 이미지 번역 워크플로우**: 메일 첨부 이미지, 스캔 문서, 해외 증빙을 Google 이미지 번역 방식으로 확인할 수 있습니다.
- **🔤 로컬 OCR**: 캡처 이미지를 외부로 전송하지 않고 글자를 추출합니다. Auto 모드는 한국어는 로컬 오프라인 RapidOCR PP-OCRv5(설치 시), 폴란드어·영어 등 기타 언어와 폴백은 Windows OCR을 우선 사용하며 필요 시 포터블 Tesseract로 보완하고, 결과 팝업에서 OCR 언어를 전환해 즉시 재인식할 수 있습니다. `Win + Shift + Drag`를 쓰면 플로팅 창 없이 바로 텍스트를 추출합니다.
- **📐 이미지 리사이즈 및 복사**: 캡처 이미지를 설정한 가로 400~1600px에 맞춘 뒤 문서, 이메일, 보고서에 붙여 넣을 수 있습니다.
- **📧 Outlook 웹메일 용량 추정**: 작성 본문의 클립보드 데이터에 제목·헤더·인코딩 여유분을 더해 첨부 제외 예상 크기를 MB로 표시합니다.
- **🖥️ 다중 모니터 지원**: 여러 모니터를 사용하는 사무 환경에서도 캡처와 플로팅 창을 활용할 수 있습니다.

---

## 🚀 다운로드 및 설치 방법

**ClipOCR-Pro**는 복잡한 압축 해제 없이 더블 클릭으로 바로 설치되는 **원클릭 인스톨러**로 배포됩니다.

### 📥 일반 사용자용 원클릭 다운로드 및 설치

1. 깃허브 화면 우측의 **[Releases](https://github.com/KwangBeomPark/01_ClipOCR-Pro/releases)** 탭으로 이동합니다.
2. 현재 릴리즈의 설치 파일 **`App01_ClipOCR-Pro_Setup_vX.Y.Z.exe`**를 다운로드합니다. (이전 게시본의 파일명은 보존되며, 선택적 관리자용 Full OCR ZIP은 별도의 로컬/사내 패키지로 유지됩니다.)
3. 다운로드한 설치 파일을 실행하여 설치를 완료합니다. (기본 설치 경로: `%LOCALAPPDATA%\Programs\ClipOCR`, 관리자 UAC 권한 불필요)
4. 시작 메뉴 바로가기가 자동 생성되며(바탕화면 바로가기는 설치 중 선택 가능), Windows 시스템 트레이에 아이콘이 표시되어 바로 사용할 수 있습니다.

아직 릴리즈 파일이 등록되지 않은 경우, AutoHotkey v2로 소스 코드를 직접 실행하거나 빌드해 주세요.

### 🛠️ 파워 유저 및 개발자용 커스텀 빌드

1. Ahk2Exe가 포함된 [AutoHotkey v2](https://www.autohotkey.com/)를 설치합니다(Setup 설치 파일 생성 시 Inno Setup 6 포함).
2. 이 저장소를 Clone하고 필요한 소스를 수정합니다.
3. `./scripts/build.ps1`을 실행합니다. 소스와 컴파일 EXE 자체 진단 후 `dist/`에 설치 파일, SHA-256 목록, 빌드 매니페스트를 만듭니다. 이 명령은 커밋·푸시·태그·릴리즈를 수행하지 않습니다. Windows Smart App Control이 켜진 PC에서는 신뢰된 CA로 서명되지 않은 새 실행 파일이 컴파일 진단을 실행할 수 없으므로, 로컬 무서명 개발 빌드는 `-CertificateThumbprint '' -CertificatePath '' -SkipCompiledHealthCheck`를 지정하세요(`publish.ps1`은 그런 빌드를 거부합니다). 로컬 출력은 `build/`, `dist/`, `out/`으로 제한됩니다.
4. 유지관리자는 깨끗한 `main` 브랜치에서 `./scripts/release.ps1`으로 검증·Certum 서명된 로컬 배포본을 먼저 준비하고, 검수된 커밋을 별도로 푸시한 뒤 `./scripts/publish.ps1`로 기존 서명 배포본을 검증·게시합니다(`publish.ps1`은 재빌드·재서명·커밋·푸시를 수행하지 않습니다). 게시 전에는 신규 설치, 실행 중 업그레이드, 실행 파일 잠금 시 교체 전 중단(기존 앱·설정 보존), 제거 후 사용자 설정 보존을 확인합니다.
5. `./scripts/static-check.ps1`이 LF로 정규화되지 않은 파일을 보고하면(`core.autocrlf=true`로 만든 오래된 클론) `./scripts/normalize-eol.ps1`을 실행해 줄바꿈을 안전하게 정규화하세요.

`./scripts/build.ps1 -TesseractDirectory C:\Approved\Tesseract`를 실행하면 `tesseract.exe`, `tessdata\kor.traineddata`, `tessdata\eng.traineddata`를 검증한 뒤 선택적 로컬 Full OCR ZIP도 만듭니다. 저장소와 Light 설치본은 출처가 검증되지 않은 OCR 실행 파일을 내려받거나 포함하지 않습니다. 자세한 내용은 [OCR 패키징 안내](docs/OCR_PACKAGING.md)를 참고하세요.

릴리즈 서명은 Windows 인증서 저장소의 코드서명 인증서를 SHA-1 지문(`CLIPOCR_SIGN_CERT_THUMBPRINT`)으로 선택하며, Windows SDK의 `signtool.exe`(`CLIPOCR_SIGNTOOL_PATH`)와 RFC 3161 타임스탬프 서버(`CLIPOCR_TIMESTAMP_SERVER`, Certum은 `http://time.certum.pl`)가 필수입니다. `publish.ps1`은 릴리즈 CA(`CN=Certum Code Signing*`, `CLIPOCR_RELEASE_SIGNER_ISSUER`로 변경 가능)가 발급한 유효한 RFC 3161 타임스탬프 서명을 요구하며, 자체 서명·미서명 빌드를 거부합니다. 서명 릴리즈는 고유한 스테이징에서 검증된 뒤 공식 반영되며 이전 공식 배포본은 `build/release-history`에 보존됩니다.

---

## 💼 실제 업무 활용 예시

- **정산 및 증빙 검토**: Invoice, ERP 화면, Excel 자료, 증빙 파일의 핵심 영역을 캡처해 승인자가 빠르게 확인할 수 있게 합니다.
- **해외 메일 및 문서 번역**: 외국어 메일, 첨부 이미지, 스캔 문서에서 선택 텍스트 번역 또는 이미지 번역을 활용합니다.
- **다중 자료 비교**: ERP, Excel, 이메일, 스크린샷, 증빙 문서를 동시에 띄워 정산·검토·대사 업무에 활용합니다.
- **보고서 작성 보조**: 참고 이미지를 항상 위에 띄운 상태로 보고서, 이메일, 내부 설명 자료를 작성합니다.
- **회의 및 교육 자료 설명**: 매뉴얼 일부를 캡처하고, 주석을 표시한 뒤 최소화/복원하면서 업무 절차를 설명합니다.
- **이메일 첨부 최적화**: 캡처 이미지를 리사이즈한 뒤 이메일이나 문서에 붙여 넣어 파일 용량과 가독성을 관리합니다.

---

## 📖 사용자 매뉴얼

✔ **Capture Window**: 선택한 화면 영역을 캡처하고 항상 위에 떠 있는 이미지로 유지  
✔ **Annotation**: 테두리 박스, 형광펜, 화살표, 번호 핀, 텍스트 주석, 모자이크(민감정보 가리기) 추가 (`Edit Tools`에서 색상·크기 조정)  
✔ **Translation**: 선택 텍스트 번역 및 외국어 이미지 번역 워크플로우 활용  
✔ **Copy / Save / Resize**: 앱 설정값에 따라 캡처 이미지를 복사, 저장, 리사이즈  
✔ **Window Management**: 단축키로 플로팅 창 최소화, 복원, 정렬, 크기 조정, 전체 닫기 수행

> 선택 텍스트 번역과 이미지 번역은 Google 번역 서비스를 사용하므로, 민감한 회사 정보나 개인정보는 전송 전에 확인해 주세요.

---

## ⌨️ 주요 단축키

| 단축키 | 기능 |
|--------|------|
| `Win + Drag` | 화면 영역 캡처 후 항상 위에 플로팅하며, 자동 클립보드 복사는 General 설정을 따름 |
| `Win + Shift + Drag` | 플로팅 창을 띄우지 않고 선택 영역의 텍스트를 로컬 OCR로 바로 추출 |
| `Win + CapsLock` | 선택한 텍스트를 설정된 Google 번역 워크플로우로 번역 (항상 활성화되며, 설정에서 고른 단축키는 대체가 아니라 추가로 등록됨) |
| Outlook 웹메일 본문에서 `Ctrl + Win + 0` | 본문과 제목·헤더를 포함한 첨부 제외 보수적 예상 크기를 MB로 표시 |
| 플로팅 창에서 마우스 오른쪽 클릭 | 이미지 번역, 주석, 복사/저장, 창 관리 메뉴 열기 |
| 우클릭 → `Extract Text (Local OCR)` | 이미지를 외부로 보내지 않고 텍스트를 추출해 복사 가능한 결과 창으로 표시 |
| 플로팅 창에서 `T` | 미니 툴바 표시/숨기기 (선택 상태 저장) |
| 플로팅 창 위에서 `Ctrl + 휠`, `Alt + 휠` | 확대·축소 50~200%, 투명도 30~100% 조절 |
| 플로팅 창에서 더블 클릭 | 플로팅 이미지 최소화 또는 복원 |
| 플로팅 창에서 `Ctrl + C` | 플로팅 이미지 복사 |
| 플로팅 창에서 `Ctrl + 0` | Original Size를 기본값으로 저장하고 현재 이미지를 원본 크기로 즉시 복사 |
| 플로팅 창에서 `Ctrl + 1`~`Ctrl + 7` | 가로 400~1600px로 설정하고 현재 이미지를 즉시 복사 |
| 플로팅 창에서 `Ctrl + S` | 현재 가로폭·형식·품질 설정을 적용해 설정한 폴더에 JPG 또는 PNG 저장 (기본: 바탕화면) |
| 우클릭 메뉴 → `Image Quality & Size` | PNG 또는 JPG 90/80/70 프리셋을 선택하고 다음 실행에도 마지막 선택 유지 |
| 플로팅 창에서 `Shift + Drag`, `Ctrl + Drag`, `Alt + Drag`, `Shift + Alt + Drag`, `Ctrl + Alt + Click`, `Shift + Ctrl + Click`, `Ctrl + Z`, `Ctrl + Y` | 테두리 박스, 노란 형광펜, 초록 형광펜, 화살표, 자동 증가 번호 핀, 텍스트 주석, 실행 취소, 다시 실행 (`설정 → Edit Tools`에서 색상·선 굵기·핀 크기·글꼴 크기 조정) |
| 우클릭 메뉴 → Arrow / Number Pin / Mosaic | 드래그 방향 화살표, 자동 증가 번호 핀, 드래그 영역 모자이크(민감정보 가리기) |
| 플로팅 창에서 `Esc` | 드래그 취소 또는 활성 그리기 도구 해제, 대기 상태에서는 현재 창 닫기 |
| 플로팅 창에서 `Ctrl + ↑`, `Ctrl + ↓`, `Ctrl + ←`, `Ctrl + Esc` | 전체 최소화, 전체 복원, 전체 계단식 정렬(누를 때마다 다음 모니터로 이동), 전체 닫기 |

---

## ⚙️ 설정 저장 방식 및 업데이트

ClipOCR-Pro 설정값은 설치 폴더의 `UserSetting` 하위 폴더 내 INI 파일에 저장됩니다(기존 `HKCU\Software\ScreenClipTool` 레지스트리 값은 최초 실행 시 자동 마이그레이션됨).

```text
%LOCALAPPDATA%\Programs\ClipOCR\UserSetting\config.ini
```

현재 저장되는 주요 값은 클립보드 이미지 크기, 새 캡처 자동 복사, 파일 저장 프리셋, 플로팅 창 테두리와 별도의 복사/저장 이미지 테두리(각각 색상·두께), 미니 툴바 표시 여부, 캡처 시 화면 정지 여부, `Edit Tools` 주석 스타일(일괄/개별 색상, 선 굵기, 번호 핀 반지름, 텍스트 크기·굵기), 저장 폴더, 번역 옵션, 로컬 OCR 엔진/언어, UI 언어, 번역 최초 1회 동의 여부입니다. OCR 기본값은 `Auto`, `ko-KR,en-US`이며 한국어 1차 요청 시 로컬 RapidOCR PP-OCRv5 → Windows OCR → 포터블 Tesseract → 다른 요청 Windows 언어 순으로, 그 외 언어는 Windows OCR → 포터블 Tesseract → RapidOCR → 다른 요청 Windows 언어 순으로 시도합니다. 앱 로컬 설정은 관리형 Suite 기본값보다 항상 우선합니다.

관리자가 선택형 `PL_Suite\ClipOCR` 연동을 활성화하면 캡처 동작과 사용자가 `Ctrl + S`로 명시 저장할 때의 기본 폴더를 중앙값에서 읽을 수 있습니다. 위 앱 전용 경로에 기존 값이 있으면 항상 우선하며, 앱은 Suite 레지스트리에 쓰지 않습니다. 번역 동의는 계속 앱 전용 경로에만 남고 중앙 폴더로 캡처를 자동 저장하지 않습니다.

설정창 About 탭을 열면 GitHub 최신 릴리즈를 확인합니다. 새 버전이 있을 때만 `Download & Update` 버튼이 활성화됩니다. 버튼을 눌렀을 때 소스 실행 중이거나 GitHub 검증 메타데이터(크기·SHA-256)를 갖춘 다운로드 가능한 Setup/EXE 자산이 없으면 릴리즈 페이지를 엽니다. 검증 가능한 자산(Setup 우선, 조건 미충족 시 단독 EXE 후보 확인)이 있으면 사용자 확인 후 임시 폴더에 다운로드해 크기와 SHA-256 해시를 항상 검증하며(Setup은 내장 버전을 읽을 수 있을 때 비교, 단독 EXE는 내장 버전 일치 필수), 다운로드 후 검증에 실패하면 설치하지 않고 오류를 표시합니다. 검증을 통과하면 Setup 자산은 설치 프로그램을 실행하고 앱을 종료하며, 단독 EXE 자산은 업데이트 헬퍼로 교체·재실행합니다. 업데이트 전에는 열려 있는 캡처 창을 저장하거나 복사해야 합니다. 처리되지 않은 런타임 오류는 `%TEMP%\ClipOCR-Pro\error.log`에 기록되어(256 KB에서 교체, 메시지·소스 위치·호출 스택만 포함) 지원 요청 시 첨부할 수 있습니다.

모든 push와 pull request는 저장소 정책 검사와 해시가 고정된 공식 AutoHotkey/Ahk2Exe 도구로 Windows 빌드를 수행합니다. CI는 시험 산출물만 제공하며 릴리즈 쓰기 권한은 없습니다.

표준 설치 구조:

```text
표준 인스톨러 설치:
%LOCALAPPDATA%\Programs\ClipOCR\ClipOCR-Pro.exe
%LOCALAPPDATA%\Programs\ClipOCR\UserSetting\config.ini

선택적 로컬 Full OCR 패키지 (ClipOCR-Pro.exe 옆):
ocr\tesseract.exe
ocr\tessdata\kor.traineddata
ocr\tessdata\eng.traineddata
```

팀 단위 공통 기본값은 별도의 `PL_Suite` 레지스트리 계약으로 배포합니다. 개인 번역 동의나 실행 중 데이터는 중앙 기본값에 포함하지 않습니다.

---

## 🔐 보안 및 개인정보

- ClipOCR-Pro는 Windows 로컬 환경에서 실행됩니다.
- 로컬 OCR의 입력 이미지와 결과는 PC 밖으로 전송되지 않습니다. Windows OCR은 해당 Windows 언어가 설치되어 있어야 하며, 선택적 로컬 Full OCR 패키지는 한글 팩 설치가 제한된 영문 Windows PC를 위해 승인된 `kor+eng` 포터블 Tesseract 대체 엔진을 제공합니다.
- 로컬 캡처, 주석 표시, 복사, 저장, 리사이즈 기능은 사용자 PC에서 처리됩니다.
- Outlook 웹메일 용량 추정은 로컬 클립보드에서만 계산하며 메일 내용을 외부로 전송하지 않습니다. 실제 발송 크기와는 차이가 있을 수 있습니다.
- 번역 기능을 사용할 경우, 설정된 방식에 따라 선택 텍스트나 이미지가 Google Translate 등 외부 번역 서비스에서 처리될 수 있습니다.
- 번역 최초 사용 시 외부 서비스 전송에 대한 동의 안내가 1회 표시되어, 민감정보가 포함되지 않았는지 먼저 확인할 수 있습니다.
- 실행 중 외부 이미지를 다운로드하지 않습니다. GitHub 아이콘은 실행 파일에 내장되어 있으며 후원 안내는 텍스트 링크로 표시되어 회사 보안망 환경에서도 안전합니다.
- 모자이크 주석 도구로 계좌번호, 이름 등 민감한 영역을 공유 전에 픽셀 처리할 수 있습니다.
- 비밀번호, API Key, 개인 인증정보, 민감한 재무 데이터, 고도의 기밀 문서는 외부 번역 서비스에 입력하지 않는 것을 권장합니다.
- 설정 파일을 동료에게 공유하기 전에 업무 특화 경로 등 민감한 값이 포함되어 있는지 검토하세요.

---

## 👨‍💼 개발 배경

저는 **전문 개발자가 아니라, 재무 부서에서 실제 업무를 수행하는 실무자**입니다.

반복적인 화면 캡처, 선택 텍스트 번역, 문서 정리, 정보 공유 업무를 줄이기 위해 이 프로젝트를 시작했습니다. 작은 자동화 스크립트로 출발했지만, 실제 업무 흐름에 맞춰 점차 실무 중심 생산성 도구로 발전했습니다.

ClipOCR-Pro는 반복 업무를 직접 찾아내고, 실무 병목을 자동화하며, 비개발자도 쉽게 사용할 수 있도록 만드는 것을 목표로 합니다.

---

## 💻 환경 및 라이선스

- **지원 환경**: Windows 10 / 11 (Setup 인스톨러 설치 또는 AutoHotkey v2 소스 실행)
- **macOS**: 미지원
- **라이선스**: MIT License. GDI+ wrapper by Tariq Porter (tic)을 포함합니다.

---

## ☕ 커피 한잔으로 응원하기

이 도구가 반복 업무를 줄이거나 업무 효율 향상에 도움이 되었다면, 보내주시는 응원은 더 실용적인 오피스 자동화 도구를 만드는 데 큰 힘이 됩니다.

<p align="center">
  <a href="https://www.buymeacoffee.com/KBPark_Bob">
    <img
      src="https://cdn.buymeacoffee.com/buttons/v2/default-yellow.png"
      width="220"
      alt="Buy Me A Coffee">
  </a>
</p>

설정 위치·전체 백업·새 폴더 복원: [사용자 자료](docs/USER_DATA.md) · [관리 도구](scripts/Manage-UserData.ps1) · 공개 구조·대표 흐름: [CODE_MAP](docs/CODE_MAP.md)
