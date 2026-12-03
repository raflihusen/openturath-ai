import 'localization.dart';

/// Teks pengenalan aplikasi (onboarding) 3 Pilar Ngaji Tahawwulat dalam tiga bahasa:
/// Komunitas Artikel, Modul Terstruktur PDF + TOC, dan Pustaka Kitab Offline.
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
      'Lihat kembali lima slide pengenalan 3 pilar',
      'Watch the five intro slides again',
      'شاهد شرائح التعريف الخمس من جديد');

  // ── Slide 1: 3 Pilar Utama ──
  static String get p1Kicker => 'NGAJI TAHAWWULAT';
  static String get p1Title => _l(
      'Komunitas, modul belajar, dan pustaka kitab dalam satu ruang tenang.',
      'Community, structured courses, and encrypted library in one quiet space.',
      'المجتمع، والمناهج التعليمية، ومكتبة الكتب في مساحة واحدة هادئة.');
  static String get p1Body => _l(
      'Ikuti tulisan kajian terbaru, pelajari modul Fikih Tahawwulat bertahap dengan PDF & TOC, serta mutalaah kitab offline.',
      'Follow new scholarly essays, study structured Fiqh al-Tahawwulat modules with PDF & TOC, and read encrypted books offline.',
      'تابع المقالات العلمية، وادرس وحدات فقه التحولات المنظّمة بملفات PDF والفهارس، وطالع الكتب دون إنترنت.');

  // ── Slide 2: Komunitas & Pembaca Ilmiah ──
  static String get p2Title => _l(
      'Dirancang khusus untuk thalibul ilmi, bukan sekadar pembaca PDF.',
      'Built for serious students, not just another PDF viewer.',
      'مصمّم لطالب العلم، وليس مجرّد قارئ PDF تقليدي.');
  static String get p2Left =>
      _l('Cara Lama', 'Scattered Tools', 'الطريقة التقليدية');
  static String get p2Right => 'Ngaji Tahawwulat';
  static List<(String, String)> get p2Rows => [
        (
          _l('Artikel tersebar di grup chat & mudah tenggelam',
              'Essays lost inside noisy group chats',
              'المقالات متناثرة في مجموعات الدردشة وتضيع سريعًا'),
          _l('Ruang Komunitas rapi: artikel, diskusi, suka & kartu kutipan',
              'Quiet Community feed: articles, threaded Q&A & quote cards',
              'فضاء مجتمعي منظّم: مقالات ونقاشات وبطاقات اقتباس'),
        ),
        (
          _l('Materi modul & PDF lepas tanpa jejak belajar',
              'Loose PDFs with no curriculum or progress',
              'ملفات PDF مبعثرة بلا منهج ولا متابعة للإنجاز'),
          _l('Modul terstruktur per bab dengan TOC, progres & tanya jawab',
              'Structured courses with PDF TOC, progress & lesson Q&A',
              'وحدات منظّمة بالفصول والفهارس ومتابعة الإنجاز'),
        ),
        (
          _l('Kitab Arab sulit dicari & tidak ada catatan kaki',
              'Unsearchable Arabic scans without footnotes',
              'كتب عربية يتعذّر البحث فيها وبلا حواشٍ منظّمة'),
          _l('Pencarian FTS5 tanpa harakat, Reflow Arab & brankas offline',
              'Diacritic-free FTS5 search, Arabic Reflow & offline vault',
              'بحث عربي فوري بدون تشكيل، نص منساب، وخزنة أوفلاين'),
        ),
      ];

  // ── Slide 3: Tiga Pilar Keilmuan ──
  static String get p3Title => _l('Tiga pilar belajar yang saling terhubung.',
      'Three connected pillars of study.',
      'ثلاث ركائز علمية متكاملة.');
  static String get p3Body => _l(
      'Setiap artikel di Komunitas dapat langsung merujuk ke modul belajar dan halaman kitab asli Fikih Tahawwulat.',
      'Every Community essay links directly into structured courses and the original Fiqh al-Tahawwulat texts.',
      'يرتبط كل مقال في المجتمع مباشرةً بالوحدات التعليمية والكتب الأصلية في فقه التحولات.');
  static List<String> get p3Fields => [
        _l('Komunitas Artikel', 'Community Essays', 'مقالات المجتمع'),
        _l('Modul PDF + TOC', 'PDF + TOC Modules', 'وحدات PDF وفهارس'),
        _l('Syarh al-Usus', 'Syarh al-Usus', 'شرح الأسس والمنطلقات'),
        _l('Catatan & Sorotan', 'Notes & Highlights', 'الملاحظات والتظليل'),
        _l('Pencarian 3 Pilar', 'Unified Search', 'البحث الموحّد'),
      ];
  static String get p3Exclusive => _l(
      'Edisi Resmi · Enkripsi Offline · Bebas Gangguan',
      'Official Edition · Encrypted Offline · Distraction-Free',
      'إصدار رسمي · تشفير أوفلاين · بلا تشويش');

  // ── Slide 4: Mutalaah & Ekspor ──
  static String get p4Title => _l(
      'Baca tenang, sorot faedah, dan ekspor catatan.',
      'Read quietly, highlight insights, and export notes.',
      'اقرأ بهدوء، ظلل الفوائد، وصدّر ملاحظاتك.');
  static String get p4Body => _l(
      'Lompat lewat daftar isi, klik catatan kaki seketika, beri sorotan warna pada teks Reflow, lalu ekspor ke Markdown.',
      'Jump via table of contents, inspect footnotes instantly, highlight Reflow passages, and export to Markdown.',
      'انتقل عبر الفهرس، طالع الحواشي فورًا، ظلل النصوص المنسابة، وصدّر فوائدك بصيغة Markdown.');
  static String get p4Note => _l(
      'Tersedia pencarian cepat ⌘K lintas artikel, modul, kitab, dan ibarah Arab.',
      'Includes instant ⌘K search across articles, courses, books, and Arabic passages.',
      'يتضمّن بحثًا سريعًا شاملاً للمقالات والوحدات والكتب والعبارات العربية.');
  static String get p4Question => _l('Cari ⌘K: الأسس والمنطلقات',
      'Search ⌘K: الأسس والمنطلقات', 'بحث سريع: الأسس والمنطلقات');
  static String get p4Explain => _l('Halaman Cetak · ص ٢٤',
      'Printed Page · p. 24', 'الصفحة المطبوعة · ص ٢٤');
  static String get p4Passage => _l('Reflow, Sorotan & Hasyiyah',
      'Reflow, Highlights & Footnotes', 'النص المنساب والتظليل والحاشية');
  static String get p4Reference => _l('Syarh al-Usus · Pelajaran 1 · Hal. 24',
      'Syarh al-Usus · Lesson 1 · p. 24', 'شرح الأسس · الدرس ١ · ص ٢٤');

  // ── Slide 5: Amanah & Privasi ──
  static String get p5Title => _l('Amanah ilmu & privasi terjaga.',
      'Knowledge protected, privacy respected.',
      'أمانة العلم وخصوصيتك محفوظة.');
  static String get p5Body => _l(
      'Kitab dan PDF modul yang diunduh dapat dipelajari sepenuhnya offline tanpa iklan maupun pelacakan pihak ketiga.',
      'Downloaded books and course PDFs work completely offline with zero ads and zero third-party tracking.',
      'الكتب وملفات الوحدات المحمّلة تُقرأ دون إنترنت بالكامل بلا إعلانات ولا تتبّع.');
  static String get p5Note => _l(
      'Lisensi terenkripsi menjaga amanah karya ilmiah, sementara catatan, sorotan, dan markah tetap milik Anda sepenuhnya.',
      'Encrypted licenses safeguard scholarly work, while your notes, highlights, and bookmarks remain yours.',
      'التراخيص المشفّرة تصون أمانة التأليف العلمي، وملاحظاتك وعلاماتك محفوظة لك وحدك.');
  static List<String> get p5Promises => [
        _l('Baca kitab & PDF modul penuh tanpa internet',
            'Read books & course PDFs fully offline',
            'قراءة الكتب وملفات الوحدات كاملةً بلا إنترنت'),
        _l('Tanpa iklan, tanpa algoritma bising, tanpa pelacakan',
            'Zero ads, zero noisy algorithms, zero tracking',
            'بلا إعلانات ولا خوارزميات مزعجة ولا تتبّع'),
        _l('Markah, catatan, dan progres modul tersinkronisasi',
            'Bookmarks, notes, and course progress stay synced',
            'تزامن العلامات والملاحظات وتقدّم الوحدات'),
        _l('Ekspor catatan & sorotan ke Markdown kapan saja',
            'Export your notes & highlights to Markdown any time',
            'تصدير الملاحظات والتظليلات إلى Markdown في أي وقت'),
        _l('Akun & perangkat bisa dikelola kapan saja di tab Akun',
            'Manage account & devices any time in the Account tab',
            'يمكنك إدارة حسابك وأجهزتك في أي وقت من تبويب الحساب'),
      ];
}
