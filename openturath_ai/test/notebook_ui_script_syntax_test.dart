import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:openturath_ai/core/notebook_fonts.dart';
import 'package:openturath_ai/core/notebook_skin.dart';
import 'package:openturath_ai/core/notebook_ui_script.dart';

void main() {
  notebookSkinTests();
  test('notebookUiScript defines valid wrapper and exports otNotebook', () {
    expect(notebookUiScript.isNotEmpty, isTrue);
    expect(notebookUiScript.contains('window.otNotebook = {'), isTrue);
    expect(notebookUiScript.contains('ready,'), isTrue);
    expect(notebookUiScript.contains('inputReady,'), isTrue);
    expect(notebookUiScript.contains('clean,'), isTrue);
  });

  test('notebookUiScript has valid JavaScript syntax via node -c', () async {
    final tempDir = await Directory.systemTemp.createTemp('ot_script_test');
    final tempFile = File('${tempDir.path}/test_script.js');
    await tempFile.writeAsString(notebookUiScript);

    try {
      final result = await Process.run('node', ['-c', tempFile.path]);
      expect(
        result.exitCode,
        equals(0),
        reason: 'JavaScript Syntax Error: ${result.stderr}',
      );
    } on ProcessException {
      // Node is not installed on this host environment; skip external validator.
      return;
    } finally {
      await tempDir.delete(recursive: true);
    }
  });

  test(
      'notebookUiScript preserves message selectors and excludes composer from questions',
      () {
    // questionSelector should NOT loosely match [class*="query" i] or [class*="prompt" i]
    // because that matches .query-box-container and textarea
    expect(
        notebookUiScript.contains(r'[class*="query" i], [class*="prompt" i]'),
        isFalse);
    expect(notebookUiScript.contains(r'[class*="user-query" i]'), isTrue);
    expect(notebookUiScript.contains(r'[class*="user-prompt" i]'), isTrue);

    // ensureStyles should NOT hide chat-intro or conversation-intro
    expect(notebookUiScript.contains('app-chat-intro'), isFalse);
    expect(notebookUiScript.contains('app-conversation-intro'), isFalse);
    expect(notebookUiScript.contains('.chat-intro'), isFalse);
    expect(notebookUiScript.contains('.conversation-intro'), isFalse);

    // message containers must maintain display block and visibility
    expect(
        notebookUiScript
            .contains('.chat-message, .model-message, .user-message'),
        isTrue);
    expect(notebookUiScript.contains('display: block !important;'), isTrue);
    expect(
        notebookUiScript.contains('visibility: visible !important;'), isTrue);
  });

  test(
      'notebookUiScript hides guide card, cover, and mobile tablist while keeping chat selected',
      () {
    expect(notebookUiScript.contains('app-notebook-guide'), isTrue);
    expect(notebookUiScript.contains('app-guide-card'), isTrue);
    expect(notebookUiScript.contains('[role="tablist"]'), isTrue);
    expect(notebookUiScript.contains('isSourceCount'), isTrue);
    expect(
        notebookUiScript.contains(
            'target.style.setProperty(\'display\', \'none\', \'important\')'),
        isTrue);
  });

  test(
      'notebookUiScript suppresses standalone plus button and source count pill in chat input',
      () {
    expect(notebookUiScript.contains('button[aria-label*="Add" i]'),
        isTrue);
    expect(notebookUiScript.contains('.add-source-button'), isTrue);
    expect(notebookUiScript.contains('isSourceCounter'), isTrue);
    expect(
        notebookUiScript.contains('app-chat-input [class*="source-count" i]'),
        isTrue);
    expect(notebookUiScript.contains('app-chat-input .sources-button'), isTrue);
  });

  test(
      'notebookUiScript docks chat composer naturally via flexbox without fixed positioning clipping',
      () {
    // Composer must dock naturally via position: relative, not fixed floating
    expect(notebookUiScript.contains('position: relative !important;'), isTrue);
    expect(notebookUiScript.contains('position: fixed !important;'), isFalse);
    expect(notebookUiScript.contains('align-self: center !important;'), isTrue);
    expect(
        notebookUiScript.contains('margin-inline: auto !important;'), isTrue);
    expect(notebookUiScript.contains('max-width: 720px !important;'), isTrue);
    expect(notebookUiScript.contains('.ot-chat-composer'), isTrue);
    expect(notebookUiScript.contains('.ot-chat-composer-path'), isTrue);
    expect(notebookUiScript.contains('removeLegacySpacers'), isTrue);
    expect(notebookUiScript.contains('flex: 0 0 auto !important;'), isTrue);
    expect(
        notebookUiScript.contains('padding-bottom: 24px !important;'), isTrue);
  });

  test(
      'accessDenied detects Google request-access page even when textarea is present',
      () {
    // Regression guard: Google "Request access" page renders a "Message (optional)"
    // textarea. accessDenied() must NOT defer to inputReady(), and inputReady() must
    // reject access-denied pages and request-access textareas.
    final accessDeniedStart = notebookUiScript.indexOf('function accessDenied()');
    final accessDeniedEnd =
        notebookUiScript.indexOf('function isRequestAccessInput', accessDeniedStart);
    expect(accessDeniedStart, isNonNegative);
    expect(accessDeniedEnd, greaterThan(accessDeniedStart));
    final accessDeniedBody =
        notebookUiScript.substring(accessDeniedStart, accessDeniedEnd);
    expect(accessDeniedBody.contains('if (inputReady()) return false'), isFalse);
    expect(accessDeniedBody.contains('anda memerlukan akses'), isTrue);
    expect(accessDeniedBody.contains('request access'), isTrue);
    expect(accessDeniedBody.contains('طلب الوصول'), isTrue);
    expect(notebookUiScript.contains('isRequestAccessInput(input)'), isTrue);
  });
}

