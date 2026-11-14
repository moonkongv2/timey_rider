# Timey Rider 통합 P1 구현 보고서

2026-11-14. 범위는 개정 v2의 **P1-a / P1-b 개발용 fake shell**이다.
VERIFIED는 소스/실행 확인, FAILED는 실패한 시도, NOT RUN은 미실행, PROPOSED는 다음 단계 판단이다.

## 1. 구현 전 상태·문서 커밋

- VERIFIED: 시작 branch `main`, HEAD `c74b85c73910b8a22623f9d0849a792949439940`.
  tracked/index 수정0, untracked는 `docs/unification/`의 기존 설계·P0 자료31개였다.
- VERIFIED: P0의 `29fd5b2`→`c74b85c` 변경은 reflog의 2026-11-14 15:05:43 rebase start/pick/finish와 일치한다.
  origin/main의 `9a2f29d` 위로 도로 수정이 재배치되었고 두 HEAD 간 파일 차이는
  `assets/fonts/OFL.txt` 추가뿐이다. lib/test/pubspec/native config 차이는 없다.
  이 rebase를 이번 작업에서 재실행하거나 되돌리지 않았다.
- 사용자 첫 요청에 따라 **기존 자료만 먼저 커밋**했다:
  `772b5ed7121eecceb5c7a5dd71ff080f3b786c66`
  (`docs(unification): record revised design and P0 verification`, 31 files).
  원본 검증 로그의 trailing whitespace는 보존했고 해당 공백 규칙만 제외해 staged diff를 점검했다.
- **P1 구현·테스트·이 보고서는 커밋하지 않았다. push 없음.**
- 설계01~07, P0 보고서 및 격리 실험 README/source를 검토했다.
  D/두 테이블/이관 없음/실제 모드 공개 P5 이후라는 결정을 유지했다.

## 2. 구현한 변경

| 파일 | P1 변경 |
|---|---|
| `lib/app_mode.dart` | `AppMode.mealtime/daily` |
| `lib/config/app_feature_flags.dart` | 기본 off `ENABLE_UNIFICATION_PREVIEW`, `!kReleaseMode` 강제 gate |
| `lib/main.dart` | opt-in preview는 production 설정 load/구매 controller 생성 이전에 분기 |
| `lib/app.dart` | 기존 MaterialApp/Navigator에 preview root 주입, fake profile DI, preview에서 구매 구독/복구 미연결, release 재차 차단 |
| `lib/screens/mode_selection_screen.dart` | 두 모드 선택, 기존 theme/card/icon 활용, 스크롤 가능한 개발용 선택 화면 |
| `lib/navigation/mode_navigation_controller.dart` | mode가 포함된 home/result route, command 직렬 처리·최신 요청 우선, generation 및 route.isActive로 늦은 callback 거절 |
| `lib/development/fake_mode_shell_service.dart` | 메모리의 이름·최초 안내 flag만 보유하는 fake, persistence/구매/세션 IO 없음 |
| `lib/development/unification_preview.dart` | selector→선택 후 안내/이름→두 임시 home→임시 result, 공유 fake profile, 외부에서 주입한 fake의 소유권 보존 |
| `lib/shared/widgets/mode_home_header.dart` | 두 임시 홈이 공유하는 모드 제목·모드 변경 callback |
| `lib/screens/home_screen.dart` | 기존 Daily home에도 선택적인 header callback 제공; 기본 null, release에서는 header 미생성 |
| `analysis_options.yaml` | 독립 P0 package인 `docs/unification/p0_sqlite_smoke/**`만 앱 분석 범위에서 제외 |
| `test/unification_navigation_test.dart` | widget/navigation 테스트13개 |
| `test/unification_preview_bootstrap_test.dart` | dart-define opt-in main 진입 검증1개 |

실행 시 MaterialApp/Navigator는 각각 **하나**다. nested app/Navigator, IndexedStack, 별도 tab stack은 없다.
선택은 메모리에만 존재하며 새 root는 마지막 모드 대신 selector로 시작한다.
모드 선택 뒤 첫 안내와 이름 입력을 완료하면 같은 fake를 사용하는 다른 모드에서 반복하지 않는다.
background/inactive/resumed에서는 현재 route와 Navigator identity를 유지한다.

모드 변경 버튼은 selector로 한 번에 복귀한다. 반복 선택은 selector 위 home을 한 장만 둔다.
결과의 홈 버튼은 mode home route를 찾아 돌아가며, selector에서 결과를 여는 command는
`[selector, origin home, result]`를 구성한다. 시스템 back도 origin home을 거친다.
늦은 홈/결과 callback은 다른 모드로 바뀌거나 시스템 back으로 원 home이 사라지면 무시한다.

