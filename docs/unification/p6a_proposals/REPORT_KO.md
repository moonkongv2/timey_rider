# P6-a 시각 제안 r1 — 제출·선택 기록 완료 / 구현 전

작성: 2026-11-15. **P6-a 시각 제안만 수행했다. P6-b/c/d는 수행하지 않았다.**
Timey Rider는 유일한 앱 브랜드다. 제출 후 제품 소유자는 **S1+B2, 현재 여백 유지, 타이머 `홈으로` 글자 표시**를 선택했다. 아래 비교·추천·PNG는 제출 당시 자료이며, 현재 결정은 이 문서 §8과 P6 계획에 기록한다. 구현·기기 검증·P6 전체 완료 승인을 뜻하지 않는다.

## 1. 바로 보기

- [시각 제안 갤러리](index.html): 실제 크기 frame, S1/S2·B1/B2·dropdown·작은 phone·iPad·5언어·200% 비교.
- [기본 3화면 PNG](png/overview.png): 초기 선택, Mealtime 헤더, Daily Activities 헤더.
- [S1/S2 양 모드 비교 PNG](png/switcher-comparison.png), [B1/B2 비교 PNG](png/branding-comparison.png).
- [작은 phone 선택 — 전체 scroll](png/entry-ko-320-full.png), [iPad 가로 선택](png/entry-ipad-landscape.png).
- [긴 pt_BR의 S1](png/meal-s1-pt-br.png), [긴 pt_BR의 S2](png/meal-s2-pt-br.png).
- [320px·200% S1 전체](png/meal-s1-large-320-full.png), [S2 전체](png/meal-s2-large-320-full.png).
- [화면별 측정](measurements.json), [case 목록](cases.json), [원본 자산·hash 목록](asset-manifest.json).

![기본 3화면 제안](png/overview.png)

HTML은 이 디렉터리 전체를 유지한 채 `index.html`을 브라우저로 열면 동작한다. 외부 network·CDN·package 설치는 필요 없다. phone frame은 logical px 1:1, iPad frame은 갤러리에서만 축소하고 PNG는 명시한 실제 크기로 제공한다. 별도 화면 링크는 브라우저 창 크기에 반응한다.

**홈 시안의 구현 경계:** 브랜드 행·switcher·mode 소개가 P6 개선 대상이다. 그 아래 차량/라이더·기본 식사 시작/활동 타이머·빠른 코스는 기존 기능의 맥락을 보여주는 축약 참고다. 실제 Meal 차량 grid·식재료 picker·Daily builder/preset·기록/스티커를 교체하거나 축소하는 명세가 아니며, 하단 본문 재배치를 승인 대상으로 묶지 않는다. 설정·타이머 시작·구매·저장은 연결하지 않았다. 모드 링크만 같은 정적 시안 사이를 이동한다.

## 2. 시각 비교와 권고

| 안 | 구체적 표현 | 측정·장점 | 비용·제약 | 권고 |
|---|---|---|---|---|
| S1 compact segmented | 음식/활동 기존 그림 + 두 mode label, 현재 항목은 밝은 면·brown 테두리·orange 점으로 표시 | 390px에서 전체 높이 **58px**, 각 항목 최소 48px. 현재와 목적지가 함께 보이고 직접 1탭 | 긴 번역에서 줄 수 증가. 200%에는 두 항목을 세로로 배치 | **기본 권고**, 최종 승인 아님 |
| S2 목적명 pill | 작은 `현재 · mode` badge + `다른 mode로` 전체 폭 pill | 목적 행동이 명시적이며 양방향 직접 1탭 | 한국어 390px에서 **86.2px**, S1보다 **28.2px** 증가. 현재 mode가 badge·소개에서 반복됨 | 명시적 목적지 표현을 선호할 때 대안 |
| Dropdown | 현재 label + 열림 menu의 두 mode/선택 체크 | 폭 부담이 작음 | 다른 mode가 숨고 열기→선택 **2탭**, menu focus·닫기 비용 | 기본안 비권고, 열림/닫힘 시안 제공 |
| B1 통일 Timey 로고 | selector·양 홈에 동일 126×86 로고, mode 제목/그림/배경색으로 목적 구별 | 가장 단순한 위계·작은 화면의 공간 여유 | Meal의 얌얌 이름 친숙함은 사라짐 | **기본 권고**, 최종 승인 아님 |
| B2 Timey + 작은 Yamyam | 같은 Timey 로고, Meal 소개에만 12px `얌얌 · Yamyam` badge | 익숙한 이름을 조용히 보존, 별도 앱 로고 없음 | 소개 높이 **+32.8px**, 중복 이름·번역/낭독·다른 앱 오인 검토 필요 | 친숙함 보존이 중요할 때 선택 가능 |

