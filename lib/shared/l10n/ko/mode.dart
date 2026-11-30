// ignore_for_file: annotate_overrides

import '../text_sets.dart';

class KoModeTexts implements ModeTextSet {
  const KoModeTexts();

  String get mealtimeTitle => "식사 시간";
  String get dailyTitle => "일상 활동";
  String get selectorTitle => "오늘은 어떤 시간을\n함께할까요?";
  String get selectorSubtitle => "작은 일상도, 즐거운 한 번의 라이딩으로.";
  String get selectorFootnote => "어떤 모드든, 나의 라이더와 함께해요.";
  String get mealtimeDescription => "식재료를 고르고\n즐겁게 식사해요.";
  String get dailyDescription => "양치, 정리, 독서와 놀이를\n함께해요.";
  String get mealtimeAction => "식사 시간 시작하기";
  String get dailyAction => "일상 활동 시작하기";
  String get mealtimeHeaderDescription => "식재료를 고르고 나만의 코스를 달려요.";
  String get dailyHeaderDescription => "양치부터 독서까지, 나만의 속도로.";
  String get mealtimeBadge => "냠냠 · Yamyam";
  String get mealtimeBadgeSemantics => "냠냠, Timey Rider의 식사 모드";
  String get timerHome => "홈으로";
  String get timerHomeSemantics => "타이머를 취소하지 않고 홈으로";
  String get wait => "잠시만 기다려 주세요.";
  String get active => "진행 중인 타이머가 있어요";
  String get review => "타이머 · 결과 확인";
  String get openTimer => "타이머 열기";
  String get openPausedTimer => "일시정지한 타이머 열기";
  String get chooseSticker => "스티커 선택하기";
  String get timeIsUp => "시간이 끝났어요";
  String get replace => "기존 타이머 취소 후 새로 시작";
  String get stay => "여기에 머무르기";
  String get arrived => "시간이 끝났어요. 결과를 확인해 주세요.";
  String get mute => "알람 끄기";
  String get saveError => "저장하지 못했어요. 다시 시도해 주세요.";
  String get sharedModesGuideTitle => "두 모드, 하나의 Timey Rider";

  List<String> get sharedModesGuideItems => const [
    "홈의 두 모드 버튼으로 바로 전환할 수 있어요. 전환해도 타이머나 결과가 취소되지 않아요.",
    "타이머는 두 모드를 통틀어 하나만 실행돼요. 새 타이머를 시작할 때 진행 중인 타이머나 결과를 먼저 확인해 주세요.",
    "라이더와 차량팩은 함께 사용하지만 스티커, 기록, 보상 목표는 모드별로 관리해요. 차량팩 구매와 복원은 보호자 확인 후 이용해요.",
  ];

  List<String> get timerExitGuideItems => const [
    "타이머에서 “홈으로”를 누르면 취소하지 않고 원래 모드의 홈으로 돌아가요.",
    "실행 중인 시간은 계속 흐르고 일시정지한 타이머는 멈춘 상태를 유지해요. 공용 타이머 안내에서 다시 열 수 있어요.",
    "저장하지 못하면 타이머 화면에 머물러요. 오류 안내에서 다시 시도해 주세요. 결과를 확인하지 않고 나가도 자동으로 확인 처리하지 않아요.",
  ];

  String results(int count) => "확인할 결과 $count개";

  String switchTo(String mode) => "$mode 모드로 전환";

  String currentMode(String mode) => "현재 모드: $mode";

  String settingsTitle(String mode) => "$mode 설정";
}
