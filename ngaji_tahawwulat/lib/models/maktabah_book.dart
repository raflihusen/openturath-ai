import 'dart:convert';

class BookAudioTrack {
  final String trackId;
  final String title;
  final String speaker;
  final int chapterPdfPage;
  final int durationSeconds;
  final String audioUrl;

  const BookAudioTrack({
    required this.trackId,
    required this.title,
    this.speaker = '',
    this.chapterPdfPage = 1,
    this.durationSeconds = 0,
    required this.audioUrl,
  });

  factory BookAudioTrack.fromJson(Map<String, dynamic> j) => BookAudioTrack(
        trackId: (j['track_id'] ?? '').toString(),
        title: (j['title'] ?? '').toString(),
        speaker: (j['speaker'] ?? '').toString(),
        chapterPdfPage: (j['chapter_pdf_page'] as num?)?.toInt() ?? 1,
        durationSeconds: (j['duration_seconds'] as num?)?.toInt() ?? 0,
        audioUrl: (j['audio_url'] ?? '').toString(),
      );

  Map<String, dynamic> toJson() => {
        'track_id': trackId,
        'title': title,
        'speaker': speaker,
        'chapter_pdf_page': chapterPdfPage,
        'duration_seconds': durationSeconds,
        'audio_url': audioUrl,
      };
}

class MaktabahBook {
  final String bookId;
  final int bookVersion;
  final String seriesId;
  final String seriesTitleId;
  final String seriesTitleAr;
  final String titleAr;
  final String titleId;
  final String titleEn;
  final String shortTitleAr;
  final String shortTitleId;
  final String authorAr;
  final String authorId;
  final String editorAr;
  final String publisherAr;
  final String language;
  final String synopsisAr;
  final String synopsisId;
  final int pageCount;
  final int printedPageOffset;
  final int samplePages;
  final String dimensionsCm;
  final int lessonsCount;
  final int footnotesCount;
  final int tocCount;
  final bool hasReflow;
  final bool isFree;
  final bool isOwned;
  final int priceIdr;
  final int regularPriceIdr;
  final double priceUsd;
  final int otbookSize;
  final String otbookSha256;
  final String sampleUrl;
  final String coverUrl;
  final List<BookAudioTrack> audioTracks;

  const MaktabahBook({
    required this.bookId,
    this.bookVersion = 1,
    this.seriesId = 'fikih_tahawwulat',
    this.seriesTitleId = 'Seri Fikih Tahawwulat',
    this.seriesTitleAr = 'سلسلة فقه التحولات',
    required this.titleAr,
    required this.titleId,
    this.titleEn = '',
    this.shortTitleAr = '',
    this.shortTitleId = '',
    required this.authorAr,
    this.authorId = '',
    this.editorAr = '',
    this.publisherAr = '',
    this.language = 'ar',
    this.synopsisAr = '',
    this.synopsisId = '',
    required this.pageCount,
    this.printedPageOffset = 0,
    this.samplePages = 30,
    this.dimensionsCm = '17 × 24 cm',
    this.lessonsCount = 0,
    this.footnotesCount = 0,
    this.tocCount = 0,
    this.hasReflow = false,
    this.isFree = false,
    this.isOwned = false,
    this.priceIdr = 0,
    this.regularPriceIdr = 0,
    this.priceUsd = 0,
    this.otbookSize = 0,
    this.otbookSha256 = '',
    this.sampleUrl = '',
    this.coverUrl = '',
    this.audioTracks = const [],
  });

  int toPrintedPage(int pdfPage) {
    if (pdfPage <= printedPageOffset) return pdfPage;
    return pdfPage - printedPageOffset;
  }

  int toPdfPage(int printedPage) {
    final target = printedPage + printedPageOffset;
    if (target < 1) return 1;
    if (target > pageCount) return pageCount;
    return target;
  }

  MaktabahBook copyWith({bool? isOwned}) => MaktabahBook(
        bookId: bookId,
        bookVersion: bookVersion,
        seriesId: seriesId,
        seriesTitleId: seriesTitleId,
        seriesTitleAr: seriesTitleAr,
        titleAr: titleAr,
        titleId: titleId,
        titleEn: titleEn,
        shortTitleAr: shortTitleAr,
        shortTitleId: shortTitleId,
        authorAr: authorAr,
        authorId: authorId,
        editorAr: editorAr,
        publisherAr: publisherAr,
        language: language,
        synopsisAr: synopsisAr,
        synopsisId: synopsisId,
        pageCount: pageCount,
        printedPageOffset: printedPageOffset,
        samplePages: samplePages,
        dimensionsCm: dimensionsCm,
        lessonsCount: lessonsCount,
        footnotesCount: footnotesCount,
        tocCount: tocCount,
        hasReflow: hasReflow,
        isFree: isFree,
        isOwned: isOwned ?? this.isOwned,
        priceIdr: priceIdr,
        regularPriceIdr: regularPriceIdr,
        priceUsd: priceUsd,
        otbookSize: otbookSize,
        otbookSha256: otbookSha256,
        sampleUrl: sampleUrl,
        coverUrl: coverUrl,
        audioTracks: audioTracks,
      );

