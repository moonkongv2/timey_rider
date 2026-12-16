# P8 Delta 검증 보고서

**최종 실기기 검증 진입 NO-GO · P8 전체 완료 NO-GO · CD-02 전환/RC 생성 NO-GO.** 검증 트리의 기존 회귀 1,317건은 통과했지만, 독립 리뷰 뒤 추가한 시험에서 양 모드의 BGM 대기열과 iOS 공유 오디오 세션 보호가 실패했다. 지금 가능한 실기기 작업은 영향·재현 조건을 좁히는 진단이다. 실제 차단 분기는 아래 D-AUDIO-01/02를 따른다.

## 기준선과 검증 대상

2026-12-15 KST에 원 저장소의 `main` HEAD `ed799be833d34a97b9381d510306373f43db3327`와 당시 작업 트리를 고정했다. 이전 P8 후보 `f5a640daae16ac2d670bf3d836c250f42ab72c21` 객체는 현재 저장소에 없다. 원래 부모 `e754d2af2479de1f6018ec3a66917ad5d2b053a2`에 보존 패치를 적용했다. 패치 SHA-256, 후보 파일 7개 각각의 SHA-256, 전체 Git 트리 `4e504470cfe89065b3b883aca9334bbb11e2bcea`가 이전 보고서 증거와 일치했다. 당시 최종 디렉터리의 SHA256SUMS도 검증했다. 이 트리를 기준선으로 사용했다. [기존 계획](unification/P8_FINAL_VERIFICATION_PLAN_KO.md) · [P8 최종 보고서](unification/P8_FINAL_VERIFICATION_REPORT_KO.md) · [기존 후보 지문](unification/p8_evidence/fix/result/result.json)

| 입력 | 검증 범위 |
| --- | --- |
| HEAD와 로컬 수정 | staged 0개, unstaged 9개. 기존 P8 제품·테스트 수정 7개, iOS Runner scheme(Debug → Profile인 LaunchAction), 취소 버튼 계획서 변경을 포함했다. 현재 테스트 대상은 HEAD 단독으로 빌드한 앱과 다르다. |
| untracked | macOS Podfile.lock을 스냅샷에 포함하고 모바일 앱의 의존 관계와 분리해 비교했다. 기존 P8 계획·보고서·수동표·증거는 읽기 전용 참고 자료로 보존했다. 생성물과 로컬 자격 파일은 빌드 입력으로 복사하지 않았다. [시작 시 상태 전체](p8_delta_evidence/initial-status.txt) |
| 실행 대상 | 격리 커밋 `0859d6cc0da894c14f3f2e246d10efa15d830995`, 트리 `a6659e25f2a12b274edd54fabdd4e638f0922003`. 기준선 대비 58파일, +2,606/−608. 7개 기존 후보 파일 중 6개는 바이트 동일하고, 나머지 종료음 테스트에는 BGM 실패 전파 assertion이 추가됐다. 호스트·iOS·Android 각각 별도 복제본을 사용했다. [스냅샷과 파일 SHA-256](p8_delta_evidence/snapshot.json) · [누적 패치](p8_delta_evidence/cumulative.patch) · [HEAD의 로컬 패치](p8_delta_evidence/working.patch) |
| 환경 | macOS 27.2.1 arm64, Flutter 3.44.1, Dart 3.12.1, Xcode 27.2, CocoaPods 1.16.2, Android SDK 36.1.0, JDK 21.0.10. 전용 iOS 18.6 시뮬레이터와 Android 15/API 35 arm64 태블릿 AVD의 별도 읽기 전용 인스턴스를 사용했다. Flutter doctor에 일부 Android SDK 라이선스 경고가 있다. [환경 원본·개인 단말 식별자 가림](p8_delta_evidence/host-environment.log) |

## 누적 변경과 의존 관계

