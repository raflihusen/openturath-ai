#!/usr/bin/env python3
"""
OpenTurath AI — Product Deep-Dive Demo (56.0s @ 120 BPM · 60fps = 3360 frames)
Studio-grade procedural soundtrack & frame-accurate UI foley synthesizer.

Aesthetic: Minimalist Neo-Classical x Subtle Maqam Nahawand (D minor)
Apple Keynote / Linear / Stripe Press level polish: warm, tactile, dignified, zero harshness.
"""

from __future__ import annotations

import math
import os
import subprocess
import numpy as np
from scipy.signal import butter, filtfilt, lfilter

SR = 48000
DURATION = 56.0
FPS = 60.0
BPM = 120.0
BEAT = 60.0 / BPM          # 0.50s = 30 frames
BAR = BEAT * 4.0           # 2.00s = 120 frames
N = int(SR * DURATION)

OUT_DIR = os.path.join(os.path.dirname(__file__), "..", "public", "deepdive")
RAW_WAV = os.path.join(OUT_DIR, "deepdive_120bpm_raw.wav")
FINAL_WAV = os.path.join(OUT_DIR, "deepdive_120bpm.wav")

rng = np.random.default_rng(20261216)


def midi_to_hz(m: float) -> float:
    return 440.0 * (2.0 ** ((m - 69.0) / 12.0))


def lowpass(sig: np.ndarray, cutoff: float, order: int = 3) -> np.ndarray:
    nyq = SR * 0.5
    wn = np.clip(cutoff / nyq, 0.001, 0.99)
    b, a = butter(order, wn, btype="low")
    return filtfilt(b, a, sig)


def bandpass(sig: np.ndarray, low: float, high: float, order: int = 2) -> np.ndarray:
    nyq = SR * 0.5
    b, a = butter(order, [np.clip(low / nyq, 0.001, 0.98), np.clip(high / nyq, 0.002, 0.99)], btype="band")
    return filtfilt(b, a, sig)


def highpass(sig: np.ndarray, cutoff: float, order: int = 2) -> np.ndarray:
    nyq = SR * 0.5
    b, a = butter(order, np.clip(cutoff / nyq, 0.001, 0.99), btype="high")
    return filtfilt(b, a, sig)


def add_stereo(buf_l: np.ndarray, buf_r: np.ndarray, mono: np.ndarray, start_s: float, gain: float = 1.0, pan: float = 0.0) -> None:
    """Mix mono clip into stereo buffers with constant-power panning (-1 left .. +1 right)."""
    idx = int(round(start_s * SR))
    if idx >= N or idx + len(mono) <= 0:
        return
    src_start = max(0, -idx)
    dst_start = max(0, idx)
    length = min(len(mono) - src_start, N - dst_start)
    if length <= 0:
        return
    angle = (pan + 1.0) * math.pi * 0.25
    gl = gain * math.cos(angle)
    gr = gain * math.sin(angle)
    seg = mono[src_start:src_start + length]
    buf_l[dst_start:dst_start + length] += seg * gl
    buf_r[dst_start:dst_start + length] += seg * gr


def synth_felt_piano(midi: float, dur: float, vel: float = 0.7) -> np.ndarray:
    """Warm felt-hammer upright piano note (Nils Frahm / Olafur Arnalds character)."""
    n = int(SR * dur)
    t = np.arange(n, dtype=np.float64) / SR
    f0 = midi_to_hz(midi)
    # Slight realistic detuned unison + warm harmonic series
    sig = np.zeros(n, dtype=np.float64)
    harmonics = [
        (1.0, 1.00, 1.9),
        (1.0012, 0.36, 1.7),
        (2.0005, 0.34, 1.2),
        (3.0018, 0.12, 0.8),
        (4.003, 0.045, 0.5),
        (5.005, 0.015, 0.35),
    ]
    for ratio, amp, decay_scale in harmonics:
        if f0 * ratio > SR * 0.42:
            continue
        env = (1.0 - np.exp(-t / 0.006)) * np.exp(-t / (0.85 * decay_scale + 0.15 * dur))
        sig += amp * env * np.sin(2.0 * math.pi * f0 * ratio * t + rng.uniform(0, 0.4))
    # Soft felt hammer thump
    felt = rng.normal(0, 1, min(n, int(SR * 0.045)))
    felt = lowpass(felt, 750.0, 2) * np.exp(-np.arange(len(felt)) / (SR * 0.009))
    sig[:len(felt)] += felt * 0.14
    # Tail fade
    fade = min(n, int(SR * 0.06))
    sig[-fade:] *= np.linspace(1.0, 0.0, fade)
    return lowpass(sig, 2200.0 + 900.0 * vel, 2) * vel


