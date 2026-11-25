# P7 전 독립 코드 감사 검증

기준은 Timey Rider `8f6f2db`와 [Gemini Neon 감사 보고서](INDEPENDENT_CODE_AUDIT_KO.md)다. CD-01~16, HR-01~04의 인용 위치와 호출 경로를 현재 작업 트리에서 대조했다. 호스트에서 Flutter 3.44.1, Dart 3.12.1, SQLite FFI, 주입 시계와 가짜 결제·오디오 서비스로 검증했다. 실제 스토어, Android/iOS 릴리즈 바이너리, 실기기 장애 주입은 미실행이다.

통합판 출시를 막는 가장 직접적인 제품 결함은 **CD-01의 Daily 완료 저장 실패**다. **CD-02의 릴리즈 진입점 잠금은 예정된 게이트**다. 게이트를 이후 해제할 때는 별도의 Daily S1 UI 가드도 처리해야 한다. CD-03~08에는 재현된 결함과 범위가 과장된 주장, 의도된 보호 동작이 함께 있다.

## 판정 기준

| 판정 | 기준 |
|---|---|
| 재현된 결함 | 현재 코드에서 기대 동작과 실제 상태의 차이를 관찰 |
| 코드 확인 결함 · 미재현 | 호출 경로와 결과를 소스에서 확인, 실행 재현은 미완료 |
| 네이티브 검증이 필요한 개연성 있는 위험 | Dart 경로는 확인했고 실제 발생 조건이나 영향은 기기·스토어에서 확인 필요 |
| 오탐 / 의도된 동작 | 인용된 실행 경로가 성립하지 않거나 명시된 제품·안전 계약과 일치 |

본문의 번호는 현재 소스 행이다. 감사 3.1~3.2의 백틱 경로·행 표기 92개를 중복 제거해 파일 존재와 범위를 기계적으로 확인한 뒤 실제 분기를 대조했다. 누락 경로는 CD-14의 `test/timer_screen_completion_test.dart` 한 곳이다. 동일 이름의 파일은 [식사 테스트 디렉터리](../../test/features/mealtime/timer_screen_completion_test.dart)에 있다. 범위 안에 있어도 지목한 코드나 실행 조건을 정확히 설명하지 않는 인용은 아래에 정정했다.

## CD-01~08 우선 검증

### CD-01 · 재현된 결함 · 치명적

- **경로** — [Daily TimerScreen 1007–1063, 1140–1169, 1481–1515, 1580–1584](../../lib/screens/timer_screen.dart)에서 런타임 설정 변경과 완료 저장이 같은 `_timerConfig`를 사용한다. [Daily SQLite 저장소 241–289, 338–366, 380–417](../../lib/shared/storage/sqlite_daily_services.dart)는 일반 저장에서 시작 config를 유지하고 `runtimeSettings`를 따로 저장하지만, 완료 저장에서는 변경된 config를 pending 내부에 쓰고 바깥쪽 config만 원래 값으로 고정한다. [DB 277–295, 949–978](../../lib/shared/storage/local_state_database.dart)의 pending config 동등성 검사에서 실패한다.
- **재현** — 통합 Daily 실행 중 소리 OFF→ON 한 번, 조기 완료 확인. SQLite에서 바깥 config는 OFF, 활성 런타임 설정은 ON임을 먼저 확인했다. 완료 시 `UnifiedDataException: Invalid session v1 state`가 기록되고 `running`이 남았다. 기대값은 `awaitingStickerChoice`와 결과 화면이다. 도착 완료도 1373행에서 같은 저장 함수를 호출한다.
- **범위 정정** — 서로 다른 값이 저장 시점까지 남아 있어야 한다. 토글 횟수 자체는 원인이 아니다. 홈 이탈을 막는 직접 원인은 `_completionAwaitingPersistence`가 남아 있는 상태다. 코디네이터의 실패 후 reload는 컨트롤러를 복원할 수 있다. 세션이 다시 열릴 때 저장된 런타임 값이 병합되므로 값의 불일치가 유지되면 같은 오류 경로로 들어간다. 강제 종료 및 재실행은 이번에 재현하지 않았다.
- **후속 확인** — 유효한 기존 Daily pending은 DB 제약상 이미 동일 config를 가진다. 감사가 제시한 스티커 재저장 시 config 불변성 충돌은 정상 v1 row에서 독립적으로 도달할 수 없다. 다만 두 pending 작성 경로 모두 `_encode`로 다시 만들면서 기존 `motivationState.runtimeSettings`를 전달하지 않는다. 수정 후 최초 pending, 스티커 선택·건너뛰기, confirmed intent 복구, DB 재오픈, 완료 원자성 및 정확히 한 번 지급을 함께 검증해야 한다.