기준선에는 미커밋 P8 수정이 있으므로 단순히 HEAD 간 커밋 수만 비교하면 구매·오디오 수정이 빠진 것으로 보인다. 공통 부모 이후의 4개 커밋, 기준선→현재 HEAD 및 기준선→실제 실행 트리를 각각 보존했다. [커밋별 전체 파일](p8_delta_evidence/commits.txt) · [기준선→HEAD](p8_delta_evidence/baseline-to-head.tsv) · [기준선→실행 트리](p8_delta_evidence/changes.tsv)

| 커밋 | 직접 변경 | 간접 영향과 재검증 |
| --- | --- | --- |
| dc516a0 | 양 홈의 진행 카드에서 취소·이어가기 양쪽 문구 폭을 고려해 배치 | 단독/통합 홈, 긴 번역·절대 터치 크기·큰 글자, 도착 후에도 올바른 세션에 전달되는지 확인 |
| c36daf0 | 양 모드 한국어 취소·유지 문구와 확인 대화상자 버튼 배치 | 5언어 닫기/확정과 키보드·화면 읽기. 단순 닫기가 주행을 취소하면 데이터·시간 복구에도 영향 |
| 7d0cf31 | 설정 편집을 모드 기본값과 동일 키의 running/paused 세션에 한 트랜잭션으로 저장. 두 타이머 및 설정 화면이 변경을 구독 | 세션 변경 직렬화·도착 순서, 저장 후 reload 실패, 이전 스냅샷이 새 설정을 덮는 경합, 알람 ack·pending·보상. native SQLite의 모드별 5개 새 프로세스 경계 검증 필요 |
| ed799be | BGM 성공 후 상태 반영·실패 전파, 자체 오디오 점유 확인, 시스템 UI 왕복, Swift 활성화 ID 단조 증가 | 양 모드 서비스·공유 presentation lease·Android 조회·iOS 세션·마커·응원·종료 알람까지 영향. 네이티브 채널과 실제 플레이어를 추가 검증 |

오디오 감사의 다섯 항목을 대조했다. ① Android inactive 왕복은 기존 BGM을 유지하고 실제 background 복귀에 조용한 샘플을 사용한다. ② 실패한 시작은 playing으로 확정하지 않고 같은 세대의 매 tick 재시도를 억제한다. ③ BGM 조회를 위해 응원·효과음을 중단하지 않는다. Android SoundPool 마커는 재생 완료 신호가 없어 재생 명령 종료 후 3초를 보호한다. ④ 외부 음악에 양보한 세션은 단순 복귀 시 보류하고 명시적 재개 등에서 다시 평가하는 제품 정책이다. ⑤ iOS는 최신 ID보다 큰 요청만 수락하며 늦은 응답이 폐기된 화면을 되살리지 않는다. Android가 동시에 재생 중인 자체/외부 미디어의 소유 앱을 특정하지 못하는 구간과 실제 출력 경로는 실기기로 남긴다. [추가 오디오 감사](TIMER_BGM_LIFECYCLE_REVIEW_KO.md) · [진행 중 설정 계약](ACTIVE_TIMER_AUDIO_SETTINGS_PLAN_KO.md) · [외부 음악 공존 정책](EXTERNAL_AUDIO_COEXISTENCE_PLAN_KO.md)

## P8별 증거 재사용과 감사 불변성

다음 표에서 재사용은 같은 입력이 유지된 범위에 한한다. 신규 실행 결과와 실제 기기 수락 판정은 아래에 구분한다.

