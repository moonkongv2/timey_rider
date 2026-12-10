// ignore_for_file: annotate_overrides

import '../text_sets.dart';

class HomeTexts implements HomeTextSet {
  const HomeTexts();

  String get subtitle => '오늘도 냠냠 코스를 달려볼까?';
  String get heroMissionSubtitle => '라이더가 맛있는 완주를 기다리고 있어요';
  String get todayVehicleTitle => '오늘의 빠방';
  String get morningCourse => '15분 코스';
  String get morningCourseSubtitle => '가볍게 워밍업';
  String get slowCourse => '35분 코스';
  String get slowCourseSubtitle => '천천히 완주하기';
  String get quickCourseTitle => '다른 코스';
  String get customStartButton => '직접 설정으로 출발';
  String get customSheetTitle => '직접 설정';
  String get mealSummaryLabel => '식사';
  String get stickerKindSummaryLabel => '차량 종류';
  String get stickerSummaryLabel => '차량 스티커';
  String get openStickerCollection => '차량 스티커 보관함 보기';
  String get avatarCtaSubtitle => '아이 얼굴을 빠방에 태워보세요.';
  String get avatarCtaButton => '만들기';
  String get avatarCtaEditButton => '편집';
  String get avatarCtaCreateSemantics => '라이더 만들기';
  String get avatarCtaEditSemantics => '라이더 편집';
  String get avatarInlineDefaultState => '기본 얼굴 사용 중';
  String get avatarInlineCustomState => '아이 얼굴 탑승 중';
  String get activeTimerTitle => '진행 중인 식사 타이머';
  String get activeTimerResumeButton => '이어가기';
  String get activeTimerKeepButton => '타이머 유지';
  String get activeTimerCancelButton => '취소하기';
  String get activeTimerCancelDialogTitle => '진행 중인 타이머를 취소할까요?';
  String get activeTimerCancelDialogMessage => '취소하면 이 식사 타이머는 기록에 남지 않아요.';
  String get activeTimerNewTimerDialogTitle => '진행 중인 타이머가 있어요';
  String get activeTimerNewTimerDialogMessage => '새 타이머를 시작하면 진행 중인 타이머는 취소돼요.';
  String get activeTimerStartNewButton => '새로 시작';
  String get activeTimerArrivedSubtitle => '식사 시간이 끝났어요';

  String recentCustomMinutes(int minutes) => '최근 $minutes분';
  String minuteLabel(int minutes) => '$minutes분';
  String activeTimerSubtitle(String remainingTime) => '남은 시간 $remainingTime';
  String defaultTimerStartLabel(int minutes) => '$minutes분 보통 코스 출발';
  String alternateCourse(int minutes) => '$minutes분 코스';
  String heroMissionTitle(String childName) =>
      '${_casualKoreanName(childName)}의 냠냠 미션';
  String alternateCourseSubtitle(int minutes) {
    return switch (minutes) {
      15 => '가볍게 워밍업',
      25 => '기본 리듬으로 완주',
      35 => '천천히 완주하기',
      _ => '$minutes분으로 달리기',
    };
  }

  String progressTitle(String childName) =>
      '${_casualKoreanName(childName)}의 냠냠 기록';
  String mealCount(int count) => '$count번';
  String stickerKindCount(int count) => '$count개';
  String stickerCount(int count) => '$count장';
}

String _casualKoreanName(String name) {
  if (name.isEmpty || !_hasFinalConsonant(name)) {
    return name;
  }
  return '$name이';
}

bool _hasFinalConsonant(String value) {
  final codeUnit = value.codeUnitAt(value.length - 1);
  const hangulStart = 0xAC00;
  const hangulEnd = 0xD7A3;
  if (codeUnit < hangulStart || codeUnit > hangulEnd) {
    return false;
  }
  return (codeUnit - hangulStart) % 28 != 0;
}
