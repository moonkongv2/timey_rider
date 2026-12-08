# 타이머 BGM Lifecycle 재생 정책 점검 및 개선 계획

## 1. 배경, 요구사항 및 확정 정책

### 1.1 배경 및 목표

타이머 실행 중 알림센터, 제어센터 등 일시적인 시스템 UI가 표시되면 앱이 `AppLifecycleState.inactive` 상태로 전환된다. 현재 구현은 `inactive`를 실제 백그라운드 전환(`hidden`, `paused`, `detached`)과 동일하게 처리하여 BGM이 불필요하게 일시 정지되고, 시스템 UI를 닫을 때 다시 재개된다.

### 1.2 확정 정책

- **적용 범위**: Daily Activity Timer([`lib/screens/timer_screen.dart`](../lib/screens/timer_screen.dart))와 Mealtime Timer([`lib/features/mealtime/screens/timer_screen.dart`](../lib/features/mealtime/screens/timer_screen.dart)) **양쪽 모두에 동일한 BGM Lifecycle 정책을 적용**한다.
- **`inactive` 정책**: 알림센터·제어센터 등 일시적인 시스템 UI 표시로 `inactive`로 전환될 때는 **기존 BGM 재생 상태를 유지**한다(이미 재생 중이면 유지, 재생 중이 아니었으면 시작하지 않음).
  - **앱 스위처 진입 시 `inactive` 허용**: 포그라운드에서 앱 스위처 진입만으로 `inactive` 상태가 발생하는 경우에도 기존 BGM 재생 유지를 허용한다. 알림센터·제어센터와 앱 스위처의 `inactive`를 구분하기 위한 **별도 네이티브 구현은 추가하지 않는다.**
- **실제 백그라운드 정책**: `hidden`, `paused`, `detached` 전환 시에는 **기존 BGM 일시 정지 정책을 유지**한다.
- **앱 복귀(`resumed`) 정책**: 타이머 상태(`running`), BGM 설정(`soundEnabled`), 프리뷰/종료주행/완료 여부, 오디오 인터럽트 상태를 모두 확인하여 **필요한 경우에만 기존 위치에서 재생을 재개**한다.
- **타 앱 미디어 재생 중 복귀 정책(안 A 채택)**: 다른 앱의 미디어가 재생 중인 경우에는 **BGM 자동 재개를 보류**한다. 단, 플랫폼별 OS API 제약에 따른 감지 가능 범위와 한계를 본 문서에 명시한다.
- **회귀 방지 및 기존 정책 유지**:
  - BGM 중복 재생, 불필요한 처음부터 재시작, 오디오 인터럽트 처리 회귀가 발생하지 않도록 한다.
  - 기존 **타이머 종료 알람, 도착 모달, 프리뷰 오디오, 동기부여 음성, 타이머 세션, DB, 복구 로직, 오디오 소유권(`SessionAudioLease` / `ActiveSessionCoordinator`) 정책은 변경하지 않는다.**
  - **외부 의존성 추가 및 백그라운드 오디오 권한(`UIBackgroundModes: audio` 등) 추가를 금지**한다.

---

## 2. 현재 구현 분석 및 플랫폼별 기술 검토

### 2.1 현재 코드의 직접 원인

1. **Daily Activity Timer** — [`lib/screens/timer_screen.dart`](../lib/screens/timer_screen.dart)
   - `didChangeAppLifecycleState`: `inactive`, `hidden`, `paused`, `detached`를 하나의 분기로 묶어 `_isAppResumed = false`로 설정하고 `_syncTimerBgm()`을 호출한다.
   - `_timerBgmTarget()`: `!_isAppResumed`일 때 `_TimerBgmTarget.paused`를 반환하여 즉시 `pauseBgm()`을 호출한다.
2. **Mealtime Timer** — [`lib/features/mealtime/screens/timer_screen.dart`](../lib/features/mealtime/screens/timer_screen.dart)
   - `didChangeAppLifecycleState`: `inactive`, `hidden`, `paused`, `detached`를 하나의 분기로 묶어 `_isAppBackgrounded = true`로 설정하고 `_syncTimerAudioWithState()`를 호출한다.
   - `_shouldPlayTimerBgm`: `!_isAppBackgrounded`가 조건에 포함되어 즉시 `pauseBgm()`을 호출한다.

### 2.2 비-BGM 동작 및 기존 테스트와의 분리 필요성

- [`test/timer_end_alarm_test.dart`](../test/timer_end_alarm_test.dart) 및 [`test/features/mealtime/timer_end_alarm_test.dart`](../test/features/mealtime/timer_end_alarm_test.dart)는 **타이머 종료 알람과 도착 모달이 `inactive`에서 정지·보류**됨을 명시적으로 검증한다.
- [`lib/app.dart`](../lib/app.dart)는 `_sharedController?.setForeground(state == AppLifecycleState.resumed)`로 통합 세션 포그라운드 여부를 관리한다.
- 따라서 기존 `_isAppResumed` / `_isAppBackgrounded` / `ActiveSessionCoordinator._foreground`의 의미는 유지하고, **BGM 전용 Lifecycle 상태만 분리**한다.

### 2.3 `audioplayers: ^6.7.0` 플러그인 실제 구현 분석

양쪽 [`lib/services/timer_audio_service.dart`](../lib/services/timer_audio_service.dart) 및 [`lib/features/mealtime/services/timer_audio_service.dart`](../lib/features/mealtime/services/timer_audio_service.dart)는 `AudioContextConfig(focus: AudioContextConfigFocus.gain, respectSilence: false)`를 사용한다.

#### iOS (`audioplayers_darwin 6.4.0`)
- 설정: `AVAudioSession.Category.playback`, `options: []`. [`ios/Runner/Info.plist`](../ios/Runner/Info.plist)에 `UIBackgroundModes: audio` 없음(유지).
- 실제 플러그인 소스 확인 결과(`AudioplayersDarwinPlugin.swift`, `WrappedMediaPlayer.swift`, `AudioContext.swift`):
  - `AVAudioSession.interruptionNotification` 옵저버가 **전혀 구현되어 있지 않음**.
  - `WrappedMediaPlayer.resume()`이 `AVAudioSession.setActive(true)`를 재호출하지 않음.
  - OS 인터럽트(전화, Siri, 시스템 알람 등)가 `inactive → resumed` 경로로 발생하면 OS가 `AVPlayer`를 멈추지만, 네이티브 `WrappedMediaPlayer.isPlaying`과 Dart `_bgmPlaying`이 모두 `true`로 남아 **복귀 후 영구 무음 회귀**가 발생할 수 있음.
