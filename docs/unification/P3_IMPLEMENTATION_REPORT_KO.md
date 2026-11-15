# P3 Mealtime 기능 통합 구현 보고서

작성: 2026-11-14. 범위는 **P3-a/P3-b만**이다. 개정 v2 설계 01~07과 P0/P1/P2 보고서, 양 저장소의 실제 작업 트리를 기준으로 구현했다.
VERIFIED=실행/소스/산출물로 확인, FAILED=실패 기록, NOT RUN=미실행, PROPOSED=후속 작업 및 준비도 판단이다.

## 1. 저장소·환경 및 원본 동작 조사

| 항목 | 확인 결과 |
|---|---|
| VERIFIED — Timey branch/시작 HEAD | `main` / `7b06e0ff18cfee43ca3d8d3c54f07677aa6c9dcc` |
| VERIFIED — 선행 커밋 | 사용자 승인에 따라 P2를 `feat(unification): implement P2 SQLite persistence`로 커밋했다. P3는 미커밋이다. |
| VERIFIED — P3 시작 작업 트리 | clean. P2 외의 기존 변경을 함께 커밋하거나 버린 파일 없음. |
| VERIFIED — Yamyam HEAD/branch | `254feea3c4e33dea179dc86db838dcff94eafab1` / `fix/road-viewport-sizing` |
| VERIFIED — Yamyam 기존 수정 | `docs/TIMER_END_ALARM_IMPLEMENTATION_PLAN.md`, `lib/widgets/road_view.dart`, `test/road_view_test.dart`, `test/timer_end_alarm_test.dart` |
| VERIFIED — SDK | Flutter 3.44.1 / Dart 3.12.1, macOS arm64, Xcode 27.2 |
| VERIFIED — 플랫폼 검증 | iPhone 16 Pro iOS 18.6 simulator / 격리 AVD Android 17(API 37, arm64) |
| VERIFIED — 의존성 | P2의 sqflite 2.4.6 및 lock 유지. 신규 package 없음. pubspec 변경은 Meal 이미지 디렉터리 2개 선언뿐. |

Yamyam은 read-only reference로만 사용했다. 위 네 수정의 현재 내용을 포함해 시작/종료 hash·HEAD·status를 비교했다. 검증 중 Yamyam에서 pub get/test/build를 실행하지 않았다.
P0의 예상하지 못한 `29fd5b2… → c74b85c…` HEAD 변경 기록은 기존 이력과 일치한다. 이번 작업의 시작 기준은 승인된 P2 커밋이며, P3 중 새 HEAD 변경은 없다.
01/06의 과거 HEAD·SDK 하한, P1의 미결 SDK 조건은 현재 사실이 아니다. P2에서 확정한 **Dart >=3.12.1, Flutter >=3.44.1, iOS15/Android24 이상** 정책을 유지했다. 최소 OS의 실제 실행 검증은 이번 범위에서 NOT RUN이다.

원본 `LocalMealProgressService`를 조사해 순수 계산만 추출했다. 원본의 preferences IO, 완료 journal, 삭제 ID 배열, 옛 goal fallback은 가져오지 않았다.
Meal은 완료 확인 시 자동 차량 스티커 1장, 미완료는 0장이다. Daily의 명시적인 받기/건너뛰기를 Meal에 적용하지 않았다.
Meal 도착 이후 ticker·실제 초과 시간을 유지하고, 도착 prompt의 완료/미완료와 일반 조기 완료 prompt 거절을 구별했다.

## 2. P3-a/P3-b 구현

### P3-a — 모델·화면·자산·언어

- VERIFIED: Meal 전용 controller/config/result/history/progress/reward-goal/ingredient 모델과 기존 화면·도로·라이더·결과 연출을 `lib/features/mealtime/`에 이식했다.
- VERIFIED: 기존 Timey 테마, 차량 정의/catalog, 이미지 picker/파일 서비스, route observer, 동등한 차량·도로·음향·결과 영상 자산을 재사용했다.
- VERIFIED: Meal의 en/ko/ja/es/pt_BR Dart TextSet 번들을 별도로 유지했다. 새 localization framework나 두 번째 MaterialApp은 없다.
- VERIFIED: 신규 자산은 원본과 byte 동일한 6개 WebP다. `ingredient_markers`, egg/seaweed/tofu/radish/footprints 이미지만 `assets/mealtime/images/` 및 `ingredients/`에 추가했다.
- VERIFIED: Timey 로고·앱 이름과 Timey 법적 안내 URL을 사용한다. 기존 Timey splash/video/font/차량 이미지는 덮어쓰지 않았다.

