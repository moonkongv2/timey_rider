import 'package:flutter/foundation.dart';

import '../models/activity_completion_status.dart';

abstract interface class CommonTextSet {
  String get appTitle;
  String get apply;
  String get cancel;
  String get defaultChildName;
  String get complete;
  String get finishPointSemanticLabel;
  String get home;
  String get locked;
  String get notYet;
  String get saveFailureMessage;
  String get retry;
  String get settings;
  String get start;
}

abstract interface class PurchaseTextSet {
  String get vehiclePackInfoTitle;
  String vehiclePackInfoSubtitle(String vehicleLabel);
  String get vehiclePackInfoUnlockAllMessage;
  String get vehiclePackInfoGuardianNote;
  String get vehiclePackInfoContinueButton;
  String get vehiclePackInfoCloseButton;
  String get parentGateTitle;
  String get parentGateSubtitle;
  String parentGateQuestion(int left, int right);
  String get parentGateAnswerLabel;
  String get parentGateContinueButton;
  String get parentGateErrorMessage;
  String get vehiclePackPurchaseTitle;
  String get vehiclePackPurchaseSubtitle;
  String get vehiclePackPurchaseLoadingMessage;
  String get vehiclePackPurchaseUnavailableMessage;
  String get vehiclePackPurchaseButton;
  String get vehiclePackRestoreButton;
  String get vehiclePackPurchaseInProgressMessage;
  String get vehiclePackPendingMessage;
  String get vehiclePackPurchaseUnconfirmedMessage;
  String get vehiclePackRestoringMessage;
  String get vehiclePackRestoreUnconfirmedMessage;
  String get vehiclePackRestoreNotFoundMessage;
  String get vehiclePackCompletionRetryMessage;
  String get vehiclePackDeliveryRetryMessage;
  String get vehiclePackRestoreFailedMessage;
  String get vehiclePackPurchasedMessage;
  String get vehiclePackRestoredMessage;
  String get vehiclePackCanceledMessage;
  String get vehiclePackErrorMessage;
  String vehiclePackPriceLabel(String price);
}

@immutable
class OnboardingCardText {
  const OnboardingCardText({
    required this.title,
    required this.body,
    required this.note,
    required this.ctaLabel,
  });

  final String title;
  final String body;
  final String note;
  final String ctaLabel;
}

abstract interface class OnboardingTextSet {
  String get skipButton;
  String pageIndicatorLabel(int currentPage, int totalPages);
  List<OnboardingCardText> get cards;
}

abstract interface class HomeTextSet {
  String get subtitle;
  String dailyActivitiesTitle(String childName);
  String get heroMissionTitle;
  String get heroMissionSubtitle;
  String get todayVehicleTitle;
  String get vehiclePickerTitle;
  String get vehicleChangeButton;
  String get morningCourse;
  String get morningCourseSubtitle;
  String get slowCourse;
  String get slowCourseSubtitle;
  String get quickCourseTitle;
  String get activityQuickStartTitle;
  String get customStartButton;
  String get customSheetTitle;
  String get customTimerTitle;
  String get timerBuilderButton;
  String get timerBuilderSubtitle;
  String get timerBuilderSheetTitle;
  String get timerBuilderActivityStepTitle;
  String get timerBuilderMarkerStepTitle;
  String get timerBuilderAutomaticMarkerOption;
  String get timerBuilderManualMarkerOption;
  String get timerBuilderRecentPresetTitle;
  String get timerBuilderRecentPresetApplyButton;
  String get timerBuilderSavedPresetTitle;
  String get timerBuilderSavePresetButton;
  String get timerBuilderSavedPresetMessage;
  String get timerBuilderSavedPresetFullMessage;
  String get timerBuilderSavedPresetLimitHint;
  String get timerBuilderDeletePresetTooltip;
  String get timerBuilderFavoritePresetTooltip;
  String get timerBuilderUnfavoritePresetTooltip;
  String get timerBuilderFavoritePresetLimitMessage;
  String get timerBuilderCustomNameDialogTitle;
  String get timerBuilderCustomNameFieldLabel;
  String get timerBuilderUseOtherNameButton;
  String get timerBuilderTimeStepTitle;
  String get timerBuilderStartButton;
  String get timerBuilderSelectedMarkerEmpty;
  String get activitySummaryLabel;
  String get stickerKindSummaryLabel;
  String get stickerSummaryLabel;
  String get noActivityHistory;
  String get openStickerCollection;
  String get avatarCtaSubtitle;
  String get avatarCtaButton;
  String get avatarCtaEditButton;
  String get avatarCtaCreateSemantics;
  String get avatarCtaEditSemantics;
  String get avatarInlineDefaultState;
  String get avatarInlineCustomState;
  String get activeTimerTitle;
  String get activeTimerResumeButton;
  String get activeTimerKeepButton;
  String get activeTimerCancelButton;
  String get activeTimerCancelDialogTitle;
  String get activeTimerCancelDialogMessage;
  String get activeTimerNewTimerDialogTitle;
  String get activeTimerNewTimerDialogMessage;
  String get activeTimerStartNewButton;
  String get activeTimerArrivedSubtitle;

