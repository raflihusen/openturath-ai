/// LegalCopy: Sumber data kanonik syarat, kebijakan privasi, pembayaran, dan etika mutalaah
/// untuk aplikasi Maktabah Fikih Tahawwulat (VPS mandiri maktabah.openturath.id).
/// Mematuhi prinsip editorial "The Quiet Scholar" (tanpa tanda seru, jujur, dan bersahaja).
library;

class LegalSection {
  final String id;
  final String title;
  final String content;

  const LegalSection({
    this.id = '',
    required this.title,
    required this.content,
  });
}

abstract final class LegalCopy {
  // ── Identitas & Versi Kebijakan ────────────────────────────────
  static const documentVersion = '2.0';
  static const effectiveDate = '7 Desember 2026';
  static const effectiveDateEn = '7 December 2026';
  static const effectiveDateAr = '٧ ديسمبر ٢٠٢٦';
  static const managerName = 'Pengelola OpenTurath';
  static const managerAddress = 'Indonesia';
  static const contactSupportEmail = 'support@openturath.id';
  static const contactPrivacyEmail = 'support@openturath.id';
  static const contactCopyrightEmail = 'support@openturath.id';
  static const serviceHours = 'Senin – Jumat, 09.00 – 17.00 WIB';
  static const supportSla = '2 (dua) hari kerja';
  static const refundSla = '7 (tujuh) hari kerja';

  // ── Tentang Aplikasi ──────────────────────────────────────────
  static const aboutAppTitle = 'Tentang Maktabah Fikih Tahawwulat';
  static const aboutAppTagline = 'Khazanah Kitab Fikih Tahawwulat Digital';

  static const aboutAppParagraph1 =
      'Maktabah Fikih Tahawwulat menyajikan koleksi terpadu 44 kitab karya al-Habib Abu Bakr al-Adni bin Ali al-Masyhur beserta syarah, risalah, dan marsadnya dalam brankas digital terenkripsi. '
      'Pembaca dapat menelusuri daftar isi terstruktur, melakukan pencarian frasa persis ala maktabah syamilah di seluruh kitab maupun per kitab, serta menyimpan penanda halaman dan catatan mutalaah.';

  static const aboutAppParagraph2 =
      'Empat puluh tiga kitab tersedia gratis dan siap dibaca secara offline setelah terpasang, sementara kitab induk berbayar dilindungi lisensi perangkat dan enkripsi berkas. '
      'Rujukan ilmiah dalam kitab tetap perlu dipelajari bersama guru dan ulama yang berkompeten untuk memahami konteks, sanad keilmuan, serta penerapannya secara tepat.';

  // ── Bab 1: Ketentuan Layanan (Terms of Service) — 23 Pasal ────
  static const termsTitle = 'Ketentuan Layanan';

