# P4 공유 프로필·구매 통합 구현 보고서

작성: 2026-11-15. 시작 기준은 P2 커밋과 미커밋 P3 구현이다. 개정 v2 설계 및 P3 보고서를 따랐으며 **P4-a/P4-b만** 구현했다.
VERIFIED=소스·실행 증거 확인, FAILED=실패 이력, NOT RUN=미실행, PROPOSED=후속 작업·준비도 판단이다.
사용자가 P3 수동 확인을 P4 이후로 미룬 사실을 기록한다. 이번에도 수동 실기기 시험을 통과했다고 주장하지 않는다.

## 1. 저장소·환경·변경 보존

| 항목 | 확인 결과 |
|---|---|
| VERIFIED — Timey branch/HEAD | `main` / `7b06e0ff18cfee43ca3d8d3c54f07677aa6c9dcc` |
| VERIFIED — 시작 트리 | P3 변경이 미커밋 상태. 기존 3개 tracked 수정과 Meal 소스·자산·테스트·보고서/evidence 등을 보존하고 그 위에 P4를 추가 |
| VERIFIED — Yamyam | `fix/road-viewport-sizing` / `254feea3c4e33dea179dc86db838dcff94eafab1`, read-only |
| VERIFIED — Y 기존 변경 | `docs/TIMER_END_ALARM_IMPLEMENTATION_PLAN.md`, `lib/widgets/road_view.dart`, `test/road_view_test.dart`, `test/timer_end_alarm_test.dart` 유지 |
| VERIFIED — 도구 | Flutter 3.44.1 / Dart 3.12.1 / Xcode 27.2 / macOS arm64 |
| VERIFIED — 실제 실행 대상 | iPhone 16 Pro iOS18.6 simulator, 격리 Timey_P2 AVD Android17/API37 arm64 |
| VERIFIED — SDK 정책 | P2의 Dart>=3.12.1, Flutter>=3.44.1, iOS15/Android24 하한 유지 |
| VERIFIED — package·버전·식별자 | 새 dependency0, pubspec/lock의 P4 수정0, `1.0.0+2` 및 Bundle/application ID·상품 ID·서명/store 설정 변경0 |

P0에서 기록한 과거 예상치 못한 HEAD 변경은 기존 이력이며, 이번 시작/종료 HEAD는 동일하다.
P3에서 이미 수정한 pubspec 자산 선언·Meal 자산·P3 보고서/evidence는 P4 변경으로 귀속하지 않는다.
Yamyam에서 pub get/test/build를 실행하지 않았고 시작/종료 source·자산 hash와 Git 상태를 비교했다.
자세한 보존 결과는 [preservation.json](p4_evidence/preservation.json)에 있다. reset/clean/stash/commit/push는 실행하지 않았다.

## 2. P4-a — 공유 프로필 owner

**VERIFIED:** `SharedAppController` 한 개를 application root에서 소유한다. `SharedAppScope`를 기존 MaterialApp의 **유일한 Navigator 위**에 설치해 push된 설정·아바타·구매 화면도 같은 owner를 사용한다.
owner는 기존 `LocalStateDatabase` 한 connection, shared profile snapshot, mode 설정 projection, Timey 구매 controller 하나를 관리한다.
mode별 profile 저장소나 별도 entitlement 복사본을 만들지 않았다. 화면의 config는 DB/shared owner에서 파생한 UI draft 또는 세션 snapshot이다.