  factory MaktabahBook.fromJson(Map<String, dynamic> j) {
    return MaktabahBook(
      bookId: (j['book_id'] ?? '').toString(),
      bookVersion: (j['book_version'] as num?)?.toInt() ?? 1,
      seriesId: (j['series_id'] ?? 'fikih_tahawwulat').toString(),
      seriesTitleId:
          (j['series_title_id'] ?? 'Seri Fikih Tahawwulat').toString(),
      seriesTitleAr: (j['series_title_ar'] ?? 'سلسلة فقه التحولات').toString(),
      titleAr: (j['title_ar'] ?? '').toString(),
      titleId: (j['title_id'] ?? '').toString(),
      titleEn: (j['title_en'] ?? '').toString(),
      shortTitleAr: (j['short_title_ar'] ?? '').toString(),
      shortTitleId: (j['short_title_id'] ?? '').toString(),
      authorAr: (j['author_ar'] ?? '').toString(),
      authorId: (j['author_id'] ?? '').toString(),
      editorAr: (j['editor_ar'] ?? '').toString(),
      publisherAr: (j['publisher_ar'] ?? '').toString(),
      language: (j['language'] ?? 'ar').toString(),
      synopsisAr: (j['synopsis_ar'] ?? '').toString(),
      synopsisId: (j['synopsis_id'] ?? '').toString(),
      pageCount: (j['page_count'] as num?)?.toInt() ?? 0,
      printedPageOffset: (j['printed_page_offset'] as num?)?.toInt() ?? 0,
      samplePages: (j['sample_pages'] as num?)?.toInt() ?? 30,
      dimensionsCm: (j['dimensions_cm'] ?? '17 × 24 cm').toString(),
      lessonsCount: (j['lessons_count'] as num?)?.toInt() ?? 0,
      footnotesCount: (j['footnotes_count'] as num?)?.toInt() ?? 0,
      tocCount: (j['toc_count'] as num?)?.toInt() ?? 0,
      hasReflow: j['has_reflow'] == true,
      isFree: j['is_free'] == true,
      isOwned: j['is_owned'] == true,
      priceIdr: (j['price_idr'] as num?)?.toInt() ?? 0,
      regularPriceIdr: (j['regular_price_idr'] as num?)?.toInt() ?? 0,
      priceUsd: (j['price_usd'] as num?)?.toDouble() ?? 0,
      otbookSize: (j['otbook_size'] as num?)?.toInt() ?? 0,
      otbookSha256: (j['otbook_sha256'] ?? '').toString(),
      sampleUrl: (j['sample_url'] ?? '').toString(),
      coverUrl: (j['cover_url'] ?? '').toString(),
      audioTracks: (j['audio_tracks'] as List? ?? [])
          .whereType<Map>()
          .map((e) => BookAudioTrack.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
    );
  }

  Map<String, dynamic> toJson() => {
        'book_id': bookId,
        'book_version': bookVersion,
        'series_id': seriesId,
        'series_title_id': seriesTitleId,
        'series_title_ar': seriesTitleAr,
        'title_ar': titleAr,
        'title_id': titleId,
        'title_en': titleEn,
        'short_title_ar': shortTitleAr,
        'short_title_id': shortTitleId,
        'author_ar': authorAr,
        'author_id': authorId,
        'editor_ar': editorAr,
        'publisher_ar': publisherAr,
        'language': language,
        'synopsis_ar': synopsisAr,
        'synopsis_id': synopsisId,
        'page_count': pageCount,
        'printed_page_offset': printedPageOffset,
        'sample_pages': samplePages,
        'dimensions_cm': dimensionsCm,
        'lessons_count': lessonsCount,
        'footnotes_count': footnotesCount,
        'toc_count': tocCount,
        'has_reflow': hasReflow,
        'is_free': isFree,
        'is_owned': isOwned,
        'price_idr': priceIdr,
        'regular_price_idr': regularPriceIdr,
        'price_usd': priceUsd,
        'otbook_size': otbookSize,
        'otbook_sha256': otbookSha256,
        'sample_url': sampleUrl,
        'cover_url': coverUrl,
        'audio_tracks': audioTracks.map((e) => e.toJson()).toList(),
      };

  static const Map<String, (String, String)> _shortFallbacks = {
    'syarh_al_usus': ('شرح الأسس', 'Syarh al-Usus'),
    'al_usus_wal_munthalaqat': ('الأسس والمنطلقات', 'Al-Usus wa al-Munthalaqat'),
    'al_iqlid': ('الإقليد', 'Al-Iqlid'),
    'an_nubdzah_as_sughra': ('النبذة الصغرى', 'An-Nubdzah as-Sughra'),
    'al_watsiqah': ('الوثيقة', 'Al-Watsiqah'),
    'dawair_al_iadah': ('دوائر الإعادة', "Dawa'ir al-I'adah"),
    'izhar_al_ilm_al_maknun': ('إظهار العلم المكنون', "Izhar al-'Ilm"),
    'al_masfufah_al_umm': ('المصفوفة الأم', 'Al-Masfufah al-Umm'),
    'baina_yadai_ad_dajjal': ('بين يدي الدجال', 'Baina Yadai ad-Dajjal'),
    'al_ihathah_wal_ihtiyath': ('الإحاطة والاحتياط', 'Al-Ihathah wa al-Ihtiyath'),
    'al_utruhah': ('الأطروحة', 'Al-Utruhah'),
    'at_talid_wat_tharif': ('التليد والطارف', 'At-Talid wa at-Tharif'),
    'fash_al_aqiq': ('فص العقيق', "Fash al-'Aqiq"),
    'az_zaubaah_al_asifah': ('الزوبعة العاصفة', "Az-Zauba'ah al-'Ashifah"),
    'al_mahya_al_wadhih': ('المهيع الواضح', "Al-Mahya' al-Wadhih"),
    'al_wishaj_al_masruj': ('الوشاج المسروج', 'Al-Wisyaj al-Masruj'),
    'al_rumuz_wal_ashabi': ('الرموز والأصابع', "Ar-Rumuz wa al-Ashabi'"),
    'al_idhah_wal_isyarah': ('الإيضاح والإشارة', 'Al-Idhah wa al-Isyarah'),
    'at_tanshis_al_matsbut': ('التنصيص المثبوت', 'At-Tanshish al-Matsbut'),
    'ihya_lughah_al_islam': ('إحياء لغة الإسلام', "Ihya' Lughah al-Islam"),
    'at_tabshirah_ad_dawiyyah': ('التبصرة الدعوية', "At-Tabshirah ad-Da'wiyyah"),
    'ihya_manhajiyah_an_namath': ('منهجية النمط الأوسط', 'Manhajiyah an-Namath'),
    'al_hujaj_al_bayyinat': ('الحجج البينات', 'Al-Hujaj al-Bayyinat'),
    'al_istiqdad_al_hatsitsah': ('الاستعداد الحثيثة', "Al-Isti'dad al-Hatsitsah"),
    'al_abniyah_al_fikriyah': ('الأبنية الفكرية', 'Al-Abniyah al-Fikriyah'),
    'al_marji_at_tarbawi': ('المرجع التربوي', "Al-Marji' at-Tarbawi"),
    'al_munasharah_wal_muazarah': ('المناصرة والمؤازرة', "Al-Munasharah wa al-Mu'azarah"),
    'inqadz_ma_yumkin': ('إنقاذ ما يمكن', 'Inqadz ma Yumkin'),
    'dalil_al_murid_as_salik': ('دليل المريد السالك', 'Dalil al-Murid as-Salik'),
    'risalah_syakhshiyah': ('رسالة شخصية', 'Risalah Syakhshiyah'),
    'salamah_ad_darain': ('سلامة الدارين', 'Salamah ad-Darain'),
    'syurut_al_ittishaf': ('شروط الاتصاف', 'Syurut al-Ittishaf'),
    'mabadi_as_suluk': ('مبادئ السلوك', "Mabadi' as-Suluk"),
    'manhaj_as_salamah': ('منهج السلامة', 'Manhaj as-Salamah'),
    'nafkh_ar_ruh': ('نفخ الروح', 'Nafkh ar-Ruh'),
    'at_takwin_al_adami': ('التكوين الآدمي', 'At-Takwin al-Adami'),
    'al_marsad_an_nabawi_1': ('المرصد النبوي ١', 'Al-Marsad an-Nabawi 1'),
    'al_marsad_an_nabawi_2': ('المرصد النبوي ٢', 'Al-Marsad an-Nabawi 2'),
    'al_marsad_an_nabawi_3': ('المرصد النبوي ٣', 'Al-Marsad an-Nabawi 3'),
    'al_marsad_an_nabawi_4': ('المرصد النبوي ٤', 'Al-Marsad an-Nabawi 4'),
    'ash_shiddiq_al_akbar': ('الصديق الأكبر', 'Ash-Shiddiq al-Akbar'),
    'al_mustasyriqun_wat_tanwiriyyun': ('المستشرقون والتنويريون', 'Al-Mustasyriqun'),
    'al_muwajahah_as_safirah': ('المواجهة السافرة', 'Al-Muwajahah as-Safirah'),
    'taqlib_al_ardh_al_khasyiah': ('تقليب الأرض الخاشعة', 'Taqlib al-Ardh'),
  };

  String get displayShortTitleAr {
    if (shortTitleAr.trim().isNotEmpty) return shortTitleAr.trim();
    return _shortFallbacks[bookId]?.$1 ?? titleAr;
  }

  String get displayShortTitleId {
    if (shortTitleId.trim().isNotEmpty) return shortTitleId.trim();
    return _shortFallbacks[bookId]?.$2 ?? titleId;
  }

  static final RegExp _editionTokenRe = RegExp(r'(?:الطبعة|طبعة|المحقق|المحقّق)');
  static final RegExp _publisherTokenRe =
      RegExp(r'(?:^|\s)(?:دار|مكتبة|مركز|فرع|منتديات|مؤسسة|مطبعة)');
  static final RegExp _noteTokenRe = RegExp(r'(?:رسالة|إصدار|مقالات|الجزء)');

  /// Memisahkan nama penerbit asli, informasi cetakan, dan keterangan edisi dari [publisherAr].
  ({String publisher, String edition, String releaseNote})
      get publicationDetails {
    final raw = publisherAr.trim();
    if (raw.isEmpty) {
      return (publisher: '', edition: '', releaseNote: '');
    }
    final parts = raw
        .split('·')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    final pubs = <String>[];
    final eds = <String>[];
    final notes = <String>[];

    for (final part in parts) {
      if (_publisherTokenRe.hasMatch(part)) {
        pubs.add(part);
      } else if (_editionTokenRe.hasMatch(part)) {
        eds.add(part);
      } else if (_noteTokenRe.hasMatch(part) || parts.length > 1) {
        if (part.contains('هـ') || part.contains('م') && eds.isNotEmpty) {
          eds.add(part);
        } else {
          notes.add(part);
        }
      } else {
        pubs.add(part);
      }
    }

    return (
      publisher: pubs.join(' · '),
      edition: eds.join(' · '),
      releaseNote: notes.join(' · '),
    );
  }

  bool get isExclusiveEdition => !isFree;
  bool get isTranslationEdition =>
      language != 'ar' && language.isNotEmpty;

  static const MaktabahBook syarhAlUsusFallback = MaktabahBook(
    bookId: 'syarh_al_usus',
    bookVersion: 2,
    seriesId: 'ushul_tahawwulat',
    seriesTitleId: 'Ushul Fikih Tahawwulat',
    seriesTitleAr: 'أصول فقه التحولات',
    titleAr: 'شرح الأسس والمنطلقات',
    titleId: 'Syarh al-Usus wa al-Munthalaqat',
    titleEn: 'Explanation of al-Usus wa al-Munthalaqat',
    shortTitleAr: 'شرح الأسس',
    shortTitleId: 'Syarh al-Usus',
    authorAr: 'الحبيب أبو بكر العدني بن علي المشهور',
    authorId: "Al-Habib Abu Bakr al-'Adni ibn 'Ali al-Masyhur",
    editorAr: 'رفلي حسين',
    publisherAr: '',
    language: 'ar',
    synopsisAr:
        'تسعةٌ وثلاثون درسًا علميًّا مستفيضًا في شرح كتاب «الأسس والمنطلقات» في فقه التحولات، مع ٧٧٨ حاشيةً محقّقةً و١١ مخططًا توضيحيًّا وخمسة فهارس علمية.',
    synopsisId:
        'Tiga puluh sembilan pelajaran ilmiah mendalam yang mensyarah kitab al-Usus wa al-Munthalaqat dalam disiplin Fikih Tahawwulat, lengkap dengan 778 catatan kaki tahkik, 11 infografis berwarna, dan 5 indeks ilmiah.',
    pageCount: 1207,
    printedPageOffset: 1,
    samplePages: 30,
    dimensionsCm: '17 × 24 cm',
    lessonsCount: 39,
    footnotesCount: 778,
    tocCount: 1109,
    hasReflow: false,
    isFree: false,
    isOwned: false,
    priceIdr: 149000,
    regularPriceIdr: 249000,
    priceUsd: 9.0,
    otbookSize: 22109868,
    otbookSha256:
        'a15060ae99ee907b74b85decac32b2a0486b2e9ea990719b85676c75fb151763',
  );
}

class MaktabahBundle {
  final String bundleId;
  final String titleId;
  final String titleAr;
  final String titleEn;
  final String descriptionId;
  final List<String> bookIds;
  final List<String> remainingBookIds;
  final int priceIdr;
  final int basePriceIdr;
  final int regularPriceIdr;
  final bool isFullyOwned;

