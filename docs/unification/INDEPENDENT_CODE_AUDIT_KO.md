# Timey Rider 통합 앱 독립 코드 감사 보고서

- **감사 대상**: `timey_rider` 통합 Flutter/Dart 애플리케이션 (일상활동 Daily Activities + 식사 Mealtime 단일 앱 통합)
- **기준 커밋**: `main` @ `8f6f2db` (`feat(home): personalize daily activity heading with child name`)
- **감사 방식**: 읽기 전용(Read-Only) 독립 정밀 코드 감사 (프로덕션 Dart 소스 전수 추적 + 설계/구현 문서 대조 + 정적 분석/단위·위젯 테스트 실행 검증)
- **작성일**: 2026-11-22

---

## 1. 핵심 요약 (Executive Summary)

### 최종 출시 판정: **NO-GO (출시 차단 결함 2건 포함, 고위험 결함 6건 추가 확인)**

통합 앱의 핵심 기반인 2-테이블 SQLite 저장소(`LocalStateDatabase`), 단일 활성 세션 슬롯 및 복합 키 격리(`SessionKey(mode, id)`), 완료/삭제 원자적 트랜잭션과 톰스톤(tombstone), 식사/일상활동 완료 정책 분리, 공유 프로필·권한 단일 소유자 구조는 대체로 탄탄하게 구현되어 있으며, 본 감사 시점에 실행한 `flutter analyze --no-pub`(경고 0건), 로컬라이제이션 감사 스크립트(125개 번들 / 3,810개 멤버 통과), `flutter test --no-pub`(**1,104개 통과 / 1개 스킵 / 0개 실패**) 역시 모두 녹색을 기록했다.

그러나 실제 프로덕션 코드의 상태 전이와 에러·경계 경로를 끝까지 추적한 결과, **기존 1,104개 테스트가 전혀 검출하지 못한 치명적 결함 2건(출시 차단)**과 **높은 심각도의 데이터·라이프사이클·결제 결함 6건**, 그리고 **중간/낮음 결함 8건**이 확인되었다.

| 분류 | Critical | High | Medium | Low | 합계 |
|---|---:|---:|---:|---:|---:|
| 1. 확정 결함 (Confirmed Defects) | 2 | 6 | 7 | 1 | **16** |
| 2. 표적 검증이 필요한 고신뢰 위험 | 0 | 1 | 3 | 0 | **4** |
| 3. 테스트 커버리지 공백 | 2 | 3 | 1 | 0 | **6** |
| 4. 비차단 설계 관찰 사항 | 0 | 0 | 0 | 4 | **4** |

### 핵심 문제 요약
1. **일상활동 타이머 중 소리/응원영상 설정을 한 번이라도 토글하면 완료 저장이 영구 실패하고 사용자가 `TimerScreen`에 갇힌다 (`CD-01`, Critical)**: `SqliteActiveActivityTimerSessionStore.savePendingResult()`가 변경된 `_timerConfig`를 `pendingResult['daily']`에 넣으면서 최상위 `config`는 원래 DB 값으로 덮어쓰기 때문에, `LocalStateDatabase._validateSession()`의 `Pending config mismatch` 검증에서 무조건 예외가 발생한다. 강제 종료 후 재실행해도 `runtimeSettings`가 복원되어 동일한 실패가 반복된다.
2. **릴리즈 진입점 미전환 + 일상활동 홈의 숨겨진 `!kReleaseMode` 가드 (`CD-02`, Critical)**: 현재 릴리즈 빌드는 통합 앱 대신 구형 `SharedPreferences` 기반 Daily 단독 앱으로 부팅된다. 더 위험한 점은 `lib/screens/home_screen.dart:725`에 `widget.onSwitchMode != null && !kReleaseMode` 가드가 숨어 있어, 릴리즈 진입점 플래그만 켜더라도 릴리즈 빌드에서 일상활동 홈의 S1 모드 전환 헤더가 통째로 사라진다는 것이다.
3. **홈 복귀 카드 취소 실패 (`CD-03`), `begin()` 실패 시 화면 갇힘 (`CD-04`), 도착 후 시계 역행 시 알람 음소거·식사 완료 불능 (`CD-05`), 코디네이터 에러 상태 오염 (`CD-06`), 런타임 설정 원복 미저장 (`CD-07`)** 등 실사용 경계 조건에서 즉시 드러나는 P0/P1 결함이 다수 존재한다.
4. **결제 컨트롤러 교착 및 Android 오프라인 복구 오염 (`CD-08`)**: 구매 진행 중 스트림 오류 발생 시 `_unresolvedPurchase`가 풀리지 않아 앱 재시작 전까지 구매·복원이 영구 차단되며, Android 포그라운드 복귀 시 오프라인 복구 실패가 이미 구매 완료된 상태(`owned`)와 진행 중 상태(`purchaseInProgress`)의 UI status를 `error`로 덮어쓴다.

---

## 2. 명시적 출시 차단 이슈 (Release Blockers)

다음 항목들은 스토어 배포(TestFlight / Play Console 내부·프로덕션 트랙) 전에 **반드시 수정 및 회귀 테스트 검증이 완료되어야 하는 출시 차단 이슈**이다.

1. **[Blocker 1 — CD-01, Critical]** 일상활동 타이머 실행 중 소리/응원영상 설정 변경 시 완료 저장 영구 실패 및 `TimerScreen` 이탈 차단
   - 일반 사용자가 아이 옆에서 타이머 소리 버튼을 한 번 누른 뒤 "완료"를 누르는 지극히 흔한 사용 흐름에서 100% 재현되는 치명적 결함이다.
2. **[Blocker 2 — CD-02, Critical]** 릴리즈 빌드 통합 앱 비활성화 및 `lib/screens/home_screen.dart:725`의 `!kReleaseMode` 잔존 가드
   - 이 두 곳을 함께 정리하고 실제 릴리즈 모드(`--release` 또는 profile/release 스모크)에서 모드 선택→일상활동 홈→식사 홈 왕복을 검증하지 않으면 릴리즈 바이너리가 통합 앱으로 동작하지 않거나 일상활동 홈에서 식사 모드로 전환할 수 없다.
3. **[권고 Pre-Release Gate — CD-03, CD-04, CD-05, CD-06, CD-07, CD-08, High]**
   - 특히 `CD-03`(홈에서 도착/음소거 후 취소 실패), `CD-06`(오디오 오류로 전역 세션 배너 전체가 저장 오류 배너로 치환), `CD-08`(IAP 스트림 오류 시 구매/복원 영구 교착 및 Android 오프라인 유료 사용자 에러 표시)는 실기기 운영 환경에서 사용자 지원 문의를 직접 유발하므로 출시 전 동시 수정을 강력히 권고한다.

---

## 3. 우선순위별 상세 지적 사항 (Ranked Findings)

---

### 3.1 확정 결함 (Confirmed Defects)

---

#### [CD-01] 일상활동 타이머 실행 중 소리/응원영상 토글 시 완료 저장 영구 실패 및 `TimerScreen` 갇힘

- **심각도**: `Critical` (출시 차단)
- **파일 경로 및 정밀 라인 참조**:
  - `lib/screens/timer_screen.dart:1007-1063` (`_updateMotivationVideoSettings`, `_toggleTimerSound`)
  - `lib/screens/timer_screen.dart:1140-1159` (`_confirmExit`)
  - `lib/screens/timer_screen.dart:1481-1515` (`_persistCompletedResult`)
  - `lib/screens/timer_screen.dart:1580-1584` (`_persistActiveSession`)
  - `lib/shared/storage/sqlite_daily_services.dart:241-289` (`save`)
  - `lib/shared/storage/sqlite_daily_services.dart:338-366` (`savePendingResult`)
  - `lib/shared/storage/sqlite_daily_services.dart:380-417` (`updatePendingResultIfSessionMatches`)
  - `lib/shared/storage/local_state_database.dart:284-287` (`updateSession` 불변성 검사)
  - `lib/shared/storage/local_state_database.dart:949-978` (`_validateSession` Daily pending 검증)
- **구체적 재현 시퀀스**:
  1. 통합 모드에서 일상활동(Daily) 타이머를 시작한다 (`soundEnabled: true`로 DB `session.config` 저장).
  2. 타이머 실행 중 상단 소리 버튼(`_toggleTimerSound`)을 탭해 소리를 끈다 (`_timerConfig.soundEnabled = false`).
     - `SqliteActiveActivityTimerSessionStore.save()`는 DB `session.config`를 원래 값(`soundEnabled: true`)으로 유지하고 변경분만 `motivationState['runtimeSettings']`에 기록한다.
  3. 사용자가 조기 완료("완료" 버튼 → 확인) 또는 도착 후 완료 패널에서 완료를 선택한다.
  4. `_persistCompletedResult()`가 `_timerConfig`(`soundEnabled: false`)를 담은 `PendingActivityResult`로 `savePendingResult()`를 호출한다.
  5. 스낵바의 "다시 시도"를 눌러도 동일하게 실패하며, 좌측 상단 `홈으로`를 누르면 "잠시만 기다려 주세요"가 뜨며 화면에서 나갈 수 없다.
- **현재 구현이 실패하는 이유**:
  - `SqliteActiveActivityTimerSessionStore.savePendingResult()`(`sqlite_daily_services.dart:344-362`)는 `pendingResult['daily']`에 `_encodePending(result)`(내부 `session.config`에 변경된 `soundEnabled: false` 포함)를 기록하면서, 최상위 `SessionEnvelope.config`는 `'config': current.active!.config`(`soundEnabled: true`)로 덮어쓴다.
  - `LocalStateDatabase.updateSession()` → `_write()` → `_validateSession()`(`local_state_database.dart:964-972`)는 `decoded = PendingActivityResult.fromJson(data)` 후 `!sameJson(ActiveActivityTimerSession.encodeConfig(decoded.session.config), session.config)`를 검사한다.
  - `decoded.session.config`는 `soundEnabled: false`, `session.config`는 `soundEnabled: true`이므로 **`FormatException('Pending config mismatch')` → `UnifiedDataException('Invalid session v1 state')`**가 확정적으로 발생한다.
  - 추가로, `updatePendingResultIfSessionMatches()`(`sqlite_daily_services.dart:400-414`)도 `_encode(pending.session, ...)` 결과에 `'config': active.config` 덮어쓰기를 누락하고 있어, `pending.session.config`와 `active.config`가 다를 경우 `updateSession()`의 `Session config is immutable`(`local_state_database.dart:284-286`) 충돌을 유발한다.
  - 실패 직후 `_controller.state`는 이미 `completed`이고 `_completionAwaitingPersistence != null` 상태가 유지되므로, 사용자가 `홈으로`를 누르면 `_persistActiveSession(forExit: true)`(`timer_screen.dart:1581-1584`)가 `TimerSessionSaveResult.busy`를 반환하여 이탈을 막는다. 앱을 강제 종료 후 재실행해도 `dailySnapshot()`(`sqlite_daily_services.dart:188-198`)이 `runtimeSettings`를 병합한 `_timerConfig`를 복원하므로, 사용자가 소리를 처음 값으로 되돌리지 않는 한 완료가 계속 실패한다.
- **사용자 가시 영향 또는 데이터 무결성 결과**:
  - 타이머 도중 음소거/음소거 해제 또는 응원영상 설정 변경을 한 **모든 일상활동 세션이 완료 불가능**해지며, 결과 화면 진입·이력 저장·스티커 지급이 모두 막히고 사용자는 타이머 화면에 갇힌다. (참고: 식사 모드는 `_validateSession`에 해당 비교 분기가 없어 영향을 받지 않는다.)
- **최소 권장 수정안**:
  - `SqliteActiveActivityTimerSessionStore.savePendingResult()`에서 `pendingResult['daily']`에 저장하는 `result.session.config`를 불변 기준인 `current.active!.config`로 정규화(또는 런타임 설정 변경분은 기존처럼 `motivationState['runtimeSettings']`에 보존하고 `pendingResult['daily'].session.config`는 `current.active!.config`로 통일)하여 `_validateSession()` 불변식을 만족시킨다.
  - 동시에 `updatePendingResultIfSessionMatches()`에서도 기존 `active.motivationState['runtimeSettings']` 및 `active.config`를 유지하도록 보완한다.
  - 또한 `TimerScreen._persistCompletedResult()`에서 복구 불가능한 실패 시 사용자가 화면에 영구 고립되지 않도록 재시도 UI/탈출 경로를 점검한다.
- **이를 검출했어야 할 기존 테스트**:
  - `test/shared/global_session_widget_test.dart` (일상활동 조기/도착 완료 테스트들은 타이머 실행 중 소리/응원영상 설정을 변경하지 않고 완료한다.)
  - `test/unified_database_test.dart` (런타임 설정 저장 후 `savePendingResult` 호출 조합이 없다.)
- **권장 회귀 테스트**:
  - 단위/DB 테스트: Daily 세션 시작(`soundEnabled: true`) → `save()`로 `soundEnabled: false` 런타임 변경 → `savePendingResult()` → `updatePendingResultIfSessionMatches()`(스티커 선택) → `recordActivityResult()`까지 전체 트랜잭션 성공 및 DB 재오픈 후 복구 검증.
  - 위젯 테스트: 통합 Daily `TimerScreen`에서 소리 버튼 탭 후 조기 완료 및 도착 완료가 모두 `ResultScreen`으로 정상 전환되고, 완료된 세션의 `soundEnabled` 런타임 설정도 유지되는지 검증.

---

#### [CD-02] 릴리즈 빌드에서 통합 앱 비활성화 및 일상활동 홈의 숨겨진 `!kReleaseMode` 가드 잔존

- **심각도**: `Critical` (출시 차단)
- **파일 경로 및 정밀 라인 참조**:
  - `lib/config/app_feature_flags.dart:4-10`
  - `lib/app.dart:83-89`
  - `lib/screens/home_screen.dart:725-736`
  - (대조) `lib/features/mealtime/screens/home_screen.dart:789-794`
