# Timey Rider 출시 전 IAP 및 통합 모드 검증

검증일 2026-12-18 (KST) · **App Store 제출 NO-GO**

## 1. 검증 기준선과 작업 트리

- HEAD `e6e552cf557d260abf6fa8fc2c509f7505ca1902` (`fix(ui): 라이더 차량 선택 카드의 AI 요청 문구 캡슐 제거`). 이 HEAD의 파일에 검증 시작 시점의 승인된 로컬 변경을 포함했다.
- 기존 staged 변경 0개, unstaged 추적 파일 7개, 미추적 파일 207개. 추적 변경은 `Runner.xcscheme`, Daily·Mealtime의 `avatar_setup_screen.dart`, JA·pt-BR 번역 3개, `test/shared/shared_modes_widget_test.dart`였다. 미추적 파일 중 앱과 검증에 필요한 `test/avatar_adjustment_semantics_test.dart`도 복사했다. 기존 스크린샷·보고서·증거 파일은 참조용으로만 읽었다.
- 실행은 격리된 임시 소스 복사본과 신규 테스트 Simulator에서 진행했다. 제품 소스, 버전 `1.0.0+2`, 앱·상품 ID, 서명 설정, 기존 Simulator와 실기기 데이터는 보존했다. 구매 권한을 직접 설정하지 않았으며 실제 결제·배포·업로드·심사 제출·커밋을 수행하지 않았다.

## 2. Executive Summary

| 항목 | 판정 | 근거 |
| --- | --- | --- |
| Release에서 Daily + Mealtime 제공 | **FAIL (소스/구성)** | 일반 Release에서 `main()`은 Daily 부트스트랩만 실행한다. Preview define을 넣어도 Release 가드가 통합 라우팅을 차단한다. Daily 전환 헤더에도 별도 가드가 있다. |
| Ask to Buy 거절 후 권한 지급 | **FAIL (iPhone Simulator / Xcode StoreKit)** | 대기 거래를 로컬에서 거절한 뒤 앱에 성공과 실패 문구가 동시에 표시됐다. SQLite에 `vehiclePackUnlocked=true`, `source=storePurchase`가 저장됐다. |
| 구매 성공과 실패 문구의 동시 표시 | **FAIL (앱 위젯에서 재현)** | 구매 이벤트로 권한 저장이 성공한 뒤 `completePurchase`가 예외를 던지면 시트가 성공·실패 문구를 한 텍스트로 합친다. 기존 StoreKit 캡처의 네이티브 오류 원인은 원본 로그에 코드가 없어 별도로 판정한다. |
| Release Archive | **PASS (로컬 컴파일 및 Archive)** | 기기용 arm64 AOT Archive 생성. 배포 서명과 실기기 실행은 **NOT VERIFIED**. Flutter가 기본 Launch Image 경고를 출력했다. |

**판정 기준** — PASS는 해당 열의 환경과 범위에서 기대값 충족, FAIL은 기대값 위반, NOT VERIFIED는 필요한 환경이나 관측 결과가 없음을 뜻한다. 기존 캡처 결과, 이번에 실행한 테스트, 소스에서 도출한 결론의 증거 범위를 구분했다.

## 3. IAP 흐름과 코드 근거

