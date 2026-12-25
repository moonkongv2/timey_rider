# Timey Rider 태블릿 라이더 커스터마이징 구현 보고서

**결과: PASS**

## 구현

기존 업로드 카드는 선택한 사진을 카드 안쪽 너비만큼 큰 정사각형으로 표시했다. 태블릿에서는 그 카드의 끝까지 큰 얼굴이 이어져 미리보기까지 스크롤해도 턱 부분이 화면 위에 남았다. 합성 미리보기 자체는 기기 크기와 관계없이 220 논리 픽셀로 고정되어 있었고, 목록 너비를 제한하지 않아 조정 카드와 버튼이 화면 전체에 걸쳐 늘어났다.

가로 안전 영역을 뺀 앱 창의 논리 너비가 **600 이상**이면 확장 레이아웃을 사용한다. 이 화면에 적용할 공통 분기 기준이 없어 요청에 지정된 600을 사용했다. 확장 목록은 **최대 680**으로 가운데 정렬하며 좌우 기본 여백은 **20**이다. 이전 목록의 세로 스크롤과 카드 순서를 유지한다. 창이 600 미만이 되면 기존 목록 여백과 **220** 미리보기가 적용된다.

선택 이미지가 있으면 썸네일 **72 × 72 논리 픽셀**, 기존 이미지 라벨, **Choose again**, 도움말 버튼을 한 카드에 표시한다. 썸네일은 `BoxFit.contain`으로 표시한다. 선택 전에는 기존 업로드 안내와 파일 선택 버튼을 그대로 사용한다. 커스텀 합성 미리보기 크기는 세로 안전 영역을 제외한 창 높이의 **30%**를 **280–320** 범위로 제한한다. 촬영한 두 세로 화면에서는 **320**, 기존 220 대비 **약 45% 확대**다. 기존 합성 위젯의 표시 크기만 전달하므로 차량과 얼굴이 같은 비율로 확대되고, 얼굴의 크기·좌표·각도 계산과 저장값은 그대로 유지된다.

- Daily Activities와 Mealtime 편집 화면에 공용 레이아웃 계산과 선택 이미지 카드를 적용했다. 각 모드의 기존 현지화, 안내, 차량 선택, 조정, 저장 및 기본 이미지 복원 처리를 사용한다. [Daily 화면](./lib/screens/avatar_setup_screen.dart), [Mealtime 화면](./lib/features/mealtime/screens/avatar_setup_screen.dart)
- 공용 계산과 선택 카드가 너비 및 높이 분기, 이미지 맞춤, 기존 액션 배치를 담당한다. [레이아웃](./lib/widgets/avatar/avatar_setup_layout.dart), [선택 이미지 카드](./lib/widgets/avatar/selected_rider_image_card.dart)
- 반응형 테스트와 공유 라이더 시나리오의 미리보기 크기 기준을 추가·갱신했다. [반응형 테스트](./test/avatar_setup_responsive_test.dart), [공유 모드 테스트](./test/shared/shared_modes_widget_test.dart)

## 태블릿 전후 비교

두 새 화면에서 업로드한 얼굴 전체가 작은 썸네일에 들어간다. 전후 비교에서 화면 상단에 걸려 보이던 큰 얼굴이 사라졌으며, 경찰차의 바퀴와 차체, 얼굴, 헬멧 전체가 가운데 보인다. 네 조정 항목과 적용 버튼이 두 세로 화면에 들어오고, 개인정보 안내도 하단에 표시된다. iPad 캡처 상단에는 앞선 AI 안내 카드의 일부가 보인다.

- [iPad 전후 비교](./assets/app_store_assets/captures/tablet_rider_customization_verification/ios/ipad-comparison.png) · `/Users/moonkong/dev/timey_rider/assets/app_store_assets/captures/tablet_rider_customization_verification/ios/ipad-comparison.png`
- [Pixel Tablet 전후 비교](./assets/app_store_assets/captures/tablet_rider_customization_verification/android/pixel-tablet-comparison.png) · `/Users/moonkong/dev/timey_rider/assets/app_store_assets/captures/tablet_rider_customization_verification/android/pixel-tablet-comparison.png`

## 스마트폰 회귀

