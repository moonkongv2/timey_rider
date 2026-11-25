# P7-a 최종 검증 준비 보고서

2026-11-24 KST에 현재 워킹 트리를 검증했다. P7 준비 문서 3개를 작성했으며 제품 소스 변경은 0개다. [검증 계획](P7_VERIFICATION_PLAN_KO.md)과 [수동 체크리스트](P7_MANUAL_CHECKLIST_KO.md)를 다음 검증 실행의 기준으로 사용한다.

## 소스 기준과 보존

- branch는 `main`, HEAD와 독립 감사 기준은 모두 `8f6f2db1bbcf68cfb16ea79a7ca51aa2ae7ce2b1`이다. 기준 이후 추가 커밋은 0개다. Phase 1–4 구현은 미커밋 상태로 존재한다.
- 준비 시작 시 tracked 수정 48개, untracked 7개다. 수정량은 `git diff 8f6f2db --stat` 기준 2,811행 추가·493행 삭제이며 untracked 파일 내용은 이 통계에 포함되지 않는다. staged 변경은 없다. 준비 문서 3개를 추가해 최종 untracked는 10개다.
- 검증 소스 지문은 `9e45ffd3348f3d25e6b0d0c063fc6d47ae2c9222f5302748194271c9f7c9e27d`다. 문서 제외 tracked 일반 파일과 신규 `test/shared/audit_phase4_widget_test.dart` 총 848개를 경로순 정렬해 각 파일 SHA-256을 구한 뒤 `경로 + NUL + 해시 + LF` 연결 문자열의 SHA-256을 계산했다. 빌드 산출물과 미추적 문서는 제외한다. 종료 시 같은 848개 파일의 변경 0개를 확인했다.
- 기존 tracked 변경의 `git diff --binary 8f6f2db` SHA-256은 `9cd1641d92bac8a532e9b5d6d0dcfee4bc45248bd34b7b8094b74ddea848b163`이다. 이 패치 지문과 위 소스 지문을 함께 사용해야 미커밋 후보를 식별할 수 있다.
- `lib/main.dart`, 기능 플래그, SQLite schema 구현 `local_state_database.dart`, pubspec/lock, `ios/`, `android/`는 감사 기준과 diff가 없다. 버전은 `1.0.0+2`, 양 플랫폼 앱 ID는 `com.timeyrider.app`, 상품은 iOS `com.timeyrider.vehicle_pack`·Android `vehicle_pack`이다.

## 완료 수정 확인

감사 보고서와 검증 보고서의 정정 내용을 Phase 1–4 보고서와 현재 source/test 경로에 대조했다. 전체 suite에서 해당 회귀를 포함해 실패가 없었다.

