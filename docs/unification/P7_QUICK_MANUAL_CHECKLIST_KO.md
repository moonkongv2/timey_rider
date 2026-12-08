# P7 빠른 수동 체크리스트

제품 소유자는 Q01–Q22를 iPhone과 Android 폰에서 먼저 실행한다. Q23–Q25는 태블릿 전용, Q26–Q28은 별도 바이너리·계정이 준비됐을 때 진행한다. [원본 56개 체크리스트](P7_MANUAL_CHECKLIST_KO.md)의 모든 행을 보존하며 아래 원본 ID로 증거를 연결한다. 표의 휴대폰 결과는 각각 기록한다.

기준 소스 `2e86679a3a61a224ed13fe17b8d9a55ba095a532`, debug preview=true, 기본 motivation media=false. 2026-11-26 조회에서 사용 가능한 iPhone·iPad·Android 실기기는 없었다. 모든 수동 결과는 **Not Tested**다. 기기 연결 후 모델·OS·언어·앱 hash·날짜·담당자·증거 경로를 적고 Pass/Fail/Not Tested 중 하나로 갱신한다.

| ID | 우선 실행 | 실제 행동과 확인 | 원본 ID·감사 | iPhone | Android 폰 | 태블릿·증거 |
|---|---|---|---|---|---|---|
| Q01 | 처음 실행과 재실행 | 신규 테스트 설치에서 Daily 안내·이름 저장 → Meal 안내 → 종료·재실행. S0와 저장된 이름·최초1회 안내 확인 | U01 | Not Tested | Not Tested | — |
| Q02 | 공유 이름·차량·사진 | 한 모드에서 프로필과 사진을 저장하고 다른 모드에서 확인. 사진 거절·취소 후 다시 선택 | U02; CD-16 | Not Tested | Not Tested | — |
| Q03 | 모드 전환과 설정 | 양 홈 10회 왕복·현재 모드 재선택·빠른 교차 선택·설정 열기. 화면 깜빡임·중복 route·잘못된 선택 없음 | U04; CD-13 | Not Tested | Not Tested | — |
| Q04 | 보호자 확인과 도움말 | 설정에서 보호자 확인 취소·오답·정답, 지원 링크 왕복. 안내·모드·세션 보존 확인 | U05; M04 | Not Tested | Not Tested | — |
| Q05 | Daily 시작·일시정지·홈 | 2분 활동과 마커 선택 → 실행 → 30초 정지 → 재개 → 보이는 홈 버튼 → 배너로 재진입. 같은 설정·정지시간 확인 | T01; M05 | Not Tested | Not Tested | — |
| Q06 | Daily 조기 완료·받기 | 조기 완료와 이동 애니메이션 중 반복 탭 → 스티커 받기. 전환·기록·지급 각 한 번 확인 | T02; CD-01/CD-14 | Not Tested | Not Tested | — |
| Q07 | Daily 소리 변경·건너뛰기 | 소리 OFF로 바꾸고 조기 완료 → 스티커 건너뛰기 → 재실행. 기록 한 건·지급0 확인. 영상 설정 분기는 Q26 | T03; CD-01 | Not Tested | Not Tested | — |
| Q08 | Daily 끝까지 기다리기 | 자동 종료 활동과 확인형 활동을 각각 완료/더 필요함으로 종료. 결과 시간과 명시한 스티커 선택 확인 | T04; CD-05 | Not Tested | Not Tested | — |
| Q09 | Meal 완료 네 가지 | 5분 이상 코스로 조기 완료·도착 완료·30초 초과 완료·미완료를 별도 실행. 완료만1장, Daily 변화0 확인 | T05; I01 | Not Tested | Not Tested | — |
| Q10 | 설정 반복 토글 | 양 모드에서 OFF→ON→OFF와 ON→OFF→ON 저장 → 홈·재진입·재실행. 마지막 값 유지 확인 | T06; CD-07 | Not Tested | Not Tested | — |
| Q11 | 실행 중 프로필 변경·결과에서 홈 복귀 | 실행 중 이름·차량 변경 → 기존 세션 복귀 → 완료 → 스크롤 없이 홈으로 → 홈에서 코스를 골라 새 타이머 시작. 기존 기록은 원래 값, 새 세션은 최신 프로필·유효 차량과 선택한 코스 확인 | U03/T07/R02; CD-07/CD-11 | Not Tested | Not Tested | — |
| Q12 | 프리셋·즐겨찾기·최근 | Daily 1/60분, 프리셋6개·즐겨찾기4개 시도 → 삭제·재실행. 저장5·즐겨찾기3 상한, 삭제 유지 확인 | T08; CD-12 | Not Tested | Not Tested | — |
| Q13 | 새 타이머 충돌과 취소 | Meal 실행 중 Daily 시작 → 유지·기존 확인·창 닫기 → 명시 교체. recent 보존/성공 후 갱신 확인. 양 모드 도착 카드 취소 확인 | T09/T10; CD-03/CD-12 | Not Tested | Not Tested | — |
| Q14 | 미선택 결과 복구 | Daily 완료 후 스티커 선택 전 시스템 뒤로 → 다른 모드 → 앱 종료·재실행 → 배너에서 받기. 별도 실행은 건너뛰기. 중복 지급 없음 | R01; CD-01/CD-14 | Not Tested | Not Tested | — |
| Q15 | 목표·기록·컬렉션 | 양 모드 목표 생성·달성·사용 → 기록만 삭제·연결 보상 삭제 → 재실행. 모드별 수량·사용 상태·삭제 범위 유지 | R03/R04; CD-10 | Not Tested | Not Tested | — |
| Q16 | 실행·정지 중 잠금과 종료 | 양 모드 running/paused에서 홈·다른 모드·잠금·앱 전환·OS 종료 후 복귀. cold S0+동일 복구, paused 시간 유지 | L01/L02/L04/A05; M05 | Not Tested | Not Tested | — |
| Q17 | 다른 모드에서 도착 | 다른 홈에서 목표 시간 경과 → 도착 배너 음소거 → 재진입·완료. 한 세션·확인 전 지급0·알람 제어 확인 | L03; CD-03/CD-05/CD-06 | Not Tested | Not Tested | — |
| Q18 | 준비 프리뷰와 저장 직후 종료 | 프리뷰에서 홈/뒤로 정책 확인 → 실행. 별도 테스트 데이터의 저장 성공 직후 종료·재실행, 저장값 보존 확인. 정밀 DB 실패는 엔지니어 F02/F03 | L05/L07; CD-04 | Not Tested | Not Tested | — |
| Q19 | Meal 결과 영상·화면 회전 | Meal 성공 결과에서 페이지·모달 이동·잠금·복귀·닫기 → 새 타이머. 영상 일시정지/복귀·환호 중복 없음·방향 복원 확인 | L08/L09; CD-15/HR-02 | Not Tested | Not Tested | — |
| Q20 | 이어폰·Bluetooth | 양 타이머 소리 ON 실행/도착 → 이어폰·Bluetooth 전환·알림/통화 → 복귀·음소거. 누출·중복 소리와 배너 손상 없음 | L10; CD-06/CD-15 | Not Tested | Not Tested | — |
| Q21 | 폰의 5언어·최대 글자 | ko/en/ja/es/pt_BR에서 S0·양 홈·배너·설정·결과를 최대 글자로 조작하고 문구 검수. 잘림이나 접근 불가 없음. 작은 폰의 세로·가로 결과에서 스크롤 없이 홈으로 버튼을 누를 수 있고 부모 팁까지 스크롤 가능 | A03/A04/R02; M03/M04 | Not Tested | Not Tested | — |
| Q22 | 폰 화면 읽기·동작 감소 | iPhone VoiceOver/Android TalkBack과 동작 감소로 S0·S1·설정·배너·타이머 홈 조작. 목적·비활성 사유·focus 확인 | A01/A06; M01 | Not Tested | Not Tested | — |
| Q23 | iPad 회전·Split View | 양 홈·타이머·결과·복구 배너를 세로/가로·Split View에서 조작. 글자·목적 화면·세션 유지 | L09/A03/A05; M03/M05 | 해당 없음 | 해당 없음 | iPad Not Tested / Android 태블릿 Not Tested |
| Q24 | iPad 키보드·VoiceOver | 외부 키보드 Tab/Shift-Tab/Enter/뒤로, VoiceOver를 회전·Split View 전후 조작. focus·대상 접근 확인 | A01/A02; M01/M02 | 해당 없음 | 해당 없음 | iPad Not Tested / Android 태블릿 Not Tested |
| Q25 | 태블릿의 큰 글자·긴 번역 | iPad와 확보 가능한 Android 태블릿에서 5언어 최대 글자, 배너·구매 안내·주요 버튼 확인. 폰 기본 흐름 전부 반복할 필요는 없음 | A03/A04; M03/M04 | 해당 없음 | 해당 없음 | iPad Not Tested / Android 태블릿 Not Tested |
| Q26 | 별도 영상 ON 빌드 | 기본 프리뷰와 구별해 ENABLE_MOTIVATION_MEDIA=true로 빌드. 양 타이머에서 영상 설정·반복 토글·홈·복귀·완료 확인. 기본 빌드는 영상 OFF | L11/T03/T07; CD-01/CD-07/CD-15 | Not Tested | Not Tested | — |
| Q27 | 기준 A→후보 B 덮어 설치 | 동일 앱 ID·플랫폼 서명의 서로 다른 A/B 소스·바이너리·hash 준비. A에 통합 데이터 저장 후 제거 없이 B 설치. 데이터·구매·세션 유지 확인 | L06/B02; I06/I12 | Not Tested | Not Tested | — |
| Q28 | 보유자의 오프라인 실행 | 샌드박스에서 이미 권한 저장 성공한 전용 계정으로 비행기 모드 → 종료·재실행 → 양 모드 유료 차량·아바타 → 온라인. 권한 유지 | S06; CD-08/CD-16 | Not Tested | Not Tested | — |

