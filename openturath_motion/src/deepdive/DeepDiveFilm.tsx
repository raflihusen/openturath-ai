import type React from "react";
import { AbsoluteFill, Audio, Sequence, staticFile, useCurrentFrame } from "remotion";
import { Act1ColdOpen } from "./Act1ColdOpen";
import { Act2Comparison } from "./Act2Comparison";
import { Act3MacroIbarah } from "./Act3MacroIbarah";
import { Act4FiveTabsDesktop } from "./Act4FiveTabsDesktop";
import { Act5TahawwulatYouTube } from "./Act5TahawwulatYouTube";
import { Act6MultiPlatform } from "./Act6MultiPlatform";
import { Act7Finale } from "./Act7Finale";
import { ACTS, OT, TOTAL_FRAMES } from "./tokens";

/**
 * Garis kemajuan 2px di puncak layar (DNA Website OpenTurath V7 §7),
 * adaptif otomatis terhadap latar gelap/terang setiap babak.
 */
const TopProgressRail: React.FC = () => {
  const frame = useCurrentFrame();
  const isDarkAct =
    frame < ACTS.act2.from ||
    (frame >= ACTS.act4.from && frame < ACTS.act5.from) ||
    (frame >= ACTS.act6.from && frame < ACTS.act7.from);
  const pct = (frame / TOTAL_FRAMES) * 100;

  return (
    <div
      style={{
        position: "absolute",
        left: 0,
        right: 0,
        top: 0,
        height: 4,
        backgroundColor: isDarkAct ? "rgba(255,255,255,0.08)" : "rgba(18,19,23,0.07)",
        zIndex: 100,
      }}
    >
      <div
        style={{
          width: `${pct}%`,
          height: "100%",
          backgroundColor: isDarkAct ? OT.lightText : OT.ink,
        }}
      />
    </div>
  );
};

/**
 * OpenTurath AI — Product Deep-Dive Demo (Master 9:16 · 1080×1920 · 60fps · 56.0s)
 * 7 babak tersinkronisasi 120 BPM (28 bar = 3.360 frames).
 */
export const DeepDiveFilm: React.FC = () => {
  return (
    <AbsoluteFill style={{ backgroundColor: OT.obsidian }}>
      <Sequence name="01 Cold Open — 4-Part Logo & Premise" from={ACTS.act1.from} durationInFrames={ACTS.act1.duration}>
        <Act1ColdOpen />
      </Sequence>

      <Sequence name="02 Banding Jawaban — AI Umum vs OpenTurath AI" from={ACTS.act2.from} durationInFrames={ACTS.act2.duration}>
        <Act2Comparison />
      </Sequence>

      <Sequence name="03 Macro Ibarah LotusHusen & Tampilan Bacaan" from={ACTS.act3.from} durationInFrames={ACTS.act3.duration}>
        <Act3MacroIbarah />
      </Sequence>

      <Sequence name="04 5 Tab Desktop Aktif Bersamaan" from={ACTS.act4.from} durationInFrames={ACTS.act4.duration}>
        <Act4FiveTabsDesktop />
      </Sequence>

      <Sequence name="05 Fikih Tahawwulat 5 AI & Pop-Up YouTube In-App" from={ACTS.act5.from} durationInFrames={ACTS.act5.duration}>
        <Act5TahawwulatYouTube />
      </Sequence>

      <Sequence name="06 Multi-Platform Ecosystem & Skala" from={ACTS.act6.from} durationInFrames={ACTS.act6.duration}>
        <Act6MultiPlatform />
      </Sequence>

      <Sequence name="07 Monograph Finale & CTA" from={ACTS.act7.from} durationInFrames={ACTS.act7.duration}>
        <Act7Finale />
      </Sequence>

      <TopProgressRail />

      <Audio src={staticFile("deepdive/deepdive_120bpm.wav")} />
    </AbsoluteFill>
  );
};
