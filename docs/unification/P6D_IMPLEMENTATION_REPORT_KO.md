# P6-d 검증·접근성 보강 보고서

작성: 2026-11-19. 기준 커밋 `f02f984` (P6-c). **자동 검증과 필요한 최소 UI 보강을 수행했다. 실제 VoiceOver/TalkBack·물리 기기/멀티태스킹 수동 수락은 남아 있으며 P6 전체 완료·출시 승인을 선언하지 않는다.** P7·실제 스토어 구매·release gate 해제·버전/ID/서명 변경·push는 수행하지 않았다.

## 1. 증거 바로 보기

- [native 화면·r1 대조·검증 case 갤러리](p6d_evidence/index.html)
- [검증 요약](p6d_evidence/verification.json), [대비 측정](p6d_evidence/contrast.json), [보존·timer exit method hash](p6d_evidence/preservation.json), [5언어 source audit](p6d_evidence/localization-audit.json)
- [iPhone 전체 매트릭스](p6d_evidence/ios-matrix/matrix.json), [최종 iPhone running/paused](p6d_evidence/ios-timers/matrix.json), [실제 iPad OS 최대 글자](p6d_evidence/ipad-os-max/matrix.json)
- [최종 Android 전체·실제 Back](p6d_evidence/android-native/matrix.json), [Android OS 글자200%](p6d_evidence/android-os-max/matrix.json), [최종 iPhone5언어 초기 viewport](p6d_evidence/ios-entries/matrix.json)

PNG는 native Flutter renderer의 RepaintBoundary에서 logical px로 생성해 OS 상태 표시줄을 포함하지 않는다. 기본 매트릭스는 실제 iOS/Android renderer·SQLite 위에서 viewport/inset/text scale을 지정한 결과다. `os-*`는 이 override를 사용하지 않은 실제 simulator/emulator viewport와 OS 글자 설정이다. viewport 변경을 실제 Split View 조작이나 물리 기기 시험으로 표현하지 않는다.

구매·음향은 제어된 test double이다. native renderer에서 purchase-in-progress/pending 상태를 검증한 것이며 실제 StoreKit/Play Billing 구매창을 연 결과가 아니다. 테스트 fixture의 명시적인 준비·정리용 완료/ack/cancel과 UI 탐색 자체를 구분한다.

## 2. 실제로 발견하고 수정한 항목

| 문제 | 최소 수정 | 확인 |
|---|---|---|
| S1 진입 후 현재 mode에 keyboard focus가 없음 | 현재 segment autofocus, mode 제목의 header/route semantics. Tab→목적 항목→Enter 지원 | keyboard·실제 route 테스트 |
| keyboard focus가 약한 배경 효과에 의존 | keyboard focus일 때 brown700 2px 테두리. 기본 touch 선택 테두리·치수는 유지 | focus border 대비3:1 이상 검사 |
| 공용 banner의 주황 글자가 밝은 면에서 약2.59:1 | 기존 brown900 사용. 정상·오류 retry 모두 같은 접근 가능한 action 패널 | 텍스트 대비12.30:1(white 기준), 실제 target48 이상 |
| 좁은 폭/큰 글자에 복구·결과·음소거가 가로로 경쟁 | 좁은/확대 글자는 세로, 넓은 기본 글자는 가로. 패널 최대 높이 화면40%, 넘으면 자체 scroll | 5언어·phone/iPad, 모든 action 도달·실행 검사 |
| native 구매 busy인데 banner 탐색 action은 활성으로 보임 | review/results의 disabled 상태를 기존 native purchase guard와 일치. 음소거 동작은 유지 | 실제 root banner의 상태 검사 |
| 320 폭·320%의 es/pt timer home label이 고정 toolbar56에서 잘림 | 실제 label style·text scaler로 너비/높이를 계산해 통합 timer toolbar만 확장. 폭은 화면75% 이내, 글자 축소 없음 | 양 platform·5언어·100/130/200/320%와 iPad OS 최대 글자 |
| 통합 Meal 시작 버튼의 white/orange 글자 대비 부족 | 통합 경로에서 foreground만 기존 brown900으로 변경. 원래 버튼·행동·legacy 경로 유지 | brown900/orangeDeep 4.75:1 |
| Reduce Motion에서도 홈 route/버튼 bounce에 고정 animation | 공용 home route와 기존 AppBouncyButton이 OS disableAnimations를 존중 | zero-duration route 검사, native flag 사례 |

timer/reward/history 화면을 재설계하지 않았다. 타이머의 변경은 `홈으로`의 글자/target/toolbar 높이와 busy indicator 대비에 한정한다. timer road·완료·pause·보상 정책과 저장 실패/retry 코드는 유지한다. Meal 홈 시작 버튼도 새 위치·새 동작을 만들지 않았다.

## 3. 검증 매트릭스