## 엔지니어·스토어 담당자 별도 검증

| 담당 영역 | 원본 ID | 준비와 실행 기준 | 상태 |
|---|---|---|---|
| 호스트 자동화·안전한 실패 주입 | F01–F06 | 기존 격리 DB·구매·오디오·async 초기화 대역 실행. 사용자에게 저장공간 고갈·DB 손상·강제 stream 오류를 요구하지 않는다. 기존 보존 로그와 새 실행 증거를 구분한다. | 이전 전체 자동 suite 통과, 새 실행 필요 시 기록 |
| 성능 측정 | A07 | profile preview와 동일 기기 기준값·측정 도구 준비. cold S0·60분 실행·switch100회·격리 대량 기록 측정. 일반 debug 조작으로 성능 수락을 대신하지 않는다. | Not Tested |
| 두 모드 최초 구매 | S01 | Daily와 Meal에 **각각 독립 미보유 store 상태** 필요. 별도 미보유 테스트 계정 또는 공식 sandbox 구매 초기화 사용. 첫 구매 후 다른 모드에는 소유권이 공유되므로 두 번째 최초 구매로 계산하지 않는다. 로컬 앱 삭제만으로 store 구매가 초기화되지 않는다. | Not Tested |
| 지연 승인·거절·취소 | S02/S03/S08/S10 | 공식 sandbox 테스트 도구가 지원할 때 수행. pending/만료를 수동으로 안정적으로 만들 수 없으면 해당 분기는 Not Tested, 기존 F04 회귀로 별도 증거 제시. stream 오류·종결 이벤트를 임의 합성해 실제 스토어 성공으로 기록하지 않는다. | Not Tested |
| 복원·native timeout | S04/S05 | 정상 인증·복원을 우선 실행. native 60초 및 호출 이후 event 3초는 직접 강제할 수 있는 사용자 동작이 아니다. 자연 발생/지원 도구의 지연만 기록하고 나머지는 F04와 미검증 사유로 관리한다. | Not Tested |
| native ack·finish 복구 | S07 | store 상태와 기존 redacted 로그로 승인·저장·ack 및 재실행을 대응. ack 실패/재전달 제어 도구가 없으면 그 분기는 Not Tested, F04 증거 연결. | Not Tested |
| 계정·철회 정책 | S09 | 전용 sandbox 계정에서 공식 도구가 제공한 증거로 관찰한다. 미확인 거래 guard·기존 권한을 임의 초기화하지 않는다. | Not Tested |
| 승인 이후 release smoke | B01–B03 | 진입점 활성화 승인 → 일반 release 후보 → 실제 release/스토어 검증. debug와 simulator 통과로 수락하지 않는다. | Not Tested |