![S1/S2 비교](png/switcher-comparison.png)

![B1/B2 비교](png/branding-comparison.png)

제출 당시 추천 조합은 **S1+B1**이었다. 제품 소유자는 비교 후 **S1+B2**를 선택했다. 작은 header 안에서 현재/목적 mode를 함께 보이고 Meal의 작은 얌얌 정체성을 유지한다. Timey 앱 이름·아이콘·splash·공유 설정/구매 정체성은 같으며 큰 로고 두 개는 두지 않는다.

## 3. 화면 치수·행동 가시성

모든 수치는 이번 HTML 제안의 CSS logical px 측정이며 Flutter 확정 토큰이 아니다. 기기 safe area는 시안에서 phone 390×844에 top 47/bottom 34, 작은 320×568에 top 20/bottom 0, iPad에 top 24/bottom 20을 가정했다. 실제 OS inset은 구현 시 MediaQuery/SafeArea를 따른다.

| 요소 | 390×844 기준 제안 |
|---|---|
| 공용 content 폭·padding | 350px / 좌우 20px; 작은 phone 좌우 16px |
| 브랜드 로고 | 126×86 box, 원본 종횡비 유지·contain, 추가 확대/음수 offset 없음 |
| 설정 target | 48×48, 기존 설정 그림 34×34 |
| 브랜드 아래 간격 | 16px, 공통 AppSpacing 단위 사용 |
| S1 | x=20, y=157, 350×58; 항목 min-height 48 |
| S2 | x=20, y=157, 350×86.2; 목적지 pill min-height 52 |
| B1 소개 영역 아래 | S1 y≈291.9 / S2 y≈320.1 |
| B2 소개 영역 아래 | S1 y≈324.7 / S2 y≈352.9 |
| selector card | 공용 radius 24, 안쪽 padding 16, 두 카드 간격 16 |
| selector 행동 | 카드 전체가 선택 target. 보이는 CTA 영역 316×48 |
| 390 한국어 CTA 위치 | Meal y≈414.1~462.1 / Daily y≈634.1~682.1 |
| iPad | 바깥 wrapper max 760 / 안쪽 content max 720, 카드 2열·간격 24; 로고 크기는 유지 |

**390×844·100%에서는 5언어 모두 두 mode 진입 행동이 scroll 없이 보인다.** 한국어·일본어 Daily CTA 하단은 약 682.1px, 스페인어·브라질 포르투갈어는 약 700.9px로 bottom safe area 시작 810px보다 위다. 영어 값은 [측정 JSON](measurements.json)에 기록했다. 새 타이머 시작이 아니라 선택한 mode home 진입이다.

320×568에서는 Daily 진입을 보려면 scroll이 필요하며 이를 허용한다. 200%에서는 글자를 줄이거나 label을 자르지 않고, S1은 세로 2항목·S2는 자연스러운 줄바꿈을 사용한다. 320px·pt_BR·200% switcher 높이는 S1 약 179.6px / S2 약 245.2px다. iPad는 본문을 중앙의 읽기 쉬운 폭에 두며 화면 전체 폭만큼 로고/버튼을 늘리지 않는다. 375×1024 Split View의 진행 banner도 별도 시안에 포함했다.