| 축 | 실행한 범위 |
|---|---|
| 언어 | ko/en/ja/es/pt_BR |
| 기본 세 화면 | 실제 selector·Mealtime home·Daily home |
| viewport | 320×568, 360×640, 390×844, 844×390, 834×1194, 1194×834, 320×1024, 375×1024 |
| 글자 | 각 viewport100/130/200% — 기본360 case. 별도 timer home100/130/200/320% widget 검사 |
| root banner | running, native-busy 상태, arrived+음소거, pending intent. active timer와 미확인 outcome을 동시에 두고5언어×3 viewport×3화면×4상태 =180 case |
| 실제 mode entry | 양 entry CTA·직접 S1 전환·header/settings/시작 action의 접근 가능 크기 확인. selector 측정은 초기 scroll 위치에서 실행 |
| timer native | 양 mode×5언어×100/200%×세로/가로×running/paused. 같은 handle/key/config/pending intent/phase/pausedAt 유지 |
| OS 글자 확대 | 실제 iPad Air11 simulator 최대 Dynamic Type: 820×1180, 16px 기준 약311.8%. 실제 Android OS font scale200%: 약411.4×914.3. 각 selector·양 홈·양 timer5화면 |
| keyboard/semantics | 현재/목적 mode·selected/disabled label, destination header focus, Tab/Enter, reduce-motion route. 실제 보조기술 낭독 검증과 구분 |

native 기본 layout은 overflow·공유 문구의 maxLines 잘림·자연 text layout 대비 높이 제한·공유 control의48px target을 검사한다. 390×844 기본 글자에서는 양 CTA가 첫 safe viewport 안에 있어야 한다. 작은 화면·큰 글자는 scroll을 허용하고 font scaling을 clamp하지 않는다.

값은 floating-point rounding을 고려해 target 검사에0.01px 허용치를 둔다. 대비는 WCAG 상대 휘도 수식으로 계산한다. 선택은 dark outline·label·selected semantics로 구분하며 orange dot와 낮은 대비의 장식 테두리를 유일한 상태 정보로 사용하지 않는다. 이 측정은 **P6 공유 영역**에 대한 것이며 기존 reward/history/timer 본문 전체의 대비 인증이 아니다.

## 4. 테스트·native 실행 결과

최종 숫자·명령·미실행 범위는 [verification.json](p6d_evidence/verification.json)에 기록한다.

- 현재 전체 Flutter suite: **1,099 통과 / opt-in1개 skip / 실패0**. skip한 bootstrap은 preview define을 켜 별도 확인한다.
- 새 widget 검사18개: keyboard focus/outline·Enter 전환, reduced-motion 실제 route, 양 platform의5언어 timer home 확대,5언어 banner의 도달 가능 action·높이·대비.
- **최종 Android630개 기록(626화면+실제 system Back4회), 오류0**. Mealtime/Daily의 running/paused 각각 실제 ADB Back을 보내 동일 session/key/config/intent/phase를 확인했다.
- iPhone native 전체586건, 최종 running/paused83건과 최종5언어 cold-entry18건, 실제 iPad OS 최대 글자5건, 실제 Android OS 글자200%5건에서 오류0을 확인했다. iPhone 전체 실행 뒤의 좁은 추가 변경(통합 Meal 시작 글자색·button Reduce Motion·keyboard outline)은 최종 widget/Android 및 iPad/iPhone 집중 probe와 구분한다.
- `flutter analyze --no-pub` 이슈0, 최종 Android Debug APK와 iOS main.dart simulator Debug 빌드 통과. native 통합 target은 검증 후 main.dart로 되돌렸다. 기존 Gradle/AGP/Kotlin 및 AppIntents metadata 경고는 남고 도구 체인/스토어 설정은 바꾸지 않았다.
- 전체 회귀에 P5/P6-b의 저장 실패→retry, 중복 tap, stale callback, durable pending/result intent,100회 mode 전환, lease/audio·보상/기록·구매/복원 검사가 포함된다. 과거 P5 통과를 이번 증거로 재사용하지 않았다.

실행 도중 Android 기존 AVD의 공간 부족으로 APK 재설치가 실패했다. 사용자 원본 AVD는 read-only로 실행했으며, 별도의 `/private/tmp` 전용12GB AVD에서 재검증했다. Android Studio에 이미 설치된 Java/SDK를 사용하고 새 의존성·toolchain/앱 설정은 바꾸지 않았다.

검증 fixture도 다음과 같이 보정했다. running coordinator는 화면 밖에서도 frame을 예약하므로 무조건 `pumpAndSettle`로 기다리지 않고 route transition 완료를 기다린다. 화면 밖 큰 카드의 중심 대신 실제 entry CTA를 누르고, 큰 홈 본문 확인 후 scroll 위치를 복원한다. 일본어 fallback font의 selection box는 실제 ink/layout 잘림이 아니므로 native PNG와 SDK `RenderParagraph.computeDryLayout`을 대조해 **자연 layout 크기와 할당 크기**로 잘림을 판단한다. 테스트 오류를 숨기기 위해 앱의 폰트·승인 여백을 바꾸지 않았다.