def synth_karplus_oud(midi: float, dur: float, vel: float = 0.65, brightness: float = 0.48) -> np.ndarray:
    """Physical-modeling Karplus-Strong warm wooden plucked string (Oud/Harp hybrid)."""
    n = int(SR * dur)
    f0 = midi_to_hz(midi)
    delay = max(2, int(round(SR / f0)))
    # Filtered noise burst excitation (warm plectrum pluck)
    exc = rng.normal(0, 1, delay)
    exc = lowpass(exc, 1800.0 + 1400.0 * brightness, 2)
    exc -= np.mean(exc)
    out = np.zeros(n, dtype=np.float64)
    out[:delay] = exc
    decay = 0.9962 if midi < 62 else 0.9948
    a = np.clip(brightness, 0.25, 0.65)
    # Fast vectorized-ish block Karplus-Strong loop (1 pass per period!)
    pos = delay
    while pos < n:
        end = min(n, pos + delay)
        k = end - pos
        prev = out[pos - delay:pos - delay + k]
        prev_shift = out[pos - delay - 1:pos - delay - 1 + k] if pos - delay - 1 >= 0 else np.roll(prev, 1)
        out[pos:end] = decay * (a * prev + (1.0 - a) * prev_shift)
        pos = end
    t = np.arange(n, dtype=np.float64) / SR
    env = (1.0 - np.exp(-t / 0.003)) * np.exp(-t / (dur * 0.62))
    out *= env
    out = highpass(out, 95.0, 2)
    out = lowpass(out, 3600.0, 2)
    peak = np.max(np.abs(out)) + 1e-9
    return (out / peak) * vel * 0.65


def synth_cello_drone(midi: float, dur: float, vel: float = 0.5, cutoff: float = 650.0) -> np.ndarray:
    """Warm bowed cello/sub pad with gentle vibrato and breathing contour."""
    n = int(SR * dur)
    t = np.arange(n, dtype=np.float64) / SR
    f0 = midi_to_hz(midi)
    vib = 1.0 + 0.0022 * np.sin(2.0 * math.pi * 4.6 * t) * np.clip(t / 1.0, 0.0, 1.0)
    phase = 2.0 * math.pi * np.cumsum(f0 * vib) / SR
    # Rich warm bowed string harmonics (saw-like filtered gently)
    sig = (
        1.00 * np.sin(phase)
        + 0.42 * np.sin(2.0 * phase + 0.2)
        + 0.24 * np.sin(3.0 * phase + 0.5)
        + 0.14 * np.sin(4.0 * phase + 0.9)
        + 0.07 * np.sin(5.0 * phase + 1.2)
        + 0.55 * np.sin(0.5 * phase)  # subtle sub octave weight
    )
    sig = lowpass(sig, cutoff, 3)
    att = int(SR * min(0.75, dur * 0.25))
    rel = int(SR * min(0.90, dur * 0.28))
    env = np.ones(n, dtype=np.float64)
    env[:att] = 0.5 * (1.0 - np.cos(math.pi * np.linspace(0, 1, att)))
    env[-rel:] = 0.5 * (1.0 + np.cos(math.pi * np.linspace(0, 1, rel)))
    return sig * env * vel * 0.34


def synth_daf_kick(vel: float = 0.7) -> np.ndarray:
    """Soft acoustic frame-drum / muted pulse kick (never EDM harsh)."""
    dur = 0.28
    n = int(SR * dur)
    t = np.arange(n, dtype=np.float64) / SR
    freq = 54.0 + 68.0 * np.exp(-t / 0.022)
    phase = 2.0 * math.pi * np.cumsum(freq) / SR
    body = np.sin(phase) * np.exp(-t / 0.095)
    skin = lowpass(rng.normal(0, 1, n), 520.0, 2) * np.exp(-t / 0.018) * 0.28
    sig = (body + skin) * (1.0 - np.exp(-t / 0.002))
    return lowpass(sig, 420.0, 2) * vel


