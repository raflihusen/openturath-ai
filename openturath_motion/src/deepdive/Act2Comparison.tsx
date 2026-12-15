import type React from "react";
import { AbsoluteFill, interpolate, useCurrentFrame } from "remotion";
import { OpenTurathLogoMark } from "./components/LogoMark";
import {
  KickerPill,
  MaskedLine,
  MonochromeAtmosphere,
} from "./components/TactilePrimitives";
import { CLAMP, EASE_IN_OUT, EASE_OUT, FONT, OT, REAL_DATA, SAFE } from "./tokens";

/**
 * BABAK 2 — BANDING JAWABAN NYATA: AI UMUM vs OPENTURATH AI (f 0..600 · 6.0–16.0s)
 * Menggunakan studi kasus riil `q001` dari evaluation.json & evidence.json:
 * - AI Umum: ~1.700 karakter, rangkuman generik tanpa rujukan kitab induk
 * - OpenTurath AI: 28.600+ karakter, 10 ibarah kitab induk, 5 lapisan otoritas Syafi'i
 */
export const Act2Comparison: React.FC = () => {
  const frame = useCurrentFrame();

  // Typing animation synced to keystroke foley (local f 24..116)
  const fullQ = REAL_DATA.questionQ001;
  const typedLen = Math.round(
    interpolate(frame, [24, 114], [0, fullQ.length], CLAMP)
  );
  const shownQ = fullQ.slice(0, typedLen);
  const showCaret = frame >= 20 && frame < 126 && Math.floor(frame / 14) % 2 === 0;
  const sendPress = frame >= 122 && frame <= 132 ? 0.92 : 1;

  // Top faded card: AI Umum (f 140..176)
  const umumP = interpolate(frame, [140, 176], [0, 1], { ...CLAMP, easing: EASE_OUT });

  // Bottom inverted Obsidian hero card: OpenTurath AI (f 238..280, synced to global f 600 bloom)
  const otP = interpolate(frame, [238, 282], [0, 1], { ...CLAMP, easing: EASE_OUT });

  // Counter animation (0 -> 28.600+)
  const charCount = Math.round(
    interpolate(frame, [264, 342], [0, 28600], { ...CLAMP, easing: EASE_OUT })
  );
  const formattedChars = `${Math.floor(charCount / 1000)}.${String(
    charCount % 1000
  ).padStart(3, "0")}+`;

  // Dolly-zoom transition into Act 3 Macro Ibarah (f 556..600)
  const zoomP = interpolate(frame, [556, 600], [0, 1], {
    ...CLAMP,
    easing: EASE_IN_OUT,
  });
  const sceneScale = interpolate(zoomP, [0, 1], [1, 1.18]);
  const whiteWash = interpolate(zoomP, [0.45, 1], [0, 1], CLAMP);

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
          scale: `${sceneScale}`,
          transformOrigin: "540px 1040px",
        }}
      >
        {/* Header */}
        <div style={{ display: "flex", flexDirection: "column", alignItems: "flex-start" }}>
          <KickerPill
            label="UJI KUALITAS JAWABAN"
            dark={false}
            progress={interpolate(frame, [4, 28], [0, 1], CLAMP)}
          />
          <MaskedLine
            frame={frame}
            startFrame={10}
            duration={24}
            distance={42}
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
            Pertanyaan sama. Kedalaman berbeda.
          </MaskedLine>
        </div>

        {/* Prompt Input Bar (Authentic OpenTurath Composer) */}
        <div
          style={{
            marginTop: 28,
            backgroundColor: OT.white,
            borderRadius: 28,
            padding: "22px 24px 22px 28px",
            border: `1.5px solid ${OT.borderLight}`,
            boxShadow:
              "0 2px 6px rgba(18,19,23,0.04), 0 14px 30px -10px rgba(18,19,23,0.08)",
            display: "flex",
            alignItems: "center",
            gap: 18,
            opacity: interpolate(frame, [14, 34], [0, 1], CLAMP),
            translate: `0px ${interpolate(frame, [14, 36], [20, 0], {
              ...CLAMP,
              easing: EASE_OUT,
            })}px`,
          }}
        >
          <div
            style={{
              flex: 1,
              fontFamily: FONT.body,
              fontSize: 25,
              lineHeight: 1.4,
              color: OT.inkBody,
              minHeight: 70,
              display: "flex",
              alignItems: "center",
            }}
          >
            <span>
              {shownQ}
              {showCaret && (
                <span
                  style={{
                    display: "inline-block",
                    width: 2.5,
                    height: 26,
                    backgroundColor: OT.ink,
                    marginLeft: 3,
                    verticalAlign: "middle",
                  }}
                />
              )}
            </span>
          </div>

          <div
            style={{
              width: 56,
              height: 56,
              borderRadius: 9999,
              backgroundColor: frame >= 122 ? OT.ink : OT.subtle,
              display: "flex",
              alignItems: "center",
              justifyContent: "center",
              scale: `${sendPress}`,
              flexShrink: 0,
            }}
          >
            <svg width={24} height={24} viewBox="0 0 24 24" fill="none">
              <path
                d="M12 19V5M12 5L6 11M12 5L18 11"
                stroke={frame >= 122 ? OT.white : OT.inkMuted}
                strokeWidth={2.2}
                strokeLinecap="round"
                strokeLinejoin="round"
              />
            </svg>
          </div>
        </div>

        {/* CARD 1: AI UMUM (Quiet, faded, generic) */}
        <div
          style={{
            marginTop: 26,
            backgroundColor: OT.subtle,
            borderRadius: 30,
            padding: "26px 30px",
            border: `1px solid ${OT.borderLight}`,
            opacity: interpolate(umumP, [0, 1], [0, frame >= 260 ? 0.62 : 1], CLAMP),
            translate: `0px ${interpolate(umumP, [0, 1], [28, 0])}px`,
          }}
        >
          <div
            style={{
              display: "flex",
              alignItems: "center",
              justifyContent: "space-between",
            }}
          >
            <span
              style={{
                fontFamily: FONT.display,
                fontSize: 20,
                fontWeight: 600,
                letterSpacing: "0.08em",
                textTransform: "uppercase",
                color: OT.inkMuted,
              }}
            >
              AI Umum
            </span>
            <span
              style={{
                fontFamily: FONT.display,
                fontSize: 18,
                color: OT.inkTertiary,
                padding: "6px 14px",
                borderRadius: 9999,
                backgroundColor: "rgba(18,19,23,0.06)",
              }}
            >
              ~1.700 karakter · tanpa ibarah kitab induk
            </span>
          </div>

          <p
            style={{
              margin: "16px 0 0",
              fontFamily: FONT.body,
              fontSize: 23,
              lineHeight: 1.5,
              color: OT.inkMuted,
            }}
          >
            {REAL_DATA.aiUmumSummary}
          </p>

          {/* Blurred placeholder lines showing lack of primary textual depth */}
          <div style={{ display: "flex", gap: 10, marginTop: 14, opacity: 0.45 }}>
            <div style={{ height: 10, width: "54%", borderRadius: 99, backgroundColor: OT.borderStrong }} />
            <div style={{ height: 10, width: "26%", borderRadius: 99, backgroundColor: OT.borderStrong }} />
          </div>
        </div>

        {/* CARD 2: OPENTURATH AI (Single Inverted Obsidian Focus Block — V7 §2.3) */}
        <div
          style={{
            marginTop: 22,
            flex: 1,
            backgroundColor: OT.ink,
            borderRadius: 38,
            padding: "32px 32px 28px",
            border: `1.5px solid ${OT.obsidianRim}`,
            boxShadow:
              "0 24px 64px -16px rgba(18,19,23,0.34), inset 0 1px 0 rgba(255,255,255,0.18)",
            display: "flex",
            flexDirection: "column",
            opacity: interpolate(otP, [0, 0.45], [0, 1], CLAMP),
            translate: `0px ${interpolate(otP, [0, 1], [56, 0])}px`,
            scale: `${interpolate(otP, [0, 1], [0.96, 1])}`,
          }}
        >
          {/* Card Header */}
          <div
            style={{
              display: "flex",
              alignItems: "center",
              justifyContent: "space-between",
            }}
          >
            <div style={{ display: "flex", alignItems: "center", gap: 14 }}>
              <div
                style={{
                  width: 44,
                  height: 44,
                  borderRadius: 14,
                  backgroundColor: "rgba(255,255,255,0.10)",
                  display: "flex",
                  alignItems: "center",
                  justifyContent: "center",
                }}
              >
                <OpenTurathLogoMark size={28} color={OT.lightText} />
              </div>
              <div>
                <div
                  style={{
                    fontFamily: FONT.display,
                    fontSize: 26,
                    fontWeight: 600,
                    color: OT.lightText,
                    letterSpacing: "-0.02em",
                  }}
                >
                  OpenTurath AI
                </div>
                <div
                  style={{
                    fontFamily: FONT.display,
                    fontSize: 17,
                    color: OT.lightMuted,
                  }}
                >
                  AI Fikih Syafi'i · Spesialis Mazhab
                </div>
              </div>
            </div>

            <div
              style={{
                padding: "8px 18px",
                borderRadius: 9999,
                backgroundColor: "rgba(255,255,255,0.11)",
                border: `1px solid ${OT.obsidianBorderStrong}`,
                fontFamily: FONT.display,
                fontSize: 17,
                fontWeight: 600,
                color: OT.lightText,
              }}
            >
              ▸ Mode: Syarah Masalah
            </div>
          </div>

          {/* Empirical Metrics Row */}
          <div
            style={{
              marginTop: 24,
              display: "flex",
              gap: 14,
            }}
          >
            {[
              { value: formattedChars, label: "Karakter syarah" },
              { value: "10", label: "Ibarah kitab induk" },
              { value: "5 Lapis", label: "Otoritas tarjih" },
            ].map((stat, idx) => {
              const sp = interpolate(frame, [268 + idx * 14, 298 + idx * 14], [0, 1], {
                ...CLAMP,
                easing: EASE_OUT,
              });
              return (
                <div
                  key={stat.label}
                  style={{
                    flex: 1,
                    backgroundColor: "rgba(255,255,255,0.06)",
                    borderRadius: 20,
                    padding: "16px 18px",
                    border: `1px solid ${OT.obsidianBorder}`,
                    opacity: sp,
                    translate: `0px ${interpolate(sp, [0, 1], [16, 0])}px`,
                  }}
                >
                  <div
                    style={{
                      fontFamily: FONT.display,
                      fontSize: 32,
                      fontWeight: 600,
                      color: OT.lightText,
                      letterSpacing: "-0.03em",
                    }}
                  >
                    {stat.value}
                  </div>
                  <div
                    style={{
                      marginTop: 4,
                      fontFamily: FONT.body,
                      fontSize: 17,
                      color: OT.lightMuted,
                    }}
                  >
                    {stat.label}
                  </div>
                </div>
              );
            })}
          </div>

          {/* 5-Layer Authoritative Provenance Chain */}
          <div
            style={{
              marginTop: 22,
              paddingBottom: 10,
              borderBottom: `1px solid ${OT.obsidianBorder}`,
              display: "flex",
              alignItems: "center",
              justifyContent: "space-between",
              opacity: interpolate(frame, [300, 326], [0, 1], CLAMP),
            }}
          >
            <span
              style={{
                fontFamily: FONT.display,
                fontSize: 15,
                fontWeight: 600,
                letterSpacing: "0.14em",
                textTransform: "uppercase",
                color: OT.lightMuted,
              }}
            >
              Silsilah Rujukan Kitab Induk
            </span>
            <span
              style={{
                fontFamily: FONT.display,
                fontSize: 15,
                color: OT.lightSubtle,
              }}
            >
              Matan → Syarah → Hasyiyah
            </span>
          </div>

          <div
            style={{
              marginTop: 14,
              display: "flex",
              flexDirection: "column",
              gap: 11,
              flex: 1,
              justifyContent: "space-between",
            }}
          >
            {REAL_DATA.otLayers.map((layer, idx) => {
              const lp = interpolate(frame, [316 + idx * 24, 348 + idx * 24], [0, 1], {
                ...CLAMP,
                easing: EASE_OUT,
              });
              const highlight = idx === 1 && frame >= 480;
              return (
                <div
                  key={layer.book}
                  style={{
                    display: "flex",
                    alignItems: "center",
                    justifyContent: "space-between",
                    padding: "16px 22px",
                    borderRadius: 20,
                    backgroundColor: highlight
                      ? "rgba(255,255,255,0.16)"
                      : "rgba(255,255,255,0.055)",
                    border: `1px solid ${
                      highlight ? "rgba(255,255,255,0.42)" : OT.obsidianBorder
                    }`,
                    opacity: lp,
                    translate: `0px ${interpolate(lp, [0, 1], [22, 0])}px`,
                  }}
                >
                  <div style={{ display: "flex", flexDirection: "column", gap: 3 }}>
                    <span
                      style={{
                        fontFamily: FONT.display,
                        fontSize: 19,
                        fontWeight: 600,
                        color: OT.lightText,
                      }}
                    >
                      {layer.author}
                    </span>
                    <span
                      style={{
                        fontFamily: FONT.body,
                        fontSize: 17,
                        color: OT.lightMuted,
                      }}
                    >
                      {layer.role}
                    </span>
                  </div>

                  <div
                    dir="rtl"
                    lang="ar"
                    style={{
                      display: "flex",
                      flexDirection: "column",
                      alignItems: "flex-end",
                      textAlign: "right",
                    }}
                  >
                    <span
                      style={{
                        fontFamily: FONT.arabic,
                        fontSize: 28,
                        fontWeight: 700,
                        lineHeight: 1.45,
                        color: OT.lightText,
                      }}
                    >
                      {layer.book}
                    </span>
                    <span
                      style={{
                        fontFamily: FONT.arabic,
                        fontSize: 21,
                        lineHeight: 1.3,
                        color: OT.lightMuted,
                      }}
                    >
                      {layer.loc}
                    </span>
                  </div>
                </div>
              );
            })}
          </div>
        </div>
      </AbsoluteFill>

      {/* Clean Paper Dissolve into Act 3 */}
      <AbsoluteFill
        style={{
          backgroundColor: OT.white,
          opacity: whiteWash,
          pointerEvents: "none",
        }}
      />
    </AbsoluteFill>
  );
};
