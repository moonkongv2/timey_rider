# 진행 중인 타이머의 소리 설정 반영 계획

## 사용자 동작

일상·식사 설정에서 효과음·응원, 배경음악, 종료음을 바꾸면 같은 모드에서 실행 중이거나 일시정지한 타이머와 다음 타이머에 적용한다. 모두 끄면 주행 소리 버튼이 비활성화되고, 하나라도 켜면 다시 누를 수 있다. 직접 누른 주행 음소거(rideMuted)는 유지한다. 종료음만 켰을 때는 버튼이 활성화되고 실제 소리는 도착 시점에 난다. 지나간 효과음과 응원 이벤트는 다시 재생하지 않는다.

같은 모드의 적용 가능한 세션이 있을 때 설정에 “변경한 소리 설정은 진행 중인 타이머에도 적용돼요.”를 표시한다. 현재 모드·세션 상태를 구독하고 기존 5개 언어의 설정 문구와 접근성 상태를 함께 갱신한다. 이미 도착했거나 결과를 처리하는 중이면 이후 타이머의 기본값만 바뀐다.

## 변경 경로와 경합 방지

1. 양쪽 SettingsScreen._update는 현재 SharedAppController.saveModeConfig에 화면의 전체 설정과 baseline을 넘긴다. 일상·식사 홈과 UnifiedModeShell의 설정 진입점 모두 같은 저장 계약을 사용한다. 소리 스위치는 조작한 키와 목표 bool, 조작 순간의 SessionKey를 전달한다. 빠른 탭은 화면의 최신 사용자 선택을 기준으로 순서대로 저장하고, 늦은 응답으로 다른 토글이나 최신 표시값이 되돌아가지 않게 한다. 공유 컨트롤러 없는 화면의 기존 콜백도 유지한다.
2. 모드 기본값과 실행 세션 오디오 변경을 기존 SQLite 트랜잭션 안에서 함께 기록한다. 트랜잭션에서 최신 활성 행의 mode·sessionId가 일치하고 phase가 running/paused이며 pendingResult가 없는 경우에만 motivationState.runtimeSettings의 해당 오디오 키를 병합한다. 대상이 종료·교체되면 기본값만 저장한다. 쓰기 실패 시 둘 다 롤백하고 UI에 기존 저장 실패 안내를 표시한다. 시작 config, 타이머 경과 시간, 응원 일정, rideMuted, bgmYielded, 알람 확인값을 보존한다. 기존 데이터는 effectiveConfig의 상속 규칙으로 읽고, 명시적으로 바꾼 키와 상속값 보존에 필요한 독립 키만 쓴다. 스키마 변경은 필요하지 않다.
3. 설정 저장은 SharedAppController._serialize에서 ActiveSessionCoordinator.command로 진입한다. 커밋 뒤 코디네이터가 최신 행을 다시 읽고 알람을 동기화한다. 재진입은 최신 effectiveConfig를 사용한다. 오래된 화면의 dispose/save, pause, 완료 저장이 이전 세 오디오 값을 다시 쓰지 않도록 일상·식사의 세션 저장소에서 최신 오디오 키를 보존한다. 현재 타이머의 음소거 변경은 rideMuted만 반영한다.
4. 설정 화면에서 플레이어를 시작하지 않는다. BGM 적용은 타이머 화면이 표시되고 실행 중일 때 기존 동기화 경로로 수행한다. 일시정지·백그라운드·통화·외부 음악 양보 상태를 존중한다. 설정 ON을 명시적 주행 음소거 해제나 외부 음악 양보 해제로 취급하지 않는다. 화면 밖에서 시간이 끝날 수 있으므로 종료음 변경은 복귀 때까지 미루지 않는다. 도착 전이가 먼저 확정된 경우 해당 도착의 알람을 뒤늦게 켜거나 다시 울리지 않는다.

### 큐 순서와 쓰기 소유권