| 단계 | 현재 구현 |
| --- | --- |
| 진입·상품 조회·구매 요청 | Daily 설정의 보호자 확인 후 결제 시트가 열리고, 잠긴 라이더에서는 상품 소개 및 보호자 확인을 거친다. 통합 Mealtime 콜백도 공유 컨트롤러로 같은 시트를 연다. 시트가 상품을 필요할 때 로드하고 버튼은 `buyVehiclePack`을 호출한다. [Daily 설정](lib/screens/settings_screen.dart#L310) · [Daily 홈](lib/screens/home_screen.dart#L676) · [공유 구매](lib/app.dart#L211) · [시트](lib/widgets/purchase/vehicle_pack_purchase_sheet.dart#L51) |
| 플랫폼 전송 | 컨트롤러가 기존 보유, 진행 중 요청 및 복원을 확인한 뒤 오류를 비우고 `purchaseInProgress`로 전환한다. `InAppPurchaseClient`가 현재 플랫폼 상품으로 `buyNonConsumable`을 호출한다. 반환 bool은 호출 시작 결과이며 시트는 이를 성공 UI의 근거로 사용하지 않는다. [컨트롤러](lib/services/vehicle_pack_purchase_controller.dart#L393) · [어댑터](lib/services/iap_purchase_client.dart#L164) · [시트 버튼](lib/widgets/purchase/vehicle_pack_purchase_sheet.dart#L88) |
| StoreKit 콜백과 구독 | 고정된 `in_app_purchase_storekit 0.4.8+1`은 기본 StoreKit 2를 사용한다. 플러그인 구매 API의 결과와 `Transaction.updates`가 동일 Dart 스트림으로 들어올 수 있다. 어댑터는 상태·거래 ID·완료 필요 여부를 전달한다. 컨트롤러 생성 때 한 번 구독하고 dispose에서 취소한다. 앱의 두 모드와 시트는 컨트롤러 상태를 구독한다. 모드별로 StoreKit 스트림을 다시 열지 않는다. [어댑터](lib/services/iap_purchase_client.dart#L142) · [거래 매핑](lib/services/iap_purchase_client.dart#L222) · [구독](lib/services/vehicle_pack_purchase_controller.dart#L113) · [해제](lib/services/vehicle_pack_purchase_controller.dart#L834) · [공유 소유자](lib/shared/profile/shared_app_controller.dart#L100) |
| 거래 → 로컬 권한 → 완료 처리 | `_handlePurchaseUpdates`가 현재 플랫폼 SKU만 처리한다. 구매는 `storePurchase`, 복원은 `storeRestore`로 분기한다. `_deliverVehiclePack`은 먼저 저장하고 권한/성공 상태를 발행한다. `pendingCompletePurchase`이면 그다음 `completePurchase`를 호출한다. iOS 어댑터는 플러그인 완료를 기다리고 StoreKit 2 플러그인은 거래 ID로 `Transaction.finish()`를 실행한다. 저장 실패 시 `purchase_cache_failed`로 종료하며 거래를 완료하지 않는다. [이벤트 분기](lib/services/vehicle_pack_purchase_controller.dart#L532) · [저장·완료](lib/services/vehicle_pack_purchase_controller.dart#L694) · [어댑터 완료](lib/services/iap_purchase_client.dart#L185) |
| 거래 완료 예외와 UI | 완료 예외는 기존 entitlement를 보존하며 상태를 `error`, 오류 코드를 `purchase_ack_failed`로 변경한다. `_statusMessage`는 `vehiclePackUnlocked && error != null`이면 성공 문구 뒤에 범용 구매 실패 문구를 붙인다. 별도 성공 토스트와 실패 토스트, 중복 결제 또는 권한 취소가 필요한 재현 조건이 아니다. 같은 시트의 현재 상태 한 건으로 재현된다. 실패/취소 이벤트의 완료 실패는 `purchase_completion_failed`이며 이미 보유한 권한도 동일한 복합 문구를 만들 수 있다. [완료 예외](lib/services/vehicle_pack_purchase_controller.dart#L758) · [실패/취소 완료](lib/services/vehicle_pack_purchase_controller.dart#L772) · [문구 분기](lib/widgets/purchase/vehicle_pack_purchase_sheet.dart#L130) |
| 중복·순서·재시도 | 스트림 배치, 복구와 완료 재시도는 `_queuePurchaseWork`로 직렬화한다. 상품+거래 ID 키로 저장 및 성공한 완료를 중복 제거하고, ID가 없는 이벤트는 보조 키를 사용한다. 네이티브 구매 시작 Future와 스트림은 독립적이다. 성공 스트림이 먼저 오면 `_buyAttempt`를 정리해 늦은 `false`가 `purchase_not_started`를 쓰지 않도록 한다. 반대로 진행 중 시도와 연결할 수 없는 실패는 `purchaseUnconfirmed`와 복구를 택할 수 있다. 이미 보유하거나 해결 중인 구매의 중복 시작을 가드한다. [직렬화](lib/services/vehicle_pack_purchase_controller.dart#L206) · [구매 시작](lib/services/vehicle_pack_purchase_controller.dart#L393) · [거래 연결](lib/services/vehicle_pack_purchase_controller.dart#L663) · [중복 제거](lib/services/vehicle_pack_purchase_controller.dart#L699) · [키](lib/services/vehicle_pack_purchase_controller.dart#L801) |
| 타임아웃·오류 초기화 | 구매 및 완료 호출 자체에는 앱 수준 타임아웃이 없다. 복원만 호출 60초·이벤트 3초 제한을 쓰며 아직 `restoring`일 때만 결과를 바꾼다. 별도로 실패한 완료를 30초 후 또는 포그라운드 복귀 시 재시도한다. iOS의 자체 재고 조회는 빈 목록을 반환하므로 재기동 후 미완료 거래 처리에는 StoreKit의 재전달 및 명시적 복원이 중요하다. 신규 시작과 정상 성공·완료 재시도 완료 시 오류를 비운다. 시트를 다시 열면 앱 범위 컨트롤러의 현재 상태를 읽으므로 복구 전 오류는 남을 수 있다. 세션 간에는 entitlement만 저장된다. [복구](lib/services/vehicle_pack_purchase_controller.dart#L248) · [복원 제한](lib/services/vehicle_pack_purchase_controller.dart#L478) · [iOS 재고 조회](lib/services/iap_purchase_client.dart#L124) · [라이프사이클](lib/app.dart#L137) |
| 공유 권한 및 재실행 | 통합 경로는 SQLite `shared.entitlement`를 동일한 컨트롤러에서 로드해 Daily와 `MealtimeAccess`에 전달한다. 취소·오류는 이 값을 변경하지 않는다. 일반 Release는 `LocalPurchaseEntitlementStore`(SharedPreferences)로 부팅한다. 따라서 Preview에서 SQLite에 저장한 권한은 그 자체로 현재 일반 Release의 SharedPreferences 보유 증거가 되지 않는다. SQLite 소유자는 현재 레거시 읽기를 수행하지 않는다. 프로덕션 통합 전환에는 기존 Daily에서 SQLite로의 권한 이관 또는 동등한 보존 동작을 포함하고 실제 덮어 설치로 확인해야 한다. [공유 주입](lib/app.dart#L248) · [공유 홈](lib/shared/profile/shared_mode_home.dart#L56) · [SQLite](lib/shared/storage/sqlite_daily_services.dart#L53) · [Daily 부팅](lib/main.dart#L45) · [로컬 저장](lib/services/local_purchase_entitlement_store.dart) · [SQLite 소유 범위](lib/shared/storage/local_state_database.dart#L42) |

## 4. IAP 재현 및 환경별 영향

- **기존 캡처** — [캡처 보고서](./assets/app_store_assets/captures/appstore_screenshots/appstore_screenshots/CAPTURE_REPORT.md#L40)의 iPhone/iPad 결과를 참고했다. 이전 iPhone XCTest 로그의 `AFTER PURCHASE` 접근성 트리에 두 문구가 한 StaticText로 기록되어 있었다. 당시 거래 및 SQLite 조회 증거는 기존 캡처 범위이며 이번 실행 결과와 분리했다.
- **이번 Flutter 재현** — 격리 복사본의 임시 위젯 테스트에서 구매 버튼을 누르고 정상 `purchased` 이벤트를 전달했다. 앱 컨트롤러의 저장을 거쳐 `storePurchase` 권한이 생성되었고 첫 완료 동작에만 예외를 주입했다. `purchase_ack_failed`, `Vehicle pack unlocked.\nThe purchase could not be completed. Try again.`을 확인했다. 재시도 두 번째 완료가 성공하자 권한을 유지하고 오류가 사라졌다. 테스트 러너는 기대한 결함을 포착해 통과했고 제품 수락 결과는 FAIL이다. 이 시험으로 캡처의 원래 네이티브 예외 종류를 확정할 수는 없다.
- **StoreKit 2 거래 ID 경계값 재현** — 고정 플러그인의 `sk2_transaction_wrapper.dart` 137–160행은 `purchased` 상태의 ID 0을 `purchaseID=null`로 매핑한다. `app_store_purchase_details.dart` 102행은 이 경우에도 완료가 필요하다고 표시한다. `in_app_purchase_storekit_platform.dart` 235–247행의 `purchase.purchaseID!`는 네이티브 finish 호출 전에 예외를 던진다. 플러그인의 실제 옵서버와 완료 함수를 사용한 별도 호스트 테스트에서 이 순서와 `TypeError`를 확인했다. 캡처에서 받은 원래 ID는 확인되지 않았다. [경계값 테스트 로그](/private/tmp/timey-pre-release.scNBYo/pre-storekit-id-probe.log) `/private/tmp/timey-pre-release.scNBYo/pre-storekit-id-probe.log`.
- **이번 iPhone 최초 구매와 재실행** — 격리 앱을 재설치하고 미보유를 확인했다. 앞선 부정 케이스의 실패 주입을 명시적으로 해제하고 Ask to Buy를 껐다. 앱 UI에서 구매한 뒤 테스트 거래 ID 1 한 건 및 성공 문구만 확인했다. 앱 프로세스 종료 후 다시 실행한 Daily 설정에서 보유 문구와 재구매 버튼 미노출을 확인했다. SQLite 저장값은 `vehiclePackUnlocked=true`, `source=storePurchase`였다. 실제 Apple 계정으로 로그인하지 않았다. [독립 첫 구매 XCTest 로그](/private/tmp/timey-pre-store.grnqLv/pre-store-clean-checkout.log) `/private/tmp/timey-pre-store.grnqLv/pre-store-clean-checkout.log` · [권한 조회](/private/tmp/timey-pre-store.grnqLv/pre-store-clean-checkout-entitlement.log) `/private/tmp/timey-pre-store.grnqLv/pre-store-clean-checkout-entitlement.log`.
- **모드 간 보유 표시** — 같은 테스트 설치에서 추가 거래 없이 Mealtime 설정의 `Vehicle Pack unlocked. All vehicles are available.`을 확인했다. Daily는 구매 후 재실행 테스트에서 확인했다. 모드 홈에서의 실제 차량 선택과 전환은 이번 네이티브 시험 범위에 포함되지 않았다. [공유 보유 XCTest 로그](/private/tmp/timey-pre-store.grnqLv/pre-store-shared.log) `/private/tmp/timey-pre-store.grnqLv/pre-store-shared.log`.
- **확정 거절의 표시** — [기존 StoreKit 구성](ios/Runner/StoreKitConfiguration.storekit)을 사용하는 새 iPhone Simulator에서 `SKTestSession.setSimulatedError(.purchase(.purchaseNotAllowed), forAPI: .purchase)`로 로컬 거절을 주입했다. 거래 0건과 잠금 유지, `The store hasn’t confirmed this purchase yet.` 표시를 확인했다. `_buyVehiclePack`의 catch는 오류 종류를 구분하지 않고 미확인 상태를 유지한다. 거래가 없는 iOS 시도는 현재 복구 조회가 빈 목록이므로 독립적으로 종료시킬 근거를 얻지 못한다. 실제 장시간 관찰은 수행하지 않았으며 같은 프로세스 내 재구매·복원 가드가 유지될 수 있다는 결론은 소스 분석이다. [구매 요청 예외](lib/services/vehicle_pack_purchase_controller.dart#L451) · [구매 복구](lib/services/vehicle_pack_purchase_controller.dart#L254) · [시트 버튼 가드](lib/widgets/purchase/vehicle_pack_purchase_sheet.dart#L106)
- **Ask to Buy 거절 후 권한 활성화** — 격리 iPhone의 앱이 잠긴 상태에서 기존 SKU로 구매 요청을 시작했다. `askToBuyEnabled=true`일 때 앱에 대기 문구가 표시되고 잠금이 유지됐으며 `SKTestSession`에서 ID 0의 deferred 거래 1건을 확인했다. `declineAskToBuyTransaction(identifier:)` 호출 뒤 성공·실패 문구가 동시에 표시됐고, 테스트의 잠금 유지 assertion이 실패했다. 같은 Simulator의 SQLite를 읽기 전용으로 열어 `vehiclePackUnlocked=true` 및 `source=storePurchase`를 확인했다. 앱 코드상 이 출처는 `purchased` 분기를 거쳐야 저장된다. StoreKit 2 플러그인은 `Transaction.updates`의 `verified` 이벤트를 `purchased`로 보내며 해당 분기에 취소·철회 상태를 확인하는 조건이 없다(`InAppPurchasePlugin+StoreKit2.swift` 344–363행). 앱 재설치 후 반복 시도에서는 대기 상태에 도달하지 않아 거절 단계 자체를 반복 검증하지 못했다. 두 번째 시도의 권한은 잠긴 상태였다. 이번 XCTest는 플러그인 브리지의 원시 이벤트와 거래 검증 필드를 계측하지 않아 거절 거래가 앱에 도달한 정확한 네이티브 경로는 미확정이다. [구매 전달 분기](lib/services/vehicle_pack_purchase_controller.dart#L602) · [XCTest 로그](/private/tmp/timey-pre-store.grnqLv/pre-store-final.log) `/private/tmp/timey-pre-store.grnqLv/pre-store-final.log` · [권한 조회](/private/tmp/timey-pre-store.grnqLv/pre-store-after-decline-entitlement.log) `/private/tmp/timey-pre-store.grnqLv/pre-store-after-decline-entitlement.log`.
- **복원 네이티브 한계** — 신규 컨테이너에 재설치한 뒤 로컬 거래가 유지되어 있어야 한다는 테스트 전제가 충족되지 않았다. StoreKitTest에서 앱 외부 로컬 거래를 발급하는 재시도도 `notEntitled`에서 중단됐다. 앱 복원 실패 증거로 분류하지 않았다. [복원 준비 로그](/private/tmp/timey-pre-store.grnqLv/pre-store-restore-local.log) `/private/tmp/timey-pre-store.grnqLv/pre-store-restore-local.log`.
- **환경 범위** — Xcode StoreKit Testing은 로컬 상품·테스트 서명을 사용한다. Sandbox는 App Store Connect 상품과 App Store 인프라를 사용하며 테스트 결제는 청구되지 않는다. 앱의 완료 후 오류 처리 및 문구 분기는 환경 분기가 없어서 동일 조건이 Sandbox·Production에서도 발생할 수 있다. 발생 여부·빈도와 정확한 원래 네이티브 오류는 환경별 거래로 확인해야 한다. [Apple 환경 비교](https://developer.apple.com/documentation/storekit/testing-at-all-stages-of-development-with-xcode-and-the-sandbox) · [Apple 로컬 테스트](https://developer.apple.com/documentation/xcode/setting-up-storekit-testing-in-xcode)
- **추가 기술 위험** — 고정 StoreKit 2 플러그인의 `InAppPurchasePlugin+StoreKit2.swift` `finish(id:completion:)`(297–305행)는 `fetchTransaction(by:)`가 nil을 반환하거나 예외를 던지는 경우 completion 호출이 보장되지 않는다. 해당 코드 경로에 진입하면 앱 큐에서 완료 Future가 끝나지 않을 수 있다. 앱 성공+실패 메시지가 나타나는 throw 경로와 구분하며 이번 실행에서 이 플러그인 위험을 재현했다고 판정하지 않는다. 같은 플러그인 구매 호출은 동 파일 88–108행에서 결과를 스트림에 보내고 자체 예외를 호출자에 돌려준다. 복원은 262–293행의 `Transaction.currentEntitlements` 조회를 사용한다.

## 5. 통합 모드의 Debug / Profile / Release 구성

| 구성 | define 생략/false | `ENABLE_UNIFICATION_PREVIEW=true` | 근거 범위 |
| --- | --- | --- | --- |
| Debug | Splash → Daily 온보딩/이름 설정/Daily 홈 | 실제 SQLite 기반 `UnifiedModeShell` → 모드 선택 → 선택한 모드의 온보딩/홈 | 플래그 활성 부트스트랩 위젯 실행 및 소스 |
| Profile | Daily 경로 | Debug와 같은 통합 경로 | 소스, Profile 실행 NOT VERIFIED |
| Release | Daily 경로 | `kReleaseMode` 가드로 Daily 경로 | 소스 및 Release Archive 생성, 실기기 동작 NOT VERIFIED |

- 제품의 define 선언은 [app_feature_flags.dart 4–10행](lib/config/app_feature_flags.dart#L4)이다. 제품 소비자는 [main.dart 33–43행](lib/main.dart#L33), [app.dart 생성자 49행](lib/app.dart#L49), [84–90행](lib/app.dart#L84)의 가드와 [293–310행](lib/app.dart#L293)의 라우팅이다. 별도의 배포 통합 플래그나 Release 통합 진입점은 발견되지 않았다. 앞의 두 가드가 통합 셸을 차단하고, Daily 전환 헤더도 독립적으로 `!kReleaseMode`를 요구한다. [Daily 헤더](lib/screens/home_screen.dart#L791)
- 통합 셸은 선택 화면을 루트에 유지하고 모드 홈을 push 또는 replace 한다. 최근 모드를 영구 설정에 저장하는 경로는 확인되지 않았다. 현재 Preview 재실행 기본 정책은 모드 선택으로 돌아가되 공유 프로필·권한 및 모드별 설정을 불러오는 것이다. [통합 셸](lib/navigation/unified_mode_shell.dart#L32) · [모드 라우팅](lib/navigation/mode_navigation_controller.dart#L40) · [초기화](lib/shared/profile/shared_app_controller.dart#L83)
- 조사 범위의 모드 진입에는 `kDebugMode`나 `kProfileMode` 분기가 없다. `ALLOW_SHORT_TIMER`는 Mealtime Release에서 무시되고 5–60분을 유지한다. 가짜 `UnificationPreview`는 명시적 테스트 주입 경로다. `ENABLE_MOTIVATION_MEDIA`는 별도 기본 false 플래그이고 이번 제출 구성에 전달하지 않았다. 검토한 Release 진입점과 결제 경로에서 Debug 구매 우회 분기는 발견되지 않았다. [타이머 정책](lib/features/mealtime/config/meal_timer_policy.dart#L21) · [미디어 플래그](lib/config/app_feature_flags.dart#L12)
- Runner scheme의 Test/Run/Analyze는 Debug, Profile은 Profile, Archive는 Release다. 기존 미커밋 scheme 패치는 **Run**의 StoreKit 참조 경로를 `../../Runner/...`에서 `../Runner/...`로 바꾼다. Release Archive에 이 참조를 활성화하는 설정은 없다. Runner Target의 Profile/Release는 `Release.xcconfig`를 사용하고, Flutter가 생성한 `Generated.xcconfig`에서 Dart define과 빌드 번호를 전달한다. [scheme](ios/Runner.xcodeproj/xcshareddata/xcschemes/Runner.xcscheme#L43) · [target 설정](ios/Runner.xcodeproj/project.pbxproj#L403) · [Release xcconfig](ios/Flutter/Release.xcconfig)
- [프로젝트 제출 명령](docs/release_process.md#L19)은 `flutter build ipa --release`다. 이번 Archive 빌드에는 사용자 define이나 버전 override를 넣지 않았다. 생성된 설정은 `FLUTTER_TARGET=lib/main.dart`, 빌드 번호 2, Flutter SDK의 기본 define만 포함했다. [Flutter iOS 빌드 안내](https://docs.flutter.dev/deployment/ios) · [Flutter 빌드 모드](https://docs.flutter.dev/testing/build-modes)

## 6. Release 빌드와 실동작 매트릭스

- **PASS** — `flutter build ipa --release --no-codesign --no-pub`, Flutter 3.44.1/Dart 3.12.1, Xcode 27.2 기준. `Runner.xcarchive` 생성에 성공했다. 메타데이터는 `com.timeyrider.app`, `1.0.0 (2)`, 최소 iOS 15.0이다. `App.framework/App`은 iOS 기기 arm64 Mach-O이고, 앱 번들에서 `*.storekit`, `*.xctest`, Debug `kernel_blob.bin`이 발견되지 않았다. 이 실행은 서명·IPA 내보내기·설치·검증 서비스까지 진행하지 않았다.
- 아카이브 경로 `/private/tmp/timey-pre-release.scNBYo/build/ios/archive/Runner.xcarchive`. [Runner.xcarchive](/private/tmp/timey-pre-release.scNBYo/build/ios/archive/Runner.xcarchive)
- Flutter 자산 검증이 기본 Launch Image 경고를 출력했다. 1x·2x·3x 이미지 파일 모두 Flutter 템플릿의 대응 파일과 바이트가 같았다. Archive는 성공했으며 iOS 시작 화면 및 App Store 검증 결과는 실기기 수락에 남는다. [LaunchScreen.storyboard](ios/Runner/Base.lproj/LaunchScreen.storyboard#L19)

| Release 수락 항목 | 소스 / 빌드 증거 | 서명된 iOS Release 실동작 |
| --- | --- | --- |
| 신규 설치 온보딩 및 모드 선택 | **FAIL** · 신규 설치에는 Daily 온보딩/이름 설정 분기만 존재 | **NOT VERIFIED** |
| Daily 진입·홈 표시 | Daily 진입 소스 확인 | **NOT VERIFIED** |
| Mealtime 진입·홈 표시 | **FAIL** · 프로덕션 진입 경로 없음 | **NOT VERIFIED** |
| Daily ↔ Mealtime 양방향 전환 | **FAIL** · 통합 셸이 도달 불가하고 Daily 헤더도 제외 | **NOT VERIFIED** |
| Daily 타이머 시작·완료 | Daily 경로 존재 | **NOT VERIFIED** |
| Mealtime 타이머 시작·완료 | **FAIL** · 일반 Release에서 진입 불가 | **NOT VERIFIED** |
| 공유 라이더와 Vehicle Pack | **FAIL** · 두 모드 공용 상태가 Release 앱에서 연결되지 않음 | **NOT VERIFIED** |
| 재실행 모드 및 상태 정책 | 일반 Release에서 Daily 저장소 로드, 통합 재진입 도달 불가 | **NOT VERIFIED** |
| Debug 전용 UI·타이머 제한·결제 우회 미노출 | 가드·define·번들 점검 PASS 범위, 화면 검사 별도 | **NOT VERIFIED** |
| 다국어 다섯 언어 | 정적 감사 PASS, 지원 en/ko/ja/es/pt-BR 확인 | **NOT VERIFIED** |

## 7. 자동 검증

- 집중 Flutter 테스트 130건 PASS, opt-in 부트스트랩 1건 조건부 skip. 이어서 `flutter test --no-pub --dart-define=ENABLE_UNIFICATION_PREVIEW=true test/unification_preview_bootstrap_test.dart`로 skip된 1건을 별도 실행해 PASS를 확인했다. 범위는 IAP 어댑터·컨트롤러·시트, 앱 구매 복구·권한 저장, 공유 IAP·모드 탐색·라이더 접근성이다. 전체 테스트 스위트는 실행하지 않았다.
- 거래 완료 오류 위젯 재현 1건과 StoreKit 2 ID 경계값 테스트 1건 PASS(결함 검출). `flutter analyze --no-pub` PASS(이슈 0). `python3 tool/audit_unification_localizations.py` PASS(125개 번들, 3,845개 멤버).
- [자동 테스트 로그](/private/tmp/timey-pre-release.scNBYo/pre-tests.log) `/private/tmp/timey-pre-release.scNBYo/pre-tests.log` · [거래 완료 오류 재현 로그](/private/tmp/timey-pre-release.scNBYo/pre-ack-probe.log) `/private/tmp/timey-pre-release.scNBYo/pre-ack-probe.log` · [Release Archive 로그](/private/tmp/timey-pre-release.scNBYo/pre-release-build.log) `/private/tmp/timey-pre-release.scNBYo/pre-release-build.log`.

## 8. IAP 케이스별 결과

위젯·컨트롤러 열은 앱 로직을 실제 실행하고 스토어 이벤트만 대역으로 전달한 결과다. 기존 캡처의 PASS를 이번 StoreKit 실행의 PASS로 승계하지 않았다.

| 케이스 및 기대 결과 | Flutter 대역 실행 | 이번 로컬 StoreKit |
| --- | --- | --- |
| 최초 구매 성공 → 권한 저장 및 성공 문구만 표시 | **PASS** 정상 완료. **FAIL** 완료 예외 주입 시 두 문구 표시 | **PASS** SKU 거래 ID 1 한 건, 성공 문구만 표시 및 `storePurchase` 저장. ID 0의 거절 경로에서 발생한 이중 문구는 아래 대기 케이스의 **FAIL** |
| 구매 취소 → 신규 권한 미부여, 기존 권한 유지 | **PASS** 취소 및 처리 보호 분기. 소스상 취소 상태 변경은 권한을 덮어쓰지 않음 | **NOT VERIFIED** 결제 시트의 사용자 취소. **FAIL** 별도 Ask to Buy 거절 경로에서 권한 활성화 |
| 구매 실패 → 신규 권한 미부여, 기존 권한 유지 | **PASS** 실패 거래, 스토어 호출·복구·복원 오류의 권한 보존. **FAIL** 권한 저장 후 완료 예외의 UI | **PASS** `purchaseNotAllowed` 주입, 거래 0건·신규 권한 없음. **FAIL** 확정 거절을 미확인으로 표시하고 UI에 구매·복원 재진입을 열지 않음. 기존 보유 권한의 네이티브 실패 시나리오는 **NOT VERIFIED** |
| 결제 대기 → 미잠금, 추가 결제 방지 및 종료 후 해제 | **PASS** 대기/중복 가드 및 전환 경합 분기 | **PASS** 첫 실행의 대기 표시 및 잠금 유지. **FAIL** Ask to Buy 거절 후 두 문구 및 `storePurchase` 권한 저장. 반복 시도는 대기 진입 미확인 |
| 기존 보유 상품 재구매 → 결제창·추가 거래 없음 | **PASS** 보유 가드 및 재전달 중복 제거 | **PASS** 구매 후 재실행한 Daily 설정에서 구매 버튼이 사라졌고 거래는 1건 유지. 앱에 저장된 권한이 없는 스토어 보유 계정의 스토어 재구매 응답은 **NOT VERIFIED** |
| 구매 복원 → 권한 또는 정확한 미발견/미확인 상태 | **PASS** 복원 성공, 빈 결과, 시간 초과 및 기존 권한 보존 | **NOT VERIFIED** 재설치 후 로컬 거래 조회 0건. 별도의 외부 테스트 거래 발급 시도는 `notEntitled`로 앱 복원 버튼 단계에 도달하지 못함 |
| 앱 종료·재실행 → 권한 유지 | **PASS** 저장소 재로딩 및 오프라인 보유 복구 | **PASS** iPhone 앱 종료·재실행 후 보유 표시와 구매 버튼 미노출, SQLite `storePurchase` 유지 |
| 구매 완료 후 Daily ↔ Mealtime → 동일 권한 | **PASS** 공유 소유자·권한과 모드 간 전환 경합 | **PASS** 동일 거래 이후 Daily 및 Mealtime 설정에서 동일 보유 표시. 실제 두 홈 전환 직후 유료 라이더 선택은 **NOT VERIFIED** |
| 중복 요청·거래 이벤트 → 동일 거래 저장·완료 중복 방지 | **PASS** 동일 구매 이벤트, stream/retry 직렬화, 미확인 요청 가드 | **NOT VERIFIED** 네이티브 거래 중복 전달 또는 반복 탭 직접 유도 |
| Sandbox · Production | 해당 없음 | **NOT VERIFIED** App Store 서버 기반 거래 미실행 |

## 9. 문제별 심각도와 최소 수정안

| ID | 문제 | 심각도 / 출시 대응 | 승인 후 최소 변경 |
| --- | --- | --- | --- |
| REL-01 | 제출 구성이 실사용 통합 모드에 진입하지 못함 | **치명적 / 출시 차단** | 테스트 Preview 제한을 유지한다. 정상 배포 진입점에서 실제 `SharedAppController`·`UnifiedModeShell`을 부팅하도록 프로덕션 라우팅을 추가한다. Daily 전환 헤더는 실제 통합 경로 콜백으로 제어한다. 테스트용 주입과 기존 권한/프로필 이관 계약을 유지하고 플래그 없는 Release를 다시 빌드한다. |
| IAP-01 | 권한을 전달한 주문에 구매 실패 문구도 표시 | **높음 / 출시 차단** | 주문 결과·보유 권한과 거래 완료 재시도 상태를 분리한다. 저장 후 완료 예외에는 보유 권한과 재시도 정보를 유지하며 범용 구매 실패 문구를 붙이지 않는다. 승인 후 개인정보와 영수증을 제외한 플랫폼·상태·거래 ID 유무와 완료 단계의 오류 코드만 진단에 남겨 정확한 실패 원인을 확인하고, 실제 완료 재시도가 가능한 경로를 검증한다. 거래를 완료했다고 강제 기록하거나 권한 검증을 우회하지 않는다. |
| IAP-02 | 완료 대상이 조회되지 않으면 고정 StoreKit 2 플러그인의 완료 Future가 남을 수 있음 | **잠재 높음 / 단독 차단 여부 미확정** | 완료 예외와 미응답을 각각 재현한다. 확인되면 completion이 항상 끝나도록 보장하는 플러그인 변경을 검토한다. 앱 수준 제한을 추가하는 경우 네이티브 호출 중복 및 늦은 응답을 먼저 검증한다. |
| IAP-03 | 로컬 스토어의 확정 구매 거절에서 앱이 미확인 상태로 머무름 | **높음 / IAP 재검증 전 출시 차단** | 확정 거절 코드만 매핑해 현재 시도를 해제하고 실패 안내 및 재시도·복원 진입을 복구한다. 실제로 결과가 불명확한 네트워크·스트림 오류의 중복 구매 방어는 유지한다. |
| IAP-04 | Ask to Buy 로컬 거절 후 상품 권한이 지급되고 지속됨 | **치명적 / 출시 차단** | 거절 직전·직후 StoreKit 상태 및 브리지 이벤트를 포착해 플러그인의 분류를 검증한다. 실제 구매·복원 근거 및 취소·철회 처리의 계약을 어댑터에서 구분하고 잘못된 grant 전에 차단한다. 정상 거래 승인과 기존 보유 권한이 유지되는지 함께 재검증한다. |
| REL-02 | Flutter Archive 검사에서 기본 Launch Image 경고 | **낮음 / 현 증거로 단독 차단 아님** | 실제 시작 화면을 확인해 기본 자산이면 승인된 브랜드 자산으로 교체한 뒤 재검증한다. |

## 10. 실기기 수동 검증 체크리스트

1. 승인된 수정의 후보 SHA와 로컬 패치를 고정한다. 제출과 동일한 Release 구성 및 `lib/main.dart`로 개발 서명한 테스트용 빌드를 전용 iPhone·iPad에 설치한다. 프로젝트의 기존 ID·서명 정책을 따르고 Preview 및 단축 타이머 define 없이 실행한다. 신규 설치와 기존 Daily 데이터가 있는 테스트용 덮어 설치를 각각 사용한다.
2. 스플래시 이후 선택 화면과 각 모드 첫 진입 온보딩, Daily ↔ Mealtime 전환, 두 홈의 레이아웃을 확인한다. 한 모드에서 이름·사진·라이더를 변경하고 다른 모드에서 같은 값이 보이는지 확인한다. 각 모드에서 타이머의 시작, 완료, 결과 저장을 확인한다. 종료 후 재실행해 선택 화면/진행 세션 복구와 공유 상태 및 모드별 설정을 대조한다.
3. Xcode StoreKit 테스트 전용 구성으로 첫 구매, 사용자 취소, 실패, Ask to Buy 승인·거절, 복원, 두 번 탭, 백그라운드 복귀를 순차 실행한다. 최초 구매마다 새 테스트 거래 집합을 사용한다. 권한은 거래로만 얻고 읽기 전용으로 확인한다. 정상 성공은 성공 문구만 표시하고 거래는 완료되어야 한다. 실패·취소 후 정상 보유 권한을 유지하고 새 권한을 잘못 생성하지 않아야 한다.
4. Sandbox에서는 전용 계정과 개발 서명 Release를 사용하고 테스트 scheme의 StoreKit configuration을 끈다. 상품·가격이 표시되는지, 성공·실패·취소·복원 및 보유 상품 재진입이 기대대로인지 확인한다. 첫 구매 후 두 모드에서 유료 라이더를 선택하고 재실행한다. 별도 테스트 설치에서는 보유 계정의 복원으로 권한을 다시 확보한다. 기존 Daily 유료 권한의 덮어 설치는 이관 및 복원과 함께 확인한다. [Apple Sandbox 안내](https://developer.apple.com/documentation/storekit/testing-in-app-purchases-with-sandbox)
5. 시스템 앱 언어 en, ko, ja, es, pt-BR에서 모드 선택·홈·타이머·보호자 확인·결제 완료 문구를 확인한다. Debug Preview/단축 타이머/구매 우회 기능 미노출과 시작 화면을 확인한다. 기기·iOS·빌드 번호·설치 방식·거래 환경·상태 순서·화면·완료 결과를 남긴다. TestFlight 배포나 App Store Connect 업로드는 이 체크리스트의 일부가 아니다.

## 11. 기존 검증에 대한 영향 및 최종 판정

- [P8 Delta 검증](docs/P8_DELTA_VERIFICATION_REPORT_KO.md) 당시 오디오 차단 결론과 [P8 Delta 수정 보고서](docs/P8_DELTA_FIX_REPORT_KO.md)의 수정 후 자동 회귀 통과 범위를 구분한다. 이번 IAP·Release 조사로 오디오·성능·배포 권리 판정을 갱신하지 않았다.
- [Feature Freeze 초기 검증](docs/FEATURE_FREEZE_VERIFICATION_REPORT_KO.md)의 NO-GO와 [후속 수정 검증](docs/FEATURE_FREEZE_FIX_REPORT_KO.md)의 Freeze/실기기 진입 GO는 각 후보와 당시 범위에 대한 결과다. 당시에도 P8 전체 완료 및 CD-02/RC 생성은 NO-GO였다. 이번에 확인한 Release 라우팅과 결제 결과 표시 문제는 App Store 제출을 위한 별도의 차단 조건이다. 이전의 제한된 Preview/공유 IAP 회귀 통과는 해당 범위에 유효하다.
- **최종 App Store 제출 NO-GO**. REL-01 및 IAP-01·03·04를 승인 후 수정하고, Preview define 없는 동일 제출 명령의 Release Archive를 다시 만든 뒤 서명된 Release 실기기와 Sandbox 수락을 완료해야 한다.
- 종료 점검 결과 HEAD, staged/unstaged 바이너리 diff 및 이전 파일 status가 시작 시점과 일치했다. 추가된 프로젝트 파일은 이 보고서 한 개다. `git diff --check`는 통과했다.
