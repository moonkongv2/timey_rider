# Timey Rider P8 최종 검증 보고서

## 승인된 수정 후보 재검증

**P8-01~09의 RC 전 자동 검증은 Pass다. 구매·오디오 차단 결함 2건은 수정 후보에서 해소됐다. 변경 영향 실기기 수락과 A07 성능 실측이 Not Tested이므로 P8 완료, CD-02 전환 및 RC 생성 진입은 보류한다.** 이전 후보 `8449512`까지 제품 소유자가 완료한 P7 실기기 검증은 인정한다.

최초 후보 C(`e754d2a`)에서 재현된 두 결함을 수정했다. 검증 후보는 `f5a640daae16ac2d670bf3d836c250f42ab72c21`이다. 이 SHA는 제품 파일과 테스트 7개만 반영한 격리 저장소의 커밋이다. 작업 저장소에는 같은 수정이 미커밋 상태로 들어 있다. [C 대비 재현용 패치](p8_evidence/fix/result/candidate.patch)

| 항목 | 수정과 확인 결과 |
| --- | --- |
| P8-IAP-1 · P8-07/CD-08 | 현재 구매의 식별 정보가 오기 전에 같은 상품의 다른 거래가 취소·실패해도 가드를 유지한다. Play의 이전 거래 시각과 구매 시작 전에 요청한 복구 조회를 구분한다. 같은 거래의 pending·종결 순서가 바뀐 경우, 스토어 구매창에서 직접 취소한 경우, 네이티브 구매 시작 거절, 승인 실패 후 재전달을 각각 검사했다. 상품을 다시 조회해 표시 오류가 사라진 상태에서도 승인 재시도 성공 시 구매 시트가 가드 해제를 통지받는다. |
| P8-AUDIO-1 · P8-03·04 | iOS 오디오 세션 활성화가 실패하면 현재 재생 요청은 호출자에게 오류를 돌려주고 native resume 호출은 0회다. 그 사이 중지된 요청의 늦은 응답은 무시하며, 이후 활성화 성공 시 재생할 수 있다. |
| iOS 오디오 플러그인 | **Pass**. 시뮬레이터에서 세션 활성화 거절을 주입하자 플레이어가 재생 상태에 들어가지 않았다. 재시도에서 앱의 실제 네이티브 채널로 세션을 활성화한 뒤 종료음의 재생·정지 상태를 확인했다. 실기기에서 들리는 음량·통화 중 혼합은 수동 확인표에 남는다. [시험 코드](p8_evidence/fix/result/ios-audio-probe.dart.txt) · [실행 로그](p8_evidence/fix/result/ios-native-audio.log) |
| 집중 자동 회귀 | **Pass**, 구매 무결성·스토어 어댑터·타이머 오디오 3개 파일 51건. [테스트 원본](p8_evidence/fix/result/targeted.jsonl) |
| 전체 호스트·정적 검사 | **Pass**. 기본 1,296 통과·0 실패·기존 개발 bootstrap 1 skip, 별도 opt-in 2 통과. 분석 이슈 0, 현지화 125개 번들·3,845개 항목, Git diff 공백 검사 통과. [호스트 원본](p8_evidence/fix/result/host.jsonl) · [별도 실행](p8_evidence/fix/result/opt-in.jsonl) · [명령과 종료 코드](p8_evidence/fix/result/commands.jsonl) |
| Native 핵심·프로세스 복구 | **Pass**. iOS 시뮬레이터와 Android 에뮬레이터에서 SQLite·Meal·전역 세션·구매 대역 각 62건 통과. 플랫폼별로 앱을 강제 종료한 뒤 동일 실행 ID의 세션 5종을 다시 읽었다. [iOS 핵심](p8_evidence/fix/result/ios-core.jsonl) · [Android 핵심](p8_evidence/fix/result/android-core.jsonl) · [iOS 복구](p8_evidence/fix/result/ios-process-read.log) · [Android 복구](p8_evidence/fix/result/android-process-read.log) |
| Native 레이아웃·글자 크기·시스템 Back | **Pass**. 양 플랫폼 기본 레이아웃 각 626건과 OS 최대 글자 각 5건에서 오류 0건. Android 시스템 Back은 양 모드의 실행·일시정지 상태에서 총 4회 전송했고 해당 매트릭스 630건에서 오류 0건이었다. [iOS](p8_evidence/fix/result/ios-matrix-matrix.json) · [Android](p8_evidence/fix/result/android-matrix-matrix.json) · [시스템 Back](p8_evidence/fix/result/android-back-retry.log) |
| 최초 실패 주입 재실행 | **Pass**. 취소·오류 각각 가드 유지, 두 번째 구매 거절, 네이티브 구매 호출 1회. iOS 활성화 실패 후 resume 0회. 같은 실행에서 격리 호스트 SQLite 저장·재조회는 1천·1만 건에서 각각 1,001·10,001행과 동일한 보상 잔액을 확인했다. 실제 기기 A07은 Not Tested. [재현·저장 로그](p8_evidence/fix/result/original-probes.log) |
| 독립 코드 리뷰 | **Approved**. 재리뷰에서 복구 조회와 구매 시작의 순서, 이전 거래의 승인 실패, 승인 재전달 뒤 구매 시트 갱신의 지적을 반영했다. 최종 리뷰어가 C 대비 전체 수정과 마지막 수정 diff를 확인했다. [최종 리뷰 원문](p8_evidence/fix/result/independent-review.txt) |

