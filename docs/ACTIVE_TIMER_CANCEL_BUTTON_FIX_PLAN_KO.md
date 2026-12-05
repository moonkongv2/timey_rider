# 진행 중 타이머 카드 취소 버튼 말줄임 수정 및 다이얼로그 문구 정리 계획

## 1. 작업 개요

### 배경 및 문제
1. **식사 모드(Mealtime) 카드 취소 버튼 잘림:** 영어(`en`) 환경의 식사 모드 홈 진행 중 타이머 카드(`_ActiveTimerResumeCard`)에서 좌측 취소 버튼이 `texts.home.activeTimerCancelButton`(`"Cancel timer"`)을 참조해 `Cancel tim...`으로 말줄임 처리된다. 일상 활동 모드(Daily Activities)는 과거 커밋(`2499316`)에서 이미 `texts.common.cancel`(`"Cancel"`)로 단축되어 있어 두 모드 간 구현이 어긋난 상태다.
2. **좌우 버튼 스타일 불균형 및 소형 폭(320dp)·큰 글씨(1.3x) 대응 부재:** 두 모드의 취소 `OutlinedButton`이 `AppTheme.outlinedButtonTheme`의 `16px w800` 텍스트 스타일과 Material 3 기본 가로 패딩(`24dp × 2 = 48dp`), `minimumSize: Size.fromHeight(44)`를 그대로 사용하고 있다. 반면 우측 `AppBouncyButton(size: AppButtonSize.compact)`는 `labelLarge`(`14px w800`), 가로 패딩 `16dp × 2`, `minHeight: 46`을 사용한다. 또한 2열 `Row`가 고정되어 있어 `320dp` 소형 화면이나 `1.3x` 큰 글씨 배율에서는 `ja`(`キャンセル`), `es`/`pt_BR`(`Cancelar`, 우측 `Continuar`)이 잘릴 수 있다.
3. **취소 확인 다이얼로그 버튼 문구 중복 및 행동 모호성:** 취소 확인 다이얼로그(`_cancelActiveTimer`)는 닫기 버튼(`TextButton`)에 `texts.common.cancel`, 취소 확정 버튼(`FilledButton`)에 `texts.home.activeTimerCancelButton`을 사용한다.
   - 식사 모드의 `ja`, `es`, `pt_BR`은 `activeTimerCancelButton`이 `common.cancel`과 완전히 동일(`キャンセル`/`Cancelar`)해 두 버튼이 똑같이 표시된다.
   - 문구를 구분하더라도 `[Cancel]` / `[Cancel timer]`, `[Cancelar]` / `[Cancelar temporizador]`, `[취소]` / `[취소하기]` 구조는 앞의 취소 버튼이 다이얼로그를 닫는 행동인지 타이머를 취소하는 행동인지 즉시 구분하기 어렵다.

### 목표 (1 + 2 + 3 범위)
1. **카드 문구 일관화:** 식사 모드 `_ActiveTimerResumeCard` 좌측 취소 버튼을 일상 활동 모드와 동일하게 `texts.common.cancel`로 전환한다.
2. **버튼 스타일 정렬 및 320dp·큰 글씨(1.3x) 비잘림 보장:** 일상 활동·식사 모드 양쪽 `_ActiveTimerResumeCard`의 좌측 취소 `OutlinedButton` 스타일을 우측 `AppBouncyButton(compact)`과 맞추고, 카드 내부 가용 폭이 좁거나(`320dp` 화면) 글자 배율이 큰(`1.25x` 이상, `1.3x` 포함) 경우 `ModeHomeHeader`와 같은 방식으로 두 버튼을 세로 스택(`Column`)으로 전환해 모든 지원 언어에서 잘림을 막는다.
3. **확인 다이얼로그 양 버튼 의미 명확화:** 식사 모드 `ja`/`es`/`pt_BR`의 확정 버튼(`activeTimerCancelButton`)을 일상 활동 모드와 통일하고, 양 모드의 다이얼로그 닫기 버튼을 `texts.common.cancel` 대신 결과를 명시하는 `texts.home.activeTimerKeepButton`으로 교체한다.

