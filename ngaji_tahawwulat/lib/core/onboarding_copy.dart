import 'localization.dart';

/// Teks pengenalan Maktabah Fikih Tahawwulat dalam tiga bahasa (ID, EN, AR).
abstract final class OnboardingCopy {
  static String get next => Loc.pick('Lanjut', 'Next', 'التالي');
  static String get start => Loc.pick('Mulai', 'Get Started', 'ابدأ الآن');
  static String get skip => Loc.pick('Lewati', 'Skip', 'تخطي');
  static String get close => Loc.pick('Tutup', 'Close', 'إغلاق');
  static String get replayTitle => Loc.pick(
        'Pengenalan aplikasi',
        'App tour',
        'التعريف بالتطبيق',
      );
  static String get replaySubtitle => Loc.pick(
        'Lihat sekilas fitur utama Maktabah Fikih Tahawwulat',
        'Explore the main features of Maktabah Fikih Tahawwulat',
        'تعرّف على أبرز مزايا مكتبة فقه التحولات',
      );

  static String get p1Kicker => Loc.pick(
        'MAKTABAH FIKIH TAHAWWULAT',
        'FIQH AL-TAHAWWULAT LIBRARY',
        'مكتبة فقه التحوّلات',
      );
  static String get p1Title => Loc.pick(
        'Seluruh kitab Fikih Tahawwulat dalam satu aplikasi',
        'The complete Fiqh al-Tahawwulat library in one app',
        'مكتبة فقه التحوّلات الكاملة في تطبيق واحد',
      );
  static String get p1Body => Loc.pick(
        'Himpunan lengkap kitab ushul, syarah, risalah, hingga seri Al-Marsad an-Nabawi yang terus bertambah otomatis. Siap dibaca tanpa internet bersama edisi khusus Syarh al-Usus wa al-Munthalaqat.',
        'A growing collection of core texts, commentaries, treatises, and Al-Marsad an-Nabawi that updates automatically. Read offline anytime alongside the special edition of Syarh al-Usus.',
        'مجموعة متكاملة ومتجددة من المتون والشروح والرسائل وسلسلة المرصد النبوي؛ جاهزة للقراءة دون إنترنت إلى جانب الطبعة الخاصة من شرح الأسس والمنطلقات.',
      );

  static String get p2Title => Loc.pick(
        'Nyaman dibaca di berbagai suasana',
        'Comfortable reading in any light',
        'قراءة مريحة في كل وقت وإضاءة',
      );
  static String get p2Body => Loc.pick(
        'Pilih warna halaman Putih, Krem, atau Mode Malam agar mata tetap nyaman, lalu atur tampilan satu halaman, gulir ke bawah, atau dua halaman berdampingan.',
        'Switch between White, Cream, or Night mode for easy reading, and choose Single Page, Vertical Scroll, or Two-Page Spread layouts.',
        'اختر لون الصفحة المناسب لعينيك بين الأبيض أو الدافئ أو الليلي، وتنقّل بسهولة بين عرض الصفحة الواحدة أو التمرير العمودي أو الصفحتين.',
      );

  static String get p3Title => Loc.pick(
        'Cari kata dan kalimat di semua kitab',
        'Search words and phrases across all books',
        'ابحث بالكلمة والعبارة في جميع الكتب',
      );
  static String get p3Body => Loc.pick(
        'Temukan kata atau potongan kalimat Arab di seluruh kitab sekaligus tanpa perlu mengetik harakat. Setiap hasil menampilkan cuplikan kalimat dan nomor halamannya.',
        'Find any Arabic word or phrase across the entire library without typing diacritics. Every result shows the matching line and exact page.',
        'اعثر على أي كلمة أو عبارة عربية في جميع الكتب دون الحاجة إلى التشكيل، مع عرض السياق ورقم الصفحة مباشرة.',
      );

  static String get p4Title => Loc.pick(
        'Lanjut baca dan simpan catatan di semua perangkat',
        'Keep your progress and notes everywhere',
        'احفظ موضع قراءتك وملاحظاتك أينما كنت',
      );
  static String get p4Body => Loc.pick(
        'Halaman terakhir, markah bacaan, dan catatan pribadi tersimpan otomatis hingga di 3 perangkat. Tambahan kitab dan perbaikan edisi juga hadir otomatis.',
        'Your last read page, bookmarks, and personal notes stay synced across up to 3 devices, while new books and updated editions arrive automatically.',
        'تُحفظ آخر صفحة قرأتها وعلاماتك وملاحظاتك تلقائيًا عبر ٣ أجهزة، مع وصول الكتب والإصدارات الجديدة مباشرة.',
      );

  static String get p2SampleArabic =>
      'بِسْمِ اللَّهِ الرَّحْمَٰنِ الرَّحِيمِ ۝ فقهُ التحوُّلاتِ قراءةٌ شرعيَّةٌ ناطقةٌ لسننِ المتغيِّراتِ بينَ ثوابتِ الدينِ وأشراطِ الساعة.';
  static String get p2SampleCaption => Loc.pick(
        'Ketuk pilihan warna di atas untuk mencoba',
        'Tap a theme above to preview',
        'جرّب اختيار لون الصفحة أعلاه للمعاينة',
      );

  static List<String> get p4Checklist => [
        Loc.pick(
          'Halaman terakhir dan daftar kitab yang sudah dibaca tersimpan rapi',
          'Reading progress and finished books stay neatly tracked',
          'حفظ تلقائي لآخر صفحة قرأتها والكتب المكتملة',
        ),
        Loc.pick(
          'Daftar isi lengkap, markah halaman, dan catatan pribadi',
          'Clean table of contents, bookmarks, and personal study notes',
          'فهارس مرتّبة، علامات مرجعية، وملاحظات شخصية',
        ),
        Loc.pick(
          'Bisa dibaca tanpa internet dan tersinkron hingga 3 perangkat',
          'Read offline anytime and stay synced on up to 3 devices',
          'قراءة دون إنترنت مع مزامنة سلسة عبر ٣ أجهزة',
        ),
      ];
}