중간 후보 `c8f35ff`·`101c26f`·`49c9e1e`·`f173fb3`의 검증 중 리뷰 지적을 반영해 후보를 갱신했다. 일부 중간 실행은 후속 수정으로 중단됐다. 이번 수락의 원본은 `fix/result` 아래의 `f5a640d` 실행이다. [1차 지적](p8_evidence/fix/review-first.txt) · [2차 지적](p8_evidence/fix/review-second.txt) · [3차 지적](p8_evidence/fix/final/independent-review.txt) · [4차 지적](p8_evidence/fix/verified/independent-review.txt)

### 현재 후보의 항목별 판정과 잔여 수락

| 항목 | RC 전 자동 검증 | 실기기·RC 수락 |
| --- | --- | --- |
| P8-01·02·05 타이머·세션·저장 | Pass | Not Tested · 실제 양 모드 주행 음소거·복원·다음 시작을 한 흐름으로 확인. 실제 덮어 설치는 RC 이후 B02 |
| P8-03·04·06 음향·종료음·보상 | Pass | Not Tested · 외부 음악·통화·잠금 복귀·무음 스위치, 결과·스티커 음향 |
| P8-07 구매 | Pass | Not Tested · 가드 변경으로 양 모드 구매 재진입 확인 필요. 실제 구매·보유권 복원·거래 종결은 RC 이후 S01~S10 |
| P8-08 탐색·표시 소유권 | Pass | Not Tested · 미디어 설정별 전환과 실제 기기 A07. 일반 release 첫 화면은 RC 이후 B01 |
| P8-09 접근성 | Pass | Not Tested · 변경 설정의 화면 읽기, iPad 분할·키보드 등 P6 미확인 분기 |
| A07 성능 | Pass · 격리 호스트 저장 정확성 보조 검사 | Not Tested · 실제 기기에서 첫 입력, 60분 프레임, 100회 전환 후 자원 회수, 1천·1만 건 저장 응답 |

**독립 감사 안전성**은 이번 자동 검증 범위에서 유지됐다. 최초 후보에서 깨졌던 CD-08 중복 구매 방지를 두 실패 주입으로 재확인했고, 권한 선저장·거래 승인 재시도를 포함한 기존 회귀도 통과했다. C와 비교해 공통 테스트 이름의 결과 변경은 0건이다. 구매 승인 재시도 테스트 1개를 이벤트 도착 순서별 2개로 확장했고 호스트 통과 수는 총 12건 늘었다. 실제 거래와 기기 음향은 제품 소유자의 수락 대상이다. [후보 지문·테스트 이름·Native 집계](p8_evidence/fix/result/result.json) · [증거 SHA-256](p8_evidence/fix/result/SHA256SUMS)

제품 소유자는 아래 확인표의 RC 전 항목과 A07을 수행하고 필수 미실행 및 차단 결함이 0건일 때 CD-02 전환·로컬 RC 검증 승인 여부를 결정한다. 실제 스토어 수락, 업데이트, 서명 패키지 품질은 RC 생성 후 단계다. 아래의 최초 후보 Fail은 결함 발견 당시의 판정이다. [현재 수동 확인표](P8_MANUAL_CHECKLIST_KO.md)

