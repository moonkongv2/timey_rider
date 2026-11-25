# 독립 감사 Phase 2 수정 보고서

Phase 1 적용 상태에서 CD-03·CD-04·CD-05·CD-06을 수정했다. 기준 커밋은 `8f6f2db`이며 Flutter 3.44.1 호스트, SQLite FFI, 가짜 시계와 플랫폼 채널 응답을 사용했다. [독립 검증](INDEPENDENT_AUDIT_VALIDATION_KO.md) · [Phase 1 수정](AUDIT_FIX_PHASE1_REPORT_KO.md)

## 변경 및 검증

| 항목 | 원인과 수정 | 검증 |
|---|---|---|
| CD-06 읽기 복구 | 오류 복구 중 다시 읽기가 실패하면 `_reloading`이 계속 켜져 도착 감지를 막고 두 번째 오류가 최초 오류를 가렸다. `finally`에서 플래그를 정리하고, 활성 세션과 미확인 결과 읽기를 마친 뒤 스냅샷을 반영한다. 복구 읽기 실패는 별도로 기록하고 최초 오류를 호출자에게 전달한다. | 명령 오류 직후 SQLite 복구 읽기를 한 번 실패시켰다. 수정 전에는 두 번째 오류가 전달됐다. 수정 후 최초 오류가 그대로 전달되고 시계 갱신 뒤 도착이 SQLite에 저장됐다. [코디네이터](../../lib/shared/session/active_session_coordinator.dart) · [읽기 실패 테스트](../../test/shared/global_session_test.dart) |
| CD-06 오디오 | 오디오 오류가 세션 오류를 덮어썼고, 재생 전에 저장한 플래그는 실패 후 재시도를 막았다. 오디오 오류는 별도 로그로 남긴다. 직렬 큐에서 플랫폼 성공 후 재생 상태를 기록하고, 실패 시 다음 동기화에서 다시 요청할 수 있게 한다. 통합 알람의 오디오 어댑터는 플랫폼 시작·중지 실패를 코디네이터에 전달한다. | 재생 장애가 있어도 복귀·음소거 액션이 표시된다. 시작과 중지 실패를 각각 주입하고 다음 전경 동기화에서 재시도했다. 오디오 어댑터의 메서드 채널 오류 전달과 재시도도 확인했다. [코디네이터](../../lib/shared/session/active_session_coordinator.dart) · [오디오 서비스](../../lib/services/timer_audio_service.dart) · [플랫폼 채널 테스트](../../test/timer_end_alarm_service_test.dart) |
| CD-03 취소 | Daily 홈은 카드 로드 때 기억한 리비전으로 취소했다. 양 통합 홈은 카드가 표시한 `SessionKey`를 사용해, 직렬화된 코디네이터에서 같은 키의 최신 리비전을 읽고 취소한다. 실패 시 사용자에게 알리고 카드를 갱신한다. | 양 모드의 도착 이후 취소와 취소 outcome을 확인했다. Daily 확인창을 띄운 동안 교체한 새 세션은 취소되지 않았다. 같은 키라도 결과가 대기 중이면 취소가 거부된다. [Daily 홈](../../lib/screens/home_screen.dart) · [Meal 홈](../../lib/features/mealtime/screens/home_screen.dart) · [대기 결과 보호 테스트](../../test/support/global_session_scenarios.dart) |
| CD-04 시작 실패 | 시작 전 예약과 시작 실패 후 예약이 같은 이탈 제한을 받았다. 시작 실패 후 홈 복귀는 기존 키·화면 세대의 내구성 검사로 확인하며, 실패한 예약을 덮어쓰거나 취소하지 않는다. 시작 재시도 중의 이탈 제한은 유지한다. Meal 장시간 프리뷰를 다시 만들기 전에 이전 컨트롤러를 해제한다. | 양 모드에서 첫 시작 쓰기 실패 → 스낵바 닫기 → 홈 → 전역 배너 재진입 → 같은 키로 실행을 확인했다. Meal 10분 프리뷰 재시도에서 이전 컨트롤러의 dispose 이벤트를 확인했다. [Daily 타이머](../../lib/screens/timer_screen.dart) · [Meal 타이머](../../lib/features/mealtime/screens/timer_screen.dart) · [위젯 테스트](../../test/shared/global_session_widget_test.dart) |
| CD-05 시계 역행 | 양 컨트롤러가 도착 후 재계산한 경과시간은 목표 시간 아래로 떨어지지 않는다. 음소거는 같은 키의 저장된 도착 상태를 읽어 확정한다. | 시계를 되돌린 뒤 양 모드 음소거를 SQLite에 저장했다. Meal은 도착 후 30초가 더 흐르면 그 시간도 반영했고, 시계 역행 후에는 목표 시간과 일치하는 도착 결과를 저장했다. Daily 도착 결과의 고정 시간을 확인하는 Phase 1 테스트도 포함했다. [Daily 컨트롤러](../../lib/controllers/activity_timer_controller.dart) · [Meal 컨트롤러](../../lib/features/mealtime/controllers/meal_timer_controller.dart) · [위젯 테스트](../../test/shared/global_session_widget_test.dart) |