- **구체적 재현 시퀀스**:
  1. `flutter build ipa --release` 또는 `flutter build appbundle --release` 실행 (심지어 `--dart-define=ENABLE_UNIFICATION_PREVIEW=true`를 전달하더라도).
  2. `AppFeatureFlags.unificationPreviewAvailable`가 `!kReleaseMode && unificationPreviewRequested`이므로 `false`로 컴파일되고, `app.dart:84`도 `!kReleaseMode && widget.enableUnificationPreview`이므로 릴리즈 빌드에서는 통합 앱 대신 구형 `SharedPreferences` Daily 단독 앱이 실행된다.
  3. 설령 출시 직전 `app_feature_flags.dart`와 `app.dart`의 `!kReleaseMode`만 제거하여 통합 앱을 릴리즈에서 활성화하더라도, **`lib/screens/home_screen.dart:725`에 `if (widget.onSwitchMode != null && !kReleaseMode)`가 별도로 남아 있다.**
  4. 릴리즈 빌드에서 사용자가 모드 선택 화면 → 일상활동 홈으로 진입하면 `ModeHomeHeader`(S1 식사/일상활동 전환 스위치 + 개인화 헤더)가 렌더링되지 않고 구형 로고+설정 버튼 행이 렌더링된다.
- **현재 구현이 실패하는 이유**:
  - P6-d 보고서(`docs/unification/P6D_IMPLEMENTATION_REPORT_KO.md`)에서도 릴리즈 진입점 전환을 최종 단계로 보류한 상태이나, 진입점(`AppFeatureFlags`/`app.dart`) 외에 **일상활동 `HomeScreen` UI 내부에 두 번째 `!kReleaseMode` 가드가 누락·잔존**해 있다. 반면 식사 홈(`lib/features/mealtime/screens/home_screen.dart:789`)은 `if (widget.onSwitchMode != null)`만 검사하여 비대칭이다.
  - 모든 `flutter test` 및 디버그/프로파일 통합 테스트는 `kReleaseMode == false`에서 실행되므로, 기존 테스트 스위트로는 `home_screen.dart:725` 결함을 절대 발견할 수 없다.
- **사용자 가시 영향 또는 데이터 무결성 결과**:
  - 현재 상태 그대로 릴리즈하면 식사 모드 자체가 존재하지 않는 구형 `SharedPreferences` 앱이 배포된다.
  - 진입점 플래그만 릴리즈에 열고 `home_screen.dart:725`를 놓치면, 릴리즈 빌드 사용자가 일상활동 홈에 들어간 뒤 상단 S1 스위치로 식사 모드로 전환할 수 없게 된다(뒤로가기 외 경로 소실 + 아이 이름 개인화 헤더 소실).
- **최소 권장 수정안**:
  - 릴리즈 전환 시 `lib/screens/home_screen.dart:725`의 `&& !kReleaseMode`를 제거하여 식사 홈과 동일하게 `if (widget.onSwitchMode != null)` 조건으로 통일한다.
  - `docs/unification/05_TEST_RELEASE_PLAN_KO.md`의 릴리즈 전환 체크리스트에 따라 `AppFeatureFlags` 및 `TimeyRiderApp` 진입점을 통합 루트 기본값으로 전환하고, 실제 `--release` 바이너리에서 모드 전환을 수동·스모크 검증한다.
- **이를 검출했어야 할 기존 테스트**:
  - `test/unification_preview_bootstrap_test.dart:24` (현재 기본 `flutter test`에서 `skip: !AppFeatureFlags.unificationPreviewAvailable`로 **스킵**되고 있음).
  - `test/shared/shared_modes_widget_test.dart` (`kReleaseMode == false` 환경이라 `home_screen.dart:725`를 검출 불가).
- **권장 회귀 테스트**:
  - 정적/CI 가드 테스트: `lib/screens/` 및 `lib/features/` 하위에 `kReleaseMode`가 UI 모드 스위처를 숨기는 데 사용되지 않는지 검사하는 테스트 추가.
  - 릴리즈 전환 후 `flutter test` 기본 실행에서 `unification_preview_bootstrap_test.dart`가 스킵 없이 통과하고, Android/iOS `--release` 빌드에서 S0→식사 홈→S1→일상활동 홈→S1→식사 홈 왕복을 검증.

---

#### [CD-03] 일상활동/식사 홈 복귀 카드에서 타이머 취소 시 리비전 불일치로 인한 미처리 `StorageConflict` 및 무반응 실패

- **심각도**: `High`
- **파일 경로 및 정밀 라인 참조**:
  - `lib/screens/home_screen.dart:499-529` (`_cancelActiveTimer`)
  - `lib/shared/session/coordinated_services.dart:83-89` (`CoordinatedDailyStore.clear`)
  - `lib/shared/storage/sqlite_daily_services.dart:302-313` (`SqliteActiveActivityTimerSessionStore.clear`)
  - `lib/shared/profile/shared_mode_home.dart:90-92` (`_activeStore` 인스턴스 공유)
  - `lib/features/mealtime/screens/home_screen.dart:489-519` (식사 홈 `_cancelActiveTimer` 예외 처리 누락)
- **구체적 재현 시퀀스**:
  1. 일상활동 타이머를 시작하고 `홈으로`를 눌러 일상활동 홈으로 돌아온다.
  2. 일상활동 홈이 로드되면서 `_activeStore.load()`를 호출하고 `_observed`에 리비전 `R`(예: `phase = running`)을 캐시한다.
  3. 사용자가 홈에 머무른 상태에서 타이머가 도착하거나(`ActiveSessionCoordinator._changed()`가 DB `phase = arrived`로 갱신 → 리비전 `R+1`), 전역 배너에서 알람 음소거(`acknowledgeAlarm()` → 리비전 `R+1`)를 누른다.
  4. 홈의 진행 중 타이머 카드(`_ActiveTimerResumeCardContainer`)에서 "취소" 버튼을 누르고 확인 다이얼로그에서 "취소"를 확정한다.
  5. `HomeScreen._cancelActiveTimer()`(`home_screen.dart:525`)가 `await widget.activeSessionStore.clear()`를 호출한다.
- **현재 구현이 실패하는 이유**:
  - `CoordinatedDailyStore.save()`(`coordinated_services.dart:79`)와 `savePendingResult()`(`coordinated_services.dart:93`)는 `await super.load()`로 `_observed`를 갱신하지만, **`CoordinatedDailyStore.clear()`(`coordinated_services.dart:83-89`)는 `_observed`를 갱신하지 않고 그대로 `super.clear()`를 호출**한다.
  - `SqliteActiveActivityTimerSessionStore.clear()`(`sqlite_daily_services.dart:306-311`)는 오래된 `observed?.revision`(리비전 `R`)을 `database.cancelSession(key, expectedRevision: R)`에 전달한다.
  - 실제 DB 리비전은 `R+1`이므로 `LocalStateDatabase.cancelSession()`이 **`StorageConflict('Stale or foreign active session')`**를 던진다.
  - `HomeScreen._cancelActiveTimer()`(`home_screen.dart:525`)와 식사 홈 `_cancelActiveTimer()`(`mealtime/screens/home_screen.dart:515`) 모두 `try/catch`가 전혀 없어 미처리 비동기 예외가 발생하고, UI 에러 피드백 없이 타이머가 취소되지 않은 채 남는다.
  - 참고로 식사 홈(`ActiveMealTimerSessionStore.clear`)도 동일하게 `load()` 시점의 `_observed` 리비전을 사용하므로, 식사 홈에 머무는 동안 타이머가 도착/음소거되면 똑같이 `StorageConflict`로 취소가 실패한다.
- **사용자 가시 영향 또는 데이터 무결성 결과**:
  - 홈 화면에 표시된 진행 중/도착 타이머 카드의 "취소" 버튼이 확인 다이얼로그 이후 아무 반응 없이 실패하며(미처리 예외), 사용자는 세션 취소 방법을 잃는다.
- **최소 권장 수정안**:
  - 통합 모드에서 홈의 `_cancelActiveTimer()`는 `SharedAppScope.read(context)`가 있으면 현재 표시 중인 세션의 최신 `key` 및 `owner.sessions.revision`을 사용하거나, `owner.sessions.cancel(expectedKey, expectedRevision: ...)` 호출 전 동일 `SessionKey` 일치 확인 후 최신 리비전으로 취소하고, 실패 시 `showSessionSaveFailure(context)`로 사용자에게 안내한다.
  - 일상활동/식사 홈 모두 `clear()` 호출을 `try/catch`로 감싸 실패 시 오류 스낵바 표시 및 `_refreshHomeData()`로 최신 상태를 재동기화한다.
- **이를 검출했어야 할 기존 테스트**:
  - `test/shared/global_session_widget_test.dart` (홈 카드 취소 후 리비전 변동 시나리오가 없음).
- **권장 회귀 테스트**:
  - Daily/Mealtime 각각에 대해: 타이머 시작 → 홈 복귀 → 가짜 시계를 도착 시각 이후로 진행시켜 `ActiveSessionCoordinator`가 DB를 `arrived`로 갱신(또는 배너에서 Mute 탭) → 홈 복귀 카드의 취소 버튼 탭 → 다이얼로그 확인 → DB `active == null`, `outcome.status == canceled`, 예외 없음 검증.

---

#### [CD-04] `TimerScreen`에서 `begin()` 실패 후 스낵바가 닫히면 재시도 불가 및 `홈으로` 이탈 영구 차단 (+ Mealtime `AnimationController` 누수)

- **심각도**: `High`
- **파일 경로 및 정밀 라인 참조**:
  - `lib/screens/timer_screen.dart:428-449` (`_startPreviewSequence`의 `owner.begin` 실패 처리)
  - `lib/screens/timer_screen.dart:1140-1169`, `1580-1584` (`_confirmExit`, `_persistActiveSession(forExit: true)`)
  - `lib/features/mealtime/screens/timer_screen.dart:428-507` (`_startPreviewSequence`의 `AnimationController` 재생성 및 `owner.begin` 실패 처리)
  - `lib/features/mealtime/screens/timer_screen.dart:996-1015`, `1429-1432` (`_confirmExit`, `_persistActiveSession(forExit: true)`)
- **구체적 재현 시퀀스**:
  1. 일상활동 또는 식사 모드에서 새 타이머를 시작한다 (`owner.prepare()` 성공 → DB `preparing: true`, `TimerScreen` 진입).
  2. 프리뷰("준비, 출발!") 종료 직후 `owner.begin(handle, generation)`이 일시적 SQLite I/O 오류로 실패한다.
  3. `showSessionSaveFailure(context, onRetry: ...)`가 기본 4초 지속 스낵바를 표시한다.
  4. 사용자가 4초 내에 스낵바의 "다시 시도"를 누르지 못해 스낵바가 자동 소멸한다.
  5. 화면의 일시정지/완료 버튼은 `_controller.startedAt == null`이라 무효 상태이고, `홈으로` 버튼을 눌러 빠져나가려 한다.
  6. (추가 결함) 식사 모드에서 6분 이상 코스(`needsPreview == true`)일 때 스낵바의 "다시 시도"를 누르면 `_startPreviewSequence()` line 437이 기존 `_previewController`를 `dispose()`하지 않고 새 `AnimationController`로 덮어쓴다.
- **현재 구현이 실패하는 이유**:
  - `begin()` 실패 시 이미 `_coursePreviewMode = _CoursePreviewMode.none`으로 전환된 상태이며, 스낵바 외에 재시도 버튼이 화면 어디에도 없다.
  - `begin()`이 실패했으므로 `handle.preparing`은 계속 `true`로 남는다.
  - 사용자가 `홈으로`를 누르면 Daily(`timer_screen.dart:1581-1584`)와 Mealtime(`mealtime/screens/timer_screen.dart:1430-1432`) 모두 `forExit && handle?.preparing == true` 분기에 걸려 `TimerSessionSaveResult.busy`를 반환하고 "잠시만 기다려 주세요" 스낵바만 띄운 채 **화면을 닫지 않는다**.
  - Mealtime `_startPreviewSequence()` line 437은 Daily의 `_ensurePreviewController()`와 달리 기존 `_previewController`를 해제하지 않고 덮어쓰므로, 재시도 시 `TickerProviderStateMixin` dispose 시점에 leaked ticker assertion 또는 리소스 누수가 발생한다.
- **사용자 가시 영향 또는 데이터 무결성 결과**:
  - 시작 전환 DB 오류가 한 번 발생하고 4초가 지나면, 타이머가 영영 시작되지도 않고 `홈으로`로 나갈 수도 없는 **영구 교착 상태**가 된다(앱 강제 종료 필요).
  - Mealtime 재시도 시 `AnimationController`가 누수된다.
- **최소 권장 수정안**:
  - `begin()` 실패 시 화면 내부에 지속적인 재시도/취소(또는 홈으로) 상태 배너/오버레이를 표시하거나, `beginFailed` 상태에서는 `preparing` 중이라도 준비된 세션을 안전하게 유지/취소하며 이탈할 수 있는 경로를 허용한다.
  - Mealtime `_startPreviewSequence()` line 437에서 새 `AnimationController` 생성 전 `_previewController?.dispose()`를 호출한다.
- **이를 검출했어야 할 기존 테스트**:
  - `test/shared/global_session_widget_test.dart` (`begin` 실패 시 스낵바가 닫힌 뒤 `홈으로` 탭 또는 6분 이상 Mealtime 재시도 케이스 없음).
- **권장 회귀 테스트**:
  - `database.onTransactionStage`로 `beginPreparedSession` 1회 실패 주입 → 5초 경과로 스낵바 소멸 → 화면에서 재시도 또는 홈 이탈이 가능함을 검증.
  - Mealtime 10분 코스에서 `begin()` 1회 실패 → 재시도 성공 → `TimerScreen` dispose 시 Ticker 누수 없음 검증.

---

#### [CD-05] 도착(`arrived`) 이후 시스템 시각 역행 시 알람 음소거 불능 및 식사 완료 저장 차단