- **타 앱 미디어 감지 가능 여부 및 주의점**:
  - `AVAudioSession.sharedInstance().isOtherAudioPlaying` 및 `secondaryAudioShouldBeSilencedHint`는 iOS 공식 API로 다른 앱의 오디오 활성 여부를 조회할 수 있다.
  - 단, 두 값이 모두 `false`라 하더라도 통화/시스템 오디오 점유 등 **인터럽트가 실제로 종료되었다고 확정할 수 없으므로**, 인터럽트 종료 **추정**과 실제 `AVAudioSession.setActive(true)` **활성화 성공**을 반드시 구분한다(3.2장 참조).

#### Android (`audioplayers_android 5.2.1`)
- 설정: `USAGE_MEDIA`, `AUDIOFOCUS_GAIN`, `stayAwake: false`. [`android/app/src/main/AndroidManifest.xml`](../android/app/src/main/AndroidManifest.xml)에 백그라운드 오디오 권한 없음(유지).
- 실제 플러그인 소스 확인 결과(`AudioplayersPlugin.kt`, `WrappedPlayer.kt`, `FocusManager.kt`, `MediaPlayerWrapper.kt`):
  - `FocusManager`가 `AUDIOFOCUS_LOSS_TRANSIENT`(전화·알람·음성 안내 등) 시 `player?.pause()`를 호출하고 `playing = true`를 유지했다가, `AUDIOFOCUS_GAIN` 수신 시 자동으로 `player?.start()`를 호출한다.
  - `AUDIOFOCUS_LOSS`(영구 손실: 알림창/다른 앱에서 미디어 재생 시작 등) 시 `WrappedPlayer.pause()`를 호출해 네이티브 `playing = false`로 바꾸지만, **Dart로 상태 변경 이벤트를 전송하지 않는다**(플러그인 이벤트 채널에는 `prepared`, `duration`, `complete`, `seekComplete`, `log`만 존재).
  - `AudioplayersPlugin.players`는 `private`이며 MethodChannel에 `isPlaying` 조회나 AudioFocus 상태 조회 API가 노출되어 있지 않다.
- **Android에서 정확한 상태 확인 가능 여부 재조사 및 한계**:
  1. **자체 BGM 플레이어 실제 재생 상태(`MediaPlayer.isPlaying` / `WrappedPlayer.playing`)**: 외부 의존성 추가나 `audioplayers_android` 포크 없이는 **직접 조회 불가**.
  2. **AudioFocus 보유 여부**: Android `AudioManager`에 읽기 전용 AudioFocus 상태 getter가 없다. 앱(`MainActivity`)이 별도 `requestAudioFocus()`를 호출하면 `audioplayers`의 `FocusManager`로부터 스스로 포커스를 빼앗는 충돌이 발생하므로 **중복 AudioFocus 요청 금지**.
  3. **API 26+ `AudioManager.activePlaybackConfigurations` / `AudioPlaybackCallback`**: 비시스템 일반 앱(`MODIFY_AUDIO_ROUTING` 권한 없음)에게는 다른 앱의 UID/PID/패키지 식별자와 `playerState`가 Android 보안 정책상 비공개(`@SystemApi`)이므로, 활성 `USAGE_MEDIA` 스트림이 자기 앱인지 타 앱인지 확정 구분할 수 없다.
  4. **`AudioManager.isMusicActive`의 한계**: 시스템 전체(모든 앱 + 앱 내 모든 플레이어)의 음악 스트림 활성 여부만 반환하므로 **자체 BGM 플레이어의 재생 상태나 AudioFocus 상태를 확정하는 근거로 절대 사용하지 않는다.**
     - 예외적·제한적 보조 활용 가능 범위: **우리 앱이 BGM을 이미 `pauseBgm()`으로 명시 일시 정지해 둔 상태(예: `hidden`/`paused`에서 `resumed`로 복귀하는 직전)이며 앱 내 다른 미디어 오디오(알람/프리뷰 등)도 재생 중이 아닐 때**, `isMusicActive == true`는 "타 앱 미디어가 현재 재생 중임"을 추정하는 **보조 신호(안 A 구현용)**로만 제한적으로 검토할 수 있다. 반대로 `inactive`로 BGM을 유지 중인 상태에서는 자기 BGM과 타 앱을 구분할 수 없으므로 사용하지 않는다.
  5. **Android에서 확정 조회 가능한 읽기 전용 상태**: `AudioManager.mode`(`MODE_IN_CALL`, `MODE_IN_COMMUNICATION`, `MODE_RINGTONE`)로 통화/VoIP/벨소리 인터럽트 활성 여부는 권한 없이 정확하게 조회 가능하다.
- **Android 한계에 대한 현실적 대안 정리**:
  - `AUDIOFOCUS_LOSS_TRANSIENT`는 `audioplayers_android` 자체 `FocusManager`에 위임한다.
  - `AUDIOFOCUS_LOSS`(알림창 등에서 타 앱 음악을 켰다가 끄고 `inactive → resumed`로 복귀하는 특수 케이스)로 인한 Dart–네이티브 상태 불일치는 플러그인 구조상 완전한 자동 감지가 불가능하므로, Phase 2 실기기 검증으로 실제 재현 빈도와 영향을 먼저 측정한다.
  - 완전한 네이티브 포커스 이벤트 수신(`onFocusLoss` / `isPlaying`)은 `audioplayers` 플러그인 수정 또는 플레이어 엔진 교체가 필요한 범위이므로 본 작업(최소 변경·외부 의존성 금지)의 범위 밖 한계로 명시한다.

### 2.4 플랫폼별 네이티브 브리지 필요성 재평가

| 플랫폼 | 네이티브 브리지 필요성 | 판단 근거 | 적용 원칙 |
|---|---|---|---|
| **iOS** | **높음 (Phase 2 검증 후 Phase 3 도입 예정)** | `audioplayers_darwin 6.4.0`에 `AVAudioSession.interruptionNotification` 관찰 및 `resume()` 시 `setActive(true)` 재활성화가 코드상 부재하며, `isOtherAudioPlaying` 공식 API로 안 A(타 앱 미디어 보류)도 지원 가능. | `AppDelegate.swift`(+ 소형 헬퍼)에 관찰·조회·세션 활성화/보상 비활성화 전용 최소 채널만 추가 (`Info.plist` 무변경). 앱 스위처 구분용 네이티브 구현은 추가하지 않음. |
| **Android** | **조건부/선택적 (Phase 2 실기기 검증 후 최소 도입 여부 결정)** | `audioplayers_android 5.2.1`의 `FocusManager`가 일시적 포커스 손실을 자체 처리하며, 자체 플레이어/AudioFocus 상태를 직접 조회할 공식 API가 없음. | Phase 1에서는 브리지 없이 배포·검증. Phase 2 실기기 검증에서 (1) 통화/VoIP 중 복귀 재개 억제(`AudioManager.mode`) 또는 (2) 백그라운드(`paused`) 복귀 시 타 앱 미디어 보류(제한적 `isMusicActive` 보조 신호)가 실제로 필요할 때만 읽기 전용 최소 채널을 추가. |