  const MaktabahBundle({
    required this.bundleId,
    required this.titleId,
    this.titleAr = '',
    this.titleEn = '',
    this.descriptionId = '',
    required this.bookIds,
    required this.remainingBookIds,
    required this.priceIdr,
    required this.basePriceIdr,
    this.regularPriceIdr = 0,
    this.isFullyOwned = false,
  });

  factory MaktabahBundle.fromJson(Map<String, dynamic> j) => MaktabahBundle(
        bundleId: (j['bundle_id'] ?? '').toString(),
        titleId: (j['title_id'] ?? '').toString(),
        titleAr: (j['title_ar'] ?? '').toString(),
        titleEn: (j['title_en'] ?? '').toString(),
        descriptionId: (j['description_id'] ?? '').toString(),
        bookIds: (j['book_ids'] as List? ?? []).map((e) => e.toString()).toList(),
        remainingBookIds: (j['remaining_book_ids'] as List? ?? [])
            .map((e) => e.toString())
            .toList(),
        priceIdr: (j['price_idr'] as num?)?.toInt() ?? 0,
        basePriceIdr: (j['base_price_idr'] as num?)?.toInt() ?? 0,
        regularPriceIdr: (j['regular_price_idr'] as num?)?.toInt() ?? 0,
        isFullyOwned: j['is_fully_owned'] == true,
      );

