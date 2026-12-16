import json
import os
import tarfile
import time
import numpy as np
import soundfile as sf
from voxcpm import VoxCPM

REF_WAV = "/content/user_voice_ref_untouched.wav"

LINES = [
    ("L1", "Selama empat belas abad, para ulama menulis hampir semua jawaban yang kita cari hari ini.", 0.50),
    ("L2", "Tersimpan di lebih dari lima ribu tiga ratus kitab. Lebih dari empat juta halaman.", 0.55),
    ("L3", "Masalahnya... pas kita butuh jawabannya, kita nggak pernah tahu harus buka kitab yang mana.", 0.55),
    ("L4", "Dan jujur saja, kamu nggak mungkin percaya jawaban agama ke AI yang mengarang dalil.", 0.65),
    ("L5", "Kenalkan, Open Turath AI. Cukup tanya, jawabannya datang langsung dari kitabnya, lengkap dengan ibarah asli, juz, dan halamannya.", 0.60),
    ("L6", "Fikih empat mazhab, hadis, tafsir, bahasa Arab, sampai Fikih Tahawwulat. Bisa bandingkan sampai lima kitab sekaligus.", 0.70),
    ("L7", "Menjaga warisan, membuka cakrawala.", 0.50),
    ("L8", "Unduh sekarang di openturath dot i d.", 0.0),
]

t0 = time.time()
if "model" not in globals() or getattr(globals().get("model"), "denoiser", None) is None:
    print("Loading VoxCPM2 with load_denoiser=True...")
    model = VoxCPM.from_pretrained("openbmb/VoxCPM2", load_denoiser=True, optimize=False)
else:
    print("Reusing warm VoxCPM2 + ZipEnhancer already in GPU VRAM!")

sr = getattr(getattr(model, "tts_model", None), "sample_rate", 48000)
out_dir = "/content/voxcpm_studio"
os.makedirs(out_dir, exist_ok=True)

def trim_and_fade(w, sr, thresh=0.004, pad_s=0.06, fade_s=0.015):
    arr = np.asarray(w, dtype=np.float32).squeeze()
    if arr.size == 0:
        return arr
    # Trim dead silence at edges while preserving natural breath tail
    idx = np.where(np.abs(arr) > thresh)[0]
    if idx.size > 0:
        pad = int(pad_s * sr)
        start = max(0, int(idx[0]) - pad)
        end = min(len(arr), int(idx[-1]) + pad)
        arr = arr[start:end]
    # Gentle edge fades to prevent any click/pop
    f = min(int(fade_s * sr), len(arr) // 4)
    if f > 0:
        arr = arr.copy()
        arr[:f] *= np.linspace(0.0, 1.0, f, dtype=np.float32)
        arr[-f:] *= np.linspace(1.0, 0.0, f, dtype=np.float32)
    peak = float(np.max(np.abs(arr))) if arr.size else 0.0
    if peak > 0.90:
        arr = arr * (0.88 / peak)
    return arr

meta = {"sample_rate": sr, "mode": "reference_isolated_zipenhancer", "cfg_value": 1.75, "inference_timesteps": 25, "lines": {}}
chunks = []

for lid, text, pause_s in LINES:
    ts = time.time()
    wav = model.generate(
        text=text,
        reference_wav_path=REF_WAV,
        cfg_value=1.75,
        inference_timesteps=25,
        normalize=False,
        denoise=True,
    )
    arr = trim_and_fade(wav, sr)
    sf.write(f"{out_dir}/{lid}.wav", arr, sr)
    dur = len(arr) / sr
    meta["lines"][lid] = {"duration": round(dur, 3), "text": text, "pause_after": pause_s}
    print(f"  [STUDIO] {lid}: {dur:.2f}s (gen {time.time() - ts:.1f}s)")
    chunks.append(arr)
    if pause_s > 0:
        chunks.append(np.zeros(int(pause_s * sr), dtype=np.float32))

full = np.concatenate(chunks)
sf.write(f"{out_dir}/preview_studio_raw.wav", full, sr)
meta["total_preview_duration"] = round(len(full) / sr, 3)

with open(f"{out_dir}/metadata.json", "w") as f:
    json.dump(meta, f, indent=2, ensure_ascii=False)

with tarfile.open("/content/voxcpm_studio.tar.gz", "w:gz") as tar:
    tar.add(out_dir, arcname="voxcpm_studio")

print(f"DONE STUDIO CLEAN in {time.time() - t0:.1f}s! Total VO duration: {meta['total_preview_duration']}s | Archive: {os.path.getsize('/content/voxcpm_studio.tar.gz')} bytes")
