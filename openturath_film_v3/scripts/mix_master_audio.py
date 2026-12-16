import json
import os
import subprocess
import wave
import numpy as np

SR = 48000
DUR = 49.0
N = int(DUR * SR)

BASE = "/Users/apple/Downloads/ramadhan/openturath_film_v3"
VO_DIR = f"{BASE}/assets/audio/voxcpm_studio"
V2_AUDIO = "/Users/apple/Downloads/ramadhan/openturath_film_v2/assets/audio"
APHELION_MP3 = "/Users/apple/.gemini/antigravity/brain/98a4e4d4-eaa3-440f-a2e5-dd8336333569/scratch/sb_aphelion_full.mp3"
OUT_WAV = f"{BASE}/assets/audio/master_audio_49s.wav"

# Exact locked film timestamps for L1..L8
VO_SCHEDULE = [
    ("L1", 0.45),
    ("L2", 6.05),
    ("L3", 12.40),
    ("L4", 18.30),
    ("L5", 24.25),
    ("L6", 32.05),
    ("L7", 40.60),
    ("L8", 43.65),
]

def load_ffmpeg_stereo(path, start=0.0, duration=None):
    cmd = ["ffmpeg", "-v", "error"]
    if start > 0:
        cmd += ["-ss", f"{start:.3f}"]
    cmd += ["-i", path]
    if duration is not None:
        cmd += ["-t", f"{duration:.3f}"]
    cmd += ["-ac", "2", "-ar", str(SR), "-f", "f32le", "-"]
    raw = subprocess.check_output(cmd)
    return np.frombuffer(raw, dtype=np.float32).reshape(-1, 2).copy()

def load_vo_mono_norm(path, target_rms=0.145):
    with wave.open(path, "rb") as wf:
        sr = wf.getframerate()
        ch = wf.getnchannels()
        raw = wf.readframes(wf.getnframes())
    data = np.frombuffer(raw, dtype=np.int16).astype(np.float32) / 32768.0
    if ch > 1:
        data = data.reshape(-1, ch).mean(axis=1)
    assert sr == SR, f"Expected {SR}, got {sr}"
    # Measure active speech RMS (ignore silence)
    active = data[np.abs(data) > 0.015]
    rms = float(np.sqrt(np.mean(active ** 2) + 1e-12)) if active.size > 100 else 0.1
    gain = np.clip(target_rms / rms, 0.5, 2.2)
    out = data * gain
    peak = float(np.max(np.abs(out)))
    if peak > 0.88:
        out *= 0.88 / peak
    return out

def place_stereo(buf, clip, start_s, gain=1.0):
    i0 = int(round(start_s * SR))
    if clip.ndim == 1:
        clip = np.stack([clip, clip], axis=1)
    i1 = min(len(buf), i0 + len(clip))
    if i1 > i0 and i0 >= 0:
        buf[i0:i1] += clip[: i1 - i0] * gain

# 1. Assemble VO bus (mono centered -> stereo) + record timeline metadata
vo_bus = np.zeros((N, 2), dtype=np.float32)
vo_mono = np.zeros(N, dtype=np.float32)
cue_meta = {"duration": DUR, "fps": 60, "sample_rate": SR, "vo": {}}

for lid, t_start in VO_SCHEDULE:
    w = load_vo_mono_norm(f"{VO_DIR}/{lid}.wav", target_rms=0.15)
    dur_w = len(w) / SR
    i0 = int(round(t_start * SR))
    i1 = min(N, i0 + len(w))
    vo_mono[i0:i1] += w[: i1 - i0]
    vo_bus[i0:i1, 0] += w[: i1 - i0]
    vo_bus[i0:i1, 1] += w[: i1 - i0]
    cue_meta["vo"][lid] = {"start": t_start, "duration": round(dur_w, 3), "end": round(t_start + dur_w, 3)}
    print(f"  VO {lid}: {t_start:5.2f}s -> {t_start + dur_w:5.2f}s ({dur_w:.3f}s)")

# 2. Build orchestral BGM from Scott Buckley "Aphelion" (CC-BY 4.0)
#    Main body: 84.25s..126.75s (42.5s) -> downbeat bloom at 108.50s lands EXACTLY on t=24.25s!
#    Outro tail: 403.50s..412.70s (9.2s) crossfaded smoothly at t=39.80..42.20s -> resolves naturally by 49.0s!
bgm_main = load_ffmpeg_stereo(APHELION_MP3, start=84.25, duration=42.50)
bgm_outro = load_ffmpeg_stereo(APHELION_MP3, start=403.50, duration=9.40)

bgm = np.zeros((N, 2), dtype=np.float32)
xf_start = 39.80
xf_dur = 2.40
xf_i0 = int(xf_start * SR)
xf_len = int(xf_dur * SR)