- 현재 [SharedAppController.saveModeConfig와 _serialize](../lib/shared/profile/shared_app_controller.dart)는 초기화 뒤 입력을 직렬화하고 모드 기본값과 공용 프로필을 저장한다. [SharedStateStore._saveModeConfig](../lib/shared/storage/local_state_database.dart)의 트랜잭션을 확장해 소리 입력일 때만 단일 키와 입력 시점의 SessionKey를 함께 처리한다. 일반 설정·프로필 저장은 기존 경로를 사용한다.
- 소리 입력의 실행 순서는 `초기화 완료 → _serialize → sessions.command → SQLite 트랜잭션 → command의 _reload → 설정 저장 완료 통지`다. 공유 컨트롤러는 입력 순서와 모드 기본값의 메모리 반영을 소유하고, 세션 코디네이터는 세션 쓰기 순서와 스냅샷·알람 동기화를 소유한다. 커밋된 기본값은 커밋 반환 직후 공유 컨트롤러에 반영하고, 정상 완료 통지는 세션 재조회 뒤에 보낸다. `command` 본문은 DB 작업을 직접 호출한다. 본문과 재조회 리스너에서는 `saveModeConfig`, `pendingCommands`, 다시 큐에 넣는 `command`·`fromView` 호출을 대기하지 않는다. [_changed](../lib/shared/session/active_session_coordinator.dart)의 도착 전이처럼 후속 명령이 필요하면 현재 명령 뒤에 넣고 현재 명령의 반환을 막지 않는다. 오디오 명령 완료도 설정·세션 큐의 반환 조건에 포함하지 않는다.
- 두 큐 모두 호출자에게 해당 작업의 실패를 반환하고 큐 꼬리의 오류는 흡수한다. 트랜잭션 실패 뒤에는 기존 저장 실패 안내와 마지막 커밋 값으로 UI를 복구한다. 후속 토글·시작·복귀·도착 명령은 계속 진행한다. DB 커밋 이후의 재조회 오류는 커밋 여부와 구분한다. 커밋된 기본값을 되돌리거나 같은 입력을 재실행하지 않고 [ActiveSessionCoordinator.command](../lib/shared/session/active_session_coordinator.dart)의 실패 복구 재조회 경로를 사용한다. 오디오 실패는 기존 오디오 오류 처리 경로를 따른다.
- [session_navigation.dart의 startUnifiedTimer, reviewUnifiedSession 및 _openTimer](../lib/shared/session/session_navigation.dart)에서 이미 접수된 설정 저장의 오류를 흡수하는 큐 꼬리를 **세션 명령 밖에서** 기다린다. 새 시작은 예약 직전에 기존 `modeConfig`에서 세 오디오 기본값을 읽고 사용자가 선택한 코스·시간 등은 유지한다. 교체 확인에 사용한 키·revision 검사도 유지한다. 복귀는 대기 뒤 같은 키와 현재 화면 여부를 다시 확인하고 `dailySnapshot` 또는 `mealSnapshot`의 유효값으로 화면을 연다.
- [CoordinatedDailyStore와 CoordinatedMealStore](../lib/shared/session/coordinated_services.dart)의 세션 쓰기 경로를 재사용한다. 현재 [SqliteActiveActivityTimerSessionStore.save 및 savePendingResult](../lib/shared/storage/sqlite_daily_services.dart)와 [ActiveMealTimerSessionStore.save](../lib/features/mealtime/services/active_meal_timer_session_store.dart)는 화면 config에서 runtimeSettings를 다시 구성한다. 기존 행을 갱신할 때는 그 행의 세 오디오 키를 보존하고, 새 세션의 초기값은 기존 시작 경로에서 기록한다. [LocalStateDatabase.setRideMuted](../lib/shared/storage/local_state_database.dart)와 [ActiveSessionCoordinator.acknowledgeAlarm](../lib/shared/session/active_session_coordinator.dart)은 이미 키를 확인하고 최신 행에서 자기 필드만 갱신한다. `bgmYielded`는 양보를 감지한 타이머가 갱신하며 오래된 화면 스냅샷이 최신 값을 덮지 않도록 같은 기준을 적용한다.