- **심각도**: `High`
- **파일 경로 및 정밀 라인 참조**:
  - `lib/shared/session/active_session_coordinator.dart:233-246` (`acknowledgeAlarm`)
  - `lib/shared/session/active_session_coordinator.dart:339-360` (`_syncAlarm`)
  - `lib/controllers/activity_timer_controller.dart:73, 124-144, 159-178, 204-206`
  - `lib/features/mealtime/controllers/meal_timer_controller.dart:78, 120-139, 153-171, 197-199`
  - `lib/features/mealtime/domain/meal_completion_validation.dart:20-29` (`validateMealCompletion`)
- **구체적 재현 시퀀스**:
  1. 식사(또는 일상활동) 5분 타이머가 도착하여 DB `phase = SessionPhase.arrived`, 컨트롤러 `_state = arrived`, 종료 알람이 울린다.
  2. 자동 시간 동기화(NTP 보정), 여행/타임존 전환 또는 보호자의 수동 시간 조정으로 기기 wall clock이 1~2분 과거로 이동한다.
  3. 16ms 틱(식사 컨트롤러는 도착 후에도 틱 유지) 또는 `refreshFromClock()` / `complete()` 호출 시 `_updateElapsed()`가 실행된다.
  4. `_updateElapsed()`가 `_elapsed`를 `3분(< 5분)`으로 재계산한다.
  5. (영향 A) 사용자가 배너나 타이머 화면에서 알람 음소거(`acknowledgeAlarm()`)를 누른다.
  6. (영향 B) 식사 모드 사용자가 도착 완료 패널에서 "다 먹었어요"(`completedAtArrival`)를 누른다.
- **현재 구현이 실패하는 이유**:
  - `_restoreFromSession()`(Daily `204-206`, Mealtime `197-199`)에는 `if (_state == arrived && _elapsed < config.duration) _elapsed = config.duration;` 클램프가 구현되어 있으나, **실행 중 호출되는 `_updateElapsed()`(Daily `159-178`, Mealtime `153-171`)에는 이 클램프가 누락**되어 있다.
  - 따라서 도착 이후 시계가 역행하면 `_state == arrived` 및 DB `phase == arrived`인데도 `hasArrived`(`progress >= 1`)가 `false`로 뒤바뀐다.
  - **알람 음소거 불능**: `_syncAlarm()`(`active_session_coordinator.dart:343`)은 DB `s?.phase == SessionPhase.arrived && !alarmAcknowledged`를 기준으로 알람을 계속 울리는데, `acknowledgeAlarm()`(`active_session_coordinator.dart:237-239`)은 메모리 컨트롤러의 `!arrived`(`hasArrived`)를 검사하고 조기 반환한다. 결과적으로 사용자는 **울리는 알람을 끌 수 없다**.
  - **식사 완료 차단**: `MealTimerController.complete(completionStatus: completedAtArrival)`(`meal_timer_controller.dart:124-138`)가 `_updateElapsed()`를 다시 호출해 `actualDuration < targetDuration` 및 `completedBeforeArrival = true`를 생성한다. 이를 저장할 때 `validateMealCompletion()`(`meal_completion_validation.dart:25-28`)이 `completedAtArrival && completedBeforeArrival`을 위반으로 판정하여 **`StorageConflict('Invalid Meal completion identity or policy')`**를 던지고 완료를 영구 차단한다.
  - **일상활동 기록 모순**: Daily `ActivityTimerController.complete(completionStatus: completedAfterEnd)`(`activity_timer_controller.dart:124-144`)도 `completedBeforeEnd: true`이면서 `completionStatus: completedAfterEnd`인 모순된 이력 레코드를 생성한다.
- **사용자 가시 영향 또는 데이터 무결성 결과**:
  - 도착 알람이 배너의 "음소거" 버튼을 아무리 눌러도 꺼지지 않는다.
  - 식사 완료 저장이 실패하여 식사 세션을 끝낼 수 없고, 일상활동에서는 정책 모순 이력이 기록된다.
- **최소 권장 수정안**:
  - `ActivityTimerController._updateElapsed()`와 `MealTimerController._updateElapsed()` 모두에 `_restoreFromSession()`과 동일한 단조 하한 보장을 추가한다:
    ```dart
    if (_state == ActivityTimerState.arrived && _elapsed < config.duration) {
      _elapsed = config.duration;
    }
    ```
    (Mealtime도 `MealTimerState.arrived`에 동일 적용).
  - `ActiveSessionCoordinator.acknowledgeAlarm()`의 도착 여부 판단도 `current.active?.phase == SessionPhase.arrived || arrived`로 DB 상태와 일치시킨다.
- **이를 검출했어야 할 기존 테스트**:
  - `test/support/global_session_scenarios.dart` (시계를 앞으로만 48시간 이동시키고, 도착 후 시계 역행 테스트가 없음).
- **권장 회귀 테스트**:
  - 가짜 시계 `now`로 타이머 도착 확인(`phase == arrived`, 알람 재생 중) → `now`를 2분 과거로 이동 → `refreshFromClock()` 호출 후 (1) `acknowledgeAlarm()`이 정상적으로 알람을 끄고 DB `alarmAcknowledged == true` 저장, (2) 식사 `completedAtArrival` 완료가 `StorageConflict` 없이 정상 커밋됨을 검증.

---

#### [CD-06] `ActiveSessionCoordinator._reload()`의 `_reloading` 고착 및 오디오 오류가 `GlobalSessionBanner`를 저장 오류로 치환

- **심각도**: `High`
- **파일 경로 및 정밀 라인 참조**:
  - `lib/shared/session/active_session_coordinator.dart:55-74` (`command`)
  - `lib/shared/session/active_session_coordinator.dart:106-125` (`_reload`)
  - `lib/shared/session/active_session_coordinator.dart:265-272` (`_changed`)
  - `lib/shared/session/active_session_coordinator.dart:311-327` (`presentationAudio`)
  - `lib/shared/session/active_session_coordinator.dart:339-360` (`_syncAlarm`)
  - `lib/shared/session/session_navigation.dart:317-332` (`GlobalSessionBanner`)
- **구체적 재현 시퀀스**:
  - **경로 A (`_reloading` 고착)**:
    1. `command()` 실행 중(또는 `catch` 블록의 `_reload(restore: true)` 중) `database.loadSession()` 또는 `unacknowledgedOutcomes()`가 일시적 I/O 오류/손상 예외를 던진다.
    2. `_reload()`(`active_session_coordinator.dart:107-120`)가 `try/finally` 없이 작성되어 `_reloading = true`인 채로 예외가 탈출한다.
    3. 이후 `_changed()`(`line 268`)가 `_reloading == true`로 인해 영구 조기 반환하여, 다음 성공적 `_reload()` 전까지 백그라운드/오프스크린 도착 감지와 데드라인 재스케줄링이 마비된다.
  - **경로 B (오디오 오류의 전역 배너 하이재킹)**:
    1. 타이머가 실행 또는 도착 상태이고 오디오 세션/디코더에서 일시적 플랫폼 예외가 발생한다(`presentationAudio` line 324 또는 `_syncAlarm` line 358).
    2. `error = failure;`로 `ActiveSessionCoordinator.error` 필드가 덮어씌워진다.
    3. 동시에 `_syncAlarm()` line 350은 `await` 이전에 `_alarmPlaying = shouldPlay`를 선반영하고 실패 시 복원하지 않는다.
    4. 다음 리스너 통지 시 `GlobalSessionBanner`(`session_navigation.dart:318-331`)가 `if (owner.error != null && owner.error is! StorageConflict)`에 걸려, **진행 중인 타이머 복귀 버튼, 미확인 결과 버튼, 알람 음소거 버튼을 모두 숨기고 "기록을 저장하지 못했어요" (`sessionCommandRetry`) 버튼 하나로 대체**한다.
    5. 사용자가 해당 버튼을 누르면 `owner.retryRecovery()`가 실행되지만, 오디오 문제와는 무관하며(확정 pending이 없으면 `error`만 지워지는 우연적 동작에 의존), 오디오 오류가 발생할 때마다 배너가 허위 저장 실패 메시지로 사용자에게 혼란을 준다.
- **현재 구현이 실패하는 이유**:
  - DB/세션 영속성 오류(`error`)와 비치명적 오디오 재생 오류(`presentationAudio`/`_syncAlarm`)가 동일한 `coordinator.error` 필드를 공유하고, `GlobalSessionBanner`가 `owner.error != null`을 무조건 "저장 실패"로 해석한다.
  - `_reload()`가 `_reloading = false`를 `finally` 블록으로 보호하지 않는다.
- **사용자 가시 영향 또는 데이터 무결성 결과**:
  - 기기 오디오 포커스 충돌/블루투스 끊김 등 흔한 플랫폼 오디오 예외 한 번으로 전역 세션 배너가 "기록을 저장하지 못했어요"로 바뀌며, 진행 중 타이머 복귀·미확인 결과 확인·알람 음소거 버튼이 화면에서 사라진다.
  - `_reload()` 실패 시 도착 전이 감지가 중단되고 `command()`의 원래 예외가 가려진다.
- **최소 권장 수정안**:
  - `_reload()`에서 `_reloading = true; try { ... } finally { _reloading = false; }`로 보호하고, `command()`의 `catch` 내 `_reload(restore: true)` 실패가 원래 `failure`를 삼키지 않도록 방어한다.
  - 오디오 예외는 `coordinator.error`가 아니라 별도 `audioError`(또는 `debugPrint` 로깅)로 분리하여 `GlobalSessionBanner`의 저장 실패 표시를 오염시키지 않도록 하고, `_syncAlarm()` 실패 시 `_alarmPlaying = false`로 원복한다.
- **이를 검출했어야 할 기존 테스트**:
  - `test/shared/global_session_widget_test.dart` (오디오 서비스가 예외를 던질 때 `GlobalSessionBanner` 상태를 검증하는 테스트가 없음).
- **권장 회귀 테스트**:
  - 실패하는 `TimerAudioService`를 주입한 상태에서 활성 타이머가 도착했을 때, `GlobalSessionBanner`에 `sessionCommandRetry` 대신 정상적인 복귀/음소거 액션이 유지되는지 검증.
  - `database.loadSession` 1회 실패 주입 후 `_reloading`이 `false`로 복원되어 이후 도착 전이가 정상 작동하는지 검증.

---

#### [CD-07] 타이머/결과 화면에서 런타임 설정(소리·응원영상)을 OFF → ON 원복 시 변경이 SQLite에 영구 미저장

- **심각도**: `High`
- **파일 경로 및 정밀 라인 참조**:
  - `lib/shared/session/session_navigation.dart:122-151` (`_openTimer`의 `onConfigChanged`)
  - `lib/shared/session/session_navigation.dart:228-234, 266-272` (`reviewUnifiedSession`의 `onConfigChanged`)
  - `lib/shared/profile/shared_app_controller.dart:193-225` (`saveModeConfig`)
- **구체적 재현 시퀀스**:
  1. 모드 설정이 `soundEnabled: true`인 상태에서 타이머를 시작한다.
  2. `_openTimer()`가 `baseline`을 세션 시작 시점 스냅샷(`soundEnabled: true`)으로 **단 한 번 캡처**한다 (`session_navigation.dart:133, 148`).
  3. 타이머 실행 중 사용자가 소리 버튼을 눌러 끈다(`false`).
     - `saveModeConfig` 비교: `encoded['soundEnabled'](false) != before['soundEnabled'](true)` → `true`이므로 DB와 `_modeSettings[mode]['soundEnabled']`가 `false`로 저장된다.
  4. 사용자가 실수로 눌렀음을 깨닫고 소리 버튼을 다시 눌러 켠다(`true`).
     - `saveModeConfig` 비교(`shared_app_controller.dart:208-211`): `encoded['soundEnabled'](true)` vs 고정된 `before['soundEnabled'](true)` → `!sameJson(true, true)`가 **`false`**!
     - 결과적으로 `merged`는 기존 `_modeSettings[mode]`의 `soundEnabled: false`를 그대로 유지하여 DB에 덮어쓴다.
  5. 타이머를 종료하고 다음 타이머를 시작하면 사용자가 분명히 소리를 켰는데도 소리가 꺼져 있다. (응원영상 활성화/커스텀 간격/간격 시간 설정도 동일하게 재현된다.)
- **현재 구현이 실패하는 이유**:
  - `saveModeConfig()`의 diff 머지 로직(`shared_app_controller.dart:205-212`)은 호출자가 **직전 성공 상태**를 `baseline`으로 넘긴다는 전제로 동작한다.
  - 그러나 `_openTimer()` 및 `reviewUnifiedSession()`의 `onConfigChanged` 클로저는 최초 진입 시점의 불변 `session.config`를 `baseline`으로 영구 고정해 전달하므로, "원래 값 → 변경 값 → 원래 값"으로 되돌리는 두 번째 변경이 diff에서 누락된다.
- **사용자 가시 영향 또는 데이터 무결성 결과**:
  - 사용자가 타이머 화면에서 소리를 껐다가 다시 켜거나 응원영상 옵션을 원복해도 영구 설정은 계속 OFF(이전 변경값)로 남아 다음 세션의 사용자 기대를 어긴다.
- **최소 권장 수정안**:
  - `_openTimer()`와 `reviewUnifiedSession()`에서 `var lastBaseline = Active...Session.encodeConfig(session.config);`처럼 직전 `onConfigChanged`에 전달된 설정을 추적하여(또는 `TimerScreen`/`ResultScreen`이 이전 `_timerConfig`와 다음 `nextConfig`를 함께 전달하거나, 런타임 설정 키만 명시적 패치로 저장하여) `saveModeConfig`의 `baseline`이 매 변경마다 최신 기준을 반영하게 수정한다.
- **이를 검출했어야 할 기존 테스트**:
  - `test/shared/shared_modes_widget_test.dart` (타이머 화면 내 동일 토글을 2회 왕복한 뒤 DB 저장값을 검증하는 케이스 없음).
- **권장 회귀 테스트**:
  - 식사/일상활동 타이머 화면에서 `soundEnabled: true`로 시작 → 소리 토글(OFF) → 소리 토글(ON) → `owner.modeConfig(mode)['soundEnabled']` 및 SQLite 재오픈 후 값이 `true`인지 검증.

---

