#!/usr/bin/env python3
"""Build loudness-matched mono OGGs for CrawlerDozer from raw WAV masters.

Reads mods/CrawlerDozer/audio/ (untouched) and writes
Contents/mods/CrawlerDozer/42.20/media/sound/*.ogg
"""

from __future__ import annotations

import math
import sys
import wave
from pathlib import Path

import numpy as np
import soundfile as sf

ROOT = Path(__file__).resolve().parents[1]
AUDIO = ROOT / "audio"
OUT = ROOT / "Contents" / "mods" / "CrawlerDozer" / "42.20" / "media" / "sound"
TARGET_RATE = 48000
PEAK_CEILING = 10 ** (-1.5 / 20.0)  # -1.5 dBFS


def db(x: float) -> float:
    return 20.0 * math.log10(max(abs(x), 1e-12))


def load_mono(path: Path) -> tuple[np.ndarray, int]:
    with wave.open(str(path), "rb") as w:
        ch = w.getnchannels()
        sw = w.getsampwidth()
        rate = w.getframerate()
        n = w.getnframes()
        raw = w.readframes(n)
    if sw != 2:
        raise SystemExit(f"{path}: expected 16-bit PCM, got sampwidth={sw}")
    samples = np.frombuffer(raw, dtype="<i2").astype(np.float64) / 32768.0
    if ch == 1:
        mono = samples
    elif ch == 2:
        mono = 0.5 * (samples[0::2] + samples[1::2])
    else:
        raise SystemExit(f"{path}: unsupported channel count {ch}")
    if rate != TARGET_RATE:
        # Linear resample (all masters are already 48 kHz).
        duration = len(mono) / rate
        n_out = int(round(duration * TARGET_RATE))
        x_old = np.linspace(0.0, 1.0, num=len(mono), endpoint=False)
        x_new = np.linspace(0.0, 1.0, num=n_out, endpoint=False)
        mono = np.interp(x_new, x_old, mono)
        rate = TARGET_RATE
    return mono, rate


def encode_ogg(ogg_path: Path, samples: np.ndarray, rate: int = TARGET_RATE) -> None:
    clipped = np.clip(samples, -1.0, 1.0).astype(np.float32)
    # libsndfile Vorbis quality ~0.5 ≈ mid bitrate (DumpTruck uses libsndfile Vorbis).
    sf.write(str(ogg_path), clipped, rate, format="OGG", subtype="VORBIS")


def fade(samples: np.ndarray, rate: int, fade_in_s: float = 0.0, fade_out_s: float = 0.0) -> np.ndarray:
    out = samples.copy()
    if fade_in_s > 0:
        n = min(len(out), int(round(fade_in_s * rate)))
        if n > 0:
            out[:n] *= np.linspace(0.0, 1.0, n, endpoint=True)
    if fade_out_s > 0:
        n = min(len(out), int(round(fade_out_s * rate)))
        if n > 0:
            out[-n:] *= np.linspace(1.0, 0.0, n, endpoint=True)
    return out


def normalize(samples: np.ndarray, target_rms_db: float) -> np.ndarray:
    rms = math.sqrt(float(np.mean(samples * samples)))
    if rms < 1e-9:
        return samples
    gain = (10 ** (target_rms_db / 20.0)) / rms
    out = samples * gain
    peak = float(np.max(np.abs(out)))
    if peak > PEAK_CEILING:
        out *= PEAK_CEILING / peak
    return out


def slice_s(samples: np.ndarray, rate: int, start_s: float, end_s: float | None = None) -> np.ndarray:
    start = max(0, int(round(start_s * rate)))
    end = len(samples) if end_s is None else min(len(samples), int(round(end_s * rate)))
    return samples[start:end].copy()