두 모드의 preview home은 **둘 다 fake placeholder**다. Daily의 실제 타이머·보상을 이 경로에
붙이지 않았다. 기존 실제 HomeScreen에는 이후 연결을 위한 header callback만 추가했다.
기존 `ResultScreen._goHome`의 `popUntil(route.isFirst)`도 실제 selector 연결 전 P5 교체 대상으로 식별했고,
현재 production route의 의미를 유지하도록 이번에는 수정하지 않았다.

## 3. 개발용 실행·release 경계

```sh
flutter run --dart-define=ENABLE_UNIFICATION_PREVIEW=true
```

debug/profile에서 명시적으로 켜는 preview다. 플래그와 DI는 앱 시작 시 결정하며 실행 중 모드로 켜고 끄는 UI는 없다.
기본 실행은 기존 Timey onboarding→이름→Daily home 경로다.
preview에서는 기존 splash 후 selector를 보이며 실제 타이머/보상/구매/저장이 연결되지 않았다는 설명을 표시한다.
테스트의 `showSplashOnStart: false`는 기존 DI를 이용했다.
preview의 이름·안내 완료 상태는 **같은 fake 인스턴스의 메모리에서만** 유지된다.
프로세스 종료 후 영구 보존·현재 세션 복구를 구현했다고 주장하지 않는다.

VERIFIED: feature flag뿐 아니라 app의 preview 선택과 실제 Daily header에도 `!kReleaseMode`가 있다.
`ENABLE_UNIFICATION_PREVIEW=true`를 전달해도 release에서는 기존 앱 경로가 사용된다.
최종 소스의 Android arm64 **release Dart AOT**를 임시 복사본에서 컴파일했다.
production `TimeyRiderApp` 식별자가 존재하는 `app.so`에서
`UnificationPreview`, `FakeModeShellService`, `ModeSelectionScreen`, `previewHome_`,
`previewResult_`, `switchModeButton` 여섯 식별자는 모두 없었다.
[명령·SHA-256·검사 결과](p1_evidence/release-aot-check.json)에 기록했다.
서명 키를 복사하지 않았고 native 서명/스토어 업로드도 하지 않았다.
**NOT RUN:** 서명 APK/IPA 패키징·설치·실제 iOS release 실행.

새 문구는 개발용 한국어 prototype이며 production 번역 번들을 변경하지 않았다.
5개 언어의 최종 문구·접근성·iPad 실기기 검증은 P6/P7 범위다.

## 4. 검증 결과

환경은 P0와 같은 Flutter3.44.1 / Dart3.12.1 / macOS27.0.1이다.
SQLite를 포함한 새 앱 의존성은 **0개**, root pubspec/lock·앱 version/build number 변경0이다.

| 실행 | 결과 |
|---|---|
| `flutter analyze --no-pub` 최종 | VERIFIED, No issues found, 2.1초 |
| `flutter test --no-pub --reporter expanded` 최종 | VERIFIED, **676 passed / 0 failed / 1 skipped**, 약21초 |
| 위 suite 중 기존 Timey 회귀 | VERIFIED, P0의663개 + 새 navigation13개 통과 |
| opt-in bootstrap test + `--dart-define=ENABLE_UNIFICATION_PREVIEW=true` | VERIFIED, **1 passed / 0 failed** |
| preview=true Android release AOT compile | VERIFIED, 종료0 / 개발 식별자 제외 |
| Dart format | VERIFIED, 변경 파일 형식 정리 |
| `git diff --check` P1 tracked diff | VERIFIED, 통과 |

전체 suite의 skip1은 opt-in 전용 bootstrap 시험이다. 기본 flag=false에서 의도적으로 skip하며,
별도 flag=true 실행에서는 통과했다. [전체 로그](p1_evidence/full-test.log),
[최종 분석](p1_evidence/analyze.log), [opt-in 로그](p1_evidence/preview-bootstrap-test.log)를 보관했다.

### P1 acceptance 확인

- [x] W01 — cold selector가 최초 안내보다 먼저 표시되고, 선택 후 이름/안내를 한 번만 진행
- [x] W01 — 같은 fake profile로 새 root를 만들어도 selector 우선, 이름 재입력 없음
- [x] W02 — Meal/Daily 각 제목·임시 home과 공통 header callback
- [x] warm resume — 임시 result route 및 Navigator identity 유지
- [x] P1-b — 100회 모드 전환에서 root 유지, 매 home stack 길이2, selector 길이1
- [x] rapid requests — 같은 frame의20개 요청 후 마지막 home 하나만 생성
- [x] W09 — 양 mode result 홈 버튼, selector-origin result 복원, 시스템 back에서 origin home
- [x] stale callback — 모드 전환 및 시스템 back 후 이전 화면 callback이 route를 부활시키지 않음
- [x] fake DI — production settings/progress 접근을 금지한 주입 시험 및 preferences sentinel 불변
- [x] 화면 구성 — MaterialApp/Navigator 각각1, 390×844 및1024×768/텍스트2배에서 selector·home exception0
- [x] release — opt-in flag=true AOT에서도 개발 selector/fake/전환 header 제외
- [x] 기존 Timey 전체 suite 통과, 실제 timer/session controller 변경0