# Place main body up to xf_start + xf_dur
main_end = min(len(bgm_main), xf_i0 + xf_len)
bgm[:main_end] = bgm_main[:main_end]

# Equal-power crossfade into natural outro
t_xf = np.linspace(0.0, 1.0, xf_len, dtype=np.float32)
fade_out = np.cos(t_xf * (np.pi / 2.0))[:, None]
fade_in = np.sin(t_xf * (np.pi / 2.0))[:, None]
bgm[xf_i0 : xf_i0 + xf_len] *= fade_out

outro_len = min(len(bgm_outro), N - xf_i0)
outro_seg = bgm_outro[:outro_len].copy()
outro_seg[:xf_len] *= fade_in
# Boost quiet outro chord slightly so the final resolve breathes warmly
outro_seg *= 1.45
bgm[xf_i0 : xf_i0 + outro_len] += outro_seg

# Gentle intro fade-in (0.0 -> 1.2s) and final silence fade-out (47.2 -> 49.0s)
fi = int(1.2 * SR)
bgm[:fi] *= np.linspace(0.0, 1.0, fi, dtype=np.float32)[:, None]
fo = int(1.8 * SR)
bgm[-fo:] *= np.linspace(1.0, 0.0, fo, dtype=np.float32)[:, None]

# 3. Compute silky broadcast sidechain ducking envelope from actual VO waveform
#    Compute RMS at 10ms hop, smooth with lookahead attack (180ms) and gentle release (520ms)
hop = int(0.01 * SR)  # 10ms
n_frames = N // hop
vo_env = np.zeros(n_frames, dtype=np.float32)
for k in range(n_frames):
    seg = vo_mono[k * hop : (k + 1) * hop]
    vo_env[k] = np.sqrt(np.mean(seg ** 2))

# Detect speech activity (soft knee)
speech = np.clip((vo_env - 0.008) / 0.035, 0.0, 1.0)
# Lookahead dilation (180ms ahead so music ducks BEFORE the consonant hits!)
look = 18
dilated = np.zeros_like(speech)
for k in range(n_frames):
    dilated[k] = np.max(speech[k : min(n_frames, k + look + 1)])

# Smooth attack/release follower
sm = np.zeros_like(dilated)
val = 0.0
for k in range(n_frames):
    target = dilated[k]
    if target > val:
        val += (target - val) * 0.22  # ~50ms fast smooth duck
    else:
        val += (target - val) * 0.032  # ~350ms musical bloom release
    sm[k] = val

# Upsample ducking envelope to sample rate
env_s = np.interp(np.arange(N, dtype=np.float32), np.arange(n_frames, dtype=np.float32) * hop, sm)

# Macro musical dynamics curve by act:
# - Acts 1-3 (0..22s): warm intimate cushion
# - Tension silence dip (22.3..24.15s): music drops extra low right after red stamp before the orchestral reveal!
# - Acts 5-6 (24.25..40.5s): grand expansive warmth (ducked cleanly under VO)
# - Acts 7-8 (40.5..49.0s): heartfelt bloom on monograph resolve
t_axis = np.arange(N, dtype=np.float32) / SR
act_gain = np.full(N, 0.34, dtype=np.float32)
# Dramatic breath dip right before the 24.25s drop
dip_mask = np.exp(-0.5 * ((t_axis - 23.85) / 0.45) ** 2)
act_gain *= (1.0 - 0.55 * dip_mask)
# Slight lift after 24.25s reveal and during final resolve 45.8..49.0s
act_gain += 0.08 * np.clip((t_axis - 24.25) / 1.5, 0.0, 1.0)
act_gain += 0.14 * np.clip((t_axis - 45.7) / 1.0, 0.0, 1.0)

# Sidechain gain: when speaking -> 0.42x of act_gain (~0.15 overall); when silent -> 1.0x (~0.34..0.52 overall)
duck_gain = act_gain * (1.0 - 0.56 * env_s)
bgm_ducked = bgm * duck_gain[:, None]

# Subtle warm low-pass / midrange carve on BGM (-2.5dB around 1.8kHz) so founder's voice cuts through effortlessly
# Done via simple gentle 1-pole tilt or ffmpeg EQ right after mix — here keep BGM pure stereo!

# 4. Organic tactile Foley & accent SFX
sfx_bus = np.zeros((N, 2), dtype=np.float32)

# 4a. Crisp tactile crimson stamp thud at 22.15s ("mengarang dalil")
sfx_slam = load_ffmpeg_stereo(f"{V2_AUDIO}/sfx_slam.wav")
place_stereo(sfx_bus, sfx_slam, 22.15, gain=0.38)

