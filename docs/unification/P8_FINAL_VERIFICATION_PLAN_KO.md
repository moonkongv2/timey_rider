# P8 최종 코드 검증 및 회귀 테스트 계획

P8은 P7 수정으로 생길 수 있는 회귀를 확인하고, 독립 감사에서 확보한 데이터·세션·결제 안전성이 유지되는지 검증한 뒤 통합 Release Candidate(RC) 생성 여부를 판단한다. 이 문서는 검증 계획이다. 작성 시점에는 Git 이력·코드·테스트 diff를 조사했다. 외부 오디오 변경 전까지의 실기기 기능 검증은 사용자가 완료했다. 후보 C의 검증은 변경 영향을 받는 분기와 기존 P8 게이트를 기준으로 진행한다.

## 1. 검증 기준과 기존 증거

| 구분 | 고정 기준 | P8에서 사용할 증거 |
| --- | --- | --- |
| A · 독립 감사 기준 소스 | `8f6f2db1bbcf68cfb16ea79a7ca51aa2ae7ce2b1` | CD-01~16, HR-01~04의 재현 조건과 불변성. 감사 보고서와 Phase 1~4 변경은 B에 커밋됐다. [원본 감사](INDEPENDENT_CODE_AUDIT_KO.md) · [독립 재검증](INDEPENDENT_AUDIT_VALIDATION_KO.md) |
| B · 감사 수정 완료 및 P7 기준 제품 코드 | `2e86679a3a61a224ed13fe17b8d9a55ba095a532` | Phase 1~4 보고서 및 P7-a 호스트 결과 기준 1,164 통과 / 0 실패 / opt-in 1 skip, 분석 이슈 0, opt-in 별도 2 통과. 실제 스토어·실기기 수락은 별도 확인한다. [Phase 1](AUDIT_FIX_PHASE1_REPORT_KO.md) · [Phase 2](AUDIT_FIX_PHASE2_REPORT_KO.md) · [Phase 3](AUDIT_FIX_PHASE3_REPORT_KO.md) · [Phase 4](AUDIT_FIX_PHASE4_REPORT_KO.md) · [P7-a 준비](P7A_PREPARATION_REPORT_KO.md) |
| C · 현재 검증 대상 | `e754d2af2479de1f6018ec3a66917ad5d2b053a2` | A→C 19개 커밋, B→C 18개 커밋. B의 앱 코드는 P7 후속 문서 커밋 `790f878`과 동일하다. 후보 SHA가 바뀌면 변경 범위와 검증 증거를 갱신한다. |

이전 후보(`8449512`)까지의 실기기 기능 검증은 사용자 확인으로 완료 처리한다. P7 수동표와 로컬 빠른 체크리스트의 기기별 56칸은 미기입 상태이므로 소급 입력이나 일괄 재실행을 요구하지 않는다. 사용자 확인은 범위 단위로 기록하고 개별 기기·시나리오 결과는 실제 기록이 있을 때 연결한다. 후보 C에서 추가로 확인할 실기기 범위는 양 모드의 주행 음소거·복원, 외부 음악과 종료음, 변경된 설정 화면이다(P8-01·03·04·09). 기존 통합판에서 RC로 덮어 설치하는 검증은 P8-05에서 수행한다. A07 성능 실측, P8 자동·native 테스트, RC·스토어 수락은 각 단계의 실행 결과로 판정한다. [P7 계획](P7_VERIFICATION_PLAN_KO.md) · [빠른 Q01~Q28](P7_QUICK_MANUAL_CHECKLIST_KO.md) · [원본 체크리스트](P7_MANUAL_CHECKLIST_KO.md) · [U/W/I 원래 수락 기준](05_TEST_RELEASE_PLAN_KO.md)

계획 작성 시 기존 로컬 변경은 iOS Runner scheme, macOS project/scheme/workspace 및 미추적 macOS Podfile.lock이다. C의 평가에서는 이들을 제외하고 깨끗한 격리 체크아웃을 사용한다. 승인된 출시 구성에 별도 변경이 포함되면 diff와 증거를 새 후보에 귀속한다. 출시 전 레거시 로컬 데이터 이관은 기존 범위 밖이며, 통합 SQLite in-place update와 기존 Timey 구매 복원은 필수다. [기존 결정](06_DECISIONS_AND_OPEN_ISSUES_KO.md)

## 2. 변경 범위와 집중 코드 검토

| 범위와 커밋 | 코드 영향과 우선 검토할 회귀 |
| --- | --- |
| A→B `2e86679` · Phase 1~4 | `sqlite_daily_services.dart`와 세션 coordinator에서 immutable 실행 설정/런타임 설정 분리, 완료 intent와 원자적 완료, latest key/generation 검사. 구매 controller와 shared purchase status의 권한 저장·ack 직렬화 및 복원 대기, 모드 탐색/lease/화면 오류 복구도 검토한다. 감사 ID별 수정·테스트 위치는 보고서를 재사용한다. |
| `bcdaa34` · `61c430d` · `c17a491` · `a49a524` | `active_session_coordinator.dart`, `session_navigation.dart`, `mode_session_card.dart`, `session_alarm_notice.dart`, `session_recovery_notice.dart`, selector/양 홈·타이머와 route observer. 공통 배너 제거 후 소유 모드의 타이머 이어가기·Daily 스티커 선택·확정 결과 저장 재시도와 화면 밖 음소거가 모두 도달 가능한지 확인한다. 완료된 결과는 모드별 기록에서 확인한다. route 교체와 조회/쓰기 실패의 순서, stale callback, 중복 탭, 다른 세션에 대한 오명령을 우선 검토한다. [배너 변경](../GLOBAL_SESSION_BANNER_REMOVAL_PLAN_KO.md) |
| `c646d29` · `8b186ab` · `4c328b6` · `45d6c4b` | 양 홈의 취소 동작·문구, Meal 제목·홈 화살표와 공유 홈 버튼, Daily 타이머·`road_view.dart`·`road_painter.dart`의 도착 후 세로 코스. 좁은 화면, 취소 확인과 닫기, 완료 연출 마지막 프레임·회전·복구 시 차량/코스 위치를 대조한다. [활성 카드](../ACTIVE_TIMER_CANCEL_BUTTON_FIX_PLAN_KO.md) · [Daily 도착 코스](../DAILY_TIMER_ARRIVAL_COURSE_FIX_PLAN_KO.md) |
| `46c88af` · `8274551` · `8449512` | 양 보상 목표의 편집 위치 이동, Meal 홈·설정의 줄바꿈/기본 시작 라벨, 공유 `AppBouncyButton`의 호출부. 키보드·스크롤·dispose 경합, 라벨 변경으로 다른 코스가 실행되거나 공유 버튼 동작이 바뀌는지 확인한다. [약속 편집](../REWARD_GOAL_EDIT_SCROLL_FIX_PLAN_KO.md) · [Meal 레이아웃](../MEALTIME_TEXT_LAYOUT_FIX_PLAN_KO.md) |
| `6df5e76` | 양 결과 화면과 콜백·현지화 변경. 직접 재출발 제거, 고정 홈 버튼과 acknowledgement 후 복귀에서 저장 실패·재탭·Back·화면 수명·다음 시작 시 최신 프로필 적용 검증. |
| `25ef172` | 양 타이머와 오디오 서비스, `timer_bgm_lifecycle_coordinator.dart`, `audio_interruption_monitor.dart`, iOS `AppDelegate.swift`, Android `MainActivity.kt`. route/lifecycle과 사용자 토글, 오디오 채널 응답/세대·소유권 및 알람 우선순위가 경합한다. iOS interruption 이벤트와 활성화 토큰, Android 조회의 OS/OEM 한계를 실측한다. [BGM 정책](../TIMER_BGM_LIFECYCLE_POLICY_PLAN_KO.md) |
| `e754d2a` | 양 모드의 효과음·응원, BGM, 종료음 설정을 분리했다. 앱 시작부터 타이머·결과·스티커까지 외부 음원과 혼합하는 경로, 주행 중 음소거와 BGM 양보 상태 복원, 기존 SQLite v1 데이터의 새 설정값 상속을 검토한다. [외부 오디오 정책과 실기기 수락 기준](../EXTERNAL_AUDIO_COEXISTENCE_PLAN_KO.md) |