---

## 3. 핵심 상세 설계

### 3.1 BGM Lifecycle 상태 머신 (양쪽 `TimerScreen` 공통)

기존 `_isAppResumed` / `_isAppBackgrounded`는 그대로 유지하고, BGM 전용 상태 3가지를 둔다.

1. `_isBgmBackgrounded` (실제 백그라운드 정지 여부)
   - `initState`: `lifecycle != null && lifecycle != AppLifecycleState.resumed`
   - `AppLifecycleState.resumed`: `false`
   - `AppLifecycleState.inactive`: **직전 값 유지 (변경하지 않음)**
   - `AppLifecycleState.hidden` / `paused` / `detached`: `true`
2. `_isBgmInterrupted` (오디오 인터럽트 진행 중 여부, Phase 3)
   - 인터럽트 시작(`.began` 또는 통화 활성 확인) 시 `true`
   - 인터럽트 해제 확정 시 `false` (iOS `.ended` 누락 경로에서는 `setActive(true)` 성공으로만 확정)
3. `_bgmAutoResumeSuppressed` (안 A: 타 앱 미디어 점유 또는 `shouldResume == false`로 인한 자동 재개 보류, Phase 3)
   - `interruptionEnded(shouldResume: false)` 또는 복귀 시 타 앱 미디어 재생 중 감지 시 `true`
   - 사용자 명시적 조작(사운드 토글 OFF→ON, 일시정지→재개) 시 즉시 `false`
   - 타 앱 미디어가 멈춘 뒤 새로운 백그라운드→포그라운드 복귀(`resumed`) 시 `false`

#### BGM 재생 허용 조건
- 타이머 상태가 `running`이고, `soundEnabled == true`, 프리뷰/종료주행/완료/폐기 중이 아니며, `!_isBgmInterrupted && !_bgmAutoResumeSuppressed`일 때:
  - `resumed` 상태이면 `playing` 허용.
  - `inactive` 상태이면 **`!_isBgmBackgrounded`이고 직전 BGM 상태가 이미 `playing`이었을 때만** `playing` 유지.
  - 그 외(`hidden`/`paused`/`detached`, 백그라운드에서 복귀 중인 `inactive`, 초기 `inactive` 마운트, 프리뷰 종료 직후 `inactive`)에는 `paused` 유지.

#### 시나리오별 기대 동작

| 시나리오 | Lifecycle / 이벤트 흐름 | BGM 동작 |
|---|---|---|
| 실행 중 알림센터·제어센터 열기/닫기 | `resumed` → `inactive` → `resumed` | `inactive`에서 `pauseBgm()` 미호출(재생 유지). `resumed`에서 이미 `playing`이므로 `startOrResumeBgm()` 중복 호출 없음. |
| 실행 중 앱 스위처 진입만으로 `inactive` 발생 | `resumed` → `inactive` (→ `resumed`) | 기존 BGM 재생 유지 허용(별도 네이티브 구분 구현 없음). 이후 다른 앱 이동·홈 이동으로 `hidden`/`paused` 전환 시 즉시 일시 정지. |
| 실행 중 홈 이동·앱 전환·화면 잠금 | `resumed` → `inactive` → `hidden` → `paused` | `inactive`에서 유지, `hidden`에서 `pauseBgm()` 1회 호출, `paused`에서 중복 호출 없음. |
| 백그라운드에서 앱 스위처 경유 복귀 | `paused` → `hidden` → `inactive` → `resumed` | 복귀 중 `inactive`는 `_isBgmBackgrounded == true` 유지(조기 재생 방지). `resumed`에서 시계 동기화·인터럽트 확인 후 조건 충족 시에만 `startOrResumeBgm()` 1회 호출. |
| 알림센터 표시(`inactive`) 중 타이머 만료 | `resumed` → `inactive` → (만료 `arrived`) → `resumed` | `inactive` 중 만료 시 즉시 `stopBgm()` 호출(종료 알람은 기존 정책대로 `resumed`까지 보류). `resumed` 시 BGM 재개 안 함 & 종료 알람 시작. |
| 백그라운드 중 타이머 만료 후 복귀 | `paused` → (만료) → `resumed` | `refreshFromClock()`으로 `arrived` 전환 → `stopBgm()` 호출(재개 안 함). |
| 사용자 일시정지 / 사운드 OFF 상태 왕복 | `inactive` / `paused` → `resumed` | 일시정지/정지 유지(재개 안 함). |
| 초기 `inactive` 마운트 / `inactive` 중 프리뷰 종료 | `inactive` → `resumed` | 직전 BGM이 `playing`이 아니므로 `inactive` 중 신규 시작 보류 → `resumed` 시 시작. |

### 3.2 iOS 인터럽트 예외 처리 및 복구 정책 (Phase 3)

1. **`interruptionBegan` 수신 시**:
   - `_isBgmInterrupted = true`로 설정하고 `_syncTimerBgm()`을 통해 기존 `pauseBgm()`을 호출한다.
   - 이를 통해 `TimerScreen` 타겟, `SessionAudioLease`, `AudioplayersTimerAudioService._bgmPlaying`, 네이티브 `WrappedMediaPlayer.isPlaying`이 모두 `paused`로 일관되게 동기화되며 `_bgmSourceLoaded` / `_bgmPrepared`는 유지되어 재개 시 처음부터 다시 시작하지 않는다.
