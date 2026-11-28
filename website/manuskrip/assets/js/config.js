/* Konfigurasi publik OpenTurath Manuskrip (tanpa rahasia).
   Nilai dapat ditimpa oleh respons GET /api/v1/public-config saat backend aktif. */
window.OT_MANUSKRIP_CONFIG = Object.assign({
  apiBase: '/api/v1',
  supportEmail: 'manuskrip@openturath.id',
  fallbackEmail: 'support@openturath.id',
  instagramHandle: '@openturath.id',
  instagramUrl: 'https://instagram.com/openturath.id',
  /* Isi nomor WhatsApp resmi pemilik (format 628xxxxxxxxxx) atau atur OWNER_WHATSAPP di VPS */
  whatsappNumber: '',
  turnstileSiteKey: '',
  midtransClientKey: '',
  midtransSnapUrl: 'https://app.midtrans.com/snap/snap.js',
  chunkSizeBytes: 15 * 1024 * 1024,
  maxUploadBytes: 500 * 1024 * 1024,
  pdfjsVersion: '4.4.168',
  pdfjsModuleUrl: 'https://cdn.jsdelivr.net/npm/pdfjs-dist@4.4.168/build/pdf.min.mjs',
  pdfjsWorkerUrl: 'https://cdn.jsdelivr.net/npm/pdfjs-dist@4.4.168/build/pdf.worker.min.mjs'
}, window.OT_MANUSKRIP_CONFIG || {});
