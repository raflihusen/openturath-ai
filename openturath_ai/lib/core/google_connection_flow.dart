/// App entry and AI recovery have different completion requirements.
enum GoogleConnectionPurpose { appEntry, aiRoom }

enum GoogleConnectionResult {
  verified,
  appEntered,
  deferred;

  /// Accept old route results while callers migrate to the explicit contract.
  static bool canResumeAi(Object? result) =>
      result == verified || result == true;
}

abstract final class GoogleConnectionNavigation {
  static const interactiveAccountSteps = {
    'signin',
    'challenge',
    'reauth',
    'rejected',
    'intro',
    'interstitials',
    'embedded',
  };

  /// True when `myaccount.google.com` is showing an interactive sign-in,
  /// recovery phone/address prompt, or interstitial that the user must see
  /// (for example to complete or skip).
  static bool isInteractiveAccountStep(Uri uri) {
    if (uri.scheme != 'https' ||
        uri.userInfo.isNotEmpty ||
        uri.port != 443 ||
        uri.host.toLowerCase() != 'myaccount.google.com') {
      return false;
    }
    return uri.pathSegments
        .map((part) => part.toLowerCase())
        .any(interactiveAccountSteps.contains);
  }

  /// A return-to-app signal only. This never verifies the WebView account.
  static bool isAccountPage(Uri uri) {
    if (uri.scheme != 'https' ||
        uri.userInfo.isNotEmpty ||
        uri.port != 443 ||
        uri.host.toLowerCase() != 'myaccount.google.com') {
      return false;
    }
    return !isInteractiveAccountStep(uri);
  }
}
