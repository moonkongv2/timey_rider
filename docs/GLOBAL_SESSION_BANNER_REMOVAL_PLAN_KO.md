# 통합 모드 하단 세션 배너 제거 계획

구현 대상은 Timey Rider 통합 모드에서 모드 선택·홈 화면 하단에 나타나는 `GlobalSessionBanner`다. 선택 화면에는 식사 시간과 일상 활동 카드를 두고, 이어서 할 일이 있는 경우에만 해당 모드 홈에 행동을 표시한다. 아래 순서대로 각 커밋에서 구현과 해당 동작의 테스트를 함께 완료한다.

## 착수 전 확인

- 저장소 루트에서 `git status --short`와 `git diff -- test/shared/global_session_widget_test.dart`를 확인한다. 작성 당시 해당 테스트 파일에는 기존 배너를 점검한 미커밋 테스트 6건이 있다. 수정 내용을 보존하면서 새 UI에 맞게 검증 대상을 바꾼다. `outputs/` 등 다른 작업 파일은 커밋에서 제외한다.
- 현재 구현의 기준점은 `lib/app.dart`의 MaterialApp.builder, `lib/shared/session/session_navigation.dart`의 GlobalSessionBanner·reviewUnifiedSession·startUnifiedTimer, `lib/shared/session/active_session_coordinator.dart`의 _reload·retryRecovery·acknowledgeAlarm이다. 검색은 `rg -n 'GlobalSessionBanner|SessionBannerActions|sessionBanner|globalSessionBanner|sessionCommandRetry|sessionRecoveryRetry' lib test`로 시작한다.
- 통합 UI는 현재 프리뷰 조건에서 동작한다. 일반 실행과 통합 실행이 홈 위젯을 공유한다. 통합 세션 소유자가 있는 경로에만 새 동작을 적용하고 기존 단독 모드 호출자, 기능 플래그, DB 스키마, 출시 설정은 유지한다.
- 기준 테스트는 `flutter test test/shared/global_session_widget_test.dart test/shared/global_session_test.dart test/unified_database_test.dart`로 실행한다. 실패가 있으면 테스트명과 원인을 기록해 이후 변경에서 생긴 실패와 구분한다.

## 상태별 최종 화면

| 저장된 상태 | 사용자에게 보이는 동작 |
|---|---|
| 세션 없음 또는 저장 완료된 결과만 존재 | 선택 화면과 모드 홈에는 결과 안내가 없다. 완료 기록은 각 모드의 기록에서 확인한다. |
| 시작 준비·진행·일시정지 | 원래 모드 홈의 기존 카드에서 같은 타이머를 다시 연다. 준비 상태는 기존 시작 복구 흐름으로 연결하고, 일시정지는 그대로 유지한다. |
| 시간이 끝났고 활동 마무리 전 | 원래 모드 홈에 ‘시간이 끝났어요’와 ‘타이머 열기’를 표시한다. 타이머 화면으로 돌아가 기존 종료 절차를 따른다. |
| 일상 활동 스티커 선택 전 | 일상 활동 홈의 기존 카드 위치에 ‘스티커 선택하기’를 표시한다. 식사 홈에는 나타나지 않는다. |
| 완료 선택 저장 후 결과 기록 도중 중단 | 기존 복구가 같은 세션의 결과를 한 번 기록한다. 성공하면 기록에서 확인하고, 실패하면 재시도할 수 있다. |
| 소리 켜짐·시간 만료·알람 미확인 | 앱 전경에서 다른 화면을 보고 있어도 알람을 끌 수 있다. 알람 확인은 활동 완료 또는 결과 확인과 별개다. |

## 커밋 1 — feat: 모드 홈에서 타이머와 미완료 활동 이어가기

**대상** `lib/shared/profile/shared_mode_home.dart`, `lib/screens/home_screen.dart`, `lib/features/mealtime/mealtime_home.dart`, `lib/features/mealtime/screens/home_screen.dart`, `lib/shared/session/session_navigation.dart`, `lib/shared/l10n/`.

1. 두 홈에서 기존 진행 중 카드의 위치와 이어하기·취소 핸들러를 찾는다. 통합 모드에서 카드 영역이 준비된 `owner.sessions`를 직접 구독하도록 한다. 현재 홈의 Future를 한 번 더 읽거나 앱 전체를 매번 다시 만드는 방식은 피한다. 식사 홈은 기존 pendingResultBanner 매개변수를 단독 모드에서도 사용한다.
2. 현재 세션의 모드와 홈 모드가 일치할 때만 표의 상태를 표시한다. 결과 선택 대기가 진행 카드와 겹치면 결과 선택을 우선한다. 완료·취소 직후에는 기존 Future의 값 때문에 카드가 다시 나타나지 않아야 한다.
3. 버튼은 화면에 표시한 SessionKey를 캡처해 reviewUnifiedSession에 전달한다. 탭 직전에 같은 키가 여전히 활성인지 확인한다. 선택 대기 중에는 취소·교체를 제공하지 않는다. 다시 열기만으로 일시정지를 풀거나 스티커를 지급하지 않는다.
4. 새 타이머 시작 시 기존 충돌 대화상자의 행동 문구도 같은 상태 판정을 사용한다. 시간이 끝난 타이머 열기, 일시정지한 타이머 열기, 스티커 선택을 구분한다. 기존 revision 검사와 구매 진행 중 이동 제한을 유지한다. 새 문구는 해당 커밋에서 ko/en/ja/es/pt_BR에 함께 추가한다.

