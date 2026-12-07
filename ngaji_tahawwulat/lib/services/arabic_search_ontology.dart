/// Normalisasi teks Arab deterministik (1:1 dengan `app/arabic_text.py`)
/// untuk pencarian frasa persis ala Maktabah Syamilah tanpa manipulasi sinonim.
abstract final class ArabicSearchOntology {
  static final RegExp _diacriticsRe =
      RegExp(r'[\u0610-\u061A\u064B-\u065F\u0670\u06D6-\u06ED\u0640]');
  static final RegExp _bidiControlRe =
      RegExp(r'[\u200B-\u200F\u202A-\u202E\u2066-\u2069\uFEFF]');
  static final RegExp _nonWordArRe = RegExp(
    r'[^A-Za-z0-9_\u00C0-\u024F\u0621-\u064A\u0660-\u0669\u0671-\u06D3\u06F0-\u06F9\s]',
  );
  static final RegExp _arabicCharRe = RegExp(r'[\u0600-\u06FF]');

  static const Map<String, String> _nfkcArabicMap = {
    // Ligatur Arab populer
    '\uFDF2': 'الله',
    '\uFDFA': 'صلى الله عليه وسلم',
    '\uFDFB': 'جل جلاله',
    '\uFDFC': 'ريال',
    '\uFEF5': 'لآ',
    '\uFEF6': 'لآ',
    '\uFEF7': 'لأ',
    '\uFEF8': 'لأ',
    '\uFEF9': 'لإ',
    '\uFEFA': 'لإ',
    '\uFEFB': 'لا',
    '\uFEFC': 'لا',
    // Arabic Presentation Forms-B (U+FE80..U+FEFC) ke bentuk standar U+0621..U+064A
    '\uFE80': 'ء', '\uFE81': 'آ', '\uFE82': 'آ', '\uFE83': 'أ', '\uFE84': 'أ',
    '\uFE85': 'ؤ', '\uFE86': 'ؤ', '\uFE87': 'إ', '\uFE88': 'إ', '\uFE89': 'ئ',
    '\uFE8A': 'ئ', '\uFE8B': 'ئ', '\uFE8C': 'ئ', '\uFE8D': 'ا', '\uFE8E': 'ا',
    '\uFE8F': 'ب', '\uFE90': 'ب', '\uFE91': 'ب', '\uFE92': 'ب', '\uFE93': 'ة',
    '\uFE94': 'ة', '\uFE95': 'ت', '\uFE96': 'ت', '\uFE97': 'ت', '\uFE98': 'ت',
    '\uFE99': 'ث', '\uFE9A': 'ث', '\uFE9B': 'ث', '\uFE9C': 'ث', '\uFE9D': 'ج',
    '\uFE9E': 'ج', '\uFE9F': 'ج', '\uFEA0': 'ج', '\uFEA1': 'ح', '\uFEA2': 'ح',
    '\uFEA3': 'ح', '\uFEA4': 'ح', '\uFEA5': 'خ', '\uFEA6': 'خ', '\uFEA7': 'خ',
    '\uFEA8': 'خ', '\uFEA9': 'د', '\uFEAA': 'د', '\uFEAB': 'ذ', '\uFEAC': 'ذ',
    '\uFEAD': 'ر', '\uFEAE': 'ر', '\uFEAF': 'ز', '\uFEB0': 'ز', '\uFEB1': 'س',
    '\uFEB2': 'س', '\uFEB3': 'س', '\uFEB4': 'س', '\uFEB5': 'ش', '\uFEB6': 'ش',
    '\uFEB7': 'ش', '\uFEB8': 'ش', '\uFEB9': 'ص', '\uFEBA': 'ص', '\uFEBB': 'ص',
    '\uFEBC': 'ص', '\uFEBD': 'ض', '\uFEBE': 'ض', '\uFEBF': 'ض', '\uFEC0': 'ض',
    '\uFEC1': 'ط', '\uFEC2': 'ط', '\uFEC3': 'ط', '\uFEC4': 'ط', '\uFEC5': 'ظ',
    '\uFEC6': 'ظ', '\uFEC7': 'ظ', '\uFEC8': 'ظ', '\uFEC9': 'ع', '\uFECA': 'ع',
    '\uFECB': 'ع', '\uFECC': 'ع', '\uFECD': 'غ', '\uFECE': 'غ', '\uFECF': 'غ',
    '\uFED0': 'غ', '\uFED1': 'ف', '\uFED2': 'ف', '\uFED3': 'ف', '\uFED4': 'ف',
    '\uFED5': 'ق', '\uFED6': 'ق', '\uFED7': 'ق', '\uFED8': 'ق', '\uFED9': 'ك',
    '\uFEDA': 'ك', '\uFEDB': 'ك', '\uFEDC': 'ك', '\uFEDD': 'ل', '\uFEDE': 'ل',
    '\uFEDF': 'ل', '\uFEE0': 'ل', '\uFEE1': 'م', '\uFEE2': 'م', '\uFEE3': 'م',
    '\uFEE4': 'م', '\uFEE5': 'ن', '\uFEE6': 'ن', '\uFEE7': 'ن', '\uFEE8': 'ن',
    '\uFEE9': 'ه', '\uFEEA': 'ه', '\uFEEB': 'ه', '\uFEEC': 'ه', '\uFEED': 'و',
    '\uFEEE': 'و', '\uFEEF': 'ى', '\uFEF0': 'ى', '\uFEF1': 'ي', '\uFEF2': 'ي',
    '\uFEF3': 'ي', '\uFEF4': 'ي',
  };

  static String _foldPresentationForms(String input) {
    final buf = StringBuffer();
    for (var i = 0; i < input.length; i++) {
      final ch = input[i];
      buf.write(_nfkcArabicMap[ch] ?? ch);
    }
    return buf.toString();
  }

  static String normalizeArabicSearch(String input) {
    if (input.isEmpty) return '';
    var s = _foldPresentationForms(input);
    s = s
        .replaceAll(_bidiControlRe, '')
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
}