| 감사 | 현재 구현과 증거 |
|---|---|
| CD-01 | `sqlite_daily_services.dart`에서 원본 config와 runtimeSettings overlay 분리, pending/confirmed intent와 원자 완료 유지. SQLite 재오픈·rollback과 실제 Daily sound 변경 후 선택/skip 테스트 포함. |
| CD-02 | 의도된 gate 유지. `main`·feature flag·app shared/preview 기본 조건·Daily S1 숨은 header 가드가 여전히 존재한다. 전환 명세는 검증 계획에 기록했다. |
| CD-03 | 양 홈의 취소는 표시한 SessionKey에 기반하며 최신 리비전과 pending 보호를 사용한다. stale dialog·도착 취소 회귀 포함. Meal의 동일 리비전 주장에 대한 초기 오탐 판정을 유지한다. |
| CD-04 | 시작 실패한 준비 세션은 내구성 확인 뒤 홈으로 나와 같은 예약으로 재진입 가능. Meal 장시간 프리뷰 교체 전 dispose. 정상 preparing 정책을 실패 상태와 구분한다. |
| CD-05 | 양 컨트롤러의 도착 경과 하한과 저장된 도착 상태 기반 음소거 유지. 가짜 시계 역행과 Meal 초과 시간 테스트 포함. |
| CD-06 | recovery reload finally 정리, 최초 오류 보존, 오디오 실패와 세션 오류 분리, 성공 후 알람 플래그 반영 및 재시도. `global_session_test`·채널 실패 주입 테스트 포함. |
| CD-07 | `session_navigation.dart`에서 연속 runtime 설정 baseline을 앞당겨 갱신. OFF→ON→OFF·ON→OFF→ON과 동시 profile 변경 회귀 포함. 결과 화면의 비가역 토글 주장은 초기 검증 정정을 따른다. |
| CD-08 | 구매 업데이트와 실패 ack retry 큐 직렬화, durable entitlement 유지, unresolved/pending/terminal 거래 근거와 native/stream 대기 분리. 기존 5개 Red 회귀와 추가 uncertainty/restore 테스트 존재. 네이티브 수락은 미완료. |
| CD-09 | 온보딩·이름 실패 정리와 번역 오류·재시도, 저장 후 화면 전환. Meal 상위 저장 오류 전달 경로 포함. |
| CD-10 | Meal 목표·컬렉션은 waiting/error/data 분기와 재조회 사용. 읽기 실패를 빈 목표나 0장으로 표시하지 않는 W10 테스트 포함. |
| CD-11 | 양 결과 restart는 코스·시간을 보존하며 최신 공유 프로필과 유효 차량 권한으로 새 세션 예약. 기존 SQLite 결과 payload 불변 검증 포함. |
| CD-12 | `onReserved` 이후 recent 쓰기, 취소/기존 확인/예약 실패에서 값 보존. recent 쓰기 실패는 durable timer 진입을 막지 않음. |
| CD-13 | navigation 실패는 해당 Future에 전달하고 큐 회복. 셸은 자신이 소유한 참조만 해제. route builder가 큐 실패 주입점이라는 예시는 정정했다. |
| CD-14 | Daily `_completionInFlight`와 실패한 동일 intent 재시도 구분, 중복 저장·전환 방지. Phase 1 회귀 보존. |
| CD-15 | Meal 결과의 앱/route visibility, async 초기화 폐기 검사, 영상·오디오 직렬 정리. 숨은 route에서 앱 resume·초기화 지연 테스트 포함. |
| CD-16 | Daily avatar의 구매 listener와 구독 정리, 양 avatar는 저장 성공 후 상태 반영. DB 실패 프리뷰 유지·retry·지연 구매 UI 회귀 포함. |
| HR-01 | native invocation 60초와 호출 이후 event 3초의 미확인 안내, 살아 있는 native 요청 중 재호출 차단. 실제 StoreKit 인증·Ask-to-Buy·Play 종결 증거는 P7 필수. |
| HR-02 | Stateful 결과 경계의 lease 1회 획득·폐기 release, generation 보호. 양 실제 result route rebuild 및 lease 경합 테스트 포함. |
| HR-03 | 공용 상태 문구·양 설정의 가시적 복원 알림·승인 대기 표시. Phase 3 transaction/ack 구현 사용. |
| HR-04 | 미사용 아바타 정리 유예. 기존 프로필·과거 snapshot 파일 참조 보호가 후속 조건. |

[원 감사](INDEPENDENT_CODE_AUDIT_KO.md) · [검증·오탐 정정](INDEPENDENT_AUDIT_VALIDATION_KO.md) · [Phase 1](AUDIT_FIX_PHASE1_REPORT_KO.md) · [Phase 2](AUDIT_FIX_PHASE2_REPORT_KO.md) · [Phase 3](AUDIT_FIX_PHASE3_REPORT_KO.md) · [Phase 4](AUDIT_FIX_PHASE4_REPORT_KO.md)

## 이번 자동 검증

| 명령 | 결과 |
|---|---|
| `flutter test --no-pub --reporter json` | 1,164 passed, 0 failed, 1 skipped, JSON done success=true, 97.364초 |
| `flutter analyze --no-pub` | No issues found, 4.0초 |
| `python3 tool/audit_unification_localizations.py` | 125 bundles / 3,820 members 통과 |
| `flutter test --no-pub --dart-define=ENABLE_UNIFICATION_PREVIEW=true test/unification_preview_bootstrap_test.dart test/app_feature_flags_test.dart` | 2 passed |
| `git diff --check` | 오류 없음 |

