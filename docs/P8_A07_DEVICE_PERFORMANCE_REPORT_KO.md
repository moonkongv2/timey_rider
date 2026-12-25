# P8 A07 실기기 성능 및 리소스 검증

## 2026-12-17 출시 수락 재검토

**기존 A07 측정 Fail 유지 · 변경 기준의 A07 최종 수락 보류 · P8 전체 및 RC 진입 NO-GO.** 저장 지연 자체는 출시 차단에서 해제한다. 남은 A07 수락 쟁점은 화면 밖 재생 여부와 native decoder 직접 계측 한계다. D1~D9와 해당 D10은 별도로 수락해야 한다.

| 항목 | 기존 측정 | 12월 18일 제출을 위한 판단 |
|---|---|---|
| A07-1 | Pass | 유지. 첫 입력 5/5 성공 |
| A07-2 | Pass | 주행·자연 만료 Pass 유지. 실제 알람 청취는 D2·D6에서 확인 |
| A07-3 | Not Tested | 100회 전환·GC 비교 Pass 유지. 디코더 직접 확인은 검증 수단의 한계로 남는다. 제품 결함 증거는 없으나 D9와 대체 근거 수락 전까지 보류 |
| A07-4 · 1,000건 | 저장 정확성 Pass, 짧은 갱신 지연 관측 | **실사용 성능 기준 Pass**. 실제 완료 화면에서 한 번의 선택으로 저장·결과·홈 복귀 성공. 아래 지연 수치는 유지 |
| A07-4 · 10,000건 | 반복 정지 Fail, 저장 정확성 Pass | **장기 스트레스 Fail 유지 · A07-STORAGE-01 Non-blocking**. 측정한 완료 경로에서 필수 조작 실패나 재입력은 없었다 |

### 변경 사유와 필수 기준

기존 기준은 두 데이터 규모에 같은 정지 기준을 적용했다. 이번 출시 판단은 제품 소유자가 지정한 1천 건을 실사용 수락점으로 삼고, 1만 건은 장기 사용 위험을 드러내는 스트레스 조건으로 유지한다. 실제 이용자의 이력 분포는 미확인이다. 저장 함수 단독 시험에서 관찰한 지연이 실제 화면에서 필수 동작을 막는지 추가로 확인했다. 새 지연 허용 한도나 전체 데이터 건수 상한은 설정하지 않았다.

**모든 이력 규모에서 데이터 정합성 위반, 중복 지급, 데이터 유실, Crash, ANR은 출시 차단**이다. 실제 사용 중 완료 불가·입력 유실·재탭 필요·복구 불가가 확인되면 성능 항목도 다시 차단한다. 이번 iOS 표본에서는 해당 중단이나 행·보상 불일치가 없었다. Android ANR은 이번 추가 시험에서 Not Tested다. 기존 자동 검증과 다른 기기 필수 검증 범위는 유지한다.

### 실제 Daily 완료 화면 추가 확인

12월 17일 06:47~06:48 KST, 동일 HEAD·iPhone 11 Pro·iOS 27.0.1·Profile에서 실제 화면을 사용했다. 임시 진입점에서 전용 SQLite 파일을 주입하고 기존 시작 함수로 주행을 열었다. 완료 → 확인 → 스티커 받기 또는 건너뛰기 → 결과 → 홈을 Flutter 포인터로 조작했다. 각 규모에서 받기 후 건너뛰기를 순서대로 한 번씩 실행했다. 따라서 건너뛰기 직전 이력은 각각 1,001건과 10,001건이다.

| 시작 이력과 선택 | 로딩 첫 raster ms | 저장 중 최장 갱신 간격 ms | 다음 화면 요소 생성 ms | 홈 복귀 후 이력 / 보상 |
|---|---:|---:|---:|---:|
| 1,000 · 받기 | 6.4 | 47.3 | 영상 위젯 120.8 | 1,001 / 1,001 |
| 1,001 · 건너뛰기 | 11.5 | 39.3 | 홈 아이콘 94.1 | 1,002 / 1,001 |
| 10,000 · 받기 | 29.6 | 219.5 | 영상 위젯 310.6 | 10,001 / 10,001 |
| 10,001 · 건너뛰기 | 32.4 | 215.8 | 홈 아이콘 281.0 | 10,002 / 10,001 |

