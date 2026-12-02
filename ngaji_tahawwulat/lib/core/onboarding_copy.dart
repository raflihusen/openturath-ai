import 'localization.dart';

/// Teks pengenalan aplikasi (onboarding) Ngaji Tahawwulat dalam tiga bahasa.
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
  static String get replaySubtitle => _l('Lihat kembali lima slide pengenalan',
      'Watch the five intro slides again', 'شاهد شرائح التعريف الخمس من جديد');

  // ── Slide 1 ──
  static String get p1Kicker => 'NGAJI TAHAWWULAT';
  static String get p1Title => _l(
      'Maktabah kitab Fikih Tahawwulat dalam genggaman.',
      'The Fiqh al-Tahawwulat library, in your hands.',
      'مكتبة كتب فقه التحوّلات بين يديك.');
  static String get p1Body => _l(
      'Baca kitab-kitab mu\'tabar dengan halaman cetak asli atau mode teks Arab yang jernih dan nyaman.',
      'Read authentic works in their original printed layout or a crisp, comfortable Arabic reflow mode.',
      'اقرأ الكتب المعتمدة بهيئتها المطبوعة الأصلية أو بنمط النص المنساب الواضح المريح للعين.');

  // ── Slide 2 ──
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
          _l(
              '6 tema kertas, mode gelap, & mode teks reflow',
              '6 paper themes, dark ink mode, & reflow text',
              '٦ ألوان للورق، نمط ليلي مريح، ونص منساب'),
        ),
        (
          _l('Tanpa struktur kitab & rentan bocor',
              'No chapter tree & unprotected files',
              'بلا فهارس دقيقة وملفات معرّضة للتسريب'),
          _l(
              'Daftar isi 3 tingkat, catatan kaki, & brankas terenkripsi',
              '3-level TOC, footnotes, & encrypted offline vault',
              'فهرسة ثلاثية، حواشٍ محقّقة، وخزنة مشفّرة'),
        ),
      ];

  // ── Slide 3 ──
  static String get p3Title => _l('Seri Fikih Tahawwulat dalam satu rak.',
      'Fiqh al-Tahawwulat series on one shelf.',
      'سلسلة فقه التحوّلات في رفّ واحد.');
  static String get p3Body => _l(
      'Dimulai dari Syarh al-Usus wa al-Munthalaqat, dan koleksi kitab Fikih Tahawwulat lainnya akan terus bertambah.',
      'Starting with Syarh al-Usus wa al-Munthalaqat, with more Fiqh al-Tahawwulat works added over time.',
      'نبدأ بكتاب «شرح الأسس والمنطلقات»، وتنضم إليه تباعًا سائر مؤلفات فقه التحوّلات.');
  static List<String> get p3Fields => [
        _l('Syarh al-Usus', 'Syarh al-Usus', 'شرح الأسس والمنطلقات'),
        _l('Fikih Tahawwulat', 'Fiqh al-Tahawwulat', 'فقه التحولات'),
        _l('Sunnah & Sejarah', 'Sunnah & History', 'السنن والتاريخ'),
        _l('Mabahits Ilmiah', 'Scholarly Studies', 'مباحث علمية'),
        _l('Khutbah & Risalah', 'Treatises', 'رسائل ومحاضرات'),
      ];
  static String get p3Exclusive => _l('Edisi Resmi · Enkripsi Offline',
      'Official Edition · Encrypted Offline', 'إصدار رسمي · تشفير أوفلاين');

  // ── Slide 4 ──
  static String get p4Title => _l('Telusuri bab, baca, dan simpan faedah.',
      'Browse chapters, read, and keep notes.',
      'تصفّح الفصول، اقرأ، واحفظ الفوائد.');
  static String get p4Body => _l(
      'Lompat lewat daftar isi, cari ibarah Arab, buka catatan kaki, lalu simpan markah dan catatan kajian Anda.',
      'Jump via the table of contents, search Arabic passages, inspect footnotes, and save bookmarks and notes.',
      'انتقل عبر الفهرس، ابحث عن العبارات، طالع الحواشي، واحفظ العلامات والملاحظات.');
  static String get p4Note => _l(
      'Tersedia juga pemutar Audio Dars per bab serta penyesuaian ketebalan tinta dan font Arab.',
      'Includes per-chapter Audio Dars playback, adjustable ink boldness, and Arabic font choices.',
      'يتضمّن أيضًا دروسًا صوتية، والتحكم في سماكة الخط العربي ولون الورق.');
  static String get p4Question => _l('Cari: الأسس والمنطلقات',
      'Search: الأسس والمنطلقات', 'بحث: الأسس والمنطلقات');
  static String get p4Explain => _l('Halaman Cetak · ص ٢٤',
      'Printed Page · p. 24', 'الصفحة المطبوعة · ص ٢٤');
  static String get p4Passage =>
      _l('Teks Reflow & Hasyiyah', 'Reflow Text & Footnotes', 'النص المنساب والحاشية');
  static String get p4Reference => _l('Syarh al-Usus · Pelajaran 1 · Hal. 24',
      'Syarh al-Usus · Lesson 1 · p. 24', 'شرح الأسس · الدرس ١ · ص ٢٤');

  // ── Slide 5: amanah ──
  static String get p5Title => _l('Amanah ilmu & privasi terjaga.',
      'Knowledge protected, privacy respected.',
      'أمانة العلم وخصوصيتك محفوظة.');
  static String get p5Body => _l(
      'Kitab yang sudah diunduh dapat dibaca sepenuhnya offline tanpa melacak aktivitas baca Anda untuk iklan.',
      'Downloaded books work completely offline without tracking your reading for ads.',
      'الكتب المحمّلة تُقرأ دون إنترنت بالكامل، ولا نبيع بياناتك أو نتتبّع قراءتك للإعلانات.');
  static String get p5Note => _l(
      'Lisensi terenkripsi terikat pada perangkat Anda untuk menjaga hak karya ilmiah, sementara catatan tetap milik Anda.',
      'Encrypted licenses are bound to your own devices to protect the work, while your notes stay yours.',
      'التراخيص المشفّرة مرتبطة بأجهزتك صونًا لحقوق المؤلف، وملاحظاتك محفوظة لك وحدك.');
  static List<String> get p5Promises => [
        _l('Baca offline penuh setelah kitab diunduh',
            'Full offline reading once downloaded',
            'قراءة كاملة بلا إنترنت بعد التحميل'),
        _l('Tanpa iklan dan tanpa pelacakan pihak ketiga',
            'No ads and no third-party tracking',
            'بلا إعلانات ولا تتبّع من أطراف أخرى'),
        _l('Markah & catatan sinkron antar perangkat Anda',
            'Bookmarks & notes sync across your devices',
            'تزامن العلامات والملاحظات بين أجهزتك'),
        _l('Sampel 30 halaman gratis sebelum membeli',
            'Free 30-page sample before purchasing',
            'عيّنة مجانية من ٣٠ صفحة قبل الشراء'),
        _l(
            'Akun & perangkat bisa dikelola kapan saja di Profil',
            'Manage account & devices any time in Profile',
            'يمكنك إدارة حسابك وأجهزتك في أي وقت من الملف الشخصي'),
      ];
}