  Map<String, dynamic> toJson() => {
        'bundle_id': bundleId,
        'title_id': titleId,
        'title_ar': titleAr,
        'title_en': titleEn,
        'description_id': descriptionId,
        'book_ids': bookIds,
        'remaining_book_ids': remainingBookIds,
        'price_idr': priceIdr,
        'base_price_idr': basePriceIdr,
        'regular_price_idr': regularPriceIdr,
        'is_fully_owned': isFullyOwned,
      };
}

class TocEntry {
  final int id;
  final int level;
  final String title;
  final int pdfPage;
  final int printedPage;

  const TocEntry({
    required this.id,
    required this.level,
    required this.title,
    required this.pdfPage,
    required this.printedPage,
  });

  factory TocEntry.fromJson(Map<String, dynamic> j) => TocEntry(
        id: (j['id'] as num?)?.toInt() ?? 0,
        level: (j['level'] as num?)?.toInt() ?? 1,
        title: (j['title'] ?? '').toString(),
        pdfPage: (j['pdf_page'] as num?)?.toInt() ?? 1,
        printedPage: (j['printed_page'] as num?)?.toInt() ?? 1,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'level': level,
        'title': title,
        'pdf_page': pdfPage,
        'printed_page': printedPage,
      };
}

class BookSearchHit {
  final String bookId;
  final String bookTitle;
  final int pdfPage;
  final int printedPage;
  final String chapter;
  final String snippet;
  final int relevanceScore;

  const BookSearchHit({
    required this.bookId,
    required this.bookTitle,
    required this.pdfPage,
    required this.printedPage,
    required this.chapter,
    required this.snippet,
    this.relevanceScore = 0,
  });
}

class ReflowBlock {
  final String type; // 'heading' | 'paragraph' | 'quote' | 'table' | 'image'
  final int level;
  final String text;
  final List<String> fnRefs;
  final List<List<String>> rows;
  final String imageSrc;
  final String imageAlt;
  final int pdfPage;
  final int printedPage;

  const ReflowBlock({
    required this.type,
    this.level = 1,
    this.text = '',
    this.fnRefs = const [],
    this.rows = const [],
    this.imageSrc = '',
    this.imageAlt = '',
    this.pdfPage = 1,
    this.printedPage = 1,
  });