2. **`resumed` 자동 재개 시 타 앱 미디어 선행 확인 (안 A 공통 게이트) 및 `interruptionEnded` 누락 처리 (종료 추정과 활성화 성공 구분)**:
   - **모든 일시 정지된 BGM의 자동 재개 경로**(예: 일반 `hidden`/`paused → resumed`에서 `_isBgmInterrupted == false`인 경우 포함)에서 `startOrResumeBgm()` 호출 전에 반드시 네이티브 `queryState()`로 최신 `isOtherAudioPlaying` 및 `secondaryAudioShouldBeSilencedHint`를 조회한다. BGM이 이미 일시 정지된 상태에서 사용자가 다른 앱 미디어를 재생한 경우 iOS가 `interruptionBegan`을 보내지 않을 수 있으므로, `_isBgmInterrupted == false`여도 이 선행 확인을 생략하지 않는다.
   - `interruptionEnded`가 누락된 경우에도 `.ended` 이벤트만 기다리며 영구 고착시키지 않되, **`isOtherAudioPlaying == false` 및 `secondaryAudioShouldBeSilencedHint == false`라는 사실만으로 인터럽트 종료를 확정(`_isBgmInterrupted = false`)하지 않는다.**
   - **`resumed` 복귀 시 2단계 검증**:
     1. **1단계 — 타 앱 점유 확인 및 종료 추정 (`queryState`)**:
        - `isOtherAudioPlaying == true` 또는 `secondaryAudioShouldBeSilencedHint == true`이면 타 앱 오디오 점유 상태로 판단하여 `_bgmAutoResumeSuppressed = true`로 자동 재개를 보류한다(안 A).
        - 두 값이 모두 `false`이면:
          - `_isBgmInterrupted == false`인 일반 백그라운드 복귀라면 타 앱 미점유가 확인되었으므로 조건 충족 시 `startOrResumeBgm()`으로 재개한다.
          - `_isBgmInterrupted == true`인 인터럽트 복구 경로라면 **"재개 시도 가능(인터럽트 종료 추정)"**으로만 판단하고 아직 `_isBgmInterrupted`를 해제하지 않는다.
     2. **2단계 — 인터럽트 복구 시 세션 활성화로 종료 확정 (`reactivateAudioSession`)**:
        - 타이머가 여전히 `running`이고 `soundEnabled == true` 등 모든 재생 조건을 충족할 때만 네이티브 `AVAudioSession.sharedInstance().setActive(true)`를 시도한다.
        - **`setActive(true)`가 성공한 경우에만** 인터럽트 종료를 확정(`_isBgmInterrupted = false`)하고 `startOrResumeBgm()`으로 재개한다.
        - **`setActive(true)`가 실패한 경우** 인터럽트가 아직 해소되지 않았거나 시스템이 세션을 허용하지 않는 상태이므로 `_isBgmInterrupted = true` 및 BGM `paused` 상태를 그대로 유지한다.
3. **`interruptionEnded(shouldResume: false)` 처리 및 복구**:
   - Apple `AVAudioSession` 가이드라인에 따라 즉시 자동 재개하지 않고 `_isBgmInterrupted = false`, `_bgmAutoResumeSuppressed = true`로 `paused` 상태를 유지한다.
   - **사용자 탈출 경로(영구 무음 방지)**:
     - 사용자가 타이머 화면에서 **일시정지→재개** 또는 **사운드 토글 OFF→ON**을 수행하면 `_bgmAutoResumeSuppressed = false`로 해제하고 세션 활성화 성공 시 BGM을 재개한다.
     - 이후 앱이 **새로 백그라운드→포그라운드(`paused → resumed`)**로 재진입했을 때 타 앱 오디오가 비활성이고 세션 활성화에 성공하면 보류를 해제하고 정상 재개한다.
4. **오디오 세션 재활성화(`AVAudioSession.setActive(true)`) 실패 시 처리 및 복구**:
   - `setActive(true)`가 실패(예: `AVAudioSessionErrorCodeCannotInterruptOthers`)하면 `false`를 반환하며, Dart는 `startOrResumeBgm()`을 호출하지 않고 **`_lastTimerBgmTarget` / `_timerBgmState`를 `paused`로 유지**한다(낙관적 `playing` 전환 및 무한 재시도 루프 금지).
   - 상태가 `paused`로 유지되므로 **다음 유효 이벤트(다음 `resumed`, 후속 `interruptionEnded`, 사용자 일시정지→재개 또는 사운드 토글)**에서 자연스럽게 재시도된다.

> 참고: `AVAudioSession.mediaServicesWereResetNotification` 대응은 이번 필수 구현 범위에서 제외하고 6장의 별도 개선 후보로 관리한다.

### 3.3 비동기 Race Condition 차단 및 세션 활성화 부수 효과 처리

Lifecycle 전환, 인터럽트 스트림 이벤트, 비동기 `queryState()` / `reactivateAudioSession()`, 오디오 명령 실행 간 경합을 아래 5단계 방어로 차단한다.

1. **실제 BGM 재생 조건 변경 시에만 갱신되는 세대 토큰 (`int _bgmSyncGeneration = 0`)**:
   - **매초/매 프레임 발생하는 타이머 tick(`_handleTimerChanged()`의 단순 경과 시간/진행률 갱신)에서는 `_bgmSyncGeneration`을 절대 증가시키지 않는다.** (매 tick마다 증가시키면 `resumed` 직후 대기 중인 `queryState()` / `reactivateAudioSession()`이 정상 상황에서도 계속 무효화됨.)
   - 직전 BGM 조건 스냅샷(예: `Lifecycle 상태`, `_isBgmBackgrounded`, `_isBgmInterrupted`, **인터럽트 이벤트 에포크 `_interruptionEpoch`**, `_bgmAutoResumeSuppressed`, 이산 타이머 상태 `_controller.state`, `soundEnabled`, `_isStartupPreviewing`, `_isFinishDriving`, `_activeSessionFinalized`, `_isDisposing`)을 비교하여 **실제 BGM 재생 조건이 변경된 시점에만 `_bgmSyncGeneration++`**를 수행한다.
   - 특히 `_interruptionEpoch`는 모든 `interruptionBegan` / `interruptionEnded` 이벤트 수신 시 단조 증가시켜, **복구 대기 중(`_isBgmInterrupted == true`)에 새로운 `interruptionBegan`이 한 번 더 도착해 불리언 값이 `true → true`로 동일하더라도** 반드시 `_bgmSyncGeneration++`가 발생해 이전 `queryState` / `reactivateAudioSession` 응답이 무효화되도록 보장한다.
   - 비동기 호출(`queryState()`, `reactivateAudioSession()`) 전에 `final generation = _bgmSyncGeneration;`을 캡처하고, `await` 완료 직후 `if (!mounted || _isDisposing || generation != _bgmSyncGeneration)`이면 오래된 응답을 폐기한다.