기본 skip 1개는 개발 opt-in bootstrap이며 바로 아래 별도 실행에서 통과했다. test 전체 실행은 기존 reward/Mealtime·session owner·SQLite rollback/reopen·recovery·구매·CD-14 회귀를 포함한다. 이번에는 테스트 수정·삭제·skip 추가가 없다.

환경은 macOS 27.2.1 build 26B131 arm64, Xcode 27.2 build 27B52, Flutter 3.44.1 stable `924134a44c189315be2148659913dda1671cbe99`, Dart 3.12.1이다. Android는 Android Studio 내장 OpenJDK 21.0.10을 사용하며 기존 Gradle 8.12/AGP 8.9.1/Kotlin 2.1.0 설정이다. 일반 shell `java -version`에는 Java가 등록되지 않았지만 Flutter의 기존 Android 도구 경로로 빌드가 성공했다.

## 로컬 통합 프리뷰 빌드

두 빌드 모두 `lib/main.dart`, debug, `ENABLE_UNIFICATION_PREVIEW=true`, 버전 `1.0.0+2`, motivation media 기본 OFF·ALLOW_SHORT_TIMER 기본 OFF로 실행했다. 산출물 생성만 확인했고 기기 설치·수동 시나리오 실행·스토어 인증은 이번에 수행하지 않았다.

```sh
flutter build apk --debug --no-pub --dart-define=ENABLE_UNIFICATION_PREVIEW=true
flutter build ios --simulator --debug --no-pub --dart-define=ENABLE_UNIFICATION_PREVIEW=true
```

Android APK 빌드는 33.6초에 성공했다. `build/app/outputs/flutter-apk/app-debug.apk`는 265,522,791 bytes이며 SHA-256은 `56f846986d02643b3b9cb3eabd7cdf2ee582a871fcdb623c5028e9987ae10ea9`다. 로컬 debug 산출물이므로 스토어용 bundle·제출 서명 후보와 구분한다.

기본 iOS simulator 명령은 Xcode 종료 코드 255로 실패했고 verbose 재시도에서도 재현됐다. 상세 원인은 Flutter `debug_unpack_ios`의 `does not contain architectures "arm64 x86_64"` 검사다. 같은 로그의 lipo는 실제 프레임워크의 arm64·x86_64를 나열한다. P2의 동일 환경 실패 기록에 따라 설정 파일 변경 없이 아래 명령으로 arm64에 한정해 성공했다.

```sh
xcodebuild -project ios/Runner.xcodeproj -scheme Runner -configuration Debug \
  -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' \
  -clonedSourcePackagesDirPath build/ios/SourcePackages \
  -skipPackageUpdates -skipPackagePluginValidation -skipPackageSignatureValidation \
  ARCHS=arm64 ONLY_ACTIVE_ARCH=YES CODE_SIGNING_ALLOWED=NO \
  BUILD_DIR=/Users/moonkong/dev/timey_rider/build/ios build
```

이 명령은 앞선 Flutter 명령이 생성한 Debug xcconfig의 opt-in define을 사용한다. `build/ios/Debug-iphonesimulator/Runner.app`에서 bundle ID `com.timeyrider.app`와 CFBundleVersion `2`를 확인했다. Simulator arm64의 unsigned 성공이며 실제 iOS device archive·release·StoreKit 성공을 입증하지 않는다.

- Runner 실행 파일 SHA-256은 `4b2588fcc3febe848e848bfeea0b25c71f9ce2b95c1aec77fe5603341f3f1308`이다.
- 전체 app bundle 202개 일반 파일의 경로·파일 해시 연결 SHA-256은 `d6758842156736466b4290521c183d5ff89a301731f58e4efc0673c000a70747`이다. 소스 지문과 같은 방식이며 경로는 app bundle 기준 상대 경로다.
- Dart kernel SHA-256은 `4e2c311c4ae54f5b94f10d7a6523cac3246076f66de12d6aac6ee8f400d7b92f`이다. 실행 파일 해시만으로 Dart 내용까지 식별하지 않도록 bundle 지문도 기록했다.