### CD-02 · 오탐 / 의도된 동작 및 코드 확인 결함 · 미재현

- **현재 게이트** — [기능 플래그 4–10행](../../lib/config/app_feature_flags.dart)의 `!kReleaseMode && unificationPreviewRequested`와 [앱 83–89행](../../lib/app.dart)의 `_usingUnificationPreview`는 의도된 잠금이다. [main 20–33행](../../lib/main.dart)이 이 플래그로 통합 부트스트랩과 기존 Daily 초기화를 분기한다. release에서는 `ENABLE_UNIFICATION_PREVIEW=true`를 줘도 두 조건이 거짓이다. 기본 부트스트랩 테스트는 [24행](../../test/unification_preview_bootstrap_test.dart)에서 opt-in을 기다리며 스킵한다. define을 활성화한 호스트 실행에서는 selector 진입이 통과했다.
- **전환 시 발생할 결함** — [Daily 홈 725–736행](../../lib/screens/home_screen.dart)은 콜백이 있어도 release에서 `ModeHomeHeader` 대신 기존 헤더를 선택한다. [Mealtime 홈 789–794행](../../lib/features/mealtime/screens/home_screen.dart)은 콜백만 검사한다. [모드 셸 30–40행](../../lib/navigation/unified_mode_shell.dart)과 [Daily 홈 연결 84–99행](../../lib/shared/profile/shared_mode_home.dart)을 따라 실제로 양쪽에 모드 전환 콜백이 연결되는 것을 확인했다. 현재 프로덕션 진입점에서는 도달 불가다. severity는 **현재 결함 없음, 통합 릴리즈 전환 조건**이다.
- **정확한 전환 조건** — 별도 출시 작업에서 `main`이 legacy 설정·권한 초기화보다 먼저 통합 앱을 기본 부팅하도록 하고, `TimeyRiderApp`의 기본 인자와 두 preview 분기 조건을 함께 정렬해 실제 `UnifiedModeShell`이 열리게 한다. 플래그 정의 한 곳만 고치면 앱의 release 가드가, 앱 가드만 고치면 main·기본값·shared 분기 조건이 남을 수 있다. Daily 헤더는 출시 구성에서 콜백으로 S1 노출을 판단해야 한다. 전체 `kReleaseMode` 검색에서 확인한 [Mealtime 타이머 최소 시간 정책](../../lib/features/mealtime/config/meal_timer_policy.dart)과 motivation media 기본 비활성 정책은 별개다.
- **전환 승인 증거** — P6 수동 수락과 P7 필수 테스트 이후, 일반 release 빌드가 개발 define 없이 iOS·Android에서 S0→Meal 홈→S1 Daily 홈→S1 Meal 홈을 왕복해야 한다. 반대 방향, Daily 개인화 헤더, 기존 active/pending/권한 보존, 단일 구매 소유자도 확인한다. profile 빌드에서는 `kReleaseMode`가 거짓이므로 숨은 가드를 검증할 수 없다. 앱 ID·상품 ID·서명·버전 및 제출은 기존 출시 절차를 따른다. [P6-d 수동 검증](P6D_IMPLEMENTATION_REPORT_KO.md) · [출시 체크리스트](05_TEST_RELEASE_PLAN_KO.md) · [프로젝트 릴리즈 절차](../release_process.md)

### CD-03 · Daily 재현된 결함 · 높음 / Meal 동일 리비전 주장 오탐

- **경로와 재현** — Daily 활성 세션을 둔 상태로 홈에 들어가 복귀 카드를 로드했다. 시계를 이동해 도착 전이를 커밋한 뒤 같은 카드에서 취소를 확정했다. [Daily 홈 499–529, 778–794행](../../lib/screens/home_screen.dart) → [공용 홈 90–92행](../../lib/shared/profile/shared_mode_home.dart) → [CoordinatedDailyStore 76–96행](../../lib/shared/session/coordinated_services.dart) → [SQLite Daily clear 302–313행](../../lib/shared/storage/sqlite_daily_services.dart)에서 예전 리비전을 전달해 `Stale or foreign active session`이 화면 콜백 밖으로 전파됐다. 취소 tombstone이 생기지 않았다.
- **Meal 대조** — [식사 홈 489–519행](../../lib/features/mealtime/screens/home_screen.dart)에도 예외 처리가 없다. 그러나 [Meal 저장소 26–30, 91–101행](../../lib/features/mealtime/services/active_meal_timer_session_store.dart)은 로드 때 키만 기억하고 취소 때 최신 리비전을 읽는다. 동일 도착 시나리오에서 active 제거와 canceled outcome을 확인했다. 다른 키, 실제 저장 실패, 동시 명령은 별도 경계다.
- **수정 기준** — 카드/확인 대화상자가 표시한 정확한 `SessionKey`로만 대상을 고정하고 같은 키의 최신 리비전을 직렬 경로에서 사용한다. **다른 세션, pending, 완료 outcome을 취소할 수 없어야 한다.** 양쪽 홈의 실제 실패 피드백은 함께 다룰 수 있다.

