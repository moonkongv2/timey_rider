# P6 공용 진입·모드 탐색 UX 및 현지화 구현 계획

개정: 2026-11-19. **r1 S1+B2 승인 후 P6-b/c 구현, P6-d 자동 검증·최소 접근성 보강 완료. A09/A10 수동 수락 대기, P7 미착수·release gate 유지**.
제품 소유자가 시안을 검토하고 `S1, B2, 지금 정도 여백 좋음, 홈으로 글자도 보이게`를 선택하고 이후 P6-b만 구현하도록 지시했다. 11월19일 단계별 커밋과 다음 작업을 지시해 P6-c를 수행했다. [시안 갤러리](p6a_proposals/index.html)·[비교/측정/안전 보고서](p6a_proposals/REPORT_KO.md), 선택 기록은 §9, P6-b 결과는 §10과 [보고서](P6B_IMPLEMENTATION_REPORT_KO.md), P6-c 결과는 §11과 [보고서](P6C_IMPLEMENTATION_REPORT_KO.md), 현재 P6-d 자동 검증·수동 인계는 §12와 [보고서](P6D_IMPLEMENTATION_REPORT_KO.md)를 따른다.
P6 이전 선택 화면과 주황색 텍스트·화살표 `모드 변경` 컨트롤은 동작 검증용 프로토타입이었다. P5 기능 검증은 시각 디자인 승인을 뜻하지 않는다. 이 문서는 [02의 P6](02_MIGRATION_PLAN_KO.md)와 [04의 선택·전환 설계](04_UX_NAVIGATION_KO.md)를 구체화하며, 기존 segmented control 미채택·selector 경유 2탭 전환 결정을 대체한다.

계획 개정 후 P6-a에서 정적 시안과 비교 자료를 제작했다. P6-a 당시에는 production UI 코드·자산·번역을 구현하지 않았다. **전체 범위 승인, 구조 비교, 이전 agy 계획 리뷰의 지적 없음은 시각 디자인 승인이 아니다.** 세 화면의 시안과 브랜딩 비교 후 제품 소유자의 선택·구현 지시를 기록하고 P6-b를 수행했다. 시안 제작/제출 자체를 승인으로 기록하지 않는다.

## 1. 검토 결과와 범위

| 현재 근거 | 계획의 공백 | P6 조치 |
|---|---|---|
| `lib/screens/mode_selection_screen.dart`: AppBar, 기본 ListTile 카드, 한국어 안내·개발 문구 | 기능은 있으나 제품 수준의 그림·브랜드·행동 계층이 없음 | 기존 Timey Rider 자산으로 공용 진입 화면 재구성 |
| `lib/shared/widgets/mode_home_header.dart`: 한국어 제목 + TextButton.icon | 주황색 `모드 변경`이 홈에 별도로 얹혀 있고 목적 mode가 바로 보이지 않음 | 홈 헤더에 통합한 공용 switcher로 교체 |
| `lib/navigation/mode_navigation_controller.dart`: 홈 callback은 selector 복귀 | 홈 간 직접 전환 목표와 다름 | 목적 mode를 명시하는 command 연결, 기존 직렬화·generation·guard 유지 |
| 두 `home_screen.dart`: 공용 mode header 다음 별도 로고·홈 동작 | 헤더를 추가하는 방식으로 로고·여백·버튼 계층이 중복될 수 있음 | 공용 헤더 슬롯과 로고 스케일 규칙으로 정리 |
| 두 `TimerScreen`: 세로 AppBar 자동 back·가로 화살표, 통합 `_confirmExit()`의 origin home 이동 | 취소 없는 복귀는 있으나 iOS swipe·실제 발견성/target·저장 실패 처리를 별도 확인해야 함 | 기존 경로 재사용, 필요한 경우에만 명시적 홈 label/target의 최소 보강 |
| `lib/l10n/`, `features/mealtime/l10n/`, `shared/session/session_texts.dart` | 기존 5언어 번들은 있으나 selector/header는 한국어 전용, 용어가 분산됨 | 기존 Dart 번들 방식으로 공용 mode 용어·문구 완성 및 일치 검증 |

**포함:** 공용 선택 화면, 홈의 모드 탐색, 양 홈 헤더·로고·주요 진입 동작의 시각적 조화, 실제 크기 시각안과 브랜딩 대안 비교·승인, 해당 공용 영역의 복구 안내와 5언어·반응형·접근성 검증. 타이머는 **취소 없이 홈으로 돌아가는 기존 탐색의 발견성 확인과 필요한 최소 control 보강만** 예외로 포함한다. 기존 번역·보호자 gate·제품 설명 정리도 P6에서 누락하지 않는다.

**제외:** 타이머·도로·결과·스티커·보상·기록 화면의 전면 시각 재디자인, 홈 builder/식재료 선택/grid의 전면 재배치, 시간·보상 계산 통합, 새 navigation framework·탭별 Navigator·IndexedStack, DB/schema·구매/복원 정책 변경. 기존 화면의 필요한 번역 누락 수정은 가능하나 시각 재설계로 확대하지 않는다. 버전·서명·상품 ID·스토어 설정 변경이나 release gate 해제는 이 계획에 포함하지 않는다.

## 2. 제안 UI

### 2.1 공용 선택 화면