### P3-b — 저장과 실제 개발 진입

- VERIFIED: `LocalMealProgressService`, `ActiveMealTimerSessionStore`, `LocalSettingsService`가 기존 P2 DB 및 고정 `database.mealtime` facade를 사용한다. 활성 Meal 저장 backend는 SQLite 하나다.
- VERIFIED: `MealProgressPolicy`는 최신 transaction snapshot을 받아 계산하는 순수 Meal 정책이다. inventory/각 active goal에 대한 원본 배분 정책을 유지했다.
- VERIFIED: 홈·15/25/35분 퀵스타트·커스텀 시간·식재료 선택·실행·결과·기록·스티커·목표·설정·최초 Meal 안내를 연결했다.
- VERIFIED: SQLite 오류는 완료 성공 연출보다 먼저 처리한다. 확정 pending은 그대로 재시도하고, session 저장 실패는 타이머를 pause하고 오류/재시도를 표시한다. 취소 저장 실패로 화면만 닫지 않는다.
- VERIFIED: 신규 세션 ID는 secure random이다. 오래된 신규 Meal 세션을 24시간 경과만으로 삭제하지 않는다.
- VERIFIED: confirmed pending은 같은 의도로 재시도하고, commit 이후 미확인 outcome은 Meal 홈의 결과 확인 버튼으로 재열 수 있다. 홈 버튼에서 ack를 저장한 뒤 원래 Meal 홈으로 돌아간다.
- VERIFIED: 모드 홈 route를 찾아 복귀하므로 selector까지 무조건 pop하는 원본 `route.isFirst` 문제를 해소했다. 독립 Navigator는 추가하지 않았다.

## 3. Yamyam 기능 보존 체크리스트

| 원본 기능 | P3 결과 및 증거 |
|---|---|
| 홈/퀵스타트/커스텀/기본 시간 보존 | VERIFIED — `home_course_start_test`, `meal_timer_policy/config_test`; 퀵스타트가 저장된 기본 시간을 덮어쓰지 않음 |
| 식재료 manual/random/off·최대 선택·표시 | VERIFIED — ingredient catalog/홈 picker/도로 테스트, 실제 Meal config·history 저장 |
| 타이머 초기화·pause/resume·wall clock | VERIFIED — 원본 controller 및 timer configuration/lifecycle 회귀 |
| 라이더/도로·마커 통과·코스 미리보기 | VERIFIED — road painter/view/marker-crossing/vehicle 테스트 |
| 조기 완료·finish drive·결과 영상 | VERIFIED — timer completion widget 회귀, 원본 연출 코드 유지 |
| 도착 prompt/초과 시간/미완료 | VERIFIED — completion-flow/controller/alarm 테스트, native DB 상태별 4개 사례 |
| 알람·BGM·motivation·orientation 수명 | VERIFIED — 원본 timer_end_alarm/audio_lifecycle/configuration/motivation/lifecycle 테스트; 실제 스피커 품질은 NOT RUN |
| Meal 자동 스티커·목표별 slot | VERIFIED — 순수 Meal policy 및 native 완료/목표 transaction. Daily 선택 정책과 분리 |
| 기록·보관함·목표 화면 | VERIFIED — 실제 SQLite 서비스가 주입된 화면 navigation 테스트 |
| 목표 생성/수정/취소/사용 | VERIFIED — 원본 화면/API 유지, facade transaction 사용. 생성 command ID는 재시도 동안 유지 |
| 연결 삭제·used 목표 보존 | VERIFIED — rollback/반복 삭제/삭제 경합/재지급 거절/타 mode 불변 테스트 |
| 설정·Meal 최초 안내 | VERIFIED — mode settings와 onboardingSeen 재열기. 안내 저장 실패 후 재시도 widget 테스트 |
| 이름·사진/transform·차량 profile 편집 | VERIFIED — 원본 편집 UI와 주입 계약 유지. **공유 영속 profile 연결은 P4 의존성**이며 개발 host의 메모리 projection만 사용 |
| 유료 차량 구매/복원 | **PROPOSED P4 의존성** — Y IAP 구현/상품 ID 미이식. 기본 무료 2종, 공유 Timey entitlement/callback 주입 계약만 제공 |
| 물리 기기·긴 식사·백그라운드 kill | NOT RUN — 자동 widget/native DB 테스트를 실기기 검증으로 주장하지 않음 |