B→C에서 SQLite 저장소의 설정 읽기·쓰기와 세션·결과 복원이 변경됐다. 직접 IAP 컨트롤러·상품 설정·의존성 파일 변경이 없다. 세션 명령·홈/결과 표시·공유 root 변경은 저장·구매 흐름에 간접 영향을 준다. A→B에서 바뀐 저장과 결제 경계까지 확인한다. 문서/설정 전용 커밋은 앱 동작 근거와 구분한다.

P8 실행 담당자는 먼저 A→B와 B→C의 커밋별 변경을 검토하고, 독립 리뷰어에게 A→최종 후보 및 B→최종 후보 diff와 기존 감사 ID·아래 검증 표를 제공한다. 독립 리뷰는 상태 전이, 트랜잭션/재시도, 오디오 lease, 구매 guard, 테스트 보존을 우선한다. 지적은 증거·영향·후속 담당과 함께 판정한다. 후보 수정이 필요하면 별도 수정 작업에서 최소 범위로 처리하고 수정 diff를 독립 검토하고 §6의 변경 유형에 따라 자동화·실기기 및 해당 단계의 필수 수락을 다시 수행한다. 이 계획서의 리뷰와 실행 단계의 코드 diff 리뷰는 별도다.

## 3. 필수 회귀 시나리오