- P3의 preview-local `_profile` 메모리 projection을 제거했다. 실제 Meal·Daily 홈은 DB에 영속한 이름·선택 차량·차량별 사진/transform을 관찰한다.
- P1의 ModeSelectionScreen/ModeNavigationController/ModeHomeHeader 및 하나의 navigation 구조를 재사용했다.
- 실제 개발 경로에서는 Daily도 기존 HomeScreen에 P2 서비스와 공유 profile/권한을 주입한다. 명시 fake 주입을 사용하는 P1 테스트 경로는 유지한다.
- 설정·아바타 화면은 저장 성공을 확인한 뒤 공유 state와 성공 안내를 갱신한다. DB 실패 시 기존 profile을 유지하고 재시도할 수 있다.
- 초기화는 single-flight이며 DB·Documents 읽기 오류를 숨겨 빈 profile로 초기화하지 않는다. 실패 후 retry에도 구매 stream을 두 번 구독하지 않는다.
- shared owner 종료 시 profile 명령과 이미 큐에 든 구매 delivery를 마친 뒤 소유 DB를 닫는다.

**VERIFIED — stale draft 방지:** 화면이 편집을 시작한 baseline과 새 draft의 실제 차이만 계산한다. 서로 다른 이름/차량 수정이나 차량별 avatar map 변경이 다른 필드를 지우지 않는다.
mode 설정도 변경한 필드만 최신 owner 설정에 합쳐 저장한다. 이전 세션·결과의 runtime 설정 callback으로 최신 이름·사진·기본 시간·다른 설정을 되돌리지 않는다.
Meal의 저장된 결과 경로는 원본처럼 motivation 설정만 홈에 반영한다.

## 3. 아바타 파일·DB 참조 무결성

**VERIFIED:** `UnifiedAvatarImageService`는 `Documents/unified_avatar_images/` 전용이다. Documents 오류를 systemTemp로 우회하지 않는다.

순서는 다음과 같다.

1. 사용자가 고른 이미지를 기존 이미지 정규화 코드로 PNG 처리한다. 잘못된 이미지면 오류다.
2. secure random 파일명으로 새 파일을 만들고 `flush: true`로 쓴다. 기록한 bytes를 다시 읽어 일치를 확인한다.
3. 새로 도입하는 파일 참조가 실제로 존재하는지 확인한 뒤 profile transaction을 실행한다.
4. DB에는 `unified_avatar_images/…png` 상대 경로를 저장하고 UI에서는 현재 Documents base로 해석한다.

profile뿐 아니라 양 mode의 active/pending/outcome config에도 같은 상대 경로 codec을 적용했다. UI에 보여줄 때만 절대 경로로 변환한다.
DB close/reopen 및 Documents root 이동 이후 같은 사진·transform이 다시 해석되는 것을 시험했다.
파일 쓰기 실패는 profile을 변경하지 않는다. DB 저장 실패는 이전 profile을 유지하고 이미 쓴 새 파일을 retry용으로 남긴다.
기존 참조의 파일이 사라지면 metadata를 지우지 않고 missing 상태를 유지하며 기존 기본 라이더/사진 경고 표시 경로를 사용한다.

**VERIFIED — 보수적 삭제 정책:** P4의 unified 파일 서비스는 사진을 자동 삭제하지 않는다. profile에서 사진을 바꾸거나 기본 라이더로 돌아가도 active/복구 가능한 outcome의 사진을 보존한다.
명시적인 `deleteAvatarImage` 호출도 unified 서비스에서는 파일을 보존한다. 원본 legacy 파일 서비스의 일반 동작은 별도로 유지한다.

**PROPOSED:** 미참조 사진 GC는 후순위다. profile·active·미확인/보존 outcome·열려 있는 편집 draft의 참조와 동시 쓰기를 함께 다루기 전에는 삭제하지 않는다.
따라서 취소한 편집/실패한 DB 저장의 orphan 파일이 남을 수 있고 저장 공간이 늘어나는 한계가 있다. 참조 기반 GC 완료나 파일-DB의 단일 원자 transaction을 주장하지 않는다.
옛 앱의 사진 importer·fallback reader·이중 저장은 추가하지 않았다.

## 4. P4-b — Timey 구매 권한 owner와 오류 회복