원본 API 타입이 Meal config에 의존하는 부분은 feature-local로 유지했다. 차량 catalog의 일부 Y 전용 표시명 차이는 공용 Timey catalog를 선택했으며, Meal 식재료/완료 의미는 그대로 유지했다.

## 4. 파일·자산 변경 범위

의도된 변경:

1. `lib/features/mealtime/` — Dart 129개. 원본 화면/번들과 필요한 adapter·순수 policy·validation·`MealtimeHome`·`MealtimeAccess`.
2. `lib/development/unification_preview.dart` — 기존 ModeNavigationController의 homeBuilder에 실제 Meal을 주입; lazy DB connection 한 개의 소유/close.
3. `lib/screens/mode_selection_screen.dart` — 실제 Meal 연결 이후 맞지 않는 “저장 미연결” 개발 안내를 수정.
4. `pubspec.yaml` — Meal 이미지 폴더 2개 선언; 버전/build number/SDK/package pin 변경 없음.
5. `assets/mealtime/` — WebP 6개, 충돌 없이 별도 경로.
6. `test/features/mealtime/` — 32개 test 파일과 테스트 전용 메모리/audio 대역 및 원본 helper. 원래 Timey/P1/P2 테스트 파일 수정 없음.
7. `test/support/mealtime_database_scenarios.dart`, `integration_test/mealtime_database_test.dart` — FFI/native에서 동일한 17개 저장 시나리오 실행.
8. 본 보고서 및 `p3_evidence/` — 재현용 로그·검증 요약·원본 대응 manifest.

전체 feature 파일과 원본 hash 대응은 [source-manifest.json](p3_evidence/source-manifest.json), 자산 대응은 [assets.json](p3_evidence/assets.json)에 있다.
`.dart_tool/`, `build/`, `android/.gradle/`, iOS ephemeral/Generated.xcconfig 및 `/private/tmp/timey-p3/`의 DB·AVD 실행 로그·AOT·APK·app은 **검증 생성물**이다. 추적 source로 추가하지 않았다.
iOS integration이 만든 임시 test target 설정은 `lib/main.dart` config-only로 되돌려 생성했다.
P2 `LocalStateDatabase`의 schema/SQL·Daily 구현·기존 production bootstrap·native project·구매 설정은 수정하지 않았다.

## 5. Mealtime domain·저장 설계

P2의 두 테이블을 그대로 사용한다. P3 schema 변경·migration·별도 table·persistence framework 추가는 없다.

| 경계 | 저장 내용/명령 |
|---|---|
| `app_state[mealtime]` | settings, onboardingSeen, progress(history/inventory/activeGoals/earnedGoals/usedGoals) |
| `app_state[session]` | P2의 한 active envelope; Meal key=`(mealtime, secure sessionId)` |
| `session_outcomes` | `(mode,session_id)` PK; completed/canceled/deleted, result/config/ack |
| Meal goal slot | `mealSessionId`; Daily의 `activitySessionId`와 혼용하지 않음 |
| mode settings | Meal 설정만 저장; shared profile field를 넣으면 facade가 거절 |
| 임시 profile 계약 | caller가 snapshot과 onProfileChanged를 제공. Meal 지갑/settings에 profile이나 entitlement를 복제 저장하지 않음 |

완료 transaction:

1. 사용자 확인 결과를 `committing/confirmed` pending으로 저장한다. 완료/미완료, 실제 시간, 선택 식재료, session/config 정체성을 검증한다.
2. P2 `commitCompletion`이 기존 outcome을 먼저 검사한다. 완료면 원래 저장 결과를 반환하고, 취소/삭제면 재지급을 거절한다.
3. **transaction 안의 최신 Meal progress**에 `MealProgressPolicy`를 적용해 history 1건·자격 시 sticker 1장·각 active goal slot을 계산한다.
4. Meal progress → completed outcome/result/config → active=null을 한 native transaction에 commit한다.
5. commit 성공 뒤에만 finish-drive/result 연출을 한다. 실패하면 confirmed intent를 보존하고 같은 ID로 retry한다.