| ID · 범위 | 자동화 연결 | 실기기 절차와 판정 |
| --- | --- | --- |
| P8-01 양 타이머 · CD-01/07/11/12/14 | `activity_timer_controller_test.dart`, `features/mealtime/meal_timer_controller_test.dart`, `timer_completion_lifecycle_test.dart`, `timer_layout_lifecycle_test.dart`, `road_course_geometry_test.dart`, `road_painter_test.dart`, `shared/global_session_widget_test.dart` | 양 모드 기본·프리셋·사용자 시간으로 시작 → 일시정지/재개 → 홈/Back/복귀 → 자연 만료와 별도 조기 완료. 동일 키·남은 시간·스냅샷, Daily 도착 후 세로 코스/최종 위치와 가로 회전, Meal 긴 제목·홈 화살표 확인. 설정에서 효과음·응원, BGM, 종료음을 각각 선택한다. 타이머에서 전체 음소거 → 홈 복귀·프로세스 재실행 → 같은 주행 복원 시 음소거가 유지되고, 해제하면 원래 조합이 복구돼야 한다. 다음 주행은 해당 모드의 설정값으로 시작한다. 세 항목이 모두 꺼져 있으면 주행 소리 버튼도 비활성이다. 실패/충돌 시작은 recent를 덮지 않고 이중 완료로 지급이 늘지 않는다. 결과의 고정 홈 버튼은 큰 글자/가로에서도 보이며 ack 실패 뒤 재시도가 가능하다. 홈에서 새 시작은 최신 이름·유효 차량·권한을 사용한다. |
| P8-02 전역 세션·복구 · CD-03/04/05/06/13 | `shared/global_session_test.dart`, `shared/global_session_widget_test.dart`, `integration_test/global_session_test.dart` | 실행·일시정지·도착·미선택 Daily·확정 pending/저장 실패에서 홈→다른 모드→소유 모드로 복귀한다. 소유 모드 카드의 이어가기·스티커 선택·저장 재시도를 상태별 확인한다. 이미 저장된 결과는 각 모드 기록에서 확인하며 여러 건이 있어도 홈/선택 화면에 재선택 안내가 뜨거나 재지급되지 않는다. 다른 모드에서 새 시작 충돌의 머무르기·기존 복귀·취소 후 새 시작과 빠른 재탭을 확인한다. 취소 닫기는 유지, 확정은 대상 키만 취소. stale 동작은 교체 세션에 영향이 없고 동시에 활성 슬롯은 하나다. 초기화/시작 실패 후 재시도·탈출이 가능하며 확정 intent는 선택 화면으로 되돌아가지 않는다. |
| P8-03 BGM 수명주기·외부 음악 · 양 모드 | `timer_session_audio_test.dart`, `features/mealtime/timer_audio_lifecycle_test.dart`, `shared/audio_interruption_monitor_test.dart`, `shared/presentation_lease_test.dart` | iOS 알림/제어센터·앱 스위처와 Android 알림창/빠른 설정, 화면 잠금·백그라운드·빠른 왕복에서 실제 Lifecycle과 음향을 함께 기록한다. `inactive`는 재생 여부를 유지, `hidden/paused/detached`는 일시정지, `resumed`는 running·BGM 켬·주행 음소거 해제·유효 route/lease·인터럽트 해소·외부 음악 양보 이력 없음 조건에서 기존 위치에서 재개. 사용자 pause/OFF, 프리뷰·종료 주행·완료, 홈·모드 전환, 0초 경계에서는 잘못 재개하지 않는다. 전화 수신/거절/종료/통화 중 복귀, iOS Siri/시스템 알람, Android VoIP·멀티윈도우, 타 앱 미디어 유지/종료와 헤드폰·Bluetooth 경로 전환을 확인한다. 외부 음악을 켠 채 콜드 스타트 → 타이머 시작 → 응원 → 결과·스티커까지 외부 재생 위치와 볼륨이 유지되고, 켜 둔 효과음만 섞이는지 확인한다. 주행 중 외부 음악을 감지하면 앱 BGM만 멈추고 타이머는 계속 진행한다. 외부 음악 종료 후 단순 복귀·같은 주행 복원에서는 BGM 양보를 유지한다. 명시적 재개·음소거 해제·다음 주행에서는 다시 조회해 외부 음악이 계속되면 BGM을 보류한다. Android에서는 앱 소리만 켠 대조군과 비교해 주행 도중 감지 가능 여부를 기기별로 기록한다. 감지가 불확실한 분기는 미확인으로 남기고, 채널 누락·오류 시 대체 동작도 자동화한다. 지연된 조회·활성화·재생 완료가 교체된 lease를 되살리지 않고 중복 음원·무음 고착 없이 복구된다. Android 영구 focus 손실/전역 미디어 지표와 iOS 일시 활성화 실패는 정책 문서대로 사용자 조작 복구까지 측정한다. |
| P8-04 종료 알람 · CD-05/06 | 양쪽 `timer_end_alarm_service_test.dart`·`timer_end_alarm_test.dart`, `shared/global_session_widget_test.dart` | 양 타이머의 화면 내 도착 및 타이머 밖 selector/양 홈/설정·결과에서 만료 후 음소거. BGM이 멈추고 알람과 도착 UI가 정책대로 동작하며, 화면 내 액션과 전역 알람이 겹치지 않는다. BGM 끔·종료음 켬과 그 반대 조합, 주행 전체 음소거를 각각 확인한다. 종료음만 켜면 외부 음악 위에 종료음이 반복되고 확인 즉시 종료음만 멈춘다. iPhone 무음 스위치 양쪽 상태도 확인한다. 알람 확인은 해당 세션의 ack를 저장하고 전환·재실행 뒤 다시 울리지 않는다. 백그라운드/잠금 중 만료는 실제 OS 결과와 전경 복귀 동작을 구분한다. 시계 역행 후에도 도착/완료/ack가 되돌아가지 않으며 알람 시작·정지 실패와 DB 오류가 서로의 복구 경로를 가리지 않는다. |
| P8-05 SQLite·공유 프로필 · CD-01/07/09/10/16 | `shared/global_session_test.dart`, `unified_database_test.dart`, `features/mealtime/sqlite_mealtime_test.dart`, `shared/audit_phase4_widget_test.dart`, `shared/shared_modes_widget_test.dart`, `integration_test/{unified_database,mealtime_database,global_session_process_recovery}_test.dart` | **RC 전**에는 격리 SQLite fixture로 재실행·프로세스 종료 후 세션 복구를 확인한다. 기존 통합 SQLite v1 fixture에서 새 키가 없는 `bgmEnabled`·`endAlarmEnabled`는 기존 `soundEnabled` 값을 상속한다. 양 모드의 기존 기본값, 실행 중 세션의 런타임 값, 미처리 결과와 완료 기록을 복원하고 새 설정을 독립적으로 변경·재저장한 뒤 다시 읽는다. 오류 주입은 격리 DB에서 초기화/쓰기/읽기/완료 transaction 단계별로 수행해 부분 commit·자동 초기화가 없고 재시도 후 한 번만 반영되는지 검사한다. 온보딩·이름·아바타 쓰기 실패 시 기존 값 유지, Meal 목표/컬렉션 읽기 오류 시 오류와 재시도 제공. **RC 생성 후**에는 이전 통합판에서 양 모드 설정·프로필/아바타·프리셋·기록·스티커·목표·권한과 active/pending/outcome 데이터를 준비한다. 동일 ID·서명의 RC를 덮어 설치하고 키·phase·설정·스냅샷·행 수/잔액을 업데이트 전과 비교한다(P7 Q27). 오디오 키 추가 전 바이너리에서 저장한 켬·끔도 각각 준비해 실제 덮어 설치 후 상속값과 주행·결과 복원을 확인한다. |
| P8-06 스티커·약속 | `reward_goal_edit_scroll_test.dart`, `reward_sticker_ui_test.dart`, `reward_history_screen_test.dart`, `activity_history_linked_delete_test.dart`, `shared/global_session_widget_test.dart`, `features/mealtime/timer_screen_completion_test.dart` | 양 모드 완료 후 지급/건너뛰기 및 미완료 결과 확인. Daily 선택 전 종료 및 확정 직후 재탭/종료/복구에서 의도 보존·중복 지급 0. 각 모드의 이력·스티커·목표 잔액이 다른 모드에 새지 않는다. 약속 편집 → 입력으로 스크롤 → 키보드 표시 → 저장/취소, 긴 목록·큰 글자에서 반복하고 연결 이력 삭제 후 보상 정합성을 확인한다. |
| P8-07 IAP · CD-08/16, HR-01/03 | `shared/purchase_integrity_test.dart`, `iap_purchase_client_test.dart`, `vehicle_pack_purchase_controller_test.dart`, `app_purchase_recovery_test.dart`, `vehicle_pack_purchase_sheet_test.dart`, `avatar_setup_purchase_test.dart`, `integration_test/shared_profile_purchase_test.dart` | **RC 전**에는 구매 대역으로 권한 저장·ack 순서, 지연 이벤트와 재구매 차단을 검증한다. **RC 생성 후**에는 P7 S01~S10의 플랫폼별 절차를 따른다. iOS 실제 Timey sandbox `com.timeyrider.vehicle_pack`, Android Play license tester `vehicle_pack`. 독립 미보유 계정의 양 모드 구매와 기존 보유 계정의 빈 로컬 캐시 복원, 취소/pending 후 승인·거절·늦은 이벤트, 구매 중 종료·재전달, 오프라인 재실행과 재연결. 보호자 확인·양 모드 권한/피드백·단일 구매 구독, 불확실 거래 중 재구매 차단, durable 권한 저장 후 ack/finish, 프로세스 간 store 상태를 확인한다. 실제 호출·이벤트·저장/ack 시각과 종결 증거를 거래 단위로 연결하고 식별자는 마스킹한다. 모의 채널/StoreKit 로컬 결과는 별도 기록한다. |
| P8-08 모드 전환·표시 수명 · CD-09/13/15/16, HR-02/03 | `unification_navigation_test.dart`, `shared/mode_switch_frames_test.dart`, `shared/shared_modes_widget_test.dart`, `shared/presentation_lease_test.dart`, `result_screen_media_test.dart` | cold S0 → 양 방향 직접 1탭 S1, 같은 모드 no-op, 로딩 중 연타, 구매/복원 중 가드, 이전 화면 뒤늦은 명령. selector 깜빡임·중복 내비게이터·이전 홈 잔류 없이 전환되며 세션·프로필·권한이 유지된다. 결과 intro/환호는 화면 가림·백그라운드·dispose 후 수명 정책을 지키고 방향/wakelock 소유자가 교체된다. 실제 Android Back과 iOS 타이머 홈/뒤로를 별도로 실행한다. |
| P8-09 현지화·접근성 | `locale_smoke_test.dart`, `shared/mode_localization_test.dart`, `shared/p6d_accessibility_test.dart`, `features/mealtime/mealtime_text_layout_test.dart`, `result_screen_help_layout_test.dart`, `integration_test/p6d_layout_test.dart` | ko/en/es/ja/pt-BR, 좁은 320 논리폭·일반 390·태블릿/분할 화면과 양 방향·최대 OS 글자, P6 M01~M05. 양 모드의 효과음·응원/BGM/종료음 설정 라벨, 시작/타이머 제목·취소/닫기/확정·알람·고정 홈·구매/복구 문구가 의미대로 동작하고 잘림/격리되지 않는다. 변경된 버튼의 터치 영역·대비·읽기 순서, TalkBack/VoiceOver·키보드 Tab/Enter·Reduce Motion을 실제 기기에서 확인한다. 작은 화면의 본문 스크롤 후에도 필수 컨트롤에 도달할 수 있다. |

