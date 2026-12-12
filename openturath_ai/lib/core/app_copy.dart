import 'app_config.dart';
import 'localization.dart';

/// Naskah antarmuka ID, EN dan AR. Resolusi mengikuti bahasa yang aktif.
abstract final class AppCopy {
  static String get appName =>
      AppConfig.isTebuirengEdition ? AppConfig.appName : Loc.tr('appName');
  static String get appTagline => Loc.tr('appTagline');
  static String get defaultFieldDesc => Loc.tr('defaultFieldDesc');
  static String get aboutTitle => Loc.tr('aboutTitle');
  static String get aboutDescription => Loc.tr('aboutDescription');
  static String get aboutScholarlyPrinciple =>
      Loc.tr('aboutScholarlyPrinciple');
  static String get academicSlogan => Loc.tr('academicSlogan');
  static String get navHome => Loc.tr('navHome');
  static String get navStudies => Loc.tr('navStudies');
  static String get navSaved => Loc.tr('navSaved');
  static String get navSettings => Loc.tr('navSettings');
  static String get studySpace => Loc.tr('studySpace');
  static String get openStudy => Loc.tr('openStudy');
  static String get studyOptions => Loc.tr('studyOptions');
  static String get referenceBooks => Loc.tr('referenceBooks');
  static String get savedCollection => Loc.tr('savedCollection');
  static String get bookDetails => Loc.tr('bookDetails');
  static String get chooseField => Loc.tr('chooseField');
  static String get allCategories => Loc.tr('allCategories');
  static String get searchResults => Loc.tr('searchResults');
  static String get continueStudy => Loc.tr('continueStudy');
  static String get startStudy => Loc.tr('startStudy');
  static String get dashboardSearchHint => Loc.tr('dashboardSearchHint');
  static String get ahlanDefault => Loc.tr('ahlanDefault');
  static String get studyBookCategory => Loc.tr('studyBookCategory');
  static String get studyEntryDefaultTitle => Loc.tr('studyEntryDefaultTitle');
  static String get studyEntryResumeSubtitle =>
      Loc.tr('studyEntryResumeSubtitle');
  static String get studyEntryHistorySubtitle =>
      Loc.tr('studyEntryHistorySubtitle');
  static String get studyEntryDefaultSubtitle =>
      Loc.tr('studyEntryDefaultSubtitle');
  static String get loadingReferences => Loc.tr('loadingReferences');
  static String get modulePreparing => Loc.tr('modulePreparing');
  static String get moduleUnavailable => Loc.tr('moduleUnavailable');
  static String get cannotLoad => Loc.tr('cannotLoad');
  static String get cannotLoadStudy => Loc.tr('cannotLoadStudy');
  static String get studyNotLoadedYet => Loc.tr('studyNotLoadedYet');
  static String get subscriptionRequiredTitle =>
      Loc.tr('subscriptionRequiredTitle');
  static String get subscriptionRequiredShort =>
      Loc.tr('subscriptionRequiredShort');
  static String get catalogLoadFailed => Loc.tr('catalogLoadFailed');
  static String get catalogPreparing => Loc.tr('catalogPreparing');
  static String get inputQuestionHint => Loc.tr('inputQuestionHint');
  static String get viewSubscription => Loc.tr('viewSubscription');
  static String get tryAgain => Loc.tr('tryAgain');
  static String get sessionExpiredOrNoAccess =>
      Loc.tr('sessionExpiredOrNoAccess');
  static String get agentLoadFailed => Loc.tr('agentLoadFailed');
  static String get backToHome => Loc.tr('backToHome');
  static String get noAssistantsFound => Loc.tr('noAssistantsFound');
  static String get comingSoon => Loc.tr('comingSoon');
  static String get deviceNotSupportedTitle =>
      Loc.tr('deviceNotSupportedTitle');
  static String get deviceNotSupportedMessage =>
      Loc.tr('deviceNotSupportedMessage');
  static String get cannotConnectTitle => Loc.tr('cannotConnectTitle');
  static String get cannotConnectMessage => Loc.tr('cannotConnectMessage');
  static String get adabDialogTitle => Loc.tr('adabDialogTitle');
  static String get adabAcknowledgeButton => Loc.tr('adabAcknowledgeButton');
  static String get adabDialogLead => Loc.tr('adabDialogLead');
  static String get adabHeading1 => Loc.tr('adabHeading1');
  static String get adabBody1 => Loc.tr('adabBody1');
  static String get adabHeading2 => Loc.tr('adabHeading2');
  static String get adabBody2 => Loc.tr('adabBody2');
  static String get adabHeading3 => Loc.tr('adabHeading3');
  static String get adabBody3 => Loc.tr('adabBody3');
  static String get noAnswerToCopy => Loc.tr('noAnswerToCopy');
  static String get noConversationToCopy => Loc.tr('noConversationToCopy');
  static String get answerCopied => Loc.tr('answerCopied');
  static String get conversationCopied => Loc.tr('conversationCopied');
  static String get copyFailed => Loc.tr('copyFailed');
  static String get noAnswerToSave => Loc.tr('noAnswerToSave');
  static String get savedSuccess => Loc.tr('savedSuccess');
  static String get saveFailed => Loc.tr('saveFailed');
  static String get referenceCopied => Loc.tr('referenceCopied');
  static String get ibarahCopied => Loc.tr('ibarahCopied');
  static String get noteContentCopied => Loc.tr('noteContentCopied');
  static String get bookmarkDeleted => Loc.tr('bookmarkDeleted');
  static String get bookmarkDeleteFailed => Loc.tr('bookmarkDeleteFailed');
  static String get cacheClearedSuccess => Loc.tr('cacheClearedSuccess');
  static String get searchSavedHint => Loc.tr('searchSavedHint');
  static String get searchSavedTooltip => Loc.tr('searchSavedTooltip');
  static String get noSavedTitle => Loc.tr('noSavedTitle');
  static String get noSavedDescription => Loc.tr('noSavedDescription');
  static String get copyIbarahAction => Loc.tr('copyIbarahAction');
  static String get viewReferenceAction => Loc.tr('viewReferenceAction');
  static String get shareReferenceTooltip => Loc.tr('shareReferenceTooltip');
  static String get copyAnswerAction => Loc.tr('copyAnswerAction');
  static String get copyConversationAction => Loc.tr('copyConversationAction');
  static String get saveAnswerMenu => Loc.tr('saveAnswerMenu');
  static String get copyContentTooltip => Loc.tr('copyContentTooltip');
  static String get editNote => Loc.tr('editNote');
  static String get deleteNote => Loc.tr('deleteNote');
  static String get deleteNoteTitle => Loc.tr('deleteNoteTitle');
  static String get deleteNoteDesc => Loc.tr('deleteNoteDesc');
  static String get addNote => Loc.tr('addNote');
  static String get closeSearch => Loc.tr('closeSearch');
  static String get undo => Loc.tr('undo');
  static String get bookReferenceLabel => Loc.tr('bookReferenceLabel');
  static String get googleSessionConnectTitle =>
      Loc.tr('googleSessionConnectTitle');
  static String get googleSessionConnectSubtitle =>
      Loc.tr('googleSessionConnectSubtitle');
  static String get googleSessionConnectDesc =>
      Loc.tr('googleSessionConnectDesc');
  static String get googleSessionSignInHint =>
      Loc.tr('googleSessionSignInHint');
  static String get googleSessionSignInSameAccountDesc =>
      Loc.tr('googleSessionSignInSameAccountDesc');
  static String get googleSessionConnected => Loc.tr('googleSessionConnected');
  static String get googleSessionPreparing => Loc.tr('googleSessionPreparing');
  static String get cancelSignIn => Loc.tr('cancelSignIn');
  static String get cancelSignInTitle => Loc.tr('cancelSignInTitle');
  static String get connectingGoogleAccount =>
      Loc.tr('connectingGoogleAccount');
  static String get googleSessionFailed => Loc.tr('googleSessionFailed');
  static String get googleSessionActive => Loc.tr('googleSessionActive');
  static String get continueWithGoogle => Loc.tr('continueWithGoogle');
  static String get googleSignInFailed => Loc.tr('googleSignInFailed');
  static String get desktopKeychainError => Loc.tr('desktopKeychainError');
  static String get desktopListenerError => Loc.tr('desktopListenerError');
  static String get desktopBrowserError => Loc.tr('desktopBrowserError');
  static String get desktopTimeoutError => Loc.tr('desktopTimeoutError');
  static String get termsAgreementPrefix => Loc.tr('termsAgreementPrefix');
  static String get profile => Loc.tr('profile');
  static String get subscription => Loc.tr('subscription');
  static String get activeSubscription => Loc.tr('activeSubscription');
  static String get inactiveSubscription => Loc.tr('inactiveSubscription');
  static String get appearance => Loc.tr('appearance');
  static String get modeDark => Loc.tr('modeDark');
  static String get modeLight => Loc.tr('modeLight');
  static String get modeSystem => Loc.tr('modeSystem');
  static String get language => Loc.tr('language');
  static String get languageIndonesian => Loc.tr('languageIndonesian');
  static String get languageDialogNotice => Loc.tr('languageDialogNotice');
  static String get languageDialogCurrent => Loc.tr('languageDialogCurrent');
  static String get logoutDialogTitle => Loc.tr('logoutDialogTitle');
  static String get logoutDialogBody => Loc.tr('logoutDialogBody');
  static String get logoutButton => Loc.tr('logoutButton');
  static String get loggingOut => Loc.tr('loggingOut');
  static String get deleteAccountTitle => Loc.tr('deleteAccountTitle');
  static String get deleteAccountBody => Loc.tr('deleteAccountBody');
  static String get deleteAccountButton => Loc.tr('deleteAccountButton');
  static String get deleteAccountCancel => Loc.tr('deleteAccountCancel');
  static String get deleteAccountSuccess => Loc.tr('deleteAccountSuccess');
  static String get recentLoginRequired => Loc.tr('recentLoginRequired');
  static String get networkError => Loc.tr('networkError');
  static String get accountSection => Loc.tr('accountSection');
  static String get generalSettingsSection => Loc.tr('generalSettingsSection');
  static String get supportAndPolicySection =>
      Loc.tr('supportAndPolicySection');
  static String get clearCache => Loc.tr('clearCache');
  static String get clearCacheSubtitle => Loc.tr('clearCacheSubtitle');
  static String get clearCacheDialogTitle => Loc.tr('clearCacheDialogTitle');
  static String get clearCacheDialogDesc => Loc.tr('clearCacheDialogDesc');
  static String get clearAction => Loc.tr('clearAction');
  static String get chooseAppearance => Loc.tr('chooseAppearance');
  static String get accessStatus => Loc.tr('accessStatus');
  static String get fullAccess => Loc.tr('fullAccess');
  static String get planSyafii => Loc.tr('planSyafii');
  static String get planTahawwulat => Loc.tr('planTahawwulat');
  static String get trialAccess => Loc.tr('trialAccess');
  static String get activeUntil => Loc.tr('activeUntil');
  static String get allAssistantsAvailable => Loc.tr('allAssistantsAvailable');
  static String get accessExpiringSoon => Loc.tr('accessExpiringSoon');
  static String get readyToUse => Loc.tr('readyToUse');
  static String get validUntil => Loc.tr('validUntil');
  static String get renewPro => Loc.tr('renewPro');
  static String get manageSubscription => Loc.tr('manageSubscription');
  static String get preparingProAccess => Loc.tr('preparingProAccess');
  static String get paymentBeingVerified => Loc.tr('paymentBeingVerified');
  static String get viewPaymentStatus => Loc.tr('viewPaymentStatus');
  static String get accessNotYetActive => Loc.tr('accessNotYetActive');
  static String get paymentNotSuccessful => Loc.tr('paymentNotSuccessful');
  static String get tryPaymentAgain => Loc.tr('tryPaymentAgain');
  static String get chooseAssistantAndPlan => Loc.tr('chooseAssistantAndPlan');
  static String get chooseProPlan => Loc.tr('chooseProPlan');
  static String get permanentAccessLabel => Loc.tr('permanentAccessLabel');
  static String get manageAccess => Loc.tr('manageAccess');
  static String get close => Loc.tr('close');
  static String get cancel => Loc.tr('cancel');
  static String get exit => Loc.tr('exit');
  static String get reload => Loc.tr('reload');
  static String get delete => Loc.tr('delete');
  static String get seeAll => Loc.tr('seeAll');
  static String get openAction => Loc.tr('openAction');
  static String get stayHere => Loc.tr('stayHere');
  static String get readMore => Loc.tr('readMore');
  static String get today => Loc.tr('today');
  static String get hijriCalendar => Loc.tr('hijriCalendar');
  static String get paymentSuccessTitle => Loc.tr('paymentSuccessTitle');
  static String get paymentSuccessRedirect => Loc.tr('paymentSuccessRedirect');
  static String get packagePerField => Loc.tr('packagePerField');
  static String get packageAllFields => Loc.tr('packageAllFields');
  static String get packageAllFieldsPreparing =>
      Loc.tr('packageAllFieldsPreparing');
  static String get chooseFieldPlan => Loc.tr('chooseFieldPlan');
  static String get accessAllFields => Loc.tr('accessAllFields');
  static String get accessSingleField => Loc.tr('accessSingleField');
  static String get notSubscribed => Loc.tr('notSubscribed');
  static String get termsOfService => Loc.tr('termsOfService');
  static String get privacyPolicy => Loc.tr('privacyPolicy');
  static String get paymentAndRefund => Loc.tr('paymentAndRefund');
  static String get aiGuideline => Loc.tr('aiGuideline');
  static String get supportAndContact => Loc.tr('supportAndContact');
  static String get manualRenewalNotice => Loc.tr('manualRenewalNotice');

  static String preparingModule(String module) =>
      Loc.tr('preparingModule', [module]);
  static String subscriptionRequiredFor(String module) =>
      Loc.tr('subscriptionRequiredFor', [module]);
  static String accessUnavailableFor(String module) =>
      Loc.tr('accessUnavailableFor', [module]);
  static String planWithAgent(String title, String duration) =>
      '$title · $duration';
  static String trialDaysLeft(int days) => Loc.tr('trialDaysLeft', ['$days']);
  static String assistantsAvailableCount(int count) =>
      Loc.tr('assistantsAvailableCount', ['$count']);
  static String savedNotesCount(int count) =>
      Loc.tr('savedNotesCount', ['$count']);
  static String versionWithTagline(String version) =>
      Loc.tr('versionWithTagline', [version, appTagline]);
  static String ahlanWithName(String name) => Loc.tr('ahlanWithName', [name]);
}
