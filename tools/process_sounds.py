#!/usr/bin/env python3
"""Cleans the two raw mahjong recordings in tools/sound-source/ and writes the app's cues.

    python3 tools/process_sounds.py        (needs ffmpeg and numpy)

  clack.mp3   -> yx/clack.caf    one tile clack: trimmed to the hit, rumble removed, click brought out
  shuffle.mp3 -> yx/shuffle.caf  tiles being shuffled, cross-faded so it loops with no seam

Both end at the same perceived level (see `loudest_100ms`). The knobs are the constants below.
"""
import struct
import subprocess
import tempfile
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "tools" / "sound-source"
OUT = ROOT / "yx"
SR = 44_100

CLACK_PEAK_DB = -2.5       # the clack's peak; the shuffle is matched to its loudness
CLACK_LENGTH = 0.160       # seconds kept from just before the first hit
CLACK_PREROLL = 0.004      # seconds of lead before the onset, so the tap and the sound line up
CLACK_FADE = 0.045         # fade-out so the cut doesn't click
LOOP_CROSSFADE = 0.300     # seconds of the shuffle's end blended into its start
SHUFFLE_PEAK_LIMIT_DB = -1.0


def ffmpeg(*args):
    subprocess.run(["ffmpeg", "-y", "-v", "error", *args], check=True)


def decode(path, filters):
    """Mono float samples at SR after `filters`."""
    with tempfile.TemporaryDirectory() as tmp:
        wav = Path(tmp) / "x.wav"
        ffmpeg("-i", str(path), "-ac", "1", "-ar", str(SR), "-af", filters, "-c:a", "pcm_f32le", str(wav))
        data = wav.read_bytes()
    i = data.index(b"data")
    n = struct.unpack("<I", data[i + 4:i + 8])[0]
    return np.frombuffer(data[i + 8:i + 8 + n], dtype="<f4").astype(np.float64)


def write_caf(samples, path):
    with tempfile.TemporaryDirectory() as tmp:
        raw = Path(tmp) / "x.f32"
        raw.write_bytes(samples.astype("<f4").tobytes())
        ffmpeg("-f", "f32le", "-ar", str(SR), "-ac", "1", "-i", str(raw),
               "-c:a", "pcm_s16le", "-f", "caf", str(path))


def db(x):
    return 20 * np.log10(max(float(x), 1e-9))


def peak_db(x):
    return db(np.max(np.abs(x)))


def loudest_100ms(x):
    """Loudest 100 ms window, RMS in dB, after a rough ear-weighting (rumble out, presence in)."""
    with tempfile.TemporaryDirectory() as tmp:
        raw = Path(tmp) / "x.f32"
        raw.write_bytes(x.astype("<f4").tobytes())
        wav = Path(tmp) / "w.wav"
        ffmpeg("-f", "f32le", "-ar", str(SR), "-ac", "1", "-i", str(raw),
               "-af", "highpass=f=150,equalizer=f=3000:t=q:w=0.7:g=4", "-c:a", "pcm_f32le", str(wav))
        d = wav.read_bytes()
    i = d.index(b"data")
    w = np.frombuffer(d[i + 8:], dtype="<f4").astype(np.float64)
    n = int(SR * 0.1)
    step = int(SR * 0.01)
    best = max(np.sqrt(np.mean(w[s:s + n] ** 2)) for s in range(0, max(1, len(w) - n), step))
    return db(best)


def fade_out(x, seconds):
    n = int(SR * seconds)
    x[-n:] *= 0.5 * (1 + np.cos(np.linspace(0, np.pi, n)))
    return x


def fade_in(x, seconds):
    n = int(SR * seconds)
    x[:n] *= 0.5 * (1 - np.cos(np.linspace(0, np.pi, n)))
    return x


def make_clack():
    # Rumble below 180 Hz out, a little low-mid mud out, the click (2-5 kHz) and the air above it up.
    x = decode(SRC / "clack.mp3",
               "highpass=f=180:poles=2,"
               "equalizer=f=300:t=q:w=1:g=-2,"
               "equalizer=f=3200:t=q:w=0.9:g=4,"
               "highshelf=f=6000:g=2")
    onset = int(np.argmax(np.abs(x) > 10 ** (-30 / 20)))
    start = max(0, onset - int(SR * CLACK_PREROLL))
    x = x[start:start + int(SR * CLACK_LENGTH)].copy()
    x = fade_out(fade_in(x, 0.002), CLACK_FADE)
    return x * 10 ** ((CLACK_PEAK_DB - peak_db(x)) / 20)


def make_shuffle(target_loudness):
    # Rumble below 100 Hz and the mp3's empty band above 15 kHz out, then a light denoise.
    x = decode(SRC / "shuffle.mp3",
               "highpass=f=100:poles=2,lowpass=f=15000,afftdn=nr=5:nf=-40")
    n = int(SR * LOOP_CROSSFADE)
    # y = body, then the tail cross-faded into the head. Its last sample is the head's last sample, so
    # the loop point continues x[n - 1] -> x[n] exactly as in the recording: no seam to hear.
    t = np.linspace(0, np.pi / 2, n)
    blend = x[-n:] * np.cos(t) + x[:n] * np.sin(t)
    y = np.concatenate([x[n:-n], blend])
    y = y * 10 ** ((target_loudness - loudest_100ms(y)) / 20)
    over = peak_db(y) - SHUFFLE_PEAK_LIMIT_DB
    if over > 0:
        y = y * 10 ** (-over / 20)
    return y, x


def report(name, x):
    print(f"{name:8s} {len(x) / SR:5.2f} s  peak {peak_db(x):6.1f} dBFS  loudest-100ms {loudest_100ms(x):6.1f} dB")


def main():
    clack = make_clack()
    shuffle, _ = make_shuffle(loudest_100ms(clack))
    report("clack", clack)
    report("shuffle", shuffle)
    print(f"loop seam: last->first step {abs(shuffle[0] - shuffle[-1]):.4f}, "
          f"typical step {np.mean(np.abs(np.diff(shuffle))):.4f}")
    write_caf(clack, OUT / "clack.caf")
    write_caf(shuffle, OUT / "shuffle.caf")


if __name__ == "__main__":
    main()