스티커 선택 포인터 up 처리 직후를 기준으로 로딩 위젯이 처음 관찰된 프레임 이후 첫 raster 완료와 다음 위젯의 post-frame 시각을 기록했다. 받기 경로의 영상 위젯 생성은 영상 재생 완료 시각과 다르다. 네 건 모두 실제 홈 버튼을 한 번 눌러 돌아왔고 활성 세션은 남지 않았다. 저장 중에는 진행 표시기가 선택 버튼을 대체하며 다음 필수 입력은 저장 이후에 나타난다. 1만 건에서도 대기 표시가 먼저 그려졌고 처리 후 정상 진행했다. 이 근거로 **완료 흐름을 막지 않는 성능 개선 과제**로 분류한다.

잔여 위험은 로딩 애니메이션이 잠시 멈춰 보이는 현상과 느린 기기·더 큰 이력에서 지연이 길어질 가능성이다. 기존 +50ms 합성 입력의 184~188ms 지연도 유효하다. 위젯 탐색·프레임 기록 비용이 포함되며 사람의 체감, 다른 기기, 모든 입력 경로를 수락한 것은 아니다. 이 추가 시험은 기존 각 5회 측정의 보완 자료다.

[추가 UX 증거](p8_a07_evidence/daily-ux.zip) · `/Users/moonkong/dev/timey_rider/docs/p8_a07_evidence/daily-ux.zip`. 격리본의 실행 명령은 `flutter build ios --profile --no-pub -t lib/ux.dart --dart-define=ENABLE_UNIFICATION_PREVIEW=true`와 아래 devicectl 설치·실행·회수 절차다. 압축 해제 후 `python3 ux_metrics.py`로 재집계할 수 있다. 종료 후 기존 clean.sha와 동일한 계측 없는 Profile preview를 재설치했다.

### 12월 18일 심사 제출을 위한 필수 작업

[Delta 수동표](P8_DELTA_MANUAL_CHECKLIST_KO.md)의 대상과 합격 조건은 유지한다. 동일 기기·빌드의 공통 동작은 한 번만 수행해 여러 행에 증거를 연결한다. A07 측정으로 D항목 전체를 수락하지 않는다.

| RC 전 | 필요한 확인 |
|---|---|
| D1·D2 · 양 OS·양 모드 | 실행·일시정지 중 음향 설정과 빠른 OFF/ON/OFF, 음소거·프로세스 복원·모드 격리. 만료 전후·잠금 복귀에서 종료음 1회 실제 청취와 확인 즉시 정지, 기록·스티커 중복 없음 |
| D3·D4 · 양 OS·양 모드 | 외부 음악과 마커·응원·BGM 양보, 통화·거절·잠금·빠른 화면 전환. 복귀 허용 조건과 이전 화면의 늦은 응답이 새 음향·알람에 미치는 영향 확인 |
| D5 Android · D6 iOS | Android 알림창·빠른 설정과 실제 백그라운드 구분. iOS 제어센터·앱 전환·통화 복귀·무음 스위치 양쪽에서 알람과 재개 확인 |
| D7 · 양 OS·양 모드 | 테스트 구매창 취소·재진입, 가능한 pending 중 재구매 억제, 양 모드 권한 일치 |
| D8 · iPhone·Android·iPad | 남은 P6 접근성 포함. 5언어·좁은 화면·최대 글자·동작 감소, 스크린리더·키보드·회전·Split View로 이어가기·취소·음향·알람·저장 재시도·결과 확인 |
| D9 · 양 OS·양 모드 | 아래 미디어 수명 확인을 D3·D4와 묶어 기록 |
| D10 · 조건부 | 해당 기기의 Siri·VoIP·유선·Bluetooth·멀티윈도우·OEM 차이 또는 D1~D9 실패 경로만 재현. 해당 여부와 미확인 범위 기록 |

