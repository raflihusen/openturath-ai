# Fase 0: Gerbang Uji Empiris WebView & Login Google di Linux

Dokumen ini adalah protokol uji wajib di lingkungan Linux desktop nyata (Ubuntu 22.04 LTS & 24.04 LTS) sebelum mengunci implementasi penuh `third_party/flutter_inappwebview_linux` atau mengubah jalur utama Ruang AI di Linux.

## 4 Kandidat Jalur yang Diuji

1. **`webview_cef` (Chromium Embedded Framework, OSR `FlTexture`)**
2. **`flutter_inappwebview_linux` (`^6.2.0-beta.3`, WPE WebKit 2.0)**
3. **WebKitGTK (`libwebkit2gtk-4.1`)**
4. **`BrowserCompanionRuntime` + Chrome/Chromium Sistem + `DesktopAuthGateway`**

## Matriks Kriteria Lulus Wajib

| Uji | Target Verifikasi | Status |
| --- | --- | --- |
| **1. Login Google Baru** | Akun Google segar masuk `accounts.google.com` -> `notebooklm.google.com` tanpa `403 disallowed_useragent` atau `"Couldn't sign you in"`. | `[ ]` |
| **2. 2FA & Passkey** | Uji akun dengan OTP 2FA, prompt Android/HP, dan passkey WebAuthn / QR. | `[ ]` |
| **3. Probabilistik 14 Hari** | Ulangi login dan akses ulang pada hari ke-1, 3, 7, 14 dari IP berbeda tanpa pencabutan sesi mendadak. | `[ ]` |
| **4. Log Out Bersih (`clearSession`)** | Jalankan `deleteAllCookies` + `clearAllCache` + `deleteAllData`; pastikan `notebooklm.google.com` meminta login ulang (anti bocor antar-santri PC lab). | `[ ]` |
| **5. Ketik Arab (IME)** | Uji mengetik huruf Arab + harakat via `IBus` / `Fcitx5` serta copy-paste ibarah (`otCopiedAnswer`). | `[ ]` |
| **6. Beban 5 Tab pada RAM 4 GB** | Buka 5 tab bersamaan sambil streaming jawaban dan pantau CPU/RAM (`top` / `free -m`) + fungsi `zoomBy` checkout QRIS. | `[ ]` |

## Keputusan Arsitektur Setelah Gate

- **Jika Kandidat 1 (CEF) atau 2 (WPE) lulus semua 6 uji:** Bangun adapter penuh kompatibel `flutter_inappwebview_platform_interface`.
- **Jika semua embedded engine (1–3) ditolak Google pada uji 1–3:** Promosikan **Kandidat 4 (`BrowserCompanionRuntime`)** sebagai jalur utama AI Linux agar login pengguna aman lewat browser sistem 100%.