### CD-04 · 재현된 결함 · 높음, 자동 만료 주장 정정

- **경로** — [Daily 428–449, 1140–1169, 1580–1584행](../../lib/screens/timer_screen.dart), [Meal 428–507, 996–1015, 1429–1432행](../../lib/features/mealtime/screens/timer_screen.dart). DB의 실제 실패 주입 지점은 [`beginPrepared` 318행](../../lib/shared/storage/local_state_database.dart)이다. 시작 트랜잭션 실패 후 프리뷰는 닫히고 durable preparing 예약은 유지된다.
- **재현** — 모드별로 첫 `beginPrepared` 쓰기를 실패시켰다. 6초를 진행해도 재시도 액션이 남았다. Flutter의 액션 있는 `SnackBar`는 이 SDK에서 기본 `persist: true`다. 스낵바를 아래로 스와이프해 닫고 홈 버튼을 탭하자 두 화면 모두 남았다. 사용 가능한 재시도 경로가 사라진 뒤의 고립이 확인됐다. 시작 중 이탈을 막는 보호 자체는 유효하다.
- **별개 하위 결함** — 식사 길이 `duration.inMinutes > 5`에서 재시도하면 437행이 이전 `_previewController`를 dispose하지 않고 교체한다. 코드로 확인했다. 이전 reverse가 끝난 시점의 ticker는 비활성이므로 dispose 때 active ticker assertion이 난다는 주장은 입증되지 않았다. 컨트롤러 재사용 또는 수명 정리와 시작 실패 복구 UI를 함께 검증할 수 있다.

### CD-05 · 재현된 결함 · 높음

- **경로** — [Daily 컨트롤러 73, 124–144, 159–178, 204–206행](../../lib/controllers/activity_timer_controller.dart), [Meal 컨트롤러 78, 120–139, 153–171, 197–199행](../../lib/features/mealtime/controllers/meal_timer_controller.dart). 양 컨트롤러의 restore는 도착 하한을 유지하지만 경과시간 재계산은 유지하지 않는다. [코디네이터 233–246, 339–360행](../../lib/shared/session/active_session_coordinator.dart)은 재생에는 DB phase를, 음소거에는 메모리 `hasArrived`를 사용한다.
- **재현** — 도착을 DB에 저장하고 가짜 알람 시작을 확인한 뒤 시계를 시작 후 1분으로 되돌렸다. 양쪽 전역 배너의 음소거를 탭했지만 DB ack는 false였다. Meal의 `completedAtArrival`로 실제 저장소를 호출했을 때 [Meal 정책 20–30행](../../lib/features/mealtime/domain/meal_completion_validation.dart)의 `Invalid Meal completion identity or policy`가 pending 쓰기 전에 발생했다. [Meal 화면 1197–1208, 1240–1246행](../../lib/features/mealtime/screens/timer_screen.dart)도 이 저장소로 연결된다. 정책을 완화할 근거는 없다.
- **범위 정정** — Daily의 일반 도착 패널은 [1378–1400행](../../lib/screens/timer_screen.dart)에서 목표 길이와 계산한 도착 시각을 완료 함수에 명시적으로 넘긴다. 감사가 인용한 기본 인자 `complete(completedAfterEnd)`의 모순은 컨트롤러 및 별도 직접 완료 분기의 가능성이며, 일반 도착 패널이 모순된 이력을 커밋한다는 주장은 성립하지 않는다. 시간대 표시 변경만으로 epoch가 역행하지 않는다. 수정 후 Daily 고정 도착 기록과 Meal 도착 이후 경과 증가 정책을 보존해야 한다.

### CD-06 · 오디오 배너 재현된 결함 / reload 코드 확인 결함 · 미재현 · 높음

