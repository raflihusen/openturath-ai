// GENERATED CODE - DO NOT INCLUDE PAID KEYS (syarh_al_usus EXCLUDED BY DESIGN).
import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Penyimpan kunci ter-masking KHUSUS 43 kitab gratis (`isFree == true`).
/// Kitab induk berbayar `syarh_al_usus` TIDAK PERNAH ada di sini — wajib lisensi VPS.
abstract final class BundledFreeBookKeys {
  static const Map<String, ({int version, String sealedB64})> _entries = {
    'al_usus_wal_munthalaqat': (version: 2, sealedB64: 'WlMpBENoa98IM/5pwKwtXrH8J9uhQ41VTJSm+lgqkQ8='),
    'al_iqlid': (version: 2, sealedB64: 'VFO+36xvGyyCe2S0/oDsGW5KmxCt+AZWaCzTmPFCw8k='),
    'an_nubdzah_as_sughra': (version: 2, sealedB64: 'zS8aI6/DWNnFuo3BFgMW+Xx0+6OTXLsxRkEukYFtXiY='),
    'al_watsiqah': (version: 2, sealedB64: 'hpOr1mpv8tjMrS9J/GxXVfq6JRC7kCImWHXB4AIBLxo='),
    'dawair_al_iadah': (version: 2, sealedB64: '5EZAR63twP7KEkar+do+aR/mBmEACw1nneQKjHJUBhY='),
    'izhar_al_ilm_al_maknun': (version: 2, sealedB64: 'hEKLVMyZ+ZFSyCVg2ilAQUb6niHiQp1RASa+6rqFTRo='),
    'al_masfufah_al_umm': (version: 2, sealedB64: 'Z29sKA2cw3kNK3jfwXlO4/G1g5KfTq7l8bqrYPQwVN8='),
    'baina_yadai_ad_dajjal': (version: 2, sealedB64: '2e6IXCRern64Z0M/eOD8ZGIeOnAK+XYgWKL0+etExbY='),
    'al_ihathah_wal_ihtiyath': (version: 2, sealedB64: 'foL3VABlnCYoFmabzbyS9OGxvlF7ZLmiJYT7nPDd95A='),
    'al_utruhah': (version: 2, sealedB64: 'Efr1zf1ACN4iL0MvcrlCXapHIA6Bq7kFJzKvXAxfN+E='),
    'at_talid_wat_tharif': (version: 2, sealedB64: 'ZeRTR5mm6lzCyTbM+BaUayR7hUxHCRmMXoG6c25/TtM='),
    'fash_al_aqiq': (version: 2, sealedB64: '6K6jLjhYgov6xHsEn3xmZoG62pcPxgxiGjNd+ySk9jk='),
    'az_zaubaah_al_asifah': (version: 2, sealedB64: 'F+MYvB9tsBDgMBLLyhgcL62pH3Oj6M/1xEGyWnhukOw='),
    'al_mahya_al_wadhih': (version: 2, sealedB64: '8Aa4sun2R4HqiR4hnfnrRl3Egx47jg26oXzG6LtgExU='),
    'al_wishaj_al_masruj': (version: 2, sealedB64: 'IcwpiYjhlh+/lLgJXvmoH/bsJLMwSfJ2330Z7Wwr2GQ='),
    'al_rumuz_wal_ashabi': (version: 2, sealedB64: '64K7cFH7SrM4X5nwtljnahTPyGSLQoKp3XjHDtVUo14='),
    'al_idhah_wal_isyarah': (version: 2, sealedB64: 'Ugh187TRsHkAnMa2uEva9aDNScPFCavOiuODiR4jDG0='),
    'at_tanshis_al_matsbut': (version: 2, sealedB64: 'Qy31kxnV04bHybfBts4dXU/pD71fEQhjZeWt9SbdsTA='),
    'ihya_lughah_al_islam': (version: 2, sealedB64: 'XnKVa+AhR9CW1ZkX7HyMhQbMt7/lUqmuydlVis56b8U='),
    'at_tabshirah_ad_dawiyyah': (version: 2, sealedB64: 'ipOfCfX8KCSCkMOpPxFkSF/u5Bj0wJVDH451SHnaRvw='),
    'ihya_manhajiyah_an_namath': (version: 2, sealedB64: 'QznIe+eRDudjCjXWdXlmIaLn51pMr0vlU7VXjeqz2MM='),
    'al_hujaj_al_bayyinat': (version: 2, sealedB64: 'lUrey0Q4kJOdfhIOjoDNFuW5X/vFZTZHuhXwgAWwwhc='),
    'al_istiqdad_al_hatsitsah': (version: 2, sealedB64: 'i4h1pmqe4a+/nIsGM9sN1tsQDzSw2VVuMqp0ADHurOo='),
    'al_abniyah_al_fikriyah': (version: 2, sealedB64: 'fCR/VGYEJLLN7KxYCL2jgZ2qO4P4wvEiKLJwIRsQWP8='),
    'al_marji_at_tarbawi': (version: 2, sealedB64: 'eU/r8gT+8YzZ/r7X2c8WTha91SOgjcH9Mu0Nd1WTAMo='),
    'al_munasharah_wal_muazarah': (version: 2, sealedB64: 'f8HcryvGnGK3LjRkrfgbRS8kVfEKwtBjmFdkzft5ALc='),
    'inqadz_ma_yumkin': (version: 2, sealedB64: 'q04QgSX9DL0QPBFj63C9irJZw45zVMDLmq3HmS2T5gU='),
    'dalil_al_murid_as_salik': (version: 2, sealedB64: 'sRAptF5OBrg+urWy7EQderacAnN0Q1Vw7v1q94PV32A='),
    'risalah_syakhshiyah': (version: 2, sealedB64: '1s5Ba8kW54NVU2wnDfXvobDVTaz0Qf3Nm1NSvT99SyA='),
    'salamah_ad_darain': (version: 2, sealedB64: '/lIehHbS3fcM5cUMszeYi9/SViBgG0zeytcoCCNVco8='),
    'syurut_al_ittishaf': (version: 2, sealedB64: '/3u0OWJF6iScV4SIC3eL2B99bS4k+UkYTFNrA5c69Sg='),
    'mabadi_as_suluk': (version: 2, sealedB64: 'dG2sjngeDw8jfrN5VNa3h7n5knEt0KIoV40sxM0IYVE='),
    'manhaj_as_salamah': (version: 2, sealedB64: 'l4u3kInBCyODZPhrnMZTLLpz2OoZ4yI2JdJeBXptyQQ='),
    'nafkh_ar_ruh': (version: 2, sealedB64: '+ZeP8Iqhk0+tChjBrEMZC+aZUm1nT3Pmb8mimrP7J0E='),
    'at_takwin_al_adami': (version: 2, sealedB64: 'aDmr/0fMtj+O4sfT7sqkxwBp8klWNYcI4icpK2IKvLE='),
    'al_marsad_an_nabawi_1': (version: 2, sealedB64: '/UvJt3DoIv3MPmnx927J+I7ob6jHmB/0nyi6NQtRg0g='),
    'al_marsad_an_nabawi_2': (version: 2, sealedB64: 'VYW3agY+OCKMfS7amujK/ItEprTvDmro1EO7XpxGUoM='),
    'al_marsad_an_nabawi_3': (version: 2, sealedB64: 'KsUroqIiRYzVdzcbDdioc5ZK076ruAq8Bjxff8g5IHE='),
    'al_marsad_an_nabawi_4': (version: 2, sealedB64: 'EnNCYAEFM//sLGeIfbz2ZSOMT7/ZqJ7TR33IAULeV1M='),
    'ash_shiddiq_al_akbar': (version: 2, sealedB64: 'YgV3Z1TL9iEkfwGXCr9lVMj/enKr7VlTEaV4jpmpVNw='),
    'al_mustasyriqun_wat_tanwiriyyun': (version: 2, sealedB64: 'w5hNq43C9msGAnuLDUNM/8jMQ0LTTFYUMJLzAxGUei4='),
    'al_muwajahah_as_safirah': (version: 2, sealedB64: 'R5TLyVCldxzx89Z+N4RYSJcyU1gpkzRmwEk1PWfi6qI='),
    'taqlib_al_ardh_al_khasyiah': (version: 2, sealedB64: 'TGz7AtB0SQrjYl4rpAvO9648g3aTyrEXhUU1zwb0yIw='),
  };