| 기기 | 검증 |
| --- | --- |
| iPhone 18 Pro, 1206 × 2622 | 동일 복제 기기에서 이전·새 빌드의 동일 스크롤 종점 원본이 바이트 단위로 일치했다. 승인 파일럿과 새 빌드의 미리보기 및 조정 화면도 대조했다. |
| Pixel 8, 1080 × 2400 | 동일 복제 기기에서 이전·새 빌드의 동일 스크롤 종점을 대조했다. 앱 바, 카드, 슬라이더, 각 버튼의 접근성 경계 좌표가 일치했다. PNG에는 상태 표시줄 아이콘 및 본문 가장자리의 래스터 차이가 있다. 승인 파일럿과 새 미리보기 프레임을 비교해 카드·미리보기 크기, 조정 순서, 간격, 문구의 유의미한 회귀를 발견하지 않았다. |

두 스마트폰에서 기존의 큰 이미지 선택 카드, 220 미리보기와 기존 버튼·조정 배치를 확인했다. 테스트 원본과 승인 캡처는 최종 태블릿 ZIP과 분리했다. [스마트폰 및 태블릿 비교 자료](./assets/app_store_assets/captures/tablet_rider_customization_verification/) · `/Users/moonkong/dev/timey_rider/assets/app_store_assets/captures/tablet_rider_customization_verification`

## 기능, 언어, 창 크기 검증

| 항목 | 결과 |
| --- | --- |
| Flutter 정적 분석 | `flutter analyze --no-pub` 문제 없음 |
| Flutter 전체 테스트 | 병렬 실행에서 1,404건 통과, 기존 건너뜀 1건. 마지막 Mealtime 내비게이션 테스트 파일에서 워커가 멈춰 해당 파일을 단독 재실행했고 3건 모두 통과했다. |
| 최종 반응형·공유 모드 테스트 | 35건 통과. 반응형 24건과 공유 모드 11건 |
| Pixel 8 네이티브 Android 통합 테스트 | `integration_test/shared_profile_purchase_test.dart` 21건 통과 |
| 현지화 | 두 모드에서 en-US, ko-KR, ja-JP, es-ES, pt-BR 각각 기본 및 2배 글자 크기로 화면 제목, 이미지 상태와 다시 선택, 미리보기 설명, 조정 및 적용 버튼, 개인정보 문구를 검사했다. 위젯 오버플로 예외가 없었다. |
| 반응형 | 위젯 테스트에서 599→600→1280 가로→599 전환, 이미지 선택 전후, 썸네일 맞춤, 합성 비율, 슬라이더 탭, 즉시 반영, 초안 유지와 리셋을 두 모드에서 검사했다. Pixel Tablet 복제본은 세로 800, 가로 1280, 550 논리 픽셀 창 폭에서 표시 방식을 확인했다. 550 확인에는 에뮬레이터의 앱 사용 가능 폭을 줄였다. |
| 저장 및 구매 | 공유 모드 테스트에서 레거시 라이더 복원, 차량 변경, 저장 전 이탈과 재진입, 저장 오류 및 재시도를 검사했다. Android 통합 테스트에서 데이터베이스 재개방, 권한 복원과 두 모드 전파, 이미지 저장 실패 및 조정값 보존을 검사했다. 두 태블릿의 기존 Alex 라이더 및 구매 권한을 새 빌드로 다시 읽었다. |

## 검증 범위와 수동 확인

실기기 및 iPadOS 분할 보기 제스처는 실행하지 않았다. 창 크기 전환은 위젯 테스트와 Pixel Tablet 에뮬레이터로 확인했다. 태블릿 원본 캡처는 영어 Daily Activities 두 장이며, Mealtime 및 다른 네 언어는 위젯 검증 범위에 포함했다. Android 구매 권한은 격리 테스트 클라이언트로 확인했다.

- 태블릿 두 모드에서 기존 라이더를 열고 세로·가로·좁은 창을 오가며 썸네일, 합성 프리뷰와 조정 초안을 확인한다.
- 두 모드에서 차량 변경, 이미지 다시 선택, 네 슬라이더, 위치 초기화, 저장, 기본 이미지 복원, 저장 없이 뒤로 가기를 확인한다.
- 언어 변경과 큰 시스템 글자 크기로 두 모드의 편집 화면을 확인한다. 저장 후 앱을 재시작하고 두 모드에서 같은 라이더를 확인한다.

## 파일럿 원본

- [영어 태블릿 파일럿 ZIP](./assets/app_store_assets/captures/tablet_rider_customization_pilot_v2.zip) · `/Users/moonkong/dev/timey_rider/assets/app_store_assets/captures/tablet_rider_customization_pilot_v2.zip`
- [캡처 보고서](./assets/app_store_assets/captures/tablet_rider_customization_pilot_v2/CAPTURE_REPORT.md) · `/Users/moonkong/dev/timey_rider/assets/app_store_assets/captures/tablet_rider_customization_pilot_v2/CAPTURE_REPORT.md`