def synth_rim_tick(vel: float = 0.45, pitch: float = 1150.0) -> np.ndarray:
    """Crisp wooden scholarly rim tick / Apple tactile clock tick."""
    dur = 0.06
    n = int(SR * dur)
    t = np.arange(n, dtype=np.float64) / SR
    tone = (
        np.sin(2.0 * math.pi * pitch * t) * np.exp(-t / 0.008)
        + 0.5 * np.sin(2.0 * math.pi * pitch * 2.13 * t) * np.exp(-t / 0.004)
    )
    click = bandpass(rng.normal(0, 1, n), 1600.0, 5200.0, 2) * np.exp(-t / 0.005)
    return (tone * 0.55 + click * 0.45) * vel


def synth_shaker(vel: float = 0.16) -> np.ndarray:
    dur = 0.055
    n = int(SR * dur)
    t = np.arange(n, dtype=np.float64) / SR
    noise = bandpass(rng.normal(0, 1, n), 4500.0, 11000.0, 2)
    env = (1.0 - np.exp(-t / 0.006)) * np.exp(-t / 0.015)
    return noise * env * vel


def synth_ui_click(vel: float = 0.55, freq: float = 1650.0) -> np.ndarray:
    """Tactile glass/magnetic Apple UI tap or slider detent."""
    dur = 0.045
    n = int(SR * dur)
    t = np.arange(n, dtype=np.float64) / SR
    f = freq * (1.0 + 0.35 * np.exp(-t / 0.003))
    phase = 2.0 * math.pi * np.cumsum(f) / SR
    sig = np.sin(phase) * np.exp(-t / 0.0065)
    pop = np.sin(2.0 * math.pi * 240.0 * t) * np.exp(-t / 0.009) * 0.4
    return (sig * 0.72 + pop) * vel


def synth_keystroke(vel: float = 0.24) -> np.ndarray:
    """Soft mechanical laptop keystroke."""
    dur = 0.032
    n = int(SR * dur)
    t = np.arange(n, dtype=np.float64) / SR
    f = rng.uniform(2200.0, 3400.0)
    noise = bandpass(rng.normal(0, 1, n), f * 0.6, min(9500.0, f * 1.9), 2)
    env = np.exp(-t / 0.0045)
    thump = np.sin(2.0 * math.pi * rng.uniform(160.0, 230.0) * t) * np.exp(-t / 0.006) * 0.35
    return (noise * env * 0.8 + thump) * vel


def synth_glass_chime(midi_notes: list[float], vel: float = 0.42, dur: float = 0.9) -> np.ndarray:
    """Crystal monochrome confirmation chime (Salin ibarah / Logo lock)."""
    n = int(SR * dur)
    t = np.arange(n, dtype=np.float64) / SR
    sig = np.zeros(n, dtype=np.float64)
    for i, m in enumerate(midi_notes):
        f = midi_to_hz(m)
        delay = i * 0.045
        tt = np.maximum(0.0, t - delay)
        mask = (t >= delay).astype(np.float64)
        env = mask * (1.0 - np.exp(-tt / 0.004)) * np.exp(-tt / (0.34 + 0.14 * i))
        sig += env * (np.sin(2.0 * math.pi * f * tt) + 0.22 * np.sin(2.0 * math.pi * f * 2.0 * tt))
    return lowpass(sig, 5800.0, 2) * vel


def synth_whoosh(dur: float = 0.55, vel: float = 0.42, rise: bool = True) -> np.ndarray:
    """Silk-paper & glass match-cut transition whoosh."""
    n = int(SR * dur)
    t = np.arange(n, dtype=np.float64) / SR
    u = t / dur
    env = np.sin(math.pi * u) ** 1.7
    noise = rng.normal(0, 1, n)
    # Multi-band crossfade simulates filter sweep cleanly without artifacts
    low_band = bandpass(noise, 140.0, 620.0, 2)
    mid_band = bandpass(noise, 550.0, 2200.0, 2)
    hi_band = bandpass(noise, 1800.0, 5600.0, 2)
    if rise:
        mix = low_band * (1.0 - u) + mid_band * np.sin(math.pi * u) + hi_band * (u ** 1.3) * 0.65
    else:
        mix = hi_band * (1.0 - u) * 0.65 + mid_band * np.sin(math.pi * u) + low_band * (u ** 1.2)
    # Subtle sub-air body
    sub = np.sin(2.0 * math.pi * (58.0 + 34.0 * (u if rise else 1.0 - u)) * t) * env * 0.25
    out = mix * env + sub
    peak = np.max(np.abs(out)) + 1e-9
    return (out / peak) * vel * 0.55