  factory ReflowBlock.fromJson(Map<String, dynamic> j) => ReflowBlock(
        type: (j['type'] ?? 'paragraph').toString(),
        level: (j['level'] as num?)?.toInt() ?? 1,
        text: (j['text'] ?? '').toString(),
        fnRefs: (j['fn_refs'] as List? ?? []).map((e) => e.toString()).toList(),
        rows: (j['rows'] as List? ?? [])
            .map((r) => (r as List).map((c) => c.toString()).toList())
            .toList(),
        imageSrc: (j['src'] ?? '').toString(),
        imageAlt: (j['alt'] ?? '').toString(),
        pdfPage: (j['pdf_page'] as num?)?.toInt() ?? 1,
        printedPage: (j['printed_page'] as num?)?.toInt() ?? 1,
      );
}

class ReflowDocument {
  final List<ReflowBlock> blocks;
  final Map<String, String> footnotes;
  final Map<String, String> imagesBase64;

  const ReflowDocument({
    required this.blocks,
    required this.footnotes,
    required this.imagesBase64,
  });

  factory ReflowDocument.fromJson(Map<String, dynamic> j) {
    final rawBlocks = j['blocks'] as List? ?? [];
    final rawFn = j['footnotes'] as Map? ?? {};
    final rawImgs = j['images'] as Map? ?? {};
    return ReflowDocument(
      blocks: rawBlocks
          .whereType<Map>()
          .map((e) => ReflowBlock.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
      footnotes: rawFn.map((k, v) => MapEntry(k.toString(), v.toString())),
      imagesBase64: rawImgs.map((k, v) => MapEntry(k.toString(), v.toString())),
    );
  }
}

class BookPageBookmark {
  final String id;
  final String bookId;
  final String bookTitle;
  final int pdfPage;
  final int printedPage;
  final String chapterTitle;
  final String label;
  final DateTime createdAt;

  const BookPageBookmark({
    required this.id,
    required this.bookId,
    required this.bookTitle,
    required this.pdfPage,
    required this.printedPage,
    required this.chapterTitle,
    this.label = '',
    required this.createdAt,
  });

  factory BookPageBookmark.fromJson(Map<String, dynamic> j) => BookPageBookmark(
        id: (j['id'] ?? '').toString(),
        bookId: (j['book_id'] ?? '').toString(),
        bookTitle: (j['book_title'] ?? '').toString(),
        pdfPage: (j['pdf_page'] as num?)?.toInt() ?? 1,
        printedPage: (j['printed_page'] as num?)?.toInt() ?? 1,
        chapterTitle: (j['chapter_title'] ?? '').toString(),
        label: (j['label'] ?? '').toString(),
        createdAt: DateTime.tryParse((j['created_at'] ?? '').toString()) ??
            DateTime.now(),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'book_id': bookId,
        'book_title': bookTitle,
        'pdf_page': pdfPage,
        'printed_page': printedPage,
        'chapter_title': chapterTitle,
        'label': label,
        'created_at': createdAt.toIso8601String(),
      };
}

class BookPageNote {
  final String id;
  final String bookId;
  final String bookTitle;
  final int pdfPage;
  final int printedPage;
  final String chapterTitle;
  final String title;
  final String body;
  final DateTime updatedAt;

  const BookPageNote({
    required this.id,
    required this.bookId,
    required this.bookTitle,
    required this.pdfPage,
    required this.printedPage,
    required this.chapterTitle,
    required this.title,
    required this.body,
    required this.updatedAt,
  });

  factory BookPageNote.fromJson(Map<String, dynamic> j) => BookPageNote(
        id: (j['id'] ?? '').toString(),
        bookId: (j['book_id'] ?? '').toString(),
        bookTitle: (j['book_title'] ?? '').toString(),
        pdfPage: (j['pdf_page'] as num?)?.toInt() ?? 1,
        printedPage: (j['printed_page'] as num?)?.toInt() ?? 1,
        chapterTitle: (j['chapter_title'] ?? '').toString(),
        title: (j['title'] ?? '').toString(),
        body: (j['body'] ?? '').toString(),
        updatedAt: DateTime.tryParse((j['updated_at'] ?? '').toString()) ??
            DateTime.now(),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'book_id': bookId,
        'book_title': bookTitle,
        'pdf_page': pdfPage,
        'printed_page': printedPage,
        'chapter_title': chapterTitle,
        'title': title,
        'body': body,
        'updated_at': updatedAt.toIso8601String(),
      };
}

/// Sorotan (highlight) permanen pada paragraf teks Reflow Kitab.
class ReflowHighlight {
  final String id;
  final String bookId;
  final String bookTitle;
  final int blockIndex;
  final int pdfPage;
  final int printedPage;
  final String excerpt;
  final String colorKey; // 'archive' | 'manuscript' | 'marja'
  final String note;
  final DateTime createdAt;

  const ReflowHighlight({
    required this.id,
    required this.bookId,
    required this.bookTitle,
    required this.blockIndex,
    required this.pdfPage,
    required this.printedPage,
    required this.excerpt,
    this.colorKey = 'archive',
    this.note = '',
    required this.createdAt,
  });