## 최초 후보 C 검증 기록

**후보 C의 P8 완료 및 CD-02 전환·RC 생성 진입은 보류한다.** 기본 호스트 회귀는 통과했다. 독립 리뷰에서 지적한 두 경로는 추가 실패 주입에서 모두 재현됐다. 미확정 거래 중 두 번째 구매 호출이 허용됐고, iOS 오디오 세션 활성화 실패 뒤에 재생 명령이 전달됐다. 이 판정으로 제품 소유자가 두 결함의 수정과 재검증을 별도 승인했다.

## 최초 후보 C의 대상과 판정 단위

- 2026-12-08~09 KST. 감사 기준 A `8f6f2db1bbcf68cfb16ea79a7ca51aa2ae7ce2b1`, 감사 수정 기준 B `2e86679a3a61a224ed13fe17b8d9a55ba095a532`, 검증 후보 C `e754d2af2479de1f6018ec3a66917ad5d2b053a2`. A→C 19커밋, B→C 18커밋. 격리된 로컬 Git 체크아웃에서 C를 실행했다. 사용자의 미커밋 iOS/macOS 설정은 검증 입력에서 제외했다.
- Flutter 3.44.1 / Dart 3.12.1, Xcode 27.2, Android SDK 36.1.0 / JDK 21.0.10. 기존 캐시로 `flutter pub get --offline` 성공. `pubspec.lock` SHA-256 `6fe0d9dc8fa8dbc573bc5229d7cc7cf55eff7a24aec3b79f5d5f0a6a0d71b33d`. Doctor의 일부 Android SDK 라이선스 미수락 경고는 이번 debug fixture 빌드를 막지 않았다.
- Pass는 해당 실행의 기대값 충족, Fail은 재현된 위반, Not Tested는 해당 환경에서 확인하지 못한 분기다. 사용자 확인으로 `8449512`까지 완료한 P7 기능은 인정한다. 아래 판정은 후보 C에 대한 것이며, RC 전용 분기는 미승인 상태다. [기준 계획](P8_FINAL_VERIFICATION_PLAN_KO.md) · [실기기 확인표](P8_MANUAL_CHECKLIST_KO.md)
- 실행 담당은 P8 검증 에이전트다. 명령 기록의 시각은 UTC이며, native 테스트 원본에는 Flutter JSON 이벤트와 Xcode·Gradle 출력이 섞여 있다. 마지막으로 남은 iOS 시뮬레이터 앱의 파일별 해시와 Android 뒤로가기 시험용 debug APK의 해시를 기록했다. 앞선 시험이 덮어쓴 중간 바이너리는 SHA·명령·기기 로그로 추적한다. [후보와 입력 지문](p8_evidence/candidate.json) · [시험 바이너리 지문](p8_evidence/fixture-binaries.json) · [증거 파일 SHA-256 목록](p8_evidence/manifest.json)

## 실행 결과

