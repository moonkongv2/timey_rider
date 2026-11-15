# P5 전역 세션 소유권·실제 모드 통합 구현 보고서

작성: 2026-11-15. 개정 v2 설계 01~07과 P0~P4 보고서, 현재 소스를 기준으로 **P5-a/P5-b/P5-c의 통합 개발 경로만** 구현했다. P6/P7 제품 변경은 하지 않았다.

VERIFIED=소스 또는 실행으로 확인, FAILED=실패 이력, NOT RUN=미실행, PROPOSED=준비도·후속 판단이다. 실제 기기를 사용했다고 주장하지 않는다.

## 1. 시작 상태·변경 보존

| 항목 | 결과 |
|---|---|
| VERIFIED — Timey HEAD | `main` / `7b06e0ff18cfee43ca3d8d3c54f07677aa6c9dcc` |
| VERIFIED — 시작 트리 | P3/P4 구현·자산·보고서·evidence가 미커밋 상태. 그 위에 P5를 추가했다. P3/P4를 커밋한 상태로 간주하지 않는다. |
| VERIFIED — 과거 HEAD 변경 | P0의 예상치 못한 HEAD 변경 기록은 과거 이력이다. 이번 시작 HEAD는 P4 보고서와 일치하며, P5 중 HEAD 변경은 없다. |
| VERIFIED — Yamyam | `fix/road-viewport-sizing` / `254feea3c4e33dea179dc86db838dcff94eafab1`. 소스·기존 미커밋 변경을 보존했다. 이 저장소에서 test/pub get/build를 실행하지 않았다. |
| VERIFIED — 의존성·식별자 | 새 dependency 0. P5의 pubspec/lock 변경 0. `1.0.0+2`, Bundle/application ID, Timey IAP 상품 ID, 서명·스토어 설정 유지. |
| VERIFIED — 안전 | reset/clean/stash/commit/push·데이터 이관·Yamyam 수정·Console 작업 없음. |

시작 파일 hash와 종료 파일을 비교해 P5의 수정·추가 파일을 따로 집계했다. P3/P4 보고서/evidence 및 기존 자산 등 관련 없는 파일은 유지했다. 상세 목록은 [changes.json](p5_evidence/changes.json), 보존 증거는 [preservation.json](p5_evidence/preservation.json)에 있다.

## 2. 현재 소스 조사와 설계 차이

**VERIFIED:** P4까지는 실제 모드 홈과 공유 프로필/구매 owner가 있었으나, 두 TimerScreen이 각각 계산 controller를 생성·dispose하고 저장/복구·결과 이동을 직접 처리했다. Daily result의 기본 저장소·재시작 경로, 양 홈의 직접 pending 처리도 P5 연결 대상이었다. 이를 이미 전역 세션 통합이 완료된 구조로 가정하지 않았다.

- 통합 경로의 timer/result/retry/recovery에 SQLite 서비스와 전역 handle을 전달했다. Daily의 기존 SharedPreferences 구현을 통합 저장소로 호출하지 않는다.
- 기존 release Timey 경로는 명시 게이트 밖에 남아 있다. 따라서 그 경로의 원래 저장 backend까지 교체했다고 주장하지 않는다. 과거 데이터 import/fallback/dual write는 추가하지 않았다.
- 계획의 P5-c는 공개 전환까지 기술하지만, 사용자는 필수 검증 전 release gate 보존을 요구했다. 이번에는 실제 두 모드 전환을 개발 opt-in 경로에서 완성하고 release 비노출을 유지했다. 공개/실기기 최종 수락은 별도다.

## 3. P5-a — 단일 root 세션 owner

| 구성 | 소유권·역할 |
|---|---|
| `SharedAppController` | 기존 root owner를 재사용. 프로필·Timey 구매 controller 하나와 `ActiveSessionCoordinator` 하나를 소유한다. |
| `ActiveSessionCoordinator` | 명령 큐, 단일 durable active slot, 현재 mode handle 하나, 화면 밖 clock/deadline, 미확인 outcome 목록, 앱 foreground 상태를 관리한다. |
| `UnifiedSessionHandle` | 원래 ActivityTimerController 또는 MealTimerController 하나를 소유한다. 화면은 generation이 붙은 handle을 빌린다. |
| `Coordinated*Store/Progress` | P2/P3 facade의 명령을 동일 큐로 전달한다. mode key·revision·화면 generation을 확인한다. 별도 저장 framework가 아니다. |
| `PresentationLeaseOwner` / `SessionAudioLease` | 보이는 화면의 orientation/awake·타이머 음향 명령을 직렬화한다. 오래된 cleanup이 새 화면 자원을 해제하지 못한다. |