P7 U01~U05/T01~T10/R01~R04/L01~L11/A01~A07과 P6 M01~M05의 각 분기를 P8 표·P7 실행 증거에 연결한다. 기존 행의 공통 배너/직접 재출발 기대값은 §2의 새 화면 계약으로 판정한다. 앱 내 기본 미디어 OFF·별도 ON에서 P7 L11을 수행하고 결과를 각각 기록한다.

후보 변경으로 실기기 재검증이 필요한 경우 iPhone과 Android 폰에서 영향을 받는 핵심 분기를 먼저 수행하고, iPad에서 회전·Split View·큰 글자·키보드/VoiceOver를 확인하는 순서다. P8-09는 5개 언어 자동 매트릭스와 실제 기기 P6/P7 조합으로 수락한다. 추가 검증 대상 분기에 Pass/Fail/Not Tested를 기록한다. 안전성 핵심 분기는 기기 미보유나 도구 제한만으로 통과 처리하지 않는다.

### 후보 C에서 실제로 실행할 분기

아래 표의 P7 인정은 §1에서 사용자가 완료한 기능 범위에 적용한다. 각 행의 자동화는 §4 전체 실행에 포함한다. 같은 기기·바이너리·조건에서 한 번의 조작이 여러 행을 충족하면 시나리오 ID를 함께 기록한다. 조건부 열의 트리거가 발생하면 해당 분기는 필수다. 이미 요구한 A07, P6 M01~M05의 미확인 필수 분기 및 RC 수락은 이 표와 함께 적용한다.

| ID | P7 결과 인정 | 자동화 필수 | RC 전 실기기 필수 | 조건부 실기기와 트리거 | RC 생성 후 필수 |
| --- | --- | --- | --- | --- | --- |
| P8-01 | 시작·일시정지·복귀·완료·도착 화면 | 양 타이머·CD-07·결과 복귀 | 양 모드 설정 조합, 주행 음소거 복원·다음 시작 | 타이머/결과 UI 변경 또는 자동화 이상 시 해당 방향·화면 | B02 복구 후 새 시작, B03 시간 경계 |
| P8-02 | 충돌·취소·이어가기·미처리 결과 | 세션·native 프로세스 복구 | 음소거 세션의 종료·복원은 01과 공유 | 저장/탐색 변경이나 fixture 불일치 시 해당 phase 재현 | B02 active/pending 복구 |
| P8-03 | 기존 타이머 조작 | BGM 수명주기·중단·lease | iPhone/Android에서 양 모드 외부 음악·통화·복귀·명시적 재개 및 결과/스티커 음향 | OS·출력 경로에 따라 위 행의 Siri/VoIP·헤드폰 등 해당 조합 측정 | 실제 후보 BGM·결과 smoke |
| P8-04 | 기존 도착 UI·확인 동작 | 양 모드 알람·ack·오류 | 종료음 독립 설정, 외부 음악 중 확인, 화면 안팎 만료·잠금 복귀, iPhone 무음 스위치 | 특정 OS에서 반복·무음 재현 시 해당 경로 | 후보 만료·알람 확인 smoke |
| P8-05 | 기존 프로필·기록 조작 | v1 fixture·트랜잭션·프로세스 복구 | 주행 복원은 01과 공유 | fixture 실패·불일치 시 영향받은 상태 재현 | B02 실제 덮어 설치·v1 상속·기록 보존 |
| P8-06 | 지급·건너뛰기·약속 편집 | 완료 멱등성·이력/보상 격리 | 스티커 음향은 03과 공유 | 보상·편집 변경 또는 실패 시 해당 흐름 | B02 복구 후 지급·격리 |
| P8-07 | 보호자 확인·구매 화면 조작 | 구매 대역·저장/ack 순서·재구매 차단 | 실제 거래는 RC 단계에서 수행 | 구매 UI·가드가 바뀌면 해당 진입 재현 | B02 및 P7 S01~S10의 공식 환경별 분기 |
| P8-08 | 기존 양방향 전환·Back | 탐색·프레임·표시 소유권 | 결과 영상·모드 전환 시 음향은 03과 공유. 전환 100회는 A07 | 탐색·표시 소유권 변경 시 해당 기기 Back/회전 | B01 일반 부팅·양방향 전환 |
| P8-09 | 기존 문구·필수 조작 중 완료 범위 | 5언어·레이아웃·접근성 fixture | 변경된 소리 설정의 의미·읽기·조작, 큰 글자·iPad 분할/키보드 등 해당 P6 조합 | 추가 문구·배치 변경 또는 overflow 시 해당 언어·폭 | 핵심 접근성 smoke와 남은 필수 M01~M05 |

### A07 성능 판정

