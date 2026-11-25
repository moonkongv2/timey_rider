# 독립 감사 Phase 4 수정 보고서

기준 커밋은 `8f6f2db`이며 워킹 트리의 Phase 1–3 변경을 포함한다. [독립 감사](INDEPENDENT_CODE_AUDIT_KO.md), [검증 보고서](INDEPENDENT_AUDIT_VALIDATION_KO.md), [Phase 1](AUDIT_FIX_PHASE1_REPORT_KO.md), [Phase 2](AUDIT_FIX_PHASE2_REPORT_KO.md), [Phase 3](AUDIT_FIX_PHASE3_REPORT_KO.md)의 재현 경로를 현재 코드에서 확인했다.

## 판정과 수정

| 항목 | 수정 전 확인한 동작 | 수정과 검증 |
|---|---|---|
| CD-09 · 재현, 중간 | Daily 첫 실행 완료와 아동 이름 저장 콜백에 예외를 넣으면 버튼이 잠긴 상태로 남고 저장 오류가 표시되지 않았다. Meal 온보딩은 이미 오류 및 재시도를 제공했다. Meal 이름 설정에는 같은 잠금 문제에 더해 상위 콜백이 저장 실패를 삼키는 경로가 있었다. | Daily 온보딩과 양 모드 이름 설정은 실패를 현지화해 표시하고 입력값과 재시도 버튼을 보존한다. Meal 이름 설정에는 오류를 전달하는 저장 콜백을 연결했다. 기존 Daily 진입에서도 저장 Future가 성공한 뒤 다음 화면으로 이동한다. 실패 안내와 같은 버튼으로 두 번째 저장 시도를 검증했다. [Daily 온보딩](../../lib/screens/onboarding_screen.dart) · [Daily 이름 설정](../../lib/screens/child_name_setup_screen.dart) · [Meal 이름 설정](../../lib/features/mealtime/screens/child_name_setup_screen.dart) |
| CD-10 · 재현, 중간 · W10 | Meal 보상 목표 읽기 실패에서 생성 폼이, 스티커 컬렉션 읽기 실패에서 빈 데이터와 같은 화면이 나타났다. | 로딩과 오류를 따로 표시하고 기존 현지화 문구와 재시도 동작을 재사용한다. 읽기 성공 후에만 실제 목표나 수량을 보여 준다. 두 화면에서 읽기 실패 뒤 다시 조회하고 정상 화면이 돌아오는 것을 검증했다. [보상 목표](../../lib/features/mealtime/screens/reward_goal_screen.dart) · [스티커 컬렉션](../../lib/features/mealtime/screens/sticker_collection_screen.dart) |
| CD-11 · 재현, 중간 | 양 모드 결과의 다시 출발이 과거 설정 전체를 새 세션으로 복제했다. 새 이름을 저장한 뒤 다시 출발해도 이전 이름이 표시됐다. | 기존 코스에서 Daily 활동·시간·마커와 Meal 시간·재료 설정을 이어받는다. 새 예약에 직전에 읽은 공유 프로필을 병합하고, 구매 권한으로 선택 차량을 검사해 잠긴 차량이면 기본 오토바이를 적용한다. 새 ID, 보유 차량 유지, 미보유 차량 대체, 기존 결과 설정과 결과 payload 보존을 SQLite로 검증했다. [새 세션 예약](../../lib/shared/session/session_navigation.dart) |
| CD-12 · 재현, 중간 | 기존 세션 유지 또는 확인을 선택해도 Daily 최근 활동이 덮어써졌다. 정상 교체는 수정 전에도 성공했다. | 새 예약이 성공한 뒤에만 최근 활동을 저장한다. 기존 세션 유지·확인, 대화상자 닫기, 교체 트랜잭션 실패에서는 이전 값과 세션을 보존한다. 최근 활동 저장만 실패하면 오류를 표시하고 예약한 타이머를 연다. [Daily 홈](../../lib/screens/home_screen.dart) · [예약 후 콜백](../../lib/shared/session/session_navigation.dart) |
| CD-13 · 재현, 중간 · 감사 예시 정정 | 탐색 가드에서 던진 오류가 후속 명령에 전파됐고 셸을 폐기한 뒤 공유 소유자에 컨트롤러가 남았다. 감사에 나온 라우트 builder는 큐 외부의 프레임에서 실행되며 이 큐 장애의 주입점이 될 수 없다. | 실패 결과는 해당 호출자에게 전달하고 큐는 다음 명령을 실행한다. 셸은 자신이 등록한 참조만 해제한다. 실패 직후 후속 탐색과 셸 폐기 뒤 참조 정리를 검증했다. [탐색 큐](../../lib/navigation/mode_navigation_controller.dart) · [셸](../../lib/navigation/unified_mode_shell.dart) |
| CD-15 · 재현, 중간 | Meal 결과에서 앱을 비활성화하거나 다른 라우트로 이동해도 환호음 정리가 실행되지 않았다. 지연 초기화가 폐기 뒤 완료되면 반복 설정과 재생 호출이 실행됐다. | 결과가 화면에 있고 앱이 활성화됐을 때만 인트로를 재생한다. 가려지거나 비활성화되면 영상과 소리를 멈추고, 돌아오면 영상만 이어 재생한다. 초기화와 오디오 명령을 수명에 맞춰 정리한다. 영상 초기화가 끝나기 전에 폐기하는 경우와 가려진 채 앱이 복귀하는 경우를 검증했다. 고정된 영상 플러그인의 기본 앱 옵저버는 일시정지·복귀에 관여하지만 라우트나 별도 환호음 재생을 관리하지 않는다. [Meal 결과](../../lib/features/mealtime/screens/result_screen.dart) |
| HR-02 · 호스트 재현, 중간 | 실제 Daily·Meal 결과 라우트를 다시 빌드하면 lease가 다른 인스턴스로 교체됐다. 플랫폼에서 회전 오류가 나는지는 별도 검증이 필요하다. | 라우트에 붙은 상태 객체가 결과 lease를 한 번 획득하고 폐기 시 해제한다. 다시 빌드해도 같은 generation을 사용하며 기존 generation 검사로 늦은 정리가 새 소유자의 방향을 덮어쓰지 않는다. 양 모드 라우트 재빌드와 기존 lease 경합 테스트를 실행했다. [결과 경계](../../lib/shared/session/session_navigation.dart) · [generation 제어](../../lib/shared/session/presentation_lease.dart) |
| CD-16 · 재현 및 코드 확인, 중간 | Daily 아바타 화면에서 뒤늦게 구매가 도착해도 차량 잠금 표시가 갱신되지 않았다. 양 모드에서는 저장 성공 전에 기본 아바타 선택 상태를 적용하는 경로가 있었다. | Daily는 구매 컨트롤러를 구독하고 컨트롤러 교체 및 폐기에서 구독을 정리한다. 양 모드는 저장 성공 때 모드를 반영하고 실패 시 이전 프리뷰와 편집 입력을 유지한다. 지연 구매 반영, 저장 실패와 재시도, 저장된 커스텀 아바타를 기본 이미지로 바꾸다 실패하는 경우를 검증했다. [Daily 아바타](../../lib/screens/avatar_setup_screen.dart) · [Meal 아바타](../../lib/features/mealtime/screens/avatar_setup_screen.dart) |
| HR-03 · 재현, 낮음 | Daily 설정의 차량팩 카드에는 승인 대기가 표시되지 않았다. Meal은 설정 카드에 구매 상태를 표시했지만 페이지 하단에서 보호자 확인을 통과해 복원했을 때 알림이 없었다. | 양 모드 설정에서 거래 상태를 같은 번역으로 안내한다. 보호자 확인 뒤 복원하면 동작 위치에서 복원 성공·미확인·오류 등의 알림을 볼 수 있다. 기존 Daily 복원 테스트는 동일 문구의 상태 표시와 혼동하지 않도록 알림 내부를 검사한다. Phase 3 거래 처리와 ack 코드는 그대로 사용한다. [공용 문구](../../lib/shared/profile/shared_purchase_status.dart) · [Daily 설정](../../lib/screens/settings_screen.dart) · [Meal 복원 연결](../../lib/app.dart) |