### 만료와 종료음의 적용 경계

- 양쪽 타이머 컨트롤러의 `refreshFromClock`는 시작 시각과 누적 일시정지로 경과 시간을 계산하고 시간이 다 되면 메모리에서 도착 상태로 바꾼다. [ActiveSessionCoordinator._schedule과 _changed](../lib/shared/session/active_session_coordinator.dart)는 기존 만료 타이머를 유지하고, `_changed`가 도착 명령을 한 번 큐에 넣는다. 도착 명령은 그때 최신 행을 다시 읽어 같은 running 세션의 phase만 arrived로 바꾼다. 설정 커밋 뒤에도 기존 시계 갱신으로 남은 시간을 계산해 재예약한다. 설정 저장이 늦어져도 마지막 프레임의 남은 시간을 그대로 다시 기다리지 않게 한다. [일상 컨트롤러](../lib/controllers/activity_timer_controller.dart) · [식사 컨트롤러](../lib/features/mealtime/controllers/meal_timer_controller.dart)
- **현재 주행의 종료음 적용 기준은 도착 전이의 DB 커밋 순서다.** 실제 제한 시간이 지났어도 설정 명령이 세션 큐에서 먼저 실행되고 최신 행이 여전히 같은 running 세션이면, 설정이 먼저 커밋되어 그 도착부터 적용된다. 도착 명령이 먼저면 설정은 다음 타이머의 기본값에만 적용한다. 사용자 탭 시각, 늦은 화면 갱신, 플레이어 시작 시각으로 순서를 다시 판정하지 않는다. 가짜 시계와 큐 대기를 제어해 만료 후에 두 커밋 순서를 만들고, 각 순서에서 OFF→ON과 ON→OFF의 알람 시작 횟수를 확인한다. 도착 뒤 알람 시작을 지연한 경우와 백그라운드에서 도착한 경우에도 뒤늦은 설정값은 현재 도착에 반영되지 않아야 한다.
- [ActiveSessionCoordinator.unacknowledgedAlarmKey 및 _applyAlarm](../lib/shared/session/active_session_coordinator.dart)는 포그라운드에서 도착했고 미확인·미완료인 세션의 유효 `endAlarmEnabled == true && rideMuted != true`일 때만 종료음을 재생한다. [ActivityTimerConfig.endAlarmAudible](../lib/models/activity_timer_config.dart)와 [MealTimerConfig.endAlarmAudible](../lib/features/mealtime/models/meal_timer_config.dart)도 같은 조건을 쓰며, 양쪽 타이머의 `_syncTimerEndAlarm`은 공유 세션일 때 코디네이터에 맡긴다. 수락 기준은 양 모드에서 종료음만 ON이고 음소거가 아니면 버튼 활성과 도착 시 알람 1회 시작, 음소거를 유지한 채 종료음을 ON으로 바꾸면 버튼은 활성이고 아이콘은 음소거 상태이며 알람 시작 0회다. 도착 전에 사용자가 주행 음소거를 직접 해제한 경우에는 기존 종료음 조건으로 재생한다. 확인 후 정지와 확인 상태 보존을 검증한다. 기존 포그라운드 복귀·오디오 실패 재시도 정책을 유지하며, 설정 변경 자체로 추가 재생이 생기지 않아야 한다.

### 오디오 비동기 동기화

