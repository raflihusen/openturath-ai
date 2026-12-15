import type React from "react";
import { AbsoluteFill, interpolate, useCurrentFrame } from "remotion";
import { OpenTurathLogoMark } from "./components/LogoMark";
import {
  DotFieldBackdrop,
  MaskedLine,
  MonochromeAtmosphere,
} from "./components/TactilePrimitives";
import { CLAMP, EASE_OUT, FONT, OT } from "./tokens";

/**
 * BABAK 7 — MONOGRAPH FINALE (f 0..240 · 52.0–56.0s · Parchment #F6F6F6)
 * Hening, berwibawa, abadi:
 * - Emblem 4-bagian OpenTurath mengunci di atas kertas #F6F6F6
 * - Wordmark "OpenTurath AI"
 * - Tagline induk resmi tepat 2 baris: "Menjaga warisan," / "membuka cakrawala."
 * - CTA bersih: openturath.id · Android · macOS · Windows · Linux
 * - Pil identitas: "Dibuat oleh pelajar, untuk para pelajar"
 */
export const Act7Finale: React.FC = () => {
  const frame = useCurrentFrame();

  const iconP = interpolate(frame, [4, 42], [0, 1], { ...CLAMP, easing: EASE_OUT });
  const ruleW = interpolate(frame, [38, 78], [0, 120], { ...CLAMP, easing: EASE_OUT });
  const ctaP = interpolate(frame, [88, 126], [0, 1], { ...CLAMP, easing: EASE_OUT });
  const footerP = interpolate(frame, [112, 150], [0, 1], { ...CLAMP, easing: EASE_OUT });

  return (
    <AbsoluteFill style={{ backgroundColor: OT.paper, overflow: "hidden" }}>
      <DotFieldBackdrop
        frame={frame + 400}
        dark={false}
        cx={540}
        cy={720}
        opacity={interpolate(frame, [0, 36], [0, 0.9], CLAMP)}
      />
      <MonochromeAtmosphere dark={false} />

      <AbsoluteFill
        style={{
          display: "flex",
          flexDirection: "column",
          alignItems: "center",
          justifyContent: "center",
          padding: "160px 72px 240px",
          textAlign: "center",
        }}
      >
        {/* Official Logo in Soft Rounded White Tile (V7 Hero §5.10) */}
        <div
          style={{
            width: 176,
            height: 176,
            borderRadius: 46,
            backgroundColor: OT.white,
            border: `1.5px solid ${OT.borderLight}`,
            boxShadow:
              "0 2px 6px rgba(18,19,23,0.05), 0 18px 42px -12px rgba(18,19,23,0.12), 0 42px 84px -26px rgba(18,19,23,0.14)",
            display: "flex",
            alignItems: "center",
            justifyContent: "center",
            opacity: interpolate(iconP, [0, 0.45], [0, 1], CLAMP),
            scale: `${interpolate(iconP, [0, 1], [0.88, 1])}`,
            translate: `0px ${interpolate(iconP, [0, 1], [24, 0])}px`,
          }}
        >
          <OpenTurathLogoMark size={122} color={OT.ink} />
        </div>

        {/* Wordmark */}
        <MaskedLine
          frame={frame}
          startFrame={20}
          duration={26}
          distance={48}
          style={{
            marginTop: 42,
            fontFamily: FONT.display,
            fontSize: 64,
            fontWeight: 600,
            letterSpacing: "-0.04em",
            lineHeight: 1.05,
            color: OT.ink,
          }}
        >
          OpenTurath AI
        </MaskedLine>

        {/* Quiet Hairline Rule */}
        <div
          style={{
            marginTop: 28,
            marginBottom: 28,
            width: ruleW,
            height: 2,
            backgroundColor: OT.ink,
            opacity: 0.25,
          }}
        />

        {/* Official Two-Line Master Tagline (BAHASA_DESAIN_OPENTURATH §8.4) */}
        <MaskedLine
          frame={frame}
          startFrame={48}
          duration={26}
          distance={46}
          style={{
            fontFamily: FONT.serif,
            fontSize: 56,
            fontWeight: 400,
            letterSpacing: "-0.02em",
            lineHeight: 1.18,
            color: OT.ink,
          }}
        >
          Menjaga warisan,
        </MaskedLine>
        <MaskedLine
          frame={frame}
          startFrame={62}
          duration={26}
          distance={46}
          style={{
            fontFamily: FONT.serif,
            fontSize: 56,
            fontWeight: 400,
            letterSpacing: "-0.02em",
            lineHeight: 1.18,
            color: OT.inkMuted,
          }}
        >
          membuka cakrawala.
        </MaskedLine>

        {/* Primary Monochrome Pill CTA: openturath.id */}
        <div
          style={{
            marginTop: 58,
            padding: "22px 54px",
            borderRadius: 9999,
            backgroundColor: OT.ink,
            color: OT.white,
            fontFamily: FONT.display,
            fontSize: 32,
            fontWeight: 600,
            letterSpacing: "-0.01em",
            boxShadow: "0 18px 42px -10px rgba(18,19,23,0.30)",
            opacity: ctaP,
            translate: `0px ${interpolate(ctaP, [0, 1], [24, 0])}px`,
          }}
        >
          openturath.id
        </div>

        {/* Platforms & Origin Identity Pill */}
        <div
          style={{
            marginTop: 34,
            display: "flex",
            flexDirection: "column",
            alignItems: "center",
            gap: 18,
            opacity: footerP,
            translate: `0px ${interpolate(footerP, [0, 1], [16, 0])}px`,
          }}
        >
          <div
            style={{
              fontFamily: FONT.display,
              fontSize: 22,
              fontWeight: 500,
              color: OT.inkMuted,
              letterSpacing: "0.02em",
            }}
          >
            Android · macOS · Windows · Linux
          </div>

          <div
            style={{
              padding: "10px 26px",
              borderRadius: 9999,
              backgroundColor: OT.white,
              border: `1.5px solid ${OT.borderLight}`,
              fontFamily: FONT.display,
              fontSize: 19,
              fontWeight: 600,
              color: OT.inkBody,
            }}
          >
            Dibuat oleh pelajar, untuk para pelajar
          </div>
        </div>
      </AbsoluteFill>
    </AbsoluteFill>
  );
};
