# P6-c 구현 보고서

작성: 2026-11-19. 기준 커밋: `8314788` (P6-b). 사용자 지시에 따라 기존 작업을 단계별 커밋한 후 **다음 단계 P6-c만 구현했다**. P6-d/P7·release gate 해제·스토어 게시·push는 수행하지 않았다.

## 1. 단계별 커밋과 산출물

| 단계 | 커밋 / 산출물 |
|---|---|
| P6-a | `76ef7d4` — 계획 개정, 실제 크기 시각 제안, S1/S2·B1/B2 비교와 제품 소유자 선택 기록 |
| P6-b | `8314788` — 승인 S1+B2 UI, 안전한 timer exit, 회귀 테스트, native 캡처11장·검증 보고서 |
| P6-c | 공용 5언어 번들·제품/브랜드 문구·semantics·가이드 정리, 아래 검증·제품 설명 초안. 별도 단계 커밋으로 기록 |

P6-b 캡처와 실행 로그는 기존 ignore 규칙 때문에 누락되지 않도록 해당 파일만 명시적으로 포함했다. 원본 폰트 라이선스와 실행 로그의 출력 공백은 원문 그대로 보존했다. 새 제품 설명은 [5언어 초안](P6C_PRODUCT_COPY_DRAFT_KO.md)에 있으며 스토어 등록값은 변경하지 않았다.

## 2. 공용 언어 경계

- [ModeTextSet](../../lib/shared/l10n/text_sets.dart)과 ko/en/ja/es/pt_BR의 명시적 구현을 추가해 양 `AppTextBundle.mode`에서 같은 번들을 사용한다. mode 제목·선택 화면·헤더·switcher·settings 목적명·timer home·오류/busy·복구/충돌/결과 안내를 같은 정의로 연결했다.
- 기존 `SessionTexts`는 공용 번들에 위임한다. inline 5언어 인자와 한국어 badge 상수를 제품 UI에서 제거하고 영어·스페인어·브라질 포르투갈어의 결과1개/여러 개 표현도 구분했다.
- Daily와 Mealtime의 timer/reward/history/purchase 텍스트 인터페이스·번들은 별도로 유지한다. 저장·결과·보상·구매 정책이나 모델은 합치지 않았다. 지원 언어5개는 각각의 명시적 번들로 resolve하며 기존 미지원 언어의 영어 fallback과 `pt`의 브라질 포르투갈어 해석은 유지한다.

## 3. B2·프로필·제품 안내 정리

Timey Rider를 유일한 앱 이름으로 유지했다. Meal의 onboarding·가이드에서 Yamyam을 독립 앱처럼 소개하던 문구를 **Timey Rider의 식사 모드**로 바꾸고, 작은 sub-brand는 유지했다.

| 대상 | 처리 |
|---|---|
| B2 badge | 한국어는 승인된 `얌얌 · Yamyam`, 다른 언어는 작은 `Yamyam`. 읽기 label은 각 언어로 “Timey Rider의 식사 모드” 관계를 안내 |
| Meal 한국어 코스·기록 | 이전 `냠냠` 표기를 승인된 `얌얌`과 맞춤. getter/데이터 ID는 유지 |
| Meal onboarding·가이드 | app-level `Yamyam Rider`/`냠냠 라이더` 제거. 가이드에서 Yamyam은 식사 mode identity로 소개 |
| 공용 라이더 설정 | Mealtime의 “업로드”를 기존 Daily의 기기 이미지 “선택/가져오기”로 맞춤. 기존 Daily의 로컬 저장·외부 서비스·시스템 백업 안내를 재사용하며 사진 처리나 권한 동작은 변경하지 않음 |
| 일본어 홈 label | 양 common 번들과 timer home의 `ホームへ` 일치 |

통합 경로의 사용자 가이드에는 직접 모드 전환, 전역 timer1개, shared rider/차량팩과 mode별 sticker/history/goal, 보호자 확인 후 구매/복원을 설명한다. timer 안내도 **홈 복귀는 취소가 아니고 실행 시간은 계속 흐르며 paused는 유지**, 저장 실패 시 화면 유지·retry, 결과 자동 확인 없음으로 맞췄다.

`SharedAppScope`가 있는 통합 경로에서만 새 모드/exit 설명을 사용한다. 기존 비통합 경로의 back 취소 확인 설명은 유지해 release gate 밖의 동작과 안내가 엇갈리지 않게 했다. 양 경로의 가이드를5언어 테스트로 구분했다. 부모 확인·구매 bundle과 gate 구현은 변경하지 않았다.

## 4. 접근성 문구

- S1의 현재 mode·목적 mode label을 현지화했다. 선택 상태와 실제 버튼 동작이 같은 semantic node에서 읽히도록 `MergeSemantics`로 묶었다. 현재 항목 no-op와 기존 busy guard는 유지한다.
- 선택 카드는 mode·설명·진입 행동을 한 번만 읽고 줄바꿈은 낭독용 공백으로 바꾼다. 장식 이미지는 기존 중복 낭독 제외를 유지한다.
- timer의 보이는 `홈으로` label과 “타이머를 취소하지 않고 홈으로” 의미를 구분해 현지화했다. 저장 중에는 대기 문구와 비활성 상태를 제공한다. 실제 timer exit callback과 안전 guard는 P6-b 그대로다.