  static const _runtimePrefsKey = 'ot_runtime_free_keys_v1';
  static final Map<String, ({int version, String sealedB64})> _runtimeEntries =
      <String, ({int version, String sealedB64})>{};
  static bool _runtimeLoaded = false;

  static Future<void> loadRuntimeKeys() async {
    if (_runtimeLoaded) return;
    _runtimeLoaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_runtimePrefsKey);
      if (raw == null || raw.isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return;
      decoded.forEach((key, value) {
        final bid = key.toString();
        if (bid == 'syarh_al_usus' || value is! Map) return;
        final ver = (value['version'] as num?)?.toInt() ?? 0;
        final sealed = (value['sealed_b64'] ?? '').toString();
        if (ver > 0 && sealed.isNotEmpty) {
          _runtimeEntries[bid] = (version: ver, sealedB64: sealed);
        }
      });
    } catch (_) {}
  }

  static Future<void> registerRuntimeFreeKey({
    required String bookId,
    required int bookVersion,
    required String sealedB64,
    bool persist = true,
  }) async {
    if (bookId.isEmpty ||
        bookId == 'syarh_al_usus' ||
        bookVersion <= 0 ||
        sealedB64.isEmpty) {
      return;
    }
    _runtimeEntries[bookId] = (version: bookVersion, sealedB64: sealedB64);
    if (!persist) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final serialized = <String, Map<String, dynamic>>{
        for (final e in _runtimeEntries.entries)
          e.key: {'version': e.value.version, 'sealed_b64': e.value.sealedB64},
      };
      await prefs.setString(_runtimePrefsKey, jsonEncode(serialized));
    } catch (_) {}
  }

  /// Apakah kitab edisi ini dibundel langsung di `assets/books/` APK/DMG.
  static bool hasBundledAsset(String bookId, {int? bookVersion}) {
    final entry = _entries[bookId];
    if (entry == null) return false;
    if (bookVersion != null && entry.version != bookVersion) return false;
    return true;
  }

  static bool hasKey(String bookId, {int? bookVersion}) {
    if (hasBundledAsset(bookId, bookVersion: bookVersion)) return true;
    final rt = _runtimeEntries[bookId];
    if (rt == null) return false;
    if (bookVersion != null && rt.version != bookVersion) return false;
    return true;
  }

  static Uint8List? unwrapFreeBookCek(String bookId, {required int bookVersion}) {
    final bundled = _entries[bookId];
    final rt = _runtimeEntries[bookId];
    final entry = (bundled != null && bundled.version == bookVersion)
        ? bundled
        : (rt != null && rt.version == bookVersion ? rt : null);
    if (entry == null) return null;
    final sealed = base64Decode(entry.sealedB64);
    final mask = sha256
        .convert(utf8.encode('OT-NTW-FREE-V2:$bookId:v$bookVersion:dawair-tahawwulat'))
        .bytes;
    final out = Uint8List(sealed.length);
    for (var i = 0; i < sealed.length; i++) {
      out[i] = sealed[i] ^ mask[i % mask.length];
    }
    return out;
  }
}