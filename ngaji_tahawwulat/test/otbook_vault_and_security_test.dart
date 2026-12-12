import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:crypto/crypto.dart' as crypto_hash;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ngaji_tahawwulat/core/constants.dart';
import 'package:ngaji_tahawwulat/core/reader_paper_theme.dart';
import 'package:ngaji_tahawwulat/models/maktabah_book.dart';
import 'package:ngaji_tahawwulat/models/user_model.dart';
import 'package:ngaji_tahawwulat/services/bundled_free_book_keys.dart';
import 'package:ngaji_tahawwulat/services/device_key_service.dart';
import 'package:ngaji_tahawwulat/services/maktabah_api_service.dart';
import 'package:ngaji_tahawwulat/services/offline_license_service.dart';
import 'package:ngaji_tahawwulat/services/otbook_crypto.dart';
import 'package:ngaji_tahawwulat/services/otbook_search_service.dart';
import 'package:ngaji_tahawwulat/services/otbook_vault_service.dart';
import 'package:ngaji_tahawwulat/services/reading_progress_service.dart';
import 'package:ngaji_tahawwulat/services/tls_pinning.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues({});

  group('OtbookCrypto, DeviceKey, & OfflineLicenseService', () {
    test('X25519 CEK wrap/unwrap + Ed25519 signature verification + zeroFill',
        () async {
      final store = InMemoryKeyValueStore();
      final keyService = DeviceKeyService(store: store);
      final licenseService = OfflineLicenseService(
        store: store,
        deviceKeyService: keyService,
      );

      final deviceKp = await keyService.getOrCreateDeviceKeyPair();
      final ed25519 = Ed25519();
      final serverEdKp = await ed25519.newKeyPair();
      final serverPub = await serverEdKp.extractPublicKey();
      final serverPubB64 = OtbookCrypto.b64uEncode(serverPub.bytes);

      final x25519 = X25519();
      final ephKp = await x25519.newKeyPair();
      final ephPub = await ephKp.extractPublicKey();

      final cekPlain = Uint8List.fromList(List<int>.generate(32, (i) => i + 7));
      final shared = await x25519.sharedSecretKey(
        keyPair: ephKp,
        remotePublicKey: deviceKp.publicKey,
      );
      final wrapKey = await Hkdf(hmac: Hmac.sha256(), outputLength: 32)
          .deriveKey(
        secretKey: shared,
        nonce: utf8.encode('otbook-wrap-v1'),
        info: utf8.encode('santri@example.com:dev123:syarh_al_usus:1'),
      );
      final nonce = Uint8List.fromList(List<int>.generate(12, (i) => i + 1));
      final sealed = await AesGcm.with256bits().encrypt(
        cekPlain,
        secretKey: wrapKey,
        nonce: nonce,
        aad: utf8.encode('LIC-TEST-001'),
      );
      final wrappedBytes =
          Uint8List.fromList([...sealed.cipherText, ...sealed.mac.bytes]);

      final payload = <String, dynamic>{
        'license_id': 'LIC-TEST-001',
        'user_email': 'santri@example.com',
        'book_id': 'syarh_al_usus',
        'book_version': 1,
        'device_hash': 'dev123',
        'eph_pub_b64': OtbookCrypto.b64uEncode(ephPub.bytes),
        'wrap_nonce_b64': OtbookCrypto.b64uEncode(nonce),
        'wrapped_cek_b64': OtbookCrypto.b64uEncode(wrappedBytes),
        'watermark_label': 'Santri · san***@example.com',
        'otbook_sha256': 'abc',
        'otbook_size': 123,
        'issued_at': '2026-12-01T00:00:00Z',
        'valid_until': '2027-06-01T00:00:00Z',
      };

      final sig = await ed25519.sign(
        utf8.encode(OtbookCrypto.canonicalJsonString(payload)),
        keyPair: serverEdKp,
      );
      final sigB64 = OtbookCrypto.b64uEncode(sig.bytes);

      await licenseService.saveLicense(
        payload: payload,
        signatureB64: sigB64,
        serverPubB64: serverPubB64,
        nowOverride: DateTime.utc(2026, 12, 10),
      );

      // 1. Valid
      final ok = await licenseService.verifyAndUnwrapLicense(
        bookId: 'syarh_al_usus',
        activeUserEmail: 'santri@example.com',
        overrideDeviceHash: 'dev123',
        nowOverride: DateTime.utc(2026, 12, 10),
      );
      expect(ok.isValid, isTrue);
      expect(ok.cekBytes, equals(cekPlain));

      // zeroFill clears RAM buffer
      OtbookCrypto.zeroFill(ok.cekBytes);
      expect(ok.cekBytes!.every((b) => b == 0), isTrue);

      // 2. Device mismatch ditolak
      final mismatch = await licenseService.verifyAndUnwrapLicense(
        bookId: 'syarh_al_usus',
        activeUserEmail: 'santri@example.com',
        overrideDeviceHash: 'other_device',
        nowOverride: DateTime.utc(2026, 12, 10),
      );
      expect(mismatch.status, LicenseValidationStatus.deviceMismatch);

      // 3. Expired ditolak
      final expired = await licenseService.verifyAndUnwrapLicense(
        bookId: 'syarh_al_usus',
        activeUserEmail: 'santri@example.com',
        overrideDeviceHash: 'dev123',
        nowOverride: DateTime.utc(2028, 1, 1),
      );
      expect(expired.status, LicenseValidationStatus.expired);

      // 4. Clock rollback ditolak
      final rollback = await licenseService.verifyAndUnwrapLicense(
        bookId: 'syarh_al_usus',
        activeUserEmail: 'santri@example.com',
        overrideDeviceHash: 'dev123',
        nowOverride: DateTime.utc(2026, 11, 1),
      );
      expect(rollback.status, LicenseValidationStatus.clockRollback);

      // 5. Tampered signature ditolak
      await licenseService.saveLicense(
        payload: {...payload, 'watermark_label': 'Hacker'},
        signatureB64: sigB64,
        serverPubB64: serverPubB64,
      );
      final tampered = await licenseService.verifyAndUnwrapLicense(
        bookId: 'syarh_al_usus',
        activeUserEmail: 'santri@example.com',
        overrideDeviceHash: 'dev123',
        nowOverride: DateTime.utc(2026, 12, 11),
      );
      expect(tampered.status, LicenseValidationStatus.invalidSignature);
    });
  });

  group('In-Memory FTS5 Arabic Search & Book Model Helpers', () {
    test('FTS5 finds harakat Arabic text using un-vocalized query', () {
      final search = OtbookSearchService();
      search.loadFromPagesList(
        bookId: 'syarh_al_usus',
        bookTitle: 'شرح الأسس والمنطلقات',
        pages: [
          {
            'pdf_page': 24,
            'printed_page': 23,
            'chapter': 'المبحث الثاني: المطلع النبوي',
            'display_text': 'فِقْهُ التَّحَوُّلَاتِ وَأَسْرَارُ الدَّجَّالِ في آخر الزمان',
            'norm_text': OtbookSearchService.normalizeArabicSearch(
              'فِقْهُ التَّحَوُّلَاتِ وَأَسْرَارُ الدَّجَّالِ في آخر الزمان',
            ),
          },
        ],
      );

      final hits = search.search('فقه التحولات');
      expect(hits.length, 1);
      expect(hits.first.printedPage, 23);
      expect(hits.first.pdfPage, 24);
      search.dispose();
    });

    test('Printed page offset & Arabic-Indic numeral parsing', () {
      const book = MaktabahBook.syarhAlUsusFallback;
      expect(book.toPrintedPage(4), 3);
      expect(book.toPdfPage(3), 4);
      expect(toArabicIndicDigits(1205), '١٢٠٥');
      expect(parseFlexiblePageNumber('١٢٣'), 123);
      expect(parseFlexiblePageNumber(' 450 '), 450);
    });

    test('Smart Dark Mode matrix preserves red hue while inverting paper/ink',
        () {
      final m = ReaderPaperTheme.composePdfMatrix(
        ReaderPaperTheme.smartDark,
        ReaderInkBoldness.bold,
      )!;
      expect(m.length, 20);

      // Simulate applying 4x5 color matrix to RGB
      List<double> apply(int r, int g, int b) {
        return [
          (m[0] * r + m[1] * g + m[2] * b + m[4]).clamp(0, 255),
          (m[5] * r + m[6] * g + m[7] * b + m[9]).clamp(0, 255),
          (m[10] * r + m[11] * g + m[12] * b + m[14]).clamp(0, 255),
        ];
      }

      // Putih (255,255,255) jadi latar gelap, Hitam (0,0,0) jadi terang, Merah marun tetap dominan R > G,B!
      final whiteMapped = apply(255, 255, 255);
      final blackMapped = apply(0, 0, 0);
      final maroonMapped = apply(140, 20, 20);
      expect(whiteMapped[0], lessThan(40));
      expect(blackMapped[0], greaterThan(210));
      expect(maroonMapped[0], greaterThan(maroonMapped[1] + 50));
      expect(maroonMapped[0], greaterThan(maroonMapped[2] + 50));
    });
  });

  group('Real Syarh al-Usus .otbook Cross-Language Compatibility', () {
    test('Dart decrypts real Python-packed syarh_al_usus_v1.otbook TOC, FTS5, & Reflow',
        () async {
      final otbFile = File(
        '/Users/apple/Downloads/ramadhan/ecosystem/openturath_maktabah/storage/books/syarh_al_usus/syarh_al_usus_v1.otbook',
      );
      final manifestFile = File(
        '/Users/apple/Downloads/ramadhan/ecosystem/openturath_maktabah/storage/books/syarh_al_usus/syarh_al_usus_v1_manifest.secret.json',
      );
      if (!await otbFile.exists() || !await manifestFile.exists()) {
        return;
      }
      final manifest =
          jsonDecode(await manifestFile.readAsString()) as Map<String, dynamic>;
      final cek = OtbookCrypto.b64uDecode(manifest['cek_b64'].toString());

      final vault = OtbookVaultService(vaultDirOverride: otbFile.parent);
      final header = await vault.readHeader(otbFile);
      expect(header.bookId, 'syarh_al_usus');
      expect(header.pageCount, 1207);
      expect(header.originalPdfSize, 19274001);

      final toc = await vault.readToc(otbookFile: otbFile, cekBytes: cek);
      expect(toc.length, 1110);

      final reflow =
          await vault.readReflowDocument(otbookFile: otbFile, cekBytes: cek);
      expect(reflow, isNotNull);
      expect(reflow!.footnotes.length, 778);
      expect(reflow.imagesBase64.length, 11);

      final search = OtbookSearchService();
      await search.loadBookIndex(
        vault: vault,
        book: const MaktabahBook(
          bookId: 'syarh_al_usus',
          bookVersion: 1,
          titleAr: 'شرح الأسس والمنطلقات',
          titleId: 'Syarh al-Usus wa al-Munthalaqat',
          authorAr: 'الحبيب أبو بكر العدني بن علي المشهور',
          pageCount: 1207,
          printedPageOffset: 1,
          isFree: false,
        ),
        cekBytes: cek,
      );
      final hits = search.search('فقه التحولات');
      expect(hits.length, greaterThan(20));
      search.dispose();
    });

    test('Dart decrypts latest Python-packed syarh_al_usus_v2.otbook TOC, Blinded SSE & KWIC',
        () async {
      final otbFile = File(
        '/Users/apple/Downloads/ramadhan/ecosystem/openturath_maktabah/storage/books/syarh_al_usus/syarh_al_usus_v2.otbook',
      );
      final manifestFile = File(
        '/Users/apple/Downloads/ramadhan/ecosystem/openturath_maktabah/storage/books/syarh_al_usus/syarh_al_usus_v2_manifest.secret.json',
      );
      if (!await otbFile.exists() || !await manifestFile.exists()) {
        return;
      }
      final manifest =
          jsonDecode(await manifestFile.readAsString()) as Map<String, dynamic>;
      final cek = OtbookCrypto.b64uDecode(manifest['cek_b64'].toString());

      final vault = OtbookVaultService(vaultDirOverride: otbFile.parent);
      final header = await vault.readHeader(otbFile);
      expect(header.version, 2);
      expect(header.bookId, 'syarh_al_usus');
      expect(header.pageCount, 1207);
      expect(header.streams.containsKey('search'), isFalse);
      expect(header.streams.containsKey('reflow'), isFalse);
      expect(header.streams.containsKey('sse'), isTrue);
      expect(header.streams.containsKey('kwic'), isTrue);

      final toc = await vault.readToc(otbookFile: otbFile, cekBytes: cek);
      expect(toc.length, greaterThanOrEqualTo(1100));

      final search = OtbookSearchService();
      await search.loadBookIndex(
        vault: vault,
        book: MaktabahBook.syarhAlUsusFallback,
        cekBytes: cek,
        tocEntries: toc,
      );
      final hits = search.search('فقه التحولات');
      expect(hits.length, greaterThan(20));
      search.dispose();
    });

    test('Dart decrypts Python-packed .otbook v2 Blinded HMAC SSE with ZERO plaintext Word prose',
        () async {
      final otbFile = File(
        '/Users/apple/Downloads/ramadhan/ecosystem/openturath_maktabah/storage/books/al_iqlid/al_iqlid_v2.otbook',
      );
      final manifestFile = File(
        '/Users/apple/Downloads/ramadhan/ecosystem/openturath_maktabah/storage/books/al_iqlid/al_iqlid_v2_manifest.secret.json',
      );
      if (!await otbFile.exists() || !await manifestFile.exists()) {
        return;
      }
      final manifest =
          jsonDecode(await manifestFile.readAsString()) as Map<String, dynamic>;
      final cek = OtbookCrypto.b64uDecode(manifest['cek_b64'].toString());

      final vault = OtbookVaultService(vaultDirOverride: otbFile.parent);
      final header = await vault.readHeader(otbFile);
      expect(header.version, 2);
      expect(header.bookId, 'al_iqlid');
      expect(
        await vault.readStreamJson(
          otbookFile: otbFile,
          cekBytes: cek,
          streamName: 'search',
        ),
        isNull,
      );
      expect(
        await vault.readReflowDocument(otbookFile: otbFile, cekBytes: cek),
        isNull,
      );

      final sse = await vault.readStreamJson(
        otbookFile: otbFile,
        cekBytes: cek,
        streamName: 'sse',
      );
      expect(sse, isA<Map>());
      final rawDump = jsonEncode(sse);
      expect(rawDump.contains('التحولات'), isFalse);
      expect(rawDump.contains('الإقليد'), isFalse);

      final search = OtbookSearchService();
      await search.loadBookIndex(
        vault: vault,
        book: const MaktabahBook(
          bookId: 'al_iqlid',
          bookVersion: 2,
          titleAr: 'الإقليد',
          titleId: 'Al-Iqlid',
          authorAr: 'الحبيب أبو بكر العدني',
          pageCount: 70,
        ),
        cekBytes: cek,
      );
      final hits = search.search('التحولات');
      expect(hits, isNotEmpty);
      search.dispose();
    });
  });

  group('TLS Pinning, VIP Sync, & Cross-Device Reading Sync', () {
    test('TlsPinningConfig verifies hex and sha256/b64 pins and rejects mismatches',
        () {
      final der = Uint8List.fromList([1, 2, 3, 4, 5, 6, 7, 8]);
      final digest = crypto_hash.sha256.convert(der);
      final hexPin = digest.toString();
      final b64Pin = 'sha256/${base64Encode(digest.bytes)}';

      expect(TlsPinningConfig.matchesDerCertificate(der, [hexPin]), isTrue);
      expect(TlsPinningConfig.matchesDerCertificate(der, [b64Pin]), isTrue);
      expect(
        TlsPinningConfig.matchesDerCertificate(der, ['deadbeef' * 8]),
        isFalse,
      );
      expect(TlsPinningConfig.matchesDerCertificate(der, const []), isTrue);
    });

    test('All canonical VIP emails are recognized', () {
      expect(UserModel.isVipEmail('hus180402@gmail.com'), isTrue);
      expect(UserModel.isVipEmail('macbookairm1ku@gmail.com'), isTrue);
      expect(UserModel.isVipEmail('prilatief@gmail.com'), isTrue);
      expect(UserModel.isVipEmail('yasser110271@gmail.com'), isTrue);
      expect(UserModel.isVipEmail('biasa@example.com'), isFalse);
    });

    test('ReadingProgressService pulls and merges remote progress & bookmarks',
        () async {
      SharedPreferences.setMockInitialValues({});
      final secureStore = InMemoryKeyValueStore();
      await secureStore.write('ntw_session_token_v1', 'tok123');
      final mockClient = MockClient((req) async {
        if (req.url.path.endsWith('/sync') && req.method == 'GET') {
          return http.Response.bytes(
            utf8.encode(
              jsonEncode({
                'success': true,
                'items': [
                  {
                    'book_id': 'syarh_al_usus',
                    'last_pdf_page': 250,
                    'last_printed_page': 249,
                    'bookmarks': [
                      {
                        'id': 'bm_remote_1',
                        'book_id': 'syarh_al_usus',
                        'book_title': 'شرح الأسس والمنطلقات',
                        'pdf_page': 250,
                        'printed_page': 249,
                        'chapter_title': 'الدرس العاشر',
                        'created_at': '2026-12-01T12:00:00Z',
                      }
                    ],
                    'notes': [],
                    'updated_at': '2026-12-01T12:00:00Z',
                  }
                ],
              }),
            ),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        return http.Response('{}', 404);
      });

      final api = MaktabahApiService(
        baseUrl: 'https://maktabah.openturath.id',
        httpClient: mockClient,
        secureStore: secureStore,
      );
      final svc = ReadingProgressService();
      await svc.pullAndMergeFromServer(
        api: api,
        knownBooks: const [MaktabahBook.syarhAlUsusFallback],
      );

      final last = await svc.getLastReadBook();
      expect(last?.pdfPage, 250);
      expect(last?.printedPage, 249);
      final bms = await svc.loadBookmarks(bookId: 'syarh_al_usus');
      expect(bms.any((b) => b.id == 'bm_remote_1'), isTrue);
    });

    test('BookAudioTrack & MaktabahBook serialize/deserialize audio_tracks', () {
      final book = MaktabahBook.fromJson({
        'book_id': 'syarh_al_usus',
        'title_ar': 'شرح الأسس والمنطلقات',
        'title_id': 'Syarh al-Usus',
        'author_ar': 'الحبيب أبو بكر المشهور',
        'audio_tracks': [
          {
            'track_id': 'dars_01',
            'title': 'الدرس الأول: تمهيد في فقه التحولات',
            'speaker': 'Al-Habib Abu Bakr',
            'chapter_pdf_page': 15,
            'duration_seconds': 1840,
            'audio_url': 'https://maktabah.openturath.id/media/dars_01.mp3',
          }
        ],
      });
      expect(book.audioTracks, hasLength(1));
      expect(book.audioTracks.first.trackId, 'dars_01');
      expect(book.audioTracks.first.chapterPdfPage, 15);
      final roundTrip = MaktabahBook.fromJson(book.toJson());
      expect(roundTrip.audioTracks.first.audioUrl,
          'https://maktabah.openturath.id/media/dars_01.mp3');
    });

    test('loadBundledCatalog loads 44 books and full bundle offline cleanly',
        () async {
      final api = MaktabahApiService(
        baseUrl: 'https://maktabah.openturath.id',
        secureStore: InMemoryKeyValueStore(),
      );
      final snap = await api.loadBundledCatalog();
      expect(snap, isNotNull);
      expect(snap!.books.length, 44);
      expect(
        snap.bundles.any((b) => b.bundleId == 'maktabah_tahawwulat_lengkap'),
        isTrue,
      );
    });

    test(
        'fetchCatalog preserves all 44 bundled books even when server returns only 1 book',
        () async {
      final mockClient = MockClient((req) async {
        if (req.url.path.endsWith('/catalog')) {
          return http.Response.bytes(
            utf8.encode(
              jsonEncode({
                'success': true,
                'books': [
                  {
                    ...MaktabahBook.syarhAlUsusFallback.toJson(),
                    'is_owned': true,
                  }
                ],
                'bundles': [],
              }),
            ),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        return http.Response('{}', 404);
      });

      final api = MaktabahApiService(
        baseUrl: 'https://maktabah.openturath.id',
        httpClient: mockClient,
        secureStore: InMemoryKeyValueStore(),
      );
      final snap = await api.fetchCatalog();
      expect(snap.books.length, 44);
      final syarh = snap.books.firstWhere((b) => b.bookId == 'syarh_al_usus');
      expect(syarh.isOwned, isTrue);
      expect(snap.books.where((b) => b.isFree).length, 43);
    });

    test(
        'BundledFreeBookKeys covers 43 free books, strictly excludes syarh_al_usus, and unlocks offline free book cleanly',
        () async {
      expect(BundledFreeBookKeys.hasKey('syarh_al_usus'), isFalse);
      expect(
        BundledFreeBookKeys.unwrapFreeBookCek('syarh_al_usus', bookVersion: 2),
        isNull,
      );

      final api = MaktabahApiService(
        baseUrl: 'https://maktabah.openturath.id',
        secureStore: InMemoryKeyValueStore(),
      );
      final snap = (await api.loadBundledCatalog())!;
      final freeBooks = snap.books.where((b) => b.isFree).toList();
      expect(freeBooks.length, 43);
      for (final b in freeBooks) {
        expect(
          BundledFreeBookKeys.hasKey(b.bookId, bookVersion: b.bookVersion),
          isTrue,
          reason: '${b.bookId} missing free offline key',
        );
      }

      // Paid book cannot bypass license check
      final licService = OfflineLicenseService(store: InMemoryKeyValueStore());
      final paidCheck = await licService.resolveBookLicense(
        book: MaktabahBook.syarhAlUsusFallback,
      );
      expect(paidCheck.isValid, isFalse);

      // Free bundled book materializes & unlocks offline with valid TOC and zero Word reflow
      final iqlid = freeBooks.firstWhere((b) => b.bookId == 'al_iqlid');
      final freeCheck = await licService.resolveBookLicense(book: iqlid);
      expect(freeCheck.isValid, isTrue);

      final tmpDir = await Directory.systemTemp.createTemp('otb_bundle_test_');
      try {
        final vault = OtbookVaultService(vaultDirOverride: tmpDir);
        final otbFile = await vault.ensureBookAvailable(iqlid);
        expect(await otbFile.exists(), isTrue);

        final header = await vault.readHeader(otbFile);
        expect(header.streams.containsKey('reflow'), isFalse);
        expect(header.streams.containsKey('search'), isFalse);
        expect(header.streams.containsKey('sse'), isTrue);
        expect(header.streams.containsKey('kwic'), isTrue);

        final toc = await vault.readToc(
          otbookFile: otbFile,
          cekBytes: freeCheck.cekBytes!,
        );
        expect(toc, isNotEmpty);

        final search = OtbookSearchService();
        await search.loadBookIndex(
          vault: vault,
          book: iqlid,
          cekBytes: freeCheck.cekBytes!,
          tocEntries: toc,
        );
        final localHits = search.search('الايمان');
        expect(localHits, isNotEmpty);
        expect(localHits.first.snippet, isNot(contains('Cocok terindeks')));
        expect(localHits.first.snippet, contains('\uE000'));
        expect(localHits.first.snippet, contains('\uE001'));
        search.dispose();

        final acrossHits = await OtbookSearchService.searchAcrossBooks(
          query: 'الايمان',
          vault: vault,
          unlockedBooks: [(book: iqlid, cek: freeCheck.cekBytes!)],
        );
        expect(acrossHits, isNotEmpty);
        expect(acrossHits.first.snippet, isNot(contains('Cocok terindeks')));
        expect(acrossHits.first.snippet, contains('\uE000'));
        expect(acrossHits.first.snippet, contains('\uE001'));
        OtbookCrypto.zeroFill(freeCheck.cekBytes);
      } finally {
        await tmpDir.delete(recursive: true);
      }
    });

    test(
        'OtbookVaultService auto-heals stale/corrupt cached .otbook & repairLocalBook forces refresh',
        () async {
      final api = MaktabahApiService(
        baseUrl: 'https://maktabah.openturath.id',
        secureStore: InMemoryKeyValueStore(),
      );
      final snap = (await api.loadBundledCatalog())!;
      final iqlid = snap.books.firstWhere((b) => b.bookId == 'al_iqlid');
      final licService = OfflineLicenseService(store: InMemoryKeyValueStore());
      final freeCheck = await licService.resolveBookLicense(book: iqlid);
      expect(freeCheck.isValid, isTrue);

      final tmpDir = await Directory.systemTemp.createTemp('otb_heal_test_');
      try {
        final vault = OtbookVaultService(vaultDirOverride: tmpDir);
        final staleFile =
            await vault.getOtbookFile(iqlid.bookId, iqlid.bookVersion);
        // Simulate corrupt/stale v1 bytes (> 64 bytes) on disk
        await staleFile.writeAsBytes(List<int>.filled(256, 0x5A));

        final healedFile = await vault.ensureBookAvailable(iqlid);
        final toc = await vault.readToc(
          otbookFile: healedFile,
          cekBytes: freeCheck.cekBytes!,
        );
        expect(toc, isNotEmpty);

        // Also verify explicit repairLocalBook overwrites tampered file
        await healedFile.writeAsBytes(List<int>.filled(128, 0x42));
        final repaired = await vault.repairLocalBook(iqlid);
        final tocAfterRepair = await vault.readToc(
          otbookFile: repaired,
          cekBytes: freeCheck.cekBytes!,
        );
        expect(tocAfterRepair.length, toc.length);
        OtbookCrypto.zeroFill(freeCheck.cekBytes);
      } finally {
        await tmpDir.delete(recursive: true);
      }
    });

    test(
        'DeviceKeyService fails closed with DeviceKeyUnavailableException if SecureStore fails',
        () async {
      SharedPreferences.setMockInitialValues({});
      final throwingStore = _FailingSecureKeyValueStore();
      final svc = DeviceKeyService(store: throwingStore);
      await expectLater(
        svc.getOrCreateDeviceKeyPair(),
        throwsA(isA<DeviceKeyUnavailableException>()),
      );
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('ntw_device_x25519_seed_v1'), isNull);
    });

    test(
        'OfflineLicenseService enforces pinned Ed25519 key on FlutterSecureKeyValueStore and per-email license isolation',
        () async {
      final prodLic = OfflineLicenseService(store: FlutterSecureKeyValueStore());
      expect(
        await prodLic.getServerPublicKeyB64(),
        equals(AppConstants.vpsLicenseEd25519PubB64),
      );

      final store = InMemoryKeyValueStore();
      final keySvc = DeviceKeyService(store: store);
      final licSvc = OfflineLicenseService(
        store: store,
        deviceKeyService: keySvc,
      );
      final deviceKp = await keySvc.getOrCreateDeviceKeyPair();
      final serverEdKp = await Ed25519().newKeyPair();
      final serverPubB64 = OtbookCrypto.b64uEncode(
        (await serverEdKp.extractPublicKey()).bytes,
      );
      final ephKp = await X25519().newKeyPair();
      final ephPubB64 = OtbookCrypto.b64uEncode(
        (await ephKp.extractPublicKey()).bytes,
      );
      final devicePub = await deviceKp.extractPublicKey();
      final cek = Uint8List.fromList(List<int>.generate(32, (i) => i + 11));
      const userA = 'pembeli.a@openturath.id';
      const userB = 'pembeli.b@openturath.id';
      const bookId = 'syarh_al_usus';
      const bookVer = 2;
      const devHash = 'dev-iso-001';
      const licId = 'lic-iso-001';

      final shared = await X25519().sharedSecretKey(
        keyPair: ephKp,
        remotePublicKey: devicePub,
      );
      final wrapKey = await Hkdf(hmac: Hmac.sha256(), outputLength: 32)
          .deriveKey(
        secretKey: shared,
        nonce: utf8.encode('otbook-wrap-v1'),
        info: utf8.encode('$userA:$devHash:$bookId:$bookVer'),
      );
      final nonce = List<int>.filled(12, 3);
      final aad = utf8.encode(licId);
      final box = await AesGcm.with256bits().encrypt(
        cek,
        secretKey: wrapKey,
        nonce: nonce,
        aad: aad,
      );
      final payload = <String, dynamic>{
        'license_id': licId,
        'user_email': userA,
        'device_hash': devHash,
        'book_id': bookId,
        'book_version': bookVer,
        'issued_at': '2026-12-07T00:00:00Z',
        'valid_until':
            DateTime.now().toUtc().add(const Duration(days: 45)).toIso8601String(),
        'max_devices': 2,
        'eph_pub_b64': ephPubB64,
        'wrap_nonce_b64': OtbookCrypto.b64uEncode(nonce),
        'wrapped_cek_b64':
            OtbookCrypto.b64uEncode([...box.cipherText, ...box.mac.bytes]),
      };
      final canonical = OtbookCrypto.canonicalJsonString(payload);
      final sig = await Ed25519().sign(utf8.encode(canonical), keyPair: serverEdKp);

      await licSvc.saveLicense(
        payload: payload,
        signatureB64: OtbookCrypto.b64uEncode(sig.bytes),
        serverPubB64: serverPubB64,
      );

      final resA = await licSvc.verifyAndUnwrapLicense(
        bookId: bookId,
        activeUserEmail: userA,
        overrideDeviceHash: devHash,
      );
      expect(resA.isValid, isTrue);
      OtbookCrypto.zeroFill(resA.cekBytes);

      final resB = await licSvc.verifyAndUnwrapLicense(
        bookId: bookId,
        activeUserEmail: userB,
        overrideDeviceHash: devHash,
      );
      expect(resB.isValid, isFalse);
      expect(resB.status, LicenseValidationStatus.missing);
    });

    test(
        'ReadingProgressService isolates bookmarks per account and honors deletion tombstones',
        () async {
      SharedPreferences.setMockInitialValues({});
      MaktabahApiService.instance.currentUserNotifier.value =
          const MaktabahSessionUser(email: 'a@example.com', name: 'A');
      final progSvc = ReadingProgressService();
      await progSvc.toggleBookmark(
        BookPageBookmark(
          id: 'bm-a-1',
          bookId: 'al_iqlid',
          bookTitle: 'الإقليد',
          pdfPage: 10,
          printedPage: 8,
          chapterTitle: 'Bab 1',
          createdAt: DateTime.utc(2026, 12, 7),
        ),
      );
      expect((await progSvc.loadBookmarks(bookId: 'al_iqlid')).length, equals(1));

      // Switch to account B -> account A's bookmark must not leak
      MaktabahApiService.instance.currentUserNotifier.value =
          const MaktabahSessionUser(email: 'b@example.com', name: 'B');
      expect((await progSvc.loadBookmarks(bookId: 'al_iqlid')).isEmpty, isTrue);

      // Delete inside A & ensure tombstone tracks it
      MaktabahApiService.instance.currentUserNotifier.value =
          const MaktabahSessionUser(email: 'a@example.com', name: 'A');
      await progSvc.deleteBookmarkById('bm-a-1');
      expect((await progSvc.loadBookmarks(bookId: 'al_iqlid')).isEmpty, isTrue);
      MaktabahApiService.instance.currentUserNotifier.value = null;
    });

    test(
        'MaktabahApiService fetchCatalog preserves newer local v2 metadata when server returns old v1',
        () async {
      SharedPreferences.setMockInitialValues({});
      final client = MockClient((req) async {
        if (req.url.path.endsWith('/catalog')) {
          return http.Response(
            jsonEncode({
              'ed25519_pub_b64': '',
              'books': [
                {
                  'book_id': 'syarh_al_usus',
                  'book_version': 1,
                  'title_ar': 'شرح الأسس والمنطلقات القديم',
                  'title_id': 'Syarh al-Usus Lama',
                  'is_free': false,
                  'is_owned': true,
                  'price_idr': 99000,
                }
              ],
              'bundles': [],
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        return http.Response('{}', 404);
      });

      final api = MaktabahApiService(
        baseUrl: 'https://maktabah.openturath.id',
        httpClient: client,
        secureStore: InMemoryKeyValueStore(),
      );
      final snap = await api.fetchCatalog(allowCacheFallback: false);
      final syarh = snap.books.firstWhere((b) => b.bookId == 'syarh_al_usus');
      expect(syarh.bookVersion, greaterThanOrEqualTo(2));
      expect(syarh.shortTitleAr, isNotEmpty);
      expect(syarh.isOwned, isTrue);
    });

    test(
        'Dynamic Content OTA supports new free books, TOC caching, and never overrides syarh_al_usus',
        () async {
      SharedPreferences.setMockInitialValues({});
      final tempDir = Directory.systemTemp.createTempSync('ot_ota_test_');
      addTearDown(() => tempDir.deleteSync(recursive: true));

      final cek = Uint8List.fromList(List<int>.generate(32, (i) => i + 7));
      final mask = crypto_hash.sha256
          .convert(utf8.encode('OT-NTW-FREE-V2:ota_risalah_jadidah:v1:dawair-tahawwulat'))
          .bytes;
      final sealed = Uint8List.fromList([
        for (var i = 0; i < cek.length; i++) cek[i] ^ mask[i % mask.length],
      ]);

      // Security check: syarh_al_usus can never be added to runtime free keys
      await BundledFreeBookKeys.registerRuntimeFreeKey(
        bookId: 'syarh_al_usus',
        bookVersion: 99,
        sealedB64: base64Encode(sealed),
      );
      expect(BundledFreeBookKeys.hasKey('syarh_al_usus', bookVersion: 99), isFalse);

      // Register runtime OTA free book + verify CEK unwrap + TOC cache
      await BundledFreeBookKeys.registerRuntimeFreeKey(
        bookId: 'ota_risalah_jadidah',
        bookVersion: 1,
        sealedB64: base64Encode(sealed),
      );
      expect(
        BundledFreeBookKeys.unwrapFreeBookCek('ota_risalah_jadidah', bookVersion: 1),
        equals(cek),
      );

      final vault = OtbookVaultService(vaultDirOverride: tempDir);
      final client = MockClient((req) async {
        if (req.url.path.endsWith('/books/ota_risalah_jadidah/toc')) {
          return http.Response(
            jsonEncode({
              'success': true,
              'book_id': 'ota_risalah_jadidah',
              'book_version': 1,
              'entries': [
                {'title': 'المقدمة OTA', 'pdf_page': 1, 'printed_page': 1, 'depth': 0},
              ],
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        return http.Response('{}', 404);
      });
      final api = MaktabahApiService(
        baseUrl: 'https://maktabah.openturath.id',
        httpClient: client,
        secureStore: InMemoryKeyValueStore(),
      );

      final remoteToc = await api.fetchBookToc(
        'ota_risalah_jadidah',
        bookVersion: 1,
        vault: vault,
      );
      expect(remoteToc.length, equals(1));
      expect(remoteToc.first.title, equals('المقدمة OTA'));
      await Future<void>.delayed(const Duration(milliseconds: 20));
      final cachedToc = await vault.readCachedOtaToc('ota_risalah_jadidah', 1);
      expect(cachedToc.length, equals(1));
    });

    test(
        'OfflineLicenseService prefers deterministic BundledFreeBookKeys for free books even if stale server license exists',
        () async {
      SharedPreferences.setMockInitialValues({});
      final store = InMemoryKeyValueStore();
      // Plant a stale/corrupt stored license under real OfflineLicenseService key prefixes
      final staleJson = jsonEncode({
        'payload': {
          'license_id': 'LIC-STALE',
          'user_email': 'user@example.com',
          'book_id': 'al_usus_wal_munthalaqat',
          'book_version': 2,
          'device_hash': 'dev1',
          'valid_until': '2099-01-01T00:00:00Z',
          'otbook_sha256': '0000',
        },
        'signature_b64': 'bad',
      });
      await store.write(
        'ntw_book_license_v1_al_usus_wal_munthalaqat',
        staleJson,
      );
      final emailDigest = crypto_hash.sha256
          .convert(utf8.encode('user@example.com'))
          .toString()
          .substring(0, 16);
      await store.write(
        'ntw_book_license_v2_${emailDigest}_al_usus_wal_munthalaqat',
        staleJson,
      );
      final svc = OfflineLicenseService(store: store);
      const book = MaktabahBook(
        bookId: 'al_usus_wal_munthalaqat',
        bookVersion: 2,
        titleAr: 'الأسس والمنطلقات',
        titleId: 'Al-Usus wa al-Munthalaqat',
        authorAr: 'الحبيب أبو بكر',
        pageCount: 100,
        isFree: true,
      );
      final res = await svc.resolveBookLicense(
        book: book,
        activeUserEmail: 'user@example.com',
      );
      expect(res.isValid, isTrue);
      expect(
        res.cekBytes,
        equals(BundledFreeBookKeys.unwrapFreeBookCek('al_usus_wal_munthalaqat', bookVersion: 2)),
      );
    });

    test('OtbookCrypto.zeroFill safely handles UnmodifiableUint8ListView from native plugins', () {
      final raw = Uint8List.fromList([1, 2, 3, 4]);
      // ignore: sdk_version_since
      final unmod = raw.asUnmodifiableView();
      expect(() => OtbookCrypto.zeroFill(unmod), returnsNormally);
    });

    test(
        'OfflineLicenseService preserves forensic license when forensic SHA differs from catalog master SHA and recovers clockRollback from signed server_now',
        () async {
      final store = InMemoryKeyValueStore();
      final keyService = DeviceKeyService(store: store);
      final licenseService = OfflineLicenseService(
        store: store,
        deviceKeyService: keyService,
      );
      final deviceKp = await keyService.getOrCreateDeviceKeyPair();
      final ed25519 = Ed25519();
      final serverEdKp = await ed25519.newKeyPair();
      final serverPubB64 =
          OtbookCrypto.b64uEncode((await serverEdKp.extractPublicKey()).bytes);

      Future<({Map<String, dynamic> payload, String sig})> buildSigned({
        required String edition,
        required String otbookSha256,
        required String masterSha256,
        required String serverNow,
      }) async {
        final x25519 = X25519();
        final ephKp = await x25519.newKeyPair();
        final cekPlain = Uint8List.fromList(List<int>.generate(32, (i) => i + 3));
        final shared = await x25519.sharedSecretKey(
          keyPair: ephKp,
          remotePublicKey: deviceKp.publicKey,
        );
        final wrapKey = await Hkdf(hmac: Hmac.sha256(), outputLength: 32)
            .deriveKey(
          secretKey: shared,
          nonce: utf8.encode('otbook-wrap-v1'),
          info: utf8.encode('pembeli@example.com:dev_f1:syarh_al_usus:1'),
        );
        final nonce = Uint8List.fromList(List<int>.generate(12, (i) => i + 5));
        final sealed = await AesGcm.with256bits().encrypt(
          cekPlain,
          secretKey: wrapKey,
          nonce: nonce,
          aad: utf8.encode('LIC-FORENSIC-1'),
        );
        final wrapped =
            Uint8List.fromList([...sealed.cipherText, ...sealed.mac.bytes]);
        final payload = <String, dynamic>{
          'license_id': 'LIC-FORENSIC-1',
          'user_email': 'pembeli@example.com',
          'book_id': 'syarh_al_usus',
          'book_version': 1,
          'edition': edition,
          'master_sha256': masterSha256,
          'device_hash': 'dev_f1',
          'eph_pub_b64':
              OtbookCrypto.b64uEncode((await ephKp.extractPublicKey()).bytes),
          'wrap_nonce_b64': OtbookCrypto.b64uEncode(nonce),
          'wrapped_cek_b64': OtbookCrypto.b64uEncode(wrapped),
          'watermark_label': 'Pembeli · pem***@example.com',
          'otbook_sha256': otbookSha256,
          'otbook_size': 21000000,
          'issued_at': serverNow,
          'server_now': serverNow,
          'valid_until': '2027-06-01T00:00:00Z',
        };
        final sig = await ed25519.sign(
          utf8.encode(OtbookCrypto.canonicalJsonString(payload)),
          keyPair: serverEdKp,
        );
        return (payload: payload, sig: OtbookCrypto.b64uEncode(sig.bytes));
      }

      // Simulasikan jam rusak ke masa depan (2028) yang memicu clockRollback di 2026
      await store.write(
        'ntw_monotonic_clock_ms_v1',
        DateTime.utc(2028, 1, 1).millisecondsSinceEpoch.toString(),
      );

      final realNow = DateTime.utc(2026, 12, 11, 10, 0);
      final forensic = await buildSigned(
        edition: 'forensic',
        otbookSha256: 'forensic_buyer_sha_9999',
        masterSha256: 'catalog_master_sha_1111',
        serverNow: realNow.toIso8601String(),
      );
      await licenseService.saveLicense(
        payload: forensic.payload,
        signatureB64: forensic.sig,
        serverPubB64: serverPubB64,
        nowOverride: realNow,
      );

      // Harus VALID walau otbook_sha256 forensik != book.otbookSha256 master, dan clockRollback pulih
      const paidBook = MaktabahBook(
        bookId: 'syarh_al_usus',
        bookVersion: 1,
        titleAr: 'شرح الأسس والمنطلقات',
        titleId: 'Syarh al-Usus',
        authorAr: 'الحبيب أبو بكر',
        pageCount: 1207,
        isFree: false,
        otbookSha256: 'catalog_master_sha_1111',
      );
      final okRes = await licenseService.resolveBookLicense(
        book: paidBook,
        activeUserEmail: 'pembeli@example.com',
        overrideDeviceHash: 'dev_f1',
        nowOverride: realNow,
      );
      expect(okRes.status, LicenseValidationStatus.valid);
      expect(okRes.isValid, isTrue);

      // Bila master_sha256 berubah (kitab diperbarui admin), barulah lisensi harus invalidated
      const updatedMasterBook = MaktabahBook(
        bookId: 'syarh_al_usus',
        bookVersion: 1,
        titleAr: 'شرح الأسس والمنطلقات',
        titleId: 'Syarh al-Usus',
        authorAr: 'الحبيب أبو بكر',
        pageCount: 1207,
        isFree: false,
        otbookSha256: 'catalog_master_sha_2222',
      );
      final staleRes = await licenseService.resolveBookLicense(
        book: updatedMasterBook,
        activeUserEmail: 'pembeli@example.com',
        overrideDeviceHash: 'dev_f1',
        nowOverride: realNow,
      );
      expect(staleRes.status, LicenseValidationStatus.missing);
    });

    test(
        'OtbookVaultService.hasVerifiedLocalBook rejects another buyer forensic .otbook on disk when SHA differs from active license',
        () async {
      final tmpDir = await Directory.systemTemp.createTemp('otvault_forensic_');
      addTearDown(() async {
        if (await tmpDir.exists()) await tmpDir.delete(recursive: true);
      });
      final vault = OtbookVaultService(vaultDirOverride: tmpDir);
      const paidBook = MaktabahBook(
        bookId: 'syarh_al_usus',
        bookVersion: 2,
        titleAr: 'شرح الأسس والمنطلقات',
        titleId: 'Syarh al-Usus',
        authorAr: 'الحبيب أبو بكر',
        pageCount: 1207,
        isFree: false,
        otbookSha256: 'master_catalog_sha',
      );

      // Tulis berkas forensik akun A di vault lokal
      final f = await vault.getOtbookFile('syarh_al_usus', 2);
      final buyerABytes = Uint8List.fromList(List<int>.generate(256, (i) => i));
      await f.writeAsBytes(buyerABytes, flush: true);
      final buyerASha = crypto_hash.sha256.convert(buyerABytes).toString();

      // Cocok untuk akun A
      expect(
        await vault.hasVerifiedLocalBook(paidBook, expectedSha256: buyerASha),
        isTrue,
      );
      // Harus FALSE bila lisensi aktif milik akun B (SHA forensik berbeda)
      expect(
        await vault.hasVerifiedLocalBook(
          paidBook,
          expectedSha256: '53723fb83ae6d938b9a122f1ac18509be7a23093f44acda1cec78899146b9cdb',
        ),
        isFalse,
      );
      // Harus FALSE bila lisensi akun aktif belum ada (memaksa alur download/verifikasi)
      expect(
        await vault.hasVerifiedLocalBook(paidBook, expectedSha256: null),
        isFalse,
      );
    });
  });
}

class _FailingSecureKeyValueStore implements SecureKeyValueStore {
  @override
  Future<void> delete(String key) async => throw Exception('Keychain locked');

  @override
  Future<String?> read(String key) async => throw Exception('Keychain locked');

  @override
  Future<void> write(String key, String value) async =>
      throw Exception('Keychain locked');
}
