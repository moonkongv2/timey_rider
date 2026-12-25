# Timey Rider Feature Freeze 수정 및 재검증

2026-12-18 KST · Feature Freeze 코드 기준선 확정 · 미커밋 후보 · Flutter 3.44.1 (`924134a44c`), Dart 3.12.1

## 판정

| 항목 | 판정 | 근거 |
| --- | --- | --- |
| FF-01 · 공유 라이더 안내 | **해소** | 양 모드의 실제 공유 SQLite 경로에서 차량 선택 뒤 안내·복사·가져오기·임시 편집·적용·재조회 통과. 적용 전 이탈, 기존 단일 경로 라이더 보존과 기본 이미지 전환도 확인. |
| FF-02 · 라이더 조절 접근성 | **호스트 해소** | 양 모드의 KO·EN·JA·ES·PT-BR에서 네 슬라이더 자체의 이름·값·조절 동작·순서·독립 동작을 검증했다. 실제 기기 수락은 FZ3에서 진행한다. |
| FF-03 · 테스트 및 종료 | **자동화 차단 해소** | Daily의 프레임 동기화와 실패 시 정리를 수정했다. Mealtime의 이전 멈춤은 이번 단독·로컬 전체·후보 집중 반복·후보 전체에서 재현되지 않았다. 이전 Mealtime 멈춤의 원인은 미확정이다. |
| Feature Freeze 승인 가능 | **GO** | FF-01~03 검증을 마친 후보와 작업 트리의 코드가 일치한다. 제품 소유자가 별도 공유 프로필 동시 갱신 결함의 출시 위험을 수락했다. |
| 최종 실기기 검증 진입 가능 | **GO** | 확정한 미커밋 후보로 최종 실기기 수락을 시작할 수 있다. D1~D9, 해당 D10, FZ1~FZ3의 수락 결과는 기기별로 기록한다. |
| P8 전체 완료 | **NO-GO** | D1~D9, 해당 D10, FZ1~FZ3 실제 수락, A07-3 및 배포 권리 확인이 남아 있다. |
| CD-02 전환 및 RC 생성 진입 | **NO-GO** | P8 수락, 배포 권리 확인 및 전환 승인이 선행되어야 한다. RC 서명·덮어 설치·실제 거래·배포 고지 확인은 체크리스트 R1~R4에서 판정한다. |

## Feature Freeze 기준선 확정

- 실제 HEAD는 이전 Feature Freeze와 동일한 `e6e552cf557d260abf6fa8fc2c509f7505ca1902`이다. Git 트리는 `f42239c7579c4f032a92ae8ed71f01f070a2c360`, 기존 P8 기준선은 `be33f5395cb4119d2d1803fc7feffc85d609db22`이다. 두 기준선 사이의 기존 22파일 변경은 기존 보고서의 범위 목록과 일치한다. [이전 검증 보고서](FEATURE_FREEZE_VERIFICATION_REPORT_KO.md) · [기준선 → HEAD 파일 목록](feature_freeze_evidence/range-files.tsv)
- 시작 시 staged 0, unstaged 2개였다. 공유 라이더 위젯 테스트에는 SnackBar 제거 뒤 `pumpAndSettle` 한 줄이 있었고 iOS Runner scheme의 LaunchAction은 Debug에서 Profile로 바뀌어 있었다. 미추적 파일 66개는 기존 Feature Freeze 보고서·체크리스트·Backlog·증거, A07 보고서·증거 및 `macos/Podfile.lock`이었다. [초기 로컬 패치](feature_freeze_fix_evidence/initial-unstaged.patch) · [초기 미추적 지문](feature_freeze_fix_evidence/initial-untracked.sha256)
- `git clone --no-hardlinks`로 기준 HEAD를 분리했다. 최종 후보에는 Daily/Mealtime 라이더 설정 화면 두 파일, 기존 공유 위젯 테스트, 신규 접근성 위젯 테스트 한 파일만 포함했다. Runner scheme과 macOS lock은 로컬 패치 대조군에만 사용했다. 최종 후보에 초기 `pumpAndSettle` 동작을 포함했고, 원래 체크리스트는 수정 전 지문으로 보존했다. 검증 후보의 네 파일을 원래 작업 트리에 반영했다. 기존 staged 상태, Runner scheme 및 macOS lock의 바이트를 보존했다. [이전 체크리스트 사본](feature_freeze_fix_evidence/initial-manual.md) · [작업 트리 대조](feature_freeze_fix_evidence/workspace-verification.txt)
- 패치 SHA-256은 `7c3603222d5d5bf97a4b5d19e6cc19ca6a873375d10509c4b86391ca4d4c4a6e`이다. 제품 642개는 `a4dfd71339fe9041eef84d9e3478fcc8f1d8f7c6c0971496c75e6bb3b2d3ee97`, 테스트와 통합 테스트 146개는 `b8d67afab2c8e10418cfadd51937a05d89af40816278c037f18035c90aa8dadd`이다. 정렬 경로 UTF-8, NUL, 파일 SHA-256 원시 바이트를 이어 SHA-256을 계산했다. 패치는 신규 파일까지 포함하며 깨끗한 기준 HEAD에 `git apply`로 재현할 수 있다. [후보 패치](feature_freeze_fix_evidence/candidate.patch) · [파일별 지문](feature_freeze_fix_evidence/fingerprints.json) · [패치 재현](feature_freeze_fix_evidence/patch-replay.txt)
- 2026-12-18 KST 승인 시점에 기준 HEAD에서 패치를 다시 적용해 4경로의 바이너리 diff가 보존된 패치와 바이트 단위로 일치함을 확인했다. 작업 트리의 대상 4파일과 제품·테스트 전체 지문도 확정 후보와 일치했다. 로컬 iOS Runner scheme 변경은 기준 HEAD의 scheme으로 대조했고 미추적 `macos/Podfile.lock`은 후보 범위에서 제외했다. 같은 후보에서 확보한 FF-01~03 검증 결과와 독립 리뷰 증거를 승계한다. [승인 시점 동일성 대조](feature_freeze_fix_evidence/freeze-baseline-confirmation.txt) · [기존 증거 체크섬](feature_freeze_fix_evidence/SHA256SUMS)