| 항목 | 이전 증거에서 유지되는 부분 | 다시 확인한 경로와 남은 수락 |
| --- | --- | --- |
| 01 타이머·코스 | 코스 모델·스케줄, P7 기본 조작 | 양 타이머 화면의 설정 리스너와 재개 동작 변경. 호스트에서 경과 시간·pause·코스 복귀, D1에서 기기 시각·표시 |
| 02 세션 소유·복구 | 단일 활성 슬롯 및 충돌 규칙 | 세션 큐·기기 종료 경계 변경. running/paused·도착·pending·완료의 프로세스 복구, 다른 세션으로 설정이 새지 않는지 검증 |
| 03 BGM·04 알람 | 기존 iOS 플레이어 수정의 소스 지문 및 재현법 | BGM/응원/lease/Swift 모두 영향. 실패·늦은 완료·인터럽트와 알람 순서, 실제 채널·플러그인을 재검증. 통화·외부 음악 체감은 D2~D6 |
| 05 DB | 스키마·이전 v1 오디오 키 상속 규칙 | 기본값+실행 설정 원자성, 트랜잭션 오류 및 되읽기, 기존 confirmed intent·잔액 보존. 실설치 업데이트는 R2 |
| 06 결과·보상 | 스티커 지급·중복 키 알고리즘 | 저장 순서와 만료 간접 영향. 양 모드 완료·재시도·복구에서 한 번만 지급. 외부 음악 중 결과는 D3 |
| 07 IAP | 구매 클라이언트·컨트롤러·구매 무결성 테스트 지문 동일. 이전 리뷰의 해당 근거 재사용 | SharedAppController·설정 화면 구독 간접 영향. 이전 실패 주입·호스트·native 대역을 다시 실행. 두 모드 실기기 진입 D7과 실제 거래 R3 |
| 08 화면 수명 | 기존 결과 lease·결과 모델 | 탐색에 pendingSettings 대기, timer 화면에서 listener/플레이어 폐기 변경. 모드 전환·Back·늦은 callback 회귀. 실제 decoder 회수는 D9/A07 |
| 09 현지화·접근성 | 번역 집합·기존 P6/P7에서 확인한 변경 없는 화면 | 양 홈·설정의 레이블/버튼·긴 번역 변경. 호스트와 Native 레이아웃 재실행. 화면 읽기·실제 폰트·iPad 분할은 D8 |
| A07 | 이전 호스트의 격리 SQLite 측정 절차·데이터 생성법 | 설정 큐·SQL 쓰기·플레이어/리스너 변경. 저장 정확성 보조 시험 재실행. 같은 기기에서 네 가지 측정 모두 필요. 이전 P8도 실제 기기 A07은 Not Tested |
| 에셋·출시 설정 | assets·asset_sources, pubspec/lock, Android 네이티브·결제 ID·서명/버전 파일은 기준선과 동일. 기존 런타임·원본 각 65개 해시 근거 재사용 | 변경된 iOS Swift 채널은 simulator에서 실행. 로컬 iOS scheme은 LaunchAction, 추가 lock은 macOS용. 실제 AAB/IPA의 서명/권한·개발 기능·크기·개인정보 로그·라이선스는 R4. [기존 에셋 검사](unification/p8_evidence/asset-source-check.json) |

| 감사 ID | 현재 검증 근거·한계 |
| --- | --- |
| CD-01·03·04·05·06·07 | 런타임 설정과 불변 시작 config, 도착 직후 취소, 시작 실패·복귀, 시계 역행, 알람 ack·오류, 주행 음소거 격리. 저장·시계·세션 큐가 바뀌어 전체 호스트와 native 프로세스 경계를 다시 확인 |
| CD-08·16 / HR-01·03 | 권한 선저장/ack 직렬화·중복 buy 방지·단일 구독과 권한 UI. 실제 스토어 복원과 화면 접근성은 D7/D8/R3 |
| CD-09·10·11·12 | 프로필 저장·목표/컬렉션 오류 보존, 새 주행의 최신 프로필, 예약 성공 뒤 recent 갱신을 기존 호스트 제품 경로에서 재확인 |
| CD-13·14·15 / HR-02 | 탐색 큐 회복과 완료 중 중복 조작, 결과 화면 오디오·방향 lease. 등록/해제에 대한 호스트 회귀와 기기 자원 회수 A07을 구분 |
| CD-02 / HR-04 | release 기본 root 전환은 별도 승인 사항. 고아 아바타 정리는 이전 감사에서 유예됐고 관련 파일 변경 없음. 종전 유예 근거를 승계하며 신규 Pass로 집계하지 않음 |