# 4b. Warm subtle sub-bloom at 24.25s ("Kenalkan, Open Turath AI")
sfx_drop = load_ffmpeg_stereo(f"{V2_AUDIO}/sfx_drop.wav")
place_stereo(sfx_bus, sfx_drop, 24.22, gain=0.26)

# 4c. Realistic organic parchment page-turn rustles for the 7 flipping Arabic pages (26.50..28.45s)
rng = np.random.default_rng(2026)
def make_page_rustle(dur_s=0.32, pitch_shift=1.0):
    L = int(dur_s * SR)
    white = rng.standard_normal(L).astype(np.float32)
    # 2nd-order bandpass around 1.4kHz-3.8kHz (crisp natural paper fiber friction, no harsh hiss)
    # Quick FFT filter for exact clean paper timbre
    freqs = np.fft.rfftfreq(L, 1.0 / SR)
    spec = np.fft.rfft(white)
    # Natural parchment spectrum: warm mid-body (900Hz) + paper snap (2.4kHz) + gentle rolloff above 5.5kHz
    resp = (
        np.exp(-0.5 * ((freqs - 1100 * pitch_shift) / 550) ** 2) * 0.85
        + np.exp(-0.5 * ((freqs - 2600 * pitch_shift) / 950) ** 2) * 0.65
    )
    resp *= 1.0 / (1.0 + (freqs / 5500.0) ** 4)
    resp[freqs < 250] *= (freqs[freqs < 250] / 250.0) ** 2
    paper = np.fft.irfft(spec * resp, n=L).astype(np.float32)
    # Organic envelope: soft finger lift -> crisp mid-turn swoosh -> gentle settle
    t = np.linspace(0.0, 1.0, L, dtype=np.float32)
    env = (np.maximum(0.0, np.sin(np.pi * t)) ** 1.6) * (0.65 + 0.35 * np.sin(np.pi * (t ** 0.7) * 2.0) ** 2)
    paper *= env
    paper /= (np.max(np.abs(paper)) + 1e-9)
    # Slight L-to-R stereo pan matching Arabic pages flipping left-to-right!
    pan_r = np.linspace(0.32, 0.72, L, dtype=np.float32)
    pan_l = np.sqrt(1.0 - pan_r ** 2)
    return np.stack([paper * pan_l, paper * pan_r], axis=1)

# Leather cover lift at 25.85s (deeper, softer)
place_stereo(sfx_bus, make_page_rustle(0.55, 0.65), 25.85, gain=0.085)
# 7 pages flipping left-to-right (matching exact 3D page flipStart times: 26.65 + k*0.21)
for k in range(7):
    t_flip = 26.65 + k * 0.21 + (0.15 if k == 6 else 0.0)
    dur_p = 0.44 if k == 6 else 0.28
    g_p = 0.085 if k == 6 else 0.055
    place_stereo(sfx_bus, make_page_rustle(dur_p, 0.92 + k * 0.04), t_flip, gain=g_p)

# 4d. Soft luminous resolve air-whoosh into Monograph End Card at 40.45s
sfx_resolve = load_ffmpeg_stereo(f"{V2_AUDIO}/sfx_resolve.wav")
place_stereo(sfx_bus, sfx_resolve, 40.45, gain=0.22)

# 5. Combine buses & broadcast-master cleanly via FFmpeg (-14 LUFS / -1.2 dBTP)
raw_mix = vo_bus * 1.12 + bgm_ducked + sfx_bus
peak_raw = float(np.max(np.abs(raw_mix)))
if peak_raw > 0.92:
    raw_mix *= 0.90 / peak_raw

tmp_wav = f"{BASE}/assets/audio/_tmp_master_raw.wav"
pcm16 = np.clip(raw_mix * 32767.0, -32768, 32767).astype(np.int16)
with wave.open(tmp_wav, "wb") as wf:
    wf.setnchannels(2)
    wf.setsampwidth(2)
    wf.setframerate(SR)
    wf.writeframes(pcm16.tobytes())

subprocess.run([
    "ffmpeg", "-y", "-v", "error", "-i", tmp_wav,
    "-af", "highpass=f=45,loudnorm=I=-14:TP=-1.2:LRA=11",
    "-ar", str(SR), "-ac", "2", "-c:a", "pcm_s16le", OUT_WAV
], check=True)
os.remove(tmp_wav)

with open(f"{BASE}/assets/audio/cue_sheet.json", "w") as f:
    json.dump(cue_meta, f, indent=2, ensure_ascii=False)

print(f"Master audio saved: {OUT_WAV} ({os.path.getsize(OUT_WAV)/1e6:.2f} MB)")