  String recentCustomMinutes(int minutes);
  String minuteLabel(int minutes);
  String timerBuilderSavedPresetCount(int count, int maxCount);
  String activeTimerSubtitle(String remainingTime);
  String normalCourse(int minutes);
  String alternateCourse(int minutes);
  String alternateCourseSubtitle(int minutes);
  String progressTitle(String childName);
  String activityCount(int count);
  String stickerKindCount(int count);
  String stickerCount(int count);
  String recentActivitySummary(
    String actualDuration,
    ActivityCompletionStatus completionStatus,
  );
}

abstract interface class AvatarSetupTextSet {
  String get title;
  String get intro;
  String get selectedVehicleTitle;
  String get currentAvatarModeTitle;
  String get defaultImageMode;
  String get customAvatarMode;
  String get copyPromptMessage;
  String get avatarSaveFailureMessage;
  String get avatarSavedMessage;
  String get defaultImageSavedMessage;
  String get missingAvatarWarning;
  String get vehicleSelectionTitle;
  String get compositePreviewTitle;
  String get compositePreviewSubtitle;
  String get defaultPreviewTitle;
  String get useDefaultImageButton;
  String get adjustmentTitle;
  String get faceSizeLabel;
  String get horizontalPositionLabel;
  String get verticalPositionLabel;
  String get rotationLabel;
  String get resetPositionButton;
  String get confirmAvatarButton;
  String get guideTitle;
  String get guideIntro;
  String get promptCopyTitle;
  String get promptHelperText;
  String get promptGuideHint;
  String get promptExpandLabel;
  String get promptCollapseLabel;
  String get promptToggleSemanticLabel;
  String get copyPromptButton;
  String get uploadTitle;
  String get uploadInstructions;
  String get uploadingButton;
  String get reuploadButton;
  String get uploadButton;
  String get selectedImageFallback;
  String get privacyNote;

  String get guidePopupTitle;
  String get guideReplayTooltip;
  String get guidePopupMethodTitle;
  String get guidePopupIntro;
  String get guidePopupMethod1Title;
  String get guidePopupMethod1Body;
  String get guidePopupMethod2Title;
  String get guidePopupMethod2Body;
  String get guidePopupPrivacyTitle;
  String get guidePopupPrivacyBody;
  String get guidePopupSafetyTitle;
  String get guidePopupSafetyBody;
  String get guidePopupConfirmButton;
}

abstract interface class ActivityHistoryTextSet {
  String get title;
  String get emptyTitle;
  String get emptyBody;
  String get helpTitle;
  List<String> get helpBulletItems;
  String get targetTimeLabel;
  String get actualTimeLabel;
  String get overrunTimeLabel;
  String get rewardLabel;
  String get noRewardLabel;
  String get selectedMarkerLabel;
  String get deleteRecordLabel;
  String get deleteRecordDialogTitle;
  String get deleteRecordDialogBody;
  String get deleteRecordConfirmLabel;
  String get deleteRecordSuccessMessage;
  String get deleteLinkedRewardsLabel;
  String get deleteLinkedRewardsBody;
  String get deleteRecordOnlyLabel;
  String get deleteWithRewardsLabel;
  String get loadFailureMessage;
  String get storageFailureMessage;
  String get dataFailureMessage;
  String get deletedActivityMessage;
  String get goHomeLabel;
  String additionalGoals(int count);
  String get deleteRecordOnlyWarning;