- **오디오** — [코디네이터 311–327, 339–360행](../../lib/shared/session/active_session_coordinator.dart)의 오디오 오류가 저장 명령과 같은 `error`를 갱신한다. 알람 시작을 실패시킨 뒤 홈으로 이동해 배너를 갱신했을 때 [전역 배너 317–332행](../../lib/shared/session/session_navigation.dart)의 저장 오류 분기가 복귀 액션을 숨겼다. 에러 대입 자체에는 즉시 리스너 통지가 없다. `_alarmPlaying` 선반영으로 동일 상태에서 자동 재시도가 생략될 수 있다. 시작 실패와 중지 실패의 실제 오디오 상태가 다르므로 두 경우에 같은 플래그 값으로 원복하는 방식은 검증이 필요하다.
- **reload** — 같은 코디네이터 [55–74, 106–125, 265–272행](../../lib/shared/session/active_session_coordinator.dart)을 대조했다. 읽기·outcome 조회·핸들 복원 중 실패하면 정리 없이 `_reloading`이 남을 수 있다. 명령의 오류 처리에서 다시 읽기가 성공하면 해제된다. 두 번째 읽기도 실패하면 원래 예외가 가려질 수 있다. 성공하는 후속 reload 전까지 도착 저장이 막힐 수 있고, 별도 `refreshFromClock()`의 스케줄 호출까지 일괄 정지하는 것은 아니다. 읽기 실패 주입과 복구 시점은 미재현이다.

### CD-07 · 타이머 재현된 결함 · 중간 / 결과 화면 토글 주장 오탐

- **경로와 재현** — [`_openTimer` 122–151행](../../lib/shared/session/session_navigation.dart)의 고정 기준선과 [`saveModeConfig` 193–225행](../../lib/shared/profile/shared_app_controller.dart)의 필드 diff를 확인했다. 양 타이머에서 초기 OFF→ON→OFF를 실제 소리 버튼으로 실행했다. 첫 저장은 ON을 반영했고 원복 후에도 모드 DB row는 ON이었다. 이는 다음 실행 기본값 문제이며 CD-01의 활성 행·pending config 충돌과 별개의 저장 경계다.
- **결과 화면** — [결과 라우트 228–234, 266–272행](../../lib/shared/session/session_navigation.dart)에 동일 형태의 콜백이 있지만, 양쪽 `ResultScreen`은 직접 호출하지 않는다. [Daily 466–499행](../../lib/screens/result_screen.dart)과 [Meal 274–303행](../../lib/features/mealtime/screens/result_screen.dart)에서 legacy 재시작 분기만 콜백을 전달한다. 통합 재시작은 `_openTimer`를 새로 지나간다. 런타임 변경 의도만 병합하고 다른 화면이 변경한 설정이나 공용 프로필을 덮어쓰지 않게 검증한다.

### CD-08 · 상태 덮어쓰기·큐 경합 재현된 결함 · 높음 / 거래 해소는 네이티브 검증 필요

