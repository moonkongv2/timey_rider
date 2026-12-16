# P8 Delta Fix 구현·검증 결과

2026-12-16 KST · [승인 계획](P8_DELTA_FIX_PLAN_KO.md) · [직전 검증](P8_DELTA_VERIFICATION_REPORT_KO.md) · [수동 수락표](P8_DELTA_MANUAL_CHECKLIST_KO.md)

**최종 실기기 검증 진입 GO · P8 전체 완료 NO-GO · CD-02 전환 및 RC 생성 NO-GO.** 두 차단 결함과 독립 리뷰에서 확인한 마커 경합은 자동 검증을 통과했다. 확인된 미해결 차단 결함은 없다. D1~D9, 해당 D10 및 실제 A07 수락이 남았다.

## 대상과 판정

- 수정 전 GitHub main은 `aa69d6ef6a0bdef7aae74f14050a68c369957fb1`이다. 직전 검증의 미커밋 제품·테스트 변경이 포함된 버전이다. [스냅샷](p8_delta_evidence/snapshot.json) 내 제품·테스트 52개와 누적 목록 밖 기존 수정 6개의 일치 근거는 계획 1절을 따른다.
- 검증 후보는 로컬 커밋 `be33f5395cb4119d2d1803fc7feffc85d609db22`이다. 기존 로컬 Runner.xcscheme(Profile)과 미추적 macos/Podfile.lock을 제외했다. D-ENV-01은 제품 결함에서 분리했고 두 파일을 건드리지 않았다.

## 수정 전후

수정 전 격리본에 [원본 재현 패치](p8_delta_evidence/review-probes.diff)와 [대기열 보정](p8_delta_evidence/review-queued-retry.diff)을 차례로 적용했다. [원장](p8_delta_evidence/review-commands.jsonl)의 queued-retry 및 voice-isolated가 각각 양 모드에서 종료 1이었다. 정식 테스트로 옮긴 뒤에도 제품 수정 전 4건 모두 같은 조건에서 실패했다. 수정 후 복제 테스트의 대역 메서드에 선택 인자만 맞춰 4건 모두 통과했다.

| 결함 | 재현 조건 | 수정 전 Daily / Mealtime | 수정 후 Daily / Mealtime |
| --- | --- | --- | --- |
| D-AUDIO-01 | 실제 세션·SQLite에서 선행 명령 보류 → ON 시작 등록 → OFF 저장 확인 → 큐 해제 | 시작 증가량 1 / 1, 최종 정지 | **0 / 0**, 최종 정지 |
| D-AUDIO-02 | 응원 재생 중 지연된 iOS 활성화 성공. Daily는 paused, Mealtime은 새 중단으로 무효화 | 비활성화 ID [1] / [1] | **[] / []**, 메서드 호출도 0회 |

정식 큐 검사는 기존 설정 테스트의 비동기 시작·정지 검사를 그대로 수행한 뒤 이어서 실행한다. 기준 누적 횟수 2에서 수정 전 3으로 늘던 호출을 차단했다. 두 모드의 별도 통합 시험에서는 실제 presentationAudio 큐에 보상 명령을 등록한 뒤 독립 음원 점유 대역을 켜고 콜백 완료까지 확인했다. 첫 하네스에서 Future 직접 대기가 멈춰 중단했고 기존 settleShared로 완료 신호를 확인하도록 고친 뒤 핵심 6건이 통과했다.

## 변경 파일과 동작

경로의 두 모드는 Daily와 Mealtime 순이다. 후보 커밋에는 아래 20개 소스·테스트와 보완한 계획서가 포함된다.