**VERIFIED:** 화면을 나가도 실행/paused 상태와 세션 ID를 보존한다. 화면 dispose는 listener·animation·video/voice 등 UI 자원을 반납하고, 빌린 계산 controller를 직접 dispose하지 않는다. 화면 밖에서는 16ms 렌더 ticker를 중단하고 가벼운 도착 deadline만 둔다. 복귀 시 wall clock으로 갱신한다. Meal의 도착 후 overtime과 Daily의 도착 시 ticker 중단 정책을 구분했다.

완료 또는 교체된 handle은 tick을 멈춰 retire한다. 완료 주행 연출이 아직 화면에 남아 있으면 controller를 즉시 dispose하지 않고, 해당 화면이 반납할 때 정리한다. 이로써 완료 transaction 직후 AnimatedBuilder의 disposed-controller 사용을 막는다. retire된 controller는 active timer가 아니다.

시계가 뒤로 이동하면 elapsed와 음수 pause 증가분을 clamp한다. 정상 시간 흐름의 계산은 유지했다. 이 clock 역행 보정은 SQLite의 음수 pause 금지와 v2 복구 요구에 따른 명시적 통합 변경이다. 큰 앞으로 이동·48시간 경과는 도착 확인 상태이며 자동 보상 사유가 아니다.

## 4. 시작 충돌·transaction·복구 경계

**VERIFIED — 새 시작:** 기존 active가 없으면 연출 시작 전에 단일 slot을 durable 예약한다. 예약은 `phase=paused`, `motivationState.preparing=true`이며 별도 schema/table이 아니다. 원래 시작 연출이 끝나면 `beginPreparedSession` transaction이 실제 시작 시각을 한 번 저장한 뒤 controller를 시작한다. 연출 시간을 실제 활동 시간에 포함시키지 않는다. 시작 저장 실패는 명시 retry가 가능하고 같은 ID로 재시도한다.

**VERIFIED — 충돌:** 진행 중인 타이머가 있으면 다음 선택을 보여준다.

1. 기존 타이머로 돌아가기.
2. 기존 타이머를 명시적으로 취소하고 새 타이머 시작.
3. 현재 화면에 머무르기.

선택을 시작할 때 읽은 key/revision을 cancel+start에 전달한다. P2의 단일 replacement transaction이 old canceled outcome과 new 예약을 함께 저장한다. dialog 이후 다른 명령으로 상태가 바뀌면 오래된 승인을 거절한다. pending 완료/스티커 선택에는 **결과 확인 / 머무르기만** 허용한다.

**VERIFIED — 원자적 완료:** P2의 두 테이블(`app_state`, `session_outcomes`)과 고정 `database.daily`/`database.mealtime` facade를 그대로 사용한다. progress·history·reward·outcome·active 해제는 기존 completion transaction 안에서 처리한다. intent를 먼저 durable 저장하며, mode별 계산은 최신 progress를 읽는 transaction 안에서 실행한다. SQL을 frame마다 실행하지 않는다.

| 상태 | 재실행·재시도 처리 |
|---|---|
| running/paused/preparing | 같은 `(mode, sessionId)`와 config·pause·milestone/runtime 설정을 복구. 24h 자동 clear 없음. |
| Meal 도착, 미확정 | 도착/초과 상태 유지. 사용자 완료/미완료 확인 전 스티커 없음. |
| Daily 스티커 미선택 | `awaitingStickerChoice` 유지. 새 시작·취소로 결과를 버리지 못한다. |
| Meal 확정 pending / Daily 확정 choice | 저장된 동일 intent로 완료 transaction 재시도. 재확인·이중 지급 없음. |
| completed, 미확인 | active slot을 점유하지 않는 outcome 링크 유지. 새 타이머와 동시에 보존 가능. |
| 결과 홈·닫기·재시작 | 확인한 completed outcome만 ack. Daily 미선택 결과는 닫아도 pending 유지. ack 실패는 링크를 남긴다. |
| 삭제된 결과 | tombstone이 재기록을 막는다. 연결 삭제는 해당 mode history/inventory/goal만 변경한다. |

기존 Daily 결과를 다시 보는 동안 더 새로운 Daily 결과가 선택 대기 중일 수 있다. 이 경우에는 canonical recorded outcome을 결과 화면에 주입하여 새 pending intent를 수정하거나 clear하지 않는다.

## 5. P5-b/P5-c — 실제 화면·origin navigation