**W01/W02/W09는 P1의 fake 계약 검증이다.** 실제 통합 DB·실제 Meal UX·보상·복구 검증으로 확장하지 않는다.

### 실패한 시도와 처리

1. FAILED: 최초 root analyze에서 P0 독립 실험의 `integration_test`/`sqflite` 미해결 오류8개.
   P0 baseline 이후 문서 경로에 보관된 독립 package를 root가 검사한 도구 경계 문제였다.
   이 경로만 exclude하여 해결했다. lib/test 분석을 제외하거나 앱에 SQLite 의존성을 넣지 않았다.
   실험 자체 검증은 기존 standalone README 절차로 분리한다.
2. FAILED: 새 이름 입력 시험1개에서 enterText 직후 아직 disabled인 버튼을 탭했다.
   UI 재빌드를 기다리는 `pump()`를 추가했고 테스트가 통과했다. 앱 동작을 바꿔 해결하지 않았다.
   [첫 분석](p1_evidence/analyze-first-run.log), [첫 테스트](p1_evidence/navigation-first-run.log)를 보관했다.
3. 초기 Git stage는 sandbox index.lock 쓰기가 거절되어 승인된 실행으로 재시도했다.
   staged whitespace check는 P0 원본 로그의 공백을 보고하여 로그를 보존한 채 해당 공백 규칙만 제외했다.
   최종 P1 코드·문서의 diff/공백 검사는 별도로 통과했다.

최종 analyzer/test 실패 또는 확인된 기존 Timey 회귀는 **0개**다.
전체 로그의 `test-playback-failure`는 기존 알람 시험의 의도적인 예외 주입이다.

## 5. 보존·생성 파일

- Yamyam HEAD는 `254feea3c4e33dea179dc86db838dcff94eafab1`이며 기존 dirty4개 그대로다.
  `.git` 제외 **7,540개 파일**을 P0 스냅샷과 다시 대조해 변경/삭제/추가0을 확인했다.
  Yamyam에서 Flutter나 Git mutation을 실행하지 않았다.
- P1 시작 전 문서 커밋 이후 HEAD는 `772b5ed...`를 유지하며 추가 commit/push0이다.
  기존 설계01~07·P0 자료는 수정하지 않았다.
- 의도한 변경은 위 P1 소스·테스트·분석 경계·이 보고서 및 `p1_evidence/`뿐이다.
- root `.dart_tool`/build/plugin metadata와 `/private/tmp/timey-p1-20261114/`의
  release 검증 복사본·AOT 산출물은 검증 생성물이다. 소스·스토어 설정 변경으로 취급하지 않는다.
  release binary를 저장소에 추가하지 않았다.
- Bundle/application ID, IAP ID, signing/StoreKit/App Store 설정, assets는 변경하지 않았다.

[저장소 보존 기록](p1_evidence/repository-check.json) 참조.

## 6. 남은 조건·P2 준비도

**PROPOSED: P1 완료. 설계의 P2 저장 경계 구현은 시작 가능한 상태다. 이번에는 시작하지 않는다.**

P2 전제인 실제 지원 SDK 하한 결정과 전체 iOS dependency graph + SQLite 검증은 P0의 조건으로 남는다.
현재 manifest Dart^3.9.2와 해결된 Timey lock Dart>=3.11 차이는 수정하지 않았다.
P2의 두 테이블·최초 생성·명시 저장 명령과 원자성/격리 검증이 완료되기 전 fake를 production 저장으로 연결하지 않는다.
실제 Meal 이식(P3), 공유 구매/프로필(P4), 단일 활성 세션·공개 전환·Daily meal 제거(P5),
최종 다국어(P6), 실기기 kill/update/restore·출시(P7)는 모두 미구현이다.
P1은 실제 활성 타이머의 모드 전환·프로세스 복구를 지원한다고 주장하지 않는다.

수동 확인할 앱 영역/흐름:

1. 기본 실행의 기존 Timey 최초 안내·이름·홈·프리셋·타이머 완료·스티커 받기/건너뛰기·기록/목표.
2. debug opt-in preview의 selector→각 모드→최초 안내/이름→모드 변경 반복, 임시 결과 홈/뒤로가기.
3. preview의 background/resume 중 현재 화면 유지, 작은 화면·가로 화면·큰 글자.
4. 기존 Timey 실제 구매 pending/복원, 진행 세션 재시작 복구·알람은 실기기 회귀 대상으로 유지.

실기기 수동 확인은 이번에 수행하지 않았다. **P1에서 중단한다.**
