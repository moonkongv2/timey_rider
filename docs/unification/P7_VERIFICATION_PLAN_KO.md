# P7 최종 검증 계획

P7-a는 최종 검증의 기준 소스·실행 절차·수락 증거를 준비한다. 현재 자동 검증과 빌드 결과는 [준비 보고서](P7A_PREPARATION_REPORT_KO.md), 실행할 56개 시나리오는 [수동 체크리스트](P7_MANUAL_CHECKLIST_KO.md)에 기록한다.

## 기준과 범위

설계 01–07의 SQLite 단일 저장 경계, 두 모드 보상 격리, 단일 활성 세션·구매 소유자, 실행 스냅샷 고정, 새 통합 데이터의 재실행·업데이트 보존을 수락 기준으로 삼는다. P0–P6의 과거 자동·native 증거는 해당 당시 소스의 증거다. 현재 제품 코드 기준은 `2e86679a3a61a224ed13fe17b8d9a55ba095a532`이며 감사 기준 `8f6f2db` 이후 Phase 1–4 수정과 P7 준비를 포함한다. 정확한 지문과 이력은 준비 보고서에 기록한다.

사전 출시 레거시 로컬 데이터 이관은 제외한 기존 결정에 따른다. 실제 Timey 구매 복원과 통합 DB에서 생성한 데이터의 in-place update는 필수다. HR-04 아바타 파일 정리는 후속 작업으로 유예한다. 실제 프로세스 종료·오프라인·인증 지연 및 OS 미디어 처리는 기기별 증거를 수집한다.

[아키텍처](01_ARCHITECTURE_KO.md) · [이행 계획](02_MIGRATION_PLAN_KO.md) · [저장·구매 설계](03_DATA_IAP_DESIGN_KO.md) · [탐색 계약](04_UX_NAVIGATION_KO.md) · [원래 수락 표 U01–U19/W01–W19/I01–I14](05_TEST_RELEASE_PLAN_KO.md) · [결정](06_DECISIONS_AND_OPEN_ISSUES_KO.md) · [단순화 검토](07_SIMPLIFICATION_REVIEW_KO.md)

## 실행 순서와 판정

1. **Debug preview 실기기 기능 검증** — 기준 커밋과 바이너리를 기록하고 iPhone·Android 폰에서 [빠른 체크리스트](P7_QUICK_MANUAL_CHECKLIST_KO.md)를 실행한다. iPad는 회전·Split View·키보드·큰 화면·VoiceOver에 집중한다. 계정·장비가 필요한 native-store 시나리오는 따로 준비한다.
2. **최소 수정 및 자동 회귀** — 발견한 결함만 수정하고 영향 테스트·전체 필수 회귀를 실행한다. 소스가 바뀌면 후보 식별과 바이너리를 갱신한다.
3. **통합 release 진입점 활성화 명시 승인** — debug 검증 결과, 남은 기기·스토어 항목을 검토하고 CD-02의 main/앱 root·feature flag·Daily S1 전환 작업에 대한 승인을 받는다.
4. **일반 release 후보 빌드** — 승인된 전환 구현 뒤 개발 preview define 없이 iOS·Android 후보를 만든다.
5. **실제 release 모드·native-store 검증** — B01–B03, 실제 Timey sandbox/Play 구매·복원·pending·offline·ack와 통합 데이터 업데이트를 후보에서 검증한다. P6 M01–M05의 남은 기기·언어 수락도 완료한다. 새 업로드가 필요하면 별도 권한을 받는다.
6. **최종 독립 diff 기반 코드 리뷰** — 감사 기준 `8f6f2db`부터 최종 후보까지의 전체 diff 및 P7 기준 커밋 이후 변경을 독립 검토한다. 리뷰 지적을 수정하면 관련 자동·native 검증을 다시 실행하고 후보를 갱신한다.
7. **별도 출시 승인** — 소스·바이너리·테스트·수동 증거와 잔여 위험을 검토해 제품 소유자가 출시 여부를 승인한다. 제출·게시 권한은 별도로 확인한다.

Pass는 기대 결과 전체와 증거가 있는 경우에만 기록한다. Fail은 실제 결과·기기·시각·재현 단계·결함 번호를 첨부한다. Not Tested는 도구·계정·기기·승인 등의 사유와 후속 담당자를 기록한다. 핵심 P0 미실행은 수락 증거 부족으로 남는다. 기존 기본 스위트의 개발 bootstrap skip은 opt-in 별도 통과로 관리한다.

## CD-02 릴리즈 전환 변경 명세

현재 `lib/`에서 `main()`은 `lib/main.dart` 한 곳이다. `rg -n 'kReleaseMode|kDebugMode|kProfileMode|bool.fromEnvironment|ENABLE_UNIFICATION' lib`로 아래 조건을 확인했다. 이번 문서는 향후 변경 명세다.