- 기존 `assets/images/timey_rider_logo.webp`를 한 번 표시하고, 간결한 환영 문구와 두 mode 카드를 배치한다. 임시 개발 문구는 제품 본문에서 제거한다. 개발 경로 구분은 기존 개발 gate로 유지한다.
- Mealtime은 기존 음식/식재료 그림과 라이더, Daily Activities는 기존 활동 마커와 차량/라이더 그림을 사용한다. 실제 bundle 경로와 의미를 확인해 고르고 새 브랜드·새 그림 의존성을 만들지 않는다.
- 각 카드는 그림 → mode 이름 → 짧은 목적 설명 → 명확한 진입 행동 순서다. 카드 전체를 하나의 큰 접근 가능한 선택 target으로 만들고 내부에 같은 동작의 중복 focus/작은 버튼을 만들지 않는다.
- 공통 cream 배경, brown 텍스트, 기존 orange primary와 카드 형태를 사용한다. 식사는 warm/yellow, 일상은 sky/mint 계열을 보조 색으로 검토한다. 제목·그림·선택 표시를 함께 써 색만으로 구분하지 않는다.
- 휴대폰은 세로 카드, 충분한 가용 폭의 iPad는 최대 콘텐츠 폭을 둔 2열을 검토한다. 언어·글자 확대·Split View에서 공간이 부족하면 1열과 세로 scroll로 전환한다. 가로 scroll이나 축소 글꼴로 맞추지 않는다.
- **390×844 logical px·기본 글자에서는 두 mode 진입 행동이 모두 scroll 없이 보여야 한다.** 작은 화면과 큰 접근성 글자에서는 내용/target을 줄이지 않고 scroll을 허용한다.
- 기존 전역 진행/결과 banner의 복귀·확인·음소거 동작은 유지한다. 그림이 banner나 mode 선택을 가리지 않게 한다. 설정 진입은 양 홈과 같은 시각 언어로 배치하고 기존 보호자 경계를 유지한다.
- 두 mode를 같은 앱의 목적 선택으로 표현한다. 별도 앱 아이콘·두 번째 splash·독립 브랜드·재설치/데이터 이전 안내를 만들지 않는다.

### 2.2 모드 switcher 대안 평가

아래 탭 수는 **차단 사유가 없는 홈에서 다른 mode home에 도착하기까지**다. 전환 자체는 타이머 시작이 아니다.

| 후보 | 탭 수 | 장점 | 확인할 제약 | 제안 |
|---|---|---|---|---|
| compact segmented control: `[식사 시간] [일상 활동]` | 1 | 현재 mode와 목적 mode가 항상 보여 발견·직접 선택이 쉬움 | 5언어 긴 label, 320 폭, 큰 글자에서 높이/줄바꿈·터치 영역 | **기본 권고**. 선택 배경·테두리·아이콘/텍스트로 상태 명확화 |
| 현재 mode label + dropdown | 2: 열기→선택 | 가로 공간 절약, 긴 label 대응 | 숨은 목적 mode, 추가 탭, menu focus/선택 상태·닫기 처리 | 비교 시안에 포함하되 기본 채택하지 않음 |
| 현재 mode badge + 다른 mode 이름을 표시한 전환 pill | 1 | 목적지가 명시되고 기존 헤더와 결합 쉬움 | 두 방향 모두 discoverable한지, 긴 목적명 공간·중복 제목 | segmented가 좁은 폭/큰 글자에서 부적합할 때 우선 대안 |
| 세로 2항목 선택 카드/버튼 | 1 | 큰 글자·보조기술에서 두 목적지 모두 읽기 쉬움 | 헤더 높이 증가 | 같은 선택 모델의 반응형 대안; 기능을 숨기지 않음 |
| selector 복귀, bottom navigation, swipe/icon-only | 2 또는 제스처 의존 | 목적 설명 재사용 또는 짧은 표면 | 불필요한 우회, deep 화면 노출, 앱 두 개/독립 stack 오인, 낮은 발견성 | selector는 cold/back용 유지. 나머지는 이번 범위 미채택 |

실제 크기 시각 비교 후 제품 소유자가 선택한 안은 **양 홈 헤더의 동일 위치에 공용 S1 compact segmented control**이다. r1의 여백·강조를 유지하며 선택 기록은 §8~9를 따른다. 현재 항목 tap은 no-op이며 route를 다시 push하지 않는다. 다른 항목 tap은 selector를 중간 화면으로 보여주지 않고 목적 home으로 직접 이동한다. 헤더가 답답하면 먼저 로고 행과 전환 행을 나누고, 큰 글자에서는 세로 선택 또는 목적명 pill을 검토한다. icon-only나 label 잘라내기로 1탭 목표를 맞추지 않는다.

두 홈·5언어·작은 폭·큰 글자 비교 결과와 최종 선택 이유를 P6-a 기록에 남긴다. dropdown이 필요하다고 판단해 2탭 fallback을 택할 경우에는 1탭 대안으로 해결되지 않는 실제 제약과 적용 조건을 보고하고, 이를 기본안과 동등한 1탭 수락으로 기록하지 않는다.

### 2.3 양 홈 헤더 조화

- 동일한 공용 Timey Rider 로고 자산·종횡비·최대 크기·정렬을 사용한다. mode마다 다른 logo scale을 쓰거나 큰 로고 아래 제목·전환을 중복해서 쌓지 않는다.
- 공용 header의 읽기 순서는 브랜드/설정 → mode 선택 → mode 고유 소개·주요 동작이다. mode 이름은 switcher와 접근성 label에서 명확하게 알 수 있게 한다.
- `lib/theme/app_colors.dart`, `app_spacing.dart`와 기존 typography/card/button 스타일을 재사용한다. 공용 content padding·행간·반응형 최대 폭을 정의해 selector와 두 홈에 적용한다. 새 global theme로 다른 화면까지 바꾸지 않는다.
- Meal quick start/식재료 선택과 Daily builder/preset은 각자의 기존 동작을 유지한다. 주요 진입 동작의 글자·높이·색상 강조·헤더와의 간격만 공통 규칙에 맞춘다. 동일한 폼으로 강제 통합하거나 기존 옵션을 없애지 않는다.
- mode별 보조 색과 목적 label/그림은 구별하되 동일한 브랜드·설정·차량·프로필 표현을 쓴다. 보상·기록은 각각의 mode 소속임을 계속 표시한다.

### 2.4 P6-a의 필수 시각 제안과 승인 경계