Android에는 Gradle/AGP/Kotlin 지원 종료 예정과 플러그인 Built-in Kotlin 이전 경고가 출력됐다. 현재 빌드는 성공했으며 의존성·도구 설정 변경은 후속 호환성 작업으로 관리한다. iOS 기본 다중 아키텍처 빌드 실패는 남아 있고 arm64 명령으로 준비 빌드를 확보했다. Intel simulator와 기기 archive는 이번 미검증 범위다.

로컬 상세 로그는 `/tmp/timey-p7a-tests.jsonl`, `/tmp/timey-p7a-analyze.log`, `/tmp/timey-p7a-bootstrap.log`, `/tmp/timey-p7a-android.log`, `/tmp/timey-p7a-ios.log`, `/tmp/timey-p7a-ios-retry.log`, `/tmp/timey-p7a-ios-arm64.log`에 있다. 이 경로는 임시 보관이며 영구 저장소의 증거 경로로 가정하지 않는다. 핵심 결과·명령·소스/바이너리 지문을 본 보고서에 보존했다.

## 잔여 수락·승인

수동 56개 행은 모두 Not Tested로 준비했다. 실제 스토어 CD-08/HR-01, P6 M01–M05, 5언어/보조기술, kill/update·오프라인 권한과 native ack 복구, 미디어·Bluetooth·회전·성능은 실행 증거가 필요하다. 완료한 호스트 회귀의 Red는 0개이며 수동 미검증을 자동 성공으로 처리하지 않는다.

닫힌 CD-02 진입 게이트와 미수락 P0/native·P6 조건이 현재 통합판 출시의 차단 요건이다. [검증 계획의 전환 명세 및 승인 문구](P7_VERIFICATION_PLAN_KO.md)를 검토한 뒤 제품 소유자의 명시적 전환 구현·로컬 release 검증 승인으로 다음 작업을 시작한다. 실제 release smoke는 전환 후 실행하므로 현재는 Not Tested다. 업로드·제출·게시 및 commit/push는 별도 명시 권한이 필요하다. HR-04 정리는 유예한다.

## 미커밋 변경 목록

아래는 준비 시작 시 `git status --porcelain=v1` 원문이다. ` M`은 unstaged tracked 수정, `??`는 untracked다. 기존 audit 보고서와 회귀 파일을 포함한다.

```text
 M lib/app.dart
 M lib/controllers/activity_timer_controller.dart
 M lib/features/mealtime/controllers/meal_timer_controller.dart
 M lib/features/mealtime/mealtime_home.dart
 M lib/features/mealtime/screens/avatar_setup_screen.dart
 M lib/features/mealtime/screens/child_name_setup_screen.dart
 M lib/features/mealtime/screens/home_screen.dart
 M lib/features/mealtime/screens/result_screen.dart
 M lib/features/mealtime/screens/reward_goal_screen.dart
 M lib/features/mealtime/screens/sticker_collection_screen.dart
 M lib/features/mealtime/screens/timer_screen.dart
 M lib/l10n/en/purchase.dart
 M lib/l10n/es/purchase.dart
 M lib/l10n/ja/purchase.dart
 M lib/l10n/ko/purchase.dart
 M lib/l10n/pt_BR/purchase.dart
 M lib/l10n/text_sets.dart
 M lib/navigation/mode_navigation_controller.dart
 M lib/navigation/unified_mode_shell.dart
 M lib/screens/avatar_setup_screen.dart
 M lib/screens/child_name_setup_screen.dart
 M lib/screens/home_screen.dart
 M lib/screens/onboarding_screen.dart
 M lib/screens/result_screen.dart
 M lib/screens/settings_screen.dart
 M lib/screens/timer_screen.dart
 M lib/services/iap_purchase_client.dart
 M lib/services/timer_audio_service.dart
 M lib/services/vehicle_pack_purchase_controller.dart
 M lib/shared/profile/shared_purchase_status.dart
 M lib/shared/session/active_session_coordinator.dart
 M lib/shared/session/session_navigation.dart
 M lib/shared/storage/sqlite_daily_services.dart
 M lib/widgets/purchase/vehicle_pack_purchase_sheet.dart
 M test/avatar_setup_purchase_test.dart
 M test/settings_screen_test.dart
 M test/shared/global_session_test.dart
 M test/shared/global_session_widget_test.dart
 M test/shared/purchase_integrity_test.dart
 M test/shared/shared_modes_widget_test.dart
 M test/support/global_session_scenarios.dart
 M test/support/result_test_fakes.dart
 M test/support/shared_app_test_fakes.dart
 M test/support/shared_profile_purchase_scenarios.dart
 M test/timer_end_alarm_service_test.dart
 M test/unified_database_test.dart
 M test/vehicle_pack_purchase_controller_test.dart
 M test/vehicle_pack_purchase_sheet_test.dart
?? docs/unification/AUDIT_FIX_PHASE1_REPORT_KO.md
?? docs/unification/AUDIT_FIX_PHASE2_REPORT_KO.md
?? docs/unification/AUDIT_FIX_PHASE3_REPORT_KO.md
?? docs/unification/AUDIT_FIX_PHASE4_REPORT_KO.md
?? docs/unification/INDEPENDENT_AUDIT_VALIDATION_KO.md
?? docs/unification/INDEPENDENT_CODE_AUDIT_KO.md
?? test/shared/audit_phase4_widget_test.dart
```