  static const List<LegalSection> termsSections = [
    LegalSection(
      id: 'terms_01',
      title: '1. Pengelola dan Cakupan Ketentuan',
      content:
          'Maktabah Fikih Tahawwulat dikelola oleh $managerName yang berkedudukan di $managerAddress, selanjutnya disebut "kami", sedangkan pengguna disebut "Anda". '
          'Saluran layanan resmi tersedia melalui $contactSupportEmail.\n\n'
          'Ketentuan ini mengatur pembuatan dan pengelolaan akun, pengunduhan kitab gratis maupun berbayar, pencarian teks, sinkronisasi penanda dan catatan mutalaah, serta lisensi baca offline pada perangkat Anda.',
    ),
    LegalSection(
      id: 'terms_02',
      title: '2. Persetujuan dan Persyaratan Pengguna',
      content:
          'Sebelum masuk dengan akun atau melakukan pembelian kitab eksklusif, Anda diberi akses penuh untuk membaca Ketentuan Layanan, Kebijakan Privasi, dan Kebijakan Pembayaran.\n\n'
          'Layanan akun dan pembelian mandiri ditujukan bagi pengguna berusia sekurang-kurangnya 18 tahun atau yang cakap bertindak menurut hukum yang berlaku. '
          'Apabila bertindak atas nama lembaga atau majelis, Anda bertanggung jawab atas kewenangan perwakilan tersebut.',
    ),
    LegalSection(
      id: 'terms_03',
      title: '3. Akun, OTP Email, dan Kata Sandi',
      content:
          'Masuk akun menggunakan verifikasi kode sekali pakai (OTP) 6 digit yang dikirim ke alamat email Anda, dan opsional kata sandi pribadi yang dapat Anda atur di menu Pengaturan.\n\n'
          'Akun bersifat pribadi. Jangan pernah membagikan kode OTP, kata sandi, atau token sesi kepada pihak lain. '
          'Jika terjadi dugaan akses tanpa izin, Anda dapat mencabut sesi perangkat atau menghapus kata sandi dan segera menghubungi $contactSupportEmail.',
    ),
    LegalSection(
      id: 'terms_04',
      title: '4. Sifat Koleksi Kitab dan Rujukan Ilmiah',
      content:
          'Seluruh isi kitab yang disajikan bersumber dari naskah cetak dan arsip digital resmi seri Fikih Tahawwulat serta karya terkait. '
          'Pencarian frasa persis bekerja berdasarkan teks Arab terindeks pada masing-masing berkas kitab.\n\n'
          'Penomoran halaman cetakan mengikuti edisi naskah yang dimuat dalam aplikasi dan dapat berbeda dengan cetakan lain. '
          'Ketentuan di dalam aplikasi bukan merupakan fatwa personal otomatis, dan pemahaman hukum syariat tetap memerlukan bimbingan ulama atau guru.',
    ),
    LegalSection(
      id: 'terms_05',
      title: '5. Akses Gratis, Langganan Maktabah Pro, dan Pembelian Satuan',
      content:
          'Sebanyak 43 kitab Arab dasar tetap tersedia gratis secara offline tanpa wajib login dan tanpa batas pencarian. Kitab induk Syarh al-Usus dapat dibeli satuan secara permanen atau dibuka selama berlangganan Maktabah Pro.\n\n'
          'Langganan Maktabah Pro membuka edisi Thab\'ah Maktabah (Tahqiq), terjemahan Indonesia, Tautan Matan-Syarh, dan alat riset. Setelah berlangganan Pro selama 24 bulan berturut-turut, hak akses katalog yang telah terbit diberikan sebagai hak milik permanen (kebijakan Legacy).',
    ),
    LegalSection(
      id: 'terms_06',
      title: '6. Infrastruktur Mandiri dan Pengiriman Email',
      content:
          'Autentikasi, manajemen katalog, sinkronisasi catatan, penerbitan lisensi, serta pencarian penuh berjalan pada server mandiri kami (maktabah.openturath.id) tanpa ketergantungan akun pihak ketiga untuk membuka kitab.\n\n'
          'Pengiriman email kode OTP verifikasi diproses menggunakan layanan pengiriman email transaksional (Resend), sedangkan transaksi pembayaran daring diproses oleh Midtrans sesuai ketentuan penyedia pembayaran tersebut.',
    ),
    LegalSection(
      id: 'terms_07',
      title: '7. Penggunaan yang Diizinkan dan Larangan Teknis',
      content:
          'Anda diberi hak pakai non-eksklusif untuk membaca kitab bagi kepentingan belajar pribadi, kajian majelis, atau penelitian ilmiah yang sah.\n\n'
          'Anda dilarang melakukan ekstraksi massal isi kitab, membongkar enkripsi berkas .otbook, memodifikasi klien untuk menonaktifkan verifikasi lisensi atau perlindungan tangkap layar, maupun menyebarluaskan salinan kitab berbayar secara ilegal.',
    ),
    LegalSection(
      id: 'terms_08',
      title: '8. Hak Kekayaan Intelektual dan Edisi Forensik',
      content:
          'Seluruh hak cipta naskah, tata letak edisi digital, indeks pencarian, kode aplikasi, serta merek Maktabah Fikih Tahawwulat tetap dimiliki oleh pengelola dan pemegang hak terkait.\n\n'
          'Untuk melindungi amanah kitab berbayar, berkas kitab eksklusif yang diunduh terikat secara kriptografis pada akun pembeli dan dilengkapi penanda edisi forensik per-pembeli.',
    ),
    LegalSection(
      id: 'terms_09',
      title: '9. Batas Perangkat dan Lisensi Baca Offline',
      content:
          'Setiap akun diizinkan mengaktifkan lisensi kitab berbayar pada hingga 3 perangkat secara bersamaan secara baku (atau sesuai kuota perangkat resmi pada akun).\n\n'
          'Lisensi offline ditandatangani secara digital (Ed25519) dan diikat pada kunci perangkat keras/keychain (X25519) dengan masa berlaku offline 45 hari yang diperbarui secara senyap saat perangkat kembali terhubung ke internet.',
    ),
    LegalSection(
      id: 'terms_10',
      title: '10. Pencabutan Perangkat dan Jam Perangkat',
      content:
          'Apabila mengganti perangkat atau mencapai batas perangkat, Anda dapat mencabut perangkat lama melalui menu Perangkat & Brankas Offline di Pengaturan.\n\n'
          'Sistem lisensi offline memeriksa integritas jam perangkat secara monotonik; memundurkan tanggal perangkat ke masa lalu dapat menangguhkan akses baca kitab eksklusif hingga sinkronisasi waktu berhasil.',
    ),
    LegalSection(
      id: 'terms_11',
      title: '11. Sinkronisasi Penanda, Catatan, dan Kemajuan Baca',
      content:
          'Halaman terakhir yang dibaca, tata letak kertas, penanda halaman, serta catatan mutalaah disimpan di perangkat dalam ruang terisolasi per akun dan disinkronkan ke server saat Anda masuk.\n\n'
          'Penghapusan penanda atau catatan dicatat agar tidak muncul kembali ketika sinkronisasi lintas perangkat berlangsung.',
    ),
    LegalSection(
      id: 'terms_12',
      title: '12. Keamanan Layar dan Batasan Platform Desktop',
      content:
          'Pada perangkat Android dan iOS, perlindungan tangkap layar dan perekaman layar diaktifkan saat Anda membuka kitab eksklusif berbayar.\n\n'
          'Pada sistem desktop macOS, pembatasan pengambilan tangkap layar (NSWindow.sharingType) dan deteksi perekam diterapkan secara best-effort sesuai batas kapabilitas sistem operasi; kitab gratis tidak dibebani pembatasan layar ini.',
    ),
    LegalSection(
      id: 'terms_13',
      title: '13. Pembaruan Aplikasi dan Integritas Paket',
      content:
          'Aplikasi dapat memeriksa rilis pembaruan resmi dari maktabah.openturath.id beserta verifikasi checksum SHA-256 dan tanda tangan paket.\n\n'
          'Pengelola dapat menghentikan dukungan terhadap versi klien yang terlalu usang apabila diperlukan demi menjaga kompatibilitas protokol keamanan dan kriptografi.',
    ),
    LegalSection(
      id: 'terms_14',
      title: '14. Penghapusan Akun Mandiri dan Pengakhiran Akses',
      content:
          'Anda dapat menghapus akun secara permanen kapan saja melalui menu Pengaturan (Hapus Akun) tanpa perlu mengirim permohonan manual.\n\n'
          'Setelah akun dihapus, token sesi langsung dicabut, lisensi serta data sinkronisasi baca dibersihkan, sedangkan catatan transaksi pembayaran yang diwajibkan hukum tetap dijaga sesuai Kebijakan Privasi.',
    ),
    LegalSection(
      id: 'terms_15',
      title: '15. Penangguhan atas Pelanggaran Keamanan',
      content:
          'Pengelola berhak membatasi atau menangguhkan akun maupun lisensi yang terbukti terlibat dalam penyebaran ilegal salinan kitab berbayar, serangan otomatis terhadap server, atau penyalahgunaan kode akses.',
    ),
    LegalSection(
      id: 'terms_16',
      title: '16. Ketersediaan Layanan Server',
      content:
          'Kami berupaya menjaga server maktabah.openturath.id tetap aktif dan stabil. Pemeliharaan berkala atau gangguan jaringan pihak ketiga dapat menimbulkan jeda akses server sementara.\n\n'
          'Selama masa berlaku lisensi 45 hari masih aktif, kitab yang telah diunduh tetap dapat dibaca tanpa koneksi internet.',
    ),
    LegalSection(
      id: 'terms_17',
      title: '17. Batasan Tanggung Jawab',
      content:
          'Aplikasi disediakan sebagaimana adanya dengan upaya ketelitian editorial dan keamanan yang wajar. Kami tidak bertanggung jawab atas kehilangan data lokal akibat kerusakan fisik perangkat pengguna yang belum disinkronkan.',
    ),
    LegalSection(
      id: 'terms_18',
      title: '18. Koreksi Naskah dan Daftar Isi',
      content:
          'Apabila Anda menemukan salah ketik pada indeks pencarian, ketidaktepatan tautan daftar isi, atau kesalahan cetak halaman, silakan laporkan ke $contactSupportEmail agar dapat diperbaiki pada edisi paket kitab berikutnya.',
    ),
    LegalSection(
      id: 'terms_19',
      title: '19. Komunikasi Resmi Pengelola',
      content:
          'Email masuk yang berisi kode verifikasi OTP dikirim hanya untuk keperluan autentikasi yang Anda minta. Pengelola tidak pernah meminta Anda mengirimkan kode OTP atau kata sandi melalui WhatsApp maupun email balasan.',
    ),
    LegalSection(
      id: 'terms_20',
      title: '20. Perubahan Ketentuan Layanan',
      content:
          'Ketentuan ini dapat diperbarui sewaktu-waktu menyesuaikan perkembangan fitur maupun regulasi. Versi dan tanggal berlaku terbaru selalu ditampilkan di bagian atas dokumen.',
    ),
    LegalSection(
      id: 'terms_21',
      title: '21. Bahasa Rujukan Resmi',
      content:
          'Naskah Ketentuan Layanan disusun dalam Bahasa Indonesia sebagai rujukan utama, disertai terjemahan Bahasa Inggris dan Bahasa Arab untuk memudahkan pemahaman pengguna lintas bahasa.',
    ),
    LegalSection(
      id: 'terms_22',
      title: '22. Keterpisahan Klausul',
      content:
          'Apabila salah satu ketentuan dinyatakan tidak berlaku oleh pengadilan yang berwenang, pasal-pasal lain tetap mengikat dan berlaku penuh.',
    ),
    LegalSection(
      id: 'terms_23',
      title: '23. Hukum yang Berlaku dan Penyelesaian Perselisihan',
      content:
          'Ketentuan Layanan ini tunduk pada hukum Republik Indonesia. Setiap perselisihan diupayakan penyelesaiannya secara musyawarah terlebih dahulu melalui $contactSupportEmail.',
    ),
  ];