CD-09의 버튼 잠금, CD-10의 빈 상태 표시, CD-13의 탐색 정지는 UI 실패로 확인했다. 해당 경로에서 SQLite 데이터 유실은 관찰되지 않았다. CD-11에서 기존 세션의 이름·차량을 고정하는 것은 의도된 동작이다. CD-15와 HR-02의 기기 영상·회전 증상, CD-16의 네이티브 구매 이벤트 도착 시점은 호스트 결과와 구분한다.

## 회귀 증거

- 제품 코드 수정 전 추가한 테스트에서 **실패 18개와 정상 교체 통과 1개**를 확인했다. 첫 실행의 전역 테스트 파일은 Flutter finder 이름 오류로 로드되지 않아 제품 코드를 수정하기 전에 테스트 코드를 고쳐 별도로 실행했다.
- 실패 18개는 CD-09 2개, CD-10 2개, CD-11 2개, CD-12 2개, CD-13 2개, CD-15 3개, CD-16 1개, HR-02 2개, HR-03 2개다. 후속 테스트에 CD-12 대화상자 닫기와 두 저장 실패 경로, 양 모드 CD-16 기본 아바타 복구를 추가했다. CD-15의 기기 수명은 호스트에서 활성 상태를 명시하고 고정 영상 플러그인의 옵션 호출을 테스트 대역에 지원해 검증했다.
- [화면 실패와 수명 테스트](../../test/shared/audit_phase4_widget_test.dart) · [SQLite 세션 위젯 테스트](../../test/shared/global_session_widget_test.dart) · [Daily 구매 반영](../../test/avatar_setup_purchase_test.dart) · [양 모드 아바타 저장 실패와 재시도](../../test/shared/shared_modes_widget_test.dart) · [Daily 복원 응답](../../test/settings_screen_test.dart)