## 4. 실제 디자인 자산과 타이포그래피

| 원본 | 시안 용도 |
|---|---|
| `assets/images/timey_rider_logo.webp` | 세 화면 공통 master-brand, 원본 그대로 |
| `assets/images/vehicle_bus.webp` | Daily 진입 그림과 두 홈의 같은 공유 차량·라이더 맥락 |
| `assets/images/riders/rider_bus.webp` | 기존 그려진 라이더 썸네일, 개인 사진 새 사용 없음 |
| `assets/mealtime/images/ingredient_markers.webp` | Meal 진입의 음식 코스·기존 라이더 그림 |
| `assets/mealtime/images/ingredients/egg.webp` | Meal 선택 아이콘/장식 |
| `assets/images/markers/footprints.webp` | 활동 mode 아이콘 |
| `assets/images/icon_setting_rgba.webp` | 공용 설정 진입 |
| 원본 Yamyam `assets/images/logo_eng.webp` | 갤러리의 원본 검토 패널에만 표시, 최종 앱 자산으로 채택하지 않음 |

기존 Yamyam 이미지는 전체 `Yamyam Rider` lockup과 배경 효과를 포함해 작은 보조 표식으로 축소할 때 읽기·위계가 불리하다. B2에는 이를 대형 로고로 쓰거나 편집한 새 로고를 만들지 않고, 작은 텍스트 badge를 제안한다. 한국어/영문 병기 유지·언어별 표현은 제품 소유자 선택 후 검수한다.

`lib/theme/app_theme.dart`는 별도 fontFamily를 지정하지 않고 Flutter 기본 플랫폼 본문 폰트를 사용한다. 시안은 iOS에 대응하는 시스템 sans 및 한국어/일본어 fallback을 사용했다. 등록된 `CalSans-Regular.ttf`와 OFL은 제안 폴더에 원본 보관했지만 **실제 앱 본문이 CalSans라는 근거가 없어 모든 텍스트에 강제 적용하지 않았다**. macOS Chrome과 Flutter native의 정확한 glyph 폭·비선형 TextScaler 일치는 주장하지 않는다.

색은 기존 cream `#FFF8EF`, orangeDeep `#FF7A3D`, yellow `#FFF1B8`, sky `#DFF1FF`, brown900/700/500을 중심으로 사용했다. radius 16/20/24와 spacing 4/8/12/16/20/24는 기존 theme 계열이다. 제안 primary action의 brown900/orangeDeep 대비는 약 **4.75:1**, 흰색/brown900은 **12.30:1**, 보조 badge brown500/yellow는 **5.02:1**이다. S1 선택 테두리는 기존 brown700로 보강했고 orange 점은 보조 강조다. 이는 일부 후보 조합의 정적 색 계산이며 앱 전체 접근성 인증이 아니다.

원본은 수정하지 않고 제안 폴더에 필요한 파일만 복사했다. [asset-manifest.json](asset-manifest.json)의 SHA-256으로 원본과 동일함을 확인할 수 있다. production manifest·pubspec·앱 bundle에는 추가하지 않았다.

## 5. 실제 타이머 탐색 조사와 필요한 최소 개선

두 mode의 현재 `TimerScreen`과 navigation/store adapter를 읽었다. 통합 `sessionHandle != null` 경로와 기존 비통합 경로를 구분한다.

