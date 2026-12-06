/// Mesin normalisasi, stemmer morfologis Arab konservatif (1:1 dengan Python),
/// serta kamus konsep dwibahasa (Indonesia / Inggris / Latin <-> Arab) Fikih Tahawwulat.
abstract final class ArabicSearchOntology {
  static final RegExp _diacriticsRe =
      RegExp(r'[\u0610-\u061A\u064B-\u065F\u0670\u06D6-\u06ED\u0640]');
  static final RegExp _nonWordArRe = RegExp(r'[^\w\u0600-\u06FF\s]');
  static final RegExp _arabicCharRe = RegExp(r'[\u0600-\u06FF]');

  static const Set<String> _protectedRootWords = {
    'الله', 'الرحمن', 'الرحيم', 'رسول', 'سنه', 'قران', 'اسلام',
    'ايمان', 'احسان', 'فتن', 'دجال', 'مهدي', 'غثاء',
    'تحول', 'نمط', 'اوسط', 'سلام', 'حضرموت', 'احتناك', 'تليد', 'طارف',
  };

  static const List<String> _multiPrefixes = ['وال', 'بال', 'كال', 'فال', 'ولل', 'ال'];
  static const List<String> _singlePrefixes = ['و', 'ف', 'ب', 'ك', 'ل'];
  static const List<String> _encliticSuffixes = ['كم', 'هم', 'هن', 'نا', 'ها'];
  static const List<String> _grammaticalSuffixes = ['ات', 'ون', 'ين', 'ان', 'يه'];

  static String normalizeArabicSearch(String input) {
    if (input.isEmpty) return '';
    var s = input
        .replaceAll(_diacriticsRe, '')
        .replaceAll('\u0622', '\u0627') // آ -> ا
        .replaceAll('\u0623', '\u0627') // أ -> ا
        .replaceAll('\u0625', '\u0627') // إ -> ا
        .replaceAll('\u0671', '\u0627') // ٱ -> ا
        .replaceAll('\u0649', '\u064A') // ى -> ي
        .replaceAll('\u0629', '\u0647') // ة -> ه
        .replaceAll('\u0624', '\u0648') // ؤ -> و
        .replaceAll('\u0626', '\u064A'); // ئ -> ي
    s = s.replaceAll(_nonWordArRe, ' ');
    return s.replaceAll(RegExp(r'\s+'), ' ').trim().toLowerCase();
  }

  static bool hasArabic(String text) => _arabicCharRe.hasMatch(text);

  /// Light stemmer morfologis Arab konservatif — identik dengan `app/arabic_text.py`.
  static String arabicLightStem(String normToken) {
    var t = normToken.trim();
    if (t.length < 4 || _protectedRootWords.contains(t)) return t;
    if (!hasArabic(t)) return t;

    if (t.startsWith('لل') && t.length >= 5 && t != 'الله') {
      t = t.substring(2);
    } else {
      var strippedMulti = false;
      for (final pref in _multiPrefixes) {
        if (t.startsWith(pref) && t.length - pref.length >= 3) {
          t = t.substring(pref.length);
          strippedMulti = true;
          break;
        }
      }
      if (!strippedMulti && t.length >= 5) {
        for (final sp in _singlePrefixes) {
          if (t.startsWith(sp) && t.length - 1 >= 4) {
            t = t.substring(1);
            break;
          }
        }
      }
    }

    if (_protectedRootWords.contains(t)) return t;

    var strippedEnclitic = false;
    for (final enc in _encliticSuffixes) {
      if (t.endsWith(enc) && t.length - enc.length >= 3) {
        t = t.substring(0, t.length - enc.length);
        strippedEnclitic = true;
        break;
      }
    }
    if (!strippedEnclitic && t.length >= 4 && (t.endsWith('ه') || t.endsWith('ي'))) {
      final cand = t.substring(0, t.length - 1);
      if (cand.length >= 3) {
        t = cand;
      }
    }

    for (final suf in _grammaticalSuffixes) {
      if (t.endsWith(suf) && t.length - suf.length >= 3) {
        t = t.substring(0, t.length - suf.length);
        break;
      }
    }
    return t;
  }