## 보호한 불변성

- 결과에서 다시 출발할 때 새 세션만 만든다. 기존 세션 설정·결과 payload와 활동 ID, 시간, 마커·재료 구성을 유지한다. 새 예약이 실패할 때 이전 활성 세션 ID가 유지되며 보상 지급이나 취소를 먼저 확정하지 않는다.
- 결과 준비·완료·ack에 관한 SQLite 트랜잭션과 복구 경로는 기존 구현을 사용한다. W10에서 저장 실패가 빈 기록을 뜻하지 않으며 Meal 보상 목표·스티커 읽기 실패에서 쓰기를 유도하지 않는다. Phase 1의 CD-14 완료 중복 방지와 재시도 회귀를 포함했다.
- 구매 권한, 미확정 거래의 보호, 중복 구매 차단, ack 순서와 중복 제거는 Phase 3 구현을 사용한다. SQLite 스키마, 패키지·잠금 파일, 스토어 구성, 상품 ID, 앱 ID 및 개발 opt-in 릴리즈 게이트는 그대로 사용한다.

## 자동 검증

| 실행 | 최종 결과 |
|---|---|
| 대상 위젯·전역 세션·아바타·설정·presentation lease·구매 무결성 테스트 | 119개 통과, 실패 0개 |
| `flutter analyze --no-pub` | 이슈 0개 |
| `flutter test --no-pub --reporter json` | 1,164개 통과, 실패 0개, 1개 스킵 |
| `python3 tool/audit_unification_localizations.py` | 125개 번들과 3,820개 멤버 통과 |
| `flutter test --no-pub --dart-define=ENABLE_UNIFICATION_PREVIEW=true test/unification_preview_bootstrap_test.dart test/app_feature_flags_test.dart` | 개발 opt-in 및 플래그 2개 통과 |
| `git diff --check` | 오류 없음 |

기본 테스트의 스킵은 개발 opt-in 부트스트랩이다. 별도 실행에서 통과했다. 남은 Red는 없으며 실제 릴리즈 및 스토어 동작 검증은 아래 수락 항목에 남아 있다.