P6-a는 문구/아키텍처 표로 끝내지 않는다. **초기 mode 선택 화면, Mealtime home header, Daily home header의 구체적인 화면 시안**을 기존 앱 자산으로 제작한다. 주석이 있는 PNG 또는 열어볼 수 있는 정적 시안으로 제시하며, 최종 앱 UI 구현과 분리한다.

| 산출물 | 비교 내용 | 필수 표현 |
|---|---|---|
| 세 화면 기본 시안 | selector의 두 진입 카드, 양 홈의 브랜드/설정·mode 선택·첫 주요 동작 | 실제 로고/라이더/음식/활동 자산, 최종 후보 문구, safe area·가용 content 폭 |
| S1 segmented / S2 목적명 pill 비교 | **양 홈에 최소 두 가지 시각 treatment**를 같은 크기·내용으로 나란히 표현 | 현재/다른 mode 상태, 배경/테두리/아이콘·label, 실제 target 영역·탭 수; 컴포넌트 이름만 나열하지 않음 |
| dropdown 보조 비교 | 닫힘/열림 상태, 긴 label 수용·발견성·2탭 비용 | 앞선 두 안 대비 선택/미선택 이유; 채택 후보면 동일한 실제 크기 시안 제공 |
| B1 통일 로고 / B2 master-brand+sub-brand | 같은 Meal 헤더에 브랜드 안만 바꾼 비교 패널, Daily/selector와의 일관성 | §2.5 장단점, 각 표식의 크기·위치·시각적 우선순위 |
| 반응형·긴 문구 비교 | 작은 phone, iPad, 200% 글자·긴 번역에서 구조 변화 | 잘림/축소 없이 읽기·전환·시작·복구 가능, header가 실제 홈 콘텐츠를 얼마나 차지하는지 |

기준 frame은 **390×844 logical px**로 하고 **320×568**, **iPad 834×1194 및 1194×834**, 좁은 Split View도 비교한다. 임의의 넓은 canvas만으로 적합성을 판단하지 않는다. 390 기준에서는 양 홈의 S1/S2를 모두 보여주고, 각 후보의 320 폭·긴 번역/200%와 iPad 배치를 추가한다. 로고/그림 box, header 높이, 여백, CTA/target 크기를 수치로 주석 처리하되 그 수치는 시안 검토 전 확정 토큰이 아니다.

현재 Daily 로고 box는 126×89, Meal은 260×88에 추가 scale 1.42·가로 offset -18을 사용한다. 이를 단순히 같은 수치로 바꾼 것으로 완료하지 않고 **실제 보이는 로고 크기·종횡비·주변 여백**을 시안에서 맞춘다. 자산 경로는 `assets/images/timey_rider_logo.webp`, 기존 rider/vehicle/marker와 `assets/mealtime/images/`를 우선 사용하고 적용 목록을 남긴다.

시안과 함께 layout/branding 선택 이유·대안·남은 제약을 제품 소유자에게 보고한다. **P6-a 통과에는 검토한 시안의 식별자/수정판, 선택한 switcher·브랜딩, 검토/승인 결과 기록이 필요**하다. 미응답·범위 승인·구조 비교 결과를 시각안 승인으로 대체하지 않는다. 승인 전에는 시안/검증 작업을 진행할 수 있으나 P6-b 최종 UI 적용은 시작하지 않는다.

### 2.5 브랜딩 비교 — Timey Rider 단일 앱 브랜드, B2 선택

앱 이름·아이콘·splash·전역 설정/구매·스토어 정체성은 **Timey Rider 하나**다. Mealtime 안의 얌얌(Yamyam) 표식은 별도 앱 브랜드가 아닌 작은 mode 내부 정체성 후보로만 재평가한다.

| 안 | 시각 구성 | 장점 | 시각적 비용·검토 사항 |
|---|---|---|---|
| B1 완전 통일 Timey 로고 | selector와 양 홈 모두 같은 Timey 로고, `식사 시간`/`일상 활동`·그림·보조 색으로 목적 구별 | 가장 단순한 브랜드 계층, 작은 화면/큰 글자에서 여유, 앱 하나라는 인식이 명확 | Meal의 기존 얌얌 친숙함·개성 감소; 음식/라이더 표현만으로 충분한지 비교 |
| B2 Timey master-brand + 작은 Yamyam sub-brand | 동일한 Timey 로고를 최상위로 유지, **Meal 홈의 mode 소개 영역에만** 작은 얌얌 텍스트/보조 표식 | Meal의 친숙함·이야기 유지, 두 모드의 성격을 부드럽게 구별 | 추가 세로 공간·label 중복·번역/낭독 부담, 별도 앱으로 오해할 위험; 실제 위계·면적·대비로 검증 |

어느 안도 큰 로고 두 개를 나란히/위아래로 경쟁시키지 않는다. B2의 보조 표식은 Timey 로고·mode 제목·주요 행동보다 약하게 표현하고 selector 최상위나 Daily 홈에는 얌얌 로고를 추가하지 않는다. Timey 앱 이름을 바꾸거나 얌얌 전용 splash/설정/구매를 만들지 않는다.

현재 통합 Meal 홈도 Timey 로고를 사용하며 Timey bundle에는 얌얌 전용 로고가 없다. 원본 참고 자산 `/Users/moonkong/dev/jy_yamyam/assets/images/logo_eng.webp`는 production 자산으로 복사/등록하지 않는다. P6-a에는 원본을 문서 폴더의 비교 패널에만 보관했고, 전체 Rider lockup/배경 효과가 작은 보조 표식에 불리해 B2는 텍스트 badge로 제시했다. 새 대형 로고 제작은 범위 밖이다.