def synth_reverse_swell(dur: float = 0.85, vel: float = 0.5) -> np.ndarray:
    """Cinematic inhale swell leading into Act 7 Finale."""
    n = int(SR * dur)
    t = np.arange(n, dtype=np.float64) / SR
    u = t / dur
    env = (u ** 2.6) * np.exp(-(np.maximum(0, u - 0.94) / 0.03) ** 2)
    sig = np.zeros(n, dtype=np.float64)
    for m in [50, 57, 62, 65, 69]:  # Dm9 shimmer
        f = midi_to_hz(m)
        sig += np.sin(2.0 * math.pi * f * t + rng.uniform(0, 6.28))
    air = bandpass(rng.normal(0, 1, n), 350.0, 3200.0, 2) * 0.7
    out = (sig * 0.22 + air * 0.45) * env
    return lowpass(out, 4200.0, 2) * vel


def apply_stereo_reverb(l_in: np.ndarray, r_in: np.ndarray, wet: float = 0.24) -> tuple[np.ndarray, np.ndarray]:
    """Lush Schroeder-style stereo hall reverb via multi-tap comb + stereo decorrelation."""
    # Pre-delayed rich reflections with exponential decay
    ir_len = int(SR * 1.9)
    t = np.arange(ir_len, dtype=np.float64) / SR
    decay = np.exp(-t / 0.48)
    ir_l = rng.normal(0, 1, ir_len) * decay
    ir_r = rng.normal(0, 1, ir_len) * decay
    # Pre-delay 22ms + early room reflections
    pre = int(SR * 0.022)
    ir_l[:pre] = 0.0
    ir_r[:pre] = 0.0
    for ms, g in [(14, 0.32), (29, 0.24), (47, 0.19), (71, 0.14)]:
        p = int(SR * ms / 1000.0)
        ir_l[p] += g
        ir_r[p + int(SR * 0.004)] += g * 0.95
    ir_l = lowpass(highpass(ir_l, 140.0, 2), 3400.0, 2)
    ir_r = lowpass(highpass(ir_r, 140.0, 2), 3400.0, 2)
    ir_l /= (np.sqrt(np.sum(ir_l ** 2)) + 1e-9)
    ir_r /= (np.sqrt(np.sum(ir_r ** 2)) + 1e-9)

    # FFT convolution (exact, blazing fast)
    nfft = 1 << int(math.ceil(math.log2(len(l_in) + ir_len)))
    wl = np.fft.irfft(np.fft.rfft(l_in, nfft) * np.fft.rfft(ir_l, nfft), nfft)[:len(l_in)]
    wr = np.fft.irfft(np.fft.rfft(r_in, nfft) * np.fft.rfft(ir_r, nfft), nfft)[:len(r_in)]
    return l_in + wl * wet, r_in + wr * wet


