import 'localization.dart';

/// Teks pengenalan aplikasi (onboarding) Maktabah Ngaji Tahawwulat dalam tiga bahasa.
class OnboardingCopy {
  const OnboardingCopy._();

  static String _l(String id, String en, String ar) => switch (Loc.language) {
        'en' => en,
        'ar' => ar,
        _ => id,
      };

  static String get skip => _l('Lewati', 'Skip', 'تخطَّ');
  static String get next => _l('Lanjut', 'Next', 'التالي');
  static String get start => _l('Mulai', 'Get started', 'ابدأ');
  static String get close => _l('Tutup', 'Close', 'إغلاق');

  static String get replayTitle =>
      _l('Pengenalan aplikasi', 'App introduction', 'التعريف بالتطبيق');
  static String get replaySubtitle => _l(
      'Lihat kembali lima slide pengenalan Maktabah',
      'Watch the five Maktabah intro slides again',
      'شاهد شرائح التعريف الخمس للمكتبة من جديد');

  // ── Slide 1: Maktabah Digital ──
  static String get p1Kicker => 'NGAJI TAHAWWULAT';
  static String get p1Title => _l(
      'Maktabah kitab Fikih Tahawwulat dalam genggaman.',
      'The Fiqh al-Tahawwulat library, in your hands.',
      'مكتبة كتب فقه التحوّلات بين يديك.');
  static String get p1Body => _l(
      'Baca kitab-kitab mu\'tabar dengan halaman cetak asli atau mode teks Arab Reflow yang jernih dan nyaman.',
      'Read authentic works in their original printed layout or a crisp, comfortable Arabic reflow mode.',
      'اقرأ الكتب المعتمدة بهيئتها المطبوعة الأصلية أو بنمط النص المنساب الواضح المريح للعين.');

  // ── Slide 2: Pembaca Ilmiah ──
  static String get p2Title => _l(
      'Apa bedanya dengan pembaca PDF biasa?',
      'How is it different from a standard PDF reader?',
      'ما الفرق بينه وبين قارئ PDF المعتاد؟');
  static String get p2Left =>
      _l('PDF biasa', 'Standard PDF', 'قارئ PDF تقليدي');
  static String get p2Right => 'Ngaji Tahawwulat';
  static List<(String, String)> get p2Rows => [
        (
          _l('Teks Arab sulit dicari atau terbalik',
              'Arabic text is unsearchable or reversed',
              'النص العربي يتعذّر البحث فيه أو يظهر معكوسًا'),
          _l('Pencarian instan FTS5 tanpa harakat',
              'Instant Arabic FTS5 search without diacritics',
              'بحث عربي فوري دقيق بدون تشكيل'),
        ),
        (
          _l('Layar silau & tata letak kaku',
              'Harsh white glare & rigid zoom',
              'إضاءة ساطعة متعبة وتنسيق جامد'),
          _l('6 tema kertas, mode gelap, & mode teks Reflow',
              '6 paper themes, dark ink mode, & Reflow text',
              '٦ ألوان للورق، نمط ليلي مريح، ونص منساب'),
        ),
        (
          _l('Tanpa struktur bab & rentan bocor',
              'No chapter tree & unprotected files',
              'بلا فهارس دقيقة وملفات معرّضة للتسريب'),
          _l('Daftar isi 3 tingkat, hasyiyah, & brankas terenkripsi',
              '3-level TOC, footnotes, & encrypted offline vault',
              'فهرسة ثلاثية، حواشٍ محقّقة، وخزنة مشفّرة'),
        ),
      ];

  // ── Slide 3: Koleksi Resmi ──
  static String get p3Title => _l('Seri Fikih Tahawwulat dalam satu rak.',
      'Fiqh al-Tahawwulat series on one shelf.',
      'سلسلة فقه التحوّلات في رفّ واحد.');
  static String get p3Body => _l(
      'Miliki Syarh al-Usus wa al-Munthalaqat dan koleksi kitab Fikih Tahawwulat lainnya secara satuan atau bundel hemat.',
      'Own Syarh al-Usus wa al-Munthalaqat and upcoming Fiqh al-Tahawwulat works individually or via value bundles.',
      'اقتنِ «شرح الأسس والمنطلقات» وسائر مؤلفات فقه التحوّلات كتابًا تلو الآخر أو ضمن حزم التوفير.');
  static List<String> get p3Fields => [
        _l('Syarh al-Usus', 'Syarh al-Usus', 'شرح الأسس والمنطلقات'),
        _l('Fikih Tahawwulat', 'Fiqh al-Tahawwulat', 'فقه التحولات'),
        _l('Sunnah & Sejarah', 'Sunnah & History', 'السنن والتاريخ'),
        _l('Sampel 30 Hal.', '30-Page Sample', 'عيّنة ٣٠ صفحة'),
        _l('Bundel Seri', 'Series Bundles', 'حزم السلسلة'),
      ];
  static String get p3Exclusive => _l(
      'Edisi Resmi · Enkripsi Offline · Sampel Gratis',
      'Official Edition · Encrypted Offline · Free Sample',
      'إصدار رسمي · تشفير أوفلاين · عيّنة مجانية');