기록 삭제는 P2의 고정 Meal `deleteHistory`를 사용한다. history·선택적 inventory/active/earned slot 조정·deleted tombstone이 원자적이며 used 목표는 보존한다.
목표 생성/수정/취소/earned→used도 `editRewardGoals` transaction에서 수행한다. 생성 retry ID와 사용 goalId를 유지한다.
삭제가 먼저 확정된 완료 경합은 tombstone을 확인해 기존 deleted cleanup 경로로 처리한다.

실행 중 sound/motivation/showRemaining/awake 설정은 envelope의 immutable config를 바꾸지 않고 `motivationState.runtimeSettings`에 저장·복구한다. duration/vehicle/식재료/시작 정체성은 고정한다.
active adapter는 command를 직렬화하고 최신 revision으로 P2 CAS를 호출한다. 오래된 clear는 관찰한 Meal key만 취소할 수 있으며, 완료된 옛 key의 cleanup으로 새 Meal/Daily를 지우지 않는다.
이 adapter는 **P5 전역 coordinator가 아니다**. 화면 밖 timer owner·전역 충돌 UX·presentation lease는 구현하지 않았다.
신규 Meal history/settings/pending 형식을 검증하며 손상은 오류로 전달한다. 초기값이나 옛 데이터 fallback으로 덮어쓰지 않는다.

## 6. Transaction·격리·실패 주입 결과

VERIFIED — FFI 17개 및 iOS/Android native 각 17개:

- early/arrival/overtime/incomplete 상태에서 status·실제 elapsed·식재료·자동 지급 정책 보존.
- 동일 완료 콜백 **100개 병렬** 실행: canonical result 1개, history 1개, sticker 1장, goal slot 1개.
- `completionProgress`, `completionOutcome`, `completionSession` 각 단계 throw: progress/outcome/session 전체 rollback; DB close/reopen 후 같은 pending retry가 1회 반영.
- 목표 사용 저장 실패 rollback 및 반복 사용 20회: used 한 건. 연결 삭제 실패 rollback 및 반복 삭제 20회: 이중 차감 없음.
- 완료/삭제 경합·기록만 삭제·늦은 콜백: tombstone 유지, history/스티커 부활 없음.
- 같은 raw ID의 Daily/Meal outcome 독립. Meal 완료/삭제/목표/settings가 Daily row/revision/payload를 변경하지 않음.
- foreign-mode active 및 오래된 clear/save 거절. running/paused/arrived·48시간 경과·runtime settings·milestone의 close/reopen 보존.
- 미확인 outcome/config 재열기와 idempotent ack. 손상된 새 Meal history는 오류이며 데이터 reset 없음.

P3는 실제 native SQLite에 `onTransactionStage` 예외를 주입했다. 이 시험은 OS process kill이나 실제 디스크 고갈 시험이 아니다.
P2에서 검증한 실제 SQLite FULL/trigger abort를 재구현하지 않았고 기존 P2 단위 테스트는 전체 suite에서 계속 통과했다. P3에서는 실제 Meal 도메인 계산과 기존 저장 경계의 결합을 추가 검증했다.

## 7. 테스트·빌드 증거