## 준비 시 주의할 네 가지

- Q26의 영상 기능은 `ENABLE_UNIFICATION_PREVIEW=true`와 **`ENABLE_MOTIVATION_MEDIA=true`**를 함께 넣어 새로 빌드한다. 빌드 산출물이 덮이지 않도록 기본/OFF와 영상/ON 바이너리를 별도 보관한다. 기본 결과 축하 영상 L08과 opt-in 동기부여 영상 L11을 구분한다.
- Q27은 **서로 다른 baseline A와 candidate B**가 있어야 한다. 이번 `2e86679` 산출물은 A이며, 문서만 바뀐 동일 제품 코드를 B로 다시 빌드한 것을 업데이트 회귀로 수락하지 않는다. B가 아직 없으면 Not Tested다. A에서 생성한 데이터와 스크린샷·세션 상태를 보존하고 B를 같은 ID·서명으로 덮어 설치한다. 단순 uninstall/reinstall은 이 시험에 해당하지 않는다.
- 기기를 잠그거나 앱을 종료했을 때의 결과는 실제 OS 동작을 기록한다. 새 background 알림·강제 종료 중 알람 기능을 요구하지 않는다.
- 실제 native-store 수락은 일반 release 후보 준비 후 수행한다. 로컬 StoreKit 모의 시험·debug 연결 확인은 별도 보조 증거다. 스토어 업로드·제출은 별도 승인 대상이다.

[검증 순서와 전환 승인](P7_VERIFICATION_PLAN_KO.md) · [빌드·설치·실행 명령과 기기 상태](P7A_PREPARATION_REPORT_KO.md)