실제 폰 또는 태블릿 한 대에서 profile preview로 측정한다. 이전 측정과 비교할 때는 같은 기기·주사율·글자 크기·미디어 설정과 데이터 상태를 사용한다. 실행 담당자가 Flutter DevTools 타임라인·메모리와 격리 DB의 저장 측정을 수집하고 소유자가 실제 기기의 조작·응답을 확인한다. 비교 가능한 이전 값이 없으면 아래 관측 결과로 이번 실행을 판정하고 측정값을 첫 기준선으로 남긴다. [원래 성능 기준 §5](05_TEST_RELEASE_PLAN_KO.md) · [P7 A07](P7_MANUAL_CHECKLIST_KO.md)

| 측정 | 판정 방법 |
| --- | --- |
| cold S0 | 프로세스가 없는 상태에서 시작해 선택 화면이 첫 탭을 받아 목적 홈을 열 때까지 시간을 기록한다. S0 도달·첫 입력 처리 성공이 합격 조건이다. 시작 멈춤이나 입력 무응답은 동일 조건에서 해당 시작만 다시 확인한다. |
| 60분 타이머 | 의도한 일시정지·백그라운드를 구분해 UI/raster frame time의 p95·최댓값과 타임라인을 남긴다. 프레임 예산은 기기 주사율에서 산출한다. **P8의 정지 조사 기준**은 전경 애니메이션이 계속돼야 하는데 화면 갱신이 1초 이상 끊기는 구간이다. 해당 동작의 재현 또는 trace로 앱 원인이 확인되면 실패다. 더 짧은 지연도 반복되어 실제 조작·타이머 진행을 막으면 실패다. 자연 만료·완료 처리까지 확인한다. |
| 모드 전환 100회 | 같은 홈과 유휴 상태에서 전환 전·50회·100회의 메모리와 살아 있는 객체를 비교한다. 구매 구독 1개, 실행 중 세션 controller 1개, 화면 밖 재생 decoder 0개이며 폐기된 화면의 ticker·구독이 남지 않아야 한다. 메모리 상승은 동일 상태에서 GC 후 보유 객체를 비교한다. 폐기 대상이 누적되면 실패다. |
| 격리 이력 1천/1만 건 | 각 크기에서 동일 저장 동작의 encode·쓰기 시간을 기록하고 재조회해 기대 행 수와 보상 잔액을 대조한다. 저장 완료, 값 일치, 저장 중 반복 UI 정지 없음, 타이머 tick마다 SQL 쓰기 없음이 합격 조건이다. |

네 측정이 모두 완료되고 조건을 충족해야 Pass다. 비교값이 있으면 차이의 원인과 사용자 영향을 함께 기록한다. 관측 가능한 trace·카운터 또는 같은 동작의 진단 자료로 필수 조건을 확인할 수 없거나 정지 원인이 미확정이면 미확인으로 게이트를 보류한다. 첫 측정에 기기 공통 지연 상한이나 향상률을 새로 부여하지 않는다.

## 4. 자동화 실행과 테스트 보존 검토

후보 C와 동일한 앱·테스트 소스로 사전 실행한 오디오·알람·세션 관련 7개 테스트 파일은 236건 통과했고, 현지화 소스 감사도 125개 번들·3,845개 항목에서 통과했다. 전체 회귀 결과는 아래 절차로 별도 기록한다.

깨끗한 검증 체크아웃에서 소스 SHA, `flutter --version`, `flutter doctor -v`, Xcode/JDK/SDK, `pubspec.lock` 지문과 대상 기기 정보를 저장한다. Phase 4 환경은 Flutter 3.44.1/Dart 3.12.1이다. 비교 가능한 버전을 우선 사용하고 차이는 로그에 남긴다. 의존성은 기존 lock으로 해석하며 예상치 못한 lock 변경이나 기기 빌드 중 생성된 설정 diff를 후보에 포함하지 않는다. 각 명령의 종료 코드와 테스트 JSON 원본을 보관한다.

```sh
flutter pub get
flutter analyze --no-pub
flutter test --no-pub --reporter json
flutter test --no-pub --dart-define=ENABLE_UNIFICATION_PREVIEW=true test/unification_preview_bootstrap_test.dart test/app_feature_flags_test.dart
python3 tool/audit_unification_localizations.py
git diff --check
```

1. 빠른 결함 분류가 필요하면 표의 변경 집중 스위트와 P7 F01~F06부터 실행한다. 전체 분석 이슈 0, 전체 테스트 실패 0, 확인되지 않은 skip 0을 요구한다. 기존 개발 bootstrap skip은 opt-in 별도 실행에서 성공해야 한다. CD-02로 기존 bootstrap 계약이 변경되면 diff에 근거한 대응 테스트와 실제 release B01~B03 결과를 사용한다. 테스트 수만 비교하지 않고 JSON의 suite 경로·이름·파라미터·skip·실패 및 `done.success`를 대조한다. 실패는 동일 SHA에서 최소 재현 후 원인·범위·재실행 결과를 남긴다. 간헐 통과는 원인을 확인할 때까지 열린 결함으로 둔다.
2. iOS와 Android의 격리 기기에서 아래 native fixture를 실행한다. `DEVICE_ID`는 Android emulator/테스트 단말 또는 iOS simulator/테스트 단말의 ID로 바꾼다. 레이아웃 기본 매트릭스와 Android system Back을 따로 기록한다. `P6D_OS_ONLY=true`는 실제 OS 글자 크기를 읽으므로 이 명령 직전에 기기 설정에서 iOS 최대 접근성 Dynamic Type 또는 Android 최대 글자(기존 P6 기준 200%)로 변경한다. 실제 적용 수준과 화면 크기를 기록하고 같은 기기를 재사용할 때 원래 글자 설정으로 복원한다. 결과 캡처가 생성되면 증거에 연결한다. 스토어 대역·가짜 시계와 실제 스토어/OS 증거를 구분한다.

   ```sh
   flutter test --no-pub -d "$DEVICE_ID" integration_test/unified_database_test.dart integration_test/mealtime_database_test.dart integration_test/global_session_test.dart integration_test/shared_profile_purchase_test.dart
   flutter test --no-pub --no-uninstall -d "$DEVICE_ID" integration_test/p6d_layout_test.dart
   flutter test --no-pub --no-uninstall -d "$DEVICE_ID" --dart-define=P6D_OS_ONLY=true integration_test/p6d_layout_test.dart
   python3 tool/run_p6d_android_native.py --device "$ANDROID_AVD_ID" --log "$P8_ANDROID_BACK_LOG"
   ```

   프로세스 경계 probe는 `integration_test/global_session_process_recovery_test.dart`를 `--no-uninstall`과 같은 신규 `P5_PROCESS_PROBE_ID`로 두 번 실행한다. `P5_PROCESS_PROBE_PHASE=write` 로그의 준비 마커 후 호스트에서 iOS terminate/Android force-stop을 한 다음 `read`로 실행한다. 의도적으로 중단한 write와 read 성공을 별도로 기록한다. 이 probe는 통합 업데이트나 실제 시간 경과 검증을 대체하지 않는다. P6-b 디자인 캡처 fixture `integration_test/p6b_visual_capture_test.dart`는 변경 레이아웃 비교가 필요할 때만 실행하고 회귀 게이트는 P6-d·P8-09로 판정한다. [P5 검증 절차](P5_IMPLEMENTATION_REPORT_KO.md) · [P6-d 매트릭스](P6D_IMPLEMENTATION_REPORT_KO.md)