## 원인과 수정

### FF-01 · 라이더 안내

공유 설정 저장은 차량에 저장된 이미지가 없으면 기본 이미지 모드를 반환한다. 양 모드 편집 화면에서 차량 선택 저장 성공을 이미지 적용과 같은 초기화 경로로 처리해 커스텀 화면의 요청 문구와 가져오기 영역이 사라졌다. 신규 테스트의 기준 HEAD 대조군에서도 SQLite에 `supercar` 선택이 먼저 저장된 뒤 요청 문구가 화면에서 사라졌다. [기존 안내 probe](feature_freeze_evidence/shared-guide-probe.dart.txt) · [안내 수정 전 재현](feature_freeze_fix_evidence/before-guide.jsonl) · [새 회귀의 기준선 실행](feature_freeze_fix_evidence/before-exact-v2-regressions.jsonl)

차량 선택 저장이 성공하면 대상 차량의 저장된 좌표와 이미지를 열고 커스텀 편집 모드를 유지한다. 편집 데이터는 현재 차량에 귀속된다. 같은 저장 상태를 다시 읽은 화면 갱신은 가져온 이미지와 미저장 좌표를 유지하고, 다른 차량이나 실제로 변경된 저장 라이더는 해당 저장값을 연다. 이미지 선택과 프로필 쓰기가 겹쳐 다른 차량에 연결되는 것을 화면에서 방지한다. 적용 전에는 차량 선택만 SQLite에 반영되고, 새로 가져온 파일을 적용된 라이더로 연결하는 시점은 적용 버튼의 공유 트랜잭션이다. 두 화면의 가이드·프롬프트 문구와 공통 프로필·이미지 저장 계층은 바이트 동일하다.

1차 리뷰에서 단일 경로로만 저장된 다른 차량의 라이더가 새 이미지 적용 시 프로필에서 누락되는 경우를 확인했다. 설정 디코더가 메모리에서 단일 경로를 차량별 맵으로 보완하기 때문에 기존 `saveProfile`의 비교 기준에도 그 가상 항목이 포함됐다. 적용 시 SQLite에 실제 맵 항목 추가가 빠진 채 단일 경로가 새 차량으로 덮였다. 두 화면은 실제 저장 맵에 없는 레거시 항목을 변경분에 포함해 기존 차량의 파일 참조·좌표를 보존한다. 현재 차량을 명시적으로 기본으로 바꿀 때도 동일 정책을 적용했다. 1차 후보에서 양 모드가 `supercar`만 남기며 실패했으며 최종 후보에서는 차량별 맵과 단일 경로 두 경우 모두를 검증했다. [1차 독립 리뷰](feature_freeze_fix_evidence/v1-independent-review.md) · [단일 경로 재현](feature_freeze_fix_evidence/legacy-v1-red.jsonl)