## 테스트 결과

- 수정 전 `CD-0[3456]` 기존 테스트는 **7개 실패, 1개 통과**였다. Meal 도착 이후 취소가 대조군이다. 추가 읽기 실패 테스트는 최초 오류 대신 복구 읽기 오류가 전달되는 것을 재현했다. 첫 위젯 기준 실행의 대기 방식은 수정했고 그 실행은 결과 집계에 사용하지 않았다.
- 최종 표적 테스트는 **13개 통과**다. 기존 Red 7개와 Meal 대조군 1개, 추가 경계 5개가 포함된다.
- 전체 테스트는 **1,129개 통과, 1개 스킵, CD-08 기존 실패 5개**였다. Phase 1 표적 10개도 통과했다.
- 최종 정적 분석 이슈 0개. Dart 포맷과 `git diff --check` 통과. 기본 전체 실행에서 스킵한 통합 부트스트랩은 개발 define을 켠 별도 실행에서 기능 플래그 테스트와 함께 통과했다.

```sh
flutter test --no-pub test/shared/global_session_widget_test.dart --name 'CD-0[3456]'
flutter test --no-pub test/shared/global_session_test.dart test/shared/global_session_widget_test.dart test/timer_end_alarm_service_test.dart --name 'CD-0[3456]'
flutter analyze --no-pub
flutter test --no-pub --reporter json
flutter test --no-pub --dart-define=ENABLE_UNIFICATION_PREVIEW=true test/unification_preview_bootstrap_test.dart test/app_feature_flags_test.dart
```

## 불변성과 남은 확인

- DB의 키·리비전 검증, 대기 결과 취소 금지와 원자적 outcome 기록을 사용한다. 시작 실패 후에는 기존 예약을 유지하며 보상이나 기록을 생성하지 않는다. 릴리즈 부트스트랩, 스키마 및 구매 경계는 기존 Phase 1 계약을 따른다.
- 수동 확인 흐름은 **양 모드의 도착 후 홈 카드 취소**, **시작 실패 후 홈에서 같은 타이머 재진입**, **실기기에서 도착 후 시계를 되돌려 음소거와 Meal 완료**, **백그라운드 전환 또는 오디오 경로 변경 뒤 알람과 복귀 배너**다.
- 플랫폼 호출 실패는 호스트에서 검증했다. 실제 스피커·블루투스 중단과 기기 수명주기에서 알람 복구 타이밍은 실기기 검증에 남아 있다. 시계 역행 보호는 도착 경과시간 하한에 적용되며 실제 OS 시계 변경과 강제 종료를 조합한 검증도 남아 있다.
- CD-08의 구매 조회 오류 상태 덮어쓰기 4개와 재시도 큐 경합 1개는 결제 단계에 남는다. [기존 감사 재현 결과](INDEPENDENT_AUDIT_VALIDATION_KO.md)