  // ── Bab 2: Kebijakan Privasi (Privacy Policy) — 18 Pasal ────────
  static const privacyTitle = 'Kebijakan Privasi';

  static const List<LegalSection> privacySections = [
    LegalSection(
      id: 'privacy_01',
      title: '1. Ruang Lingkup Kebijakan Privasi',
      content:
          'Kebijakan Privasi ini menjelaskan data apa saja yang dikumpulkan, disimpan di perangkat maupun server maktabah.openturath.id, serta cara Anda mengontrol dan menghapus data Anda dalam Maktabah Fikih Tahawwulat.',
    ),
    LegalSection(
      id: 'privacy_02',
      title: '2. Data Identitas dan Autentikasi Akun',
      content:
          'Kami mengumpulkan alamat email dan nama tampilan (opsional) saat Anda masuk via OTP email, hash kata sandi (bila Anda memilih mengatur kata sandi), serta status kepemilikan kitab.\n\n'
          'Kami tidak meminta izin kontak, lokasi GPS, kamera, mikrofon, maupun akses berkas umum di luar direktori brankas aplikasi.',
    ),
    LegalSection(
      id: 'privacy_03',
      title: '3. Data Perangkat dan Kunci Lisensi',
      content:
          'Untuk mengikat lisensi kitab berbayar secara offline, aplikasi menghasilkan pengenal instalasi ter-hash (device_hash), informasi model/platform perangkat (seperti merek, model, Android/iOS/macOS/Windows), serta kunci publik X25519 perangkat.\n\n'
          'Kunci privat perangkat dan token sesi disimpan menggunakan Keychain/Keystore sistem operasi (FlutterSecureStorage) dan tidak pernah disimpan dalam preferensi teks biasa.',
    ),
    LegalSection(
      id: 'privacy_04',
      title: '4. Data Mutalaah dan Penyimpanan Lokal',
      content:
          'Progres halaman terakhir, preferensi kertas/font, penanda halaman, catatan pribadi, serta riwayat hapus dipisahkan per akun pada penyimpanan lokal perangkat dan disinkronkan ke server saat masuk.\n\n'
          'Di perangkat Android, fitur pencadangan cloud otomatis Android dinonaktifkan pada berkas sensitif aplikasi agar token dan kunci brankas tidak ikut terekspor ke cadangan pihak ketiga.',
    ),
    LegalSection(
      id: 'privacy_05',
      title: '5. Tujuan Pemrosesan Data',
      content:
          'Data digunakan semata-mata untuk mengautentikasi akun, memproses dan memverifikasi pembayaran Midtrans, menerbitkan lisensi offline yang sah, menjaga batas perangkat, menyinkronkan catatan mutalaah, serta melindungi hak cipta kitab eksklusif.',
    ),
    LegalSection(
      id: 'privacy_06',
      title: '6. Tidak Ada Pelacakan Iklan atau Penjualan Data',
      content:
          'Maktabah Fikih Tahawwulat tidak memuat SDK periklanan, tidak melakukan profiling perilaku lintas aplikasi, dan tidak pernah menjual atau menyewakan data pengguna kepada pihak mana pun.',
    ),
    LegalSection(
      id: 'privacy_07',
      title: '7. Pemrosesan Transaksi Pembayaran (Midtrans)',
      content:
          'Saat Anda membeli kitab berbayar, detail pesanan (nomor pesanan, nominal, dan email pembeli) dikirimkan ke Midtrans untuk menampilkan antarmuka pembayaran QRIS, Virtual Account, atau metode resmi lain. Kami tidak menyimpan nomor kartu pembayaran Anda.',
    ),
    LegalSection(
      id: 'privacy_08',
      title: '8. Pengiriman Email Transaksional (Resend)',
      content:
          'Alamat email Anda dikirimkan ke penyedia pengiriman email transaksional (Resend) semata-mata untuk mengirimkan kode OTP verifikasi masuk yang Anda minta.',
    ),
    LegalSection(
      id: 'privacy_09',
      title: '9. Keamanan Transportasi dan Pinning Sertifikat',
      content:
          'Seluruh komunikasi jaringan antara aplikasi dan server maktabah.openturath.id maupun endpoint Midtrans wajib menggunakan HTTPS dengan TLS Certificate Pinning untuk mencegah penyadapan atau serangan man-in-the-middle.',
    ),
    LegalSection(
      id: 'privacy_10',
      title: '10. Retensi Data Akun dan Catatan Audit',
      content:
          'Data profil, penanda, catatan, dan ikatan perangkat aktif disimpan selama akun Anda aktif. Token sesi dibatasi hingga 180 hari atau dicabut lebih awal saat keluar.\n\n'
          'Log pembangkitan OTP dibersihkan secara berkala, sementara log verifikasi lisensi dan transaksi pembayaran disimpan sesuai kebutuhan audit keamanan dan kewajiban akuntansi.',
    ),
    LegalSection(
      id: 'privacy_11',
      title: '11. Hak Akses, Perbaikan, dan Penghapusan Akun',
      content:
          'Anda berhak menghapus akun dan seluruh data mutalaah pribadi Anda langsung dari menu Profil -> Hapus Akun secara Permanen, melalui halaman web resmi https://maktabah.openturath.id/account-delete, atau dengan menghubungi $contactPrivacyEmail.\n\n'
          'Penghapusan akun langsung mencabut seluruh sesi, memutus perangkat, menghapus profil serta data sinkronisasi baca, dan membersihkan data akun lokal pada perangkat.',
    ),
    LegalSection(
      id: 'privacy_12',
      title: '12. Perlindungan Anak',
      content:
          'Aplikasi tidak ditujukan untuk pendaftaran akun mandiri oleh anak di bawah 18 tahun tanpa pengawasan orang tua atau wali. Jika Anda mengetahui ada data anak yang dikirimkan tanpa izin wali, hubungi $contactPrivacyEmail untuk segera dihapus.',
    ),
    LegalSection(
      id: 'privacy_13',
      title: '13. Riwayat Pencarian Teks Kitab',
      content:
          'Pencarian frasa persis untuk 43 kitab gratis dan kitab yang telah terunduh diproses secara lokal di perangkat Anda. Permintaan pencarian ke server tidak disimpan sebagai profil minat jangka panjang.',
    ),
    LegalSection(
      id: 'privacy_14',
      title: '14. Pengelolaan Cache dan Berkas Offline',
      content:
          'Anda dapat meninjau ukuran brankas dan membersihkan salinan berkas kitab offline kapan saja melalui menu Perangkat & Brankas Offline di Pengaturan.',
    ),
    LegalSection(
      id: 'privacy_15',
      title: '15. Pemberitahuan Insiden Keamanan',
      content:
          'Apabila terjadi insiden keamanan data yang berdampak langsung terhadap akun Anda, pengelola akan mencabut sesi terdampak dan memberitahukan langkah mitigasi melalui saluran resmi.',
    ),
    LegalSection(
      id: 'privacy_16',
      title: '16. Pembaruan Kebijakan Privasi',
      content:
          'Setiap perubahan substansial atas Kebijakan Privasi akan tercermin melalui nomor versi terbaru di dalam aplikasi.',
    ),
    LegalSection(
      id: 'privacy_17',
      title: '17. Kontak Urusan Privasi',
      content:
          'Pertanyaan mengenai pemrosesan data, penghapusan arsip, atau keamanan akun dapat disampaikan kepada Pengelola Privasi melalui $contactPrivacyEmail.',
    ),
    LegalSection(
      id: 'privacy_18',
      title: '18. Pernyataan Persetujuan',
      content:
          'Dengan masuk atau menggunakan layanan akun dan sinkronisasi Maktabah Fikih Tahawwulat, Anda menyatakan telah membaca dan memahami Kebijakan Privasi ini.',
    ),
  ];