| 파일 | 변경 |
| --- | --- |
| lib/screens/timer_screen.dart, lib/features/mealtime/screens/timer_screen.dart | 실제 시각과 누적 일시정지로 만료를 확인하고 통합 세션 권한을 다시 읽는다. 보상 전 예약·로딩 외에 실제 응원 서비스 isPlaying을 확인한다. |
| lib/shared/audio/timer_bgm_lifecycle_coordinator.dart | 요청 객체·generation·재생 조건 검사를 시작 콜백에 전달한다. 무효화는 해당 요청에 계속 적용하고 playing 확정을 막는다. 실제 예외는 동일 세대 재시도 억제를 유지한다. 보상 예약 및 실행 직전 마커 처리와 최신 요청을 검사한다. |
| lib/shared/session/active_session_coordinator.dart, lib/shared/session/session_audio_lease.dart | 현재 view·lease·전경·세션 키·running·커밋된 BGM 설정을 확인한다. 공유 큐에서 권한이 사라진 시작을 무시하고 실제 오류는 전파한다. |
| lib/services/timer_audio_service.dart, lib/features/mealtime/services/timer_audio_service.dart, lib/shared/audio/mixing_audio_player.dart | 공유 큐가 시작을 기다리면 후행 stop이 서비스 요청 번호를 제때 갱신하지 못한다. 기존 준비 순서를 유지하면서 소스 준비와 resume을 분리하고 iOS 활성화 응답 뒤에도 재검사한다. 취소 시 다른 음원에 stopAll을 보내지 않는다. |
| lib/shared/audio/audio_interruption_monitor.dart | 인스턴스 공통 ID 발급과 실제 전송한 최대 ID를 분리한다. Swift와 채널 형식은 유지한다. |
| test/shared/global_session_widget_test.dart, test/timer_session_audio_test.dart, test/features/mealtime/timer_audio_lifecycle_test.dart | 두 모드의 OFF 직후 시작 횟수, 음성 재생 중 플랫폼 호출, 통합 보상 대기를 검증한다. |
| test/shared/timer_bgm_lifecycle_coordinator_test.dart, test/support/fake_audio_interruption_monitor.dart | 오래된 시작, 정상 유휴 보상, 발급만 한 ID, 새 요청 성공·실패, 마커·독립 음원·폐기를 구분한다. |
| test/timer_end_alarm_service_test.dart, test/features/mealtime/timer_end_alarm_service_test.dart | 양 서비스의 소스 준비 중 OFF와 재시도, iOS 활성화 대기 중 OFF에서 native resume 횟수를 검사한다. |
| test/support/timer_test_harness.dart, test/features/mealtime/timer_end_alarm_test.dart, test/features/mealtime/timer_screen_completion_test.dart, integration_test/global_session_process_recovery_test.dart | 대역의 BGM 시작 시그니처만 맞췄다. |

### 활성화 ID와 독립 음원

- 새 번호를 발급만 한 경우 기존 성공 ID의 유휴 보상은 1회다. 늦은 성공은 해당 요청이 여전히 최신이고 현재 재생·대기·독립 소유가 없을 때만 보상한다.
- Swift는 더 큰 ID를 수락하면 setActive 성공 전에 최신 ID를 갱신한다. 더 큰 요청이 성공하거나 실패한 뒤 이전 ID의 보상 호출은 모두 0회다. 실패한 요청은 성공 소유자로 간주하지 않고 자체 보상·resume도 보내지 않는다. 실제 OS 활성 여부를 발급 번호로 추정하지 않는다.
- 종료 알람은 root 소유권과 미확인·도착 보호를 유지한다. 마커 명령 실행 중과 완료 후 3초 동안은 보상을 차단하고 이후의 새 플레이어 활성화는 공유 ID로 보호한다. 양 모드 주행 영상은 볼륨 0이며 별도 응원 서비스가 음성을 재생한다. Android의 조용한 조회와 기존 마커 보호 시간은 변경하지 않았다.

## 자동 검증과 재현성

후보를 별도 디렉터리에 `git clone --no-hardlinks`로 복제했다. 같은 SHA에서 `flutter pub get --offline` 후 검증했고 복제본의 시작·종료 `git status --porcelain`은 비어 있었다. 원본의 로컬 scheme 및 macOS 파일에 의존하지 않는다.

| 검사 | 원본 | clean checkout |
| --- | --- | --- |
| flutter analyze --no-pub | 이슈 0 | 이슈 0 |
| flutter test --no-pub -r json | 1,334 성공, 0 실패, 기존 skip 1 | 동일 |
| ENABLE_UNIFICATION_PREVIEW=true 별도 실행 | 2/2 성공 | 2/2 성공 |
| lib·test·integration_test 추적 파일 | 464개 | 464개 모두 동일 |