**VERIFIED:** `UnifiedModeShell`은 기존 ModeSelectionScreen/ModeNavigationController/ModeHomeHeader를 사용한다. 하나의 MaterialApp·Navigator를 유지한다. 실제 main opt-in은 fake home/result를 거치지 않는다. P1 fake harness는 기존 명시 주입 회귀 테스트 용도로 남겼다.

- Daily의 실제 타이머·결과·스티커 선택·pending·기록·스티커·목표·preset/recent를 SQLite 서비스에 연결했다.
- Meal의 실제 홈·재개·조기/도착/초과/미완료·자동 보상·기록·연결 삭제는 원래 모드 정책을 유지한다.
- 통합 화면의 뒤로 가기는 취소가 아닌 origin home 복귀다. 결과·삭제 cleanup·재시작도 ModeNavigationController 계약으로 이동한다. 기존 production 전용 fallback은 게이트 밖에서 유지한다.
- 양 홈의 통합 pending commit/clear는 coordinator로 넘겼다. Daily 통합 홈은 24h expiry를 사용하지 않는다.
- 실제 Daily picker/builder/saved/recent/direct start에서 `meal`의 선택·신규 저장·시작을 차단했다. 옛 preset 변환·역사 표시·migration UI는 만들지 않았다.
- cold launch는 selector에서 시작하며 DB 복구 banner를 표시한다. warm lifecycle 복귀는 화면을 selector로 강제 재구성하지 않는다.
- native 구매창 상태에서는 navigation/start를 차단하고 장기 pending이면 모드 이동을 허용한다. 구매 owner/stream을 새로 만들지 않는다.

## 6. 화면 밖 도착·음향·공유 상태

**VERIFIED:** 다른 모드/selector에서 도착하면 global banner를 표시한다. 결과 화면을 강제로 push하지 않는다. 결과 확인 시 원래 모드의 실제 타이머/결과를 연다. 여러 미확인 결과는 보존되며 실행 중 세션과 별도로 확인할 수 있다.

foreground 도착 알람은 root의 단일 lease로 제어하고 해당 세션의 sound/runtime 설정을 따른다. 확인/음소거는 해당 key의 `alarmAcknowledged`를 SQLite에 저장한다. running 타이머를 열었다는 이유로 미래 알람을 미리 끄지 않으며, 오래된 callback은 다른 mode의 알람을 끄지 못한다. foreground 이탈 후 대기 중이던 재생 명령도 새로 실행하지 않는다.

두 모드가 사용하는 기존 타이머 음원 경로·기본 볼륨이 같음을 확인해 Timey player group을 공유한다. 화면은 generation이 붙은 adapter를 빌린다. 결과/홈 전환 시 awake 해제와 최신 orientation 명령을 보존하며, timer→result에서 불필요한 portrait 강제 전환을 하지 않는다. 별도 native notification 예약은 추가하지 않았다.

공유 이름·사진·선택 차량·구매 권한은 계속 P4 owner에서 온다. 실행 config/outcome의 avatar reference는 세션 snapshot으로 보존하며 파일 삭제 기능을 추가하지 않았다. Meal/Daily progress·보상·goal은 공유 프로필이나 공용 지갑으로 합치지 않았다. Bundle ID/IAP ID·restore 정책 변경 없음.

## 7. 검증 결과

| 검사 | 상태·증거 |
|---|---|
| Flutter/Dart·플랫폼 | VERIFIED — Flutter 3.44.1 / Dart 3.12.1 / Xcode 27.2. P2 SDK·dependency·iOS15/Android24 하한 유지. |
| `flutter analyze --no-pub` | VERIFIED — No issues found. |
| `flutter test --no-pub` 전체 | VERIFIED — **1,037 통과 / 실패 0 / 기존 opt-in skip 1**. |
| 기존 bootstrap opt-in 별도 실행 | VERIFIED — 1 통과. selector·단일 앱/내비게이터·legacy preferences 미접근 유지. |
| P5 신규 자동 테스트 | VERIFIED — coordinator/SQLite 22, 실제 widget/navigation 9, presentation 경합 2 = 33개. |
| 최종 presentation 보정 후 관련 재검증 | VERIFIED — 실제 widget 9 + lease 2 통과. 기존 전체 suite 이후 portrait 강제 전환 제거만 별도 검증. |
| iOS 실제 sqflite | VERIFIED — simulator에서 최종 세션 22개 통과. |
| Android 실제 sqflite | VERIFIED — 격리 AVD에서 최종 세션 22개 통과. |
| 실제 프로세스 종료/재실행 | VERIFIED — iOS terminate, Android force-stop 후 각 5개 상태 복구·ID 유지·보상 중복 0. 아래 한계를 함께 적용. |
| iOS main native build | VERIFIED — unified opt-in, unsigned arm64 simulator BUILD SUCCEEDED. 기존 generic fat-ARCHS 문제는 P2 방식으로 우회. |
| Android main native build | VERIFIED — unified opt-in debug APK 생성. 기존 Kotlin/Gradle 향후 지원 경고 유지. |
| release gate | VERIFIED — preview=true Android arm64 release AOT에서도 unified shell/selector/banner 진입 marker 제거, 기존 Timey entry 유지. |
| 실제 StoreKit/Play Billing·실기기 수동 검사 | NOT RUN. |