3. A/B/C에서 `git diff --find-renames --name-status A..C -- test integration_test`와 B..C를 비교하고, 변경된 테스트의 삭제/약화 여부를 `git diff --word-diff` 및 실패 주입 fixture까지 확인한다(A/B/C는 §1의 SHA로 치환). B의 P7-a JSON과 C 결과를 의미 단위로 대응시킨다. 변경 후 동일 불변성이 검증되지 않는 경우 아래 후보 공백을 포함해 결함으로 등록한다. 이번 문서 작업에서는 테스트 코드를 수정하지 않는다.

| 실제 Git 대조 결과 | P8에서 확인할 보존 조건 |
| --- | --- |
| A→C 테스트/fixture 신규 6, 수정 37. B→C 신규 5, 수정 27. 두 범위에서 삭제·이름 변경 파일 0. `skip:` 검색 결과는 기존 개발 opt-in bootstrap 한 곳이다. | 파일 수는 내용 보존과 별개다. CD-01~16·HR ID별 수락 조건을 위 표와 F01~F06, B01~03으로 대응시키고 이름·assertion·fixture·파라미터·예외 처리 변경을 검토한다. |
| A→B의 IAP 복원 테스트에서 “이벤트 침묵 → 구매 내역 없음” 기대가 교체됐다. | `purchase_integrity_test.dart`의 timeout/늦은 이벤트·명시 빈 완료, 양 모드 복원 문구 및 재구매 guard를 함께 확인한다. 실제 silent restore를 미보유로 확정하면 차단한다. |
| `a49a524`에서 구 배너의 결과 건수·높이·대비·세 액션 탭 검증이 제거됐다. `p6d_accessibility_test.dart`는 좁은 화면 알람 액션을, `p6d_layout_test.dart`는 카드/알람 및 도달 가능성을 검사한다. 해당 native 세션 매트릭스 fixture는 Daily 세션 중심이다. | 제거된 배너 자체의 계약은 종료됐다. 양 모드 새 카드/복구 안내의 실제 터치·키보드 동작, 화면 가림·스크롤·다른 모드에서 복구까지 대조한다. 특히 Meal 소유 세션과 태블릿/가로에서 이어가기(`activeTimerResumeButton`), 화면 밖 음소거(`sessionAlarmMute`), 확정 결과 저장 재시도(`SessionRecoveryNotice`), 완료 기록 접근을 확인한다. `sessionChooseSticker`는 Daily 미선택 상태에서 확인한다. P6 공유 컨트롤 기준인 최소 48×48 논리 픽셀 터치 영역, 일반 텍스트 대비 4.5:1, 키보드 focus 대비 3:1을 대체 컨트롤에서 대조한다. |
| `6df5e76`이 결과 재출발/본문 버튼 위치 assertion을 제거했다. CD-11 테스트는 양 모드 Home→새 시작으로 교체됐고 고정 홈·Meal ack 재시도가 추가됐다. | 새 시작의 최신 프로필과 기존 기록·스냅샷 보존, 결과 닫기/ack 실패·재탭·Back 및 Home hit-test를 확인한다. 일부 테스트의 버튼 위젯 타입 assertion 제거는 메타데이터 약화인지 실제 탐색/저장 assertion 누락인지 구분한다. |
| `8274551`·`8449512`에서 Meal 코스 표시 assertion이 새 레이아웃에 맞게 변경됐다. BGM 서비스 테스트 및 fake monitor가 추가·확장됐다. | 라벨/위젯 존재 외에 실제 기본/프리셋 시작의 시간·대상 확인, 오디오 소유권/재개 위치/알람 분리 및 iOS·Android 실제 채널 동작을 확인한다. |
| `e754d2a`에서 CD-07 테스트의 주행 소리 버튼 기대값을 변경하고 v1 복원 테스트를 추가했다. | 양 모드에서 주행 음소거는 같은 세션에 보존하고 모드 기본값과 시작 스냅샷은 유지한다. 설정 화면에서 바꾼 세 항목은 다음 주행에도 적용돼야 한다. 기존 v1 값의 상속과 명시적 재저장은 P8-05에서 확인한다. |

## 5. 결함 및 증거 판정

| 판정 | 기준과 처리 |
| --- | --- |
| 출시 차단 | 데이터 유실·부분 commit·중복 지급/차감·모드 간 보상 오염·과거 스냅샷 변경, 이중 세션이나 stale 취소/ack, 핵심 흐름의 크래시/정지/복구 불가. 필수 타이머·종료 알람·결과·구매 행동이 지원 화면/보조기술에서 접근 불가하거나 잘못 실행됨. 기존 P7 A07에서 반복 재현되는 성능 정지·수명 누수. 중복/백그라운드 BGM, 통화 중 잘못된 재개, 종료 알람 오작동 등 핵심 음향 정책 위반. 유료 권한 손실·중복 구매 허용·저장 전 ack·유효 거래/복원 회복 실패. CD-02, 필수 자동/실기기/스토어 실패 또는 증거 미확보도 해당 단계의 게이트를 보류한다. |
| 출시 후 개선 가능 | 데이터·거래·핵심 행동과 필수 접근성에 영향 없는 외관/카피 문제, 기존에 유예한 HR-04 아바타 고아 파일 정리, 실제 환경에서 확인됐고 정책에 부합하며 사용자 복구가 검증된 플랫폼 음향 제약. 재현 조건·영향 범위·우회·담당자와 제품 소유자 수락을 기록한다. 필수 증거 부족이나 새 안전성 회귀에 이 판정을 적용하지 않는다. |

