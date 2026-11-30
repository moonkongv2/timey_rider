// ignore_for_file: annotate_overrides

import '../text_sets.dart';

class JaModeTexts implements ModeTextSet {
  const JaModeTexts();

  String get mealtimeTitle => "食事の時間";
  String get dailyTitle => "毎日の活動";
  String get selectorTitle => "今日はどんな時間を\n一緒に過ごそう？";
  String get selectorSubtitle => "いつもの時間を、楽しいライドに。";
  String get selectorFootnote => "どちらのモードも、いつものライダーと。";
  String get mealtimeDescription => "食材を選んで、\n楽しくごはんを食べよう。";
  String get dailyDescription => "歯みがき、お片づけ、\n読書や遊びのおともに。";
  String get mealtimeAction => "食事の時間を始める";
  String get dailyAction => "毎日の活動を始める";
  String get mealtimeHeaderDescription => "食材を選んで、自分だけのコースへ。";
  String get dailyHeaderDescription => "歯みがきから読書まで、自分のペースで。";
  String get mealtimeBadge => "Yamyam";
  String get mealtimeBadgeSemantics => "ヤムヤム、Timey Riderの食事モード";
  String get timerHome => "ホームへ";
  String get timerHomeSemantics => "タイマーを取り消さずにホームへ戻る";
  String get wait => "少々お待ちください。";
  String get active => "進行中のタイマーがあります";
  String get review => "タイマー・結果を確認";
  String get openTimer => "タイマーを開く";
  String get openPausedTimer => "一時停止中のタイマーを開く";
  String get chooseSticker => "シールを選ぶ";
  String get timeIsUp => "時間になりました";
  String get replace => "取り消して新しく開始";
  String get stay => "ここにとどまる";
  String get arrived => "時間になりました。結果を確認してください。";
  String get mute => "アラームを止める";
  String get saveError => "保存できませんでした。もう一度お試しください。";
  String get sharedModesGuideTitle => "2つのモード、1つのTimey Rider";

  List<String> get sharedModesGuideItems => const [
    "ホームの2つのモードボタンで直接切り替えられます。切り替えてもタイマーや結果は取り消されません。",
    "両モードを通して、実行できるタイマーは1つです。新しく始める前に、進行中のタイマーや結果を確認してください。",
    "ライダーと車両パックは共通ですが、シール・記録・ごほうび目標はモードごとに管理します。購入と復元には保護者の確認が必要です。",
  ];

  List<String> get timerExitGuideItems => const [
    "タイマーの「ホームへ」を押すと、取り消さずに元のモードのホームに戻れます。",
    "実行中は時間が進み、一時停止中はそのまま止まります。共通のタイマー案内から開き直せます。",
    "保存できない場合はタイマー画面にとどまります。エラー案内から再試行してください。離れるだけでは未確認の結果を確認済みにしません。",
  ];

  String results(int count) => "未確認の結果 $count件";

  String switchTo(String mode) => "$modeに切り替え";

  String currentMode(String mode) => "現在のモード：$mode";

  String settingsTitle(String mode) => "$modeの設定";
}