  factory ReflowHighlight.fromJson(Map<String, dynamic> j) => ReflowHighlight(
        id: (j['id'] ?? '').toString(),
        bookId: (j['book_id'] ?? '').toString(),
        bookTitle: (j['book_title'] ?? '').toString(),
        blockIndex: (j['block_index'] as num?)?.toInt() ?? 0,
        pdfPage: (j['pdf_page'] as num?)?.toInt() ?? 1,
        printedPage: (j['printed_page'] as num?)?.toInt() ?? 1,
        excerpt: (j['excerpt'] ?? '').toString(),
        colorKey: (j['color_key'] ?? 'archive').toString(),
        note: (j['note'] ?? '').toString(),
        createdAt: DateTime.tryParse((j['created_at'] ?? '').toString()) ??
            DateTime.now(),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'book_id': bookId,
        'book_title': bookTitle,
        'block_index': blockIndex,
        'pdf_page': pdfPage,
        'printed_page': printedPage,
        'excerpt': excerpt,
        'color_key': colorKey,
        'note': note,
        'created_at': createdAt.toIso8601String(),
      };
}

class BookReadingProgress {
  final String bookId;
  final String bookTitle;
  final int pdfPage;
  final int printedPage;
  final int totalPages;
  final String chapterTitle;
  final double lastScrollRatio;
  final String layoutModeName;
  final double zoomScale;
  final bool fitWidth;
  final bool isCompleted;
  final DateTime? completedAt;
  final DateTime updatedAt;

  const BookReadingProgress({
    required this.bookId,
    required this.bookTitle,
    required this.pdfPage,
    required this.printedPage,
    required this.totalPages,
    required this.chapterTitle,
    this.lastScrollRatio = 0.0,
    this.layoutModeName = 'rtlSinglePage',
    this.zoomScale = 1.0,
    this.fitWidth = false,
    this.isCompleted = false,
    this.completedAt,
    required this.updatedAt,
  });

  double get fraction => isCompleted
      ? 1.0
      : (totalPages <= 0 ? 0.0 : (pdfPage / totalPages).clamp(0.0, 1.0));

  BookReadingProgress copyWith({
    int? pdfPage,
    int? printedPage,
    int? totalPages,
    String? chapterTitle,
    double? lastScrollRatio,
    String? layoutModeName,
    double? zoomScale,
    bool? fitWidth,
    bool? isCompleted,
    DateTime? completedAt,
    bool clearCompletedAt = false,
    DateTime? updatedAt,
  }) =>
      BookReadingProgress(
        bookId: bookId,
        bookTitle: bookTitle,
        pdfPage: pdfPage ?? this.pdfPage,
        printedPage: printedPage ?? this.printedPage,
        totalPages: totalPages ?? this.totalPages,
        chapterTitle: chapterTitle ?? this.chapterTitle,
        lastScrollRatio: lastScrollRatio ?? this.lastScrollRatio,
        layoutModeName: layoutModeName ?? this.layoutModeName,
        zoomScale: zoomScale ?? this.zoomScale,
        fitWidth: fitWidth ?? this.fitWidth,
        isCompleted: isCompleted ?? this.isCompleted,
        completedAt:
            clearCompletedAt ? null : (completedAt ?? this.completedAt),
        updatedAt: updatedAt ?? this.updatedAt,
      );

  factory BookReadingProgress.fromJson(Map<String, dynamic> j) =>
      BookReadingProgress(
        bookId: (j['book_id'] ?? '').toString(),
        bookTitle: (j['book_title'] ?? '').toString(),
        pdfPage: (j['pdf_page'] as num?)?.toInt() ?? 1,
        printedPage: (j['printed_page'] as num?)?.toInt() ?? 1,
        totalPages: (j['total_pages'] as num?)?.toInt() ?? 1,
        chapterTitle: (j['chapter_title'] ?? '').toString(),
        lastScrollRatio:
            ((j['last_scroll_ratio'] as num?)?.toDouble() ?? 0.0)
                .clamp(0.0, 1.0),
        layoutModeName:
            (j['layout_mode'] ?? 'rtlSinglePage').toString(),
        zoomScale:
            ((j['zoom_scale'] as num?)?.toDouble() ?? 1.0).clamp(0.5, 5.0),
        fitWidth: j['fit_width'] == true,
        isCompleted: j['is_completed'] == true,
        completedAt: DateTime.tryParse((j['completed_at'] ?? '').toString()),
        updatedAt: DateTime.tryParse((j['updated_at'] ?? '').toString()) ??
            DateTime.now(),
      );

  Map<String, dynamic> toJson() => {
        'book_id': bookId,
        'book_title': bookTitle,
        'pdf_page': pdfPage,
        'printed_page': printedPage,
        'total_pages': totalPages,
        'chapter_title': chapterTitle,
        'last_scroll_ratio': lastScrollRatio,
        'layout_mode': layoutModeName,
        'zoom_scale': zoomScale,
        'fit_width': fitWidth,
        'is_completed': isCompleted,
        'completed_at': completedAt?.toIso8601String() ?? '',
        'updated_at': updatedAt.toIso8601String(),
      };
}

class MaktabahBanner {
  final String bannerKey;
  final String badgeAr;
  final String badgeId;
  final String badgeEn;
  final String titleAr;
  final String titleId;
  final String titleEn;
  final String subtitleId;
  final String subtitleAr;
  final String subtitleEn;
  final String ctaLabelId;
  final String ctaLabelAr;
  final String ctaLabelEn;
  final String actionType;
  final String actionTarget;
  final String imageUrl;
  final String visualPreset; // 'book_spotlight' | 'syamilah_quote' | 'marsad_fan' | 'photo_hero'
  final List<String> accentBookIds;
  final int priority;

  const MaktabahBanner({
    required this.bannerKey,
    this.badgeAr = '',
    this.badgeId = '',
    this.badgeEn = '',
    this.titleAr = '',
    required this.titleId,
    this.titleEn = '',
    this.subtitleId = '',
    this.subtitleAr = '',
    this.subtitleEn = '',
    this.ctaLabelId = '',
    this.ctaLabelAr = '',
    this.ctaLabelEn = '',
    this.actionType = 'open_catalog',
    this.actionTarget = '',
    this.imageUrl = '',
    this.visualPreset = 'book_spotlight',
    this.accentBookIds = const [],
    this.priority = 10,
  });