- 양쪽 화면에서 같은 키의 새 유효값을 기존 화면 config에 반영하고, 일상 `_syncTimerBgm`과 식사 `_syncTimerAudioWithState`를 사용한다. [TimerBgmLifecycleCoordinator.sync](../lib/shared/audio/timer_bgm_lifecycle_coordinator.dart)는 조건 스냅샷으로 중복 갱신을 걸러내고, `_verifyAndResumeAsync`는 지연된 외부 음악·통화 조회와 오디오 세션 활성화 뒤 세대를 재확인한다. `_transitionTo`는 콜백을 즉시 호출하므로 `_lastBgmCommand`만으로 start/stop 완료 순서를 보장하지 않는다.
- 실제 공유 화면의 BGM과 타이머 효과음은 [SessionAudioLease._run](../lib/shared/session/session_audio_lease.dart)에서 [ActiveSessionCoordinator.presentationAudio](../lib/shared/session/active_session_coordinator.dart)의 `_audioCommands`로 들어간다. 실행 직전 리스와 재생 시 포그라운드를 확인하고, 각 플레이어 명령을 끝까지 기다린 후 다음 명령을 실행한다. 종료음의 `_syncAlarm`도 같은 큐에서 실행 시점의 최신 스냅샷을 확인한다. [AudioplayersTimerAudioService](../lib/services/timer_audio_service.dart)의 BGM 요청 ID·`_bgmOperation`, `_alarmOperation`, `_enqueueEffect`도 그대로 사용한다. 설정 갱신이 플레이어를 직접 호출하면 이 순서 보장을 우회하게 된다.
- 응원 음성은 별도 화면 플레이어를 사용한다. 효과음·응원 OFF 시 양쪽 화면에서 지연된 음성 타이머를 취소하고, 기존 `_stopArrivalMotivationAudio`로 진행 중인 음성 시작을 기다린 뒤 정지한다. 다시 ON이 되어 새 음성 이벤트가 발생하면 이전 정지가 끝난 후 현재 화면·효과음 조건을 다시 확인하고 재생한다. 이때 이미 처리한 이벤트나 지나간 주행 효과음을 다시 예약하지 않는다. [일상 타이머 화면](../lib/screens/timer_screen.dart) · [식사 타이머 화면](../lib/features/mealtime/screens/timer_screen.dart)
- 실제 리스를 거치는 테스트에서 제어 가능한 플레이어로 시작을 지연한 채 OFF, 정지를 지연한 채 ON을 각각 커밋한다. 나중 명령의 완료 신호를 먼저 준비해도 플랫폼 호출이 앞선 Future를 추월하지 않고, 모두 끝났을 때 실제 재생 상태가 마지막 유효값과 일치하는지 확인한다. 이전 외부 오디오 조회가 나중 조회보다 늦게 반환되는 경우, 화면 리스 교체·백그라운드 중의 지연 시작, 로딩 중인 응원 음성 OFF와 그 뒤 새 이벤트, 중복 설정 통지도 검증한다. 통화·외부 음악 양보 중에는 마지막 설정이 ON이어도 BGM이 시작되지 않아야 한다.

## 검증과 수락 기준

- 저장소 테스트에서 일상/식사 각각 단일 키 병합, 예전 세션의 누락 키, 다른 모드, 같은 모드의 세션 교체, 쓰기 오류 롤백, 오래된 세션 저장, 앱 재실행 후 복원을 확인한다. 설정 변경과 도착을 양 순서로 실행해 알람 횟수와 확인 상태를 검증한다.
- 위젯 테스트에서 실제 설정 → 홈 → 기존 타이머 복귀 흐름으로 모두 OFF → BGM만 ON → 모두 OFF, 종료음만 ON, 효과음만 ON, 주행 음소거 후 변경과 해제를 검증한다. 각 단계에서 버튼 활성·아이콘과 실제 플레이어 호출을 함께 확인한다. 두 스위치 연속 조작, 동일 스위치 빠른 왕복, 설정 저장 직후 뒤로가기와 재진입도 포함한다.
- 기존 test/shared/global_session_widget_test.dart의 CD-07 주행 음소거·모드 기본값 분리, 양쪽 타이머 오디오 생명주기 및 종료음 테스트를 회귀 실행하고 flutter analyze를 실행한다. 기존 소리 정책 문서와 P8 수동 점검표의 적용 시점도 구현과 함께 갱신한다.
- 실기기에서 일상·식사 각각 실행 및 일시정지 상태로 설정을 왕복한다. iOS·Android에서 외부 음악 재생 중 BGM 켜기, 백그라운드 복귀, 설정 화면에서 자연 만료 시 종료음 1회 시작·확인 후 정지, 앱 재실행 후 같은 세션 복원을 점검한다.

