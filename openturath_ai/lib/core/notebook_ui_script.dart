import 'notebook_fonts.dart';
import 'notebook_skin.dart';

/// Conversation cleanup and explicit copy capture, restricted to NotebookLM.
/// Ditambah font aplikasi ([notebookFontsScript]) dan kulit OpenTurath
/// ([notebookSkinScript]) sebagai IIFE terpisah.
const notebookUiScript =
    _notebookCleanupScript + notebookFontsScript + notebookSkinScript;

const _notebookCleanupScript = r'''
(function () {
  if (window.top !== window || !['notebooklm.google.com', 'notebook.google.com'].includes(location.hostname)) return;
  if (window.otNotebook) {
    window.otOpenLanguageSettings = window.otNotebook.openLanguageSettings;
    window.otDeleteChatHistory = window.otNotebook.deleteChatHistory;
    window.otClearChat = window.otNotebook.clearChat;
    if (typeof window.otNotebook.clean === 'function') {
      window.otNotebook.clean();
    }
    return;
  }
  const answerSelector = '.chat-message[data-sender="model"], .model-message, .response-message, .to-user-container, .to-user-message, .chat-message-pair .answer, [data-message-author-role="assistant"], app-chat-response, app-chat-message, .chat-response, [role="article"], app-chat-turn, chat-turn, [class*="model-turn" i], [class*="model-response" i]';
  const questionSelector = '.chat-message[data-sender="user"], .user-message, .from-user, .from-user-container, .from-user-message-card-content, .to-model-container, [data-message-author-role="user"], app-chat-query, app-chat-prompt, [class*="user-turn" i], [class*="user-query" i], [class*="user-prompt" i]';
  const MESSAGE_GUARD = 'chat-message, .chat-message, .model-message, .user-message, .from-user-container, .to-user-container, .from-user-message-card-content, .to-user-message-card-content, [role="article"], .rendered-markdown, app-chat-response, app-chat-query, app-chat-prompt, app-chat-turn, chat-turn, [data-message-author-role]';
  const visible = el => !!el && el.getClientRects().length > 0 && getComputedStyle(el).visibility !== 'hidden' && getComputedStyle(el).display !== 'none';
  const text = el => (el?.innerText || el?.textContent || '').trim();
  const YT_ALLOWED_HOSTS = new Set(['youtu.be', 'youtube.com', 'www.youtube.com', 'm.youtube.com', 'music.youtube.com']);
  const YT_SPACED_RE = /(^|[^\w./@-])((?:https?[ \t\u00A0\u200B-\u200F\uFEFF]*:[ \t\u00A0\u200B-\u200F\uFEFF]*\/[ \t\u00A0\u200B-\u200F\uFEFF]*\/[ \t\u00A0\u200B-\u200F\uFEFF]*)?(?:(?:(?:www|m|music)[ \t\u00A0\u200B-\u200F\uFEFF]*\.[ \t\u00A0\u200B-\u200F\uFEFF]*)?youtube[ \t\u00A0\u200B-\u200F\uFEFF]*\.[ \t\u00A0\u200B-\u200F\uFEFF]*com|youtu[ \t\u00A0\u200B-\u200F\uFEFF]*\.[ \t\u00A0\u200B-\u200F\uFEFF]*be)(?:\/[A-Za-z0-9_~%!$&'*+,;=:@.?#\-]+|[ \t\u00A0\u200B-\u200F\uFEFF]*\/[ \t\u00A0\u200B-\u200F\uFEFF]*[A-Za-z0-9_~%!$&'*+,;=:@.?#\-]+)+)/gi;
  function normalizeYouTubeUrlCandidate(raw) {
    if (!raw) return null;
    let body = raw;
    let trailing = '';
    while (body.length > 0 && /[.,;:!?)'"»”\]،؛]$/.test(body)) {
      trailing = body.slice(-1) + trailing;
      body = body.slice(0, -1);
    }
    const compact = body.replace(/[ \t\u00A0\u200B-\u200F\uFEFF]+/g, '');
    const withScheme = /^https?:\/\//i.test(compact) ? compact : 'https://' + compact;
    try {
      const parsed = new URL(withScheme);
      const host = parsed.hostname.toLowerCase();
      if (!YT_ALLOWED_HOSTS.has(host)) return null;
      if (!parsed.pathname || parsed.pathname === '/') return null;
      return { url: parsed.toString(), trailing };
    } catch (_) {
      return null;
    }
  }
  function normalizeYouTubeUrls(str) {
    if (typeof str !== 'string' || !/youtu/i.test(str)) return str;
    return str.replace(YT_SPACED_RE, (full, prefix, rawUrl) => {
      const res = normalizeYouTubeUrlCandidate(rawUrl);
      if (!res) return full;
      return prefix + res.url + res.trailing;
    });
  }
  window.__otNormalizeYouTubeUrls = normalizeYouTubeUrls;
  window.__otNormalizeYouTubeUrlCandidate = normalizeYouTubeUrlCandidate;
  window.__otYouTubeSpacedRegex = YT_SPACED_RE;
  function answerText(el) {
    if (!el) return '';
    const content = el.querySelector?.('.to-user-message-card-content, .message-text-content, .rendered-markdown');
    const target = content || el;
    const clone = target.cloneNode(true);
    clone.querySelectorAll('button, [role="button"], thinking-chain-view, .thinking-chain, .message-actions, .feedback-buttons, chat-actions, .chat-actions, .ot-answer-actions, [class*="action" i], [class*="feedback" i]').forEach(e => e.remove());
    // Pertahankan jeda baris & paragraf meski clone tidak terpasang di DOM (detached node)
    clone.querySelectorAll('br').forEach(br => br.replaceWith('\n'));
    clone.querySelectorAll('p, .paragraph, li, h1, h2, h3, h4, blockquote, .ot-ibarah, .ot-ibarah-trans, tr').forEach(blk => {
      if (blk.tagName === 'LI') {
        blk.insertAdjacentText('afterbegin', '• ');
      }
      blk.insertAdjacentText('afterend', '\n\n');
    });
    let res = (clone.textContent || '').replace(/[ \t]+\n/g, '\n').replace(/\n{3,}/g, '\n\n').trim();
    if (!res) res = (target.innerText || target.textContent || '').trim();
    return normalizeYouTubeUrls(res);
  }
  function latest() {
    let answers = [...document.querySelectorAll(answerSelector)].filter(visible);
    if (!answers.length) {
      answers = [...document.querySelectorAll('.rendered-markdown, div[class*="response-container" i], [role="article"]')].filter(visible);
    }
    return answers.length ? answerText(answers[answers.length - 1]) : '';
  }
  function conversation() {
    const nodes = [...document.querySelectorAll(questionSelector + ',' + answerSelector)].filter(visible);
    const entries = [];
    // Select one message node per structural branch. Repeated words in
    // separate turns are valid conversation content, never a deduplication key.
    const roleOf = node => node.matches(questionSelector) || !!node.closest(questionSelector)
      ? 'PERTANYAAN' : 'JAWABAN';
    nodes.forEach(node => {
      const role = roleOf(node);
      const descendants = nodes.filter(other => other !== node && node.contains(other));
      // Mixed turn wrappers contain both question and answer. Nested wrappers
      // containing only one role are represented once by their outer node.
      if (descendants.some(other => roleOf(other) !== role)) return;
      const value = answerText(node);
      if (!value) return;
      if (nodes.some(other => other !== node && other.contains(node) &&
          roleOf(other) === role &&
          !nodes.some(child => child !== other && other.contains(child) && roleOf(child) !== role))) return;
      entries.push({role, value});
    });
    if (!entries.some(entry => entry.role === 'JAWABAN')) {
      const answer = latest();
      if (answer) entries.push({role: 'JAWABAN', value: answer});
    }
    if (!entries.length) return '';
    const counters = {PERTANYAAN: 0, JAWABAN: 0};
    return entries.map(entry => {
      counters[entry.role] += 1;
      return `${entry.role} ${counters[entry.role]}\n${entry.value}`;
    }).join('\n\n────────────────────\n\n');
  }
  let lastCopy = '';
  let lastCopyAt = 0;
  let lastCopyResult = Promise.resolve(false);
  let copyQueue = Promise.resolve();
  function sendCopy(value) {
    if (typeof value !== 'string' || !value.trim() || value.length > 200000) return Promise.resolve(false);
    const content = value.trim();
    if (content === lastCopy && Date.now() - lastCopyAt < 3500) return lastCopyResult;
    lastCopy = content; lastCopyAt = Date.now();
    lastCopyResult = copyQueue.then(async () => {
      let ok = false;
      if (window.flutter_inappwebview?.callHandler) {
        try {
          ok = await window.flutter_inappwebview.callHandler('otCopiedAnswer', content) === true;
        } catch (_) {}
      }
      if (!ok && navigator.clipboard?.writeText) {
        try {
          await navigator.clipboard.writeText(content);
          ok = true;
        } catch (_) {}
      }
      return ok;
    }).catch(() => false).then(ok => {
      if (!ok && lastCopy === content) lastCopy = '';
      return ok;
    });
    copyQueue = lastCopyResult;
    return lastCopyResult;
  }
  // Tangkap klik pada tombol copy NotebookLM maupun seleksi copy biasa
  let copyUntil = 0;
  let selectedAnswer = '';
  document.addEventListener('click', event => {
    const copyTarget = event.target.closest?.('button, [role="button"], [data-action*="copy" i], [aria-label*="copy" i], [aria-label*="salin" i], .copy-button');
    if (!copyTarget) return;
    const label = [
      copyTarget.getAttribute('aria-label'),
      copyTarget.getAttribute('title'),
      copyTarget.getAttribute('data-action'),
      text(copyTarget),
      copyTarget.className
    ].filter(Boolean).join(' ');
    if (!/\b(copy|salin|content_copy)\b|نسخ/i.test(label) && !copyTarget.classList.toString().toLowerCase().includes('copy')) return;

    let answer = copyTarget.closest(answerSelector) ||
                 copyTarget.closest('.chat-message, .chat-response, app-chat-response, app-chat-message, [role="article"], .to-user-container, div[class*="response" i], div[class*="message" i], mat-card, .rendered-markdown');
    let extracted = answer ? answerText(answer) : '';
    if (!extracted) extracted = latest();
    if (!extracted) return;

    selectedAnswer = extracted;
    copyUntil = Date.now() + 2000;
    sendCopy(selectedAnswer).then(ok => {
      copyTarget.dispatchEvent(new CustomEvent('ot-copy-result', {detail: ok}));
    });
  }, true);
  document.addEventListener('copy', event => {
    var sel = (window.getSelection ? window.getSelection().toString() : '').trim();
    if (sel) {
      var cleaned = normalizeYouTubeUrls(sel);
      if (cleaned !== sel && event.clipboardData) {
        try {
          event.clipboardData.setData('text/plain', cleaned);
          event.preventDefault();
        } catch (_) {}
      }
      sendCopy(cleaned);
    } else if (Date.now() < copyUntil && selectedAnswer) {
      sendCopy(normalizeYouTubeUrls(selectedAnswer));
    }
  });
  function syncTheme(isDark) {
    if (typeof isDark !== 'boolean') {
      if (typeof window._otIsDark === 'boolean') {
        isDark = window._otIsDark;
      } else {
        isDark = window.matchMedia && window.matchMedia('(prefers-color-scheme: dark)').matches;
      }
    }
    const prev = window._otIsDark;
    window._otIsDark = isDark;
    if (typeof prev === 'boolean' && prev !== isDark && window.otRun) {
      window.otRun(() => applyThemeNow(isDark));
    } else {
      applyThemeNow(isDark);
    }
  }
  window.otApplyTheme = function (isDark) { applyThemeNow(isDark); };
  function applyThemeNow(isDark) {
    try {
      var meta = document.querySelector('meta[name="color-scheme"]');
      if (!meta) {
        meta = document.createElement('meta');
        meta.name = 'color-scheme';
        (document.head || document.documentElement).appendChild(meta);
      }
      meta.content = isDark ? 'dark' : 'light';

      if (document.documentElement) {
        document.documentElement.classList.toggle('dark-theme', isDark);
        document.documentElement.classList.toggle('dark', isDark);
        document.documentElement.setAttribute('data-theme', isDark ? 'dark' : 'light');
        document.documentElement.style.colorScheme = isDark ? 'dark' : 'light';
      }
      if (document.body) {
        document.body.classList.toggle('dark-theme', isDark);
        document.body.classList.toggle('dark', isDark);
        document.body.classList.toggle('emoji-keyboard--dark_theme', isDark);
        document.body.setAttribute('data-theme', isDark ? 'dark' : 'light');
        document.body.style.colorScheme = isDark ? 'dark' : 'light';
      }
    } catch(e) {}
  }
  window.otSetTheme = syncTheme;

  let presentationEnabled = true;

  function ensureStyles() {
    let style = document.getElementById('ot-conversation-ui');
    if (!style) {
      style = document.createElement('style');
      style.id = 'ot-conversation-ui';
      (document.head || document.documentElement).appendChild(style);
    }
    const cssText = `
      /* Sembunyikan SEMUA bilah header/navigasi/top-bar NotebookLM dan Google */
      body > header,
      top-bar, .top-bar, [class*="top-bar" i],
      app-header, .app-header, [class*="app-header" i],
      mat-toolbar, mat-toolbar-row,
      .notebook-header, app-notebook-header, [class*="notebook-header" i],
      .project-header, app-project-header, [class*="project-header" i],
      app-chat-header, chat-header, .chat-header, [class*="chat-header" i],
      app-conversation-header, .conversation-header, [class*="conversation-header" i],
      app-chat-panel-header, .chat-panel-header, [class*="chat-panel-header" i],
      app-top-bar, .mobile-header, [class*="mobile-header" i],
      .chat-top-bar, [class*="chat-top-bar" i],
      header, [role="banner"],
      .title-container, .title-bar, .notebook-title, .project-title,
      [class*="title-bar" i], [class*="header-row" i],
      [class*="title-container" i], [class*="notebook-title" i], [class*="project-title" i],
      .top-scrim, .header-scrim, .scroll-scrim, [class*="scrim" i],
      [class*="top-gradient" i], [class*="scroll-gradient" i], [class*="header-gradient" i],
      [class*="fade-overlay" i], [class*="scroll-overlay" i],
      mat-tab-header, .mat-mdc-tab-header, .mobile-tab-bar, .mobile-tabs, .mobile-navigation,
      [role="tablist"], [role="tab"],
      mat-button-toggle-group, .mat-button-toggle-group, .mat-mdc-button-toggle-group,
      mat-button-toggle, .mat-button-toggle, .mat-mdc-button-toggle,
      .tab-bar, app-tab-bar, .tabs-container, nav[class*="tab" i], div[class*="tab-bar" i],
      .mobile-nav, app-navigation-bar, .navigation-bar, .view-selector,
      button[aria-label*="scroll" i], button[title*="scroll" i],
      .scroll-to-bottom-button, [class*="scroll-to-bottom" i], [class*="scroll-down" i], [class*="jump-to-bottom" i],
      app-scroll-button, .scroll-button,
      app-loading-screen, .loading-screen, .loading-container,
      [class*="loading-screen" i], [class*="notebook-loading" i], [class*="project-loading" i],
      mat-spinner, mat-progress-spinner, mat-progress-bar, [role="progressbar"],
      button[class*="suggestion" i], [class*="chip" i], [class*="prompt-chip" i], mat-chip, mat-chip-set,
      app-suggested-actions, .suggested-actions, [class*="suggested-actions" i],
      app-suggestion-chips, .suggestion-chips, [class*="prompt-chips" i], [class*="prompt-card" i],
      .disclaimer, [class*="disclaimer" i], footer, [role="contentinfo"] {
        display: none !important;
        visibility: hidden !important;
        height: 0 !important;
        min-height: 0 !important;
        max-height: 0 !important;
        padding: 0 !important;
        margin: 0 !important;
        border: none !important;
        overflow: hidden !important;
        opacity: 0 !important;
        pointer-events: none !important;
      }

      /* Sembunyikan elemen internal di dalam header */
      app-user-avatar, div[class*="gb_"], #gb, #gbwa,
      [aria-label*="Google apps" i], [aria-label*="Aplikasi Google" i],
      [aria-label*="Google Account" i], [aria-label*="Akun Google" i],
      a[href*="myaccount.google.com"],
      labs-tailwind-logo, a.logo-link, a[aria-label*="NotebookLM" i], svg[aria-label*="NotebookLM" i],
      button[aria-label="Settings" i], button[aria-label="Setelan" i],
      button[aria-label="Pengaturan" i], button[aria-label="Notebook settings" i],
      .project-header button, app-project-header button,
      mat-toolbar button, .top-bar button,
      .pro-badge, [class*="pro-badge" i], [class*="tier-badge" i] {
        display: none !important;
        visibility: hidden !important;
        height: 0 !important;
        padding: 0 !important;
        margin: 0 !important;
      }

      /* Sembunyikan bilah aksi pesan & tombol copy yang dinonaktifkan pemilik */
      .message-actions, .chat-actions, .turn-actions,
      app-chat-actions, app-message-actions,
      [class*="message-actions" i], [class*="chat-actions" i], [class*="turn-actions" i],
      [class*="actions-container" i], .chat-action-bar, [class*="action-bar" i],
      button[aria-label*="copy" i], button[aria-label*="salin" i],
      button[title*="copy" i], button[title*="salin" i],
      .copy-button, [class*="copy-button" i],
      mat-tooltip-component, .mat-mdc-tooltip,
      /* Sembunyikan tombol opsi titik tiga di dalam webview obrolan */
      app-chat-header button,
      .chat-header button,
      [class*="chat-header" i] button,
      app-notebook-header button,
      .notebook-header button,
      button[aria-label*="chat options" i],
      button[aria-label*="more options" i],
      button[aria-label*="opsi lainnya" i],
      button[aria-label*="opsi obrolan" i],
      button[aria-label*="opsi percakapan" i],
      button[aria-label*="notebook options" i],
      button[aria-label*="opsi buku catatan" i],
      button[aria-label*="opsi proyek" i],
      button[aria-label="More" i],
      button[aria-label="Opsi" i],
      button[aria-label*="More actions" i],
      button[aria-label*="Tindakan lainnya" i],
      .chat-options-button,
      [class*="chat-options" i],
      [class*="chat-actions" i],
      .conversation-actions {
        display: none !important;
        opacity: 0 !important;
        pointer-events: none !important;
        width: 0 !important;
        height: 0 !important;
        padding: 0 !important;
        margin: 0 !important;
        border: none !important;
        overflow: hidden !important;
      }

      /* Selektor :has terisolasi agar tidak menggugurkan aturan CSS inti */
      button:has(app-user-avatar),
      button:has(mat-icon[fonticon*="copy" i]),
      button:has(mat-icon[data-mat-icon-name*="copy" i]),
      button:has(mat-icon[data-mat-icon-name="more_vert"]),
      button:has(mat-icon[data-mat-icon-name="more_horiz"]),
      button:has(mat-icon[fonticon="more_vert"]),
      button:has(mat-icon[fonticon="more_horiz"]),
      .cdk-overlay-pane:has(mat-tooltip-component),
      .cdk-overlay-backdrop:has(mat-spinner),
      .cdk-overlay-pane:has(mat-spinner) {
        display: none !important;
        opacity: 0 !important;
        pointer-events: none !important;
        width: 0 !important;
        height: 0 !important;
        padding: 0 !important;
        margin: 0 !important;
        overflow: hidden !important;
      }

      .ot-opening-language [role="menu"],
      .ot-opening-language .mat-mdc-menu-panel { opacity: 0 !important; }
      .cdk-overlay-container { z-index: 99999 !important; }
      mat-sidenav-container.ot-chat-path,
      mat-sidenav-container {
        display: block !important;
        position: relative !important;
        height: 100% !important;
        min-height: 100% !important;
        overflow: hidden !important;
      }
      mat-sidenav {
        position: absolute !important;
        top: 0 !important;
        bottom: 0 !important;
        z-index: 3 !important;
      }
      mat-sidenav-content.ot-chat-path,
      mat-sidenav-content {
        position: relative !important;
        display: flex !important;
        flex-direction: column !important;
        height: 100% !important;
        min-height: 0 !important;
        overflow: hidden !important;
        box-sizing: border-box !important;
      }


      /* Grow the viewport and transcript; keep input-only branches at natural height. */
      html, body { height: 100% !important; margin: 0 !important; }
      body.ot-chat-layout { height: var(--ot-chat-height, 100dvh) !important; }
      .ot-chat-path {
        display: flex !important;
        flex-direction: column !important;
        flex: 1 1 0px !important;
        min-height: 0 !important;
        min-width: 0 !important;
        height: 100% !important;
        align-items: stretch !important;
        justify-content: flex-start !important;
        box-sizing: border-box !important;
        padding-top: 0 !important;
        margin-top: 0 !important;
        overflow: hidden !important;
      }
      .ot-chat-composer-path {
        display: flex !important;
        flex-direction: column !important;
        align-items: center !important;
        justify-content: flex-end !important;
        flex: 0 0 auto !important;
        height: auto !important;
        min-height: 0 !important;
        max-height: none !important;
        padding: 0 !important;
        margin: 0 auto !important;
        margin-inline: auto !important;
        overflow: visible !important;
        width: 100% !important;
        box-sizing: border-box !important;
      }
      .ot-chat-transcript-path {
        display: flex !important;
        flex-direction: column !important;
        flex: 1 1 0px !important;
        min-height: 0 !important;
        height: 100% !important;
        max-height: none !important;
        overflow: hidden !important;
        box-sizing: border-box !important;
      }
      .ot-chat-transcript {
        display: flex !important;
        flex-direction: column !important;
        height: 100% !important;
        min-height: 0 !important;
        max-height: none !important;
        flex: 1 1 0px !important;
        overflow-y: auto !important;
        overflow-x: hidden !important;
        scrollbar-gutter: auto !important;
        overflow-anchor: auto !important;
        scroll-behavior: auto !important;
        -webkit-overflow-scrolling: touch !important;
        box-sizing: border-box !important;
        padding-bottom: 24px !important;
      }
      .chat-panel-content, .chat-view, .conversation-container, .message-list, [role="log"],
      app-chat-view, app-chat-panel, app-chat, app-conversation,
      .ot-chat-transcript, .ot-chat-path, .ot-chat-transcript-path,
      mat-sidenav-content, main, [role="main"],
      cdk-virtual-scroll-viewport, .cdk-virtual-scroll-viewport {
        box-sizing: border-box !important;
        -webkit-mask-image: none !important;
        mask-image: none !important;
      }
      .chat-panel-content, .chat-view, .conversation-container, .message-list, [role="log"] {
        position: relative !important;
        display: flex !important;
        flex-direction: column !important;
        height: 100% !important;
        min-height: 0 !important;
        flex: 1 1 0px !important;
        overflow-y: auto !important;
        overflow-x: hidden !important;
        scrollbar-gutter: auto !important;
        overflow-anchor: auto !important;
        scroll-behavior: auto !important;
        -webkit-overflow-scrolling: touch !important;
        box-sizing: border-box !important;
        padding-top: 8px !important;
        padding-bottom: 24px !important;
      }
      /* Cegah scroll ganda bersarang: elemen di dalam .ot-chat-transcript atau balon pesan tidak boleh membuat scroller sendiri */
      .ot-chat-transcript .chat-panel-content,
      .ot-chat-transcript .chat-view,
      .ot-chat-transcript .conversation-container,
      .ot-chat-transcript .message-list,
      .ot-chat-transcript [role="log"] {
        overflow-y: visible !important;
        height: auto !important;
        flex: 0 0 auto !important;
      }
      .message-content,
      .message-text-content,
      .to-user-message-inner-content,
      .from-user-message-inner-content {
        flex: 0 0 auto !important;
        flex-shrink: 0 !important;
        height: auto !important;
        min-block-size: auto !important;
        min-height: auto !important;
        overflow-y: visible !important;
        overflow-x: visible !important;
        max-height: none !important;
      }
      .chat-message-pair,
      .chat-message-pair:last-of-type {
        flex: 0 0 auto !important;
        flex-shrink: 0 !important;
        height: auto !important;
        block-size: auto !important;
        min-block-size: auto !important;
        min-height: auto !important;
      }
      .chat-panel-content::before, .chat-panel-content::after,
      .chat-view::before, .chat-view::after,
      app-chat-panel::before, app-chat-panel::after,
      app-chat-view::before, app-chat-view::after,
      app-chat::before, app-chat::after,
      app-conversation::before, app-conversation::after,
      .conversation-container::before, .conversation-container::after,
      mat-sidenav-content::before, mat-sidenav-content::after,
      .ot-chat-transcript::before, .ot-chat-transcript::after,
      [role="log"]::before, [role="log"]::after,
      main::before, main::after {
        display: none !important;
        content: none !important;
        background: none !important;
        opacity: 0 !important;
        height: 0 !important;
        width: 0 !important;
      }
      main, [role="main"], app-chat-view, app-conversation, app-chat-panel, .chat-panel, app-chat {
        position: relative !important;
        display: flex !important;
        flex-direction: column !important;
        flex: 1 1 auto !important;
        height: 100% !important;
        min-height: 0 !important;
        box-sizing: border-box !important;
      }
      .chat-message, .model-message, .user-message, .chat-message-pair,
      app-chat-response, app-chat-message, app-chat-query, app-chat-prompt,
      .to-user-container, .to-model-container, [role="article"], .rendered-markdown,
      app-chat-turn, chat-turn, [data-message-author-role] {
        display: block !important;
        visibility: visible !important;
        opacity: 1 !important;
      }
      .dark-theme .rendered-markdown, .dark .rendered-markdown,
      .dark-theme .chat-response, .dark .chat-response,
      .dark-theme .chat-message, .dark .chat-message,
      .dark-theme .model-message, .dark .model-message,
      .dark-theme .user-message, .dark .user-message,
      .dark-theme [role="article"], .dark [role="article"],
      [data-theme="dark"] .rendered-markdown, [data-theme="dark"] .chat-response,
      [data-theme="dark"] .chat-message, [data-theme="dark"] [role="article"] {
        color: #E4E4E7 !important;
      }
      .chat-message-pair:last-child,
      .model-message:last-child,
      .user-message:last-child,
      app-chat-response:last-child,
      app-chat-message:last-child,
      app-chat-turn:last-child,
      chat-turn:last-child,
      .chat-message:last-child,
      [role="article"]:last-child,
      .ot-last-turn,
      .ot-last-turn .rendered-markdown,
      .ot-last-turn app-chat-response {
        margin-bottom: 0 !important;
        padding-bottom: 8px !important;
      }

      /* Tata letak alami (Natural Flexbox): composer berada di bawah transkrip tanpa mengambang/floating, presisi tengah */
      .ot-chat-composer {
        position: relative !important;
        left: auto !important;
        right: auto !important;
        transform: none !important;
        flex: 0 0 auto !important;
        width: calc(100% - 32px) !important;
        max-width: 720px !important;
        margin-top: 8px !important;
        margin-bottom: max(18px, env(safe-area-inset-bottom, 0px)) !important;
        margin-left: auto !important;
        margin-right: auto !important;
        margin-inline: auto !important;
        align-self: center !important;
        box-sizing: border-box !important;
        z-index: 10 !important;
        pointer-events: auto !important;
        display: flex !important;
        flex-direction: column !important;
        align-items: center !important;
        justify-content: center !important;
      }
      /* Percakapan kosong (riwayat dihapus): tidak ada transkrip yang menyerap sisa tinggi,
         sehingga composer akan naik ke atas. margin-top:auto menjaganya tetap di dasar kolom
         tanpa mengambang (tetap in-flow). */
      .ot-chat-composer.ot-chat-composer-empty { margin-top: auto !important; }
      .ot-chat-composer > *,
      .ot-chat-composer form,
      .ot-chat-composer .chat-input-container,
      .ot-chat-composer .query-box-container,
      .ot-chat-composer [class*="query-box" i],
      .ot-chat-composer [class*="pill" i],
      .ot-chat-composer [class*="input-container" i],
      .ot-chat-composer form > div,
      .ot-chat-composer .query-box-container > div {
        width: 100% !important;
        max-width: 720px !important;
        margin-left: auto !important;
        margin-right: auto !important;
        margin-inline: auto !important;
        align-self: center !important;
        box-sizing: border-box !important;
      }
      .ot-chat-composer textarea::placeholder,
      .ot-chat-composer input::placeholder { color: transparent !important; }

      /* Sembunyikan elemen judul, ikon, cover, kartu guide, dan tab-bar agar tampilan bersih murni obrolan */
      .empty-state-header,
      .chat-empty-state-container .empty-state-header,
      app-notebook-guide,
      notebook-guide,
      .notebook-guide,
      [class*="notebook-guide" i],
      app-guide-card,
      .guide-card,
      [class*="guide-card" i],
      app-artifact-summary,
      .artifact-summary,
      [class*="artifact-summary" i],
      app-project-summary,
      .project-summary,
      [class*="project-summary" i],
      app-notebook-overview,
      .notebook-overview,
      [class*="notebook-overview" i],
      app-guide-intro,
      .guide-intro,
      [class*="guide-intro" i],
      app-notebook-intro,
      .notebook-intro,
      [class*="notebook-intro" i],
      app-project-intro,
      .project-intro,
      [class*="project-intro" i],
      [class*="intro-header" i],
      [class*="hero-header" i],
      app-notebook-title,
      app-project-title,
      app-notebook-cover,
      .notebook-cover,
      [class*="notebook-cover" i],
      app-project-cover,
      .project-cover,
      [class*="project-cover" i],
      app-cover-card,
      .cover-card,
      [class*="cover-card" i],
      .cover-image-container,
      [class*="cover-image" i],
      [class*="cover-container" i],
      .summary-card,
      [class*="summary-card" i],
      [class*="hero-card" i],
      [class*="hero-container" i],
      [class*="title-card" i],
      [class*="overview-card" i],
      /* Sembunyikan bilah tab Sources | Chat | Studio dan tombol add/upload non-obrolan */
      [role="tablist"], [role="tab"],
      mat-button-toggle-group, .mat-button-toggle-group, .mat-mdc-button-toggle-group,
      mat-button-toggle, .mat-button-toggle, .mat-mdc-button-toggle,
      .tab-bar, app-tab-bar, .tabs-container, nav[class*="tab" i], div[class*="tab-bar" i],
      mat-tab-header, .mat-mdc-tab-header, .mobile-tab-bar, .mobile-tabs, .mobile-navigation,
      .mobile-nav, app-navigation-bar, .navigation-bar, .view-selector,
      button[aria-label*="scroll" i], button[title*="scroll" i],
      .scroll-to-bottom-button, [class*="scroll-to-bottom" i], [class*="scroll-down" i], [class*="jump-to-bottom" i],
      app-scroll-button, .scroll-button,
      button[aria-label*="Add source" i], button[aria-label*="Tambah sumber" i],
      button[aria-label*="Add" i], button[aria-label*="Tambah" i],
      button[aria-label*="Insert" i], button[aria-label*="Sisipkan" i],
      button[aria-label*="Upload" i], button[aria-label*="Unggah" i],
      button[aria-label*="Share" i], button[aria-label*="Bagikan" i],
      .add-source-button, [class*="add-source" i],
      .sources-panel-header, .sources-header, [class*="sources-header" i],
      [class*="sources-panel" i] button, [class*="source-list" i] button,
      mat-sidenav button, .sources-container button,
      app-chat-empty-state h1, app-chat-empty-state h2, app-chat-empty-state h3,
      app-chat-empty-state mat-icon, app-chat-empty-state img, app-chat-empty-state svg,
      app-empty-state h1, app-empty-state h2, app-empty-state h3,
      app-empty-state mat-icon, app-empty-state img, app-empty-state svg,
      .chat-empty-state h1, .chat-empty-state h2, .chat-empty-state h3,
      .chat-empty-state mat-icon, .chat-empty-state img, .chat-empty-state svg,
      .empty-state h1, .empty-state h2, .empty-state h3,
      .empty-state mat-icon, .empty-state img, .empty-state svg {
        display: none !important;
        visibility: hidden !important;
        height: 0 !important;
        min-height: 0 !important;
        margin: 0 !important;
        padding: 0 !important;
        overflow: hidden !important;
      }

      /* Pastikan bilah input chat dan komponen di dalamnya selalu terlihat dan interaktif
         kecuali saat kartu batas harian Flutter sedang mengambil alih bagian bawah. */
      html:not(.ot-flutter-limit-active) app-chat-input,
      html:not(.ot-flutter-limit-active) app-chat-input *,
      html:not(.ot-flutter-limit-active) div.chat-input-container,
      html:not(.ot-flutter-limit-active) div.chat-input-container *,
      html:not(.ot-flutter-limit-active) .input-container,
      html:not(.ot-flutter-limit-active) .input-container *,
      html:not(.ot-flutter-limit-active) form.chat-input-form,
      html:not(.ot-flutter-limit-active) form.chat-input-form *,
      html:not(.ot-flutter-limit-active) .chat-input-area,
      html:not(.ot-flutter-limit-active) .chat-input-area *,
      html:not(.ot-flutter-limit-active) .query-box-container,
      html:not(.ot-flutter-limit-active) .query-box-container *,
      html:not(.ot-flutter-limit-active) textarea,
      html:not(.ot-flutter-limit-active) textarea *,
      html:not(.ot-flutter-limit-active) [contenteditable="true"],
      html:not(.ot-flutter-limit-active) [contenteditable="true"] *,
      html:not(.ot-flutter-limit-active) [role="textbox"],
      html:not(.ot-flutter-limit-active) [role="textbox"] * {
        visibility: visible !important;
        opacity: 1 !important;
        pointer-events: auto !important;
      }

      /* Sembunyikan tombol penghitung sumber / pemilih sumber di dalam maupun di luar bilah obrolan.
         Aturan :has(...) WAJIB berdiri sendiri agar mesin CSS lama tidak menggugurkan seluruh daftar selektor (Rule 6). */
      app-chat-input button:not([type="submit"]):not([aria-label*="send" i]):not([aria-label*="kirim" i]):has(mat-icon[fonticon*="source"], mat-icon[data-mat-icon-name*="source"], mat-icon[fonticon*="filter"], mat-icon[data-mat-icon-name*="filter"]) {
        display: none !important;
        visibility: hidden !important;
        opacity: 0 !important;
        pointer-events: none !important;
        width: 0 !important;
        height: 0 !important;
        min-width: 0 !important;
        min-height: 0 !important;
        padding: 0 !important;
        margin: 0 !important;
        border: none !important;
        overflow: hidden !important;
        position: absolute !important;
        left: -9999px !important;
      }
      app-chat-input button[aria-label*="source" i],
      app-chat-input button[aria-label*="sumber" i],
      app-chat-input button[aria-label*="filter" i],
      app-chat-input .sources-button,
      app-chat-input [class*="source-button" i],
      app-chat-input [class*="sources-button" i],
      app-chat-input [class*="source-pill" i],
      app-chat-input [class*="source-count" i],
      app-chat-input [class*="sources-count" i],
      app-chat-input [class*="sources-chip" i],
      app-chat-input [class*="source-chip" i],
      app-chat-input [class*="sources-badge" i],
      app-chat-input [class*="source-badge" i],
      app-chat-input mat-chip,
      app-chat-input mat-chip-set,
      .chat-input-container button[aria-label*="source" i],
      .chat-input-container button[aria-label*="sumber" i],
      .chat-input-container [class*="source-count" i],
      .chat-input-container [class*="source-pill" i] {
        display: none !important;
        visibility: hidden !important;
        opacity: 0 !important;
        pointer-events: none !important;
        width: 0 !important;
        height: 0 !important;
        min-width: 0 !important;
        min-height: 0 !important;
        padding: 0 !important;
        margin: 0 !important;
        border: none !important;
        overflow: hidden !important;
        position: absolute !important;
        left: -9999px !important;
      }

      .chat-message-pair, .to-user-container, .to-model-container {
        margin-bottom: 18px !important;
      }
      .rendered-markdown, .chat-response {
        font-size: var(--ot-font-size, 15.5px) !important;
        line-height: 1.8 !important;
      }
      .rendered-markdown p + p, .chat-response p + p { margin-top: 1em !important; }
      .chat-panel-content, .chat-view, .conversation-container { scrollbar-width: thin; }
      .rendered-markdown { max-width: 720px; margin-inline: auto; }
      .rendered-markdown p, .rendered-markdown li { unicode-bidi: plaintext; }

      /* Sembunyikan dialog / pop-up selamat datang, onboarding pengguna baru, dan intro NotebookLM */
      app-welcome-dialog, app-onboarding-dialog,
      welcome-dialog, onboarding-dialog, ftue-dialog, app-ftue-dialog,
      whats-new-dialog, app-whats-new-dialog, app-welcome-banner,
      .welcome-dialog, .onboarding-dialog, .whats-new-dialog, .ftue-dialog,
      [class*="welcome-dialog" i], [class*="onboarding-dialog" i],
      [class*="welcome-modal" i], [class*="onboarding-modal" i],
      [class*="whats-new-dialog" i], [class*="ftue-dialog" i],
      [class*="welcome-banner" i], [class*="coachmark" i], [class*="tour-popover" i],
      [class*="feature-dialog" i], [class*="announcement-dialog" i] {
        display: none !important;
        opacity: 0 !important;
        pointer-events: none !important;
        visibility: hidden !important;
      }
    `;
    if (style.textContent !== cssText) {
      style.textContent = cssText;
    }
  }

  function removeTopToolbars() {
    const selectors = [
      'body > header', 'top-bar', '.top-bar', 'app-header', '.app-header',
      'mat-toolbar', 'mat-toolbar-row', '.notebook-header', 'app-notebook-header',
      '.project-header', 'app-project-header', 'header', '[role="banner"]',
      'app-chat-header', 'chat-header', '.chat-header', 'app-top-bar', '.mobile-header',
      'app-conversation-header', '.conversation-header', 'app-chat-panel-header', '.chat-panel-header',
      '.top-scrim', '.header-scrim', '.scroll-scrim', '[class*="scrim" i]',
      '[class*="top-gradient" i]', '[class*="scroll-gradient" i]', '[class*="header-gradient" i]',
      '[class*="fade-overlay" i]', '[class*="scroll-overlay" i]',
      '.message-actions', '.chat-actions', '.turn-actions', 'app-chat-actions', 'app-message-actions',
      '[class*="message-actions" i]', '[class*="chat-actions" i]', '[class*="turn-actions" i]',
      '.copy-button', 'button[aria-label*="copy" i]', 'button[aria-label*="salin" i]',
      'app-user-avatar', 'div[class*="gb_"]', '#gb', '#gbwa',
      '[aria-label*="Google apps" i]', '[aria-label*="Aplikasi Google" i]',
      '[aria-label*="Google Account" i]', '[aria-label*="Akun Google" i]',
      'a[href*="myaccount.google.com"]',
      'labs-tailwind-logo', 'a.logo-link', 'a[aria-label*="NotebookLM" i]', 'svg[aria-label*="NotebookLM" i]',
      'button[aria-label="Settings" i]', 'button[aria-label="Setelan" i]',
      'button[aria-label="Pengaturan" i]', 'button[aria-label="Notebook settings" i]',
      'button[aria-label*="Share" i]', 'button[aria-label*="Bagikan" i]',
      'mat-button-toggle-group',
      '.pro-badge', '[class*="pro-badge" i]', '[class*="tier-badge" i]'
    ];
    selectors.forEach(sel => {
      document.querySelectorAll(sel).forEach(el => {
        el.style.setProperty('display', 'none', 'important');
        el.style.setProperty('visibility', 'hidden', 'important');
        el.style.setProperty('height', '0px', 'important');
        el.style.setProperty('min-height', '0px', 'important');
        el.style.setProperty('max-height', '0px', 'important');
        el.style.setProperty('margin', '0px', 'important');
        el.style.setProperty('padding', '0px', 'important');
        el.style.setProperty('overflow', 'hidden', 'important');
        el.style.setProperty('opacity', '0', 'important');
        el.style.setProperty('pointer-events', 'none', 'important');
      });
    });

    // Preserve response menus, citation actions, and keyboard-accessible controls.
    // Sembunyikan tombol opsi titik tiga (more_vert / more_horiz / options) dan tombol Add (+) di luar balon pesan obrolan
    document.querySelectorAll('mat-icon, [data-mat-icon-name], svg').forEach(icon => {
      const name = (icon.getAttribute('data-mat-icon-name') || icon.getAttribute('fonticon') || icon.textContent || '').trim().toLowerCase();
      if (name === 'more_vert' || name === 'more_horiz' || name === 'add' || name === 'plus' || name === 'note_add' || name === 'post_add' || name === 'content_copy' || name === 'copy') {
        if (icon.closest(MESSAGE_GUARD)) {
          return;
        }
        const btn = icon.closest('button, [role="button"]') || icon;
        btn.style.setProperty('display', 'none', 'important');
        btn.style.setProperty('visibility', 'hidden', 'important');
        btn.style.setProperty('opacity', '0', 'important');
        btn.style.setProperty('pointer-events', 'none', 'important');
      }
    });

    // Sembunyikan tombol apapun yang berdiri sendiri di luar form yang hanya berisi teks "+"
    document.querySelectorAll('button, [role="button"]').forEach(btn => {
      if (btn.closest('textarea, [contenteditable="true"]')) return;
      if (btn.closest(MESSAGE_GUARD)) return;
      const txt = (btn.textContent || '').trim();
      if (txt === '+' || txt === '＋') {
        btn.style.setProperty('display', 'none', 'important');
        btn.style.setProperty('visibility', 'hidden', 'important');
        btn.style.setProperty('opacity', '0', 'important');
        btn.style.setProperty('pointer-events', 'none', 'important');
      }
    });

    // Sembunyikan tombol/elemen penghitung jumlah sumber di dalam bilah obrolan (mis. "(240)", "240 sources", dsb)
    document.querySelectorAll('app-chat-input button, .chat-input-container button, form button').forEach(btn => {
      if (btn.getAttribute('type') === 'submit' || btn.matches('[aria-label*="send" i], [aria-label*="kirim" i], [class*="send" i]')) {
        return;
      }
      if (btn.querySelector('mat-icon[fonticon*="send"], mat-icon[data-mat-icon-name*="send"], svg path[d*="M2.01 21L23 12 2.01 3"]')) {
        return;
      }
      const txt = (btn.textContent || '').trim();
      const aria = (btn.getAttribute('aria-label') || '').toLowerCase();
      const isSourceCounter = /^\(?\d+\)?$/.test(txt) ||
                              /\(\d+\)/.test(txt) ||
                              /\d+\s*(sumber|source|sources|مصدر|مصادر)/i.test(txt) ||
                              aria.includes('source') || aria.includes('sumber') || aria.includes('filter');
      if (isSourceCounter) {
        btn.style.setProperty('display', 'none', 'important');
        btn.style.setProperty('visibility', 'hidden', 'important');
        btn.style.setProperty('opacity', '0', 'important');
        btn.style.setProperty('pointer-events', 'none', 'important');
        btn.style.setProperty('width', '0px', 'important');
      }
    });

    // Sembunyikan lencana PRO dengan selektor spesifik (tanpa querySelectorAll(*))
    document.querySelectorAll('.pro-badge, [class*="pro-badge" i], [class*="tier-badge" i], button span, a span').forEach(el => {
      if (el.children.length === 0 && (el.textContent || '').trim().toUpperCase() === 'PRO') {
        const badge = el.closest('button, a, span, div');
        if (badge && badge !== document.body && badge.querySelectorAll('textarea, input').length === 0) {
          badge.style.setProperty('display', 'none', 'important');
        }
      }
    });

    // Sembunyikan baris header atas spesifik tanpa forced layout loop
    document.querySelectorAll('header, [role="banner"], app-top-bar, .top-bar, app-header, mat-toolbar').forEach(el => {
      if (el.children.length > 0 && el.children.length <= 10) {
        const txt = (el.textContent || '').trim().toLowerCase();
        const hasShared = txt.includes('shared') || txt.includes('dibagikan');
        const hasAvatar = el.querySelector('app-user-avatar, [aria-label*="Google Account" i]');
        const hasModeTabs = (txt.includes('sources') || txt.includes('sumber')) && (txt.includes('studio') || txt.includes('chat'));
        if ((hasShared || hasAvatar || hasModeTabs) && !el.querySelector('textarea, [contenteditable="true"], form')) {
          if (!el.matches('.chat-view, .chat-panel-content, main, [role="main"], app-root')) {
            el.style.setProperty('display', 'none', 'important');
          }
        }
      }
    });
  }

  function removeHeroCard() {
    const isComposerOrInput = el => !el || !!el.closest('app-chat-input, form, .chat-input-container, .query-box-container, textarea, [contenteditable="true"]');
    const isMessageOrBubble = el => !el || !!el.closest(MESSAGE_GUARD);

    // 1. Sembunyikan elemen guide / overview / cover melalui selektor spesifik
    const guideSelectors = [
      'app-notebook-guide', 'notebook-guide', '.notebook-guide', '[class*="notebook-guide" i]',
      'app-guide-card', '.guide-card', '[class*="guide-card" i]',
      'app-artifact-summary', '.artifact-summary', '[class*="artifact-summary" i]',
      'app-project-summary', '.project-summary', '[class*="project-summary" i]',
      'app-notebook-overview', '.notebook-overview', '[class*="notebook-overview" i]',
      'app-guide-intro', '.guide-intro', '[class*="guide-intro" i]',
      'app-notebook-intro', '.notebook-intro', '[class*="notebook-intro" i]',
      'app-project-intro', '.project-intro', '[class*="project-intro" i]',
      'app-notebook-title', 'app-project-title',
      'app-notebook-cover', '.notebook-cover', '[class*="notebook-cover" i]',
      'app-project-cover', '.project-cover', '[class*="project-cover" i]',
      'app-cover-card', '.cover-card', '[class*="cover-card" i]',
      '.cover-image-container', '[class*="cover-image" i]', '[class*="cover-container" i]',
      '.summary-card', '[class*="summary-card" i]',
      '[class*="hero-card" i]', '[class*="hero-container" i]', '[class*="hero-header" i]',
      '[class*="title-card" i]', '[class*="overview-card" i]',
      '.empty-state-header'
    ];
    guideSelectors.forEach(sel => {
      document.querySelectorAll(sel).forEach(el => {
        if (!isComposerOrInput(el) && !isMessageOrBubble(el)) {
          el.style.setProperty('display', 'none', 'important');
          el.style.setProperty('height', '0px', 'important');
          el.style.setProperty('overflow', 'hidden', 'important');
        }
      });
    });

    // 2. Deteksi kartu sampul berbasis teks spesifik "0 sumber · [tanggal]" / "X sources · [date]"
    // Lewati pindaian penuh span/p/div saat pesan obrolan sudah tampil agar tidak memicu reflow tiap 800ms.
    const hasMessagesAlready = !!document.querySelector('.to-user-container, .from-user-container, .chat-message-pair');
    if (!hasMessagesAlready) document.querySelectorAll('span, p, div, small').forEach(el => {
      if (isComposerOrInput(el) || isMessageOrBubble(el)) return;
      if (el.children.length > 2) return;
      const txt = (el.textContent || '').trim();
      if (!txt || txt.length > 60) return;

      const isSourceCount = /^\d+\s*(sumber|source|sources)\s*[·•]/i.test(txt) ||
                            ((txt.includes('sumber') || txt.includes('source')) && (txt.includes('·') || txt.includes('•')) && /\b202\d\b/.test(txt));
      if (!isSourceCount) return;

      // Temukan kartu pembungkusnya (maksimal 3 tingkat ke atas, JANGAN PERNAH menyembunyikan main/chat-view!)
      let target = el;
      for (let i = 0; i < 3 && target.parentElement; i++) {
        const parent = target.parentElement;
        if (parent === document.body || parent.matches('main, [role="main"], app-chat-view, app-chat-panel, app-chat, .chat-panel-content, .chat-view, .conversation-container, .message-list, [role="log"]')) {
          break;
        }
        if (parent.querySelector('textarea, [contenteditable="true"], form')) {
          break;
        }
        if (parent.querySelector(MESSAGE_GUARD + ', .user-turn, .model-turn')) {
          break;
        }
        target = parent;
        if (target.matches('mat-card, [class*="card" i], [class*="guide" i], [class*="hero" i], [class*="cover" i], [class*="summary" i]')) {
          break;
        }
      }
      target.style.setProperty('display', 'none', 'important');
      target.style.setProperty('height', '0px', 'important');
      target.style.setProperty('min-height', '0px', 'important');
      target.style.setProperty('max-height', '0px', 'important');
      target.style.setProperty('margin', '0px', 'important');
      target.style.setProperty('padding', '0px', 'important');
      target.style.setProperty('overflow', 'hidden', 'important');
    });

    // 3. Pastikan tab Chat selalu aktif dan sembunyikan bar tab mobile & tombol scroll
    try {
      const tabs = document.querySelectorAll('[role="tab"], button, a, [role="button"]');
      for (const tab of tabs) {
        if (isComposerOrInput(tab) || isMessageOrBubble(tab)) continue;
        const txt = (tab.textContent || '').trim().toLowerCase();
        if (txt === 'chat' || txt === 'obrolan' || txt === 'percakapan') {
          const isSelected = tab.getAttribute('aria-selected') === 'true' ||
                             tab.classList.contains('active') ||
                             tab.classList.contains('selected') ||
                             tab.classList.contains('mat-mdc-tab-active');
          if (!isSelected) {
            tab.click?.();
          }
          break;
        }
      }

      // Sembunyikan bilah tab mobile (Sources | Chat | Studio)
      const mobileTabLists = document.querySelectorAll('[role="tablist"], mat-button-toggle-group, .mobile-tabs, .mobile-nav, nav[class*="tab" i], .view-selector');
      for (const tl of mobileTabLists) {
        if (!isComposerOrInput(tl)) {
          tl.style.setProperty('display', 'none', 'important');
          tl.style.setProperty('height', '0px', 'important');
          tl.style.setProperty('padding', '0px', 'important');
          tl.style.setProperty('margin', '0px', 'important');
          tl.style.setProperty('overflow', 'hidden', 'important');
        }
      }

      // Sembunyikan tombol scroll melayang yang menabrak teks obrolan
      const scrollBtns = document.querySelectorAll('button[aria-label*="scroll" i], [class*="scroll-to-bottom" i], [class*="scroll-down" i], [class*="jump-to-bottom" i], app-scroll-button, .scroll-button');
      for (const sb of scrollBtns) {
        if (!isComposerOrInput(sb)) {
          sb.style.setProperty('display', 'none', 'important');
          sb.style.setProperty('visibility', 'hidden', 'important');
          sb.style.setProperty('opacity', '0', 'important');
          sb.style.setProperty('pointer-events', 'none', 'important');
        }
      }
    } catch (_) {}

    // 4. Panel pesan obrolan: bersihkan elemen header/cover di atas pesan pertama
    const messageSel = questionSelector + ',' + answerSelector + ', .chat-message-pair, app-chat-turn, chat-turn, app-chat-message, app-chat-response, [data-message-author-role]';
    document.querySelectorAll('.chat-panel-content, .chat-view, .conversation-container, .message-list, [role="log"]').forEach(panel => {
      const messages = [...panel.querySelectorAll(messageSel)].filter(el => !isComposerOrInput(el));
      const firstMessage = messages[0];
      if (firstMessage) {
        let prev = firstMessage.previousElementSibling;
        while (prev) {
          if (!isComposerOrInput(prev)) {
            const prevTxt = (prev.textContent || '').trim();
            const isSourceHeader = /^\d+\s*(sumber|source|sources)\s*[·•]/i.test(prevTxt) ||
                                   (prev.querySelector('img, svg, mat-icon') && !prev.matches('.user-turn, .model-turn'));
            if (prev.matches('.empty-state-header, app-notebook-guide, notebook-guide, .notebook-guide, app-guide-card, .guide-card, app-notebook-title, app-project-title, app-notebook-cover, .notebook-cover, .cover-emoji, .cover-image-container, app-artifact-summary, .artifact-summary, .summary-card, [class*="hero-header" i], [class*="intro-header" i], app-suggestion-chips, .suggestion-chips') ||
                prev.querySelector('.empty-state-header, app-notebook-cover, .cover-image-container, app-artifact-summary, .artifact-summary, .summary-card') ||
                isSourceHeader) {
              prev.style.setProperty('display', 'none', 'important');
              prev.style.setProperty('height', '0px', 'important');
              prev.style.setProperty('overflow', 'hidden', 'important');
            }
          }
          prev = prev.previousElementSibling;
        }
      } else {
        panel.querySelectorAll('.empty-state-header, app-notebook-guide, notebook-guide, .notebook-guide, app-guide-card, .guide-card, app-notebook-title, app-notebook-cover, .notebook-cover, .cover-emoji, [class*="hero-header" i], [class*="intro-header" i], app-chat-empty-state mat-icon, app-chat-empty-state img, app-chat-empty-state svg, app-empty-state mat-icon, app-empty-state img, app-empty-state svg').forEach(el => {
          if (!isComposerOrInput(el) && !isMessageOrBubble(el)) {
            el.style.setProperty('display', 'none', 'important');
            el.style.setProperty('height', '0px', 'important');
            el.style.setProperty('overflow', 'hidden', 'important');
          }
        });
      }
    });

    // Sembunyikan emoji cover / Ka'bah (🕋) dan pesan loading hanya saat belum ada obrolan aktif
    if (!hasMessagesAlready) {
      document.querySelectorAll('span, div, p, [role="img"]').forEach(el => {
        if (isComposerOrInput(el) || isMessageOrBubble(el)) return;
        if (el.children.length === 0) {
          const t = (el.textContent || '').trim();
          if (t === '🕋' || (t.includes('🕋') && t.length <= 4)) {
            el.style.setProperty('display', 'none', 'important');
          }
        }
      });

      // Sembunyikan pesan loading hanya pada leaf node
      document.querySelectorAll('app-loading-screen, .loading-container, div, p, span, h1, h2, h3, h4, h5').forEach(el => {
        if (isComposerOrInput(el) || isMessageOrBubble(el) || el.querySelector(MESSAGE_GUARD)) return;
        if (el.matches('app-loading-screen, .loading-container')) {
          el.style.setProperty('display', 'none', 'important');
          return;
        }
        if (el.children.length === 0) {
          const txt = (el.textContent || '').trim().toLowerCase();
          if (txt && txt.length < 35 && (txt === 'loading notebook...' || txt === 'memuat notebook...' || txt === 'loading notebook' || txt === 'memuat notebook' || txt.includes('loading notebook') || txt.includes('memuat notebook'))) {
            el.style.setProperty('display', 'none', 'important');
          }
        }
      });
    }
  }

  function dismissPopups() {
    try {
      const dialogs = document.querySelectorAll(
        'mat-dialog-container, .mat-mdc-dialog-container, [role="dialog"], [role="alertdialog"], [aria-modal="true"], app-welcome-dialog, app-onboarding-dialog, welcome-dialog, onboarding-dialog, ftue-dialog, app-ftue-dialog, whats-new-dialog, app-whats-new-dialog, app-welcome-banner, [class*="welcome-dialog" i], [class*="onboarding-dialog" i], [class*="whats-new" i], [class*="coachmark" i]'
      );

      const cleanButtonLabel = btn => {
        try {
          const clone = btn.cloneNode(true);
          clone.querySelectorAll('mat-icon, .mat-icon, .google-symbols, svg').forEach(n => n.remove());
          const inner = (clone.innerText || clone.textContent || '').replace(/\s+/g, ' ').trim();
          if (inner) return inner.toLowerCase();
        } catch (_) {}
        return (btn.getAttribute('aria-label') || btn.innerText || btn.textContent || '').replace(/\s+/g, ' ').trim().toLowerCase();
      };

      const DISMISS_LABELS = new Set([
        'ok', 'okay', 'oke', 'baik', 'got it', 'mengerti', 'saya mengerti', 'paham', 'understood',
        'close', 'tutup', 'dismiss', 'skip', 'lewati', 'not now', 'nanti', 'lain kali',
        'no thanks', 'tidak, terima kasih', 'lanjutkan', 'lanjut', 'continue',
        'mulai', 'mulai sekarang', 'get started', 'start', 'next', 'berikutnya', 'done', 'selesai',
        '\u062d\u0633\u0646\u064b\u0627', '\u062d\u0633\u0646\u0627', '\u062d\u0633\u0646\u0627\u064b',
        '\u0645\u0648\u0627\u0641\u0642', '\u0641\u0647\u0645\u062a', '\u0645\u062a\u0627\u0628\u0639\u0629',
        '\u0627\u0633\u062a\u0645\u0631\u0627\u0631', '\u0627\u0628\u062f\u0623', '\u0627\u0644\u0628\u062f\u0621',
        '\u062a\u062e\u0637\u064a', '\u0625\u063a\u0644\u0627\u0642', '\u0627\u063a\u0644\u0627\u0642',
        '\u062a\u0645', '\u0627\u0644\u062a\u0627\u0644\u064a', '\u0644\u064a\u0633 \u0627\u0644\u0622\u0646',
        '\u0644\u0627\u060c \u0634\u0643\u0631\u064b\u0627'
      ]);

      const DESTRUCTIVE_ACTION = /^(delete|hapus|clear|erase|discard|remove|buang|\u062d\u0630\u0641|\u0645\u0633\u062d|\u0625\u0632\u0627\u0644\u0629)$/i;
      const DESTRUCTIVE_DIALOG = /\b(delete chat|delete history|delete conversation|clear chat|clear history|delete notebook|erase chat|discard)\b|(hapus riwayat|hapus obrolan|hapus percakapan|bersihkan riwayat|bersihkan obrolan)|(\u062d\u0630\u0641\s+(\u0633\u062c\u0644|\u0627\u0644\u0645\u062d\u0627\u062f\u062b\u0629|\u0627\u0644\u062f\u0631\u062f\u0634\u0629)|\u0645\u0633\u062d\s+(\u0633\u062c\u0644|\u0627\u0644\u0645\u062d\u0627\u062f\u062b\u0629|\u0627\u0644\u062f\u0631\u062f\u0634\u0629))/i;
      const STOP_GEN_DIALOG = /(stop|hentikan|berhenti|\u0625\u064a\u0642\u0627\u0641).{0,40}(generat|respons|answer|jawab|pembuat|\u0625\u0646\u0634\u0627\u0621)/i;

      let foundPromoOrWelcome = false;
      dialogs.forEach(dialog => {
        // Jangan ganggu dialog pemilihan bahasa / menu asisten / pengaturan yang sengaja dibuka
        if (dialog.matches('configure-user-settings') ||
            dialog.querySelector('configure-user-settings, [role="menu"], .mat-mdc-menu-panel, mat-radio-group, [role="radiogroup"], mat-radio-button, mat-option, .mat-mdc-select-panel')) {
          return;
        }

        const fullText = (dialog.innerText || dialog.textContent || '').replace(/\s+/g, ' ').trim().toLowerCase();
        if (!fullText) return;

        // Jangan pernah menyentuh dialog Stop generating? (ditangani oleh notebook_skin.dart)
        if (STOP_GEN_DIALOG.test(fullText)) {
          return;
        }

        // Jangan pernah mengklik atau menyembunyikan dialog penghapusan (hapus/delete/clear).
        const buttons = [...dialog.querySelectorAll('button, [role="button"]')];
        const hasDestructiveBtn = buttons.some(b => DESTRUCTIVE_ACTION.test(cleanButtonLabel(b)));
        if (hasDestructiveBtn || DESTRUCTIVE_DIALOG.test(fullText)) {
          return;
        }

        const isWelcomeHost = dialog.matches(
          'app-welcome-dialog, app-onboarding-dialog, welcome-dialog, onboarding-dialog, ftue-dialog, app-ftue-dialog, whats-new-dialog, app-whats-new-dialog, app-welcome-banner, [class*="welcome-dialog" i], [class*="onboarding-dialog" i], [class*="whats-new" i], [class*="coachmark" i]'
        ) || !!dialog.querySelector('app-welcome-dialog, app-onboarding-dialog, welcome-dialog, onboarding-dialog, ftue-dialog, whats-new-dialog');

        const hasBrandOrOnboardingContext =
          fullText.includes('notebooklm') ||
          fullText.includes('gemini') ||
          fullText.includes('google') ||
          fullText.includes('notebook') ||
          fullText.includes('buku catatan') ||
          fullText.includes('\u062f\u0641\u062a\u0631 \u0627\u0644\u0645\u0644\u0627\u062d\u0638\u0627\u062a');
        const isWelcomeOrPromo =
          isWelcomeHost ||
          fullText.includes('selamat datang di notebooklm') ||
          fullText.includes('selamat datang di gemini') ||
          fullText.includes('welcome to notebooklm') ||
          fullText.includes('welcome to gemini') ||
          (hasBrandOrOnboardingContext && (
            fullText.includes('selamat datang') ||
            fullText.includes('welcome') ||
            fullText.includes('\u0645\u0631\u062d\u0628\u064b\u0627') ||
            fullText.includes('\u0645\u0631\u062d\u0628\u0627') ||
            fullText.includes('\u0623\u0647\u0644\u064b\u0627') ||
            fullText.includes('\u0623\u0647\u0644\u0627')
          )) ||
          fullText.includes('gemini notebook') ||
          fullText.includes('fleksibilitas dan kontrol') ||
          fullText.includes('flexibility and control') ||
          fullText.includes('batas diperbarui') ||
          fullText.includes('limits updated') ||
          fullText.includes('data anda dilindungi') ||
          fullText.includes('your data is protected') ||
          fullText.includes('\u0628\u064a\u0627\u0646\u0627\u062a\u0643 \u0645\u062d\u0645\u064a\u0629') ||
          fullText.includes('info terbaru') ||
          fullText.includes("what's new") ||
          fullText.includes('whats new') ||
          fullText.includes('yang baru') ||
          fullText.includes('fitur baru') ||
          fullText.includes('\u0645\u0627 \u0627\u0644\u062c\u062f\u064a\u062f') ||
          fullText.includes('introducing notebooklm') ||
          fullText.includes('memperkenalkan notebooklm') ||
          fullText.includes('your personalized ai') ||
          fullText.includes('ai research assistant') ||
          fullText.includes('asisten riset ai') ||
          fullText.includes('notebooklm can be inaccurate') ||
          fullText.includes('notebooklm dapat memberikan informasi yang tidak akurat') ||
          fullText.includes('get started with notebooklm') ||
          fullText.includes('mulai menggunakan notebooklm') ||
          fullText.includes('try notebooklm') ||
          fullText.includes('upgrade to notebooklm') ||
          fullText.includes('notebooklm plus');

        if (!isWelcomeOrPromo) {
          // Non-welcome dialog dengan kata penghapusan tetap dibiarkan aman.
          if (/delet|clear|erase|discard|hapus|bersihkan|\u062d\u0630\u0641|\u0645\u0633\u062d/i.test(fullText)) {
            return;
          }
          return;
        }

        // Dialog persetujuan hukum murni (berkotak centang wajib atau tanpa konteks welcome NotebookLM)
        // tidak disetujui otomatis. Namun modal "Welcome to NotebookLM" yang hanya memuat tautan kaki
        // Terms of Service dan tombol Okay/Oke/Got it tetap ditutup agar pengguna baru tidak terblokir.
        const hasUncheckedRequiredConsent = !!dialog.querySelector(
          'input[type="checkbox"]:not(:checked), mat-checkbox[aria-required="true"]:not(.mat-mdc-checkbox-checked)'
        );
        const mentionsLegal =
          fullText.includes('persyaratan layanan') ||
          fullText.includes('terms of service') ||
          fullText.includes('\u0628\u0646\u0648\u062f \u0627\u0644\u062e\u062f\u0645\u0629');
        const isNotebookWelcome =
          isWelcomeHost ||
          fullText.includes('welcome') ||
          fullText.includes('selamat datang') ||
          fullText.includes('\u0645\u0631\u062d\u0628') ||
          fullText.includes('notebooklm');
        if (mentionsLegal && (hasUncheckedRequiredConsent || !isNotebookWelcome)) {
          return;
        }

        foundPromoOrWelcome = true;
        // Klik tombol resmi Angular agar Google mencatat status onboarding selesai permanen.
        const now = Date.now();
        let clicked = false;
        for (const btn of buttons) {
          if (btn.disabled || btn.getAttribute('aria-disabled') === 'true') continue;
          const btnText = cleanButtonLabel(btn);
          const aria = (btn.getAttribute('aria-label') || '').trim().toLowerCase();
          const closeIconNode = btn.querySelector('mat-icon, .mat-icon');
          const closeIconName = closeIconNode
            ? (closeIconNode.getAttribute('data-mat-icon-name') || closeIconNode.getAttribute('fonticon') || closeIconNode.textContent || '').trim().toLowerCase()
            : '';
          // Hanya ikon tutup eksplisit (close); jangan pernah mencocokkan elemen svg acak.
          const hasCloseIcon =
            closeIconName === 'close' ||
            /^(close|tutup|dismiss|\u0625\u063a\u0644\u0627\u0642)$/i.test(aria);
          if (DISMISS_LABELS.has(btnText) || DISMISS_LABELS.has(aria) || hasCloseIcon) {
            if (!btn.__otDismissAt || now - btn.__otDismissAt > 1500) {
              btn.__otDismissAt = now;
              try { btn.click(); clicked = true; break; } catch (_) {}
            } else {
              clicked = true;
              break;
            }
          }
        }
        if (!clicked && (!dialog.__otEscAt || now - dialog.__otEscAt > 1500)) {
          dialog.__otEscAt = now;
          try {
            dialog.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', code: 'Escape', keyCode: 27, bubbles: true, cancelable: true }));
          } catch (_) {}
        }

        dialog.style.setProperty('display', 'none', 'important');
        dialog.style.setProperty('opacity', '0', 'important');
        dialog.style.setProperty('pointer-events', 'none', 'important');
        dialog.style.setProperty('visibility', 'hidden', 'important');

        const pane = dialog.closest('.cdk-overlay-pane');
        if (pane) {
          pane.style.setProperty('display', 'none', 'important');
          pane.style.setProperty('opacity', '0', 'important');
          pane.style.setProperty('pointer-events', 'none', 'important');
        }
      });

      if (foundPromoOrWelcome) {
        document.documentElement?.classList?.remove('cdk-global-scrollblock');
        document.querySelectorAll('.cdk-overlay-backdrop').forEach(bd => {
          const activeMenu = document.querySelector('[role="menu"]:not([style*="display: none"]), .mat-mdc-menu-panel:not([style*="display: none"]), configure-user-settings');
          if (!activeMenu) {
            bd.style.setProperty('display', 'none', 'important');
            bd.style.setProperty('opacity', '0', 'important');
            bd.style.setProperty('pointer-events', 'none', 'important');
          }
        });
      }
    } catch (_) {}
  }

  function removeLegacySpacers() {
    try {
      document.querySelectorAll('.ot-bottom-spacer').forEach(el => el.remove());
    } catch (_) {}
  }

  function anchorConversationInput() {
    // A disabled input still owns the layout while NotebookLM generates a response.
    const inputs = [...document.querySelectorAll('textarea, [contenteditable="true"], [role="textbox"]')];
    const enabledInputs = inputs.filter(visible);
    const input = enabledInputs.find(el => el.closest('app-chat-input, .chat-input-container, form.chat-input-form, .chat-input-area, .query-box-container, app-chat, app-chat-view, app-chat-panel, .chat-panel, .chat-view, .chat-panel-content')) || enabledInputs[0] || inputs[0];
    const oldNodes = [...document.querySelectorAll('.ot-chat-path, .ot-chat-transcript, .ot-chat-composer, .ot-chat-composer-path, .ot-chat-transcript-path')];
    const path = new Set();
    const transcripts = new Set();
    const composerPaths = new Set();
    const transcriptPaths = new Set();
    let composer = null;
    let emptyConversation = false;
    if (input) {
      const panelSelector = 'app-chat, app-chat-view, app-chat-panel, .chat-panel, .chat-view, .chat-panel-content, .conversation-container, main, [role="main"]';
      const composerSelector = 'app-chat-input, .chat-input-container, .input-container, form.chat-input-form, .chat-input-area, .query-box-container';
      composer = input.closest(composerSelector);
      // Fallback for changed upstream class names: retain the entire send control.
      if (!composer) {
        let node = input.parentElement;
        while (node && node !== document.body && !node.matches(panelSelector)) {
          if (node.querySelector('button, [role="button"]')) { composer = node; break; }
          node = node.parentElement;
        }
      }
      if (composer) {
        // Nested input wrappers belong to the composer, not to the flex path.
        while (composer.parentElement && composer.parentElement.matches(composerSelector)) {
          composer = composer.parentElement;
        }
        const ancestors = [];
        let node = composer.parentElement;
        let conversationRoot = null;
        while (node && node !== document.documentElement) {
          ancestors.push(node);
          // The first shared parent owns the transcript and input as separate rows.
          // Input-only wrappers below it must never receive flex: 1.
          const siblings = [...node.children].filter(child => child !== composer && !child.contains(composer));
          const messageBranches = siblings.filter(child =>
            child.matches('.message-list, [role="log"], .chat-panel-content, .chat-view, .conversation-container') ||
            child.querySelector(answerSelector + ',' + questionSelector));
          if (!conversationRoot && messageBranches.length) {
            conversationRoot = node;
            messageBranches.forEach(branch => {
              let scroller = branch.matches('.message-list, [role="log"], .chat-panel-content, .chat-view, .conversation-container')
                ? branch
                : branch.querySelector('.message-list, [role="log"], .chat-panel-content, .chat-view, .conversation-container, cdk-virtual-scroll-viewport');
              if (!scroller) {
                const candidates = [branch, ...branch.querySelectorAll('div, section, main')];
                for (let ci = candidates.length - 1; ci >= 0; ci--) {
                  const el = candidates[ci];
                  if (el.querySelector(answerSelector + ',' + questionSelector) && /auto|scroll/.test(getComputedStyle(el).overflowY)) {
                    scroller = el;
                    break;
                  }
                }
              }
              scroller = scroller || branch;
              transcripts.add(scroller);
              let wrapper = scroller.parentElement;
              while (wrapper && wrapper !== node) {
                transcriptPaths.add(wrapper);
                wrapper = wrapper.parentElement;
              }
            });
          }
          node = node.parentElement;
        }
        if (transcripts.size === 0) {
          const panels = document.querySelectorAll('.chat-panel-content, .chat-view, .conversation-container, .message-list, [role="log"], app-chat-view');
          for (const p of panels) {
            if (!p.contains(composer)) {
              transcripts.add(p);
              break;
            } else {
              const sibling = [...p.children].find(c => c !== composer && !c.contains(composer));
              if (sibling) {
                transcripts.add(sibling);
                break;
              }
            }
          }
        }
        emptyConversation = !conversationRoot;
        let belowRoot = !!conversationRoot;
        ancestors.forEach(ancestor => {
          if (ancestor === conversationRoot) belowRoot = false;
          path.add(ancestor);
          if (belowRoot) composerPaths.add(ancestor);
        });
        // Keep the original accessible name when removing a placeholder-only label.
        const placeholder = input.getAttribute('placeholder');
        if (placeholder) {
          if (!input.hasAttribute('aria-label') && !input.hasAttribute('aria-labelledby')) {
            input.setAttribute('aria-label', placeholder);
          }
          input.removeAttribute('placeholder');
        }
        composer.querySelectorAll('mat-label, .mat-mdc-floating-label, [data-placeholder]').forEach(label => {
          if (/^ajukan pertanyaan atau buat konten[.\s]*$/i.test(text(label))) label.style.setProperty('display', 'none', 'important');
        });
        const setImp = (el, prop, val) => {
          if (el.style.getPropertyValue(prop) !== val || el.style.getPropertyPriority(prop) !== 'important') {
            el.style.setProperty(prop, val, 'important');
          }
        };
        setImp(composer, 'margin-left', 'auto');
        setImp(composer, 'margin-right', 'auto');
        setImp(composer, 'align-self', 'center');
        setImp(composer, 'left', 'auto');
        setImp(composer, 'right', 'auto');
        setImp(composer, 'transform', 'none');
        setImp(composer, 'max-width', '720px');
        setImp(composer, 'width', 'calc(100% - 32px)');
        composer.querySelectorAll('form, .chat-input-container, .query-box-container, [class*="query-box" i], [class*="pill" i]').forEach(child => {
          setImp(child, 'margin-left', 'auto');
          setImp(child, 'margin-right', 'auto');
          setImp(child, 'align-self', 'center');
          setImp(child, 'max-width', '720px');
        });
      }
    }
    // Reconcile every pass, including empty -> messages -> cleared / replaced DOM.
    oldNodes.forEach(node => {
      if (!path.has(node)) node.classList.remove('ot-chat-path');
      if (!transcripts.has(node)) node.classList.remove('ot-chat-transcript');
      if (node !== composer) node.classList.remove('ot-chat-composer');
      if (!composerPaths.has(node)) node.classList.remove('ot-chat-composer-path');
      if (!transcriptPaths.has(node)) node.classList.remove('ot-chat-transcript-path');
    });
    path.forEach(node => { if (!node.classList.contains('ot-chat-path')) node.classList.add('ot-chat-path'); });
    transcripts.forEach(node => { if (!node.classList.contains('ot-chat-transcript')) node.classList.add('ot-chat-transcript'); });
    const limitActive = !!document.documentElement?.classList?.contains('ot-flutter-limit-active');
    const setImpPath = (el, prop, val) => {
      if (el.style.getPropertyValue(prop) !== val || el.style.getPropertyPriority(prop) !== 'important') {
        el.style.setProperty(prop, val, 'important');
      }
    };
    composerPaths.forEach(node => {
      if (!node.classList.contains('ot-chat-composer-path')) node.classList.add('ot-chat-composer-path');
      if (limitActive) {
        if (node.style.getPropertyValue('display')) node.style.removeProperty('display');
      } else {
        setImpPath(node, 'display', 'flex');
      }
      setImpPath(node, 'flex-direction', 'column');
      setImpPath(node, 'align-items', 'center');
      setImpPath(node, 'width', '100%');
      setImpPath(node, 'margin-left', 'auto');
      setImpPath(node, 'margin-right', 'auto');
    });
    transcriptPaths.forEach(node => { if (!node.classList.contains('ot-chat-transcript-path')) node.classList.add('ot-chat-transcript-path'); });
    if (composer && !composer.classList.contains('ot-chat-composer')) composer.classList.add('ot-chat-composer');
    if (composer) composer.classList.toggle('ot-chat-composer-empty', emptyConversation);
    document.querySelectorAll('.ot-chat-composer-empty').forEach(node => {
      if (node !== composer) node.classList.remove('ot-chat-composer-empty');
    });
    document.body?.classList.toggle('ot-chat-layout', !!composer);

    // Pastikan DOM bersih dari elemen spacer buatan masa lalu
    removeLegacySpacers();

    const height = Math.round(window.visualViewport ? window.visualViewport.height : window.innerHeight);
    const value = height + 'px';
    if (document.documentElement.style.getPropertyValue('--ot-chat-height') !== value) {
      document.documentElement.style.setProperty('--ot-chat-height', value);
    }
  }

  let layoutFrame = 0;
  let layoutTimer = 0;
  function scheduleConversationLayout(records) {
    if (window._otBackgroundPaused || layoutFrame || layoutTimer) return;
    if (Array.isArray(records) && records.length > 0 &&
        document.querySelector('.ot-chat-composer') &&
        document.querySelector('.ot-chat-transcript')) {
      const onlyInsideAnswers = records.every(r =>
        r.target && r.target.nodeType === 1 && r.target.closest?.('.to-user-message-card-content, .thinking-chain')
      );
      if (onlyInsideAnswers) return;
    }
    layoutTimer = setTimeout(() => {
      layoutTimer = 0;
      if (window._otBackgroundPaused || layoutFrame) return;
      layoutFrame = requestAnimationFrame(() => {
        layoutFrame = 0;
        if (!window._otBackgroundPaused) anchorConversationInput();
      });
    }, 150);
  }
  window.addEventListener('resize', () => scheduleConversationLayout());
  window.visualViewport?.addEventListener('resize', () => scheduleConversationLayout());
  const composerObserver = new MutationObserver(scheduleConversationLayout);
  composerObserver.observe(document.documentElement, {
    subtree: true, childList: true, attributes: true, attributeFilter: ['placeholder', 'disabled', 'aria-disabled']
  });

  let lastCleanAt = 0;
  function clean(force = false) {
    if (!document.documentElement) return;
    const now = Date.now();
    if (!force && now - lastCleanAt < 800) return;
    lastCleanAt = now;
    syncTheme();
    ensureStyles();
    removeTopToolbars();
    removeHeroCard();
    anchorConversationInput();
    removeLegacySpacers();
    dismissPopups();
  }

  function triggerClick(el) {
    if (!el) return false;
    try {
      el.click();
      return true;
    } catch (e) {
      try {
        return el.dispatchEvent(new MouseEvent('click', { bubbles: true, cancelable: true }));
      } catch (_) { return false; }
    }
  }

  function findOutputLanguageItem() {
    const panels = [...document.querySelectorAll('[role="menu"], .mat-mdc-menu-panel, .cdk-overlay-pane')];
    if (panels.length === 0) return null;
    const candidates = panels.flatMap(panel => [...panel.querySelectorAll('[role="menuitem"], button, mat-list-item')]);
    return candidates.find(candidate => {
      if (!candidate || !document.contains(candidate)) return false;
      const label = (candidate.getAttribute('aria-label') || candidate.innerText || candidate.textContent || '')
        .trim().replace(/\s+/g, ' ').toLowerCase();
      if (label.includes('output language') || label.includes('bahasa output') || label.includes('bahasa keluaran') || label.includes('لغة الإخراج')) {
        return true;
      }
      const icon = candidate.querySelector('mat-icon, i, [data-mat-icon-name]');
      const iconName = icon ? (icon.getAttribute('data-mat-icon-name') || icon.getAttribute('fonticon') || icon.innerText || '').trim().toLowerCase() : '';
      if ((iconName === 'language' || iconName === 'public' || iconName === 'translate') && (label.includes('language') || label.includes('bahasa') || label.includes('output') || label.includes('لغة'))) {
        return true;
      }
      return false;
    });
  }

  function findSettingsButton() {
    let btn = document.querySelector('button[aria-label*="Settings" i], button[aria-label*="Setelan" i], button[aria-label*="Pengaturan" i], button[aria-label*="Notebook settings" i], [data-action*="settings" i]');
    if (btn) return btn;
    const icons = document.querySelectorAll('mat-icon, [data-mat-icon-name]');
    for (const icon of icons) {
      const name = (icon.getAttribute('data-mat-icon-name') || icon.getAttribute('fonticon') || icon.textContent || '').trim().toLowerCase();
      if (name === 'settings' || name.includes('setting')) {
        const parentBtn = icon.closest('button, [role="button"]');
        if (parentBtn) return parentBtn;
      }
    }
    return document.querySelector('button[aria-label*="More" i], button[aria-label*="Opsi" i], button[aria-label*="options" i]');
  }

  window.otOpenLanguageSettings = function(keepHidden = false) {
    const root = document.documentElement;
    root.classList.add('ot-opening-language');

    function cleanup() {
      if (!keepHidden) root.classList.remove('ot-opening-language');
    }

    const immediate = findOutputLanguageItem();
    if (immediate) {
      triggerClick(immediate);
      cleanup();
      return true;
    }

    const settings = findSettingsButton();
    if (!settings) {
      root.classList.remove('ot-opening-language');
      return false;
    }

    if (!triggerClick(settings)) {
      root.classList.remove('ot-opening-language');
      return false;
    }

    const deadline = Date.now() + 2500;
    const interval = setInterval(() => {
      const item = findOutputLanguageItem();
      if (item) {
        clearInterval(interval);
        triggerClick(item);
        cleanup();
        return;
      }
      if (Date.now() > deadline) {
        clearInterval(interval);
        root.classList.remove('ot-opening-language');
      }
    }, 25);

    return true;
  };
  var otOpenLanguageSettings = window.otOpenLanguageSettings;
  window.otSendPrompt = function(promptText) {
    if (!promptText || typeof promptText !== 'string') return false;
    const input = document.querySelector('textarea, [contenteditable="true"], [role="textbox"], input[type="text"]');
    if (!input) return false;
    userPausedFollow = false;
    input.focus();
    if (input.tagName.toLowerCase() === 'textarea' || input.tagName.toLowerCase() === 'input') {
      input.value = promptText;
      input.dispatchEvent(new Event('input', { bubbles: true }));
      input.dispatchEvent(new Event('change', { bubbles: true }));
    } else {
      input.innerText = promptText;
      input.dispatchEvent(new Event('input', { bubbles: true }));
    }
    setTimeout(() => {
      const sendBtn = document.querySelector('button[aria-label*="send" i], button[aria-label*="kirim" i], [data-action*="send" i], button.send-button, form button[type="submit"]');
      if (sendBtn && !sendBtn.disabled) {
        sendBtn.click();
      } else {
        input.dispatchEvent(new KeyboardEvent('keydown', { key: 'Enter', code: 'Enter', keyCode: 13, which: 13, bubbles: true }));
      }
    }, 60);
    return true;
  };
  function conversationList() {
    const nodes = [...document.querySelectorAll(questionSelector + ',' + answerSelector)].filter(visible);
    const list = [];
    const seen = new Set();
    nodes.forEach(node => {
      const val = answerText(node);
      if (!val || seen.has(val)) return;
      const isQuestion = node.matches(questionSelector) || !!node.closest(questionSelector);
      list.push({ isUser: isQuestion, text: val });
      seen.add(val);
    });
    return JSON.stringify(list);
  }
  window.otGetConversationList = conversationList;

  function isStillLoading() {
    const spinners = document.querySelectorAll('mat-spinner, mat-progress-spinner, mat-progress-bar, app-loading-screen');
    for (const s of spinners) {
      if (s.offsetWidth > 0 && s.offsetHeight > 0 && getComputedStyle(s).display !== 'none' && getComputedStyle(s).visibility !== 'hidden') {
        return true;
      }
    }
    return false;
  }

  function hasLiveChatSurface() {
    if (document.querySelector('omnibar, app-chat-input, .to-user-container, .from-user-container, .chat-message-pair, chat-message')) {
      return true;
    }
    const inputs = [...document.querySelectorAll('textarea, [contenteditable="true"], [role="textbox"]')];
    return inputs.some(input => {
      const hint = [input.getAttribute('placeholder'), input.getAttribute('aria-label'), input.getAttribute('name'), input.id].filter(Boolean).join(' ').toLowerCase();
      if (/message\s*\(optional\)|pesan\s*\(opsional\)|request.?access|minta.?akses|رسالة\s*\(اختياري\)/.test(hint)) return false;
      return visible(input) && !!input.closest('.query-box-container, .chat-input-container, .input-group, omnibar, app-chat-input');
    });
  }

  function accessDenied() {
    // Halaman penolakan akses Google tidak pernah memiliki kolom chat atau balon percakapan.
    // Jika ruang chat sudah ada, jangan pindai body.innerText agar kosakata fikih
    // seperti "minta izin" atau "tidak memiliki izin" di riwayat chat tidak memicu loop reload.
    if (hasLiveChatSurface()) return false;

    const title = (document.title || '').toLowerCase();
    const hasElementMatch = !!document.querySelector(
      '[aria-label*="Request access" i], [aria-label*="Minta akses" i], [aria-label*="Ask for access" i], [aria-label*="طلب الوصول"], app-access-denied, div[class*="access-denied" i], button[class*="request-access" i]'
    );
    const hasRequestButton = [...document.querySelectorAll('button, [role="button"], a')].some(el => {
      if (!visible(el)) return false;
      const lbl = (el.getAttribute('aria-label') || el.innerText || el.textContent || '').trim().toLowerCase();
      return /^(request access|minta akses|ask for access|طلب الوصول)$/.test(lbl);
    });
    if (hasElementMatch || hasRequestButton) return true;

    const body = (document.body?.innerText || '').toLowerCase();
    const hasTextMatch =
      /anda memerlukan akses|buku catatan tidak ditemukan|tidak dapat membuka notebook|you need access|you don['’]t have access|do not have access|don['’]t have permission|access denied|notebook not found|unable to open notebook|تحتاج إلى إذن للوصول|تعذّ?ر فتح/.test(body) ||
      /anda memerlukan akses|you need access|access denied|request access|تحتاج إلى إذن|طلب الوصول/.test(title);
    return hasTextMatch;
  }
  function isRequestAccessInput(input) {
    if (!input) return false;
    if (input.closest('omnibar, app-chat-input, .query-box-container, .chat-input-container, .input-group')) {
      return false;
    }
    const hint = [
      input.getAttribute('placeholder'),
      input.getAttribute('aria-label'),
      input.getAttribute('name'),
      input.id
    ].filter(Boolean).join(' ').toLowerCase();
    if (/message\s*\(optional\)|pesan\s*\(opsional\)|request.?access|minta.?akses|رسالة\s*\(اختياري\)/.test(hint)) {
      return true;
    }
    const form = input.closest('form, [role="dialog"]');
    if (form && !form.querySelector('.to-user-container, .from-user-container, chat-message')) {
      const formTxt = (form.innerText || '').toLowerCase();
      if (/anda memerlukan akses|minta akses|you need access|request access|ask for access|تحتاج إلى إذن|طلب الوصول/.test(formTxt)) {
        return true;
      }
    }
    return false;
  }
  function ready() {
    if (accessDenied()) return false;
    // Other panels may keep a source/upload spinner running after chat is usable.
    return inputReady();
  }
  function inputReady() {
    if (accessDenied()) return false;
    // The page can contain a hidden or disabled input before the live composer.
    const inputs = [...document.querySelectorAll('textarea, [contenteditable="true"], [role="textbox"]')];
    return inputs.some(input => {
      if (input.disabled || input.getAttribute('aria-disabled') === 'true') return false;
      if (isRequestAccessInput(input)) return false;
      return visible(input) || (input.offsetWidth > 0 && getComputedStyle(input).display !== 'none');
    });
  }
window.otDeleteChatHistory = async function() {
  // Let NotebookLM remove its own messages after the provider action. Never
  // simulate deletion by removing DOM nodes: failed requests must remain visible.
  const pause = () => new Promise(resolve => setTimeout(resolve, 120));
  const noticeSelector = '[role="status"], [role="alert"], .mat-mdc-snack-bar-label';
  const initialNotices = new Map([...document.querySelectorAll(noticeSelector)]
    .map(el => [el, el.innerText || el.textContent || '']));
  const messages = () => [...document.querySelectorAll(questionSelector + ',' + answerSelector)].filter(visible);
  if (!messages().length) return inputReady();
  const chatLabel = /chat|history|riwayat|obrolan|percakapan|محادث|سجل/i;
  const deleteLabel = /delete|hapus|clear|refresh|reset|حذف|مسح/i;
  const safeClick = (el) => {
    if (!el || !el.isConnected || el.disabled || el.getAttribute('aria-disabled') === 'true') return false;
    try {
      if (typeof triggerClick === 'function' && visible(el)) {
        if (triggerClick(el)) return true;
      }
    } catch (_) {}
    try {
      el.click();
      return true;
    } catch (_) {
      return false;
    }
  };
  function findDeleteMenuItem() {
    const candidates = [...document.querySelectorAll(
      '[role="menuitem"], .mat-mdc-menu-panel button, .cdk-overlay-pane button, mat-list-item, button[aria-label*="Delete chat" i], button[aria-label*="Hapus riwayat" i], button[aria-label*="Refresh" i]'
    )];
    return candidates.find(item => {
      if (!item.isConnected || item.disabled) return false;
      const label = (item.getAttribute('aria-label') || item.innerText || item.textContent || '').trim();
      return deleteLabel.test(label) && chatLabel.test(label);
    });
  }
  let item = findDeleteMenuItem();
  if (!item) {
    // Catatan: tombol opsi titik tiga NotebookLM disembunyikan oleh CSS ot-hide (display:none),
    // sehingga kita sengaja tidak memfilter dengan visible(button) saat mencarinya di DOM.
    const options = [...document.querySelectorAll(
      'button[aria-label*="More" i], button[aria-label*="Opsi" i], button[aria-label*="options" i], button[aria-label*="chat options" i], button[aria-label*="menu" i], button[aria-label*="lainnya" i], app-chat-header button, .chat-header button, [class*="chat-header" i] button'
    )];
    document.querySelectorAll('mat-icon, [data-mat-icon-name]').forEach(icon => {
      const name = (icon.getAttribute('data-mat-icon-name') || icon.getAttribute('fonticon') || icon.textContent || '').trim().toLowerCase();
      const button = icon.closest('button, [role="button"]');
      if ((name === 'more_vert' || name === 'more_horiz' || name === 'refresh' || name === 'delete' || name === 'delete_outline') && button && !options.includes(button)) {
        options.push(button);
      }
    });
    const menuDeadline = Date.now() + 3500;
    for (const button of options) {
      if (Date.now() >= menuDeadline) break;
      if (!button.isConnected || button.disabled) continue;
      if (!safeClick(button)) continue;
      for (let attempt = 0; attempt < 6 && !item; attempt++) {
        await pause();
        item = findDeleteMenuItem();
      }
      if (item) break;
    }
  }
  if (!item || !safeClick(item)) return false;

  let confirmed = false;
  const confirmDeadline = Date.now() + 3500;
  while (Date.now() < confirmDeadline && !confirmed) {
    const dialogs = [...document.querySelectorAll('mat-dialog-container, [role="dialog"], [role="alertdialog"]')].filter(d => d.isConnected);
    for (const dialog of dialogs) {
      const label = dialog.innerText || dialog.textContent || '';
      if (!deleteLabel.test(label) && !chatLabel.test(label)) continue;
      const button = [...dialog.querySelectorAll('button, [role="button"]')].find(button => {
        if (!button.isConnected || button.disabled) return false;
        const lbl = (button.getAttribute('aria-label') || button.innerText || button.textContent || '').trim();
        return /^(delete|hapus|clear|confirm|konfirmasi|continue|lanjutkan|ok|ya|حذف|مسح|تأكيد)$/i.test(lbl);
      });
      if (button) { confirmed = safeClick(button); break; }
    }
    // Sebagian versi NotebookLM langsung menghapus tanpa dialog konfirmasi
    if (!confirmed && dialogs.length === 0 && messages().length === 0) {
      confirmed = true;
      break;
    }
    if (!confirmed) await pause();
  }
  if (!confirmed) return false;

  const completionDeadline = Date.now() + 8000;
  let emptySince = null;
  while (Date.now() < completionDeadline) {
    const dialogOpen = [...document.querySelectorAll('mat-dialog-container, [role="dialog"], [role="alertdialog"]')].some(visible);
    const notices = [...document.querySelectorAll(noticeSelector)]
      .filter(el => visible(el) && initialNotices.get(el) !== (el.innerText || el.textContent || ''))
      .map(el => el.innerText || el.textContent || '');
    if (notices.some(label => /failed|error|try again|could not|not deleted|gagal|kesalahan|tidak.{0,20}(dihapus|terhapus)|تعذّر|خطأ/i.test(label))) return false;
    const providerConfirmed = notices.some(label => chatLabel.test(label) &&
      /\b(deleted|cleared|dihapus|terhapus|dibersihkan)\b|تم.{0,15}(حذف|مسح)/i.test(label));
    if (!dialogOpen && inputReady() && messages().length === 0) {
      if (emptySince === null) emptySince = Date.now();
      const settledMs = providerConfirmed ? 600 : 1200;
      if (Date.now() - emptySince >= settledMs) return true;
    } else {
      emptySince = null;
    }
    await pause();
  }
  return false;
};

window.otClearChat = window.otDeleteChatHistory;

window.otNotebook = {
  clean,
  activate: () => { presentationEnabled = true; clean(true); },
  ready,
  inputReady,
  probe: () => accessDenied() ? 'denied' : (inputReady() ? 'ready' : 'loading'),
  latest,
  conversation,
  conversationList,
  accessDenied,
  setTheme: syncTheme,
  openLanguageSettings: window.otOpenLanguageSettings,
  deleteChatHistory: window.otDeleteChatHistory,
  clearChat: window.otClearChat
};
let scheduled = false;
let isGenerating = false;
let lastAnswerText = '';
let userPausedFollow = false;
let followScheduled = false;

function chatScrollHost() {
  const primary = document.querySelector('.ot-chat-transcript, .chat-panel-content');
  if (primary && primary.scrollHeight > primary.clientHeight + 8) return primary;
  const candidates = document.querySelectorAll('.chat-view, .conversation-container, .message-list, [role="log"], mat-sidenav-content, main');
  for (const candidate of candidates) {
    if (candidate.closest('.ot-chat-transcript')) continue;
    if (candidate.scrollHeight > candidate.clientHeight + 24) return candidate;
  }
  return primary || document.scrollingElement;
}

function followLatestAnswer(force = false) {
  if ((!force && userPausedFollow) || followScheduled) return;
  followScheduled = true;
  requestAnimationFrame(() => {
    followScheduled = false;
    const host = chatScrollHost();
    if (!host) return;
    if (!force) {
      if (userPausedFollow) return;
      const distFromBottom = host.scrollHeight - host.scrollTop - host.clientHeight;
      if (distFromBottom > 180) {
        userPausedFollow = true;
        return;
      }
    }
    host.scrollTop = host.scrollHeight;
  });
}

document.addEventListener('touchstart', event => {
  const host = chatScrollHost();
  if (host && host.contains(event.target)) userPausedFollow = true;
}, {passive: true, capture: true});
document.addEventListener('wheel', event => {
  if (event.deltaY < 0) userPausedFollow = true;
}, {passive: true, capture: true});
window.addEventListener('scroll', event => {
  const host = chatScrollHost();
  if (!host || (event.target !== host && event.target !== document)) return;
  const distFromBottom = host.scrollHeight - host.scrollTop - host.clientHeight;
  if (distFromBottom > 120) {
    userPausedFollow = true;
  } else if (distFromBottom < 36) {
    userPausedFollow = false;
  }
}, {passive: true, capture: true});
document.addEventListener('click', event => {
  if (event.target.closest?.('.submit-button, button[type="submit"], button[aria-label*="send" i], button[aria-label*="kirim" i], .send-button, form button')) {
    userPausedFollow = false;
    setTimeout(() => followLatestAnswer(true), 50);
    setTimeout(() => followLatestAnswer(true), 250);
  }
}, true);
document.addEventListener('keydown', event => {
  if (event.key === 'Enter' && !event.shiftKey && event.target?.closest?.('textarea, [contenteditable="true"], [role="textbox"]')) {
    userPausedFollow = false;
    setTimeout(() => followLatestAnswer(true), 80);
  }
}, true);

function checkGenerationState() {
  const stopBtn = document.querySelector('button[aria-label*="Stop" i], button[aria-label*="Hentikan" i], [data-action*="stop" i]');
  const currentlyGenerating = !!(stopBtn && stopBtn.offsetParent !== null);

  // Jika sedang idle dan tidak menghasilkan jawaban, segera keluar (0% CPU saat diam)
  if (!currentlyGenerating && !isGenerating) return;

  const currentAnswer = latest();

  if (currentlyGenerating && !isGenerating) {
    isGenerating = true;
    lastAnswerText = currentAnswer;
    followLatestAnswer();
    if (window.flutter_inappwebview?.callHandler) {
      window.flutter_inappwebview.callHandler('otAnswerState', { state: 'generating', text: currentAnswer });
    }
  } else if (isGenerating) {
    if (currentAnswer && currentAnswer !== lastAnswerText) {
      lastAnswerText = currentAnswer;
      followLatestAnswer();
      if (window.flutter_inappwebview?.callHandler) {
        window.flutter_inappwebview.callHandler('otAnswerChunk', { text: currentAnswer });
      }
    }
    if (!currentlyGenerating) {
      isGenerating = false;
      if (window.flutter_inappwebview?.callHandler) {
        window.flutter_inappwebview.callHandler('otAnswerState', { state: 'completed', text: currentAnswer });
      }
    }
  }
}

// Blokir pintasan reload (Cmd+R, Ctrl+R, F5) agar layout webview tidak ter-reset
window.addEventListener('keydown', function(event) {
  const isR = event.key === 'r' || event.key === 'R' || event.keyCode === 82;
  if ((event.metaKey || event.ctrlKey) && isR) {
    event.preventDefault();
    event.stopPropagation();
    return false;
  }
  if (event.key === 'F5' || event.keyCode === 116) {
    event.preventDefault();
    event.stopPropagation();
    return false;
  }
}, true);

let _otBackgroundPaused = false;
window._otBackgroundPaused = false;
window.otSetBackgroundPaused = function(paused) {
  _otBackgroundPaused = !!paused;
  window._otBackgroundPaused = _otBackgroundPaused;
  if (!paused) {
    clean(true);
    scheduleConversationLayout();
  }
};
window.otSetSuspended = window.otSetBackgroundPaused;

// Gunakan debounce 300ms untuk clean() agar hemat CPU, tetapi dismissPopups() berjalan
// instan tanpa menunggu throttle 800ms begitu overlay/dialog muncul di DOM (anti-flash Welcome).
const observer = new MutationObserver(() => {
  if (_otBackgroundPaused) return;
  if (document.querySelector('mat-dialog-container, .mat-mdc-dialog-container, [role="dialog"], [aria-modal="true"], app-welcome-dialog, app-onboarding-dialog')) {
    dismissPopups();
  }
  if (scheduled) return;
  scheduled = true;
  setTimeout(() => {
    scheduled = false;
    if (_otBackgroundPaused) return;
    clean();
    checkGenerationState();
  }, 300);
});
observer.observe(document.body || document.documentElement, {subtree:true, childList:true});
var _otMenuIsOpen = false;
function _otDismiss() {
  if (!_otMenuIsOpen) return;
  _otMenuIsOpen = false;
  try {
    var el = document.getElementById('ot-menu-backdrop');
    if (el) el.remove();
  } catch (_) {}
  try {
    if (window.flutter_inappwebview && typeof window.flutter_inappwebview.callHandler === 'function') {
      window.flutter_inappwebview.callHandler('otDismissMenu');
    }
  } catch (_) {}
}

function _otHandleOutsideInteraction(e) {
  if (!_otMenuIsOpen) return;
  try {
    e.preventDefault();
    e.stopPropagation();
    if (typeof e.stopImmediatePropagation === 'function') {
      e.stopImmediatePropagation();
    }
  } catch (_) {}
  _otDismiss();
}

window.otSetMenuOpen = function(isOpen) {
  _otMenuIsOpen = !!isOpen;
  try {
    var old = document.getElementById('ot-menu-backdrop');
    if (old) old.remove();
  } catch (_) {}

  if (typeof window.removeEventListener === 'function') {
    window.removeEventListener('pointerdown', _otHandleOutsideInteraction, true);
    window.removeEventListener('mousedown', _otHandleOutsideInteraction, true);
    window.removeEventListener('touchstart', _otHandleOutsideInteraction, true);
    window.removeEventListener('click', _otHandleOutsideInteraction, true);
  }

  if (_otMenuIsOpen) {
    if (typeof window.addEventListener === 'function') {
      window.addEventListener('pointerdown', _otHandleOutsideInteraction, true);
      window.addEventListener('mousedown', _otHandleOutsideInteraction, true);
      window.addEventListener('touchstart', _otHandleOutsideInteraction, true);
      window.addEventListener('click', _otHandleOutsideInteraction, true);
    }
    try {
      if (document && document.body && typeof document.createElement === 'function' && typeof document.body.appendChild === 'function') {
        var backdrop = document.createElement('div');
        backdrop.id = 'ot-menu-backdrop';
        backdrop.setAttribute('style', 'position:fixed!important;top:0!important;left:0!important;width:100vw!important;height:100vh!important;z-index:2147483647!important;background:transparent!important;cursor:default!important;-webkit-tap-highlight-color:transparent!important;');
        backdrop.addEventListener('pointerdown', _otHandleOutsideInteraction, true);
        backdrop.addEventListener('mousedown', _otHandleOutsideInteraction, true);
        backdrop.addEventListener('touchstart', _otHandleOutsideInteraction, true);
        backdrop.addEventListener('click', _otHandleOutsideInteraction, true);
        document.body.appendChild(backdrop);
      }
    } catch (_) {}
  }
};

ensureStyles();
clean();
dismissPopups();
var _otPopupCounter = 0;
var _otPopupTimer = setInterval(function() {
  if (_otBackgroundPaused) return;
  dismissPopups();
  _otPopupCounter++;
  if (_otPopupCounter > 120) clearInterval(_otPopupTimer);
}, 250);
})();
''';