이번에 추가한 문서는 다음 3개다.

- `docs/unification/P7_VERIFICATION_PLAN_KO.md`
- `docs/unification/P7_MANUAL_CHECKLIST_KO.md`
- `docs/unification/P7A_PREPARATION_REPORT_KO.md`

빌드 과정의 ignored `build/`, 생성 xcconfig 및 로컬 SDK/도구 캐시는 위 Git 변경 목록에서 제외된다. DB schema·의존성·식별자·스토어 구성·기존 gate와 기존 미커밋 구현의 파일 해시는 검증 종료까지 보존했다. Yamyam 저장소는 이번 작업 경로에 포함하지 않았다.

## 2026-11-26 준비 보완 · 현재 기준

앞부분은 11월 24일 실행과 미커밋 상태의 역사 기록이다. 현재 제품 코드 기준은 **`2e86679a3a61a224ed13fe17b8d9a55ba095a532`**다. 요청한 메시지 `fix(unification): resolve independent audit findings and prepare P7 verification`로 감사 Phase 1–4·P7 준비·기존 로그를 커밋했다. 이 기준 커밋은 108개 파일을 포함한다. 시작 시 tracked 48개 및 untracked 10개를 소스 지문·diff·보고서·테스트 목록과 대조했으며 모두 기존 감사 수정과 P7 준비 범위였다.

문서 제외 기존 848개 파일의 해시와 tracked patch 해시는 11월 24일 검증 상태와 일치했다. 이번에는 제품 코드를 추가 수정하지 않아 기존 전체 suite 1,164 통과·기본 bootstrap 1 skip, 별도 opt-in 2 통과 및 analyze/번역 감사 증거를 사용한다. 같은 코드를 단순 재실행해 새 기능 수락으로 계산하지 않는다. SQLite schema, pubspec/lock, 앱·상품 ID·스토어·toolchain 설정은 변경하지 않았다. 기존 `android/key.properties`는 ignored로 확인했고 커밋에 포함하지 않았다.

[보존 로그](p7a_evidence/README_KO.md)와 [원본/압축 SHA-256 목록](p7a_evidence/manifest.json)에 남아 있던 Phase 1–4 및 P7-a 로그 **48개**를 보존했다. gzip 원문과 hash를 검증했다. 임시 스크립트·키·인증서·프로비저닝·앱 바이너리는 Git에 포함하지 않는다. 본 보완 문서와 실기기 빌드 증거는 제품 기준 커밋을 가리키는 후속 문서 변경이다.

### 현재 기기 상태

`flutter devices --machine`, `xcrun devicectl list devices`, `adb devices -l`로 조회했다.