- **8A, 가드와 복구** — [구매 컨트롤러 93–103, 313–322, 344–366, 379–385행](../../lib/services/vehicle_pack_purchase_controller.dart)에서 스트림 수준 오류는 `error`만 게시한다. 스토어가 구매 시작을 수락한 뒤에는 거래가 남아 있을 수 있다. 가짜 스트림 오류 후 두 번째 buy와 직접 restore가 호출되지 않고, 빈 조회 후에도 가드가 유지됐다. 양성 조회에서 구매가 전달되자 권한이 저장됐고 동일 업데이트의 스트림 재전달까지 ack는 한 번이었다. 보류 구매도 빈 조회만으로 풀리지 않았으며 지연된 취소 이벤트가 들어오면 재구매가 가능했다. 따라서 **즉시 재구매 차단은 의도된 보호**이며 **재시작 전 무조건 교착**은 오탐이다. terminal 이벤트가 끝내 오지 않는 거절·만료 거래에서 사용자 복구가 막히는지는 네이티브 검증 대상이다.
- **8A, 플랫폼 차이** — [IAP adapter 115–126, 169–172, 212–227행](../../lib/services/iap_purchase_client.dart)의 Android 복구 조회는 pending을 보존하지만 iOS 조회는 항상 빈 배열이다. 고정 Android 플러그인의 restore가 조회 항목을 restored로 바꾸는 경로에서도 adapter는 Billing 구매 상태가 pending이면 pending을 우선한다. Android 정상 빈 결과·오류·iOS 미지원 응답을 거래 취소의 동일한 증거로 쓸 수 없다. iOS는 거래 스트림과 명시적 StoreKit 복원으로 확인할 수 있으며 앱의 직접 복원은 현재 미해결 상태에서 막힌다. 스트림 오류 핸들러가 직접 복구를 예약하지 않는 점도 확인했다. 기존 foreground 복구, 보류·ack 실패의 30초 재시도와 구별해야 한다.
- **8B, 전경 복귀** — [앱 137–145행](../../lib/app.dart)의 resumed → [구매 컨트롤러 181–212행](../../lib/services/vehicle_pack_purchase_controller.dart)에서 background 조회 실패가 현재 UI status를 `error`로 덮어쓴다. fake로 캐시 보유 `idle`, `purchased`, `purchaseInProgress`, `pending` 네 상태를 재현했다. 보유자의 권한 캐시는 보존된다. 미보유 진행/보류의 파생 ownership은 `notOwned`에서 `error`로 바뀐다. [공용 상태 UI 12–30행](../../lib/shared/profile/shared_purchase_status.dart)은 오류 메시지를 선택하고, [모드 셸 30–35행](../../lib/navigation/unified_mode_shell.dart)의 화면 이동 가드는 status에 의존해 풀릴 수 있다. [Daily 복원 304–336행](../../lib/screens/settings_screen.dart)은 미보유 pending이면 기본 분기에서 복원 중을, error이면 오류를 표시할 수 있다. 비행기 모드가 실제 조회 실패를 항상 일으킨다는 근거는 없다.
- **8C, 큐 우회** — `_failedCompletions`의 ack 재시도를 지연시킨 상태에서 pending 업데이트를 보냈다. ack가 끝나기 전에 새 status가 적용됐다. [구매 컨트롤러 133–145, 181–197, 429–557행](../../lib/services/vehicle_pack_purchase_controller.dart)의 두 비동기 경로가 인터리빙한다. 같은 키의 중복 ack는 기존 처리/완료/ack 집합으로 막는 경로가 있으며, 이 테스트에서 중복 청구나 권한 유실은 관찰하지 않았다.
- **수정 기준** — 스트림 오류에서 `_unresolvedPurchase`를 무조건 초기화하거나 purchase/restore 가드를 status 하나로 바꾸면 안 된다. 거래 불확실성과 복구 UI를 분리하고, 권한 저장 후에만 ack하며, ack 실패를 명확히 남기고 복구를 동일 큐에 직렬화한다. 같은 거래의 purchased/restored 변형은 현재 dedup 키가 status를 포함하므로 한 거래의 대조/중복 제거도 증거가 필요하다. 플랫폼별로 성공·지연·거절·빈 조회·조회 오류·동시 ack의 의미를 확인하기 전에는 새 청구를 다시 열 근거가 부족하다.

## CD-09~16 및 HR-01~04