**D9 수동 확인**. 기본 미디어 OFF와 별도 ON preview에서 양 모드 타이머 → 설정 → 복귀 → 홈 → 모드 전환 → 재진입 → 취소 또는 완료 → 결과 영상 → 홈을 확인한다. 영상 중 홈·잠금·복귀와 외부 음악을 겹쳐 이전 영상·소리가 화면 밖에서 지속되거나 뒤늦게 재개되지 않는지, 새 화면에서 중복 재생·검은 화면·조작 불능이 없는지 기록한다. 실제 잔류 재생이나 반복 누적이 재현되면 차단한다. 수동 정상 동작만으로 native decoder 수를 확정하지 않는다.

**진행 순서**

1. D1~D9와 해당 D10 증거를 확정한다. decoder 직접 계측 근거를 확보하거나 제품 소유자가 D9 및 기존 GC·채널 기록을 대체 수락 근거로 인정하는 결정을 남긴다. 미해결 차단 결함과 필수 미검증이 없고 잔여 위험을 수락한 뒤 CD-02 전환·로컬 RC 승인을 받는다.
2. 승인 후에만 CD-02 반영·독립 검토, 후보 SHA 고정, 전체 자동화와 영향받는 실기기 분기 재검증을 진행한다. 현 preview로 통합 RC를 만들 수 없다. 업로드 이력과 버전·서명·ID를 확인하고 승인 범위의 일반 release 후보와 해시를 확보한다.
3. RC에서 R1 일반 진입·기능·시간 경계, R2 덮어 설치·권한·세션 복구, R3 공식 테스트 거래·복원, R4 바이너리·개인정보·배포 자료를 확인한다. 내부 업로드와 최종 제출은 별도 승인 대상이다. 제출 목표일은 미검증 면제 사유가 아니다.

## 최초 검증 기록 · 변경 전 판정 보존

아래 Fail과 출시 차단 표기는 최초 기준의 이력이다. 현재 출시 영향은 위 재검토 표를 적용한다.

2026-12-16~17 KST · 변경 전 기준 · **A07 Fail · P8 전체 완료 NO-GO**

Daily 이력 1만 건에서 완료 저장 중 애니메이션이 반복해서 끊겼다. SQL 계측과 VM 연결을 제거한 재시험에서도 5회 모두 입력 처리가 184~188ms 지연됐다. 당시 P8의 반복 UI 정지 금지 기준에 따라 **A07-4가 출시 차단 사유**다. 저장값 오류나 중복 지급은 관찰되지 않았다. 60분 일반 주행과 대량 저장은 서로 다른 부하 조건이다.

| 항목 | 판정 | 수락 근거 |
|---|---|---|
| A07-1 | Pass | 새 프로세스 5개 모두 S0 첫 입력으로 식사 홈 도달 |
| A07-2 | Pass | 60분 자연 만료, 전경 갱신 간격 최대 30.891ms, 알람 호출 및 결과 진입 확인. 실제 청취는 별도 Not Tested |
| A07-3 | Not Tested | 100회 전환·GC 비교 Pass. iOS 내부 재생 decoder 0개 직접 확인은 미완료 |
| A07-4 | Fail | 저장 정확성 Pass. 1만 건에서 반복적인 화면 갱신 및 입력 정지 재현 |

## 대상과 환경