void notebookSkinTests() {
  test('aturan penyembunyi tidak lagi mengenai tombol Save settings', () {
    // Pencocokan `*=` pada "Settings" ikut menyembunyikan "Save settings" dan
    // "Close user settings" di dialog bahasa NotebookLM.
    expect(notebookUiScript.contains(r'''button[aria-label="Settings" i]'''),
        isTrue);
    expect(
        notebookUiScript.contains(
            '\n      button[aria-label*="Settings" i], button[aria-label*="Setelan" i],'),
        isFalse);
    expect(
        notebookUiScript.contains(
            r"""'button[aria-label*="Settings" i]', 'button[aria-label*="Setelan" i]',"""),
        isFalse);
  });

  test('kulit OpenTurath menimpa token halaman tanpa selektor :has', () {
    expect(notebookSkinScript.contains('--nlm-text-body-text'), isTrue);
    expect(notebookSkinScript.contains('--mat-sys-primary'), isTrue);
    expect(notebookSkinScript.contains('window.otSetOutputLanguage'), isTrue);
    expect(notebookSkinScript.contains(':has('), isFalse);
    expect(notebookSkinScript.contains('.ot-ibarah'), isTrue);
    expect(notebookSkinScript.contains('ot-arch-echo'), isTrue);
    expect(notebookUiScript.endsWith(notebookSkinScript), isTrue);
  });

  test('font aplikasi tertanam di halaman dan skin memakainya', () {
    expect(notebookFontsScript.contains('font-family:"OT Source Sans"'), isTrue);
    expect(notebookFontsScript.contains('font-style:italic'), isTrue);
    expect(
        notebookFontsScript.contains('font-family:"OT LotusHusen"'), isTrue);
    expect(notebookFontsScript.contains('size-adjust:122%'), isTrue);
    expect(notebookFontsScript.contains('data:font/woff2;base64,'), isTrue);
    expect(notebookSkinScript.contains('"OT Source Sans"'), isTrue);
    expect(notebookSkinScript.contains('"OT LotusHusen"'), isTrue);
    expect(notebookSkinScript.contains('function countQuotedArabicChars'), isTrue);
    expect(notebookSkinScript.contains('function stripTrailingArabicAttribution'), isTrue);
    expect(notebookSkinScript.contains(':not(.ot-ibarah):not(.ot-ibarah-host)'), isTrue);
    expect(notebookUiScript.contains(notebookFontsScript), isTrue);
  });

  test(
      'kulit memuat tombol salin, status memuat bergilir, tabel dan catatan kaki',
      () {
    expect(notebookSkinScript.contains('ot-copy-answer'), isTrue);
    expect(notebookSkinScript.contains('Mencari ibarah di kitab'), isTrue);
    expect(notebookSkinScript.contains('table-element-view'), isTrue);
    expect(
        notebookSkinScript.contains(
            'OpenTurath AI bisa salah, maka verifikasi ulang jawabannya.'),
        isTrue);
    // Tombol salin tidak boleh berlabel aria "copy/salin": skrip inti menyembunyikannya.
    expect(notebookSkinScript.contains("setAttribute('aria-label'"), isFalse);
  });

  test('band di sekeliling kolom tanya transparan tanpa garis dan bayangan',
      () {
    final start = notebookSkinScript.indexOf('Tanpa kotak:');
    expect(start, greaterThan(0));
    final block = notebookSkinScript.substring(start, start + 900);
    expect(block.contains('.ot-chat-composer-path'), isTrue);
    expect(block.contains('omnibar'), isTrue);
    expect(block.contains('background: transparent !important'), isTrue);
    expect(block.contains('border-top: 0 !important'), isTrue);
    expect(block.contains('box-shadow: none !important'), isTrue);
    // Garis atas dan warna kanvas lama milik omnibar tidak boleh kembali.
    // (Garis serupa pada kepala bagian jawaban sah, jadi hanya blok omnibar diperiksa.)
    final omnibar = RegExp(r'omnibar \{[^}]*\}')
        .allMatches(notebookSkinScript)
        .map((m) => m.group(0)!)
        .join();
    expect(omnibar.contains('border-top: 1px'), isFalse);
    expect(omnibar.contains('--ot-canvas'), isFalse);
  });

  test('bahasa aplikasi bisa dikirim ke halaman tanpa memuat ulang', () {
    expect(notebookSkinScript.contains('window.otSetLang = function'), isTrue);
    expect(notebookSkinScript.contains("sessionStorage.setItem('ot_lang'"),
        isTrue);
    expect(notebookSkinScript.contains("sessionStorage.getItem('ot_lang')"),
        isTrue);
  });

  test('tombol berhenti dicegat dan dialog Google tidak terlihat', () {
    expect(
        notebookSkinScript.contains("callHandler('otStopRequested')"), isTrue);
    expect(
        notebookSkinScript.contains('html.ot-stopping .cdk-overlay-container'),
        isTrue);
    // Tombol berhenti tidak lagi dikecualikan dari gaya OpenTurath.
    expect(
        notebookSkinScript.contains(':not([aria-label*="Stop" i])'), isFalse);
    // Fallback: bila bridge tidak ada, klik diteruskan agar pengguna tidak terjebak.
    expect(notebookSkinScript.contains('passUntouched'), isTrue);
  });

  test('konfirmasi otomatis tidak menyentuh dialog penghapusan', () {
    // Dialog "Stop generating?" milik Google sendiri memuat kata "remove", jadi
    // pemeriksaannya harus lebih cerdas daripada mencocokkan satu kata.
    expect(notebookSkinScript.contains('const STRONG_DESTRUCTIVE ='), isTrue);
    expect(notebookSkinScript.contains('const STOP_DIALOG ='), isTrue);
    expect(notebookSkinScript.contains('isDestructiveDialog(dialog)'), isTrue);
    // Penutup popup selamat datang tidak boleh lagi mengklik ikon svg apa pun.
    final start = notebookUiScript.indexOf('function dismissPopups()');
    expect(start, greaterThan(0));
    final body = notebookUiScript.substring(start, start + 4200);
    expect(body.contains('mat-icon[fonticon="close"], svg'), isFalse);
    expect(body.contains('hapus'), isTrue,
        reason: 'dialog penghapusan harus dikecualikan');
  });

  test(
      'tombol berhenti dikenali dari ikon, dan dialog Stop milik Google dicegat sebagai cadangan',
      () {
    expect(notebookSkinScript.contains('const STOP_ICON ='), isTrue);
    expect(notebookSkinScript.contains('window.__otWatchStop'), isTrue);
    // Pengamat tidak lagi memantau setiap perubahan teks (berat saat menggulir/streaming).
    expect(
        notebookSkinScript.contains(
            'observe(document.body, { childList: true, subtree: true, characterData: true })'),
        isFalse);
  });

  test(
      'skala ukuran huruf mencakup span/teks inline di jawaban, pertanyaan, judul, dan ibarah tanpa :has()',
      () {
    expect(
      notebookSkinScript.contains(
          'html body .to-user-message-card-content .paragraph:not(.table-paragraph):not(.ot-mode) :where(span:not(.mat-icon)'),
      isTrue,
      reason: 'teks di dalam span Angular harus ikut membesar saat slider digeser',
    );
    expect(
      notebookSkinScript.contains(
          'html body .from-user-message-card-content .md3-body-text'),
      isTrue,
      reason: 'teks pertanyaan pengguna harus ikut terskala',
    );
    expect(
      notebookSkinScript.contains(
          'html body .to-user-message-card-content h1 { font-size: calc(var(--ot-font-size, 15px)'),
      isTrue,
      reason: 'judul bagian jawaban harus ikut terskala proporsional',
    );
    expect(notebookSkinScript.contains(':has('), isFalse);
  });

  test(
      'banner batas kuota harian menyembunyikan tombol ترقية/Upgrade dan melapor ke Flutter tanpa menyentuh isi jawaban',
      () {
    expect(notebookSkinScript.contains('ot-hide-upgrade'), isTrue);
    expect(notebookSkinScript.contains('ot-limit-banner'), isTrue);
    expect(notebookSkinScript.contains('ot-flutter-limit-active'), isTrue);
    expect(notebookSkinScript.contains("callHandler('otChatLimitState'"), isTrue);
    expect(notebookSkinScript.contains('ترقية'), isTrue);
    expect(notebookSkinScript.contains('تم الوصول إلى الحد'), isTrue);
    expect(notebookSkinScript.contains('MESSAGE_CONTAINER_SEL'), isTrue);
    expect(notebookSkinScript.contains(':has('), isFalse);
  });

  test(
      'dismissPopups menangani Welcome to NotebookLM (EN/ID/AR) termasuk tombol Okay dan kaki ToS tanpa menyentuh dialog bahasa/hapus',
      () {
    final start = notebookUiScript.indexOf('function dismissPopups()');
    final end = notebookUiScript.indexOf('function removeLegacySpacers()', start);
    expect(start, greaterThan(0));
    expect(end, greaterThan(start));
    final body = notebookUiScript.substring(start, end);
    expect(body.contains('welcome to notebooklm'), isTrue);
    expect(body.contains("'okay'"), isTrue);
    expect(body.contains('cleanButtonLabel'), isTrue);
    expect(body.contains('configure-user-settings'), isTrue);
    expect(body.contains('hasUncheckedRequiredConsent'), isTrue);
    expect(body.contains('cdk-global-scrollblock'), isTrue);
    expect(body.contains(r'\u062d\u0633\u0646\u064b\u0627'), isTrue);
    expect(body.contains(r'\u0645\u0631\u062d\u0628\u064b\u0627'), isTrue);
  });

  test(
      'deteksi ibarah full-Arab, metadata video, dan normalisasi link YouTube berspasi terpasang tanpa :has()',
      () {
    expect(notebookUiScript.contains('function normalizeYouTubeUrls'), isTrue);
    expect(notebookSkinScript.contains('function isStandaloneArabicQuote'), isTrue);
    expect(notebookSkinScript.contains('const IBARAH_META_LINE ='), isTrue);
    expect(notebookSkinScript.contains('function linkifyYouTubeInCard'), isTrue);
    expect(notebookSkinScript.contains('a.ot-yt-link'), isTrue);
    expect(notebookSkinScript.contains(':has('), isFalse);
  });

  test(
      'eliminasi scroll ganda, ruang kosong pre-wrap, bullet terpisah, dan lompatan scroll',
      () {
    // 1. Tidak ada scrollbar global 8px yang memaksa inner scrollbar di .message-text-content
    expect(notebookSkinScript.contains('html body ::-webkit-scrollbar'), isFalse);
    expect(notebookSkinScript.contains('html body .message-text-content'), isTrue);
    expect(notebookSkinScript.contains('overflow-y: visible !important;'), isTrue);
    expect(notebookSkinScript.contains('scrollbar-gutter: auto !important;'), isTrue);

    // 2. Pulihkan white-space: normal pada jawaban HTML/Markdown agar newline tidak menjadi celah 100px
    expect(
      notebookSkinScript.contains('html body .to-user-message-card-content .message-text-content'),
      isTrue,
    );
    expect(notebookSkinScript.contains('white-space: normal !important;'), isTrue);
    expect(
      notebookSkinScript.contains('html body .from-user-message-card-content .message-text-content'),
      isTrue,
    );
    expect(notebookSkinScript.contains('min-block-size: auto !important;'), isTrue);
    expect(notebookSkinScript.contains('flex: 0 0 auto !important;'), isTrue);
    expect(notebookSkinScript.contains('flex-shrink: 0 !important;'), isTrue);
    expect(notebookSkinScript.contains('min-block-size: 0 !important;'), isFalse);

    // 3. Penyatuan bullet list (matikan ::before luminous-ui, pertahankan inline lead pada <li>)
    expect(
      notebookSkinScript.contains('html body .to-user-message-card-content li.list-item::before'),
      isTrue,
    );
    expect(notebookSkinScript.contains('ot-ibarah-lead'), isTrue);
    expect(notebookSkinScript.contains('display: inline !important;'), isTrue);

    // 4. Anti lompat-lompat: ensureStyles ter-guard, overflow-anchor: auto, scroll-behavior: auto, distFromBottom guard
    expect(notebookUiScript.contains('if (style.textContent !== cssText)'), isTrue);
    expect(notebookUiScript.contains('overflow-anchor: auto !important;'), isTrue);
    expect(notebookUiScript.contains('scroll-behavior: auto !important;'), isTrue);
    expect(notebookUiScript.contains('distFromBottom'), isTrue);
    expect(notebookUiScript.contains('onlyInsideAnswers'), isTrue);
    expect(notebookSkinScript.contains(':has('), isFalse);
  });

  test(
      'pencegat klik YouTube dan unwrapper Google Redirect terpasang di notebookSkinScript dan valid secara sintaks JS',
      () async {
    expect(notebookSkinScript.contains('function unwrapGoogleRedirectUrl'), isTrue);
    expect(notebookSkinScript.contains('installYouTubeClickInterceptor'), isTrue);
    expect(notebookSkinScript.contains("callHandler('otOpenYouTube'"), isTrue);
    expect(notebookSkinScript.contains(':has('), isFalse);

    final tempDir = await Directory.systemTemp.createTemp('ot_skin_test');
    final tempFile = File('${tempDir.path}/skin_script.js');
    await tempFile.writeAsString(notebookSkinScript);
    try {
      final result = await Process.run('node', ['-c', tempFile.path]);
      expect(
        result.exitCode,
        equals(0),
        reason: 'notebookSkinScript JS Syntax Error: ${result.stderr}',
      );
    } on ProcessException {
      return;
    } finally {
      await tempDir.delete(recursive: true);
    }
  });
}