| 항목 | 판정과 보정 심각도 | 현재 소스에서 확인한 경로 및 범위 |
|---|---|---|
| CD-09 | 코드 확인 결함 · 미재현 · 중간 | [Daily 온보딩 38–47행](../../lib/screens/onboarding_screen.dart)과 [이름 설정 26–36행](../../lib/screens/child_name_setup_screen.dart)은 await가 실패하면 버튼 플래그 정리까지 못 간다. [공용 홈 70–83행](../../lib/shared/profile/shared_mode_home.dart)이 SQLite 저장 콜백을 직접 넘긴다. 해당 화면 인스턴스에서 재시도가 막히며 DB 유실 근거는 없다. |
| CD-10 | 코드 확인 결함 · 미재현 · 중간, W10 수락 조건 | [Meal 보상 목표 292–306행](../../lib/features/mealtime/screens/reward_goal_screen.dart)과 [스티커 컬렉션 20–30, 65–76행](../../lib/features/mealtime/screens/sticker_collection_screen.dart)은 snapshot 오류를 검사하지 않는다. 목표는 생성 폼을, 컬렉션은 종류별 0개 표시를 렌더링한다. 원본 저장 데이터를 초기화하는 경로는 확인되지 않았다. |
| CD-11 | 코드 확인 결함 · 미재현 · 중간 | [Daily 466–491행](../../lib/screens/result_screen.dart), [Meal 274–295행](../../lib/features/mealtime/screens/result_screen.dart)의 재시작은 결과 ack 후 새 세션을 만들면서 저장된 과거 `widget.config` 전체를 사용한다. `startUnifiedTimer`와 prepare에는 최신 프로필·유효 차량 병합이 없다. 진행 중 스냅샷 고정은 의도된 정책이며 새 실행에는 최신 프로필이 적용되어야 한다. 현재 구매 권한의 자동 회수는 별개 경로다. [결정 문서 §4](06_DECISIONS_AND_OPEN_ISSUES_KO.md) |
| CD-12 | 코드 확인 결함 · 미재현 · 중간 | [Daily 홈 325–368행](../../lib/screens/home_screen.dart)은 통합 분기에서 충돌 확인과 구매 중 가드보다 먼저 recent를 기록한다. [`startUnifiedTimer` 50–112행](../../lib/shared/session/session_navigation.dart)은 이미 bool을 반환한다. 반환 계약을 새로 추가할 필요는 없고, 예약 성공의 의미와 UI 이동 성공을 혼동하면 안 된다. recent 쓰기 실패는 해당 진입에서 미처리다. |
| CD-13 | 코드 확인 결함 · 미재현 · 중간, 예시 경로 오탐 | [탐색 컨트롤러 24–36, 91–119행](../../lib/navigation/mode_navigation_controller.dart)의 큐 내부 `canNavigate`/명령이 던지면 뒤 명령이 그 실패를 이어받는다. `showTimer`의 화면 builder는 라우트 build 시점에 호출되어 감사가 제시한 큐 실패 주입점과 다르다. [모드 셸 42, 117–120행](../../lib/navigation/unified_mode_shell.dart)은 owner 참조를 정리하지 않는다. dispose된 컨트롤러는 자체 가드로 후속 동작을 거부하므로 곧바로 잘못된 화면으로 이동한다는 근거는 없다. |
| CD-14 | 코드 확인 결함 · 미재현 · 중간 | [Daily 1256–1268, 1317–1332, 1481–1515, 1743–1795행](../../lib/screens/timer_screen.dart)의 완료 버튼은 조기 완료 저장을 기다리는 동안 다시 활성 경로로 들어갈 수 있다. pending은 저장 중과 저장 실패 후를 구분하지 않아 두 번째 저장/결과 전환이 가능하다. 트랜잭션 직렬화와 완료 멱등성 때문에 이중 지급은 별도 입증이 필요하다. Daily 관련 기존 테스트는 [timer_completion_lifecycle_test.dart](../../test/timer_completion_lifecycle_test.dart) 등을 참고한다. |
| CD-15 | 코드 확인 결함 · 미재현 · 중간, 네이티브 체감은 미검증 | [Meal 결과 141, 229–270행](../../lib/features/mealtime/screens/result_screen.dart)은 독립 환호 서비스에 대한 pause/route 처리가 없고 비동기 영상 초기화 후 mounted 검사 전에 play·환호를 요청한다. [Daily 결과 149행 이후](../../lib/screens/result_screen.dart)는 수명주기와 route를 관찰한다. 고정 `video_player 2.10.1`은 기본 paused/resumed 관찰로 영상 자체를 제어한다. 따라서 앱 백그라운드에서 영상까지 반드시 계속된다는 주장은 과하다. 하위 route 전환과 환호의 실제 동작은 별도로 테스트한다. |
| CD-16 | 코드 확인 결함 · 미재현 · 낮음 | [Daily 아바타 70–121, 207–213행](../../lib/screens/avatar_setup_screen.dart)은 락 계산 시 최신 controller를 읽지만 구매 상태 변경이 단독으로 rebuild를 보장하지 않는다. [Daily 317–331, 344–359행](../../lib/screens/avatar_setup_screen.dart)과 [Meal 297–311, 324–339행](../../lib/features/mealtime/screens/avatar_setup_screen.dart)은 선반영한 avatar mode를 DB 실패 후 복구하지 않는다. 저장 오류 스낵바는 이미 있다. 구매 상태 구독과 저장 실패 UI는 서로 다른 원인이다. |
| HR-01 | 네이티브 검증이 필요한 개연성 있는 위험 · 조건부 높음 | [공용 컨트롤러 22, 100–104행](../../lib/shared/profile/shared_app_controller.dart)과 [구매 컨트롤러 90, 392–422행](../../lib/services/vehicle_pack_purchase_controller.dart)은 스토어 Future와 이벤트 대기에 각각 3초를 적용한다. 첫 타임아웃은 `restore_failed`, 두 번째는 여전히 restoring일 때 권한 유무로 `restored` 또는 `restoreNotFound`다. Dart 타임아웃은 native 작업을 취소하지 않으며 뒤늦은 유효 이벤트가 권한을 수정할 수 있다. 기존 fake Future 타임아웃 테스트는 20ms이고, 감사의 50ms 구성은 [공용 시나리오 48행](../../test/support/shared_profile_purchase_scenarios.dart)에 있다. StoreKit 인증이 언제 나타나는지와 Future/이벤트의 실제 분포는 남아 있다. |
| HR-02 | 코드 확인 결함 · 미재현 · 중간 | [결과 탐색 214–237, 243–275행](../../lib/shared/session/session_navigation.dart)의 builder가 [lease 16–38행](../../lib/shared/session/presentation_lease.dart)의 새 세대·wakelock 명령을 발행한다. Daily 방향 허용의 정확한 인용은 [180행](../../lib/screens/result_screen.dart)이며 감사의 145–156행은 생성·필드 선언이다. [Meal 162, 268–270행](../../lib/features/mealtime/screens/result_screen.dart)은 init/dispose에서만 방향을 요청한다. builder 재호출 시 lease가 바뀌는 것은 코드로 확정할 수 있다. 이미 플랫폼에 적용된 회전 허용이 즉시 해제된다는 근거는 없으며, 대기 중 명령 누락과 반복 native 호출을 검증해야 한다. |
| HR-03 | 코드 확인 결함 · 미재현 · 낮음 | [앱 224–231행](../../lib/app.dart)은 보호자 확인 후 복원만 호출한다. [Meal 설정 539–576행](../../lib/features/mealtime/screens/settings_screen.dart)의 status와 복원 타일은 떨어져 있다. [Daily 설정 503–558, 704–712행](../../lib/screens/settings_screen.dart)은 잠김/해제 카드와 복원 스낵바를 제공하나 카드의 pending 표시가 없다. 두 모드의 피드백 차이는 확인했고, 작은 뷰포트에서 결과가 실제로 가려지는 조합은 미확인이다. |
| HR-04 | 오탐 / 의도된 동작 · 알려진 저장공간 한계, 후순위 | [아바타 저장소 73–106행](../../lib/shared/profile/unified_avatar_image_service.dart)은 선택마다 PNG를 만들고 삭제를 보류한다. 취소·실패 편집의 고아 파일은 누적될 수 있다. [P4 보고서](P4_IMPLEMENTATION_REPORT_KO.md)가 참조 보호와 GC 후순위를 명시한다. 향후 정리는 프로필·활성 세션·복구 가능 또는 보존 outcome·열린 편집 draft와 동시 쓰기를 고려해야 한다. 기간만으로 삭제할 근거는 없다. |