### 비범위 (Out of Scope)
- `_ActiveTimerResumeCard`의 공용 위젯 추상화 또는 홈 화면 구조 리팩터링
- `AppTheme.outlinedButtonTheme` 전역 스타일 변경 (앱 내 다른 화면의 `OutlinedButton`에 영향이 가지 않도록 카드 내부 `styleFrom`에서만 조정)
- 우측 재개 버튼 문구(`Resume`, `Continuar`, `Open timer` 등) 및 `AppBouncyButton` 자체 변경
- 타이머 취소 상태 머신, DB 스키마, 릴리즈 버전·빌드 번호 변경

---

## 2. 착수 전 확인

- **작업 트리 점검:** 저장소 루트에서 `git status --short`를 확인한다. `outputs/` 등 미추적 작업 파일은 커밋에서 제외한다.
- **현재 기준점 확인:**
  - 식사 모드 홈: `lib/features/mealtime/screens/home_screen.dart` (`_cancelActiveTimer` 533~565행, `_ActiveTimerResumeCard` 1117~1228행)
  - 일상 활동 홈: `lib/screens/home_screen.dart` (`_cancelActiveTimer` 542~575행, `_ActiveTimerResumeCard` 1310~1421행)
  - 버튼 스타일·반응형 기준: `lib/theme/app_theme.dart` (`outlinedButtonTheme` 81~89행, `labelLarge` 181행), `lib/widgets/app/app_bouncy_button.dart` (`AppButtonSize.compact` 212~224행), `lib/shared/widgets/mode_home_header.dart` (141~161행 세로 전환 패턴)
  - 로컬라이제이션: `lib/l10n/text_sets.dart`, `lib/l10n/*/home.dart`, `lib/features/mealtime/l10n/text_sets.dart`, `lib/features/mealtime/l10n/*/home.dart` (참고 패턴: `rewards.dart`의 `keepRewardGoal` / `confirmCancelGoal`)
  - 테스트 설정 기준점: `test/home_active_session_test.dart` (101~116행 — 현재 기본 테마·`ko/en`만 사용), `test/shared/global_session_widget_test.dart` (76~88행 — 현재 `mount`가 `ko`·`1000×1800` 고정)
  - 참조 검색: `rg -n 'activeTimerCancelButton|activeTimerResumeCard' lib test`
- **커밋 순서 의존성:** **커밋 1을 반드시 커밋 2보다 먼저 적용한다.** 커밋 1에서 식사 모드 카드 취소 버튼이 `texts.common.cancel`을 참조하도록 전환해야, 커밋 2에서 `ja`/`es`/`pt_BR`의 `activeTimerCancelButton`을 긴 명시적 문구로 변경하더라도 카드 버튼이 잘리지 않는다.
- **기준 테스트 실행:** 착수 전 아래 명령으로 기존 통과 상태를 확인한다.
  ```sh
  flutter test test/home_active_session_test.dart test/shared/global_session_widget_test.dart test/shared/mode_localization_test.dart test/localization_support_test.dart
  ```

---

## 3. 변경 전후 비교

### 3-1. 언어별 카드 버튼 및 확인 다이얼로그 문구 매트릭스

| 언어 | 모드 | 카드 좌측 버튼 (전 → 후) | 카드 우측 버튼 (`activeTimerResumeButton`) | 다이얼로그 닫기 (전 → 후 `activeTimerKeepButton`) | 다이얼로그 확정 (`activeTimerCancelButton`, 전 → 후) |
|---|---|---|---|---|---|
| `ko` | 일상 | `취소` (유지) | `이어가기` | `취소` → **`계속 유지`** | `취소하기` (유지) |
| `ko` | 식사 | `취소하기` → **`취소`** | `이어가기` | `취소` → **`계속 유지`** | `취소하기` (유지) |
| `en` | 일상 | `Cancel` (유지) | `Resume` | `Cancel` → **`Keep timer`** | `Cancel timer` (유지) |
| `en` | 식사 | `Cancel timer` → **`Cancel`** | `Resume` | `Cancel` → **`Keep timer`** | `Cancel timer` (유지) |
| `ja` | 일상 | `キャンセル` (유지) | `再開` | `キャンセル` → **`タイマーを残す`** | `タイマーをキャンセル` (유지) |
| `ja` | 식사 | `キャンセル` (키만 `common.cancel`로 전환) | `続ける` | `キャンセル` → **`タイマーを残す`** | `キャンセル` → **`タイマーをキャンセル`** |
| `es` | 일상 | `Cancelar` (유지) | `Continuar` | `Cancelar` → **`Mantener`** | `Cancelar temporizador` (유지) |
| `es` | 식사 | `Cancelar` (키만 `common.cancel`로 전환) | `Continuar` | `Cancelar` → **`Mantener`** | `Cancelar` → **`Cancelar temporizador`** |
| `pt_BR` | 일상 | `Cancelar` (유지) | `Continuar` | `Cancelar` → **`Manter timer`** | `Cancelar timer` (유지) |
| `pt_BR` | 식사 | `Cancelar` (키만 `common.cancel`로 전환) | `Continuar` | `Cancelar` → **`Manter timer`** | `Cancelar` → **`Cancelar timer`** |

