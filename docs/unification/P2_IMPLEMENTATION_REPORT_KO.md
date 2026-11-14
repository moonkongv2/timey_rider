# Timey Rider 통합 P2 구현 보고서

2026-11-14. 범위: **P2 저장 경계만 구현**. VERIFIED=소스/실행 확인, FAILED=실패한 시도,
NOT RUN=미실행, PROPOSED=후속 연결 판단이다. 설계01~07과 P0/P1 보고서를 기준으로 했다.

## 1. 시작 상태와 P1 커밋

시작 HEAD는 `772b5ed7121eecceb5c7a5dd71ff080f3b786c66`이었다. tracked 수정5개와
P1 소스·테스트·보고서·증거 파일17개가 미커밋 상태였다. P1 보고서와 테스트 근거를 확인한 뒤
이번 사용자 승인에 따라 **P1만** `f836583c45ea42e585452b581195227dcc2aac78`
(`feat(unification): add development-only P1 mode navigation shell`)로 커밋했다.
그 직후 작업 트리는 깨끗했다. **이후 P2 변경은 커밋하지 않았고 push도 하지 않았다.**

P0의 예상 밖 HEAD 변경은 이전 P1 조사에서 확인된 rebase 기록과 일치한다.
이번에는 HEAD가 승인된 P1 커밋 이후 유지되는 것을 확인했다.
기존 설계·P0/P1 자료 및 P1 navigation 구성은 수정하지 않았다.
작업 도중 나타난 untracked `docs/unification/unification_plan.zip`은 외부 자료로 보존했으며
이번 구현이나 P1 커밋에 포함하지 않았다.

## 2. 구현 경계와 현재 앱 동작

**VERIFIED: 실제 Timey 패키지에 SQLite native 의존성을 통합하고, 새 DB와 주입 가능한 Daily 어댑터를 구현했다.**
기존 `main.dart`의 기본 서비스 선택은 바꾸지 않았다. 따라서 현재 사용자에게 보이는 Timey는 기존
SharedPreferences 경로를 계속 사용한다. 새 unified 저장 경로는 전용 DB만 사용하며 원본 preferences를
읽거나 fallback/이중 쓰기를 하지 않는다. P1 fake 화면에도 DB를 연결하지 않았다.
이는 기존 앱 동작을 유지하면서 P3~P5의 실제 mode에 저장 서비스를 주입하기 위한 P2 경계다.
**기존 앱 전체가 이미 SQLite로 전환되었다는 의미는 아니다.**

새 저장 코드는 preview 클래스·Navigator·화면에 의존하지 않는다.
`LocalStateDatabase` 한 인스턴스를 앱 owner가 열고 유지하며,
`SqliteDailyServices(database)`의 settings/progress/activeSessions/savedPresets/recentTimer/entitlement를
기존 서비스 타입을 받는 실제 화면과 controller에 주입할 수 있다.
Mealtime에는 `database.mealtime`이라는 고정 namespace facade를 제공한다.
실제 Meal 모델·완료 계산·화면 서비스는 P3에서 연결하며 이번에는 이식하지 않았다.

## 3. DB schema와 초기화

기본 경로는 Application Support의 **`timey_unified.db`**로 고정했다.
테스트만 명시적인 고유 파일 경로/factory를 주입한다. DB user_version은 **1**이다.

```sql
CREATE TABLE app_state(
  scope TEXT PRIMARY KEY CHECK(scope IN ('daily','mealtime','shared','session')),
  revision INTEGER NOT NULL CHECK(revision >= 0),
  payload_json TEXT NOT NULL
);
CREATE TABLE session_outcomes(
  mode TEXT NOT NULL CHECK(mode IN ('daily','mealtime')),
  session_id TEXT NOT NULL,
  status TEXT NOT NULL CHECK(status IN ('completed','canceled','deleted')),
  result_json TEXT NULL,
  config_json TEXT NULL,
  acknowledged_at TEXT NULL,
  PRIMARY KEY(mode, session_id)
);
```

두 테이블 외에 importer, migration marker, application journal, operations ledger,
별도 deleted-ID 배열, backup/복구 queue는 없다. SQLite 자체 rollback journal은 사용한다.