| 대상 | 2026-11-26 관찰 | 설치·실행/기능 검증 |
|---|---|---|
| iPhone 11 Pro, iPhone 12 | CoreDevice에 등록돼 있으나 두 대 모두 unavailable. Flutter 사용 가능 목록에는 없음 | Not Tested |
| iPad 실기기 | 연결된 기기 없음 | Not Tested |
| Android 폰·태블릿 | adb 목록에 장치 없음 | Not Tested |
| iOS simulator | 기존 simulator들은 shutdown. 실기기 대상과 별도 | 이번 실행 없음, 이전 simulator build만 성공 |
| macOS·Chrome | Flutter에 표시됨 | 모바일 실기기 검증 대상에 해당하지 않음 |

기기가 연결되면 USB/무선 연결·신뢰·잠금 해제·개발자 모드/USB debugging·기존 provisioning 대상 포함 여부를 확인한다. 연결되지 않은 기기를 Pass로 처리하지 않는다.

### 실기기용 debug 빌드

현재 기준 커밋의 `lib/main.dart`, `ENABLE_UNIFICATION_PREVIEW=true`, 기본 `ENABLE_MOTIVATION_MEDIA=false`, 버전 `1.0.0+2`를 사용했다.

```sh
flutter build ios --debug --no-pub --dart-define=ENABLE_UNIFICATION_PREVIEW=true
flutter build apk --debug --no-pub --target-platform android-arm64 --dart-define=ENABLE_UNIFICATION_PREVIEW=true
```

| 산출물 | 실제 결과 | 준비 상태 |
|---|---|---|
| `build/ios/iphoneos/Runner.app` | 기존 Xcode 개발 서명 설정으로 성공, Xcode 27.1초. `DTPlatformName=iphoneos`, arm64, iPhone/iPad 대상 | 실기기용 서명 build 완료, 설치·실행 미검증 |
| `build/app/outputs/flutter-apk/app-debug.apk` | Gradle 19.2초 성공. Flutter engine은 arm64-v8a, 일부 plugin native library는 다른 ABI 디렉터리에도 포함 | Android arm64 실기기용 build 완료, 설치·실행 미검증 |
| 이전 `build/ios/Debug-iphonesimulator/Runner.app` | 11월 24일 arm64 simulator 빌드 | iOS 실기기에 설치할 수 있는 바이너리에 해당하지 않음 |

iOS `codesign --verify --deep --strict`는 호스트 서명 검증에서 종료 0이었다. 기존 development profile은 get-task-allow=true, 등록 기기 3개, 만료 시각 2027-10-05 15:47:53 UTC로 확인했다. 실제 연결 기기의 profile 포함 여부·설치 허용은 별도다. 서명 identity·프로필·toolchain을 변경하지 않았다. Android의 기존 Gradle/AGP/Kotlin 향후 지원 경고는 여전히 존재한다.

기본 바이너리를 향후 빌드의 덮어쓰기와 구분하도록 ignored build 폴더에 복사했다.

- iOS `build/p7a-device-baseline-2e86679/ios/Runner.app`의 167개 파일 상대 경로·SHA-256 연결 지문은 `8d0c4a4c74eb8362eab9721a187f6975f9f7276f47eedd7a1bac81b9e9b8d006`이다.
- Android `build/p7a-device-baseline-2e86679/android/app-debug-arm64.apk`는 226,691,347 bytes, SHA-256 `b06be4b4bceb1521e54a6faa87ab4fe4f409894a3282d4a39bfec71a6f0d5f0a`다.

[실기기 build 로그와 산출물 요약](p7a_evidence/refinement_2026-11-26/manifest.json)을 보존했다. 서명된 app bundle·APK는 로컬 build 산출물이며 Git 추적 대상이 아니다.

### 기기 연결 후 설치·실행 명령

아래 ID 자리에는 연결 후 조회한 실제 식별자를 넣는다. 현재 기기 연결이 없어 이 설치·실행 명령의 현장 성공 여부는 Not Tested다.