**VERIFIED:** `VehiclePackPurchaseController`를 그대로 유일한 store owner로 사용한다. root 공유 owner가 그 state를 양 mode에 전달하며 화면별 controller/client/권한 cache를 만들지 않는다.
`MealtimeAccess`는 기존 Timey entitlement/state 및 보호자 확인이 포함된 구매·복원 callback을 전달하는 view adapter다.
Yamyam IAP controller/client/상품을 가져오지 않았다.

상품 ID는 기존 `VehicleUnlockCatalog`에서 유지한다.

| 플랫폼 | 상품 ID |
|---|---|
| Android | `vehicle_pack` |
| iOS | `com.timeyrider.vehicle_pack` |

**VERIFIED — 상태 구분:** `VehiclePackOwnership`의 loading/owned/notOwned/error와 기존 상품 조회·구매 중·pending·restoring·error 상태를 구분한다.
owned 상태에서 상품 조회/stream/recovery/restore가 실패해도 entitlement를 false로 내리지 않는다. 오류와 보유 권한은 함께 존재할 수 있으며 재시도 안내와 해제 상태가 유지된다.
Meal 설정의 상태 표시는 공용 Timey 5언어 구매 번들을 재사용한다.

| 경계 | P4 동작 |
|---|---|
| 상품 조회·buy·restore 중복 호출 | single-flight/명령 guard. native buy는 한 번만 호출 |
| pending 또는 저장 실패가 해결되지 않은 구매 | 새 구매 차단. 화면 이동으로 새 owner/구독을 만들지 않음 |
| 유효 purchased/restored | shared SQLite entitlement commit → 양 mode 알림 → 필요한 native complete/ack |
| cache 저장 실패 | 신규 해제 성공 표시0, native ack0, 같은 구매 retry 가능 |
| ack 실패 | 이미 durable한 권한 유지, error 표시, retry 시 cache 재지급 없이 ack 재시도 |
| ack 불필요 event 뒤 ack 필요 event | 앞선 dedup 때문에 나중의 필요한 ack를 건너뛰지 않음 |
| restore Future가 stream보다 먼저 반환 | 결과 이벤트를 최대 3초 기다림. callback 처리까지 기다린 뒤 empty 결과를 판단 |
| restore native Future 미완료 | bounded timeout 후 오류. cached owned 권한 유지 |
| timeout 뒤 늦은 정상 event | root 구독이 살아 있어 정상 수용·저장·전파 |
| 구매 준비/예외·stream 오류 | 이후 event queue가 막히지 않도록 처리; 저장·ack 실패를 분리 |

native 구매 중 mode 전환을 막고, 장기 pending은 구매 sheet를 닫아 mode를 바꿀 수 있게 했다. 재구매 guard는 유지한다.
기존 Timey production의 preferences entitlement store도 native write의 false 반환을 검사하고 unlock flag를 마지막에 저장한다.
이 보완은 원래 key/상품 ID/restore 기능을 유지하며, unified 경로의 실제 backend는 P2 SQLite adapter다. legacy preferences를 새 DB로 읽거나 이관하지 않는다.

## 5. DB transaction·mode 경계

P2의 **app_state, session_outcomes 두 테이블**, DB version1을 그대로 유지했다. schema 변경·migration·새 persistence framework는 없다.

- `shared.profile`은 고정 profile 필드만 patch한다. 차량별 avatar map은 변경한 차량 항목만 합치며 제거는 명시 null로 처리한다.
- shared transaction은 최신 row를 읽고 profile만 변경하므로 동시에 저장된 entitlement/onboarding을 덮어쓰지 않는다.
- `saveDailyConfig`/`saveMealtimeConfig`는 해당 mode 설정과 shared profile delta를 같은 transaction에 commit한다. 중간 실패는 두 쓰기를 모두 rollback한다.
- owner는 history/inventory/goal 계산·지급 명령을 갖지 않는다. 두 mode의 기존 고정 facade와 `mealSessionId`/`activitySessionId` 경계를 유지한다.
- profile/권한 변경이 실행 중 session의 config를 다시 쓰지 않는다. 사진/이름/차량 변경은 다음 실행의 profile projection에 적용된다.
- 기존 Daily 홈의 24h 자동 정리는 **unified SQLite 경로에서만 비활성화**했다. 기존 기본 Timey 경로의 동작은 유지한다. 새 DB의 오래된 session을 profile 확인 때문에 지우지 않는다.

