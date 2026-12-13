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
  // 3. Sequential Scroll Reveal & 60fps Immersive Scroll-Scrub Choreography
  // --------------------------------------------------------------------------
  const reveals = Array.from(document.querySelectorAll(".rv"));
  if (reveals.length && !reducedMotion() && "IntersectionObserver" in window) {
    document.body.classList.add("js-ready");

    const pendingReveals = new Set(reveals);
    const io = new IntersectionObserver(
      (entries) => {
        const entering = entries
          .filter((en) => en.isIntersecting)
          .map((en) => en.target)
          .sort((a, b) => (a.compareDocumentPosition(b) & Node.DOCUMENT_POSITION_FOLLOWING ? -1 : 1));

        entering.forEach((el, idx) => {
          const delayMs = Math.min(idx * 85, 340);
          el.style.setProperty("--rv-delay", `${delayMs}ms`);
          el.classList.add("in");
          pendingReveals.delete(el);
          io.unobserve(el);
          setTimeout(() => {
            el.style.removeProperty("--rv-delay");
          }, delayMs + 680);
        });
      },
      { rootMargin: "0px 0px -6% 0px", threshold: 0.04 }
    );
    reveals.forEach((el) => io.observe(el));

    // Continuous 60fps scroll-linked progress hairline & subtle multi-plane depth
    const heroEl = document.querySelector("[data-parallax-hero]");
    const secEls = Array.from(document.querySelectorAll("[data-parallax-sec]"));
    let scrollRaf = 0;

    function updateScrollMotion() {
      scrollRaf = 0;
      const vh = window.innerHeight || 900;
      const docMax = Math.max(1, document.documentElement.scrollHeight - vh);
      const sy = window.scrollY || window.pageYOffset || 0;
      const globalP = Math.max(0, Math.min(1, sy / docMax));
      root.style.setProperty("--scroll-p", globalP.toFixed(4));

      // Catch-up guard: never leave elements above/in viewport stuck invisible after fast flings or #hash jumps
      if (pendingReveals.size) {
        let catchIdx = 0;
        pendingReveals.forEach((el) => {
          const r = el.getBoundingClientRect();
          if (r.top < vh * 0.94) {
            const delayMs = r.bottom < 0 ? 0 : Math.min(catchIdx++ * 70, 280);
            el.style.setProperty("--rv-delay", `${delayMs}ms`);
            el.classList.add("in");
            pendingReveals.delete(el);
            io.unobserve(el);
            setTimeout(() => el.style.removeProperty("--rv-delay"), delayMs + 680);
          }
        });
      }

      if (heroEl) {
        const heroSpan = Math.max(320, heroEl.offsetHeight * 0.9);
        const heroP = Math.max(0, Math.min(1, sy / heroSpan));
        heroEl.style.setProperty("--hero-p", heroP.toFixed(4));
      }

      for (let i = 0; i < secEls.length; i++) {
        const sec = secEls[i];
        const rect = sec.getBoundingClientRect();
        const total = vh + rect.height;
        const p = total > 0 ? (vh - rect.top) / total : 0.5;
        const clamped = Math.max(0, Math.min(1, p));
        sec.style.setProperty("--sec-p", clamped.toFixed(4));
      }
    }

    function scheduleScrollMotion() {
      if (!scrollRaf) {
        scrollRaf = requestAnimationFrame(updateScrollMotion);
      }
    }

    updateScrollMotion();
    window.addEventListener("scroll", scheduleScrollMotion, { passive: true });
    window.addEventListener("resize", scheduleScrollMotion, { passive: true });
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
        return `<li class="${cls}"><span class="toc-title">${escapeHtml(title)}</span><span class="toc-page">${escapeHtml(T.catalog.page_prefix)} ${page}</span></li>`;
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
  // 7. Full Catalog + RTL-Aware Viewport-Filtered FLIP Morph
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
