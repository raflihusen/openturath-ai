/// Kulit OpenTurath untuk halaman obrolan NotebookLM di WebView.
///
/// Murni aditif: satu blok `<style id="ot-skin">` yang menimpa token warna
/// (`--nlm-*`, `--mat-sys-*`) dengan token aplikasi (`OTColors`), memakai
/// huruf aplikasi (lihat `notebook_fonts.dart`), dan menandai bagian jawaban
/// lewat kelas CSS saja (isi teks tidak pernah diubah). Aturan penyembunyian
/// inti, polling kesiapan, dan siklus hidup WebView di
/// `notebook_ui_script.dart` dan `agent_multi_tab_room.dart` tidak disentuh.
///
/// Ciri khas: ibarah Arab tampil sebagai lembar naskah berbingkai ganda
/// (jadwal), kepala bagian jawaban menjadi label huruf kapital kecil, dan
/// tahap berpikir memakai lengkung bersarang yang sama dengan logo, splash,
/// dan situs.
///
/// Selektor diambil dari DOM langsung NotebookLM (Angular, Okt 2026); lihat
/// `docs/DOKUMEN_STRUKTUR_DOM_LENGKAP_NOTEBOOKLM.md`. Dilarang menggabungkan
/// `:has(...)` ke dalam daftar selektor berkoma (STANDAR_IDEAL_WEBVIEW.md).
const notebookSkinScript = r'''
(function () {
  if (window.top !== window || !['notebooklm.google.com', 'notebook.google.com'].includes(location.hostname)) return;
  if (window.__otSkinInstalled) {
    if (typeof window.otSkinApply === 'function') { try { window.otSkinApply(); } catch (_) {} }
    return;
  }
  window.__otSkinInstalled = true;

  const LABELS = {
    id: {
      thought: 'Proses berpikir', ibarah: 'Ibarah', copy: 'Salin jawaban', copied: 'Tersalin', copyFailed: 'Gagal menyalin',
      disclaimer: 'OpenTurath AI bisa salah, maka verifikasi ulang jawabannya.',
      stages: ['Mencari ibarah di kitab…', 'Membaca rujukan…', 'Menimbang pendapat dalam mazhab…', 'Menyusun jawaban…']
    },
    en: {
      thought: 'Reasoning', ibarah: 'Passage', copy: 'Copy answer', copied: 'Copied', copyFailed: 'Could not copy',
      disclaimer: 'OpenTurath AI can be wrong, so please verify its answers.',
      stages: ['Looking for the passage in the books…', 'Reading the references…', 'Weighing the views within the school…', 'Writing the answer…']
    },
    ar: {
      thought: 'مسار التفكير', ibarah: 'عبارة', copy: 'نسخ الجواب', copied: 'تم النسخ', copyFailed: 'تعذّر النسخ',
      disclaimer: 'قد يخطئ OpenTurath AI، فتحقّق من الإجابات.',
      stages: ['جارٍ البحث عن العبارة في الكتب…', 'قراءة المراجع…', 'الموازنة بين الأقوال في المذهب…', 'صياغة الجواب…']
    }
  };
  function lang() {
    let saved = null;
    try { saved = sessionStorage.getItem('ot_lang'); } catch (_) {}
    if (LABELS[saved]) return saved;
    return LABELS[window._otLang] ? window._otLang : 'id';
  }

  /* Lengkung bersarang (logo, splash, situs): empat bingkai berdampingan.
     Bingkai 0-2 menyalakan satu lengkung bergantian, bingkai 3 menyalakan semuanya. */
  function archSprite() {
    const arches = [
      'M3 22V11.5C3 7.5 7.5 3 12 2c4.5 1 9 5.5 9 9.5V22',
      'M6.5 22V13c0-2.7 2.9-5.6 5.5-6.4 2.6.8 5.5 3.7 5.5 6.4v9',
      'M10 22v-6c0-1.4 1-3 2-3.5 1 .5 2 2.1 2 3.5v6'
    ];
    let body = '';
    for (let frame = 0; frame < 4; frame++) {
      body += '<g transform="translate(' + frame * 24 + ' 0)">';
      arches.forEach((d, i) => {
        const o = frame === 3 ? 0.9 : (i === frame ? 1 : 0.22);
        body += '<path d="' + d + '" stroke-opacity="' + o + '"/>';
      });
      body += '</g>';
    }
    const svg = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 96 24" fill="none" stroke="#000" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round">' + body + '</svg>';
    return 'url("data:image/svg+xml,' + encodeURIComponent(svg) + '")';
  }

  /* Panah kirim berbentuk lengkung mihrab: batang lurus dengan ujung melengkung seperti arch logo. */
  function sendIcon() {
    const svg = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="#000" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M12 19.5V8"/><path d="M6.5 12.5C8.8 11 10.8 8.6 12 5.5c1.2 3.1 3.2 5.5 5.5 7"/></svg>';
    return 'url("data:image/svg+xml,' + encodeURIComponent(svg) + '")';
  }

  function copyIcon() {
    const svg = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="#000" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><rect x="9" y="9" width="11" height="11" rx="2.5"/><path d="M5 15V6.5A2.5 2.5 0 0 1 7.5 4H15"/></svg>';
    return 'url("data:image/svg+xml,' + encodeURIComponent(svg) + '")';
  }

  function checkIcon() {
    const svg = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="#000" stroke-width="2.1" stroke-linecap="round" stroke-linejoin="round"><path d="M5 13l4.5 4.5L19 7.5"/></svg>';
    return 'url("data:image/svg+xml,' + encodeURIComponent(svg) + '")';
  }

  const CSS = `
    /* ── Token: satu sumber dengan OTColors (tanpa light-dark() agar kompatibel dengan WebView/Safari lama) ── */
    html body, html body.luminous-ui {
      --ot-sans: "OT Source Sans", "OT LotusHusen", "Source Sans 3", "Inter", "SF Pro Text", -apple-system, system-ui, "Segoe UI", sans-serif;
      --ot-arabic: "OT LotusHusen", "LotusHusenApp", "Geeza Pro", "Noto Naskh Arabic", "Amiri", serif;
      --ot-canvas: #F6F6F6;
      --ot-surface: #FFFFFF;
      --ot-subtle: #EDEDED;
      --ot-ink: #171717;
      --ot-muted: #606060;
      --ot-faint: #6B6B6B;
      --ot-line: #DADADA;
      --ot-line-soft: #EBEBEB;
      --ot-line-strong: #767676;
      --ot-on-ink: #FFFFFF;
      --ot-shadow: rgba(0,0,0,.05);
      --ot-hover-tint: rgba(23,23,23,.06);
      --ot-selection-bg: rgba(23,23,23,.14);
      --ot-focus-border: rgba(23,23,23,.63);
      --nlm-font-family-sans: var(--ot-sans) !important;
      --chat-panel-bg: var(--ot-canvas) !important;
      --nlm-fills-surface-page: var(--ot-canvas) !important;
      --nlm-fills-surface-panel: var(--ot-surface) !important;
      --nlm-fills-surface-container: var(--ot-subtle) !important;
      --nlm-fills-ui-grey-fill: var(--ot-subtle) !important;
      --nlm-fills-ui-blue-fill: var(--ot-subtle) !important;
      --nlm-text-body-text: var(--ot-ink) !important;
      --nlm-text-titles-and-labels: var(--ot-ink) !important;
      --nlm-text-secondary-text: var(--ot-muted) !important;
      --nlm-text-ghost-text: var(--ot-faint) !important;
      --nlm-stroke-default: var(--ot-line) !important;
      --nlm-stroke-focus: var(--ot-line-strong) !important;
      --nlm-ctas-buttons-primary: var(--ot-ink) !important;
      --nlm-cta-text-and-icon-primary: var(--ot-on-ink) !important;
      --nlm-states-on-primary-hover: var(--ot-hover-tint) !important;
      --nlm-brand-blue: var(--ot-ink) !important;
      --nlm-icons-blue: var(--ot-ink) !important;
      --nlm-icons-default: var(--ot-ink) !important;
      --mat-sys-primary: var(--ot-ink) !important;
      --mat-sys-on-primary: var(--ot-on-ink) !important;
      --mat-sys-surface: var(--ot-canvas) !important;
      --mat-sys-on-surface: var(--ot-ink) !important;
      --mat-sys-on-surface-variant: var(--ot-muted) !important;
      --mat-sys-surface-container-low: var(--ot-surface) !important;
      --mat-sys-surface-container: var(--ot-subtle) !important;
      --mat-sys-surface-container-high: var(--ot-subtle) !important;
      --mat-sys-surface-container-highest: var(--ot-subtle) !important;
      --mat-sys-outline: var(--ot-line-strong) !important;
      --mat-sys-outline-variant: var(--ot-line) !important;
      --mat-sys-secondary-container: var(--ot-subtle) !important;
      --mat-sys-on-secondary-container: var(--ot-ink) !important;
      font-family: var(--ot-sans) !important;
      background-color: var(--ot-canvas) !important;
    }
    html[data-theme="dark"] body,
    html.dark-theme body,
    html.dark body,
    html[data-theme="dark"] body.luminous-ui,
    html.dark-theme body.luminous-ui,
    html.dark body.luminous-ui {
      --ot-canvas: #151515;
      --ot-surface: #292929;
      --ot-subtle: #353535;
      --ot-ink: #F5F5F5;
      --ot-muted: #B8B8B8;
      --ot-faint: #9A9A9A;
      --ot-line: #454545;
      --ot-line-soft: #2D2D2D;
      --ot-line-strong: #808080;
      --ot-on-ink: #171717;
      --ot-shadow: rgba(0,0,0,.2);
      --ot-hover-tint: rgba(245,245,245,.08);
      --ot-selection-bg: rgba(245,245,245,.22);
      --ot-focus-border: rgba(245,245,245,.63);
    }
    html { background-color: var(--ot-canvas) !important; }
    html[data-theme="dark"], html.dark-theme, html.dark { --ot-canvas: #151515; background-color: #151515 !important; }
    html body textarea, html body button, html body input { font-family: var(--ot-sans) !important; }
    ::selection { background: var(--ot-selection-bg); }
    /* Scrollbar tunggal yang rapi: hanya pada panel gulir utama desktop & tabel/textarea.
       Di layar sentuh (mobile), biarkan scrollbar overlay bawaan OS agar tidak muncul bar ganda permanen. */
    @media (hover: hover) and (pointer: fine) {
      html body .ot-chat-transcript::-webkit-scrollbar,
      html body .chat-panel-content::-webkit-scrollbar,
      html body table-element-view::-webkit-scrollbar,
      html body textarea::-webkit-scrollbar { width: 6px; height: 6px; }
      html body .ot-chat-transcript::-webkit-scrollbar-thumb,
      html body .chat-panel-content::-webkit-scrollbar-thumb,
      html body table-element-view::-webkit-scrollbar-thumb,
      html body textarea::-webkit-scrollbar-thumb { background: var(--ot-line); border-radius: 6px; }
      html body .ot-chat-transcript::-webkit-scrollbar-track,
      html body .chat-panel-content::-webkit-scrollbar-track,
      html body table-element-view::-webkit-scrollbar-track,
      html body textarea::-webkit-scrollbar-track { background: transparent; }
    }
    @media (hover: none), (pointer: coarse) {
      html body .message-content::-webkit-scrollbar,
      html body .message-text-content::-webkit-scrollbar {
        width: 0 !important;
        height: 0 !important;
        display: none !important;
      }
    }

    /* ── Eliminasi scroll ganda, celah kosong raksasa, & cegah flex-shrink menumpuk antar pesan ── */
    html body .chat-panel-content,
    html body .ot-chat-transcript {
      scrollbar-gutter: auto !important;
      overflow-anchor: auto !important;
      scroll-behavior: auto !important;
    }
    /* KRITIS: .chat-panel-content adalah flex-column. Setiap .chat-message-pair & pembungkus pesan
       WAJIB flex: 0 0 auto + min-height: auto (DILARANG min-height: 0 tanpa flex-shrink: 0)
       agar Flexbox tidak pernah mengecilkan balon pesan lalu menumpuk teks di atas pesan berikutnya. */
    html body .chat-message-pair,
    html body .chat-message-pair:last-of-type,
    html body.luminous-ui .chat-message-pair:last-of-type {
      flex: 0 0 auto !important;
      flex-shrink: 0 !important;
      width: 100% !important;
      max-width: 100% !important;
      min-width: 0 !important;
      min-inline-size: 0 !important;
      height: auto !important;
      block-size: auto !important;
      min-block-size: auto !important;
      min-height: auto !important;
      max-height: none !important;
      padding-inline: 0 !important;
      box-sizing: border-box !important;
    }
    html body chat-message,
    html body chat-message.individual-message,
    html body .to-user-container,
    html body .from-user-container,
    html body .to-user-message-card-content,
    html body .from-user-message-card-content,
    html body .to-user-message-inner-content,
    html body .from-user-message-inner-content,
    html body .message-content,
    html body .message-text-content,
    html body .rendered-markdown,
    html body labs-tailwind-doc-viewer,
    html body element-list-renderer,
    html body labs-tailwind-structural-element-view-v2,
    html body paragraph-element-view {
      flex: 0 0 auto !important;
      flex-shrink: 0 !important;
      max-width: 100% !important;
      min-width: 0 !important;
      min-inline-size: 0 !important;
      height: auto !important;
      block-size: auto !important;
      overflow: visible !important;
      overflow-x: visible !important;
      overflow-y: visible !important;
      max-height: none !important;
      min-block-size: auto !important;
      min-height: auto !important;
      box-sizing: border-box !important;
    }
    /* NotebookLM menyetel white-space: pre-wrap pada .message-text-content (untuk prompt teks polos).
       Di dalam jawaban HTML/Markdown, pre-wrap mengubah setiap newline antar-tag menjadi ruang kosong 30-120px
       dan menjatuhkan teks ke bawah bullet. Pulihkan ke normal untuk jawaban; pertahankan pre-wrap untuk prompt & kode. */
    html body .to-user-message-card-content .message-text-content,
    html body .to-user-message-card-content labs-tailwind-doc-viewer,
    html body .to-user-message-card-content element-list-renderer,
    html body .to-user-message-card-content labs-tailwind-structural-element-view-v2,
    html body .to-user-message-card-content paragraph-element-view,
    html body .to-user-message-card-content ul,
    html body .to-user-message-card-content ol,
    html body .to-user-message-card-content li,
    html body .to-user-message-card-content .paragraph,
    html body .to-user-message-card-content p {
      white-space: normal !important;
    }
    html body .to-user-message-card-content pre,
    html body .to-user-message-card-content pre code {
      white-space: pre-wrap !important;
    }
    html body .from-user-message-card-content .message-text-content {
      white-space: pre-wrap !important;
    }

    /* ── Kolom baca: sejajar dengan kolom tanya ── */
    html body chat-message.individual-message {
      display: block !important;
      width: 100% !important;
      max-width: 720px !important;
      margin-inline: auto !important;
      padding-inline: 16px !important;
      box-sizing: border-box !important;
    }
    html body .to-user-container {
      padding-inline-end: 0 !important;
      padding-block-end: 12px !important;
    }
    html body .to-user-message-inner-content {
      padding-inline: 0 !important;
    }

    /* ── Pertanyaan: permukaan tonal, sudut ujung bawah dirapatkan (seperti chat native) ── */
    html body .from-user-container { padding-inline-start: 0 !important; }
    html body .from-user-message-card-content {
      background: var(--ot-subtle) !important;
      box-shadow: none !important;
      border: .8px solid var(--ot-line) !important;
      border-radius: 24px !important;
      border-end-end-radius: 8px !important;
      max-width: min(82%, 580px) !important;
    }
    html body .from-user-message-card-content::after { display: none !important; }
    html body .from-user-message-inner-content { padding: 12px 16px !important; }
    html body .from-user-message-card-content .md3-body-text,
    html body .from-user-message-card-content p,
    html body .from-user-message-card-content .message-text-content,
    html body .from-user-message-card-content :is(p, .md3-body-text, .message-text-content) :is(span, b, strong, i, em, a, u) {
      font-family: var(--ot-sans) !important;
      font-size: var(--ot-font-size, 15px) !important;
      line-height: 1.65 !important;
      color: var(--ot-ink) !important;
    }

    /* ── Jawaban: aliran terbuka tanpa kartu ── */
    html body .to-user-message-card-content {
      background: transparent !important;
      box-shadow: none !important;
      border: none !important;
      border-radius: 0 !important;
    }
    html body .to-user-message-card-content::after { display: none !important; }
    html body .to-user-message-card-content .message-text-content,
    html body .to-user-message-card-content.ot-dir-ltr .paragraph:not(.ot-ibarah):not(.ot-rtl-block),
    html body .to-user-message-card-content.ot-dir-ltr .paragraph:not(.ot-ibarah):not(.ot-rtl-block) span,
    html body .to-user-message-card-content.ot-dir-ltr p:not(.ot-ibarah):not(.ot-rtl-block),
    html body .to-user-message-card-content.ot-dir-ltr li:not(.ot-ibarah):not(.ot-rtl-block) {
      font-family: var(--ot-sans) !important;
      color: var(--ot-ink) !important;
    }
    html body .to-user-message-card-content .paragraph:not(.table-paragraph):not(.ot-mode),
    html body .to-user-message-card-content .paragraph:not(.table-paragraph):not(.ot-mode) :where(span:not(.mat-icon):not(.mdc-button__label):not([class*="citation" i]), b, strong, i, em, a, u),
    html body .to-user-message-card-content p:not(.table-paragraph),
    html body .to-user-message-card-content p:not(.table-paragraph) :where(span:not(.mat-icon):not(.mdc-button__label):not([class*="citation" i]), b, strong, i, em, a, u),
    html body .to-user-message-card-content li:not(.ot-mode),
    html body .to-user-message-card-content li:not(.ot-mode) > :where(span:not(.mat-icon):not(.mdc-button__label):not([class*="citation" i]), b, strong, i, em, a, u),
    html body .to-user-message-card-content .md3-body-text,
    html body .to-user-message-card-content .mat-body-large,
    html body .to-user-message-card-content .mat-body-medium {
      font-size: var(--ot-font-size, 15px) !important;
      line-height: 1.7 !important;
    }
    html body .to-user-message-card-content.ot-dir-rtl .paragraph:not(.table-paragraph):not(.ot-mode):not(h1):not(h2):not(h3):not(h4),
    html body .to-user-message-card-content.ot-dir-rtl .paragraph:not(.table-paragraph):not(.ot-mode):not(h1):not(h2):not(h3):not(h4) :where(span:not(.mat-icon):not(.mdc-button__label):not([class*="citation" i]), b, strong, i, em, u),
    html body .to-user-message-card-content.ot-dir-rtl p:not(.table-paragraph),
    html body .to-user-message-card-content.ot-dir-rtl p:not(.table-paragraph) :where(span:not(.mat-icon):not(.mdc-button__label):not([class*="citation" i]), b, strong, i, em, u),
    html body .to-user-message-card-content.ot-dir-rtl li:not(.ot-mode),
    html body .to-user-message-card-content.ot-dir-rtl li:not(.ot-mode) > :where(span:not(.mat-icon):not(.mdc-button__label):not([class*="citation" i]), b, strong, i, em, u) {
      font-family: var(--ot-arabic) !important;
      line-height: 1.92 !important;
      letter-spacing: 0 !important;
      font-synthesis: none !important;
      font-feature-settings: "ccmp" 1, "rlig" 1, "mark" 1, "mkmk" 1, "kern" 1 !important;
      color: var(--ot-ink) !important;
    }
    html body .to-user-message-card-content b,
    html body .to-user-message-card-content strong { font-weight: 600 !important; }
    html body .to-user-message-card-content :is(h1, h2, h3, h4) {
      font-family: var(--ot-sans) !important;
      font-weight: 600 !important;
      letter-spacing: -.01em !important;
      color: var(--ot-ink) !important;
      margin-block: 16px 6px !important;
    }
    html body .to-user-message-card-content.ot-dir-rtl :is(h1, h2, h3, h4) {
      font-family: var(--ot-arabic) !important;
      letter-spacing: 0 !important;
      line-height: 1.7 !important;
    }
    html body .to-user-message-card-content .paragraph.heading1,
    html body .to-user-message-card-content h1 { font-size: calc(var(--ot-font-size, 15px) * 1.24) !important; line-height: 1.4 !important; margin-block: 18px 8px !important; font-weight: 600 !important; }
    html body .to-user-message-card-content .paragraph.heading2,
    html body .to-user-message-card-content h2 { font-size: calc(var(--ot-font-size, 15px) * 1.16) !important; line-height: 1.45 !important; margin-block: 16px 6px !important; font-weight: 600 !important; }
    html body .to-user-message-card-content .paragraph.heading3,
    html body .to-user-message-card-content .paragraph.heading4,
    html body .to-user-message-card-content :is(h3, h4) { font-size: calc(var(--ot-font-size, 15px) * 1.08) !important; line-height: 1.5 !important; margin-block: 14px 6px !important; font-weight: 600 !important; }
    html body .to-user-message-card-content :is(h1, h2, h3, h4) :is(span, b, strong, i, em) {
      font-size: inherit !important;
      line-height: inherit !important;
    }
    html body .to-user-message-card-content a {
      color: inherit !important;
      text-decoration: underline !important;
      text-decoration-color: var(--ot-line-strong) !important;
      text-underline-offset: 3px !important;
    }
    /* Seragamkan list di semua versi NotebookLM (luminous-ui & klasik):
       matikan bullet pseudo-element ::before bawaan luminous-ui agar tidak bentrok dengan ::marker native,
       dan rapikan spasi antar paragraf & sub-list tanpa celah kosong berlebih. */
    html body .to-user-message-card-content .paragraph:not(.list-item):not(.table-paragraph):not(.ot-section):not(.ot-mode):not(.heading1):not(.heading2):not(.heading3):not(.heading4) {
      margin-block: 0 10px !important;
    }
    html body .to-user-message-card-content .paragraph:empty,
    html body .to-user-message-card-content p:empty {
      display: none !important;
      margin: 0 !important;
      padding: 0 !important;
    }
    html body .to-user-message-card-content ul li,
    html body .to-user-message-card-content ul li.list-item {
      list-style-type: disc !important;
      list-style-position: outside !important;
    }
    html body .to-user-message-card-content ul ul li,
    html body .to-user-message-card-content ul ul li.list-item {
      list-style-type: circle !important;
      list-style-position: outside !important;
    }
    html body .to-user-message-card-content ol li,
    html body .to-user-message-card-content ol li.list-item {
      list-style-type: decimal !important;
      list-style-position: outside !important;
    }
    html body .to-user-message-card-content li.list-item::before,
    html body .to-user-message-card-content li.list-item.ordered::before,
    html body .to-user-message-card-content li.list-item.ordered-list-item::before {
      content: none !important;
      display: none !important;
    }
    html body .to-user-message-card-content li::marker,
    html body .to-user-message-card-content li.list-item::marker {
      display: inline !important;
      content: normal !important;
      color: var(--ot-faint) !important;
    }

    /* Kepala bagian ("A. JAWABAN LANGSUNG:") menjadi label kapital kecil dengan garis tipis. */
    html body .to-user-message-card-content .paragraph.ot-section {
      margin-top: 28px !important;
      padding-top: 16px !important;
      border-top: 1px solid var(--ot-line-soft) !important;
    }
    html body .to-user-message-card-content .paragraph.ot-section > b:first-child {
      display: block !important;
      margin-bottom: 8px !important;
      font-size: 11px !important;
      font-weight: 600 !important;
      letter-spacing: .14em !important;
      text-transform: uppercase !important;
      color: var(--ot-muted) !important;
    }
    html body .to-user-message-card-content .paragraph.ot-section > b:first-child + span,
    html body .to-user-message-card-content .paragraph.ot-section > .ot-gap { display: none !important; }

    /* Mode jawaban ("▸Mode: Syarah Masalah") menjadi pil kecil. */
    html body .to-user-message-card-content .paragraph.ot-mode {
      display: inline-flex !important;
      width: fit-content !important;
      margin-bottom: 8px !important;
      padding: 4px 12px !important;
      border-radius: 999px !important;
      background: var(--ot-subtle) !important;
      font-size: 0 !important;
      line-height: 1 !important;
    }
    html body .to-user-message-card-content .paragraph.ot-mode * { display: none !important; }
    html body .to-user-message-card-content .paragraph.ot-mode::before {
      content: attr(data-ot-mode);
      font-family: var(--ot-sans);
      font-size: 12px;
      font-weight: 600;
      color: var(--ot-muted);
    }

    /* ── Arah teks cerdas (Bidi): kartu mengikuti bahasa utama, blok Arab di tengah LTR tetap RTL ── */
    html body .to-user-message-card-content.ot-dir-ltr,
    html body .from-user-message-card-content.ot-dir-ltr,
    html body .to-user-message-card-content .ot-ltr-block {
      direction: ltr !important;
      text-align: left !important;
      unicode-bidi: isolate !important;
    }
    html body .to-user-message-card-content.ot-dir-rtl,
    html body .from-user-message-card-content.ot-dir-rtl {
      direction: rtl !important;
      text-align: right !important;
      unicode-bidi: isolate !important;
      font-family: var(--ot-arabic) !important;
      line-height: 1.92 !important;
    }
    html body .to-user-message-card-content .ot-rtl-block {
      direction: rtl !important;
      text-align: right !important;
      unicode-bidi: isolate !important;
      font-family: var(--ot-arabic) !important;
      font-size: var(--ot-font-size, 15px) !important;
      line-height: 1.92 !important;
      letter-spacing: 0 !important;
      font-synthesis: none !important;
      font-feature-settings: "ccmp" 1, "rlig" 1, "mark" 1, "mkmk" 1, "kern" 1 !important;
    }
    html body .to-user-message-card-content .ot-rtl-block * {
      font-family: var(--ot-arabic) !important;
      font-size: inherit !important;
      line-height: inherit !important;
      font-synthesis: none !important;
    }

    /* Penataan list stabil tanpa bullet/nomor menggantung, tumpang-tindih, atau jatuh ke baris berbeda */
    html body .to-user-message-card-content ul,
    html body .to-user-message-card-content ol {
      padding-inline-start: 22px !important;
      padding-inline-end: 0 !important;
      margin-block: 6px 10px !important;
    }
    html body .to-user-message-card-content li ul,
    html body .to-user-message-card-content li ol {
      padding-inline-start: 20px !important;
      margin-block: 6px 2px !important;
    }
    html body .to-user-message-card-content li,
    html body .to-user-message-card-content li.list-item,
    html body .to-user-message-card-content li.paragraph.list-item {
      padding-inline-start: 0 !important;
      padding-inline-end: 0 !important;
      margin-block: 0 6px !important;
    }
    html body .to-user-message-card-content li > .paragraph:first-child:not(.ot-ibarah):not(.ot-ibarah-host),
    html body .to-user-message-card-content li > p:first-child:not(.ot-ibarah):not(.ot-ibarah-host) {
      display: inline !important;
      margin: 0 !important;
    }
    html body .to-user-message-card-content li > .ot-ibarah-lead {
      display: inline !important;
      margin: 0 !important;
      padding: 0 !important;
    }

    /* Kutipan ibarah Arab di tengah jawaban non-Arab maupun kartu full-Arab:
       WAJIB display: block agar kotak selalu rapi persegi (tidak pernah menjadi sorotan inline bergerigi). */
    html body .to-user-message-card-content .ot-ibarah {
      display: block !important;
      width: 100% !important;
      box-sizing: border-box !important;
      position: relative !important;
      margin-block: 10px 6px !important;
      padding: 12px 16px !important;
      background: var(--ot-subtle) !important;
      border-radius: 10px !important;
      border-inline-start: 2.5px solid var(--ot-line-strong) !important;
      list-style: none !important;
      direction: rtl !important;
      text-align: right !important;
      unicode-bidi: isolate !important;
      font-family: var(--ot-arabic) !important;
      font-size: var(--ot-font-size, 15px) !important;
      line-height: 1.92 !important;
      letter-spacing: 0 !important;
      font-synthesis: none !important;
      font-feature-settings: "ccmp" 1, "rlig" 1, "mark" 1, "mkmk" 1, "kern" 1 !important;
    }
    html body .to-user-message-card-content .ot-ibarah * {
      font-family: var(--ot-arabic) !important;
      font-size: inherit !important;
      line-height: inherit !important;
      font-synthesis: none !important;
    }
    html body .to-user-message-card-content a.ot-yt-link,
    html body .to-user-message-card-content .ot-ibarah a.ot-yt-link,
    html body .to-user-message-card-content.ot-dir-rtl a.ot-yt-link {
      direction: ltr !important;
      unicode-bidi: isolate !important;
      display: inline-block !important;
      font-family: var(--ot-sans) !important;
      font-size: calc(var(--ot-font-size, 15px) * 0.92) !important;
      line-height: 1.5 !important;
      color: var(--ot-ink) !important;
      text-decoration: underline !important;
      text-decoration-color: var(--ot-line-strong) !important;
      text-underline-offset: 3px !important;
      word-break: break-all !important;
    }
    html body .to-user-message-card-content .ot-ibarah::before,
    html body .to-user-message-card-content .ot-ibarah::after {
      content: none !important;
      display: none !important;
    }
    html body .to-user-message-card-content .ot-ibarah-trans {
      display: block !important;
      margin-top: 6px !important;
      margin-bottom: 12px !important;
      padding-inline: 2px !important;
      direction: ltr !important;
      text-align: left !important;
      unicode-bidi: isolate !important;
      font-family: var(--ot-sans) !important;
      font-size: var(--ot-font-size, 15px) !important;
      line-height: 1.7 !important;
      color: var(--ot-ink) !important;
    }
    html body .to-user-message-card-content .ot-ibarah-host {
      direction: ltr !important;
      text-align: left !important;
    }
    html body .to-user-message-card-content li.ot-ibarah-item,
    html body .to-user-message-card-content ul li.ot-ibarah-item,
    html body .to-user-message-card-content ol li.ot-ibarah-item {
      list-style: none !important;
      list-style-type: none !important;
    }
    html body .to-user-message-card-content li.ot-ibarah-item::before,
    html body .to-user-message-card-content li.ot-ibarah-item::marker {
      content: none !important;
      display: none !important;
    }

    /* Pastikan list di kartu LTR selalu rata kiri dengan bullet di kiri */
    html body .to-user-message-card-content.ot-dir-ltr ul,
    html body .to-user-message-card-content.ot-dir-ltr ol {
      direction: ltr !important;
      text-align: left !important;
    }
    html body .to-user-message-card-content.ot-dir-rtl ul,
    html body .to-user-message-card-content.ot-dir-rtl ol {
      direction: rtl !important;
      text-align: right !important;
    }
    /* Tabel: responsif penuh, arah selalu ikut kartu, tidak pernah terpotong meski huruf diperbesar. */
    html body .to-user-message-card-content table-element-view {
      display: block !important;
      width: 100% !important;
      max-width: 100% !important;
      overflow-x: auto !important;
      -webkit-overflow-scrolling: touch !important;
      margin: 18px 0 22px !important;
      border: 1px solid var(--ot-line) !important;
      border-radius: 16px !important;
      box-sizing: border-box !important;
      direction: inherit !important;
    }
    html body .to-user-message-card-content table {
      border-collapse: collapse !important;
      width: 100% !important;
      min-width: 0 !important;
      table-layout: auto !important;
      direction: inherit !important;
    }
    html body .to-user-message-card-content table[dir="rtl"],
    html body .to-user-message-card-content table[dir="rtl"] th,
    html body .to-user-message-card-content table[dir="rtl"] td,
    html body .to-user-message-card-content table[dir="rtl"] .paragraph.table-paragraph {
      direction: rtl !important;
      text-align: right !important;
    }
    html body .to-user-message-card-content th {
      text-align: start !important;
      padding: 10px 10px !important;
      background: var(--ot-th-bg, rgba(23,23,23,.06)) !important;
      border: none !important;
      border-bottom: 1px solid var(--ot-line) !important;
      vertical-align: middle !important;
      white-space: normal !important;
      min-width: 72px !important;
      overflow-wrap: break-word !important;
      word-break: break-word !important;
      max-width: 240px !important;
    }
    html body .to-user-message-card-content td {
      text-align: start !important;
      padding: 10px 10px !important;
      vertical-align: top !important;
      border: none !important;
      border-bottom: 1px solid var(--ot-line-soft) !important;
      white-space: normal !important;
      min-width: 72px !important;
      overflow-wrap: break-word !important;
      word-break: break-word !important;
      max-width: 260px !important;
    }
    html body .to-user-message-card-content tr:last-child td { border-bottom: 0 !important; }
    html body .to-user-message-card-content th + th,
    html body .to-user-message-card-content td + td { border-inline-start: 1px solid var(--ot-line-soft) !important; }
    html body .to-user-message-card-content table td,
    html body .to-user-message-card-content table td *,
    html body .to-user-message-card-content .paragraph.table-paragraph,
    html body .to-user-message-card-content .paragraph.table-paragraph * {
      margin: 0 !important;
      font-size: clamp(12px, calc(var(--ot-font-size, 15px) * 0.88), 24px) !important;
      line-height: 1.65 !important;
      text-transform: none !important;
      letter-spacing: 0 !important;
    }
    html body .to-user-message-card-content table th,
    html body .to-user-message-card-content table th *,
    html body .to-user-message-card-content th .paragraph.table-paragraph,
    html body .to-user-message-card-content th .paragraph.table-paragraph * {
      font-size: clamp(11px, calc(var(--ot-font-size, 15px) * 0.80), 21px) !important;
      font-weight: 600 !important;
      letter-spacing: .04em !important;
      color: var(--ot-muted) !important;
      line-height: 1.5 !important;
    }

    /* Rujukan di dalam jawaban. */
    html body [class*="citation-marker" i],
    html body [class*="citation-button" i] {
      background: var(--ot-subtle) !important;
      color: var(--ot-muted) !important;
      border: .8px solid var(--ot-line) !important;
      border-radius: 999px !important;
      font-family: var(--ot-sans) !important;
    }

    /* ── Tahap berpikir: lengkung bersarang menyala bergantian ── */
    html body .thinking-chain__static-icon,
    html body .thinking-chain__lottie-icon { display: none !important; }
    html body .thinking-chain { margin-block-end: 10px !important; }
    html body .thinking-chain__header {
      gap: 8px !important;
      padding: 2px 0 !important;
      border-radius: 8px !important;
    }
    html body .thinking-chain__header:hover { background: transparent !important; }
    html body .thinking-chain__header::before {
      content: "";
      flex: none;
      width: 20px;
      height: 20px;
      background: var(--ot-muted);
      -webkit-mask: var(--ot-arch-sprite) 100% 0 / 400% 100% no-repeat;
      mask: var(--ot-arch-sprite) 100% 0 / 400% 100% no-repeat;
    }
    html body .thinking-chain.ot-thinking .thinking-chain__header::before {
      background: var(--ot-ink);
      animation: ot-arch-echo 1.5s steps(1, end) infinite;
    }
    @keyframes ot-arch-echo {
      0% { -webkit-mask-position: 0 0; mask-position: 0 0; }
      33.33% { -webkit-mask-position: 33.333% 0; mask-position: 33.333% 0; }
      66.66% { -webkit-mask-position: 66.667% 0; mask-position: 66.667% 0; }
      100% { -webkit-mask-position: 0 0; mask-position: 0 0; }
    }
    html body .thinking-chain__title {
      font-size: 0 !important;
      margin-inline-start: 0 !important;
      background: none !important;
      -webkit-text-fill-color: currentColor !important;
      animation: none !important;
    }
    html body .thinking-chain__title::after {
      content: var(--ot-label-thought, "Proses berpikir");
      font-family: var(--ot-sans);
      font-size: 13px;
      font-weight: 400;
      letter-spacing: .01em;
      color: var(--ot-muted);
    }
    html body .thinking-chain__title.is-loading::after {
      content: var(--ot-label-thinking, "Berpikir…");
      font-style: italic;
      color: var(--ot-ink);
    }
    html body .thinking-chain__expand-btn { opacity: .5 !important; transform: scale(.8); }

    /* ── Elemen khas Google yang tidak perlu ── */
    html body .date-separator,
    html body .selected-num-container,
    html body .chat-panel-top-fade,
    html body .chat-panel-bottom-fade,
    html body a[href*="one.google.com" i],
    html body a[href*="workspace.google.com" i],
    html body [class*="upgrade-button" i],
    html body [class*="upsell-button" i],
    html body .ot-hide-upgrade {
      display: none !important;
      visibility: hidden !important;
      pointer-events: none !important;
      width: 0 !important;
      height: 0 !important;
      margin: 0 !important;
      padding: 0 !important;
      overflow: hidden !important;
    }

    /* Banner batas kuota harian dari Google: sesuaikan monokrom OpenTurath dan hilangkan tombol upgrade.
       Begitu kartu native Flutter aktif (html.ot-flutter-limit-active), sembunyikan banner & kolom jeda Google. */
    html body .ot-limit-banner {
      background: var(--ot-surface) !important;
      background-color: var(--ot-surface) !important;
      border: 1px solid var(--ot-line) !important;
      border-radius: 16px !important;
      box-shadow: none !important;
      color: var(--ot-ink) !important;
      font-family: var(--ot-sans) !important;
      font-size: 13.5px !important;
      line-height: 1.6 !important;
      padding: 14px 16px !important;
      max-width: 720px !important;
      margin: 8px auto !important;
    }
    html body .ot-limit-banner * {
      color: var(--ot-ink) !important;
      font-family: var(--ot-sans) !important;
    }
    html body .ot-limit-banner button,
    html body .ot-limit-banner a {
      display: none !important;
      pointer-events: none !important;
    }
    html.ot-flutter-limit-active body .ot-limit-banner,
    html.ot-flutter-limit-active body omnibar,
    html.ot-flutter-limit-active body .ot-chat-composer-path {
      display: none !important;
      visibility: hidden !important;
      pointer-events: none !important;
    }
    html.ot-flutter-limit-active body .ot-chat-transcript,
    html.ot-flutter-limit-active body .chat-panel-content,
    html.ot-flutter-limit-active body .conversation-container {
      padding-bottom: 148px !important;
    }

    /* ── Kolom tanya: kapsul permukaan seperti chat native ── */
    html body .input-group {
      background: var(--ot-surface) !important;
      border: 1.2px solid var(--ot-line) !important;
      border-radius: 24px !important;
      box-shadow: 0 4px 18px var(--ot-shadow) !important;
      padding-block: 6px !important;
      padding-inline: 14px !important;
    }
    html body .input-group:focus-within {
      border-color: var(--ot-focus-border) !important;
      outline: none !important;
    }
    html body .query-box-input {
      font-family: var(--ot-sans) !important;
      font-size: 14px !important;
      color: var(--ot-ink) !important;
      caret-color: var(--ot-ink) !important;
    }
    /* Tombol kirim: lingkaran obsidian dengan panah lengkung (ciri khas arch OpenTurath).
       Ikon ligatur Google disembunyikan. Saat jawaban disusun tombol yang sama menjadi
       tombol berhenti (kotak membulat); kliknya dicegat dan memakai dialog OpenTurath. */
    html body .submit-button.nb-button-type-filled button {
      position: relative !important;
      background: var(--ot-ink) !important;
      color: transparent !important;
      border-radius: 999px !important;
      transition: background-color .25s ease, transform .2s cubic-bezier(.22,.61,.36,1) !important;
    }
    html body .submit-button.nb-button-type-filled button mat-icon,
    html body .submit-button.nb-button-type-filled button .mat-icon {
      font-size: 0 !important; width: 0 !important; height: 0 !important;
      overflow: hidden !important; opacity: 0 !important;
    }
    html body .submit-button.nb-button-type-filled button::after {
      content: "";
      width: 20px;
      height: 20px;
      background: var(--ot-on-ink);
      -webkit-mask: var(--ot-send-icon) center / contain no-repeat;
      mask: var(--ot-send-icon) center / contain no-repeat;
    }
    html body .submit-button.nb-button-type-filled button:active { transform: scale(.92) !important; }
    html body .submit-button.nb-button-disabled button {
      background: var(--ot-subtle) !important;
      box-shadow: inset 0 0 0 .8px var(--ot-line) !important;
    }
    html body .submit-button.nb-button-disabled button::after { background: var(--ot-faint); }
    /* Saat jawaban sedang disusun: panah diganti kotak berhenti membulat. */
    html body.ot-generating .submit-button.nb-button-type-filled button::after,
    html body.ot-generating .submit-button.nb-button-disabled button::after {
      width: 12px;
      height: 12px;
      border-radius: 3.5px;
      background: var(--ot-on-ink);
      -webkit-mask: none;
      mask: none;
    }
    html body.ot-generating .submit-button button {
      background: var(--ot-ink) !important;
      box-shadow: none !important;
      cursor: pointer !important;
    }
    /* Selagi konfirmasi berhenti diteruskan ke halaman, dialog Google tidak boleh terlihat. */
    html.ot-stopping .cdk-overlay-container { opacity: 0 !important; pointer-events: none !important; }

    /* Tombol turun ke bawah: kapsul bulat dengan panah gambar sendiri (ikon font Google tidak dipakai). */
    html body .jump-to-bottom-container,
    html body .jump-to-bottom-button-container { margin-bottom: 10px !important; }
    html body .jump-to-bottom-button {
      width: 36px !important;
      height: 36px !important;
      min-width: 0 !important;
      padding: 0 !important;
      border-radius: 999px !important;
      background: var(--ot-surface) !important;
      color: var(--ot-ink) !important;
      border: .8px solid var(--ot-line) !important;
      box-shadow: 0 4px 18px var(--ot-shadow) !important;
      display: inline-flex !important;
      align-items: center !important;
      justify-content: center !important;
    }
    html body .jump-to-bottom-button mat-icon,
    html body .jump-to-bottom-button .mat-icon,
    html body .jump-to-bottom-button .mdc-button__label {
      font-size: 0 !important;
      width: 0 !important;
      height: 0 !important;
      overflow: hidden !important;
      opacity: 0 !important;
    }
    html body .jump-to-bottom-button::after {
      content: "";
      width: 8px;
      height: 8px;
      border-right: 1.8px solid var(--ot-ink);
      border-bottom: 1.8px solid var(--ot-ink);
      transform: translateY(-2px) rotate(45deg);
    }

    /* Dasar kolom tanya: rata lurus di bawah transkrip, seperti bilah input chat native. */
    /* Tanpa kotak: pembungkus kolom tanya transparan, tanpa garis, bayangan, atau sudut,
       sehingga hanya kapsul input yang terlihat di atas halaman. */
    html body .ot-chat-composer-path,
    html body omnibar {
      background: transparent !important;
      background-color: transparent !important;
      border: 0 !important;
      border-top: 0 !important;
      border-radius: 0 !important;
      box-shadow: none !important;
      outline: 0 !important;
    }
    html body omnibar {
      display: block !important;
      padding-top: 10px !important;
    }
    html body .ot-chat-composer-path::before,
    html body .ot-chat-composer-path::after,
    html body omnibar::before,
    html body omnibar::after { content: none !important; display: none !important; }
    html body .ot-chat-composer { margin-bottom: 4px !important; }

    /* Catatan kaki: menggantikan teks Google. */
    html body omnibar .disclaimer {
      display: block !important;
      visibility: visible !important;
      height: auto !important;
      min-height: 0 !important;
      max-height: none !important;
      opacity: 1 !important;
      overflow: visible !important;
      margin: 0 !important;
      padding: 6px 16px max(10px, env(safe-area-inset-bottom, 0px)) !important;
      font-size: 0 !important;
      text-align: center !important;
      pointer-events: none !important;
    }
    html body omnibar .disclaimer::after {
      content: var(--ot-label-disclaimer, "");
      font-family: var(--ot-sans);
      font-size: 11px;
      font-weight: 400;
      line-height: 1.4;
      color: var(--ot-faint);
    }

    /* Tombol salin minimalis (hanya ikon) di ujung setiap jawaban selesai. */
    html body .ot-answer-actions { display: flex !important; margin-top: 6px !important; }
    html body .ot-copy-answer {
      display: inline-flex !important;
      align-items: center !important;
      justify-content: center !important;
      width: 32px !important;
      height: 32px !important;
      padding: 0 !important;
      border-radius: 999px !important;
      color: var(--ot-muted) !important;
      cursor: pointer !important;
      user-select: none !important;
      -webkit-user-select: none !important;
      transition: background-color 140ms ease, color 140ms ease !important;
    }
    html body .ot-copy-answer:hover,
    html body .ot-copy-answer:focus-visible { background: var(--ot-subtle) !important; color: var(--ot-ink) !important; outline: none !important; }
    html body .ot-copy-answer::before {
      content: "";
      width: 16px;
      height: 16px;
      background: currentColor;
      -webkit-mask: var(--ot-copy-icon) center / contain no-repeat;
      mask: var(--ot-copy-icon) center / contain no-repeat;
    }
    html body .ot-copy-answer.ot-copied {
      color: var(--ot-ink) !important;
    }
    html body .ot-copy-answer.ot-copied::before {
      -webkit-mask: var(--ot-check-icon) center / contain no-repeat;
      mask: var(--ot-check-icon) center / contain no-repeat;
    }

    /* ── Dialog dan menu Google yang sesekali tampil ── */
    html body .mat-mdc-dialog-surface {
      background: var(--ot-surface) !important;
      border-radius: 28px !important;
      box-shadow: 0 8px 32px var(--ot-shadow) !important;
    }
    html body .configure-user-settings-container .header-title { font-weight: 600 !important; }
    /* Tombol dialog Google (mis. "Stop generating?") hitam, hanya warna: perilaku tidak disentuh. */
    html body mat-dialog-container .mat-mdc-unelevated-button,
    html body mat-dialog-container .mat-mdc-raised-button,
    html body .mat-mdc-dialog-surface .mat-mdc-unelevated-button,
    html body .mat-mdc-dialog-surface .mat-mdc-raised-button {
      --mdc-filled-button-container-color: var(--ot-ink) !important;
      --mdc-filled-button-label-text-color: var(--ot-on-ink) !important;
      --mat-button-filled-container-color: var(--ot-ink) !important;
      --mat-button-filled-label-text-color: var(--ot-on-ink) !important;
      background-color: var(--ot-ink) !important;
      color: var(--ot-on-ink) !important;
      border-radius: 999px !important;
    }
    html body mat-dialog-container .mat-mdc-button,
    html body .mat-mdc-dialog-surface .mat-mdc-button {
      --mdc-text-button-label-text-color: var(--ot-ink) !important;
      --mat-button-text-label-text-color: var(--ot-ink) !important;
      color: var(--ot-ink) !important;
    }
    html body .configure-user-settings-container .submit-button {
      background: var(--ot-ink) !important;
      color: var(--ot-on-ink) !important;
      border-radius: 999px !important;
    }

    /* Pergantian tema dan bahasa: pudar halus (View Transitions bila didukung, transisi warna bila tidak). */
    ::view-transition-old(root), ::view-transition-new(root) {
      animation-duration: 420ms !important;
      animation-timing-function: cubic-bezier(.22,.61,.36,1) !important;
    }
    html.ot-theme-fade, html.ot-theme-fade body,
    html.ot-theme-fade body *:not(img):not(video):not(canvas):not(svg):not(svg *) {
      transition: background-color .45s cubic-bezier(.22,.61,.36,1), color .45s cubic-bezier(.22,.61,.36,1),
        border-color .45s cubic-bezier(.22,.61,.36,1), fill .45s ease, stroke .45s ease, box-shadow .45s ease !important;
    }

    /* Saat OpenTurath mengganti bahasa lewat lembar native, dialog Google tidak boleh terlihat. */
    html.ot-opening-language .cdk-overlay-container { opacity: 0 !important; pointer-events: none !important; }
  `;

  // Hitung HANYA huruf dasar Arab (tanpa harakat/tashkeel) agar nash berharakat tidak menggelembungkan rasio Arab kartu.
  const AR = /[\u0621-\u063A\u0641-\u064A\u0671-\u06D3]/g;
  const LAT = /[A-Za-z]/g;

  function toggle(el, name, on) {
    if (el.classList.contains(name) !== on) el.classList.toggle(name, on);
  }

  /* Menandai bagian jawaban lewat kelas saja; teks tidak diubah. */
  function tagAnswers() {
    document.querySelectorAll('.thinking-chain').forEach(chain => {
      toggle(chain, 'ot-thinking', !!chain.querySelector('.is-loading'));
    });
    if (document.body) {
      const stopLabeled = [...document.querySelectorAll('.submit-button button, app-chat-input button, .chat-input-container button')]
        .some(b => ((window.__otIsStopButton && window.__otIsStopButton(b)) || /stop|hentikan|berhenti|إيقاف/i.test(b.getAttribute('aria-label') || '')) && b.offsetParent !== null);
      toggle(document.body, 'ot-generating', !!document.querySelector('.thinking-chain.ot-thinking') || stopLabeled);
    }
    document.querySelectorAll('.to-user-container').forEach(box => {
      const done = !!box.querySelector('chat-actions, .chat-actions');
      let row = box.querySelector(':scope > .ot-answer-actions');
      if (done && !row) {
        row = document.createElement('div');
        row.className = 'ot-answer-actions';
        const btn = document.createElement('div');
        btn.className = 'ot-copy-answer';
        btn.setAttribute('role', 'button');
        btn.setAttribute('tabindex', '0');
        btn.setAttribute('data-ot-label', LABELS[lang()].copy);
        btn.setAttribute('title', LABELS[lang()].copy);
        btn.addEventListener('ot-copy-result', event => {
          btn.__otCopied = event.detail === true;
          btn.__otCopyFailed = event.detail !== true;
          toggle(btn, 'ot-copied', btn.__otCopied);
          const tip = btn.__otCopied ? LABELS[lang()].copied : LABELS[lang()].copyFailed;
          btn.setAttribute('data-ot-label', tip);
          btn.setAttribute('title', tip);
          clearTimeout(btn.__otTimer);
          btn.__otTimer = setTimeout(() => {
            btn.__otCopied = false;
            btn.__otCopyFailed = false;
            toggle(btn, 'ot-copied', false);
            btn.setAttribute('data-ot-label', LABELS[lang()].copy);
            btn.setAttribute('title', LABELS[lang()].copy);
          }, 1800);
        });
        btn.addEventListener('keydown', e => {
          if (e.key === 'Enter' || e.key === ' ') { e.preventDefault(); btn.click(); }
        });
        row.appendChild(btn);
        box.appendChild(row);
      } else if (!done && row) {
        row.remove();
      }
      const btn = box.querySelector(':scope > .ot-answer-actions .ot-copy-answer');
      if (btn && !btn.__otCopied && !btn.__otCopyFailed) {
        const want = LABELS[lang()].copy;
        if (btn.getAttribute('title') !== want) {
          btn.setAttribute('data-ot-label', want);
          btn.setAttribute('title', want);
        }
      }
    });

    // 1. Deteksi bahasa utama kartu (LTR vs RTL) yang kebal harakat, URL YouTube berspasi,
    //    ID video, label Mode, dan kutipan ibarah panjang.
    const AR_WORD = /[\u0621-\u063A\u0641-\u064A\u0671-\u06D3]{2,}/g;
    const LAT_WORD = /[A-Za-z]{2,}/g;
    const LATIN_PROSE_HINT = /\b(artinya|arti\/intisari|intisari|terjemahan|kesimpulan|penjelasan|dalil|rujukan|ibarah|jawaban|mazhab|hukumnya|berikut|conclusion|meaning|translation|summary)\b/i;
    const ASKED_ARABIC = /(?:bahasa\s+arab|in\s+arabic|بالعربية|باللغة\s+العربية)/i;
    const QUOTED_ARABIC_ANY = /(?:«[^»]*[\u0621-\u064A]{3,}[^»]*»|﴿[^﴾]*[\u0621-\u064A]{3,}[^﴾]*﴾|["“][^"”]*[\u0621-\u064A]{8,}[^"”]*["”])/g;
    const STARTS_QUOTED_ARABIC = /^(?:(?:[-–•]|[0-9٠-٩]+[\.\-\)]|[أ-ي][\.\-\)])\s*)?(?:«([^»]+)»|﴿([^﴾]+)﴾|["“]([^"”]+)["”])/;
    const TRANS_PREFIX = /^\s*(?:Arti\s*\/\s*Intisari|Artinya|Arti|Intisari|Terjemahan|Terjemah|Makna|Maksud|Meaning|Translation)\s*[:：]/i;
    const TRANS_INLINE = /(?:\n|\s+)(?=(?:Arti\s*\/\s*Intisari|Artinya|Arti|Intisari|Terjemahan|Terjemah|Makna|Maksud|Meaning|Translation)\s*[:：])/i;
    const IBARAH_META_LINE = /^\s*(?:(?:محاضرة|المحاضرة|درس|الدرس|معر[ّ]?ف\s+الفيديو|الرابط|رابط\s+الفيديو|المصدر|المرجع|الكتاب|الجزء|الصفحة|القناة|الشيخ|المتحدث|فيديو)\s*[:：]|\([^)]*[\u0621-\u064A][^)]*\)\s*$)/;
    const VIDEO_ID_META_RE = /معر[ّ]?ف\s+الفيديو\s*[:：]\s*[A-Za-z0-9_-]{6,}/g;
    const MODE_LINE_RE = /^\s*[▸▶►▷]?\s*Mode\s*:\s*.+$/gim;
    const GENERIC_URL_RE = /https?:\/\/\S+/gi;
    const YT_FALLBACK_RE = /(^|[^\w./@-])((?:https?[ \t\u00A0\u200B-\u200F\uFEFF]*:[ \t\u00A0\u200B-\u200F\uFEFF]*\/[ \t\u00A0\u200B-\u200F\uFEFF]*\/[ \t\u00A0\u200B-\u200F\uFEFF]*)?(?:(?:(?:www|m|music)[ \t\u00A0\u200B-\u200F\uFEFF]*\.[ \t\u00A0\u200B-\u200F\uFEFF]*)?youtube[ \t\u00A0\u200B-\u200F\uFEFF]*\.[ \t\u00A0\u200B-\u200F\uFEFF]*com|youtu[ \t\u00A0\u200B-\u200F\uFEFF]*\.[ \t\u00A0\u200B-\u200F\uFEFF]*be)(?:[ \t\u00A0\u200B-\u200F\uFEFF]*\/[ \t\u00A0\u200B-\u200F\uFEFF]*[A-Za-z0-9_~%!$&'*+,;=:@.?#\-]*)+)/gi;
    const YT_HOSTS = new Set(['youtu.be', 'youtube.com', 'www.youtube.com', 'm.youtube.com', 'music.youtube.com']);

    function stripNoiseForLangDetect(txt) {
      return (txt || '')
        .replace(YT_FALLBACK_RE, '$1 ')
        .replace(GENERIC_URL_RE, ' ')
        .replace(VIDEO_ID_META_RE, ' ')
        .replace(MODE_LINE_RE, ' ');
    }

    function pairedQuestionCard(answerCard) {
      const pair = answerCard.closest('.chat-message-pair, chat-turn, app-chat-turn');
      if (pair) {
        const q = pair.querySelector('.from-user-message-card-content');
        if (q) return q;
      }
      const all = [...document.querySelectorAll('.from-user-message-card-content, .to-user-message-card-content')];
      const idx = all.indexOf(answerCard);
      for (let i = idx - 1; i >= 0; i--) {
        if (all[i].classList.contains('from-user-message-card-content')) return all[i];
      }
      return null;
    }

    document.querySelectorAll('.from-user-message-card-content, .to-user-message-card-content').forEach(card => {
      const isAnswer = card.classList.contains('to-user-message-card-content');
      let cTxt;
      if (isAnswer && card.querySelector('thinking-chain-view, .thinking-chain')) {
        const clone = card.cloneNode(true);
        clone.querySelectorAll('thinking-chain-view, .thinking-chain').forEach(n => n.remove());
        cTxt = clone.textContent || '';
      } else {
        cTxt = card.textContent || '';
      }
      if (card.__otDirLen === cTxt.length) return;
      card.__otDirLen = cTxt.length;
      const cleanedTxt = stripNoiseForLangDetect(cTxt);
      const proseTxt = isAnswer
        ? cleanedTxt.replace(QUOTED_ARABIC_ANY, ' ').replace(/\([^)]*[\u0621-\u064A][^)]*\)/g, ' ')
        : cleanedTxt;
      const arWords = (proseTxt.match(AR_WORD) || []).length;
      const latWords = (proseTxt.match(LAT_WORD) || []).length;
      const totalWords = arWords + latWords;
      if (totalWords === 0) return;
      const arWordRatio = arWords / totalWords;
      let isCardRtl;
      if (isAnswer) {
        const strongArabicProse = arWords >= 18 && arWordRatio >= 0.78;
        if (strongArabicProse) {
          isCardRtl = true;
        } else {
          const hasLatinHint = LATIN_PROSE_HINT.test(proseTxt) && latWords >= 2;
          const strongLatinProse = latWords >= 12 && (latWords / totalWords) >= 0.30;
          const qCard = pairedQuestionCard(card);
          const qTxt = qCard ? (qCard.textContent || '') : '';
          const pairedLtrQuestion = !!(qCard && qCard.__otIsRtl === false && !ASKED_ARABIC.test(qTxt));
          const shortLtrLead = pairedLtrQuestion && latWords >= 2 && arWords < 14;
          isCardRtl = !hasLatinHint && !strongLatinProse && !shortLtrLead && arWords >= 6 && arWordRatio >= 0.72;
        }
      } else {
        isCardRtl = arWords >= 2 && arWordRatio >= 0.55;
      }
      card.__otIsRtl = isCardRtl;
      card.setAttribute('dir', isCardRtl ? 'rtl' : 'ltr');
      toggle(card, 'ot-dir-rtl', isCardRtl);
      toggle(card, 'ot-dir-ltr', !isCardRtl);
    });

    // 2. Pastikan arah setiap sel tabel (th/td) mengikuti isi selnya sendiri agar tidak pernah terbalik
    document.querySelectorAll('.to-user-message-card-content th, .to-user-message-card-content td').forEach(cell => {
      const t = (cell.textContent || '').trim();
      if (cell.__otCellLen === t.length) return;
      cell.__otCellLen = t.length;
      const arW = (t.match(AR_WORD) || []).length;
      const latW = (t.match(LAT_WORD) || []).length;
      const cellRtl = arW > 0 && arW > latW * 1.5;
      cell.setAttribute('dir', cellRtl ? 'rtl' : 'ltr');
    });

    // Pemindai kedalaman kutipan Arab: akurat walau ada tanda kutip bersarang «... «...» ...» maupun ﴿...﴾.
    function countQuotedArabicChars(str) {
      if (!str) return 0;
      let quoted = '';
      let gDepth = 0;
      let qDepth = 0;
      let inDbl = false;
      for (let i = 0; i < str.length; i++) {
        const ch = str[i];
        if (ch === '«') { gDepth++; continue; }
        if (ch === '»') { if (gDepth > 0) gDepth--; continue; }
        if (ch === '﴿') { qDepth++; continue; }
        if (ch === '﴾') { if (qDepth > 0) qDepth--; continue; }
        if (gDepth === 0 && qDepth === 0 && (ch === '"' || ch === '“' || ch === '”')) {
          if (ch === '“') { inDbl = true; continue; }
          if (ch === '”') { inDbl = false; continue; }
          inDbl = !inDbl;
          continue;
        }
        if (gDepth > 0 || qDepth > 0 || inDbl) quoted += ch;
      }
      return (quoted.match(AR) || []).length;
    }

    // Pisahkan atribusi/metadata sumber di akhir kutipan (baik baris baru maupun sebaris setelah »/﴾),
    // mis. "محاضرة: ... معرف الفيديو: ... الرابط: https://..." atau "(مغني المحتاج ج ١، ص ٤٧٨)" atau "[النحل: ٤٣]".
    const INLINE_TRAILING_ATTR = /^[\s.\-–—،؛:]*((?:محاضرة|المحاضرة|درس|الدرس|معر[ّ]?ف\s+الفيديو|الرابط|رابط\s+الفيديو|المصدر|المرجع|الكتاب|الجزء|الصفحة|القناة|الشيخ|المتحدث|فيديو)\s*[:：]|[\(\[][^\)\]]*[\)\]])/;
    function stripTrailingArabicAttribution(str) {
      const cleaned = stripNoiseForLangDetect(str || '');
      const bodyLines = cleaned.split('\n').filter(line => !IBARAH_META_LINE.test(line.trim()));
      let body = bodyLines.join(' ').trim();
      const lastClose = Math.max(body.lastIndexOf('»'), body.lastIndexOf('﴾'), body.lastIndexOf('”'), body.lastIndexOf('"'));
      if (lastClose > 0 && lastClose < body.length - 1) {
        const tail = body.slice(lastClose + 1).trim();
        if (!tail || INLINE_TRAILING_ATTR.test(tail) || (tail.match(AR) || []).length <= 4) {
          body = body.slice(0, lastClose + 1).trim();
        }
      }
      body = body.replace(/(?:\([^)]*[\u0621-\u064A][^)]*\)|\[[^\]]*[\u0621-\u064A][^\]]*\])[\s.]*$/g, '').trim();
      return body;
    }

    function isIbarahSegment(txt) {
      const trimmed = (txt || '').trim();
      if (!trimmed || TRANS_PREFIX.test(trimmed)) return false;
      // Kutipan Arab eksplisit di awal baris (termasuk bernomor ٦. «...» dan bersarang «... «...» ...») selalu ibarah
      if (/^(?:(?:[-–•]|[0-9٠-٩]+[\.\-\)]|[أ-ي][\.\-\)])\s*)?[«﴿"“]/.test(trimmed)) {
        const quotedAr = countQuotedArabicChars(trimmed);
        const bodyNoNoise = stripTrailingArabicAttribution(trimmed);
        const la = (bodyNoNoise.match(LAT) || []).length;
        if (quotedAr >= 10 && quotedAr > la * 2) return true;
      }
      const cleaned = stripNoiseForLangDetect(trimmed);
      const ar = (cleaned.match(AR) || []).length;
      const la = (cleaned.match(LAT) || []).length;
      const total = ar + la;
      const arRatio = total > 0 ? ar / total : 0;
      const hasExplicitQuoteDelims = /[«»﴿﴾]/.test(trimmed);
      const looksLikeHeading = trimmed.length < 24 || (trimmed.length < 60 && /^[أ-ي0-9١-٩]+[\.\-\)]\s+/.test(trimmed) && !hasExplicitQuoteDelims);
      const hasQuoteMarks = (hasExplicitQuoteDelims || /["“][^"”]*[\u0621-\u064A]{10,}[^"”]*["”]/.test(trimmed)) && ar >= 12 && arRatio >= 0.55;
      const isSubstantialArabic = !looksLikeHeading && ar >= 24 && arRatio >= 0.70;
      return hasQuoteMarks || isSubstantialArabic;
    }

    // Di kartu full-Arab, hanya kutipan nash/matan utuh yang berdiri sendiri (blockquote atau >=72% isi Arab diapit kutipan
    // setelah membuang atribusi sumber sebaris seperti محاضرة / معرف الفيديو / الرابط / (اسم الكتاب))
    // yang diberi kotak .ot-ibarah — prosa Arab yang sekadar menyebut «judul kitab» tetap polos mengalir.
    function isStandaloneArabicQuote(el, trimmed) {
      if (!trimmed) return false;
      if (el.tagName === 'BLOCKQUOTE' || !!el.closest('blockquote')) return true;
      const body = stripTrailingArabicAttribution(trimmed);
      if (!body) return false;
      const bodyAr = (body.match(AR) || []).length;
      if (bodyAr < 16) return false;
      const quotedAr = countQuotedArabicChars(body);
      return quotedAr >= 16 && (quotedAr / bodyAr) >= 0.72;
    }

    function isTransparentSpan(node) {
      if (!node || node.nodeType !== 1 || node.tagName !== 'SPAN') return false;
      if (node.getAttribute('role') || node.getAttribute('aria-label')) return false;
      const cls = typeof node.className === 'string' ? node.className : '';
      if (/citation|mat-icon|mdc-button|ot-yt-link|ot-ibarah/i.test(cls)) return false;
      if (node.querySelector('button, [role="button"], [class*="citation" i], mat-icon, table, ul, ol')) return false;
      return true;
    }

    function flattenInlineNodes(root) {
      const out = [];
      for (const child of Array.from(root.childNodes)) {
        if (isTransparentSpan(child)) {
          out.push(...flattenInlineNodes(child));
        } else {
          out.push(child);
        }
      }
      return out;
    }

    // 3. Pemisah segmen universal untuk blok gabungan:
    //    - Pengantar LTR ("Teks penjelasan...:") + Ibarah Arab + Metadata Arab (محاضرة / معرف الفيديو / الرابط)
    //    - Ibarah Arab (termasuk bernomor ٦. «...») + Arti/Intisari / Artinya (prosa LTR)
    //    Hanya dijalankan pada jawaban yang sudah selesai streaming (done) agar tidak mengganggu Angular.
    function splitBlockSegments(el) {
      if (el.dataset.otSplit === '1' || el.querySelector('.ot-ibarah, .ot-ibarah-trans, ul, ol, table')) return false;
      const rawNodes = flattenInlineNodes(el);
      if (!rawNodes.length) return false;

      const segments = [];
      let current = [];
      const pushCurrent = () => {
        const txt = current.map(n => n.textContent || '').join('').trim();
        if (txt) segments.push({ nodes: current, text: txt });
        current = [];
      };
      const pushTextWithSplits = textVal => {
        if (!textVal) return;
        const lines = textVal.split(/\r?\n/);
        for (let i = 0; i < lines.length; i++) {
          if (i > 0) pushCurrent();
          let part = lines[i];
          if (!part) continue;
          // Pisahkan bila ada pengantar Latin berakhiran ':' diikuti langsung kutipan Arab « / ﴿ pada baris yang sama (tanpa lookbehind agar kompatibel WebKit < 16.4)
          const leadMatch = /[:：]\s*(?=(?:(?:[0-9٠-٩]+[\.\-\)]\s*)?[«﴿]))/.exec(part);
          const leadQuoteIdx = leadMatch ? leadMatch.index + leadMatch[0].length : -1;
          if (leadQuoteIdx > 0) {
            const head = part.slice(0, leadQuoteIdx);
            const tail = part.slice(leadQuoteIdx);
            if ((head.match(LAT) || []).length >= 4 && (tail.match(AR) || []).length >= 8) {
              current.push(document.createTextNode(head));
              pushCurrent();
              part = tail;
            }
          }
          if (current.length > 0 && TRANS_PREFIX.test(part)) {
            pushCurrent();
            current.push(document.createTextNode(part));
            continue;
          }
          if (TRANS_INLINE.test(part)) {
            const m = TRANS_INLINE.exec(part);
            if (m && m.index > 0) {
              current.push(document.createTextNode(part.slice(0, m.index)));
              pushCurrent();
              current.push(document.createTextNode(part.slice(m.index)));
              continue;
            }
          }
          current.push(document.createTextNode(part));
        }
      };

      for (const n of rawNodes) {
        if (n.nodeType === 1 && n.tagName === 'BR') {
          pushCurrent();
          continue;
        }
        if (n.nodeType === 3) {
          pushTextWithSplits(n.textContent || '');
          continue;
        }
        const nTxt = n.textContent || '';
        if (current.length > 0 && TRANS_PREFIX.test(nTxt)) {
          pushCurrent();
          current.push(n);
          continue;
        }
        current.push(n);
      }
      pushCurrent();
      if (segments.length < 2) return false;

      const classified = segments.map(seg => ({
        ...seg,
        kind: isIbarahSegment(seg.text) ? 'ibarah' : 'prose',
      }));
      // Metadata Arab tepat di bawah kutipan ibarah (محاضرة / معرف الفيديو / الرابط / (كتاب...))
      // tetap menyatu di dalam kotak .ot-ibarah agar tidak terlempar keluar sebagai LTR.
      for (let i = 1; i < classified.length; i++) {
        if (classified[i].kind === 'prose' &&
            classified[i - 1].kind === 'ibarah' &&
            !TRANS_PREFIX.test(classified[i].text) &&
            IBARAH_META_LINE.test(classified[i].text)) {
          classified[i].kind = 'ibarah';
        }
      }

      const hasIbarah = classified.some(s => s.kind === 'ibarah');
      const hasProse = classified.some(s => s.kind === 'prose');
      if (!hasIbarah || !hasProse) return false;

      const groups = [];
      for (const seg of classified) {
        const last = groups[groups.length - 1];
        if (last && last.kind === seg.kind) {
          last.nodes.push(document.createElement('br'), ...seg.nodes);
        } else {
          groups.push({ kind: seg.kind, nodes: [...seg.nodes] });
        }
      }

      el.textContent = '';
      const isListItemHost = el.tagName === 'LI';
      for (let gi = 0; gi < groups.length; gi++) {
        const g = groups[gi];
        const useInlineLead = isListItemHost && gi === 0 && g.kind === 'prose';
        const wrap = document.createElement(useInlineLead ? 'span' : 'div');
        wrap.className = g.kind === 'ibarah'
          ? 'ot-ibarah'
          : (useInlineLead ? 'ot-ibarah-lead ot-ltr-block' : 'ot-ibarah-trans ot-ltr-block');
        wrap.setAttribute('dir', g.kind === 'ibarah' ? 'rtl' : 'ltr');
        for (const node of g.nodes) wrap.appendChild(node);
        el.appendChild(wrap);
      }
      el.dataset.otSplit = '1';
      el.setAttribute('dir', 'ltr');
      toggle(el, 'ot-ibarah-host', true);
      toggle(el, 'ot-ibarah', false);
      toggle(el, 'ot-rtl-block', false);
      toggle(el, 'ot-ltr-block', true);
      const item = el.closest('li');
      if (item && groups[0].kind === 'ibarah') toggle(item, 'ot-ibarah-item', true);
      return true;
    }

    // 4. Normalisasi cerdas tautan YouTube berspasi & pembungkus Google Redirect di DOM.
    //    Membersihkan `google.com/url?q=...` serta menghapus spasi sebelum/sesudah '/'
    //    (mis. "youtu.be / VAjMypi4X7c") agar selalu menjadi tautan YouTube utuh.
    function unwrapGoogleRedirectUrl(raw) {
      if (!raw) return raw;
      let current = String(raw).trim();
      for (let depth = 0; depth < 3; depth++) {
        try {
          const u = new URL(/^https?:\/\//i.test(current) ? current : 'https://' + current);
          const host = u.hostname.toLowerCase();
          const path = u.pathname.toLowerCase();
          if (!/^(www\.)?google\.[a-z.]{2,6}$/.test(host) || (path !== '/url' && path !== '/url/')) break;
          const target = (u.searchParams.get('q') || u.searchParams.get('url') || u.searchParams.get('u') || '').trim();
          if (!target || !/^https?:\/\//i.test(target)) break;
          current = target;
        } catch (_) {
          break;
        }
      }
      return current;
    }

    function parseYouTubeCandidate(raw) {
      const unwrapped = unwrapGoogleRedirectUrl(raw);
      if (typeof window.__otNormalizeYouTubeUrlCandidate === 'function') {
        return window.__otNormalizeYouTubeUrlCandidate(unwrapped);
      }
      if (!unwrapped) return null;
      let body = unwrapped;
      let trailing = '';
      while (body.length > 0 && /[.,;:!?)'"»”\]،؛]$/.test(body)) {
        trailing = body.slice(-1) + trailing;
        body = body.slice(0, -1);
      }
      const compact = body.replace(/[ \t\u00A0\u200B-\u200F\uFEFF]+/g, '');
      const withScheme = /^https?:\/\//i.test(compact) ? compact : 'https://' + compact;
      try {
        const parsed = new URL(withScheme);
        if (!YT_HOSTS.has(parsed.hostname.toLowerCase()) || !parsed.pathname || parsed.pathname === '/') return null;
        return { url: parsed.toString(), trailing };
      } catch (_) {
        return null;
      }
    }

    function makeYouTubeAnchor(url) {
      const a = document.createElement('a');
      a.className = 'ot-yt-link';
      a.setAttribute('dir', 'ltr');
      a.setAttribute('href', url);
      a.setAttribute('target', '_blank');
      a.setAttribute('rel', 'noopener noreferrer');
      a.textContent = url;
      return a;
    }

    function mergeBrokenYouTubeAnchors(blk) {
      blk.querySelectorAll('a').forEach(a => {
        const rawHref = (a.getAttribute('href') || '').trim();
        const absHref = rawHref.startsWith('/') ? (a.href || rawHref) : rawHref;
        const href = unwrapGoogleRedirectUrl(absHref);
        if (href && href !== rawHref) {
          a.setAttribute('href', href);
        }
        if (a.classList.contains('ot-yt-link') && href === rawHref) return;
        const aTxt = (a.textContent || '').trim();
        let isYtAnchor = false;
        try {
          const u = new URL(/^https?:\/\//i.test(href) ? href : 'https://' + href);
          isYtAnchor = YT_HOSTS.has(u.hostname.toLowerCase());
        } catch (_) {}
        if (!isYtAnchor && !/youtu\.?be|youtube\.com/i.test(aTxt)) return;

        // Jika tautan terputus di spasi sebelum '/' (mis. <a>youtu.be</a> diikuti " / VAjMypi4X7c")
        const next = a.nextSibling;
        if (next && (next.nodeType === 3 || isTransparentSpan(next))) {
          const nextTxt = next.textContent || '';
          const m = /^([ \t\u00A0\u200B-\u200F\uFEFF]*\/[ \t\u00A0\u200B-\u200F\uFEFF]*[A-Za-z0-9_~%!$&'*+,;=:@.?#\-]+(?:[ \t\u00A0\u200B-\u200F\uFEFF]*\/[ \t\u00A0\u200B-\u200F\uFEFF]*[A-Za-z0-9_~%!$&'*+,;=:@.?#\-]+)*)([\s\S]*)$/.exec(nextTxt);
          if (m) {
            const parsed = parseYouTubeCandidate(aTxt + m[1]);
            if (parsed) {
              const cleanA = makeYouTubeAnchor(parsed.url);
              const rest = parsed.trailing + (m[2] || '');
              a.replaceWith(cleanA);
              if (rest) {
                next.replaceWith(document.createTextNode(rest));
              } else {
                next.remove();
              }
              return;
            }
          }
        }
        // Tautan YouTube yang sudah utuh: pastikan bergaya .ot-yt-link LTR & buka eksternal
        if (isYtAnchor) {
          const parsed = parseYouTubeCandidate(href || aTxt);
          if (parsed) {
            a.classList.add('ot-yt-link');
            a.setAttribute('dir', 'ltr');
            a.setAttribute('href', parsed.url);
            a.setAttribute('target', '_blank');
            a.setAttribute('rel', 'noopener noreferrer');
          }
        }
      });
    }

    function mergeSplitPlainSpansForYouTube(blk) {
      // Gabungkan <span> polos berdampingan bila Angular memecah satu URL YouTube lintas node
      const children = Array.from(blk.childNodes);
      for (let i = 0; i < children.length; i++) {
        const cur = children[i];
        if (cur.nodeType === 3 || isTransparentSpan(cur)) {
          let j = i;
          let combined = '';
          while (j < children.length && (children[j].nodeType === 3 || isTransparentSpan(children[j]))) {
            combined += children[j].textContent || '';
            j++;
          }
          if (j - i > 1 && /youtu/i.test(combined)) {
            const re = new RegExp(YT_FALLBACK_RE.source, 'gi');
            if (re.test(combined)) {
              const merged = document.createTextNode(combined);
              blk.insertBefore(merged, children[i]);
              for (let k = i; k < j; k++) children[k].remove();
            }
          }
          i = j - 1;
        }
      }
    }

    function linkifyTextNodeYouTube(textNode) {
      const val = textNode.textContent || '';
      if (!/youtu/i.test(val)) return;
      const re = new RegExp((window.__otYouTubeSpacedRegex || YT_FALLBACK_RE).source, 'gi');
      let match;
      let lastIdx = 0;
      let changed = false;
      const frag = document.createDocumentFragment();
      while ((match = re.exec(val)) !== null) {
        const full = match[0];
        const prefix = match[1] || '';
        const rawUrl = match[2] || '';
        const parsed = parseYouTubeCandidate(rawUrl);
        if (!parsed) continue;
        const start = match.index;
        if (start > lastIdx) frag.appendChild(document.createTextNode(val.slice(lastIdx, start)));
        if (prefix) frag.appendChild(document.createTextNode(prefix));
        frag.appendChild(makeYouTubeAnchor(parsed.url));
        if (parsed.trailing) frag.appendChild(document.createTextNode(parsed.trailing));
        lastIdx = start + full.length;
        changed = true;
      }
      if (!changed) return;
      if (lastIdx < val.length) frag.appendChild(document.createTextNode(val.slice(lastIdx)));
      if (textNode.parentNode) textNode.parentNode.replaceChild(frag, textNode);
    }

    function linkifyYouTubeInCard(card) {
      if (!card) return;
      const blocks = card.querySelectorAll('.ot-ibarah, .ot-ibarah-trans, .paragraph:not(.ot-ibarah-host), p:not(.ot-ibarah-host), li:not(.ot-ibarah-host), blockquote, td, th');
      blocks.forEach(blk => {
        if (blk.closest('thinking-chain-view, .thinking-chain')) return;
        const txt = blk.textContent || '';
        if (!/youtu/i.test(txt)) return;
        if (blk.__otYtLen === txt.length) return;
        mergeBrokenYouTubeAnchors(blk);
        mergeSplitPlainSpansForYouTube(blk);
        const textNodes = [];
        const walk = node => {
          for (const ch of Array.from(node.childNodes)) {
            if (ch.nodeType === 3) {
              textNodes.push(ch);
            } else if (ch.nodeType === 1) {
              const tag = ch.tagName;
              if (tag === 'A' || tag === 'BUTTON' || tag === 'CODE' || tag === 'PRE' || tag === 'SCRIPT' || tag === 'STYLE') continue;
              walk(ch);
            }
          }
        };
        walk(blk);
        textNodes.forEach(linkifyTextNodeYouTube);
        blk.__otYtLen = (blk.textContent || '').length;
      });
    }

    // Tangani <li> yang memiliki teks ibarah langsung di awal lalu diikuti sub-list <ul>/<ol>
    function wrapLeadingIbarahInList(li) {
      if (li.dataset.otLeadWrapped === '1' || li.querySelector(':scope > .ot-ibarah, :scope > .paragraph, :scope > p')) return;
      const subList = li.querySelector(':scope > ul, :scope > ol');
      if (!subList) return;
      const leadNodes = [];
      for (const child of Array.from(li.childNodes)) {
        if (child === subList) break;
        leadNodes.push(child);
      }
      const leadText = leadNodes.map(n => n.textContent || '').join('').trim();
      if (!isIbarahSegment(leadText)) return;
      const wrap = document.createElement('div');
      wrap.className = 'ot-ibarah';
      wrap.setAttribute('dir', 'rtl');
      for (const node of leadNodes) wrap.appendChild(node);
      li.insertBefore(wrap, subList);
      li.dataset.otLeadWrapped = '1';
      toggle(li, 'ot-ibarah-item', true);
    }

    function processBlock(el, cardDone) {
      if (el.closest('.ot-ibarah, .ot-ibarah-trans')) return;
      const card = el.closest('.to-user-message-card-content');
      const isWholeArabicCard = !!(card && card.__otIsRtl);
      const text = el.textContent || '';
      const stateKey = text.length + ':' + (cardDone ? '1' : '0') + ':' + (isWholeArabicCard ? 'R' : 'L');
      if (el.__otStateKey === stateKey) return;
      el.__otStateKey = stateKey;

      const trimmed = text.trim();
      const cleaned = stripNoiseForLangDetect(trimmed);
      const ar = (cleaned.match(AR) || []).length;
      const la = (cleaned.match(LAT) || []).length;
      const total = ar + la;
      const arRatio = total > 0 ? ar / total : 0;
      const hasListChild = !!el.querySelector('ul, ol, li');
      const isTableCell = el.classList.contains('table-paragraph') || !!el.closest('table');

      if (!isWholeArabicCard) {
        if (el.dataset.otSplit === '1') {
          el.setAttribute('dir', 'ltr');
          return;
        }
        // Saat jawaban selesai streaming, pisahkan segmen gabungan (pengantar LTR + ibarah Arab + metadata / Artinya)
        if (cardDone && !hasListChild && !isTableCell && ar >= 10 && la >= 6 && splitBlockSegments(el)) {
          return;
        }
        const isBlockquoteArabic = (el.tagName === 'BLOCKQUOTE' || !!el.closest('blockquote')) && ar >= 10 && arRatio >= 0.55;
        const ibarah = !hasListChild && !isTableCell && (isBlockquoteArabic || isIbarahSegment(trimmed));
        const isArabicTableCell = isTableCell && (ar >= 3 && arRatio >= 0.5);
        const isArabicBlock = !hasListChild && ((!isTableCell && (ibarah || (ar >= 8 && arRatio >= 0.58))) || isArabicTableCell);

        el.setAttribute('dir', isArabicBlock ? 'rtl' : 'ltr');
        if (isTableCell) {
          el.style.textAlign = isArabicBlock ? 'right' : 'left';
          const tbl = el.closest('table');
          if (tbl && !tbl.dataset.otDirChecked) {
            tbl.dataset.otDirChecked = '1';
            const tTxt = (tbl.textContent || '').trim();
            const tAr = (tTxt.match(AR) || []).length;
            const tLa = (tTxt.match(LAT) || []).length;
            const tRtl = tAr >= 6 && (tAr + tLa > 0 ? tAr / (tAr + tLa) >= 0.5 : false);
            tbl.setAttribute('dir', tRtl ? 'rtl' : 'ltr');
            const tev = tbl.closest('table-element-view');
            if (tev) tev.setAttribute('dir', tRtl ? 'rtl' : 'ltr');
          }
        }
        toggle(el, 'ot-rtl-block', isArabicBlock && !ibarah);
        toggle(el, 'ot-ltr-block', !isArabicBlock);
        toggle(el, 'ot-ibarah', ibarah);
        const item = el.closest('li');
        if (item && ibarah) toggle(item, 'ot-ibarah-item', true);
      } else {
        el.setAttribute('dir', 'rtl');
        if (isTableCell) {
          el.style.textAlign = 'right';
          const tbl = el.closest('table');
          if (tbl) {
            tbl.setAttribute('dir', 'rtl');
            const tev = tbl.closest('table-element-view');
            if (tev) tev.setAttribute('dir', 'rtl');
          }
        }
        toggle(el, 'ot-rtl-block', false);
        toggle(el, 'ot-ltr-block', false);
        // Di kartu full-Arab, hanya kutipan nash/matan utuh berdiri sendiri yang diberi kotak .ot-ibarah
        const standaloneQuote = !hasListChild && !isTableCell && isStandaloneArabicQuote(el, trimmed);
        toggle(el, 'ot-ibarah', standaloneQuote);
        const item = el.closest('li');
        if (item) {
          if (standaloneQuote) {
            toggle(item, 'ot-ibarah-item', true);
          } else if (!item.querySelector('.ot-ibarah')) {
            toggle(item, 'ot-ibarah-item', false);
          }
        }
      }

      let section = false;
      const head = el.firstElementChild;
      if (!isWholeArabicCard && head && head.tagName === 'B' &&
          /^[A-Z]\.\s+[A-Z0-9 ,&'’\/()\-–]+$/.test((head.textContent || '').trim()) &&
          head.nextElementSibling && (head.nextElementSibling.textContent || '').trim() === ':') {
        section = true;
      }
      toggle(el, 'ot-section', section);
      if (section) {
        const gap = head.nextElementSibling.nextElementSibling;
        if (gap && (gap.textContent || '').trim() === '') toggle(gap, 'ot-gap', true);
      }

      const mode = /^\s*[▸▶►▷]?\s*Mode\s*:\s*(.+?)\s*$/i.exec(text);
      if (mode) {
        el.setAttribute('data-ot-mode', mode[1]);
        toggle(el, 'ot-mode', true);
      } else {
        toggle(el, 'ot-mode', false);
      }
    }

    document.querySelectorAll('.to-user-container').forEach(box => {
      const cardDone = !!box.querySelector('chat-actions, .chat-actions');
      const card = box.querySelector('.to-user-message-card-content');
      const isWholeArabicCard = !!(card && card.__otIsRtl);
      if (card && typeof card.__otIsRtl === 'boolean') {
        const listDir = isWholeArabicCard ? 'rtl' : 'ltr';
        card.querySelectorAll('ul, ol').forEach(list => {
          if (list.getAttribute('dir') !== listDir) list.setAttribute('dir', listDir);
        });
      }
      box.querySelectorAll('.to-user-message-card-content .paragraph, .to-user-message-card-content p, .to-user-message-card-content blockquote').forEach(el => processBlock(el, cardDone));
      box.querySelectorAll('.to-user-message-card-content li').forEach(li => {
        if (!li.querySelector('.paragraph, p, ul, ol')) {
          processBlock(li, cardDone);
        } else if (cardDone && !isWholeArabicCard) {
          wrapLeadingIbarahInList(li);
        }
      });
      if (cardDone && card) {
        linkifyYouTubeInCard(card);
      }
    });
  }

  function applyStyle() {
    try {
      let style = document.getElementById('ot-skin');
      if (!style) {
        style = document.createElement('style');
        style.id = 'ot-skin';
        (document.head || document.documentElement).appendChild(style);
      }
      if (style.textContent !== CSS) style.textContent = CSS;
      const L = LABELS[lang()];
      const root = document.documentElement;
      root.style.setProperty('--ot-label-disclaimer', JSON.stringify(L.disclaimer));
      if (!stageStart || !root.style.getPropertyValue('--ot-label-thinking')) root.style.setProperty('--ot-label-thinking', JSON.stringify(L.stages[0]));
      if (!window.__otCopyIcon) window.__otCopyIcon = copyIcon();
      root.style.setProperty('--ot-copy-icon', window.__otCopyIcon);
      if (!window.__otCheckIcon) window.__otCheckIcon = checkIcon();
      root.style.setProperty('--ot-check-icon', window.__otCheckIcon);
      if (!window.__otSendIcon) window.__otSendIcon = sendIcon();
      root.style.setProperty('--ot-send-icon', window.__otSendIcon);
      root.style.setProperty('--ot-label-thought', JSON.stringify(L.thought));
      root.style.setProperty('--ot-label-ibarah', JSON.stringify(L.ibarah));
      if (!window.__otArchSprite) window.__otArchSprite = archSprite();
      root.style.setProperty('--ot-arch-sprite', window.__otArchSprite);
    } catch (_) {}
  }

  /* Status memuat bergilir selama jawaban disusun: kata-katanya menggambarkan tahap kerja,
     dan berhenti di tahap terakhir sampai jawaban selesai. */
  let stageStart = 0;
  function updateStage() {
    try {
      if (window._otBackgroundPaused) return;
      const active = document.querySelector('.thinking-chain.ot-thinking');
      const stages = LABELS[lang()].stages;
      if (!active) { stageStart = 0; return; }
      if (!stageStart) stageStart = Date.now();
      const index = Math.min(Math.floor((Date.now() - stageStart) / 3200), stages.length - 1);
      document.documentElement.style.setProperty('--ot-label-thinking', JSON.stringify(stages[index]));
    } catch (_) {}
  }
  if (!window.__otStageTimer) window.__otStageTimer = setInterval(updateStage, 700);

  /* Semua perubahan tampilan besar (tema terang/gelap, ganti bahasa) dijalankan lewat sini
     agar berpindah dengan pudar halus. Memakai View Transitions bila tersedia; bila tidak,
     memakai transisi warna CSS sementara. Menghormati prefers-reduced-motion. */
  window.otRun = function (fn) {
    const root = document.documentElement;
    const reduce = !!(window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches);
    if (reduce) { fn(); return; }
    if (typeof document.startViewTransition === 'function') {
      try { document.startViewTransition(fn); return; } catch (_) {}
    }
    root.classList.add('ot-theme-fade');
    clearTimeout(window.__otFadeTimer);
    try { fn(); } catch (_) {}
    window.__otFadeTimer = setTimeout(() => root.classList.remove('ot-theme-fade'), 520);
  };

  /* Deteksi banner batas kuota harian AI & eliminasi tombol Upgrade/ترقية Google.
     Hanya memeriksa elemen chrome di luar kartu pesan agar teks fikih tidak pernah tersentuh. */
  const LIMIT_BANNER_RE = /(?:تم الوصول إلى الحد|الحدّ?\s*الأقصى\s*لاستخدام|تم إيقاف المحادثة|ستتوفّر جميع الميزات بعد|ستتوفر جميع الميزات بعد|batas penggunaan|mencapai batas|obrolan dijeda|chat paused|reached (?:your |the )?(?:daily )?(?:ai |chat |usage )?limit|all features will be available)/i;
  const UPGRADE_BTN_RE = /^(?:ترقية|الترقية|upgrade|upgrade now|tingkatkan|get pro|get plus|subscribe|berlangganan|اشترك|learn more|تعرّف على المزيد|pelajari lebih lanjut)$/i;
  const RESET_TIME_RE = /(?:بعد|حتى|until|after|setelah|hingga)\s+([0-9٠-٩]{1,2}[:.][0-9٠-٩]{2}(?:\s*(?:AM|PM|am|pm|ص|م|WIB|WITA|WIT))?)/i;
  const MESSAGE_CONTAINER_SEL = '.to-user-message-card-content, .from-user-message-card-content, chat-message, .rendered-markdown, .thinking-chain, table';
  let lastLimitKey = null;

  function killUpgradeElement(el) {
    if (!el || el.closest(MESSAGE_CONTAINER_SEL)) return;
    toggle(el, 'ot-hide-upgrade', true);
    if (el.tagName === 'A') el.removeAttribute('href');
    if (el.tagName === 'BUTTON') el.disabled = true;
    if (!el.__otUpgradeBlocked) {
      el.__otUpgradeBlocked = true;
      el.addEventListener('click', e => {
        e.preventDefault();
        e.stopPropagation();
        if (e.stopImmediatePropagation) e.stopImmediatePropagation();
      }, true);
    }
  }

  function tagLimitState() {
    let limited = false;
    let resetTime = '';
    const prevBanners = new Set(document.querySelectorAll('.ot-limit-banner'));
    const activeBanners = new Set();

    // 1. Selalu sembunyikan tombol/tautan Upgrade/ترقية di luar isi percakapan.
    document.querySelectorAll('button, a, [role="button"]').forEach(el => {
      if (el.closest(MESSAGE_CONTAINER_SEL)) return;
      const href = (el.getAttribute('href') || '').toLowerCase();
      const txt = (el.innerText || el.textContent || '').trim();
      const aria = (el.getAttribute('aria-label') || '').trim();
      if (href.includes('one.google.com') || href.includes('/upgrade') || href.includes('/plus') || UPGRADE_BTN_RE.test(txt) || UPGRADE_BTN_RE.test(aria)) {
        killUpgradeElement(el);
      }
    });

    // 2. Deteksi banner batas kuota harian & status obrolan dijeda di chrome bawah/composer.
    const candidates = document.querySelectorAll('omnibar, omnibar *, .ot-chat-composer-path, .ot-chat-composer-path *, [class*="limit" i], [class*="quota" i], [class*="upsell" i], [class*="upgrade" i], [class*="banner" i], [role="alert"], [role="status"]');
    candidates.forEach(el => {
      if (el.closest(MESSAGE_CONTAINER_SEL)) return;
      if (el.tagName === 'TEXTAREA' || el.tagName === 'INPUT' || el.isContentEditable) return;
      if (el.querySelector && el.querySelector('chat-message, .to-user-message-card-content, textarea, input, .query-box-input')) return;
      const rect = el.getBoundingClientRect ? el.getBoundingClientRect() : null;
      if (rect && (rect.width === 0 || rect.height === 0)) return;
      const txt = (el.innerText || '').trim();
      if (!txt || txt.length > 340) return;
      if (!LIMIT_BANNER_RE.test(txt)) return;

      // Cari kartu pembungkus terdekat yang memuat teks batas (dan tombol upgrade bila ada)
      let card = el;
      let cur = el.parentElement;
      for (let depth = 0; depth < 4 && cur && cur !== document.body; depth++) {
        if (cur.tagName === 'OMNIBAR' || cur.classList.contains('ot-chat-composer-path') || cur.classList.contains('ot-chat-path')) break;
        if (cur.querySelector('chat-message, .to-user-message-card-content, textarea, .query-box-input')) break;
        const cTxt = (cur.innerText || '').trim();
        if (cTxt.length > 360) break;
        card = cur;
        cur = cur.parentElement;
      }
      if (!card.querySelector('textarea, input, .query-box-input')) {
        limited = true;
        if (!resetTime) {
          const m = RESET_TIME_RE.exec(txt);
          if (m && m[1]) resetTime = m[1].trim();
        }
        toggle(card, 'ot-limit-banner', true);
        activeBanners.add(card);
        card.querySelectorAll('button, a, [role="button"]').forEach(killUpgradeElement);
      }
    });

    prevBanners.forEach(b => {
      if (!activeBanners.has(b)) toggle(b, 'ot-limit-banner', false);
    });

    if (document.documentElement) {
      toggle(document.documentElement, 'ot-chat-limited', limited);
      if (!limited) toggle(document.documentElement, 'ot-flutter-limit-active', false);
    }

    const key = limited ? ('1|' + resetTime) : '0';
    if (key !== lastLimitKey) {
      try {
        if (window.flutter_inappwebview && typeof window.flutter_inappwebview.callHandler === 'function') {
          window.flutter_inappwebview.callHandler('otChatLimitState', { limited: limited, resetTime: resetTime });
          lastLimitKey = key;
        }
      } catch (_) {}
    }
  }

  function apply() {
    applyStyle();
    try { tagAnswers(); } catch (_) {}
    try { tagLimitState(); } catch (_) {}
    updateStage();
    try { if (window.__otWatchStop) window.__otWatchStop(); } catch (_) {}
  }
  window.otSkinApply = apply;

  /* Deteksi tombol Stop aktif selalu diekspor meski dialog Stop kustom dimatikan,
     agar body.ot-generating dan ikon kotak berhenti tetap akurat. */
  const STOP_LABEL_GLOBAL = /stop|hentikan|berhenti|إيقاف|detener|arrêter|stopp/i;
  const STOP_ICON_GLOBAL = /^(stop|stop_circle|stop_circle_outlined|square|stop_fill)$/i;
  function stopIconOf(btn) {
    const ic = btn && btn.querySelector ? btn.querySelector('mat-icon, .mat-icon, [data-mat-icon-name], [fonticon]') : null;
    return ic ? (ic.getAttribute('data-mat-icon-name') || ic.getAttribute('fonticon') || ic.textContent || '').trim() : '';
  }
  window.__otIsStopButton = btn => !!btn && (STOP_ICON_GLOBAL.test(stopIconOf(btn)) || STOP_LABEL_GLOBAL.test(btn.getAttribute('aria-label') || ''));

  /* Tombol berhenti: dialog "Stop generating?" milik Google diganti dialog OpenTurath.
     Klik dicegat; aplikasi bertanya ke pengguna; bila setuju, tombol asli ditekan dan
     dialog Google disembunyikan lalu dikonfirmasi otomatis (berdasarkan posisi tombol,
     bukan teks, supaya tidak bergantung pada bahasa antarmuka Google). Bila apa pun
     gagal, klik diteruskan apa adanya agar pengguna tidak terjebak. */
  (function () {
    /* Dimatikan sementara atas keputusan pemilik: tombol Stop memakai dialog bawaan Google. */
    if (true) return;
    if (window.__otStopGuard) return;
    window.__otStopGuard = true;
    const STOP_LABEL = /stop|hentikan|berhenti|إيقاف|detener|arrêter|stopp/i;
    let busy = false;
    let passThrough = false;

    /* Ikon tombol kirim berubah menjadi "stop" begitu jawaban disusun, bahkan pada tahap awal
       ("Analyzing your files...") sebelum elemen berpikir ada. Ikon itu ikut menentukan. */
    const STOP_ICON = /^(stop|stop_circle|stop_circle_outlined|square|stop_fill)$/i;
    function iconOf(btn) {
      const ic = btn.querySelector('mat-icon, .mat-icon, [data-mat-icon-name], [fonticon]');
      return ic ? (ic.getAttribute('data-mat-icon-name') || ic.getAttribute('fonticon') || ic.textContent || '').trim() : '';
    }
    window.__otIsStopButton = btn => !!btn && (STOP_ICON.test(iconOf(btn)) || STOP_LABEL.test(btn.getAttribute('aria-label') || ''));
    function stopButtonFrom(target) {
      const btn = target && target.closest && target.closest('button');
      if (!btn) return null;
      if (btn.closest('.submit-button') && (document.body.classList.contains('ot-generating') || window.__otIsStopButton(btn))) return btn;
      const label = btn.getAttribute('aria-label') || '';
      if (STOP_LABEL.test(label) && btn.closest('.ot-chat-composer, app-chat-input, .chat-input-container, form')) return btn;
      return null;
    }

    /* Dialog "Stop generating?" milik Google sendiri memuat kata "remove" ("remove it from the chat"),
       jadi deteksi kata saja tidak cukup. Dialog Stop dikenali dari pola jelas (stop/hentikan + generating/
       response/jawaban) DAN tidak memuat kata penghapusan yang kuat (delete/hapus/clear). Selain itu,
       dialog apa pun yang memuat penghapusan kuat tidak dikonfirmasi otomatis. */
    const STRONG_DESTRUCTIVE = /delet|clear|erase|discard|hapus|bersihkan|\u062d\u0630\u0641|\u0645\u0633\u062d/i;
    const STOP_DIALOG = /(stop|hentikan|berhenti|\u0625\u064a\u0642\u0627\u0641).{0,40}(generat|respons|answer|jawab|pembuat|\u0625\u0646\u0634\u0627\u0621)|(generat|respons|answer|jawab|pembuat).{0,40}(stop|hentikan)/i;
    function isDestructiveDialog(dialog) {
      const text = (dialog && (dialog.textContent || '')) || '';
      if (STRONG_DESTRUCTIVE.test(text)) return true;
      // "remove"/"buang" lemah: hanya aman bila jelas dialog Stop; selain itu anggap destruktif.
      if (/remov|buang|\u0625\u0632\u0627\u0644\u0629/i.test(text) && !STOP_DIALOG.test(text)) return true;
      return false;
    }
    window.__otIsDestructiveDialog = isDestructiveDialog;

    function confirmGoogleDialog(done) {
      const root = document.documentElement;
      const deadline = Date.now() + 2500;
      (function tick() {
        const dialog = document.querySelector('mat-dialog-container, .mat-mdc-dialog-container, [role="alertdialog"], [role="dialog"]');
        const buttons = dialog ? [...dialog.querySelectorAll('button')].filter(b => b.offsetParent !== null) : [];
        if (dialog && isDestructiveDialog(dialog)) {
          // Dialog lain yang tampak (mis. hapus riwayat): jangan disentuh. Biarkan terlihat untuk pengguna.
          root.classList.remove('ot-stopping');
          done();
          return;
        }
        if (buttons.length >= 2) {
          const primary = dialog.querySelector('button.mat-mdc-unelevated-button, button[class*="filled" i]') || buttons[buttons.length - 1];
          try { primary.click(); } catch (_) {}
          setTimeout(done, 150);
          return;
        }
        if (Date.now() > deadline) { root.classList.remove('ot-stopping'); done(); return; }
        setTimeout(tick, 40);
      })();
    }

    function proceed(btn) {
      const root = document.documentElement;
      root.classList.add('ot-stopping');
      passThrough = true;
      try { btn.click(); } catch (_) {}
      passThrough = false;
      confirmGoogleDialog(() => { root.classList.remove('ot-stopping'); busy = false; });
    }

    function passUntouched(btn) {
      passThrough = true;
      try { btn.click(); } catch (_) {}
      passThrough = false;
      busy = false;
    }

    /* Cadangan: bila dialog "Stop generating?" milik Google tetap muncul (klik tidak tercegat,
       tombol dari papan ketik, tahap awal jawaban), dialog itu disembunyikan seketika dan
       pertanyaannya diajukan oleh dialog OpenTurath. Jawaban pengguna diteruskan ke dialog Google. */
    let watching = false;
    window.__otWatchStop = function () {
      if (busy || watching) return;
      const dlg = [...document.querySelectorAll('mat-dialog-container, .mat-mdc-dialog-container, [role="alertdialog"], [role="dialog"]')]
        .find(d => !d.__otHandled && STOP_DIALOG.test(d.textContent || '') && !STRONG_DESTRUCTIVE.test(d.textContent || ''));
      if (!dlg) return;
      dlg.__otHandled = true;
      const root = document.documentElement;
      const btns = [...dlg.querySelectorAll('button')];
      if (btns.length < 2) return;
      const keep = btns.find(b => /keep|lanjut|continue|batal|cancel|\u0645\u062a\u0627\u0628\u0639\u0629/i.test(b.textContent || '')) || btns[0];
      const stop = btns.find(b => b !== keep) || btns[btns.length - 1];
      const bridge = window.flutter_inappwebview;
      if (!bridge || typeof bridge.callHandler !== 'function') return; // dialog Google tetap terlihat
      watching = true;
      root.classList.add('ot-stopping');
      const finish = () => { root.classList.remove('ot-stopping'); watching = false; };
      Promise.resolve(bridge.callHandler('otStopRequested')).then(ok => {
        try { (ok === true ? stop : keep).click(); } catch (_) {}
        setTimeout(finish, 250);
      }).catch(() => {
        try { keep.click(); } catch (_) {}
        finish();
      });
    };

    window.addEventListener('click', function (e) {
      if (passThrough) return;
      const btn = stopButtonFrom(e.target);
      if (!btn) return;
      e.preventDefault();
      e.stopPropagation();
      if (typeof e.stopImmediatePropagation === 'function') e.stopImmediatePropagation();
      if (busy) return;
      busy = true;
      const bridge = window.flutter_inappwebview;
      if (!bridge || typeof bridge.callHandler !== 'function') { passUntouched(btn); return; }
      let answered = false;
      const guard = setTimeout(() => { if (!answered) { answered = true; passUntouched(btn); } }, 120000);
      Promise.resolve(bridge.callHandler('otStopRequested')).then(ok => {
        if (answered) return;
        answered = true; clearTimeout(guard);
        if (ok === true) proceed(btn); else busy = false;
      }).catch(() => {
        if (answered) return;
        answered = true; clearTimeout(guard);
        passUntouched(btn);
      });
    }, true);
  })();
  /* Pencegat klik tautan YouTube di fase capture: membersihkan Google Redirect
     dan mengirim langsung ke pemutar pop-up Flutter tanpa memindahkan halaman AI. */
  (function installYouTubeClickInterceptor() {
    if (window.__otYouTubeClickHooked) return;
    window.__otYouTubeClickHooked = true;
    const YT_CLICK_HOSTS = new Set([
      'youtu.be', 'www.youtu.be',
      'youtube.com', 'www.youtube.com',
      'm.youtube.com', 'music.youtube.com',
      'youtube-nocookie.com', 'www.youtube-nocookie.com',
    ]);
    function unwrapRedirect(raw) {
      let cur = String(raw || '').trim();
      for (let i = 0; i < 3; i++) {
        try {
          const u = new URL(/^https?:\/\//i.test(cur) ? cur : 'https://' + cur);
          const h = u.hostname.toLowerCase();
          const p = u.pathname.toLowerCase();
          if (!/^(www\.)?google\.[a-z.]{2,6}$/.test(h) || (p !== '/url' && p !== '/url/')) break;
          const q = (u.searchParams.get('q') || u.searchParams.get('url') || u.searchParams.get('u') || '').trim();
          if (!q || !/^https?:\/\//i.test(q)) break;
          cur = q;
        } catch (_) {
          break;
        }
      }
      return cur;
    }
    window.addEventListener('click', function (e) {
      const target = e.target;
      if (!target || typeof target.closest !== 'function') return;
      const anchor = target.closest('a[href]');
      if (!anchor) return;
      const rawHref = (anchor.getAttribute('href') || anchor.href || '').trim();
      if (!rawHref) return;
      const cleanHref = unwrapRedirect(rawHref);
      let isYt = false;
      try {
        const parsed = new URL(cleanHref);
        isYt = YT_CLICK_HOSTS.has(parsed.hostname.toLowerCase());
      } catch (_) {}
      if (!isYt) return;
      const bridge = window.flutter_inappwebview;
      if (!bridge || typeof bridge.callHandler !== 'function') return;
      e.preventDefault();
      e.stopPropagation();
      if (typeof e.stopImmediatePropagation === 'function') e.stopImmediatePropagation();
      try {
        bridge.callHandler('otOpenYouTube', {
          url: cleanHref,
          label: (anchor.textContent || '').trim(),
        });
      } catch (_) {}
    }, true);
  })();

  /* Dipanggil aplikasi saat bahasa aplikasi berganti: label di halaman ikut berganti
     tanpa memuat ulang. Disimpan di sessionStorage agar tahan muat ulang halaman. */
  window.otSetLang = function (code) {
    if (!LABELS[code]) return false;
    window._otLang = code;
    try { sessionStorage.setItem('ot_lang', code); } catch (_) {}
    apply();
    return true;
  };
  apply();

  if (!window.__otSkinObserver) {
    let queued = false;
    window.__otSkinObserver = new MutationObserver(() => {
      if (window._otBackgroundPaused || queued) return;
      queued = true;
      const wait = Date.now() - (window.__otLastScroll || 0) < 250 ? 350 : 220;
      setTimeout(() => {
        queued = false;
        if (window._otBackgroundPaused) return;
        apply();
      }, wait);
    });
    window.addEventListener('scroll', () => { window.__otLastScroll = Date.now(); }, { capture: true, passive: true });
    const start = () => {
      if (document.body) window.__otSkinObserver.observe(document.body, { childList: true, subtree: true });
      else setTimeout(start, 50);
    };
    start();
  }

  /* Ganti bahasa jawaban tanpa menampilkan dialog Google: buka menu pengaturan,
     pilih bahasa di dialog "Configure settings", tekan Save, lalu bersihkan.
     Mengembalikan {ok, reason}; bila gagal, dialog dibiarkan terlihat agar
     pengguna masih bisa menyelesaikannya sendiri. */
  window.otSetOutputLanguage = function (aliases) {
    return new Promise(resolve => {
      const root = document.documentElement;
      const wanted = (aliases || []).map(a => String(a).trim().toLowerCase()).filter(Boolean);
      const norm = s => (s || '').replace(/\s+/g, ' ').trim().toLowerCase();
      const deadline = Date.now() + 15000;
      let finished = false;

      function finish(ok, reason) {
        if (finished) return;
        finished = true;
        root.classList.remove('ot-opening-language');
        resolve({ ok, reason: reason || '' });
      }
      function waitFor(find, next, reason) {
        (function tick() {
          if (finished) return;
          const found = find();
          if (found) { next(found); return; }
          if (Date.now() > deadline) { finish(false, reason); return; }
          setTimeout(tick, 60);
        })();
      }
      function click(el) { try { el.click(); return true; } catch (_) { return false; } }

      if (wanted.length === 0 || typeof window.otOpenLanguageSettings !== 'function') { finish(false, 'unsupported'); return; }
      root.classList.add('ot-opening-language');
      if (!window.otOpenLanguageSettings(true)) { finish(false, 'menu'); return; }

      waitFor(
        () => document.querySelector('configure-user-settings mat-select'),
        select => {
          click(select.querySelector('.mat-mdc-select-trigger') || select);
          waitFor(
            () => {
              const options = [...document.querySelectorAll('mat-option, .mat-mdc-option')];
              return options.length ? options : null;
            },
            options => {
              const labelOf = o => norm(o.innerText || o.textContent);
              let match = null;
              for (const alias of wanted) {
                match = options.find(o => labelOf(o) === alias) || options.find(o => labelOf(o).startsWith(alias));
                if (match) break;
              }
              if (!match) {
                const close = document.querySelector('configure-user-settings button[aria-label*="Close" i]');
                if (close) click(close);
                finish(false, 'option');
                return;
              }
              click(match);
              waitFor(
                () => document.querySelector('configure-user-settings .save-container button, configure-user-settings button[aria-label="Save settings"]'),
                save => {
                  setTimeout(() => {
                    click(save);
                    waitFor(() => (document.querySelector('configure-user-settings') ? null : true), () => {
                if (window.otRun) window.otRun(() => apply());
                finish(true);
              }, 'save');
                  }, 120);
                },
                'save-button'
              );
            },
            'options'
          );
        },
        'dialog'
      );
    });
  };
})();
''';