**제품 소유자는 r1의 B2를 선택했다.** Timey master-brand 아래 Meal 소개 영역의 작은 `얌얌 · Yamyam` 표식을 기준으로 하며, 현재 시안의 여백·강조를 유지한다. 언어별 문구·줄바꿈·접근성 label은 이 위계를 유지하며 기존 현지화 원칙대로 정리하고 별도 제품 선택을 요구하지 않는다. 승인된 작은 sub-brand는 번역/브랜드 잔존 오류와 구분하고, 승인되지 않은 별도 앱 브랜드 표현은 정리한다.

### 2.6 실제 타이머 홈 복귀 조사와 최소 개선

2026-11-15 현재 작업 트리의 **통합 `sessionHandle != null` 경로**를 조사했다. 코드 근거이며 iOS/Android 실제 기기 조작 완료를 뜻하지 않는다.

| 항목 | Daily 근거 | Mealtime 근거 | 확인 결과 |
|---|---|---|---|
| 세로 탐색 | `lib/screens/timer_screen.dart:1759` PopScope·`:1770` AppBar | `lib/features/mealtime/screens/timer_screen.dart:1693` PopScope·`:1704` AppBar | 명시 `leading`은 없으나 home 위 route의 AppBar가 자동 BackButton을 표시하는 구조. `canPop: false`만으로 버튼이 없다고 판단하지 않음 |
| 가로 탐색 | 같은 파일 `:1937` onBack·`:2414` 화살표 | 같은 파일 `:1878` onBack·`:2275` 화살표 | 가로에도 보이는 back 버튼이 `_confirmExit`에 연결됨. canvas FittedBox 안이므로 작은 실제 화면의 target 크기·가림은 추가 검증 |
| 취소 없는 복귀 | 같은 파일 `:1126` `_confirmExit`·`:709` dispose 분기 | 같은 파일 `:981` `_confirmExit`·`:654` dispose 분기 | 통합 분기는 persist 후 `returnToSessionHome` 호출. 이 분기 자체에서 pause/cancel/clear/complete하지 않으며 화면 dispose는 handle detach·presentation lease 반납, root controller 유지 |
| origin home | `lib/shared/session/session_navigation.dart:37`, `lib/navigation/mode_navigation_controller.dart:69` | 두 mode 공용 | 현재 session의 mode home으로 복귀/재구성, selector까지 무조건 pop하지 않음 |

로컬 Flutter SDK의 AppBar 자동 leading 및 `PopScope` 구현도 확인했다. **iOS에서 `_allowExit == false`인 동안 swipe gesture를 유일한 복귀 수단으로 삼을 수 없다.** 화면 버튼 tap이 동작하는지 두 mode·세로/가로에서 검증한다. 기존 `test/shared/global_session_widget_test.dart`의 `real timer leaves to origin home, switches 100 times, retains one owner and SQLite session`은 Daily의 AppBar BackButton tap 후 같은 handle 유지 흐름을 다루며, Meal/iOS 실기기 검증을 대신하지 않는다.

현재 결론은 **홈 복귀 경로와 버튼이 이미 있으므로 중복 exit 버튼을 일괄 추가하지 않는다**이다. P6-a에서 현재 화면을 실제 크기로 확인하고 다음 최소안을 함께 제시한다.

- 기존 화살표가 충분히 명확하면 위치/도로/타이머 controls를 유지하고 tooltip·semantics를 `홈으로`/`타이머를 유지하고 홈으로`처럼 목적이 분명한 5언어 표현으로 검토한다.
- iOS·가로/작은 화면에서 버튼이 보이지 않거나 취소와 혼동되면 기존 leading/back 위치를 **화살표+`홈으로`**로 보강한다. label은 큰 글자에서 줄바꿈/공간을 검토하고 실제 hit target은 48×48 이상으로 유지한다. FittedBox 축소로 target이 부족한 경우 탐색 control만 안전 영역에 고정하는 최소안을 제시한다.
- 새 control은 기존 origin-home action/guard를 재사용한다. 단순 `Navigator.pop`으로 PopScope·저장 경계를 우회하거나 `canPop`을 무조건 true로 바꾸지 않는다. 타이머 내부 mode switcher, 도로/진행/보상/완료 control 재설계는 하지 않는다.
- **P6-a 확인:** 양 `_persistActiveSession()` helper는 예외를 내부에서 catch하고 void 반환하며 `_confirmExit()`는 그 후 홈 이동을 시도할 수 있다. 실패 시 안전한 이동 차단은 현재 보장되지 않는다. exit 저장 결과의 명시 전달, 실패/저장 중/stale 시 route 변경 0, 성공/동일 key durable 상태 확인 후 이동, 중복 tap·늦은 callback guard가 **필수 최소 보강**이다. [P6-a 보고서 §6](p6a_proposals/REPORT_KO.md)에 명세만 남겼으며 코드는 수정하지 않았다. 저장 실패/retry·동일 intent 검증 전 해결됐다고 수락하지 않는다. root ownership·원자 저장·복구 정책은 바꾸지 않는다.

`sessionHandle == null`인 기존 비통합 경로는 취소 확인 동작이 별도로 존재한다. 통합용 홈 복귀 개선을 release gate 밖의 동작 변경으로 확장하거나 두 경로를 같은 것으로 설명하지 않는다. 홈을 거쳐 다른 mode로 이동해도 running은 경과하고 paused는 유지하며, 결과 대기/미확인 outcome은 보존한다.

## 3. P5에서 유지할 세션·내비게이션 안전 계약

구현 근거와 미검증 범위는 [P5 보고서](P5_IMPLEMENTATION_REPORT_KO.md), 행동 계약은 [04 §4~7](04_UX_NAVIGATION_KO.md)를 따른다. UI 교체는 다음 계약을 약화하지 않는다.