[기존 독립 감사 원문](unification/INDEPENDENT_AUDIT_VALIDATION_KO.md) · [통합 세션 회귀](../test/shared/global_session_widget_test.dart) · [계획의 게이트와 차단 기준](unification/P8_FINAL_VERIFICATION_PLAN_KO.md)

## 실행 결과 및 실패 판정

실행 명령의 전체 인자·기기·시각·종료 코드는 플랫폼별 원장에 있다. 각 원장의 `log`는 같은 디렉터리의 원본이다. [호스트 원장](p8_delta_evidence/host-commands.jsonl) · [iOS 원장](p8_delta_evidence/ios-commands.jsonl) · [Android 원장](p8_delta_evidence/android-commands.jsonl) · [HEAD 대조군 원장](p8_delta_evidence/control-commands.jsonl)

| 대상과 실행 | 판정 | 실제 관찰 |
| --- | --- | --- |
| 고정 트리 · flutter analyze, 현지화 감사, 누적 git diff --check | Pass | 종료 0, 분석 이슈 0. 125개 번들·3,855개 항목. 모드별 5언어의 진행 중 설정 안내 10개 증가 |
| 고정 트리 · 전체 flutter test 및 preview opt-in | Pass | 종료 0. 1,317 통과·0 실패·기존 bootstrap 한 건 skip. 같은 preview define의 별도 실행에서 2/2 통과. [전체 이벤트](p8_delta_evidence/host-full.jsonl) · [opt-in](p8_delta_evidence/host-opt-in.jsonl) |
| 고정 트리 · 변경 집중 회귀 7개 파일 | Pass | 전체에 포함된 세션 원자성·취소/도착·오디오/구매 등 238건 별도 실행 성공. [집중 실행](p8_delta_evidence/host-focus.jsonl) |
| P8-IAP-1, P8-AUDIO-1, A07 저장 보조 실패 주입 | Pass | 과거 probe를 격리 복제본에 복사해 총 5건 통과. 늦은 취소·오류 각각 가드 유지, 두 번째 구매 거절, native buy 1회. 활성화 false 후 resume 0회. 1천/1만 이력에서 encode 9.666/14.992ms, 전체 완료 저장 39.121/199.279ms, 재조회 행과 잔액 각각 1,001/10,001. debug 호스트 각 1회라 실제 UI 정지 여부는 미판정. [재현·계측](p8_delta_evidence/host-old-probes.log) |
| iOS·Android 실제 플랫폼 채널 | Pass | Swift 최신 ID 활성화 성공, 더 작은 ID·중복 ID·누락 ID 거절, 소유 ID에만 비활성화 성공. 실제 iOS 플러그인에서 활성화 거절 후 중지 상태, 재시도 재생·정지. Android 일반/조용한 상태 조회의 계약 확인. [추가 probe](p8_delta_evidence/channel_probe.dart.txt) · [iOS](p8_delta_evidence/ios-channel.log) · [Android](p8_delta_evidence/android-channel.log) |
| native SQLite·세션·대역 구매·복원 | Pass | iOS·Android 각각 62건, 종료 0. 두 플랫폼에서 실제 엔진·앱 프로세스 사용. 스토어 응답과 시계는 fixture. [iOS](p8_delta_evidence/ios-core.log) · [Android](p8_delta_evidence/android-core.log) |
| OS 프로세스 종료 경계 | Pass | 플랫폼별 기존 상태 5종과 새 오디오 상태 10종(양 모드 × 실행/일시정지 저장 직후·알람 시작/중지/음소거)을 시험했다. READY 후 terminate/force-stop 성공, 의도된 write 종료 79. 새 프로세스에서 동일 ID의 VERIFIED 확인. Android 기존 상태 read 1차는 ADB 로그 연결 단절로 fixture 진입 전 종료 1. 데이터를 다시 쓰지 않고 같은 ID를 재실행해 5종 검증·종료 0. [실행 ID와 매트릭스](p8_delta_evidence/verification.json) · [첫 실패](p8_delta_evidence/android-state-read.log) · [동일 데이터 재검증](p8_delta_evidence/android-state-read-retry.log) |
| Native 레이아웃·Back | Pass | iOS 기본 626건·Android 시스템 Back 포함 630건 오류 0. Android 네 상태에 시스템 키 4회. 최대 글자 iOS 3.118배(16px 기준)·Android 2.0배 각 5건 오류 0, 설정 복원. Android 기본/Back의 공통 626건은 같은 실행에서 확인했다. [iOS 매트릭스](p8_delta_evidence/ios-layout-matrix.json) · [Android 매트릭스](p8_delta_evidence/android-layout-back-detail-matrix.json) · [Back 입력](p8_delta_evidence/android-layout-back.log) |
| 실제 기기 D1~D10 및 A07 | Not Tested | 이번 실행에서 실제 기기의 음량·외부 음악·통화·접근성 및 profile 측정 증거 없음. 해당 기기/트리거별로 수동표에서 수락 |
| RC B01~B03·S01~S10·패키지 품질 | Not Tested | RC 생성 후 실제 서명 후보·공식 테스트 계정·기기에서 실행. 내부 배포·제출은 별도 승인 단계 |

