# P6-b 구현 보고서

작성: 2026-11-15. 기준 HEAD: `6e0736887244db55b869f02f428cc7f69bb0555c`.
**P6-b만 구현·검증했다. P6-c/d/P7은 미착수이며 release gate는 유지했다. commit/push하지 않았다.**

제품 소유자가 선택한 **S1 compact segmented / B2 Timey Rider master-brand + 작은 얌얌 표식 / r1 여백·강조 / 보이는 `홈으로`**를 적용했다. 구현 근거는 [P6 계획](P6_UX_IMPLEMENTATION_PLAN_KO.md)과 [P6-a r1 및 선택 기록](p6a_proposals/REPORT_KO.md)이다. 이번 구현 결과를 제품 소유자의 최종 검수나 P6 전체 수락으로 대신하지 않는다.

## 1. 바로 확인하기

- [실제 Flutter 화면과 승인 r1 나란히 보기](p6b_evidence/index.html)
- 실제 Flutter: [초기 선택](p6b_evidence/screenshots/entry-390.png), [Mealtime S1+B2](p6b_evidence/screenshots/meal-s1-b2-390.png), [Daily S1](p6b_evidence/screenshots/daily-s1-390.png)
- 타이머 `홈으로`: [Mealtime 세로](p6b_evidence/screenshots/mealtime-timer-portrait.png) / [가로](p6b_evidence/screenshots/mealtime-timer-landscape.png), [Daily 세로](p6b_evidence/screenshots/daily-timer-portrait.png) / [가로](p6b_evidence/screenshots/daily-timer-landscape.png)
- 반응형: [320×568 선택](p6b_evidence/screenshots/entry-320.png), [834×1194 선택](p6b_evidence/screenshots/entry-ipad.png), [Mealtime 헤더](p6b_evidence/screenshots/meal-s1-b2-ipad.png), [Daily 헤더](p6b_evidence/screenshots/daily-s1-ipad.png)

![실제 Flutter 초기 선택 화면](p6b_evidence/screenshots/entry-390.png)

캡처는 별도 iPhone 13 / iOS 18.6 simulator에서 native Flutter renderer·실제 SQLite fixture로 생성했다. logical 크기·safe inset을 테스트에서 지정했으며 **iPad 크기 이미지는 실제 iPad 기기 실행 결과가 아니다**. RepaintBoundary 캡처로 OS 상태 표시줄은 제외했다. 구매 client와 음향은 테스트 대역이며 실제 스토어 결제는 실행하지 않았다. 새 캡처 테스트는 [p6b_visual_capture_test.dart](../../integration_test/p6b_visual_capture_test.dart)다.

## 2. 저장 실패 시 타이머 이탈 차단

기존 두 `_persistActiveSession()`은 예외를 삼키거나 조기 반환한 뒤 `_confirmExit()`가 홈 이동을 계속 시도할 수 있었다. 다음 최소 변경을 양쪽에 적용했다.

1. 저장 결과를 `saved / noSnapshot / busy / failed`로 반환한다. 실패·완료 저장 중·준비 중에는 홈 이동을 실행하지 않는다. 저장을 기다리는 동안 버튼을 비활성화하고 spinner를 표시하며 중복 요청을 합친다.
2. snapshot이 없다는 이유만으로 이동하지 않는다. coordinator의 직렬 command 뒤에서 **같은 session key의 durable active 상태, 필요한 pending result intent 또는 완료 outcome**을 확인한다. 완료 진행 상태에서는 일반 active row만으로 통과시키지 않는다. pending intent를 일반 timer snapshot으로 덮어쓰지 않는다.
3. 실패하면 타이머에 남아 기존 오류 안내와 재시도를 제공한다. retry는 같은 handle·ID·configuration·pending intent를 사용한다. exit는 취소·완료·보상·ack를 호출하지 않는다.
4. await 전후와 queued navigation 실행 시 mounted·현재 route·presentation generation을 확인한다. 떠난 화면의 늦은 저장 완료/재시도 callback은 route를 바꾸지 않는다.
5. 세로 버튼, 가로 버튼, Android system back은 기존 PopScope를 거쳐 같은 `_confirmExit()`를 사용한다. iOS에서는 swipe에 의존하지 않고 화면의 `← 홈으로`로 복귀한다. non-unified 경로의 기존 취소 확인은 유지한다.