#### [CD-08] `VehiclePackPurchaseController`의 스트림 오류·보류 거절 시 영구 교착 및 Android 오프라인 복구 시 상태 덮어쓰기/동시성 결함

- **심각도**: `High`
- **파일 경로 및 정밀 라인 참조**:
  - `lib/services/vehicle_pack_purchase_controller.dart:93-103` (`purchaseStream` `onError`)
  - `lib/services/vehicle_pack_purchase_controller.dart:181-212` (`_recoverPurchases`)
  - `lib/services/vehicle_pack_purchase_controller.dart:313-322` (`buyVehiclePack` 가드)
  - `lib/services/vehicle_pack_purchase_controller.dart:344-366` (`_buyVehiclePack`)
  - `lib/services/vehicle_pack_purchase_controller.dart:379-385` (`restoreVehiclePack` 가드)
  - `lib/shared/profile/shared_purchase_status.dart:12-30` (`SharedPurchaseStatus`)
  - `lib/app.dart:139-145` (`didChangeAppLifecycleState` 포그라운드 복귀 시 `recoverPurchases`)
  - `lib/screens/settings_screen.dart:318-336` (`_vehiclePackRestoreMessage`)
- **구체적 재현 시퀀스**:
  - **시나리오 8A (구매 스트림 오류 후 영구 교착)**:
    1. 사용자가 차량 팩 구매를 시작한다 (`_unresolvedPurchase = true`, `status = purchaseInProgress`).
    2. Google Play Billing / StoreKit 스트림에서 오류 이벤트(`onError`)가 전달된다 (`vehicle_pack_purchase_controller.dart:95-102`).
    3. `status`는 `error`로 바뀌지만 **`_unresolvedPurchase`는 `true`로 남는다**.
    4. 사용자가 구매 시트에서 "다시 시도"(`buyVehiclePack`) 또는 설정/시트에서 "구매 복원"(`restoreVehiclePack`)을 누른다.
    5. `buyVehiclePack()`(line 317)과 `restoreVehiclePack()`(line 381) 모두 `_unresolvedPurchase == true` 조건에서 즉시 조기 반환한다.
    6. 특히 일상활동 설정 화면(`settings_screen.dart:304-335`)에서 복원을 누르면 아무 동작 없이 `status == error`에 의해 "오류" 또는 `pending` 시 "복원 중..." 스낵바가 뜨고, 앱을 재시작하기 전까지 구매와 복원이 모두 영구 마비된다.
    7. 유사하게, Ask-to-Buy / 보류 결제(`status == pending`, `_unresolvedPurchase = true`)가 백그라운드에서 보호자에 의해 거절·만료되어 이후 `queryExistingPurchases()`가 빈 목록을 반환해도 `_unresolvedPurchase`와 `pending` 상태가 해당 앱 프로세스 수명 동안 해제되지 않는다.
  - **시나리오 8B (Android 오프라인 포그라운드 복귀 시 유료 사용자 에러 표시 & 진행 중 상태 덮어쓰기)**:
    1. Android에서 이미 차량 팩을 구매한 유료 사용자(`ownership == owned`, 캐시 로드 완료)가 오프라인(비행기 모드/지하철) 상태에서 앱을 백그라운드→포그라운드로 복귀한다.
    2. `lib/app.dart:143`이 매 `resumed`마다 `shared.purchases.recoverPurchases()`를 호출한다.
    3. Android `queryExistingPurchases()`가 오프라인/빌링 서비스 불가 예외를 던지면 `_recoverPurchases()`(`line 201-206`)가 `status`를 무조건 `VehiclePackPurchaseStatus.error`로 덮어쓴다.
    4. `SharedPurchaseStatus`(`shared_purchase_status.dart:12-30`)는 `state.ownership`보다 `state.status`를 먼저 분기하므로, **유료 구매 완료 사용자에게 `vehiclePackErrorMessage`("결제 상태를 확인하지 못했어요")가 노출**된다.
    5. 또한 구매 결제 시트(`purchaseInProgress`)에서 복귀한 직후 Android `resumed`가 트리거되어 `queryExistingPurchases()`가 일시 실패하면 `status`가 `purchaseInProgress → error`로 덮어쓰여 네비게이션 가드가 풀리면서 `_unresolvedPurchase`는 `true`로 남아 8A 교착 상태로 빠진다.
  - **시나리오 8C (동시성 우회)**:
    - `_recoverPurchases()` line 188이 `_failedCompletions` 재시도를 `_queuePurchaseUpdates` 직렬 큐가 아닌 `await _handlePurchaseUpdates([purchase])`로 직접 호출하여, `purchaseStream`이 동시에 이벤트를 전달할 경우 `_handlePurchaseUpdates`가 두 스레드(비동기 인터리빙)에서 중첩 실행될 수 있다.
- **현재 구현이 실패하는 이유**:
  - `purchaseStream.onError`가 `_unresolvedPurchase`를 정리하지 않는다.
  - `_recoverPurchases()`의 백그라운드 오류 처리가 현재 `status`(`owned`, `purchaseInProgress`, `pending`)를 구분하지 않고 전역 UI `status`를 `error`로 덮어쓰며, `_failedCompletions` 재처리를 `_purchaseUpdates` 큐 밖에서 직접 호출한다.
- **사용자 가시 영향 또는 데이터 무결성 결과**:
  - 결제 스트림 오류 한 번으로 앱 재실행 전까지 구매 및 구매 복원 기능이 영구 정지된다.
  - 오프라인 Android 유료 사용자가 앱으로 돌아올 때마다 설정 화면에 구매 완료 대신 결제 오류 메시지가 표시된다.
- **최소 권장 수정안**:
  - `purchaseStream.onError`에서 `_state.status == VehiclePackPurchaseStatus.purchaseInProgress`이면 `_unresolvedPurchase = false`로 정리(또는 명시적 사용자 재시도/복원이 가능하도록 분리)하고, `restoreVehiclePack()`은 `_state.status == purchaseInProgress`일 때만 차단하도록 검토한다(단, 미완료 `_failedCompletions`가 있으면 우선 재시도).
  - `_recoverPurchases()`에서 이미 `vehiclePackUnlocked == true`이거나 `purchaseInProgress`/`pending` 상태일 때 백그라운드 `queryExistingPurchases()` 실패가 사용자 가시 `status`를 `error`로 덮어쓰지 않도록 보호한다(단, `_failedCompletions` 존재 시에는 ack 오류 상태 유지).
  - `_recoverPurchases()` line 188의 직접 `_handlePurchaseUpdates` 호출을 `_queuePurchaseUpdates([purchase]); await _purchaseUpdates;`로 직렬화한다.
- **이를 검출했어야 할 기존 테스트**:
  - `test/shared/purchase_integrity_test.dart` (유료 사용자가 오프라인 `recoverPurchases` 실패 시 `vehiclePackUnlocked`만 검사하고 `state.status` / `SharedPurchaseStatus` UI 출력은 검사하지 않음; `purchaseStream.addError` 중 `purchaseInProgress` 이후 재구매/복원 테스트 없음).
- **권장 회귀 테스트**:
  - `buyVehiclePack()` 진행 중 `purchaseStream.addError(...)` 발생 후 `buyVehiclePack()` 재시도 및 `restoreVehiclePack()`이 차단되지 않고 정상 완료됨을 검증.
  - `vehiclePackUnlocked == true`인 상태에서 `queryExistingPurchases()` 예외 발생 시 `SharedPurchaseStatus`가 오류 대신 구매 완료 문구를 유지함을 검증.
  - `_failedCompletions` 재시도와 동시 `purchaseStream` 이벤트가 `_purchaseUpdates` 큐에서 직렬 실행됨을 검증.

---

#### [CD-09] 일상활동 `OnboardingScreen` 및 `ChildNameSetupScreen`에서 SQLite 쓰기 실패 시 버튼 영구 잠금

- **심각도**: `Medium`
- **파일 경로 및 정밀 라인 참조**:
  - `lib/screens/onboarding_screen.dart:38-47` (`_finish`)
  - `lib/screens/child_name_setup_screen.dart:26-36` (`_save`)
  - `lib/shared/profile/shared_mode_home.dart:70-83` (예외를 던지는 `owner.finishOnboarding`, `owner.saveProfile` 직접 전달)
- **구체적 재현 시퀀스**:
  1. 최초 실행 사용자가 일상활동 모드로 진입하여 온보딩 마지막 단계에서 "시작하기"를 누르거나, 아이 이름 입력 화면에서 이름을 입력하고 "저장"을 누른다.
  2. `owner.finishOnboarding()` 또는 `owner.saveProfile()`이 SQLite 디스크 부족/I/O 오류로 예외를 던진다.
  3. `_finish()`(`onboarding_screen.dart:42-46`)와 `_save()`(`child_name_setup_screen.dart:31-35`)에 `try/catch/finally`가 없다.
- **현재 구현이 실패하는 이유**:
  - 예외가 `await`에서 탈출하면서 `_isFinishing = false` / `_isSaving = false` 줄이 실행되지 않는다.
  - 식사 모드의 `FirstRunOnboardingScreen._complete()`는 `try/catch`와 스낵바·상태 복구를 갖추고 있으나, 일상활동 모드의 두 화면에는 통합 전환 시 에러 처리가 누락되었다.
- **사용자 가시 영향 또는 데이터 무결성 결과**:
  - 일시적 저장 실패 한 번으로 버튼이 영구 비활성화되며 오류 안내도 표시되지 않아, 사용자가 온보딩/이름 설정 단계를 통과할 수 없다.
- **최소 권장 수정안**:
  - 두 화면의 `_finish()` / `_save()`를 `try { await ...; } catch (_) { /* 오류 스낵바 표시 */ } finally { if (mounted) setState(() => _is... = false); }`로 보강한다.
- **이를 검출했어야 할 기존 테스트**:
  - `test/shared/shared_modes_widget_test.dart` (온보딩/이름 저장 실패 주입 케이스 없음).
- **권장 회귀 테스트**:
  - `onFinished` / `onNameSaved`가 1회 예외를 던질 때 오류 스낵바가 표시되고 버튼이 다시 활성화되어 2회차 탭으로 정상 완료됨을 검증.

---

#### [CD-10] 식사 모드 `RewardGoalScreen` 및 `StickerCollectionScreen`이 SQLite 로드 오류를 무시하고 빈 상태/생성 폼을 표시 (W10 위반)

- **심각도**: `Medium`
- **파일 경로 및 정밀 라인 참조**:
  - `lib/features/mealtime/screens/reward_goal_screen.dart:292-306`
  - `lib/features/mealtime/screens/sticker_collection_screen.dart:20-30`
- **구체적 재현 시퀀스**:
  1. 사용자가 식사 모드의 "보상 목표" 또는 "스티커 앨범" 화면에 진입한다.
  2. `mealProgressService.loadSnapshot()`이 SQLite 오류/손상 예외(`UnifiedDataException` 등)로 실패한다.
  3. `FutureBuilder`의 `snapshot.hasError == true`, `snapshot.data == null` 상태가 된다.
- **현재 구현이 실패하는 이유**:
  - 일상활동 모드의 `RewardGoalScreen`과 `StickerCollectionScreen`은 `snapshot.hasError` 및 `!snapshot.hasData`를 확인하여 오류 뷰·재시도 버튼을 표시하지만, **식사 모드의 두 화면은 `snapshot.hasError`를 전혀 검사하지 않고 `snapshot.data?.activeRewardGoals ?? const []`로 폴백**한다.
  - 그 결과 `RewardGoalScreen`에서는 기존 목표 2개가 모두 사라진 것처럼 보이고 새 목표 생성 폼(`canCreate == true`)이 열려, `03_DATA_IAP_DESIGN_KO.md`의 "로드 실패를 빈 지갑/빈 이력으로 표시 금지(W10)" 불변식을 위반한다.
  - 추가로 식사 `StickerCollectionScreen`은 `StatelessWidget.build()` 안에서 `future: mealProgressService.loadSnapshot()`을 매 리빌드마다 새로 호출하여, 상위 `AnimatedBuilder`(`SharedAppController`) 알림이 올 때마다 불필요한 SQLite 재조회가 발생한다.
- **사용자 가시 영향 또는 데이터 무결성 결과**:
  - 저장소 로드 오류 시 사용자가 기존 보상 목표와 스티커를 모두 잃어버린 것으로 오인하게 되며, 목표 생성 시도 시 추가 오류가 발생한다.
- **최소 권장 수정안**:
  - 일상활동 화면과 동일하게 `ConnectionState.waiting` 로딩 뷰와 `snapshot.hasError` 오류+재시도 뷰를 추가한다.
  - 식사 `StickerCollectionScreen`을 `StatefulWidget`으로 전환하여 `initState()`에서 `_snapshotFuture`를 1회 캐싱하고 재시도 시에만 갱신한다.
- **이를 검출했어야 할 기존 테스트**:
  - `test/features/mealtime/` (오류 스냅샷 주입 위젯 테스트 부재).
- **권장 회귀 테스트**:
  - `loadSnapshot()`이 예외를 던지는 서비스로 식사 `RewardGoalScreen` 및 `StickerCollectionScreen`을 렌더링했을 때, 생성 폼/빈 스티커 목록 대신 오류 상태와 재시도 버튼이 표시됨을 검증.

---

#### [CD-11] Daily/Mealtime `ResultScreen`에서 "다시 하기" 시 최신 공유 프로필/권한 대신 과거 세션의 고정 스냅샷 재사용

- **심각도**: `Medium`
- **파일 경로 및 정밀 라인 참조**:
  - `lib/screens/result_screen.dart:475-491` (`_restart`)
  - `lib/features/mealtime/screens/result_screen.dart:274-295` (`_restart`)
- **구체적 재현 시퀀스**:
  1. 차량 A / 아이 이름 "민수"로 타이머를 시작한다.
  2. 타이머 실행 중(또는 결과 확인 전) 홈/설정으로 이동해 공유 프로필의 아이 이름을 "지수"로, 차량을 B(또는 새 커스텀 아바타)로 변경한다.
  3. 타이머를 완료하고 결과 화면(`ResultScreen`)으로 이동한 뒤 "다시 하기" 버튼을 누른다.
