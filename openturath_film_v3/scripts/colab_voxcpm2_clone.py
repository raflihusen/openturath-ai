import inspect
import json
import os
import tarfile
import time
import numpy as np
import soundfile as sf
import torch
from voxcpm import VoxCPM

print("PyTorch:", torch.__version__, "CUDA:", torch.cuda.is_available())
if torch.cuda.is_available():
    print("GPU:", torch.cuda.get_device_name(0), "VRAM GB:", round(torch.cuda.get_device_properties(0).total_memory / 1e9, 2))

REF_WAV = "/content/user_voice_ref_clean.wav"
REF_TEXT = (
    "Selama ini, kita tidak pernah mengenal sesuatu yang lebih jauh daripada diri kita. "
    "Oleh karena itu, kita harus senantiasa bangkit kembali dari keterpurukan "
    "yang selama ini selalu menjauhkan kita dari tujuan kita."
)

# 8-line Concept 3 ("Kitab yang Menjawab") script
LINES = [
    (
        "L1",
        "Selama empat belas abad, para ulama menulis hampir semua jawaban yang kita cari hari ini.",
        "(Warm, deep, intimate Indonesian male narrator, slow contemplative pacing, quiet studio tone)",
        0.55,
    ),
    (
        "L2",
        "Tersimpan di lebih dari lima ribu tiga ratus kitab. Lebih dari empat juta halaman.",
        "(Calm, awe-inspiring Indonesian male narrator, steady measured pacing, clear emphasis on numbers)",
        0.65,
    ),
    (
        "L3",
        "Masalahnya... pas kita butuh jawabannya, kita nggak pernah tahu harus buka kitab yang mana.",
        "(Honest, relatable conversational Indonesian male narrator, slight pause after first word, natural casual tone)",
        0.60,
    ),
    (
        "L4",
        "Dan jujur saja, kamu nggak mungkin percaya jawaban agama ke AI yang mengarang dalil.",
        "(Firm, serious, candid Indonesian male narrator, sharp contrast, persuasive commercial delivery)",
        0.75,
    ),
    (
        "L5",
        "Kenalkan, Open Turath AI. Cukup tanya, jawabannya datang langsung dari kitabnya, lengkap dengan ibarah asli, juz, dan halamannya.",
        "(Confident, warm, inspiring Indonesian male narrator, clear reveal, proud and articulate delivery)",
        0.65,
    ),
    (
        "L6",
        "Fikih empat mazhab, hadis, tafsir, bahasa Arab, sampai Fikih Tahawwulat. Bisa bandingkan sampai lima kitab sekaligus.",
        "(Grand yet calm Indonesian male narrator, rhythmic confident enumeration, engaging cinematic energy)",
        0.80,
    ),
    (
        "L7",
        "Menjaga warisan, membuka cakrawala.",
        "(Iconic, dignified, resonant Indonesian male narrator, slow deliberate closing statement)",
        0.55,
    ),
    (
        "L8",
        "Unduh sekarang di openturath dot i d.",
        "(Clean, crisp, inviting Indonesian male commercial call-to-action, warm confident ending)",
        0.0,
    ),
    (
        "L8_alt",
        "Unduh sekarang di openturath titik i d.",
        "(Clean, crisp, inviting Indonesian male commercial call-to-action, warm confident ending)",
        0.0,
    ),
]

t0 = time.time()
print("Loading openbmb/VoxCPM2 ...")
# Disable optimize/torch.compile if supported to avoid slow compilation in Colab
sig_init = inspect.signature(VoxCPM.from_pretrained)
print("from_pretrained signature:", sig_init)
init_kwargs = {"load_denoiser": False}
if "optimize" in sig_init.parameters:
    init_kwargs["optimize"] = False
model = VoxCPM.from_pretrained("openbmb/VoxCPM2", **init_kwargs)
sr = getattr(getattr(model, "tts_model", None), "sample_rate", 48000)
print(f"Loaded VoxCPM2 in {time.time() - t0:.1f}s | sample_rate={sr}")

