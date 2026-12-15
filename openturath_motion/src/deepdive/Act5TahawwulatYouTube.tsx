import type React from "react";
import { AbsoluteFill, Img, interpolate, staticFile, useCurrentFrame } from "remotion";
import {
  KickerPill,
  MaskedLine,
  MonochromeAtmosphere,
  TactileCursor,
} from "./components/TactilePrimitives";
import { CLAMP, EASE_IN_OUT, EASE_OUT, FONT, OT, REAL_DATA, SAFE } from "./tokens";

/**
 * BABAK 5 — FIKIH TAHAWWULAT (5 AI) & POP-UP YOUTUBE IN-APP (f 0..600 · 36.0–46.0s)
 * Memamerkan fitur unggulan terbaru 16 Desember 2026:
 * - 5 AI Spesialis Fikih Tahawwulat (Al-Muhaqqiq, Al-Bayan, Al-Mukhtabir, Al-Habib, Al-Khatib)
 * - Kursor memilih Al-Habib (4.600+ arsip ceramah) -> mengklik tautan ceramah
 * - Bottom Sheet Pop-Up YouTube Monokrom naik dari bawah (identik youtube_popup_player.dart)
 *   tanpa me-reload ruang percakapan AI di belakangnya, lalu digeser turun bersih.
 */