마지막 항목은 새 저장 경계 보호이며 전역 타이머 coordinator 구현이 아니다. root owner는 timer clock/controller나 세션 취소/교체를 소유하지 않는다.

## 6. 변경 파일

P4 시작 시 존재했던 파일 중 의도된 변경은 20개다. P3까지의 미커밋 변경과 구분한 전체 목록·hash는 [changes.json](p4_evidence/changes.json)에 기록했다.

| 영역 | 주요 변경 |
|---|---|
| 새 shared/profile 5개 | SharedAppController, SharedAppScope, SharedModeHome, UnifiedAvatarImageService, SharedPurchaseStatus |
| root `app.dart` | lazy 공유 owner와 Navigator 위 scope, 공용 Timey 구매/복원 presenter, foreground recovery |
| UnificationPreview | P3의 임시 DB/profile owner를 제거하고 재사용 가능한 SharedModeHome을 주입. fake 테스트 진입 유지 |
| 양 mode home/settings/avatar | 공유 저장·권한 전파, 저장 완료 후 성공 표시, stale draft 보호 |
| Meal entry/access/progress/active store | 공유 owner 연결과 상대 경로 snapshot codec |
| P2 storage/adapter | shared profile patch·Meal composite 설정 transaction·Daily pending/active 경로 변환 |
| Timey 구매 controller/store/sheet | single-flight, 늦은 restore, cache/ack 분리, false write 검사, pending 닫기/재구매 보호 |
| ModeHomeHeader | native 구매 중 전환 버튼 차단 |
| 기존 테스트 2개 | 복원 직후 restoring → 대기 후 notFound를 확인하도록 timing 계약 갱신 |
| 새 테스트 | shared 3개 test 파일, 공용 scenario/fake 2개, native integration entry 1개 |
| 문서 | 본 보고서 및 p4_evidence |

P4 새 dependency·자산·native project·상품 설정·앱 버전 변경은 없다. 기존 P3 pubspec/자산 변경은 그대로다.
`.dart_tool/`, `build/`, `android/.gradle/`, iOS ephemeral/Generated.xcconfig 및 `/private/tmp/timey-p4/`의 DB·APK·app·AOT·원본 로그는 검증 생성물이다.
iOS integration의 임시 target은 config-only로 `lib/main.dart`를 재생성해 메인 앱 빌드 상태로 돌렸다.

## 7. 테스트·실패 주입 증거

| 검증 | 최종 결과 |
|---|---|
| `flutter analyze --no-pub` | VERIFIED — No issues found |
| `flutter test --no-pub --reporter json` | VERIFIED — **1,004 pass / 0 fail / 1 skip** |
| P4 신규 범위 | VERIFIED — native 공용 scenario19 + 구매 edge5 + 실제 화면5 = 29개 추가 |
| P1 opt-in bootstrap | VERIFIED — preview=true 별도 실행 1 pass |
| iOS native | VERIFIED — 동일 19개 scenario 통과, iOS18.6 simulator |
| Android native | VERIFIED — 동일 19개 scenario 통과, API37 격리 AVD |
| iOS main | VERIFIED — config-only 후 arm64 unsigned xcodebuild 성공 |
| Android main | VERIFIED — debug APK build 성공 |
| release guard | VERIFIED — preview=true Android arm64 release AOT에서 통합 selector/preview/실제 mode entry marker 부재; 기존 Timey entry 유지 |
| 실기기 수동 조작·실제 결제·서명/업로드 | NOT RUN |