## 자동 검증 결과

`flutter test --no-pub --reporter json`의 기존 테스트는 **1,104개 통과, 1개 opt-in 스킵, 실패 0개**였다. 새 테스트는 **18개 중 Red 15개, 보호 동작 대조군 3개 통과**였다. 따라서 전체 명령은 실패로 끝난다. Red는 컴파일 또는 fixture 설치 실패가 해결된 최종 실행의 결과다.

| 테스트 | 실행 결과 |
|---|---|
| CD-01 Daily 런타임 소리 변경 후 조기 완료 | Red 1. pending 대신 running, DB 상태 검증 오류 |
| CD-03 홈 복귀 카드에서 도착 이후 취소 | Daily Red 1. `StorageConflict` 및 활성 행 잔존. Meal 1개 통과. canceled outcome 기록 |
| CD-04 첫 시작 쓰기 실패, 재시도 스낵바 스와이프, 홈 탭 | Red 2. 6초 후 스낵바 유지 확인, 닫은 뒤 양 모드 이탈 실패 |
| CD-05 도착 후 시계 역행 | Red 3. Daily·Meal 음소거 ack 미기록, Meal 도착 완료 저장 충돌 |
| CD-06 알람 시작 예외 후 홈 배너 갱신 | Red 1. 복귀 액션 소실 |
| CD-07 양 타이머 소리 OFF→ON→OFF | Red 2. 최종 SQLite 설정 ON |
| CD-08 백그라운드 조회 오류와 ack 재시도 직렬화 | Red 5. 상태 보존 4개, 큐 순서 1개 |
| CD-08 스트림 오류 또는 pending 후 응답 | 2개 통과. 중복 buy 차단, 유효 이벤트·조회에 의한 복구, 동일 이벤트 ack 1회 |

표적 회귀만 다시 실행해도 Red 15개와 통과 3개가 동일했다. [세션·UI 테스트](../../test/shared/global_session_widget_test.dart) · [결제 테스트](../../test/shared/purchase_integrity_test.dart)

```sh
flutter test --no-pub test/shared/global_session_widget_test.dart test/shared/purchase_integrity_test.dart --plain-name CD-
flutter test --no-pub --dart-define=ENABLE_UNIFICATION_PREVIEW=true test/unification_preview_bootstrap_test.dart test/app_feature_flags_test.dart
```

두 번째 명령은 2개 통과했다. `flutter analyze --no-pub`는 이슈 0개, 로컬라이제이션 감사(`python3 tool/audit_unification_localizations.py`)는 125개 번들·3,810개 멤버를 통과했다. Dart format과 `git diff --check`도 통과했다.

