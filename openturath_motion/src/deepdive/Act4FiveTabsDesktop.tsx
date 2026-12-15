import type React from "react";
import { AbsoluteFill, interpolate, useCurrentFrame } from "remotion";
import { OpenTurathLogoMark } from "./components/LogoMark";
import {
  KickerPill,
  MaskedLine,
  MonochromeAtmosphere,
  TactileCursor,
} from "./components/TactilePrimitives";
import { CLAMP, EASE_IN_OUT, EASE_OUT, FONT, OT, REAL_DATA, SAFE } from "./tokens";

/**
 * BABAK 4 — 5 TAB DESKTOP AKTIF BERSAMAAN (f 0..600 · 26.0–36.0s · Obsidian #09090B)
 * Pamer workspace desktop macOS/Windows asli (maxTabs = 5, 0ms reload).
 * Kursor mengklik kelima tab (Syafi'i -> Hanafi -> Hadis -> Usul Fikih -> Tafsir),
 * membuktikan riset komparatif lintas disiplin tanpa kehilangan sesi.
 */
export const Act4FiveTabsDesktop: React.FC = () => {
  const frame = useCurrentFrame();

  // Tab switch schedule (synced to magnetic clicks at global f 1695, 1785, 1875, 1965, 2055)
  // Global act4 starts at 1560 -> local click frames: 135, 225, 315, 405, 495
  const switchFrames = [135, 225, 315, 405, 495];
  let activeIdx = 0;
  for (let i = 0; i < switchFrames.length; i++) {
    if (frame >= switchFrames[i]) activeIdx = i;
  }
  const activeTab = REAL_DATA.desktopTabs[activeIdx];
  const lastClickFrame = switchFrames[activeIdx];
  const sinceSwitch = Math.max(0, frame - lastClickFrame);

  // Subtle 3D desktop entrance (perspektif halus lalu tegak fokus)
  const enterP = interpolate(frame, [0, 48], [0, 1], { ...CLAMP, easing: EASE_OUT });
  const rotX = interpolate(enterP, [0, 1], [11, 0]);
  const winY = interpolate(enterP, [0, 1], [64, 0]);

  // Pixel-verified 5-tab centers (window x=64..1016, titlebar + strip -> tab center y=406)
  const tabXs = [168, 354, 540, 726, 912];
  const cursorVis = interpolate(frame, [78, 98, 535, 558], [0, 1, 1, 0], CLAMP);

  // Smooth cursor glide between tabs
  const getCursorX = () => {
    if (frame < 135) return interpolate(frame, [85, 130], [540, tabXs[0]], { ...CLAMP, easing: EASE_OUT });
    if (frame < 225) return interpolate(frame, [168, 220], [tabXs[0], tabXs[1]], { ...CLAMP, easing: EASE_IN_OUT });
    if (frame < 315) return interpolate(frame, [258, 310], [tabXs[1], tabXs[2]], { ...CLAMP, easing: EASE_IN_OUT });
    if (frame < 405) return interpolate(frame, [348, 400], [tabXs[2], tabXs[3]], { ...CLAMP, easing: EASE_IN_OUT });
    return interpolate(frame, [438, 490], [tabXs[3], tabXs[4]], { ...CLAMP, easing: EASE_IN_OUT });
  };
  const cursorY = interpolate(frame, [85, 130], [540, 408], { ...CLAMP, easing: EASE_OUT });

  // Parchment wipe into Act 5 at end (f 566..600)
  const exitWipe = interpolate(frame, [566, 600], [1920, 0], {
    ...CLAMP,
    easing: EASE_IN_OUT,
  });

  return (
    <AbsoluteFill style={{ backgroundColor: OT.obsidian, overflow: "hidden" }}>
      <MonochromeAtmosphere dark />

      <AbsoluteFill
        style={{
          paddingTop: SAFE.top,
          paddingBottom: SAFE.bottom,
          paddingLeft: SAFE.x,
          paddingRight: SAFE.x,
          display: "flex",
          flexDirection: "column",
        }}
      >
        {/* Header */}
        <div style={{ display: "flex", flexDirection: "column", alignItems: "flex-start" }}>
          <KickerPill
            label="MULTI-TAB DESKTOP · 5 RUANG AKTIF"
            dark
            progress={interpolate(frame, [6, 30], [0, 1], CLAMP)}
          />
          <MaskedLine
            frame={frame}
            startFrame={12}
            duration={24}
            distance={44}
            style={{
              marginTop: 18,
              fontFamily: FONT.display,
              fontSize: 52,
              fontWeight: 600,
              letterSpacing: "-0.035em",
              lineHeight: 1.08,
              color: OT.lightText,
            }}
          >
            Bandingkan lintas ilmu. Tanpa muat ulang.
          </MaskedLine>
        </div>

        {/* Authentic macOS/Desktop Glass-Obsidian App Window */}
        <div
          style={{
            marginTop: 34,
            flex: 1,
            display: "flex",
            flexDirection: "column",
            perspective: 1400,
            opacity: interpolate(enterP, [0, 0.4], [0, 1], CLAMP),
            translate: `0px ${winY}px`,
          }}
        >
          <div
            style={{
              flex: 1,
              backgroundColor: OT.obsidianCard,
              borderRadius: 34,
              border: `1.5px solid ${OT.obsidianRim}`,
              boxShadow:
                "0 36px 90px rgba(0,0,0,0.75), inset 0 1px 0 rgba(255,255,255,0.20)",
              overflow: "hidden",
              display: "flex",
              flexDirection: "column",
              transform: `rotateX(${rotX}deg)`,
              transformOrigin: "center top",
            }}
          >
            {/* macOS Monochrome Titlebar */}
            <div
              style={{
                height: 56,
                padding: "0 22px",
                backgroundColor: "#141417",
                borderBottom: `1px solid ${OT.obsidianBorder}`,
                display: "flex",
                alignItems: "center",
                justifyContent: "space-between",
              }}
            >
              <div style={{ display: "flex", alignItems: "center", gap: 9 }}>
                {[0, 1, 2].map((d) => (
                  <div
                    key={d}
                    style={{
                      width: 12,
                      height: 12,
                      borderRadius: 9999,
                      backgroundColor: "rgba(250,250,250,0.22)",
                    }}
                  />
                ))}
              </div>
              <div style={{ display: "flex", alignItems: "center", gap: 10 }}>
                <OpenTurathLogoMark size={22} color={OT.lightText} />
                <span
                  style={{
                    fontFamily: FONT.display,
                    fontSize: 17,
                    fontWeight: 600,
                    color: OT.lightMuted,
                  }}
                >
                  OpenTurath AI — Ruang Riset
                </span>
              </div>
              <div
                style={{
                  padding: "4px 12px",
                  borderRadius: 9999,
                  backgroundColor: "rgba(255,255,255,0.08)",
                  fontFamily: FONT.display,
                  fontSize: 15,
                  fontWeight: 600,
                  color: OT.lightText,
                }}
              >
                5 / 5 Tab
              </div>
            </div>

            {/* 5-Tab Horizontal Strip (Authentic maxTabs = 5) */}
            <div
              style={{
                display: "flex",
                gap: 8,
                padding: "12px 14px",
                backgroundColor: "#121215",
                borderBottom: `1px solid ${OT.obsidianBorder}`,
              }}
            >
              {REAL_DATA.desktopTabs.map((tab, idx) => {
                const isActive = idx === activeIdx;
                return (
                  <div
                    key={tab.id}
                    style={{
                      flex: 1,
                      padding: "13px 10px",
                      borderRadius: 16,
                      backgroundColor: isActive ? OT.lightText : "rgba(255,255,255,0.045)",
                      border: `1px solid ${
                        isActive ? OT.lightText : OT.obsidianBorder
                      }`,
                      display: "flex",
                      flexDirection: "column",
                      alignItems: "center",
                      justifyContent: "center",
                      gap: 2,
                    }}
                  >
                    <span
                      style={{
                        fontFamily: FONT.display,
                        fontSize: 17,
                        fontWeight: 600,
                        color: isActive ? OT.obsidian : OT.lightMuted,
                        whiteSpace: "nowrap",
                      }}
                    >
                      {tab.label}
                    </span>
                  </div>
                );
              })}
            </div>

            {/* Instant 0ms Tab Content Viewport */}
            <div
              style={{
                flex: 1,
                padding: "32px 32px 28px",
                display: "flex",
                flexDirection: "column",
                justifyContent: "space-between",
                position: "relative",
              }}
            >
              {/* Subtle Arabic discipline watermark (Cairo 700, opacity 7% — DESIGN.md) */}
              <div
                dir="rtl"
                lang="ar"
                style={{
                  position: "absolute",
                  right: 28,
                  top: 20,
                  fontFamily: FONT.arabicUi,
                  fontSize: 78,
                  fontWeight: 700,
                  color: OT.lightText,
                  opacity: 0.06,
                  pointerEvents: "none",
                }}
              >
                {activeTab.arabic}
              </div>

              <div
                style={{
                  opacity: interpolate(sinceSwitch, [0, 8], [0.55, 1], CLAMP),
                  translate: `0px ${interpolate(sinceSwitch, [0, 12], [10, 0], {
                    ...CLAMP,
                    easing: EASE_OUT,
                  })}px`,
                }}
              >
                {/* Corpus Meta Pill + 0ms indicator */}
                <div
                  style={{
                    display: "flex",
                    alignItems: "center",
                    justifyContent: "space-between",
                    gap: 12,
                  }}
                >
                  <div
                    style={{
                      display: "inline-flex",
                      alignItems: "center",
                      gap: 10,
                      padding: "8px 18px",
                      borderRadius: 9999,
                      backgroundColor: "rgba(255,255,255,0.08)",
                      border: `1px solid ${OT.obsidianBorder}`,
                      fontFamily: FONT.display,
                      fontSize: 18,
                      color: OT.lightText,
                    }}
                  >
                    <span>{activeTab.label}</span>
                    <span style={{ opacity: 0.4 }}>·</span>
                    <span style={{ color: OT.lightMuted }}>{activeTab.books}</span>
                  </div>

                  <span
                    style={{
                      fontFamily: FONT.display,
                      fontSize: 16,
                      fontWeight: 600,
                      color: OT.lightMuted,
                      letterSpacing: "0.08em",
                      textTransform: "uppercase",
                    }}
                  >
                    0 ms · sesi utuh
                  </span>
                </div>

                {/* Heading */}
                <div
                  style={{
                    marginTop: 26,
                    fontFamily: FONT.serif,
                    fontSize: 38,
                    fontWeight: 600,
                    lineHeight: 1.2,
                    color: OT.lightText,
                    letterSpacing: "-0.015em",
                  }}
                >
                  {activeTab.heading}
                </div>

                {/* Summary */}
                <p
                  style={{
                    margin: "16px 0 24px",
                    fontFamily: FONT.body,
                    fontSize: 24,
                    lineHeight: 1.55,
                    color: OT.lightMuted,
                  }}
                >
                  {activeTab.summary}
                </p>

                {/* Dark-mode .ot-ibarah card */}
                <div
                  dir="rtl"
                  lang="ar"
                  style={{
                    backgroundColor: OT.obsidianElevated,
                    borderRadius: 20,
                    borderRight: `3.5px solid ${OT.lightText}`,
                    borderTop: `1px solid ${OT.obsidianBorder}`,
                    borderBottom: `1px solid ${OT.obsidianBorder}`,
                    borderLeft: `1px solid ${OT.obsidianBorder}`,
                    padding: "24px 26px 20px",
                    textAlign: "right",
                  }}
                >
                  <div
                    style={{
                      fontFamily: FONT.arabic,
                      fontSize: 38,
                      lineHeight: 1.88,
                      color: OT.lightText,
                    }}
                  >
                    {activeTab.ibarah}
                  </div>
                    <div
                      style={{
                        marginTop: 14,
                        paddingTop: 12,
                        borderTop: `1px solid ${OT.obsidianBorder}`,
                        fontFamily: FONT.arabic,
                        fontSize: 24,
                        color: OT.lightMuted,
                      }}
                    >
                      {activeTab.source}
                    </div>
                  </div>

                  {/* Secondary Cross-Tab Comparison Strip */}
                  <div
                    style={{
                      marginTop: 22,
                      display: "flex",
                      alignItems: "center",
                      justifyContent: "space-between",
                      padding: "18px 22px",
                      borderRadius: 20,
                      backgroundColor: "rgba(255,255,255,0.035)",
                      border: `1px solid ${OT.obsidianBorder}`,
                    }}
                  >
                    <div style={{ display: "flex", flexDirection: "column", gap: 4 }}>
                      <span
                        style={{
                          fontFamily: FONT.display,
                          fontSize: 15,
                          fontWeight: 600,
                          letterSpacing: "0.12em",
                          textTransform: "uppercase",
                          color: OT.lightSubtle,
                        }}
                      >
                        Rujukan Aktif di Tab {activeIdx + 1}
                      </span>
                      <span
                        dir="rtl"
                        lang="ar"
                        style={{
                          fontFamily: FONT.arabic,
                          fontSize: 25,
                          color: OT.lightText,
                          textAlign: "left",
                        }}
                      >
                        {activeTab.bookTitle}
                      </span>
                    </div>
                    <div style={{ display: "flex", gap: 10 }}>
                      <span
                        style={{
                          padding: "9px 18px",
                          borderRadius: 9999,
                          backgroundColor: "rgba(255,255,255,0.10)",
                          fontFamily: FONT.display,
                          fontSize: 16,
                          fontWeight: 600,
                          color: OT.lightText,
                        }}
                      >
                        Salin ibarah
                      </span>
                      <span
                        style={{
                          padding: "9px 18px",
                          borderRadius: 9999,
                          border: `1px solid ${OT.obsidianBorderStrong}`,
                          fontFamily: FONT.display,
                          fontSize: 16,
                          color: OT.lightMuted,
                        }}
                      >
                        Catatan
                      </span>
                    </div>
                  </div>
                </div>

              {/* Bottom In-Flow Composer Preview */}
              <div
                style={{
                  marginTop: 20,
                  padding: "16px 22px",
                  borderRadius: 22,
                  backgroundColor: "#121215",
                  border: `1px solid ${OT.obsidianBorder}`,
                  display: "flex",
                  alignItems: "center",
                  justifyContent: "space-between",
                }}
              >
                <span style={{ fontFamily: FONT.body, fontSize: 20, color: OT.lightSubtle }}>
                  Tanyakan lanjutan pada {activeTab.label}...
                </span>
                <div
                  style={{
                    width: 38,
                    height: 38,
                    borderRadius: 9999,
                    backgroundColor: "rgba(255,255,255,0.12)",
                    display: "flex",
                    alignItems: "center",
                    justifyContent: "center",
                  }}
                >
                  <svg width={18} height={18} viewBox="0 0 24 24" fill="none">
                    <path
                      d="M12 19V5M12 5L6 11M12 5L18 11"
                      stroke={OT.lightText}
                      strokeWidth={2.2}
                      strokeLinecap="round"
                      strokeLinejoin="round"
                    />
                  </svg>
                </div>
              </div>
            </div>
          </div>
        </div>

        {/* Bottom Editorial Scale Strip */}
        <div
          style={{
            marginTop: 26,
            display: "flex",
            gap: 14,
            opacity: interpolate(frame, [40, 74], [0, 1], CLAMP),
          }}
        >
          {[
            { num: "18+", label: "Bidang ilmu" },
            { num: "5.300+", label: "Kitab primer" },
            { num: "14 Abad", label: "Rentang khazanah" },
          ].map((item) => (
            <div
              key={item.label}
              style={{
                flex: 1,
                padding: "18px 20px",
                borderRadius: 24,
                backgroundColor: OT.obsidianCard,
                border: `1px solid ${OT.obsidianBorder}`,
                display: "flex",
                flexDirection: "column",
                alignItems: "center",
                gap: 4,
              }}
            >
              <span
                style={{
                  fontFamily: FONT.display,
                  fontSize: 34,
                  fontWeight: 600,
                  color: OT.lightText,
                  letterSpacing: "-0.03em",
                }}
              >
                {item.num}
              </span>
              <span
                style={{
                  fontFamily: FONT.body,
                  fontSize: 18,
                  color: OT.lightMuted,
                }}
              >
                {item.label}
              </span>
            </div>
          ))}
        </div>
      </AbsoluteFill>

      {/* Tactile Cursor gliding across the 5 tabs */}
      <TactileCursor
        x={getCursorX()}
        y={cursorY}
        visible={cursorVis}
        clickFrame={lastClickFrame}
        frame={frame}
        dark
      />

      {/* Seamless Parchment Wipe into Act 5 */}
      <div
        style={{
          position: "absolute",
          left: 0,
          right: 0,
          top: 0,
          height: 1920,
          backgroundColor: OT.paper,
          translate: `0px ${exitWipe}px`,
          borderTopLeftRadius: 48,
          borderTopRightRadius: 48,
          boxShadow: "0 -30px 90px rgba(0,0,0,0.45)",
        }}
      />
    </AbsoluteFill>
  );
};