def equal_power_loop(samples: np.ndarray, rate: int, crossfade_s: float) -> np.ndarray:
    """Overlap-add equal-power crossfade for a seamless loop."""
    n_xf = int(round(crossfade_s * rate))
    if n_xf < 2 or len(samples) <= n_xf * 2:
        return samples
    body = samples[:-n_xf].copy()
    head = samples[:n_xf]
    tail = samples[-n_xf:]
    t = np.linspace(0.0, 1.0, n_xf, endpoint=True)
    # Equal-power: fade out tail, fade in head at the seam.
    fade_out = np.cos(0.5 * math.pi * t)
    fade_in = np.sin(0.5 * math.pi * t)
    body[-n_xf:] = tail * fade_out + head * fade_in
    return body


def eq_track_clatter(samples: np.ndarray, rate: int) -> np.ndarray:
    """De-mud camera-mic 260-450 Hz hump and lift 600-4000 Hz metallic track clatter."""
    spec = np.fft.rfft(samples)
    freqs = np.fft.rfftfreq(len(samples), 1.0 / rate)
    hp = 1.0 / np.sqrt(1.0 + (160.0 / np.maximum(freqs, 1.0)) ** 4)
    lp = 1.0 / np.sqrt(1.0 + (freqs / 5200.0) ** 4)
    log_f = np.log2(np.maximum(freqs, 1.0))
    dip_db = -11.0 * np.exp(-0.5 * ((log_f - math.log2(340.0)) / 0.45) ** 2)
    lift_db = 9.0 * np.exp(-0.5 * ((log_f - math.log2(1600.0)) / 0.95) ** 2)
    gain = hp * lp * (10.0 ** ((dip_db + lift_db) / 20.0))
    gain[0] = 0.0
    return np.fft.irfft(spec * gain, n=len(samples))


def metrics(samples: np.ndarray) -> tuple[float, float, float]:
    peak = float(np.max(np.abs(samples))) if len(samples) else 0.0
    rms = math.sqrt(float(np.mean(samples * samples))) if len(samples) else 0.0
    return peak, rms, len(samples) / TARGET_RATE


def build_one(
    src_rel: str | None,
    out_name: str,
    *,
    start_s: float = 0.0,
    end_s: float | None = None,
    target_rms_db: float | None = -21.0,
    fade_in_s: float = 0.0,
    fade_out_s: float = 0.0,
    loop_xfade_s: float | None = None,
    silent_s: float | None = None,
    transform=None,
) -> None:
    if silent_s is not None:
        samples = np.zeros(int(round(silent_s * TARGET_RATE)), dtype=np.float64)
        rate = TARGET_RATE
        src_label = "(generated silence)"
    else:
        assert src_rel is not None
        src = AUDIO / src_rel
        samples, rate = load_mono(src)
        samples = slice_s(samples, rate, start_s, end_s)
        src_label = src_rel

    if transform is not None and silent_s is None:
        samples = transform(samples, rate)
    if fade_in_s or fade_out_s:
        samples = fade(samples, rate, fade_in_s, fade_out_s)
    if target_rms_db is not None and silent_s is None:
        samples = normalize(samples, target_rms_db)
    if loop_xfade_s is not None and silent_s is None:
        samples = equal_power_loop(samples, rate, loop_xfade_s)
        # Re-check peak after crossfade.
        peak = float(np.max(np.abs(samples)))
        if peak > PEAK_CEILING:
            samples *= PEAK_CEILING / peak

    peak, rms, dur = metrics(samples)
    out_path = OUT / out_name
    encode_ogg(out_path, samples, rate)

    print(
        f"{out_name:36s}  {dur:5.2f}s  peak={db(peak):6.1f}dB  rms={db(rms):6.1f}dB  <- {src_label}"
    )