  String completedStatus(ActivityCompletionStatus completionStatus);
  String dateLabel(DateTime dateTime);
  String overrunTime(String duration);
}

abstract interface class ActivityMarkerTextSet {
  String get title;
  String get subtitle;
  String get helpLinkLabel;
  String get helpTitle;
  List<String> get helpBodyParagraphs;
  List<String> get helpBulletItems;
  String get automaticStartButton;
  String get selectedStartButton;

  String selectedCount(int selectedCount, int maxCount);
}

abstract interface class SettingsTextSet {
  String get title;
  String get showRemainingTime;
  String get soundEnabled;
  String get bgmEnabled;
  String get endAlarmEnabled;
  String get activeTimerAudioHint;
  String get rideSound;
  String get motivationVideoEnabled;
  String get motivationVideoCustomInterval;
  String get motivationVideoInterval;
  String get motivationVideoHelpTitle;
  String get motivationVideoHelpSummary;
  List<String> get motivationVideoHelpBodyParagraphs;
  List<String> get motivationVideoHelpBulletItems;
  String get keepScreenAwake;
  String get keepScreenAwakeSubtitle;
  String get markerModeTitle;
  String get markerModeOff;
  String get markerModeManual;
  String get markerModeActivityDefault;
  String get markerModeDescription;
  String get vehicleSelection;
  String get childNameTitle;
  String get childNameFieldLabel;
  String get childNameSetupTitle;
  String get childNameSetupSubtitle;
  String get saveChildName;
  String get childNameRequiredMessage;
  String get childNameSavedMessage;
  String get avatarSettingsTitle;
  String get avatarDefaultState;
  String get avatarCustomState;
  String get avatarSettingsButton;
  String get vehiclePackSettingsTitle;
  String get vehiclePackLockedState;
  String get vehiclePackUnlockedState;
  String get vehiclePackSettingsDescription;
  String get vehiclePackManageButton;
  String get vehiclePackRestoreButton;
  String get helpAndSupportSectionTitle;
  String get userGuideSettingsItemTitle;
  String get restorePurchaseSettingsItemTitle;
  String get contactSupportSettingsItemTitle;
  String get aboutSectionTitle;
  String get privacyPolicySettingsItemTitle;
  String get appVersionSettingsItemTitle;
  String get externalLinkOpenErrorMessage;

  String motivationVideoIntervalSegmentLabel(int minutes);
}

abstract interface class UserGuideTextSet {
  String get title;
  String get subtitle;
  String get introTitle;
  String get introBody;
  String get basicFlowTitle;
  String get markersTitle;
  String get motivationTitle;
  String get resultRewardsTitle;
  String get historyTitle;
  String get guardianTipsTitle;
  String get whatIsTimeyRiderTitle;
  List<String> get whatIsTimeyRiderItems;
  String get startMissionTitle;
  List<String> get startMissionItems;
  String get courseMarkersTitle;
  List<String> get courseMarkersItems;
  List<String> get motivationItems;
  String get completionTitle;
  List<String> get completionItems;
  String get historyRewardsTitle;
  List<String> get historyRewardsItems;
  String get exitResumeTitle;
  List<String> get exitResumeItems;
  List<String> get guardianTipsItems;
}

abstract interface class TimerTextSet {
  String get missionTitle;
  String get progressJustStarted;
  String get progressGoingWell;
  String get progressPastHalfway;
  String get progressAlmostThere;
  String get progressArrived;
  String completeDialogTitle(String activityLabel);
  String completeDialogMessage(String activityLabel);
  String get exitDialogTitle;
  String get exitDialogMessage;
  String get exitDialogCancelButton;
  String get exitDialogConfirmButton;
  String get pauseButton;
  String get resumeButton;
  String completeActivityButton(String activityId);
  String get remainingTimeLabel;
  String get pausedTimeLabel;
  String get arrivedTimeLabel;
  String get idleTimeLabel;
  String get pausedProgressMessage;
  String get arrivedProgressMessage;
  String get idleProgressMessage;
  String get finishDriveProgressMessage;
  String get finishDriveTimeLabel;
  String get previewReady;
  String get previewGo;
  String get viewCourseButton;
  String get arrivalConfirmButton;
  String get arrivalResultButton;