1. `MaterialApp`·Navigator·root coordinator·purchase owner는 각각 하나다. 홈 전환은 `[selector, destination home]`으로 정리하며 홈/리스너/실행 controller를 누적하지 않는다. 직접 전환에 필요한 최소 callback/command만 조정한다.
2. running/paused/arrived 및 미확정 결과가 있어도 **홈 탐색은 가능**하다. switch는 start/pause/resume/cancel/complete/ack를 호출하지 않는다. session mode/ID/config·elapsed·pause·결과 intent·미확인 outcome을 보존하며 목적 home에서 복귀 링크를 유지한다.
3. 새 start만 P5 충돌 규칙을 적용한다: 돌아가기/명시 취소 후 시작/머무르기. 미확정 결과는 확인/머무르기 우선, 확정 intent는 동일 intent로 retry, commit된 미확인 결과는 active slot과 분리한다. 전환을 이유로 자동 취소·자동 지급·자동 ack하지 않는다.
4. navigation 직렬화·generation guard와 stale callback 차단을 유지한다. 빠른 교차 tap은 최종 유효 목적지만 반영하고 현재 항목 tap은 새 route를 만들지 않는다. 안전 guard가 차단하면 선택 표시도 현재 route와 일치해야 한다.
5. native 구매창 및 기존 modal/저장 경계의 이동 차단을 우회하지 않는다. disabled/busy 상태를 보이게·접근 가능하게 알리고 정상 dismiss 경로를 따른다. 장기 pending/restore의 기존 이동 허용과 단일 subscription은 유지한다.
6. cold launch/프로세스 재생성은 selector+복구 banner, warm resume는 기존 route다. 홈 back은 selector, deep/back/result는 origin home이다. 직접 전환을 last-mode 자동 진입 정책으로 확장하지 않는다.
7. 다른 mode에서 도착해도 banner와 단일 알람만 표시하며 결과 화면을 강제 push하지 않는다. 화면 ticker/video/audio·orientation/awake lease와 root 세션 수명 분리를 유지한다.
8. 기존 Mealtime/Daily 시간 범위·도착/조기/초과/미완료·스티커 선택/자동 지급·기록·목표·연결 삭제·프리셋·사진/차량·구매/복원을 보존한다. 두 보상 저장소를 합치지 않는다.
9. 타이머의 보이는 홈 버튼·Android back·iOS에서의 버튼 tap을 같은 안전한 origin-home 경로로 검증한다. navigation 자체는 세션 cancel/clear/complete/ack가 아니며 실패한 저장을 성공으로 표시하지 않는다. iOS swipe를 강제로 활성화해 탐색/저장 계약을 우회하지 않는다.

## 4. 현지화·반응형·접근성

### 4.1 현지화 완료 범위

- `ko`, `en`, `ja`, `es`, `pt_BR` 모두 selector 제목/설명/행동, switcher의 현재·목적 mode, 홈 헤더, 타이머 홈 복귀 label/semantics, 설정·복구/도착/미확인 결과·충돌/오류/busy·접근성 문구를 완성한다. 기존 timer/reward/history/purchase/parent gate 번들의 누락·승인되지 않은 별도 앱 브랜드·혼용 용어도 점검한다. 승인된 얌얌 mode 표식은 앱 브랜드 오류로 일괄 제거하지 않는다.
- 기존 Dart TextSet 방식에서 공용 `ModeTextSet`을 연결한다. 이미 5언어인 `SessionTexts`는 없는 것으로 재구현하지 않고 mode 용어를 공용 정의와 일치시키며 필요한 곳만 재사용한다. Daily와 Meal 번들 경계는 유지한다.
- 한국어 `식사 시간`/`일상 활동`, 영어 `Mealtime`/`Daily Activities`를 기준 개념으로 쓰되 다른 언어는 맥락에 맞는 자연스러운 표현을 검수한다. 짧은 label은 별도로 검수하고 full semantic name을 유지한다. `pt_BR`를 유럽 포르투갈어로 대체하지 않는다.
- key/placeholder 누락·한국어 fallback·잘린 label·번역되지 않은 semantics는 0건이어야 한다. 공용 차량팩과 mode별 스티커/기록을 혼동하지 않도록 설명을 맞춘다. 스토어 문구 초안 정리는 가능하나 게시/Console 수정은 하지 않는다.

### 4.2 검증 매트릭스와 품질 기준

| 축 | 필수 경우 | 기대 |
|---|---|---|
| 화면/상태 | selector, Meal home, Daily home; banner 없음/진행/미확인 결과/busy | mode 선택·주요 행동·복구 링크가 가려지지 않음 |
| 언어 | ko/en/ja/es/pt_BR | 같은 기능·상태 의미, 긴 문구도 읽기·조작 가능 |
| 휴대폰 | 320×568, 360×640, 390×844 logical 크기·safe area | 가로 overflow·잘림 0, 세로 scroll로 모든 동작 접근 |
| iPad/폭 변화 | portrait/landscape, 320/375 폭 Split View, 전체 폭 | 확대된 빈 헤더·과도한 로고 방지, 1/2열 전환 시 focus/상태 유지 |
| 글자 | 100%/130%/200% 및 OS 최대 접근성 크기 | scaling clamp 금지, label/행동 접근 가능; 큰 글자는 세로 재배치 |
| 입력/보조기술 | touch, VoiceOver, TalkBack, iPad keyboard/focus | 논리적 읽기·tab 순서, 현재 mode/목적/disabled 상태 안내, 전환 후 목적 헤더 focus |
| 타이머 탐색 한정 | Meal/Daily × iOS/Android × 세로/가로 × running/paused/arrived/결과 대기 | 보이는 버튼으로 취소 없이 origin home 복귀, 실제 target·동일 key/config/intent·pause 유지, running 경과 정상 |

자동 layout 검사는 세 화면에 대해 5언어×명시 크기×100/130/200% 조합을 실행하고, banner/busy 상태는 각 언어의 320 폭·200%와 iPad 세로/가로에서 추가 확인한다. OS 최대 글자 및 screen reader의 실제 동작은 기기/시뮬레이터 수동 결과로 별도 기록한다.