- **현재 구현이 실패하는 이유**:
  - 양 모드 `ResultScreen._restart()`는 `startUnifiedTimer()`에 현재 공유 설정(`app.modeConfig(mode)`)을 반영하지 않고, 완료된 이전 세션의 고정 스냅샷인 `ActiveActivityTimerSession.encodeConfig(widget.config)` / `ActiveMealTimerSession.encodeConfig(widget.config)`를 그대로 전달한다.
  - 이는 아키텍처 문서(`docs/unification/01_ARCHITECTURE_KO.md:124`, `06_DECISIONS_AND_OPEN_ISSUES_KO.md:42`)의 **"실행 중 변경한 프로필은 현재 세션에 영향 주지 않고 다음 세션부터 반영"** 규칙을 위반하며, 이전 세션에 잠금 해제/환불 등으로 권한 상태가 바뀐 경우에도 현재 권한 기반 fallback(`effectiveConfigForPurchaseEntitlement`)이 적용되지 않는다.
- **사용자 가시 영향 또는 데이터 무결성 결과**:
  - 사용자가 프로필·차량·아바타를 변경한 뒤 결과 화면에서 "다시 하기"를 누르면 이전 세션의 낡은 이름·차량·아바타로 새 타이머가 시작된다.
- **최소 권장 수정안**:
  - 통합 모드 `_restart()`에서 `app.modeConfig(mode)`의 최신 공유 프로필(및 현재 권한 기준 유효 차량) 위에 직전 세션의 활동/시간/마커(또는 식사 시간/재료) 항목만 병합하여 `startUnifiedTimer()`에 전달한다.
- **이를 검출했어야 할 기존 테스트**:
  - `test/shared/global_session_widget_test.dart` (세션 도중 프로필 변경 후 `ResultScreen` "다시 하기" 검증 없음).
- **권장 회귀 테스트**:
  - 세션 A 시작(이름 "민수", 차량 `motorcycle`) → 홈에서 프로필을 이름 "지수", 차량 `bus`로 변경 → 세션 A 완료 후 `ResultScreen`에서 "다시 하기" → 새로 시작된 세션 B의 `config`가 이름 "지수", 차량 `bus`를 사용함을 검증.

---

#### [CD-12] 일상활동 `HomeScreen._startActivityTimer`가 충돌 확인·구매 중 가드 이전에 `recentTimerService`를 변이

- **심각도**: `Medium`
- **파일 경로 및 정밀 라인 참조**:
  - `lib/screens/home_screen.dart:346-368`
- **구체적 재현 시퀀스**:
  1. 식사(또는 일상활동) 타이머가 이미 실행 중이다 (또는 차량 팩 결제 시트가 진행 중 `purchaseInProgress`이다).
  2. 사용자가 일상활동 홈에서 다른 활동(예: "양치하기 3분")을 탭해 시작을 시도한다.
  3. 활성 세션 충돌 다이얼로그가 뜨고 사용자가 "취소(기존 타이머 유지)" 또는 "기존 타이머로 이동"을 선택한다(또는 구매 중 가드로 시작이 무시된다).
- **현재 구현이 실패하는 이유**:
  - `HomeScreen._startActivityTimer()`가 `startUnifiedTimer()`를 호출하기 **전**인 line 346에서 `await widget.recentTimerService.save(...)`를 예외 처리(`try/catch`) 없이 무조건 실행한다.
  - 따라서 실제로 새 타이머가 시작되지 않았는데도 SQLite의 `daily.presets.recent`가 덮어씌워지며, 만약 `recentTimerService.save()`에서 DB 오류가 발생하면 미처리 예외로 시작 흐름 자체가 조용히 크래시한다.
- **사용자 가시 영향 또는 데이터 무결성 결과**:
  - 시작을 취소했는데도 "최근 사용한 타이머"가 실행되지 않은 활동으로 변경되는 상태 불일치가 발생하며, `recentTimerService` 저장 실패 시 사용자 피드백 없이 버튼이 무반응이 된다.
- **최소 권장 수정안**:
  - `startUnifiedTimer()`가 실제로 새 세션을 시작(준비 성공)했음을 `bool`로 반환하도록 하거나, `startUnifiedTimer()` 성공 이후에 `recentTimerService.save()`를 수행하고 실패는 non-fatal 로깅/처리한다.
- **이를 검출했어야 할 기존 테스트**:
  - `test/shared/global_session_widget_test.dart` (충돌 다이얼로그에서 "유지/취소" 선택 후 `daily.presets.recent` 불변성 검증 없음).
- **권장 회귀 테스트**:
  - 식사 타이머 실행 중 일상활동 홈에서 새 활동 시작 → 충돌 다이얼로그 "유지" 선택 → `SqliteRecentTimerService.load()` 값이 변하지 않았음을 검증.

---

#### [CD-13] `ModeNavigationController._commands` Future 체인 영구 오염 및 `UnifiedModeShell.dispose()`의 만료 참조 잔존

- **심각도**: `Medium`
- **파일 경로 및 정밀 라인 참조**:
  - `lib/navigation/mode_navigation_controller.dart:24-36` (`_enqueue`)
  - `lib/navigation/unified_mode_shell.dart:42, 117-120` (`owner.navigation` 등록/해제)
- **구체적 재현 시퀀스**:
  1. `ModeNavigationController._enqueue()`에 등록된 `command()` 실행 중 라우트 빌더 또는 네비게이터 상태에서 예외가 1회 발생한다.
  2. `_commands = _commands.then(...)`(`mode_navigation_controller.dart:26`)에 `onError` 복구가 없어 `_commands` 자체가 rejected `Future`로 고착된다.
  3. 이후 사용자가 모드 전환(S1), 타이머 진입, 결과 화면 이동 등 어떤 네비게이션 액션을 호출해도 `_commands.then(...)`이 영구적으로 실패를 전파하며 실행되지 않는다.
  4. 별개로 `UnifiedModeShell.dispose()`(`unified_mode_shell.dart:117-120`)가 `_navigation?.dispose()`만 호출하고 `owner.navigation = null` 정리를 하지 않아, 위젯 트리가 재생성/해제된 뒤 외부 호출자가 만료된 `owner.navigation`을 참조할 수 있다.
- **현재 구현이 실패하는 이유**:
  - `ActiveSessionCoordinator.command()`(`active_session_coordinator.dart:72`)는 `_commands = next.then<void>((_) {}, onError: ...)`로 큐 오염을 방지했지만, `ModeNavigationController._enqueue()`에는 동일한 큐 격리 패턴이 빠져 있다.
- **사용자 가시 영향 또는 데이터 무결성 결과**:
  - 네비게이션 콜백 중 일시 예외가 1회 발생하면 앱 전체의 모드 전환 및 타이머/결과 화면 진입이 영구 정지된다.
- **최소 권장 수정안**:
  - `_enqueue()`에서 호출자에게 반환하는 `next`와 내부 체인 `_commands = next.then<void>((_) {}, onError: (Object _, StackTrace __) {});`를 분리한다.
  - `UnifiedModeShell.dispose()`에서 `if (owner.navigation == _navigation) owner.navigation = null;`로 참조를 정리한다.
- **이를 검출했어야 할 기존 테스트**:
  - `test/shared/mode_switch_frames_test.dart`, `test/shared/global_session_widget_test.dart` (네비게이션 콜백 예외 후 후속 네비게이션 테스트 없음).
- **권장 회귀 테스트**:
  - `ModeNavigationController`에 1회 예외를 던지는 `builder`로 `showTimer()` 호출 후, 이어서 `selectMode(AppMode.mealtime)`가 정상 동작하는지 검증.

---

#### [CD-14] 일상활동 `TimerScreen._confirmComplete()` 완료 저장 중 중복 탭 경합

- **심각도**: `Medium`
- **파일 경로 및 정밀 라인 참조**:
  - `lib/screens/timer_screen.dart:1256-1268` (`_confirmComplete` 재진입 분기)
  - `lib/screens/timer_screen.dart:1317-1332` (완료 후 저장 및 주행/결과 전환)
  - `lib/screens/timer_screen.dart:1481-1515` (`_persistCompletedResult`)
- **구체적 재현 시퀀스**:
  1. 일상활동 타이머 조기 완료 다이얼로그에서 "완료"를 확정한다.
  2. `_activeSessionFinalized = true`, `_controller.complete()` 실행 후 `_persistCompletedResult(result)`가 `_completionAwaitingPersistence = result`를 설정하고 SQLite 커밋(`ActiveSessionCoordinator._commands` 직렬 큐)을 대기한다.
  3. SQLite 커밋이 끝나기 직전 사용자가 완료 버튼을 한 번 더 탭한다.
  4. `_confirmComplete()` line 1257이 `pending = _completionAwaitingPersistence != null`을 보고 **진행 중인 저장이 있는데도 `_persistCompletedResult(pending)`를 동시에 한 번 더 호출**한다.
  5. 첫 번째 호출은 `result.completedBeforeEnd == true`로 `_startFinishDrive(result)`(완료 주행 연출)를 시작하고, 두 번째 호출은 line 1260에서 즉시 `_openResult(pending)`을 호출해 완료 주행을 끊고 `reviewUnifiedSession`을 중복 호출한다.
- **현재 구현이 실패하는 이유**:
  - 식사 모드 `TimerScreen`에는 `_isCompleting` 플래그로 완료 저장 진행 중 재진입을 막는 가드가 있으나, 일상활동 `TimerScreen`에는 `_isPersistingCompletion` 같은 in-flight 가드가 없어 `_completionAwaitingPersistence != null`이 "이전 실패 후 재시도 대기"와 "현재 저장 진행 중"을 구분하지 못한다.
- **사용자 가시 영향 또는 데이터 무결성 결과**:
  - 조기 완료 시 완료 주행 연출이 깨지거나 `ResultScreen` 전환이 이중 실행되고, 최악의 경우 2회차 `savePendingResult()`가 이미 커밋 중이거나 변경된 상태와 경합해 불필요한 실패 스낵바를 띄운다.
- **최소 권장 수정안**:
  - `bool _persistingCompletion = false;` 가드를 도입하여 `_persistCompletedResult()` 진행 중에는 `_confirmComplete()`가 즉시 반환하도록 차단하고 `finally`에서 해제한다.
- **이를 검출했어야 할 기존 테스트**:
  - `test/timer_screen_completion_test.dart`, `test/shared/global_session_widget_test.dart` (지연된 `savePendingResult` 중 완료 버튼 연타 테스트 없음).
- **권장 회귀 테스트**:
  - `Completer`로 `savePendingResult`를 지연시킨 상태에서 완료 확인 후 완료 버튼 추가 탭 → `savePendingResult`가 1회만 호출되고 `_startFinishDrive`가 정상 1회만 실행됨을 검증.

---

#### [CD-15] 식사 `ResultScreen` 백그라운드/라우트 전환 시 환호 오디오 미중단 및 `_initializeIntroVideo()` `mounted` 체크 누락

- **심각도**: `Medium`
- **파일 경로 및 정밀 라인 참조**:
  - `lib/features/mealtime/screens/result_screen.dart:141` (`WidgetsBindingObserver` / `RouteAware` 미구현)
  - `lib/features/mealtime/screens/result_screen.dart:229-254` (`_initializeIntroVideo`)
  - (대조) `lib/screens/result_screen.dart` (일상활동 결과 화면은 `WidgetsBindingObserver` 및 `RouteAware`로 백그라운드/하위 라우트 이동 시 오디오·영상 일시정지 구현)
- **구체적 재현 시퀀스**:
  1. 식사 완료 후 `ResultScreen`에 진입해 축하 영상과 환호 오디오(`playCrowdCheering()`)가 재생된다.
  2. 재생 도중 사용자가 앱을 백그라운드로 보내거나(홈 버튼/전화 수신), 화면 내 "보상 목표" 또는 "스티커 앨범"으로 이동한다.
  3. 또는 `_initializeIntroVideo()`가 `await controller.initialize()` 도중 사용자가 빠르게 뒤로가기로 화면을 닫아 `dispose()`가 실행된 직후 `initialize()`가 완료된다.
- **현재 구현이 실패하는 이유**:
  - 식사 `ResultScreen`은 `WidgetsBindingObserver`와 `RouteAware`를 구현하지 않아 백그라운드 진입이나 하위 화면 push 시 환호 오디오와 영상 재생을 멈추지 않는다.
  - `_initializeIntroVideo()`(`lines 236-241`)가 `await controller.initialize()`, `await controller.setLooping(false)`, `await controller.play()` 사이에 `if (!mounted) return;` 검사가 없어, 화면이 이미 dispose된 뒤에도 `controller.play()` 호출(disposed controller 예외) 또는 `playCrowdCheering()` 호출이 시도된다.
- **사용자 가시 영향 또는 데이터 무결성 결과**:
  - 앱을 백그라운드로 내리거나 보상 목표 화면으로 이동했는데도 축하 환호음이 계속 재생되며, 빠른 화면 이탈 시 오디오가 꺼지지 않거나 disposed `VideoPlayerController` 예외가 발생할 수 있다.
- **최소 권장 수정안**:
  - 일상활동 `ResultScreen`과 동일하게 `WidgetsBindingObserver` 및 `RouteAware`를 적용해 `inactive`/`paused` 및 `didPushNext` 시 오디오·영상을 중지한다.
  - `_initializeIntroVideo()`의 각 `await` 직후 `if (!mounted || _introController != controller) return;` 가드를 추가한다.
- **이를 검출했어야 할 기존 테스트**:
  - `test/features/mealtime/` (식사 `ResultScreen` 백그라운드/빠른 이탈 오디오 중지 테스트 없음).
- **권장 회귀 테스트**:
  - 식사 `ResultScreen`에서 인트로 재생 중 `AppLifecycleState.paused` 전환 시 `resultAudioService.stop()`이 호출되고, `initialize()` 완료 전 위젯 dispose 시 `playCrowdCheering()`이 호출되지 않음을 검증.

---

#### [CD-16] 일상활동 `AvatarSetupScreen`의 지연 구매/복원 실시간 미반영 및 양 모드 아바타 모드 저장 실패 시 UI 미복구

