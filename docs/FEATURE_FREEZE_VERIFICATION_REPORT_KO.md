# Timey Rider Feature Freeze 및 최종 변경분 검증

2026-12-18 KST · 검증 대상 `e6e552cf557d260abf6fa8fc2c509f7505ca1902` · 직전 검증 기준선 `be33f5395cb4119d2d1803fc7feffc85d609db22`

| 판정 | 결과 | 근거 |
| --- | --- | --- |
| Feature Freeze 승인 | **NO-GO** | 후보 SHA와 지문을 고정했다. 공유 프로필의 라이더 안내 경로와 조절 컨트롤의 접근성 차단 사항, 깨끗한 HEAD의 자동 검증 실패가 남았다. |
| 최종 실기기 검증 진입 | **NO-GO** | 필수 수락의 시작을 보류한다. 전용 장치에서 결함 재현·영향 확인 및 환경 준비는 가능하다. |
| P8 전체 완료 | **NO-GO** | D1~D9·해당 D10·라이더 수락, A07-3과 차단 사항이 남아 있다. |
| CD-02 전환 및 RC 생성 진입 | **NO-GO** | P8 수락과 별도 전환 승인이 선행되어야 한다. 스토어 거래, 덮어 설치와 서명된 RC 품질은 이후 판정한다. |

## 1. 기준선과 파일 동일성