- Delta Fix 후보 `be33f5395cb4119d2d1803fc7feffc85d609db22`와 실행 기준 HEAD `7559ddc6f330622553b5c2325f86dd5ef73fc536` 사이에 추가된 파일은 [Delta Fix 보고서](P8_DELTA_FIX_REPORT_KO.md) 하나다. 제품·테스트·의존성·기기 프로젝트 차이 0. [Delta 보고서](P8_DELTA_VERIFICATION_REPORT_KO.md)의 이전 차단 결함 판정은 후속 Fix 자동 검증 결과로 갱신했다. [원 계획](unification/P8_FINAL_VERIFICATION_PLAN_KO.md)과 [수동표](P8_DELTA_MANUAL_CHECKLIST_KO.md)의 A07 기준을 적용했다.
- 사용자 지정 iPhone 11 Pro (iPhone12,3), iOS 27.0.1 (24A446), USB, 세로, Flutter 보고 60Hz, 글자 배율 1.0, en_KR. Flutter 3.44.1 (924134a44c), Dart 3.12.1, Xcode 27.2 (27B52), **실기기 Profile**. 통합 preview ON, motivation media 기본 OFF. 짧은 시간 플래그·가속·가짜 시계 없음. 시뮬레이터 및 다른 실기기는 제외.
- 기존 1.0.0(2) 설치 이력과 보존 데이터 없음 확인 후 동일 ID에 개발용 계측본 설치. 원본 DB를 열지 않도록 임시 복제본에서 별도 파일명 사용. 합성 이름 Test, 온보딩 완료, Meal 60분·화면 유지 ON·재료 OFF. 기기 앱 삭제나 원본 DB 초기화 없음. 빌드마다 관측 코드가 달라 실행 파일 지문을 분리했다. 원 작업 트리의 Runner.xcscheme 및 macos/Podfile.lock은 제외했다.
- 증거 폴더 [p8_a07_evidence](p8_a07_evidence/) · `/Users/moonkong/dev/timey_rider/docs/p8_a07_evidence`. [원본 묶음](p8_a07_evidence/raw.zip) 안의 이름을 아래에 표기했다. 원본 기기 ID와 서명 정보는 배포 증거에서 제외했다. 계측용 소스와 빌드는 임시 경로 `/private/tmp/timey-a07.51udqE`에만 있다.

### 실행 명령과 수집

아래는 실제 사용한 명령의 주요 인수다. DEVICE는 지정 기기의 UDID, WORK는 위 임시 경로다. 동일 명령만으로 별도 하네스가 생성되지는 않는다.

```sh
git diff --name-status be33f53 HEAD
git archive HEAD lib assets android ios test integration_test pubspec.lock pubspec.yaml analysis_options.yaml .metadata | tar -xf - -C "$WORK"
flutter devices
flutter --version
xcrun devicectl list devices
xcrun devicectl device info apps --device "$DEVICE" --bundle-id com.timeyrider.app
cd "$WORK"
flutter pub get --offline --enforce-lockfile
flutter build ios --profile --no-pub --no-codesign --dart-define=ENABLE_UNIFICATION_PREVIEW=true
flutter build ios --profile --no-pub -t lib/probe.dart --dart-define=ENABLE_UNIFICATION_PREVIEW=true
xcrun devicectl device install app --device "$DEVICE" build/ios/iphoneos/Runner.app --timeout 80
caffeinate -i python3 cold.py "$DEVICE"
xcrun devicectl device process launch --device "$DEVICE" --terminate-existing com.timeyrider.app
xcrun devicectl device copy from --device "$DEVICE" --domain-type appDataContainer --domain-identifier com.timeyrider.app --source "Documents/$FILE" --destination "$DEST"
python3 cold_analysis.py
python3 analysis.py
python3 store_analysis.py suite5.log part3.csv store.csv
python3 store_analysis.py verify-final.log verify-frames.csv verify.csv
python3 memory.py
```

## A07-1 · 프로세스 종료 후 첫 탭

프로세스 시작은 iOS sysctl의 시작 시각이다. S0 활성 카드와 홈 시작 버튼이 생성된 post-frame 직후 첫 raster 완료를 표시 시점으로 사용했다. 실제 패널 점등과 손가락 지연은 측정하지 않았다. S0 준비 약 150ms 후 카드 중앙에 Flutter 포인터를 주입했다. down부터 선택 콜백까지는 약 55ms 누름을 포함한다. 마지막 열에는 의도한 탭 대기도 포함된다. OS 캐시는 비우지 않았다.

