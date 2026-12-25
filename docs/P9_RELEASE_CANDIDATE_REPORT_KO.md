# Timey Rider P9 Release Candidate 확정 보고서

2026-12-25 KST · 첫 정식 출시 `1.0.0` · 검증한 로컬 빌드 `1.0.0+2` · Closeout RC 소스 `1.0.0+4`

| 판정 | 결과 | 근거 |
| --- | --- | --- |
| **RC 소스 커밋** | **완료** | 제품 소유자가 기존 P9 결과를 승인했다. CD-02와 버전 `1.0.0+4`를 `8f4ea9d`에 커밋했다. |
| **RC 태그 및 iOS 배포 빌드** | **보류** | 필수 실기기 수락 기록, 배포 권리 및 기존 iOS IAP의 미지급·오지급 수락 근거가 남았다. 배포 서명 경로도 확인이 필요하다. |
| **TestFlight 업로드 준비** | **NO-GO** | 게이트 수락과 배포 서명 IPA가 필요하다. Android AAB는 별도 트랙이다. TestFlight Smoke는 승인된 내부 업로드 이후에 수행한다. |

## 1. 출시 후보 기준선

- 최초 P9 검증 시작 시 브랜치는 `main`이며 로컬 추적 참조 `origin/main`과 같은 HEAD였다. HEAD는 `f2d1ded6fb3500651f57a5682082c6629c2e95fe`, Git 트리는 `1f8b353ba195a8cdf95dc5c292c9561561647900`이다. staged 0개, unstaged 2개, untracked 214개였다. 미추적은 사전 출시 문서 4개, `docs/` 문서·증거 144개, `asset_sources/` 스크린샷 관련 64개, iOS Sandbox scheme과 macOS Pod 잠금 파일 각 1개다.
- **P9 검증 소스**는 HEAD에 `lib/main.dart`의 현행 CD-02 활성화 변경만 더한 격리 스냅샷이다. 추적 파일을 `git archive HEAD`로 추출하고 해당 파일을 원 작업 트리에서 복사했다. 변경은 모바일 Release에서 `unifiedAppForLaunch`가 호출되게 하고 Web Release에는 기존 진입을 유지한다. 보관된 활성화 패치와 일치한다. [CD-02 활성화 패치](unification/REL_01_CD_02_ACTIVATION.patch)
- `git diff --binary HEAD -- lib/main.dart` SHA-256은 `b8f5e8cf367ab86980bcb5c7b786eb89a63383b4aeac050aaaf29fd2b104f07e`이다. 반영한 `lib/main.dart`의 SHA-256은 `53fe59f341401bcf9eec337d70f1eec2c2e7886bb153e2341a3ab819ec92556e`이다. 최초 P9 시작 시 두 파일을 합한 전체 로컬 diff SHA-256은 `7a2f4588445b5c229e31150baa6b8d5f1e6205749e83070034b36fc10d0dd933`이다.
- `lib/services/vehicle_pack_purchase_controller.dart`의 로컬 변경은 `IAP_SANDBOX_DIAGNOSTICS=true`에서 구매 이벤트·권한 저장·거래 완료·복원 결과를 출력하는 진단이다. HEAD 대비 분기, 상품 ID, 지급 조건의 변경은 없다. 검증 소스는 이 파일의 HEAD 버전을 사용했다. 미추적 `Timey Rider Sandbox` scheme 및 기존 생성 파일 `ios/Flutter/Generated.xcconfig`의 진단 define도 격리 소스 입력에서 제외했다.
- iOS 스크린샷은 별도 Debug 캡처이고, Android 파일럿은 일반 Release APK로 시작 화면을 확인한 뒤 별도 Debug 테스트에서 구매 대역과 데이터로 캡처했다. 캡처 자료의 로컬 diff 지문은 변경 두 개가 포함된 최초 P9 작업 트리와 일치한다. 캡처 테스트와 데이터는 격리 Release 진입점 및 자산 경로에 없다. 두 자료 모두 기존 상태로 보존했다. [iOS 캡처 보고서](../outputs/app-store-screenshot-delta-2026-12-23/appstore_screenshots_delta/DELTA_CAPTURE_REPORT.md) · [Android 캡처 보고서](../outputs/googleplay_english_pilot/CAPTURE_REPORT.md)
- **RC 소스 커밋**은 `8f4ea9d00820d79261e80ee7edf9d5332037c966` (`main`), 부모 `f2d1ded6fb3500651f57a5682082c6629c2e95fe`, Git 트리 `de8b698e404e7000e2d5825e47f55399f5b6e7d8`이다. `lib/main.dart`와 `pubspec.yaml`만 선별해 커밋했다. P9 스냅샷의 추적 파일 1,494개를 대조했고 RC와 다른 내용은 `pubspec.yaml`의 `+2` → `+4` 한 줄뿐이다. 진단 코드·전용 scheme·캡처 설정 및 테스트 데이터는 RC 빌드 입력에서 제외했다. 기존 로컬 진단 변경과 미추적 파일은 보존했다. `v1.0.0-rc.1` 태그는 게이트 해소 후 이 커밋에 붙인다. 원격 push, 스토어 업로드 및 심사 제출은 별도 승인 대기다.

