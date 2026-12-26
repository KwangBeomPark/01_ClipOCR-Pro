# ClipOCR-Pro 공개 코드 지도

이 문서는 공개 저장소에서 공유하는 구조·대표 흐름입니다. 개인 작업 환경을 담은 로컬 `AI_CODE_MAP.md`는 별도로 유지합니다.

| 역할 | 위치와 대표 흐름 |
|---|---|
| 시작·캡처·창·업데이트 | `src/ClipOCR-Pro.ahk`: `--health-check`(설정 이관 전 조기 종료) / `--ocr-file`(설정 로드 후 트레이·단축키 전 종료) / 일반 실행(설정 이관 → 전역 상태·단축키 등록 → 화면 정지 스냅샷·영역 캡처(`SelectArea`) 또는 즉시 OCR(`InstantOcrCapture`) → 플로팅 창·미니 툴바·메뉴·OCR 결과 팝업 → 복사/저장 이미지 테두리 합성(`CreateOutputBitmap`) → GitHub 업데이트·시작프로그램) |
| 클립보드 안전 | `src/ClipboardSafety.ahk`: 클립보드 락·백업/복원·소유자 호환성 검증·Outlook 웹메일 용량 추정·무손실 PNG+DIB 기록 |
| 주석·Edit Tools | `src/AnnotationTools.ahk`: 드래그 미리보기·AltGr 안전 보조키 판정·주석(박스/형광펜/화살표/번호 핀/텍스트/모자이크) 렌더링·`Edit Tools` 색상/WCAG/INI 저장 |
| 번역 서비스 | `src/TranslateService.ahk`: 선택 텍스트·이미지 Google 번역 요청/폴링·최초 동의·언어/단축키 옵션·번역 결과 팝업 |
| 설정 대시보드 | `src/DashboardDialog.ahk`: `Preferences & About` 탭 전환·입력 검증·설정 저장(`Edit Tools` 실시간 미리보기 포함) |
| 다국어 UI·매뉴얼 | `src/ManualTexts.ahk`: 런타임 UI 문자열 테이블(`UIText`), 매뉴얼 창 및 6개 언어 매뉴얼 텍스트 |
| OCR | `src/OcrService.ahk`: OCR 엔진(Auto/RapidOCR/Windows/Tesseract)·언어 선택 → 캡처 이미지 인식 → 결과 반환 |
| 설정·우선순위 | `src/SettingsManager.ahk`: `UserSetting/config.ini`(`[General]`/`[Image]`/`[Translation]`/`[OCR]`/`[Annotation]`) 우선 → 누락된 레지스트리 값 1회 복사 |
| 안전한 저장 | `src/AtomicSettings.ahk`: 같은 폴더의 임시 파일 검증 → FlushFileBuffers → 원자적 교체, 실패하면 원본 유지 |
| 공통 설정 | `src/SuiteRegistry.ahk`: 앱 설정이 없는 경우 관리형 `PL_Suite` 공통 기본값 확인(읽기 전용) |
| 자체 검증 | `src/HealthCheck.ahk`, `tests/AtomicSettingsTests.ahk`, `tests/Test-ReleaseSafety.ps1`, `tests/Test-PublishOrchestration.ps1`, `tests/Test-FullOcrPackaging.ps1`, `scripts/static-check.ps1` |
| 빌드·배포 | `scripts/build.ps1`, `scripts/release.ps1`, `scripts/publish.ps1`, `scripts/ReleaseSafety.ps1`, `scripts/sign-inno-component.ps1`(Setup 내부 엔진·제거 프로그램 서명), `scripts/sign_release.ps1`(`release.ps1` 호환 진입점), `installer/setup.iss` |
| 릴리즈 노트 | `docs/release-notes/vX.Y.Z.md`: 비어 있지 않은 앞 3줄을 `publish.ps1`이 GitHub Release 본문에 사용(v1.7.6부터; 파일이 없으면 최근 커밋 제목 사용) |

활성 설정은 실행 파일 또는 소스 진입점 옆 `UserSetting/config.ini`입니다. 기본 설치 경로는 `%LOCALAPPDATA%/Programs/ClipOCR`이며 관리자 권한(UAC) 없이 설치됩니다. 기존 레지스트리는 삭제하지 않습니다. `SafeWriteLocalSetting`과 호환용 `SafeRegWriteString`은 저장 실패 시 `false`를 반환하고 원본 파일을 보존합니다. 초기 이관 실패는 예외로 전달합니다.

오류 로그·OCR 임시는 `%TEMP%/ClipOCR-Pro`에 있으며, 사용자 지정 캡처 폴더와 외부 RapidOCR/Tesseract 런타임은 `UserSetting` 백업 밖에 있습니다. 자세한 백업·복원 절차는 [사용자 자료 안내](USER_DATA.md)와 [관리 도구](../scripts/Manage-UserData.ps1), 선택적 로컬 OCR 패키징은 [OCR 패키징 안내](OCR_PACKAGING.md)를 참고하세요.
