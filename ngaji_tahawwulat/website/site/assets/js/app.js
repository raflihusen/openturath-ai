/* ==========================================================================
   Maktabah Fikih Tahawwulat — Interactive Client Engine (Audited & Refined)
   - Zero-smear Light/Dark switch
   - Native inert focus-trap for Drawer & Modal (WCAG 2.4.3)
   - ARIA APG keyboard arrow navigation on Tablist (RTL-aware)
   - Live 4-paper & 1/2-page RTL Reader + Normalized Arabic/Latin Search
   - 56-book filter + RTL-aware Viewport-Filtered FLIP Morph (dynamic will-change)
   - Lazy-loaded Book Detail & Fahrasah Drawer + Install Guide Modal
   ========================================================================== */
(() => {
  "use strict";

  const root = document.documentElement;
  const reducedMotion = () =>
    window.matchMedia && window.matchMedia("(prefers-reduced-motion: reduce)").matches;

  const i18nEl = document.getElementById("maktabah-i18n");
  const T = i18nEl ? JSON.parse(i18nEl.textContent || "{}") : {};

  const AR_DIACRITICS = /[\u0610-\u061A\u064B-\u065F\u0670\u06D6-\u06ED\u0640]/g;
  function normalizeText(str) {
    if (!str) return "";
    return String(str)
      .replace(AR_DIACRITICS, "")
      .replace(/[أإآٱ]/g, "ا")
      .replace(/ة/g, "ه")
      .replace(/ى/g, "ي")
      .replace(/ؤ/g, "و")
      .replace(/ئ/g, "ي")
      .replace(/\s+/g, " ")
      .trim()
      .toLowerCase();
  }

  function escapeHtml(s) {
    return String(s || "")
      .replace(/&/g, "&amp;")
      .replace(/</g, "&lt;")
      .replace(/>/g, "&gt;")
      .replace(/"/g, "&quot;");
  }

  // --------------------------------------------------------------------------
  // 1. Light / Dark Theme Switch (Zero Transition Smear)
  // --------------------------------------------------------------------------
  const THEME_KEY = "maktabah_theme_v1";
  function applyTheme(mode, suppressTransitions) {
    if (suppressTransitions) {
      root.classList.add("theme-switching");
    }
    if (mode === "dark") {
      root.setAttribute("data-theme", "dark");
    } else {
      root.removeAttribute("data-theme");
    }
    if (suppressTransitions) {
      void root.offsetWidth;
      requestAnimationFrame(() => root.classList.remove("theme-switching"));
    }
  }

  const savedTheme = (() => {
    try {
      return localStorage.getItem(THEME_KEY);
    } catch (_) {
      return null;
    }
  })();

  if (savedTheme) {
    applyTheme(savedTheme, true);
  } else if (window.matchMedia && window.matchMedia("(prefers-color-scheme: dark)").matches) {
    applyTheme("dark", true);
  }

  document.querySelectorAll("[data-theme-toggle]").forEach((btn) => {
    btn.addEventListener("click", () => {
      const next = root.getAttribute("data-theme") === "dark" ? "light" : "dark";
      applyTheme(next, true);
      try {
        localStorage.setItem(THEME_KEY, next);
      } catch (_) {}
    });
  });

  // --------------------------------------------------------------------------
  // 2. Mobile Sheet Navigation
  // --------------------------------------------------------------------------
  const menuBtn = document.querySelector("[data-menu-toggle]");
  const mobileSheet = document.getElementById("mobile-sheet");

  function setSheetOpen(open) {
    if (!menuBtn || !mobileSheet) return;
    menuBtn.setAttribute("aria-expanded", open ? "true" : "false");
    if (open) {
      mobileSheet.hidden = false;
      requestAnimationFrame(() => mobileSheet.classList.add("open"));
    } else {
      mobileSheet.classList.remove("open");
      setTimeout(() => {
        if (!mobileSheet.classList.contains("open")) mobileSheet.hidden = true;
      }, 180);
    }
  }

  if (menuBtn && mobileSheet) {
    menuBtn.addEventListener("click", () => {
      const isOpen = menuBtn.getAttribute("aria-expanded") === "true";
      setSheetOpen(!isOpen);
    });
    document.addEventListener("click", (e) => {
      if (
        menuBtn.getAttribute("aria-expanded") === "true" &&
        !mobileSheet.contains(e.target) &&
        !menuBtn.contains(e.target)
      ) {
        setSheetOpen(false);
      }
    });
  }

  // --------------------------------------------------------------------------
  // 3. Subtle Non-Blocking Editorial Reveal (Below the Fold Only)
  // --------------------------------------------------------------------------
  const reveals = document.querySelectorAll(".rv");
  if (reveals.length && !reducedMotion() && "IntersectionObserver" in window) {
    document.body.classList.add("js-ready");
    const io = new IntersectionObserver(
      (entries) => {
        entries.forEach((en) => {
          if (en.isIntersecting) {
            en.target.classList.add("in");
            io.unobserve(en.target);
          }
        });
      },
      { rootMargin: "0px 0px -8% 0px", threshold: 0.04 }
    );
    reveals.forEach((el) => io.observe(el));
  } else {
    reveals.forEach((el) => el.classList.add("in"));
  }

  // --------------------------------------------------------------------------
  // 4. OS Auto-Detection & One-Click Clipboard Copy
  // --------------------------------------------------------------------------
  function detectOS() {
    const ua = (navigator.userAgent || "").toLowerCase();
    const plat = (navigator.platform || "").toLowerCase();
    if (/android/.test(ua)) return "android";
    if (/mac|iphone|ipad/.test(plat) || /mac os/.test(ua)) return "macos";
    if (/win/.test(plat) || /windows/.test(ua)) return "windows";
    if (/linux/.test(plat) || /linux/.test(ua)) return "linux";
    return "android";
  }

  const os = detectOS();
  const osNames = { android: "Android", macos: "macOS", windows: "Windows", linux: "Linux" };

  document.querySelectorAll(".plat-card[data-platform]").forEach((card) => {
    if (card.getAttribute("data-platform") === os) {
      card.classList.add("recommended");
    }
  });

  const heroOsLabel = document.querySelector("[data-os-hero-label]");
  if (heroOsLabel && T.download && T.download.btn_download_now) {
    const prep = T.lang === "en" ? "for" : T.lang === "ar" ? "لنظام" : "untuk";
    heroOsLabel.textContent = `${T.download.btn_download_now} ${prep} ${osNames[os]}`;
  }

  async function copyText(str, btn) {
    if (!str) return;
    try {
      await navigator.clipboard.writeText(str);
    } catch (_) {
      const ta = document.createElement("textarea");
      ta.value = str;
      ta.className = "sr-only";
      document.body.appendChild(ta);
      ta.select();
      document.execCommand("copy");
      ta.remove();
    }
    if (btn) {
      const orig = btn.dataset.origLabel || btn.textContent;
      btn.dataset.origLabel = orig;
      btn.textContent = btn.dataset.copiedLabel || (T.download && T.download.copied) || "Copied";
      clearTimeout(btn._copyTimer);
      btn._copyTimer = setTimeout(() => {
        btn.textContent = orig;
      }, 1800);
    }
  }

  document.addEventListener("click", (e) => {
    const btn = e.target.closest("[data-copy]");
    if (!btn) return;
    copyText(btn.getAttribute("data-copy"), btn);
  });

  // --------------------------------------------------------------------------
  // 5. Shared Overlay Manager with Native inert Focus Trap (WCAG 2.4.3)
  // --------------------------------------------------------------------------
  const bgRegions = [
    document.querySelector(".site-header"),
    document.getElementById("mobile-sheet"),
    document.getElementById("main-content"),
    document.querySelector(".site-footer"),
  ].filter(Boolean);

  const backdrop = document.querySelector("[data-backdrop]");
  const drawer = document.querySelector("[data-drawer]");
  const drawerTitle = document.getElementById("drawer-title");
  const drawerBody = document.querySelector("[data-drawer-body]");
  const guideModal = document.querySelector("[data-guide-modal]");
  const guideTitle = document.getElementById("guide-modal-title");
  const guideBody = document.querySelector("[data-guide-body]");

  let lastTrigger = null;

  function setBackgroundInert(isInert) {
    bgRegions.forEach((el) => {
      if ("inert" in el) {
        el.inert = isInert;
      } else if (isInert) {
        el.setAttribute("aria-hidden", "true");
      } else {
        el.removeAttribute("aria-hidden");
      }
    });
  }

  function closeAllOverlays() {
    if (backdrop) backdrop.classList.remove("open");
    if (drawer) {
      drawer.classList.remove("open");
      setTimeout(() => {
        if (!drawer.classList.contains("open")) drawer.hidden = true;
      }, 260);
    }
    if (guideModal) {
      guideModal.classList.remove("open");
      setTimeout(() => {
        if (!guideModal.classList.contains("open")) guideModal.hidden = true;
      }, 180);
    }
    setBackgroundInert(false);
    document.body.style.overflow = "";
    if (lastTrigger && typeof lastTrigger.focus === "function") {
      lastTrigger.focus();
      lastTrigger = null;
    }
  }

  if (backdrop) backdrop.addEventListener("click", closeAllOverlays);
  document.querySelectorAll("[data-close-overlays]").forEach((btn) => {
    btn.addEventListener("click", closeAllOverlays);
  });

  document.addEventListener("keydown", (e) => {
    if (e.key === "Escape") {
      setSheetOpen(false);
      closeAllOverlays();
    }
  });

  function openGuideModal(platformId, triggerEl) {
    if (!guideModal || !guideTitle || !guideBody) return;
    const guides = (T.download && T.download.guides) || {};
    const info = guides[platformId] || guides.android;
    if (!info) return;

    setSheetOpen(false);
    lastTrigger = triggerEl || document.activeElement;
    guideTitle.textContent = info.title;
    const stepsHtml = (info.steps || []).map((s) => `<li>${escapeHtml(s)}</li>`).join("");
    const cmdHtml = info.cmd
      ? `<div class="cmd-box"><code class="ltr">${escapeHtml(info.cmd)}</code><button type="button" class="copy-mini" data-copy="${escapeHtml(info.cmd)}" data-copied-label="${escapeHtml(T.download.copied)}">${escapeHtml(T.download.modal_copy_cmd)}</button></div>`
      : "";

    guideBody.innerHTML = `<p class="muted-sm">${escapeHtml(T.download.modal_subtitle)}</p>
      <ol class="modal-steps">${stepsHtml}</ol>${cmdHtml}`;

    setBackgroundInert(true);
    if (backdrop) backdrop.classList.add("open");
    guideModal.hidden = false;
    document.body.style.overflow = "hidden";
    requestAnimationFrame(() => {
      guideModal.classList.add("open");
      const closeBtn = guideModal.querySelector("[data-close-overlays]");
      if (closeBtn) closeBtn.focus();
    });
  }

  document.addEventListener("click", (e) => {
    const gBtn = e.target.closest("[data-open-guide]");
    if (gBtn) {
      openGuideModal(gBtn.getAttribute("data-open-guide"), gBtn);
      return;
    }
    const dlLink = e.target.closest("[data-post-dl-guide]");
    if (dlLink) {
      const pid = dlLink.getAttribute("data-post-dl-guide");
      setTimeout(() => openGuideModal(pid, dlLink), 350);
    }
  });

  // --------------------------------------------------------------------------
  // 6. Lazy-Loaded Book Detail & Real Fahrasah Drawer
  // --------------------------------------------------------------------------
  let catalogCache = null;
  const tocCache = new Map();

  async function loadCatalog() {
    if (catalogCache) return catalogCache;
    const res = await fetch("../assets/data/catalog.json");
    if (!res.ok) throw new Error("Catalog load failed");
    const list = await res.json();
    catalogCache = new Map(list.map((b) => [b.id, b]));
    return catalogCache;
  }

  async function loadToc(bookId) {
    if (tocCache.has(bookId)) return tocCache.get(bookId);
    const res = await fetch(`../assets/data/tocs/${encodeURIComponent(bookId)}.json`);
    if (!res.ok) throw new Error("TOC load failed");
    const entries = await res.json();
    tocCache.set(bookId, entries);
    return entries;
  }

  function renderTocRows(entries, query) {
    const q = normalizeText(query);
    const filtered = q
      ? entries.filter((item) => normalizeText(item[1]).includes(q))
      : entries;

    if (!filtered.length) {
      return `<div class="state-box"><strong>${escapeHtml(T.catalog.drawer_toc_empty)}</strong></div>`;
    }

    const capped = filtered.slice(0, 260);
    const rows = capped
      .map(([lvl, title, page]) => {
        const cls = lvl >= 3 ? "toc-row lvl-3" : lvl === 2 ? "toc-row lvl-2" : "toc-row";
        return `<li class="${cls}"><span class="toc-title">${escapeHtml(title)}</span><span class="toc-page">${escapeHtml(T.lab.page_prefix)} ${page}</span></li>`;
      })
      .join("");

    return `<ul class="toc-list">${rows}</ul>`;
  }

  async function openBookDrawer(bookId, triggerEl) {
    if (!drawer || !drawerTitle || !drawerBody) return;
    setSheetOpen(false);
    lastTrigger = triggerEl || document.activeElement;

    drawerTitle.textContent = "…";
    drawerBody.innerHTML = `<div class="state-box"><strong>${escapeHtml(T.catalog.drawer_loading)}</strong></div>`;

    setBackgroundInert(true);
    if (backdrop) backdrop.classList.add("open");
    drawer.hidden = false;
    document.body.style.overflow = "hidden";
    requestAnimationFrame(() => {
      drawer.classList.add("open");
      const closeBtn = drawer.querySelector("[data-close-overlays]");
      if (closeBtn) closeBtn.focus();
    });

    try {
      const cat = await loadCatalog();
      const b = cat.get(bookId);
      if (!b) throw new Error("Book not found");

      drawerTitle.textContent = b.title_ar || b.short_ar;
      const latTitle = T.lang === "en" ? b.title_en || b.title_id : b.title_id;
      const seriesLbl = T.lang === "ar" ? b.series_ar_label : b.series_id_label;
      const accessLbl = !b.is_free
        ? T.catalog.access_paid
        : b.is_bundled
          ? T.catalog.access_bundled
          : T.catalog.access_ota;

      const metaRows = [];
      if (b.author_ar || b.author_id) {
        metaRows.push(`<div><dt>${escapeHtml(T.catalog.meta_author)}</dt><dd>${escapeHtml(T.lang === "ar" ? b.author_ar : b.author_id || b.author_ar)}</dd></div>`);
      }
      if (b.editor_ar) {
        metaRows.push(`<div><dt>${escapeHtml(T.catalog.meta_editor)}</dt><dd class="ar-ui">${escapeHtml(b.editor_ar)}</dd></div>`);
      }
      if (b.publisher_ar) {
        metaRows.push(`<div><dt>${escapeHtml(T.catalog.meta_publisher)}</dt><dd class="ar-ui">${escapeHtml(b.publisher_ar)}</dd></div>`);
      }
      metaRows.push(`<div><dt>${escapeHtml(T.catalog.meta_series)}</dt><dd>${escapeHtml(seriesLbl)}</dd></div>`);
      if (b.pages) {
        metaRows.push(`<div><dt>${escapeHtml(T.catalog.meta_pages)}</dt><dd>${b.pages} ${escapeHtml(T.catalog.pages_unit)}</dd></div>`);
      }
      metaRows.push(`<div class="meta-span-full"><dt>${escapeHtml(T.catalog.meta_access)}</dt><dd>${escapeHtml(accessLbl)}</dd></div>`);

      const synopsis = T.lang === "ar" ? b.synopsis_ar : b.synopsis_id;
      const synHtml = synopsis ? `<p class="drawer-synopsis">${escapeHtml(synopsis)}</p>` : "";

      drawerBody.innerHTML = `
        <div class="drawer-book-hero">
          <div class="drawer-cover">
            <img src="${escapeHtml(b.cover)}" alt="${escapeHtml(b.short_ar)}" width="${b.cover_w}" height="${b.cover_h}">
          </div>
          <div class="drawer-info-col">
            ${T.lang !== "ar" ? `<p class="drawer-lat-title">${escapeHtml(latTitle)}</p>` : ""}
            ${synHtml}
            <div class="drawer-cta-wrap">
              <a class="btn btn-primary btn-sm" href="unduh.html">${escapeHtml(T.catalog.drawer_cta_download)}</a>
            </div>
          </div>
        </div>
        <dl class="drawer-meta-grid">${metaRows.join("")}</dl>
        <div>
          <div class="drawer-toc-bar">
            <h3 class="drawer-toc-title">${escapeHtml(T.catalog.drawer_toc_heading)}</h3>
            <span class="muted-sm" data-drawer-toc-count></span>
          </div>
          <label class="sr-only" for="drawer-toc-filter">${escapeHtml(T.catalog.drawer_toc_search_label)}</label>
          <input id="drawer-toc-filter" class="search-input drawer-toc-input" type="search" placeholder="${escapeHtml(T.catalog.drawer_toc_placeholder)}">
          <div data-drawer-toc-host><div class="state-box"><strong>${escapeHtml(T.catalog.drawer_loading)}</strong></div></div>
        </div>`;

      const host = drawerBody.querySelector("[data-drawer-toc-host]");
      const countEl = drawerBody.querySelector("[data-drawer-toc-count]");
      const filterInput = drawerBody.querySelector("#drawer-toc-filter");

      try {
        const entries = await loadToc(bookId);
        if (countEl) countEl.textContent = `${entries.length} ${T.catalog.toc_unit}`;
        if (host) host.innerHTML = renderTocRows(entries, "");
        if (filterInput) {
          filterInput.addEventListener("input", () => {
            if (host) host.innerHTML = renderTocRows(entries, filterInput.value);
          });
        }
      } catch (_) {
        if (host) {
          host.innerHTML = `<div class="state-box"><strong>${escapeHtml(T.catalog.drawer_toc_error)}</strong></div>`;
        }
      }
    } catch (_) {
      drawerBody.innerHTML = `<div class="state-box"><strong>${escapeHtml(T.catalog.drawer_toc_error)}</strong></div>`;
    }
  }

  document.addEventListener("click", (e) => {
    const btn = e.target.closest("[data-book-id]");
    if (!btn) return;
    openBookDrawer(btn.getAttribute("data-book-id"), btn);
  });

  // --------------------------------------------------------------------------
  // 7. Interactive Lab: ARIA APG Tablist + 4-Paper Reader + Real Search
  // --------------------------------------------------------------------------
  const lab = document.querySelector("[data-lab]");
  if (lab) {
    const tabs = Array.from(lab.querySelectorAll('[role="tab"]'));
    const panels = lab.querySelectorAll('[role="tabpanel"]');

    function activateTab(tab, moveFocus) {
      tabs.forEach((tBtn) => {
        const selected = tBtn === tab;
        tBtn.setAttribute("aria-selected", selected ? "true" : "false");
        tBtn.tabIndex = selected ? 0 : -1;
      });
      const targetId = tab.getAttribute("aria-controls");
      panels.forEach((p) => {
        p.hidden = p.id !== targetId;
      });
      if (moveFocus) tab.focus();
      if (targetId === "panel-search") {
        ensureDemoSearchReady();
      }
    }

    tabs.forEach((tab, index) => {
      tab.addEventListener("click", () => activateTab(tab, false));
      tab.addEventListener("keydown", (e) => {
        const isRtl = root.dir === "rtl";
        const nextKey = isRtl ? "ArrowLeft" : "ArrowRight";
        const prevKey = isRtl ? "ArrowRight" : "ArrowLeft";
        let targetIdx = null;
        if (e.key === nextKey) targetIdx = (index + 1) % tabs.length;
        else if (e.key === prevKey) targetIdx = (index - 1 + tabs.length) % tabs.length;
        else if (e.key === "Home") targetIdx = 0;
        else if (e.key === "End") targetIdx = tabs.length - 1;
        if (targetIdx !== null) {
          e.preventDefault();
          activateTab(tabs[targetIdx], true);
        }
      });
    });

    const readerPanel = document.getElementById("panel-reader");
    const spreadHost = lab.querySelector("[data-reader-spread]");
    const chapterEl = lab.querySelector("[data-reader-chapter]");
    const pagePill = lab.querySelector("[data-reader-page-pill]");
    const prevBtn = lab.querySelector("[data-reader-prev]");
    const nextBtn = lab.querySelector("[data-reader-next]");

    let readerPages = [];
    let readerIdx = 0;
    let spreadMode = window.innerWidth <= 920 ? 1 : 2;

    function syncSpreadButtons() {
      lab.querySelectorAll("[data-set-spread]").forEach((b) => {
        b.setAttribute("aria-pressed", Number(b.getAttribute("data-set-spread")) === spreadMode ? "true" : "false");
      });
    }

    function renderReader() {
      if (!spreadHost || !readerPages.length) return;
      const effectiveSpread = window.innerWidth <= 920 ? 1 : spreadMode;
      spreadHost.classList.toggle("two-up", effectiveSpread === 2);

      const slice = readerPages.slice(readerIdx, readerIdx + effectiveSpread);
      spreadHost.innerHTML = slice
        .map((pg) => {
          const paras = (pg.paragraphs || []).map((p) => `<p>${escapeHtml(p)}</p>`).join("");
          return `<article class="reader-page" dir="rtl" lang="ar">
            <div class="reader-page-head">
              <span>${escapeHtml(pg.chapter)}</span>
              <span>${escapeHtml(T.lab.page_prefix)} ${pg.page}</span>
            </div>
            <div class="reader-page-body">${paras}</div>
          </article>`;
        })
        .join("");

      if (chapterEl && slice[0]) chapterEl.textContent = slice[0].chapter;
      if (pagePill && slice.length) {
        const pFirst = slice[0].page;
        const pLast = slice[slice.length - 1].page;
        pagePill.textContent =
          pFirst === pLast
            ? `${T.lab.page_prefix} ${pFirst}`
            : `${T.lab.page_prefix} ${pFirst} - ${pLast}`;
      }
      if (prevBtn) prevBtn.disabled = readerIdx <= 0;
      if (nextBtn) nextBtn.disabled = readerIdx + effectiveSpread >= readerPages.length;
    }

    lab.querySelectorAll("[data-set-paper]").forEach((btn) => {
      btn.addEventListener("click", () => {
        const paper = btn.getAttribute("data-set-paper");
        if (readerPanel) readerPanel.setAttribute("data-paper", paper);
        lab.querySelectorAll("[data-set-paper]").forEach((b) => {
          b.setAttribute("aria-pressed", b === btn ? "true" : "false");
        });
      });
    });

    lab.querySelectorAll("[data-set-spread]").forEach((btn) => {
      btn.addEventListener("click", () => {
        spreadMode = Number(btn.getAttribute("data-set-spread")) === 2 ? 2 : 1;
        syncSpreadButtons();
        renderReader();
      });
    });

    if (prevBtn) {
      prevBtn.addEventListener("click", () => {
        const step = window.innerWidth <= 920 ? 1 : spreadMode;
        readerIdx = Math.max(0, readerIdx - step);
        renderReader();
      });
    }
    if (nextBtn) {
      nextBtn.addEventListener("click", () => {
        const step = window.innerWidth <= 920 ? 1 : spreadMode;
        if (readerIdx + step < readerPages.length) {
          readerIdx += step;
          renderReader();
        }
      });
    }

    syncSpreadButtons();
    fetch("../assets/data/reader_demo.json")
      .then((r) => (r.ok ? r.json() : Promise.reject()))
      .then((data) => {
        readerPages = data.pages || [];
        renderReader();
      })
      .catch(() => {
        if (spreadHost) {
          spreadHost.innerHTML = `<div class="state-box"><strong>${escapeHtml(T.catalog.drawer_toc_error)}</strong></div>`;
        }
      });

    // Live Arabic-normalized & Latin Search Demo
    const searchInput = document.getElementById("demo-search-input");
    const clearBtn = lab.querySelector("[data-demo-clear]");
    const statusEl = lab.querySelector("[data-demo-status]");
    const resultsEl = lab.querySelector("[data-demo-results]");
    let searchIndex = null;
    let searchLoading = false;

    function highlightMatch(text, rawQuery) {
      const safe = escapeHtml(text);
      const q = (rawQuery || "").trim();
      if (!q || q.length < 2) return safe;
      try {
        const escQ = q.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
        return safe.replace(new RegExp(escQ, "gi"), (m) => `<mark>${m}</mark>`);
      } catch (_) {
        return safe;
      }
    }

    function runDemoSearch() {
      if (!searchInput || !resultsEl || !searchIndex) return;
      const raw = searchInput.value.trim();
      if (clearBtn) clearBtn.hidden = !raw;

      const normQ = normalizeText(raw);
      const hits = normQ
        ? searchIndex.filter((item) => item.n.includes(normQ))
        : searchIndex.slice(0, 8);

      if (statusEl) {
        statusEl.textContent = normQ
          ? `${hits.length} · ${T.lab.search_hint}`
          : T.lab.search_hint;
      }

      if (!hits.length) {
        resultsEl.innerHTML = `<div class="state-box">
          <strong>${escapeHtml(T.lab.search_empty_title)}</strong>
          <p>${escapeHtml(T.lab.search_empty_body)}</p>
          <button type="button" class="btn btn-outline btn-sm" data-demo-reset>${escapeHtml(T.lab.search_reset)}</button>
        </div>`;
        const resetBtn = resultsEl.querySelector("[data-demo-reset]");
        if (resetBtn) {
          resetBtn.addEventListener("click", () => {
            searchInput.value = "علامات الساعة";
            runDemoSearch();
          });
        }
        return;
      }

      resultsEl.innerHTML = hits
        .slice(0, 8)
        .map(
          (item) => `<button type="button" class="search-hit" data-book-id="${escapeHtml(item.b)}">
            <span>
              <bdi class="search-hit-title" dir="rtl" lang="ar">${highlightMatch(item.t, raw)}</bdi>
              <span class="search-hit-sub">${escapeHtml(item.l)}</span>
            </span>
            <span class="search-hit-page">${escapeHtml(T.lab.page_prefix)} ${item.p}</span>
          </button>`
        )
        .join("");
    }

    async function ensureDemoSearchReady() {
      if (searchIndex) {
        runDemoSearch();
        return;
      }
      if (searchLoading) return;
      searchLoading = true;
      if (resultsEl) {
        resultsEl.innerHTML = `<div class="state-box"><strong>${escapeHtml(T.catalog.drawer_loading)}</strong></div>`;
      }
      try {
        const res = await fetch("../assets/data/search_index.json");
        if (!res.ok) throw new Error("Index fetch failed");
        searchIndex = await res.json();
        runDemoSearch();
      } catch (_) {
        if (resultsEl) {
          resultsEl.innerHTML = `<div class="state-box"><strong>${escapeHtml(T.catalog.drawer_toc_error)}</strong></div>`;
        }
      } finally {
        searchLoading = false;
      }
    }

    if (searchInput) {
      searchInput.addEventListener("input", () => {
        if (!searchIndex) ensureDemoSearchReady();
        else runDemoSearch();
      });
    }
    if (clearBtn && searchInput) {
      clearBtn.addEventListener("click", () => {
        searchInput.value = "";
        searchInput.focus();
        runDemoSearch();
      });
    }
    lab.querySelectorAll("[data-search-chip]").forEach((chip) => {
      chip.addEventListener("click", () => {
        if (searchInput) {
          searchInput.value = chip.getAttribute("data-search-chip");
          if (!searchIndex) ensureDemoSearchReady();
          else runDemoSearch();
        }
      });
    });
  }

  // --------------------------------------------------------------------------
  // 8. Full 56-Book Catalog + RTL-Aware Viewport-Filtered FLIP Morph
  // --------------------------------------------------------------------------
  const catRoot = document.querySelector("[data-catalog-root]");
  const grid = document.querySelector("[data-books-grid]");

  if (catRoot && grid) {
    const cards = Array.from(grid.querySelectorAll(".book-card"));
    const searchEl = document.getElementById("catalog-search-input");
    const catClear = catRoot.querySelector("[data-cat-clear]");
    const countEl = catRoot.querySelector("[data-cat-count]");
    const emptyBox = document.querySelector("[data-cat-empty]");
    const resetBtn = document.querySelector("[data-cat-reset]");
    const morphBtn = catRoot.querySelector("[data-morph-toggle]");
    const iconList = morphBtn ? morphBtn.querySelector("[data-icon-list]") : null;
    const iconGrid = morphBtn ? morphBtn.querySelector("[data-icon-grid]") : null;

    let activeSeries = "all";
    let activeScope = "all";

    function applyFilters() {
      const q = normalizeText(searchEl ? searchEl.value : "");
      if (catClear) catClear.hidden = !q;

      let shown = 0;
      cards.forEach((card) => {
        const matchSeries = activeSeries === "all" || card.dataset.series === activeSeries;
        const matchScope = activeScope === "all" || card.dataset.scope === activeScope;
        const matchQuery = !q || (card.dataset.norm || "").includes(q);
        const visible = matchSeries && matchScope && matchQuery;
        card.hidden = !visible;
        if (visible) shown += 1;
      });

      if (countEl && T.catalog && T.catalog.count_tpl) {
        countEl.textContent = T.catalog.count_tpl
          .replace("{shown}", String(shown))
          .replace("{total}", String(cards.length));
      }
      if (emptyBox) emptyBox.hidden = shown > 0;
    }

    function toggleMorphView() {
      if (!morphBtn) return;
      const toList = !grid.classList.contains("is-list");
      const vh = window.innerHeight || 900;
      const isRtl = root.dir === "rtl";

      const animCards = [];
      const firstRects = new Map();
      if (!reducedMotion()) {
        cards.forEach((c) => {
          if (c.hidden) return;
          const r = c.getBoundingClientRect();
          if (r.bottom >= -120 && r.top <= vh + 120) {
            animCards.push(c);
            firstRects.set(c, r);
          }
        });
      }

      grid.classList.toggle("is-list", toList);
      morphBtn.setAttribute("aria-pressed", toList ? "true" : "false");
      morphBtn.setAttribute(
        "aria-label",
        toList ? morphBtn.dataset.labelGrid : morphBtn.dataset.labelList
      );
      if (iconList) iconList.hidden = toList;
      if (iconGrid) iconGrid.hidden = !toList;

      if (!animCards.length) return;

      animCards.slice(0, 18).forEach((card, idx) => {
        const first = firstRects.get(card);
        const last = card.getBoundingClientRect();
        const dx = isRtl ? first.right - last.right : first.left - last.left;
        const dy = first.top - last.top;
        const sx = first.width / (last.width || 1);
        const sy = first.height / (last.height || 1);

        card.style.willChange = "transform";
        card.style.transition = "none";
        card.style.transformOrigin = isRtl ? "top right" : "top left";
        card.style.transform = `translate3d(${dx}px, ${dy}px, 0) scale(${sx.toFixed(3)}, ${sy.toFixed(3)})`;

        requestAnimationFrame(() => {
          const delay = Math.min(idx * 16, 120);
          card.style.transition = `transform 440ms cubic-bezier(0.22, 1, 0.36, 1) ${delay}ms`;
          card.style.transform = "translate3d(0, 0, 0) scale(1, 1)";
          const cleanup = () => {
            card.style.willChange = "";
            card.style.transition = "";
            card.style.transform = "";
            card.style.transformOrigin = "";
          };
          card.addEventListener("transitionend", cleanup, { once: true });
          setTimeout(cleanup, 640);
        });
      });
    }

    if (morphBtn) morphBtn.addEventListener("click", toggleMorphView);

    catRoot.querySelectorAll("[data-filter-series]").forEach((btn) => {
      btn.addEventListener("click", () => {
        activeSeries = btn.getAttribute("data-filter-series") || "all";
        catRoot.querySelectorAll("[data-filter-series]").forEach((b) => {
          b.setAttribute("aria-pressed", b === btn ? "true" : "false");
        });
        applyFilters();
      });
    });

    catRoot.querySelectorAll("[data-filter-scope]").forEach((btn) => {
      btn.addEventListener("click", () => {
        activeScope = btn.getAttribute("data-filter-scope") || "all";
        catRoot.querySelectorAll("[data-filter-scope]").forEach((b) => {
          b.setAttribute("aria-pressed", b === btn ? "true" : "false");
        });
        applyFilters();
      });
    });

    if (searchEl) searchEl.addEventListener("input", applyFilters);
    if (catClear && searchEl) {
      catClear.addEventListener("click", () => {
        searchEl.value = "";
        searchEl.focus();
        applyFilters();
      });
    }
    if (resetBtn) {
      resetBtn.addEventListener("click", () => {
        activeSeries = "all";
        activeScope = "all";
        if (searchEl) searchEl.value = "";
        catRoot.querySelectorAll("[data-filter-series]").forEach((b) => {
          b.setAttribute("aria-pressed", b.getAttribute("data-filter-series") === "all" ? "true" : "false");
        });
        catRoot.querySelectorAll("[data-filter-scope]").forEach((b) => {
          b.setAttribute("aria-pressed", b.getAttribute("data-filter-scope") === "all" ? "true" : "false");
        });
        applyFilters();
      });
    }
  }
})();