2. **`await` 이후 최신 상태 재평가 및 역전 이벤트 방어**:
   - `await` 완료 시 과거의 `shouldPlay`가 아니라 최신 조건으로 재평가한다.
   - 예: `queryState()` 요청 직후 `interruptionBegan` 이벤트가 먼저 도착해 `_interruptionEpoch++` 및 `_bgmSyncGeneration++`가 일어난 뒤 오래된 `queryState(not interrupted)` 응답이 늦게 도착해도 세대 불일치로 폐기되어 인터럽트 상태를 덮어쓰지 못한다.
3. **이미 실행된 네이티브 오디오 세션 활성화(`setActive(true)`)의 부수 효과 보상 처리**:
   - `await reactivateAudioSession(token: activationId)` 호출이 **네이티브에서 `setActive(true)` 성공을 마친 뒤** Dart로 응답이 돌아오는 사이에 앱이 `hidden`/`paused`로 전환되거나, 타이머가 만료(`arrived`)되거나, 음소거/`dispose`가 발생해 세대가 무효화될 수 있다.
   - 이때 단순히 Dart에서 `startOrResumeBgm()`만 생략하면 **네이티브 `AVAudioSession`이 재생 없이 활성 상태로 남아 타 앱 오디오를 끊어 둔 채 방치되는 부수 효과**가 발생한다.
   - **주의점 (종료 알람 등 타 플레이어와의 공유 세션 충돌 방지)**: `activationId`는 브리지의 활성화 호출 간 순서만 보호하며, `timerEndAlarm`·프리뷰·종료 효과음·동기부여 음성 등 다른 `audioplayers` 플레이어들은 `activationId` 체계 밖에서 동일한 전역 `AVAudioSession`을 사용한다. 따라서 Dart에서 유휴 확인을 통과한 직후 네이티브 비활성화 직전 사이에 알람이 큐에 들어가거나 시작되면, 스테일 보상 비활성화가 알람을 방해할 위험이 있다.
   - **안전한 보상 정책 (단독 유휴 소유권 확정 시에만 수행, 불확실하면 생략)**:
     - 네이티브 `reactivateAudioSession(activationId)`는 단조 증가 `activationId`를 기록하고 성공 시 `true`를 반환한다.
     - Dart에서 응답 수신 시 `generation != _bgmSyncGeneration`이거나 최신 조건상 BGM 재생이 불가능해진 경우(`!shouldPlayBgm`), **아래 단독 유휴 소유권 조건을 모두 확정할 수 있을 때만** 보상 비활성화를 시도한다:
       1. 화면 및 오디오 서비스에 대기 중이거나 활성 중인 종료 알람(`_timerEndAlarmPending` / `_timerEndAlarmRequested` / 통합 세션 `unacknowledgedAlarmKey != null`), 프리뷰/종료 효과음, 동기부여 음성이 없다.
       2. 통합 세션 경로에서는 현재 `PresentationLease.isCurrent`가 유효하며 새 화면이 오디오 소유권을 가져가지 않았다.
       3. 보상 비활성화 호출은 기존 오디오 직렬 큐(또는 알람 시작과 상호 배타적인 경계)와 동기화하고, 네이티브 실행 시점에도 `activationId`가 최신이며 실제 활성/대기 중인 재생이 없는 경우에만 `AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)`를 수행한다.
     - **단독 소유권을 확정할 수 없는 경우**(예: 타이머가 `arrived`되어 알람이 예약/시작 중이거나, `dispose` 후 새 세션/화면으로 소유권이 넘어간 경우, 직렬 큐 외 재생 진행 여부를 단정할 수 없는 경우)에는 **보상 비활성화를 생략**하여 종료 알람 등 정상 오디오를 절대 방해하지 않는다(비활성화 시 발생하는 시스템 오류도 안전하게 로그 후 무시).
4. **오디오 서비스 직렬 큐 내 최신 의도 재확인**:
   - 양쪽 `AudioplayersTimerAudioService`의 `_bgmOperation` / `_bgmTransition` 직렬 큐에 기존 `startTimerEndAlarm`의 `_alarmRequested` 패턴과 동일한 **요청 세대(또는 `_bgmDesiredPlaying`)**를 추가한다.
   - `startOrResumeBgm()` 내부의 `await` 단계 도중 `pauseBgm()`, `stopBgm()`, `dispose()`가 들어오면 이후 재생을 중단하고 최종 의도 상태로 수렴시킨다.
   - `startOrResumeBgm()`이 플랫폼 예외로 실패하면 `_bgmPlaying = false`를 유지한다.
5. **이전 화면/세션의 늦은 콜백 차단**:
   - `TimerScreen.dispose()`에서 인터럽트 스트림 구독을 즉시 `cancel()`하고 `_isDisposing = true`, `_bgmSyncGeneration++`를 수행한다.

### 3.4 기존 세션 오디오 Lease 및 직렬 큐 정합성 검증

1. **기존 `TimerAudioService` 인터페이스 및 `SessionAudioLease` 계약 무변경**:
   - 인터럽트 시작 시 `TimerScreen`이 기존 `pauseBgm()`을 호출하는 구조이므로, [`lib/shared/session/session_audio_lease.dart`](../lib/shared/session/session_audio_lease.dart)와 [`lib/shared/session/active_session_coordinator.dart`](../lib/shared/session/active_session_coordinator.dart)의 인터페이스나 소유권 모델을 수정할 필요가 없다.
   - `SessionAudioLease.pauseBgm()`은 `requiresForeground: false`로 실행되므로 `inactive`·백그라운드 중 인터럽트가 발생해도 루트 오디오 서비스의 `pauseBgm()`이 정상 전달된다.
2. **2단 직렬 큐 순서 보장**:
   - 통합 세션 경로에서는 `ActiveSessionCoordinator._audioCommands` → `AudioplayersTimerAudioService._bgmOperation` 순으로 직렬화된다.
   - `startTimerEndAlarm()`은 알람 재생 전에 `await stopBgm()`을 실행하므로, 모든 BGM 명령이 `_bgmOperation` / `_bgmTransition` 큐를 타는 한 종료 알람과 BGM이 동시에 겹치지 않는다.