- **심각도**: `Low`
- **파일 경로 및 정밀 라인 참조**:
  - `lib/screens/avatar_setup_screen.dart:70-121, 207-213` (`purchaseController` 리스너 및 `SharedAppScope.of` 구독 부재)
  - `lib/screens/avatar_setup_screen.dart:317-331, 344-359` (`_confirmCustomAvatar`, `_useDefaultAvatarImage`)
  - `lib/features/mealtime/screens/avatar_setup_screen.dart:297-311, 324-339` (동일 패턴)
- **구체적 재현 시퀀스**:
  - **경로 A**: 사용자가 일상활동 `AvatarSetupScreen`을 열어 둔 상태에서, 앞서 보류(Ask-to-Buy)되었던 차량 팩 구매 승인 이벤트가 `purchaseStream`으로 도착한다.
    - 식사 `AvatarSetupScreen`은 `MealtimeAccess.maybeOf(context)`(`InheritedWidget`)를 구독해 즉시 리빌드되지만, 일상활동 `AvatarSetupScreen`은 `widget.purchaseController`에 `addListener`도 걸지 않고 `SharedAppScope.of(context)`도 호출하지 않아 화면을 나갔다 들어올 때까지 잠금 아이콘이 풀리지 않는다.
  - **경로 B**: 양 모드 `AvatarSetupScreen`에서 "기본 이미지 사용" 또는 "아바타 저장"을 눌렀을 때 `_updateConfig()`(SQLite 저장)가 실패한다.
    - `setState(() => _avatarMode = ...)`가 `await _updateConfig(...)` **이전**에 실행되고 실패 시 원복되지 않아, 저장에 실패했는데도 UI는 변경된 아바타 모드로 표시된다.
- **현재 구현이 실패하는 이유**:
  - 일상활동 `AvatarSetupScreen`이 `SettingsScreen`(`lib/screens/settings_screen.dart:116`)과 달리 `widget.purchaseController?.addListener(...)`를 누락했다.
  - `_confirmCustomAvatar()` / `_useDefaultAvatarImage()`가 낙관적 `setState` 후 실패 롤백을 수행하지 않는다.
- **사용자 가시 영향 또는 데이터 무결성 결과**:
  - 지연 구매 승인 직후 일상활동 아바타 화면에서 차량이 계속 잠겨 보이고, 저장 실패 시 표시 중인 아바타 모드와 실제 DB 상태가 어긋난다.
- **최소 권장 수정안**:
  - 일상활동 `AvatarSetupScreen`의 `initState`/`didUpdateWidget`/`dispose`에 `widget.purchaseController` 리스너를 추가한다.
  - `_confirmCustomAvatar()`와 `_useDefaultAvatarImage()`는 `await _updateConfig(...)` 성공 후에만 `_avatarMode`를 커밋(또는 실패 시 이전 `_avatarMode`로 `setState` 복구)한다.
- **이를 검출했어야 할 기존 테스트**:
  - `test/avatar_setup_purchase_test.dart`, `test/shared/shared_modes_widget_test.dart` (화면 열린 상태에서 외부 구매 스트림 도착 및 아바타 저장 실패 롤백 테스트 없음).
- **권장 회귀 테스트**:
  - 일상활동 `AvatarSetupScreen` 열린 상태에서 `purchaseStream`으로 구매 완료 이벤트 전달 → 즉시 프리미엄 차량 잠금 해제 확인.
  - `saveProfile` 실패 주입 시 `_avatarMode`가 원래 값으로 유지됨을 확인.

---

### 3.2 표적 검증이 필요한 고신뢰 위험 (High-Confidence Risks Requiring Targeted Verification)

---

#### [HR-01] iOS 구매 복원 3초 타임아웃(`restoreEventTimeout`)이 Apple ID/Face ID 인증 중 조기 만료될 위험

- **심각도**: `High`
- **파일 경로 및 정밀 라인 참조**:
  - `lib/shared/profile/shared_app_controller.dart:22` (`restoreEventTimeout` 기본값 사용)
  - `lib/services/vehicle_pack_purchase_controller.dart:90, 392-422` (`_restoreVehiclePack`)
- **구체적 재현 시퀀스**:
  1. iOS 실기기 사용자가 설정 화면에서 "구매 복원"을 탭한다.
  2. StoreKit이 Apple ID 비밀번호 입력 또는 Face ID 인증 팝업을 띄우며, 사용자가 5~10초 후 인증을 완료한다.
  3. `_restoreVehiclePack()` line 398의 `_purchaseClient.restorePurchases().timeout(const Duration(seconds: 3))` 또는 line 401의 `result.future.timeout(const Duration(seconds: 3))`이 인증 완료 전에 만료된다.
- **현재 구현이 실패할 수 있는 이유**:
  - iOS StoreKit 1/2에서 `restorePurchases()`는 영수증 갱신 및 사용자 인증 UI 표시 시간까지 포함하거나, 스트림으로 `PurchaseStatus.restored`가 도착하기까지 네트워크 지연 포함 3초 이상 소요되는 경우가 흔하다.
  - line 398에서 `TimeoutException`이 발생하면 즉시 `status = error` (`restore_failed`)가 되고, line 401에서 타임아웃되면 소유한 사용자인데도 일시적으로 `status = restoreNotFound`("복원할 구매 내역이 없어요")를 오표시한다(뒤늦게 스트림이 도착하면 소유권 자체는 복구되지만 UX 오안내가 발생).
- **사용자 가시 영향 또는 데이터 무결성 결과**:
  - 실제 구매한 iOS 사용자가 Apple ID 로그인/Face ID를 입력하는 도중 "구매 내역 없음" 또는 "복원 실패" 메시지를 보게 되어 결제 CS 문의를 유발한다.
- **최소 권장 수정안**:
  - `restorePurchases()` 자체의 3초 타임아웃을 실기기 StoreKit 상호작용에 맞는 수준(예: 15~30초, 또는 `restorePurchases()` 완료 이후 이벤트 대기 타임아웃 분리)으로 상향하고, TestFlight / StoreKit 샌드박스 실기기에서 인증 지연을 포함해 측정·검증한다.
- **이를 검출했어야 할 기존 테스트**:
  - `test/shared/purchase_integrity_test.dart` (테스트에서 `restoreEventTimeout: const Duration(milliseconds: 50)` 및 즉시 완료 fake client를 사용해 실기기 지연을 모델링하지 않음).
- **권장 회귀 테스트**:
  - 실기기/샌드박스 테스트: iOS Sandbox 계정 로그아웃 상태에서 "구매 복원" 탭 → 8초간 인증 지연 후 로그인 → `restoreNotFound`/`restore_failed` 오표시 없이 `restored`로 정상 완료되는지 확인.

---

#### [HR-02] `reviewUnifiedSession()`이 `MaterialPageRoute.builder` 내부에서 `owner.presentation.acquire()`를 호출하여 라우트 재빌드 시 `PresentationLease` 교체 위험

- **심각도**: `Medium`
- **파일 경로 및 정밀 라인 참조**:
  - `lib/shared/session/session_navigation.dart:214-237, 243-275` (`reviewUnifiedSession`)
  - `lib/shared/session/presentation_lease.dart:16-38` (`PresentationLeaseOwner.acquire`, `apply`, `release`)
  - `lib/screens/result_screen.dart:145-156`, `lib/features/mealtime/screens/result_screen.dart:162, 268-270`
- **구체적 재현 시퀀스**:
  1. `reviewUnifiedSession()`이 `showResult()`의 `MaterialPageRoute.builder` 안에서 매 빌드마다 `owner.presentation.acquire()`를 호출한다 (`session_navigation.dart:227, 265`).
  2. 결과 화면이 열린 상태에서 `Overlay`/테마/로케일 변경이나 상위 리빌드로 `MaterialPageRoute.builder`가 재호출된다.
  3. 새로운 `lease2`(generation + 1)가 발급되면서 기존 `lease1`의 `allowTimerOrientations()` 명령이 무효화되고, `ResultScreen.didUpdateWidget()`은 새 `widget.orientationService`에 대해 방향 허용을 다시 호출하지 않는다.
- **현재 구현이 실패할 수 있는 이유**:
  - `PresentationLeaseOwner.acquire()`는 사이드이펙트(세대 증가 + `awake.setEnabled(false)` 큐잉)를 갖는 명령형 메서드인데, 순수해야 하는 `WidgetBuilder` 내부에서 호출되고 있다.
- **사용자 가시 영향 또는 데이터 무결성 결과**:
  - 결과 화면 재빌드 타이밍에 화면 회전 허용(`allowTimerOrientations`)이 적용되지 않거나, 불필요한 `wakelock.setEnabled(false)` 플랫폼 채널 호출이 반복될 수 있다.
- **최소 권장 수정안**:
  - `final lease = owner.presentation.acquire();`를 `builder` 바깥(또는 `UnifiedResultBoundary`를 `StatefulWidget`으로 전환하여 `initState`에서 1회 획득, `dispose`에서 정리)으로 이동한다.
- **이를 검출했어야 할 기존 테스트**:
  - `test/shared/presentation_lease_test.dart` (`PresentationLeaseOwner` 단위 테스트만 존재하며 라우트 재빌드 상황은 미검증).
- **권장 회귀 테스트**:
  - 통합 결과 화면이 열린 상태에서 `MaterialApp` 로케일/미디어쿼리 변경으로 라우트 재빌드 유발 → `PresentationLeaseOwner`의 generation이 증가하지 않고 방향 허용이 유지됨을 검증.

---

#### [HR-03] 통합 설정 화면 간 구매 상태 및 복원 피드백 UX 비대칭

- **심각도**: `Medium`
- **파일 경로 및 정밀 라인 참조**:
  - `lib/app.dart:224-231` (`_sharedRestore`)
  - `lib/screens/settings_screen.dart:503-558` (일상활동 설정 차량 팩 카드)
  - `lib/features/mealtime/screens/settings_screen.dart:539-576` (식사 설정 `SharedPurchaseStatus` 및 복원 타일)
- **구체적 재현 시퀀스**:
  1. 사용자가 식사 설정 화면 하단으로 스크롤해 "구매 복원" 타일(`settingsRestorePurchaseTile`)을 탭하고 보호자 게이트를 통과한다.
  2. `app.dart:224-231`의 `_sharedRestore()`는 `await shared.purchases.restoreVehiclePack()`만 호출하고 스낵바를 띄우지 않는다.
  3. 상태 텍스트를 표시하는 `SharedPurchaseStatus`(`mealtime/screens/settings_screen.dart:540`)는 차량 팩 카드 **위**에 배치되어 있어, 작은 화면이나 큰 글꼴에서 하단 "구매 복원" 타일을 탭할 때 뷰포트 밖에 있어 복원 결과("복원 완료" / "내역 없음" / "오류")를 사용자가 보지 못할 수 있다.
  4. 반대로 일상활동 설정 화면(`lib/screens/settings_screen.dart:503-558`)은 `SharedPurchaseStatus`를 렌더링하지 않아 `pending`(승인 대기) 또는 `error`(ack 실패) 상태가 일반 "잠김" 상태와 구분되지 않는다.
- **현재 구현이 실패할 수 있는 이유**:
  - 두 설정 화면이 구매 상태 표시 및 복원 완료 피드백 방식을 각기 다르게 구현하고 있다.
- **사용자 가시 영향 또는 데이터 무결성 결과**:
  - 식사 설정에서 구매 복원 후 아무 일도 일어나지 않은 것처럼 보이고, 일상활동 설정에서는 승인 대기(`pending`) 중인 구매 상태가 보이지 않는다.
- **최소 권장 수정안**:
  - 식사 설정의 복원 액션 완료 후에도(또는 `_sharedRestore()` 공통 경로에서) 결과를 스낵바로 알리고, 일상활동 설정 차량 팩 카드에도 `SharedPurchaseStatus`를 표시해 양 모드의 구매 상태 가시성을 일치시킨다.
- **이를 검출했어야 할 기존 테스트**:
  - `test/shared/shared_modes_widget_test.dart` (식사 설정에서 `SharedPurchaseStatus` 위젯 존재만 확인, 가시성/스낵바 및 일상활동 설정 `pending` 표시는 미검증).
- **권장 회귀 테스트**:
  - 360×640 소형 화면 + `textScaler: 1.5`에서 식사 설정 "구매 복원" 실행 시 사용자에게 즉시 보이는 피드백(스낵바 또는 가시 상태 배너)이 표시되고, 일상활동 설정에서도 `pending` 상태 문구가 노출됨을 검증.

---

#### [HR-04] 아바타 이미지 영구 보관(`deleteAvatarImage` no-op)으로 인한 고아 PNG 누적 위험

- **심각도**: `Medium`
- **파일 경로 및 정밀 라인 참조**:
  - `lib/shared/profile/unified_avatar_image_service.dart:82-106`
- **구체적 재현 시퀀스**:
  1. 사용자가 아바타 설정 화면에서 사진을 여러 번 고르거나(저장하지 않고 취소 포함) 차량별로 반복 교체한다.
  2. `savePickedAvatarImage()`는 매 선택마다 `Documents/unified_avatar_images/avatar_<id>.png`에 새 PNG를 쓰며, `deleteAvatarImage()`는 의도적 no-op(`lines 102-106`)이다.
- **현재 구현이 실패할 수 있는 이유**:
  - 활성/복구 가능 세션 스냅샷이 참조 중인 이미지를 조기 삭제하지 않기 위한 의도적 안전 장치(P4 설계)이나, 이를 정리할 참조 기반 GC(Garbage Collector)가 아직 구현되어 있지 않아 장기 사용 시 앱 Documents 디렉터리 용량이 단조 증가한다.
- **사용자 가시 영향 또는 데이터 무결성 결과**:
  - 아바타 변경이 잦은 기기에서 앱 저장 공간이 회수되지 않는다(즉시 크래시 요인은 아니나 출시 후 후속 정리 필요).
