import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:cryptography/cryptography.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdfrx/pdfrx.dart';

import '../models/maktabah_book.dart';
import 'bundled_free_book_keys.dart';
import 'otbook_crypto.dart';
import 'tls_pinning.dart';

class OtbookVaultService {
  OtbookVaultService({Directory? vaultDirOverride, Dio? dio})
      : _vaultDirOverride = vaultDirOverride,
        _dio = dio ?? TlsPinningConfig.createPinnedDio();

  final Directory? _vaultDirOverride;
  final Dio _dio;
  static String? _cachedSupportRootPath;

  static Future<void> warmSupportRoot() async {
    if (_cachedSupportRootPath != null) return;
    try {
      final supportDir = await getApplicationSupportDirectory();
      _cachedSupportRootPath = supportDir.path;
    } catch (_) {}
  }

  static File? resolveCachedCoverSync(String bookId, int bookVersion) {
    final root = _cachedSupportRootPath;
    if (root == null) return null;
    final f = File(p.join(root, 'ota_cache', 'covers', '${bookId}_v$bookVersion.webp'));
    return f.existsSync() && f.lengthSync() > 128 ? f : null;
  }

  Future<Directory> getVaultDirectory() async {
    final override = _vaultDirOverride;
    if (override != null) {
      if (!await override.exists()) {
        await override.create(recursive: true);
      }
      return override;
    }
    final supportDir = await getApplicationSupportDirectory();
    final dir = Directory(p.join(supportDir.path, 'vault'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<Directory> getOtaCoversDirectory() async {
    final override = _vaultDirOverride;
    final root = override ?? await getApplicationSupportDirectory();
    if (override == null) {
      _cachedSupportRootPath ??= root.path;
    }
    final dir = Directory(p.join(root.path, 'ota_cache', 'covers'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<Directory> getOtaTocsDirectory() async {
    final override = _vaultDirOverride;
    final root = override ?? await getApplicationSupportDirectory();
    if (override == null) {
      _cachedSupportRootPath ??= root.path;
    }
    final dir = Directory(p.join(root.path, 'ota_cache', 'tocs'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<File> getOtaCoverFile(String bookId, int bookVersion) async {
    final dir = await getOtaCoversDirectory();
    return File(p.join(dir.path, '${bookId}_v$bookVersion.webp'));
  }

  Future<File?> ensureOtaCoverCached({
    required String bookId,
    required int bookVersion,
    required String coverUrl,
  }) async {
    if (coverUrl.trim().isEmpty) return null;
    final target = await getOtaCoverFile(bookId, bookVersion);
    if (await target.exists() && await target.length() > 128) {
      return target;
    }
    try {
      final part = File('${target.path}.part');
      await _dio.download(coverUrl, part.path);
      if (await part.exists() && await part.length() > 128) {
        if (await target.exists()) await target.delete();
        return part.rename(target.path);
      }
      if (await part.exists()) await part.delete();
    } catch (_) {}
    return null;
  }

  Future<File> getOtaTocFile(String bookId, int bookVersion) async {
    final dir = await getOtaTocsDirectory();
    return File(p.join(dir.path, '${bookId}_v$bookVersion.json'));
  }

  Future<void> cacheOtaToc({
    required String bookId,
    required int bookVersion,
    required List<Map<String, dynamic>> rawEntries,
  }) async {
    if (rawEntries.isEmpty) return;
    final target = await getOtaTocFile(bookId, bookVersion);
    final part = File('${target.path}.part');
    await part.writeAsString(jsonEncode(rawEntries), flush: true);
    if (await target.exists()) await target.delete();
    await part.rename(target.path);
  }

  Future<List<TocEntry>> readCachedOtaToc(String bookId, int bookVersion) async {
    try {
      final f = await getOtaTocFile(bookId, bookVersion);
      if (!await f.exists()) return const [];
      final decoded = jsonDecode(await f.readAsString());
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map>()
          .map((e) => TocEntry.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<File> getOtbookFile(String bookId, int bookVersion) async {
    final dir = await getVaultDirectory();
    return File(p.join(dir.path, '${bookId}_v$bookVersion.otbook'));
  }

  Future<File> getSamplePdfFile(String bookId, int bookVersion) async {
    final dir = await getVaultDirectory();
    return File(p.join(dir.path, '${bookId}_v${bookVersion}_sample.pdf'));
  }

  Future<bool> hasLocalOtbook(String bookId, int bookVersion) async {
    final file = await getOtbookFile(bookId, bookVersion);
    return file.exists();
  }

  bool isBundledFreeBookAvailable(MaktabahBook book) =>
      book.isFree &&
      BundledFreeBookKeys.hasBundledAsset(
        book.bookId,
        bookVersion: book.bookVersion,
      );

  Future<bool> hasBookReadyOffline(MaktabahBook book) async {
    if (await hasLocalOtbook(book.bookId, book.bookVersion)) return true;
    return isBundledFreeBookAvailable(book);
  }

  /// Cocokkan integritas berkas `.otbook` lokal terhadap [expectedSha256]
  /// (memakai stempel `.meta` untuk cek cepat O(1), fallback hash SHA-256 penuh).
  Future<bool> matchesExpectedSha(File file, String expectedSha256) async {
    final cleanSha = expectedSha256.trim().toLowerCase();
    if (cleanSha.isEmpty) return false;
    if (!await file.exists() || await file.length() <= 64) return false;

    final len = await file.length();
    final metaFile = File('${file.path}.meta');
    if (await metaFile.exists()) {
      try {
        final mtime = file.lastModifiedSync().millisecondsSinceEpoch;
        final expectedStamp = '$len:$mtime:$cleanSha';
        if ((await metaFile.readAsString()).trim() == expectedStamp) {
          return true;
        }
      } catch (_) {}
    }

    final actualHash = (await _computeFileSha256(file)).toLowerCase();
    if (actualHash == cleanSha) {
      await _writeVerifiedMeta(file, cleanSha);
      return true;
    }
    return false;
  }

  /// Verifikasi ketat kesiapan offline:
  /// - Kitab gratis bundel selalu siap (auto-heal dari aset).
  /// - Kitab berbayar WAJIB cocok dengan SHA-256 edisi forensik pada lisensi akun aktif
  ///   agar file milik akun lama di perangkat yang sama tidak dianggap "sudah diunduh".
  /// - Kitab gratis OTA dicocokkan dengan SHA-256 katalog/unduhan.
  Future<bool> hasVerifiedLocalBook(
    MaktabahBook book, {
    String? expectedSha256,
  }) async {
    if (isBundledFreeBookAvailable(book)) return true;
    final file = await getOtbookFile(book.bookId, book.bookVersion);
    if (!await file.exists() || await file.length() <= 64) return false;

    final licSha = (expectedSha256 ?? '').trim().toLowerCase();
    if (!book.isFree) {
      if (licSha.isEmpty) return false;
      return matchesExpectedSha(file, licSha);
    }

    final targetSha = licSha.isNotEmpty
        ? licSha
        : book.otbookSha256.trim().toLowerCase();
    if (targetSha.isEmpty) return true;
    return matchesExpectedSha(file, targetSha);
  }

  /// Pastikan file `.otbook` siap di vault lokal; bila kitab gratis terikat dalam aset,
  /// verifikasi ukuran & SHA-256 terhadap edisi terbaru lalu salin secara atomik
  /// (auto-heal berkas usang/korup) tanpa pernah menulis PDF/Word mentah ke disk.
  Future<File> ensureBookAvailable(MaktabahBook book) async {
    final target = await getOtbookFile(book.bookId, book.bookVersion);
    final bundledFree = isBundledFreeBookAvailable(book);

    if (await target.exists() && await target.length() > 64) {
      final len = await target.length();
      final metaFile = File('${target.path}.meta');
      if (bundledFree &&
          (book.otbookSize <= 0 || len == book.otbookSize) &&
          await metaFile.exists()) {
        try {
          final mtime = target.lastModifiedSync().millisecondsSinceEpoch;
          final expectedStamp = '$len:$mtime:${book.otbookSha256.trim().toLowerCase()}';
          if ((await metaFile.readAsString()).trim() == expectedStamp) {
            return target;
          }
        } catch (_) {}
      }

      var upToDate = true;
      if (book.otbookSize > 0 && len != book.otbookSize) {
        upToDate = false;
      } else if (bundledFree) {
        // Selalu cocokkan hash .otbook di disk langsung terhadap aset terbundel aktual
        // agar file lama pra-repack di ~/Library/... tidak lolos dengan meta/server lama.
        final byteData = await rootBundle
            .load('assets/books/${book.bookId}_v${book.bookVersion}.otbook');
        final assetBytes = byteData.buffer
            .asUint8List(byteData.offsetInBytes, byteData.lengthInBytes);
        final expectedHash = sha256.convert(assetBytes).toString().toLowerCase();
        final actualHash = (await _computeFileSha256(target)).toLowerCase();
        if (actualHash != expectedHash) {
          return _writeAtomicBytes(
            target,
            assetBytes,
            writeVerifiedMeta: true,
            catalogSha256: book.otbookSha256,
          );
        }
      } else if (book.otbookSha256.trim().isNotEmpty) {
        final actualHash = await _computeFileSha256(target);
        if (actualHash.toLowerCase() !=
            book.otbookSha256.trim().toLowerCase()) {
          upToDate = false;
        }
      }
      if (upToDate) {
        if (bundledFree) {
          await _writeVerifiedMeta(target, book.otbookSha256);
        }
        return target;
      }
    }

    if (!bundledFree) {
      return target;
    }
    final byteData = await rootBundle
        .load('assets/books/${book.bookId}_v${book.bookVersion}.otbook');
    final bytes = byteData.buffer
        .asUint8List(byteData.offsetInBytes, byteData.lengthInBytes);
    return _writeAtomicBytes(
      target,
      bytes,
      writeVerifiedMeta: true,
      catalogSha256: book.otbookSha256,
    );
  }

  /// Hapus salinan `.otbook` yang rusak/usang untuk [book] lalu pulihkan dari aset bundel.
  Future<File> repairLocalBook(MaktabahBook book) async {
    await deleteLocalBookFiles(book.bookId);
    final target = await getOtbookFile(book.bookId, book.bookVersion);
    if (!isBundledFreeBookAvailable(book)) {
      return target;
    }
    final byteData = await rootBundle
        .load('assets/books/${book.bookId}_v${book.bookVersion}.otbook');
    final bytes = byteData.buffer
        .asUint8List(byteData.offsetInBytes, byteData.lengthInBytes);
    return _writeAtomicBytes(
      target,
      bytes,
      writeVerifiedMeta: true,
      catalogSha256: book.otbookSha256,
    );
  }

  Future<void> _writeVerifiedMeta(File target, String catalogSha256) async {
    try {
      final len = await target.length();
      final mtime = target.lastModifiedSync().millisecondsSinceEpoch;
      final metaFile = File('${target.path}.meta');
      await metaFile.writeAsString(
        '$len:$mtime:${catalogSha256.trim().toLowerCase()}',
        flush: true,
      );
    } catch (_) {}
  }

  Future<File> _writeAtomicBytes(
    File target,
    Uint8List bytes, {
    bool writeVerifiedMeta = false,
    String catalogSha256 = '',
  }) async {
    final part = File('${target.path}.part');
    await part.writeAsBytes(bytes, flush: true);
    if (await target.exists()) {
      await target.delete();
    }
    final out = await part.rename(target.path);
    if (writeVerifiedMeta) {
      await _writeVerifiedMeta(out, catalogSha256);
    }
    return out;
  }

  Future<int> getLocalVaultTotalBytes() async {
    final dir = await getVaultDirectory();
    if (!await dir.exists()) return 0;
    int total = 0;
    await for (final entity in dir.list()) {
      if (entity is File) {
        total += await entity.length();
      }
    }
    return total;
  }

  Future<void> deleteLocalBookFiles(String bookId) async {
    final dir = await getVaultDirectory();
    if (!await dir.exists()) return;
    await for (final entity in dir.list()) {
      if (entity is File && p.basename(entity.path).startsWith('${bookId}_v')) {
        await entity.delete();
      }
    }
  }

  Future<String> _computeFileSha256(File file) async {
    final digest = await sha256.bind(file.openRead()).first;
    return digest.toString();
  }

  /// Unduhan resumable file `.otbook` terenkripsi dengan verifikasi SHA-256 & replace atomik.
  Future<File> downloadOtbook({
    required String url,
    required String bookId,
    required int bookVersion,
    required String expectedSha256,
    void Function(int received, int total)? onProgress,
    CancelToken? cancelToken,
  }) async {
    final cleanExpectedSha = expectedSha256.trim().toLowerCase();
    if (cleanExpectedSha.isEmpty &&
        !BundledFreeBookKeys.hasKey(bookId, bookVersion: bookVersion)) {
      throw StateError(
        'Checksum SHA-256 wajib tersedia sebelum mengunduh kitab eksklusif $bookId.',
      );
    }

    final target = await getOtbookFile(bookId, bookVersion);
    if (await target.exists() && cleanExpectedSha.isNotEmpty) {
      if (await matchesExpectedSha(target, cleanExpectedSha)) {
        return target;
      }
    }

    final partFile = File('${target.path}.part');
    for (var attempt = 0; attempt < 2; attempt++) {
      int existingBytes = 0;
      if (await partFile.exists()) {
        existingBytes = await partFile.length();
      }

      final options = Options(
        responseType: ResponseType.stream,
        headers: existingBytes > 0 ? {'Range': 'bytes=$existingBytes-'} : null,
        validateStatus: (code) =>
            code != null && ((code >= 200 && code < 300) || code == 416),
      );
      final resp = await _dio.get<ResponseBody>(
        url,
        options: options,
        cancelToken: cancelToken,
      );

      if (resp.statusCode == 416) {
        await resp.data?.stream.drain<void>().catchError((_) {});
        if (await partFile.exists() && cleanExpectedSha.isNotEmpty) {
          final partHash = await _computeFileSha256(partFile);
          if (partHash.toLowerCase() == cleanExpectedSha) {
            if (await target.exists()) await target.delete();
            final out = await partFile.rename(target.path);
            await _writeVerifiedMeta(out, cleanExpectedSha);
            return out;
          }
        }
        if (await partFile.exists()) {
          await partFile.delete();
        }
        continue;
      }

      final isPartial = resp.statusCode == 206 && existingBytes > 0;
      final mode = isPartial ? FileMode.append : FileMode.write;
      final baseOffset = isPartial ? existingBytes : 0;
      final contentLen =
          int.tryParse(resp.headers.value('content-length') ?? '') ?? 0;
      final total = contentLen > 0 ? baseOffset + contentLen : 0;

      final sink = partFile.openWrite(mode: mode);
      int received = baseOffset;
      try {
        await for (final chunk in resp.data!.stream) {
          if (cancelToken?.isCancelled == true) {
            throw DioException.requestCancelled(
              requestOptions: resp.requestOptions,
              reason: 'Dibatalkan pengguna',
            );
          }
          sink.add(chunk);
          received += chunk.length;
          onProgress?.call(received, total);
        }
        await sink.flush();
      } on FileSystemException catch (e) {
        if (e.osError?.errorCode == 28) {
          throw StateError(
            'Ruang penyimpanan perangkat penuh. Kosongkan ruang lalu coba lagi.',
          );
        }
        rethrow;
      } finally {
        await sink.close();
      }
      break;
    }

    if (cleanExpectedSha.isNotEmpty) {
      final actualHash = await _computeFileSha256(partFile);
      if (actualHash.toLowerCase() != cleanExpectedSha) {
        await partFile.delete();
        throw StateError('Verifikasi integritas SHA-256 gagal untuk $bookId.');
      }
    }

    if (await target.exists()) {
      await target.delete();
    }
    final out = await partFile.rename(target.path);
    if (cleanExpectedSha.isNotEmpty) {
      await _writeVerifiedMeta(out, cleanExpectedSha);
    }
    return out;
  }

  /// Unduh PDF sampel 30 halaman (tidak terenkripsi).
  Future<File> downloadSamplePdf({
    required String url,
    required String bookId,
    required int bookVersion,
    void Function(int received, int total)? onProgress,
  }) async {
    final target = await getSamplePdfFile(bookId, bookVersion);
    if (await target.exists() && await target.length() > 1024) {
      return target;
    }
    final partFile = File('${target.path}.part');
    await _dio.download(
      url,
      partFile.path,
      onReceiveProgress: onProgress,
    );
    if (await target.exists()) {
      await target.delete();
    }
    return partFile.rename(target.path);
  }

  /// Ambil sampel PDF gratis: cek lokal -> aset bawaan offline -> unduh dari server.
  Future<File> ensureSamplePdfAvailable(MaktabahBook book) async {
    final target = await getSamplePdfFile(book.bookId, book.bookVersion);
    if (await target.exists() && await target.length() > 1024) {
      return target;
    }
    try {
      final assetPath = 'assets/samples/${book.bookId}_v${book.bookVersion}_sample.pdf';
      final byteData = await rootBundle.load(assetPath);
      final bytes = byteData.buffer
          .asUint8List(byteData.offsetInBytes, byteData.lengthInBytes);
      final part = File('${target.path}.part');
      await part.writeAsBytes(bytes, flush: true);
      if (await target.exists()) {
        await target.delete();
      }
      return part.rename(target.path);
    } catch (_) {
      return downloadSamplePdf(
        url: book.sampleUrl,
        bookId: book.bookId,
        bookVersion: book.bookVersion,
      );
    }
  }

  Future<OtbookHeader> readHeader(File otbookFile) async {
    final raf = await otbookFile.open(mode: FileMode.read);
    try {
      return await OtbookHeader.parseFromRandomAccess(raf);
    } finally {
      await raf.close();
    }
  }

  Future<dynamic> readStreamJson({
    required File otbookFile,
    required Uint8List cekBytes,
    required String streamName,
  }) async {
    final raf = await otbookFile.open(mode: FileMode.read);
    try {
      final header = await OtbookHeader.parseFromRandomAccess(raf);
      final meta = header.streams[streamName];
      if (meta == null) return null;
      await raf.setPosition(meta.offset);
      final enc = await raf.read(meta.length);
      final key = await OtbookCrypto.deriveStreamKey(
        cekBytes: cekBytes,
        bookId: header.bookId,
        bookVersion: header.bookVersion,
        streamName: streamName,
      );
      final aad = utf8.encode('${header.bookId}:${header.bookVersion}:$streamName');
      final gzBytes = await OtbookCrypto.decryptBlob(
        key: key,
        blob: enc,
        aad: aad,
      );
      try {
        final rawBytes = gzip.decode(gzBytes);
        return jsonDecode(utf8.decode(rawBytes));
      } finally {
        OtbookCrypto.zeroFill(gzBytes);
      }
    } finally {
      await raf.close();
    }
  }

  Future<List<TocEntry>> readToc({
    required File otbookFile,
    required Uint8List cekBytes,
  }) async {
    final data = await readStreamJson(
      otbookFile: otbookFile,
      cekBytes: cekBytes,
      streamName: 'toc',
    );
    if (data is! List) return const [];
    return data
        .whereType<Map>()
        .map((e) => TocEntry.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<ReflowDocument?> readReflowDocument({
    required File otbookFile,
    required Uint8List cekBytes,
  }) async {
    final data = await readStreamJson(
      otbookFile: otbookFile,
      cekBytes: cekBytes,
      streamName: 'reflow',
    );
    if (data is! Map) return null;
    return ReflowDocument.fromJson(Map<String, dynamic>.from(data));
  }

  /// Membuka PDF terenkripsi secara streaming random-access 64 KB lewat `PdfDocument.openCustom`.
  /// PDF utuh TIDAK PERNAH ditulis ke disk.
  /// - Kitab eksklusif (`isExclusive == true`): cache RAM dibatasi ke `16` blok (~1 MB) dengan
  ///   XOR obfuscation ephemera per sesi & `maxSizeToCacheOnMemory: 0` sehingga PDFium tidak
  ///   pernah menimbun PDF utuh di heap memori.
  /// - Kitab gratis standar: cache LRU nyaman `256` blok dengan pre-warm awal & akhir.
  Future<PdfDocument> openEncryptedPdfDocument({
    required File otbookFile,
    required Uint8List cekBytes,
    bool isExclusive = false,
    int? maxCachedChunks,
  }) async {
    final effectiveMaxChunks = maxCachedChunks ?? (isExclusive ? 16 : 256);
    final rng = math.Random.secure();
    final ramMask = Uint8List.fromList(
      List<int>.generate(32, (_) => rng.nextInt(256)),
    );
    void xorBuffer(Uint8List data) {
      for (var i = 0; i < data.length; i++) {
        data[i] ^= ramMask[i & 31];
      }
    }

    final raf = await otbookFile.open(mode: FileMode.read);
    final header = await OtbookHeader.parseFromRandomAccess(raf);
    final pdfMeta = header.streams['pdf'];
    if (pdfMeta == null) {
      await raf.close();
      OtbookCrypto.zeroFill(ramMask);
      throw const FormatException('Stream PDF tidak ditemukan dalam .otbook.');
    }

    final pdfKey = isExclusive
        ? await OtbookCrypto.deriveDestructibleStreamKey(
            cekBytes: cekBytes,
            bookId: header.bookId,
            bookVersion: header.bookVersion,
            streamName: 'pdf',
          )
        : await OtbookCrypto.deriveStreamKey(
            cekBytes: cekBytes,
            bookId: header.bookId,
            bookVersion: header.bookVersion,
            streamName: 'pdf',
          );

    final lru = <int, Uint8List>{};
    final inFlight = <int, Future<Uint8List>>{};
    Future<void> ioLock = Future<void>.value();
    bool disposed = false;

    Future<T> runIoSerialized<T>(Future<T> Function() op) {
      final completer = Completer<T>();
      ioLock = ioLock.then((_) async {
        try {
          completer.complete(await op());
        } catch (e, st) {
          completer.completeError(e, st);
        }
      });
      return completer.future;
    }

    Future<Uint8List> loadChunk(int chunkIdx) async {
      final existing = lru.remove(chunkIdx);
      if (existing != null) {
        lru[chunkIdx] = existing;
        return existing;
      }

      final active = inFlight[chunkIdx];
      if (active != null) return active;

      final future = () async {
        final fullEncLen = header.chunkSize + header.chunkOverhead;
        final chunkStart = pdfMeta.offset + chunkIdx * fullEncLen;
        final encLen = (chunkIdx < header.totalPdfChunks - 1)
            ? fullEncLen
            : (header.originalPdfSize - chunkIdx * header.chunkSize) +
                header.chunkOverhead;

        final encBlob = await runIoSerialized(() async {
          if (disposed) return Uint8List(0);
          await raf.setPosition(chunkStart);
          return raf.read(encLen);
        });
        if (disposed) return Uint8List(0);

        final aad = utf8.encode(
            '${header.bookId}:${header.bookVersion}:pdf:$chunkIdx');
        final plainChunk = await OtbookCrypto.decryptBlob(
          key: pdfKey,
          blob: encBlob,
          aad: aad,
          pureDartMemorySafe: isExclusive,
        );
        if (isExclusive) {
          xorBuffer(plainChunk);
        }

        while (lru.length >= effectiveMaxChunks) {
          final oldestKey = lru.keys.first;
          final evicted = lru.remove(oldestKey);
          OtbookCrypto.zeroFill(evicted);
        }
        if (!disposed) {
          lru[chunkIdx] = plainChunk;
        } else {
          OtbookCrypto.zeroFill(plainChunk);
        }
        return plainChunk;
      }();

      inFlight[chunkIdx] = future;
      try {
        return await future;
      } finally {
        inFlight.remove(chunkIdx);
      }
    }

    // Pre-warm paralel bagian awal PDF (%PDF header/catalog) dan ekor PDF (xref table)
    final warmTargets = <int>{
      0,
      if (!isExclusive && header.totalPdfChunks > 1) 1,
      if (header.totalPdfChunks > 2) header.totalPdfChunks - 2,
      if (header.totalPdfChunks > 1) header.totalPdfChunks - 1,
    }.toList();
    await Future.wait(warmTargets.map(loadChunk));

    return PdfDocument.openCustom(
      sourceName: 'otbook://${header.bookId}/v${header.bookVersion}',
      fileSize: header.originalPdfSize,
      maxSizeToCacheOnMemory: isExclusive ? 0 : 16 * 1024 * 1024,
      read: (Uint8List buffer, int position, int size) async {
        if (disposed || size <= 0 || position >= header.originalPdfSize) {
          return 0;
        }
        final maxReadable =
            (position + size > header.originalPdfSize)
                ? (header.originalPdfSize - position)
                : size;
        int written = 0;
        while (written < maxReadable) {
          final absPos = position + written;
          final chunkIdx = absPos ~/ header.chunkSize;
          final chunkOffset = absPos % header.chunkSize;
          final chunkBytes = await loadChunk(chunkIdx);
          if (disposed || chunkBytes.isEmpty) break;
          final avail = chunkBytes.length - chunkOffset;
          final needed = maxReadable - written;
          final copyLen = avail < needed ? avail : needed;
          if (isExclusive) {
            for (var i = 0; i < copyLen; i++) {
              final srcIdx = chunkOffset + i;
              buffer[written + i] = chunkBytes[srcIdx] ^ ramMask[srcIdx & 31];
            }
          } else {
            buffer.setRange(written, written + copyLen, chunkBytes, chunkOffset);
          }
          written += copyLen;
        }
        return written;
      },
      onDispose: () {
        disposed = true;
        for (final buf in lru.values) {
          OtbookCrypto.zeroFill(buf);
        }
        lru.clear();
        OtbookCrypto.zeroFill(ramMask);
        if (pdfKey is SecretKeyData) {
          pdfKey.destroy();
        }
        unawaited(runIoSerialized(() => raf.close()));
      },
    );
  }
}