> **닫기 버튼 문구 선정 근거:**
> 1. 홈 취소 확인 다이얼로그는 닫기 선택 시 타이머 화면으로 즉시 이동하지 않고 홈에 머무르며, 일시정지·시간 만료(도착) 상태에서도 열릴 수 있다.
> 2. 타이머 화면의 `exitDialogCancelButton`(`Keep going` / `続ける` / `Seguir` / `Continuar`)을 그대로 쓰면 `ja`(`続ける`)와 `es`/`pt_BR`(`Continuar`)에서 바로 뒤 카드의 재개 버튼 문구와 겹쳐 "누르면 타이머 화면으로 바로 이어진다"는 오해를 줄 수 있다.
> 3. 대신 앱 내 `rewards.dart`가 취소 확인 다이얼로그에서 이미 사용하는 `keepRewardGoal` / `confirmCancelGoal` 패턴(`계속 유지`, `Keep Goal`, `目標を残す`, `Mantener meta`, `Manter meta`)을 따라 **타이머를 유지하고 닫음**을 명시함으로써 `common.cancel` 및 `activeTimerResumeButton` 양쪽 모두와의 혼동을 없앤다.
> 4. 식사 모드 확정 버튼(`タイマーをキャンセル`, `Cancelar temporizador`, `Cancelar timer`)은 각 언어 식사 모드 번역 파일에서 이미 쓰는 용어(`タイマー`, `temporizador`, `timer`) 및 일상 활동 모드와 정확히 일치한다.

### 3-2. 카드 좌측 취소 버튼 스타일 및 화면 폭·배율별 배치

| 속성 / 조건 | 변경 전 (`OutlinedButton`) | 변경 후 (`OutlinedButton`) | 우측 기준 (`AppBouncyButton.compact`) |
|---|---|---|---|
| `padding` | 기본값 `horizontal: 24` (총 48dp) | `EdgeInsets.symmetric(horizontal: AppSpacing.md)` (`12dp`, 총 24dp) | `horizontal: 16, vertical: 8` |
| `textStyle` | 테마 상속 `16px w800` | `(textTheme.labelLarge ?? const TextStyle(fontSize: 14)).copyWith(fontWeight: FontWeight.w800)` (`14px w800`) | `labelLarge` (`14px w800`) |
| `minimumSize` | `Size.fromHeight(44)` | `Size.fromHeight(46)` | `minHeight: 46` |
| `Text` 제약 | `overflow: TextOverflow.ellipsis` (`maxLines` 미지정) | `maxLines: 1, overflow: TextOverflow.ellipsis` | `overflow: TextOverflow.ellipsis` |
| `360dp / 375dp / 390dp` · `1.0x` | 2열 `Row` (텍스트 가용 `93~108dp`) | **2열 `Row` 유지** (텍스트 가용 **`117~132dp`**, `Ahem` 최장 8자 `112dp` 통과) | 2열 `Row` 유지 |
| `320dp` (`1.0x` / `1.3x`) 및 `360dp` · `1.3x` | 2열 `Row` 고정 (텍스트 가용 `75~93dp`, 말줄임 발생) | **세로 스택 `Column` 자동 전환** (`constraints.maxWidth < 280 \|\| scale(14) >= 17.5`, 텍스트 가용 **`230~270dp`**, `Ahem` 1.3x `145.6dp` 통과) | 세로 스택 `Column`에서 전폭 사용 |

---

## 4. 커밋 단위 구현 계획

### 커밋 1 — `fix(home): 진행 중 타이머 카드 취소 버튼 문구 단축 및 레이아웃 정렬`

**포함 범위:** 항목 1 + 항목 2\
**대상 파일:**
- `lib/features/mealtime/screens/home_screen.dart`
- `lib/screens/home_screen.dart`
- `test/home_active_session_test.dart`
- `test/features/mealtime/home_active_session_test.dart` (신규 — 단독 식사 모드 홈 활성 세션·취소 카드 회귀 검증)
- `test/shared/global_session_widget_test.dart`