  // ── Bab 3: Kebijakan Pembayaran & Pengembalian Dana — 11 Pasal ─
  static const refundTitle = 'Pembayaran dan Pengembalian Dana';

  static const List<LegalSection> refundSections = [
    LegalSection(
      id: 'refund_01',
      title: '1. Model Akses Gratis, Pro All-Access, dan Milik Satuan',
      content:
          'Maktabah Fikih Tahawwulat menyediakan 43 kitab dasar gratis sepenuhnya tanpa biaya. Pengguna dapat memilih membeli kitab eksklusif secara satuan permanen (seperti Syarh al-Usus) atau berlangganan Maktabah Pro untuk edisi Tahqiq, terjemahan, dan alat riset.',
    ),
    LegalSection(
      id: 'refund_02',
      title: '2. Metode Pembayaran Direct, Google Play, dan Kode Wakaf',
      content:
          'Pada kanal distribusi Direct, pembayaran diproses melalui Midtrans (khusus QRIS dan dompet digital untuk paket bulanan di bawah Rp 50.000, serta tambahan Virtual Account untuk paket 6 bulan, tahunan, dan beli putus) atau kode akses/wakaf resmi. Pada Google Play Store, pembayaran dan langganan dikelola melalui Google Play Billing.',
    ),
    LegalSection(
      id: 'refund_03',
      title: '3. Perpanjangan Manual Jalur Direct vs Otomatis Google Play',
      content:
          'Pembelian kitab satuan dan pembayaran Midtrans jalur Direct berlaku manual tanpa penagihan otomatis berulang (tanpa auto-debit). Khusus langganan melalui Google Play Billing, perpanjangan otomatis mengikuti pengaturan akun Google Play Anda dan dapat dibatalkan kapan saja sebelum tanggal tagih berikutnya.',
    ),
    LegalSection(
      id: 'refund_04',
      title: '4. Pemisahan Status Bayar dan Aktivasi Lisensi',
      content:
          'Pembayaran berhasil dan aktivasi lisensi adalah dua tahap berurutan. Setelah Midtrans menyelesaikan notifikasi transaksi, hak milik langsung tercatat di akun dan perangkat Anda dapat langsung mengunduh berkas kitab terenkripsi.',
    ),
    LegalSection(
      id: 'refund_05',
      title: '5. Kendala Pembayaran Tidak Aktif Otomatis',
      content:
          'Jika Anda telah membayar melalui QRIS/VA namun status belum berubah setelah menekan tombol Cek Status di jendela checkout, mohon tunggu 1–2 menit lalu buka kembali menu Akun atau hubungi $contactSupportEmail dengan menyertakan email akun dan nomor pesanan.',
    ),
    LegalSection(
      id: 'refund_06',
      title: '6. Kebijakan Pengembalian Dana (Refund)',
      content:
          'Karena akses produk digital terenkripsi langsung diberikan penuh setelah aktivasi, pembelian yang telah mengaktifkan dan mengunduh berkas kitab umumnya bersifat final.\n\n'
          'Pengembalian dana diproses penuh paling lambat dalam $refundSla apabila terjadi:\n'
          '• Penagihan ganda pada transaksi yang identik.\n'
          '• Kegagalan aktivasi teknis permanen dari sisi sistem kami yang gagal ditangani dalam $supportSla.\n'
          '• Kesalahan nominal akibat gangguan sistem.',
    ),
    LegalSection(
      id: 'refund_07',
      title: '7. Alur Pengajuan Refund',
      content:
          'Kirim permohonan ke $contactSupportEmail dengan subjek Refund Maktabah beserta email akun terdaftar, nomor invoice/pesanan Midtrans, serta bukti transfer.',
    ),
    LegalSection(
      id: 'refund_08',
      title: '8. Penolakan Refund yang Tidak Sah',
      content:
          'Pengajuan refund untuk akun yang terbukti melakukan pengisian ulang berulang tanpa alasan cacat sistem, penyalahgunaan chargeback, atau pelanggaran hak cipta dapat ditolak.',
    ),
    LegalSection(
      id: 'refund_09',
      title: '9. Penyesuaian Harga Promo',
      content:
          'Harga promo yang berlaku sewaktu-waktu tidak berlaku surut untuk transaksi yang telah diselesaikan sebelum promo dimulai.',
    ),
    LegalSection(
      id: 'refund_10',
      title: '10. Hak Pembeli Berdasarkan Hukum Konsumen',
      content:
          'Kebijakan ini tidak mengurangi hak perlindungan konsumen Anda yang dijamin oleh peraturan perundang-undangan yang berlaku di Indonesia.',
    ),
    LegalSection(
      id: 'refund_11',
      title: '11. Layanan Pengaduan Transaksi',
      content:
          'Tim kami melayani verifikasi transaksi pada jam kerja ($serviceHours) dengan target tanggapan maksimal $supportSla.',
    ),
  ];