  factory MaktabahBanner.fromJson(Map<String, dynamic> j) => MaktabahBanner(
        bannerKey: (j['banner_key'] ?? '').toString(),
        badgeAr: (j['badge_ar'] ?? '').toString(),
        badgeId: (j['badge_id'] ?? '').toString(),
        badgeEn: (j['badge_en'] ?? '').toString(),
        titleAr: (j['title_ar'] ?? '').toString(),
        titleId: (j['title_id'] ?? '').toString(),
        titleEn: (j['title_en'] ?? '').toString(),
        subtitleId: (j['subtitle_id'] ?? '').toString(),
        subtitleAr: (j['subtitle_ar'] ?? '').toString(),
        subtitleEn: (j['subtitle_en'] ?? '').toString(),
        ctaLabelId: (j['cta_label_id'] ?? '').toString(),
        ctaLabelAr: (j['cta_label_ar'] ?? '').toString(),
        ctaLabelEn: (j['cta_label_en'] ?? '').toString(),
        actionType: (j['action_type'] ?? 'open_catalog').toString(),
        actionTarget: (j['action_target'] ?? '').toString(),
        imageUrl: (j['image_url'] ?? '').toString(),
        visualPreset: (j['visual_preset'] ?? 'book_spotlight').toString(),
        accentBookIds: (j['accent_book_ids'] as List? ?? const [])
            .map((e) => e.toString())
            .where((e) => e.isNotEmpty)
            .toList(),
        priority: (j['priority'] as num?)?.toInt() ?? 10,
      );

  Map<String, dynamic> toJson() => {
        'banner_key': bannerKey,
        'badge_ar': badgeAr,
        'badge_id': badgeId,
        'badge_en': badgeEn,
        'title_ar': titleAr,
        'title_id': titleId,
        'title_en': titleEn,
        'subtitle_id': subtitleId,
        'subtitle_ar': subtitleAr,
        'subtitle_en': subtitleEn,
        'cta_label_id': ctaLabelId,
        'cta_label_ar': ctaLabelAr,
        'cta_label_en': ctaLabelEn,
        'action_type': actionType,
        'action_target': actionTarget,
        'image_url': imageUrl,
        'visual_preset': visualPreset,
        'accent_book_ids': accentBookIds,
        'priority': priority,
      };

  static const List<MaktabahBanner> curatedFallbacks = [
    MaktabahBanner(
      bannerKey: 'exclusive_syarh_al_usus',
      badgeAr: 'حصري',
      badgeId: 'Eksklusif',
      badgeEn: 'Exclusive',
      titleAr: 'شرح الأسس والمنطلقات',
      titleId: 'Syarh al-Usus wa al-Munthalaqat',
      titleEn: 'Syarh al-Usus wa al-Munthalaqat',
      subtitleId: '1.207 halaman syarah resmi lengkap dengan 778 catatan kaki dan daftar isi terstruktur.',
      subtitleAr: '١٬٢٠٧ صفحة من الشرح المعتمد مع ٧٧٨ حاشية تحقيق وفهارس مضبوطة.',
      subtitleEn: '1,207 pages of official commentary with 778 tahqiq footnotes and structured contents.',
      ctaLabelId: 'Lihat Kitab',
      ctaLabelAr: 'عرض الكتاب',
      ctaLabelEn: 'View Book',
      actionType: 'open_book',
      actionTarget: 'syarh_al_usus',
      visualPreset: 'book_spotlight',
      accentBookIds: ['syarh_al_usus'],
      priority: 1,
    ),
    MaktabahBanner(
      bannerKey: 'syamilah_search_44',
      badgeAr: 'البحث الشامل',
      badgeId: 'Pencarian Syamilah',
      badgeEn: 'Exact Search',
      titleAr: 'ابحث في جميع الكتب فورًا',
      titleId: 'Pencarian Cepat di Semua Kitab',
      titleEn: 'Instant Search Across All Books',
      subtitleId: 'Temukan kata atau kalimat Arab di seluruh kitab Fikih Tahawwulat lengkap dengan cuplikan halamannya.',
      subtitleAr: 'اعثر على الكلمة أو العبارة العربية المطابقة في جميع الكتب مع تظليل السياق.',
      subtitleEn: 'Find exact Arabic words and phrases across all Fiqh al-Tahawwulat volumes.',
      ctaLabelId: 'Cari Sekarang',
      ctaLabelAr: 'ابحث الآن',
      ctaLabelEn: 'Search Now',
      actionType: 'open_search',
      actionTarget: '',
      visualPreset: 'syamilah_quote',
      priority: 2,
    ),
    MaktabahBanner(
      bannerKey: 'marsad_collection_offline',
      badgeAr: 'المرصد النبوي',
      badgeId: 'Koleksi Offline',
      badgeEn: 'Offline Library',
      titleAr: 'المرصد النبوي ١–٤',
      titleId: 'Khazanah Matan & Marsad Offline',
      titleEn: 'Al-Marsad & Core Texts Offline',
      subtitleId: 'Koleksi lengkap kitab matan, risalah, dan 4 jilid Al-Marsad an-Nabawi siap dibaca tanpa internet.',
      subtitleAr: 'مجموعة كاملة من المتون والرسائل وأجزاء المرصد النبوي متاحة للقراءة دون اتصال.',
      subtitleEn: 'Complete foundational treatises and 4 Al-Marsad volumes ready offline anytime.',
      ctaLabelId: 'Buka Maktabah',
      ctaLabelAr: 'تصفح المكتبة',
      ctaLabelEn: 'Open Library',
      actionType: 'open_catalog',
      actionTarget: '',
      visualPreset: 'marsad_fan',
      accentBookIds: [
        'al_marsad_an_nabawi_1',
        'al_marsad_an_nabawi_2',
        'al_marsad_an_nabawi_3',
        'al_marsad_an_nabawi_4',
      ],
      priority: 3,
    ),
  ];