3. **`inactive` 중 `ActiveSessionCoordinator._foreground`와의 정합성**:
   - `inactive` 시 [`lib/app.dart`](../lib/app.dart)가 `setForeground(false)`를 호출하면 `ActiveSessionCoordinator._syncAlarm()`은 종료 알람만 중지하며 **기존 재생 중인 BGM을 강제 일시 정지하지 않는다**.
   - `TimerScreen`은 `inactive` 중 `pauseBgm()`도, 신규 `startOrResumeBgm()`도 호출하지 않으므로 `_foreground == false`와 충돌하지 않는다.
   - `resumed` 시 `TimeyRiderApp`이 `TimerScreen`보다 먼저 `WidgetsBindingObserver`에 등록되어 있으므로 `setForeground(true)`가 선행 실행된 뒤 `TimerScreen`의 `resumed` 처리가 실행된다.
   - 통합 경로에서 `PresentationLease.isCurrent`가 만료된 이전 화면의 늦은 명령은 `ActiveSessionCoordinator.presentationAudio()`가 자동으로 무시하므로 이전 세션의 오디오 오염을 이중 차단한다.

---

## 4. 단계별 구현 로드맵

### Phase 1. Lifecycle 정책 분리 (Dart 최소 변경, 네이티브 브리지 없음)
- 대상: [`lib/screens/timer_screen.dart`](../lib/screens/timer_screen.dart), [`lib/features/mealtime/screens/timer_screen.dart`](../lib/features/mealtime/screens/timer_screen.dart)
- 내용:
  - 양쪽 `TimerScreen`에 `_isBgmBackgrounded` 분리 적용 (`inactive` 기존 상태 유지 및 앱 스위처 진입 `inactive` 유지 허용, `hidden`/`paused`/`detached` 일시 정지, `resumed` 조건부 재개, 백그라운드 복귀 경로 `inactive` 조기 재생 방지, 초기 `inactive` 미시작).
  - 기존 종료 알람·도착 모달·프리뷰 오디오·동기부여 음성·세션/DB/복구 로직 무변경.
- 검증:
  - Phase 1 위젯 테스트 추가 및 기존 회귀 테스트 전체 통과 확인.

### Phase 2. iOS / Android 실기기 중간 검증 (인터럽트 실측)
- Phase 1 빌드를 iOS 및 Android 실기기에 설치하여 실제 시스템 UI 및 오디오 인터럽트 동작을 관측한다.
- 중점 관측 항목:
  - iOS: 알림센터/제어센터/앱 스위처 왕복, 전화/Siri/알람(`inactive → resumed`) 후 무음 고착 재현 여부, 제어센터 타 앱 음악 재생 후 복귀 동작.
  - Android: 알림창/빠른 설정 왕복, 전화(`AUDIOFOCUS_LOSS_TRANSIENT`) 자동 복구 여부, 알림창 타 앱 음악 재생(`AUDIOFOCUS_LOSS`) 후 복귀 동작 및 통화 중 복귀 동작.
- 결과에 따라 Phase 3에서 각 플랫폼의 네이티브 브리지 도입 범위를 최종 확정한다(불필요한 브리지는 추가하지 않음).

### Phase 3. 플랫폼별 최소 인터럽트 대응 및 Race Condition 방어 추가
- **iOS** (Phase 2에서 무음 고착/타 앱 점유 확인 시 — 코드 분석상 필요성 높음):
  - `AudioInterruptionMonitor` Dart 인터페이스 + iOS `AppDelegate.swift`(소형 헬퍼 포함) 경량 브리지 추가.
  - `interruptionBegan` / `interruptionEnded` 처리, `resumed` 시 2단계 검증(`queryState` 종료 추정 → `setActive(true)` 성공으로 종료 확정), `shouldResume=false` 및 타 앱 재생 중 보류(안 A), `setActive(true)` 실패 시 `paused` 유지, 스테일 세션 활성화 부수 효과 보상 비활성화(`activationId` 매칭) 적용.
- **Android** (Phase 2 결과에 따라 필요한 항목만 선택적 추가):
  - `AudioManager` 읽기 전용 조회(`mode` 통화 감지, 백그라운드 `paused → resumed` 복귀 시 제한적 타 앱 미디어 보조 감지).
  - 절대 `requestAudioFocus` 중복 요청 금지, `isMusicActive`를 자체 BGM 재생 상태 확정 근거로 사용 금지.
- **공통**:
  - 양쪽 `TimerScreen`에 실제 BGM 재생 조건 변경 시에만 갱신되는 `_bgmSyncGeneration` 세대 토큰 + `await` 후 최신 상태 재평가 + `dispose` 구독 해제 적용.
  - 양쪽 `AudioplayersTimerAudioService` 직렬 큐 내 요청 세대/의도 재확인 보강.

### Phase 4. 전체 자동화 테스트 및 실기기 최종 회귀 검증
- Phase 1~3 예외 케이스 자동화 테스트 보강, `flutter analyze`, 전체 기존 테스트 실행, iOS/Android 실기기 최종 체크리스트 검증 완료.

---

## 5. 자동화 테스트 및 실기기 검증 계획

### 5.1 자동화 테스트 계획

#### 위젯 테스트 ([`test/timer_session_audio_test.dart`](../test/timer_session_audio_test.dart), [`test/features/mealtime/timer_audio_lifecycle_test.dart`](../test/features/mealtime/timer_audio_lifecycle_test.dart))
1. **기본 Lifecycle 분리 및 만료/반복 전환**:
   - 실행 중 `resumed → inactive → resumed`: `pauseBgm()` 0회, 추가 `startOrResumeBgm()` 0회.
   - 실행 중 `resumed → inactive → hidden → paused → hidden → inactive → resumed`: `hidden`에서 `pauseBgm()` 1회, 복귀 `inactive`에서 재개 0회, `resumed`에서만 `startOrResumeBgm()` 1회.
   - **알림센터 표시 중(`inactive`) 타이머 만료**: 실행 중 `inactive` 전환(BGM 유지) → `inactive` 상태에서 타이머 만료(`arrived`) → 즉시 `stopBgm()` 호출, 종료 알람은 `resumed`까지 보류 → `resumed` 시 BGM 미재개 및 종료 알람 시작 검증.
   - **빠른 Lifecycle 반복 전환**: 짧은 간격으로 `resumed → inactive → resumed → inactive → hidden → paused → hidden → inactive → resumed` 연속 전환 시 `pauseBgm()`/`startOrResumeBgm()` 중복 호출 및 상태 불일치 없음 검증.
   - 백그라운드 중 타이머 만료(`arrived`), 사용자 일시정지(`paused`), 사운드 OFF(`soundEnabled == false`) 상태에서 `resumed` 시 미재개.
   - 초기 `inactive` 마운트 및 `inactive` 중 프리뷰 종료 시 미시작 → `resumed` 시 1회 시작.
