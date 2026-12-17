// ignore_for_file: annotate_overrides

import '../text_sets.dart';

class EnAvatarSetupTexts implements AvatarSetupTextSet {
  const EnAvatarSetupTexts();

  String get title => "Create Your Child's Rider";
  String get intro =>
      "Create a rider image for Timey Rider, then choose the finished image here.";
  String get selectedVehicleTitle => 'Selected vehicle';
  String get currentAvatarModeTitle => 'Rider image mode';
  String get defaultImageMode => 'Use default image';
  String get customAvatarMode => 'Use custom rider';
  String get copyPromptMessage =>
      'AI instructions copied. Paste them into your AI service.';
  String get avatarSaveFailureMessage => 'Could not save the rider image.';
  String get avatarSavedMessage => 'Rider saved.';
  String get defaultImageSavedMessage => 'Switched to the default image.';
  String get missingAvatarWarning =>
      'Rider image not found. Showing the default image instead.';
  String get vehicleSelectionTitle => 'Vehicle for this rider';
  String get vehicleSelectionSubtitle => 'AI instructions';
  String get compositePreviewTitle => 'Rider preview';
  String get compositePreviewSubtitle => 'Use this look for Timey Rider?';
  String get defaultPreviewTitle => 'Default image preview';
  String get useDefaultImageButton => 'Use default image';
  String get adjustmentTitle => 'Adjust rider position';
  String get faceSizeLabel => 'Face size';
  String get horizontalPositionLabel => 'Horizontal position';
  String get verticalPositionLabel => 'Vertical position';
  String get rotationLabel => 'Tilt';
  String get resetPositionButton => 'Reset position';
  String get confirmAvatarButton => 'Use this rider';
  String get guideTitle => 'Rider image guide';
  String get guideIntro =>
      'The app does not cut out faces itself. Prepare a rider image for the vehicle with one of the methods below.';
  String get promptCopyTitle => 'AI instructions for your rider (example)';
  String get promptHelperText =>
      'Copy the AI instructions for your chosen vehicle and paste them into your AI service.';
  String get promptGuideHint =>
      'Copy the AI instructions below and paste them into your AI service.';
  String get promptExpandLabel => 'Show AI instructions';
  String get promptCollapseLabel => 'Hide AI instructions';
  String get promptToggleSemanticLabel =>
      'Show or hide the AI instructions for your rider';
  String get copyPromptButton => 'Copy AI instructions';
  String get uploadTitle => 'Import rider image';
  String get uploadInstructions =>
      'Choose a square rider image made with a photo app or external AI service.\n'
      "It works best when your child's face is centered on a transparent background.";
  String get uploadingButton => 'Importing';
  String get reuploadButton => 'Choose again';
  String get uploadButton => 'Choose rider image';
  String get selectedImageFallback => 'Selected rider image';
  String get privacyNote =>
      "This app does not create AI images or upload your child's photo itself.\n"
      'Choose a finished rider image from this device. Timey Rider stores it locally and does not send it to a server.\n'
      'Check the photo and privacy policies before using an external service.';

  String get guidePopupTitle => "Create Your Child's Rider";
  String get guideReplayTooltip => 'View guide again';
  String get guidePopupMethodTitle => '📸 How to Prepare a Rider Image';
  String get guidePopupIntro =>
      "Turn your child's photo into a one-of-a-kind rider!\n\n"
      'Use only your child’s head, including their whole face and hair. Leave out the body and background. For best results, center the head in a square image and use a transparent background so it blends in with the vehicle.';
  String get guidePopupMethod1Title =>
      '1. Create an image with AI tools like ChatGPT (recommended)';
  String get guidePopupMethod1Body =>
      'New to photo editing? That’s okay!\n\n'
      'Try an AI service that edits images, like ChatGPT or Gemini. Timey Rider provides AI instructions (a prompt) for your chosen vehicle, so you don’t have to write your own.\n\n'
      '① Select “Use custom rider” and pick a vehicle. Open the “AI instructions for your rider (example)” card and tap “Copy AI instructions”.\n'
      '② Attach your child’s photo in the external AI service and paste the copied text to generate the image.\n'
      '③ Save the finished image. Back in Timey Rider, import it with “Choose rider image” or “Choose again”. Check “Rider preview” and tap “Use this rider”.';
  String get guidePopupMethod2Title => '2. Make it yourself on your phone';
  String get guidePopupMethod2Body =>
      'Use your phone’s photo editor to cut out your child’s head, keeping the whole face and hair, and remove the background. If possible, center the head in a square crop and save it with a transparent background.';
  String get guidePopupPrivacyTitle =>
      '🔒 Why doesn\'t the app process images automatically?';
  String get guidePopupPrivacyBody =>
      "The app imports a rider image that you prepare. It does not generate AI images or send photos to our servers.";
  String get guidePopupSafetyTitle =>
      "🛡️ Image storage and privacy";
  String get guidePopupSafetyBody =>
      "Selected rider images are stored in the app on your device and are not uploaded to our servers. System backups depend on your device settings. Before uploading a photo to an external AI service, check its privacy policy.";
  String get guidePopupConfirmButton => 'Confirm';
}
