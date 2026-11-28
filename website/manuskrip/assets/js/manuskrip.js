/* OpenTurath Manuskrip — Landing Page Interactions (v2.0)
   Menu ponsel + focus trap, dialog lacak pesanan, demo slider + sorot fitur interaktif,
   kalkulator 2-kolom dengan preset & DP 50%, dropzone + pemilih 3 halaman PDF.js on-demand,
   OTP 6 digit, dan tombol konsultasi WhatsApp pemilik. */
(function () {
  'use strict';
  var d = document, root = d.documentElement;
  var $ = function (s, c) { return (c || d).querySelector(s); };
  var $$ = function (s, c) { return Array.prototype.slice.call((c || d).querySelectorAll(s)); };
  var cfg = window.OT_MANUSKRIP_CONFIG || {};
  var reduce = matchMedia('(prefers-reduced-motion: reduce)').matches;
  var nofx = /[?&]nofx=1/.test(location.search) || root.classList.contains('nofx');
  var still = reduce || nofx;
  var clamp = function (v, a, b) { return Math.min(b, Math.max(a, v)); };
  var rp = function (n) { return 'Rp ' + Math.round(n).toLocaleString('id-ID'); };

  /* ================= 0. HYDRATE PUBLIC CONFIG FROM VPS API ================= */
  function applyContactConfig() {
    var waBtn = $('#wa-consult-btn');
    var waNote = $('#wa-consult-note');
    var cleanWa = String(cfg.whatsappNumber || '').replace(/[^0-9]/g, '');
    if (waBtn) {
      if (cleanWa.length >= 10) {
        var txt = encodeURIComponent('Assalamualaikum, saya ingin konsultasi transkripsi naskah Arab di OpenTurath Manuskrip.');
        waBtn.href = 'https://wa.me/' + cleanWa + '?text=' + txt;
        waBtn.target = '_blank';
        waBtn.rel = 'noopener noreferrer';
        waBtn.textContent = 'Konsultasi via WhatsApp';
      } else {
        waBtn.href = 'mailto:' + (cfg.supportEmail || 'manuskrip@openturath.id') + '?subject=' + encodeURIComponent('Konsultasi OpenTurath Manuskrip');
        waBtn.removeAttribute('target');
        waBtn.textContent = 'Konsultasi via Email';
        if (waNote) {
          waNote.innerHTML = 'Email resmi: <a class="inline-link" href="mailto:' + (cfg.supportEmail || 'manuskrip@openturath.id') + '">' + (cfg.supportEmail || 'manuskrip@openturath.id') + '</a> · Instagram: <a class="inline-link" href="' + (cfg.instagramUrl || 'https://instagram.com/openturath.id') + '" target="_blank" rel="noopener noreferrer">' + (cfg.instagramHandle || '@openturath.id') + '</a>';
        }
      }
    }
    if (cfg.turnstileSiteKey) {
      mountTurnstile(cfg.turnstileSiteKey);
    }
  }

  function mountTurnstile(siteKey) {
    var mount = $('#turnstile-mount');
    if (!mount || mount.dataset.mounted) return;
    mount.dataset.mounted = '1';
    mount.hidden = false;
    var widget = d.createElement('div');
    widget.className = 'cf-turnstile';
    widget.setAttribute('data-sitekey', siteKey);
    widget.setAttribute('data-theme', 'dark');
    mount.appendChild(widget);
    if (!$('script[data-turnstile]')) {
      var s = d.createElement('script');
      s.src = 'https://challenges.cloudflare.com/turnstile/v0/api.js';
      s.async = true;
      s.defer = true;
      s.dataset.turnstile = '1';
      d.head.appendChild(s);
    }
  }

  applyContactConfig();
  if (cfg.apiBase && location.protocol.indexOf('http') === 0) {
    fetch(cfg.apiBase + '/public-config', { headers: { Accept: 'application/json' } })
      .then(function (r) { return r.ok ? r.json() : null; })
      .then(function (data) {
        if (!data) return;
        Object.assign(cfg, data);
        applyContactConfig();
      })
      .catch(function () { /* Mode statis tanpa backend aktif */ });
  }

  /* ================= 1. MENU PONSEL + FOCUS TRAP ================= */
  var mb = $('.menu-btn'), sheet = $('#sheet');
  function setMenu(open) {
    if (!mb || !sheet) return;
    sheet.classList.toggle('open', open);
    sheet.setAttribute('aria-hidden', String(!open));
    mb.setAttribute('aria-expanded', String(open));
    root.style.overflow = open ? 'hidden' : '';
    d.body.style.overflow = open ? 'hidden' : '';
    if (open) {
      var first = $('a, button', sheet);
      if (first) first.focus();
    } else {
      mb.focus();
    }
  }
  if (mb && sheet) {
    mb.addEventListener('click', function () { setMenu(!sheet.classList.contains('open')); });
    sheet.addEventListener('click', function (e) { if (e.target.closest('a')) setMenu(false); });
    d.addEventListener('keydown', function (e) {
      if (!sheet.classList.contains('open')) return;
      if (e.key === 'Escape') { e.preventDefault(); setMenu(false); return; }
      if (e.key === 'Tab') {
        var f = $$('a[href], button:not([disabled])', sheet);
        if (!f.length) return;
        if (e.shiftKey && d.activeElement === f[0]) { e.preventDefault(); f[f.length - 1].focus(); }
        else if (!e.shiftKey && d.activeElement === f[f.length - 1]) { e.preventDefault(); f[0].focus(); }
      }
    });
    addEventListener('resize', function () { if (innerWidth > 1080 && sheet.classList.contains('open')) setMenu(false); });
  }

  /* ================= 2. DIALOG LACAK PESANAN ================= */
  var trackDlg = $('#track-dialog');
  var trackOpeners = [$('#open-track'), $('#open-track-mobile'), $('#open-track-inline')];
  var trackClose = $('#track-close');
  var trackForm = $('#track-form');
  var trackErr = $('#track-err');
  trackOpeners.forEach(function (btn) {
    if (!btn || !trackDlg) return;
    btn.addEventListener('click', function () {
      if (sheet && sheet.classList.contains('open')) setMenu(false);
      if (trackErr) trackErr.textContent = '';
      if (trackDlg.showModal) trackDlg.showModal(); else trackDlg.setAttribute('open', '');
      var inp = $('#t-id');
      if (inp) inp.focus();
    });
  });
  if (trackClose && trackDlg) {
    trackClose.addEventListener('click', function () { trackDlg.close ? trackDlg.close() : trackDlg.removeAttribute('open'); });
  }
  if (trackForm) {
    trackForm.addEventListener('submit', function (e) {
      e.preventDefault();
      var oid = ($('#t-id').value || '').trim().toUpperCase();
      var tok = ($('#t-token').value || '').trim();
      if (!oid || !tok) {
        if (trackErr) trackErr.textContent = 'Masukkan kode pesanan (mis. OTM-20261202-001) dan token akses dari email Anda.';
        return;
      }
      location.href = 'order.html?id=' + encodeURIComponent(oid) + '&t=' + encodeURIComponent(tok);
    });
  }

  /* ================= 3. NON-BLOCKING SCROLL REVEAL & PROGRESS ================= */
  var rvNodes = $$('.rv');
  if (!still && 'IntersectionObserver' in window) {
    var io = new IntersectionObserver(function (entries) {
      entries.forEach(function (entry) {
        if (!entry.isIntersecting) return;
        entry.target.classList.add('in');
        io.unobserve(entry.target);
      });
    }, { rootMargin: '0px 0px -4% 0px', threshold: 0.04 });
    rvNodes.forEach(function (n) { io.observe(n); });
    var revealHash = function () {
      if (!location.hash) return;
      var sec = $(location.hash);
      if (!sec) return;
      $$('.rv', sec).forEach(function (el) { el.classList.add('in'); io.unobserve(el); });
    };
    addEventListener('hashchange', revealHash);
    if (location.hash) revealHash();
  } else {
    rvNodes.forEach(function (n) { n.classList.add('in'); });
  }

  if (!nofx) {
    var bar = d.createElement('div');
    bar.className = 'progress';
    bar.setAttribute('aria-hidden', 'true');
    d.body.appendChild(bar);
    var updateBar = function () {
      var h = root.scrollHeight - innerHeight;
      bar.style.transform = 'scaleX(' + (h > 0 ? clamp(scrollY / h, 0, 1) : 0) + ')';
    };
    addEventListener('scroll', updateBar, { passive: true });
    updateBar();
  }

  /* ================= 4. DEMO SLIDER + SOROT FITUR INTERAKTIF ================= */
  (function () {
    var ba = $('#ba'), handle = $('#ba-handle');
    if (!ba || !handle) return;
    var pos = 46, dragging = false, anim = 0;

    function setPos(p) {
      pos = clamp(p, 0, 100);
      ba.style.setProperty('--pos', pos + '%');
      var v = Math.round(pos);
      handle.setAttribute('aria-valuenow', String(v));
      handle.setAttribute('aria-valuetext', 'Naskah asli ' + v + ' persen');
    }
    function stop() { if (anim) { cancelAnimationFrame(anim); anim = 0; } }
    function tween(to, ms) {
      stop();
      if (still) { setPos(to); return; }
      var from = pos, t0 = performance.now();
      (function step(now) {
        var k = clamp((now - t0) / ms, 0, 1), e = 1 - Math.pow(1 - k, 3);
        setPos(from + (to - from) * e);
        if (k < 1) anim = requestAnimationFrame(step); else anim = 0;
      })(t0);
    }
    function posFromEvent(e) {
      var r = ba.getBoundingClientRect();
      return ((e.clientX - r.left) / r.width) * 100;
    }

    ba.addEventListener('pointerdown', function (e) {
      if (e.pointerType === 'mouse' && e.button !== 0) return;
      stop();
      dragging = true;
      ba.classList.add('drag');
      try { ba.setPointerCapture(e.pointerId); } catch (_) {}
      setPos(posFromEvent(e));
    });
    ba.addEventListener('pointermove', function (e) { if (dragging) setPos(posFromEvent(e)); });
    var release = function (e) {
      if (!dragging) return;
      dragging = false;
      ba.classList.remove('drag');
      try { ba.releasePointerCapture(e.pointerId); } catch (_) {}
    };
    ba.addEventListener('pointerup', release);
    ba.addEventListener('pointercancel', release);

    handle.addEventListener('keydown', function (e) {
      var step = e.shiftKey ? 10 : 3, n = null;
      if (e.key === 'ArrowLeft' || e.key === 'ArrowDown') n = pos - step;
      else if (e.key === 'ArrowRight' || e.key === 'ArrowUp') n = pos + step;
      else if (e.key === 'Home') n = 0;
      else if (e.key === 'End') n = 100;
      if (n === null) return;
      e.preventDefault();
      stop();
      setPos(n);
    });
    setPos(46);

    var explain = $('#hl-explain');
    var hlCopy = {
      all: 'Ejaan asli naskah tetap dipertahankan (misalnya <span class="ar" lang="ar">لا تستسهلون</span> tidak diganti), sementara ayat, bait syair, dan catatan kaki ditata rapi.',
      ayat: 'Empat ayat Al-Qur\'an pada halaman ini diberi harakat lengkap, tanda kurung <span class="ar" lang="ar">﴿...﴾</span>, serta nama surat dan nomor ayat yang diverifikasi otomatis.',
      syair: 'Dua bait syair ditata menjadi dua belahan (syatr) sejajar kanan-kiri sehingga langsung rapi di Microsoft Word dan PDF.',
      catatan: 'Catatan kaki (١) dan (٢) menjelaskan kosakata khas Hadrami dan istilah lokal di bagian bawah halaman (tersedia pada Paket Lengkap).'
    };
    $$('.hl-btn').forEach(function (btn) {
      btn.addEventListener('click', function () {
        var mode = btn.getAttribute('data-hl') || 'all';
        $$('.hl-btn').forEach(function (b) { b.setAttribute('aria-pressed', String(b === btn)); });
        ba.setAttribute('data-hl', mode);
        if (explain && hlCopy[mode]) explain.innerHTML = hlCopy[mode];
        /* Geser slider ke kiri agar teks hasil yang disorot langsung terlihat jelas */
        if (mode !== 'all' && pos > 26) tween(16, 320);
        else if (mode === 'all' && pos < 30) tween(46, 320);
      });
    });
  })();

  /* ================= 5. KALKULATOR 2-KOLOM + PRESET + DP 50% ================= */
  (function () {
    var pagesEl = $('#c-pages'), wordsEl = $('#c-words'), plusEl = $('#c-plus');
    if (!pagesEl || !wordsEl || !plusEl) return;
    var totalEl = $('#c-total'), formulaEl = $('#c-formula'), dpEl = $('#c-dp'), balEl = $('#c-bal'), maxEl = $('#c-max');
    var presetBtns = $$('.preset-btn');

    function compute() {
      var p = Math.max(0, Math.round(parseFloat(pagesEl.value) || 0));
      var w = Math.max(0, Math.round(parseFloat(wordsEl.value) || 0));
      var checked = $('input[name="c-type"]:checked');
      var baseRate = parseInt((checked && checked.value) || '30', 10);
      var rate = baseRate + (plusEl.checked ? 10 : 0);
      var words = p * w;
      var total = words * rate;
      var dp = total <= 0 ? 0 : Math.min(total, Math.max(50000, Math.round(total * 0.5)));
      var balance = Math.max(0, total - dp);
      var cap = Math.round(total * 1.1);
      return { p: p, w: w, baseRate: baseRate, plus: plusEl.checked, rate: rate, words: words, total: total, dp: dp, balance: balance, cap: cap };
    }

    function render() {
      var s = compute();
      totalEl.textContent = rp(s.total);
      formulaEl.textContent = s.p.toLocaleString('id-ID') + ' × ' + s.w.toLocaleString('id-ID') + ' = ' + s.words.toLocaleString('id-ID') + ' kata × ' + rp(s.rate);
      dpEl.textContent = rp(s.dp);
      balEl.textContent = rp(s.balance);
      maxEl.textContent = rp(s.cap);
      presetBtns.forEach(function (b) {
        b.setAttribute('aria-pressed', String(parseInt(b.dataset.pages, 10) === s.p));
      });
    }

    presetBtns.forEach(function (b) {
      b.addEventListener('click', function () {
        pagesEl.value = b.dataset.pages;
        render();
      });
    });
    $$('#calc input').forEach(function (inp) {
      inp.addEventListener('input', render);
      inp.addEventListener('change', render);
    });

    var applyBtn = $('#calc-apply');
    if (applyBtn) {
      applyBtn.addEventListener('click', function () {
        var s = compute(), f = $('#trial-form');
        if (!f) return;
        if (f.elements.jenis) f.elements.jenis.value = s.baseRate === 30 ? 'handwritten' : 'printed';
        if (f.elements.halaman && s.p > 0) f.elements.halaman.value = String(s.p);
        if (f.elements.paket) f.elements.paket.value = s.plus ? 'complete' : 'standard';
        if (f.elements.catatan) {
          var jenisLbl = s.baseRate === 30 ? 'Tulisan tangan' : 'Naskah cetak';
          f.elements.catatan.value = 'Perkiraan kalkulator: ' + s.p + ' hal (~' + s.w + ' kata/hal), ' + jenisLbl + (s.plus ? ' + Paket Lengkap' : '') + ', estimasi ' + rp(s.total) + ' (DP 50% ' + rp(s.dp) + ').';
        }
        var target = $('#pesan');
        if (target) target.scrollIntoView({ behavior: still ? 'auto' : 'smooth' });
        if (f.elements.nama) setTimeout(function () { f.elements.nama.focus(); }, still ? 0 : 350);
      });
    }
    render();
  })();

  /* ================= 6. FORM TRIAL: DROPZONE, PDF.JS 3-PAGE PICKER, OTP ================= */
  (function () {
    var form = $('#trial-form');
    if (!form) return;

    var tabUpload = $('#tab-upload'), tabDrive = $('#tab-drive');
    var panelUpload = $('#panel-upload'), panelDrive = $('#panel-drive');
    var dropzone = $('#trial-dropzone'), fileInput = $('#f-files'), fileList = $('#trial-file-list');
    var pdfPicker = $('#pdf-picker'), pdfThumbs = $('#pdf-thumbs'), pdfCount = $('#pdf-picker-count'), pdfTitle = $('#pdf-picker-title');
    var driveInput = $('#f-drive'), driveNote = $('#drive-check-note');
    var note = $('#order-note'), copyBtn = $('#trial-copy'), submitBtn = $('#trial-submit');
    var otpBox = $('#otp-box'), otpInput = $('#f-otp'), otpVerifyBtn = $('#otp-verify-btn'), otpHint = $('#otp-hint');

    var sourceMode = 'upload';
    var selectedFiles = [];     /* File[] (images or small PDF) */
    var activePdfDoc = null;    /* pdf.js PDFDocumentProxy when PDF > 3 pages */
    var activePdfName = '';
    var selectedPdfPages = [];  /* number[] max 3 */
    var pendingOrderId = null;

    function setStatus(msg, kind) {
      note.textContent = msg;
      note.className = 'form-status' + (kind === 'error' ? ' is-error' : kind === 'ok' ? ' is-ok' : '');
    }

    function switchSource(mode) {
      sourceMode = mode;
      tabUpload.setAttribute('aria-selected', String(mode === 'upload'));
      tabDrive.setAttribute('aria-selected', String(mode === 'drive'));
      panelUpload.hidden = mode !== 'upload';
      panelDrive.hidden = mode !== 'drive';
    }
    if (tabUpload && tabDrive) {
      tabUpload.addEventListener('click', function () { switchSource('upload'); });
      tabDrive.addEventListener('click', function () { switchSource('drive'); });
    }

    function extractDriveFileId(url) {
      var m = String(url || '').match(/\/file\/d\/([a-zA-Z0-9_-]{10,})/) ||
              String(url || '').match(/[?&]id=([a-zA-Z0-9_-]{10,})/) ||
              String(url || '').match(/^([a-zA-Z0-9_-]{20,})$/);
      return m ? m[1] : null;
    }

    if (driveInput && driveNote) {
      driveInput.addEventListener('input', function () {
        var val = driveInput.value.trim();
        if (!val) { driveNote.textContent = 'Sistem hanya mengekstrak ID berkas resmi Google Drive (batas ukuran 500 MB).'; return; }
        var fid = extractDriveFileId(val);
        driveNote.textContent = fid
          ? 'ID berkas Google Drive terdeteksi: ' + fid
          : 'Format tautan belum dikenali. Gunakan tautan berbagi resmi dari drive.google.com.';
      });
    }

    function renderFileList() {
      fileList.innerHTML = '';
      if (!selectedFiles.length) { fileList.hidden = true; return; }
      fileList.hidden = false;
      selectedFiles.forEach(function (f, idx) {
        var li = d.createElement('li');
        var kb = Math.max(1, Math.round(f.size / 1024));
        var label = d.createElement('span');
        label.textContent = f.name + ' (' + (kb >= 1024 ? (kb / 1024).toFixed(1) + ' MB' : kb + ' KB') + ')';
        var rm = d.createElement('button');
        rm.type = 'button';
        rm.className = 'btn ghost sm';
        rm.style.color = 'var(--inverse-ink)';
        rm.style.minHeight = '36px';
        rm.textContent = 'Hapus';
        rm.addEventListener('click', function () {
          selectedFiles.splice(idx, 1);
          activePdfDoc = null;
          selectedPdfPages = [];
          pdfPicker.hidden = true;
          renderFileList();
        });
        li.appendChild(label);
        li.appendChild(rm);
        fileList.appendChild(li);
      });
    }

    function updatePdfCount() {
      pdfCount.textContent = selectedPdfPages.length + ' / 3 dipilih' + (selectedPdfPages.length ? ' (hal. ' + selectedPdfPages.join(', ') + ')' : '');
    }

    async function loadPdfPicker(file) {
      pdfPicker.hidden = false;
      pdfThumbs.innerHTML = '<p class="small" style="color:var(--inverse-muted);grid-column:1/-1">Memuat pratinjau halaman PDF di browser...</p>';
      activePdfDoc = null;
      activePdfName = file.name;
      selectedPdfPages = [];
      updatePdfCount();

      try {
        var pdfjs = await import(cfg.pdfjsModuleUrl);
        if (pdfjs.GlobalWorkerOptions) pdfjs.GlobalWorkerOptions.workerSrc = cfg.pdfjsWorkerUrl;
        var buf = await file.arrayBuffer();
        var pdf = await pdfjs.getDocument({ data: buf }).promise;
        var total = pdf.numPages;

        if (total <= 3) {
          pdfPicker.hidden = true;
          setStatus('Berkas PDF berisi ' + total + ' halaman dan siap dikirim langsung.', 'ok');
          return;
        }

        activePdfDoc = pdf;
        var maxPreview = Math.min(total, 24);
        pdfTitle.textContent = 'PDF berisi ' + total + ' halaman. Pilih 1–3 halaman isi:';
        pdfThumbs.innerHTML = '';

        for (var p = 1; p <= maxPreview; p++) {
          (function (pageNum) {
            var btn = d.createElement('button');
            btn.type = 'button';
            btn.className = 'pdf-thumb';
            btn.setAttribute('aria-pressed', 'false');
            var canvas = d.createElement('canvas');
            var cap = d.createElement('span');
            cap.textContent = 'Hal. ' + pageNum;
            btn.appendChild(canvas);
            btn.appendChild(cap);
            btn.addEventListener('click', function () {
              var i = selectedPdfPages.indexOf(pageNum);
              if (i >= 0) {
                selectedPdfPages.splice(i, 1);
                btn.setAttribute('aria-pressed', 'false');
              } else {
                if (selectedPdfPages.length >= 3) {
                  setStatus('Maksimal 3 halaman untuk uji coba gratis. Hapus salah satu pilihan untuk mengganti.', 'error');
                  return;
                }
                selectedPdfPages.push(pageNum);
                selectedPdfPages.sort(function (a, b) { return a - b; });
                btn.setAttribute('aria-pressed', 'true');
              }
              updatePdfCount();
            });
            pdfThumbs.appendChild(btn);

            pdf.getPage(pageNum).then(function (page) {
              var vp = page.getViewport({ scale: 0.3 });
              canvas.width = Math.max(60, Math.round(vp.width));
              canvas.height = Math.max(80, Math.round(vp.height));
              page.render({ canvasContext: canvas.getContext('2d'), viewport: vp });
            });
          })(p);
        }
      } catch (_) {
        pdfThumbs.innerHTML = '<p class="small" style="color:var(--inverse-muted);grid-column:1/-1">Pratinjau PDF tidak dapat dimuat (kemungkinan offline). Masukkan 3 nomor halaman yang ingin diuji di kolom catatan, atau unggah 3 foto halaman JPG/PNG.</p>';
      }
    }

    async function extractSelectedPdfPages() {
      if (!activePdfDoc || !selectedPdfPages.length) return selectedFiles;
      var out = [];
      for (var i = 0; i < selectedPdfPages.length; i++) {
        var pageNum = selectedPdfPages[i];
        var page = await activePdfDoc.getPage(pageNum);
        var vp0 = page.getViewport({ scale: 1 });
        var scale = Math.min(2.2, 1800 / Math.max(vp0.width, vp0.height));
        var vp = page.getViewport({ scale: scale });
        var cv = d.createElement('canvas');
        cv.width = Math.round(vp.width);
        cv.height = Math.round(vp.height);
        await page.render({ canvasContext: cv.getContext('2d'), viewport: vp }).promise;
        var blob = await new Promise(function (resolve) { cv.toBlob(resolve, 'image/jpeg', 0.9); });
        var base = activePdfName.replace(/\.pdf$/i, '');
        out.push(new File([blob], base + '-hal-' + pageNum + '.jpg', { type: 'image/jpeg' }));
      }
      return out;
    }

    function handleFiles(files) {
      var list = Array.prototype.slice.call(files || []);
      if (!list.length) return;
      var pdf = list.find(function (f) { return f.type === 'application/pdf' || /\.pdf$/i.test(f.name); });
      if (pdf) {
        selectedFiles = [pdf];
        renderFileList();
        loadPdfPicker(pdf);
      } else {
        activePdfDoc = null;
        selectedPdfPages = [];
        pdfPicker.hidden = true;
        selectedFiles = list.filter(function (f) { return /^image\/(jpeg|png|webp)$/i.test(f.type); }).slice(0, 3);
        renderFileList();
        if (list.length > 3) setStatus('Hanya 3 gambar pertama yang dipilih untuk uji coba gratis.', '');
      }
    }

    if (fileInput) fileInput.addEventListener('change', function () { handleFiles(fileInput.files); });
    if (dropzone) {
      ['dragenter', 'dragover'].forEach(function (ev) {
        dropzone.addEventListener(ev, function (e) { e.preventDefault(); dropzone.classList.add('over'); });
      });
      ['dragleave', 'drop'].forEach(function (ev) {
        dropzone.addEventListener(ev, function (e) { e.preventDefault(); dropzone.classList.remove('over'); });
      });
      dropzone.addEventListener('drop', function (e) { handleFiles(e.dataTransfer && e.dataTransfer.files); });
    }

    function validate() {
      var req = [form.elements.nama, form.elements.email, form.elements.izin];
      var firstBad = null;
      req.forEach(function (el) {
        var ok = el && el.checkValidity();
        if (el) el.setAttribute('aria-invalid', String(!ok));
        if (!ok && !firstBad) firstBad = el;
      });
      if (firstBad) {
        setStatus('Mohon lengkapi nama, alamat email yang valid, dan centang persetujuan hak proses naskah.', 'error');
        firstBad.focus();
        return false;
      }
      if (sourceMode === 'upload') {
        if (!selectedFiles.length) {
          setStatus('Pilih 1–3 gambar (JPG/PNG) atau 1 berkas PDF contoh terlebih dahulu, atau pindah ke tab Google Drive.', 'error');
          if (fileInput) fileInput.focus();
          return false;
        }
        if (activePdfDoc && selectedPdfPages.length === 0) {
          setStatus('Pilih 1 sampai 3 nomor halaman isi pada pratinjau PDF di atas sebelum mengirim.', 'error');
          return false;
        }
      } else {
        var fid = extractDriveFileId(driveInput.value.trim());
        if (!fid) {
          driveInput.setAttribute('aria-invalid', 'true');
          setStatus('Masukkan tautan Google Drive yang valid (mengandung ID berkas resmi).', 'error');
          driveInput.focus();
          return false;
        }
        driveInput.setAttribute('aria-invalid', 'false');
      }
      return true;
    }

    function buildSummaryText() {
      var g = function (n) { return (form.elements[n] && form.elements[n].value || '').trim() || '-'; };
      return [
        'Uji Coba 3 Halaman Gratis: OpenTurath Manuskrip',
        'Nama: ' + g('nama'),
        'Email: ' + g('email'),
        'WhatsApp: ' + g('wa'),
        'Jenis naskah: ' + g('jenis'),
        'Perkiraan halaman: ' + g('halaman'),
        'Paket: ' + g('paket'),
        'Sumber: ' + (sourceMode === 'drive' ? g('drive_url') : selectedFiles.map(function (f) { return f.name; }).join(', ') + (selectedPdfPages.length ? ' (hal. ' + selectedPdfPages.join(', ') + ')' : '')),
        'Catatan: ' + g('catatan')
      ].join('\n');
    }

    if (copyBtn) {
      copyBtn.addEventListener('click', function () {
        var text = buildSummaryText();
        if (navigator.clipboard && navigator.clipboard.writeText) {
          navigator.clipboard.writeText(text).then(function () {
            setStatus('Ringkasan formulir disalin ke clipboard. Anda bisa menempelkannya ke email atau WhatsApp.', 'ok');
          }, function () {
            setStatus('Gagal menyalin otomatis. Silakan kirim manual ke ' + (cfg.supportEmail || 'manuskrip@openturath.id') + '.', 'error');
          });
        } else {
          setStatus('Browser tidak mendukung salin otomatis. Kirim ke ' + (cfg.supportEmail || 'manuskrip@openturath.id') + '.', '');
        }
      });
    }

    form.addEventListener('submit', async function (e) {
      e.preventDefault();
      if (!validate()) return;

      submitBtn.disabled = true;
      setStatus('Menyiapkan berkas contoh dan mengirim permintaan OTP...', '');

      try {
        var fd = new FormData();
        fd.append('customer_name', form.elements.nama.value.trim());
        fd.append('customer_email', form.elements.email.value.trim());
        fd.append('customer_wa', (form.elements.wa.value || '').trim());
        fd.append('script_type', form.elements.jenis.value);
        fd.append('include_complete', form.elements.paket.value === 'complete' ? 'true' : 'false');
        fd.append('estimated_pages', form.elements.halaman.value || '0');
        fd.append('notes', (form.elements.catatan.value || '').trim());
        if (selectedPdfPages.length) fd.append('selected_pages', selectedPdfPages.join(','));

        var tsToken = form.querySelector('input[name="cf-turnstile-response"]');
        if (tsToken && tsToken.value) fd.append('turnstile_token', tsToken.value);

        if (sourceMode === 'drive') {
          fd.append('drive_file_id', extractDriveFileId(driveInput.value.trim()));
        } else {
          var filesToSend = activePdfDoc ? await extractSelectedPdfPages() : selectedFiles;
          filesToSend.forEach(function (f) { fd.append('files', f, f.name); });
        }

        var res = await fetch((cfg.apiBase || '/api/v1') + '/trials/start', { method: 'POST', body: fd });
        var data = await res.json().catch(function () { return {}; });
        if (!res.ok) {
          throw new Error(data.detail || 'Permintaan ditolak oleh server (kode ' + res.status + ').');
        }

        pendingOrderId = data.order_id;
        otpBox.hidden = false;
        otpHint.textContent = 'Kode OTP 6 digit dikirim ke ' + form.elements.email.value.trim() + ' (ID Pesanan: ' + pendingOrderId + ').';
        setStatus('Berkas diterima. Masukkan kode OTP dari email Anda untuk memulai antrean uji coba.', 'ok');
        otpInput.focus();
      } catch (err) {
        var msg = err && err.message ? err.message : 'Gagal menghubungi server.';
        if (/Failed to fetch|NetworkError|Unexpected token/i.test(msg)) {
          setStatus('Server pemrosesan sedang tidak terhubung pada pratinjau lokal ini. Klik "Salin ringkasan formulir" dan kirim ke ' + (cfg.supportEmail || 'manuskrip@openturath.id') + ' bersama 3 halaman contoh Anda.', 'error');
        } else {
          setStatus(msg, 'error');
        }
      } finally {
        submitBtn.disabled = false;
      }
    });

    if (otpVerifyBtn) {
      otpVerifyBtn.addEventListener('click', async function () {
        var code = (otpInput.value || '').trim();
        if (!pendingOrderId) { setStatus('Silakan kirim formulir terlebih dahulu.', 'error'); return; }
        if (!/^\d{6}$/.test(code)) {
          setStatus('Masukkan 6 digit angka kode OTP dari email Anda.', 'error');
          otpInput.focus();
          return;
        }
        otpVerifyBtn.disabled = true;
        setStatus('Memverifikasi kode OTP...', '');
        try {
          var res = await fetch((cfg.apiBase || '/api/v1') + '/trials/verify-otp', {
            method: 'POST',
            headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify({ order_id: pendingOrderId, otp_code: code })
          });
          var data = await res.json().catch(function () { return {}; });
          if (!res.ok) throw new Error(data.detail || 'Kode OTP tidak cocok atau kedaluwarsa.');
          setStatus('OTP terverifikasi. Mengalihkan ke halaman status pesanan...', 'ok');
          location.href = data.magic_url || ('order.html?id=' + encodeURIComponent(pendingOrderId) + '&t=' + encodeURIComponent(data.magic_token));
        } catch (err) {
          setStatus(err.message || 'Gagal memverifikasi OTP.', 'error');
        } finally {
          otpVerifyBtn.disabled = false;
        }
      });
    }
  })();
})();