### Feature Freeze 이후 변경 및 기존 검증의 재사용

| 변경 또는 증거 | P9 적용 범위 |
| --- | --- |
| P8 Final, Delta Fix | 타이머·세션 복구, SQLite 저장·보상 정합성, 오디오 경합 및 기존 독립 리뷰 증거를 해당 실행 범위에서 승계한다. 이후 변경은 부팅, IAP, 라이더 UX·현지화 및 iOS 테스트 scheme에 집중돼 있다. 기기 수락이 열려 있던 항목은 아래에 유지한다. [P8 Final](unification/P8_FINAL_VERIFICATION_REPORT_KO.md) · [Delta Fix](P8_DELTA_FIX_REPORT_KO.md) |
| Feature Freeze Fix → `9a59d30` | Freeze 기준은 `e6e552cf557d260abf6fa8fc2c509f7505ca1902`와 보관 패치 SHA-256 `7c3603222d5d5bf97a4b5d19e6cc19ca6a873375d10509c4b86391ca4d4c4a6e`이다. 패치의 양 모드 라이더 화면과 두 테스트, 총 4개 결과 blob이 현재 HEAD와 모두 일치한다. FF-01~03에 대한 호스트 결과와 최종 독립 리뷰 범위를 승계한다. [Freeze Fix 보고서](FEATURE_FREEZE_FIX_REPORT_KO.md) · [최종 독립 리뷰](feature_freeze_fix_evidence/independent-review.md) |
| `81847e6`, `5e79a10` | IAP 권한 저장과 완료·복원 결과를 분리하고 IRV-01의 저장 재시도 복원 결과를 반영했다. 기존 구현 독립 리뷰의 일반 호스트 결과를 승계하고 이번 기본 전체 실행에서 IRV-01 이름이 붙은 시험 8건의 성공을 확인했다. 실제 스토어의 미완료·거절·복원 증거는 별도다. [출시 차단 수정 구현 리뷰](../PRE_RELEASE_BLOCKING_ISSUES_FIX_IMPLEMENTATION_REVIEW_KO.md) |
| `65d4278`, `46eeaae`, `f2d1ded` + CD-02 패치 | 일본어 홈 및 브라질 포르투갈어 문구, iOS Run의 StoreKit 참조 경로, Production 부팅 및 Daily 모드 전환 변경이다. P9 전체 스위트, 현지화 감사, Production 가드 및 iOS Release 빌드로 영향 범위를 검증했다. iOS Archive scheme의 구성은 Release다. |
| 기존 증거 무결성 | SHA-256 확인 결과 P8 Final 44/44, Delta 73/73, A07 8/8, Freeze Fix 75/75가 일치했다. 초기 Freeze 54건 중 현재 경로 52건이 일치했다. 이후 갱신된 수동표와 Backlog의 초기 버전은 Fix 증거 폴더의 `initial-manual.md`, `initial-backlog.md`에서 각각 원래 SHA-256과 일치했다. |

