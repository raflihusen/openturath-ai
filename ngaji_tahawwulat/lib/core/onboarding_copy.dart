import 'localization.dart';

/// Naskah Resmi 4 Bab Pengenalan Interaktif Ngaji Tahawwulat (Try-Before-Enter):
/// 1. Kodeks Puzzle 44 Kitab
/// 2. Laboratorium Kertas & Huruf Naskh LotusHusenApp
/// 3. Pencarian Kilat Lintas Kitab ala Maktabah Syamilah
/// 4. Daftar Isi Rapi, Jejak Baca Otomatis, & Brankas Terenkripsi
abstract final class OnboardingCopy {
  static String get next => Loc.pick('Lanjut', 'Next', 'التالي');
  static String get start => Loc.pick('Masuk', 'Enter', 'دخول');
  static String get skip => Loc.pick('Lewati', 'Skip', 'تخطي');
  static String get close => Loc.pick('Tutup', 'Close', 'إغلاق');
  static String get replayTitle => Loc.pick(
        'Pengenalan aplikasi',
        'App walkthrough',
        'جولة تعريفية',
      );
  static String get replaySubtitle => Loc.pick(
        'Lihat kembali empat bab pengenalan Maktabah Fikih Tahawwulat',
        'Replay the four interactive Maktabah Fikih Tahawwulat chapters',
        'أعد استعراض الفصول الأربعة التفاعلية',
      );

  static String get p1Kicker => Loc.pick(
        'MAKTABAH FIKIH TAHAWWULAT',
        'FIQH AL-TAHAWWULAT LIBRARY',
        'مكتبة فقه التحولات',
      );
  static String get p1Title => Loc.pick(
        'Empat puluh empat kitab dalam satu tatanan utuh',
        'Forty-four curated volumes in one unified codex',
        'أربعة وأربعون كتابًا في بناءٍ علميٍّ متكامل',
      );
  static String get p1Body => Loc.pick(
        'Merangkai khazanah Ushul, Syarah, Dakwah, dan Marsad karya al-Habib Abu Bakr al-\'Adni, dengan 43 kitab matan dan risalah siap mutalaah offline.',
        'Bringing together Foundations, Commentaries, and Historical Chronicles with 43 core volumes ready offline.',
        'تجمع متون الأصول والشروح والدعوة والمراصد، مع ٤٣ كتابًا جاهزًا للمطالعة دون اتصال.',
      );

  static String get p2Title => Loc.pick(
        'Sentuh kertasnya, rasakan aksara Naskh-nya',
        'Touch the paper, test the scholarly Naskh script',
        'تلمّس الورق وجرّب خط النسخ العلمي',
      );
  static String get p2Body => Loc.pick(
        'Pilih langsung nuansa kertas Putih Asli, Shamwa Krem, atau Malam Cerdas di sebelah, didukung huruf Arab IBM Plex Sans Arabic yang tajam dan kontrol pembaca serba ikon yang bersih.',
        'Tap Pure White, Warm Shamwa, or Smart Night ink presets right here, paired with crisp IBM Plex Sans Arabic script and a serene icon-only reader bar.',
        'جرّب ألوان الورق أبيض ناصع أو شموا دافئ أو ليلي ذكي مباشرةً مع خط IBM Plex Sans Arabic الواضح وشريط قراءة أيقوني هادئ.',
      );

  static String get p3Title => Loc.pick(
        'Pencarian Syamilah dalam hitungan milidetik',
        'Instant Syamilah search across every volume',
        'بحثٌ شاملٌ كالمكتبة الشاملة في أجزاء من الثانية',
      );
  static String get p3Body => Loc.pick(
        'Cari kata atau frasa Arab persis ala Maktabah Syamilah tanpa terpengaruh harakat; cuplikan konteks Arab tampil seketika dan melompat tepat ke halaman kitab.',
        'Search exact Arabic words or phrases like Maktabah Syamilah regardless of diacritics, jump straight to matching contexts.',
        'ابحث بالكلمة أو العبارة العربية المطابقة تمامًا كما في المكتبة الشاملة لتظهر السياقات وتنتقل فورًا إلى موضعها.',
      );

  static String get p4Title => Loc.pick(
        'Daftar isi rapi, posisi baca terjaga',
        'Clean tables of contents, exact reading checkpoints',
        'فهارس محقّقة وموضع قراءة محفوظ بدقة',
      );
  static String get p4Body => Loc.pick(
        'Setiap kitab otomatis menyimpan halaman dan posisi gulir terakhir Anda. Di balik kenyamanan itu, seluruh naskah dilindungi brankas terenkripsi AES-256 tanpa bocor.',
        'Every book remembers your exact page and scroll spot while protecting authentic texts inside an AES-256 encrypted vault.',
        'يحفظ التطبيق آخر صفحة وموضع تمرير لكل كتاب مع حماية النصوص بخزنة مشفرة عالية الأمان.',
      );

  static String get p2SampleArabic =>
      'بِسْمِ اللَّهِ الرَّحْمَٰنِ الرَّحِيمِ ۝ فقهُ التحوُّلاتِ قراءةٌ شرعيَّةٌ ناطقةٌ لسننِ المتغيِّراتِ بينَ ثوابتِ الدينِ وأشراطِ الساعة.';
  static String get p2SampleCaption => Loc.pick(
        'Pratinjau langsung: klik tombol tema kertas di atas',
        'Live interactive preview: tap a paper swatch above',
        'معاينة حيّة: اختر لون الورق أعلاه',
      );

  static List<String> get p4Checklist => [
        Loc.pick(
          'Daftar isi (Fahras) terkalibrasi tanpa loncatan halaman',
          'Calibrated RTL tables of contents across all 44 volumes',
          'فهارس عربية مرتّبة بدقة لجميع الكتب',
        ),
        Loc.pick(
          'Simpan otomatis posisi terakhir halaman, rasio gulir, dan tata letak tiap kitab',
          'Auto-saved exact page, scroll position, and per-book reading layout',
          'حفظ تلقائي لآخر صفحة وموضع تمرير وتنسيق قراءة لكل كتاب',
        ),
        Loc.pick(
          'Brankas AES-256 + penanda kata terbutakan menjaga amanah ilmiah',
          'AES-256 streaming vault & zero plaintext Word exposure',
          'خزنة مشفرة تحفظ الأمانة العلمية من التسريب',
        ),
      ];
}