**구현 세부 사항:**
1. **식사 모드 카드 버튼 문구 통일** (`lib/features/mealtime/screens/home_screen.dart`, `_ActiveTimerResumeCard` 1192~1205행):
   - `OutlinedButton`의 `child` 텍스트를 `texts.home.activeTimerCancelButton`에서 `texts.common.cancel`로 변경한다.
   - `ValueKey('activeTimerCancelButton')`과 `onCancel` 콜백은 유지해 기존 단독/통합 모드 동작과 셀렉터를 보존한다.
2. **양 모드 카드 취소 버튼 스타일 정렬 및 반응형 세로 전환** (`lib/screens/home_screen.dart` 1382~1415행, `lib/features/mealtime/screens/home_screen.dart` 1189~1222행):
   - 취소 `OutlinedButton.styleFrom`에 아래 속성을 명시한다.
     - `padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md)`
     - `minimumSize: const Size.fromHeight(46)`
     - `textStyle: (textTheme.labelLarge ?? const TextStyle(fontSize: 14)).copyWith(fontWeight: FontWeight.w800)`
     - 기존 `foregroundColor: AppColors.textPrimary`, `side: const BorderSide(color: AppColors.borderSoft)`, `shape: const StadiumBorder()` 유지 (`MaterialTapTargetSize.padded` 기본값으로 최소 48dp 터치 영역 보존).
   - 취소 버튼 `Text`에 `maxLines: 1`과 `overflow: TextOverflow.ellipsis`를 함께 명시한다.
   - 카드 하단 버튼 영역을 `LayoutBuilder`로 감싸 `final stackButtons = constraints.maxWidth < 280 || MediaQuery.textScalerOf(context).scale(14) >= 17.5;` 조건을 판정한다.
     - `stackButtons == false` (`360dp` 이상 · `1.0x~1.2x`): 기존과 동일하게 `Row([Expanded(cancelButton), SizedBox(width: AppSpacing.sm), Expanded(resumeButton)])`을 유지한다.
     - `stackButtons == true` (`320dp` 소형 화면 또는 `1.25x` 이상 큰 글씨): `Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [cancelButton, SizedBox(height: AppSpacing.sm), resumeButton])`으로 전환해 기존 포커스·시맨틱 순서를 유지하면서 양쪽 버튼에 충분한 폭을 확보한다.

**테스트 환경 보강 및 검증 계획:**
1. **배포 테마·로케일·폭 재현 환경 정비:**
   - `test/home_active_session_test.dart`: 단독 일상 테스트의 `MaterialApp`에 `theme: AppTheme.light()`와 `supportedLocales: AppTexts.supportedLocales`를 적용해 배포 환경의 `outlinedButtonTheme`(`16px w800`)과 5개 로케일을 정확히 재현한다.
   - `test/features/mealtime/home_active_session_test.dart` (신규): 단독 식사 모드 홈(`meal.HomeScreen`)에 `theme: AppTheme.light()`와 `supportedLocales: meal.AppTexts.supportedLocales`를 적용한 전용 테스트를 추가한다.
   - `test/shared/global_session_widget_test.dart`: `mount` 헬퍼(76~88행)에 선택적 매개변수 `Locale locale = const Locale('ko')`, `Size size = const Size(1000, 1800)`, `double textScaleFactor = 1.0`을 추가(`platformDispatcher.textScaleFactorTestValue` 설정 및 `addTearDown` 정리)해 기존 호출부를 깨뜨리지 않고 통합 모드에서도 좁은 화면·다국어·큰 글씨를 재현할 수 있게 한다.
2. **문구 일치 및 말줄임 미발생(비잘림) 검증:**
   - **검증 매트릭스:** 5개 지원 언어(`ko`, `en`, `ja`, `es`, `pt_BR`) × 폭 `320dp`(568/800) 및 `360dp`(800) × 배율 `1.0x` 및 `1.3x` 조합에서 일상·식사 양쪽 홈의 취소 카드를 렌더링한다(단독 모드 전체 매트릭스 + 통합 모드 핵심 로케일 `en`/`ja`/`es`/`pt_BR` 검증).
   - **합격 기준 (모든 조합 공통):**
     - `activeTimerCancelButton` 텍스트가 해당 로케일의 `common.cancel`과 일치한다.
     - `activeTimerCancelButton` 내부 `RichText`의 `RenderParagraph.didExceedMaxLines == false` (`1.0x`와 `1.3x` **모두**에서 필수 검증).
     - `tester.takeException() == null`이며 버튼이 화면 폭 안에 위치하고 탭 가능하다.
     - `360dp × 1.0x`에서는 두 버튼이 2열 `Row`(동일 `top` 좌표)로 유지되고, `320dp` 및 `1.3x`에서는 세로 스택(취소 버튼 `bottom <=` 재개 버튼 `top`)으로 전환됨을 확인한다.