coordinator에는 exit용 durable 읽기 barrier와 view 유효성 조회만 추가했다. root ownership, session 생성/복구, DB transaction/schema, 결과 계산·지급·확인은 유지한다. [관련 소스](../../lib/shared/session/active_session_coordinator.dart), [Daily TimerScreen](../../lib/screens/timer_screen.dart), [Mealtime TimerScreen](../../lib/features/mealtime/screens/timer_screen.dart).

## 3. 공용 UI와 직접 전환

| 구현 | 결과 |
|---|---|
| 초기 선택 | 기존 Timey 로고·음식 코스/달걀·버스 그림, cream/yellow/sky palette와 두 큰 카드. 카드 전체가 단일 진입 target이며 개발 안내를 제거했다. |
| S1 | 현재/다른 mode를 함께 보여주고 다른 항목 1탭으로 실제 destination home에 이동한다. 현재 항목은 no-op. selected semantics·테두리·밝은 면·점으로 구별한다. 큰 글자에서는 같은 항목을 세로 배치한다. |
| B2 | 양 홈의 같은 126×86 Timey Rider 로고, Mealtime에만 12px `얌얌 · Yamyam` badge. 기존 대형 Yamyam 로고나 두 번째 splash를 추가하지 않았다. |
| 헤더 | 공용 로고·48px 설정 target·S1·mode 제목/설명 순서와 r1 간격. 기존 홈 hero·차량 grid·식재료 picker·Daily builder/preset·주요 기능은 유지했다. |
| 설정 | 선택 화면의 설정 그림에서 mode별 기존 설정으로 연결한다. 공유 profile/purchase owner와 기존 보호자/구매 경계를 사용하며 native 구매 중·중복/늦은 설정 callback 이동을 차단한다. |
| navigation | P1/P5 controller와 기존 callback을 사용하고 `[selector, destination home]` stack을 유지한다. 전환 중 selector 노출·새 Navigator·별도 mode owner를 추가하지 않았다. |
| 타이머 | 기존 back 위치에 localized `홈으로`. 가로에서는 FittedBox 축소 밖의 48px 이상 탐색 행으로 분리했다. 도로·차량·진행·완료·보상 화면은 재설계하지 않았다. |

native 구매 중에는 selector와 S1/설정을 비활성화한다. 장기 pending에서는 기존 탐색 허용을 유지한다. running/paused/도착/미확인 결과의 전역 banner·재개·origin home·중복 시작 충돌은 P5 경로를 사용한다.

자산은 `timey_rider_logo.webp`, `icon_setting_rgba.webp`, `vehicle_bus.webp`, `mealtime/images/ingredient_markers.webp`, `mealtime/images/ingredients/egg.webp`, `images/markers/footprints.webp`를 재사용했다. 기존 AppColors/AppSpacing/Flutter theme 글꼴을 사용했고 자산 편집·새 폰트·의존성 추가는 없다.

새 진입/헤더와 `홈으로`·대기 문구에 필요한 ko/en/ja/es/pt_BR 표현은 기존 `SessionTexts`로 연결했다. 공용 `ModeTextSet` 도입, 기존 번들·브랜드·semantics 전체 정리와 원어민 문구 검수는 P6-c로 남긴다.

## 4. r1 대조 결과와 시각 차이

[Flutter 측정](p6b_evidence/screenshots/measurements.json)과 [r1 차이 JSON](p6b_evidence/visual-comparison.json)은 logical px다.