이번 semantics tree 검사와 locale별 기능 검증은 P6-c 변경에 필요한 범위다. VoiceOver/TalkBack 실제 발음·focus 이동·키보드·대비·OS 최대 글자 검증을 완료했다는 의미는 아니다.

## 5. 검증과 한계

현재 소스의 결과는 [검증 요약](p6c_evidence/verification.json), [locale audit](p6c_evidence/localization-audit.json), [보존 비교](p6c_evidence/preservation.json)에 기록한다.

| 검사 | 범위 |
|---|---|
| 새 locale 테스트 | **26개**. canonical term, 동적 count/price/부모 확인 입력, 실제 selector·S1 양방향·B2·timer home/busy semantics, 양 mode 가이드의 통합/비통합 분기를5언어로 확인 |
| 관련 회귀 재실행 | **49개 통과**. 새 locale 테스트, shared mode profile/save 실패·retry, Meal timer audio/exit 포함 |
| 전체 suite | **1,081 통과 / 1 opt-in skip / 실패0**. 기본 실행에서 skip한 bootstrap은 preview define을 켜 별도 **1 통과** |
| analyze·빌드 | `flutter analyze --no-pub` 이슈0, Android Debug APK 빌드 성공. 기존 Gradle/AGP/Kotlin 지원 경고는 남고 설정은 유지 |
| bundle source audit | **125개 번들 / 3,805개 public 문구 멤버**, 규칙 내 이슈0. key 집합, 명시적 locale 구현, 영어 기준 동적 입력의 보존, 비한국어 bundle의 한글 잔존, 승인되지 않은 앱 브랜드 검사 |
| 형식 검사 | 변경 Dart43개 `dart format` 검사, 추가 변경0. diff whitespace와 문서 link 검사 포함 |

audit 재실행:

```sh
python3 tool/audit_unification_localizations.py
flutter test --no-pub test/shared/mode_localization_test.dart
flutter analyze --no-pub
flutter test --no-pub
```

초기 전체 회귀 실패2건은 기존 테스트가 옛 `오늘의 냠냠코스`/이미지 “업로드·다시 업로드” 문구를 검색했기 때문이다. 해당 finder를 locale 번들 기준으로 바꿔 **저장 clear 대기·이미지 DB 실패 후 retry라는 원래 검증은 유지**했다. 실제 타이머 저장·이미지 저장 로직 수정은 필요하지 않았다.

source audit는 정적 구조·입력 사용 검증이며 모든 분기 문자열의 렌더링·원어민 감수 증거가 아니다. 실제 iOS/Android 화면 캡처·5언어×크기×글자 전체 조합은 이번에 실행하지 않았다. P6-b native 캡처는 그 단계의 자료로 보존했으며 P6-c 최신 캡처로 재사용하지 않는다.

## 6. 보존 경계

P6-b 커밋과 비교해 release entry/gate3개, pubspec/lock2개, tracked Android/iOS 설정81개, SQLite storage4개, 구매 구현/상품 catalog5개, session 안전·timer/navigation 구현5개, 기존 자산/P6-a305개 파일이 동일하다. 스키마·Bundle/Application/IAP ID·버전/빌드 번호·스토어 설정·P5 ownership/recovery·P6-b exit 안전 동작을 변경하지 않았다. Yamyam 저장소는 수정하지 않았다.

## 7. P6-d 인계와 수동 확인

**P6-c 구현과 자동 검증을 마치고 P6-d로 인계할 수 있다. 추가 제품 선택은 현재 없다.** 아래 검증을 별도 단계에서 수행해야 하며 전체 P6 수용 기준과 release gate를 완료 처리하지 않는다.

1. 각 언어에서 초기 선택 → 양 홈 S1 전환, 현재 항목 no-op, B2 표식·설정 이름·오류/busy/복구 문구를 확인한다.
2. 양 타이머의 세로/가로 `홈으로`·running/paused·저장 오류 retry·미확인 결과 보존을 확인한다. screen reader가 취소 없는 복귀와 선택/disabled 상태를 자연스럽게 읽는지 확인한다.
3. 양 모드의 라이더 이미지 선택/다시 선택·로컬 저장 안내, onboarding·사용자 가이드, 기존 timer/reward/history/purchase/부모 확인 문구를 검수한다. 원어민 최종 감수는 아직 별도다.
4. P6-d에서 320/360/390 phone·iPad 세로/가로/Split View·5언어·100/130/200%·OS 최대 글자·banner/busy 조합, 대비·VoiceOver/TalkBack·keyboard/focus·reduce motion을 검증한다.
5. 물리 기기·실제 store/restore·cold process/update·출시 수락은 P7/기존 release 절차 범위다. 제품 설명 초안은 게시 전 최종 검수한다.

개발 화면 확인 명령은 `flutter run --dart-define=ENABLE_UNIFICATION_PREVIEW=true`다. 여기서 P6-c를 종료하며 P6-d/P7을 이어서 구현하지 않는다.
