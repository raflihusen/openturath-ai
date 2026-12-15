import type React from "react";
import { AbsoluteFill, interpolate, useCurrentFrame } from "remotion";
import { OpenTurathLogoMark } from "./components/LogoMark";
import {
  DotFieldBackdrop,
  KickerPill,
  MaskedLine,
  MonochromeAtmosphere,
} from "./components/TactilePrimitives";
import { CLAMP, EASE_IN_OUT, EASE_OUT, FONT, OT } from "./tokens";

/**
 * BABAK 1 — COLD OPEN (f 0..360 · 0.0–6.0s · Obsidian #09090B)
 * 4 bagian SVG asli logo OpenTurath (Islam · Iman · Ihsan · Fikih Tahawwulat)
 * terakit presisi membentuk kitab terbuka, lalu membuka premis hero monokrom.
 */
export const Act1ColdOpen: React.FC = () => {
  const frame = useCurrentFrame();

  // 4-part sequential assembly (synced to magnetic lock clicks at f 30, 54, 78, 104)
  const leftP = interpolate(frame, [16, 46], [0, 1], CLAMP);
  const rightP = interpolate(frame, [40, 70], [0, 1], CLAMP);
  const domeP = interpolate(frame, [64, 96], [0, 1], CLAMP);
  const archP = interpolate(frame, [90, 126], [0, 1], CLAMP);

  // Specular pulse once assembled (f 118)
  const assembleHalo = interpolate(frame, [114, 134, 175], [0, 1, 0], CLAMP);

  // Move assembled emblem upward to become Hero App Icon (f 148..204)
  const liftP = interpolate(frame, [148, 206], [0, 1], { ...CLAMP, easing: EASE_IN_OUT });
  const logoY = interpolate(liftP, [0, 1], [0, -295]);
  const logoScale = interpolate(liftP, [0, 1], [1, 0.44]);

  // Rounded icon tile frame fades in around the shrunken logo (V7 Hero DNA)
  const tileOp = interpolate(frame, [168, 208], [0, 1], CLAMP);

  // 4-pillar labels beneath the assembling logo, then fade cleanly before hero copy
  const pillars = [
    { label: "Islam", start: 22 },
    { label: "Iman", start: 46 },
    { label: "Ihsan", start: 70 },
    { label: "Tahawwulat", start: 96 },
  ];
  const pillarsFadeOut = interpolate(frame, [142, 166], [1, 0], CLAMP);

  // Subtle paper curtain reveal into Act 2 at end (f 334..360)
  const exitCurtainY = interpolate(frame, [332, 360], [1920, 0], {
    ...CLAMP,
    easing: EASE_IN_OUT,
  });

  return (
    <AbsoluteFill style={{ backgroundColor: OT.obsidian, overflow: "hidden" }}>
      <DotFieldBackdrop
        frame={frame}
        dark
        cx={540}
        cy={interpolate(liftP, [0, 1], [860, 565])}
        opacity={interpolate(frame, [0, 40], [0, 1], CLAMP)}
      />
      <MonochromeAtmosphere dark />

      {/* Center Emblem Assembly */}
      <div
        style={{
          position: "absolute",
          left: 0,
          right: 0,
          top: 710,
          display: "flex",
          flexDirection: "column",
          alignItems: "center",
          translate: `0px ${logoY}px`,
        }}
      >
        <div
          style={{
            position: "relative",
            width: 300,
            height: 300,
            display: "flex",
            alignItems: "center",
            justifyContent: "center",
          }}
        >
          {/* Specular ring pulse on completion */}
          <div
            style={{
              position: "absolute",
              width: 320,
              height: 320,
              borderRadius: 9999,
              border: "1.5px solid rgba(255,255,255,0.45)",
              opacity: assembleHalo * 0.75,
              scale: `${interpolate(frame, [114, 175], [0.82, 1.38], {
                ...CLAMP,
                easing: EASE_OUT,
              })}`,
            }}
          />

          {/* Obsidian glass app-icon housing appears as emblem docks */}
          <div
            style={{
              position: "absolute",
              width: 156,
              height: 156,
              borderRadius: 42,
              backgroundColor: OT.obsidianCard,
              border: `1.5px solid ${OT.obsidianRim}`,
              boxShadow:
                "0 24px 64px rgba(0,0,0,0.65), inset 0 1px 0 rgba(255,255,255,0.22)",
              opacity: tileOp,
              scale: `${interpolate(tileOp, [0, 1], [0.9, 1], CLAMP)}`,
            }}
          />

          <div style={{ scale: `${logoScale}` }}>
            <OpenTurathLogoMark
              size={256}
              color={OT.lightText}
              leftProgress={leftP}
              rightProgress={rightP}
              domeProgress={domeP}
              archProgress={archP}
            />
          </div>
        </div>

        {/* Symbolic 4-pillar micro-row during assembly */}
        <div
          style={{
            marginTop: 42,
            display: "flex",
            alignItems: "center",
            gap: 20,
            opacity: pillarsFadeOut,
          }}
        >
          {pillars.map((p, idx) => {
            const op = interpolate(frame, [p.start, p.start + 18], [0, 1], CLAMP);
            const y = interpolate(frame, [p.start, p.start + 22], [14, 0], {
              ...CLAMP,
              easing: EASE_OUT,
            });
            return (
              <div
                key={p.label}
                style={{
                  display: "flex",
                  alignItems: "center",
                  gap: 20,
                  opacity: op,
                  translate: `0px ${y}px`,
                }}
              >
                <span
                  style={{
                    fontFamily: FONT.display,
                    fontSize: 22,
                    fontWeight: 500,
                    letterSpacing: "0.08em",
                    textTransform: "uppercase",
                    color: OT.lightMuted,
                  }}
                >
                  {p.label}
                </span>
                {idx < pillars.length - 1 && (
                  <span
                    style={{
                      width: 5,
                      height: 5,
                      borderRadius: 9999,
                      backgroundColor: "rgba(250,250,250,0.28)",
                    }}
                  />
                )}
              </div>
            );
          })}
        </div>
      </div>

      {/* Hero Premise Copy (f 184..332) */}
      <div
        style={{
          position: "absolute",
          left: 72,
          right: 72,
          top: 760,
          display: "flex",
          flexDirection: "column",
          alignItems: "center",
          textAlign: "center",
        }}
      >
        <KickerPill
          label="OpenTurath AI · v2.0"
          dark
          progress={interpolate(frame, [182, 212], [0, 1], CLAMP)}
        />

        <div style={{ height: 34 }} />

        <MaskedLine
          frame={frame}
          startFrame={198}
          duration={28}
          distance={72}
          style={{
            fontFamily: FONT.display,
            fontSize: 82,
            fontWeight: 600,
            letterSpacing: "-0.04em",
            lineHeight: 1.05,
            color: OT.lightText,
          }}
        >
          Satu pertanyaan.
        </MaskedLine>

        <MaskedLine
          frame={frame}
          startFrame={216}
          duration={30}
          distance={72}
          style={{
            fontFamily: FONT.serif,
            fontSize: 72,
            fontWeight: 400,
            letterSpacing: "-0.025em",
            lineHeight: 1.14,
            color: OT.lightMuted,
            marginTop: 8,
          }}
        >
          Bukan sekadar rangkuman.
        </MaskedLine>

        {/* Quiet scholarly metadata line */}
        <div
          style={{
            marginTop: 48,
            padding: "16px 30px",
            borderRadius: 9999,
            backgroundColor: "rgba(255,255,255,0.05)",
            border: `1px solid ${OT.obsidianBorder}`,
            fontFamily: FONT.body,
            fontSize: 25,
            color: OT.lightMuted,
            letterSpacing: "0.01em",
            opacity: interpolate(frame, [248, 276], [0, 1], CLAMP),
            translate: `0px ${interpolate(frame, [248, 278], [20, 0], {
              ...CLAMP,
              easing: EASE_OUT,
            })}px`,
          }}
        >
          Dimulai dari kitab induk, bukan dari tebakan.
        </div>
      </div>

      {/* Seamless Parchment Curtain Wipe into Act 2 */}
      <div
        style={{
          position: "absolute",
          left: 0,
          right: 0,
          top: 0,
          height: 1920,
          backgroundColor: OT.paper,
          translate: `0px ${exitCurtainY}px`,
          borderTopLeftRadius: 48,
          borderTopRightRadius: 48,
          boxShadow: "0 -30px 90px rgba(0,0,0,0.45)",
        }}
      />
    </AbsoluteFill>
  );
};