| 확인 | 코드 근거 | 결론 |
|---|---|---|
| 세로 back | Daily `timer_screen.dart:1759~1775`, Meal `:1693~1709` | home 위 Timer route의 AppBar가 자동 BackButton을 표시. 명시 leading이 없다고 버튼 부재로 판단하지 않음 |
| 가로 back | Daily `:1937`, `:2414`, Meal `:1878`, `:2275` | 명시 화살표가 `_confirmExit` 호출 |
| 취소 없는 origin home | Daily `:1126`, Meal `:981`; `shared/session/session_navigation.dart:37`, `mode_navigation_controller.dart:69` | 통합 분기는 persist 후 원래 mode home. 자체 cancel/clear/complete/ack 호출 없음 |
| root owner 보존 | Daily dispose `:709`, Meal `:654` | 화면은 detach·presentation lease 반납, root controller는 유지 |
| iOS swipe | `PopScope(canPop: _allowExit)` 기본 false, 로컬 Flutter PopScope/AppBar 소스 | swipe가 감지되지 않을 수 있으므로 **보이는 버튼**을 독립적인 복귀 수단으로 유지 |
| 실제 가로 target | 두 파일 `_landscapeCourseCanvasSize = Size(1200, 520)`, canvas 안 FittedBox·IconButton | 48px canvas target도 축소될 수 있음. 예: 가용 폭 812이면 비율≈0.677, 48px가 약 32.5px가 되는 정성/기하 위험. 실제 기기 hit rect 측정은 아직 안 함 |