## 남은 P7 수락과 출시 차단

| 범위 | 수락 기준 |
|---|---|
| CD-02 · 릴리즈 진입점 | P6 수동 수락과 P7 검증 후 별도 전환 작업에서 `main`, 기능 플래그와 앱 기본 부트스트랩, Daily 헤더 `!kReleaseMode` S1 가드를 함께 정렬한다. iOS·Android 실제 release 빌드에서 개발 define 없이 S0 진입과 양방향 S1 전환, Daily 개인화 헤더, 단일 구매 소유자와 기존 복구 배너를 확인한다. 현재 게이트가 닫혀 있으며 통합판 출시를 차단한다. [정확한 전환 조건](INDEPENDENT_AUDIT_VALIDATION_KO.md) |
| CD-08·HR-01 · 네이티브 결제 | StoreKit 인증·취소·지연 복원, Ask-to-Buy 승인 또는 만료, Play Billing pending의 종결 이벤트·토큰, ack 재전달과 재시작, 오프라인 캐시와 온라인 복구를 실제 스토어 샌드박스에서 확인한다. 호출 대기와 스트림 대기의 차이, 미확인 상태·중복 구매 방지, 보유 권한과 양 모드 잠금 해제를 검증한다. 상품 또는 거래 ID가 없는 종결 이벤트와 스토어가 종결을 전혀 전달하지 않는 상황은 Phase 3의 미해결 수락 항목이다. 실제 거래 불확실 상태에서 재구매가 열리거나, 권한이 사라지거나, 유효한 복원이 누락되면 출시를 차단한다. [Phase 3 네이티브 위험](AUDIT_FIX_PHASE3_REPORT_KO.md#네이티브-위험과-phase-4-준비) |
| SQLite·세션·보상 · W10, I03–I06, I08–I09, I11–I12 | 실제 iOS·Android에서 running·paused·도착 및 결과 저장 중 잠금·강제 종료·재실행·업데이트를 검증한다. 활성 세션 하나, 저장된 데이터·스냅샷·배너 유지, 부분 완료·중복 지급·초기값 재적용 없음이 기준이다. 저장 실패에서 재시도가 가능해야 한다. |
| 실기기 UX·미디어·성능 · I10, I13–I14, M01–M05 | 폰·태블릿 회전과 iPad Split View, 최대 글자 및 5언어, VoiceOver/TalkBack, iPad 키보드, 동작 감소, 전환 성능을 수락한다. Meal 결과를 가리고 기기를 잠갔다 풀어 영상·환호의 재생 위치를 확인한다. 결과 재빌드와 다음 타이머에서 방향 소유권, iOS 홈 버튼, 백그라운드 알람 및 블루투스 등 오디오 경로도 확인한다. 승인된 P6 화면·브랜딩을 기준으로 평가한다. |

[W10과 P7 출시 계획](05_TEST_RELEASE_PLAN_KO.md) · [P6-d 수동 수락](P6D_IMPLEMENTATION_REPORT_KO.md)

- **유예** · HR-04의 미사용 아바타 파일 정리는 Phase 4 범위에서 제외했다. 보관 비용을 다루는 후속 작업은 현재 프로필과 과거 스냅샷이 참조하는 파일을 구분해야 한다.
- **호스트 검증 경계** · 첫 실행의 콜백 예외, Meal 목록의 읽기 오류, SQLite 트랜잭션 쓰기 실패를 각각 주입했다. 레거시 SharedPreferences의 네이티브 쓰기 실패 플래그까지 검증한 것은 아니다. 세션 예약의 커밋 직후 재조회가 실패하면 최근 활동은 이전 값으로 남고 저장 오류를 표시한다. 이 경우 활성 DB 상태는 기존 세션 복구 절차로 확인한다.
- **출시 상태** · Phase 4 자동 결함 수정과 회귀 검증에서 종료한다. 닫힌 진입 게이트와 결제·데이터·기기 수락 기준은 P7에 남아 있다.