**대조군 결함 · 높음 · 깨끗한 HEAD의 실기기 후보 사용 및 출시 차단.** 미커밋 수정 없이 `ed799be`만 새로 체크아웃하면 (1) 첫 pending 식별 전에 이전 거래의 취소/오류를 받았을 때 두 번째 구매 요청이 허용되어 호출이 2회가 된다(기대 1회). (2) iOS 세션 활성화 false 뒤에도 native resume이 1회 전달된다(기대 0회). 세 실패 모두 같은 과거 probe로 재현했고 종료 코드는 1이다. 양 모드가 공유하는 구매·iOS 재생 경로에 영향이 있다. 실제 과금이나 기기에서 들린 소리는 관찰하지 않았다. 원인은 HEAD에 P8 구매 식별 가드 및 활성화 거절 처리가 빠진 것이다. 실기기 설치본에 승인된 수정이 포함됐는지 트리로 대조하고, 배포 브랜치에 반영할 때 같은 실패 주입을 재실행한다. [HEAD 대조군 로그](p8_delta_evidence/head-control.log) · [검증 대상에서의 동일 시험](p8_delta_evidence/host-old-probes.log)

### 기존 테스트의 의미 보존

기준선과 대상에서 실제 testDone을 suite·이름·상태·중복 횟수로 비교했다. 1,296→1,317 성공, 기존 skip 1개 유지. 예전 이름 8개가 없어지고 새 이름 29개가 생겼다. 테스트/fixture 파일 16개 변경, 파일 삭제 0개. 단독 양 모드의 카드·다이얼로그 4개 및 통합 카드 언어 4개는 두 액션 모두 검증하는 케이스로 대체됐다. 한국어와 통합 다이얼로그 언어별 검증도 추가됐다. 공용 helper가 문구 전체 표시·화면 안 경계·실제 hitTest와 48dp를 확인하며, 닫기·확정 후 세션 상태 assertion을 소비하는 호출부도 확인했다. [이름·상태별 대조](p8_delta_evidence/test-preservation.json) · [카드 검사](../test/support/active_timer_card_checks.dart) · [다이얼로그 검사](../test/support/active_timer_dialog_checks.dart)