3. **단독·통합 모드 취소 흐름 회귀 검증:**
   - **단독 식사 모드 (`test/features/mealtime/home_active_session_test.dart`):** 진행 중 타이머 카드에서 취소 버튼 탭 → 다이얼로그 닫기(`pop(false)`) 시 `ActiveMealTimerSessionStore` 세션과 카드가 유지됨 → 다시 취소 버튼 탭 후 확정(`pop(true)`) 시 세션이 제거되고 카드가 사라짐을 검증한다.
   - **단독 일상 모드 (`test/home_active_session_test.dart`):** `AppTheme.light()` 적용 상태에서 기존 취소 확정 및 닫기 후 세션 유지 동작을 확인한다.
   - **통합 모드 (`test/shared/global_session_widget_test.dart`):** 기존 진행 중·도착 후 취소 테스트 + `mount(locale: ..., size: ..., textScaleFactor: ...)`를 사용한 다국어 좁은 화면 카드 검증을 통과시킨다.

**완료 검증 명령:**
```sh
flutter analyze
flutter test test/home_active_session_test.dart test/features/mealtime/home_active_session_test.dart test/shared/global_session_widget_test.dart
```

---

### 커밋 2 — `fix(l10n): 타이머 취소 확인 다이얼로그 닫기·확정 버튼 문구 명확화`

**포함 범위:** 항목 3\
**대상 파일:**
- `lib/l10n/text_sets.dart`
- `lib/l10n/{ko,en,ja,es,pt_BR}/home.dart`
- `lib/features/mealtime/l10n/text_sets.dart`
- `lib/features/mealtime/l10n/{ko,en,ja,es,pt_BR}/home.dart`
- `lib/screens/home_screen.dart` (`_cancelActiveTimer` 553행)
- `lib/features/mealtime/screens/home_screen.dart` (`_cancelActiveTimer` 544행)
- `test/shared/mode_localization_test.dart`
- `test/home_active_session_test.dart`, `test/features/mealtime/home_active_session_test.dart`, `test/shared/global_session_widget_test.dart`

**구현 세부 사항:**
1. **식사 모드 확정 버튼 문구 통일:** 아래 3개 파일의 `activeTimerCancelButton`을 일상 활동 모드와 동일하게 수정한다.
   - `lib/features/mealtime/l10n/ja/home.dart` 31행: `'キャンセル'` → `'タイマーをキャンセル'`
   - `lib/features/mealtime/l10n/es/home.dart` 31행: `'Cancelar'` → `'Cancelar temporizador'`
   - `lib/features/mealtime/l10n/pt_BR/home.dart` 32행: `'Cancelar'` → `'Cancelar timer'`
2. **확인 다이얼로그 닫기 버튼 전용 키(`activeTimerKeepButton`) 추가:**
   - `lib/l10n/text_sets.dart`(`HomeTextSet`)와 `lib/features/mealtime/l10n/text_sets.dart`(`HomeTextSet`)에 `String get activeTimerKeepButton;`을 추가한다.
   - 일상 활동·식사 모드 5개 언어 `home.dart`에 아래 문구를 동일하게 구현한다.
     - `ko`: `'계속 유지'`
     - `en`: `'Keep timer'`
     - `ja`: `'タイマーを残す'`
     - `es`: `'Mantener'`
     - `pt_BR`: `'Manter timer'`
3. **확인 다이얼로그 적용:**
   - `lib/screens/home_screen.dart` 553행 및 `lib/features/mealtime/screens/home_screen.dart` 544행의 `AlertDialog` 닫기 `TextButton`을 `texts.common.cancel`에서 `texts.home.activeTimerKeepButton`으로 변경한다.
   - 확정 `FilledButton`은 기존대로 `texts.home.activeTimerCancelButton`을 사용한다.