타이머는 전면 layout 검증 확장이 아닌 **홈 복귀 control 한정**으로 iOS/Android platform widget 검사·버튼 tap·동일 세션 재개를 추가한다. iPhone/iPad에서 swipe 없이 복귀·다른 mode 경유·복구, 작은 가로 화면/큰 글자 hit target, 도착/확정 intent·저장 오류·중복 tap·늦은 callback을 확인한다. 코드 조사·widget 결과·실제 기기 확인을 구분한다.

터치 target은 공용 기준 최소 48×48 logical px로 계획한다. 선택/비선택은 색 외에 형태·텍스트/아이콘·semantic selected 상태로 식별한다. 일반 텍스트 대비 4.5:1, 큰 텍스트·컨트롤 경계/선택 표시는 3:1을 검증 목표로 삼고 기존 palette 조합을 측정한다. 장식 그림은 중복 낭독에서 제외하고 의미 있는 그림/아이콘에는 번역된 label을 제공한다. hover·swipe·애니메이션만으로 기능을 발견하게 하지 않는다. 접근성 애니메이션 감소 설정도 존중한다.

## 5. 구현 순서와 산출물

| 단계 | 작업 | 완료 산출물/게이트 |
|---|---|---|
| P6-a 구체적 시각 제안·검토 | §2.4 세 화면의 실제 크기 시안·양 홈 S1/S2 비교·dropdown 평가·B1/B2 브랜드 비교·현재 타이머 탐색 확인/최소안 | **r1 제안 제출·검토 및 S1+B2/현재 여백/`홈으로` 글자 표시 선택 기록 완료**, §9 |
| P6-b 승인 시각안 구현 | 승인된 selector/header·두 홈 전환만 최소 적용, P5 guard 재사용; 승인한 경우에만 타이머 홈 control 최소 보강 | **구현 완료**, §10. native Flutter 11장, 1탭·동일 mode no-op·안전한 timer→home·stack/session 회귀 증거는 구현 보고서. 전체 수락은 P6-c/d 후 별도 |
| P6-c 5언어·제품 정리 | 공용 ModeTextSet, 기존 SessionTexts 용어 일치, 승인된 sub-brand 처리·기능 번들 점검, 홈 복귀 semantics·parent gate·설명 초안 | **구현·자동 검증 완료**, §11. 5언어 key/입력·브랜드 점검과 문구 정리. 원어민 최종 감수·기기/접근성 전체 검증은 후속 수락 범위 |
| P6-d 검증·인계 | 위 크기/글자/언어 매트릭스, 접근성·timer 탐색·P5/기존 양 mode 회귀, analyze | **자동 검증·최소 보강 및 수동 인계 완료**, §12·[보고서](P6D_IMPLEMENTATION_REPORT_KO.md). 실제 VoiceOver/TalkBack·기기/멀티태스킹 수락은 미완료. P6 전체·P7 출시 gate 유지 |

실제 변경 예상 경계는 `mode_selection_screen.dart`, `mode_home_header.dart`, 양 `home_screen.dart`의 헤더, `ModeNavigationController`와 `UnifiedModeShell`/`SharedModeHome`/`MealtimeHome`의 callback 연결, 관련 l10n·테스트다. 타이머는 §2.6에서 필요성이 확인·승인된 leading/back target·label과 exit 호출부의 최소 안전 보강만 예외로 허용한다. root 세션·보상 계산·저장·구매 owner를 UI 개선 명목으로 리팩토링하지 않는다. 새 의존성은 기본적으로 필요 없다.

## 6. 수용 기준 — 구현 후 증거로만 체크

- [x] A01 selector·Mealtime home header·Daily home header의 실제 자산/크기 시안을 제시하고 제품 소유자의 검토/승인 결과·시안 식별자를 기록했다. 프로토타입·아키텍처 비교·범위 승인·agy 리뷰를 시각 승인으로 간주하지 않았다.
- [x] A02 기존 Timey Rider 그림·색·로고를 사용한 제품 수준 selector에서 두 목적이 제목/그림/설명으로 구별된다. 390×844·기본 글자에 두 진입 행동이 scroll 없이 보이고 작은 화면/큰 글자는 scroll을 허용한다. 개발 안내가 제품 본문에 없다.
- [x] A03 양 홈의 최소 두 실제 시각 treatment(S1 segmented/S2 목적명 pill)를 390×844에서 나란히 비교하고 320×568·iPad·긴 label/200%도 제시했다. dropdown·세로 선택 대안과 target/탭 수를 평가하고 승인한 기본안/반응형 안의 이유를 기록했다.
- [x] A04 차단 사유가 없는 양 mode home에서 다른 home까지 1탭, selector 중간 노출 0. 동일 mode tap은 no-op이다. 부득이한 2탭 fallback은 별도 제약으로 보고한다.
- [x] A05 Timey Rider를 유일한 앱 브랜드로 유지하며 B1 통일 로고와 B2 작은 Yamyam sub-brand의 동일 크기 시안·시각적 장단점·제품 소유자 선택을 기록했다. 승인한 위계로 로고/여백/주요 동작을 맞췄으며 큰 로고 두 개의 경쟁·두 번째 splash가 없다.
- [x] A06 P5 전역 session/결과 intent·origin navigation·guard·banner/알람·lease 계약을 보존한다. 교차 전환 100회에도 route/owner 누적·ID 변경·자동 cancel/ack/award 0건이다.
- [x] A07 기존 Meal/Daily timer/reward/history/preset/profile·구매/복원/gate 회귀가 없다. 양 TimerScreen에서 iOS/Android·세로/가로의 보이는 control tap으로 origin home에 복귀하고 running/paused/결과 intent·동일 session key/config를 보존했다. 자동 cancel/clear/complete/ack·controller dispose 0건이며 저장 오류 시 필요한 이동 차단/retry를 검증했다. 타이머 개선은 탐색 최소 보강뿐이다.
- [x] A08 한국어·영어·일본어·스페인어·브라질 포르투갈어의 공용 UI/타이머 홈 복귀 semantics와 기존 번들 점검을 완료했다. key/placeholder 누락·한국어 fallback·승인되지 않은 별도 앱 브랜드 잔존 0건이며 승인한 mode sub-brand는 일관되게 처리했다.
- [ ] A09 작은 휴대폰·iPad 세로/가로/Split View·100/130/200% 글자 조합에서 overflow/잘림/접근 불가 동작 0건이며 OS 최대 글자도 수동 확인했다.
- [ ] A10 선택/전환·타이머 홈 복귀 target이 실제 표시 크기에서 48×48 이상이고 대비·VoiceOver/TalkBack·keyboard/focus·선택/disabled 안내를 확인했다. iOS swipe에 의존하지 않으며 색만으로 구별하는 상태가 없다.
- [x] A11 관련 widget/navigation/localization 회귀 및 `flutter analyze --no-pub`·`flutter test --no-pub` 결과를 기록하고 실패 원인/범위·미실행을 구분했다. P5 과거 통과를 P6 증거로 재사용하지 않았다.
- [x] A12 P6-a 시각안·switcher·브랜딩 검토/승인을 거친 후 P6-b 최종 UI를 구현했고, 전후 캡처·승인 시안과 차이·수동 확인 목록을 남겼다. 승인 대기/미응답을 완료로 표시하지 않았으며 P6 완료를 release gate 해제/P7 출시 수락으로 간주하지 않는다.