| PID | S0 표시 ms | 첫 입력→선택 ms | 입력→홈 ms | 시작→홈 ms |
|---|---:|---:|---:|---:|
| 1367 | 3194.891 | 58.397 | 77.298 | 3401.290 |
| 1368 | 3181.519 | 58.408 | 76.917 | 3389.082 |
| 1369 | 3177.227 | 58.221 | 94.978 | 3402.484 |
| 1370 | 3179.679 | 58.217 | 78.417 | 3387.465 |
| 1371 | 3177.336 | 58.339 | 76.406 | 3382.510 |
| 중앙값 | 3179.679 | 58.339 | 77.298 | 3389.082 |
| 최대 | 3194.891 | 58.408 | 94.978 | 3402.484 |

공유 루트 초기화는 각 1회. 재탭·무응답·초기화 재시도 없음. 별도 사전 실행에서 계측용 seed 타입 오류가 발생해 하네스에서 수정하고 최초 DB 생성 실행까지 제외했다. 증거는 [cold.csv](p8_a07_evidence/cold.csv), first-final.log, a07-1367.csv~a07-1371.csv, long.sha다.

## A07-2 · Mealtime 60분

첫 주행은 12월 16일 23:20:56 시작 후 23:25:04에 paused, 다음날 04:09:18에 복귀하면서 도착했다. 연결 중단과 백그라운드 구간이 있어 제외했다. 앱 정지로 집계하지 않았다. 새 격리 DB에서 시작 버튼을 자동으로 눌러 정상 출발 연출 후 **04:11:13.000651~05:11:13.002436**, 경과 3600.001785초, 기기 벽시계 기준 +1.785ms였다. 외부 표준시와의 오차는 검증하지 않았다.

| 216,944프레임 · ms | p50 | p95 | p99 | 최대 | 16.667ms 초과 |
|---|---:|---:|---:|---:|---:|
| UI build | 3.364 | 4.208 | 4.342 | 15.107 | 0 (0%) |
| raster | 1.121 | 1.546 | 1.682 | 9.639 | 0 (0%) |
| 인접 raster 완료 간격 | 16.572 | 17.478 | 17.860 | 30.891 | 86,780 (40.00%) |

Flutter addTimingsCallback의 FrameTiming을 묶어 기록했다. 백분위는 정렬 후 올림 순위다. 완료 간격은 디스플레이 주기 주변 변동을 포함하며 UI/raster 작업 예산 초과율과 구분한다. 일부 totalSpan이 음수라 단계별 시간과 단조 raster 시각 차이를 사용했다. 픽셀 변화·실제 표시 누락을 직접 계측하지 않았다. 약 208초 지점에 원인을 특정하지 못한 inactive 2.851초 후 resumed, hidden/paused 없음. 해당 구간에도 171프레임이 기록됐고 최대 간격은 20.587ms였다. 이 구간을 포함해 1초 이상 갱신 중단 0회, 반복적인 진행 방해 없음. 시작 직후 세션 갱신 이후 도착 전까지 앱 상태 쓰기 로그 0건.

05:11:13.103에 알람 시작 호출이 반환됐다. 05:11:29.420에 도착 대화상자 완료를 자동 탭했고 05:11:29.514에 결과 화면 초기화가 시작됐다. 대기 약 16초는 자동 응답 예약 시간이다. **실제 스피커 출력은 Not Tested**. 호출 성공으로 실제 청취를 판정하지 않았다.

| 주행 중 10개 표본씩 | CPU 평균 % | RSS 평균 MiB |
|---|---:|---:|
| 1~10 | 46.80 | 139.70 |
| 11~20 | 46.38 | 142.48 |
| 21~30 | 46.39 | 143.62 |
| 31~40 | 46.35 | 147.42 |
| 41~50 | 46.44 | 143.56 |
| 51~60 | 46.49 | 146.53 |