| 명령/검증 | 결과 |
|---|---|
| `flutter analyze --no-pub` | VERIFIED — No issues found |
| `flutter test --no-pub --reporter json` | VERIFIED — 최종 전체 **975 pass / 0 fail / 1 skip**. skip은 기존 opt-in bootstrap test |
| P3 추가 범위 | VERIFIED — 원본 정책/widget 회귀 + 새 DB/native 공용 시나리오 + 실제 navigation/복구/48h/안내 실패 재시도 |
| opt-in P1 bootstrap | VERIFIED — `--dart-define=ENABLE_UNIFICATION_PREVIEW=true` 1 pass |
| iOS native Meal DB | VERIFIED — 17 pass, iPhone 16 Pro/iOS18.6 simulator |
| Android native Meal DB | VERIFIED — 17 pass, 전용 AVD/API37 |
| Android main | VERIFIED — `flutter build apk --debug --no-pub` 성공 |
| iOS main | VERIFIED — config-only 후 `xcodebuild ... ARCHS=arm64 ONLY_ACTIVE_ARCH=YES CODE_SIGNING_ALLOWED=NO` 성공 |
| release guard | VERIFIED — preview=true로 Android arm64 release AOT 생성. TimeyRiderApp 존재, Meal/preview class 및 Meal 결과 배너 marker 부재 |
| 물리 기기/스토어/서명 release binary | NOT RUN |

추적 `.log`는 CR/trailing whitespace를 정리한 열람본이고, iOS main log는 명시된 build 요약이다. 원 실행 로그는 `/private/tmp/timey-p3/`에 보존했으며 [log-format.json](p3_evidence/log-format.json)에 정리 전후 hash를 남겼다.
정확한 명령·테스트별 결과·로그 hash는 [results.json](p3_evidence/results.json)과 [test-results.json](p3_evidence/test-results.json)에 기록했다.
iOS simulator generic fat-architecture 문제는 P2에서 확인한 환경 한계이므로 동일한 arm64 직접 Xcode 경로를 사용했으며 project 설정을 수정하지 않았다.
Android Gradle8.12/AGP8.9.1/Kotlin2.1.0의 향후 지원·built-in Kotlin 경고는 남지만 이번 build는 성공했다. 이번에 의존성/Gradle upgrade를 하지 않았다.

FAILED 이력과 해소:

- 최초 이식: Y API와 Timey unlock catalog 차이, Dart3.12 초기화 lint 등을 adapter/기계적 문법 수정으로 해소.
- P1 fake app 테스트가 실제 DB로 진입해 timeout: 실제 Meal은 명시된 개발 flag 또는 builder 주입에서만 선택하도록 수정. 기존 테스트 파일을 바꾸지 않고 재통과.
- 결과 복구 widget의 audio plugin 부재: 명시 NoOp audio 주입으로 환경 분리. 실제 native 오디오 품질 검증으로 주장하지 않음.
- 병렬 suite에서 고정 시간만 기다리던 DB 배너 test 실패: 실제 widget 도착을 기다리는 bounded polling으로 수정.
- 안내 실패 후 retry test의 두 번째 tap이 Snackbar에 가림: 메시지 종료를 기다려 실제 retry를 검증.

최종 미해결 analyze/test/build 실패는 없다. 최종 실패 여부와 역사적 실패를 구분한다.

## 8. 남은 기능·한계·위험

- PROPOSED P4: 이름·사진·transform·선택 차량의 실제 shared profile owner와 저장 연결. 현재 개발 host의 profile projection은 process 메모리이며 cold launch 후 이름을 다시 물을 수 있다. Meal mode 설정/안내/진행·완료 데이터의 SQLite 보존과 구분한다.
- PROPOSED P4: shared avatar durable 파일→DB 참조 commit 및 참조 기반 삭제. 기존 Timey 파일 서비스를 임시 재사용했으며 새 사진 디렉터리/파일 무결성 정책 완료를 주장하지 않는다.
- PROPOSED P4: 실제 Timey entitlement/controller를 root에서 공급. 현재 Meal 기본 권한은 motorcycle/supercar뿐이고 구매/복원 callback은 미연결이다. Y 구매 controller/client/cache/상품 ID는 없다.
- PROPOSED P5: 전역 session owner, start 충돌 return/cancel+start/stay UX, 화면 밖 timer/alarm/banner/lease, 단일 coordinator 수명. 현재 mode-scoped 저장 정체성만 보장한다.
- PROPOSED P6: 기존 Meal 번들에 남은 Yamyam 제품 표현, root P1 selector/ModeHomeHeader의 한국어 전용 문구, 최종 공유 purchase/profile/오류 문구 정리. Meal 5언어 번들과 새 결과 복구 문구는 존재하나 최종 브랜드/원어민 검수·큰 글자 전 화면 매트릭스는 NOT RUN이다.
- NOT RUN: 실제 기기 audio/무음/회전·iPad, 종료 상태 알람, process kill/전원 손실/update, 최소 OS, 실제 store restore, 대규모 history 성능. 기존 앱 내 알람 범위만 보존하며 native background notification 기능을 추가하지 않았다.