  // ── Bab 4: Panduan Etika Mutalaah & Verifikasi Rujukan — 11 Pasal
  static const aiGuidelineTitle = 'Adab Mutalaah dan Verifikasi Rujukan';

  static const List<LegalSection> aiGuidelineSections = [
    LegalSection(
      id: 'guideline_01',
      title: '1. Adab Membaca Ilmu Fikih Tahawwulat',
      content:
          'Ilmu tanda-tanda akhir zaman dan perubahan tatanan kehidupan (Fikih Tahawwulat) dipelajari untuk menjaga ketenangan hati, memperkokoh keimanan, dan memandu sikap bijak di tengah fitnah zaman.',
    ),
    LegalSection(
      id: 'guideline_02',
      title: 'Adab 1 · Niat tulus mempelajari manhaj nubuwwah',
      content:
          'Niatkan membaca kitab-kitab Maktabah Fikih Tahawwulat untuk memahami rukun keempat dalam manhaj tarbiyah Islamiyah (Islam, Iman, Ihsan, dan Fikih Tahawwulat) demi mendekatkan diri kepada Allah dan meneladani Rasulullah.',
    ),
    LegalSection(
      id: 'guideline_03',
      title: 'Adab 2 · Memahami struktur dan sanad keilmuan kitab',
      content:
          'Pelajari kitab secara berurutan mulai dari pengantar al-Usus wa al-Munthalaqat, al-Iqlid, dan an-Nubdzah as-Sughra sebelum mendalami syarah serta risalah terapan agar kaidah ushulnya utuh.',
    ),
    LegalSection(
      id: 'guideline_04',
      title: 'Adab 3 · Mengutamakan verifikasi pada naskah utama',
      content:
          'Ketika mengutip hasil pencarian frasa dari kitab mana pun untuk keperluan karya tulis atau pengajaran, buka halaman PDF aslinya dan cantumkan judul kitab, penulis, serta nomor halaman cetakan dengan jujur.',
    ),
    LegalSection(
      id: 'guideline_05',
      title: 'Adab 4 · Tidak tergesa menetapkan hukum atas peristiwa',
      content:
          'Konsep Fikih Tahawwulat mendidik pembaca agar berhati-hati dalam menafsirkan peristiwa kontemporer serta tidak terburu-buru mencocokkan fenomena sesaat dengan tanda kiamat tertentu tanpa otoritas ulama.',
    ),
    LegalSection(
      id: 'guideline_06',
      title: 'Adab 5 · Merujuk kepada guru dan ahli ilmu',
      content:
          'Naskah kitab digital adalah sarana belajar dan mudzakarah, bukan pengganti talaqqi atau bimbingan ulama yang berkompeten.',
    ),
    LegalSection(
      id: 'guideline_07',
      title: 'Adab 6 · Amanah menjaga hak pengarang dan penerbit',
      content:
          'Hindari membajak, memperjualbelikan ulang tangkapan layar, atau membongkar berkas terenkripsi kitab berbayar. Menjaga amanah keilmuan mendukung keberlangsungan penulisan dan digitalisasi khazanah.',
    ),
    LegalSection(
      id: 'guideline_08',
      title: 'Adab 7 · Memanfaatkan pencarian frasa persis secara teliti',
      content:
          'Pencarian di Maktabah Fikih Tahawwulat menerapkan pencocokan frasa persis seperti Maktabah Syamilah tanpa manipulasi sinonim otomatis. Jika kata tidak ditemukan, coba ubah susunan frasa atau periksa variasi ejaan hamzah dan alif.',
    ),
    LegalSection(
      id: 'guideline_09',
      title: 'Adab 8 · Sikap santun dalam menyampaikan koreksi',
      content:
          'Apabila mendapati kekeliruan ketik pada teks indeks, halaman, atau metadata daftar isi kitab, sampaikan masukan secara santun ke $contactSupportEmail agar dapat disempurnakan pada rilis katalog selanjutnya.',
    ),
    LegalSection(
      id: 'guideline_10',
      title: '10. Batas Pengambilan Keputusan Nyata',
      content:
          'Jangan menjadikan temuan potongan teks terpisah sebagai satu-satunya dasar penetapan hukum syariat yang berdampak bagi masyarakat luas sebelum memeriksa konteks penuh bab serta berkonsultasi dengan ulama.',
    ),
    LegalSection(
      id: 'guideline_11',
      title: '11. Amanah dalam Menyebarkan Kutipan',
      content:
          'Saat membagikan kutipan kitab atau catatan pribadi kepada murid atau jamaah, pertahankan keutuhan konteks kalimatnya serta sertakan rujukan kitab dan nomor halaman secara akurat.',
    ),
  ];