## 7. 구현 후 사용자가 확인할 영역

1. 새 실행의 selector에서 두 mode의 목적·그림·진입을 확인하고 첫 안내/이름이 반복되지 않는지 확인한다.
2. 양 홈 헤더·로고·설정·주요 시작 동작과 1탭 왕복 전환을 확인한다. 현재 mode를 다시 눌렀을 때 화면이 다시 열리지 않아야 한다.
3. iOS/Android·세로/가로에서 **화면에 보이는 타이머 홈 복귀 control**을 눌러 running/paused/도착/결과 대기 중 취소 없이 복귀·다른 mode 경유·재개되는지 확인한다. 구매창/장기 pending/restore·저장 오류 중 이동 규칙도 확인한다.
4. 5언어·작은 휴대폰·iPad 회전/Split View·큰 글자·VoiceOver/TalkBack에서 선택/전환/복구/시작을 조작한다.
5. 기존 양 mode의 타이머·보상·기록·구매/복원 흐름이 유지되는지 확인한다. 실제 store·물리 기기의 최종 검증은 P7 기록과 연결한다.

## 8. 제품 소유자의 선택과 이번 검증 범위

- **승인된 것:** P6 전체 범위, 공용 진입/홈 헤더 개선·1탭 우선·기존 기능/P5 보존·5언어/접근성·타이머 전면 재디자인 제외.
- **모드 탐색:** S1 compact segmented. 큰 글자에서는 같은 두 항목을 세로로 재배치하고 1탭 선택을 유지한다.
- **브랜딩:** B2. Timey Rider만 앱 브랜드로 쓰고 Meal 안에 r1의 작은 얌얌 표식을 유지한다.
- **여백·강조:** 현재 r1 수준을 유지한다. 화면 크기·번역·접근성에 따른 미세 수치 조정은 같은 방향에서 처리하며 추가 제품 선택을 요구하지 않는다.
- **타이머 탐색:** 기존 복귀 위치에 `홈으로` 글자를 보이게 한다. 실패 시 이동 차단·동일 세션 보존·실제 target 확보는 필수 구현/검증 사항이다.
- **추가 제품 선택:** 현재 없음. 선택한 방향을 바꿔야 하는 실제 제약이 확인될 때만 근거와 대안을 보고한다. 이 선택 기록만으로 P6-b/c/d 구현을 시작하지 않는다.

이전 계획 개정에서는 두 TimerScreen·공용 navigation·로컬 Flutter SDK 소스를 조사했다. `flutter test --no-pub test/shared/global_session_widget_test.dart --plain-name 'real timer leaves to origin home, switches 100 times, retains one owner and SQLite session'`는 **당시 1개 통과**했다. 이는 Daily AppBar 복귀·동일 handle·100회 전환 범위이며 Meal/iOS 실제 조작 증거가 아니다. P6-a의 정적 시안·확인 결과는 아래 §9에 기록한다. P6-a 당시에는 실제 구현·기기·접근성 검증이 없었다. 이후 P6-b 구현·검증은 §10을 따르며 과거 P5 통과를 새 시각안/기기 검증 결과로 재사용하지 않는다.

## 9. P6-a r1 제출·제품 소유자 선택 기록

- **산출물:** [갤러리](p6a_proposals/index.html), [기본 3화면](p6a_proposals/png/overview.png), [S1/S2 비교](p6a_proposals/png/switcher-comparison.png), [B1/B2 비교](p6a_proposals/png/branding-comparison.png), [비교·자산·치수·안전 보고서](p6a_proposals/REPORT_KO.md).
- **후보와 선택:** S1/S2·B1/B2·dropdown을 비교했다. 제출 당시 권고는 S1+B1이었지만 **제품 소유자의 실제 선택은 S1+B2, 현재 여백 유지, `홈으로` 글자 표시**다. 과거 추천/미승인 표기가 있는 PNG는 제출 당시 비교 자료로 보존한다.
- **시안 확인:** 35개 viewport, 6개 전체 scroll, 3개 비교 PNG. 작은 phone·iPad 세로/가로·Split View·긴 번역·200%를 포함한다. 390×844·100%에서 5언어 모두 두 mode 진입 행동이 첫 safe viewport 안이다. 정적 시안의 이미지 load·가로 overflow·주요 target을 확인했으며 P6-d 실행으로 간주하지 않는다.
- **안전 보강:** 현재 timer exit는 저장 실패를 성공과 구분하지 못해 홈 이동을 시도할 수 있다. 성공 결과 확인·실패 시 현재 화면/retry·동일 session/intent 보존·중복/stale guard가 필수다. 이번에는 보고만 했으며 앱 동작은 변경하지 않았다.
- **남은 선택:** 현재 추가 제품 선택 없음. 실패 시 이동 차단·실제 target 확보·번역/반응형 미세 조정은 구현/검증으로 처리한다.
- **P6-a 종료 시점:** 시각안 제작·비교/측정 제출 및 제품 소유자 선택 기록 완료. 이 단계에서는 선택만 문서에 기록했고 P6-b/c/d는 시작하지 않았다. 이후 P6-b 진행은 아래 §10을 따른다.

