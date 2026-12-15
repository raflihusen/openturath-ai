import type React from "react";
import { AbsoluteFill, interpolate, useCurrentFrame } from "remotion";
import { OpenTurathLogoMark } from "./components/LogoMark";
import {
  DotFieldBackdrop,
  KickerPill,
  MaskedLine,
  MonochromeAtmosphere,
} from "./components/TactilePrimitives";
import { CLAMP, EASE_IN_OUT, EASE_OUT, FONT, OT, SAFE } from "./tokens";

/**
 * BABAK 6 — MULTI-PLATFORM ECOSYSTEM & SKALA NYATA (f 0..360 · 46.0–52.0s · Obsidian #09090B)
 * Menampilkan satu pengalaman konsisten di 4 platform nyata:
 * macOS (Universal), Windows (.exe), Android (APK), dan Linux (.deb/.AppImage)
 * + 3 bahasa setara (ID · EN · AR) + metrik skala (5.300+ Kitab · 24 Ruang AI · 4 Platform).
 */
export const Act6MultiPlatform: React.FC = () => {
  const frame = useCurrentFrame();

  // Staggered device card unfold synced to audio ticks at global f 2805, 2838, 2871, 2904
  // Global act6 starts at 2760 -> local frames: 45, 78, 111, 144
  const pMac = interpolate(frame, [38, 76], [0, 1], { ...CLAMP, easing: EASE_OUT });
  const pWin = interpolate(frame, [72, 110], [0, 1], { ...CLAMP, easing: EASE_OUT });
  const pAnd = interpolate(frame, [104, 142], [0, 1], { ...CLAMP, easing: EASE_OUT });
  const pLin = interpolate(frame, [136, 174], [0, 1], { ...CLAMP, easing: EASE_OUT });

  // Clean Parchment iris/dissolve into Act 7 Finale (synced to reverse swell at f 306..360)
  const exitWash = interpolate(frame, [332, 360], [0, 1], {
    ...CLAMP,
    easing: EASE_IN_OUT,
  });

  const platforms = [
    {
      name: "macOS",
      detail: "Universal · Apple Silicon & Intel",
      badge: "5 Tab Desktop",
      p: pMac,
      arabic: "نظام ماك",
      kind: "desktop" as const,
    },
    {
      name: "Windows",
      detail: "Installer Desktop Native (.exe)",
      badge: "5 Tab Desktop",
      p: pWin,
      arabic: "ويندوز",
      kind: "desktop" as const,
    },
    {
      name: "Android",
      detail: "Beranda Minimalis & Catatan",
      badge: "Mobile App",
      p: pAnd,
      arabic: "أندرويد",
      kind: "mobile" as const,
    },
    {
      name: "Linux",
      detail: "Paket .deb & AppImage x86_64",
      badge: "Desktop Native",
      p: pLin,
      arabic: "لينكس",
      kind: "linux" as const,
    },
  ];

  return (
    <AbsoluteFill style={{ backgroundColor: OT.obsidian, overflow: "hidden" }}>
      <DotFieldBackdrop frame={frame} dark cx={540} cy={920} opacity={0.6} />
      <MonochromeAtmosphere dark />

      <AbsoluteFill
        style={{
          paddingTop: SAFE.top,
          paddingBottom: SAFE.bottom,
          paddingLeft: SAFE.x,
          paddingRight: SAFE.x,
          display: "flex",
          flexDirection: "column",
          justifyContent: "space-between",
        }}
      >
        {/* Header */}
        <div style={{ display: "flex", flexDirection: "column", alignItems: "flex-start" }}>
          <KickerPill
            label="LINTAS PLATFORM · SATU PENGALAMAN"
            dark
            progress={interpolate(frame, [4, 28], [0, 1], CLAMP)}
          />
          <MaskedLine
            frame={frame}
            startFrame={10}
            duration={24}
            distance={44}
            style={{
              marginTop: 18,
              fontFamily: FONT.display,
              fontSize: 54,
              fontWeight: 600,
              letterSpacing: "-0.035em",
              lineHeight: 1.07,
              color: OT.lightText,
            }}
          >
            Hadir di setiap meja belajar.
          </MaskedLine>
        </div>

        {/* 2×2 Architectural Device Grid */}
        <div
          style={{
            marginTop: 28,
            display: "grid",
            gridTemplateColumns: "1fr 1fr",
            gap: 18,
            flex: 1,
            alignContent: "center",
          }}
        >
          {platforms.map((pf) => {
            const y = interpolate(pf.p, [0, 1], [42, 0]);
            const sc = interpolate(pf.p, [0, 1], [0.93, 1]);
            return (
              <div
                key={pf.name}
                style={{
                  backgroundColor: OT.obsidianCard,
                  borderRadius: 32,
                  padding: "26px 26px 24px",
                  border: `1.5px solid ${OT.obsidianBorderStrong}`,
                  boxShadow:
                    "0 24px 54px rgba(0,0,0,0.55), inset 0 1px 0 rgba(255,255,255,0.16)",
                  display: "flex",
                  flexDirection: "column",
                  justifyContent: "space-between",
                  height: 390,
                  opacity: interpolate(pf.p, [0, 0.45], [0, 1], CLAMP),
                  translate: `0px ${y}px`,
                  scale: `${sc}`,
                }}
              >
                {/* Top badge + Mini wireframe preview */}
                <div>
                  <div
                    style={{
                      display: "flex",
                      alignItems: "center",
                      justifyContent: "space-between",
                    }}
                  >
                    <span
                      style={{
                        padding: "6px 14px",
                        borderRadius: 9999,
                        backgroundColor: "rgba(255,255,255,0.09)",
                        fontFamily: FONT.display,
                        fontSize: 15,
                        fontWeight: 600,
                        color: OT.lightText,
                      }}
                    >
                      {pf.badge}
                    </span>
                    <span
                      dir="rtl"
                      lang="ar"
                      style={{
                        fontFamily: FONT.arabicUi,
                        fontSize: 19,
                        color: OT.lightSubtle,
                      }}
                    >
                      {pf.arabic}
                    </span>
                  </div>

                  {/* Miniature bespoke UI silhouette per platform */}
                  <div
                    style={{
                      marginTop: 20,
                      height: 175,
                      borderRadius: 20,
                      backgroundColor: "#111114",
                      border: `1px solid ${OT.obsidianBorder}`,
                      padding: 14,
                      display: "flex",
                      flexDirection: "column",
                      justifyContent: "space-between",
                    }}
                  >
                    {pf.kind === "mobile" ? (
                      <div
                        style={{
                          width: 112,
                          height: "100%",
                          margin: "0 auto",
                          borderRadius: 18,
                          border: `1.5px solid ${OT.obsidianBorderStrong}`,
                          backgroundColor: OT.obsidianCard,
                          padding: 10,
                          display: "flex",
                          flexDirection: "column",
                          justifyContent: "space-between",
                        }}
                      >
                        <div style={{ width: 28, height: 4, borderRadius: 99, backgroundColor: "rgba(255,255,255,0.28)", margin: "0 auto" }} />
                        <div style={{ display: "flex", flexDirection: "column", gap: 6 }}>
                          <div style={{ height: 10, width: "80%", borderRadius: 4, backgroundColor: "rgba(255,255,255,0.75)" }} />
                          <div style={{ height: 24, borderRadius: 8, backgroundColor: "rgba(255,255,255,0.12)", borderRight: "2px solid #FAFAFA" }} />
                          <div style={{ height: 24, borderRadius: 8, backgroundColor: "rgba(255,255,255,0.07)" }} />
                        </div>
                        <div style={{ display: "flex", justifyContent: "space-around" }}>
                          {[0, 1, 2, 3].map((d) => (
                            <div key={d} style={{ width: 10, height: 10, borderRadius: 99, backgroundColor: d === 0 ? "#FAFAFA" : "rgba(255,255,255,0.22)" }} />
                          ))}
                        </div>
                      </div>
                    ) : (
                      <>
                        {/* Mini window chrome */}
                        <div style={{ display: "flex", alignItems: "center", gap: 6 }}>
                          {[0, 1, 2].map((d) => (
                            <div key={d} style={{ width: 7, height: 7, borderRadius: 99, backgroundColor: "rgba(255,255,255,0.28)" }} />
                          ))}
                          <div style={{ marginLeft: 8, display: "flex", gap: 5, flex: 1 }}>
                            {[0, 1, 2, 3, 4].map((t) => (
                              <div
                                key={t}
                                style={{
                                  flex: 1,
                                  height: 12,
                                  borderRadius: 6,
                                  backgroundColor:
                                    t === 0 ? OT.lightText : "rgba(255,255,255,0.09)",
                                }}
                              />
                            ))}
                          </div>
                        </div>

                        {/* Mini ibarah content block */}
                        <div
                          style={{
                            flex: 1,
                            marginTop: 10,
                            borderRadius: 12,
                            backgroundColor: "rgba(255,255,255,0.05)",
                            borderRight: `3px solid ${OT.lightText}`,
                            padding: "12px 14px",
                            display: "flex",
                            flexDirection: "column",
                            justifyContent: "center",
                            alignItems: "flex-end",
                            gap: 8,
                          }}
                        >
                          <div style={{ width: "86%", height: 9, borderRadius: 99, backgroundColor: "rgba(255,255,255,0.72)" }} />
                          <div style={{ width: "68%", height: 9, borderRadius: 99, backgroundColor: "rgba(255,255,255,0.45)" }} />
                          <div style={{ width: "44%", height: 7, borderRadius: 99, backgroundColor: "rgba(255,255,255,0.22)" }} />
                        </div>

                        {/* Mini composer */}
                        <div
                          style={{
                            marginTop: 10,
                            height: 22,
                            borderRadius: 99,
                            backgroundColor: "rgba(255,255,255,0.06)",
                            border: `1px solid ${OT.obsidianBorder}`,
                          }}
                        />
                      </>
                    )}
                  </div>
                </div>

                {/* Platform Name & Detail */}
                <div>
                  <div
                    style={{
                      fontFamily: FONT.display,
                      fontSize: 32,
                      fontWeight: 600,
                      color: OT.lightText,
                      letterSpacing: "-0.025em",
                    }}
                  >
                    {pf.name}
                  </div>
                  <div
                    style={{
                      marginTop: 4,
                      fontFamily: FONT.body,
                      fontSize: 18,
                      color: OT.lightMuted,
                    }}
                  >
                    {pf.detail}
                  </div>
                </div>
              </div>
            );
          })}
        </div>

        {/* 3 Equal Languages + Master Scale Summary Bar */}
        <div
          style={{
            marginTop: 22,
            display: "flex",
            flexDirection: "column",
            gap: 14,
            opacity: interpolate(frame, [168, 206], [0, 1], CLAMP),
            translate: `0px ${interpolate(frame, [168, 208], [20, 0], {
              ...CLAMP,
              easing: EASE_OUT,
            })}px`,
          }}
        >
          {/* 3 Equal Languages Pill Bar */}
          <div
            style={{
              display: "flex",
              alignItems: "center",
              justifyContent: "space-between",
              padding: "16px 26px",
              borderRadius: 24,
              backgroundColor: OT.obsidianCard,
              border: `1px solid ${OT.obsidianBorder}`,
            }}
          >
            <div style={{ display: "flex", alignItems: "center", gap: 12 }}>
              <OpenTurathLogoMark size={26} color={OT.lightText} />
              <span
                style={{
                  fontFamily: FONT.display,
                  fontSize: 20,
                  fontWeight: 600,
                  color: OT.lightText,
                }}
              >
                Tiga bahasa setara
              </span>
            </div>
            <div style={{ display: "flex", gap: 10 }}>
              {["ID", "EN", "العربية"].map((lang) => (
                <span
                  key={lang}
                  style={{
                    padding: "6px 16px",
                    borderRadius: 9999,
                    backgroundColor: "rgba(255,255,255,0.10)",
                    border: `1px solid ${OT.obsidianBorderStrong}`,
                    fontFamily: lang === "العربية" ? FONT.arabicUi : FONT.display,
                    fontSize: 18,
                    fontWeight: 600,
                    color: OT.lightText,
                  }}
                >
                  {lang}
                </span>
              ))}
            </div>
          </div>

          {/* Final Factual Trio */}
          <div style={{ display: "flex", gap: 14 }}>
            {[
              { n: "5.300+", l: "Kitab primer" },
              { n: "24", l: "Ruang AI aktif" },
              { n: "4+ Juta", l: "Halaman kitab" },
            ].map((s) => (
              <div
                key={s.l}
                style={{
                  flex: 1,
                  padding: "18px 16px",
                  borderRadius: 24,
                  backgroundColor: "rgba(255,255,255,0.06)",
                  border: `1px solid ${OT.obsidianBorder}`,
                  textAlign: "center",
                }}
              >
                <div
                  style={{
                    fontFamily: FONT.display,
                    fontSize: 34,
                    fontWeight: 600,
                    color: OT.lightText,
                    letterSpacing: "-0.03em",
                  }}
                >
                  {s.n}
                </div>
                <div
                  style={{
                    marginTop: 4,
                    fontFamily: FONT.body,
                    fontSize: 18,
                    color: OT.lightMuted,
                  }}
                >
                  {s.l}
                </div>
              </div>
            ))}
          </div>
        </div>
      </AbsoluteFill>

      {/* Clean Luminous Dissolve into Act 7 Parchment Finale */}
      <AbsoluteFill
        style={{
          backgroundColor: OT.paper,
          opacity: exitWash,
          pointerEvents: "none",
        }}
      />
    </AbsoluteFill>
  );
};
