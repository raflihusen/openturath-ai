// GENERATED CODE - DO NOT INCLUDE PAID KEYS (syarh_al_usus EXCLUDED BY DESIGN).
import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// Penyimpan kunci ter-masking KHUSUS 43 kitab gratis (`isFree == true`).
/// Kitab induk berbayar `syarh_al_usus` TIDAK PERNAH ada di sini — wajib lisensi VPS.
abstract final class BundledFreeBookKeys {
  static const Map<String, ({int version, String sealedB64})> _entries = {
    'al_usus_wal_munthalaqat': (version: 2, sealedB64: 'zYqHmhILPMmHLWqPTGf0YSa4frgnMRMUps750B7LCBU='),
    'al_iqlid': (version: 2, sealedB64: '7AFuQyT2tRrh6JIWQJYggZsosicr12ie8bw8/BzjyL0='),
    'an_nubdzah_as_sughra': (version: 2, sealedB64: 'YqlKdpPHFMJ49s3cYu0JVyThfH7rTyY8K+B0RJVyNUc='),
    'al_watsiqah': (version: 2, sealedB64: 'IyhIo+kKVdqwpFtC0u7yU401dkthba7tXZduVOaG2OA='),
    'dawair_al_iadah': (version: 2, sealedB64: 'DmdVoWy/lZ7NcIn24c7TI/6mV4C8E0dRlYzcbrswwZA='),
    'izhar_al_ilm_al_maknun': (version: 2, sealedB64: 'kTfR16ERniA8WRSiAkao5uf6suD8xfTRkST2fpctveg='),
    'al_masfufah_al_umm': (version: 2, sealedB64: 'ARussWtZYHuARJHNqj+OpeN43WoTBGcacm23kAkKFpo='),
    'baina_yadai_ad_dajjal': (version: 2, sealedB64: 'lzJ+hPr6c+556diaJ+VWyh18dL3v0Cjw0mL9kPr2IGw='),
    'al_ihathah_wal_ihtiyath': (version: 2, sealedB64: '5moK5uy3WObxDHI7QDtrp1i+xSrgbdFiwvH4IsAOLt0='),
    'al_utruhah': (version: 2, sealedB64: 'eKoVxIqgJDsF92eXb3fUosoFlukKZd/KOeyjdVBXoq4='),
    'at_talid_wat_tharif': (version: 2, sealedB64: '78lKTP+aGtPb1q2Qy77MMwjsCFJyVmaMsBz6gCv8/5I='),
    'fash_al_aqiq': (version: 2, sealedB64: 'QA0pLlObLV+BCfYPlNc5uZp/pzvVzb0Ou1JpJTTUo+U='),
    'az_zaubaah_al_asifah': (version: 2, sealedB64: 'xy1x0fv71viZgb3ZMF5oFiWCH9iScX04GZfHU9K6He0='),
    'al_mahya_al_wadhih': (version: 2, sealedB64: 'STEhWq7Z5RF1ULADivJ4QQvw5vIzSrFcBIi3BR30ylM='),
    'al_wishaj_al_masruj': (version: 2, sealedB64: 'vC9LsjR6rfid22zO9KGsmj4hCvL7VuMNn5iNc1kBscg='),
    'al_rumuz_wal_ashabi': (version: 2, sealedB64: 'PZodbdAHATNEDUWU2LpW32kwXZB1fHMdgAywP4VFfW8='),
    'al_idhah_wal_isyarah': (version: 2, sealedB64: 'MuSg0qT+a1DhR4E/gJSvEtJ7g5JL8A8NZ+RLaKKcDA0='),
    'at_tanshis_al_matsbut': (version: 2, sealedB64: 'Zf6yuTn7ObccNx+MKMSDKcDUdgsqSl3JQ0Q+ZDGuYzk='),
    'ihya_lughah_al_islam': (version: 2, sealedB64: 'zrH0WWKpuS1/2CxlvpPREaMXYYWRYlzpSbiXTaHM9AA='),
    'at_tabshirah_ad_dawiyyah': (version: 2, sealedB64: 'GbUFRGk+U0hJN6wld4cYhsXgtIRG/saWrHxWJfF9Ah0='),
    'ihya_manhajiyah_an_namath': (version: 2, sealedB64: 'oj+yj8KPe6XAVhXN7MqqMlCf8PKREBRNoeA4/q5kvts='),
    'al_hujaj_al_bayyinat': (version: 2, sealedB64: 'SfuIxeIV2GfSzTZCpXCOyXLjPUjmCTb0/qEJZm3dcPI='),
    'al_istiqdad_al_hatsitsah': (version: 2, sealedB64: '3Elx0AN5dIIWWmxxN9TVYopBOrvd0G7JiIRypeeVbpA='),
    'al_abniyah_al_fikriyah': (version: 2, sealedB64: '69oJ9T0FawdE/WDvuZSsMKh1lsHdw5/FyWJjv+GEDmI='),
    'al_marji_at_tarbawi': (version: 2, sealedB64: 'R8tOIY84cMMiyA7za+LwqKYj6iPLYHzEbJnJ9oCeFM8='),
    'al_munasharah_wal_muazarah': (version: 2, sealedB64: 'nc5hTbMGoPAqciE3aBpqlgjm7ohSplmz1NZEpJxMOys='),
    'inqadz_ma_yumkin': (version: 2, sealedB64: 'O6tp6+fGlVR67y7Ca0b4EkTKso8VsSvG3yD/MwP1+RM='),
    'dalil_al_murid_as_salik': (version: 2, sealedB64: 'A0EKkQPxs7bks1BVUhPGHxchEPLmL4GzA0i6rkzADGU='),
    'risalah_syakhshiyah': (version: 2, sealedB64: 'ONFW/nav+YazkucaSCRo0KBYeLAcunOyrN6knDaWFn4='),
    'salamah_ad_darain': (version: 2, sealedB64: '8GJzUwosdFrXhcpppyFhUUqrkDeTRe6j3pIzXhTq3qI='),
    'syurut_al_ittishaf': (version: 2, sealedB64: '0HrONWVSFSiDdyzfInmSBNn2k+uWyuRLtIumOlmBOjs='),
    'mabadi_as_suluk': (version: 2, sealedB64: 'u2kV0fvnwY2oamSYzFFQtn+sTzbvH1UDPSS10V6xTAc='),
    'manhaj_as_salamah': (version: 2, sealedB64: 'qJooL+G4WEq0/4MLS+hkat6/shphpxt0tIzu7LRG7Ww='),
    'nafkh_ar_ruh': (version: 2, sealedB64: 'NEjeEBxFlip4W5XGtA/bfnmpB0b+1r2ou7s2exuG8Wk='),
    'at_takwin_al_adami': (version: 2, sealedB64: '0+bzhxFQllEh8EfILERPD6qQuWRCEfB/wWlXhZcwWic='),
    'al_marsad_an_nabawi_1': (version: 2, sealedB64: 'FilVjwx0L2rpmTed/rBbjUzh4o+ZpXGEr8/ZVv6pov8='),
    'al_marsad_an_nabawi_2': (version: 2, sealedB64: 'HpEdHWjnA3PUP5IpT6prG7bNhWPUbUNAktoP6LkAVTY='),
    'al_marsad_an_nabawi_3': (version: 2, sealedB64: 'g4Bl2/wkaTko7qNe43aSlwYBuBU/g6UnM5GW848u0yM='),
    'al_marsad_an_nabawi_4': (version: 2, sealedB64: 'x/eu1EQDpcu4hySfsoIu464+rGtSwx0RtgwwYWcEXas='),
    'ash_shiddiq_al_akbar': (version: 2, sealedB64: '44lNJRbnWX97Ddjri+2ldmyVombcGA8u5+TqVnpDC30='),
    'al_mustasyriqun_wat_tanwiriyyun': (version: 2, sealedB64: 'NbzIAzhbtqSWPuv/irCFKyXwG0PMzX/+/+XBoaVjwfw='),
    'al_muwajahah_as_safirah': (version: 2, sealedB64: 'oASVThIcQc9bTw2cWHIwuZYsefTO9cFWJzTYD+wepV4='),
    'taqlib_al_ardh_al_khasyiah': (version: 2, sealedB64: 'Wt7qPru8JxMOSrrn6WTzlG7VPi7xdzELjhFSMfeDnwI='),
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