P8에서 새로 수집하는 실행 증거에는 테스트 ID/감사 ID, 소스 SHA/바이너리 SHA, 기기·OS·언어·글자 크기·방향, 빌드 모드/define·스토어 환경, 실행 일시/담당, 사전 데이터와 단계별 기대/실제, Pass/Fail/Not Tested, 로그·캡처 경로, 결함 및 재검증 링크를 기록한다. 환경 제한은 해당 분기와 후속 담당자까지 남긴다.

| 담당 | 직접 수행하고 인계할 결과 |
| --- | --- |
| P8 실행 담당 | SHA·변경 경로·기존 증거를 대조하고 §4의 분석·테스트·native fixture·실패 주입을 자동 실행한다. A07 계측, 로그 비식별화, 결함 재현, 승인된 로컬 RC의 생성·해시·패키지 검사를 담당한다. 소유자에게는 기기별 필수/조건부 조작, 미확인 항목과 결함을 전달한다. |
| 독립 리뷰어 | A/B부터 최종 후보까지 코드 diff·테스트 보존·수정 반영을 독립 판정하고 결과를 해당 SHA에 연결한다. |
| 제품 소유자 | 실제 기기에서 §3의 지정 분기와 A07 조작, RC 덮어 설치·보조기술·실제 테스트 계정 거래를 수행해 기대/실제 결과를 확인한다. 실행 담당자가 수집한 측정값·결함을 검토하고 유예 수락, CD-02 전환 및 로컬 빌드, 필요한 내부 업로드, 최종 제출·게시를 각 단계에서 명시 승인한다. 스토어 자격·서명 작업은 권한 보유자가 수행한다. |

## 6. P8 완료와 RC 진입 게이트

1. **P8 완료 및 RC 생성 진입** — C 또는 후속 검증 SHA에 대해 §1의 실기기 기능 검증 완료를 반영하고, §2의 독립 diff 리뷰, §3의 변경 영향 실기기 회귀·A07 성능 실측·RC 전 호스트/native 필수 분기, §4 전체 정적 분석·자동 회귀 및 테스트 보존 판정이 끝나야 한다. 해당 단계의 차단 결함과 필수 미실행이 0이고 유예 사항은 제품 소유자가 근거와 함께 수락한다. 이 결과를 검토한 제품 소유자의 **CD-02 전환 및 로컬 일반 release 후보 검증 명시 승인**이 있어야 다음 작업에 진입한다. RC로만 가능한 B01~B03 및 실제 스토어·업데이트 증거는 아래 RC 수락으로 넘기고 각각의 환경·계정·담당·절차를 확정한다.
2. **CD-02 반영 및 RC 생성** — 현재 C의 `lib/config/app_feature_flags.dart`·`lib/main.dart`·`lib/app.dart`에는 비-release preview 제한이 있고 `lib/screens/home_screen.dart`의 Daily S1도 `!kReleaseMode` 조건에 묶여 있다. **C로는 통합 RC 생성 불가**다. 승인된 별도 변경으로 P7의 CD-02 명세를 충족하고 전환 diff를 독립 검토한다. `pubspec.yaml` 버전(현재 `1.0.0+2`)과 스토어 업로드 이력을 대조하고 후보 SHA를 고정하기 전에 빌드 번호를 결정한다. 로컬 검증용은 현재 번호를 유지하고 내부 테스트·심사 등 실제 업로드용 새 바이너리를 준비할 때만 미사용 번호를 양 플랫폼에 맞춰 확정한다. 확정 SHA에서 전체 자동화·영향 실기기 회귀를 갱신하고 개발 preview define 없이 출시 서명 AAB/IPA를 생성한다. 예정 명령은 `flutter build appbundle --release`와 `flutter build ipa --release`다. 앱/상품 ID, 서명과 스토어 환경을 확인하고 바이너리 해시를 기록한다. 이후 후보 변경 시 아래 변경 유형표를 적용한다. [CD-02 명세](P7_VERIFICATION_PLAN_KO.md) · [출시 절차](../release_process.md) · [IAP 설정](../iap-release-setup.md)
3. **RC 수락 및 별도 출시 승인** — 각 플랫폼의 배포 후보 바이너리에서 B01 일반 release cold S0·양방향 S1·Daily 헤더, B02 실제 보유 구매 복원·오프라인·다른 통합 바이너리에서 덮어 설치·active/pending 복구, B03 Meal 기본 시간 범위(1·4분 입력은 5분, 5·60분은 그대로, 61분은 60분)·motivation 기본 OFF·Timey 표시 이름/아이콘/ID를 검증한다. B03의 짧은 타이머 플래그는 같은 소스 SHA에서 양 플랫폼별로 별도 로컬 release 빌드에 `--dart-define=ALLOW_SHORT_TIMER=true`를 주어 검증한다. 이 빌드에서도 최소 5분이 적용되는지 확인하고, 빌드 조건·바이너리 해시·결과를 배포 후보와 구분해 기록한다. 공식 sandbox/Play 배포가 필요한 S01~S10 분기 및 결과·알람·BGM·접근성 핵심 smoke를 후보에서 마무리한다. 제출 전에 두 플랫폼의 소스 SHA·서명된 산출물 해시 및 결과를 연결하고 차단 결함·필수 미검증이 0인지 확인한다. 실제 스토어 테스트용 내부 배포는 로컬 빌드 승인과 별도의 업로드 권한을 받은 뒤 진행한다. 최종 제출·게시에는 별도 출시 승인과 권한이 필요하다.

### CD-02 전후 및 후보 변경 시 증거 재사용

전환 전 전체 회귀는 제품 소유자의 CD-02 승인 근거다. 전환 후에는 기본 진입점·공유 root·구매 구독 생성·Daily S1 조건이 함께 달라지므로 확정 SHA에서 §4 전체 자동화와 영향 실기기를 실행한다. B01~B03은 release 빌드에서만 판정한다. 전환 전후 diff에 영향이 없는 P7 조작과 A07 측정 분기는 기존 증거를 연결하고, 영향을 받는 A07 cold S0·소유권 등은 다시 측정한다. 독립 리뷰는 전환 diff를 포함한 최종 SHA를 대상으로 RC 수락 결과와 함께 출시 승인 전에 종결한다. [P7 실행 순서와 CD-02 변경 명세](P7_VERIFICATION_PLAN_KO.md)