- **최소 권장 수정안**:
  - 앱 초기화 시점에 `shared.profile`, `session.active`, `session_outcomes`(미확인/완료) 어디에서도 참조하지 않고 일정 유예 기간(예: 24시간)이 지난 `unified_avatar_images/avatar_*.png`만 안전하게 정리하는 GC 작업을 P7/후속 마일스톤으로 계획한다.
- **이를 검출했어야 할 기존 테스트**:
  - `test/support/shared_profile_purchase_scenarios.dart` (파일 보존만 검증하며 고아 파일 상한은 미검증).
- **권장 회귀 테스트**:
  - GC 도입 시: 활성 세션과 미확인 결과에 참조된 아바타는 유지되고, 어떤 레코드도 참조하지 않는 고아 파일만 삭제됨을 검증.

---

### 3.3 테스트 커버리지 공백 (Test Coverage Gaps)

> 본 감사에서 `flutter test --no-pub` **1,104개 테스트가 모두 통과**했음에도 위 확정 결함들이 검출되지 않은 구조적 이유를 정리한다.

---

#### [TG-01] 일상활동 타이머 런타임 설정 변경 + 완료 저장 결합 테스트 부재

- **심각도**: `Critical`
- **파일 경로 및 정밀 라인 참조**: `test/shared/global_session_widget_test.dart`, `test/unified_database_test.dart`
- **구체적 재현 시퀀스**: 일상활동 타이머 시작 후 소리/응원영상 설정 변경 → 완료 → 스티커 선택 → 커밋 흐름을 검증하는 테스트가 단 하나도 없다.
- **실패 이유**: `CD-01`이 정확히 이 조합(`runtimeSettings` 저장 후 `savePendingResult`)에서만 발현되므로 기존 테스트가 100% 놓쳤다.
- **영향**: 출시 차단 버그(`CD-01`) 미검출.
- **최소 권장 수정안**: DB 테스트(`test/unified_database_test.dart`)와 위젯 테스트(`test/shared/global_session_widget_test.dart`) 모두에 "런타임 설정 변경 후 완료" 케이스 추가.
- **기존 관련 테스트**: `test/shared/global_session_widget_test.dart` (설정 변경 없는 완료만 커버).
- **권장 회귀 테스트**: `CD-01`의 권장 회귀 테스트 참조.

---

#### [TG-02] 릴리즈 모드(`kReleaseMode == true`) 부트스트랩 및 조건부 UI 검증 부재

- **심각도**: `Critical`
- **파일 경로 및 정밀 라인 참조**: `test/unification_preview_bootstrap_test.dart:24`, `lib/screens/home_screen.dart:725`
- **구체적 재현 시퀀스**: 기본 `flutter test`에서 `unification_preview_bootstrap_test.dart`가 `skip`되고 있으며, 모든 테스트가 디버그 모드(`kReleaseMode == false`)로만 실행된다.
- **실패 이유**: `CD-02`(`home_screen.dart:725`의 `!kReleaseMode`)는 디버그/테스트 빌드에서 절대 분기가 실행되지 않는다.
- **영향**: 릴리즈 빌드에서 통합 앱 미동작 또는 일상활동 홈 모드 스위처 누락.
- **최소 권장 수정안**: 릴리즈 전환 후 `unification_preview_bootstrap_test.dart`의 `skip` 제거 + 정적 검사 + 실기기 `--release` 스모크를 CI/릴리즈 체크리스트에 필수 포함.
- **기존 관련 테스트**: `test/unification_preview_bootstrap_test.dart` (현재 스킵됨).
- **권장 회귀 테스트**: `CD-02`의 권장 회귀 테스트 참조.

---

#### [TG-03] 홈 복귀 카드 취소 시 리비전 상승 경합 테스트 부재

- **심각도**: `High`
- **파일 경로 및 정밀 라인 참조**: `test/shared/global_session_widget_test.dart`
- **구체적 재현 시퀀스**: 홈 화면이 `_activeStore.load()`로 세션을 캐시한 뒤, 도착 전이나 알람 음소거로 DB 리비전이 증가한 상태에서 홈 카드 취소 버튼을 누르는 테스트가 없다.
- **실패 이유**: 기존 취소 테스트는 `ActiveSessionCoordinator.cancel()` 또는 리비전 변동 없는 경로만 검증해 `CD-03`을 놓쳤다.
- **영향**: 실제 홈 UI에서의 세션 취소 실패 미검출.
- **최소 권장 수정안**: `global_session_widget_test.dart`에 Daily/Mealtime 홈 카드 취소(도착/음소거 후) 시나리오 추가.
- **기존 관련 테스트**: `test/support/global_session_scenarios.dart` (코디네이터 레벨 취소만 커버).
- **권장 회귀 테스트**: `CD-03`의 권장 회귀 테스트 참조.

---

#### [TG-04] 경계 장애 시나리오 테스트 부재 (`begin()` 실패 이탈, 도착 후 시계 역행, 오디오 예외 시 배너)

- **심각도**: `High`
- **파일 경로 및 정밀 라인 참조**: `test/support/global_session_scenarios.dart`, `test/shared/global_session_widget_test.dart`
- **구체적 재현 시퀀스**: (1) `beginPreparedSession` 실패 후 스낵바 소멸 및 이탈, (2) 도착 이후 시계가 과거로 이동한 상황, (3) `TimerAudioService`가 예외를 던지는 상황의 테스트가 없다.
- **실패 이유**: 기존 테스트가 모두 `NoopTimerAudioService`(항상 성공)와 단조 증가 시계만 사용해 `CD-04`, `CD-05`, `CD-06`을 검출하지 못했다.
- **영향**: 장애 복구/예외 경계에서의 사용자 갇힘·알람 미중단·배너 오염 미검출.
- **최소 권장 수정안**: 실패 주입 오디오 Fake와 역행 가능 시계로 위 3개 시나리오를 `global_session_scenarios.dart` 및 `global_session_widget_test.dart`에 추가.
- **기존 관련 테스트**: `test/support/global_session_scenarios.dart`.
- **권장 회귀 테스트**: `CD-04`, `CD-05`, `CD-06`의 권장 회귀 테스트 참조.

---

#### [TG-05] IAP 컨트롤러 장애·복구 경계 테스트 부재

- **심각도**: `High`
- **파일 경로 및 정밀 라인 참조**: `test/shared/purchase_integrity_test.dart`, `test/support/shared_profile_purchase_scenarios.dart`
- **구체적 재현 시퀀스**: (1) `buyVehiclePack` 진행 중 `purchaseStream.addError`, (2) 유료 사용자(`owned`) 오프라인 `recoverPurchases()` 실패 후 `SharedPurchaseStatus` 위젯 검증, (3) 보류 구매 거절/만료 후 재구매 시나리오가 없다.
- **실패 이유**: 기존 테스트가 `entitlement.vehiclePackUnlocked` 불변성만 검증하고 `state.status`와 `_unresolvedPurchase` 교착 해제 여부를 검증하지 않아 `CD-08`을 놓쳤다.
- **영향**: 결제 오류 후 영구 교착 및 오프라인 유료 사용자 오류 문구 노출 미검출.
- **최소 권장 수정안**: `purchase_integrity_test.dart`에 `CD-08` 3개 시나리오 추가.
- **기존 관련 테스트**: `test/shared/purchase_integrity_test.dart`.
- **권장 회귀 테스트**: `CD-08`의 권장 회귀 테스트 참조.

---

#### [TG-06] 실기기 네이티브 스토어·접근성·대화면 및 OS 킬 경계 수동 검증 미완료

- **심각도**: `Medium`
- **파일 경로 및 정밀 라인 참조**: `docs/unification/P6D_IMPLEMENTATION_REPORT_KO.md` (수동 검증 매트릭스 M01–M05), `integration_test/global_session_process_recovery_test.dart`
- **구체적 재현 시퀀스**: P6-d 보고서에도 명시된 대로, 실기기 VoiceOver/TalkBack(M01), 실물 iPad Split View/외장 키보드(M02), OS 최대 글꼴/디스플레이 확대(M03), 실기기 StoreKit/Play Billing 네이티브 시트+구매 중 네비게이션 잠금(M04–M05)은 아직 미실행 상태이다. 또한 `global_session_process_recovery_test.dart`는 에뮬레이터/시뮬레이터 프로세스 경계 프로브이며, 릴리즈 빌드 기준 실기기 확인이 남아 있다.
- **실패 이유**: 호스트 `flutter test` 및 시뮬레이터만으로는 플랫폼 네이티브 결제 시트 타이밍(`resumed` 라이프사이클 중첩, StoreKit 3초 타임아웃 등)과 스크린리더 포커스 순서를 검증할 수 없다.
- **영향**: `HR-01` 같은 실기기 전용 IAP/접근성 회귀가 출시 후 발견될 위험.
- **최소 권장 수정안**: 릴리즈 블로커(`CD-01`, `CD-02`) 및 High 결함 수정 후 Android/iOS 실기기에서 M01–M05와 릴리즈 모드 스모크를 반드시 완료한다.
- **기존 관련 테스트**: `integration_test/p6d_layout_test.dart`, `test/shared/p6d_accessibility_test.dart`.
- **권장 회귀 테스트**: `docs/unification/05_TEST_RELEASE_PLAN_KO.md`의 실기기 수동 체크리스트(M01–M05 + Sandbox/Internal Track 구매·복원·오프라인 복귀) 수행 기록 첨부.

---

### 3.4 비차단 설계 관찰 사항 (Non-Blocking Design Observations)

---

#### [DO-01] DB 레이어 `_validateSettings()`에서 Daily의 `activityId == 'meal'` 방어 심층화(Defense-in-Depth)

- **심각도**: `Low`
- **파일 경로 및 정밀 라인 참조**: `lib/shared/storage/local_state_database.dart:986-1009`
- **구체적 시퀀스**: 현재 `ActiveSessionCoordinator.prepare()`(`line 135`), `SqliteSavedTimerPresetService.save()`, `SqliteRecentTimerService.save()`에서는 Daily의 `activityId == 'meal'`을 차단하고 있으나, `LocalStateDatabase._validateSettings()` 자체는 이를 검사하지 않는다.
- **관찰 사유**: 현재 모든 정상 경로에서 차단되므로 당장의 버그는 아니지만, `LocalStateDatabase` 자체가 최종 경계 불변식을 강제하도록 `if (mode == AppMode.daily && config['activityId'] == 'meal') throw const FormatException(...)`을 추가하면 향후 호출 경로가 늘어나도 교차 모드 오염을 원천 차단할 수 있다.
- **영향**: 현재 정상 UI 경로에서는 발생하지 않음(비차단).
- **최소 권장 수정안**: `_validateSettings()`에 2줄 검사 추가.
- **기존 관련 테스트**: `test/unified_database_test.dart`.
- **권장 회귀 테스트**: `db.daily.saveSettings({'activityId': 'meal', ...})`가 `UnifiedDataException`을 던지는지 검증.

---

#### [DO-02] 레거시 `SharedPreferences` 서비스 및 `UnificationPreviewService` 잔존

- **심각도**: `Low`
- **파일 경로 및 정밀 라인 참조**: `lib/app.dart`, `lib/development/unification_preview.dart`, `lib/services/local_settings_service.dart`, `lib/services/local_activity_progress_service.dart`, `lib/services/local_purchase_entitlement_store.dart`
- **구체적 시퀀스**: 통합 모드(`_usingSharedPreview == true`)에서는 모든 저장 경로가 SQLite(`LocalStateDatabase`)로 연결되어 `SharedPreferences`에 의존하지 않음을 코드로 확인했다. 다만 릴리즈 전환 전까지 구형 진입점과 `UnificationPreviewService`가 공존하고 있다.
- **관찰 사유**: 통합 모드를 릴리즈 기본값으로 전환한 뒤 구형 `SharedPreferences` 분기가 오래 남으면 유지보수 혼선 및 잘못된 생성자 주입 위험이 커진다(단, 기존 사용자 마이그레이션 계획이 있다면 그 범위 내에서만 유지).
- **영향**: 통합 모드 실행 시 기능적 영향 없음(비차단).
- **최소 권장 수정안**: 릴리즈 전환 완료 후 불필요한 레거시 프리뷰/단독 분기 정리 계획을 수립한다.
- **기존 관련 테스트**: `test/unified_database_test.dart:45-84` (레거시 `SharedPreferences` 무시 확인).
- **권장 회귀 테스트**: 통합 루트 전체 흐름 실행 후 `SharedPreferences`에 새 키가 기록되지 않음을 검증.

---

#### [DO-03] 단일 JSON row(`app_state` 4행) 구조의 장기 이력 증가 시 직렬화 비용

- **심각도**: `Low`
- **파일 경로 및 정밀 라인 참조**: `lib/shared/storage/local_state_database.dart:100-140`
- **구체적 시퀀스**: `daily`, `mealtime` 진행 데이터 전체(이력, 스티커, 보상 목표)가 각 1개 JSON row에 직렬화된다.
- **관찰 사유**: P2 설계 문서(`03_DATA_IAP_DESIGN_KO.md`)에서 원자성과 단순성을 위해 의도적으로 채택한 2-테이블 구조이며, 현재 규모에서는 문제가 없다. 다만 수천 건 이상의 이력이 누적된 장기 사용자 기기에서는 매 완료/로드마다 전체 JSON 인코딩·디코딩 비용이 선형 증가할 수 있으므로 추후 이력 아카이빙/상한 또는 v2 스키마 고려 여지만 인지해 두면 충분하다.
- **영향**: 초기·중기 사용 기간 동안 문제 없음(비차단).
- **최소 권장 수정안**: 당장 변경 불필요. 추후 성능 프로파일링 대상으로만 추적.
- **기존 관련 테스트**: `test/unified_database_test.dart`.
- **권장 회귀 테스트**: 필요 시 이력 1,000건 기준 `loadSnapshot()` / `commitCompletion()` 소요 시간 벤치마크 추가.

---

#### [DO-04] P6-d 이후 의도적 브랜드/카피 커밋(`e14ae3e`, `803c870`, `8f6f2db`)과 이전 단계 문서 간 경미한 차이