def main() -> int:
    if not AUDIO.is_dir():
        print(f"missing audio masters: {AUDIO}", file=sys.stderr)
        return 1
    OUT.mkdir(parents=True, exist_ok=True)

    # Engine
    build_one(
        "engine/diesel_engine_start.wav",
        "crawlerdozer_engine_start.ogg",
        start_s=0.04,
        end_s=2.65,
        target_rms_db=-21.0,
        fade_out_s=0.35,
    )
    build_one(
        "engine/diesel_engine_running_loop.wav",
        "crawlerdozer_engine_loop.ogg",
        start_s=0.25,
        target_rms_db=-21.0,
        loop_xfade_s=0.50,
    )
    build_one(
        "engine/diesel_engine_stop.wav",
        "crawlerdozer_engine_stop.ogg",
        start_s=3.15,
        end_s=5.25,
        target_rms_db=-21.0,
        fade_in_s=0.02,
        fade_out_s=0.15,
    )
    build_one(
        None,
        "crawlerdozer_silent.ogg",
        silent_s=1.0,
        target_rms_db=None,
    )

    # Tracks
    build_one(
        "tracks/track_loop.wav",
        "crawlerdozer_track_loop.ogg",
        target_rms_db=-20.0,
        loop_xfade_s=0.25,
        transform=eq_track_clatter,
    )

    # Blade
    build_one(
        "blade/blade_hydraulic_raise.wav",
        "crawlerdozer_blade_raise.ogg",
        start_s=0.32,
        target_rms_db=-21.0,
        fade_in_s=0.02,
        fade_out_s=0.12,
    )
    build_one(
        "blade/blade_hydraulic_lower.wav",
        "crawlerdozer_blade_lower.ogg",
        start_s=0.26,
        target_rms_db=-21.0,
        fade_in_s=0.02,
        fade_out_s=0.12,
    )
    build_one(
        "blade/dirt_scrape_loop.wav",
        "crawlerdozer_dirt_scrape_loop.ogg",
        target_rms_db=-22.0,
        loop_xfade_s=0.25,
    )

    # Winch
    build_one(
        "winch/winch_reel_loop.wav",
        "crawlerdozer_winch_loop.ogg",
        target_rms_db=-22.0,
        loop_xfade_s=0.25,
    )

    # Trees
    build_one(
        "trees/tree_trunk_creaking.wav",
        "crawlerdozer_tree_creak.ogg",
        start_s=0.95,
        end_s=2.55,
        target_rms_db=-24.0,  # +~8 dB from -31.9; keep crest headroom
        fade_in_s=0.03,
        fade_out_s=0.12,
    )
    build_one(
        "trees/tree_shaking.wav",
        "crawlerdozer_tree_shake.ogg",
        start_s=0.35,
        end_s=4.15,
        target_rms_db=-22.0,
        fade_in_s=0.06,
        fade_out_s=0.25,
    )
    build_one(
        "trees/wood_snapping_01.wav",
        "crawlerdozer_wood_snap_01.ogg",
        start_s=0.12,
        end_s=1.50,
        target_rms_db=-27.5,  # preserve punchy transient; slight mono bump
        fade_in_s=0.005,
        fade_out_s=0.08,
    )
    build_one(
        "trees/wood_snapping_02.wav",
        "crawlerdozer_wood_snap_02.ogg",
        start_s=0.22,
        end_s=1.35,
        target_rms_db=-28.0,
        fade_in_s=0.005,
        fade_out_s=0.08,
    )
    # Tree fall placeholders. Each clip starts 1.2 s before its ground impact
    # (master onsets 1.53 s and 2.38 s) so the hit lands as the tip-over ends
    # (CrawlerDozer.FALL_MS), and ends where the tail drops under -50 dB.
    # The impact transient sets the level: both clips land on the peak ceiling.
    build_one(
        "trees/tree_falling_and_hit_01.wav",
        "crawlerdozer_tree_fall_01.ogg",
        start_s=0.33,
        end_s=3.90,
        target_rms_db=-24.0,
        fade_in_s=0.03,
        fade_out_s=0.50,
    )
    build_one(
        "trees/tree_falling_and_hit_02.wav",
        "crawlerdozer_tree_fall_02.ogg",
        start_s=1.18,
        end_s=4.05,
        target_rms_db=-24.0,
        fade_in_s=0.03,
        fade_out_s=0.50,
    )

    print(f"\nWrote OGGs to {OUT}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
