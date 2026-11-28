/* OpenTurath Manuskrip — Halaman Status Order (Magic Link, v2.0)
   Mendukung seluruh state machine (TRIAL_OTP_PENDING hingga PURGED_30D),
   chunked upload 15 MB, Google Drive file_id, Midtrans Snap (DP 50% & pelunasan),
   signed download URL 5 menit, lapor revisi, hapus berkas mandiri, dan mode pratinjau ?demo=<STATE>. */
(function () {
  'use strict';
  var d = document, root = d.documentElement;
  var $ = function (s, c) { return (c || d).querySelector(s); };
  var $$ = function (s, c) { return Array.prototype.slice.call((c || d).querySelectorAll(s)); };
  var cfg = window.OT_MANUSKRIP_CONFIG || {};
  var rp = function (n) { return 'Rp ' + Math.round(n || 0).toLocaleString('id-ID'); };

  /* Mobile menu */
  var mb = $('.menu-btn'), sheet = $('#sheet');
  function setMenu(open) {
    if (!mb || !sheet) return;
    sheet.classList.toggle('open', open);
    sheet.setAttribute('aria-hidden', String(!open));
    mb.setAttribute('aria-expanded', String(open));
    root.style.overflow = open ? 'hidden' : '';
    d.body.style.overflow = open ? 'hidden' : '';
    if (open) { var f = $('a, button', sheet); if (f) f.focus(); } else mb.focus();
  }
  if (mb && sheet) {
    mb.addEventListener('click', function () { setMenu(!sheet.classList.contains('open')); });
    d.addEventListener('keydown', function (e) { if (e.key === 'Escape' && sheet.classList.contains('open')) setMenu(false); });
  }

  /* Parse order ID & token from ?id=...&t=... OR /order/OTM-...?t=... */
  var params = new URLSearchParams(location.search);
  var pathMatch = location.pathname.match(/\/order\/(OTM-[A-Za-z0-9-]+)/i);
  var orderId = (params.get('id') || (pathMatch && pathMatch[1]) || '').trim().toUpperCase();
  var token = (params.get('t') || '').trim();
  var demoState = (params.get('demo') || '').trim().toUpperCase();

  var stateEmpty = $('#state-empty'), stateLoading = $('#state-loading'), stateError = $('#state-error'), orderView = $('#order-view');
  var ovId = $('#ov-id'), ovMeta = $('#ov-meta'), ovBadge = $('#ov-badge'), ovKv = $('#ov-kv'), stageCard = $('#stage-card');
  var ovPurgeOpen = $('#ov-purge-open'), ovRetention = $('#ov-retention'), ovWaBtn = $('#ov-wa-btn');
  var pollTimer = 0;

  var STATE_LABELS = {
    TRIAL_OTP_PENDING: { label: 'Menunggu verifikasi OTP', step: 1, poll: false },
    TRIAL_QUEUED: { label: 'Antre uji coba 3 halaman', step: 1, poll: true },
    TRIAL_PROCESSING: { label: 'Memproses 3 halaman uji coba', step: 1, poll: true },
    TRIAL_AWAITING_ACC: { label: 'Audit kualitas akhir sampel', step: 1, poll: true },
    TRIAL_DELIVERED: { label: 'Sampel 3 halaman siap', step: 2, poll: false },
    FULL_SAMPLING: { label: 'Sampling acak 5 halaman', step: 2, poll: true },
    FULL_AWAITING_DP: { label: 'Menunggu DP 50%', step: 3, poll: true },
    FULL_QUEUED: { label: 'Antre transkripsi kitab penuh', step: 4, poll: true },
    FULL_PROCESSING: { label: 'Sedang mentranskripsi', step: 4, poll: true },
    FULL_QC: { label: 'Auto-QC & kompilasi berkas', step: 4, poll: true },
    FULL_AWAITING_ACC: { label: 'Audit kualitas akhir kitab', step: 4, poll: true },
    AWAITING_BALANCE: { label: 'Siap, menunggu pelunasan', step: 5, poll: true },
    DELIVERED: { label: 'Selesai & siap diunduh', step: 5, poll: false },
    REVISION_PROCESSING: { label: 'Memproses revisi halaman', step: 5, poll: true },
    PURGED_30D: { label: 'Berkas telah dihapus', step: 5, poll: false }
  };

  function showOnly(target) {
    [stateEmpty, stateLoading, stateError, orderView].forEach(function (el) { if (el) el.hidden = el !== target; });
  }

  function applyContactLink(id) {
    var cleanWa = String(cfg.whatsappNumber || '').replace(/[^0-9]/g, '');
    if (!ovWaBtn) return;
    if (cleanWa.length >= 10) {
      ovWaBtn.href = 'https://wa.me/' + cleanWa + '?text=' + encodeURIComponent('Assalamualaikum, saya ingin menanyakan pesanan ' + (id || '') + ' di OpenTurath Manuskrip.');
      ovWaBtn.target = '_blank';
      ovWaBtn.rel = 'noopener noreferrer';
      ovWaBtn.textContent = 'Hubungi via WhatsApp';
    } else {
      ovWaBtn.href = 'mailto:' + (cfg.supportEmail || 'manuskrip@openturath.id') + '?subject=' + encodeURIComponent('Bantuan Pesanan ' + (id || ''));
      ovWaBtn.textContent = 'Hubungi pengelola';
    }
  }

  function apiFetch(path, opts) {
    opts = opts || {};
    opts.headers = Object.assign({ 'X-Order-Token': token }, opts.headers || {});
    return fetch((cfg.apiBase || '/api/v1') + path, opts).then(function (r) {
      return r.json().catch(function () { return {}; }).then(function (data) {
        if (!r.ok) {
          var err = new Error(data.detail || ('Gagal memuat (HTTP ' + r.status + ').'));
          err.status = r.status;
          throw err;
        }
        return data;
      });
    });
  }

  function loadSnapJs(cb) {
    if (window.snap && window.snap.pay) { cb(); return; }
    if (!cfg.midtransClientKey) { cb(new Error('Kunci klien Midtrans belum dikonfigurasi pada pratinjau ini.')); return; }
    var s = d.createElement('script');
    s.src = cfg.midtransSnapUrl || 'https://app.midtrans.com/snap/snap.js';
    s.setAttribute('data-client-key', cfg.midtransClientKey);
    s.onload = function () { cb(); };
    s.onerror = function () { cb(new Error('Gagal memuat skrip Midtrans Snap. Periksa koneksi internet Anda.')); };
    d.head.appendChild(s);
  }

  function extractDriveFileId(url) {
    var m = String(url || '').match(/\/file\/d\/([a-zA-Z0-9_-]{10,})/) ||
            String(url || '').match(/[?&]id=([a-zA-Z0-9_-]{10,})/) ||
            String(url || '').match(/^([a-zA-Z0-9_-]{20,})$/);
    return m ? m[1] : null;
  }

  function esc(str) {
    return String(str == null ? '' : str).replace(/[&<>"']/g, function (c) {
      return ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c];
    });
  }

  function renderOrder(o) {
    showOnly(orderView);
    applyContactLink(o.id);
    var meta = STATE_LABELS[o.status] || { label: o.status, step: 1, poll: false };
    ovId.textContent = o.id;
    var jenisTxt = o.script_type === 'printed' ? 'Naskah cetak (Rp 20/kata)' : 'Tulisan tangan (Rp 30/kata)';
    var paketTxt = o.include_complete ? ' + Paket Lengkap (+Rp 10/kata)' : ' (Formatting Word standar gratis)';
    ovMeta.textContent = (o.customer_name || 'Pelanggan') + ' · ' + jenisTxt + paketTxt;
    ovBadge.textContent = meta.label;
    ovBadge.className = 'state-badge' + (o.status === 'PURGED_30D' ? ' subtle' : '');

    $$('#ov-stepper li').forEach(function (li) {
      var n = parseInt(li.dataset.step, 10);
      li.className = n < meta.step ? 'done' : n === meta.step ? 'active' : '';
    });

    var kvs = [
      { k: 'Estimasi halaman', v: o.estimated_pages ? o.estimated_pages + ' hal.' : 'Belum ditentukan' },
      { k: 'Rata-rata kata / hal.', v: o.full_sample_avg_words || o.trial_avg_words ? (o.full_sample_avg_words || o.trial_avg_words) + ' kata' : 'Menunggu sampel' },
      { k: 'Estimasi / Tagihan', v: o.final_amount_idr ? rp(o.final_amount_idr) : (o.estimated_amount_idr ? rp(o.estimated_amount_idr) : 'Gratis (uji 3 hal.)') },
      { k: 'Estimasi antrean', v: o.queue_eta_minutes != null ? ('±' + o.queue_eta_minutes + ' menit (' + (o.queue_pages_ahead || 0) + ' hal. antre)') : 'Tersedia setelah antre' }
    ];
    ovKv.innerHTML = kvs.map(function (item) {
      return '<div class="kv"><span>' + esc(item.k) + '</span><strong>' + esc(item.v) + '</strong></div>';
    }).join('');

    ovPurgeOpen.hidden = (o.status === 'PURGED_30D' || o.status === 'TRIAL_OTP_PENDING');
    if (o.purged_at) {
      ovRetention.textContent = 'Berkas pindaian telah dihapus permanen pada ' + o.purged_at + '. Metadata pesanan dan kuitansi tetap tersimpan.';
    } else if (o.purge_due_at) {
      ovRetention.textContent = 'Penghapusan otomatis dijadwalkan pada ' + o.purge_due_at + ' (H+30). Anda juga dapat menghapusnya lebih cepat kapan saja.';
    }

    renderStageBody(o);

    clearTimeout(pollTimer);
    if (meta.poll && !demoState) {
      pollTimer = setTimeout(fetchOrder, 8000);
    }
  }

  function renderStageBody(o) {
    var st = o.status;
    stageCard.innerHTML = '';

    if (st === 'TRIAL_OTP_PENDING') {
      stageCard.innerHTML =
        '<div class="kicker">Langkah 1: Verifikasi email</div>' +
        '<h2>Masukkan kode OTP 6 digit</h2>' +
        '<p class="small mt-8">Kode 6 digit telah dikirim ke email Anda untuk mencegah penyalahgunaan uji coba gratis.</p>' +
        '<div class="otp-row mt-20">' +
        '  <label class="sr" for="st-otp">Kode OTP 6 digit</label>' +
        '  <input id="st-otp" class="field-inline" type="text" inputmode="numeric" maxlength="6" placeholder="000000">' +
        '  <button class="btn primary" id="st-otp-btn" type="button">Verifikasi OTP</button>' +
        '</div>' +
        '<p class="small mt-12" id="st-msg" role="status" aria-live="polite"></p>';
      $('#st-otp-btn').addEventListener('click', function () {
        var code = ($('#st-otp').value || '').trim();
        if (!/^\d{6}$/.test(code)) { $('#st-msg').textContent = 'Masukkan 6 digit angka OTP.'; return; }
        if (demoState) { $('#st-msg').textContent = 'Mode pratinjau: pada server aktif, status langsung berpindah ke TRIAL_QUEUED.'; return; }
        apiFetch('/trials/verify-otp', {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({ order_id: o.id, otp_code: code })
        }).then(function () { fetchOrder(); }).catch(function (e) { $('#st-msg').textContent = e.message; });
      });
      return;
    }

    if (st === 'TRIAL_QUEUED' || st === 'TRIAL_PROCESSING' || st === 'TRIAL_AWAITING_ACC') {
      var done = o.trial_done_pages || 0, total = o.trial_total_pages || 3;
      var pct = Math.min(100, Math.round((done / Math.max(1, total)) * 100));
      stageCard.innerHTML =
        '<div class="kicker">Uji coba 3 halaman gratis</div>' +
        '<h2>' + (st === 'TRIAL_AWAITING_ACC' ? 'Sedang melewati audit kualitas akhir' : 'Memproses halaman contoh Anda') + '</h2>' +
        '<div class="bar-track" role="progressbar" aria-valuenow="' + pct + '" aria-valuemin="0" aria-valuemax="100"><div class="bar-fill" style="width:' + pct + '%"></div></div>' +
        '<p class="small">' + done + ' dari ' + total + ' halaman selesai · Estimasi antrean: ' + (o.queue_eta_minutes != null ? '±' + o.queue_eta_minutes + ' menit' : 'segera diproses') + '.</p>' +
        '<p class="small mt-12">Anda boleh menutup halaman ini. Tautan hasil 3 halaman akan dikirim otomatis ke email Anda begitu selesai diaudit.</p>';
      return;
    }

    if (st === 'TRIAL_DELIVERED') {
      stageCard.innerHTML =
        '<div class="kicker">Sampel 3 halaman selesai</div>' +
        '<h2>Periksa hasil sampel, lalu unggah kitab penuh bila cocok</h2>' +
        '<p class="small mt-8">Rata-rata kepadatan pada 3 halaman contoh: <strong>' + (o.trial_avg_words || 250) + ' kata/halaman</strong>. Unduh berkas sampel untuk mengecek ketepatan huruf, harakat ayat, dan susunan bait syair di Microsoft Word.</p>' +
        '<div class="form-actions mt-20">' +
        '  <button class="btn outline" id="btn-dl-trial" type="button">Unduh hasil uji coba (.zip)</button>' +
        '</div>' +
        '<hr class="divider">' +
        '<h3>Lanjutkan dengan mengunggah kitab penuh</h3>' +
        '<p class="small mt-8">Mendukung berkas PDF besar hingga 500 MB (dikirim bertahap per 15 MB agar tidak terputus) atau tautan ID Google Drive.</p>' +
        '<div class="light-dropzone mt-16" id="full-dropzone">' +
        '  <input id="full-file" type="file" accept=".pdf" aria-label="Pilih berkas PDF kitab penuh">' +
        '  <strong>Seret berkas PDF kitab penuh ke sini atau klik untuk memilih</strong>' +
        '  <span class="small">Unggahan bertahap 15 MB/potongan · batas maksimal 500 MB</span>' +
        '</div>' +
        '<div id="chunk-progress" class="mt-12" hidden>' +
        '  <div class="bar-track"><div class="bar-fill" id="chunk-bar" style="width:0%"></div></div>' +
        '  <p class="small" id="chunk-label">Mengunggah 0%</p>' +
        '</div>' +
        '<div class="mt-20">' +
        '  <label class="field" for="full-drive">Atau tempel tautan Google Drive (opsional)' +
        '    <input id="full-drive" type="url" placeholder="https://drive.google.com/file/d/...">' +
        '  </label>' +
        '  <div class="form-actions mt-12">' +
        '    <button class="btn primary" id="btn-send-drive" type="button">Kirim via Google Drive</button>' +
        '  </div>' +
        '</div>' +
        '<p class="small mt-12" id="full-msg" role="status" aria-live="polite"></p>';

      $('#btn-dl-trial').addEventListener('click', function () { requestSignedDownload(o.id, 'trial', $('#full-msg')); });
      var fullInput = $('#full-file');
      fullInput.addEventListener('change', function () {
        if (fullInput.files && fullInput.files[0]) uploadChunkedFull(o.id, fullInput.files[0]);
      });
      $('#btn-send-drive').addEventListener('click', function () {
        var fid = extractDriveFileId($('#full-drive').value.trim());
        var msg = $('#full-msg');
        if (!fid) { msg.textContent = 'Tautan Google Drive tidak valid. Pastikan memuat ID berkas resmi.'; return; }
        if (demoState) { msg.textContent = 'Mode pratinjau: ID Google Drive ' + fid + ' tervalidasi (siap masuk tahap FULL_SAMPLING).'; return; }
        msg.textContent = 'Mengunduh berkas dari Google Drive di server (anti-SSRF)...';
        apiFetch('/orders/' + encodeURIComponent(o.id) + '/upload-drive', {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({ drive_file_id: fid })
        }).then(function () { fetchOrder(); }).catch(function (e) { msg.textContent = e.message; });
      });
      return;
    }

    if (st === 'FULL_SAMPLING') {
      stageCard.innerHTML =
        '<div class="kicker">Verifikasi kepadatan naskah</div>' +
        '<h2>Mengambil 5 halaman sampel acak (10%, 30%, 50%, 70%, 90%)</h2>' +
        '<p class="small mt-12">Sistem memeriksa 5 halaman acak dari kitab penuh Anda agar perkiraan total kata dan plafon biaya +10% akurat sebelum invoice DP 50% diterbitkan.</p>';
      return;
    }

    if (st === 'FULL_AWAITING_DP') {
      var dpAmt = o.dp_amount_idr || Math.max(50000, Math.round((o.estimated_amount_idr || 0) * 0.5));
      var devNotice = o.sampling_deviation_pct && Math.abs(o.sampling_deviation_pct) > 20
        ? '<div class="alert-box mt-16"><strong>Penyesuaian transparan hasil sampling 5 halaman:</strong> Kepadatan kitab penuh (' + o.full_sample_avg_words + ' kata/hal.) berbeda ' + Math.round(o.sampling_deviation_pct) + '% dari 3 halaman trial (' + o.trial_avg_words + ' kata/hal.). Estimasi dan plafon +10% telah diperbarui sebelum DP dibayar.</div>'
        : '';
      stageCard.innerHTML =
        '<div class="kicker">Pembayaran DP 50% (Midtrans)</div>' +
        '<h2>Invoice DP siap dibayar</h2>' +
        devNotice +
        '<div class="kv-grid">' +
        '  <div class="kv"><span>Estimasi total</span><strong>' + rp(o.estimated_amount_idr) + '</strong></div>' +
        '  <div class="kv"><span>DP 50% sekarang</span><strong>' + rp(dpAmt) + '</strong></div>' +
        '  <div class="kv"><span>Plafon maksimal (+10%)</span><strong>' + rp(o.cap_amount_idr) + '</strong></div>' +
        '  <div class="kv"><span>Batas berlaku invoice</span><strong>' + esc(o.payment_expires_at || '24 jam') + '</strong></div>' +
        '</div>' +
        '<p class="small mt-16">Jika kata aktual nanti lebih sedikit, sisa pelunasan langsung berkurang tanpa perlu refund manual QRIS/VA.</p>' +
        '<div class="form-actions mt-20">' +
        '  <button class="btn primary" id="btn-pay-dp" type="button">Bayar DP 50% via Midtrans</button>' +
        '  <button class="btn outline" id="btn-regen-dp" type="button">Buat ulang link pembayaran (jika kedaluwarsa)</button>' +
        '</div>' +
        '<p class="small mt-12" id="pay-msg" role="status" aria-live="polite"></p>';

      $('#btn-pay-dp').addEventListener('click', function () { initiateMidtransPayment(o.id, 'dp_50', false, $('#pay-msg')); });
      $('#btn-regen-dp').addEventListener('click', function () { initiateMidtransPayment(o.id, 'dp_50', true, $('#pay-msg')); });
      return;
    }

    if (st === 'FULL_QUEUED' || st === 'FULL_PROCESSING' || st === 'FULL_QC' || st === 'FULL_AWAITING_ACC') {
      var doneP = o.done_pages || 0, totalP = o.estimated_pages || 1;
      var pctP = Math.min(100, Math.round((doneP / Math.max(1, totalP)) * 100));
      var heading = st === 'FULL_QC' ? 'Menjalankan Auto-QC mushaf, syair, dan kompilasi dokumen'
                  : st === 'FULL_AWAITING_ACC' ? 'Menunggu konfirmasi akhir Kartu Audit 30 Detik'
                  : 'Mentranskripsi halaman kitab (' + doneP + ' / ' + totalP + ')';
      stageCard.innerHTML =
        '<div class="kicker">Pengerjaan kitab penuh</div>' +
        '<h2>' + heading + '</h2>' +
        '<div class="bar-track" role="progressbar" aria-valuenow="' + pctP + '" aria-valuemin="0" aria-valuemax="100"><div class="bar-fill" style="width:' + pctP + '%"></div></div>' +
        '<p class="small">Progres: <strong>' + pctP + '%</strong> (' + doneP + ' dari ' + totalP + ' halaman) · Kata terhitung sementara: <strong>' + (o.actual_word_count || 0).toLocaleString('id-ID') + ' kata</strong> · Estimasi selesai: <strong>' + (o.queue_eta_minutes != null ? '±' + o.queue_eta_minutes + ' menit' : 'sedang dihitung') + '</strong>.</p>';
      return;
    }

    if (st === 'AWAITING_BALANCE') {
      var dpPaid = o.dp_paid_idr || 0;
      var finalAmt = o.final_amount_idr || o.estimated_amount_idr || 0;
      var rem = Math.max(0, finalAmt - dpPaid);
      stageCard.innerHTML =
        '<div class="kicker">Hasil selesai · Pelunasan berdasarkan kata aktual</div>' +
        '<h2>Kitab Anda siap diunduh setelah pelunasan sisa</h2>' +
        '<div class="kv-grid">' +
        '  <div class="kv"><span>Kata aktual (Word Count)</span><strong>' + (o.actual_word_count || 0).toLocaleString('id-ID') + ' kata</strong></div>' +
        '  <div class="kv"><span>Total akhir (plafon ' + rp(o.cap_amount_idr) + ')</span><strong>' + rp(finalAmt) + '</strong></div>' +
        '  <div class="kv"><span>DP 50% sudah dibayar</span><strong>' + rp(dpPaid) + '</strong></div>' +
        '  <div class="kv"><span>Sisa pelunasan</span><strong>' + rp(rem) + '</strong></div>' +
        '</div>' +
        '<div class="form-actions mt-20">' +
        '  <button class="btn primary" id="btn-pay-bal" type="button">Lunasi ' + rp(rem) + ' via Midtrans</button>' +
        '  <button class="btn outline" id="btn-regen-bal" type="button">Buat ulang link pembayaran</button>' +
        '</div>' +
        '<p class="small mt-12" id="bal-msg" role="status" aria-live="polite"></p>';

      $('#btn-pay-bal').addEventListener('click', function () { initiateMidtransPayment(o.id, 'balance_50', false, $('#bal-msg')); });
      $('#btn-regen-bal').addEventListener('click', function () { initiateMidtransPayment(o.id, 'balance_50', true, $('#bal-msg')); });
      return;
    }

    if (st === 'DELIVERED' || st === 'REVISION_PROCESSING') {
      var isRev = st === 'REVISION_PROCESSING';
      stageCard.innerHTML =
        '<div class="kicker">' + (isRev ? 'Revisi sedang diproses' : 'Selesai & Lunas') + '</div>' +
        '<h2>' + (isRev ? 'Halaman revisi Anda sedang dikerjakan ulang' : 'Unduh paket hasil & kuitansi resmi') + '</h2>' +
        '<p class="small mt-8">Paket ZIP berisi berkas <strong>Word (.docx RTL)</strong>, <strong>PDF</strong>, dan <strong>teks polos UTF-8</strong>. Tautan unduhan ditandatangani khusus dan berlaku 5 menit demi keamanan naskah.</p>' +
        '<div class="form-actions mt-20">' +
        '  <button class="btn primary" id="btn-dl-zip" type="button">Unduh Paket Lengkap (.zip)</button>' +
        '  <button class="btn outline" id="btn-dl-receipt" type="button">Unduh Kuitansi Resmi (.pdf)</button>' +
        '</div>' +
        '<p class="small mt-12" id="dl-msg" role="status" aria-live="polite"></p>' +
        '<hr class="divider">' +
        '<h3>Laporkan salah baca / minta revisi gratis</h3>' +
        '<p class="small mt-8">Menemukan kekeliruan baca pada halaman tertentu? Masukkan nomor halamannya agar sistem mengulang halaman tersebut dan mengirim pembaruan ZIP tanpa biaya tambahan.</p>' +
        '<form id="rev-form" class="mt-16 stack-md" novalidate>' +
        '  <div class="field-grid">' +
        '    <label class="field" for="rev-pages">Nomor halaman (pisahkan dengan koma)' +
        '      <input id="rev-pages" type="text" placeholder="Mis. 14, 27, 108" required>' +
        '    </label>' +
        '    <label class="field" for="rev-note">Catatan kekeliruan' +
        '      <input id="rev-note" type="text" placeholder="Mis. baris ke-4 hal. 14 terbaca keliru" required>' +
        '    </label>' +
        '  </div>' +
        '  <div class="form-actions">' +
        '    <button class="btn outline" type="submit"' + (isRev ? ' disabled' : '') + '>' + (isRev ? 'Revisi sedang berjalan...' : 'Kirim laporan revisi') + '</button>' +
        '  </div>' +
        '  <p class="small" id="rev-msg" role="status" aria-live="polite"></p>' +
        '</form>';

      $('#btn-dl-zip').addEventListener('click', function () { requestSignedDownload(o.id, 'final_zip', $('#dl-msg')); });
      $('#btn-dl-receipt').addEventListener('click', function () { requestSignedDownload(o.id, 'receipt', $('#dl-msg')); });
      $('#rev-form').addEventListener('submit', function (e) {
        e.preventDefault();
        var rawPages = ($('#rev-pages').value || '').trim();
        var noteTxt = ($('#rev-note').value || '').trim();
        var rmsg = $('#rev-msg');
        var pages = rawPages.split(/[,\s]+/).map(function (x) { return parseInt(x, 10); }).filter(function (n) { return n > 0; });
        if (!pages.length || !noteTxt) { rmsg.textContent = 'Masukkan minimal 1 nomor halaman dan catatan kekeliruan.'; return; }
        if (demoState) { rmsg.textContent = 'Mode pratinjau: laporan revisi halaman ' + pages.join(', ') + ' siap dikirim ke antrean Hermes.'; return; }
        rmsg.textContent = 'Mengirim laporan revisi...';
        apiFetch('/orders/' + encodeURIComponent(o.id) + '/revisions', {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({ page_numbers: pages, customer_note: noteTxt })
        }).then(function () { fetchOrder(); }).catch(function (err) { rmsg.textContent = err.message; });
      });
      return;
    }

    if (st === 'PURGED_30D') {
      stageCard.innerHTML =
        '<div class="kicker">Retensi selesai</div>' +
        '<h2>Seluruh berkas pindaian dan hasil telah dihapus permanen</h2>' +
        '<p class="small mt-8">Demi menjaga kerahasiaan naskah Anda, seluruh gambar pindaian dan paket ZIP telah dibersihkan dari server. Anda masih dapat mengunduh kuitansi resmi PDF bila diperlukan.</p>' +
        '<div class="form-actions mt-20">' +
        '  <button class="btn outline" id="btn-dl-receipt-only" type="button">Unduh Kuitansi Resmi (.pdf)</button>' +
        '</div>' +
        '<p class="small mt-12" id="purged-msg" role="status" aria-live="polite"></p>';
      $('#btn-dl-receipt-only').addEventListener('click', function () { requestSignedDownload(o.id, 'receipt', $('#purged-msg')); });
    }
  }

  async function uploadChunkedFull(oid, file) {
    var progWrap = $('#chunk-progress'), bar = $('#chunk-bar'), lbl = $('#chunk-label'), msg = $('#full-msg');
    var maxBytes = cfg.maxUploadBytes || (500 * 1024 * 1024);
    if (file.size > maxBytes) { msg.textContent = 'Ukuran berkas melebihi batas 500 MB.'; return; }
    progWrap.hidden = false;

    if (demoState) {
      bar.style.width = '100%';
      lbl.textContent = 'Mode pratinjau: ' + file.name + ' siap dipecah per 15 MB dan dikirim ke server.';
      return;
    }

    var chunkSize = cfg.chunkSizeBytes || (15 * 1024 * 1024);
    var totalChunks = Math.max(1, Math.ceil(file.size / chunkSize));
    var uploadId = 'up-' + Date.now();
    try {
      for (var idx = 0; idx < totalChunks; idx++) {
        var start = idx * chunkSize;
        var slice = file.slice(start, Math.min(file.size, start + chunkSize));
        var fd = new FormData();
        fd.append('upload_id', uploadId);
        fd.append('chunk_index', String(idx));
        fd.append('total_chunks', String(totalChunks));
        fd.append('filename', file.name);
        fd.append('chunk', slice, file.name + '.part' + idx);
        await apiFetch('/orders/' + encodeURIComponent(oid) + '/upload-chunk', { method: 'POST', body: fd });
        var pct = Math.round(((idx + 1) / totalChunks) * 100);
        bar.style.width = pct + '%';
        lbl.textContent = 'Mengunggah bagian ' + (idx + 1) + ' dari ' + totalChunks + ' (' + pct + '%)';
      }
      lbl.textContent = 'Menggabungkan berkas dan memulai sampling 5 halaman...';
      await apiFetch('/orders/' + encodeURIComponent(oid) + '/upload-complete', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ upload_id: uploadId, filename: file.name, total_chunks: totalChunks })
      });
      fetchOrder();
    } catch (err) {
      msg.textContent = err.message || 'Gagal mengunggah berkas.';
    }
  }

  function initiateMidtransPayment(oid, phase, forceNew, msgEl) {
    if (demoState) {
      msgEl.textContent = 'Mode pratinjau: pada server aktif, popup Midtrans Snap (' + phase + ') akan terbuka (QRIS/VA/Transfer).';
      return;
    }
    msgEl.textContent = 'Menyiapkan tautan pembayaran Midtrans...';
    apiFetch('/orders/' + encodeURIComponent(oid) + '/payment-session', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ phase: phase, force_regenerate: !!forceNew })
    }).then(function (data) {
      loadSnapJs(function (err) {
        if (err) {
          if (data.redirect_url) { location.href = data.redirect_url; return; }
          msgEl.textContent = err.message;
          return;
        }
        window.snap.pay(data.snap_token, {
          onSuccess: function () { msgEl.textContent = 'Pembayaran diterima. Memperbarui status...'; fetchOrder(); },
          onPending: function () { msgEl.textContent = 'Menunggu konfirmasi pembayaran Anda.'; fetchOrder(); },
          onError: function () { msgEl.textContent = 'Pembayaran gagal atau dibatalkan. Anda dapat mencoba lagi.'; },
          onClose: function () { msgEl.textContent = 'Jendela pembayaran ditutup sebelum selesai.'; }
        });
      });
    }).catch(function (e) { msgEl.textContent = e.message; });
  }

  function requestSignedDownload(oid, kind, msgEl) {
    if (demoState) {
      msgEl.textContent = 'Mode pratinjau: server menerbitkan signed URL berumur 5 menit untuk mengunduh ' + kind + '.';
      return;
    }
    msgEl.textContent = 'Menyiapkan tautan unduh aman (berlaku 5 menit)...';
    apiFetch('/orders/' + encodeURIComponent(oid) + '/download-link?kind=' + encodeURIComponent(kind), { method: 'POST' })
      .then(function (data) {
        msgEl.textContent = 'Unduhan dimulai (tautan berlaku 5 menit).';
        location.href = data.url;
      })
      .catch(function (e) { msgEl.textContent = e.message; });
  }

  /* Purge Dialog */
  var purgeDlg = $('#purge-dialog'), purgeClose = $('#purge-close'), purgeCancel = $('#purge-cancel'), purgeConfirm = $('#purge-confirm'), purgeErr = $('#purge-err');
  function closePurge() { if (purgeDlg) { purgeDlg.close ? purgeDlg.close() : purgeDlg.removeAttribute('open'); } }
  if (ovPurgeOpen && purgeDlg) {
    ovPurgeOpen.addEventListener('click', function () {
      purgeErr.textContent = '';
      if (purgeDlg.showModal) purgeDlg.showModal(); else purgeDlg.setAttribute('open', '');
    });
    purgeClose.addEventListener('click', closePurge);
    purgeCancel.addEventListener('click', closePurge);
    purgeConfirm.addEventListener('click', function () {
      if (demoState) { closePurge(); loadDemo('PURGED_30D'); return; }
      purgeConfirm.disabled = true;
      apiFetch('/orders/' + encodeURIComponent(orderId) + '/purge-now', { method: 'POST' })
        .then(function () { closePurge(); fetchOrder(); })
        .catch(function (e) { purgeErr.textContent = e.message; })
        .finally(function () { purgeConfirm.disabled = false; });
    });
  }

  /* Empty Lookup Form */
  var lookupForm = $('#lookup-form');
  if (lookupForm) {
    lookupForm.addEventListener('submit', function (e) {
      e.preventDefault();
      var oid = ($('#l-id').value || '').trim().toUpperCase();
      var tok = ($('#l-token').value || '').trim();
      if (!oid || !tok) { $('#lookup-err').textContent = 'Masukkan kode pesanan dan token akses dari email Anda.'; return; }
      location.href = 'order.html?id=' + encodeURIComponent(oid) + '&t=' + encodeURIComponent(tok);
    });
  }

  var retryBtn = $('#err-retry');
  if (retryBtn) retryBtn.addEventListener('click', fetchOrder);

  function fetchOrder() {
    showOnly(stateLoading);
    apiFetch('/orders/' + encodeURIComponent(orderId))
      .then(renderOrder)
      .catch(function (err) {
        showOnly(stateError);
        $('#err-title').textContent = err.status === 401 || err.status === 403 ? 'Token akses tidak cocok' : 'Gagal memuat status pesanan';
        $('#err-msg').textContent = err.message || 'Server tidak dapat dijangkau. Coba muat ulang beberapa saat lagi.';
      });
  }

  function loadDemo(st) {
    var switcher = $('#demo-switcher');
    var demoStates = ['TRIAL_OTP_PENDING', 'TRIAL_DELIVERED', 'FULL_AWAITING_DP', 'FULL_PROCESSING', 'AWAITING_BALANCE', 'DELIVERED', 'PURGED_30D'];
    if (switcher) {
      switcher.hidden = false;
      switcher.innerHTML = '<strong>Pratinjau state:</strong> ' + demoStates.map(function (s) {
        return '<a href="?demo=' + s + '" aria-current="' + (s === st ? 'true' : 'false') + '">' + s + '</a>';
      }).join('');
    }
    var sample = {
      id: 'OTM-20261202-001',
      customer_name: 'Ahmad Fulan (Pratinjau)',
      script_type: 'handwritten',
      include_complete: true,
      estimated_pages: 200,
      trial_avg_words: 210,
      full_sample_avg_words: 265,
      sampling_deviation_pct: 26.2,
      actual_word_count: st === 'FULL_PROCESSING' ? 28450 : 51200,
      estimated_amount_idr: 2120000,
      cap_amount_idr: 2332000,
      dp_amount_idr: 1060000,
      dp_paid_idr: 1060000,
      final_amount_idr: 2048000,
      done_pages: st === 'FULL_PROCESSING' ? 114 : 200,
      trial_done_pages: 2,
      trial_total_pages: 3,
      queue_eta_minutes: 42,
      queue_pages_ahead: 86,
      payment_expires_at: '3 Des 2026, 14:00 WIB',
      purge_due_at: '2 Jan 2027',
      purged_at: st === 'PURGED_30D' ? '28 Nov 2026, 10:15 WIB' : null,
      status: st
    };
    renderOrder(sample);
  }

  /* Boot */
  if (cfg.apiBase && location.protocol.indexOf('http') === 0 && !demoState) {
    fetch(cfg.apiBase + '/public-config').then(function (r) { return r.ok ? r.json() : null; }).then(function (d) { if (d) Object.assign(cfg, d); }).catch(function () {});
  }

  if (demoState && STATE_LABELS[demoState]) {
    loadDemo(demoState);
  } else if (orderId && token) {
    fetchOrder();
  } else {
    showOnly(stateEmpty);
  }
})();