  // ── Bab 5: Bantuan dan Kontak Resmi — 3 Pasal ─────────────────
  static const contactTitle = 'Bantuan dan Kontak';

  static const List<LegalSection> contactSections = [
    LegalSection(
      id: 'contact_01',
      title: '1. Layanan Bantuan dan Pengaduan',
      content:
          'Tim Pengelola Maktabah Fikih Tahawwulat siap membantu kendala masuk akun, aktivasi kode akses, verifikasi pembayaran Midtrans, manajemen perangkat, serta laporan perbaikan indeks kitab.',
    ),
    LegalSection(
      id: 'contact_02',
      title: '2. Saluran Komunikasi Resmi',
      content: '• Bantuan & Transaksi: $contactSupportEmail\n'
          '• Permintaan Privasi & Hapus Data: $contactPrivacyEmail\n'
          '• Laporan Hak Cipta & Koreksi Naskah: $contactCopyrightEmail\n'
          '• Kedudukan Pengelola: $managerAddress\n'
          '• Jam Operasional: $serviceHours\n'
          '• Target Tanggapan: Maksimal $supportSla',
    ),
    LegalSection(
      id: 'contact_03',
      title: '3. Keamanan Akun dan Kode OTP',
      content:
          'Tim pengelola tidak pernah meminta Anda menyebutkan kode OTP email, kata sandi akun, maupun detail kartu pembayaran Anda. Selalu hubungi hanya alamat email resmi di atas.',
    ),
  ];

  // ── Teks Konfirmasi Penghapusan Akun Kanonik ──────────────────
  static const deleteAccountConfirmationBody =
      'Akun Maktabah Fikih Tahawwulat akan dihapus secara permanen beserta sesi, ikatan perangkat, lisensi lokal, dan sinkronisasi catatan mutalaah Anda. '
      'Data transaksi akuntansi yang diwajibkan hukum tetap dijaga sesuai Kebijakan Privasi. '
      'Ekspor catatan penting sebelum melanjutkan.';

  static const deleteAccountConfirmationCancel = 'Batal';
  static const deleteAccountConfirmationConfirm = 'Hapus akun secara permanen';
}
