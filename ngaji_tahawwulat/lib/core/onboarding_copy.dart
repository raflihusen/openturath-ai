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
      'Maktabah 44 kitab Fikih Tahawwulat dalam genggaman.',
      'A 44-volume Fiqh al-Tahawwulat library, in your hands.',
      'مكتبة ٤٤ كتابًا في فقه التحوّلات بين يديك.');
  static String get p1Body => _l(
      'Baca 44 karya otentik Al-Habib Abu Bakr al-\'Adni bin \'Ali al-Masyhur dalam antarmuka monokrom yang tenang, presisi halaman cetak, dan cepat dicari.',
      'Read 44 authentic volumes by Al-Habib Abu Bakr al-\'Adni ibn \'Ali al-Masyhur in a calm monochrome workspace with exact printed pagination and instant search.',
      'اقرأ ٤٤ مصنّفًا أصيلًا للحبيب أبي بكر العدني بن علي المشهور في واجهة أحادية اللون هادئة، مطابقة للترقيم المطبوع وسريعة البحث.');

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
          _l('Pencarian Arab instan lintas 44 kitab tanpa harakat',
              'Instant Arabic search across 44 books without diacritics',
              'بحث عربي فوري عبر ٤٤ كتابًا بدون تشكيل'),
        ),
        (
          _l('Layar ramai & daftar isi acak',
              'Cluttered chrome & broken chapter trees',
              'واجهة مزدحمة وفهارس غير دقيقة'),
          _l('Desain monokrom bersih, 6 tema baca, & fihris presisi',
              'Minimal monochrome design, 6 paper tones, & verified TOC',
              'تصميم أحادي نظيف، ٦ أوضاع للقراءة، وفهرسة محقّقة'),
        ),
        (
          _l('Berkas mentah rentan dieksploitasi',
              'Unprotected raw documents & leaks',
              'ملفات خام معرّضة للتسريب والاستغلال'),
          _l('Brankas .otbook AES-256 & indeks HMAC tanpa teks mentah',
              'AES-256 .otbook vault & Blinded HMAC index with zero text leak',
              'خزنة مشفّرة وفهرس معمّى دون تسريب أي نص'),
        ),
      ];

  // ── Slide 3: Koleksi Resmi ──
  static String get p3Title => _l('Empat puluh empat kitab dalam satu rak.',
      'Forty-four volumes on one curated shelf.',
      'أربعة وأربعون كتابًا في رفّ واحد.');
  static String get p3Body => _l(
      'Akses 43 kitab matan, risalah, dan marsad secara gratis langsung di aplikasi, serta Syarh al-Usus wa al-Munthalaqat melalui akses penuh atau bundel.',
      'Access 43 foundational treatises and marsad works free inside the library, plus Syarh al-Usus wa al-Munthalaqat via single unlock or full bundle.',
      'تصفّح ٤٣ كتابًا من المتون والرسائل والمراصد مجانًا داخل المكتبة، مع «شرح الأسس والمنطلقات» منفردًا أو ضمن الحزمة الكاملة.');
  static List<String> get p3Fields => [
        _l('Ushul Tahawwulat', 'Foundations', 'أصول التحولات'),
        _l('Syarah & Manzumah', 'Commentaries', 'الشروح والمنظومات'),
        _l('Dakwah & Tarbiyah', 'Da\'wah & Tarbiyah', 'الدعوة والتربية'),
        _l('Tarikh & Marsad', 'History & Marsad', 'التاريخ والمراصد'),
        _l('44 Kitab Terintegrasi', '44 Integrated Books', '٤٤ كتابًا متكاملًا'),
      ];
  static String get p3Exclusive => _l(
      '43 Kitab Gratis · Syarh al-Usus Premium · Brankas Offline',
      '43 Free Books · Premium Syarh al-Usus · Encrypted Vault',
      '٤٣ كتابًا مجانيًّا · شرح الأسس المميّز · خزنة أوفلاين');

  // ── Slide 4: Mutalaah, Pencarian & Markah ──
  static String get p4Title => _l(
      'Cari lintas kitab, tandai bab, dan ekspor catatan.',
      'Search across books, bookmark chapters, and export notes.',
      'ابحث عبر الكتب، وثّق الفوائد، وصدّر ملاحظاتك.');
  static String get p4Body => _l(
      'Lompat langsung dari hasil pencarian ke halaman PDF kitab, pasang markah per bab, tulis catatan kajian, lalu ekspor ke Markdown.',
      'Jump straight from search results to the exact PDF page, bookmark key chapters, take study notes, and export cleanly to Markdown.',
      'انتقل مباشرة من نتائج البحث إلى صفحة الكتاب، واحفظ العلامات، ودوّن الفوائد، ثم صدّرها بصيغة Markdown.');
  static String get p4Note => _l(
      'Tersedia juga pencarian cepat ⌘K di seluruh 44 kitab serta mode baca 1 halaman, 2 halaman berdampingan RTL, dan gulir vertikal.',
      'Includes fast ⌘K search across all 44 volumes with single-page, RTL two-page spread, and vertical scroll reading modes.',
      'مع بحث سريع عبر لوحة المفاتيح في الكتب الـ٤٤، وأنماط قراءة فردية ومزدوجة من اليمين لليسار.');
  static String get p4Question => _l('Cari ⌘K: الأسس والمنطلقات',
      'Search ⌘K: الأسس والمنطلقات', 'بحث: الأسس والمنطلقات');
  static String get p4Explain => _l('Halaman Cetak · ص ٢٤',
      'Printed Page · p. 24', 'الصفحة المطبوعة · ص ٢٤');
  static String get p4Passage => _l('Pencarian 44 Kitab, Fihris & Catatan',
      '44-Book Search, TOC & Study Notes', 'البحث الشامل والفهرس والملاحظات');
  static String get p4Reference => _l('Syarh al-Usus · Daftar Isi · Hal. 24',
      'Syarh al-Usus · Table of Contents · p. 24', 'شرح الأسس · الفهرس · ص ٢٤');

  // ── Slide 5: Amanah & Privasi ──
  static String get p5Title => _l('Amanah ilmu & privasi terjaga.',
      'Knowledge protected, privacy respected.',
      'أمانة العلم وخصوصيتك محفوظة.');
  static String get p5Body => _l(
      'Kitab yang sudah diunduh dapat dibaca dan dicari secara offline tanpa iklan maupun pelacakan pihak ketiga.',
      'Downloaded books can be read and searched offline with zero ads and zero third-party tracking.',
      'الكتب المحمّلة تُقرأ ويُبحث فيها دون إنترنت بالكامل، بلا إعلانات ولا تتبّع.');
  static String get p5Note => _l(
      'Kontainer `.otbook` terenkripsi menjaga naskah dari eksploitasi massal sambil tetap menyimpan markah dan catatan kajian pribadi Anda.',
      'Encrypted `.otbook` containers shield raw texts from scraping while keeping your personal bookmarks and notes intact.',
      'الحاويات المشفّرة تحمي الأصول العلمية من الاستغلال وتحفظ علاماتك وملاحظاتك الشخصية.');
  static List<String> get p5Promises => [
        _l('Baca 44 kitab dengan TOC terverifikasi & penomoran cetak asli',
            'Read 44 volumes with verified TOC & authentic printed pages',
            'قراءة ٤٤ كتابًا بفهارس محقّقة وترقيم مطبوع أصلي'),
        _l('Cari isi kitab offline dengan indeks HMAC tanpa membocorkan naskah',
            'Search offline with Blinded HMAC index with zero plaintext leak',
            'بحث أوفلاين بفهرس معمّى دون كشف النص الخام'),
        _l('Markah dan catatan kajian tersimpan rapi & bisa diekspor',
            'Study bookmarks and notes stay organized and exportable',
            'حفظ العلامات والملاحظات مع إمكانية التصدير'),
        _l('Tanpa iklan, tanpa pelacak, dan mendukung mode terang & gelap',
            'Ad-free, tracker-free, with clean Light & Dark monochrome themes',
            'خالٍ من الإعلانات والتتبّع مع وضعَيْن نهاري وليلي'),
        _l('Kelola lisensi perangkat & kode akses di menu Pengaturan',
            'Manage device licenses and access codes in Settings',
            'إدارة الأجهزة ورموز التفعيل من صفحة الإعدادات'),
      ];
}
