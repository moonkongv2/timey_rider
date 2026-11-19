// ignore_for_file: annotate_overrides

import '../text_sets.dart';

class JaCommonTexts implements CommonTextSet {
  const JaCommonTexts();

  String get appTitle => 'Timey Rider';
  String get apply => '適用';
  String get cancel => 'キャンセル';
  String get defaultChildName => 'ハル';
  String get complete => 'できた';
  String get finishPointSemanticLabel => 'ゴール地点';
  String get home => 'ホームへ';
  String get locked => 'ロック中';
  String get notYet => 'まだ';
  String get restartRide => 'もう一度';
  String get settings => '設定';
  String get start => 'スタート';
  String get saveFailureMessage => '記録を保存できませんでした。もう一度お試しください。';
  String get retry => '再試行';
}