```sh
flutter devices
xcrun devicectl list devices
adb devices -l

IOS_DEVICE_ID='연결된 iPhone 또는 iPad의 UDID'
ANDROID_DEVICE_SERIAL='adb 목록의 Android 실기기 serial'

xcrun devicectl device install app --device "$IOS_DEVICE_ID" \
  build/p7a-device-baseline-2e86679/ios/Runner.app
flutter run --debug -d "$IOS_DEVICE_ID" --no-pub \
  --use-application-binary=build/p7a-device-baseline-2e86679/ios/Runner.app \
  --dart-define=ENABLE_UNIFICATION_PREVIEW=true

adb -s "$ANDROID_DEVICE_SERIAL" install -r \
  build/p7a-device-baseline-2e86679/android/app-debug-arm64.apk
adb -s "$ANDROID_DEVICE_SERIAL" shell am start -W -n com.timeyrider.app/.MainActivity
```

iOS debug는 JIT/debugger 연결 조건이 있어 Flutter/Xcode를 통해 실행한다. 기기에서 아이콘만 눌러 실행하는 결과와 debugger 실행을 구별한다. 이미 데이터를 보유한 기기에는 테스트용 설치 계획을 확인하고, 업데이트 시험에서 앱을 제거하지 않는다. 프로필에 새 기기를 등록하거나 서명 구성을 바꾸는 작업이 필요하면 별도 승인을 받는다.

소스에서 새로 빌드·설치·실행할 때는 아래 명령을 사용한다. 이 경우 보관된 A와 새 바이너리가 같은 파일이라고 간주하지 말고 hash와 현재 commit을 기록한다.

```sh
flutter run --debug -d "$IOS_DEVICE_ID" --no-pub --dart-define=ENABLE_UNIFICATION_PREVIEW=true
flutter run --debug -d "$ANDROID_DEVICE_SERIAL" --no-pub --dart-define=ENABLE_UNIFICATION_PREVIEW=true
```

동기부여 영상 Q26/L11은 별도 기능 활성화 빌드가 필요하다. 아래 명령은 향후 실행용이며 이번에 영상 ON 산출물은 생성하지 않았다. 기본/OFF 산출물은 위 baseline 폴더에 보존하고 영상 ON 산출물은 별도 이름·hash로 기록한다.

```sh
flutter build ios --debug --no-pub \
  --dart-define=ENABLE_UNIFICATION_PREVIEW=true --dart-define=ENABLE_MOTIVATION_MEDIA=true
flutter build apk --debug --no-pub --target-platform android-arm64 \
  --dart-define=ENABLE_UNIFICATION_PREVIEW=true --dart-define=ENABLE_MOTIVATION_MEDIA=true
```

### 간단 체크리스트와 다음 순서

[빠른 수동 체크리스트](P7_QUICK_MANUAL_CHECKLIST_KO.md)는 28개 워크플로를 제공한다. Q01–Q22는 iPhone·Android 폰 기능, Q23–Q25는 태블릿 특화, Q26–Q28은 별도 영상 빌드·실제 후보 업데이트·보유자 계정이 필요한 조건부 검증이다. 원본 56개 ID·표·미검증 상태는 유지했다. 호스트 실패 주입·성능·스토어 시나리오는 담당자 별도 표에 연결했다.

최초 구매는 양 모드에 각각 독립 미보유 store 상태를 준비한다. 로컬 앱 제거만으로 비소모성 소유권이 초기화되지 않는다. native timeout·pending·ack 실패를 안정적으로 강제할 수 없으면 해당 분기는 Not Tested와 도구 제약을 기록하고 기존 호스트 F04 근거를 연결한다. in-place update는 서로 다른 소스/바이너리의 baseline A와 candidate B, 동일 ID·플랫폼 서명·호환 schema가 필요하다. 현재 A만 확보했으며 후속 B는 Not Tested다.

합의한 순서는 debug preview 실기기 기능 검증 → 최소 수정·자동 회귀 → 진입점 활성화 명시 승인 → 일반 release 후보 빌드 → 실제 release/native-store 검증 → 최종 독립 diff 리뷰 → 별도 출시 승인이다. 현재 릴리즈 gate는 닫혀 있으며 이 보완은 준비 단계에서 끝난다.