양 서비스의 예외를 삼키던 기존 기대는 PlatformException 전파와 resume 0회로 교체됐다. 플랫폼 모니터의 첫 ID가 상수 1이라는 기대는 양수와 인스턴스 간 단조 증가로 바뀌었고, Swift 채널에서 중복·역순 거절을 별도로 확인했다. 오디오 fake는 일반 조회와 조용한 상태 조회를 분리하고 응원 재생 상태를 설정할 수 있다. 대역의 상태만으로 실제 소유 앱이나 가청 음량을 판정할 수 없어 이 부분은 D3~D6으로 이어진다. 검토한 변경에서 안전성 assertion의 미대체 삭제나 신규 skip은 확인되지 않았다.

## 독립 리뷰와 지적별 판정

요청한 agy-code-review-loop는 저장소의 CODEX_REVIEW_LOOP.md에 정의된 단축 절차다. 첫 읽기 전용 실행은 headless 파일 읽기 권한 거절, 동일 패치 한 파일만 읽도록 허용한 재시도는 10분 제한으로 종료했다. **agy 결과는 Blocked**다. 기존 워크플로우의 별도 Codex 읽기 전용 프로세스가 같은 기준·대상 트리의 누적 diff와 관련 소스·테스트를 검토해 지적 3건을 반환했다. **대체 독립 리뷰는 완료했고 제품 승인은 보류한다.** 재현과 다음 판정은 실행 담당자가 수행했다. [agy 실행 상태](p8_delta_evidence/review-status.txt) · [독립 리뷰 원문](p8_delta_evidence/independent-codex.txt) · [검증 명령·종료 코드](p8_delta_evidence/review-commands.jsonl)

| ID·심각도 | 재현과 실제 결과 | 기대·영향·권장 수정 |
| --- | --- | --- |
| D-AUDIO-01 · 중간 · 수용 · Fail · 수락 차단 | 실제 세션·SQLite·화면을 사용해 이전 공유 오디오 명령을 보류했다. BGM ON으로 시작을 큐에 넣고 OFF가 DB에 반영된 뒤 큐를 풀었다. Daily·Meal 모두 **OFF 이후 시작 1회**, 나중에 stop되어 최종 상태는 정지였다. [재현 로그](p8_delta_evidence/review-queued-retry.log) | OFF 이후 대기 중 시작은 0회여야 한다. 콜백 결과를 무효화해도 공유 큐가 이미 받은 시작 명령은 실행한다. 양 플랫폼·모드에 공통이며 실제로 들리는 길이는 미측정. 요청 세대/현재 설정을 큐 실행 시점에도 확인하고 BGM 이외의 음원은 보존한다. [공유 큐](../lib/shared/session/active_session_coordinator.dart) · [오디오 lease](../lib/shared/session/session_audio_lease.dart) |
| D-AUDIO-02 · 중간 · 수용 · Fail · 수락 차단 | 응원 서비스의 재생 상태를 true로 두고 iOS 재활성화 응답을 보류했다. Daily는 lifecycle 전환, Meal은 새 interruption began으로 응답을 오래된 것으로 만든 후 성공 응답을 전달했다. 두 화면 모두 **재생 중 비활성화 ID [1]**을 플랫폼 모니터에 보냈다. [재현 로그](p8_delta_evidence/review-voice.log) | 기대 0회. 양 화면의 보상 조건이 응원 로딩·예약은 확인하지만 이미 재생 중인 상태를 빠뜨린다. Swift는 최신 ID가 일치하면 공유 AVAudioSession을 비활성화한다. 가청 중단 여부·길이는 기기 미측정. 보상 직전까지 독립 음원의 실제 소유 상태를 확인한다. [Daily](../lib/screens/timer_screen.dart) · [Meal](../lib/features/mealtime/screens/timer_screen.dart) · [브리지](../ios/Runner/AppDelegate.swift) |
| D-ENV-01 · 개발 환경 · 부분 수용 · Profile 시뮬레이터 Fail | 추적 파일의 **기존 로컬 미커밋** 변경이 Runner Run을 Profile로 설정했다. 대상 목록에는 시뮬레이터가 나오지만 Flutter profile simulator 빌드는 지원하지 않아 종료 1. 같은 scheme/Profile 시뮬레이터의 xcodebuild는 Flutter 모듈/헤더 탐색 실패로 종료 65. 이번 debug native 시험은 정상 실행됐다. [Flutter](p8_delta_evidence/scheme-simulator.log) · [Xcode 빌드](p8_delta_evidence/scheme-xcode-build.log) | 프로젝트에 새로 커밋된 출시 결함으로 귀속하지 않는다. Xcode 로컬 시뮬레이터 Run에는 Debug, 기기 계측에는 별도 Profile 액션을 사용한다. 소유자의 기존 scheme 변경을 그대로 두었다. |