## 9. P4 계약과 preview→production 후속 연결

VERIFIED: `ModeSelectionScreen`, `ModeNavigationController`, `ModeHomeHeader`를 그대로 재사용했다. 실제 Meal 화면·서비스는 preview class를 import하지 않는다.
`MealtimeHome`은 caller-owned DB, profile snapshot/change callback, 선택적 audio factory로 주입 가능하다.
`MealtimeAccess`는 기존 Timey `PurchaseEntitlement` 타입과 선택적 purchase/restore callbacks만 받으며 자체 권한 저장/구매 stream을 갖지 않는다.

개발 실행: `flutter run --dart-define=ENABLE_UNIFICATION_PREVIEW=true` → 선택 화면 → 실제 Meal. Daily는 기존 P1 fake 화면이다.
명시 fake service를 주입한 P1 navigation 시험은 계속 fake Meal/Daily를 사용한다. root는 MaterialApp/Navigator/route observer 각각 하나이며 release에는 이 진입을 열지 않는다.

PROPOSED 후속 교체:

1. P4가 root shared profile/구매 owner를 제공하고 `MealtimeAccess`/profile callback을 연결한다. active/outcome config snapshot은 그대로 유지한다.
2. P4/P5에서 fake Daily home/result를 실제 Daily 화면으로 교체하고 같은 P1 controller의 home/result routing을 사용한다.
3. P5가 화면별 세션 수명을 coordinator로 옮기고 mode-local 복구 링크를 전역 결과/active 안내와 통합한다. origin home 경로 계약을 유지한다.
4. 연결 완료 후 FakeModeShellService, fake result/home 및 불필요한 UnificationPreview bootstrap을 제거한다. 별도 production Navigator를 만들지 않는다.

## 10. P3 수용 기준 및 P4 준비도

- [x] VERIFIED — P3-a 모델/catalog/필요 자산/5언어 이식·compile.
- [x] VERIFIED — P3-b 실제 Meal UI 및 P2 고정 facade 연결.
- [x] VERIFIED — Meal 고유 timer/도착/초과/미완료/자동 보상 정책 보존.
- [x] VERIFIED — 원자 완료/삭제/목표, 반복/경합/rollback/retry/격리/reopen 시험.
- [x] VERIFIED — 실제 Meal navigation·원래 홈 복귀·confirmed 결과 복구·24h 자동 clear 제거.
- [x] VERIFIED — 기존 Timey/P1/P2 테스트 보존, SDK dependency/native build 및 release guard 검증.
- [x] VERIFIED — Yamyam 수정0, production Timey 동작/식별자/상품/버전/store 설정 변경0.
- [x] VERIFIED — P3 commit/push0, P4 이상 미구현.

**PROPOSED 최종 판정: P3 완료. P4 공유 profile/구매 통합을 시작할 수 있다.**
이 판정은 개발 경로의 Meal feature 및 새 저장 계약에 대한 것이다. P4/P5/P7 gate 전 production 통합 모드 공개나 출시 가능 판정이 아니다.

수동 확인할 앱 영역/흐름:

1. 기본 실행: 기존 Timey 안내→이름→홈/프리셋→타이머→스티커 받기/건너뛰기→기록/목표.
2. debug preview: Meal 안내→15/25/35·custom5/60→식재료 manual/random/off→라이더/도로→pause/resume.
3. Meal 조기 완료·도착 완료/미완료·초과 완료, finish-drive/영상·알람/BGM/무음·background/회전.
4. Meal 기록·스티커·목표 생성/사용/연결 삭제, 재실행·48h 이후 진행/미확인 결과 복구, 결과→Meal 홈→selector.
5. 개발용 profile/무료 차량 제한을 확인하고 실제 공유 구매/사진 영속 검증은 P4에서 수행.

이번에는 자동 widget/native simulator/emulator 검증과 빌드를 수행했다. 수동 실기기 시험은 하지 않았다. **P3에서 중단하며 P4를 자동 시작하지 않는다.**
