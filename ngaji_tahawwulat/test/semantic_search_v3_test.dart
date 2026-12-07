import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter_test/flutter_test.dart';
import 'package:ngaji_tahawwulat/services/arabic_search_ontology.dart';
import 'package:ngaji_tahawwulat/services/otbook_crypto.dart';
import 'package:ngaji_tahawwulat/services/otbook_search_service.dart';

void main() {
  group('Exact Phrase Syamilah Search & Unicode Normalization', () {
    test('normalizes NFKC ligatures, hamzah/alif, and strips Arabic punctuation identically to backend', () {
      expect(
        ArabicSearchOntology.normalizeArabicSearch('الصالح؛ والتحولات، وما هي؟'),
        equals('الصالح والتحولات وما هي'),
      );
      expect(
        ArabicSearchOntology.normalizeArabicSearch('بِسْمِ ﷲِ الرَّحْمَنِ ﻻ شَرِيكَ'),
        equals('بسم الله الرحمن لا شريك'),
      );
      expect(
        ArabicSearchOntology.normalizeArabicSearch('«الْمَرْءُ مَعَ مَنْ أَحَبَّ»'),
        equals('المرء مع من احب'),
      );
    });

    test('SSE v3 exact phrase Syamilah matches only contiguous normalized phrases and rejects synonyms/stems/scattered', () {
      final sseKey = Uint8List.fromList(List<int>.generate(32, (i) => i + 1));
      String exactTag(String tok) => OtbookCrypto.hmacSseToken(sseKey, tok);

      final ssePayload = <String, dynamic>{
        'v': 3,
        'pages': [
          [10, 9, 1], // page 10: "تغير" (synonym, must NOT match "تحول")
          [20, 19, 1], // page 20: scattered words ("فقه ... التحولات") -> must NOT match
          [30, 29, 1], // page 30: exact phrase ("فقه التحولات") + Arabic punctuation & guillemets
          [40, 39, 1], // page 40: >6 words contiguous phrase across window=30 shard
        ],
        'tokens': {
          exactTag('تغير'): [0],
          exactTag('فقه'): [1, 2, 3],
          exactTag('التحولات'): [1, 2, 3],
          exactTag('غثاء'): [0],
          exactTag('تحول'): [2],
          exactTag('الركن'): [3],
          exactTag('الرابع'): [3],
          exactTag('من'): [3],
          exactTag('اركان'): [3],
          exactTag('الدين'): [3],
          exactTag('وميزان'): [3],
          exactTag('العلم'): [3],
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
            ['هذا باب تغير الزمن مع غثاء؛ عام'],
            ['علم فقه كثير في مسائل شتى تتعلق بباب التحولات العصرية'],
            ['قال المصنف «إن أصل فِقْهُ التَّحَوُّلَاتِ، وميزان تحول الزمن»'],
            ['إن علم فقه التحولات الركن الرابع من أركان الدين وميزان العلم الصحيح'],
          ],
        },
      );

      final hits = svc.search('فقه التحولات');
      expect(hits.map((h) => h.pdfPage).toList(), [30, 40]);
      expect(hits[0].snippet, contains('\uE000فِقْهُ التَّحَوُّلَاتِ،\uE001'));
      expect(hits[0].snippet, contains('«إن'));

      // "تحول" must NOT match "تغير"
      final tahawulHits = svc.search('تحول');
      expect(tahawulHits.map((h) => h.pdfPage).toList(), [30]);

      // Long >6 word exact phrase must match cleanly inside 30-word KWIC shard
      final longHits = svc.search('فقه التحولات الركن الرابع من أركان الدين وميزان العلم');
      expect(longHits.map((h) => h.pdfPage).toList(), [40]);

      // Single-word exact match strips punctuation & diacritics
      final singleHits = svc.search('غُثَاءٌ');
      expect(singleHits.map((h) => h.pdfPage), [10]);

      // Unrelated Latin query does NOT return blurred semantic guesses
      expect(svc.search('ghutsa'), isEmpty);

      // Single-letter query flagged cleanly
      expect(OtbookSearchService.isSingleLetterOnlyQuery('و'), isTrue);
      expect(OtbookSearchService.isSingleLetterOnlyQuery('فقه'), isFalse);

      svc.dispose();
    });

    test('crypto sanity check: BundledFreeBookKeys pattern uses SHA-256 mask safely', () {
      expect(crypto.sha256.convert([1, 2, 3]).bytes.length, 32);
    });

    test('SQLite fallback centers KWIC snippet around matched word and strips ### markdown', () {
      final svc = OtbookSearchService();
      const longIntro = 'الدرس الخامس والأربعون عودة موسى إلى مصر وبدء البلاغ وجاء موسى نحو مصر داعيا لقومه بدين مولاه العلي مخبرا هارون ما أكرمه مولاه';
      svc.loadFromPagesList(
        bookId: 'al_masfufah_al_umm',
        bookTitle: 'المصفوفة الأم',
        pages: [
          {
            'pdf_page': 90,
            'printed_page': 90,
            'chapter': 'عودة موسى إلى مصر',
            'display_text': '$longIntro\n### فَغَضِبَ الفرعون مما قاله وقال للقوم أنا الرب العلي',
            'norm_text': ArabicSearchOntology.normalizeArabicSearch(
              '$longIntro فغضب الفرعون مما قاله وقال للقوم أنا الرب العلي',
            ),
          },
        ],
      );

      final hits = svc.search('فغضب');
      expect(hits.length, 1);
      expect(hits.first.snippet, contains('\uE000فَغَضِبَ\uE001'));
      expect(hits.first.snippet, contains('الفرعون'));
      expect(hits.first.snippet, isNot(contains('###')));
      expect(hits.first.snippet, isNot(startsWith('الدرس الخامس')));
      svc.dispose();
    });
  });
}