- **이전 P8**. 원 후보 `f5a640daae16ac2d670bf3d836c250f42ab72c21`는 기록된 부모 `e754d2a`의 별도 복제본에 보존 패치를 적용해 확인했다. 패치 SHA-256 `34ea452f9ffbcbe4e9d58278071b3f56cdaa7b8b223c8b0854f8df6bf984c41c`, Git 트리 `4e504470cfe89065b3b883aca9334bbb11e2bcea`, 변경 파일 7/7이 일치했다. Delta의 로컬·누적 패치 지문도 기록과 일치했다. P8 Final 수정, Delta, A07 증거의 SHA256SUMS 세 묶음이 모두 통과했다. [P8 Final](unification/P8_FINAL_VERIFICATION_REPORT_KO.md) · [Delta 검증](P8_DELTA_VERIFICATION_REPORT_KO.md) · [Delta 수정 계획](P8_DELTA_FIX_PLAN_KO.md) · [파일 지문](feature_freeze_evidence/fingerprints.json)
- **직전 완료 자동 검증 기준선**. `/private/tmp/p8fresh`의 깨끗한 체크아웃은 `be33f53`이며, `lib/test/integration_test` 464개 지문 `45ffa842f838d57fad176532fa947beedcb0d4eea3edae970119ed8edf9d89c4`가 보고서와 일치했다. 기존 전체 성공 1,334·skip 1의 이벤트 지문도 일치했다. 이전 작업용 `/private/tmp/p8fix1216`은 테스트·통합 테스트 9파일과 임시 probe 2개가 달라 기준선으로 채택할 수 없다. 12월 17일 안내 검증용 임시본의 lib/test 457개는 `be33f53`과 동일했다. 후기 안내 실행 로그는 후보 지문과 연결되지 않아 현재 판정은 금일 실행으로 내렸다. A07 대상 `7559ddc`는 `be33f53`에 문서 한 파일만 추가한 시점이다. [Delta Fix 보고서](P8_DELTA_FIX_REPORT_KO.md) · [A07 보고서](P8_A07_DEVICE_PERFORMANCE_REPORT_KO.md) · [이벤트 대조](feature_freeze_evidence/test-preservation.json)
- **실행 시점**. HEAD의 Git 트리는 `f42239c7579c4f032a92ae8ed71f01f070a2c360`. staged 0. 기존 unstaged 2개는 iOS Runner scheme의 **LaunchAction** Debug→Profile과 shared widget 테스트의 SnackBar 제거 뒤 **pumpAndSettle** 한 줄이다. 미추적 11개는 A07 보고서와 증거 9개, macOS Podfile.lock이다. iOS 로컬 scheme과 macOS lock은 이전 Delta 지문과 같다. scheme의 시뮬레이터 Profile Run 제약은 기존 D-ENV-01 증거가 유효하다. 버전 `1.0.0+2`, pubspec와 Dart lock은 기준선과 바이트 동일, iOS Podfile.lock은 추적 목록에 없다. 로컬 macOS lock은 모바일 후보 의존성이 아니다. [로컬 패치](feature_freeze_evidence/local-overlay.patch) · [D-ENV-01](P8_DELTA_VERIFICATION_REPORT_KO.md#독립-리뷰와-지적별-판정)

| 스냅샷 | 제품 642개 SHA-256 | 테스트 및 통합 테스트 SHA-256 |
| --- | --- | --- |
| Delta Fix `be33f53` | `0bbf4c1a5ed3c63b823d94d3c2d544e67aeced5bcad84a87199672dcaa84fa71` | 144개 · `83cf9cbdd352000900919df1129b208de1cd58874276288b1a8e98ebce7deccc` |
| 깨끗한 HEAD `e6e552c` | `6bb067736bb1159a70eaf86e6de15f633ae6b1a9b1192ea1fabb4a0d017054d6` | 145개 · `290a33d1e722e56f6ff5d3f895c83153f82c6288e5ac69ff5e87b254d6347548` |
| 로컬 진단 복제본 | `ca9858286039488d84ae509c863d40ecbf99d31a1a1077974bde0de01d968d0f` | 145개 · `37b2c7c9136ae3b51bfc09cd42ddca9841151fdfd681f548ae6423a38a711409` |

제품 지문은 추적된 lib, assets, 플랫폼 디렉터리, pubspec와 lock의 내용을 대상으로 한다. 정렬 경로 UTF-8, NUL, 파일 SHA-256 원시 바이트를 이어 다시 SHA-256을 계산했다. Dart lock SHA-256은 `6fe0d9dc8fa8dbc573bc5229d7cc7cf55eff7a24aec3b79f5d5f0a6a0d71b33d`. 로컬 진단에는 기존 두 패치와 macOS lock을 복제했으며, 미추적 파일은 개별 지문으로 고정했다. 제품·기존 테스트·사용자 변경을 보존했다. [경로별 지문과 환경 증거](feature_freeze_evidence/)

## 2. 전체 변경과 집중 검증

| 커밋 | 영향 |
| --- | --- |
| `7559ddc` | Delta Fix 결과 문서만 추가. |
| `33028cb` | Daily/Mealtime 안내를 AI 우선 순서로 변경하고 양 모드 5언어 문구·테스트 정리. |
| `72f4630` | AI 요청 복사 → 외부 도구 → 가져오기·미리보기·적용을 안내. 양 모드 5언어 모달 행을 검증. |
| `c51184c` | 크기 → 상하(Y) → 좌우(X) → 기울기 순서. Y 표시·콜백의 부호 변환, X 값, 범위·눈금·키 유지. |
| `e6e552c` | 양 모드 기본/사용자 이미지 차량 카드의 캡슐 제거, 카드 제목·선택·프롬프트 유지. 별도 Mealtime 위젯 회귀 추가. |

총 22파일, +663/−232. 제품 16파일은 양 모드의 화면 2개, 가이드 2개, 문구 인터페이스 2개와 언어 파일 10개다. 테스트 5파일(신규 1), 문서 1파일. 나머지 추적 경로에 변경이 없다. [전체 파일 목록](feature_freeze_evidence/range-files.tsv) · [커밋 목록](feature_freeze_evidence/range-commits.txt)

- **라이더 좌표·데이터**. 양 모드 분리 화면의 태블릿 폭 probe에서 기존 단일 경로와 비대칭 X/Y/크기 값을 열고 Y→X 표시 위치, 변경 뒤 저장값 X=0.05/Y=−0.125/크기=1.3, 위젯 제거·재생성 후 Y 슬라이더 0.125를 관측했다. 기존 커스텀 차량별 매핑·정규화·SharedAppProfile·SQLite 연결은 동일하다. 양 모드 실제 프로세스 재시작과 사진 파일 보존은 FZ2가 담당한다. [좌표 및 semantics 원본](feature_freeze_evidence/rider-axis-confirm.jsonl)
- **언어·프롬프트**. 125개 번들·3,845개 항목을 확인했다. 양 모드의 5개 언어·각 12차량, 총 120개 매핑과 차량 힌트를 검토했다. 변경된 아바타 안내에 보간 placeholder가 없고, 추가·삭제 인터페이스와 구현은 분석을 통과했다. 기존 카탈로그는 바이트 동일하다. Daily의 실사 보존과 Mealtime의 캐릭터 스타일 차이, 기존 밝은 단색 배경 fallback은 기존 동작이다. 굴착기 작업복 충돌과 사진 저장 경로만 후속 항목으로 기록했다. 단독 화면은 표시 중인 문구를 클립보드에 그대로 쓰는 대역 검증을 포함한다. 양 모드 5언어의 320dp·2배 안내 모달은 스크롤·잘림·닫기를 검사한다. 공유 경로와 실제 화면 읽기 차단 사항은 아래에 기록했다. [현지화 로그](feature_freeze_evidence/head-l10n.txt) · [프롬프트 대조](feature_freeze_evidence/prompt-audit.txt)
- **이미지 리소스**. picker, crop/resize, 앱 내 저장 경로, 기존 파일 fallback, dispose 및 1024px 정규화 로직은 동일하다. 출력 크기 제한은 디코딩 이후에 적용된다. 현재 변경으로 디코더 수명 계약이 달라졌다는 증거는 없다. 실제 gallery/파일 경로나 대용량 이미지의 플랫폼 메모리는 FZ1·FZ2에서 검증한다. [저장 서비스](../lib/services/local_avatar_image_service.dart) · [공유 이미지 서비스](../lib/shared/profile/unified_avatar_image_service.dart)

## 3. 이전 P8 증거의 현재 유효성

| 영역 | 분류 | 승계 근거 및 잔여 |
| --- | --- | --- |
| 타이머·코스·상태 전이, 세션 소유·복구 | **Valid** | 코스, 시작·시간 계산, 세션 coordinator와 lease, Android/iOS 프로세스 write/kill/read fixture 의존 파일 동일. 기존 native 복구를 승계한다. D1/D2 실제 복귀는 **Not Tested**. |
| SQLite·보상 | **Valid** | 저장 스키마·세션 트랜잭션·결과 writer·알람 ack·멱등 지급 코드와 중요 테스트 동일. CD-01/03~07/11~14와 F01~F03 자동 안전성 범위 유지. 현재 라이더 DB 실패 복구의 호스트 게이트는 별도 FF-03. |
| BGM lifecycle, 인터럽트, 외부 음악, 종료음·효과음 | **Valid** | 이후 양 모드 플레이어, 큐, 임대, AppDelegate, 마커·응원·알람 파일 차이 0. P8-AUDIO-1 활성화 거절 후 resume 0과 재시도, D-AUDIO-01 OFF 뒤 큐 시작 0, D-AUDIO-02 활성 독립 음원 및 마커 동안 stale 해제 0의 테스트·Native 증거 유지. D2~D6 및 해당 D10 체감·실제 청취는 **Not Tested**. |
| IAP 구매·복원·권한 | **Valid** | P8-IAP-1의 늦은 이전 거래 cancel/error 방어, 권한 선저장·ack·restore·가드 테스트와 플랫폼 상품/설정 그대로. CD-08·HR-01/03 및 CD-16 권한 갱신의 자동 근거 유지. 카드 캡슐 제거 이후 locked 흐름의 실기기 D7과 공식 R3는 **Not Tested**. |
| 에셋·리소스·CD/HR | **Valid** | 런타임 및 보관 원본 65쌍과 로더, 플랫폼, decoder 수명·단일 controller/구독 로직 변경 0. CD-09/10 오류 UI, CD-13/15·HR-02 화면 소유권에 새 호출 없음. HR-04 보관 정책은 기존 유예. CD-16 라이더 저장 UI의 현재 자동 결과와 FF-01은 별도 판단한다. |
| 접근성·라이더 UI | **Revalidation Required** | P8 기존 진행 카드·음향 경로는 동일하고 그 native 레이아웃 근거를 승계한다. 아바타 안내·축 순서·초점/레이블 및 공유 흐름이 이번 범위다. 호스트 좌표 검증 완료, FF-01/02 재현, 양 OS 및 iPad D8/FZ1~FZ3 실제 수락 **Not Tested**. |
| A07 | **Valid** 일부 · **Not Tested** 일부 | 7559ddc의 A07-1 cold 5/5, A07-2 60분·갱신 간격, 100회 전환·GC, iOS 저장/UX 관측값을 승계한다. A07-3 화면 밖 native decoder 직접 계측과 실제 D9 수락, 알람 청취, 추가 UX의 Android ANR은 미실행. A07-4 1,000건 실사용 Pass와 10,000건 스트레스 Fail·비차단 재분류의 근거는 기존 소유자 재검토 그대로 적용한다. |
| RC 정책·실제 거래·배포 권리 | **Blocked** | CD-02와 승인된 실제 후보·스토어 환경·패키지/권리 확인이 필요하다. 마커음 배포 근거 및 RC 고지 보류를 R4에 유지한다. |

[Delta 실행·감사 판정](P8_DELTA_VERIFICATION_REPORT_KO.md) · [Delta Fix 안전성](P8_DELTA_FIX_REPORT_KO.md) · [기존 독립 감사](unification/INDEPENDENT_CODE_AUDIT_KO.md) · [감사 검증](unification/INDEPENDENT_AUDIT_VALIDATION_KO.md) · [A07 증거와 재검토](P8_A07_DEVICE_PERFORMANCE_REPORT_KO.md)

변경된 라이더 UI에서 공유 음향·저장·네이티브 의존성으로 새 호출이 생기지 않았다. 기존 Native Integration·플랫폼 채널 실패 주입 및 Profile 성능 재측정은 중복 실행하지 않았다. 새 실패 주입은 공유 라이더 경로와 의미 트리를 호스트에서 관측하는 데 한정했다.

## 4. 자동화와 독립 리뷰

Flutter 3.44.1 `924134a44c` / Dart 3.12.1. 쓰기 가능한 임시 SDK·캐시를 사용했다. 최초 sandbox의 Flutter 테스트는 로컬 소켓 bind 거부로 실패했다. 해당 시도는 환경 실행 증거이며, 기능 검증은 호스트 권한의 격리 복제본에서 다시 실행했다.

| 실행 | 종료 및 판정 |
| --- | --- |
| `flutter pub get --offline --enforce-lockfile` | 0. HEAD·로컬 적용본·대조군 모두 lock 고정 해석. |
| `flutter analyze --no-pub` | 0. 이슈 0건. |
| `python3 tool/audit_unification_localizations.py` | 0. 125개 번들, 3,845개 항목. |
| `git diff --check` | 0. 기준선→HEAD 및 staged·unstaged·HEAD→작업 트리 모두 통과. |
| 깨끗한 HEAD `flutter test --no-pub --reporter json` | 성공 1,341, 기존 skip 1, Daily 공유 라이더 오류 1. 오류 뒤 종료 단계가 멈춰 중단했다. 이후 같은 파일의 집중 재실행에서도 재현했다. 전체에서 실행되지 않은 나머지 2건은 필터로 따로 실행해 둘 다 성공했다. |
| 로컬 패치 적용본 전체 | 성공 1,342, 기존 skip 1. Mealtime 완료 복구 1건이 끝나지 않아 중단했다. 해당 검사는 별도 깨끗한 HEAD 단독 실행 1/1 통과. 로컬 패치 적용본 shared suite 7/7 및 기존 기준선 동일 suite 7/7 통과. |
| 기존 preview opt-in | 0. `ENABLE_UNIFICATION_PREVIEW=true`를 사용한 bootstrap/feature flags 2/2 통과. |
| 집중 회귀 및 probe | 깨끗한 HEAD 라이더·현지화·이미지 서비스 59/59, 좌표·저장값 복원 2/2. 공유 안내 경로 probe는 최신·기준선 각각 예상 조건에서 오류 2건, 종료 1. 첫 좌표 probe의 종료 1은 임시 하네스 semantics handle 정리 오류였고 해당 하네스를 수정하여 재실행했다. |

강제 중단한 Flutter 래퍼는 종료 코드 0을 반환했지만 세 실행(HEAD 전체, 로컬 전체, 동일 shared suite 재현)과 중복 집중 실행 모두 정상 `done` 이벤트가 없다. 중단 직후의 sink 오류는 정리 오류다. 실행 중 판정은 원 주장과 타임스탬프로 구분했다. [전체 명령·종료 코드](feature_freeze_evidence/commands.jsonl) · [중단 및 리뷰 실행 기록](feature_freeze_evidence/run-notes.txt) · [이벤트·케이스 대조](feature_freeze_evidence/test-preservation.json)

이전 1,334 성공의 suite·이름·중복 수를 대조했다. 최신에서 이름 세 개가 교체됐고 새 이름은 13개다. 기존 테스트 파일 삭제 및 신규 skip 0. Daily 안내의 모달/인라인 기대값, 차량 선택, Mealtime 모달이 교체됐다. 새 모달은 10가지 화면/언어 조합과 샘플·닫기를 검사한다. 기존 Daily 인라인의 두 방법 본문 직접 검증은 줄었고, 위치 변경 이전 공식 테스트는 키로 슬라이더를 찾기 때문에 순서 회귀를 검출하지 못한다. FF-01 공유 경로와 위치 순서를 임시 probe로 보완했다. P8의 오디오·구매·세션 안전성 테스트 파일의 assertion 변경은 없고, 기존 로컬 CD-16 한 줄은 프레임 대기만 추가한다. 최종 실행 미완료·오류는 위와 같이 별도로 남겼다.

독립 리뷰는 기존 워크플로우의 `codex exec --ephemeral -s read-only`로 `be33f53..e6e552c` 및 로컬 두 hunks만 확인했다. 제한 환경에서 app-server가 기동하지 않아 호스트 권한의 동일 읽기 전용 프로세스로 재실행하여 종료 0과 응답을 확보했다. 제품 수정 루프를 사용하지 않았다. P8 Final의 독립 판정과 Delta 대체 리뷰에서 지적한 이전 구매·오디오 안전성은 관련 코드·검증 계약 동일성 및 최신 호스트 증거의 범위에서 승계한다. 기존 agy 시간 초과 자체는 완료 근거가 아니다. [이번 리뷰 원문](feature_freeze_evidence/independent-review.md) · [이전 후보 리뷰](unification/p8_evidence/fix/result/independent-review.txt) · [Delta 독립 리뷰 원문](p8_delta_evidence/independent-codex.txt)

## 5. Release Blocker와 후속 작업

| ID · 심각도 | 재현·영향 | 권장 수정 방향 |
| --- | --- | --- |
| FF-01 · 높음 · 공유 라이더 안내 실패 | 양 모드 통합 preview에서 직접 만든 라이더 선택 → 저장 이미지 없는 다른 무료 차량 `supercar`로 전환 → 저장 완료 후 요청 문구를 연다. 실제 공유 DB·위젯 fixture 양 모드에서 prompt가 사라져 다음 단계가 중단됐다. 기존 기준선에도 같은 상태 전이가 있고 최신 5언어 안내가 이 순서를 명시한다. 사용자가 커스텀을 다시 선택해야 진행된다. | 차량별 영속 이미지와 편집 중의 커스텀 모드를 유지하는 경계를 정리하거나, 안내 순서가 공유 경로의 동작과 일치하도록 한다. 양 모드에서 안내대로 복사·가져오기까지 이어지는 회귀가 필요하다. |
| FF-02 · 높음 · 필수 접근성 | 저장한 라이더를 열고 위치 조절로 탐색. 양 모드의 개별 접근성 노드에 increase/decrease, Slider 역할과 백분율이 있고 컨트롤 이름이 없다. 축 라벨이 섹션 부모의 텍스트에 합쳐져 개별 축을 식별할 수 없다. 기존 구현의 미검증 결함이며 순서만 바꿔도 의미 이름은 생기지 않는다. 모바일 스크린리더 수락은 FZ3에서 남아 있다. | 각 컨트롤에 언어별 접근성 이름을 연결하고 중복 발화를 점검한다. 양 OS에서 상하 → 좌우 탐색과 독립 조정을 스크린리더로 검증한다. |
| FF-03 · 검증 차단 · 깨끗한 HEAD 테스트 | Daily 라이더 DB 실패 후 재시도 검증의 두 번째 오류 구간에서 `avatarUseDefaultButton` hit-test 대상 0으로 실패했다. 같은 파일의 이전 기준선 및 로컬 pumpAndSettle 적용 집중 실행은 통과했다. 로컬 한 줄은 assertion을 유지하나 HEAD 결과는 그대로 남는다. | 테스트의 프레임 동기화 원인을 검토하고 별도 승인 뒤 기존 어설션을 유지한 상태로 깨끗한 후보의 전체 테스트를 통과시킨다. 제품의 트랜잭션 손상이 확인된 사례와 구분한다. |

[양 모드 공유 경로 재현](feature_freeze_evidence/shared-guide-probe.jsonl) · [기준선 대조](feature_freeze_evidence/control-baseline-guide.jsonl) · [좌표 및 의미 노드](feature_freeze_evidence/rider-axis-confirm.jsonl) · [깨끗한 HEAD 전체 로그](feature_freeze_evidence/verified-head-full.jsonl) · [로컬 집중 로그](feature_freeze_evidence/verified-local-focus.jsonl)

기존 출시 조건에 따라 A07-3 및 필수 실기기 미검증은 P8 승인 차단으로 남긴다. 마커음 등 RC 실제 배포 권리를 확인할 수 없는 에셋이 포함되면 배포 수락을 차단한다. 현재 저장소의 마커음 메타데이터는 기존 `license-cleared-resource` 기록이며 제작자·원본의 추가 근거가 남아 있다. A07 장기 스트레스, HR-04, 안내의 비차단 개선은 별도 Backlog에 기록했다. [마커음 증거 위치](../assets/audio/marker/_licenses/marker_01/README.md) · [출시 후 Backlog](POST_RELEASE_BACKLOG_KO.md)

## 6. 다음 기준선과 승인 순서

1. 승인된 차단 사항을 별도 작업으로 처리하고 신규 SHA의 범위·지문·전체 자동화·영향받은 독립 리뷰를 기록한다. Feature Freeze 승인 후 허용되는 변경은 별도 승인된 blocker 수정, CD-02, 버전/빌드, 서명·배포에 필요한 설정, 심사 대응 필수 변경이다. 각각 새 영향 분석과 재검증을 거친다.
2. 수정 후보에서 D1~D9, 해당 D10, FZ1~FZ3, A07-3과 권리 확인 잔여를 수락한다. [최종 실기기 확인표](FINAL_MANUAL_VERIFICATION_CHECKLIST_KO.md)
3. P8 승인과 별도로 CD-02 전환·RC 생성을 승인받는다. 전환 후 변경 영향과 전체 자동화, 변경된 기기 흐름을 재검증한다. RC에서 R1~R4를 수락하고 최종 **RC Code Freeze**의 SHA와 서명 산출물 해시를 고정한다.