**완료 검증** 두 모드 각각 타이머 → 홈 → 이어하기 후 키·일시정지 상태를 확인한다. 홈에 머문 채 만료되면 카드가 갱신되어야 한다. 일상 활동 결과에서 선택 전 뒤로가기 → 홈 카드 탭 → 선택 완료 시 같은 활동의 기록·보상이 한 번만 반영되어야 한다. 두 모드 간 전환 및 대화상자에서 이전 키가 새 세션을 열지 않는지도 확인한다. `flutter test test/shared/global_session_widget_test.dart test/shared/mode_localization_test.dart`.

## 커밋 2 — feat: 다른 화면에서도 만료 알람 끄기

**대상** `lib/app.dart`, `lib/shared/session/active_session_coordinator.dart`, `lib/shared/session/session_navigation.dart`, 두 모드의 타이머 화면과 공통 알람 테스트.

1. 기존 배너의 알람 끄기 버튼을 일시적인 알람 안내로 분리한다. 권장 위치는 루트 ScaffoldMessenger의 SnackBar 액션이다. 화면 아래에 고정 높이를 예약하지 않는다. 접근성 글자 크기와 다른 오류 안내의 표시 순서를 고려한다. 같은 키의 안내를 프레임마다 재등록하거나 다른 화면의 SnackBar까지 지우지 않는다.
2. 기존 _applyAlarm의 재생 의도 조건(전경, 도착, 미확인, 대기 결과 없음, 실행 중 변경된 소리 설정 포함)을 재사용한다. OS 오디오 실패 시에도 사용자가 알람을 확인할 수 있어야 한다. 타이머 자체의 기존 알람 제어와 중복 표시되지 않도록 실제 화면과 팝업 전환을 확인한다.
3. ‘알람 끄기’는 캡처한 키로 acknowledgeAlarm(expectedKey: ...)만 호출한다. 확인·세션 변경·소리 끄기·화면 이탈에 맞게 안내를 정리하고, 전경 복귀 때 필요한 경우에만 다시 표시한다. 기존 배너의 음소거 버튼은 이 커밋에서 제거한다.

**완료 검증** 다른 모드 홈 및 선택 화면에서 만료 → 음소거 → 타이머 다시 열기를 검증한다. 재빌드·백그라운드 왕복 시 중복 없음, 무음 설정에서 안내 없음, 과거 안내가 새 타이머를 음소거하지 않음, 음소거 후 기록·보상이 생성되지 않음을 확인한다. `flutter test test/shared/global_session_widget_test.dart test/shared/global_session_test.dart test/timer_end_alarm_test.dart test/features/mealtime/timer_end_alarm_test.dart`.

## 커밋 3 — fix: 초기화 및 결과 저장 실패를 해당 화면에서 복구

**대상** `lib/screens/mode_selection_screen.dart`, `lib/shared/profile/shared_app_controller.dart`, `lib/shared/profile/shared_mode_home.dart`, `lib/shared/session/session_navigation.dart`, 두 모드 타이머·결과 화면의 기존 오류 처리.

1. 선택 화면은 owner.isReady가 거짓이면 모드 버튼을 비활성화한다. 초기화 실패를 확인하면 **선택 화면 자체**에서 오류와 ‘다시 시도’를 제공한다. 비활성 모드 버튼을 지나야 복구할 수 있는 구조를 피한다. 재시도는 기존 app.initialize()를 호출하고 연타 시 중복 실행을 막는다.
2. 초기화 후 저장 실패는 시도한 작업 화면의 기존 오류 안내와 재시도를 우선 사용한다. 결과 확정 후 복구가 남아 화면을 떠난 경우 해당 모드 홈에서 기존 retryRecovery()에 접근하게 한다. 세션 키를 알 수 없는 복구 실패도 선택 화면에서 재시도할 수 있도록 한다. StorageConflict는 이전 화면의 요청이 낡았을 수 있으므로 상태를 다시 읽고 무조건 오류 재시도를 띄우지 않는다.
3. 실패한 작업별로 복구 명령을 구분한다. retryRecovery는 저장된 완료 의도 복구용이고, 타이머 일시정지 저장이나 홈 이동 실패는 해당 작업의 기존 재시도를 사용한다. 성공 시 오류 UI를 지운다. 대체 경로가 동작하면 배너에 있던 초기화·명령 재시도 버튼을 제거한다.

