import type React from "react";
import { AbsoluteFill, interpolate } from "remotion";
import { CLAMP, EASE_OUT, FONT, OT } from "../tokens";

/**
 * Medan titik konsentris khas Hero website OpenTurath V7 (BAHASA_DESAIN_OPENTURATH §5.10 & §7).
 * Berdenyut sangat tenang dari pusat, tanpa getar atau riak agresif.
 */
export const DotFieldBackdrop: React.FC<{
  frame: number;
  dark: boolean;
  cx?: number;
  cy?: number;
  opacity?: number;
}> = ({ frame, dark, cx = 540, cy = 840, opacity = 1 }) => {
  const rings = [140, 230, 330, 440, 560, 690];
  const dotColor = dark ? "#FAFAFA" : "#121317";
  const wave = frame * 0.032;

  return (
    <svg
      width={1080}
      height={1920}
      viewBox="0 0 1080 1920"
      style={{
        position: "absolute",
        inset: 0,
        pointerEvents: "none",
        opacity,
      }}
    >
      {rings.map((r, ri) => {
        const count = 18 + ri * 10;
        const ringPulse = Math.sin(wave - ri * 0.72);
        const baseAlpha = (dark ? 0.14 : 0.12) * (1 - ri * 0.12);
        const alpha = Math.max(0.02, baseAlpha + ringPulse * 0.045);
        const radius = 2.0 + (ringPulse + 1) * 0.65;
        return Array.from({ length: count }).map((_, di) => {
          const angle = (di / count) * Math.PI * 2 + ri * 0.15;
          const x = cx + Math.cos(angle) * r;
          const y = cy + Math.sin(angle) * r;
          return (
            <circle
              key={`${ri}-${di}`}
              cx={x}
              cy={y}
              r={radius}
              fill={dotColor}
              opacity={alpha}
            />
          );
        });
      })}
    </svg>
  );
};

/**
 * Tekstur grain monokrom & vignette halus kelas sinema editorial.
 * Deterministik per frame (tanpa jitter berlebihan, terasa seperti kertas/obsidian cetak).
 */
export const MonochromeAtmosphere: React.FC<{ dark: boolean }> = ({ dark }) => (
  <AbsoluteFill style={{ pointerEvents: "none" }}>
    <div
      style={{
        position: "absolute",
        inset: 0,
        background: dark
          ? "radial-gradient(ellipse 85% 60% at 50% 34%, rgba(255,255,255,0.055) 0%, rgba(9,9,11,0) 62%, rgba(0,0,0,0.48) 100%)"
          : "radial-gradient(ellipse 90% 65% at 50% 30%, rgba(255,255,255,0.65) 0%, rgba(246,246,246,0) 62%, rgba(18,19,23,0.06) 100%)",
      }}
    />
    <svg
      width={1080}
      height={1920}
      style={{ position: "absolute", inset: 0, opacity: dark ? 0.045 : 0.03 }}
    >
      <filter id="otPaperNoise">
        <feTurbulence type="fractalNoise" baseFrequency="0.82" numOctaves={2} stitchTiles="stitch" />
      </filter>
      <rect width="1080" height="1920" filter="url(#otPaperNoise)" />
    </svg>
  </AbsoluteFill>
);

/**
 * Kicker berbingkai 2px currentColor (satu-satunya bingkai tebal — BAHASA_DESAIN_OPENTURATH §5.2).
 */
export const KickerPill: React.FC<{
  label: string;
  dark: boolean;
  progress?: number;
}> = ({ label, dark, progress = 1 }) => {
  const color = dark ? OT.lightText : OT.ink;
  const y = interpolate(progress, [0, 1], [16, 0], { ...CLAMP, easing: EASE_OUT });
  return (
    <div
      style={{
        display: "inline-flex",
        alignItems: "center",
        padding: "8px 22px",
        borderRadius: 9999,
        border: `2px solid ${color}`,
        fontFamily: FONT.display,
        fontSize: 18,
        fontWeight: 600,
        letterSpacing: "0.16em",
        textTransform: "uppercase",
        color,
        opacity: interpolate(progress, [0, 0.5], [0, 1], CLAMP),
        translate: `0px ${y}px`,
      }}
    >
      {label}
    </div>
  );
};

/**
 * Masked Kinetic Line Reveal (rise + overflow clip, tidak pernah sekadar opacity).
 */
export const MaskedLine: React.FC<{
  children: React.ReactNode;
  frame: number;
  startFrame: number;
  duration?: number;
  distance?: number;
  style?: React.CSSProperties;
}> = ({ children, frame, startFrame, duration = 26, distance = 58, style }) => {
  const p = interpolate(frame, [startFrame, startFrame + duration], [0, 1], {
    ...CLAMP,
    easing: EASE_OUT,
  });
  const y = interpolate(p, [0, 1], [distance, 0]);
  const op = interpolate(p, [0, 0.35], [0, 1], CLAMP);

  return (
    <div style={{ overflow: "hidden", paddingBottom: 4 }}>
      <div
        style={{
          ...style,
          translate: `0px ${y}px`,
          opacity: op,
        }}
      >
        {children}
      </div>
    </div>
  );
};

/**
 * Kursor taktil Apple/Linear dengan efek press-compression & cincin klik monokrom.
 */
export const TactileCursor: React.FC<{
  x: number;
  y: number;
  visible?: number;
  clickFrame?: number;
  frame: number;
  dark?: boolean;
}> = ({ x, y, visible = 1, clickFrame = -999, frame, dark = false }) => {
  if (visible <= 0.01) return null;
  const dt = frame - clickFrame;
  const pressing = dt >= 0 && dt <= 10;
  const pressScale = pressing
    ? interpolate(dt, [0, 4, 10], [1, 0.84, 1], CLAMP)
    : 1;
  const rippleProgress = dt >= 0 && dt <= 28 ? dt / 28 : -1;

  return (
    <div
      style={{
        position: "absolute",
        left: 0,
        top: 0,
        translate: `${x}px ${y}px`,
        opacity: visible,
        pointerEvents: "none",
        zIndex: 80,
      }}
    >
      {rippleProgress >= 0 && (
        <div
          style={{
            position: "absolute",
            left: -26,
            top: -26,
            width: 52,
            height: 52,
            borderRadius: 9999,
            border: `2.5px solid ${dark ? "rgba(250,250,250,0.75)" : "rgba(18,19,23,0.65)"}`,
            scale: `${interpolate(rippleProgress, [0, 1], [0.35, 1.9], { ...CLAMP, easing: EASE_OUT })}`,
            opacity: interpolate(rippleProgress, [0, 0.25, 1], [0.9, 0.7, 0], CLAMP),
          }}
        />
      )}
      <svg
        width={42}
        height={42}
        viewBox="0 0 32 32"
        style={{
          scale: `${pressScale}`,
          transformOrigin: "4px 4px",
          filter: "drop-shadow(0 6px 14px rgba(0,0,0,0.34))",
        }}
      >
        <path
          d="M5 3.5L24.5 16.5L15.4 18.4L11.2 27.2L5 3.5Z"
          fill={dark ? "#FAFAFA" : "#121317"}
          stroke={dark ? "#121317" : "#FFFFFF"}
          strokeWidth={2.2}
          strokeLinejoin="round"
        />
      </svg>
    </div>
  );
};