## 5. r1 대조와 보존

[최종5언어 iPhone 진입 캡처](p6d_evidence/ios-entries/matrix.json)에서 기본390×844의 양 CTA가 첫 safe viewport 안임을 확인했다. [r1 치수 대조](p6d_evidence/r1-comparison.json)에서 최종 iOS/Android390의 로고(x20/y55,126×86)와 S1(x20/y157,350×58)이 r1과 일치했다. 기존 Timey 로고126×86, S1 기본58px·최대520px, B2 위계와 승인된 r1 여백을 유지한다. native 글꼴/line metric의 작은 차이는 P6-b와 마찬가지로 pixel-identical 승인으로 표현하지 않는다. 새 차이는 keyboard focus outline, 접근 가능한 banner 배치/색, 통합 Meal 시작 글자색, 큰 글자에서의 timer toolbar 높이뿐이다. 큰 글자의 S1 세로 재배치와 scroll은 승인한 대응 방식이다.

release entry/gate·pubspec/lock·tracked Android/iOS 설정·SQLite schema/storage·purchase/profile owner·root coordinator·기존 자산을 기준 커밋과 비교했다. 두 `_confirmExit()`와 `_persistActiveSession()` 본문 hash도 동일하다. `ModeNavigationController`의 변화는 Reduce Motion용 route duration에 한정하며 queue·generation·canNavigate·origin-home 계약을 유지한다. Yamyam 저장소는 수정하지 않았다.

## 6. 남은 수동 수락 — P6 gate 유지

| ID | 사용자가 실제 기기에서 확인할 흐름 | 현재 상태 |
|---|---|---|
| M01 | iPhone/iPad VoiceOver와 Android TalkBack으로 entry·S1·설정·공용 banner·timer home을 읽고 조작. 현재/목적/disabled·취소 없는 복귀 의미·전환 후 focus 확인 | 미실행 |
| M02 | 실제 iPad keyboard로 진입·Tab/Shift-Tab·Enter·back. 화면 회전·Split View 폭 변화 후 focus와 상태 유지 | widget 키보드·논리 폭만 확인, 실제 기기 조작 미실행 |
| M03 | OS 최대 글자에서 실제 phone/iPad/Android tablet,5언어, banner/busy·긴 문구·주요 action을 scroll로 조작 | simulator 일부 및 전체 logical matrix 확인, 물리 기기/실제 멀티태스킹 미실행 |
| M04 | 각 언어의 실제 발음·자연스러운 문구·B2 표식·부모 확인/제품 설명 최종 검수 | source/runtime 검사 완료, 원어민 최종 감수 미실행 |
| M05 | 양 timer의 홈 복귀·다른 mode 경유·재개, running/paused/도착/결과 대기·저장 실패 retry를 실기기에서 확인 | 자동 회귀/native fixture 확인, 물리 기기 미실행 |

위 항목이 남아 A09/A10 및 P6 전체 수락은 완료 처리하지 않는다. 실제 스토어 modal/구매·restore, 물리 기기 kill/update·성능 수락은 P7/기존 release 절차로 분리한다. 이 보고서로 출시 gate를 해제하지 않는다.

확인용 실행: `flutter run --dart-define=ENABLE_UNIFICATION_PREVIEW=true`.
재현용: `flutter test --no-pub test/shared/p6d_accessibility_test.dart`, `flutter test --no-pub --no-uninstall integration_test/p6d_layout_test.dart -d <검증용기기>`. 실제 Android Back은 `python3 tool/run_p6d_android_native.py --device <검증용emulator> --log <로그경로>`로 실행한다. native suite는 독립 fixture DB·fake store/audio를 쓰므로 실제 구매 증거가 아니다.

**P6-d 자동 검증·수동 인계에서 종료한다. 추가 제품 디자인 선택은 현재 없으며 P7이나 출시 작업을 이어서 수행하지 않는다.**

## 2026-11-20 후속 수정: 모드 전환 중 selector 노출

사용자가 제공한 약4초의 iPhone 녹화에서 약1.4초·2.5초에 selector가 뒤로 드러났다. 의도한 UX가 아니며 A04의 “selector 중간 노출0” 위반이다. 이전 `pumpAndSettle` 이후 화면/stack 검사와 정적 캡처는 이 전환 중간 프레임을 놓쳤다. 위 native 실행 기록을 중간 프레임 노출0의 근거로 사용하지 않는다.