| 검증 | 판정 | 증거와 범위 |
| --- | --- | --- |
| 정적 분석·현지화·Git | Pass | 분석 이슈 0, 125개 번들·3,845개 항목, 깨끗한 체크아웃과 A→C 제품/테스트 diff 공백 검사 종료 0. [analyze](p8_evidence/analyze.log) · [현지화](p8_evidence/localization.log) · [명령·종료 코드](p8_evidence/commands.jsonl) |
| 전체 호스트·opt-in | Pass | 실제 testDone 기준 **1,284 통과 / 0 실패 / 1 skip**, done.success=true. 개발 bootstrap만 skip이며 preview define 별도 실행 **2 통과**. [전체 JSON](p8_evidence/host.jsonl) · [opt-in JSON](p8_evidence/opt-in.jsonl) |
| SQLite·Meal·전역 세션·구매 대역 native | Pass | iOS 18.6 시뮬레이터 2+17+22+21=62건. Android 임시 AVD의 최초 실행은 41건 후 기기가 사라져 구매 fixture 로딩에 실패했다. 같은 SHA와 기기 구성에서 구매 fixture만 21건 통과했다. 양쪽 실제 SQLite 엔진·앱 프로세스, 테스트 구매 대역. [iOS](p8_evidence/ios-core.jsonl) · [Android 최초](p8_evidence/android-core.jsonl) · [Android 재실행](p8_evidence/android-core-purchase-retry.jsonl) |
| 시뮬레이터·에뮬레이터의 프로세스 경계 | Pass | 양 플랫폼에서 각기 새 run ID로 준비 마커 확인 → iOS terminate/Android force-stop → 동일 DB read 검증 마커와 성공 종료. 의도한 write 중단과 read 완료를 구분했다. 5개 fixture는 running Daily, paused Meal, Daily 선택 대기, confirmed Meal, committed Daily다. [iOS read](p8_evidence/ios-process-read.log) · [Android read](p8_evidence/android-process-read.log) |
| OS 최대 글자 | Pass | iOS Dynamic Type 최대(16px 기준 3.118배), Android 2.0배. 플랫폼별 selector·양 홈·양 타이머 5건, 오류 0. 기기 설정 복원. [iOS](p8_evidence/ios-os-max-matrix.json) · [Android](p8_evidence/android-os-max-matrix.json) |
| 전체 native 레이아웃 | Pass | iOS·Android 각각 626건, 오류 0. 논리 viewport와 기기 OS 설정 시험을 구분했다. [iOS](p8_evidence/ios-matrix-matrix.json) · [Android](p8_evidence/android-matrix-matrix.json) |
| Android 시스템 Back | Pass | 최초 시도는 시험 앱 설치 공간 부족으로 입력 0회. 같은 SHA를 새 Android API 35 전용 AVD에서 실행해 Daily·Meal 각각 실행 중·일시정지 상태에서 OS 뒤로가기 키를 1회씩 전송했다. **4/4회**, 전체 630건·오류 0, 종료 코드 0. [최초 실행](p8_evidence/android-back-detail.log) · [재실행과 입력 수](p8_evidence/android-back-retry.log) · [상태별 결과](p8_evidence/android-back-retry-matrix.json) |
| 실제 기기 A07 | Not Tested | 실제 전용 폰/태블릿에서 profile 설치·조작을 승인받은 실행 기록이 없다. 60분 frame p95·최댓값, cold S0 첫 입력, 100회 전환 후 회수·구독 수, 저장 중 실제 UI 응답은 미판정이다. 100회 전환 호스트 회귀는 논리 수명만 검사한다. |
| A07 저장 보조 계측 | Pass (호스트만) | C의 실제 Daily 완료 저장 경로, 격리 SQLite FFI, 합성 이력. 1천 건 encode 3.984ms·완료 23.853ms, 1만 건 11.253ms·148.952ms. 재개방 후 각각 1,001/10,001행, 보상 잔액 동일. 각 1회·debug 호스트 값이다. coordinator의 일반 tick은 메모리 갱신, 도착 전이에서만 쓰기를 예약한다. [측정 로그](p8_evidence/storage-probe.log) · [전이 코드](../../lib/shared/session/active_session_coordinator.dart) |
| iOS 혼합 오디오 활성화 실패 주입 | Fail | 활성화 false 뒤에도 native resume 호출 1회. 아래 P8-AUDIO-1 참조. [재현 로그](p8_evidence/ios-activation-probe.log) |
| 구매 미확정 상태의 늦은 거래 이벤트 | Fail | 이전 거래의 취소·오류를 각각 주입하자 새 구매의 가드가 풀리고 가짜 스토어 구매 호출이 2회가 됐다. [재현 로그](p8_evidence/purchase-guard-probe.log) |
| 외부 모델 독립 코드 리뷰 | Fail (수정 요청) | 읽기 전용 Codex로 A→C 및 B→C diff 검토 완료. 최초 Codex 시도는 사용량 한도, 대체 Antigravity 시도는 시간 초과로 결론이 없었다. 완료된 Codex 리뷰의 지적 2건을 소스와 재현 결과로 각각 수용했다. [리뷰 원문](p8_evidence/independent-review.txt) |
| 실제 스토어·release·업로드 | Not Tested | CD-02 변경, 서명 RC 생성, 스토어 거래·업로드·제출은 이번 실행 범위에 들어오지 않았다. B01~03·S01~10은 승인된 실제 후보에서 수행한다. |

## 결함 및 독립 리뷰 판정