분당 getrusage 사용자+시스템 CPU 증가량을 실제 표본 간격으로 나눴다. 코어 하나가 100%다. 첫 구간에 출발 준비가 포함됐다. CPU 46.08~47.60%, RSS 134.27~150.05MiB, 첫 144.94 → 마지막 149.19MiB, 열 상태 0 유지. RSS만으로 누수 판정 불가. 매 프레임 CSV 직렬화와 비동기 파일 쓰기, 분당 표본 수집 비용 포함. 증거는 finish.log, long.csv, repeat.sha, interrupted.csv, [분별 프레임](p8_a07_evidence/trend.csv), [CPU·RSS](p8_a07_evidence/cpu.csv)다.

## A07-3 · Daily ↔ Mealtime 100회

식사 홈에서 시작했다. 모드 버튼을 포인터로 누르고 대상 홈의 mode를 확인한 뒤 1회로 셌다. 각 50회 구간의 5·16번째에 Daily·Meal 취소, 31·42번째에 Daily·Meal 완료를 실행했다. 주행에서 홈으로 돌아와 진행 중 설정을 열고 닫은 다음 취소하거나 재진입·완료·결과·홈으로 이동했다. 모드 전환 이외의 이동은 100회에 더하지 않았다. 시작과 일부 나가기·완료·결과 복귀는 실제 앱의 탐색 함수와 화면 콜백을 직접 호출했다. 물리 터치 적중률 시험은 아니다.

첫 시도는 31회에서 자동화가 Daily 스티커 선택을 생략해 pending이 남았다. 이 전환 표본은 제외했다. 저장 시험은 그 전에 독립 DB에서 끝났다. 별도 DB로 선택을 포함해 다시 시작했다. 측정점마다 같은 Mealtime 홈, 활성 세션 없음, 2.5초 대기 후 VM Service getAllocationProfile(gc:true) 두 번, 간격 900ms. 두 번째 표본을 사용했다. 전환으로 생긴 합성 완료 이력은 유지했다.

| 두 번째 GC 직후 | 전 | 50회 | 100회 |
|---|---:|---:|---:|
| Dart heap MiB | 18.181 | 18.357 | 18.361 |
| external bytes | 7,376 | 7,440 | 7,440 |
| 프로세스 RSS MiB | 164.438 | 213.375 | 212.469 |
| 구매 구독 / ActiveSessionCoordinator | 1 / 1 | 1 / 1 | 1 / 1 |
| 유휴 세션 handle / Daily·Meal 계산 controller | 0 / 0 | 0 / 0 | 0 / 0 |
| Home / Timer·Settings·Result 화면 State 합계 | 1 / 0 | 1 / 0 | 1 / 0 |
| _Timer / Ticker / _WidgetTicker | 4 / 65 / 10 | 5 / 65 / 10 | 5 / 65 / 10 |
| 예약된 transient callback | 0 | 0 | 0 |
| Listener / ImageStreamListener | 37 / 23 | 37 / 23 | 37 / 23 |
| _ControllerSubscription / _BroadcastSubscription / _ForwardingStreamSubscription | 7 / 2 / 4 | 7 / 23 / 32 | 7 / 23 / 32 |
| AudioplayersTimerAudioService / IosMixingAudioPlayer | 0 / 0 | 1 / 7 | 1 / 7 |
| VideoPlayerController / _PlayerInstance | 0 / 0 | 0 / 0 | 0 / 0 |