export const Act5TahawwulatYouTube: React.FC = () => {
  const frame = useCurrentFrame();

  // Select Al-Habib pill at local f 95 (global f 2255)
  const habibSelected = frame >= 95;
  const activeAgentIdx = habibSelected ? 3 : 0;

  // Click YouTube reference link at local f 228 (global f 2388)
  const sheetOpenP = interpolate(frame, [230, 268], [0, 1], { ...CLAMP, easing: EASE_OUT });
  const sheetCloseP = interpolate(frame, [512, 552], [0, 1], { ...CLAMP, easing: EASE_IN_OUT });
  const sheetProgress = Math.max(0, sheetOpenP - sheetCloseP);
  const sheetY = interpolate(sheetProgress, [0, 1], [1080, 0]);
  const scrimOp = interpolate(sheetProgress, [0, 1], [0, 0.56]);

  // Animated play progress inside YouTube popup (f 268..512)
  const playProgress = interpolate(frame, [268, 510], [0.29, 0.42], CLAMP);
  const secOffset = Math.floor(interpolate(frame, [268, 510], [0, 4], CLAMP));
  const currentTimeStr = `14:${String(22 + secOffset).padStart(2, "0")}`;

  // Pixel-verified Tactile Cursor path:
  // 1) Enters -> clicks Al-Habib pill (x=728, y=354) at f 95
  // 2) Glides down -> clicks YouTube reference card (x=480, y=1046) at f 228
  // 3) Reappears on YouTube sheet drag handle (x=540, y=1024) to swipe down smoothly
  const cursorVis =
    frame < 260
      ? interpolate(frame, [42, 62, 238, 256], [0, 1, 1, 0], CLAMP)
      : interpolate(frame, [485, 502, 542, 558], [0, 1, 1, 0], CLAMP);

  const cursorX =
    frame < 130
      ? interpolate(frame, [45, 90], [340, 728], { ...CLAMP, easing: EASE_OUT })
      : frame < 260
      ? interpolate(frame, [138, 222], [728, 480], { ...CLAMP, easing: EASE_IN_OUT })
      : 540;

  const cursorY =
    frame < 130
      ? interpolate(frame, [45, 90], [520, 354], { ...CLAMP, easing: EASE_OUT })
      : frame < 260
      ? interpolate(frame, [138, 222], [354, 1046], { ...CLAMP, easing: EASE_IN_OUT })
      : interpolate(frame, [508, 548], [1024, 1460], { ...CLAMP, easing: EASE_IN_OUT });

  const clickFrame = frame < 170 ? 95 : 228;

  // Obsidian transition wipe into Act 6 (f 566..600)
  const exitWipe = interpolate(frame, [566, 600], [1920, 0], {
    ...CLAMP,
    easing: EASE_IN_OUT,
  });

  return (
    <AbsoluteFill style={{ backgroundColor: OT.paper, overflow: "hidden" }}>
      <MonochromeAtmosphere dark={false} />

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
            label="EKSKLUSIF · FIKIH TAHAWWULAT"
            dark={false}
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
              color: OT.ink,
            }}
          >
            58 kitab. 4.600+ ceramah.
          </MaskedLine>
        </div>

        {/* 5 Specialist AI Pills Row (Al-Muhaqqiq, Al-Bayan, Al-Mukhtabir, Al-Habib, Al-Khatib) */}
        <div
          style={{
            marginTop: 26,
            display: "flex",
            gap: 10,
            opacity: interpolate(frame, [20, 48], [0, 1], CLAMP),
            translate: `0px ${interpolate(frame, [20, 50], [18, 0], {
              ...CLAMP,
              easing: EASE_OUT,
            })}px`,
          }}
        >
          {REAL_DATA.tahawwulatAgents.map((ag, idx) => {
            const isSel = idx === activeAgentIdx;
            const pressScale = idx === 3 && frame >= 92 && frame <= 102 ? 0.94 : 1;
            return (
              <div
                key={ag.id}
                style={{
                  flex: 1,
                  padding: "14px 8px",
                  borderRadius: 20,
                  backgroundColor: isSel ? OT.ink : OT.white,
                  border: `1.5px solid ${isSel ? OT.ink : OT.borderLight}`,
                  display: "flex",
                  flexDirection: "column",
                  alignItems: "center",
                  gap: 4,
                  scale: `${pressScale}`,
                  boxShadow: isSel ? "0 10px 24px rgba(18,19,23,0.18)" : "none",
                }}
              >
                <span
                  dir="rtl"
                  lang="ar"
                  style={{
                    fontFamily: FONT.arabicUi,
                    fontSize: 22,
                    fontWeight: 700,
                    color: isSel ? OT.white : OT.ink,
                  }}
                >
                  {ag.ar}
                </span>
                <span
                  style={{
                    fontFamily: FONT.display,
                    fontSize: 15,
                    fontWeight: 600,
                    color: isSel ? "rgba(255,255,255,0.82)" : OT.inkMuted,
                    whiteSpace: "nowrap",
                  }}
                >
                  {ag.name}
                </span>
              </div>
            );
          })}
        </div>

        {/* Active Conversation Card (Stays 100% intact behind the YouTube Popup!) */}
        <div
          style={{
            marginTop: 24,
            flex: 1,
            backgroundColor: OT.white,
            borderRadius: 34,
            border: `1.5px solid ${OT.borderLight}`,
            padding: "30px 30px 28px",
            boxShadow: "0 18px 46px -14px rgba(18,19,23,0.09)",
            display: "flex",
            flexDirection: "column",
            justifyContent: "space-between",
          }}
        >
          <div>
            {/* Conversation Header */}
            <div
              style={{
                display: "flex",
                alignItems: "center",
                justifyContent: "space-between",
                paddingBottom: 18,
                borderBottom: `1px solid ${OT.borderSubtle}`,
              }}
            >
              <div>
                <div
                  style={{
                    fontFamily: FONT.display,
                    fontSize: 24,
                    fontWeight: 600,
                    color: OT.ink,
                  }}
                >
                  {habibSelected
                    ? "AI Fikih Tahawwulat · Al-Habib"
                    : "AI Fikih Tahawwulat · Al-Muhaqqiq"}
                </div>
                <div style={{ fontFamily: FONT.body, fontSize: 18, color: OT.inkMuted }}>
                  {habibSelected
                    ? "Arsip 4.657 Ceramah · Manhaj Al-Habib Abu Bakar"
                    : "58 Kitab Induk · Teks Matan & Ibarah"}
                </div>
              </div>
              <div
                style={{
                  padding: "7px 16px",
                  borderRadius: 9999,
                  backgroundColor: OT.subtle,
                  fontFamily: FONT.display,
                  fontSize: 16,
                  fontWeight: 600,
                  color: OT.ink,
                }}
              >
                5 Bilik AI
              </div>
            </div>

            {/* User Question Pill */}
            <div
              style={{
                marginTop: 22,
                display: "flex",
                justifyContent: "flex-end",
              }}
            >
              <div
                style={{
                  backgroundColor: OT.ink,
                  color: OT.white,
                  borderRadius: "24px 24px 6px 24px",
                  padding: "16px 24px",
                  fontFamily: FONT.body,
                  fontSize: 22,
                  maxWidth: "84%",
                  lineHeight: 1.45,
                }}
              >
                Bagaimana definisi Fikih Tahawwulat dan rujukan ceramah aslinya?
              </div>
            </div>

            {/* AI Answer + Authentic Arabic Ibarah */}
            <div style={{ marginTop: 22 }}>
              <p
                style={{
                  margin: "0 0 16px",
                  fontFamily: FONT.body,
                  fontSize: 23,
                  lineHeight: 1.54,
                  color: OT.inkBody,
                }}
              >
                Fikih Tahawwulat merumuskan pemahaman syar'i atas hukum perubahan zaman sebagai{" "}
                <strong>Rukun Keempat</strong> dalam Hadis Jibril:
              </p>

              <div
                dir="rtl"
                lang="ar"
                style={{
                  backgroundColor: OT.subtle,
                  borderRadius: 18,
                  borderRight: `4px solid ${OT.ink}`,
                  padding: "20px 24px 16px",
                  textAlign: "right",
                }}
              >
                <div
                  style={{
                    fontFamily: FONT.arabic,
                    fontSize: 34,
                    lineHeight: 1.88,
                    color: OT.ink,
                  }}
                >
                  {REAL_DATA.tahawwulatIbarah}
                </div>
                <div
                  style={{
                    marginTop: 10,
                    fontFamily: FONT.arabic,
                    fontSize: 23,
                    color: OT.inkMuted,
                  }}
                >
                  النبذة الصغرى — الحبيب أبو بكر العدني · ص١٧
                </div>
              </div>
            </div>

            {/* Clickable YouTube Reference Link Card inside the AI Response */}
            <div
              style={{
                marginTop: 22,
                padding: "20px 24px",
                borderRadius: 24,
                backgroundColor: frame >= 224 && frame <= 234 ? OT.subtleHover : OT.paper,
                border: `1.5px solid ${frame >= 180 ? OT.ink : OT.borderLight}`,
                display: "flex",
                alignItems: "center",
                gap: 18,
                scale: `${frame >= 224 && frame <= 234 ? 0.97 : 1}`,
                opacity: interpolate(frame, [118, 148], [0, 1], CLAMP),
                translate: `0px ${interpolate(frame, [118, 150], [20, 0], {
                  ...CLAMP,
                  easing: EASE_OUT,
                })}px`,
              }}
            >
              <div
                style={{
                  width: 58,
                  height: 58,
                  borderRadius: 18,
                  backgroundColor: OT.ink,
                  display: "flex",
                  alignItems: "center",
                  justifyContent: "center",
                  flexShrink: 0,
                }}
              >
                <svg width={24} height={24} viewBox="0 0 24 24" fill={OT.white}>
                  <path d="M8 5.5v13l11-6.5-11-6.5z" />
                </svg>
              </div>
              <div style={{ flex: 1, minWidth: 0 }}>
                <div
                  dir="rtl"
                  lang="ar"
                  style={{
                    fontFamily: FONT.arabicUi,
                    fontSize: 22,
                    fontWeight: 700,
                    color: OT.ink,
                    textAlign: "left",
                  }}
                >
                  {REAL_DATA.tahawwulatLecture.title}
                </div>
                <div
                  style={{
                    marginTop: 4,
                    fontFamily: FONT.display,
                    fontSize: 18,
                    color: OT.inkMuted,
                  }}
                >
                  {REAL_DATA.tahawwulatLecture.shortUrl} · Putar di dalam aplikasi
                </div>
              </div>
            </div>

            {/* Two calm methodological anchors beneath the link card */}
            <div
              style={{
                marginTop: 18,
                display: "flex",
                gap: 12,
                opacity: interpolate(frame, [132, 162], [0, 1], CLAMP),
              }}
            >
              {[
                { title: "Manhaj Salamah", sub: "Penjagaan lisan, tangan & amanah" },
                { title: "Terhubung Timestamp", sub: "Langsung lompat ke menit ceramah" },
              ].map((m) => (
                <div
                  key={m.title}
                  style={{
                    flex: 1,
                    padding: "16px 20px",
                    borderRadius: 20,
                    backgroundColor: OT.paper,
                    border: `1px solid ${OT.borderSubtle}`,
                  }}
                >
                  <div style={{ fontFamily: FONT.display, fontSize: 19, fontWeight: 600, color: OT.ink }}>
                    {m.title}
                  </div>
                  <div style={{ marginTop: 4, fontFamily: FONT.body, fontSize: 17, color: OT.inkMuted }}>
                    {m.sub}
                  </div>
                </div>
              ))}
            </div>
          </div>

          {/* Intact status badge revealed when sheet closes */}
          <div
            style={{
              display: "flex",
              alignItems: "center",
              justifyContent: "space-between",
              paddingTop: 14,
              borderTop: `1px solid ${OT.borderSubtle}`,
            }}
          >
            <span style={{ fontFamily: FONT.display, fontSize: 18, color: OT.inkMuted }}>
              Percakapan tetap utuh · tanpa muat ulang
            </span>
            <span
              style={{
                fontFamily: FONT.display,
                fontSize: 17,
                fontWeight: 600,
                color: OT.ink,
              }}
            >
              Pop-up YouTube In-App
            </span>
          </div>
        </div>
      </AbsoluteFill>

      {/* Dark Barrier Scrim behind YouTube Bottom Sheet */}
      {sheetProgress > 0.005 && (
        <AbsoluteFill
          style={{
            backgroundColor: `rgba(9, 9, 11, ${scrimOp})`,
            pointerEvents: "none",
          }}
        />
      )}

      {/* Authentic Monochrome In-App YouTube Popup Bottom Sheet (1:1 mirror of youtube_popup_player.dart) */}
      {sheetProgress > 0.005 && (
        <div
          style={{
            position: "absolute",
            left: 36,
            right: 36,
            bottom: 180,
            backgroundColor: OT.white,
            borderRadius: 36,
            border: `1.5px solid ${OT.borderLight}`,
            boxShadow: "0 32px 96px rgba(0,0,0,0.45)",
            overflow: "hidden",
            translate: `0px ${sheetY}px`,
          }}
        >
          {/* Drag Handle + Header Row */}
          <div style={{ padding: "16px 26px 18px" }}>
            <div
              style={{
                width: 56,
                height: 6,
                borderRadius: 9999,
                backgroundColor: "rgba(18,19,23,0.22)",
                margin: "0 auto 18px",
              }}
            />
            <div style={{ display: "flex", alignItems: "center", gap: 16 }}>
              <div
                style={{
                  width: 46,
                  height: 46,
                  borderRadius: 9999,
                  backgroundColor: OT.subtle,
                  border: `1px solid ${OT.borderLight}`,
                  display: "flex",
                  alignItems: "center",
                  justifyContent: "center",
                  flexShrink: 0,
                }}
              >
                <svg width={20} height={20} viewBox="0 0 24 24" fill={OT.ink}>
                  <path d="M8 5.5v13l11-6.5-11-6.5z" />
                </svg>
              </div>
              <div style={{ flex: 1, minWidth: 0 }}>
                <div
                  style={{
                    fontFamily: FONT.display,
                    fontSize: 22,
                    fontWeight: 600,
                    color: OT.ink,
                    whiteSpace: "nowrap",
                    overflow: "hidden",
                    textOverflow: "ellipsis",
                  }}
                >
                  Video Rujukan · {REAL_DATA.tahawwulatLecture.speaker}
                </div>
                <div style={{ fontFamily: FONT.body, fontSize: 17, color: OT.inkMuted }}>
                  Geser ke bawah untuk kembali ke percakapan AI
                </div>
              </div>
              <div
                style={{
                  width: 42,
                  height: 42,
                  borderRadius: 9999,
                  backgroundColor: OT.subtle,
                  display: "flex",
                  alignItems: "center",
                  justifyContent: "center",
                  fontFamily: FONT.display,
                  fontSize: 24,
                  color: OT.ink,
                }}
              >
                ×
              </div>
            </div>
          </div>

          {/* 16:9 Embedded Monochrome Video Frame */}
          <div style={{ padding: "0 24px" }}>
            <div
              style={{
                position: "relative",
                width: "100%",
                height: 520,
                borderRadius: 26,
                backgroundColor: "#0B0B0D",
                overflow: "hidden",
                display: "flex",
                flexDirection: "column",
                justifyContent: "space-between",
                padding: "28px 30px",
              }}
            >
              {/* Subtle monochrome 3D Tahawwulat sculpture backdrop */}
              <Img
                src={staticFile("deepdive/tahawwulat-sculpture-v2.png")}
                style={{
                  position: "absolute",
                  right: -60,
                  top: -40,
                  width: 520,
                  height: 520,
                  objectFit: "contain",
                  opacity: 0.24,
                  filter: "grayscale(100%) contrast(1.15)",
                }}
              />

              {/* Top pill inside player */}
              <div
                style={{
                  position: "relative",
                  display: "flex",
                  alignItems: "center",
                  justifyContent: "space-between",
                }}
              >
                <div
                  style={{
                    display: "inline-flex",
                    alignItems: "center",
                    gap: 10,
                    padding: "8px 16px",
                    borderRadius: 9999,
                    backgroundColor: "rgba(255,255,255,0.12)",
                    border: `1px solid ${OT.obsidianBorder}`,
                    fontFamily: FONT.display,
                    fontSize: 17,
                    fontWeight: 600,
                    color: OT.lightText,
                  }}
                >
                  <span
                    style={{
                      width: 9,
                      height: 9,
                      borderRadius: 9999,
                      backgroundColor: OT.lightText,
                      opacity: 0.55 + 0.45 * Math.sin(frame * 0.2),
                    }}
                  />
                  <span>Arsip Ceramah · Mulai di {REAL_DATA.tahawwulatLecture.timestamp}</span>
                </div>
                <span style={{ fontFamily: FONT.display, fontSize: 17, color: OT.lightMuted }}>
                  HD · In-App
                </span>
              </div>

              {/* Center Arabic Title + Live Animated Audio Spectrum Bars */}
              <div style={{ position: "relative", textAlign: "center", padding: "0 14px" }}>
                <div
                  dir="rtl"
                  lang="ar"
                  style={{
                    fontFamily: FONT.arabic,
                    fontSize: 42,
                    lineHeight: 1.55,
                    color: OT.lightText,
                  }}
                >
                  {REAL_DATA.tahawwulatLecture.title}
                </div>

                {/* Live Beat-Synced Monochrome Acoustic Waveform */}
                <div
                  style={{
                    marginTop: 26,
                    height: 62,
                    display: "flex",
                    alignItems: "center",
                    justifyContent: "center",
                    gap: 7,
                  }}
                >
                  {Array.from({ length: 29 }).map((_, bi) => {
                    const centerDist = Math.abs(bi - 14) / 14;
                    const wave =
                      0.35 +
                      0.65 *
                        Math.abs(
                          Math.sin(frame * 0.16 + bi * 0.55) *
                            Math.cos(frame * 0.08 - bi * 0.25)
                        );
                    const h = Math.max(10, Math.round((1 - centerDist * 0.55) * 58 * wave));
                    return (
                      <div
                        key={bi}
                        style={{
                          width: 6,
                          height: h,
                          borderRadius: 9999,
                          backgroundColor: OT.lightText,
                          opacity: 0.42 + (1 - centerDist) * 0.52,
                        }}
                      />
                    );
                  })}
                </div>

                <div
                  style={{
                    marginTop: 20,
                    display: "inline-block",
                    padding: "8px 20px",
                    borderRadius: 12,
                    backgroundColor: "rgba(0,0,0,0.65)",
                    fontFamily: FONT.body,
                    fontSize: 21,
                    color: OT.lightText,
                  }}
                >
                  “Membaca pola perubahan zaman berdasar nash dan kaidah ulama.”
                </div>
              </div>

              {/* Video Scrubber Footer */}
              <div style={{ position: "relative" }}>
                <div
                  style={{
                    height: 6,
                    borderRadius: 9999,
                    backgroundColor: "rgba(255,255,255,0.20)",
                    overflow: "hidden",
                  }}
                >
                  <div
                    style={{
                      width: `${playProgress * 100}%`,
                      height: "100%",
                      backgroundColor: OT.lightText,
                      borderRadius: 9999,
                    }}
                  />
                </div>
                <div
                  style={{
                    marginTop: 10,
                    display: "flex",
                    justifyContent: "space-between",
                    fontFamily: FONT.display,
                    fontSize: 17,
                    color: OT.lightMuted,
                  }}
                >
                  <span>{currentTimeStr}</span>
                  <span>{REAL_DATA.tahawwulatLecture.duration}</span>
                </div>
              </div>
            </div>
          </div>

          {/* Bottom Sheet Action Pills (Salin + Buka di YouTube) */}
          <div
            style={{
              padding: "20px 26px 24px",
              display: "flex",
              alignItems: "center",
              justifyContent: "space-between",
              gap: 14,
            }}
          >
            <div
              style={{
                flex: 1,
                padding: "14px 20px",
                borderRadius: 9999,
                border: `1.5px solid ${OT.borderLight}`,
                textAlign: "center",
                fontFamily: FONT.display,
                fontSize: 19,
                fontWeight: 600,
                color: OT.ink,
              }}
            >
              Salin tautan
            </div>
            <div
              style={{
                flex: 1.3,
                padding: "14px 20px",
                borderRadius: 9999,
                backgroundColor: OT.ink,
                textAlign: "center",
                fontFamily: FONT.display,
                fontSize: 19,
                fontWeight: 600,
                color: OT.white,
              }}
            >
              Buka di YouTube
            </div>
          </div>
        </div>
      )}

      {/* Tactile Cursor */}
      <TactileCursor
        x={cursorX}
        y={cursorY}
        visible={cursorVis}
        clickFrame={clickFrame}
        frame={frame}
        dark={false}
      />

      {/* Obsidian Curtain Wipe into Act 6 */}
      <div
        style={{
          position: "absolute",
          left: 0,
          right: 0,
          top: 0,
          height: 1920,
          backgroundColor: OT.obsidian,
          translate: `0px ${exitWipe}px`,
          borderTopLeftRadius: 48,
          borderTopRightRadius: 48,
        }}
      />
    </AbsoluteFill>
  );
};
