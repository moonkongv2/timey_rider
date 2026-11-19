// ignore_for_file: annotate_overrides

import '../text_sets.dart';

class JaAvatarSetupTexts implements AvatarSetupTextSet {
  const JaAvatarSetupTexts();

  String get title => 'お子さまのライダーを作る';
  String get intro => 'Timey Rider用のライダー画像を作り、完成した画像をここで選びます。';
  String get selectedVehicleTitle => '現在選んでいるのりもの';
  String get currentAvatarModeTitle => '現在のライダーモード';
  String get defaultImageMode => '標準画像を使う';
  String get customAvatarMode => '作成したライダーを使う';
  String get copyPromptMessage => 'プロンプトをコピーしました。外部AIサービスに貼り付けて使ってください。';
  String get avatarSaveFailureMessage => 'ライダー画像を保存できませんでした。';
  String get avatarSavedMessage => 'ライダーを保存しました。';
  String get defaultImageSavedMessage => '標準画像に切り替えました。';
  String get missingAvatarWarning => 'ライダー画像が見つからないため、標準画像を表示します。';
  String get vehicleSelectionTitle => 'ライダーを乗せるのりもの';
  String get vehicleSelectionSubtitle => 'プロンプトの基準';
  String get compositePreviewTitle => '合成プレビュー';
  String get compositePreviewSubtitle => 'この見た目をTimey Riderで使いますか？';
  String get defaultPreviewTitle => '標準画像プレビュー';
  String get useDefaultImageButton => '標準画像を使う';
  String get adjustmentTitle => 'ライダーの位置調整';
  String get faceSizeLabel => '顔の大きさ';
  String get horizontalPositionLabel => '左右の位置';
  String get verticalPositionLabel => '上下の位置';
  String get rotationLabel => '傾き';
  String get resetPositionButton => '位置をリセット';
  String get confirmAvatarButton => 'このライダーを使う';
  String get guideTitle => 'ライダー画像の作り方';
  String get guideIntro => 'アプリ内で顔を自動切り抜きしないため、下の方法でのりものに入れるライダー画像を準備してください。';
  String get promptCopyTitle => 'ライダー画像プロンプト（例）';
  String get promptHelperText =>
      'AIサービスで作る場合は、選んだのりものに合わせた下のプロンプトをコピーして貼り付けてください。';
  String get promptGuideHint => '下の例プロンプトをコピーし、AIサービスに貼り付けて使えます。';
  String get promptExpandLabel => 'プロンプトを開く';
  String get promptCollapseLabel => 'プロンプトを閉じる';
  String get promptToggleSemanticLabel => 'ライダー画像プロンプトを開閉';
  String get copyPromptButton => 'プロンプトをコピー';
  String get uploadTitle => 'ライダー画像を取り込む';
  String get uploadInstructions =>
      '写真アプリや外部AIサービスで作った正方形のライダー画像を選んでください。\n'
      "お子さまの顔が透明背景の中央にある画像が最もきれいに合います。";
  String get uploadingButton => '取り込み中';
  String get reuploadButton => 'もう一度選ぶ';
  String get uploadButton => 'ライダー画像を選ぶ';
  String get selectedImageFallback => '選択したライダー画像';
  String get privacyNote =>
      "このアプリ自体はAI画像を作成せず、お子さまの写真をアップロードしません。\n"
      'この端末にある完成済みのライダー画像を選んでください。Timey Riderは画像を端末内に保存し、サーバーへ送信しません。\n'
      '外部サービスを使う前に、写真とプライバシーの扱いを確認してください。';

  String get guidePopupTitle => 'お子さまのライダー作成ガイド';
  String get guideReplayTooltip => 'ガイドをもう一度見る';
  String get guidePopupMethodTitle => '📸 ライダー画像の準備方法';
  String get guidePopupMethodIntro =>
      'アプリ内には顔だけを切り抜く機能がありません。例のように、のりものに入れやすいお子さまの顔画像を準備してください。';
  String get guidePopupMethod1Title => '1. スマートフォンの写真アプリを使う';
  String get guidePopupMethod1Body =>
      'GalaxyやiPhoneの写真アプリにある被写体切り抜き/背景削除機能で、お子さまの顔部分だけを正方形に近い形で保存してください。';
  String get guidePopupMethod2Title => '2. AIサービスを使う';
  String get guidePopupMethod2Body => '外部AIサービスで作成した正方形のライダー画像を選んでください。';
  String get guidePopupPrivacyTitle => '🔒 なぜアプリ内で自動処理しないのですか？';
  String get guidePopupPrivacyBody =>
      "このアプリは保護者が用意したライダー画像を取り込みます。AI画像の生成や当社サーバーへの写真の送信は行いません。";
  String get guidePopupSafetyTitle => "🛡️ 画像の保存とプライバシー";
  String get guidePopupSafetyBody =>
      "選択した画像は端末内のアプリ領域に保存され、当社サーバーにはアップロードされません。システムバックアップは端末の設定によります。外部サービスに写真を提供する前に、そのプライバシーポリシーをご確認ください。";
  String get guidePopupConfirmButton => '確認';
}
