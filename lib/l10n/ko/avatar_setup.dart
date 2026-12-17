// ignore_for_file: annotate_overrides

import '../text_sets.dart';

class AvatarSetupTexts implements AvatarSetupTextSet {
  const AvatarSetupTexts();

  String get title => '우리 아이 라이더 만들기';
  String get intro => 'Timey Rider에 사용할 아이 라이더 이미지를 만든 뒤 선택해 주세요.';
  String get selectedVehicleTitle => '현재 선택한 차량';
  String get currentAvatarModeTitle => '현재 라이더 모드';
  String get defaultImageMode => '기본 이미지 사용';
  String get customAvatarMode => '직접 만든 라이더 사용';
  String get copyPromptMessage => 'AI 요청 문구를 복사했어요. 외부 AI 서비스에 붙여넣어 주세요.';
  String get avatarSaveFailureMessage => '라이더 이미지를 저장하지 못했어요.';
  String get avatarSavedMessage => '라이더를 저장했어요.';
  String get defaultImageSavedMessage => '기본 이미지로 변경했어요.';
  String get missingAvatarWarning => '라이더 이미지를 찾을 수 없어 기본 이미지로 보여드려요.';
  String get vehicleSelectionTitle => '라이더를 태울 차량';
  String get vehicleSelectionSubtitle => 'AI 요청 문구';
  String get compositePreviewTitle => '합성 미리보기';
  String get compositePreviewSubtitle => '이 모습으로 Timey Rider를 탈까요?';
  String get defaultPreviewTitle => '기본 이미지 미리보기';
  String get useDefaultImageButton => '기본 이미지로 사용하기';
  String get adjustmentTitle => '라이더 위치 조정';
  String get faceSizeLabel => '얼굴 크기';
  String get horizontalPositionLabel => '좌우 위치';
  String get verticalPositionLabel => '위아래 위치';
  String get rotationLabel => '기울기';
  String get resetPositionButton => '위치 초기화';
  String get confirmAvatarButton => '이 라이더로 사용하기';
  String get guideTitle => '라이더 이미지 만들기 가이드';
  String get guideIntro =>
      '앱에서 직접 얼굴을 오려내지는 않으니, 아래 방법 중 하나로 차량에 넣을 라이더 이미지를 준비해 주세요.';
  String get promptCopyTitle => '라이더 이미지용 AI 요청 문구 (예시)';
  String get promptHelperText =>
      '선택한 차량에 맞춘 아래 AI 요청 문구를 복사해 AI 서비스에 붙여넣어 주세요.';
  String get promptGuideHint => '아래 AI 요청 문구를 복사해 AI 서비스에 붙여넣어 보세요.';
  String get promptExpandLabel => 'AI 요청 문구 열기';
  String get promptCollapseLabel => 'AI 요청 문구 접기';
  String get promptToggleSemanticLabel => '라이더 이미지용 AI 요청 문구 열고 닫기';
  String get copyPromptButton => 'AI 요청 문구 복사';
  String get uploadTitle => '라이더 이미지 가져오기';
  String get uploadInstructions =>
      '사진 앱이나 외부 AI 서비스에서 만든 정사각형 라이더 이미지를 선택해 주세요.\n'
      '아이 얼굴이 중앙에 있고 투명 배경이면 가장 자연스러워요.';
  String get uploadingButton => '가져오는 중';
  String get reuploadButton => '다시 선택';
  String get uploadButton => '라이더 이미지 선택';
  String get selectedImageFallback => '선택한 라이더 이미지';
  String get privacyNote =>
      '앱이 직접 AI 이미지를 만들거나 아이 사진을 업로드하지는 않아요.\n'
      '이 기기에서 완성된 라이더 이미지를 선택하면 Timey Rider가 로컬에만 저장하고 서버로 보내지 않아요.\n'
      '외부 서비스 이용 전 사진/개인정보 처리 방침을 확인해 주세요.';

  String get guidePopupTitle => '우리 아이 라이더 만들기 안내';
  String get guideReplayTooltip => '안내 다시 보기';
  String get guidePopupMethodTitle => '📸 라이더 이미지 준비 방법';
  String get guidePopupIntro =>
      '아이의 사진으로 나만의 특별한 라이더를 만들어 보세요!\n\n'
      '배경과 몸통을 빼고 얼굴과 머리카락이 모두 들어간 머리 부분만 사용해 주세요. 정사각형 이미지의 중앙에 머리를 배치하는 것을 권장해요. 배경이 투명하면 차량과 더 자연스럽게 어우러져요.';
  String get guidePopupMethod1Title => '1. ChatGPT 등 AI로 이미지 만들기 (추천)';
  String get guidePopupMethod1Body =>
      '사진 편집이 익숙하지 않아도 괜찮아요!\n\n'
      'ChatGPT, Gemini 등 이미지 편집이 가능한 AI 서비스를 써 보세요. Timey Rider에서 선택한 차량에 맞는 AI 요청 문구(프롬프트)를 제공해요. 직접 작성할 필요 없어요.\n\n'
      '① ‘직접 만든 라이더 사용’을 선택하고 차량을 골라 주세요. ‘라이더 이미지용 AI 요청 문구 (예시)’ 카드를 펼쳐 ‘AI 요청 문구 복사’를 눌러요.\n'
      '② 외부 AI 서비스에 아이 사진을 첨부하고 복사한 문구를 붙여넣어 이미지를 만들어요.\n'
      '③ 완성된 이미지를 저장하고 Timey Rider에서 ‘라이더 이미지 선택’(또는 ‘다시 선택’)으로 가져와요. ‘합성 미리보기’를 확인한 뒤 ‘이 라이더로 사용하기’를 눌러요.';
  String get guidePopupMethod2Title => '2. 스마트폰으로 직접 만들기';
  String get guidePopupMethod2Body =>
      '스마트폰의 사진 편집 기능으로 얼굴과 머리카락이 모두 들어가게 머리만 오려내고 배경을 지워 보세요. 가능하면 머리가 중앙에 오도록 정사각형으로 자르고, 배경을 투명하게 저장해 주세요.';
  String get guidePopupPrivacyTitle => '🔒 왜 앱에서 자동으로 이미지를 처리하지 않나요?';
  String get guidePopupPrivacyBody =>
      "앱은 보호자가 준비한 라이더 이미지를 가져오는 방식입니다. AI 이미지를 직접 생성하거나 사진을 저희 서버로 전송하지 않습니다.";
  String get guidePopupSafetyTitle =>
      "🛡️ 이미지 저장과 개인정보";
  String get guidePopupSafetyBody =>
      "선택한 라이더 이미지는 기기의 앱 저장 공간에 보관되며 저희 서버로 업로드되지 않습니다. 시스템 백업 여부는 기기 설정에 따라 달라집니다. 외부 AI 서비스에 사진을 올리기 전에 해당 서비스의 개인정보 처리방침을 확인해 주세요.";
  String get guidePopupConfirmButton => '확인';
}