## 10. P6-b 구현 결과와 다음 단계 경계

- 제품 소유자의 P6-b 한정 구현 지시에 따라 S1 직접 전환, B2 작은 얌얌 표식, r1 selector/양 홈 헤더, 양 타이머의 보이는 `홈으로`와 저장 실패·중복·stale 이동 guard를 구현했다.
- [구현 보고서](P6B_IMPLEMENTATION_REPORT_KO.md), [r1 대조 갤러리](p6b_evidence/index.html), [검증 결과](p6b_evidence/unit-tests.json), [변경·보존 근거](p6b_evidence/source-manifest.json)에 현재 소스의 증거를 남겼다. 전체 테스트 1,055개 통과/1개 opt-in skip, 별도 opt-in 1개 통과, analyze 및 Android debug/iOS simulator 빌드 통과다.
- P6-c/d/P7은 수행하지 않았다. 새 control에 필요한 5언어 문구는 기존 `SessionTexts`로 연결했지만 공용 번들 통합·번역/브랜드 전체 검수·기기/글자/보조기술 매트릭스 완료로 간주하지 않는다. A01~A12 전체 수락 체크는 유지한다.
- release gate, SQLite 스키마, Bundle/IAP ID, 구매/복원 정책, 버전/빌드 번호, 기존 자산은 유지했다. Yamyam 저장소 수정·commit·push는 하지 않았다. 추가 제품 선택 없이 P6-c 인계 가능하며 현재 작업은 P6-b에서 종료한다.

## 11. P6-c 결과와 P6-d 인계

- 2026-11-19 사용자 지시에 따라 P6-a(`76ef7d4`)·P6-b(`8314788`)를 각각 커밋한 뒤 P6-c만 수행했다. P6-b의 미착수·commit 미수행 기록은 당시 상태이며 현재 상태는 이 절을 따른다.
- 양 bundle이 같은 공용 `ModeTextSet`을 사용하고 `SessionTexts`가 이에 위임한다. selector/header/switcher·settings 목적명·홈 복귀·busy/오류/세션 용어와 semantics를 5언어로 정리했다.
- Timey Rider만 앱 브랜드로 유지하고 작은 Yamyam mode identity는 보존했다. Meal의 독립 앱처럼 읽히던 onboarding/가이드와 공용 라이더 이미지 가져오기 문구를 수정했다. 통합/비통합 가이드는 실제 exit 동작에 맞춰 분리하며 구매/부모 확인 구현은 유지한다.
- [구현 보고서](P6C_IMPLEMENTATION_REPORT_KO.md), [제품 설명 초안](P6C_PRODUCT_COPY_DRAFT_KO.md), [검증 요약](p6c_evidence/verification.json), [번들 점검](p6c_evidence/localization-audit.json), [보존 비교](p6c_evidence/preservation.json)를 제공한다. 자동 점검은 125개 번들·3,805개 public 문구 멤버이며 새 locale 테스트26개를 추가했다.
- P6-d/P7·원어민 최종 감수·기기/글자/보조기술 전체 매트릭스·실제 store·출시 gate 해제는 미실행이다. 추가 제품 선택 없이 P6-d로 인계할 수 있고 A01~A12 전체 수락 체크는 후속 증거까지 유지한다.

## 12. P6-d 자동 검증·수동 인계 — 전체 수락은 대기

- 사용자 다음 단계 지시에 따라 P6-d의 native/widget 매트릭스와 최소 접근성 보강을 수행했다. [보고서](P6D_IMPLEMENTATION_REPORT_KO.md), [native 갤러리](p6d_evidence/index.html), [검증 요약](p6d_evidence/verification.json)에 현재 결과·재현 명령·범위를 기록한다. 앞 절의 P6-d 미착수 표기는 각 단계 종료 당시 기록이다.
- 실제 양 홈/selector를 5언어·8 logical viewport·100/130/200%로 검증하고 진행/도착/결과/busy banner, 같은 running/paused session의 세로/가로 홈 복귀, keyboard·reduce motion·대비를 확인했다. iPad OS 최대 Dynamic Type와 Android의 실제 system Back도 별도 실행했다.
- 실제 발견한 문제만 최소 수정했다: S1 keyboard focus/outline·route semantics, 공유 banner의 대비·세로 배치/높이 제한/스크롤/busy 표시, 큰 글자 timer home의 toolbar 높이, 통합 Meal 시작 글자 대비와 Reduce Motion. 타이머 저장·실패/retry guard 본문과 P5 소유권·DB·구매 정책은 유지한다.
- 위 체크 중 A01~A08/A11/A12는 시각 선택 기록과 명시한 자동 검증·구현 경계의 증거로 체크했다. **A09/A10은 실제 VoiceOver/TalkBack, iPad keyboard/회전/Split View와 물리 기기 수락이 남아 미완료다.** 원어민 최종 문구 감수도 별도로 남긴다.
- 제품 소유자의 추가 디자인 선택은 현재 없다. 보고서 M01~M05를 확인해야 P6 전체 gate를 판단할 수 있다. P7/실제 store/출시 작업과 release gate 해제는 수행하지 않았다.