- [기존 전체 이벤트](p8_delta_evidence/host-full.jsonl)와 숨겨지지 않은 testDone을 상대 suite 경로·이름·결과·중복 횟수로 비교했다. 기존 성공 1,317건 누락 0, 신규 성공 17건, 기존 bootstrap skip 1건 유지. 두 후보 실행 간 차이 0건이다. diff에서 기존 테스트·assertion 삭제, 기대값 약화, 신규 skip은 없었다. git diff --check도 통과했다.
- 파일 지문은 git ls-files 순서로 경로 UTF-8, NUL, 파일 SHA-256 원시 바이트를 이어 계산했다. 양쪽 SHA-256은 `45ffa842f838d57fad176532fa947beedcb0d4eea3edae970119ed8edf9d89c4`이다. 정렬한 이벤트 튜플 목록의 Python json.dumps SHA-256은 양쪽 모두 `eb750f6ba89ce53587dc3c0dbf0f06905ced2e4b9f536124530a63802867d549`다.
- 구현 중 집중 실행 274건, 비동기·플레이어 집중 실행 44건, 최종 핵심 6건이 통과했다. 실행 간 중복 건수는 합산하지 않았다. 중간 분석에서 나온 중괄호 lint 1건은 수정했다.
- 기존 [구매](unification/p8_evidence/purchase-guard-probe.dart.txt) 및 [활성화](unification/p8_evidence/activation-probe.dart.txt) 실패 주입 3건 통과. 과거 취소·오류별 두 번째 구매 거절과 native buy 총 1회, 활성화 거절 뒤 resume 0회를 확인했다.
- 리뷰 전 3e6318f와 lib 320개가 동일한 격리본에서 [채널 시험](p8_delta_evidence/channel_probe.dart.txt)과 [iOS 플레이어 시험](unification/p8_evidence/fix/result/ios-audio-probe.dart.txt)을 실행했다. Android AVD 조회 1건, iOS 시뮬레이터 ID 순서·일치 해제 및 실제 플러그인 활성화 거절·재시도 2건 통과. Android 빌드에서 기존 Kotlin Gradle Plugin 마이그레이션 경고가 있었다.
- SQLite 원자성, 세션 복구, 알람 ack, 지급 멱등성 및 구매 보호의 호스트 회귀를 포함했다. 저장·알람 처리 순서와 DB 스키마는 변경하지 않았다. 기존 native core, 프로세스 종료·재시작, 레이아웃 결과는 변경 없는 범위에서 승계했으며 이번 실행 수에는 포함하지 않았다.

## 독립 코드 리뷰와 조치

초기 후보 `3e6318f`의 원본과 clean checkout에서 각각 분석 이슈 0, 전체 1,332건 성공, 기존 skip 1건, preview 2건 성공을 확인하고 agy-code-review-loop를 실행했다. sandbox에서 diff를 직접 전달했으나 10분 후 DEADLINE_EXCEEDED, 종료 3으로 판정 가능한 응답이 없었다. 별도 읽기 전용 독립 에이전트가 같은 범위를 1회 검토했다. 지적 1건 수용, 기각·사용자 결정 필요 0건이다.

| 분류 | 판단 및 처리 |
| --- | --- |
| 실제 결함 P2 | 마커의 play Future 완료는 출력 완료를 의미하지 않는다. 마커 시작 후 더 큰 ID로 BGM이 재활성화되면 이전 ID 보호만으로는 마커가 유지되지 않는다. 새 회귀에서 금지된 deactivateAudioSessionIfMatching 호출 1회를 재현했다. `be33f53`에서 보상 예약과 실행 양쪽에 기존 마커 전용 판정을 적용했다. |
| 잠재 위험 | 2.52초 번들 마커에 대한 3초 보호는 실제 출력 종료 신호가 아니다. 장치 지연과 출력 경로별 체감은 D3~D6·해당 D10에서 확인한다. 다른 음원에 일괄 대기 시간을 추가하지 않았다. |
| 의도된 정책 | 사용 중인 세션에는 보상을 재전송하지 않는다. 최신 요청의 활성화 실패가 이전 요청의 정리 권한을 되살리지 않는다. 새 번호 발급만으로는 유휴 보상을 막지 않는다. |

최초 수정 후에는 새 시험이 예약 1회를 기대했으나 실제로는 예약 단계부터 차단됐다. 예약 전 재생은 예약·전송 모두 0회, 예약 후 재생은 콜백 실행 후 전송 0회로 나눠 검증했다. 기존 유휴 보상 1회 검사는 유지했다. 관련 94건이 통과했다. 리뷰 후 변경은 coordinator와 그 단위 테스트뿐이어서 해당 코드를 호출하지 않는 네이티브 채널·플레이어 시험은 승계했다.

## 잔여 확인과 수동 검증

- D1~D2에서 양 모드 설정 저장·빠른 OFF/ON/OFF·pause·프로세스 복원과 도착·종료음 ack·중복 지급을 확인한다.
- D3~D6에서 외부 음악, 응원·마커, 통화, 화면 폐기·모드 전환, Android 시스템 UI 및 iOS 무음·중단을 확인한다. 호출 시각과 녹음을 대조한다. 이미 플랫폼에 전달된 소리의 실제 정지 지연은 호스트에서 판정하지 않았다.
- D7~D9에서 구매 취소·재진입, 접근성, 미디어가 켜진 별도 preview와 decoder 해제를 확인한다. D10은 Bluetooth·VoIP 등 해당 조건만 확인한다.
- A07은 동일 실기기 Profile에서 cold S0, 60분 주행, 100회 전환, 이력 1천·1만 저장을 측정한다. 이 실기기 항목들은 모두 미검증 상태다.
- CD-02 전환, RC 생성, 서명·버전·스토어 변경, 원격 push 및 제출은 수행하지 않았다.
