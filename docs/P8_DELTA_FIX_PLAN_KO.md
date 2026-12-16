# P8 Delta Fix 계획

2026-12-16 KST · **계획 단계, 최종 실기기 수락 진입 NO-GO**. Daily와 Mealtime에서 OFF 뒤 대기하던 BGM 시작과 응원 중 iOS 세션 비활성화를 각각 0회로 만든다. 승인된 구현·검증 범위에서 CD-02 전환, RC 생성, 스토어 업로드·제출은 범위 밖이다.

## 1. 기준선과 승계 판정

[검증 보고서](P8_DELTA_VERIFICATION_REPORT_KO.md)와 [스냅샷](p8_delta_evidence/snapshot.json)의 검증 당시 HEAD는 `ed799be833d34a97b9381d510306373f43db3327`이다. 실제 시험 대상은 미커밋 변경을 포함한 트리 `a6659e25f2a12b274edd54fabdd4e638f0922003`이다. [GitHub main](https://github.com/moonkongv2/timey_rider/commit/aa69d6ef6a0bdef7aae74f14050a68c369957fb1) 조회 결과와 로컬 HEAD는 모두 `aa69d6ef6a0bdef7aae74f14050a68c369957fb1`이다. 이후 반영된 5개 커밋은 당시 구매·오디오 수정, 계획서, 보고서 및 증거를 기록했다. 신규 기능 변경은 없다.

[SHA256SUMS](p8_delta_evidence/SHA256SUMS) 73건을 확인했다. 스냅샷의 `files`는 이전 P8 후보 대비 누적 차이 목록이다. 각 경로의 `git show <main SHA>:<경로>` 원본 바이트를 SHA-256으로 비교하고, 당시 HEAD에서 현재까지의 전체 변경 경로를 별도로 대조했다.

| 비교 범위 | 결과 및 조치 |
| --- | --- |
| 스냅샷 58개 | 56개 일치. lib 35, iOS AppDelegate 1, test 15, integration_test 1로 **제품·테스트 52/52 일치**, 문서 4/4 일치. |
| 스냅샷 밖 기존 수정 | 당시 HEAD 이후 문서 외 변경 7개 모두 [working.patch](p8_delta_evidence/working.patch)의 해당 diff와 바이트 일치. 패치 자체도 `local_patch_sha256`과 일치한다. 이 중 누적 목록에서 빠진 구매 클라이언트·컨트롤러, mixing_audio_player, 구매 테스트 2개, p6d_layout_test는 [이전 후보](unification/p8_evidence/fix/result/result.json)의 SHA-256과 6/6 일치한다. 나머지 test/timer_end_alarm_service_test.dart는 BGM 실패 전파 검사가 추가된 Delta 해시와 일치한다. |
| D-ENV-01 | ios/Runner.xcodeproj/xcshareddata/xcschemes/Runner.xcscheme의 LaunchAction은 HEAD Debug, 당시 스냅샷과 현재 로컬 Profile이다. [시뮬레이터 Profile 실패](p8_delta_evidence/scheme-simulator.log)는 개발 환경으로 분리한다. 시뮬레이터는 Debug, 기기 계측은 별도 Profile로 실행한다. |
| macOS | macos/Podfile.lock은 HEAD에 없고 로컬 미추적본은 스냅샷과 일치한다. 모바일 의존성 영향 없음. 두 로컬 파일은 수정·복원·커밋하지 않는다. |

**기존 수정 반영 확인**. `89c6747`의 P8-IAP-1은 구매 시도와 이전 거래를 구분하고 식별 전 과거 취소·오류로 가드가 풀리지 않게 한다. 명시적인 구매창 취소는 구분한다. `c2362af`의 P8-AUDIO-1은 iOS 활성화 응답 후 요청·폐기를 다시 검사하고 유효 요청의 false는 실패로 전달해 native resume을 막는다. [과거 대조군](p8_delta_evidence/head-control.log)의 buy 2회·resume 1회는 수정 전 ed799be의 결과다. 일치하는 [검증본 실패 주입](p8_delta_evidence/host-old-probes.log)의 buy 1회·resume 0회와 [iOS 재시도](p8_delta_evidence/ios-channel.log) 근거를 승계한다.

수정 전에는 기존 analyze, 호스트 1,317건 통과·기존 skip 1건, preview 2건, 양 플랫폼 native core 각 62건, 프로세스 복구·레이아웃·채널의 검증된 범위를 승계한다. 두 오디오 Fail과 실기기 Not Tested도 그대로 유지한다. 전체 사전 재실행은 생략한다. 착수 시 main이 달라지면 위 SHA 이후 diff와 관련 호출부·테스트만 추가 분석하고 영향받은 판정만 다시 연다.

## 2. 제품 수정 전 실패 고정

현재 main SHA의 깨끗한 격리본에서 의존성을 준비하고 [재현 diff](p8_delta_evidence/review-probes.diff), [큐 하네스 보정](p8_delta_evidence/review-queued-retry.diff) 순으로 각 원본을 복제해 새 이름에 적용한다. [원장](p8_delta_evidence/review-commands.jsonl)의 완료된 두 실행만 사용한다. 최초 통합 실행은 대기 중 중단되어 판정에서 제외한다.

```sh
flutter test --no-pub --reporter expanded --name 'DELTA probe' test/shared/delta_queued_retry_test.dart
flutter test --no-pub --reporter expanded --name 'DELTA probe audible cue' test/delta_voice_test.dart test/features/mealtime/delta_voice_test.dart
```

| 결함 | 양 모드에서 고정할 순서 | 기존 관찰과 수정 후 기준 |
| --- | --- | --- |
| [D-AUDIO-01](p8_delta_evidence/review-queued-retry.log) | 실제 통합 세션과 SQLite로 OFF 기준 횟수를 잡고 앞선 presentation 명령을 Completer로 막는다. ON을 큐에 넣고 다시 OFF를 저장한다. settleShared로 같은 키의 effectiveConfig 반영과 시작 횟수 불변을 확인한 뒤 finally에서 큐를 풀고 pump·drain한다. | 양쪽 모두 OFF 후 시작 증가량 1, 최종 playing=false. 수정 후 증가량 0과 최종 false를 모두 요구한다. |
| [D-AUDIO-02](p8_delta_evidence/review-voice.log) | 예약·로딩이 끝난 음성의 isPlaying=true를 유지한다. iOS 재활성화 성공 응답을 지연하고 Daily는 lifecycle 전환, Mealtime은 새 interruption began 이후 응답을 돌려준다. | 양쪽 모두 비활성화 요청 [1]. 수정 후 요청 목록이 비어야 한다. ID 상수 대신 실제 발급 ID와 호출 순서를 기록한다. |

각 명령에서 양 모드 2건씩 같은 assertion 실패와 종료 1을 확인한다. 시간 초과·컴파일 오류·미실행은 재현으로 인정하지 않는다. 다르면 SHA, fixture, 이벤트 순서와 실패 지점부터 대조한다. 원본 증거는 보존하고 복제본 전체를 커밋하지 않는다. 신규 사례만 기존 테스트에 옮긴 뒤 제품 수정 전 동일 실패를 다시 확인한다.

## 3. D-AUDIO-01 · 큐에서 시작 직전 재판정

[수명 관리](../lib/shared/audio/timer_bgm_lifecycle_coordinator.dart)의 `_transitionTo`는 완료 시 요청을 비교한다. [SessionAudioLease](../lib/shared/session/session_audio_lease.dart)의 시작 콜백은 이미 등록됐고 [공유 큐](../lib/shared/session/active_session_coordinator.dart)의 `presentationAudio`는 lease·폐기·전경만 확인한다. 따라서 OFF에 따른 후속 stop이 앞선 시작을 막지 못한다.

1. playing 요청 등록 시 요청 객체와 `_bgmSyncGeneration`을 캡처한다. 동일 pending 요청, 세대 일치, 생존, 최신 `readConditions()`의 BGM 허용·주행 상태와 기존 lifecycle·중단·외부 음악 양보 조건을 확인하는 동기 판정을 시작 콜백에 전달한다. 등록 당시 bool을 저장하지 않는다.
2. 양 화면에서 단독 서비스는 호출 직전, 통합은 lease의 BGM 전용 시작 경로에서 `_audioCommands.then` 내부의 실제 `audio.startOrResumeBgm()` 직전에 같은 판정을 실행한다. 기존 lease·전경 검사와 함께 현재 세션 키·세대·running·만료 여부와 커밋된 유효 설정도 확인한다. 화면 리스너가 늦어도 OFF를 놓치지 않는다. 검사와 호출 사이에 await를 넣지 않고 큐 안에서 같은 큐나 DB 저장을 기다리지 않는다.
3. 실행 결과는 시작 성공·무효화·실제 예외로 구별한다. 예를 들어 BGM 전용 경로에서 started/skipped를 반환하고 기존 propagateFailure로 플레이어 예외를 전달한다. lease 상실 등 실행 거부도 정상 무효화로 분기한다. 공유 큐 전체의 오류 처리나 다른 음원 인터페이스는 바꾸지 않는다.
4. 완료 시에도 현재 요청만 pending을 정리하고 유효한 성공만 playing으로 확정한다. 무효화는 실패 기록·재시도 억제의 원인으로 쓰지 않는다. 새 세대가 대기한 경우 최신 조건만 다시 동기화한다. 실제 실패는 기존 동일 세대 tick 재시도 억제와 다음 유효 전환의 재시도를 유지한다. 이미 시작한 작업은 기존 pause/stop 순서를 지키고 늦은 완료가 새 요청을 덮지 않게 한다.
5. OFF→ON→OFF, ON→OFF→ON, pause/resume, inactive·hidden·복귀, 중단, 폐기·만료·모드 교체를 큐 해제 전후로 나눠 검증한다. 마지막 ON이면 최신 허용 요청만 1회, 나머지 무효 요청은 각각 0회여야 한다. Android inactive에서 이미 재생 중인 BGM 유지 정책은 보존한다. BGM 취소를 위해 stopAll, 효과음 정지, 알람 해제, 큐 비우기를 사용하지 않는다.

## 4. D-AUDIO-02 · iOS 보상 비활성화 보호

[Daily](../lib/screens/timer_screen.dart)와 [Mealtime](../lib/features/mealtime/screens/timer_screen.dart)의 `_canDeactivateAudioSessionSafely()`에 `_motivationAudioService.isPlaying`이면 false를 추가한다. 기존 예약 타이머·재생 준비 플래그가 해제된 뒤에도 실제 재생은 계속될 수 있다. 조용한 상태 조회용 비동기 함수를 보상 큐에서 다시 호출하지 않는다.

- `_scheduleCompensationDeactivation`의 예약 시점과 `runDeactivation`의 실행 직전 검사를 모두 유지한다. 통합은 serializeCompensation과 presentationAudio, 단독은 _lastBgmCommand 뒤에서 최신 값을 읽는다. 대기 중 음원이 시작되거나 소유자가 바뀌면 플랫폼 호출 없이 폐기한다. 나중에 무조건 재전송하지 않는다.
- 현재 화면·lease, 미폐기, BGM pending/playing 없음, 성공했던 activation ID가 여전히 최신인지 확인한다. BGM 세대가 낡아도 해당 ID가 최신이고 유휴라면 보상 1회가 필요하다. 새 BGM 또는 독립 플레이어가 발급한 더 큰 ID는 구분한다. coordinator의 _latestActivationId는 로컬이므로 [공유 모니터](../lib/shared/audio/audio_interruption_monitor.dart)의 최신 발급 ID와 대조할 필요가 있는 경로는 읽기 전용 판정으로 보완한다. 확인용 ID를 새로 발급하지 않는다.
- [Swift](../ios/Runner/AppDelegate.swift)의 더 큰 ID만 활성화, 양수인 최신 일치 ID만 비활성화하는 최종 방어와 인스턴스 간 단조 증가를 유지한다. 활성화 false·오류에 대한 보상과 resume은 0회다. 늦은 성공으로 화면이나 재생을 되살리지 않는다.
- 양 모드의 도착·완료, 로컬 알람 요청·pending, root 미확인 알람·arrived, 출발·로딩·종료 효과음 보호를 유지한다. 마커 명령 종료 후 잔향과 동기부여 영상의 실제 오디오 점유를 별도 시험한다. 기존 재생 신호와 공유 ID가 보호하지 못하는 구간만 해당 소유 조건을 보강한다. Android SoundPool의 3초 보호를 iOS 전체 음원에 확대하거나 영상 경로 존재만으로 영구 차단하지 않는다.

## 5. 수정 후 검증과 수락 기준

- **정식 테스트**. test/shared/global_session_widget_test.dart에 양 모드 큐 재현을, test/timer_session_audio_test.dart와 test/features/mealtime/timer_audio_lifecycle_test.dart에 음성 재현을 추가한다. test/shared/timer_bgm_lifecycle_coordinator_test.dart에서 요청 무효화와 예외를 분리한다. 단독 양 모드와 통합 양 모드 모두에서 활성 요청 성공 및 안전한 유휴 보상도 검증한다.
- **중간 호출 계측**. 설정 커밋, 요청 세대·키, 큐 진입·해제, start/resume, stop, activation·deactivation ID를 순서대로 기록한다. 통합 보상 큐를 막고 예약 후 음성·알람·마커·동기부여 미디어·새 활성화·새 lease를 각각 끼워 넣는다. 보호 구간의 비활성화, 이전 BGM 시작, 독립 음원 강제 정지, 폐기 후 재생은 각각 0회다. 정상 효과음과 알람은 예정대로 실행되고 후속 큐가 진행해야 한다. 실제 실패 뒤 같은 세대 반복 0회와 다음 허용 재시도 성공을 확인한다.
- **상태 보존**. 이전 거래 취소·오류 시 buy 총 1회, 명시 취소 후 재진입, 구매 복원·권한 선저장 후 ack·단일 구독을 확인한다. SQLite 기본값과 동일 키 running/paused 설정은 함께 커밋 또는 롤백하며 다른 모드와 새 세션에 누출되지 않아야 한다. 저장 후 reload 실패, 프로세스 복구, 도착과 설정 저장 순서, 알람 ack 후 재시작 0회, 완료 재시도 시 스티커·기록·잔액 1회 반영을 보존한다.

수정별로 해당 사례를 먼저 실행하고 합친 후보에서 다음 순서로 실행한다. 재현용 복제 파일은 전체 테스트 집계에서 제외한다.

```sh
flutter test test/shared/timer_bgm_lifecycle_coordinator_test.dart test/shared/global_session_widget_test.dart test/timer_session_audio_test.dart test/features/mealtime/timer_audio_lifecycle_test.dart
flutter test test/shared/audio_interruption_monitor_test.dart test/timer_end_alarm_service_test.dart test/features/mealtime/timer_end_alarm_service_test.dart test/shared/global_session_test.dart test/shared/purchase_integrity_test.dart test/iap_purchase_client_test.dart
flutter analyze
flutter test --reporter json
flutter test --dart-define=ENABLE_UNIFICATION_PREVIEW=true test/unification_preview_bootstrap_test.dart test/app_feature_flags_test.dart
git diff --check
```

[호스트 원장](p8_delta_evidence/host-commands.jsonl)의 기존 실패 주입 중 구매·활성화 사례와 [채널 probe](p8_delta_evidence/channel_probe.dart.txt)의 iOS ID 거절·재시도 및 Android 조회를 영향 경로에서 재확인한다. 세션 저장·알람 순서에 영향이 생기면 [기존 실행표](p8_delta_evidence/verification.json)의 해당 플랫폼·모드 프로세스 경계만 추가 실행한다. 변경 없는 레이아웃·에셋 전체 반복은 생략한다.

[기존 이벤트](p8_delta_evidence/host-full.jsonl)와 suite·이름·결과·중복 횟수를 비교하고 fixture와 assertion diff를 검토한다. **기존 테스트 삭제, assertion 약화, 신규 skip 금지**. 기존 성공 1,317건 유지와 신규 사례 전부 통과, 기존 bootstrap skip 1건만 유지, opt-in 2건 통과, 분석 이슈·테스트 실패 0건을 요구한다. 후보 SHA·명령·환경·종료 코드·전후 호출 기록을 남긴다. 실패나 미실행은 원인과 영향 범위를 적고 수락을 보류한다.

## 6. 실기기 연결과 종료 조건

[기존 체크리스트](P8_DELTA_MANUAL_CHECKLIST_KO.md)를 그대로 사용한다. 수정 검토와 위 자동 검증 통과 후 최종 실기기 수락에 진입한다. 이전까지는 진단만 가능하다. 호출 로그와 실제 가청 결과를 별도로 기록한다.

| 항목 | 확인할 흐름 |
| --- | --- |
| D-AUDIO-01 · D1/D3/D4/D5 | 양 OS·양 모드에서 설정 저장과 빠른 ON/OFF, pause·복원, 외부 음악 양보, 통화·잠금, Android 시스템 UI 왕복. OFF 뒤 시작 0회와 순간 재출력 없음을 녹음·시각으로 대조한다. |
| D-AUDIO-02 · D2/D4/D6 | iOS 양 모드에서 응원 중 재활성화와 중단·화면 전환·만료를 겹친다. OS 중단과 앱 비활성화를 구분하고 무음 스위치, 종료 알람·ack, 보상 중복 여부를 확인한다. D2/D4는 Android도 유지한다. |
| D7/D8/D9 | 구매창 취소·재진입과 pending 보호, 5언어·큰 글자·화면 읽기·iPad 분할, 기본 영상 OFF와 별도 미디어 ON의 전환·decoder 회수 및 독립 음향을 확인한다. |
| D10 조건부 | Siri/VoIP, Bluetooth·유선, 멀티윈도우, OEM 차이 또는 선행 실패가 있는 조합만 재현한다. |
| A07-1~4 필수 | 같은 실기기 Profile에서 cold S0, 60분 자연 만료와 프레임 정지, 100회 전환 전·50·100회 자원 보유, 이력 1천·1만 건 저장 응답과 잔액·행 수를 측정한다. 호스트 수치로 대체하지 않는다. |

두 결함의 양 모드 수정 전 실패와 수정 후 통과가 연결되고 금지 호출이 모두 0회일 때 자동 분기를 닫는다. D1~D9, 해당 D10 및 A07 수락 전까지 P8 전체 완료는 보류한다. 이 계획으로 CD-02나 RC·스토어 단계가 승인되지 않는다.


## 7. 승인 후 보완 조건

- 공유 큐가 서비스 완료를 기다리는 동안 뒤의 stop은 아직 서비스에 도달하지 못한다. 기존 request ID만으로 차단할 수 없는 준비·소스 로딩·iOS 활성화 대기 구간은 시작 시 전달한 같은 판정으로 resume 직전까지 보호한다. 이미 전달한 네이티브 호출에는 기존 정지 순서를 유지한다.
- ID 발급, Swift에 보낸 요청, 성공 응답을 구분한다. 발급만으로 유휴 보상을 막지 않는다. Swift는 더 큰 ID를 수락한 뒤 활성화가 실패해도 이전 ID로 돌아가지 않는다. 성공했던 요청만 보상 후보이며 대기 중 더 큰 요청이 제출되면 과거 보상을 전송하지 않는다. 실패·역순 응답·재시도 및 음원 점유를 시험한다.
- 자동 검증 뒤 agy-code-review-loop 1회로 독립 검토한다. 실행 불가 시 이유를 남기고 별도 읽기 전용 리뷰어를 사용한다. 지적은 실제 결함·잠재 위험·의도된 정책으로 분류하고 수정 후 영향 검증을 반복한다.
- 커밋을 고정하고 별도 clean checkout에서 제품·테스트 지문 및 전체 분석·회귀 이벤트를 대조한다. 실제 기기와 P8 전체 판정은 자동 통과와 분리한다.