정확한 명령·테스트별 결과·로그 hash는 [results.json](p4_evidence/results.json), [test-results.json](p4_evidence/test-results.json), [release-guard.json](p4_evidence/release-guard.json)에 있다.
로그 열람본은 CR/trailing whitespace만 정리했으며 iOS main은 명시한 build 요약이다. 원 로그는 `/private/tmp/timey-p4/`에 보존했다.

VERIFIED — 주요 실패 주입/회복:

1. profile+mode 설정 중 `configShared` throw → 두 row rollback, 기존 owner profile 유지, retry 성공.
2. 사진 flush 실패/누락/namespace 밖 경로 → metadata commit 없음. DB 실패 후 새 파일 보존·재시도 성공.
3. DB reopen·Documents root 이동 → 상대 경로 해석과 사진/transform 보존. 파일 분실은 metadata 삭제 없이 missing 표시.
4. 양 mode의 active·pending·recoverable outcome 사진 → profile 변경/삭제 요청 후에도 파일과 frozen config 유지.
5. profile와 purchase 동시 저장 → 이름·권한 모두 보존, Daily/Meal 지갑/goal/payload 불변.
6. entitlement DB 실패 → 해제/ack0. retry 후 권한 저장·ack1. ack 실패는 owned 유지, 중복 callback에서 ack만 retry.
7. product20/buy20/restore10 중복 호출 → native 요청 single-flight. pending stream 오류 뒤에도 재구매0.
8. 늦은 restore·빈 restore·native timeout·stream/query 오류 → cached owned 유지, 늦은 정상 event 전파.
9. stale 세션 draft와 최신 profile/설정 변경 경합 → 이름·사진·기본 시간 되돌림0, 독립 toggle 변경 모두 보존.
10. 실제 양 홈·pushed avatar route → owner/구매 구독1, MaterialApp/Navigator 각각1, DB 실패 시 성공 문구0·재시도 후 성공.
11. 48h 이상 된 Daily session → mode 홈 전환/profile 수정 후에도 기존 ID·이름 snapshot 보존.

native SQLite/파일 시험에서도 **IAP event는 명시적인 fake client 입력**이다. 실제 StoreKit/Play Billing 구매 성공 증거가 아니다.
iOS simulator generic architecture 문제는 P2에서 확인한 환경 한계여서 동일 arm64 직접 Xcode 경로를 사용했다. project 설정을 수정하지 않았다.
Android Gradle8.12/AGP8.9.1/Kotlin2.1.0의 향후 지원·built-in Kotlin 경고는 남지만 build는 성공했다.

## 8. FAILED 이력과 해소

- 최초 테스트의 Daily 기본 시간을 25분으로 잘못 가정: 실제 source의 2분 값을 유지하고 변경 전 값과 비교하도록 수정. 앱 동작을 바꾸지 않았다.
- widget 가상 시간과 별도 FFI isolate/종료 대기: widget은 실제 SQLite의 no-isolate factory를 사용하고 I/O·owner 종료를 가상 시간 종료 전에 완료하도록 fixture를 보완. native 시험은 원래 플랫폼 backend로 따로 검증.
- lazy avatar 목록·서로 다른 Meal/Daily 업로드 문구·버튼 hit 위치: 원본 문구와 실제 화면 위치를 반영해 테스트를 보완.
- 구매 준비 중 예외가 processing key를 남기는 경계: 준비/저장 실패 분기에서도 finally가 key를 해제하도록 보완, 후속 event 재시도 검증.
- 기존 구매 UI 테스트 2개가 즉시 notFound를 기대: 새 지연 restore 계약에 따라 restoring과 대기 후 notFound를 모두 검증하도록 갱신. 기존 결과/상품/보호자 기능은 유지.

최종 미해결 analyze/test/build 실패는 없다. 중간 실패와 최종 검증을 구별한다.

## 9. 미실행 실기기 결제 검증

NOT RUN — 실제 iPhone/iPad StoreKit·sandbox/TestFlight와 Android Play license tester에서 아래를 확인해야 한다.