2. **iOS / 공통 오디오 인터럽트 예외 케이스**:
   - **일반 `hidden`/`paused → resumed` 경로의 안 A 검증 (`_isBgmInterrupted == false`)**: 인터럽트 이벤트 없이 백그라운드(`hidden`/`paused`)에서 복귀한 경우에도 `queryState()`를 선행 호출하여 `isOtherAudioPlaying == true`이면 BGM 자동 재개를 보류하고, `false`이면 1회 재개됨을 검증.
   - `interruptionBegan` 시 `pauseBgm()` 호출 → 인터럽트 진행 중 `resumed` 시 미재개 → `interruptionEnded(shouldResume: true)` + 세션 활성화 성공 시 1회 재개.
   - `interruptionEnded` **누락** 후 `resumed` 시:
     - `queryState()`가 `{isOtherAudioPlaying: false, secondaryAudioShouldBeSilencedHint: false}`여도 곧바로 `_isBgmInterrupted`를 해제하지 않고 `reactivateAudioSession()` 성공 시에만 해제 및 재개.
     - `queryState()`가 둘 중 하나라도 `true`이면 `reactivateAudioSession()` 미호출 및 보류(안 A).
     - `queryState()`가 둘 다 `false`이지만 `reactivateAudioSession()`이 실패하면 `_isBgmInterrupted = true` 및 `paused` 유지 → 다음 유효 이벤트에서 재시도 성공.
   - `interruptionEnded(shouldResume: false)` 수신 시 즉시 자동 재개 금지 → 이후 사용자 일시정지→재개 또는 사운드 OFF→ON(또는 타 앱 정지 후 새 `paused → resumed`)에서 정상 재개.
   - 인터럽트 종료 시점에 타이머가 일시정지·만료·사운드 OFF 상태이면 미재개.
3. **비동기 Race Condition, 세대 토큰 안정성 및 이벤트 순서 역전**:
   - **매초 타이머 tick 중 세대 토큰 유지**: `resumed` 직후 `queryState()` / `reactivateAudioSession()` 대기 중에 타이머가 정상 실행 tick(경과 시간 갱신)을 여러 번 발생시켜도 세대 토큰이 무효화되지 않고 정상 재개됨을 검증.
   - **복구 대기 중 두 번째 `interruptionBegan` 수신 (`_interruptionEpoch`)**: `_isBgmInterrupted == true`인 상태에서 `queryState()` 또는 `reactivateAudioSession()`이 진행 중일 때 새로운 `interruptionBegan`이 도착하면 `_interruptionEpoch` 및 `_bgmSyncGeneration`이 갱신되어 이전 복구 응답이 폐기되고 BGM이 재개되지 않음을 검증.
   - `resumed` → `queryState()` 대기 중 `paused`/`hidden`/만료(`arrived`)/사운드 OFF/사용자 일시정지/`dispose` 전환 → 뒤늦은 응답 무시(`startOrResumeBgm` 미호출).
   - **비동기 이벤트 순서 역전**:
     - `resumed #1`의 `queryState #1`이 지연되는 동안 `paused → resumed #2`의 `queryState #2`가 먼저 완료된 뒤 늦게 도착한 `queryState #1` 응답이 최신 상태를 덮어쓰지 않음.
     - `queryState()` 요청 후 `interruptionBegan`이 먼저 도착하고 뒤늦게 `queryState(not interrupted)` 응답이 도착해도 인터럽트 상태가 해제되거나 BGM이 재개되지 않음.
   - **세션 활성화 부수 효과 보상 및 알람 보호**:
     - `resumed` → `reactivateAudioSession(id: 1)` 실행 중 `paused`/사운드 OFF로 세대가 무효화되고 다른 활성/대기 오디오가 없는 상태에서 `true` 응답이 도착하면 `startOrResumeBgm()` 미호출 및 `deactivateAudioSessionIfMatching(id: 1)` 호출 검증.
     - **Dart 확인과 네이티브 보상 정리 사이에 종료 알람(`startTimerEndAlarm`)이 예약/시작되는 경합**: 알람이 예약되거나 시작되는 경우 보상 비활성화가 생략되거나 차단되어 종료 알람이 방해받지 않음을 검증.
     - `reactivateAudioSession(id: 1)` 늦은 응답의 보상 정리가 이미 새로 시작된 `reactivateAudioSession(id: 2)` 세션을 비활성화하지 않음을 검증.
4. **통합 세션 Lease 정합성**:
   - `SessionAudioLease` + `ActiveSessionCoordinator` 환경에서 `inactive` 중 BGM 유지, `hidden`/`paused → resumed` 재개, 이전 화면 `dispose` 후 늦은 인터럽트/조회 응답이 새 세션 오디오를 건드리지 않음 검증.

#### 서비스 단위 테스트 ([`test/timer_end_alarm_service_test.dart`](../test/timer_end_alarm_service_test.dart), [`test/features/mealtime/timer_end_alarm_service_test.dart`](../test/features/mealtime/timer_end_alarm_service_test.dart))
1. `pauseBgm()` 후 `startOrResumeBgm()` 호출 시 `setSourceUrl` 재호출 없이 `resume`만 호출됨(처음부터 재시작 방지).
2. 연속 `startOrResumeBgm()` 호출 시 중복 재생 없음.
3. `startOrResumeBgm()` 진행 중 `pauseBgm()` / `stopBgm()` / `dispose()` 끼어들기 시 최종 상태가 정지/일시정지로 수렴하고 BGM이 되살아나지 않음.
4. `startOrResumeBgm()` 실패 시 `_bgmPlaying`이 `true`로 고착되지 않고 이후 재시도 가능.

#### 기존 회귀 검증
- `flutter analyze`
- [`test/timer_end_alarm_test.dart`](../test/timer_end_alarm_test.dart)
- [`test/features/mealtime/timer_end_alarm_test.dart`](../test/features/mealtime/timer_end_alarm_test.dart)
- [`test/timer_completion_lifecycle_test.dart`](../test/timer_completion_lifecycle_test.dart)
- [`test/unification_navigation_test.dart`](../test/unification_navigation_test.dart)

### 5.2 실기기 검증 체크리스트 (Phase 2 중간 검증 + Phase 4 최종 검증)

