import 'localization.dart';

/// Naskah Pengenalan Resmi Maktabah Fikih Tahawwulat — memaparkan khazanah 44 kitab,
/// kenyamanan pembaca naskah, pencarian frasa Syamilah presisi, serta progres khatam,
/// catatan sinkron, dan pembaruan konten otomatis.
abstract final class OnboardingCopy {
  static String get next => Loc.pick('Lanjut', 'Next', 'التالي');
  static String get start => Loc.pick('Masuk', 'Enter', 'دخول');
  static String get skip => Loc.pick('Lewati', 'Skip', 'تخطي');
  static String get close => Loc.pick('Tutup', 'Close', 'إغلاق');
  static String get replayTitle => Loc.pick(
        'Pengenalan aplikasi',
        'App tour',
        'التعريف بالتطبيق',
      );
  static String get replaySubtitle => Loc.pick(
        'Jelajahi fitur unggulan Maktabah Fikih Tahawwulat',
        'Explore the core features of Maktabah Fikih Tahawwulat',
        'تعرّف على مزايا مكتبة فقه التحولات',
      );

  static String get p1Kicker => Loc.pick(
        'MAKTABAH FIKIH TAHAWWULAT',
        'FIQH AL-TAHAWWULAT LIBRARY',
        'مكتبة فقه التحوّلات',
      );
  static String get p1Title => Loc.pick(
        '44 kitab autentik dalam satu maktabah digital terkurasi',
        '44 authentic volumes in one curated digital library',
        '٤٤ كتابًا موثّقًا في مكتبةٍ رقميّةٍ متكاملة',
      );
  static String get p1Body => Loc.pick(
        'Menghimpun khazanah Ushul, Syarah, Risalah, dan seri Al-Marsad an-Nabawi karya al-Habib Abu Bakr al-\'Adni, dengan 43 kitab siap dibaca offline serta edisi induk Syarh al-Usus wa al-Munthalaqat.',
        'Bringing together Foundations, Commentaries, Treatises, and Al-Marsad an-Nabawi by al-Habib Abu Bakr al-\'Adni, with 43 volumes ready offline plus the flagship Syarh al-Usus.',
        'تجمع متون الأصول والشروح والرسائل وسلسلة المرصد النبوي للحبيب أبي بكر العدني، مع ٤٣ كتابًا جاهزًا للقراءة دون اتصال.',
      );

  static String get p2Title => Loc.pick(
        'Ruang mutalaah nyaman dengan kendali kertas & tata letak',
        'Comfortable reading canvas with multi-layout & paper presets',
        'بيئة مطالعة مريحة بألوان الورق وأنماط العرض المتعددة',
      );
  static String get p2Body => Loc.pick(
        'Ganti nuansa kertas Putih Asli, Shamwa Krem, atau Malam Cerdas sesuai pencahayaan, lengkapi dengan mode Satu Halaman, Gulir Vertikal, atau Dua Halaman berdampingan.',
        'Switch smoothly between Pure White, Warm Shamwa, or Night Ink with Single Page, Vertical Scroll, or Two-Page Spread layouts.',
        'بدّل بسهولة بين الورق الأبيض الناصع أو الشموا الدافئ أو الليلي الهادئ مع أوضاع الصفحة الواحدة والتمرير العمودي والصفحتين.',
      );

  static String get p3Title => Loc.pick(
        'Pencarian frasa persis ala Maktabah Syamilah',
        'Exact phrase search inspired by Maktabah Syamilah',
        'بحثٌ نصّيٌّ دقيقٌ بالعبارة على نمط المكتبة الشاملة',
      );
  static String get p3Body => Loc.pick(
        'Cari satu kata atau rangkaian frasa Arab lintas 44 kitab dalam sekejap tanpa terhambat harakat; kata kunci langsung disorot bersama konteks kalimat sebelum dan sesudahnya.',
        'Search words or exact Arabic phrases across all 44 volumes regardless of diacritics; results highlight every match inside its surrounding sentence context.',
        'ابحث بالكلمة أو العبارة العربية المطابقة عبر ٤٤ كتابًا في لحظات مع تظليل الكلمة داخل سياقها قبلها وبعدها.',
      );

  static String get p4Title => Loc.pick(
        'Jejak khatam, catatan terenkripsi, & pembaruan otomatis',
        'Reading completion tracking, encrypted vault & seamless sync',
        'متابعة الإنجاز، حفظ الملاحظات، والمزامنة والتحديث التلقائي',
      );
  static String get p4Body => Loc.pick(
        'Pantau persentase kitab yang telah dan sedang dibaca layaknya rak pribadi, sinkronkan markah & catatan hingga 3 perangkat, dan terima kitab atau edisi baru langsung tanpa instal ulang aplikasi.',
        'Track finished and ongoing books with collection completion metrics, sync bookmarks and notes across up to 3 devices, and receive new books seamlessly over the air.',
        'تابع نسبة إنجازك في قراءة الكتب والكتب المكتملة، وزامن الملاحظات والفواصل عبر ٣ أجهزة، مع وصول الكتب والإصدارات الجديدة تلقائيًا.',
      );

  static String get p2SampleArabic =>
      'بِسْمِ اللَّهِ الرَّحْمَٰنِ الرَّحِيمِ ۝ فقهُ التحوُّلاتِ قراءةٌ شرعيَّةٌ ناطقةٌ لسننِ المتغيِّراتِ بينَ ثوابتِ الدينِ وأشراطِ الساعة.';
  static String get p2SampleCaption => Loc.pick(
        'Pratinjau langsung: ketuk tema kertas di atas untuk mencoba',
        'Live interactive preview: tap any paper preset above',
        'معاينة حيّة: اختر لون الورق أعلاه للتجربة',
      );

  static List<String> get p4Checklist => [
        Loc.pick(
          'Progres khatam kitab & ringkasan bacaan ala Apple Books',
          'Book completion badges & collection reading percentage',
          'متابعة الكتب المقروءة ونسبة الإنجاز الشاملة في المكتبة',
        ),
        Loc.pick(
          'Daftar isi (Fahras) terkalibrasi, markah, catatan, & ekspor Markdown',
          'Calibrated tables of contents, bookmarks, notes & Markdown export',
          'فهارس عربية مضبوطة، فواصل مرجعية، وملاحظات قابلة للتصدير',
        ),
        Loc.pick(
          'Baca kapan saja tanpa internet & pembaruan kitab otomatis di hingga 3 perangkat',
          'Read anytime offline & receive seamless book updates across up to 3 devices',
          'قراءة ميسّرة دون اتصال مع وصول الكتب والتحديثات عبر ٣ أجهزة',
        ),
      ];
}