음향 두 건은 이번 검증에서 새로 확인한 명령 순서 결함이다. 최초 유입 커밋이나 물리 출력 결과는 단정하지 않는다. 기존 테스트는 최종 정지와 유휴 시 보상 정리를 검사해도 OFF 직후의 일시적 재생 호출이나 아직 들리는 응원은 놓칠 수 있다. 격리본에서만 기존 fixture를 다른 이름으로 복사해 강한 기대값을 추가했다. 최초 통합 probe는 BGM 테스트 하네스가 대기해 중단했다. 판정에는 기존 비동기 펌프 방식으로 고친 큐 시험과 별도 응원 시험의 완료 결과(각 양 모드 2건 실패, 종료 1)를 사용했다. [복제 probe 차이](p8_delta_evidence/review-probes.diff) · [큐 재현 하네스 변경](p8_delta_evidence/review-queued-retry.diff)

재현은 대상 트리의 일회용 복제본에서 두 diff 순으로 수행한다. 각 unified diff의 `---` 원본에 해당 블록을 적용해 `+++`의 새 파일 이름으로 저장한다. 테스트는 review-commands 원장의 `queued-retry`와 `voice-isolated` 명령을 사용한다. 원래 checkout의 기존 테스트와 fixture는 수정하지 않았다.

## 최종 판정

| 결정 | 판정 | 근거와 다음 수락 조건 |
| --- | --- | --- |
| 최종 실기기 검증 진입 | **NO-GO** | P8-03 두 계약이 양 모드 자동 재현에서 Fail이다. 현 빌드는 재현·영향 측정에 사용할 수 있다. 수정 승인 후 두 경합, 기존 활성화 거절 및 영향 회귀를 통과한 후보에서 최종 실기기 수락을 시작한다. |
| P8 전체 완료 | **NO-GO** | P8-01/02/05/06/07/09의 기존 자동 분기는 Pass, P8-03은 Fail, P8-04/08의 기존 자동 분기는 Pass이나 공유 음향/수명 안전성의 종합 수락은 보류다. 데이터·보상·IAP 감사 불변성은 실행 범위에서 유지됐다. 오디오 소유권은 예외가 확인돼 독립 감사 안전성 전체를 일괄 Pass 처리할 수 없다. D1~D9·해당 조건의 D10·실제 A07은 Not Tested다. |
| CD-02 전환 및 RC 생성 진입 | **NO-GO** | 차단 결함과 RC 전 필수 미검증이 남았고 소유자의 별도 전환 승인이 필요하다. 실제 스토어·덮어 설치·release 품질 수락은 RC 이후 R1~R4로 남는다. |

최종 실기기 수락에서는 P7 완료 범위를 인정하고, 새 결함 2건과 변경된 소리 설정·인터럽트·구매 재진입·카드 접근성·A07을 확인한다. 전체 P7 조작의 일괄 반복은 필요하지 않다. 코드 변경·CD-02 전환·RC 생성·스토어 업로드·제출은 이번 작업에서 수행하지 않았다. [최종 실기기 확인표](P8_DELTA_MANUAL_CHECKLIST_KO.md) · [최종 증거 체크섬](p8_delta_evidence/SHA256SUMS)
