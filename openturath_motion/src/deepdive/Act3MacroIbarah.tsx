import type React from "react";
import { AbsoluteFill, interpolate, useCurrentFrame } from "remotion";
import {
  KickerPill,
  MaskedLine,
  MonochromeAtmosphere,
  TactileCursor,
} from "./components/TactilePrimitives";
import { CLAMP, EASE_IN_OUT, EASE_OUT, FONT, OT, REAL_DATA, SAFE } from "./tokens";

/**
 * BABAK 3 — MACRO IBARAH ARAB (LOTUSHUSEN) & KONTROL BACAAN (f 0..600 · 16.0–26.0s)
 * Memamerkan keaslian ruang baca OpenTurath v2.0 (16 Desember 2026):
 * 1. Tampilan WebView bersih tanpa bar/scrim (0px celah)
 * 2. Blok .ot-ibarah asli berharakat penuh dengan font LotusHusen + Source Sans 3
 * 3. Slider "Tampilan bacaan" membesar mulus 1.0x -> 1.5x -> 1.85x secara seragam
 * 4. Klik "Salin ibarah" -> micro-press -> AppSnackBar "Ibarah tersalin."
 */
export const Act3MacroIbarah: React.FC = () => {
  const frame = useCurrentFrame();

  // Slider drag animation synced to haptic ticks at global f 1160..1285 (local f 200..325)
  const sliderVal = interpolate(frame, [195, 255, 325], [0, 0.55, 1.0], {
    ...CLAMP,
    easing: EASE_IN_OUT,
  });
  const textScaleLabel = interpolate(sliderVal, [0, 1], [1.0, 2.0]);
  const latinSize = interpolate(sliderVal, [0, 1], [23, 30]);
  // Optical calibration: LotusHusen scales harmoniously alongside Source Sans 3 (size-adjust 122%)
  const arabicSize = interpolate(sliderVal, [0, 1], [36, 48]);

  // Copy button interaction at local f 435 (global f 1395)
  const copied = frame >= 435;
  const copyPress =
    frame >= 432 && frame <= 442
      ? interpolate(frame, [432, 436, 442], [1, 0.94, 1], CLAMP)
      : 1;
  const snackP = interpolate(frame, [440, 466], [0, 1], { ...CLAMP, easing: EASE_OUT });

  // Tactile cursor choreography (pixel-verified from still frames):
  // 1) Enters to slider knob: track spans x=142..924 at y=1638
  // 2) Glides up to "Salin ibarah" pill button at x=192, y=1460 and clicks at f 435
  const cursorVis = interpolate(frame, [155, 175, 515, 535], [0, 1, 1, 0], CLAMP);
  const knobX = interpolate(sliderVal, [0, 1], [146, 924]);

  const cursorX =
    frame < 345
      ? interpolate(frame, [160, 192], [540, 146], { ...CLAMP, easing: EASE_OUT }) +
        (frame >= 192 ? knobX - 146 : 0)
      : interpolate(frame, [348, 418], [924, 196], { ...CLAMP, easing: EASE_IN_OUT });

  const cursorY =
    frame < 345
      ? interpolate(frame, [160, 192], [1760, 1638], { ...CLAMP, easing: EASE_OUT })
      : interpolate(frame, [348, 418], [1638, 1462], { ...CLAMP, easing: EASE_IN_OUT });

  // Pull-back transition into Obsidian Desktop (f 560..600)
  const exitP = interpolate(frame, [558, 600], [0, 1], {
    ...CLAMP,
    easing: EASE_IN_OUT,
  });

  return (
    <AbsoluteFill style={{ backgroundColor: OT.white, overflow: "hidden" }}>
      <MonochromeAtmosphere dark={false} />

      <AbsoluteFill
        style={{
          paddingTop: SAFE.top,
          paddingBottom: SAFE.bottom,
          paddingLeft: SAFE.x,
          paddingRight: SAFE.x,
          display: "flex",
          flexDirection: "column",
          scale: `${interpolate(exitP, [0, 1], [1, 0.88])}`,
          opacity: interpolate(exitP, [0.45, 1], [1, 0], CLAMP),
        }}
      >
        {/* Header */}
        <div style={{ display: "flex", flexDirection: "column", alignItems: "flex-start" }}>
          <KickerPill
            label="TIPOGRAFI KITAB · LOTUSHUSEN"
            dark={false}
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
              fontSize: 52,
              fontWeight: 600,
              letterSpacing: "-0.035em",
              lineHeight: 1.08,
              color: OT.ink,
            }}
          >
            Ibarah asli. Setajam kitab cetak.
          </MaskedLine>
        </div>

        {/* Authentic OpenTurath Chat Reading Viewport (0px top bar clutter) */}
        <div
          style={{
            marginTop: 32,
            backgroundColor: OT.paper,
            borderRadius: 34,
            border: `1.5px solid ${OT.borderLight}`,
            padding: "32px 32px 28px",
            boxShadow:
              "0 2px 6px rgba(18,19,23,0.04), 0 20px 50px -16px rgba(18,19,23,0.10)",
            display: "flex",
            flexDirection: "column",
            flex: 1,
            justifyContent: "space-between",
            opacity: interpolate(frame, [16, 44], [0, 1], CLAMP),
            translate: `0px ${interpolate(frame, [16, 46], [28, 0], {
              ...CLAMP,
              easing: EASE_OUT,
            })}px`,
          }}
        >
          <div>
            {/* Subtle app header row inside reading pane */}
            <div
              style={{
                display: "flex",
                alignItems: "center",
                justifyContent: "space-between",
                paddingBottom: 18,
                borderBottom: `1px solid ${OT.borderSubtle}`,
              }}
            >
              <div style={{ display: "flex", alignItems: "center", gap: 10 }}>
                <div
                  style={{
                    width: 10,
                    height: 10,
                    borderRadius: 9999,
                    backgroundColor: OT.ink,
                  }}
                />
                <span
                  style={{
                    fontFamily: FONT.display,
                    fontSize: 21,
                    fontWeight: 600,
                    color: OT.ink,
                  }}
                >
                  AI Fikih Syafi'i
                </span>
              </div>
              <span
                style={{
                  fontFamily: FONT.display,
                  fontSize: 18,
                  color: OT.inkMuted,
                }}
              >
                Source Sans 3 · LotusHusen
              </span>
            </div>

            {/* Latin Editorial Intro Paragraph (scales seamlessly with slider) */}
            <p
              style={{
                margin: "24px 0 22px",
                fontFamily: FONT.body,
                fontSize: latinSize,
                lineHeight: 1.56,
                color: OT.inkBody,
                opacity: interpolate(frame, [30, 56], [0, 1], CLAMP),
              }}
            >
              {REAL_DATA.macroIbarah.lead}
            </p>

            {/* Authentic .ot-ibarah Block (exact mirror of notebook_skin.dart!) */}
            <div
              dir="rtl"
              lang="ar"
              style={{
                backgroundColor: OT.subtle,
                borderRadius: 18,
                borderRight: `4px solid ${OT.ink}`,
                padding: "24px 28px 20px",
                textAlign: "right",
                opacity: interpolate(frame, [48, 80], [0, 1], CLAMP),
                translate: `0px ${interpolate(frame, [48, 82], [22, 0], {
                  ...CLAMP,
                  easing: EASE_OUT,
                })}px`,
              }}
            >
              <div
                style={{
                  fontFamily: FONT.arabic,
                  fontSize: arabicSize,
                  fontWeight: 400,
                  lineHeight: 1.9,
                  letterSpacing: 0,
                  color: OT.ink,
                  fontFeatureSettings: '"ccmp" 1, "rlig" 1, "mark" 1, "mkmk" 1, "kern" 1',
                }}
              >
                {REAL_DATA.macroIbarah.arabic}
              </div>

              <div
                style={{
                  marginTop: 18,
                  paddingTop: 14,
                  borderTop: `1px solid ${OT.borderLight}`,
                  display: "flex",
                  justifyContent: "space-between",
                  alignItems: "center",
                }}
              >
                <span
                  style={{
                    fontFamily: FONT.arabic,
                    fontSize: 26,
                    fontWeight: 700,
                    color: OT.inkBody,
                  }}
                >
                  {REAL_DATA.macroIbarah.sourceBook}
                </span>
                <span
                  style={{
                    fontFamily: FONT.arabic,
                    fontSize: 24,
                    color: OT.inkMuted,
                  }}
                >
                  {REAL_DATA.macroIbarah.sourceLoc}
                </span>
              </div>
            </div>

            {/* Translation & Scholarly Note below .ot-ibarah (scales seamlessly with slider) */}
            <div
              style={{
                marginTop: 22,
                paddingLeft: 18,
                borderLeft: `2px solid ${OT.borderLight}`,
                opacity: interpolate(frame, [74, 104], [0, 1], CLAMP),
              }}
            >
              <p
                style={{
                  margin: 0,
                  fontFamily: FONT.body,
                  fontStyle: "italic",
                  fontSize: Math.round(latinSize * 0.88),
                  lineHeight: 1.54,
                  color: OT.inkMuted,
                }}
              >
                “Apabila kulit laki-laki dan perempuan ajnabiyyah yang telah mencapai batas syahwat bertemu langsung, maka batal wudhu keduanya — baik dengan syahwat maupun tidak, disengaja maupun lupa.”
              </p>
            </div>
          </div>

          {/* Action Row under ibarah: Salin ibarah + Simpan ke Catatan */}
          <div
            style={{
              marginTop: 22,
              display: "flex",
              alignItems: "center",
              justifyContent: "space-between",
              gap: 14,
              opacity: interpolate(frame, [88, 114], [0, 1], CLAMP),
            }}
          >
            <div style={{ display: "flex", gap: 12 }}>
              {/* Primary micro-action: Salin ibarah */}
              <div
                style={{
                  display: "inline-flex",
                  alignItems: "center",
                  gap: 10,
                  padding: "14px 26px",
                  borderRadius: 9999,
                  backgroundColor: copied ? OT.ink : OT.white,
                  border: `1.5px solid ${copied ? OT.ink : OT.borderStrong}`,
                  color: copied ? OT.white : OT.ink,
                  fontFamily: FONT.display,
                  fontSize: 20,
                  fontWeight: 600,
                  scale: `${copyPress}`,
                }}
              >
                {copied ? (
                  <svg width={20} height={20} viewBox="0 0 24 24" fill="none">
                    <path
                      d="M5 13l4 4L19 7"
                      stroke={OT.white}
                      strokeWidth={2.4}
                      strokeLinecap="round"
                      strokeLinejoin="round"
                    />
                  </svg>
                ) : (
                  <svg width={20} height={20} viewBox="0 0 24 24" fill="none">
                    <rect x={9} y={9} width={11} height={11} rx={2.5} stroke={OT.ink} strokeWidth={1.8} />
                    <path d="M5 15H4a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2h9a2 2 0 0 1 2 2v1" stroke={OT.ink} strokeWidth={1.8} />
                  </svg>
                )}
                <span>{copied ? "Ibarah tersalin" : "Salin ibarah"}</span>
              </div>

              <div
                style={{
                  display: "inline-flex",
                  alignItems: "center",
                  gap: 8,
                  padding: "14px 24px",
                  borderRadius: 9999,
                  backgroundColor: OT.white,
                  border: `1.5px solid ${OT.borderLight}`,
                  color: OT.inkMuted,
                  fontFamily: FONT.display,
                  fontSize: 20,
                  fontWeight: 500,
                }}
              >
                Simpan catatan
              </div>
            </div>

            <span
              style={{
                fontFamily: FONT.display,
                fontSize: 18,
                color: OT.inkTertiary,
              }}
            >
              RTL · Bidi Utuh
            </span>
          </div>
        </div>

        {/* Reading Scale Control Panel ("Tampilan bacaan" 1.0x -> 2.0x) */}
        <div
          style={{
            marginTop: 22,
            backgroundColor: OT.white,
            borderRadius: 28,
            padding: "24px 30px",
            border: `1.5px solid ${OT.borderLight}`,
            boxShadow: "0 14px 36px -12px rgba(18,19,23,0.10)",
            opacity: interpolate(frame, [120, 152], [0, 1], CLAMP),
            translate: `0px ${interpolate(frame, [120, 154], [24, 0], {
              ...CLAMP,
              easing: EASE_OUT,
            })}px`,
          }}
        >
          <div
            style={{
              display: "flex",
              alignItems: "center",
              justifyContent: "space-between",
              marginBottom: 18,
            }}
          >
            <div style={{ display: "flex", alignItems: "center", gap: 12 }}>
              <span
                style={{
                  fontFamily: FONT.display,
                  fontSize: 22,
                  fontWeight: 600,
                  color: OT.ink,
                }}
              >
                Tampilan bacaan
              </span>
              <span
                style={{
                  fontFamily: FONT.body,
                  fontSize: 18,
                  color: OT.inkMuted,
                }}
              >
                Arab & Latin membesar seragam
              </span>
            </div>
            <div
              style={{
                padding: "6px 16px",
                borderRadius: 9999,
                backgroundColor: OT.ink,
                color: OT.white,
                fontFamily: FONT.display,
                fontSize: 20,
                fontWeight: 600,
              }}
            >
              {textScaleLabel.toFixed(1)}×
            </div>
          </div>

          {/* Slider Track */}
          <div
            style={{
              display: "flex",
              alignItems: "center",
              gap: 22,
            }}
          >
            <span style={{ fontFamily: FONT.display, fontSize: 19, color: OT.inkMuted, fontWeight: 600 }}>
              Aa
            </span>
            <div
              style={{
                position: "relative",
                flex: 1,
                height: 8,
                borderRadius: 9999,
                backgroundColor: OT.subtle,
              }}
            >
              <div
                style={{
                  position: "absolute",
                  left: 0,
                  top: 0,
                  bottom: 0,
                  width: `${sliderVal * 100}%`,
                  borderRadius: 9999,
                  backgroundColor: OT.ink,
                }}
              />
              {/* Precision Thumb Knob */}
              <div
                style={{
                  position: "absolute",
                  left: `${sliderVal * 100}%`,
                  top: "50%",
                  width: 30,
                  height: 30,
                  marginLeft: -15,
                  marginTop: -15,
                  borderRadius: 9999,
                  backgroundColor: OT.white,
                  border: `3.5px solid ${OT.ink}`,
                  boxShadow: "0 4px 12px rgba(0,0,0,0.18)",
                }}
              />
            </div>
            <span style={{ fontFamily: FONT.display, fontSize: 29, color: OT.ink, fontWeight: 600 }}>
              Aa
            </span>
          </div>
        </div>
      </AbsoluteFill>

      {/* Authentic Monochrome AppSnackBar ("Ibarah tersalin.") */}
      {frame >= 438 && (
        <div
          style={{
            position: "absolute",
            left: 140,
            right: 140,
            bottom: 148,
            backgroundColor: OT.ink,
            color: OT.white,
            borderRadius: 9999,
            padding: "18px 28px",
            display: "flex",
            alignItems: "center",
            justifyContent: "center",
            gap: 12,
            border: `1px solid ${OT.obsidianRim}`,
            boxShadow: "0 18px 42px rgba(0,0,0,0.28)",
            opacity: snackP * interpolate(exitP, [0, 0.5], [1, 0], CLAMP),
            translate: `0px ${interpolate(snackP, [0, 1], [36, 0])}px`,
          }}
        >
          <svg width={22} height={22} viewBox="0 0 24 24" fill="none">
            <path
              d="M5 13l4 4L19 7"
              stroke={OT.white}
              strokeWidth={2.4}
              strokeLinecap="round"
              strokeLinejoin="round"
            />
          </svg>
          <span style={{ fontFamily: FONT.display, fontSize: 22, fontWeight: 600 }}>
            Ibarah tersalin.
          </span>
        </div>
      )}

      {/* Tactile Cursor */}
      <TactileCursor
        x={cursorX}
        y={cursorY}
        visible={cursorVis}
        clickFrame={435}
        frame={frame}
        dark={false}
      />

      {/* Obsidian Crossfade into Act 4 */}
      <AbsoluteFill
        style={{
          backgroundColor: OT.obsidian,
          opacity: interpolate(exitP, [0.4, 1], [0, 1], CLAMP),
          pointerEvents: "none",
        }}
      />
    </AbsoluteFill>
  );
};
