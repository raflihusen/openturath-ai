import 'package:flutter_test/flutter_test.dart';
import 'package:openturath_ai/core/notebook_navigation.dart';
import 'package:openturath_ai/widgets/youtube_popup_player.dart';

void main() {
  group('NotebookNavigation', () {
    test('notebook URLs are identified as notebook and NOT signInFlow', () {
      final notebookUri =
          Uri.parse('https://notebooklm.google.com/notebook/abc-123-xyz');
      expect(NotebookNavigation.notebook(notebookUri), isTrue);
      expect(NotebookNavigation.allowed(notebookUri), isTrue);
      expect(NotebookNavigation.signInFlow(notebookUri), isFalse);
    });

    test('Google sign-in URLs are identified as signInFlow and NOT notebook',
        () {
      final signInUri = Uri.parse('https://accounts.google.com/ServiceLogin');
      final v3SignInUri =
          Uri.parse('https://accounts.google.com/v3/signin/identifier');
      expect(NotebookNavigation.notebook(signInUri), isFalse);
      expect(NotebookNavigation.signInFlow(signInUri), isTrue);
      expect(NotebookNavigation.notebook(v3SignInUri), isFalse);
      expect(NotebookNavigation.signInFlow(v3SignInUri), isTrue);
    });

    test('Notebook host with login path is recognized as authentication', () {
      final notebookLoginUri = Uri.parse('https://notebooklm.google.com/login');
      expect(NotebookNavigation.authentication(notebookLoginUri), isTrue);
      expect(NotebookNavigation.notebook(notebookLoginUri), isFalse);
      expect(NotebookNavigation.signInFlow(notebookLoginUri), isTrue);
    });

    test('Notebook hosts (including /login) are never interactive Google sign-in',
        () {
      for (final raw in [
        'https://notebook.google.com/',
        'https://notebook.google.com/login',
        'https://notebooklm.google.com/',
        'https://notebooklm.google.com/login',
      ]) {
        final uri = Uri.parse(raw);
        expect(NotebookNavigation.isNotebookHost(uri), isTrue, reason: raw);
        expect(NotebookNavigation.isInteractiveGoogleSignIn(uri), isFalse,
            reason: raw);
      }

      expect(
        NotebookNavigation.isInteractiveGoogleSignIn(
            Uri.parse('https://myaccount.google.com/')),
        isFalse,
      );
      for (final recoveryUrl in [
        'https://myaccount.google.com/interstitials/birthday',
        'https://myaccount.google.com/embedded/setup/chrome',
        'https://myaccount.google.com/challenge/dp',
      ]) {
        expect(
          NotebookNavigation.isInteractiveGoogleSignIn(Uri.parse(recoveryUrl)),
          isTrue,
          reason: recoveryUrl,
        );
      }
      expect(
        NotebookNavigation.isInteractiveGoogleSignIn(
            Uri.parse('https://accounts.google.com/v3/signin/identifier')),
        isTrue,
      );
      expect(
        NotebookNavigation.isInteractiveGoogleSignIn(
            Uri.parse('https://accounts.google.com/ServiceLogin')),
        isTrue,
      );
      expect(
        NotebookNavigation.isInteractiveGoogleSignIn(
            Uri.parse('https://consent.google.com/ml')),
        isTrue,
      );
      expect(
        NotebookNavigation.isInteractiveGoogleSignIn(
            Uri.parse('https://consent.youtube.com/m')),
        isTrue,
      );
      expect(
        NotebookNavigation.isInteractiveGoogleSignIn(
            Uri.parse('https://gds.google.com/web/chip')),
        isTrue,
      );
    });

    test('directGoogleLoginUrl goes straight to accounts.google.com/ServiceLogin',
        () {
      final url = Uri.parse(
        NotebookNavigation.directGoogleLoginUrl(email: 'santri@example.com'),
      );
      expect(url.scheme, 'https');
      expect(url.host, 'accounts.google.com');
      expect(url.path, '/ServiceLogin');
      expect(url.queryParameters['continue'], 'https://notebook.google.com/');
      expect(url.queryParameters['Email'], 'santri@example.com');
    });

    test('isUpsellDestination blocks Google One / Upgrade URLs while allowing notebooks',
        () {
      expect(
        NotebookNavigation.isUpsellDestination(
            Uri.parse('https://one.google.com/about/ai-premium/')),
        isTrue,
      );
      expect(
        NotebookNavigation.isUpsellDestination(
            Uri.parse('https://notebooklm.google.com/plus')),
        isTrue,
      );
      expect(
        NotebookNavigation.isUpsellDestination(
            Uri.parse('https://notebook.google.com/upgrade')),
        isTrue,
      );
      expect(
        NotebookNavigation.isUpsellDestination(
            Uri.parse('https://notebook.google.com/notebook/565630db-d4cb-4070-af38-e8cb81d688ea')),
        isFalse,
      );
    });

    test('isGoogleRedirector & unwrapGoogleRedirect unwrap Google Redirect Notice links',
        () {
      final wrapped = Uri.parse(
        'https://www.google.com/url?q=https://youtu.be/kDsNZLurlwA&sa=D&source=editors',
      );
      expect(NotebookNavigation.isGoogleRedirector(wrapped), isTrue);
      final unwrapped = NotebookNavigation.unwrapGoogleRedirect(wrapped);
      expect(unwrapped.toString(), 'https://youtu.be/kDsNZLurlwA');

      // Nested double-wrapped redirect and regional Google host
      final nested = Uri.parse(
        'https://www.google.co.id/url?url=${Uri.encodeComponent(wrapped.toString())}',
      );
      expect(NotebookNavigation.isGoogleRedirector(nested), isTrue);
      expect(
        NotebookNavigation.unwrapGoogleRedirect(nested).toString(),
        'https://youtu.be/kDsNZLurlwA',
      );

      // Non-http schemes inside ?q= are ignored safely
      final badScheme = Uri.parse(
        'https://www.google.com/url?q=javascript:alert(1)',
      );
      expect(NotebookNavigation.unwrapGoogleRedirect(badScheme), badScheme);

      // Normal notebook or search URL is NOT a redirector
      expect(
        NotebookNavigation.isGoogleRedirector(
            Uri.parse('https://notebooklm.google.com/notebook/abc')),
        isFalse,
      );
      expect(
        NotebookNavigation.isGoogleRedirector(
            Uri.parse('https://www.google.com/search?q=fiqh')),
        isFalse,
      );
    });

    test('extractYouTubeTarget handles direct, wrapped, shorts, live, and timestamps',
        () {
      // Exact URL from user screenshot wrapped in Google Redirect Notice
      final wrapped = Uri.parse(
        'https://www.google.com/url?q=https://youtu.be/kDsNZLurlwA&sa=D',
      );
      final t1 = NotebookNavigation.extractYouTubeTarget(wrapped);
      expect(t1, isNotNull);
      expect(t1!.videoId, 'kDsNZLurlwA');
      expect(t1.startSeconds, 0);
      expect(t1.canonicalUri.toString(), 'https://youtu.be/kDsNZLurlwA');
      expect(t1.embedUri.host, 'www.youtube-nocookie.com');
      expect(t1.embedUri.path, '/embed/kDsNZLurlwA');
      expect(t1.embedUri.queryParameters['origin'], 'https://openturath.id');

      // Watch URL with HMS timestamp
      final watch = Uri.parse(
        'https://www.youtube.com/watch?v=jkU4KTtbAJc&t=1m35s',
      );
      final t2 = NotebookNavigation.extractYouTubeTarget(watch);
      expect(t2, isNotNull);
      expect(t2!.videoId, 'jkU4KTtbAJc');
      expect(t2.startSeconds, 95);
      expect(t2.embedUri.queryParameters['start'], '95');
      expect(t2.canonicalUri.toString(), 'https://youtu.be/jkU4KTtbAJc?t=95');

      // Shorts & live URLs
      expect(
        NotebookNavigation.extractYouTubeTarget(
          Uri.parse('https://m.youtube.com/shorts/SkYsZmgf_FY'),
        )?.videoId,
        'SkYsZmgf_FY',
      );
      expect(
        NotebookNavigation.extractYouTubeTarget(
          Uri.parse('https://www.youtube.com/live/m_yy5luLYCM?start=120'),
        )?.startSeconds,
        120,
      );

      // Channel URL without video ID returns null (falls back to external)
      expect(
        NotebookNavigation.extractYouTubeTarget(
          Uri.parse('https://www.youtube.com/@OpenTurath'),
        ),
        isNull,
      );
    });

    test('YouTubePopupPlayer.buildEmbedHtml sets strict referrer and error bridge',
        () {
      final target = NotebookNavigation.extractYouTubeTarget(
        Uri.parse('https://youtu.be/kDsNZLurlwA?t=45'),
      )!;
      final html = YouTubePopupPlayer.buildEmbedHtml(target, isDark: true);
      expect(html.contains('strict-origin-when-cross-origin'), isTrue);
      expect(html.contains('youtube-nocookie.com/embed/kDsNZLurlwA'), isTrue);
      expect(html.contains('origin=https%3A%2F%2Fopenturath.id'), isTrue);
      expect(html.contains('start=45'), isTrue);
      expect(html.contains('otYtPlayerEvent'), isTrue);
    });
  });
}