- **Pass**. 100회 연속 전환, 설정 진입·복귀 8회, 취소 4회, 결과 진입·홈 복귀 4회. 구매 stream listen과 cancel 완료를 센 값은 측정점 및 주행 8회에서 1개였다. 실행 중에는 handle의 두 모드 중 controller 1개만 존재했다. 일반 주행 8개 구간 각 2.5초의 변경 SQL은 모두 0회였다.
- 50→100회에서 heap +3,504 bytes, RSS −0.906MiB. 공유 coordinator는 첫 사용에 오디오 서비스 하나를 만들고 이 서비스는 iOS AudioPlayer 하위 클래스 7개를 보유한다. 첫 구간에서 늘어난 플레이어·구독·타이머가 두 번째 구간에서 더 늘지 않았다. 폐기 대상 화면 잔류나 반복 누적의 증거는 없었다.
- **Not Tested**. 스플래시 1개와 결과 영상 4개의 iOS 플랫폼 채널 play ID 1~5에 각각 dispose 요청을 확인했다. 동일 유휴 상태에서 Dart 영상 객체는 0개였다. 설치된 Instruments 템플릿과 VM 자료에는 iOS 내부의 실제 화면 밖 재생 decoder 수가 없어 필수 0개를 확정하지 않았다. 별도 미디어 ON 검증은 D9 범위다. [GC 클래스별 원자료](p8_a07_evidence/memory.csv), suite-final.log, transition-frames.csv, transition.sha 참조.

앱 내부 VM 연결과 할당 통계 수집 자체의 객체·CPU 비용이 포함된다. 클래스별 현재 인스턴스 수는 GC 후 잔류 여부를 비교하는 자료다. 개별 객체의 참조 경로와 독점 보유 바이트는 계측하지 않았다. RSS에는 Dart와 native 메모리, 코드, 캐시가 함께 포함된다. VM external은 Dart가 추적하는 외부 할당량이며 전체 native 전용 힙과 다르다.

## A07-4 · Daily 완료 저장 및 재시도

**Fail.** 앱의 실제 `SqliteDailyServices.progress.recordActivityResult`에 동일한 합성 완료 요청을 전달했다. 매회 전용 임시 SQLite 파일에 기존 P8 fixture와 같은 이력을 심고 pending 저장을 마친 시점부터 완료 메서드 반환까지 측정했다. 이력은 app_state의 JSON 배열이다. 아래 건수는 논리적 이력 수다. 매회 같은 세션 ID로 한 번 더 요청하고 DB를 닫아 다시 열었다. 원본 앱 이력은 사용하지 않았다.

| 이력 | seed encode | 완료 encode | SQL 쓰기 | 완료 전체 | 최대 갱신 간격 | +5ms 입력 지연 | 최초→재시도 이력 / 잔액 |
|---|---:|---:|---:|---:|---:|---:|---|
| 1천 | 2.348 | 4.218 | 3.788 | 62.842 | 56.606 | 48.804 | 1,001→1,001 / 1,001→1,001 |
| 1만 | 21.209 | 20.435 | 4.864 | 253.677 | 236.171 | 2.438 | 10,001→10,001 / 10,001→10,001 |

각 5회 중앙값, ms. [개별 원측정](p8_a07_evidence/store.csv) · [계측 축소 재현](p8_a07_evidence/verify.csv). 원측정의 완료 전체는 1천 58.648~67.664ms, 1만 250.456~255.955ms였다. 10회 모두 SQL 채널에서 query 5, update 2, insert 1, execute 4회였다. 쓰기는 update·insert 호출부터 응답까지 합산했고 채널 전송 비용이 포함된다. 별도 COMMIT·fsync 또는 SQLite 내부 순수 실행 시간은 분리하지 못했다. 완료 encode는 상태와 outcome의 JSON 직렬화 합계다. seed encode는 비교용으로 따로 기록했다. 전환 중 2.5초씩 DB 변경 호출을 세고 60분 로그로도 일반 tick의 반복 쓰기 여부를 대조했다.

### A07-STORAGE-01 · 반복 입력 지연, 최초 판정은 출시 차단