### 저장과 재실행 사이의 복구 검증

- 저장소 테스트에서는 [LocalStateDatabase.onTransactionStage](../lib/shared/storage/local_state_database.dart)를 사용해 모드 쓰기 직후와 세션 쓰기 직후에 오류를 주입한다. 두 값의 롤백, 실패 입력 표시 복구, 이후 성공 입력과 시작·복귀·도착 명령의 진행을 검증한다. DB 커밋 뒤 재조회 실패도 따로 주입해 두 값이 저장되어 있고 이어지는 명령이 기존 복구 경로로 진행하는지 확인한다.
- [global_session_process_recovery_test.dart](../integration_test/global_session_process_recovery_test.dart)의 고유 테스트 DB와 WRITE/READ 두 프로세스 방식을 확장한다. 실제 설정 저장 경로를 실행하고, 트랜잭션 Future가 성공한 직후부터 코디네이터 재조회·통지 전까지, 그리고 재조회 뒤부터 지연시킨 오디오 명령 완료 전까지 각각 경계를 고정한다. 각 경계에서 호스트가 앱을 강제 종료하고 DB를 닫는 절차 없이 같은 DB를 새 프로세스에서 연다. 트랜잭션 내부 `onTransactionStage`는 롤백 검증에 사용하고 커밋 완료 신호는 트랜잭션 반환 이후에 잡는다.
- 복구 테스트 실행 시 기존 WRITE/READ 플래그에 `--dart-define=ACTIVE_TIMER_AUDIO_PROCESS_PROBE=true`를 추가한다. `TIMEY_AUDIO_PROCESS_READY` 출력 시 테스트 프로세스를 종료하고, 같은 `P5_PROCESS_PROBE_ID`와 `--no-uninstall`로 READ를 실행해 `TIMEY_AUDIO_PROCESS_VERIFIED`를 확인한다.
- 재실행 시 [SharedAppController._initialize](../lib/shared/profile/shared_app_controller.dart)가 모드 기본값을 로드하고 [ActiveSessionCoordinator.initialize와 _reload](../lib/shared/session/active_session_coordinator.dart)가 동일 세션 및 유효값을 복원하는 기존 경로를 검증한다. 일상·식사 각각 만료 전 running과 paused를 복원하고, 타이머 화면을 열기 전 BGM 시작 0회, 복귀 후 마지막 유효값 및 주행·생명주기 조건에 맞는 BGM 상태를 확인한다. 만료 뒤 재실행한 경우 저장한 종료음과 음소거 조합으로 알람 재생 여부를 확인한다. 확인을 커밋한 뒤 정지 명령 완료 전에 강제 종료한 경우 재실행 시 시작 0회여야 한다. 미확인 종료음은 기존 복구 정책에 따라 새 포그라운드 프로세스에서 재생할 수 있다.

### 세션과 완료 결과 보존