- 원인: home을 selector까지 `pop`한 직후 다른 home을 `push`하면서 iOS의 outgoing/incoming 슬라이드가 겹쳤다.
- 수정: 현재 home은 `pushReplacement`로 교체하고 **모드 간 진입 animation만0**으로 한다. selector를 거치는 pop을 제거하며 `[selector, destination home]` stack·generation/canNavigate·same-mode no-op를 유지한다. selector에서의 첫 진입과 home→selector back의 기존 전환은 유지한다. 세션 저장·구매 코드는 변경하지 않았다.
- 회귀: [중간 프레임 테스트](../../test/shared/mode_switch_frames_test.dart)는 selector에 고유 배경색을 주고 iOS/Android에서 양방향 switch와 직접 `selectMode` 호출의 첫 프레임부터31프레임씩, 총186프레임을 픽셀 검사한다. 수정 전 iOS는 switch0/frame2에서 selector4480픽셀 노출로 실패했고 수정 후 노출0으로 통과했다. back 후 root selector 복귀와 두 route 유지도 확인한다.
- 검증: 관련45개·전체1,101개 통과, 기본 opt-in1개 skip, analyze 이슈0. 위 P6-d의1,099개 결과는 이전 시점의 기록이다. 사용자 원본 녹화와 개인 화면은 저장소에 복사하지 않았다.

실제 iPhone에서 양방향 S1 전환 중 첫 선택 화면·이중 로고가 보이지 않는지 다시 확인해야 한다. A09/A10·M01~M05 수동 수락과 release gate 상태는 그대로 유지한다.

## 2026-11-20 후속 수정: Daily → Mealtime의 전체 화면 로딩 깜빡임

사용자는 위 selector 노출 해결을 확인한 뒤, 새 iPhone 영상에서 Daily → Mealtime 진입 시의 깜빡임을 보고했다. 60fps 프레임으로 확인한 크림색 화면은 `MealtimeHome._load()`가 완료되기 전 표시하던 전체 화면 spinner다. Daily는 준비된 공통 상태로 홈을 즉시 구성했지만 Mealtime은 매 진입 시 설정·온보딩·세션·결과·진행 정보를 다시 기다렸다. selector 노출 검사만으로 이 문제는 검출되지 않았다.

- 준비된 `SharedAppController`가 있을 때 Mealtime도 메모리의 검증된 설정과 식사 온보딩 상태로 첫 프레임부터 홈을 구성한다. 홈의 기존 session/progress 비동기 조회와 영역별 오류·retry는 유지한다. 공통 owner가 없는 기존 Mealtime 경로는 `_load()`를 유지한다.
- 식사 온보딩 완료 여부는 앱 초기화의 **기존 Mealtime state 조회 결과**에서 함께 읽는다. 별도 초기 DB 조회나 schema 추가는 없다. 완료 시 기존 DB 저장이 성공한 후에만 공통 owner의 캐시를 갱신한다. Daily의 공통 온보딩과 합치지 않는다. 검증 fixture도 owner를 통해 완료하도록 맞췄다.
- 성능 측면에서 추가 보관 값은 bool 하나다. 두 홈을 계속 살려 두거나 세션/기록 캐시를 새로 만들지 않는다. 중복 진입 조회를 제거하며 최신 세션·진행 조회는 기존 비동기 방식을 사용한다. 활성 세션을 둔100회 전환에서 첫 프레임의 목적 홈 표시와 이전 홈 제거, 동일 session/purchase owner 유지도 검사한다. 이 검사는 실기기 RSS·GPU 프레임 시간 측정 결과를 의미하지 않는다.
- 새 실제 홈 첫 프레임 테스트는 수정 전 switch0/frame0에서 목적 홈이 없어 실패했고, 수정 후 양방향6회×4프레임에서 통과했다. 식사 온보딩의 별도 표시·재진입, 저장 실패 시 캐시 불변, 저장 후 DB 재개방 복원도 검사한다.
- 검증: 관련72개 통과, 최종 `flutter test --no-pub --reporter json` **1,104개 통과 / 기존 opt-in bootstrap1개 skip / 실패0**, `flutter analyze --no-pub` 이슈0, Dart format·`git diff --check` 통과. 활성 세션100회 전환의 이전 홈 제거 검사도 최종 전체 suite에 포함한다. 이번 수정 후 native 빌드·실기기 성능 측정은 실행하지 않았다.

수동 확인: 앱을 재시작하고 Daily ↔ Mealtime을 반복 전환하여 크림색 빈 화면·헤더 깜빡임이 없는지 확인한다. 타이머 실행/일시정지 상태에서 홈으로 나온 후 다른 모드를 경유해 재개했을 때 동일 세션인지, 최초 식사 온보딩은 완료 후 재등장하지 않는지도 확인한다. 개인 원본 영상은 저장소에 복사하지 않았으며 A09/A10·release gate는 유지한다.