양 모드 회귀는 통합 preview 내 실제 화면과 공유 프로필 SQLite, 합성 PNG, picker 및 Clipboard 채널 대역을 사용한다. 안내 순서, 차량별 표시 문구와 실제 `Clipboard.setData` 텍스트, 저장 전후 SQLite 값·revision, 다시 본 안내와 새 설정 인스턴스 뒤의 미리보기·네 조절값, 적용 전 이탈 후 기본 이미지, 적용·재조회 및 현재 차량만 기본 이미지로 전환되는 흐름을 검사했다. 기존 차량의 좌표와 파일 바이트 및 최신 파일의 보존을 확인했다. 기존 DB 실패·재시도 및 구매 잠금 테스트를 실행했다. 실제 OS 선택기·클립보드와 프로세스 재시작은 FZ1·FZ2에서 확인한다.

### FF-02 · 조절 슬라이더

기존 렌더링에서 글자 라벨은 조절 카드의 상위 의미 노드로 합쳐졌고 각 Flutter Slider 노드에는 이름 없이 퍼센트와 increase/decrease가 있었다. 네 기존 라벨을 해당 Slider 자체에 연결하고 표시용 텍스트의 중복 의미 노출을 제외했다. 슬라이더의 기존 시각 상태, 범위·눈금, 값 포맷, Y축의 표시/저장 부호 변환을 유지했다. [기존 위치 probe](feature_freeze_evidence/rider-axis-probe.dart.txt) · [수정 전 의미 트리](feature_freeze_fix_evidence/before-axis.jsonl)