  static const List<List<String>> _rawConceptClusters = [
    ['تغير', 'تغيير', 'تحول', 'التحول', 'التحولات', 'تبدل', 'tahawwulat', 'tahawulat', 'perubahan', 'transformasi'],
    ['الركن الرابع', 'الركنيه الرابعه', 'فقه التحولات', 'arkan', 'rukn', 'rabi'],
    ['ساعه', 'الساعه', 'اشراط', 'امارات', 'علامات', 'قيامه', 'kiamat', 'akhir zaman', 'kubro', 'kubra', 'sughra', 'wustha'],
    ['فتنه', 'فتن', 'مضلات', 'مضله', 'fitnah', 'fitan', 'tribulasi'],
    ['غثاء', 'غثائيه', 'غثائي', 'وهن', 'استتباع', 'ghutsa', 'ghutsaiyah', 'buih'],
    ['دجال', 'الدجال', 'المسيح', 'dajjal'],
    ['مهدي', 'المهدي', 'خليفه', 'خلافه', 'mahdi', 'khalifah', 'khilafah'],
    ['نمط', 'النمط', 'الاوسط', 'وسطيه', 'اعتدال', 'namath', 'awsath', 'moderat'],
    ['سلامه', 'السلامه', 'توقي', 'حصانه', 'حصانات', 'salamah', 'keselamatan'],
    ['احتناك', 'الاحتناك', 'هيمنه', 'شيطانه', 'استيلاء', 'ihtikar', 'ihtanak', 'hegemoni', 'dominasi'],
    ['مواقف', 'سنه المواقف', 'دلاله', 'سند', 'mawaqif', 'dalalah', 'sanad'],
    ['تليد', 'التليد', 'طارف', 'الطارف', 'ثوابت', 'متغيرات', 'دمج', 'talid', 'tharif', 'tsawabit'],
    ['حضرموت', 'تريم', 'اربطه', 'رباط', 'علوي', 'اشعري', 'شافعي', 'hadramaut', 'tarim', 'ribat', 'ribath'],
    ['دعوه', 'تربيه', 'سلوك', 'تزكيه', 'تصوف', 'احسان', 'dakwah', 'tarbiyah', 'suluk', 'tasawuf', 'ihsan'],
    ['مرصد', 'استشراق', 'تنوير', 'غزو فكري', 'عولمه', 'استعمار', 'marsad', 'orientalisme', 'globalisasi'],
    ['بشاره', 'بشارات', 'نذاره', 'نذارات', 'اشاره', 'اشارات', 'bisyarah', 'nudzur', 'isyarah'],
    ['اسلام', 'ايمان', 'احسان', 'جبريل', 'islam', 'iman', 'ihsan', 'jibril'],
    ['حذيفه', 'اليمان', 'hudzaifah'],
    ['صديق', 'ابو بكر', 'عثمانيه', 'shiddiq'],
  ];

  static final Map<String, List<String>> _conceptLookup = _buildLookup();

  static Map<String, List<String>> _buildLookup() {
    final map = <String, List<String>>{};
    for (final cluster in _rawConceptClusters) {
      final normMembers = <String>[];
      final seen = <String>{};
      for (final raw in cluster) {
        final n = normalizeArabicSearch(raw);
        if (n.isNotEmpty && seen.add(n)) {
          normMembers.add(n);
        }
      }
      final arabicOnly = normMembers.where(hasArabic).toList(growable: false);
      if (arabicOnly.isEmpty) continue;
      for (final m in normMembers) {
        map[m] = arabicOnly;
      }
    }
    return map;
  }

  /// Menghasilkan gugus kata terstruktur untuk pencarian Maktabah Syamilah:
  /// - `words`: kata ternormalisasi asli dari kueri pengguna
  /// - `stems`: akar morfologis konservatif
  /// - `concepts`: sinonim / terjemahan Arab konseptual
  static ({List<String> words, List<String> stems, List<String> concepts}) expandQuery(
    String rawQuery,
  ) {
    final norm = normalizeArabicSearch(rawQuery);
    if (norm.isEmpty) {
      return (words: const [], stems: const [], concepts: const []);
    }
    var words = norm.split(' ').where((w) => w.length >= 2).toList();
    if (words.isEmpty) {
      words = norm.split(' ').where((w) => w.isNotEmpty).toList();
    }
    final stemSet = <String>{};
    final stems = <String>[];
    for (final w in words) {
      final s = arabicLightStem(w);
      if (stemSet.add(s)) stems.add(s);
    }

    final concepts = <String>[];
    final conceptSet = <String>{};
    void addConceptPhrase(String phrase) {
      for (final part in phrase.split(' ')) {
        if (part.isNotEmpty &&
            !words.contains(part) &&
            conceptSet.add(part)) {
          concepts.add(part);
        }
      }
    }

    for (var i = 0; i + 1 < words.length; i++) {
      final bigram = '${words[i]} ${words[i + 1]}';
      final cands = _conceptLookup[bigram];
      if (cands != null) {
        for (final c in cands) {
          addConceptPhrase(c);
        }
      }
    }
    for (final w in words) {
      final cands = _conceptLookup[w] ?? _conceptLookup[arabicLightStem(w)];
      if (cands != null) {
        for (final c in cands.take(4)) {
          addConceptPhrase(c);
        }
      }
    }

    return (
      words: words,
      stems: stems,
      concepts: concepts.take(8).toList(growable: false),
    );
  }

  /// Mengambil daftar sinonim Arab (kata tunggal) untuk satu kata kueri.
  static List<String> relatedArabicTermsForWord(String normWord) {
    final stem = arabicLightStem(normWord);
    final raw = _conceptLookup[normWord] ?? _conceptLookup[stem];
    if (raw == null || raw.isEmpty) return const [];
    final out = <String>[];
    final seen = <String>{normWord};
    for (final item in raw) {
      for (final part in item.split(' ')) {
        if (part.length >= 2 && seen.add(part)) {
          out.add(part);
        }
      }
    }
    return out.take(6).toList(growable: false);
  }
}