테스트별 이름·소스·결과는 [test-results.json](p5_evidence/test-results.json), 명령/로그 hash와 native 결과는 [results.json](p5_evidence/results.json), 종료 probe는 [native-process-recovery.json](p5_evidence/native-process-recovery.json)에 있다.

### 실패 주입·경합 증거

**VERIFIED:** 동시 start 20회에 active 하나, switch 100회에 ID 유지·단일 purchase subscription, old view/revision/key 명령 거절, stale alarm ack 차단을 확인했다. 48h paused 복구·clock 역행/앞 이동·intro 재시작도 검사했다.

`beginPrepared`, `cancelOutcome`, `replacement`, 양 mode의 `completionProgress`/`completionOutcome`/`completionSession`에 실패를 주입했다. 완료 실패 시 부분 기록/스티커 0, 확정 intent 유지, 재시도·재실행 후 한 번 적용을 확인했다. 반복 Daily 선택/완료 10회, 완료·삭제 경합과 tombstone, 다른 mode 상태 불변도 확인했다.

native 종료 probe는 production DB와 별개인 `p5_process_probe_<runId>/`의 테스트 DB 다섯 개를 사용한다. 열린 SQLite 연결을 남긴 live 프로세스를 호스트에서 종료한 뒤 새 프로세스가 running Daily, paused Meal, 미선택 Daily, 확정 Meal, 저장된 Daily outcome을 확인했다. 시간 경과는 **fake clock +48h**이며 실제 48시간 실험이 아니다. 이 시험은 물리 전원 차단·쓰기 도중 OS crash·기기 잠금 상태 알람의 증거가 아니다.

## 8. FAILED 이력·수정

- FAILED → VERIFIED: root 생성 시 즉시 audio player를 만들면 widget 환경에서 MissingPluginException이 발생했다. 지연 생성과 root 음향 lease로 정리했다.
- FAILED → VERIFIED: 배너 표시 유무에 따라 Navigator subtree가 재배치되고, 완료 직후 아직 보이는 controller가 dispose되는 문제가 실제 완료 widget 테스트에서 발견됐다. 고정 wrapper·captured screen·retire/반납 경계로 수정했다.
- FAILED → VERIFIED: Navigator 바깥 배너의 tooltip에는 Overlay가 없었다. 접근 가능한 text action으로 바꿨다.
- FAILED → VERIFIED: 가짜 비동기 시계에서 종료/연출 future를 진행하지 않아 대기하던 테스트, 잘못된 테스트 파일명·API명, Meal fixture 결과 포맷 가정은 harness에서 수정했다. 앱 동작을 바꿔 테스트를 맞추지 않았다.
- FAILED → VERIFIED: Android 종료 probe의 첫 read는 Flutter integration runner가 기본적으로 앱을 uninstall해 fixture가 사라졌다. SDK의 해당 옵션·구현을 확인하고 `--no-uninstall`로 재실행했다. 파일 존재를 확인한 뒤 새 프로세스에서 5개 복구를 통과했다. 제품의 DB 초기화 문제로 분류하지 않는다.
- 의도적 종료: write probe의 exit 79 / “did not complete”는 live 앱을 호스트에서 종료한 예상 결과다. read 성공과 구분해 기록한다.
- 도구 생성 수정: `dart fix`가 불필요한 dev dependency를 pubspec에 넣어 즉시 제거했다. 최종 pubspec/lock은 P5 시작 hash와 같다.

기존 Timey 기능의 미해결 자동 테스트 회귀는 없다. 기존 native toolchain 경고와 수동 확인 공백은 다음 절에 남긴다.

## 9. 변경 파일·생성 출력 구분