새 회귀는 렌더링된 트리에서 크기 → 상하(Y) → 좌우(X) → 기울기 순서의 네 슬라이더를 찾아 각 지역화 이름, 현재 퍼센트, increase/decrease와 상위 노드의 이름 중복 여부를 검사했다. 두 조절 동작을 직접 보내 각 축이 독립 변경되는지 검사하고, 영역·눈금·기존 단일 저장 경로·저장 후 복원과 Y축 반전을 확인했다. 기기 발화·스와이프 탐색·키보드 초점은 iPhone·Android·iPad에서 **Not Tested**다. [FZ3 실기기 수락](FINAL_MANUAL_VERIFICATION_CHECKLIST_KO.md#rc-전-필수-실기기)

### FF-03 · 테스트 러너

- **Daily**. `ensureVisible` 및 SnackBar 제거 직후 프레임이 예약돼 있고 `avatarUseDefaultButton.hitTestable()` 결과가 0인 조건을 재현했다. 프레임 처리 전에 탭한 것이 실패의 원인이다. 기존 코드의 assertion 실패는 본문 끝의 위젯 언마운트와 정리를 건너뛰었다. 임시 대조 로그는 그 뒤 `owner.close()`의 세션 오디오 명령 대기(`_audioCommands`)에서 정체를 관측했다. 제품 코드 진단 출력은 격리 대조군에서만 사용했다. `pumpAndSettle`로 프레임을 기다리고 `finally`로 위젯 언마운트·비동기 정리를 수행했다. 의도적으로 펌프를 빼고 정리만 적용한 대조군은 동일 assertion 오류를 보고한 뒤 종료 1, 정상 러너 `done.success=false`로 끝났다. DB 실패 주입 두 곳의 메시지·시점 및 저장 실패/재시도 assertion을 유지했다. [기준 HEAD 실패](feature_freeze_fix_evidence/before-daily.jsonl) · [종료 대기 추적](feature_freeze_fix_evidence/before-cleanup-trace.jsonl) · [정리 대조](feature_freeze_fix_evidence/before-cleanup-control.jsonl)
- **Mealtime**. 이전 로컬 적용본 전체 실행에서 `confirmed completion recovers once and result home keeps selector below`가 시작되고 정상 종료가 없었다. 이번 깨끗한 HEAD 단독 필터에서는 이 테스트가 통과했다. 같은 로컬 scheme·테스트 펌프·macOS lock을 재현한 전체 대조군에서도 해당 케이스가 두 번 통과했다. 첫 번째 전체 대조는 약 125초에 외부 감시 한도에 닿아 전체 결과로 채택하지 않았다. 다음 대조는 종료 0과 `done.success=true`를 확인했다. 단독 필터는 한 테스트를, 전체 대조는 Flutter 기본 동시성으로 전체 스위트를 실행했다. 후보에서 이 테스트와 Mealtime 타이머·복구 제품 파일을 수정하지 않았다. 집중 반복 세 번과 후보 전체 실행에서 해당 케이스는 모두 통과했다. 과거 멈춤의 원인은 미확정이다. [이전 로컬 전체 로그](feature_freeze_evidence/verified-local-full.jsonl) · [깨끗한 HEAD 단독](feature_freeze_fix_evidence/before-meal-alone.jsonl) · [로컬 전체 대조](feature_freeze_fix_evidence/before-overlay-full-repeat.jsonl)

## 실행과 정상 완료

`pub get`은 오프라인 lock 고정으로 실행했다. Flutter 호스트 테스트는 제한 환경에서 127.0.0.1 로컬 소켓 bind가 거부되어 격리 복제본에서 호스트 권한으로 실행했다. 아래 명령의 전체 인수·시각·작업 경로·실제 프로세스 종료 코드와 중단 여부는 실행 원장에 있다. 강제 중단 뒤 발생한 종료 이벤트나 래퍼 코드 0은 정상 완료로 집계하지 않았다. [명령 원장](feature_freeze_fix_evidence/commands.jsonl) · [테스트 이벤트 대조](feature_freeze_fix_evidence/test-events.json)

| 실행 | 실제 종료 코드 | 정상 완료 이벤트 및 관측 |
| --- | --- | --- |
| `flutter test --no-pub --reporter json` · 깨끗한 HEAD, Daily 필터 | 0 · 중단 | Daily hit-test 실패 뒤 외부에서 중단. 정상 완료 없음. [원본](feature_freeze_fix_evidence/before-daily.jsonl) |
| 동일 테스트 · 정리 전/후 대조 | 0 · 중단 / 1 | 임시 로그에서 오디오 명령 대기까지 관측. 정리 적용 후 동일 assertion 실패 1, 정상 `done.success=false`. [대기 로그](feature_freeze_fix_evidence/before-cleanup-trace.jsonl) · [정리 로그](feature_freeze_fix_evidence/before-cleanup-control.jsonl) |
| 기존 안내·축 probe와 후보 신규 회귀의 HEAD 대조 | 1 / 0 / 1 | 안내 2건 예정 경로 중단, 이름 없는 의미 노드 2건 관측, 최종 신규 회귀 14건 의도한 assertion/탐색 실패. 각 실행에 `done` 확인. [안내](feature_freeze_fix_evidence/before-guide.jsonl) · [축](feature_freeze_fix_evidence/before-axis.jsonl) · [최종 신규 회귀](feature_freeze_fix_evidence/before-exact-v2-regressions.jsonl) |
| Mealtime 완료 복구 필터 · 깨끗한 HEAD | 0 | `done.success=true`, 성공 1. [원본](feature_freeze_fix_evidence/before-meal-alone.jsonl) |
| 로컬 패치 대조군 전체 · 두 차례 | 0 · 중단 / 0 | 첫 실행은 감시 종료로 미완료. 두 번째 `done.success=true`, 성공 1,344, 기존 skip 1, 실패 0. 두 번 모두 Mealtime 완료 복구 테스트 자체는 통과. [1차](feature_freeze_fix_evidence/before-overlay-full.jsonl) · [2차](feature_freeze_fix_evidence/before-overlay-full-repeat.jsonl) |
| 후보 라이더 집중 위젯 및 현지화 테스트 · 9파일 | 0 | `done.success=true`, 성공 69, 실패 0. [원본](feature_freeze_fix_evidence/candidate-rider-focus.jsonl) |
| 후보 FF-01~03 집중 필터 · 3회 | 0 / 0 / 0 | 각 `done.success=true`, 각 성공 17, 실패 0. [1차](feature_freeze_fix_evidence/candidate-repeat-1.jsonl) · [2차](feature_freeze_fix_evidence/candidate-repeat-2.jsonl) · [3차](feature_freeze_fix_evidence/candidate-repeat-3.jsonl) |
| 후보 전체 `flutter test --no-pub --reporter json` | 0 | `done.success=true`, 성공 1,358, 기존 skip 1, 실패 0. [원본](feature_freeze_fix_evidence/candidate-full.jsonl) |
| 후보 `--dart-define=ENABLE_UNIFICATION_PREVIEW=true` · bootstrap/feature flags | 0 | `done.success=true`, 성공 2, 실패 0. [원본](feature_freeze_fix_evidence/candidate-opt-in.jsonl) |
| 후보 `flutter pub get --offline --enforce-lockfile` | 0 | 잠금 고정 해석. [원본](feature_freeze_fix_evidence/candidate-get.txt) |
| 후보 `flutter analyze --no-pub` | 0 | 이슈 0. [원본](feature_freeze_fix_evidence/candidate-analyze.txt) |
| 후보 `python3 tool/audit_unification_localizations.py` | 0 | 125개 번들·3,845개 항목. [원본](feature_freeze_fix_evidence/candidate-l10n.txt) |
| 후보 `git diff --check HEAD` 및 작업 트리 `git diff --check` | 0 | 공백 오류 0. [후보](feature_freeze_fix_evidence/candidate-diff-check.txt) · [작업 트리](feature_freeze_fix_evidence/workspace-verification.txt) |

기존 로컬 패치 대조군에서 완료된 테스트 이름·경로·중복 수는 최종 후보에 모두 남았다. 후보의 추가 14건은 공유 안내·저장 이력 4건과 양 모드 5언어 Slider 10건이다. 이번 변경에서 기존 파일 삭제, 테스트 삭제, 신규 skip, 기존 기대값 약화는 0건이다. 이전 P8의 성공 1,334건 및 skip 1건과 대조한 기존 이름 교체 3건은 모두 수정 전 Feature Freeze 범위에서 발생했다. 현재 전체의 유일한 skip은 P8과 같은 `opt-in main opens preview before production bootstrap and preserves local data`이고 opt-in 실행에서 해당 케이스가 통과했다. [실행 이벤트 대조](feature_freeze_fix_evidence/test-events.json) · [이전 비교 자료](feature_freeze_evidence/test-preservation.json)

## 독립 리뷰

기존 읽기 전용 절차인 `codex exec --ephemeral -s read-only`를 사용했다. 제한 환경의 첫 실행은 app-server 기동 거부로 종료 1이었다. 호스트의 읽기 전용 절차로 1차·최종 검토를 각각 실행했고 둘 다 종료 0과 작성된 응답을 확보했다. 1차 리뷰는 단일 경로 데이터 유실과 편집 중 별도 공유 갱신을 지적했다. 최종 리뷰는 정확한 4경로 패치의 바이트, 기준 트리, 제품 642개 및 테스트 146개의 지문을 확인했다. 승인된 순차 안내·레거시 SQLite 보존·접근성 노드·테스트 정리 범위를 통과로 판정했고 추가 출시 차단 결함은 없었다. 리뷰 당시 후보 전체의 독립 출시 판정은 공유 갱신 결함을 근거로 **미통과**였다. 그 판정과 원문을 보존한다. 현재 Feature Freeze의 GO는 아래 소유자 위험 수락을 반영한 판정이다. 저장 중 연속 조작 피드백과 Mealtime의 기존 잠긴 차량 초기 표시를 Backlog에 기록했다. Daily의 잠금 폴백은 홈과 같은 규칙을 적용했다. [1차 리뷰 원문](feature_freeze_fix_evidence/v1-independent-review.md) · [최종 리뷰 원문](feature_freeze_fix_evidence/independent-review.md) · [최종 리뷰 요청문](feature_freeze_fix_evidence/independent-review-prompt.md) · [초기 제한 환경 로그](feature_freeze_fix_evidence/v1-independent-review-sandbox-transcript.txt)

### 편집 화면 밖의 공유 프로필 갱신 · 제품 소유자 위험 수락

편집 화면이 열린 동안 공유 소유자가 차량을 바꾸거나 같은 차량의 저장 이미지를 교체하면, 이미 열린 화면이 그 알림을 받아도 새 설정 인스턴스를 받지 않는 경로에서 이전 상태를 유지한다. 현재 작업의 SQLite 대조에서 공유 차량을 `supercar`로 바꿔도 Daily 편집 화면은 `motorcycle` 요청 문구를 표시했다. 다른 대조에서는 같은 차량의 새 이미지 참조가 저장된 뒤 이전 편집 화면에서 좌표를 적용하자, SQLite의 차량별 참조가 이전 이미지로 되돌아갔다. 두 probe는 각 종료 1과 정상 `done.success=false`로 재현됐고 검증 후보 테스트에는 넣지 않았다. Mealtime에도 같은 저장 전이가 있다는 것은 독립 리뷰의 정적 판정이며 동일 동시 갱신의 호스트 재현은 Daily에 한정했다. [차량 프롬프트 재현](feature_freeze_fix_evidence/external-update-probe.jsonl) · [이미지 덮어쓰기 재현](feature_freeze_fix_evidence/external-update-write-probe.jsonl) · [격리 probe 패치](feature_freeze_fix_evidence/external-update-probe.patch)

2026-12-18 KST 제품 소유자는 현재 Timey Rider가 공유 프로필의 동시 작성을 지원하지 않으며 정상적인 사용자 동선에서 해당 조건이 발생하지 않는다고 판단했다. 이 제품 지원 범위에 근거해 출시 위험을 수락하고 해당 결함을 출시 차단 목록에서 Post-Release Backlog로 옮겼다. 결함 상태는 **미해결**이며 독립 리뷰와 재현 기록은 유효하다. [Post-Release Backlog](POST_RELEASE_BACKLOG_KO.md)

## 기존 증거의 유효성과 잔여 수락

| 범위 | 증거 적용과 잔여 확인 |
| --- | --- |
| 타이머·세션·SQLite·보상 | P8의 전이·저장·복구·보상 멱등성·native write/kill/read 근거를 승계한다. 이번 변경은 라이더 화면과 위젯 테스트에 한정됐고 해당 제품 경로와 파일이 동일하다. 실제 기기 복귀·완료·보상 수락은 D1·D2 및 해당 행에 남아 있다. |
| 오디오·IAP | P8/Delta의 백그라운드·인터럽트·오디오 세션·알람 채널 및 권한 저장·구매 복원 검증을 승계한다. 실제 청취·D7·공식 스토어 거래는 해당 D/R 행에서 검증한다. |
| 라이더·접근성 | 공유 프로필 UI와 개별 슬라이더 호스트 검증은 이 후보의 결과를 사용한다. 실제 사진·Files 경로와 OS Clipboard, 재실행, 좁은 화면·최대 글자, VoiceOver/TalkBack, 키보드는 FZ1~FZ3 및 D8에 남아 있다. |
| A07·Native | 기존 A07-1 cold, A07-2 60분, A07-3의 100회 전환·GC와 채널, A07-4 저장 계측과 기존 제한을 승계한다. 변경된 라이더 화면이 예전 타이머·미디어·저장 계측 경로에 새 호출을 추가하지 않아 해당 native/성능 시나리오를 재실행하지 않았다. 관련 라이더·접근성 실기기 수락 및 화면 밖 native decoder 직접 증거 또는 승인된 A07-3 대체 수락이 필요하다. |
| 릴리스 | 마커음 등 배포 권리, P8 수락, CD-02 전환 승인 및 RC 형식 검증이 남아 있다. |

기존 P8 Final·Delta·A07·Feature Freeze 증거의 검사 시점 SHA256SUMS를 확인했다. 기존 보고서와 로그를 보존했다. 기존 지문 목록이 참조하는 체크리스트와 Backlog의 수정 전 파일은 같은 바이트로 새 증거 폴더에 보존했다. [P8 Final 무결성](feature_freeze_fix_evidence/prior-p8-checksums.txt) · [Delta 무결성](feature_freeze_fix_evidence/prior-delta-checksums.txt) · [A07 무결성](feature_freeze_fix_evidence/prior-a07-checksums.txt) · [이전 Freeze 무결성](feature_freeze_fix_evidence/prior-freeze-checksums.txt) · [이전 Backlog 사본](feature_freeze_fix_evidence/initial-backlog.md) · [최종 실기기 체크리스트](FINAL_MANUAL_VERIFICATION_CHECKLIST_KO.md) · [Post-Release Backlog](POST_RELEASE_BACKLOG_KO.md)