**P8-AUDIO-1 · 높음 · 오디오 수락 차단.** iOS 혼합 오디오 플레이어가 활성화된 세션을 요구하는 재생 경로에서 네이티브 호출이 false를 반환하도록 설정하고 종료음 재생을 시작한다. 기대값은 실패를 상위 재시도 경로에 전달하고 native resume 호출 0회다. 실제 호출은 1회였다. Swift 브리지는 mixing 설정 또는 활성화 예외에 false를 반환한다. Dart의 `_resumeIfCurrent`는 그 불리언을 소비하지 않고 요청 번호만 검사한다. 기본 테스트는 성공·stale stop을 확인하지만 활성화 false를 시험하지 않는다. iOS 공용 플레이어를 쓰는 BGM·종료음·효과음에 영향이 있다. 이 재현으로 확인한 범위는 명령 전송까지이며, 실제 통화 중 소리나 외부 볼륨 변화는 확인하지 않았다. [플레이어](../../lib/shared/audio/mixing_audio_player.dart) · [iOS 브리지](../../ios/Runner/AppDelegate.swift) · [기존 테스트](../../test/timer_end_alarm_service_test.dart)

수정안은 최신 요청 여부를 다시 확인한 뒤 활성화 실패 시 재생 명령을 건너뛰고 호출자에 실패를 전달하는 것이다. 단순 정상 반환은 종료음 서비스가 재생 중으로 표시할 수 있다. 수정 승인 후 false/성공/지연 후 stop과 후속 재시도, iPhone 실제 인터럽트 복귀로 확인한다.

**P8-IAP-1 · 높음 · 출시 차단(CD-08/HR-03).** 미보유 상태에서 차량팩 구매가 시작되고 현재 주문에 대한 첫 거래 식별 이벤트가 오기 전에 같은 상품의 다른 거래에서 늦은 취소 또는 오류가 도착하는 순서를 재현했다. 두 분기 모두 `hasUnresolvedPurchase=false`, 두 번째 구매 시작 성공, 테스트 클라이언트 구매 호출 2회였다. 계획의 기대값은 가드 유지와 구매 호출 1회다. 재현 범위는 앱이 두 번째 구매 요청을 내보내는 동작이다. 실제 청구 여부는 공식 스토어 수락 항목이다. [재현 코드](p8_evidence/purchase-guard-probe.dart.txt) · [실행 로그](p8_evidence/purchase-guard-probe.log)

`_resolveTransaction`은 아직 pending 키가 없을 때 수신 거래가 현재 구매의 것인지 확인하기 전에 미확정 플래그를 해제한다. 기존 CD-08 시험은 식별된 pending 뒤 다른 거래 취소가 오는 순서만 보호했다. 해당 컨트롤러는 B→C에서 바뀌지 않았고 감사 수정 이후에도 이 분기가 남았다. 두 모드가 같은 상품·컨트롤러를 사용한다. 수정안은 현재 구매 시도와 무관한 종결 이벤트를 개별 거래로 처리하고, 현재 시도의 종결을 식별할 수 없으면 미확인 상태와 복구 경로를 유지하는 것이다. 정상 취소 후 재구매·늦은 성공·명시적 복원까지 함께 검증해 영구 잠금도 방지한다. [구매 컨트롤러](../../lib/services/vehicle_pack_purchase_controller.dart) · [기존 구매 무결성 테스트](../../test/shared/purchase_integrity_test.dart)

## 회귀 시나리오별 판정