  String localizedBadge(String lang) {
    if (lang == 'ar' && badgeAr.isNotEmpty) return badgeAr;
    if (lang == 'en') {
      if (badgeEn.isNotEmpty) return badgeEn;
      return switch (bannerKey) {
        'exclusive_syarh_al_usus' => 'Exclusive',
        'syamilah_search_44' => 'Exact Search',
        'marsad_collection_offline' => 'Offline Library',
        _ => badgeId,
      };
    }
    return badgeId;
  }

  String localizedTitle(String lang) {
    if (lang == 'ar' && titleAr.isNotEmpty) return titleAr;
    if (lang == 'en') {
      if (titleEn.isNotEmpty) return titleEn;
      return switch (bannerKey) {
        'syamilah_search_44' => 'Instant Search Across All Books',
        'marsad_collection_offline' => 'Al-Marsad & Core Texts Offline',
        _ => titleId,
      };
    }
    return titleId;
  }

  String localizedSubtitle(String lang) {
    if (lang == 'ar') {
      if (subtitleAr.isNotEmpty) return subtitleAr;
      return switch (bannerKey) {
        'exclusive_syarh_al_usus' =>
          '١٬٢٠٧ صفحة من الشرح المعتمد مع ٧٧٨ حاشية تحقيق وفهارس مضبوطة.',
        'syamilah_search_44' =>
          'اعثر على العبارة العربية المطابقة في جميع الكتب مع تظليل السياق.',
        'marsad_collection_offline' =>
          'مجموعة كاملة من المتون والرسائل وأجزاء المرصد النبوي متاحة دون اتصال.',
        _ => subtitleId,
      };
    }
    if (lang == 'en') {
      if (subtitleEn.isNotEmpty) return subtitleEn;
      return switch (bannerKey) {
        'exclusive_syarh_al_usus' =>
          '1,207 pages of official commentary with 778 tahqiq footnotes and contents.',
        'syamilah_search_44' =>
          'Find exact Arabic phrases across all Fiqh al-Tahawwulat volumes.',
        'marsad_collection_offline' =>
          'Foundational treatises and 4 Al-Marsad volumes ready offline anytime.',
        _ => subtitleId,
      };
    }
    return subtitleId;
  }

  String localizedCta(String lang) {
    if (lang == 'ar') {
      if (ctaLabelAr.isNotEmpty) return ctaLabelAr;
      return switch (bannerKey) {
        'exclusive_syarh_al_usus' => 'عرض الكتاب',
        'syamilah_search_44' => 'ابحث الآن',
        'marsad_collection_offline' => 'تصفح المكتبة',
        _ => ctaLabelId.isNotEmpty ? ctaLabelId : 'فتح',
      };
    }
    if (lang == 'en') {
      if (ctaLabelEn.isNotEmpty) return ctaLabelEn;
      return switch (bannerKey) {
        'exclusive_syarh_al_usus' => 'View Book',
        'syamilah_search_44' => 'Search Now',
        'marsad_collection_offline' => 'Open Library',
        _ => ctaLabelId.isNotEmpty ? ctaLabelId : 'Explore',
      };
    }
    return ctaLabelId;
  }
}

class DeviceSessionInfo {
  final String deviceHash;
  final String brand;
  final String model;
  final String platform;
  final String lastSeenAt;

  const DeviceSessionInfo({
    required this.deviceHash,
    required this.brand,
    required this.model,
    required this.platform,
    required this.lastSeenAt,
  });

  factory DeviceSessionInfo.fromJson(Map<String, dynamic> j) =>
      DeviceSessionInfo(
        deviceHash: (j['device_hash'] ?? '').toString(),
        brand: (j['brand'] ?? '').toString(),
        model: (j['model'] ?? '').toString(),
        platform: (j['platform'] ?? '').toString(),
        lastSeenAt: (j['last_seen_at'] ?? '').toString(),
      );
}

String toArabicIndicDigits(int value) {
  const digits = ['٠', '١', '٢', '٣', '٤', '٥', '٦', '٧', '٨', '٩'];
  return value.toString().split('').map((c) {
    final code = c.codeUnitAt(0) - 48;
    return (code >= 0 && code <= 9) ? digits[code] : c;
  }).join();
}

int? parseFlexiblePageNumber(String input) {
  const arabicIndic = '٠١٢٣٤٥٦٧٨٩';
  const extArabicIndic = '۰۱۲۳۴۵۶۷۸۹';
  final buf = StringBuffer();
  for (final rune in input.trim().runes) {
    final ch = String.fromCharCode(rune);
    final idxA = arabicIndic.indexOf(ch);
    if (idxA >= 0) {
      buf.write(idxA);
      continue;
    }
    final idxE = extArabicIndic.indexOf(ch);
    if (idxE >= 0) {
      buf.write(idxE);
      continue;
    }
    if (rune >= 48 && rune <= 57) {
      buf.write(ch);
    }
  }
  if (buf.isEmpty) return null;
  return int.tryParse(buf.toString());
}

String serializeBookmarkList(List<BookPageBookmark> items) =>
    jsonEncode(items.map((e) => e.toJson()).toList());