| 항목 | 실제 Flutter | r1 대비 |
|---|---|---|
| 390 로고 | x20/y55, 126×86 | 위치·크기 일치 |
| 390 양 홈 S1 | x20/y157, 350×58 | 위치·크기 일치 |
| 390 선택 CTA | Meal y417~465, Daily y635~683, 높이48 | r1보다 각각 약 +2.91/+0.91px, 폭 +2px·x −1px |
| 834 로고 / S1 | x57/y44, 126×86 / x57/y154, 520×58 | 위치·크기 일치 |
| 834 두 CTA | 하단683, 높이56 | y·높이 일치, 폭 +2px·x −1px |
| 320 선택 | 좌우16, 세로 scroll | Daily CTA 하단656으로 scroll 필요, 승인된 작은 화면 정책 유지 |
| 타이머 홈 target | 세로112×56, 가로 약92.33×48 | 실제 표시 크기 최소48 충족 |

390×844·한국어 기본 글자에서 두 CTA 하단은 bottom safe area 시작810보다 위여서 scroll 없이 진입 가능하다. 로고/S1/위계는 r1을 유지하고 Flutter border/layout·기본 폰트의 glyph/line metric에 따른 CTA의 1~3px 차이는 기록 후 유지했다. HTML과 완전한 pixel 일치를 주장하지 않는다.

홈 헤더 아래는 기존 실제 기능을 유지하므로 HTML 시안의 축약 참고 본문과 다르다. 이는 P6-a 보고서의 구현 경계와 같다. 가로 타이머에는 축소되지 않는 탐색 행 약52px가 생겨 기존 도로 canvas의 가용 높이가 줄었다. 발견성과 실제 touch target을 위한 최소 변경이며 P6-d에서 작은 가로·큰 글자의 사용성을 추가 검증한다.

## 5. 검증 결과

| 검사 | 결과 / 근거 |
|---|---|
| `flutter analyze --no-pub` | 통과, 이슈0. [log](p6b_evidence/analyze.log) |
| `flutter test --no-pub --reporter json` | **1,055 통과 / 1 skip / 실패0**. [각 테스트 결과](p6b_evidence/unit-tests.json) |
| opt-in bootstrap 별도 실행 | `--dart-define=ENABLE_UNIFICATION_PREVIEW=true test/unification_preview_bootstrap_test.dart` **1 통과**. 기본 전체 실행의 유일한 skip은 opt-in이 꺼져 생긴 이 테스트다. [log](p6b_evidence/bootstrap-opt-in.log) |
| native capture integration | 위 simulator에서 **1 통과**, PNG11장. 양 홈 실제 S1 전환·B2·390 CTA 가시성·timer 복귀 후 같은 handle/key·target48 검사. [log](p6b_evidence/native-capture.log) |
| Android | `flutter build apk --debug --no-pub --dart-define=ENABLE_UNIFICATION_PREVIEW=true` 성공. [log](p6b_evidence/android-build.log) |
| iOS | Flutter simulator config-only 후 `xcodebuild` arm64 Debug, main.dart, 서명 없이 **BUILD SUCCEEDED**. [명령·결과](p6b_evidence/ios-build-summary.log) |
| 형식·diff | 변경한 Dart18개 format 검사, 변경0. `git diff --check` 통과. |

회귀 테스트는 [global_session_widget_test.dart](../../test/shared/global_session_widget_test.dart)에 **18개를 추가**했다. 양 mode별 세로/가로/Android back 저장 실패→retry, paused 보존, 미저장 completion 차단→동일 durable intent 이탈, 완료 outcome 재지급/ack 없음, 저장 중 중복 요청·stale callback, generation/queued navigation guard를 포함한다. 설정 owner 공유 및 native 구매 중/늦은 설정 callback 차단도 확인한다. 기존 100회 왕복 테스트는 실제 S1 tap을 사용하도록 바꿔 단일 owner/session/stack을 확인했다. 관련 P1/Mealtime/shared navigation 테스트도 직접 1탭 계약에 맞췄다.

개발 중 P1 테스트8개는 `ensureVisible` 직후 layout frame 없이 tap한 helper 때문에 실패했고 settle 후 tap하도록 수정했다. 설정 테스트1개는 한국어 화면에서 영문 Back tooltip을 찾는 helper를 실제 BackButton finder로 수정했다. 최종 전체 실행에는 미해결 실패가 없다. Android의 기존 Gradle/AGP/Kotlin 지원 예정 경고와 Xcode의 AppIntents dependency 부재에 따른 metadata 추출 생략 경고는 남아 있으며 도구 체인 설정은 변경하지 않았다.