| ID | 후보 C에서 확인한 범위 | 추가 수락 |
| --- | --- | --- |
| P8-01 | Pass · 양 타이머, 완료·복원·recent·기본 설정과 주행 음소거 분리 호스트 테스트 | Not Tested · 양 모드 실제 음소거 복원·다음 시작 |
| P8-02 | Pass · 슬롯·소유권·충돌·pending, 양 플랫폼 프로세스 중단 복구 | Not Tested · 변경 음향 설정을 포함한 실제 복원, RC B02 |
| P8-03 | Fail · 통상 수명주기 테스트 통과, 활성화 실패 주입은 P8-AUDIO-1 | Not Tested · 실제 외부 음악·통화·경로 전환 및 OS별 중도 감지 |
| P8-04 | Fail · 알람·ack·오류 재시도 기본 회귀 통과, iOS 종료음 활성화 실패 분기 재현 | Not Tested · 실제 잠금/복귀·혼합 볼륨·무음 스위치 |
| P8-05 | Pass · v1 오디오 키 상속·복원·재저장, 원자적 완료·rollback·재개방 | Not Tested · 이전 통합 바이너리에서 RC로 덮어 설치 |
| P8-06 | Pass · 모드별 이력·스티커·약속, 중복 지급 방지 | Not Tested · 외부 음악 중 스티커·결과 음향 |
| P8-07 | Fail · 권한 선저장·ack·식별된 pending 테스트는 통과. 첫 거래 식별 전 다른 주문의 취소/오류에서 중복 구매 가드 위반 | Not Tested · 실제 sandbox/Play 보유·복원·ack |
| P8-08 | Pass · 모드 전환 프레임·세션 유지·lease와 결과 화면 수명 호스트 회귀 | Not Tested · 실제 decoder·소유권 A07, 일반 release 기본 root |
| P8-09 | Pass · 5언어 소스·호스트 위젯, 양 OS 최대 글자 fixture. 전체 native 판정은 위 표 참조 | Not Tested · 변경 설정의 실제 VoiceOver/TalkBack·키보드·분할 화면 |

### P7 결과를 재사용한 범위

아래 ID는 P7의 조작을 위 P8 결과와 연결한다. 기존 기기별 실행값은 사용자 확인 범위로 인정했고, 후보 C에서 새로 관찰한 값은 실행 결과 표에 기록했다. [P7 분기와 기대값](P7_MANUAL_CHECKLIST_KO.md) · [P7 자동화 기준](P7A_PREPARATION_REPORT_KO.md)

| 기존 분기 | 대응하는 P8 검증 |
| --- | --- |
| U01~05 | 온보딩·공유 프로필 U01~03은 01·05, 모드 전환 U04는 08, 보호자 확인 U05는 07·09. 일반 release 첫 화면은 B01에 남는다. |
| T01~10 | 시작·완료·설정·최근 활동 T01~08은 01·05·06, 충돌·취소 T09~10은 02. T06·07의 새 주행 음소거 계약은 양 모드 실기기에서 확인한다. |
| R01~04 | 미선택 복원 R01은 02·06, 결과→홈 R02는 01·08·09, 목표·보상 격리 R03~04는 06. |
| L01~11 | 세션 상태·재진입 L01~05는 01·02·04, 덮어 설치 L06은 05/B02, 저장 직후 종료 L07은 02·05·06. 영상·기기 수명 L08~09는 03·08·09, 오디오 경로와 미디어 OFF/ON L10~11은 03·04·08. |
| A01~07 / M01~05 | 화면 읽기·키보드·최대 글자·언어 A01~04(M01~04)와 동작 감소 A06은 09, 상태별 복귀 A05(M05)는 02·04·08. A07은 실제 기기 성능 행에서 별도로 판정한다. |
| F01~06 | 전체 호스트 실행에 오류 UI·탐색(F01), DB·세션(F02~03), 구매 대역(F04), 프로필·표시 소유권(F05), 알람 실패 재시도(F06)가 포함됐다. F04·F06의 기존 성공과 새 실패 주입의 차이는 결함 단락에 기록했다. |

## 감사 불변성과 테스트 보존