**VERIFIED:** P5에서 기존 Dart 20개를 수정하고 Dart 13개를 추가했다. 그 외 이 보고서와 `p5_evidence/`를 추가했다. 전체 Git diff는 미커밋 P3/P4도 포함하므로 P5 변경량과 혼동하지 않는다.

- root/navigation: app, route observer, navigation controller, 실제 unified shell 및 P1 fake harness 경계.
- 실제 양 모드 home/timer/result, 공유 mode home·scope·controller.
- 기존 계산 controller 두 개: 화면 ticker 제어, 실제 start 시각 주입, restore, 음수 pause clamp.
- storage: 준비된 세션 시작 transaction, Daily runtime 설정 보존, canonical Daily 기록 decoder. **두 테이블 schema/version 유지.**
- 신규 `lib/shared/session/`: coordinator, scoped adapters, navigation/actions/banner, presentation/audio lease, 새 안내문 5개 언어.
- 테스트: `test/shared/global_session*`, `presentation_lease_test`, 공통 native/FFI 시나리오와 native 종료 probe.

Flutter/Gradle/Xcode의 `build/`, `.dart_tool/`, iOS ephemeral/Generated.xcconfig, simulator/AVD 내 fixture·앱 설치물과 `/private/tmp/timey-p5/` 로그는 **생성 출력**이다. 앱 버전·서명·plugin dependency source 변경으로 취급하지 않는다. iOS target은 마지막에 `lib/main.dart`로 복원했다. 보고서 evidence는 원본 로그를 whitespace 정규화하거나 요약한 의도적 산출물이며 원본 hash를 보관한다.

## 10. 남은 수동 확인·제한

**NOT RUN — 사용자가 확인할 앱 영역:**

1. `flutter run --dart-define=ENABLE_UNIFICATION_PREVIEW=true`로 selector → 양 홈 → 타이머 → 홈 → 다른 mode → 기존 타이머 복귀. paused 상태와 모드 변경 중 도착 banner/음소거 확인.
2. Meal 조기/도착/초과/미완료, Daily 활동별 완료/시간 종료와 스티커 선택/건너뛰기. 기록·스티커·목표·연결 삭제가 자기 mode만 바꾸는지 확인.
3. 양 mode 결과의 뒤로/홈/재시작, Daily 미선택 결과를 닫은 뒤 복구, 앱 강제 종료/재실행, 사진·차량 설정과 실제 기기 회전/잠금·오디오 출력 확인.
4. 실제 iPhone/iPad StoreKit/sandbox/TestFlight 및 Android Play license tester의 구매/취소/pending/restore/오류 회복. 단일 root listener·세션 ID 유지·이미 소유한 권한 유지 확인.

background/종료 상태의 정확한 native 예약 알람은 구현하지 않았다. 실제 기기 StoreKit/Play Billing, 물리 전원 손실, 최소 OS 기기, 장시간 성능·memory/video decoder 계측, 실제 후속 앱 업데이트 시험은 NOT RUN이다. P1에서 남은 제품 문구·전체 locale/접근성 정리는 P6 범위이며 이번에 확장하지 않았다. 기존 Kotlin plugin 관련 향후 Flutter 지원 경고도 별도 toolchain 작업이다.

## 11. P5 수락·P6 준비도

- [x] VERIFIED — 단일 root 세션 owner와 화면 수명 분리, 새 시작 충돌·원자 교체.
- [x] VERIFIED — 실제 양 mode SQLite timer/result/pending·origin navigation, 별도 보상 규칙·mode 격리.
- [x] VERIFIED — transaction rollback·반복 callback·삭제 경합·화면 generation·DB reopen·실제 프로세스 재실행.
- [x] VERIFIED — cold selector/복구 banner, 다른 mode 도착 안내, 알람 ack·visible presentation lease.
- [x] VERIFIED — 기존 Timey·P1~P4 테스트 유지, 공유 profile/IAP owner 재사용, native build 통과.
- [x] VERIFIED — P6/P7 기능·Yamyam 변경·migration·commit/push·스토어 설정 변경 없음.
- [ ] NOT RUN — 사용자 수동 확인, 실제 기기 구매/restore·음향/회전·잠금 검사.
- [ ] PROPOSED — public release gate 해제 및 출시 최종 수락. 이번 작업에서 하지 않았다.

**PROPOSED 판정: P5 구현 및 자동 검증 완료. P6 개발을 시작할 수 있다.** 공개 전환/출시 수락은 위 수동·실기기 검증 후 별도로 판단한다. 현재 release build는 기존 Timey 경로를 유지한다.

**P5에서 중단한다. P6를 구현하거나 커밋·푸시하지 않았다.**