| scope | payload |
|---|---|
| daily | settings, presets(saved/recent), progress(history/inventory/activeGoals/earnedGoals/usedGoals) |
| mealtime | settings, onboardingSeen, 독립 progress |
| shared | profile, onboarding, entitlement cache |
| session | active=null 또는 mode/sessionId/phase/config/시각/일시정지/동기부여/알람/확정 의도를 담은 envelope |

`onCreate`의 native transaction에서 네 row와 Daily 기본 preset(양치3분/놀이30분)을 최초 한 번만 만든다.
Mealtime 저장 defaults는 참조 모델의25분·manual 식재료 설정을 따른다. Meal 기능을 실행하지 않는다.
반복 open, 일반 재시작, preset 전부 삭제 후에도 seed를 다시 넣지 않는다.
기존 row 누락·잘린 JSON·잘못된 타입/enum/avatar/preset은 오류로 전파하고 빈 값으로 초기화하지 않는다.
알 수 없는 미래 DB 버전도 삭제/다운그레이드하지 않고 거절한다.

모든 명령은 native transaction 안에서 최신 row를 읽어 수정하며 revision 조건부 update를 한다.
SQL 값은 bound argument로 전달한다. `journal_mode=DELETE`, `synchronous=FULL` 및 busy timeout을 설정했다.
소유 connection의 설정·SQLite 버전·integrity를 읽는 진단 메서드만 공개하며 SQL handle은 공개하지 않는다.

## 4. transaction과 데이터 계약

| 명령 | 같은 transaction의 범위와 검증 |
|---|---|
| start/update | 전역 active row 하나, 안정된 SessionKey(mode,ID), expected revision, 고정 config/시작 시각 |
| 완료 | 해당 mode progress → completed outcome(result/config/미확인 상태) → active=null |
| 기록 삭제 | 해당 mode history, 선택한 linked inventory/active·earned goals, deleted outcome 및 result/config 제거 |
| 목표 | 생성·수정·취소·earned→used의 각 변경을 해당 mode row 하나에 원자 저장 |
| 설정 저장 | Daily 설정과 shared profile을 함께 저장; 같은 shared row의 entitlement는 보존 |
| profile/cache/안내 | 최신 shared row의 해당 필드만 갱신, 다른 필드 보존; profile expectedRevision 검사 지원 |
| preset/recent | 최신 Daily presets에 read/modify/write, 최대5·favorite3, 삭제 후 default 부활 없음 |
| cancel/replace | 취소 outcome과 active clear/다음 active를 함께 저장; pending 의도는 취소로 덮지 않음 |
| 결과 확인 | 명시적 acknowledge만 기록, 재호출 시 최초 확인 시각 보존 |

완료는 **outcome 중복 조회를 active/revision 검사보다 먼저** 수행한다.
동일 mode/ID가 이미 completed이면 원래 저장한 결과를 반환한다. canceled/deleted면 거절한다.
다른 mode의 같은 raw ID는 별도 outcome이다. 삭제와 반복 callback이 경합해도 삭제 후 재지급하지 않는다.
삭제된 outcome은 result/config를 NULL로 지워 참조를 해제하고 ID tombstone만 보존한다.

Daily는 기존 `LocalActivityProgressService`의 보상 선택·inventory 누적·목표 slot 계산을 순수 메서드로 재사용한다.
현재 모델의 duration/status/명시 sticker 선택을 보존한다. 새 SQLite 서비스는 이 계산만 호출하며
기존 서비스의 preferences·legacy journal/fallback 경로는 호출하지 않는다.
Mealtime 완료 계산은 P3의 별도 서비스가 scoped completion 메서드에 주입할 수 있다.
P2의 Meal 시험은 **저장 계약용 fixture**이며 실제 Meal 도메인 기능을 구현했다는 뜻이 아니다.

Daily slot은 activitySessionId, Meal slot은 mealSessionId로 처리하며 JSON의 다른 mode 필드를 재작성하지 않는다.
linked delete는 used 목표를 유지하고 earned→active 복귀 목표를 버리지 않는다.
복귀로 활성 목표가2개를 초과하면 유지하되 신규 생성은 제한한다.
새 goal ID는 명령 전에 생성하며 명시 ID로 재시도할 수 있다. ID 생성 helper는 secure random을 사용한다.

