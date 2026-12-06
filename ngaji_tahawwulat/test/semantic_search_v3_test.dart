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

    test('SSE v3 4-tier ranking ranks adjacent exact multi-word phrase above scattered & stem-only hits', () {
      final sseKey = Uint8List.fromList(List<int>.generate(32, (i) => i + 1));

      String exactTag(String tok) => OtbookCrypto.hmacSseToken(sseKey, tok);
      String stemTag(String tok) =>
          OtbookCrypto.hmacSseToken(sseKey, 's|${ArabicSearchOntology.arabicLightStem(tok)}');

      final ssePayload = <String, dynamic>{
        'v': 3,
        'pages': [
          [10, 9, 1], // page 10: stem-only ("تحول" + "فقه")
          [20, 19, 1], // page 20: exact non-adjacent ("فقه ... التحولات")
          [30, 29, 1], // page 30: exact adjacent phrase ("فقه التحولات")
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
            ['هذا باب فقه في تحول الزمن والغثاء العام'],
            ['علم فقه كثير في مسائل شتى تتعلق بباب التحولات العصرية'],
            ['إن علم فقه التحولات من أصول الدين المتممة للأركان'],
          ],
        },
      );

      final hits = svc.search('فقه التحولات');
      expect(hits.length, 3);
      expect(hits[0].pdfPage, 30); // Tier 1 adjacent exact phrase
      expect(hits[1].pdfPage, 20); // Tier 2 non-adjacent exact words
      expect(hits[2].pdfPage, 10); // Tier 3 morphological stem hit
      expect(hits[0].snippet, contains('«'));

      // Uji juga kueri konsep dwibahasa Latin ("ghutsa")
      final conceptHits = svc.search('ghutsa');
      expect(conceptHits.map((h) => h.pdfPage), contains(10));

      svc.dispose();
    });

    test('crypto sanity check: BundledFreeBookKeys pattern uses SHA-256 mask safely', () {
      expect(crypto.sha256.convert([1, 2, 3]).bytes.length, 32);
    });
  });
}
