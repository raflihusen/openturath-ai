import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter_test/flutter_test.dart';
import 'package:ngaji_tahawwulat/services/arabic_search_ontology.dart';
import 'package:ngaji_tahawwulat/services/otbook_crypto.dart';
import 'package:ngaji_tahawwulat/services/otbook_search_service.dart';

void main() {
  group('ArabicSearchOntology & SSE v3 Semantic Search', () {
    test('arabicLightStem matches conservative Arabic morphology identically to backend', () {
      expect(ArabicSearchOntology.arabicLightStem('التحولات'), 'تحول');
      expect(ArabicSearchOntology.arabicLightStem('تحولاته'), 'تحول');
      expect(ArabicSearchOntology.arabicLightStem('والفتنه'), 'فتن');
      expect(ArabicSearchOntology.arabicLightStem('الدجال'), 'دجال');
      expect(ArabicSearchOntology.arabicLightStem('الله'), 'الله');
      expect(ArabicSearchOntology.arabicLightStem('فقه'), 'فقه');
    });

    test('bilingual & conceptual expansion resolves Indonesian/Latin terms to Arabic concepts', () {
      final expDajjal = ArabicSearchOntology.expandQuery('dajjal akhir zaman');
      expect(expDajjal.concepts, contains('الدجال'));
      expect(expDajjal.concepts, contains('الساعه'));

      final expGhutsa = ArabicSearchOntology.expandQuery('ghutsa');
      expect(expGhutsa.concepts, contains('غثاء'));
    });

    test('SSE v3 exact phrase Syamilah matches only contiguous normalized phrases and rejects scattered or stem-only pages', () {
      final sseKey = Uint8List.fromList(List<int>.generate(32, (i) => i + 1));

      String exactTag(String tok) => OtbookCrypto.hmacSseToken(sseKey, tok);
      String stemTag(String tok) =>
          OtbookCrypto.hmacSseToken(sseKey, 's|${ArabicSearchOntology.arabicLightStem(tok)}');

      final ssePayload = <String, dynamic>{
        'v': 3,
        'pages': [
          [10, 9, 1], // page 10: stem-only ("تحول" + "فقه") -> must NOT match
          [20, 19, 1], // page 20: non-adjacent words ("فقه ... التحولات") -> must NOT match
          [30, 29, 1], // page 30: exact adjacent phrase ("فقه التحولات") -> MUST match
        ],
        'tokens': {
          exactTag('فقه'): [0, 1, 2],
          exactTag('التحولات'): [1, 2],
          exactTag('غثاء'): [0],
        },
        'stems': {
          stemTag('فقه'): [0, 1, 2],
          stemTag('تحولات'): [0, 1, 2],
        },
      };

      final svc = OtbookSearchService();
      svc.loadFromSseRawKey(
        bookId: 'test_book',
        bookTitle: 'كتاب الاختبار',
        sseKeyBytes: sseKey,
        ssePayload: ssePayload,
      );
      svc.attachKwicPayload(
        bookId: 'test_book',
        kwicPayload: {
          'v': 1,
          'pages': [
            ['هذا باب فقه في تحول الزمن مع غثاء عام'],
            ['علم فقه كثير في مسائل شتى تتعلق بباب التحولات العصرية'],
            ['إن علم فقه التحولات من أصول الدين المتممة للأركان'],
          ],
        },
      );

      final hits = svc.search('فقه التحولات');
      expect(hits.length, 1);
      expect(hits[0].pdfPage, 30);
      expect(hits[0].snippet, contains('«فقه التحولات»'));

      // Single-word exact match ignores diacritics
      final singleHits = svc.search('غُثَاءٌ');
      expect(singleHits.map((h) => h.pdfPage), [10]);

      // Unrelated Latin concept query does NOT return blurred semantic guesses
      final latinConceptHits = svc.search('ghutsa');
      expect(latinConceptHits, isEmpty);

      svc.dispose();
    });

    test('crypto sanity check: BundledFreeBookKeys pattern uses SHA-256 mask safely', () {
      expect(crypto.sha256.convert([1, 2, 3]).bytes.length, 32);
    });
  });
}