확정 전 pending 결과는 지급할 수 없다. 확정한 pending 의도는 이후 callback이 바꿀 수 없다.
완료 commit 뒤 UI 전 재시작한 경우에도 unacknowledged outcome과 config를 다시 읽을 수 있다.
`clearPendingResult`가 결과 확인을 자동 acknowledge하지 않는다.
진행/paused/arrived 저장은 시간 경과로 삭제하지 않으며 오래된 revision/다른 mode의 clear는 새 실행을 지우지 않는다.
이미 canceled인 ID의 반복 cancel은 새 실행에 영향 없는 no-op이다.

## 5. SDK·의존성 결정과 P0 권고 변경

**VERIFIED 최종 기준:** Flutter **3.44.1**, 번들 Dart **3.12.1**.
`pubspec.yaml`에 Dart `>=3.12.1 <4.0.0`, Flutter `>=3.44.1`을 명시했고 lockfile 하한도 일치한다.
실제 검증한 조합은 이 버전 쌍이며 이전 Flutter/Dart 지원을 주장하지 않는다.
향후 SDK 변경은 전체 시험·native build 재검증 후 수행한다.
앱 version/build number는 **1.0.0+2 그대로**다.

| 패키지 | 최종 pin / 역할 |
|---|---|
| sqflite | **2.4.6**, mobile runtime |
| sqflite_android / sqflite_darwin | **2.4.6 / 2.4.6** |
| sqflite_platform_interface / sqflite_common | **2.4.4 / 2.5.17** |
| synchronized | **3.4.1**, 새 common의 요구 하한 충족 |
| path | 1.9.1, 기존 transitive 버전을 직접 사용 |
| sqflite_common_ffi / sqlite3 | 2.3.6 / 2.9.4, 호스트 테스트용 dev dependency |
| integration_test | Flutter SDK, native 테스트용 dev dependency |

기존 해결 버전 중 변경한 것은 synchronized 3.4.0+1→3.4.1뿐이다.
SQLite·통합 시험용 패키지13개가 추가됐다. 기존 IAP wrapper/Android/StoreKit pin과
path_provider_foundation **2.5.1 privacy manifest pin**은 유지했다.
ORM·별도 persistence framework·서버는 추가하지 않았다.

### P0 2.4.2 후보를 그대로 채택하지 않은 이유

FAILED: 2.4.2 계열에서 실제 `SQLITE_FULL`을 일으키면 native SQLite가 자동 rollback한 뒤
플러그인의 transaction ID가 남아 다음 요청이 대기했다. iOS에서는 원래 원인이
`cannot rollback - no transaction is active`로 가려지기도 했다. 정상 commit/reopen 및
일반 예외 주입은 통과했기 때문에 더 강한 native 실패 시험에서 발견한 차이다.
구버전을 유지하기 위한 수제 recovery 계층은 만들지 않았다.

