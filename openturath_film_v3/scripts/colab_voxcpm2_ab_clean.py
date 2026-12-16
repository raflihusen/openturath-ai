import os
import tarfile
import time
import numpy as np
import soundfile as sf
import torch
from voxcpm import VoxCPM

REF_WAV = "/content/user_voice_ref_untouched.wav"
REF_TEXT = (
    "Selama ini, kita tidak pernah mengenal sesuatu yang lebih jauh daripada diri kita. "
    "Oleh karena itu, kita harus senantiasa bangkit kembali dari keterpurukan "
    "yang selama ini selalu menjauhkan kita dari tujuan kita."
)
TEST_LINE = "Selama empat belas abad, para ulama menulis hampir semua jawaban yang kita cari hari ini."

t0 = time.time()
print("Loading VoxCPM2 with load_denoiser=True (ZipEnhancer)...")
model = VoxCPM.from_pretrained("openbmb/VoxCPM2", load_denoiser=True, optimize=False)
sr = getattr(getattr(model, "tts_model", None), "sample_rate", 48000)
print(f"Loaded in {time.time() - t0:.1f}s | sr={sr} | denoiser={type(model.denoiser)}")

os.makedirs("/content/ab_test", exist_ok=True)

# Also save ZipEnhancer's cleaned version of the user's raw reference clip to inspect!
if model.denoiser is not None:
    model.denoiser.enhance(REF_WAV, output_path="/content/ab_test/ref_zipenhanced.wav")
    print("Saved ref_zipenhanced.wav")

def save_clean(name, wav):
    arr = np.asarray(wav, dtype=np.float32).squeeze()
    peak = np.max(np.abs(arr)) if arr.size else 0.0
    if peak > 0.92:
        arr = arr * (0.90 / peak)
    sf.write(f"/content/ab_test/{name}.wav", arr, sr)
    print(f"Saved {name}.wav ({len(arr)/sr:.2f}s, peak={peak:.3f})")

# Candidate A: Structurally isolated reference_wav_path ONLY (no prompt continuation noise, no style override), denoise=True, cfg=1.75, steps=25
ts = time.time()
wA = model.generate(
    text=TEST_LINE,
    reference_wav_path=REF_WAV,
    cfg_value=1.75,
    inference_timesteps=25,
    normalize=False,
    denoise=True,
)
save_clean("A_ref_only_denoise_cfg175_s25", wA)
print(f"  A gen time: {time.time()-ts:.1f}s")

# Candidate B: Ultimate Cloning (prompt + ref) WITH built-in ZipEnhancer denoise=True, cfg=1.75, steps=25
ts = time.time()
wB = model.generate(
    text=TEST_LINE,
    prompt_wav_path=REF_WAV,
    prompt_text=REF_TEXT,
    reference_wav_path=REF_WAV,
    cfg_value=1.75,
    inference_timesteps=25,
    normalize=False,
    denoise=True,
)
save_clean("B_ultimate_denoise_cfg175_s25", wB)
print(f"  B gen time: {time.time()-ts:.1f}s")

# Candidate C: Isolated reference_wav_path + clean studio hint, denoise=True, cfg=1.5, steps=25
ts = time.time()
wC = model.generate(
    text="(Clean studio microphone recording, warm calm clear male narrator, zero background noise) " + TEST_LINE,
    reference_wav_path=REF_WAV,
    cfg_value=1.5,
    inference_timesteps=25,
    normalize=False,
    denoise=True,
)
save_clean("C_ref_studio_hint_cfg15_s25", wC)
print(f"  C gen time: {time.time()-ts:.1f}s")

with tarfile.open("/content/ab_test.tar.gz", "w:gz") as tar:
    tar.add("/content/ab_test", arcname="ab_test")
print("AB TEST DONE in", round(time.time() - t0, 1), "s")