  // ── Slide 4: Mutalaah, Sorotan & Ekspor ──
  static String get p4Title => _l(
      'Telusuri bab, sorot faedah, dan ekspor catatan.',
      'Browse chapters, highlight insights, and export notes.',
      'تصفّح الفصول، ظلل الفوائد، وصدّر ملاحظاتك.');
  static String get p4Body => _l(
      'Lompat lewat daftar isi, klik catatan kaki seketika, beri sorotan warna pada teks Reflow, lalu ekspor ke Markdown.',
      'Jump via table of contents, inspect footnotes instantly, highlight Reflow passages, and export to Markdown.',
      'انتقل عبر الفهرس، طالع الحواشي فورًا، ظلل النصوص المنسابة، وصدّر فوائدك بصيغة Markdown.');
  static String get p4Note => _l(
      'Tersedia juga pemutar Audio Dars per bab serta pencarian cepat ⌘K di seluruh isi kitab.',
      'Includes per-chapter Audio Dars playback and instant ⌘K search across every owned book.',
      'يتضمّن أيضًا دروسًا صوتية وبحثًا سريعًا عبر لوحة المفاتيح في جميع الكتب.');
  static String get p4Question => _l('Cari ⌘K: الأسس والمنطلقات',
      'Search ⌘K: الأسس والمنطلقات', 'بحث: الأسس والمنطلقات');
  static String get p4Explain => _l('Halaman Cetak · ص ٢٤',
      'Printed Page · p. 24', 'الصفحة المطبوعة · ص ٢٤');
  static String get p4Passage => _l('Teks Reflow, Sorotan & Hasyiyah',
      'Reflow, Highlights & Footnotes', 'النص المنساب والتظليل والحاشية');
  static String get p4Reference => _l('Syarh al-Usus · Pelajaran 1 · Hal. 24',
      'Syarh al-Usus · Lesson 1 · p. 24', 'شرح الأسس · الدرس ١ · ص ٢٤');

  // ── Slide 5: Amanah & Privasi ──
  static String get p5Title => _l('Amanah ilmu & privasi terjaga.',
      'Knowledge protected, privacy respected.',
      'أمانة العلم وخصوصيتك محفوظة.');
  static String get p5Body => _l(
      'Kitab yang sudah diunduh dapat dibaca sepenuhnya offline tanpa iklan maupun pelacakan pihak ketiga.',
      'Downloaded books work completely offline with zero ads and zero third-party tracking.',
      'الكتب المحمّلة تُقرأ دون إنترنت بالكامل، ولا نبيع بياناتك ولا نتتبّع قراءتك للإعلانات.');
  static String get p5Note => _l(
      'Lisensi terenkripsi terikat pada perangkat Anda untuk menjaga hak karya ilmiah, sementara catatan tetap milik Anda.',
      'Encrypted licenses are bound to your own devices to protect scholarly work, while your notes remain yours.',
      'التراخيص المشفّرة مرتبطة بأجهزتك صونًا لحقوق المؤلف، وملاحظاتك محفوظة لك وحدك.');
  static List<String> get p5Promises => [
        _l('Baca kitab penuh offline setelah diunduh',
            'Read full books offline once downloaded',
            'قراءة كاملة بلا إنترنت بعد التحميل'),
        _l('Tanpa iklan dan tanpa pelacakan pihak ketiga',
            'No ads and no third-party tracking',
            'بلا إعلانات ولا تتبّع من أطراف أخرى'),
        _l('Markah, catatan, dan sorotan tersinkronisasi antar perangkat',
            'Bookmarks, notes, and highlights stay synced',
            'تزامن العلامات والملاحظات والتظليلات بين أجهزتك'),
        _l('Sampel 30 halaman gratis sebelum membeli kitab',
            'Free 30-page sample before purchasing',
            'عيّنة مجانية من ٣٠ صفحة قبل الشراء'),
        _l('Ekspor catatan ke Markdown & kelola perangkat di tab Akun',
            'Export notes to Markdown & manage devices in Account',
            'تصدير الملاحظات إلى Markdown وإدارة أجهزتك من تبويب الحساب'),
      ];
}