- 홈 위에 계속 회전하는 진행 표시기를 띄웠다. 완료 중 제출된 프레임의 UI/raster 최대는 1천 0.510/1.623ms, 1만 0.570/1.631ms였다. 프레임 자체가 제출되지 않은 공백은 별도로 측정했다. 1천에서 47.002~67.293ms, 1만에서 **225.610~246.957ms**였다.
- 1만의 +5ms 입력은 긴 공백 전에 처리됐다. VM Service 연결과 SQL 채널·encode 계측을 제거하고 +50ms에 포인터를 예약했다. 1만 5회에서 지연은 **184.330 / 187.152 / 188.104 / 187.616 / 186.299ms**, 갱신 공백 220.646~231.030ms, 전체 중앙값 251.211ms였다. 1천은 같은 조건에서 입력 지연 2.937~10.591ms였다. 모든 요청에서 입력 리스너 1회 호출, 행과 보상 일치. 입력 지연은 예약 시각부터 Flutter 이벤트 처리까지이며 실제 터치 하드웨어 시간은 제외한다.
- 재측정의 첫 completionProgress 도달이 238.454~241.498ms였다. 이 구간에 기존 상태 읽기, 이력 변환·계산·검증, encode, 첫 쓰기가 포함된다. 이후 outcome·session 처리 전에 이미 지연이 발생했다. 1만에서 채널 쓰기 합계 중앙값은 4.864ms였다. UI isolate에서 실행되는 대량 상태 처리 구간으로 범위를 좁혔다. 개별 함수별 CPU 원인은 미확정이다. 1초 기준 미만이지만 동일 저장에서 반복적으로 갱신과 입력을 막아 A07-4 기준에 걸린다. 실제 사용자 이력의 분포나 발생률은 추정하지 않았다.
- [P8 호스트](unification/P8_FINAL_VERIFICATION_REPORT_KO.md)의 1천/1만 seed encode는 3.984/11.253ms, 전체 23.853/148.952ms였다. Delta 호스트는 각각 9.666/14.992ms와 39.121/199.279ms였다. 호스트는 debug SQLite FFI 각 1회, 여기서는 iOS Profile sqflite 각 5회다. 해당 원본 probe가 측정한 encode는 합성 seed였다. 환경·빌드·반복 수 차이로 버전 간 회귀율은 산출하지 않았다.
- 증거는 suite5.log, part3.csv, suite.sha 및 verify-final.log, verify-frames.csv, verify.sha다. 재시험 원본의 encodeUs·sqlUs·writes 0은 계측 OFF를 뜻한다. 비교 CSV에서는 두 시간 필드를 공란으로 두었다.

## 최초 검증 당시 잔여 판정 및 인계

- **제품 결함**. A07-STORAGE-01 해소 후 같은 1천·1만 fixture로 저장 중 입력과 갱신 간격을 재확인한다. 유예나 출시 후 개선으로 임의 분류하지 않았다.
- **관측 한계**. 화면 밖 native 디코더 수, 별도 native 힙과 스피커 청취는 Not Tested다. 플랫폼 결함을 입증한 결과는 없다. 첫 실행의 백그라운드 전환, 계측 seed 오류, 자동화의 선택 누락은 제품 Fail에서 제외했다. 장기 추세 비교용 기기 확대는 후속 개선 후보이며 지금 확인한 차단 결함과 구분한다.
- **수동 확인**. 식사 타이머 만료 시 알람 출력·응답 후 정지·결과 표시와 양 모드 결과 영상 종료 후 이전 소리가 남지 않는지 확인한다. 내부 decoder 수는 별도 native 계측이 필요하다.
- **P8 전체**. 기존 P7·P8·Delta Fix 통과 범위는 승계했다. D1~D9 및 해당 D10의 별도 수락, A07 결함과 미검증이 남았다. 전체 회귀·제품 수정·CD-02 전환·RC 생성·스토어 제출은 수행하지 않았다. 자동 실행 계측본은 원본 HEAD의 계측 없는 Profile preview로 교체했고 교체 후 실행하지 않았다. 시험 이전 설치본과 동일한 바이너리라는 의미는 아니다. 별도 시험 DB와 로그는 해당 전용 기기의 앱 컨테이너에 남는다.
- [무결성 목록](p8_a07_evidence/SHA256SUMS)과 raw.zip의 validate.py로 100회 순서·분기 횟수와 20개 저장 표본의 입력·재조회 값을 확인했다. 원본 프레임 CSV의 열은 순서대로 raster 완료 벽시각, 단조 시각, UI, raster, totalSpan이며 단위는 µs다.