**테스트 계획:**
1. **로컬라이제이션 불변식 테스트 (`test/shared/mode_localization_test.dart`):**
   - 5개 지원 언어(`AppTexts.supportedLocales`) 전체에서 아래 불변식을 검증한다.
     - `mealtime.home.activeTimerCancelButton == daily.home.activeTimerCancelButton`
     - `mealtime.home.activeTimerKeepButton == daily.home.activeTimerKeepButton`
     - 양 모드 모두 `activeTimerCancelButton != common.cancel`, `activeTimerKeepButton != common.cancel`, `activeTimerKeepButton != activeTimerCancelButton`, `activeTimerKeepButton != activeTimerResumeButton`
     - 비한국어 로케일에서 `activeTimerKeepButton`·`activeTimerCancelButton`에 한글이 섞이지 않고 빈 문자열이 아님
2. **확인 다이얼로그 위젯 검증 (단독·통합 양 경로):**
   - 일상·식사 모드(`en`, `ja`, `es`, `pt_BR`, `ko`)에서 카드의 `activeTimerCancelButton` 탭 시 열린 `AlertDialog`의 `TextButton`이 `activeTimerKeepButton`, `FilledButton`이 `activeTimerCancelButton`을 표시함을 검증한다.
   - 닫기(`TextButton`) 탭 시 세션과 카드가 유지되고, 확정(`FilledButton`) 탭 시 세션이 취소되고 카드가 사라짐을 확인한다.

**완료 검증 명령:**
```sh
flutter analyze
flutter test test/shared/mode_localization_test.dart test/localization_support_test.dart test/home_active_session_test.dart test/features/mealtime/home_active_session_test.dart test/shared/global_session_widget_test.dart
```

---

## 5. 통합 검증 및 수동 QA 체크리스트

### 자동 검증 순서
저장소 루트에서 아래 순서대로 실행한다.

```sh
git diff --check
flutter analyze
flutter test test/home_active_session_test.dart test/features/mealtime/home_active_session_test.dart test/shared/mode_localization_test.dart test/localization_support_test.dart test/shared/global_session_widget_test.dart test/shared/p6d_accessibility_test.dart
flutter test
```

### 실기기 / 시뮬레이터 수동 확인 항목
> 자동 위젯 테스트는 기본 `Ahem` 폰트로 보수적인 폭 검증을 수행하므로, 아래 항목에서 **실기기 시스템 폰트(iOS SF Pro / Android Roboto / 한·일 시스템 폰트)** 렌더링 결과를 반드시 별도로 확인한다.

| 확인 시나리오 | 확인 환경 | 합격 기준 |
|---|---|---|
| 일반 화면 기본 배율 카드 확인 | iPhone SE(375dp) / iPhone(390dp) / Android(360dp), `1.0x`, 5개 언어(`ko`/`en`/`ja`/`es`/`pt_BR`) | 식사·일상 홈 모두 좌우 2열 배치가 유지되고, 좌측 `"Cancel"`/`"キャンセル"`/`"Cancelar"`/`"취소"`가 잘림 없이 우측 재개 버튼과 높이·글자 크기가 자연스럽게 정렬됨 |
| 소형 화면(320dp) 및 큰 글씨(1.3x) 카드 확인 | `320dp` 및 `360dp` 화면 × `1.0x` 및 `1.3x` 글자 크기, `en`/`ja`/`es`/`pt_BR`/`ko` (실기기 폰트) | `320dp`(`1.0x`·`1.3x`)와 `360dp`(`1.3x`)에서 두 버튼이 세로 스택으로 깔끔하게 배치되고, 좌·우 버튼 모두 말줄임이나 겹침 없이 읽고 탭할 수 있음 |
| 식사·일상 홈 취소 확인 다이얼로그 확인 (단독·통합) | `ko`, `en`, `ja`, `es`, `pt_BR` | 닫기 버튼(`계속 유지`/`Keep timer`/`タイマーを残す`/`Mantener`/`Manter timer`)과 확정 버튼(`취소하기`/`Cancel timer`/`タイマーをキャンセル`/`Cancelar temporizador`/`Cancelar timer`)이 명확히 구분되며, 닫기 시 홈에 머무르며 타이머 유지 / 확정 시 타이머 취소 및 카드 제거됨 |
| 일시정지·시간 만료 후 취소 확인 | 식사·일상 각 1회 이상 | 일시정지 상태와 만료 상태에서도 동일한 카드·다이얼로그 문구가 자연스럽게 표시되고 닫기/확정이 정상 동작함 |