## 수정 그룹과 순서

1. **완료 저장과 재진입** — CD-01을 우선 처리하면서 CD-14를 같은 완료 경계에서 검증한다. 시작 config, 완료의 불변 identity, runtime overlay, 스티커 선택 후 confirmed intent를 보존한다. CD-07은 같은 테스트에서 런타임 전환을 공유하되 다음 실행 기본값 쓰기의 독립 결함으로 검증한다.
2. **세션 복구와 도착** — CD-06의 reload 정리와 DB/오디오 오류 분리를 먼저 다룬다. 이어 CD-03의 정확한 키 기반 취소, CD-04의 시작 실패 후 재시도·이탈과 프리뷰 수명, CD-05의 도착 하한과 ack 조건을 각 경계에서 검증한다. UI 실패와 신규 세션을 취소하는 데이터 위험을 구분한다.
3. **결제** — CD-08의 조회 실패 상태 및 직렬화, 미확정 거래의 명시적 복구를 함께 검증한다. HR-01의 인증 대기와 HR-03의 복원 피드백을 같은 스토어 시나리오에서 확인한다. 유료 권한이 저장된 뒤 ack 실패한 경우를 일반 백그라운드 조회 실패와 구분한다.
4. **오류 수락과 화면 수명** — CD-09·10은 저장/읽기 실패 시 명시적 복구, CD-11·12는 실제 새 세션 생성 시점, CD-13·15·HR-02는 라우트와 화면 수명 검증으로 묶는다. CD-16 UI와 HR-04 보관 비용은 따로 검증한다.
5. **출시 전환** — 이전 단계의 차단 기준과 [P7 필수 검증](05_TEST_RELEASE_PLAN_KO.md)을 통과한 후 CD-02의 부트스트랩과 Daily S1을 함께 전환한다.

## 출시 차단 및 후순위

- **통합판 차단** — CD-01, CD-03 Daily, CD-04 양 모드, CD-05 양 모드/Meal 완료, CD-06의 세션 액션 소실과 reload 복구, CD-08의 불확실한 거래 복구 및 상태·ack 경계. CD-10은 문서상 W10 통과 조건에 포함한다. 실제 출시 시점에는 CD-02의 부트스트랩과 S1 동작도 필요하다.
- **P7 수락 증거** — 실제 iOS/Android restore·오프라인 재실행, 신규 통합 데이터의 kill/update 내구성 및 중복 지급 없음, P6 M01~M05와 실기기 성능 확인. HR-01이 실제로 복원을 잘못 종료하면 결제 수락을 차단한다.
- **후순위** — CD-07, CD-09, CD-11~16, HR-02~04는 현재 증거로 독립 출시 차단으로 올리지 않는다. CD-14는 CD-01 인접 경로라 일찍 검증하고, CD-09의 첫 사용자 진입 실패나 CD-13의 실제 탐색 정지가 실기기 수락에서 드러나면 우선순위를 다시 판단한다.

## 남은 불확실성과 수동 확인

- **릴리즈 진입과 전환** — iOS/Android 실제 release 모드 S0·양방향 S1 왕복 및 P6-d 수동 항목과 성능. 기존 release gate가 닫힌 상태에서 통합 release 사용 흐름은 실행하지 않았다.
- **저장 경계** — 실제 기기에서 Daily 도착 완료와 영상 설정 변경, 스티커 선택·건너뛰기를 확인한다. DB 트랜잭션 전후의 프로세스 종료·재실행과 통합판 업데이트에서도 데이터 보존을 확인한다. CD-06의 읽기 장애 주입, CD-14의 지연 쓰기와 재탭, 결과 화면 회전·하위 route·오디오 중단이 남았다.
- **스토어** — iOS StoreKit 인증 지연·Ask-to-Buy 승인/거절/만료·late event, Android Play Billing 실제 오프라인 복귀·pending/종결 조회·재연결·ack 순서, 양 플랫폼 실제 구매 복원. 빈 결과의 범위와 신뢰도, 동일 거래 상관관계, 복원 성공까지 사용자 피드백을 확인한다.
- **업데이트 범위** — 현재 설계는 사전 출시 레거시 로컬 이력의 이관을 범위에 두지 않는다. 실제 Timey 상품 복원과 신규 통합 데이터의 in-place update는 P7 수락 조건이다. [설계 결정](06_DECISIONS_AND_OPEN_ISSUES_KO.md)

검증 산출물은 이 문서와 두 테스트 파일이다. 제품 코드와 출시 설정 수정은 이 검증 단계에 포함되지 않았다.
