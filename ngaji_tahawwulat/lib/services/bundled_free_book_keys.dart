// GENERATED CODE - DO NOT INCLUDE PAID KEYS (syarh_al_usus EXCLUDED BY DESIGN).
import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// Penyimpan kunci ter-masking KHUSUS 43 kitab gratis (`isFree == true`).
/// Kitab induk berbayar `syarh_al_usus` TIDAK PERNAH ada di sini — wajib lisensi VPS.
abstract final class BundledFreeBookKeys {
  static const Map<String, ({int version, String sealedB64})> _entries = {
    'al_usus_wal_munthalaqat': (version: 2, sealedB64: 'bl61N/sm/DE3FAzQgUUG+A2YBGqW49MtzCbqEF7stMM='),
    'al_iqlid': (version: 2, sealedB64: 'yR55q39iPsMcllfYQUcfJycdvpkfT49FCXuBmEGyzFs='),
    'an_nubdzah_as_sughra': (version: 2, sealedB64: 'ZKr24U1Mzh40neoc6i3MaSHs48ukzYdNOGdbT/98GnA='),
    'al_watsiqah': (version: 2, sealedB64: 'KO1U3fRvQeCMUmeOP1G6W+yH6Ekm+5IZdz7VRB4S+Fw='),
    'dawair_al_iadah': (version: 2, sealedB64: 'CQdrj/U2Nd7EoK6LaRi5z5xmsRYwjtuibjN/sTEOFfg='),
    'izhar_al_ilm_al_maknun': (version: 2, sealedB64: 'DTpeCnY0NnneAftR7G2EJwNGjGlZtrZlLIc0/TQa7YY='),
    'al_masfufah_al_umm': (version: 2, sealedB64: 'kaEo44KNhqqLhvXbe0yCP2bctuwzkozVjOkjK99BCPE='),
    'baina_yadai_ad_dajjal': (version: 2, sealedB64: 'KnMlKPVz5SbMQb1oIsojme6+LNDW+XTZASSOzXPL5GE='),
    'al_ihathah_wal_ihtiyath': (version: 2, sealedB64: 'lm6O8vndcrsJWZcJYul1JdsVOPS64UJ2fLG1DPDqIWE='),
    'al_utruhah': (version: 2, sealedB64: 'h2iqyX1NKJjcpOQFPY37I3TgfZXbV5wyIbA25nFDSBY='),
    'at_talid_wat_tharif': (version: 2, sealedB64: 'XIl3gkEeRBgGk0D7F1AJVVVRl65W4BkCn6bhMno+k20='),
    'fash_al_aqiq': (version: 2, sealedB64: '7DbVR4HrEWZCyDguCHO45yOmbIO05l7d1rNSLFDtGF8='),
    'az_zaubaah_al_asifah': (version: 2, sealedB64: 'LQn5l2XFEe2DFg1i+6OKdYQY15RbkIA83kQsRVdJZqk='),
    'al_mahya_al_wadhih': (version: 2, sealedB64: 'aDljNJJX5hv9BHTKPpVwycLWRIGPmyMzMyXmrSSftzY='),
    'al_wishaj_al_masruj': (version: 2, sealedB64: '4CuOI/qU/MYUVMpSLmSOtv8xy7YGqgx4Dy73NPm56G8='),
    'al_rumuz_wal_ashabi': (version: 2, sealedB64: '9vUGFdfHiZgLfGDvYqoDCU9Jlf5B6vKxZNBcKQIr4Pk='),
    'al_idhah_wal_isyarah': (version: 2, sealedB64: 'V17TpI1lWEUCOsCznI5923JehZPLRp2K5SjD5D9EOWQ='),
    'at_tanshis_al_matsbut': (version: 2, sealedB64: 'eYwU9Pi4V9mCry5zXvL7vNFQdRbgOpTHPHgU1fcGarw='),
    'ihya_lughah_al_islam': (version: 2, sealedB64: 'ikj+cyDQBbKKxbfthQ9iYAay+P8Y+4auTUZ1IdSTZNU='),
    'at_tabshirah_ad_dawiyyah': (version: 2, sealedB64: '9sEtL9wjzmhxKDz98q7pvOtrbGRUq+YrUalela97AE0='),
    'ihya_manhajiyah_an_namath': (version: 2, sealedB64: '3etDGqAZLQEUcD60Dd4gtds3E7wrEtHo/lj9xGc6Q8I='),
    'al_hujaj_al_bayyinat': (version: 2, sealedB64: 'ienDsIOWiHq5zhklcYy3zn8C3U3zE/3w2JCKCcy+ojo='),
    'al_istiqdad_al_hatsitsah': (version: 2, sealedB64: 'jnyUADN1ePGNuM3xt0xukBlBBuhd/RyqsD/abUEcYRA='),
    'al_abniyah_al_fikriyah': (version: 2, sealedB64: 'ZI49t8qqwZZxnTgZ0jZgsbpyYmk4i7sQHwvfZmzaD1I='),
    'al_marji_at_tarbawi': (version: 2, sealedB64: '5q0dwFYPncG4MJ5M5LoDeFUXDdvtEcwdBVm2T+2bEJM='),
    'al_munasharah_wal_muazarah': (version: 2, sealedB64: 'GquliRDASuxhGUG0PswE8iM9w+9D8ZXl6VyZYyC2uqQ='),
    'inqadz_ma_yumkin': (version: 2, sealedB64: 'QZVOgXv/j5A2hEkX/Qajtq52G5RyXF7T/Rp0JbWdSu0='),
    'dalil_al_murid_as_salik': (version: 2, sealedB64: 'CqNv2XxK5yd17bZ1n+Bz6arW6lVOVzAd8+etlCEs0NM='),
    'risalah_syakhshiyah': (version: 2, sealedB64: '/kPXYO3joJNOsu9JjgSQBFnYsrcJtHKUNpRT4b/2Y0I='),
    'salamah_ad_darain': (version: 2, sealedB64: '6omO6ANLuGQw/aCxpyJi62Q4tKbN1QdU+trozFPjnqk='),
    'syurut_al_ittishaf': (version: 2, sealedB64: 'xO7PXZbErdx10aYs74QvbFTD697OjVQ57vdd8+7ciLU='),
    'mabadi_as_suluk': (version: 2, sealedB64: 'zL/bdeaEfRd1BhEw4ABWsoZxQkCUNUYFzn5wMUXjD0Q='),
    'manhaj_as_salamah': (version: 2, sealedB64: 'kjrDjuQEfiAOImABzu/GbQcZKN+oTTSrbFNC/tsEMik='),
    'nafkh_ar_ruh': (version: 2, sealedB64: 'Wewcej3L1kLef9dg3MwpuDVbMalRCmvveOnY3+gvQvI='),
    'at_takwin_al_adami': (version: 2, sealedB64: 'fjDCxkvqfgXP8MSpjGQjIQfWwUmEZmqxVkKsyjvpnDA='),
    'al_marsad_an_nabawi_1': (version: 2, sealedB64: 'vWZhiuSKf3VVdgYTLl8ukXYhLATqdDwwe5vwr9jqr3o='),
    'al_marsad_an_nabawi_2': (version: 2, sealedB64: 'UJpy+q6yTbxTzKaegjRjWTWG3YM3NQEMXAzgWx4Pl3I='),
    'al_marsad_an_nabawi_3': (version: 2, sealedB64: 'wKWz6jiVjz1nXGrjeN8uUiwM3u8N/6HY5uTAwxd2hR4='),
    'al_marsad_an_nabawi_4': (version: 2, sealedB64: '7IuxniyTWJRpWK1psrqDGrnsTgipjZ2aujvDd2ki2Ds='),
    'ash_shiddiq_al_akbar': (version: 2, sealedB64: '6mik3GaGSjGqMjmiSCOUWRaCPqN9xFHmu04Zj/7IYoo='),
    'al_mustasyriqun_wat_tanwiriyyun': (version: 2, sealedB64: '4SRuD7W3mIVLdW5yjZG611n67FMk46ZGuQih3U7zU8w='),
    'al_muwajahah_as_safirah': (version: 2, sealedB64: 'CvrM22S+HEyzRgtirzmKbiH5V+pDNcM+MPhOrnBKPMM='),
    'taqlib_al_ardh_al_khasyiah': (version: 2, sealedB64: 'Mazgb4gHVMAEySvo/J+6p070rdtspTuwlsaAibn8cAc='),
  };

  static bool hasKey(String bookId, {int? bookVersion}) {
    final entry = _entries[bookId];
    if (entry == null) return false;
    if (bookVersion != null && entry.version != bookVersion) return false;
    return true;
  }

  static Uint8List? unwrapFreeBookCek(String bookId, {required int bookVersion}) {
    final entry = _entries[bookId];
    if (entry == null || entry.version != bookVersion) return null;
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