## 6. 변경 경계·보존 확인

[소스 hash/보존 manifest](p6b_evidence/source-manifest.json)는 작업 시작 시점과 비교한다. 기존 문서 수정과 P6-a 산출물이 작업 시작부터 있었으므로 HEAD diff 전체를 이번 구현으로 간주하지 않았다.

- 기능 변경은 양 timer exit, 공용 selector/header, 양 home 헤더 연결, navigation/settings 연결과 관련 테스트로 제한했다.
- `app.dart`·main·feature flags, pubspec/lock, Android/iOS tracked 설정81개, 기존 자산241개, SQLite storage4개, purchase 관련20개, P6-a64개 파일은 시작 시점과 byte 동일하다. 버전/빌드 번호·Bundle/Application/IAP ID·서명·스토어 설정은 변경하지 않았다.
- release의 `!kReleaseMode && enableUnificationPreview` 조건은 유지한다. 이번 캡처/빌드는 preview를 명시적으로 켠 Debug 검증이며 release AOT/스토어 업로드 증거가 아니다.
- Yamyam 저장소는 수정하지 않았다. commit/push·스토어 동작·실제 구매는 수행하지 않았다.

## 7. 남은 작업과 P6-c 준비 상태

**P6-c 인계 가능. 추가 제품 선택은 현재 없다.** 구현 소스·승인 r1 대비 차이·안전 회귀·native 캡처를 제공하며 아래 작업은 완료로 표시하지 않는다.

| 다음 단계 | 남은 범위 |
|---|---|
| P6-c | ModeTextSet/기존 SessionTexts 용어 연결, 5언어 key/placeholder·fallback·긴 label·semantics, B2 표식의 언어별 표현/읽기, 기존 timer/reward/history/purchase/parent gate 번들·제품 문구 전체 검수 |
| P6-d | 5언어×크기×100/130/200% 및 OS 최대 글자·banner/busy 매트릭스, 대비 측정·VoiceOver/TalkBack·keyboard/focus·reduce motion, iPad 회전/Split View/실기기와 Android 실행 검증, 가로 timer 홈 control의 확대 글자 확인 |
| P7 / 기존 출시 gate | 실제 store 구매/복원·물리 기기·cold process/update 복구·출시 수락. 이번에는 gate 해제나 출시 수락을 하지 않음 |

이번 기본 한국어 native 화면11장과 자동 회귀를 전체 언어·보조기술·물리 기기 검증으로 확대 해석하지 않는다. 실제 iOS back 버튼은 native fixture에서 실행했고 Android system back은 widget binding으로 검증했다. Android는 APK 빌드까지 확인했으며 Android native 실행/물리 기기 확인은 미실행이다.

## 8. 사용자가 수동 확인할 흐름

1. preview 진입 → 초기 선택의 양 카드 → 실제 홈, 양 홈 S1 왕복·현재 항목 no-op·작은 얌얌 표식·설정 복귀.
2. 양 타이머 running/paused/도착/결과 대기에서 세로·가로 `홈으로`, Android back → 같은 mode home → 다른 mode 경유 → 같은 session 재개. 취소/자동 지급/자동 확인이 없어야 한다.
3. 저장 오류는 자동 fault-injection 테스트로 확인했다. 개발용 오류 주입 환경에서 화면 유지→retry, 반복 tap·늦은 callback을 재확인한다.
4. 기존 차량/코스·builder/preset·보상·기록, 보호자 gate·구매창 busy/장기 pending/복원 흐름. 실제 store 확인은 기존 출시 절차에서 별도 수행한다.
5. 작은 phone·iPad/회전/Split View·긴 번역·큰 글자·보조기술은 P6-c/d에서 위 잔여 매트릭스로 확인한다.

**여기서 P6-b를 종료한다. P6-c/d 구현, P7, commit/push를 이어서 수행하지 않는다.**