**최소 시각안:** 기존 leading/back 자리에 `← 홈으로` 또는 목적이 명확한 tooltip/semantics를 검토한다. 별도 두 번째 exit·타이머 내 mode switcher는 추가하지 않는다. 가로에서 실제 target이 48 미만이면 탐색 control만 FittedBox 밖 안전 영역에 고정하고 도로·시간·완료·보상 화면은 그대로 둔다. [갤러리의 control 상세](index.html#timer)는 전체 타이머 재디자인이 아니다.

현재 켜진 시뮬레이터는 결과 화면이었다. 읽기 전용 캡처만 참고했고 화면을 이동·재시작·초기화하지 않았다. 이를 양 타이머의 실기기 복귀 검증으로 기록하지 않는다. 기존 Daily 복귀 테스트의 과거 통과는 계획에 남아 있으나 이번 P6-a에서 새로운 native flow test를 수행하지 않았다.

## 6. 필수 안전 보강 — 저장 실패 후 홈 이동 시도 차단

**확인된 구현 공백:** Daily `_persistActiveSession()`(`:1520`)와 Meal 동명 helper(`:1370`)는 저장 예외를 catch하고 `Future<void>`로 돌아온다. 양 `_confirmExit()`는 그 반환을 기다린 뒤 `mounted`만 확인하여 `returnToSessionHome()`을 호출한다. Meal의 `_sessionSaveFailed`는 다른 controls를 제한하지만 이 exit 분기를 막지 않는다. 즉 저장 실패를 성공과 구별하지 못해 홈 이동을 시도할 수 있고, 오류 안내도 이동으로 눈에 띄지 않게 될 수 있다. 이미 세션 손실이 재현됐다는 뜻은 아니지만 **현재 코드로 ‘저장 실패 시 안전한 이동 차단’을 보장할 수 없다.**

P6-b 이후 별도 최소 보강 범위로 다음을 필수로 기록한다. 이번에는 **코드 수정·실패 주입 테스트를 하지 않았다.**

1. exit용 저장 결과를 성공/실패로 명시적으로 전달한다. 기존 private helper의 bool 결과 또는 같은 범위의 exit helper로 한정하고, 예외를 보여준 뒤 성공처럼 반환하지 않는다.
2. 실패·저장 중·stale view이면 **홈 route 변경 0회**. 동일 key/config/intent와 running/paused 상태를 root에 보존하고 현재 화면에서 오류·retry·머무르기를 제공한다. retry 전까지 자동 cancel/ack/award하지 않는다.
3. 이미 완료/확정 intent라 저장 helper가 일찍 return하는 경우도 무조건 성공으로 간주하지 않는다. 기존 coordinator/store가 해당 key의 durable 상태를 확인한 경우에만 이동 가능하며, 미확정/저장 중 intent를 이전 snapshot으로 덮지 않는다.
4. 중복 tap을 막는 exit-in-flight와 await 후 mounted/current-route/handle-generation 검사를 둔다. 기존 coordinator queue·navigation 직렬화·구매/modal guard를 재사용하고 이전 callback이 새 mode/route를 이동시키지 못하게 한다.
5. 세로 버튼·가로 버튼·Android back 모두 같은 결과 확인 경로로 모은다. iOS `canPop=true`나 무조건 pop으로 우회하지 않는다. DB schema·구매 owner·세션 정책은 변경하지 않는다.

검토용 의사코드이며 구현이 아니다:

```text
홈 복귀 요청 → 중복 요청 차단 → 현재 session/view로 저장 시도
  실패/저장 중/유효하지 않은 view → 현재 화면 유지 + 오류/재시도
  저장 성공 또는 동일 key의 durable 상태 확인
    → 현재 route/view·기존 navigation guard 재확인
    → origin mode home 복귀
```

향후 필요한 최소 검증: 양 mode 저장 Future 실패 시 홈 이동 0·동일 session 유지, retry 성공 시 이동 1회, paused 불변/running 경과 정상, pending completion 보존, 빠른 중복 tap·stale callback·native 구매창 guard, iOS/Android·세로/가로의 보이는 control. **이 보강 전에는 안전 문제가 해결됐다고 수락하면 안 된다.**

## 7. 제안 산출물 확인 범위

- 35개 viewport case와 6개 전체 scroll PNG, 3개 비교 PNG를 생성했다. 390×844, 320×568, 375×1024, 834×1194, 1194×834 및 ko/en/ja/es/pt_BR·100/200% 예시를 포함한다.
- 정적 HTML에서 가로 overflow 0, 이미지 load 실패 0, 주요 선택/전환/settings target 48 미만 0을 측정했다. 390×844·100%의 5언어 진입 CTA는 모두 첫 viewport safe area 안이다. 작은 phone/200%에서 필요한 scroll은 허용했다.
- 기본 3화면·브랜딩 비교·iPad 가로·긴 pt_BR·200% 전체 scroll을 직접 시각 확인했다. 전체 scroll PNG는 가짜 시스템 home indicator를 숨겨 본문을 가리지 않게 했으며 viewport PNG는 기기 inset을 표현한다.
- 내장 브라우저는 연결 오류로 사용하지 못해 로컬 Chrome headless로 렌더링했다. 초기 비교 이미지의 완료 대기를 수정한 뒤 최종 이미지를 다시 생성했다. 서버/공개 게시/외부 업로드는 없다.
- 이는 **P6-a 시안 산출물의 확인**이다. P6-d matrix 수행, 실제 Flutter 화면/VoiceOver/TalkBack·비선형 글자 확대·실제 store·기기 회귀 통과가 아니다. 번역은 시안용 초안이며 P6-c 완료가 아니다.
- production Flutter UI·session logic·DB/schema·purchase behavior·pubspec·기존 자산은 수정하지 않았다. 새 dependency·commit/push·release gate 변경도 없다.

## 8. 제품 소유자 선택 기록

제품 소유자 응답: `S1, B2, 지금 정도 여백 좋음, 홈으로 글자도 보이게.`

1. **S1:** compact segmented, 큰 글자는 같은 선택 모델을 세로로 배치한다.
2. **B2:** Timey master-brand와 Meal 소개 안 작은 `얌얌 · Yamyam` 표식을 r1 위계로 유지한다.
3. **여백·강조:** 현재 시안 수준을 유지한다. 화면 크기·긴 번역·접근성에 따른 수치·줄바꿈 조정은 이 방향 안에서 처리한다.
4. **타이머:** 기존 복귀 위치에 `홈으로` 글자를 보이게 한다. 실제 target·저장 실패 guard는 필수 보강이지 추가 디자인 선택이 아니다.

**현재 추가 제품 선택은 없다.** 선택한 방향의 변경이 필요한 실제 제약이 발견될 때만 근거와 대안을 보고한다. 기존 PNG의 미승인 표기는 제출 당시 이력이다. **이번에는 선택 기록만 반영했고 P6-b/c/d는 시작하지 않았다.**