sig_gen = inspect.signature(model.generate)
print("generate signature:", sig_gen)

os.makedirs("/content/voxcpm_out/ultimate", exist_ok=True)
os.makedirs("/content/voxcpm_out/controllable", exist_ok=True)

meta = {"sample_rate": sr, "ultimate": {}, "controllable": {}}

def clean_wav(w):
    arr = np.asarray(w, dtype=np.float32).squeeze()
    peak = np.max(np.abs(arr)) if arr.size else 0.0
    if peak > 0.95:
        arr = arr * (0.92 / peak)
    return arr

# 1. Ultimate Cloning (maximum 1:1 timbre + cadence fidelity)
print("\n=== MODE 1: ULTIMATE CLONING ===")
ult_chunks = []
for lid, text, _style, pause_s in LINES:
    ts = time.time()
    kwargs = {
        "text": text,
        "prompt_wav_path": REF_WAV,
        "prompt_text": REF_TEXT,
        "cfg_value": 2.0,
        "inference_timesteps": 15,
    }
    if "reference_wav_path" in sig_gen.parameters:
        kwargs["reference_wav_path"] = REF_WAV
    if "normalize" in sig_gen.parameters:
        kwargs["normalize"] = False
    wav = clean_wav(model.generate(**kwargs))
    out_path = f"/content/voxcpm_out/ultimate/{lid}.wav"
    sf.write(out_path, wav, sr)
    dur = len(wav) / sr
    meta["ultimate"][lid] = {"duration": round(dur, 3), "text": text}
    print(f"  [ULT] {lid}: {dur:.2f}s (gen {time.time() - ts:.1f}s)")
    if lid != "L8_alt":
        ult_chunks.append(wav)
        if pause_s > 0:
            ult_chunks.append(np.zeros(int(pause_s * sr), dtype=np.float32))

sf.write("/content/voxcpm_out/preview_ultimate_full.wav", np.concatenate(ult_chunks), sr)

# 2. Controllable Cloning (timbre cloned + per-line director style prompt)
print("\n=== MODE 2: CONTROLLABLE CLONING ===")
ctrl_chunks = []
for lid, text, style, pause_s in LINES:
    ts = time.time()
    prompt_text = f"{style} {text}"
    kwargs = {
        "text": prompt_text,
        "cfg_value": 2.0,
        "inference_timesteps": 15,
    }
    if "reference_wav_path" in sig_gen.parameters:
        kwargs["reference_wav_path"] = REF_WAV
    elif "prompt_wav_path" in sig_gen.parameters:
        kwargs["prompt_wav_path"] = REF_WAV
    if "normalize" in sig_gen.parameters:
        kwargs["normalize"] = True
    wav = clean_wav(model.generate(**kwargs))
    out_path = f"/content/voxcpm_out/controllable/{lid}.wav"
    sf.write(out_path, wav, sr)
    dur = len(wav) / sr
    meta["controllable"][lid] = {"duration": round(dur, 3), "text": text, "style": style}
    print(f"  [CTRL] {lid}: {dur:.2f}s (gen {time.time() - ts:.1f}s)")
    if lid != "L8_alt":
        ctrl_chunks.append(wav)
        if pause_s > 0:
            ctrl_chunks.append(np.zeros(int(pause_s * sr), dtype=np.float32))

sf.write("/content/voxcpm_out/preview_controllable_full.wav", np.concatenate(ctrl_chunks), sr)

with open("/content/voxcpm_out/metadata.json", "w") as f:
    json.dump(meta, f, indent=2, ensure_ascii=False)

with tarfile.open("/content/voxcpm_out.tar.gz", "w:gz") as tar:
    tar.add("/content/voxcpm_out", arcname="voxcpm_out")

print(f"\nDONE ALL in {time.time() - t0:.1f}s! Archive size:", os.path.getsize("/content/voxcpm_out.tar.gz"), "bytes")