- 실제 Timey 상품 조회·지역별 가격, 취소/interrupted/pending 및 늦은 승인·거절.
- 빈 local cache/재설치 뒤 실제 Timey 구매 복원, offline 재시작의 보유 권한 유지.
- restore Future와 실제 stream 시차·중복 event·계정 변경·지연 이벤트·timeout 후 성공.
- cache 저장 실패와 native ack 실패의 retry, 앱 종료/kill 후 미완료 transaction 재처리.
- native 구매창 동안 inactive/resumed·mode 전환, 장기 pending의 이동 및 재구매 차단.
- 실제 Gallery 권한/사진 저장 실패, 사진 저장 직후 kill·DB 실패·재실행, iPad/Android 회전과 큰 글자.

local cache를 서버 영수증 검증·실시간 취소/revocation·부정 구매 방지로 설명하지 않는다. 별도 Yamyam bundle 구매를 Timey 권한으로 인정하지 않는다.
현재 store configuration과 Console 상태를 수정/조회하거나 구매·업로드하지 않았다. 물리 전원 손실·미래 unified update·최소 OS 기기 시험도 NOT RUN이다.

## 10. P5 준비도·남은 연결

- [x] VERIFIED — root 공유 profile owner·Timey IAP controller/stream 각각1.
- [x] VERIFIED — P3 임시 메모리 profile을 실제 shared SQLite owner로 교체; 양 실제 홈/편집/권한 전파.
- [x] VERIFIED — 파일 먼저 flush→DB 상대 참조, active/outcome snapshot 파일 보존.
- [x] VERIFIED — mode 지갑/기록/goal 경계 유지, stale UI 및 동시 저장 보호.
- [x] VERIFIED — loading/owned/notOwned/error, 지연 restore·cache/ack 오류·retry 계약 시험.
- [x] VERIFIED — 기존 Timey/P1/P2/P3 회귀·native build·release 비노출.
- [x] VERIFIED — Yamyam 수정0, commit/push0, store/식별자/버전 변경0.

**PROPOSED 판정: P4 완료. P5 구현을 시작할 수 있다. 공개 전환/출시 준비 완료 판정은 아니다.**

P5에 남긴 작업:

1. 전역 ActiveSessionCoordinator·start 충돌·cancel+start·controller 수명·화면 밖 timer/alarm/lease. P4 SharedAppController는 이를 구현하지 않는다.
2. 실제 Daily의 전체 unified timer/result/pending/ack와 origin home 이동, 양 mode 전역 결과 안내를 연결한다. P4의 실제 Daily 홈 projection을 전체 Daily/P5 통합 완료로 설명하지 않는다.
3. P1 fake service/불필요한 preview bootstrap을 제거하되 기존 navigation 컴포넌트를 재사용한다. 새 Navigator를 만들지 않는다.
4. 참조 기반 photo GC는 별도 명시 작업으로 남긴다. 안전한 삭제 전까지 파일을 보존한다.
5. 공용 selector/header의 한국어 전용 문구와 일부 Meal 브랜드 표현은 P6 번역/제품 정리에서 처리한다.

개발 실행은 `flutter run --dart-define=ENABLE_UNIFICATION_PREVIEW=true`이며 release는 기존 Timey 경로다.
P4 이후 사용자가 수동 확인할 영역:

1. Meal에서 이름·무료/보유 차량·사진/transform 수정 → Daily 및 재실행에서 같은 값 확인, 반대 방향도 확인.
2. 기존 진행 session/저장 결과의 이름·차량·사진 snapshot을 유지한 채 다음 실행에 새 profile이 적용되는지 확인.
3. 보호자 gate→상품/구매/복원, pending 중 이동/재구매 차단, offline/일시 오류 뒤 권한 유지.
4. 양 mode의 기록·스티커·목표가 섞이지 않는지 확인하고 기본 Timey의 타이머·스티커 받기/건너뛰기·기록 흐름을 회귀 확인.

**P4에서 중단한다. P5를 시작하지 않았고 커밋·푸시하지 않았다.**