  String arrivalDialogMessage(String vehicleLabel, String activityLabel);
  String arrivalReachedMessage(String vehicleLabel);
  String remainingTime(String remaining);
  String remainingTimeSemanticLabel(String label, String remaining);
}

abstract interface class ResultTextSet {
  String get rewardLoading;
  String get recordSaved;
  String get stickerChoiceTitle;
  String get stickerChoiceMessage;
  String get getStickerButton;
  String get skipStickerButton;

  String stickerChoiceTitleForStatus(ActivityCompletionStatus status);
  String stickerChoiceMessageForStatus(ActivityCompletionStatus status);
  String title(ActivityCompletionStatus status);
  String primaryMessage(ActivityCompletionStatus status, {String? vehicleId});
  String secondaryMessage(ActivityCompletionStatus status);
  String get parentTipLabel;
  String parentTipTitle(ActivityCompletionStatus status);
  String parentTipSubtitle(ActivityCompletionStatus status);
  String parentTipSemanticLabel(ActivityCompletionStatus status);
  String helpButtonLabel(ActivityCompletionStatus status);
  String helpTitle(ActivityCompletionStatus status);
  List<String> helpBodyParagraphs(ActivityCompletionStatus status);
  List<String> helpBulletItems(ActivityCompletionStatus status);
  String resultHelpMeaningTitle(ActivityCompletionStatus status);
  List<String> resultHelpMeaningItems(ActivityCompletionStatus status);
  String resultHelpSayTitle(ActivityCompletionStatus status);
  List<String> resultHelpSayItems(ActivityCompletionStatus status);
  String resultHelpAvoidTitle(ActivityCompletionStatus status);
  List<String> resultHelpAvoidItems(ActivityCompletionStatus status);
  String resultHelpNextCourseTitle(ActivityCompletionStatus status);
  List<String> resultHelpNextCourseItems(ActivityCompletionStatus status);
}

abstract interface class RewardTextSet {
  String get collectionTitle;
  String get lockedSticker;
  String get lockedStatus;
  String get uncollectedSemanticLabel;
  String get rewardGoalTitle;
  String get createRewardGoal;
  String get rewardGoalEmptyTitle;
  String get rewardGoalEmptyBody;
  String get rewardGoalRewardFieldLabel;
  String get rewardGoalRequiredStickerCountLabel;
  String get rewardGoalSaveButton;
  String get rewardGoalReadyMessage;
  String get rewardGoalGivenButton;
  String get rewardGoalCreatedMessage;
  String get rewardGoalUpdatedMessage;
  String get rewardGoalCanceledMessage;
  String get rewardGoalRedeemedMessage;
  String get rewardGoalUsedMessage;
  String get rewardGoalProgressTitle;
  String get rewardGoalEmptySlotSemanticLabel;
  String get openRewardGoal;
  String get rewardGoalPromiseTitle;
  String get activeRewardGoalsTitle;
  String get earnedRewardGoalsTitle;
  String get usedRewardGoalsTitle;
  String get maxActiveRewardGoalsMessage;
  String get editRewardGoal;
  String get cancelRewardGoal;
  String get rewardGoalHistoryTitle;
  String get rewardGoalNoHistory;
  String get confirmRedeemRewardGoalTitle;
  String get confirmRedeemRewardGoalMessage;
  String get confirmCancelRewardGoalTitle;
  String get confirmCancelRewardGoalMessage;
  String get keepRewardGoal;
  String get confirmRewardGiven;
  String get confirmCancelGoal;
  String get confirmUseRewardGoalTitle;
  String get confirmUseRewardGoalMessage;
  String get confirmUseRewardGoal;

  String stickerCount(int count);
  String rewardGoalProgress(int filledCount, int requiredCount);
  String rewardGoalRemaining(int remainingCount);
  String rewardGoalSlotSemanticLabel(int slotNumber, String rewardName);
  String rewardGoalReadyAt(String dateLabel);
  String rewardGoalRedeemedAt(String dateLabel);
}