- **심각도**: `Low`
- **파일 경로 및 정밀 라인 참조**: `lib/shared/widgets/mode_brand_header.dart`, `lib/shared/l10n/mode_texts.dart`, `lib/screens/home_screen.dart:728-732`, `docs/unification/P6B_IMPLEMENTATION_REPORT_KO.md`, `docs/unification/P6C_IMPLEMENTATION_REPORT_KO.md`
- **구체적 시퀀스**: P6-d 완료 이후 사용자 요청/추가 커밋으로 식사 모드 로고(`assets/images/yamyam_logo_eng.webp`), 한국어 식사 모드명(`냠냠`), 일상활동 홈 아이 이름 개인화 제목이 의도적으로 반영되었다.
- **관찰 사유**: `assets/images/yamyam_logo_eng.webp`는 `pubspec.yaml`의 `assets/images/`에 정상 포함되며 `release_asset_bundle_test.dart` 및 `mode_localization_test.dart`도 통과하므로 **결함이 아니다**. 다만 P6-b/P6-c 문서만 보는 리뷰어가 오인하지 않도록 출시 직전 문서만 현행화해 두는 것이 좋다.
- **영향**: 제품 동작 영향 없음(비차단).
- **최소 권장 수정안**: 필요 시 `docs/unification/04_UX_NAVIGATION_KO.md` 또는 최종 릴리즈 노트에 최신 브랜드/카피 기준 반영.
- **기존 관련 테스트**: `test/release_asset_bundle_test.dart`, `test/shared/mode_localization_test.dart`.
- **권장 회귀 테스트**: 현행 테스트로 충분.

---

## 4. 근거 및 문서 불변식 대조표 (Evidence & Invariant Verification Matrix)

설계 문서(`01_ARCHITECTURE_KO.md`, `03_DATA_IAP_DESIGN_KO.md`, `04_UX_NAVIGATION_KO.md`, `05_TEST_RELEASE_PLAN_KO.md`) 및 P2–P6 구현 보고서의 핵심 주장과 실제 프로덕션 코드 검증 결과는 다음과 같다.

| 우선순위 영역 | 문서 불변식 / 주장 | 코드 검증 결과 | 핵심 코드 참조 |
|---|---|---|---|
| **P0** 단일 활성 타이머 슬롯 | Daily/Mealtime 합쳐 전역 1개 활성 세션만 허용, `SessionKey(mode, id)` 격리 | **충족** (단, 홈 카드 취소 리비전 갱신 누락 `CD-03` 존재) | `local_state_database.dart:262-295`, `active_session_coordinator.dart:129-160` |
| **P0** 원자적 완료·삭제·톰스톤 | 단일 SQLite 트랜잭션 커밋, 중복 콜백 멱등, 삭제 후 재실행 차단 | **충족** (Daily/Mealtime 각각 100회 동시 완료·삭제 레이스 검증됨) | `local_state_database.dart:412-560`, `sqlite_activity_progress_service.dart`, `local_meal_progress_service.dart` |
| **P0** 활성→대기→완료 상태 전이 | 런타임 설정 변경과 불변 `session.config` 양립 | **위반 (`CD-01`)** — Daily 런타임 설정 변경 후 `savePendingResult`가 `_validateSession`에서 확정 실패 | `sqlite_daily_services.dart:252-279, 338-366`, `local_state_database.dart:964-972` |
| **P0** 도착 및 시계 경계 | 도착 후 시간 경과/역행 시 일관된 상태 유지 | **위반 (`CD-05`)** — `_updateElapsed` 단조 클램프 누락으로 알람 음소거·식사 완료 실패 | `activity_timer_controller.dart:159-178`, `meal_timer_controller.dart:153-171`, `active_session_coordinator.dart:237-239` |
| **P1** 타이머 이탈 지속성 & 오류 복구 | 저장/시작 실패 시 안전 재시도 및 이탈 가능 | **부분 위반 (`CD-04`, `CD-14`)** — `begin()` 실패 후 스낵바 소멸 시 `TimerScreen` 갇힘, Daily 완료 중복 탭 경합 | `timer_screen.dart:440-448, 1256-1268, 1581-1584`, `mealtime/screens/timer_screen.dart:495-503, 1430-1432` |
| **P1** 오프스크린 실행 & 배너/오디오 | 오디오/화면 lease 직렬화, 전역 배너 정확성 | **부분 위반 (`CD-06`, `CD-15`, `HR-02`)** — 오디오 오류가 전역 배너를 저장 오류로 치환, 식사 결과 화면 백그라운드 오디오 누수 | `active_session_coordinator.dart:323-325, 357-359`, `session_navigation.dart:318-331`, `mealtime/screens/result_screen.dart:141, 229-254` |
| **P1** 단일 IAP 스트림 & 오프라인 권한 보호 | 단일 `VehiclePackPurchaseController`, 오프라인 시 권한 미회수 | **부분 위반 (`CD-08`, `HR-01`)** — 권한 자체(`vehiclePackUnlocked`)는 유지되나 스트림 오류 시 영구 교착, Android 오프라인 시 유료 사용자 UI 오류 노출, iOS 3초 타임아웃 위험 | `vehicle_pack_purchase_controller.dart:95-102, 181-212, 317, 381, 398-401`, `shared_purchase_status.dart:12-30` |
| **P1** 공유 프로필 & 런타임 설정 병합 | 동시 수정 시 필드 손실 방지(lost-update 방지), 다음 세션 반영 | **부분 위반 (`CD-07`, `CD-11`, `CD-16`)** — 타이머/결과 고정 `baseline`으로 OFF→ON 원복 미저장, "다시 하기" 시 최신 프로필 미반영 | `session_navigation.dart:122-151`, `shared_app_controller.dart:193-225`, `result_screen.dart:485-489` |
| **P2** 통합 SQLite 경로 & 정책 분리 | 통합 모드에서 `SharedPreferences` 미사용, Daily(스티커 선택)/Mealtime(자동 지급) 정책 유지 | **충족** (단, 식사 보상/스티커 로드 오류 처리 누락 `CD-10`, 온보딩/이름 실패 잠금 `CD-09` 존재) | `shared_mode_home.dart`, `mealtime_home.dart`, `meal_progress_policy.dart` |
| **P2** 로컬라이제이션 & 릴리즈 준비도 | 5개 언어 키 정합성, 릴리즈 전환 준비 | **로컬라이제이션 충족 / 릴리즈 준비 미충족 (`CD-02`)** — 릴리즈 플래그 비활성 + `home_screen.dart:725` 숨겨진 `!kReleaseMode` 잔존 | `app_feature_flags.dart:9-10`, `app.dart:83-89`, `home_screen.dart:725` |

---

## 5. 검토 및 실행한 테스트·정적 분석 내역

본 감사에서는 리포지토리를 변경하지 않는 읽기 전용 명령만 실행하여 현재 HEAD(`8f6f2db`) 상태를 직접 검증했다.

### 5.1 실행한 검증 명령 및 결과

| 검증 항목 | 실행 명령 | 결과 | 비고 |
|---|---|---|---|
| 정적 분석 | `flutter analyze --no-pub` | **통과** (`No issues found!`) | 경고/오류 0건 |
| 로컬라이제이션 감사 | `python3 tool/audit_unification_localizations.py` | **통과** (`Checked 125 bundles / 3810 members`) | 5개 로케일 키·구조 일치 |
| 전체 단위/위젯 테스트 | `flutter test --no-pub` | **1,104 통과 / 1 스킵 / 0 실패** (56초) | 스킵 1건: `test/unification_preview_bootstrap_test.dart:24` (`!AppFeatureFlags.unificationPreviewAvailable`) |
| 레거시/모드 격리 정적 스캔 | `grep` 기반 `SharedPreferences`, `kReleaseMode`, Mealtime `AppTexts` 교차 임포트 검사 | **확인 완료** | Mealtime의 Daily `AppTexts` 오임포트 0건; `home_screen.dart:725`의 숨겨진 `!kReleaseMode` 발견 (`CD-02`) |

### 5.2 정밀 검토한 핵심 테스트 파일
- `test/unified_database_test.dart`
- `test/features/mealtime/sqlite_mealtime_test.dart` 및 `test/support/mealtime_database_scenarios.dart`
- `test/support/global_session_scenarios.dart` 및 `test/shared/global_session_widget_test.dart`
- `test/shared/purchase_integrity_test.dart` 및 `test/support/shared_profile_purchase_scenarios.dart`
- `test/shared/shared_modes_widget_test.dart`
- `test/shared/presentation_lease_test.dart`
- `test/shared/mode_localization_test.dart`
- `test/release_asset_bundle_test.dart`
- `integration_test/global_session_process_recovery_test.dart`

---

## 6. 권장 수정 우선순위 및 검증 전략

### Phase 1 — 출시 차단 결함 수정 (필수)
1. **`CD-01` 수정**: `SqliteActiveActivityTimerSessionStore.savePendingResult()` 및 `updatePendingResultIfSessionMatches()`에서 `pendingResult['daily'].session.config`를 불변 `current.active!.config`와 정합화하고, 런타임 설정(`motivationState['runtimeSettings']`)을 보존하도록 수정.
2. **`CD-02` 수정**: `lib/screens/home_screen.dart:725`의 `&& !kReleaseMode` 제거 후, 릴리즈 전환 결정 시점에 맞춰 `AppFeatureFlags` / `app.dart`의 릴리즈 진입점을 통합 앱으로 전환.

### Phase 2 — 고위험 P0/P1 결함 수정 (출시 전 강력 권고)
3. **`CD-03` 수정**: 일상활동/식사 홈 `_cancelActiveTimer()`의 최신 리비전 기반 취소 + `try/catch` 에러 처리 추가.
4. **`CD-04` 수정**: `begin()` 실패 시 화면 내 영구 재시도/이탈 경로 제공 + Mealtime `_previewController` dispose 보강.
5. **`CD-05` 수정**: 양 모드 타이머 컨트롤러 `_updateElapsed()`에 도착 상태 하한 클램프 추가 + `acknowledgeAlarm()`에 DB `phase == arrived` 조건 반영.
6. **`CD-06` 수정**: `_reload()` `try/finally` 보호 + 오디오 오류를 `coordinator.error`에서 분리 + `_syncAlarm()` 실패 시 `_alarmPlaying` 원복.
7. **`CD-07` 수정**: `_openTimer()` / `reviewUnifiedSession()`의 `onConfigChanged`가 고정 스냅샷이 아닌 직전 기준선(`lastBaseline`)을 추적하도록 수정.
8. **`CD-08` 수정**: `purchaseStream.onError` 교착 해제, `_recoverPurchases()`의 `owned`/`purchaseInProgress`/`pending` 상태 보호 및 `_purchaseUpdates` 직렬화.

### Phase 3 — 중/저위험 결함 및 UX 정합성 개선
9. **`CD-09` ~ `CD-16`** 및 **`HR-01` ~ `HR-03`** 순차 수정 (iOS 복원 타임아웃 상향, `PresentationLease` 획득 위치 이동, 식사 보상/스티커 에러 뷰, 온보딩/이름 저장 에러 복구, "다시 하기" 최신 프로필 적용, `ModeNavigationController` 큐 에러 격리, Daily 완료 중복 탭 가드, 식사 결과 오디오 라이프사이클, 일상활동 아바타 구매 리스너 및 설정 복원 피드백 통일).

### 검증 전략
1. **자동 회귀 테스트 추가**: Phase 1~3의 각 결함에 대해 3장에서 제안한 단위·DB·위젯 회귀 테스트를 먼저 작성해 실패를 확인(Red)한 뒤 수정으로 통과(Green)시킨다.
2. **릴리즈 모드 스모크 검증**: `flutter build apk --release` / `flutter build ios --release` 빌드 후 실기기에서 S0→식사 홈→S1→일상활동 홈→타이머 소리 토글 후 완료→결과 화면→다시 하기→홈 취소까지 전체 플로우를 확인한다.
3. **네이티브 스토어 및 접근성 매트릭스 완료**: StoreKit Sandbox / Play Internal Test에서 구매·복원(인증 지연 포함)·오프라인 복귀·보류 구매 거절과 P6-d 수동 항목(M01–M05)을 실기기에서 완료한다.

---

## 7. 잔여 불확실성 (Remaining Uncertainty)

본 감사는 소스 코드 정밀 추적 및 호스트 환경 `flutter test`/`flutter analyze`를 기반으로 수행되었으며, 다음 영역은 실기기 및 스토어 환경 검증 전까지 불확실성이 남아 있다.

1. **실제 iOS StoreKit / Android Google Play Billing 네이티브 콜백 타이밍**:
   - `HR-01`(iOS 3초 `restoreEventTimeout`)과 Android 결제 시트 닫힘 직후 `AppLifecycleState.resumed` → `recoverPurchases()`와 `purchaseStream` 도착 순서 경합은 실기기 샌드박스/내부 테스트에서만 최종 확인 가능하다.
2. **실제 OS 강제 종료(SIGKILL / Android Force-Stop) 시점의 SQLite 파일 시스템 경계**:
   - `PRAGMA journal_mode = DELETE`, `PRAGMA synchronous = FULL` 설정과 `integration_test/global_session_process_recovery_test.dart` 구조는 건전하지만, 본 감사에서는 에뮬레이터/실기기 대상 `integration_test`를 직접 실행하지 않았으며 P5 보고서 기록에 의존한다.
3. **실기기 접근성(VoiceOver / TalkBack) 및 하드웨어 환경(실물 iPad Split View, 외장 키보드, OS 최대 글꼴)**:
   - P6-d 수동 검증 매트릭스(M01–M05) 미실행 항목에 대한 시각·포커스 회귀 여부는 실기기 확인이 필요하다.
4. **기존 단독 Timey Rider 사용자 데이터와의 관계**:
   - 현재 통합 DB(`LocalStateDatabase`)는 의도적으로 레거시 `SharedPreferences`를 읽지 않는다(`03_DATA_IAP_DESIGN_KO.md` 결정). 기존 스토어 설치 사용자가 업데이트할 때의 이력·설정·구매 복원 안내(특히 Android/iOS 기구매자의 자동 `recoverPurchases` 의존성)가 제품 정책과 완전히 합의되었는지 출시 전 최종 확인이 필요하다.