- **세션·데이터** — CD-01/03~07/11~14의 실패 주입과 재시도, 불변 시작 설정·런타임 overlay, 잘못된 키 방어, 완료 intent와 회계 일관성은 기존 호스트·native fixture에서 통과했다. CD-07은 현재 주행 mute를 저장하고 모드 기본값을 보존하는 새 계약이다. CD-06 알람 ack·DB 오류 보존과 P8-AUDIO-1의 재생 실패 처리는 서로 다른 경계다. 세션·DB 자동 회귀 통과와 오디오 실패 분기를 별도로 판정했다.
- **구매·화면 수명** — **CD-08의 중복 구매 방지 불변성은 일부 위반됐다(P8-IAP-1).** 권한 선저장·ack 직렬화, 지연 복원·권한 UI(CD-16·HR-01/03), CD-09/10 오류 UI와 CD-13/15·HR-02 탐색·결과 수명의 기존 자동화는 통과했다. 실제 거래와 기기 음향은 별도 수락 대상이다. CD-02는 의도된 release 가드로 보류, HR-04의 고아 아바타 정리는 기존 유예다. [원본 독립 재검증](INDEPENDENT_AUDIT_VALIDATION_KO.md)
- A→C 테스트/fixture 신규 6·수정 37, B→C 신규 5·수정 27, 삭제·이름 변경 파일 0. B 원본 1,164 통과·1 skip과 C 원본을 suite/테스트명 단위로 비교했다. 같은 suite 안의 중복 이름을 병합하면 B 1,163·C 1,283개 성공 이름이다. 기존 이름 12개가 사라지고 132개가 추가됐으며 공통 이름의 성공/skip 상태 변경은 0이다. [Git 대조 A](p8_evidence/changes-A.log) · [Git 대조 B](p8_evidence/changes-B.log) · [이름별 대조](p8_evidence/test-preservation.json)
- 제거된 이름 12개는 양 모드 알람 2, CD-07 소리 2, CD-11 재출발 2, 구 배너 복원 1, 5언어 구 배너 접근성 5다. 각각 종료음과 주행 음소거 분리, 현재 세션 mute 저장, Home→최신 프로필 시작, 소유 모드 카드와 히스토리, 카드/알람으로 대체됐다. 모든 구 assertion과 신 assertion이 등가라는 뜻은 아니다. 새 카드·복구 안내의 실제 초점/대비·터치, Meal 소유 태블릿 분기는 수동 수락에도 연결한다. IAP의 예전 침묵→미보유 기대는 미확인/늦은 거래 보호를 확인하는 테스트로 교체됐다.
- 기본 native 매트릭스에서 플랫폼마다 이어가기 89건, 화면 밖 음소거 45건, 스티커 선택 28건, 타이머 홈 80건의 기록된 버튼 경계를 확인했다. 모두 가로·세로 48 논리 픽셀 이상이었다. 5언어 좁은 화면의 음소거 버튼은 호스트 테스트에서도 대비 4.5:1·초점·Enter 조작을 확인했다. 실제 기기의 읽기 순서와 Meal 소유 태블릿에서의 저장 재시도는 수동 확인표에 남긴다. [기본 Android 매트릭스](p8_evidence/android-matrix-matrix.json) · [기본 iOS 매트릭스](p8_evidence/ios-matrix-matrix.json) · [접근성 테스트](../../test/shared/p6d_accessibility_test.dart)

## 출시 품질과 결정

번들 테스트가 최적화 런타임 파일 로딩과 보관 원본 제외를 확인했다. 최적화 목록 65개의 런타임 파일과 원본 각각 65개의 SHA-256도 일치했다. [해시 대조](p8_evidence/asset-source-check.json)

타이머 BGM에는 배포 근거로 연결된 라이선스 PDF와 인증서가 있다. 마커음은 기존 결정에 따라 `license-cleared-resource`로 기록돼 있고 제작자·원본명은 미기입이다. 소유자는 RC에 실제 포함된 파일별로 기존 배포 근거·필요 고지를 연결하고 근거가 확인되지 않은 파일의 수락을 보류한다. [BGM 메타데이터](../../assets/audio/timer_bgm/_licenses/timer_bgm_01/metadata.yaml) · [마커음 메타데이터](../../assets/audio/marker/_licenses/marker_01/metadata.yaml) · [기존 에셋 결정](../TIMER_AUDIO_IMPLEMENTATION_PLAN.md)

정적 기준은 Android 결제 권한, iOS 사진 선택 설명, 개발 전용 preview 및 Daily S1 가드다. 구매 복원 예외와 오디오 초기화는 오류 문자열을 로그에 쓰므로 실제 release smoke에서 이름·사진 경로·거래 정보 출력을 점검한다. 최종 manifest/entitlements, 로그, 크기, 에셋 포함 목록과 서명·식별자는 **Not Tested**다. release 크기 기준값은 실제 AAB/IPA에서 기록한다.

**최초 후보 C의 P8 완료 조건 미충족.** 당시 차단 사유는 두 결함과 변경 영향 실기기·A07 실측의 증거 부족이었다. 이후 제품 소유자가 잔여 위험과 P8 증거를 검토해야 CD-02 전환·로컬 RC 생성 승인 단계에 진입할 수 있다. 내부 업로드 및 최종 제출은 별도 승인이다.