| 이전 검증 후보 이후 변경 | 갱신할 검증 |
| --- | --- |
| 문서·증거만 변경 | 빌드 입력이 동일하고 기존 서명 바이너리를 그대로 배포하면 diff와 동일 해시를 연결해 기존 결과를 재사용한다. 재빌드했다면 새 산출물로 취급한다. |
| 빌드 번호만 변경 또는 같은 입력으로 재빌드 | 두 후보의 diff에서 빌드 번호 외 제품 소스·에셋·lock이 동일한지 확인하고 양 플랫폼의 toolchain·define·서명 구성과 실제 패키지 번호를 대조한다. 호스트·profile 결과는 재사용하고 새 AAB/IPA의 서명·번호·해시·§6 출시 품질과 실제 RC 수락을 갱신한다. |
| UI·문구·에셋 변경 | 제품 소스가 바뀌면 전체 자동 회귀, 해당 화면·언어·보조기술 또는 미디어 경로, 변경 에셋의 번들·권리·크기를 확인한다. |
| CD-02·SQLite·세션·오디오·IAP 등 핵심 로직 변경 | §4 전체 자동화, 변경된 불변성과 연결된 native·실기기·A07 분기, 최종 diff 독립 리뷰를 갱신한다. 데이터·거래 영향은 P8-05·07 및 B02로 추적한다. |
| 네이티브 설정·의존성·빌드 도구·서명 구성 변경 | 최종 diff, 전체 자동화, 영향 플랫폼의 native fixture·실기기·권한·서명·크기를 다시 확인한다. 인증·업데이트·오디오 등 영향을 받는 RC 경로를 연결한다. 기존 승인 범위를 넘는 식별자·서명 변경은 별도 승인 대상이다. |

복합 변경은 해당 행의 합집합을 적용한다. 모든 새 배포 바이너리는 §6의 3단계에 있는 B01~B03, 실제 스토어·업데이트, 핵심 smoke 및 아래 패키지 검사를 통과해야 한다. 소스 검증 범위를 줄인 경우 이전/새 SHA·해시와 재사용 근거를 기록한다. 범위를 한정할 수 없으면 전체 필수 회귀를 수행한다.

### 실제 RC의 출시 품질

실행 담당자가 서명된 AAB/IPA별로 검사한다. 실제 UI·스토어 관찰은 소유자가 이미 수행하는 B01~B03·S01~S10에 연결한다.

| 항목 | 확인할 증거와 판정 |
| --- | --- |
| 에셋·라이선스 | §4의 번들 테스트 결과를 재사용하고 실제 패키지의 Flutter 에셋 목록을 배포 목록과 비교한다. 최적화된 런타임 파일은 포함하고 원본·개발 fixture·라이선스 증빙용 PDF 등은 제외한다. 배포 에셋의 출처·사용 근거와 필요한 고지 포함 여부를 확인하고, 이전에 확인된 동일 파일은 해시로 연결한다. 증빙 문서 제외와 필요한 고지 배포를 구분한다. 배포 권리가 미확인인 에셋은 수락을 보류한다. [번들 테스트](../../test/release_asset_bundle_test.dart) · [원본 보관 기준](../../asset_sources/README.md) · [오디오 증빙 기준](../../assets/audio/README.md) |
| 개발 기능 | 빌드 입력이 일반 release 진입점인지 확인하고 B01·B03에서 개발 메뉴·테스트용 root나 모의 구매 진입 노출, 짧은 타이머 flag와 기본 미디어 상태를 함께 확인한다. B03 보조 빌드는 별도로 식별한다. |
| 디버그 로그·개인정보 | 변경된 Dart/native 로그 호출과 오류 경로를 대조한다. 특히 앱 시작의 오디오 초기화와 구매 복원 예외의 문자열 출력을 확인한다. 기존 RC smoke와 구매 시나리오의 기기 로그에서 디버그 덤프나 이름·아바타 경로·영수증·거래 토큰이 평문으로 출력되는지 점검한다. 노출 시 원문 공유 없이 위치와 재현 조건만 기록하고 수락을 보류한다. [앱 초기화](../../lib/main.dart) · [구매 복구](../../lib/services/vehicle_pack_purchase_controller.dart) |
| 권한 | AAB의 병합된 release manifest와 서명된 iOS 앱의 Info.plist·entitlements를 확인한다. 결제·아바타 사진 선택 등 실제 기능과 배포 서명에 필요한 항목을 연결하고 debug/profile 전용 설정이나 설명할 수 없는 권한이 섞이면 보류한다. [Android 기준](../../android/app/src/main/AndroidManifest.xml) · [iOS 기준](../../ios/Runner/Info.plist) |
| Release 크기 | 플랫폼별 AAB/IPA 바이트 수, 빌드 조건과 큰 번들 항목을 기록한다. 같은 형식·구성의 이전 후보가 있으면 증감과 원인을 비교하고, 없으면 현재 번들 구성을 확인해 첫 기준으로 남긴다. 중복 원본·개발 리소스 혼입, 설치·배포 저해는 해결 후 재검증한다. 크기 차이만으로 임의의 MB 상한을 적용하지 않는다. |

### 외부 리뷰 반영 판단

1. **범위 분류 수용.** P7 완료 확인은 유지하고, 후보 C에서 바뀐 기능과 실제 release에서만 가능한 분기를 §3 표에 배정했다.
2. **전후 중복 축소 부분 수용.** 같은 조작과 영향 없는 측정은 재사용한다. CD-02는 기본 root와 소유권을 바꾸므로 전환 전 승인 및 전환 후 전체 자동화·release 수락 순서는 유지한다.
3. **A07 판정 구체화 수용.** 기존 P7의 단일 소유권·decoder 회수와 원래 저장 성능 기준을 사용하고, 첫 측정도 판정할 수 있도록 정지 조사·재현 방법을 명시했다.
4. **유형별 재검증 수용.** 번호만 바뀐 경우 소스 수준 검증은 재사용할 수 있다. 실제 제출할 바이너리의 수락은 모든 유형에서 유지한다.
5. **출시 품질 점검 수용.** 기존 에셋 테스트와 B/S 실행 증거를 활용하고 서명 산출물에서만 확인할 수 있는 패키지 구성·권한·크기를 보완했다.
6. **담당 구분 수용.** 도구로 재현 가능한 검사와 독립 리뷰의 책임을 명시하고 실제 기기·계정에서의 수락 확인과 단계별 승인 결정은 제품 소유자가 맡는다.

현재 상태는 **이전 후보 범위 실기기 기능 검증 완료(사용자 확인, 체크리스트 미기입) / C의 변경 영향 실기기 결과·P8 전체 자동 회귀·독립 코드 리뷰 확인 전 / CD-02 전환 및 로컬 RC 생성 승인 대기**다.