| 현재 위치 | 현재 동작 | 전환 시 필요한 정확한 변경·검증 |
|---|---|---|
| `lib/config/app_feature_flags.dart`의 `unificationPreviewRequested`·`unificationPreviewAvailable` | `ENABLE_UNIFICATION_PREVIEW=false`, 요청해도 `!kReleaseMode`로 제한 | 일반 출시 부팅은 preview define과 무관하게 통합 경로를 선택하도록 정렬한다. 테스트용 opt-in/fake 주입 구분을 보존한다. 기존 이름만 true로 바꾸면 앱의 두 번째 가드가 남는다. |
| `lib/main.dart` 20행 부근 | preview일 때만 legacy 설정 읽기·권한 캐시·구매 컨트롤러 생성 전에 return | 통합 root를 일반 기본 부팅으로 선택한다. legacy 구매 컨트롤러를 미리 생성하지 않고 SharedAppController의 DB·프로필·구매 소유자를 하나만 생성한다. 초기 세로 방향 정책은 유지한다. |
| `lib/app.dart` 생성자 기본값과 `_usingUnificationPreview`·`_usingSharedPreview` | 기본 인자가 preview available에 의존하고 앱에서도 `!kReleaseMode` 검사. shared root는 sharedController 주입 또는 fake 미주입+preview available일 때만 선택 | main의 새 기본값과 앱 기본값·두 판정을 함께 정렬해 일반 release에서 UnifiedModeShell과 실제 shared root가 생성되게 한다. FakeModeShellService는 명시 테스트 주입에서만 사용한다. 일반 root에서 legacy 권한 초기화·구독이 중복되지 않도록 확인한다. |
| `lib/screens/home_screen.dart` 735행 부근 | `widget.onSwitchMode != null && !kReleaseMode`에서만 Daily S1 헤더 표시 | 제공된 전환 callback으로 헤더 노출을 결정한다. 실제 release의 이름·Daily 헤더·양방향 직접1탭을 검증한다. 헤더 수정만으로 bootstrap gate가 열리지는 않는다. |
| `lib/features/mealtime/config/meal_timer_policy.dart` | release는 5~60분, nonrelease의 `ALLOW_SHORT_TIMER`만 1분 허용 | 기존 release 시간 정책을 유지한다. release에서 flag=true여도 최소5분인지 B03으로 확인한다. |
| 양 모드 `config/app_feature_flags.dart` | `ENABLE_MOTIVATION_MEDIA` 기본 false | 기존 기본값과 영상 지원 결정을 유지한다. 필요한 ON 검증은 별도 로컬 바이너리로 기록한다. |

profile/debug는 `kReleaseMode=false`이므로 CD-02 최종 수락 증거가 될 수 없다. 일반 release의 `main` 기본 진입, 양 방향 S1, Daily 개인화 헤더, 기존 active/pending·권한 복구가 최종 확인 대상이다. `lib/development/`와 integration test의 별도 환경 변수는 개발 fixture 경로이며 일반 출시 진입점으로 지정하지 않는다.

## 승인과 출시 차단

릴리즈 진입 전환 전에 제품 소유자가 **“기록된 debug preview 실기기 기능 검증과 자동 회귀 결과 및 남은 검증 항목을 검토했으며, CD-02의 main/앱 기본 root·feature flag·Daily S1 가드를 함께 전환하고 일반 release 후보를 로컬 빌드·검증하는 작업을 승인한다”**고 명시해야 한다. 실제 release-mode·native-store 수락은 후보 생성 후 5단계에서 수행한다. 6단계의 최종 독립 diff 리뷰와 7단계의 별도 출시 승인이 뒤따른다. 업로드·제출·게시와 push는 별도 권한으로 관리한다.

다음은 출시 차단 조건이다.

- 새 통합 데이터 유실·자동 초기화, 부분 완료, 중복 지급·차감, 모드 보상 누출, 활성 세션 이중 생성, 과거 스냅샷 변경.
- 거래가 불확실한데 중복 구매가 열림, durable 권한 유실, 유효한 복원 미반영, entitlement 저장 전 ack, 필요한 ack/finish 회복 불가.
- 일반 release가 통합 S0로 시작하지 않거나 Daily S1 헤더가 숨겨짐, 필수 타이머·복구·구매 행동의 접근 불가.
- 핵심 P0 또는 P6 필수 접근성·기기 수락의 실패/미검증, 해결·명시적 범위 판단 없이 남은 중대한 성능 정지나 미디어 수명 오류.

현재 release gate는 닫혀 있다. P7-a 빌드 성공은 실제 스토어 수락이나 출시 승인을 뜻하지 않는다. 버전·빌드 번호는 `pubspec.yaml`을 따르며 새 업로드 시 [출시 절차](../release_process.md)에 따라 미사용 빌드 번호를 확인한다.

## 네이티브 결제 증거 묶음

플랫폼·OS·앱 SHA·스토어 환경·상품 ID·시각별로 구매 시작/인증/호출 반환/스트림 이벤트/entitlement 저장/ack·finish/재실행 결과를 대응시킨다. 기존 로그와 store 상태를 사용하고 영수증·계정·토큰은 마스킹한다. 시각을 관찰할 수 없는 항목은 그 한계를 기록한다.

- iOS는 실제 `com.timeyrider.vehicle_pack` 보유 계정의 빈 로컬 캐시 복원, 인증 지연, Ask-to-Buy 지연 승인·거절, native 호출과 이벤트 대기의 차이, timeout 뒤 늦은 성공, 재실행과 offline ownership을 포함한다.
- Android는 `vehicle_pack`, pending→승인/취소, 구매 중 kill, 재연결·재전달·ack flags와 최종 store acknowledgment 상태를 포함한다.
- 스토어가 상품/거래 ID 없는 종결 이벤트를 보내거나 종결을 전달하지 않는 경우, Phase 3 가드를 임의 해제하지 않는다. 특정 미확정 거래를 해소할 증거와 사용자 회복 경로를 확인하고 HR-01/CD-08 위험을 판정한다.
- 프로세스 내 중복 ack 제거와 프로세스 간 재전달은 구분한다. 후자는 실제 store의 거래 상태와 `pendingCompletePurchase`를 근거로 확인한다.

[P6-d 수락](P6D_IMPLEMENTATION_REPORT_KO.md) · [Phase 3 네이티브 위험](AUDIT_FIX_PHASE3_REPORT_KO.md) · [Phase 4 통합 잔여 항목](AUDIT_FIX_PHASE4_REPORT_KO.md)