공식 2.4.5 이후의 자동 rollback/실패한 COMMIT·ROLLBACK 후 대기 수정 구현을 확인했고,
2.4.6 조합으로 **동일한 실패 주입·이후 조회·재열기·재시도가 양 플랫폼에서 통과**했다.
따라서 P0의 2.4.2는 후보 조사 기록으로 보존하고 **최종 권고는 이 P2 결과로 대체**한다.
근거: [공식 Android changelog](https://pub.dev/packages/sqflite_android/changelog),
[공식 Darwin changelog](https://pub.dev/packages/sqflite_darwin/changelog),
[sqflite 2.4.6](https://pub.dev/packages/sqflite/versions/2.4.6).
Darwin/Android2.4.6 배포 archive의 실제 소스도 직접 대조했다.

새 SDK 언어 버전에서 나타난 prefer_initializing_formals 6곳은 private initializing formal 문법으로만 정리했다.
공개 named argument와 기존 필드 값은 동일하며 purchase 처리 로직은 변경하지 않았다.
기존 생성자를 그대로 둔 채 새 SDK 경고를 방치하거나 lint를 전역으로 끄지 않았다.

OS/도구: 앱 iOS15.0 및 현 Flutter의 Android min24/compile36/target36을 유지했다.
SQLite plugin 자체 하한 iOS12/Android19, Android Java17 요구는 기존 환경이 충족한다.
Xcode27.2, Android Studio JBR21.0.10, 기존 Gradle8.12/AGP8.9.1/Kotlin2.1.0으로 실제 빌드가 통과했다.
Gradle/AGP/Kotlin의 향후 지원 경고는 기존 조건으로 남고 이번에 버전을 바꾸지 않았다.

## 6. 변경 파일

| 파일 | 변경 |
|---|---|
| `lib/shared/storage/local_state_database.dart` | 두 테이블, 초기화/validator, 고정 mode/shared facade, session/outcome/goal/preset transaction |
| `lib/shared/storage/storage_models.dart` | session envelope/key, phases, outcomes, revision snapshot, 오류 타입·secure ID |
| `lib/shared/storage/sqlite_activity_progress_service.dart` | 기존 Daily progress API의 DB 어댑터와 현재 모델 codec |
| `lib/shared/storage/sqlite_daily_services.dart` | 실제 서비스 타입에 주입 가능한 settings/preset/recent/entitlement/active 어댑터 묶음 |
| `lib/services/local_activity_progress_service.dart` | 기존 보상 계산을 재사용하는 순수 snapshot 계산 메서드 추가; 기존 IO 경로 유지 |
| `lib/models/active_activity_timer_session.dart` | 기존 config codec의 공개 wrapper만 추가 |
| `lib/models/activity_timer_config.dart`, `activity_timer_preset.dart` | SDK 언어 버전에 따른 동일 의미 생성자 문법 |
| `lib/services/vehicle_pack_purchase_controller.dart`, 대응 test | 동일 의미 생성자 문법만 변경 |
| `pubspec.yaml`, `pubspec.lock` | 지원 SDK 기준·SQLite 및 테스트 패키지 pin |
| `macos/Flutter/GeneratedPluginRegistrant.swift` | pub get이 생성한 sqflite 등록2줄; 수동 기능 변경 아님 |
| `test/unified_database_test.dart` | 실제 파일 SQLite 호스트 계약 시험38개 |
| `test/support/unified_storage_fixtures.dart` | 현재 Daily 도메인 입력, Meal 저장 계약 fixture |
| `test/support/page_limited_database_factory.dart` | 물리 디스크 대신 SQLite page quota를 제한하는 시험 도구 |
| `integration_test/unified_database_test.dart` | 실제 Timey native bundle에서 수행하는 시험2개 |
| 이 보고서·`p2_evidence/` | 실행 근거·보존 확인 |

P1의 ModeSelectionScreen/ModeNavigationController/ModeHomeHeader/UnificationPreview/FakeModeShellService,
기존 app/main/home/result UI와 assets·Bundle ID·IAP ID·서명/스토어 설정은 수정하지 않았다.

## 7. 최종 검증

| 항목 | 결과 |
|---|---|
| flutter analyze --no-pub | VERIFIED, No issues found |
| flutter test --no-pub --reporter expanded | VERIFIED, **714 passed / 0 failed / 1 intentional skip** |
| P2 호스트 DB 시험 | VERIFIED, 위714개 중 **38개** |
| P1 opt-in main 시험, preview=true | VERIFIED, 별도 **1 passed**; 기본 전체 suite에서는 이 시험만 skip |
| iOS18.6 / iPhone16 Pro simulator | VERIFIED, 실제 Timey native 시험 **2 passed**, SQLite3.43.2 |
| Android17 API37 / 격리 Pixel AVD | VERIFIED, 실제 Timey native 시험 **2 passed**, SQLite3.50.6 |
| 기본 lib/main.dart iOS simulator build | VERIFIED, xcodebuild arm64 **BUILD SUCCEEDED**, no codesign |
| 기본 lib/main.dart Android debug APK | VERIFIED, 실제 root project build 성공 |
| preview=true Android release Dart AOT | VERIFIED, production TimeyRiderApp 존재·개발 화면 식별자6개 없음 |
| Dart format / git diff --check | VERIFIED, 통과 |
| 물리 기기·실제 store restore·kill/update·서명 release APK/IPA | NOT RUN, P4/P5/P7 gate |

결과·의존성 diff·release AOT SHA-256은 [results.json](p2_evidence/results.json)에 기록했다.
[분석](p2_evidence/analyze.log), [전체 시험](p2_evidence/full-test.log),
[iOS native](p2_evidence/ios-integration.log), [Android native](p2_evidence/android-integration.log),
[P1 opt-in](p2_evidence/p1-preview.log), [iOS 기본 build](p2_evidence/ios-main-build-summary.log),
[Android 기본 build](p2_evidence/android-main-build.log)를 보관했다.

### 주요 실패 주입과 기대값

- completionProgress/completionOutcome/completionSession 각 지점 예외: progress/revision/outcome/active 모두 이전 상태,
  재열기 뒤 동일 의도로 한 번만 지급.
- 실제 native SQLite trigger의 RAISE(ABORT): progress 갱신 뒤 outcome 쓰기 실패에도 전체 rollback.
- **실제 SQLITE_FULL:** page quota를 현재 크기로 제한하고1MiB outcome을 써서 실패시킴.
  부분 progress/보상/outcome0, 기존 pending 보존, 후속 조회 가능, 정상 재열기·재시도 성공.
- 동일 완료100회 병렬 callback: 기록1·지급1·원래 결과 반환; 다른 mode의 같은 raw ID는 별도 outcome.
- 완료/삭제 반복 경합: deleted 승리, linked 이중 차감·재지급0, outcome result/config 해제.
- goal2개 동시 진척·earned→used 실패: 부분 전환0, 반복 사용 멱등, linked delete 후 used 보존.
- shared profile/config와 entitlement 동시 쓰기: 두 필드 보존; stale profile revision은 거절.
- preset6개 병렬 저장·favorite4번째: saved5/favorite3, 실패 rollback, 전부 삭제 후 재열기 시 부활0.
- start20개: active1개. cancel+replace 중 실패: old active 유지. stale clear가 새 mode 실행을 삭제하지 않음.
- 확정 전 sticker choice: 지급0. 확정 의도 변경: 거절. 48시간 전 paused 상태·시각·누적 pause 재열기 보존.
- malformed JSON/타입/enum/avatar/preset·row 누락·future version: 오류 전파, 자동 reset0.
- 오염된 원본 preferences fixture: 새 DB defaults만 읽으며 옛 데이터가 섞이지 않음.

### 중간 실패와 해소

- FAILED: 기본 generic iOS simulator 명령은 Flutter framework의 복수 아키텍처 확인에서255로 종료했다.
  실제 fat binary에 두 arch가 존재하는데 복합 문자열 검사에 실패한 로그를 확보했다.
  native config를 변경하지 않고 `ARCHS=arm64 ONLY_ACTIVE_ARCH=YES CODE_SIGNING_ALLOWED=NO`로
  실제 프로젝트를 빌드해 통과했다. 특정 simulator를 지정한 Flutter integration build도 통과했다.
  [오류 발췌](p2_evidence/ios-generic-architecture-failure.log) 참조.
- FAILED: 구버전 Darwin의 execute(PRAGMA busy_timeout)는 결과 row를 반환해 오류가 났다.
  플랫폼 모두에 맞는 rawQuery로 수정했다.
- FAILED: 구버전2.4.2의 disk-full 후 대기/rollback 오류는 위 패키지 갱신으로 해결했다.
  [구버전 실패 로그](p2_evidence/rejected-2.4.2-ios-full.log)를 보존했다.
- 호스트 시험의 잘못된 helper 참조, 이미 취소된 ID의 no-op을 예외로 기대한 assertion,
  새 timer 시작 전 오래된 관찰 revision을 재사용한 fixture를 수정했다. 실제 원자성 검사를 약화하지 않았다.
- 기존 Android AVD는 설치 공간 부족으로 실패했다. Flutter가 재설치를 시도한 로그도 남겼다.
  최종 검증은 /tmp에 새12GB AVD를 만들어 수행했다. 물리 기기에는 설치하지 않았다.

최종 실패·확인된 기존 Timey/P1 회귀는 **0개**다. 로그의 예상 예외는 실패 주입과 구분한다.

## 8. 보존과 생성 출력

VERIFIED: Yamyam HEAD `254feea3c4e33dea179dc86db838dcff94eafab1`, 기존 dirty4개 및
`.git` 제외7,540개 파일의 경로·내용이 P0 원본 스냅샷과 같다. 변경·삭제·추가0이다.
[보존 근거](p2_evidence/preservation.json) 참조.

원본 preferences·사진·사전 출시 앱 데이터는 탐색/변환하지 않았다.
`pub get`의 .dart_tool/plugin metadata, build/, iOS Generated.xcconfig/SPM 출력,
/tmp의 AOT 산출물·검증 AVD·실험 DB는 생성물이다.
재현용 로그/JSON과 추적 중인 macOS registrant 추가만 소스 변경과 함께 남겼다.
실험 DB는 실행마다 고유 이름으로 만들고 그 파일만 정리했으며 production 기본 DB를 삭제하지 않았다.
테스트가 남긴 iOS 임시 target 생성 설정은 기본 lib/main.dart로 재생성했다.
앱 버전·build number·Application/Bundle ID·상품 ID·App Store 설정 변경0, P2 commit/push0이다.

## 9. preview→production 연결의 남은 작업

P1 preview는 임시 integration scaffold이며 별도 장기 앱 구조로 확장하지 않았다.
P2에는 새로운 navigation controller나 별도 Navigator가 없다.

- **P3:** 기존 ModeSelectionScreen/ModeNavigationController의 homeBuilder에 실제 Meal 화면과
  고정 mealtime facade를 주입한다. Meal 전용 모델/validator/완료 정책은 원본 Y 소스에서 별도로 옮긴다.
  fake Meal home/result를 단계적으로 대체하며 release에서는 계속 비노출로 둔다.
- **P4:** shared profile·실제 단일 Timey 구매 owner에 shared 저장 adapter를 연결한다.
  사진의 durable 파일 먼저 쓰기→DB 참조 commit, 구매 cache 실패/ack 구분과 실제 restore는 여기서 검증한다.
- **P5:** root session coordinator가 하나의 DB session envelope/controller를 소유한다.
  실제 Daily home/result도 같은 navigation 구성으로 교체하고 ModeHomeHeader callback을 연결한다.
  실제 ResultScreen의 popUntil(route.isFirst), 양 home의24h 자동 clear와 직접 완료 처리를 대체해야 한다.
  결과 홈 이동은 returnToHome(originMode), selector에서 결과 진입은 origin home+result stack을 재사용한다.
  unacknowledged outcome/DB 오류 UI와 active conflict·완료 복구를 연결한 뒤 공개한다.
- 실제 화면/저장 연결이 끝나면 UnificationPreview의 fake home/result·FakeModeShellService와
  불필요한 preview 전용 진입 코드를 제거한다. 공용 P1 navigation 컴포넌트와 그 계약 시험은 재사용한다.
  preview와 production에 서로 다른 routing 아키텍처를 만들지 않는다.

## 10. 남은 위험·P3 준비도

**PROPOSED 판정: P2 완료. P3의 Meal 모델/자산/서비스 이식을 시작할 수 있다. 이번에는 시작하지 않는다.**
두 테이블과 독립 namespace·현재 Daily 정책·native 실패 복구·실제 앱 dependency build 근거를 확보했다.
P3에서 Meal 타입에 맞는 DTO 검증·도메인 계산을 scoped transaction에 연결해야 한다.
이 보고서는 fake가 이미 실제 Meal 화면으로 바뀌었거나 production 기본 저장이 바뀌었다고 주장하지 않는다.

NOT RUN: iOS15/Android24 최소 OS·물리 기기, 프로세스 kill/전원 손실, 미래 unified schema update,
실제 store restore·계정 변경·receipt/ack 문제, iPad UI·큰 history 성능·사진 파일/DB 경계.
정상 reopen·page-quota 오류 복구를 실제 kill/update 검증으로 확대하지 않는다.
미래 schema 변경이 생길 때 그 버전용 onUpgrade/fixture를 추가하며 현재 파일을 reset으로 우회하지 않는다.
P0에서 기록된 기존 purchase controller 저장 실패 처리·실제 restore 조건은 P4/P7에서 해결할 영역이다.
현 Gradle/AGP/Kotlin은 검증된 Flutter에서 통과했지만 향후 지원 경고가 있어 SDK 업그레이드 전 확인이 필요하다.

수동 확인할 영역/흐름:

1. 기본 Timey의 안내·이름·홈·프리셋·타이머 완료·받기/건너뛰기·기록/목표.
2. debug preview=true의 모드 선택/전환·결과 홈/시스템 back·background/resume.
3. 실제 구매 복원·진행 세션 재시작·알람·세로/가로 화면은 실기기 회귀 대상으로 유지.

이번에는 widget/native 자동 시험과 빌드를 수행했으며 수동 실기기 조작은 하지 않았다.
**P2에서 중단한다. P3 이상 기능을 구현하지 않았고 P2 변경은 미커밋 상태다.**