def build_score() -> tuple[np.ndarray, np.ndarray]:
    music_l = np.zeros(N, dtype=np.float64)
    music_r = np.zeros(N, dtype=np.float64)
    fx_l = np.zeros(N, dtype=np.float64)
    fx_r = np.zeros(N, dtype=np.float64)

    # 28-bar harmonic architecture (D minor / Nahawand)
    # 1 bar = 2.0s (120 frames). Total = 28 bars = 56.0s.
    # Acts:
    #   Act 1 (Bars 0..2,  0-6s)   : Cold Open 4-Part Logo & Premise (sparse, atmospheric)
    #   Act 2 (Bars 3..7,  6-16s)  : AI Umum vs OpenTurath AI (focused pulse enters at bar 4)
    #   Act 3 (Bars 8..12, 16-26s) : Macro Ibarah LotusHusen + Slider + Salin (oud + piano shine)
    #   Act 4 (Bars 13..17,26-36s) : 5 Tab Desktop Active (confident rhythmic stride)
    #   Act 5 (Bars 18..22,36-46s) : Fikih Tahawwulat + Pop-up YouTube (warm reflective depth)
    #   Act 6 (Bars 23..25,46-52s) : 4 Platforms & Scale (building climax, drop at bar 25.5)
    #   Act 7 (Bars 26..27,52-56s) : Monograph Finale (majestic resolve Dm9, quiet fade)
    progression = [
        # Bar 0..2 (Act 1)
        (38, [50, 57, 62, 65]),        # Dm
        (38, [50, 57, 64, 69]),        # Dm9
        (34, [46, 53, 62, 65]),        # Bbmaj7
        # Bar 3..7 (Act 2)
        (38, [50, 57, 62, 65]),        # Dm
        (34, [46, 53, 62, 69]),        # Bbmaj7
        (36, [48, 55, 62, 64]),        # Cadd9
        (33, [45, 52, 60, 64]),        # Am7
        (33, [45, 52, 61, 67]),        # A7 (Nahawand pull back to Dm)
        # Bar 8..12 (Act 3 - Macro Ibarah)
        (38, [50, 57, 65, 69]),        # Dm
        (31, [43, 50, 58, 65]),        # Gm7
        (34, [46, 53, 62, 69]),        # Bbmaj7
        (36, [48, 55, 64, 67]),        # C
        (33, [45, 52, 61, 69]),        # A7
        # Bar 13..17 (Act 4 - 5 Desktop Tabs)
        (38, [50, 57, 62, 65, 69]),    # Dm
        (34, [46, 53, 60, 65, 69]),    # Bbmaj9
        (36, [48, 55, 62, 67, 72]),    # Csus2
        (31, [43, 50, 58, 62, 69]),    # Gm9
        (33, [45, 52, 61, 64, 69]),    # A7
        # Bar 18..22 (Act 5 - Tahawwulat & YouTube)
        (38, [50, 57, 64, 69]),        # Dm9
        (34, [46, 53, 62, 65]),        # Bbmaj7
        (31, [43, 50, 58, 65]),        # Gm7
        (38, [50, 57, 62, 65]),        # Dm
        (33, [45, 52, 61, 67]),        # A7
        # Bar 23..25 (Act 6 - Multi-Platform Climax)
        (38, [50, 57, 62, 69, 74]),    # Dm wide
        (34, [46, 53, 62, 69, 74]),    # Bbmaj7 wide
        (36, [48, 55, 64, 67, 72]),    # C lift -> silence breath at 51.2s
        # Bar 26..27 (Act 7 - Finale)
        (38, [50, 57, 62, 64, 69, 74]),# Dm9 majestic resolve
        (38, [50, 57, 62, 69]),        # Quiet lingering D
    ]

    for bar_idx, (bass_midi, chord) in enumerate(progression):
        t_bar = bar_idx * BAR

        # 1. Cello/Sub drone (gentle breathing foundation)
        if bar_idx < 25:
            drone_vel = 0.42 if bar_idx < 3 else (0.58 if bar_idx >= 13 else 0.50)
            cutoff = 520.0 if bar_idx < 3 else (780.0 if bar_idx >= 23 else 640.0)
            drone = synth_cello_drone(bass_midi, BAR + 0.35, vel=drone_vel, cutoff=cutoff)
            add_stereo(music_l, music_r, drone, t_bar, gain=0.9, pan=0.0)
        elif bar_idx == 25:
            # Cut cleanly at 51.1s for dramatic breath before Finale
            drone = synth_cello_drone(bass_midi, 1.15, vel=0.62, cutoff=820.0)
            add_stereo(music_l, music_r, drone, t_bar, gain=0.9, pan=0.0)
        elif bar_idx == 26:
            # Long majestic finale cello chord (4.0s)
            drone = synth_cello_drone(bass_midi, 3.85, vel=0.56, cutoff=680.0)
            add_stereo(music_l, music_r, drone, t_bar, gain=0.95, pan=0.0)

        # 2. Felt Piano chords & lyrical motifs
        if bar_idx < 25:
            # Beat 1 warm rolled chord
            for ni, m in enumerate(chord[:4]):
                note = synth_felt_piano(m, 1.85, vel=0.36 if bar_idx < 3 else 0.44)
                add_stereo(music_l, music_r, note, t_bar + ni * 0.028, gain=0.72, pan=-0.28 + 0.18 * ni)
            # Syncopated gentle pulse on beat 2.5 and 4
            if bar_idx >= 1:
                m_mid = chord[min(2, len(chord) - 1)]
                m_top = chord[-1]
                add_stereo(music_l, music_r, synth_felt_piano(m_mid, 1.1, vel=0.30), t_bar + 2.5 * BEAT, 0.65, 0.22)
                if bar_idx % 2 == 1:
                    add_stereo(music_l, music_r, synth_felt_piano(m_top, 1.2, vel=0.33), t_bar + 3.5 * BEAT, 0.65, -0.20)
        elif bar_idx == 25:
            for ni, m in enumerate(chord[:4]):
                add_stereo(music_l, music_r, synth_felt_piano(m, 1.1, vel=0.48), t_bar + ni * 0.025, 0.78, -0.25 + 0.16 * ni)
        elif bar_idx == 26:
            # Finale rolled Dm9 arpeggio
            for ni, m in enumerate(chord):
                add_stereo(music_l, music_r, synth_felt_piano(m, 3.6, vel=0.46), t_bar + ni * 0.055, 0.78, -0.35 + 0.14 * ni)

        # 3. Karplus-Strong Plucked Oud/Harp scholarly motif
        # Shines in Act 3 (Ibarah), Act 4 (Desktop), Act 5 (Tahawwulat), Act 6 (Climax)
        if 8 <= bar_idx <= 24:
            arp_offsets = [0.0, 0.5, 1.0, 1.5, 2.0, 2.5, 3.0, 3.5]
            pattern = [0, 2, 1, 3, 2, 3, 1, 2]
            for step, off in enumerate(arp_offsets):
                # More spacious in Act 5 (Tahawwulat reflection), tighter in Act 4 & 6
                if 18 <= bar_idx <= 22 and step in (1, 3, 5, 7):
                    continue
                m = chord[pattern[step] % len(chord)]
                if step in (3, 5) and m < 66:
                    m += 12
                vel = 0.26 if step % 2 == 0 else 0.19
                if bar_idx >= 23:
                    vel *= 1.18
                pluck = synth_karplus_oud(m, 0.85, vel=vel, brightness=0.45)
                pan = -0.35 if step % 2 == 0 else 0.35
                add_stereo(music_l, music_r, pluck, t_bar + off * BEAT, gain=0.72, pan=pan)

        # 4. Minimalist Tactile Percussion (Daf Kick + Wooden Rim + Air Shaker)
        if 3 <= bar_idx <= 25:
            if bar_idx == 25:
                # Only first 2 beats, then sudden quiet breath before finale
                add_stereo(music_l, music_r, synth_daf_kick(0.68), t_bar, 0.82, 0.0)
                add_stereo(music_l, music_r, synth_rim_tick(0.38, 1220.0), t_bar + BEAT, 0.65, 0.15)
                continue
            # Soft acoustic pulse on beats 1 and 3 (or sparser in Act 5)
            kick_vel = 0.52 if 18 <= bar_idx <= 22 else (0.72 if bar_idx >= 23 else 0.62)
            add_stereo(music_l, music_r, synth_daf_kick(kick_vel), t_bar + 0.0 * BEAT, 0.80, 0.0)
            if bar_idx >= 4 and not (18 <= bar_idx <= 20):
                add_stereo(music_l, music_r, synth_daf_kick(kick_vel * 0.72), t_bar + 2.5 * BEAT, 0.76, 0.0)
            # Tactile rim clicks on 2 & 4
            rim_vel = 0.28 if 18 <= bar_idx <= 22 else 0.38
            add_stereo(music_l, music_r, synth_rim_tick(rim_vel, 1180.0), t_bar + 1.0 * BEAT, 0.65, 0.18)
            add_stereo(music_l, music_r, synth_rim_tick(rim_vel * 0.88, 1080.0), t_bar + 3.0 * BEAT, 0.65, -0.18)
            # Subtle hi-air shaker on 8ths during kinetic product sections (Act 2.5, Act 4, Act 6)
            if (5 <= bar_idx <= 7) or (13 <= bar_idx <= 17) or (23 <= bar_idx <= 24):
                for s8 in range(8):
                    sv = 0.14 if s8 % 2 == 1 else 0.08
                    add_stereo(music_l, music_r, synth_shaker(sv), t_bar + s8 * 0.5 * BEAT, 0.55, -0.25 if s8 % 2 == 0 else 0.25)

    # =========================================================================
    # 5. FRAME-ACCURATE BESPOKE UI & EDITORIAL FOLEY SFX (synced to 60fps!)
    # =========================================================================
    def at_frame(f: int) -> float:
        return f / FPS

    # Act 1: 4 logo parts assemble (Islam, Iman, Ihsan, Tahawwulat)
    for idx, (f, freq, pan) in enumerate([(30, 980.0, -0.25), (54, 1170.0, 0.25), (78, 1380.0, 0.0), (104, 1620.0, 0.0)]):
        add_stereo(fx_l, fx_r, synth_ui_click(0.55, freq), at_frame(f), 0.75, pan)
    add_stereo(fx_l, fx_r, synth_glass_chime([62, 69, 74], 0.34, 1.1), at_frame(118), 0.72, 0.0)

    # Act 1 -> Act 2 whoosh
    add_stereo(fx_l, fx_r, synth_whoosh(0.52, 0.48, rise=True), at_frame(342), 0.82, 0.0)

    # Act 2: Typing prompt (frames 384..476)
    for kf in range(384, 476, 4):
        if (kf // 4) % 7 == 0:
            continue
        add_stereo(fx_l, fx_r, synth_keystroke(0.24), at_frame(kf), 0.65, rng.uniform(-0.12, 0.12))
    # Enter key submit
    add_stereo(fx_l, fx_r, synth_ui_click(0.58, 1280.0), at_frame(484), 0.80, 0.0)
    # OpenTurath card bloom reveal (frame 600 = 10.0s)
    add_stereo(fx_l, fx_r, synth_whoosh(0.45, 0.44, rise=True), at_frame(588), 0.78, 0.0)
    add_stereo(fx_l, fx_r, synth_glass_chime([62, 65, 69], 0.32, 0.85), at_frame(606), 0.72, 0.0)

    # Act 2 -> Act 3 dolly-in whoosh (frame 960 = 16.0s)
    add_stereo(fx_l, fx_r, synth_whoosh(0.50, 0.46, rise=True), at_frame(942), 0.82, 0.0)

    # Act 3: Slider "Tampilan bacaan" detent ticks (1.0x -> 1.6x -> 2.0x)
    for sf, pitch in [(1160, 1250.0), (1188, 1380.0), (1216, 1520.0), (1250, 1680.0), (1285, 1850.0)]:
        add_stereo(fx_l, fx_r, synth_ui_click(0.48, pitch), at_frame(sf), 0.72, 0.1)
    # Click "Salin ibarah" (frame 1395) -> "Ibarah tersalin." chime
    add_stereo(fx_l, fx_r, synth_ui_click(0.65, 1540.0), at_frame(1395), 0.85, 0.0)
    add_stereo(fx_l, fx_r, synth_glass_chime([69, 74], 0.42, 0.75), at_frame(1402), 0.80, 0.0)

    # Act 3 -> Act 4 pull-out whoosh (frame 1560 = 26.0s)
    add_stereo(fx_l, fx_r, synth_whoosh(0.56, 0.50, rise=False), at_frame(1540), 0.84, 0.0)

    # Act 4: 5 Desktop Tabs rapid 0ms switching clicks
    for tf, pan in [(1695, -0.35), (1785, -0.15), (1875, 0.05), (1965, 0.25), (2055, 0.40)]:
        add_stereo(fx_l, fx_r, synth_ui_click(0.60, 1480.0), at_frame(tf), 0.80, pan)

    # Act 4 -> Act 5 whoosh (frame 2160 = 36.0s)
    add_stereo(fx_l, fx_r, synth_whoosh(0.52, 0.46, rise=True), at_frame(2142), 0.80, 0.0)

    # Act 5: Select Al-Habib pill (frame 2255)
    add_stereo(fx_l, fx_r, synth_ui_click(0.58, 1360.0), at_frame(2255), 0.80, 0.08)
    # Click YouTube link (frame 2388) -> Bottom Sheet glides up!
    add_stereo(fx_l, fx_r, synth_ui_click(0.62, 1620.0), at_frame(2388), 0.84, 0.0)
    add_stereo(fx_l, fx_r, synth_whoosh(0.42, 0.42, rise=True), at_frame(2392), 0.76, 0.0)
    add_stereo(fx_l, fx_r, synth_glass_chime([65, 72], 0.30, 0.7), at_frame(2410), 0.70, 0.0)
    # Swipe down sheet (frame 2675)
    add_stereo(fx_l, fx_r, synth_whoosh(0.38, 0.36, rise=False), at_frame(2672), 0.74, 0.0)

    # Act 5 -> Act 6 whoosh (frame 2760 = 46.0s)
    add_stereo(fx_l, fx_r, synth_whoosh(0.55, 0.50, rise=True), at_frame(2742), 0.84, 0.0)

    # Act 6: 4 devices fan out (macOS, Windows, Android, Linux)
    for df, freq, pan in [(2805, 1180.0, -0.35), (2838, 1320.0, -0.12), (2871, 1480.0, 0.12), (2904, 1660.0, 0.35)]:
        add_stereo(fx_l, fx_r, synth_ui_click(0.52, freq), at_frame(df), 0.76, pan)

    # Pre-Finale breath & reverse swell (51.1s -> 52.0s)
    add_stereo(fx_l, fx_r, synth_reverse_swell(0.92, 0.54), at_frame(3066), 0.88, 0.0)
    # Act 7 Finale resolve chime (frame 3120 = 52.0s)
    add_stereo(fx_l, fx_r, synth_glass_chime([62, 69, 74, 76], 0.44, 2.2), at_frame(3122), 0.82, 0.0)

    # Reverb on musical bed, subtle drier space on UI foley for razor clarity
    rev_l, rev_r = apply_stereo_reverb(music_l, music_r, wet=0.28)
    fx_rev_l, fx_rev_r = apply_stereo_reverb(fx_l, fx_r, wet=0.08)

    out_l = rev_l + fx_rev_l
    out_r = rev_r + fx_rev_r

    # Gentle warm tape soft-clipper & clean tail fade-out (last 0.45s)
    out_l = np.tanh(out_l * 1.08) / 1.08
    out_r = np.tanh(out_r * 1.08) / 1.08
    fade_out = int(SR * 0.45)
    ramp = np.linspace(1.0, 0.0, fade_out) ** 1.6
    out_l[-fade_out:] *= ramp
    out_r[-fade_out:] *= ramp

    # Normalize safely to -2 dBFS before ffmpeg loudnorm
    peak = max(np.max(np.abs(out_l)), np.max(np.abs(out_r))) + 1e-9
    scale = 0.79 / peak
    return out_l * scale, out_r * scale


def write_wav_16bit(path: str, left: np.ndarray, right: np.ndarray) -> None:
    import wave
    os.makedirs(os.path.dirname(path), exist_ok=True)
    stereo = np.empty(len(left) * 2, dtype=np.int16)
    stereo[0::2] = np.clip(left * 32767.0, -32768, 32767).astype(np.int16)
    stereo[1::2] = np.clip(right * 32767.0, -32768, 32767).astype(np.int16)
    with wave.open(path, "wb") as wf:
        wf.setnchannels(2)
        wf.setsampwidth(2)
        wf.setframerate(SR)
        wf.writeframes(stereo.tobytes())


def main() -> None:
    print("Synthesizing OpenTurath Deep-Dive 120 BPM studio soundtrack (56.0s, 48kHz stereo)...")
    l, r = build_score()
    write_wav_16bit(RAW_WAV, l, r)
    # Studio mastering pass with FFmpeg: subtle warmth EQ + EBU R128 -14 LUFS loudness + -1dBTP limiter
    cmd = [
        "ffmpeg", "-y", "-hide_banner", "-loglevel", "warning",
        "-i", RAW_WAV,
        "-af", "highpass=f=28,equalizer=f=180:width_type=o:width=1.4:g=1.2,equalizer=f=3200:width_type=o:width=1.6:g=0.8,loudnorm=I=-14:TP=-1.0:LRA=8",
        "-ar", str(SR), "-ac", "2", "-c:a", "pcm_s16le",
        FINAL_WAV,
    ]
    subprocess.run(cmd, check=True)
    os.remove(RAW_WAV)
    size_mb = os.path.getsize(FINAL_WAV) / (1024 * 1024)
    print(f"Done: {FINAL_WAV} ({size_mb:.2f} MB)")


if __name__ == "__main__":
    main()