- 양 모드에서 고정 시각으로 running과 paused의 설정 변경 전후, 저장·재진입 및 재실행 전후를 비교한다. 세 오디오 키와 저장 revision을 제외한 행에서 `mode`, `sessionId`, 시작 config, `startedAt`, `pausedAt`, `totalPausedDurationMs`, `phase`, `pendingResult`, `alarmAcknowledged`, `rideMuted`, `bgmYielded`를 확인한다. 설정만 바꿀 때 실행 중 컨트롤러는 같은 인스턴스를 유지하고, 시계를 진행시키면 경과 시간과 다음 만료 시각이 원래 계산대로 이어져야 한다. 의도적으로 pause·resume·도착을 끼운 검증에서는 해당 동작이 소유한 필드만 바뀌는지 확인한다. [LocalStateDatabase.updateSession](../lib/shared/storage/local_state_database.dart)은 이미 키·revision, 시작 config·시각, 확정된 완료 intent를 검사한다.
- `shownMotivationMilestones`, `lastMotivationVideoShownAtMs`, `motivationScheduleStartedAtMs`가 보존되고 이미 소비된 응원 이벤트가 다시 발생하지 않는지 확인한다. 현재 이 필드들은 [일상 저장소의 _encode](../lib/shared/storage/sqlite_daily_services.dart)와 [식사 저장소의 encodeMealSession](../lib/features/mealtime/services/active_meal_timer_session_store.dart)이 기록한다. 응원 일정 설정을 다시 적용하는 화면 경로는 사용하지 않으며, 오디오가 꺼져 있던 동안 소비한 이벤트와 재활성화 이후 새 이벤트를 각각 검증한다.
- 동일한 시계·입력·보상 조건으로 소리 설정을 바꾸지 않은 완료와 비교한다. 일상 스티커 선택 전후와 식사 완료에서 결과의 세션 ID, 시작·종료 시각, 목표·실제 시간, 완료 상태, 선택 데이터, 보상 ID·수량, 히스토리를 확인한다. 결과 표시용 오디오 값은 기존 `audioSettings` 반영 여부를 따로 확인한다. 설정 저장만으로 pendingResult·보상·히스토리·outcome이 생기거나 수정되지 않아야 한다. 실제 완료 뒤 재시도·재실행에도 결과와 보상이 한 번만 기록되는지 확인한다. [ModeStateStore.commitCompletion](../lib/shared/storage/local_state_database.dart)의 기존 원자적 결과 저장과 세션 ID 중복 방지를 재사용한다.

## 구현 시 경계 사례

- 구버전 데이터의 최초 편집에서는 변경 직전의 유효한 세 값을 먼저 구한다. soundEnabled를 바꾸는 순간 이를 상속하던 BGM·종료음까지 바뀔 수 있으므로, 누락된 독립 키는 편집 전 값으로 명시화한 뒤 요청한 키를 적용한다. 모드 기본값과 세션 각각의 기존 유효값으로 계산한다. 예전 세션에서 세 항목이 모두 OFF일 때 효과음만 ON으로 바꾸고 재실행해 나머지 둘이 OFF인지 검사한다.
- 사용자 입력 시점에 설정 모드와 일치하는 단일 활성 세션 키를 캡처한다. 설정 저장 직후 새로 시작할 때는 선행 저장 완료 후 최신 모드 기본값을 읽는다. 반대로 이미 생성된 대체 세션에는 이전 키로 지시한 변경을 전파하지 않는다. 읽기·커밋 사이 교체를 지연시킨 테스트로 확인한다.
- 타이머 복귀 직전의 저장 대기까지 처리하고 유효값으로 화면을 구성한다. 화면이 이미 열렸으면 구독 중 같은 키의 모든 커밋을 관찰한다. 유효값이 달라질 때마다 설정 표시와 오디오를 갱신하며 중복 통지는 재생을 재시작하지 않는다. 타이머 컨트롤러와 경과 시간은 보존한다. 실패한 입력의 UI 복구는 마지막 커밋 값 위에 이후 대기 중인 입력을 순서대로 반영한다. 이전 화면 전체를 복원하면 다음 입력이 사라질 수 있다.

- 초기 세션 복구가 끝난 뒤 소리 설정 입력을 받는다. 대기 중인 설정 저장이 실패해도 다음 시작·복귀 명령은 마지막 커밋 값을 사용해 진행한다. 앱 초기화 직후 설정 진입과 저장 오류 직후 타이머 복귀를 검증한다.
- 음소거, 외부 음악 양보, 도착 알람 확인도 저장 직전의 최신 행에 각자 소유한 필드만 병합하거나 같은 큐에서 순서대로 처리한다. 설정 쓰기 도중 각 이벤트를 주입해 양쪽 값이 보존되는지 검사한다. BGM이 새로 재생 가능해진 순간에는 기존 외부 오디오 감지 경로를 거친다. 이전 yielded 값이 false여도 지금 재생 중인 외부 음악을 끊지 않아야 한다.
- 기존 SQLite 행과 두 컨트롤러의 메모리 상태를 사용한다. 새 DB 스키마·별도 캐시·추상화 계층·관련 없는 리팩토링은 범위에서 제외한다.