**완료 검증** 초기화 1회 실패 후 선택 화면에서 복구, 결과 기록 실패 후 재시도, 타이머 저장 실패 시 현재 화면 유지, 재시도 후 기록·보상 중복 없음. 기존 실패 주입용 테스트 도구를 재사용한다. `flutter test test/shared/global_session_widget_test.dart test/shared/global_session_test.dart test/unified_database_test.dart`.

## 커밋 4 — refactor: 공통 배너 제거 및 안내 문구 정리

**대상** `lib/app.dart`, `lib/shared/session/session_navigation.dart`, `lib/shared/widgets/session_banner_actions.dart`, `lib/shared/session/session_texts.dart`, `lib/shared/l10n/`, `test/shared/global_session_widget_test.dart`, `test/shared/p6d_accessibility_test.dart`.

1. MaterialApp.builder에서 GlobalSessionBanner와 화면 높이를 나누던 Column/Expanded를 제거한다. 기존 Navigator, SharedAppScope, MealtimeAccess 및 커밋 2의 알람 안내 연결을 보존한다. 하단 흰색 영역과 배너용 여백이 함께 사라져야 한다.
2. 공통 배너 클래스 및 참조가 사라진 SessionBannerActions를 삭제한다. reviewUnifiedSession, UnifiedResultBoundary, 결과 확인 시각 저장은 다른 호출자가 사용하므로 유지한다. 취소·삭제·확인 완료 기록과 이미 설치된 기기의 데이터를 변경하거나 일괄 확인 처리하지 않는다.
3. 다섯 언어의 타이머 종료 도움말에서 ‘공용 타이머 안내’를 ‘해당 모드 홈에서 이어하기’로 바꾼다. review 등 공유 문자열은 충돌 대화상자·단독 모드 사용처까지 검색한 뒤 미사용 항목만 삭제한다. 문자열 전체 번역을 맞추는 기존 테스트도 갱신한다.
4. 기존 테스트의 배너 탭을 실제 홈 카드나 알람 액션 탭으로 교체한다. 결과를 열었을 때와 닫았을 때 DB 확인 시각을 검사하던 검증은 남긴다. 완료 결과가 여러 건인 테스트는 두 건 모두 기록에서 접근 가능하고 선택 화면·홈에 과거 결과 안내가 없음을 확인한다. 큰 글자·좁은 화면 테스트는 실제 대체 버튼에 포커스를 옮겨 읽고 누를 수 있는지 검증한다.

**완료 검증** 이전 배너 키를 찾지 못하는 것만으로 통과시키지 않는다. 모드 선택 화면 하단까지 본문이 사용되고 두 카드와 하단 문구가 스크롤로 온전히 접근되는지 확인한다. 타이머가 있는 경우와 과거 결과만 있는 경우 모두 실행한다.

## 통합 검증과 인계

저장소 루트에서 아래 순서로 실행한다. 실제 기기 확인에는 통합 프리뷰가 활성화된 빌드를 사용한다.

```sh
git diff --check
flutter analyze
flutter test test/shared/global_session_widget_test.dart test/shared/global_session_test.dart test/shared/p6d_accessibility_test.dart test/shared/mode_localization_test.dart test/localization_support_test.dart test/unified_database_test.dart test/features/mealtime/mealtime_navigation_test.dart
flutter test
```

| 수동 검증 순서 | 합격 기준 |
|---|---|
| 작은 iPhone, 기본 및 큰 글자로 선택 화면 진입 | 배너용 빈칸이 없고 두 모드와 하단 문구에 접근 가능 |
| 식사·일상 각각 시작 → 일시정지 → 홈 → 모드 전환 → 원래 홈 | 해당 홈에서만 이어하기가 보이고 같은 타이머가 일시정지 상태로 열림 |
| 소리를 켜고 다른 모드에서 만료 대기 → 알람 끄기 | 현재 화면에서 소리가 멈추고 원래 홈에서 종료 처리를 계속할 수 있음 |
| 일상 활동 완료 → 스티커 선택 전 앱 종료 → 재실행 | 선택 화면에서 일상 활동 홈으로 이동해 스티커 선택 가능. 선택 후 카드가 사라지고 기록은 한 건 |
| 같은 모드의 미확인 완료 결과가 여러 건 있는 DB로 재실행 | 두 화면에 과거 결과 안내가 없고 기존 기록과 스티커 수량이 유지됨 |
| 결과 저장 직후 앱 종료 → 재실행 → 기록 확인 | 이미 저장한 결과의 중복 지급이나 재선택 요구가 없음 |

인계 시 각 커밋 해시, 실행한 테스트와 결과, 실제로 확인한 기기·화면을 기록한다. 실패가 있으면 재현 경로와 영향 범위를 적고, 기기에서 실행하지 못한 항목은 별도로 표시한다.