#### iOS 실기기 (Daily & Mealtime 타이머)
- [ ] 실행 중 알림센터 / 제어센터를 열었다 닫을 때 BGM이 끊기지 않고 이어서 재생되며 중복·재시작이 없다.
- [ ] 실행 중 알림센터를 연 상태에서 타이머가 0초에 도달하면 BGM이 즉시 정지되고, 알림센터를 닫아 복귀할 때 BGM이 재개되지 않으며 종료 알람/도착 UI로 이어진다.
- [ ] 포그라운드에서 앱 스위처 진입만으로 `inactive`가 발생하면 BGM이 유지되고, 다른 앱 전환·홈 이동·화면 잠금으로 `hidden`/`paused` 진입 시 즉시 일시 정지되며, 백그라운드에서 앱 스위처를 거쳐 복귀할 때는 완전히 앱으로 돌아온(`resumed`) 시점에만 이어서 재생된다.
- [ ] 알림센터/제어센터/홈 이동을 빠르게 반복 전환해도 중복 재생·재시작·무음 고착이 없다.
- [ ] 백그라운드 중 타이머 만료 후 복귀 시 BGM이 재개되지 않고 종료 알람/도착 UI로 이어진다.
- [ ] 사용자 일시정지 또는 사운드 OFF 상태에서 알림센터/백그라운드 왕복 시 BGM이 재생되지 않는다.
- [ ] 실행 중 전화 수신→거절 / 전화 수신→통화 종료 시 BGM이 멈췄다가 복귀 후 정상 재개된다.
- [ ] 실행 중 Siri 호출→종료, iOS 기본 알람 울림→해제 시 무음 고착 없이 정상 복구된다.
- [ ] 제어센터에서 Spotify/YouTube 등 타 앱 음악을 **재생 유지한 채** 복귀하면 BGM 자동 재개가 보류된다(안 A).
- [ ] 타 앱 음악을 멈춘 뒤 사용자 사운드 토글·일시정지/재개 또는 앱 재진입 시 BGM이 정상 복구된다.
- [ ] 통화 중(연결 상태) 앱으로 복귀하면 BGM이 자동 재개되지 않는다.
- [ ] 백그라운드 상태에서 오디오가 계속 재생되지 않는다(백그라운드 오디오 권한 미추가 확인).

#### Android 실기기 (Daily & Mealtime 타이머)
- [ ] 실행 중 알림창 / 빠른 설정(Quick Settings)을 내렸다 올릴 때 BGM이 끊기지 않고 이어서 재생된다.
- [ ] 실행 중 알림창을 연 상태에서 타이머가 만료되면 BGM이 정지되고 복귀 시 재개되지 않는다.
- [ ] 권한/시스템 오버레이 팝업 표시 후 닫거나 빠른 Lifecycle 반복 전환 시 중복 재생·재시작이 없다.
- [ ] 홈 이동, 최근 앱(Recents) 전환, 화면 잠금 시 BGM이 일시 정지되고 복귀 시 조건에 따라 이어서 재생된다.
- [ ] 백그라운드 중 타이머 만료·사용자 일시정지·사운드 OFF 상태에서 복귀 시 BGM이 재개되지 않는다.
- [ ] 전화 수신→종료(`AUDIOFOCUS_LOSS_TRANSIENT`) 후 BGM이 정상 복구된다.
- [ ] 통화/VoIP 진행 중 앱으로 복귀할 때 BGM이 자동 재개되지 않는다.
- [ ] 백그라운드에서 타 앱 음악을 **재생 유지한 채** 복귀 시 동작 확인(안 A 적용 범위 확인).
- [ ] 실행 중 알림창에서 타 앱 음악을 켰다가(`AUDIOFOCUS_LOSS`) 끄고 복귀 시 무음 고착 발생 여부 및 사용자 재개 복구 동작 확인.
- [ ] 분할화면/멀티윈도우 포커스 이동 시 크래시나 중복 재생이 없다.

---

## 6. 남은 리스크, 플랫폼 한계 및 별도 개선 후보

### 6.1 남은 리스크 및 플랫폼 한계
1. **Android `AUDIOFOCUS_LOSS` 후 `inactive` 유지 경로의 무음 고착 한계**:
   - `audioplayers_android 5.2.1`은 `AUDIOFOCUS_LOSS`로 네이티브 `WrappedPlayer.pause()`가 실행되어도 Dart로 이벤트를 보내지 않고, `MediaPlayer.isPlaying`이나 AudioFocus 보유 상태도 외부에 노출하지 않는다.
   - 따라서 앱이 `paused`를 거치지 않고 `resumed`/`inactive` 상태인 채 알림창에서 타 앱 미디어가 영구 포커스를 빼앗았다가 정지한 경우, 플러그인 수정이나 외부 의존성 없이는 자동 복구 시점을 정확히 감지할 수 없는 구조적 한계가 남는다(사용자의 일시정지→재개 또는 사운드 토글, 또는 백그라운드 왕복으로 복구 가능).
2. **Android 타 앱 미디어 감지의 정확도 한계**:
   - `AudioManager.isMusicActive`는 시스템 전역 지표이므로 BGM이 이미 정지된 `paused → resumed` 복귀 시점의 보조 신호로만 제한적으로 활용 가능하며, 앱 내 다른 오디오(동기부여 음성 등)나 일부 OEM의 특수 스트림과 겹칠 여지가 있다. 정확한 앱 단위 구분은 일반 Android 앱 권한으로 불가능하다.
3. **iOS `AVAudioSession` 재활성화 일시 실패**:
   - 전화 종료 직후 등 짧은 전환 구간에 `setActive(true)`가 일시 실패할 수 있다. 무한 재시도를 두지 않으므로 해당 순간에는 `_isBgmInterrupted = true` 및 `paused`로 남고 다음 사용자 조작 또는 재진입 시 복구된다. Phase 2/4 실기기 검증에서 해당 지연이 빈번한지 확인이 필요하다.
4. **OEM/OS별 `inactive` 발생 차이**:
   - Android 기기/제조사(Samsung One UI, Pixel 등)에 따라 알림창·빠른 설정·버블·PIP에서 `onPause()`(`inactive`) 발생 여부가 다르므로, Phase 2 실기기 검증에서 실제 Lifecycle 로그를 확인해야 한다.

### 6.2 별도 개선 후보 (이번 필수 범위 제외)
- **`AVAudioSession.mediaServicesWereResetNotification` 대응 (iOS)**: 드물게 iOS 미디어 서버가 리셋되는 상황에 대비해 `stopBgm()`으로 소스/플레이어 상태를 초기화하는 처리는 이번 필수 구현 범위에서 제외하고, 향후 오디오 안정성 보강 과제로 별도 관리한다.
- **Android 네이티브 포커스 손실 이벤트 수신**: `audioplayers_android` 업스트림 개선 또는 플레이어 계층 교체 검토 시점에 `AUDIOFOCUS_LOSS` 콜백 및 `isPlaying` 조회 지원을 별도 검토한다.