## 2. 기존 출시 게이트와 소유자 확인

| 게이트 | 상태와 필요한 확인 |
| --- | --- |
| P8·Feature Freeze 필수 실기기 | **수락 기록 대기**. Freeze 코드 승인과 최종 기기 검증 진입 GO를 승계한다. 실기기 D1~D9, 해당 D10, FZ1~FZ3는 표의 항목별 완료 기록 또는 명시적 범위 결정을 연결해야 한다. D7은 소유자의 Sandbox 증거에서 대응되는 스토어·케이스를 재사용할 수 있다. 이번 P9에서는 전체 실기기 매트릭스를 반복 실행하지 않았다. [최종 실기기 검증표](FINAL_MANUAL_VERIFICATION_CHECKLIST_KO.md) |
| CD-02 / REL-01 | **소유자 승인·커밋 완료**. 기본 모바일 Release에서 `TimeyRiderApp.production()`이 Daily 및 Mealtime 통합 진입점을 연다. 호스트 부팅·전환 검증과 이전 iOS Release AOT 컴파일, Android 시작 화면 증거를 승계한다. 서명 빌드의 R1·R2는 기존 Smoke 범위에 유지한다. [CD-02 명세](unification/P7_VERIFICATION_PLAN_KO.md) |
| A07 | **A07-3 제품 소유자 대체 수락**. 기존 100회 전환·GC·채널 해제 근거로 출시 게이트를 닫았다. 화면 밖 native decoder 해제 직접 계측은 미실행이며 차단에서 제외한다. 기존 계측에서 지속적인 리소스 누적이나 성능 저하는 확인되지 않았다. A07-1/2 기존 결과와 A07-4 1만 건 스트레스 실패의 비차단 판정을 승계한다. [A07 보고서](P8_A07_DEVICE_PERFORMANCE_REPORT_KO.md) |
| 에셋·음원 배포 권리 | **수락 대기**. 타이머 BGM은 라이선스 PDF·인증서가 있다. 실제 포함된 마커음은 기존 메타데이터에 허용으로 표기되어 있으나 제작자·원본명과 증빙이 비어 있다. 마커음을 포함한 출시 자산의 배포 근거와 필요한 고지에 제품 소유자 확인이 필요하다. [BGM 메타데이터](../assets/audio/timer_bgm/_licenses/timer_bgm_01/metadata.yaml) · [마커음 메타데이터](../assets/audio/marker/_licenses/marker_01/metadata.yaml) |
| 공유 프로필 충돌 | **위험 수락 기록 확인**. 2026-12-18 제품 소유자가 공유 프로필 동시 작성은 지원 범위 밖이라고 판단해 출시 위험을 수락했다. Freeze Fix와 독립 리뷰의 미해결 관측을 유지하고 기존 Backlog로 승계한다. [위험 수락 기록](FEATURE_FREEZE_FIX_REPORT_KO.md#편집-화면-밖의-공유-프로필-갱신--제품-소유자-위험-수락) · [Backlog](POST_RELEASE_BACKLOG_KO.md) |
| 샌드박스 구매·복원 | **제품 소유자 완료 기록 반영**. 12월 23일 로컬 Xcode Sandbox scheme의 `1.0.0+2` Release 빌드 및 진단 로그를 관련 증거로 연결한다. 로컬 AOT SHA-256은 `4d26df97cf6e6079ace3bb2f5c586ffc8405c096ff24e38ef9a6c28eb0aa30c7`이다. 빌드 로그와 AOT에서 진단 설정이 확인됐다. 소스 대조에서 진단의 차이는 로그 출력이며 RC의 지급·복원 로직은 승인된 P9와 동일하다. 이 산출물이 소유자의 실제 검증 앱인지, 어떤 거래 분기를 확인했는지는 미확인이다. 구매·복원 완료 기록은 재사용하며, iOS 스크린샷용 로컬 StoreKit과 Android 대역 구매는 각 환경의 증거로 유지한다. |
| 기존 IAP 출시 위험 | **정상 결제 후 권한 미지급 및 실패·거절 뒤 오지급의 종결 근거 대기**. 실제 Sandbox에서 정상 결제·복원 직후 및 재실행 후 양 모드의 권한을 확인한 기록은 해당 성공 경로를 종결할 수 있다. 미완료 재전달·완료(IAP-01/IR-03) 및 무통지·무키 대기 복구(IAP-03)는 일반 완료 진술의 범위를 넘는다. IAP-04는 로컬 StoreKit 거절 뒤 오지급이 관측됐고 실제 Sandbox 거절에서의 결과는 미확인이다. 기존 결과 중 대응되는 케이스만 연결한다. IAP-02는 합성 미조회 사례에 한하며 실상품 영향 미판정이다. IRV-01은 기존 자동 검증을 승계한다. [사전 출시 구현 독립 리뷰](../PRE_RELEASE_BLOCKING_ISSUES_FIX_IMPLEMENTATION_REVIEW_KO.md) |
| 빌드 번호 | **`1.0.0+4` 적용 완료**. 소유자가 App Store Connect의 `1.0.0` 최고 성공 업로드 빌드 `3`과 Play Console 업로드 이력 없음을 확인했다. iOS 및 Android의 공통 빌드 번호를 `4`로 커밋했다. 기존 P9 산출물은 당시 검증에 사용한 `1.0.0+2`다. [출시 절차](release_process.md) |

제품 소유자 확인은 아래 네 가지로 묶는다. 완료한 검증은 기존 기록을 연결한다.

1. **실기기 수락**. D1~D9, 해당 D10 및 FZ1~FZ3의 기존 결과 또는 소유자가 수락한 범위와 보류 항목. [최종 실기기 검증표](FINAL_MANUAL_VERIFICATION_CHECKLIST_KO.md)
2. **에셋 배포 권리**. 마커음 및 기타 실제 포함 에셋의 배포 근거와 필요한 고지. [마커음 메타데이터](../assets/audio/marker/_licenses/marker_01/metadata.yaml)
3. **iOS Sandbox 거래 범위**. 사용한 빌드 식별값과 기존 검증 중 정상 결제·복원 뒤 권한 지급, 실패·거절 뒤 잠금 유지, 미완료 거래 및 재실행에서의 결과. 검증한 항목과 관측하지 못한 항목을 구분한다.
4. **iOS 배포 서명**. 현재 장비에서 접근 가능한 기존 Apple Distribution 인증서와 개인 키, 또는 사용할 수 있는 기존 Xcode 관리형 서명 경로.

## 3. 최종 자동화 검증

Closeout에서는 소유자가 승인한 기존 결과를 재사용했다. 버전 변경의 한 줄과 RC 커밋 파일 범위를 대조하고 `git diff HEAD^ HEAD --check`를 통과했다. 전체 테스트, P8·Delta·Freeze와 독립 리뷰를 반복하지 않았다.

Flutter 3.44.1 (`924134a44c`), Dart 3.12.1, Xcode 27.2 (27B52). 격리한 P9 검증 소스에서 `flutter pub get --offline --enforce-lockfile`이 성공했고 `pubspec.lock` SHA-256은 `6fe0d9dc8fa8dbc573bc5229d7cc7cf55eff7a24aec3b79f5d5f0a6a0d71b33d`였다.

| 검증 | 결과 |
| --- | --- |
| `flutter analyze --no-pub` | 종료 0, 지적 0건 |
| `flutter test --no-pub --reporter json` | 종료 0, `done.success=true`, 1,382 통과, 실패 0, 기존 개발 Preview bootstrap 1 skip. 테스트 런너의 숨김 로딩 이벤트는 집계에서 제외했다. |
| 기존 Preview opt-in | `--dart-define=ENABLE_UNIFICATION_PREVIEW=true`로 `test/unification_preview_bootstrap_test.dart`와 `test/app_feature_flags_test.dart` 실행. 종료 0, `done.success=true`, 2 통과. |
| Production 가드 집중 검증 | `ENABLE_UNIFICATION_PREVIEW=true`와 `ALLOW_SHORT_TIMER=true`를 전달해 `test/production_unified_bootstrap_test.dart`, `test/app_feature_flags_test.dart`, `test/features/mealtime/meal_timer_policy_test.dart` 실행. 종료 0, `done.success=true`, 11 통과. 실제 모바일 Release AOT 실행은 Smoke에서 확인한다. |
| `python3 tool/audit_unification_localizations.py` | 종료 0, 125개 번들·3,860개 항목 |
| `git diff --check`, `git diff --check HEAD`, `git diff --cached --check` | 모두 종료 0. 기존 테스트 파일과 기대값을 수정하지 않았다. |

기존 P9 원본 로그 및 도구 버전 기록 10개를 작업공간의 [p9_evidence](/Users/moonkong/dev/timey_rider/docs/p9_evidence) `/Users/moonkong/dev/timey_rider/docs/p9_evidence`에 보존했다. 보고서에 기록된 해시 5개와 iOS 빌드 로그의 기존 해시를 원본에서 대조했다. 복사한 10개 모두 `shasum -a 256 -c SHA256SUMS`를 통과했다. [SHA256SUMS](/Users/moonkong/dev/timey_rider/docs/p9_evidence/SHA256SUMS) `/Users/moonkong/dev/timey_rider/docs/p9_evidence/SHA256SUMS`. 매니페스트 SHA-256은 `4ebf34ad3698eedf4d0ed1ccded5107a4fa94ea5844ab44e1cefdc6c412e0124`다. 보고서와 증거는 작업공간에 보존했고 승인된 소스 커밋에는 제품 파일 두 개만 포함했다.

| 로그 | SHA-256 |
| --- | --- |
| `analyze.log` | `4d7230d60149e4ff7570d81b580df4759841fb28b56e1faae4ed9b95fb913583` |
| `full.jsonl` | `43d884064f76a5e47ccd634f67a182bb9bda88bc475510be2cb93c0b4cef7531` |
| `opt-in.jsonl` | `326416923230db33aa4ed70721b7e9ef229fb4707fb6fb54d395a2313d603aa1` |
| `production-guard.jsonl` | `895a26e3d6373a6f6f85e40417f312a6d65b6599e91e6257c9de8b19f4f0b4e4` |
| `l10n.log` | `a1234972e62852e4d3c911a7c3f55823f28055038eb909404874ee0571eb9bfb` |

## 4. Release 설정과 빌드

- **앱·상품 식별자**. 양 OS 앱 ID는 `com.timeyrider.app`이다. `VehicleUnlockCatalog`의 iOS `com.timeyrider.vehicle_pack`과 Android `vehicle_pack`을 확인했다. iOS 로컬 StoreKit 구성의 상품 ID도 일치한다. Android `versionCode`와 iOS `CFBundleVersion`은 Flutter 빌드 번호에 연결되어 있다.
- **Production 기능**. Daily 맞춤 타이머 1~60분, Mealtime 5~60분이다. Mealtime은 Release 분기에서 `ALLOW_SHORT_TIMER` 값과 관계없이 5~60분을 사용한다. 개발 Preview는 비Release 가드 뒤에 있으며 Production 생성자는 Preview를 끈다. 응원 영상·음성 기능은 기본 OFF이고 출시 번들에 해당 디렉터리가 없다. Production 부팅은 일반 구매 클라이언트와 공유 저장소를 사용한다. 캡처 데이터·강제 구매 상태를 주입하는 테스트 진입점은 검증 빌드에 사용하지 않았다.
- **iOS 권한·자산**. 번들의 앱명, 앱 ID, iOS 15.0 하한, iPhone/iPad 대상, 라이더 이미지용 사진 보관함 설명을 확인했다. 카메라·마이크 사용 설명은 없다. Flutter/플러그인 개인정보 매니페스트 10개를 확인했다. 선언에 추적·수집된 데이터 유형이 없고 일부 매니페스트는 필수 사유 API를 선언한다. 앱 번들에는 StoreKit 테스트 설정, 캡처 fixture, 테스트 프로비저닝이 없다. 앱 플러터 자산 87개에 출시용 BGM·마커음·스플래시가 들어 있다. AOT의 Sandbox 구매 진단·Preview·단축 타이머 및 캡처 테스트 표식 검색은 0건이다. 앱 설정의 공개 개인정보·지원 링크는 둘 다 HTTP 200으로 응답했다. [개인정보 처리방침](https://florencejyrider.github.io/app-legal-pages/privacy/timey-rider/) · [지원](https://florencejyrider.github.io/app-legal-pages/support/timey-rider/)
- **iOS 서명**. Runner Archive는 Release이며 프로젝트에 Automatic Signing 및 Apple Development 설정이 있다. 로컬에서 유효한 Apple Development 서명 자격 4개와 번들 ID에 맞는 유효 App Store 프로비저닝 1개를 확인했다. 로컬 Apple Distribution 서명 자격은 0개다. 기존 관리형 서명 사용 가능 여부 및 실제 export는 미확인이다. 인증서와 프로비저닝을 그대로 보존했다. 게이트가 해소되면 RC 커밋을 깨끗한 경로에 추출해 Release Archive와 App Store IPA를 생성하고, 최종 소스 SHA·버전·서명·파일 SHA-256을 기록한다.
- **Android AAB 준비**. 로컬 Android Studio JDK 21, SDK 36, NDK, Release 서명 속성 및 참조 keystore 파일이 있다. 같은 Gradle 앱 설정과 최초 P9의 두 로컬 소스 변경을 사용한 기존 Release APK는 서명 검증을 통과했다. APK의 `1.0.0`/versionCode 2, minSdk 24, targetSdk 36과 병합 매니페스트의 Billing, 네트워크·wake lock 및 앱 전용 receiver 권한을 확인했다. `INTERNET`은 전이 의존성의 병합 항목이다. 최종 AAB에서 서명·병합 권한과 Play Data Safety 선언을 다시 대조한다. 현재 증거는 Android Release 조립 경로와 로컬 서명 입력이 준비돼 있음을 뒷받침한다. `1.0.0+4` AAB와 Play 업로드 키는 별도 Android 배포 작업에서 확인한다. iOS 출시는 이 작업과 독립적으로 진행한다. [Android 파일럿 빌드 기록](../outputs/googleplay_english_pilot/CAPTURE_REPORT.md)

### 산출물 기록

| 산출물 | 소스·버전·SHA-256 |
| --- | --- |
| **iOS 서명 없는 로컬 검증 앱** [Runner.app](/private/tmp/timey-p9.Bo3oOi/build/ios/iphoneos/Runner.app) `/private/tmp/timey-p9.Bo3oOi/build/ios/iphoneos/Runner.app` | `flutter build ios --release --no-pub --no-codesign -t lib/main.dart` 종료 0, 88.6MB. 소스는 `f2d1ded6fb3500651f57a5682082c6629c2e95fe`와 §1의 활성화 패치, 버전 `1.0.0+2`. `Runner` 실행 파일 SHA-256 `c705ced0d333f66b9bccd6b25c07842a73938734b15a513e8a6deeb6e29fcf71`. Dart AOT `Frameworks/App.framework/App` SHA-256 `5bc8a04c2dc070927141c29735c805c4ba4a0d62db268d3a8c6eb7ae8c7bd451`. |
| 기존 Android 로컬 Release APK [app-release.apk](/private/tmp/timey-googleplay-en.GFJ3CR/source/build/app/outputs/flutter-apk/app-release.apk) `/private/tmp/timey-googleplay-en.GFJ3CR/source/build/app/outputs/flutter-apk/app-release.apk` | `f2d1ded6fb3500651f57a5682082c6629c2e95fe`와 시작 시 로컬 변경 2개, 버전 `1.0.0+2`. SHA-256 `09e0957c1aa77e69d8e76ce6d17b750e26ca13a41e708ac7a20e1aa25a753686`. |
| iOS 배포용 Archive/IPA | **미생성**. 소스 `8f4ea9d00820d79261e80ee7edf9d5332037c966` · `1.0.0+4`. 게이트 및 서명 확인 후 생성하며 현재 배포 경로와 SHA-256은 없다. |
| Android 배포용 AAB | **별도 준비 · 미생성**. 소스 `8f4ea9d00820d79261e80ee7edf9d5332037c966` · `1.0.0+4`. |

## 5. TestFlight 최종 Smoke Test 체크리스트

소유자가 내부 TestFlight 업로드를 승인한 뒤 해당 빌드에서 수행한다. 설치 전에 소스 SHA·IPA SHA-256·TestFlight 버전/빌드 번호·기기/OS·설치 방식·계정 환경을 기록한다. 기존 수락 증거는 같은 범위에 연결하고 아래에서 Release에 해당하는 경계만 확인한다. Android는 같은 기준선의 Play 내부 테스트에서 대응 범위를 확인한다.

- [ ] **R1 콜드 시작과 전환.** iPhone·iPad에서 아이콘으로 실행해 통합 모드 선택, Daily 개인화 헤더와 Mealtime 홈, 양방향 전환과 재실행을 확인한다. 앱에 개발 메뉴·구매 진단 안내·캡처 데이터가 없는지, 짧은 Mealtime이나 기본 OFF인 응원 미디어가 열리지 않는지 확인한다.
- [ ] **R1 타이머·오디오·접근성.** Daily 맞춤 1분과 Mealtime 맞춤 5분 경계, 실행·일시정지·홈 복귀, 잠금 복귀 후 만료 알람 1회 및 확인 시 정지, 결과·기록·보상 중복 0을 확인한다. 라이더 가져오기와 슬라이더 조절, VoiceOver에서 초점과 값 읽기를 확인한다. P8의 OS별 잔여 수락은 기존 검증표에 연결한다.
- [ ] **R2 덮어 설치.** 호환 서명·동일 ID의 기존 통합 빌드에 데이터 삭제 없이 설치한다. 공유 프로필, 차량팩 보유, 커스텀 이미지·좌표, 모드별 설정·이력·보상, 진행/대기 세션이 보존되고 오프라인 재실행 및 새 타이머가 동작하는지 확인한다.
- [ ] **R3 결제·복원.** Sandbox 테스트 계정에서 보호자 게이트, 실제 상품명·현지 가격·통화, 구매 후 양 모드 차량 사용과 재실행, 로컬 보유가 없는 설치에서 보유 계정 복원을 확인한다. 소유자의 기존 케이스 결과를 연결하고 그 결과에 포함되지 않은 취소·대기/거절·미완료 재실행만 보완한다. 거절 뒤에는 권한이 잠긴 상태여야 하고 유효 거래는 권한 저장 후 완료되며 양 모드가 일치해야 한다.
- [ ] **R4 서명과 고지.** 테스트 앱의 버전·빌드·ID·서명과 기록한 산출물을 대조한다. 사진 가져오기 설명·설정 링크, 스토어 개인정보 고지, 에셋 서류와 스크린샷, IPA/AAB 최종 권한·해시를 확인한다. 필수 실패나 미확인 결과는 기기·빌드·증거와 함께 기록한다.

## 6. Post-Release Backlog

기존 소유자 수락을 받은 **공유 프로필 동시 갱신 충돌**, 화면의 **저장 중 연속 조작 피드백** 및 **Mealtime 잠긴 차량의 초기 표시 개선**, **A07-4 1만 건 저장 지연**을 기존 Backlog에 유지한다. 새 기능과 리팩토링은 이번 후보 범위에 포함하지 않았다. [기존 Post-Release Backlog](POST_RELEASE_BACKLOG_KO.md)
