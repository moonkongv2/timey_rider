// ignore_for_file: annotate_overrides

import '../text_sets.dart';

class JaAvatarSetupTexts implements AvatarSetupTextSet {
  const JaAvatarSetupTexts();

  String get title => 'お子さまのライダーを作る';
  String get intro => 'Timey Rider用のライダー画像を作り、完成した画像をここで選びます。';
  String get selectedVehicleTitle => '選択中ののりもの';
  String get currentAvatarModeTitle => 'ライダー画像モード';
  String get defaultImageMode => '標準画像を使う';
  String get customAvatarMode => 'カスタムライダーを使う';
  String get copyPromptMessage => 'AIへの依頼文をコピーしました。AIサービスに貼り付けて使えます。';
  String get avatarSaveFailureMessage => 'ライダー画像を保存できませんでした。';
  String get avatarSavedMessage => 'ライダーを保存しました。';
  String get defaultImageSavedMessage => '標準画像に切り替えました。';
  String get missingAvatarWarning => 'ライダー画像が見つかりません。標準画像を表示します。';
  String get vehicleSelectionTitle => 'このライダーののりもの';
  String get vehicleSelectionSubtitle => 'AIへの依頼文';
  String get compositePreviewTitle => 'ライダープレビュー';
  String get compositePreviewSubtitle => 'この見た目をTimey Riderで使いますか？';
  String get defaultPreviewTitle => '標準画像プレビュー';
  String get useDefaultImageButton => '標準画像を使う';
  String get adjustmentTitle => 'ライダー位置を調整';
  String get faceSizeLabel => '顔の大きさ';
  String get horizontalPositionLabel => '横位置';
  String get verticalPositionLabel => '縦位置';
  String get rotationLabel => '傾き';
  String get resetPositionButton => '位置をリセット';
  String get confirmAvatarButton => 'このライダーを使う';
  String get guideTitle => 'ライダー画像ガイド';
  String get guideIntro =>
      'このアプリ内では顔の切り抜きは行いません。下の方法で、のりものに合わせるライダー画像を準備してください。';
  String get promptCopyTitle => 'ライダー画像を作るAIへの依頼文（例）';
  String get promptHelperText => '選んだのりものに合わせたAIへの依頼文をコピーし、AIサービスに貼り付けてください。';
  String get promptGuideHint => '下のAIへの依頼文をコピーして、AIサービスに貼り付けてください。';
  String get promptExpandLabel => 'AIへの依頼文を表示';
  String get promptCollapseLabel => 'AIへの依頼文を閉じる';
  String get promptToggleSemanticLabel => 'ライダー画像を作るAIへの依頼文を開閉';
  String get copyPromptButton => 'AIへの依頼文をコピー';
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

  String get guidePopupTitle => 'お子さまのライダーを作る';
  String get guideReplayTooltip => 'ガイドをもう一度見る';
  String get guidePopupMethodTitle => '📸 ライダー画像の準備方法';
  String get guidePopupIntro =>
      'お子さまの写真で、世界にひとつだけのライダーを作ってみましょう！\n\n'
      '背景と体を取り除き、顔と髪全体が入った頭の部分だけを使ってください。正方形の画像の中央に頭を配置するのがおすすめです。背景が透明だと、のりものに自然になじみます。';
  String get guidePopupMethod1Title => '1. ChatGPTなどのAIで画像を作る（おすすめ）';
  String get guidePopupMethod1Body =>
      '写真の編集に慣れていなくても大丈夫です！\n\n'
      'ChatGPTやGeminiなど、画像を編集できるAIサービスを使ってみましょう。Timey Riderが選んだのりものに合わせたAIへの依頼文（プロンプト）を用意するので、自分で書く必要はありません。\n\n'
      '①「カスタムライダーを使う」を選び、のりものを選びます。「ライダー画像を作るAIへの依頼文（例）」のカードを開き、「AIへの依頼文をコピー」を押します。\n'
      '② 外部AIサービスにお子さまの写真を添付し、コピーした文章を貼り付けて画像を作ります。\n'
      '③ 完成した画像を保存し、Timey Riderで「ライダー画像を選ぶ」（または「もう一度選ぶ」）から取り込みます。「ライダープレビュー」を確認し、「このライダーを使う」を押します。';
  String get guidePopupMethod2Title => '2. スマートフォンで自分で作る';
  String get guidePopupMethod2Body =>
      'スマートフォンの写真編集機能で、顔と髪全体が入るように頭だけを切り抜き、背景を削除します。できれば頭を中央にして正方形に切り取り、背景を透明にして保存してください。';
  String get guidePopupPrivacyTitle => '🔒 なぜアプリ内で自動処理しないのですか？';
  String get guidePopupPrivacyBody =>
      "このアプリは保護者が用意したライダー画像を取り込みます。AI画像の生成や当社サーバーへの写真の送信は行いません。";
  String get guidePopupSafetyTitle =>
      "🛡️ 画像の保存とプライバシー";
  String get guidePopupSafetyBody =>
      "選択した画像は端末内のアプリ領域に保存され、当社サーバーにはアップロードされません。システムバックアップは端末の設定によります。外部のAIサービスに写真をアップロードする前に、そのサービスのプライバシーポリシーをご確認ください。";
  String get guidePopupConfirmButton => '確認';
}
