// GENERATED CODE - DO NOT INCLUDE PAID KEYS (syarh_al_usus EXCLUDED BY DESIGN).
import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// Penyimpan kunci ter-masking KHUSUS 43 kitab gratis (`isFree == true`).
/// Kitab induk berbayar `syarh_al_usus` TIDAK PERNAH ada di sini — wajib lisensi VPS.
abstract final class BundledFreeBookKeys {
  static const Map<String, ({int version, String sealedB64})> _entries = {
    'al_usus_wal_munthalaqat': (version: 2, sealedB64: '4zHKiZFOPI0yCnBEZWCeIp/3QV1z09X0BhJX9afRNOU='),
    'al_iqlid': (version: 2, sealedB64: 'uCX/beoGZroIjkhS4X6oCJTCKnZeZda1g7jnZLvYBlQ='),
    'an_nubdzah_as_sughra': (version: 2, sealedB64: 'pGj6zB/Kq5HWKh1CMYx5odBtAnVlhZwIwSDsqxLs1a0='),
    'al_watsiqah': (version: 2, sealedB64: 'Kqa6NdJt9eZzeq+FsAT8Zsm3jzc0XOvKmEH512RUlvU='),
    'dawair_al_iadah': (version: 2, sealedB64: 'DSYIzh6nKExvgDuGu1bKHXXvMoq4msyfTHcTE40BBVY='),
    'izhar_al_ilm_al_maknun': (version: 2, sealedB64: '7NBibDetJ/JKof1P9557Nsmfwh4mXaL1oWpMtInJqRg='),
    'al_masfufah_al_umm': (version: 2, sealedB64: 'wrm3eHdIjMr7tOOhiYmojUwO/c+EvmLgEaHo6lA2LW4='),
    'baina_yadai_ad_dajjal': (version: 2, sealedB64: '3AIJIRES0QQ7H5EV3j4gT5X4ZRE72ZeqEnk9e7YaYIY='),
    'al_ihathah_wal_ihtiyath': (version: 2, sealedB64: 'rhbICd9XUseckuIb5VBj8lJHTrP5w7KsXVJQfj+JuN0='),
    'al_utruhah': (version: 2, sealedB64: 'Rfj2cJ9rEaeUhORlzpl1l3cbOEFt83x8f8+c+aabxNY='),
    'at_talid_wat_tharif': (version: 2, sealedB64: 'O/MnzEzZLf1oehyPs1pkeKYCSGGPpV81xzoiAYRIg0w='),
    'fash_al_aqiq': (version: 2, sealedB64: 'qu23emX+8RTkAD2srH2SPvmRZp5BXP03V8szhQL2ab4='),
    'az_zaubaah_al_asifah': (version: 2, sealedB64: 'Z+xMOCHvDLTLEM94NdSdEccXufsV6afUdYhZQDZxaSQ='),
    'al_mahya_al_wadhih': (version: 2, sealedB64: 'tWQx0W6Se3wYexZ0lYYHbIHvqUOYKxnJ8L7OlwOs8To='),
    'al_wishaj_al_masruj': (version: 2, sealedB64: 'JgZw7fbzD8IrLrIBJL67mPWwWN+7wDdcMndBxRrszAY='),
    'al_rumuz_wal_ashabi': (version: 2, sealedB64: 'dg0deF9HmSuK/LXR2Pnxa5t0WadxOWveXCs5WFNGGVs='),
    'al_idhah_wal_isyarah': (version: 2, sealedB64: 'MheB2SDZ5OJhw36F+vH01FwV8exy/MyIkfuV9ree98I='),
    'at_tanshis_al_matsbut': (version: 2, sealedB64: 'aH77p8dtCsXtqI5i6inkNy61ZewgvYbMaQE1imGW5cE='),
    'ihya_lughah_al_islam': (version: 2, sealedB64: 'IXc+yLd2+tyzu29GGbHc9t1whBoLHZBcp3QYBE8JHF8='),
    'at_tabshirah_ad_dawiyyah': (version: 2, sealedB64: 'RyjAW07TAiW4Uk+fyByaOZNdGV694s3sfAMDXr4elWk='),
    'ihya_manhajiyah_an_namath': (version: 2, sealedB64: '3oq0ctayVNxYuf0wjCBi4lhNwpJ04u42EgjFk7Fjyr0='),
    'al_hujaj_al_bayyinat': (version: 2, sealedB64: 'wsg/L2afU3PmnswkGvFXSwNeuxd9HPFlR96BDXXtSy8='),
    'al_istiqdad_al_hatsitsah': (version: 2, sealedB64: 'Z5jpSI3Mdvky4/HF+vzk2HZqvry3/qm+A+vfpHTBxrg='),
    'al_abniyah_al_fikriyah': (version: 2, sealedB64: 'vPrtFC3ejSiRa4/o+rX+FGvcS80zgRFSGfS8fd0J2dE='),
    'al_marji_at_tarbawi': (version: 2, sealedB64: 'B/pXEdRsZy1C+N8ygzLL60FQQcmcY/6M+R9DFtKJA9E='),
    'al_munasharah_wal_muazarah': (version: 2, sealedB64: 't6IW6DSaNsaP2KQcOu35mehKuivOGPTtc4WgE9s0pqE='),
    'inqadz_ma_yumkin': (version: 2, sealedB64: 'qTBeVOzlWVpwgVh08IDVV+dE0yiOAG1UeHVNnj8oFzY='),
    'dalil_al_murid_as_salik': (version: 2, sealedB64: 'zbQQ3RyaTXmbTBk+LRq2x+YXAAyvxSxAhM8PGTZ/YNc='),
    'risalah_syakhshiyah': (version: 2, sealedB64: 'LdHmEGQ8tMn/j09BbVMU5jiReQfjbRvkYuLsrxxT2Sc='),
    'salamah_ad_darain': (version: 2, sealedB64: 'KPK0NTMeRsLp+8cKHqsaXv3Rav/BXvgFmovG02BOeSI='),
    'syurut_al_ittishaf': (version: 2, sealedB64: 'QI5N2HmzPhom2LJsFZ7dgW+8dFPvdp4QYo2l0V3SoMg='),
    'mabadi_as_suluk': (version: 2, sealedB64: 'd2P1cONNcp96UnaujXZIgOPyEBwI1uI9gQV9GtvNBh8='),
    'manhaj_as_salamah': (version: 2, sealedB64: 'v7FoGlerkLryEzo8EIltAFb7/FRGbK6ohNFp3upmQYs='),
    'nafkh_ar_ruh': (version: 2, sealedB64: 'lHqRPu5x3Mo6/OvBJWcH9PVqubrBWR+x1sg7kfagNWM='),
    'at_takwin_al_adami': (version: 2, sealedB64: 'WUgXd/0T9HCRUdTir710Cnv2wSQW21OxKJtYssHxLps='),
    'al_marsad_an_nabawi_1': (version: 2, sealedB64: 'PfsAJWn9Vn1/quMpXNZQSeaOhVFJPr6i++YUdM90iAI='),
    'al_marsad_an_nabawi_2': (version: 2, sealedB64: 'qsUtccTfFOY9d5VaVggIdKqgRLmV8Z4FQTBzv43tZpk='),
    'al_marsad_an_nabawi_3': (version: 2, sealedB64: '/xDowpetiW++0YzTdTX5vmmn8fM1eC5mER2XBlt97/Y='),
    'al_marsad_an_nabawi_4': (version: 2, sealedB64: 'jg4AZ3jIRuOv6ZwrOBdY6ZeXBaI/FFwkutb+4liBEHg='),
    'ash_shiddiq_al_akbar': (version: 2, sealedB64: '6jbWv8p00Ihibr516ElVG3TjBG+XZ4lUeEUq3cBaZbc='),
    'al_mustasyriqun_wat_tanwiriyyun': (version: 2, sealedB64: 'PHGsTiqNr8i7sGFKvD98h+YxtLSAvzrx9kOYEZCAsbg='),
    'al_muwajahah_as_safirah': (version: 2, sealedB64: 'dsa9cJKGn78B8jWy1GjLYllln8aCL4/juzyIxxlfYxM='),
    'taqlib_al_ardh_al_khasyiah': (version: 2, sealedB64: 'hWBdES/at/fWMDZjrfJMJMyRRfXgY3SiQCpdZlIdHaY='),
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
