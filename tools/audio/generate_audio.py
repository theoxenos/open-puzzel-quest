#!/usr/bin/env python3
"""
OATHFALL — original procedural audio generator.

Every sound in assets/audio is synthesized from scratch with NumPy (no samples,
no external sound libraries).  ffmpeg is used only as an encoder/decoder
(Vorbis for music, OGG for the two long stingers; WAV is written directly).

Usage:
    python3 tools/audio/generate_audio.py
    python3 tools/audio/generate_audio.py --only sfx
    python3 tools/audio/generate_audio.py --only music
    python3 tools/audio/generate_audio.py --only title,battle

Design notes
------------
* Music loops are rendered into circular buffers: every event and reverb tail
  wraps around the loop boundary, so the OGG files are truly seamless.
* Static spectral filters and convolution reverbs are done in the frequency
  domain, which keeps the script dependency-light (NumPy only).
* Peaks are normalized to approximately -3 dBFS.  OGG files are re-encoded
  iteratively against the *decoded* peak so Vorbis overshoot is compensated.
* OGG encoding uses +bitexact and a fixed Ogg serial: re-running the script
  reproduces WAV and OGG files byte-for-byte (same NumPy/ffmpeg versions).
"""
from __future__ import annotations

import argparse
import math
import os
import re
import shutil
import subprocess
import sys
import wave
from pathlib import Path

import numpy as np

# --------------------------------------------------------------------------
# Constants / paths
# --------------------------------------------------------------------------
SR = 44100
TARGET_PEAK_DB = -3.0
VORBIS_Q = 6
ROOT = Path(__file__).resolve().parents[2]
AUDIO_DIR = ROOT / "assets" / "audio"
MUSIC_DIR = AUDIO_DIR / "music"
SFX_DIR = AUDIO_DIR / "sfx"


# --------------------------------------------------------------------------
# Small numeric / musical helpers
# --------------------------------------------------------------------------
def midi_to_hz(m):
    return 440.0 * (2.0 ** ((np.asarray(m, dtype=np.float64) - 69.0) / 12.0))


_NOTE_SEMITONES = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}


def note_midi(name: str) -> int:
    m = re.fullmatch(r"([A-Ga-g])([#b]?)(-?\d+)", name.strip())
    if not m:
        raise ValueError(f"Bad note name: {name!r}")
    sem = _NOTE_SEMITONES[m.group(1).upper()]
    if m.group(2) == "#":
        sem += 1
    elif m.group(2) == "b":
        sem -= 1
    return sem + 12 * (int(m.group(3)) + 1)


def nf(name: str) -> float:
    """Note name -> frequency (e.g. 'D3', 'F#4', 'Bb2')."""
    return float(midi_to_hz(note_midi(name)))


def gfreq(value) -> float:
    return nf(value) if isinstance(value, str) else float(value)


def tgrid(dur: float) -> np.ndarray:
    return np.arange(max(1, int(round(dur * SR))), dtype=np.float64) / SR


def next_fast_len(n: int) -> int:
    """Smallest 5-smooth integer >= n (NumPy-only equivalent of scipy.fft.next_fast_len)."""
    n = int(n)
    if n <= 1:
        return 1
    best = 1 << (n - 1).bit_length()
    p5 = 1
    while p5 < best:
        p35 = p5
        while p35 < best:
            m = p35
            while m < n:
                m *= 2
            best = min(best, m)
            p35 *= 3
        p5 *= 5
    return best


def rms(x: np.ndarray) -> float:
    return float(np.sqrt(np.mean(np.square(x))))


def peak_db(x: np.ndarray) -> float:
    return 20.0 * math.log10(max(float(np.max(np.abs(x))), 1e-12))


def cos_ramp_up(n: int) -> np.ndarray:
    if n <= 0:
        return np.zeros(0, dtype=np.float64)
    if n == 1:
        return np.zeros(1, dtype=np.float64)
    return 0.5 - 0.5 * np.cos(np.pi * np.arange(n, dtype=np.float64) / (n - 1))


def cos_ramp_down(n: int) -> np.ndarray:
    if n <= 0:
        return np.zeros(0, dtype=np.float64)
    if n == 1:
        return np.zeros(1, dtype=np.float64)
    return 0.5 + 0.5 * np.cos(np.pi * np.arange(n, dtype=np.float64) / (n - 1))


def ar_env(n: int, attack_samples: int, release_start_sample: int) -> np.ndarray:
    """Cosine attack, sustain, cosine release. End values are exactly 0."""
    env = np.ones(max(1, n), dtype=np.float64)
    a = int(min(max(attack_samples, 0), n))
    if a > 1:
        env[:a] = cos_ramp_up(a)
    elif a == 1:
        env[0] = 0.0
    r0 = int(np.clip(release_start_sample, 0, n))
    nr = n - r0
    if nr > 1:
        env[r0:] *= cos_ramp_down(nr)
    elif nr == 1:
        env[r0] = 0.0
    return env


def norm_peak_linear(x: np.ndarray, peak: float = 1.0) -> np.ndarray:
    m = float(np.max(np.abs(x))) if x.size else 0.0
    if m < 1e-12:
        return x
    return x * (peak / m)


def normalize_peak_db(x: np.ndarray, db: float = TARGET_PEAK_DB) -> np.ndarray:
    return norm_peak_linear(x, 10.0 ** (db / 20.0))


def fade_out_inplace(x: np.ndarray, seconds: float) -> None:
    n = x.shape[0]
    r = int(min(n, round(seconds * SR)))
    if r > 1:
        x[n - r:] *= cos_ramp_down(r)[:, None] if x.ndim == 2 else cos_ramp_down(r)
    elif r == 1:
        x[-1:] = 0.0


def fade_in_inplace(x: np.ndarray, seconds: float) -> None:
    n = x.shape[0]
    a = int(min(n, round(seconds * SR)))
    if a > 1:
        x[:a] *= cos_ramp_up(a)[:, None] if x.ndim == 2 else cos_ramp_up(a)
    elif a == 1:
        x[:1] = 0.0


def pan_mono(x: np.ndarray, pan: float = 0.0) -> np.ndarray:
    """Equal-power pan. Returns (n, 2)."""
    angle = (float(np.clip(pan, -1.0, 1.0)) + 1.0) * (math.pi / 4.0)
    return np.stack((x * math.cos(angle), x * math.sin(angle)), axis=1)


def to_stereo(x: np.ndarray, pan: float = 0.0) -> np.ndarray:
    if x.ndim == 1:
        return pan_mono(x, pan)
    if pan == 0.0:
        return x
    out = x.copy()
    if pan > 0.0:
        out[:, 0] *= max(0.0, 1.0 - pan)
    else:
        out[:, 1] *= max(0.0, 1.0 + pan)
    return out


# --------------------------------------------------------------------------
# Spectral filters (zero-phase FFT Butterworth-style responses)
# --------------------------------------------------------------------------
def H_lowpass(f, fc, order=2.0):
    return 1.0 / np.sqrt(1.0 + (f / max(float(fc), 1e-6)) ** (2.0 * order))


def H_highpass(f, fc, order=2.0):
    f = np.asarray(f, dtype=np.float64)
    out = np.zeros_like(f)
    m = f > 0.0
    out[m] = 1.0 / np.sqrt(1.0 + (float(fc) / f[m]) ** (2.0 * order))
    return out


def H_bandpass(f, lo, hi, order=2.0):
    return H_highpass(f, lo, order) * H_lowpass(f, hi, order)


def H_tone(f, high_db=3.5, lowmid_db=-1.5, high_fc=1700.0, lowmid_fc=290.0, lowmid_width=0.8,
           mid_db=0.0, mid_fc=2200.0, mid_width=0.75):
    """Gentle mastering tilt: broad low-mid dip, optional presence bell, smooth high shelf."""
    f = np.asarray(f, dtype=np.float64)
    fuel = np.maximum(f, 1.0)
    shelf = (f * f) / (f * f + high_fc * high_fc)
    bell = np.exp(-0.5 * (np.log(fuel / lowmid_fc) / lowmid_width) ** 2)
    db = high_db * shelf + lowmid_db * bell
    if mid_db:
        db = db + mid_db * np.exp(-0.5 * (np.log2(fuel / mid_fc) / mid_width) ** 2)
    return 10.0 ** (db / 20.0)


def H_body(f, peaks=(), lp_fc=6000.0, hp_fc=35.0, lp_order=2.0):
    H = H_highpass(f, hp_fc, 2.0) * H_lowpass(f, lp_fc, lp_order)
    if peaks:
        shape = np.ones_like(f)
        for fc, gain, bw in peaks:
            shape += gain / (1.0 + ((f - fc) / bw) ** 2)
        H = H * shape
    return H


def fft_filter(x, Hfunc, circular=False, pad_seconds=0.12):
    """Apply a zero-phase spectral filter Hfunc(f)."""
    x = np.asarray(x, dtype=np.float64)
    n0 = x.shape[0]
    if circular:
        n = n0
        xp = x
    else:
        n = next_fast_len(n0 + max(8, int(round(pad_seconds * SR))))
        shape = (n,) + x.shape[1:]
        xp = np.zeros(shape, dtype=np.float64)
        xp[:n0] = x
    f = np.fft.rfftfreq(n, 1.0 / SR)
    H = np.asarray(Hfunc(f), dtype=np.float64)
    X = np.fft.rfft(xp, axis=0)
    if xp.ndim == 2:
        X *= H[:, None]
    else:
        X *= H
    y = np.fft.irfft(X, n=n, axis=0)[:n0]
    return y


def fft_convolve_linear(x, h, out_len):
    x = np.asarray(x, dtype=np.float64)
    h = np.asarray(h, dtype=np.float64)
    m = len(x) + len(h) - 1
    nfft = next_fast_len(m)
    X = np.fft.rfft(x, n=nfft)
    H = np.fft.rfft(h, n=nfft)
    y = np.fft.irfft(X * H, n=nfft)
    out = np.zeros(out_len, dtype=np.float64)
    k = min(out_len, m)
    out[:k] = y[:k]
    return out


def fft_convolve_circular(x, h):
    n = len(x)
    if len(h) > n:
        # fold long IR back into the loop
        hf = np.zeros(n, dtype=np.float64)
        for i in range(0, len(h), n):
            seg = h[i:i + n]
            hf[:len(seg)] += seg
        h = hf
    H = np.fft.rfft(h, n=n)
    return np.fft.irfft(np.fft.rfft(x, n=n) * H, n=n)


def band_noise(n, rng, lo, hi, order=2.0, stereo=False, linear=True, normalize=True):
    shape = (n, 2) if stereo else (n,)
    x = rng.standard_normal(shape)
    y = fft_filter(x, lambda f: H_bandpass(f, lo, hi, order), circular=not linear, pad_seconds=0.06)
    if normalize:
        y = y / max(rms(y), 1e-12)
    return y


def noise_burst(dur, rng, lo, hi, attack=0.002, decay=0.05, order=2.0):
    """Peak-normalized band-limited noise burst (mono)."""
    n = max(8, int(round(dur * SR)))
    t = np.arange(n, dtype=np.float64) / SR
    nz = band_noise(n, rng, lo, hi, order=order, linear=True)
    env = (1.0 - np.exp(-t / max(attack, 1e-4))) * np.exp(-t / max(decay, 1e-4))
    nr = min(n, int(0.012 * SR))
    env[n - nr:] *= cos_ramp_down(nr)
    return norm_peak_linear(nz * env)


# --------------------------------------------------------------------------
# Oscillators, envelopes, reverb impulse responses
# --------------------------------------------------------------------------
def saw_blep(phase, dt):
    """Band-limited (PolyBLEP) naive sawtooth. phase in cycles, dt = f/SR."""
    ph = phase - np.floor(phase)
    y = 2.0 * ph - 1.0
    dt = np.broadcast_to(np.asarray(dt, dtype=np.float64), ph.shape)
    m = ph < dt
    if np.any(m):
        t = ph[m] / dt[m]
        y[m] -= 2.0 * t - t * t - 1.0
    m2 = ph > 1.0 - dt
    if np.any(m2):
        t = (ph[m2] - 1.0) / dt[m2]
        y[m2] -= t * t + 2.0 * t + 1.0
    return y


def saw_osc(freq, n, phase0=0.0):
    """Sawtooth oscillator with scalar or per-sample frequency (Hz)."""
    if np.ndim(freq) == 0:
        dt = float(freq) / SR
        ph = (phase0 + dt * np.arange(n, dtype=np.float64)) % 1.0
        return saw_blep(ph, np.full(n, dt))
    f = np.asarray(freq, dtype=np.float64)
    dt = f / SR
    ph = (phase0 + np.cumsum(dt)) % 1.0
    return saw_blep(ph, dt)


def saw_fast_osc(freq, n, phase0=0.0):
    """Lightweight naive saw for low-passed pads/choir. freq scalar or per-sample."""
    if np.ndim(freq) == 0:
        ph = phase0 + (float(freq) / SR) * np.arange(n, dtype=np.float64)
    else:
        ph = phase0 + np.cumsum(np.asarray(freq, dtype=np.float64) / SR)
    return 2.0 * (ph - np.floor(ph)) - 1.0


def make_ir(seed, rt60=2.8, predelay=0.025, bright=4200.0, low_cut=110.0, tail_factor=1.15):
    """Synthetic stereo hall impulse response made of shaped decaying noise."""
    rng = np.random.default_rng(seed)
    pre = int(round(predelay * SR))
    n = int(round(rt60 * tail_factor * SR))
    t = np.arange(n, dtype=np.float64) / SR
    env = 10.0 ** (-3.0 * t / rt60)
    out = np.zeros((pre + n, 2), dtype=np.float64)
    f = np.fft.rfftfreq(n, 1.0 / SR)
    lo_resp = H_lowpass(f, bright, 1.15) * H_highpass(f, low_cut, 2.0)
    hi_resp = H_highpass(f, bright * 0.55, 1.15) * H_lowpass(f, bright * 2.3, 1.5)
    build = 1.0 - np.exp(-t / 0.018)
    for ch in range(2):
        noise = rng.standard_normal(n)
        spec = np.fft.rfft(noise)
        lo = np.fft.irfft(spec * lo_resp, n=n)
        hi = np.fft.irfft(spec * hi_resp, n=n)
        lo /= max(float(np.std(lo)), 1e-12)
        hi /= max(float(np.std(hi)), 1e-12)
        sig = (lo * env + 0.5 * hi * (env ** 1.65)) * build
        sig[-int(0.08 * SR):] *= cos_ramp_down(int(0.08 * SR))
        out[pre:, ch] = sig
        e = math.sqrt(float(np.sum(out[:, ch] ** 2)))
        out[:, ch] /= max(e, 1e-12)
    return out


# Lazily-created shared impulse responses
_IR_CACHE = {}


def get_ir(name):
    if name in _IR_CACHE:
        return _IR_CACHE[name]
    if name == "room":
        ir = make_ir(101, rt60=0.55, predelay=0.006, bright=3600, low_cut=160)
    elif name == "chamber":
        ir = make_ir(102, rt60=1.25, predelay=0.012, bright=3800, low_cut=130)
    elif name == "hall":
        ir = make_ir(103, rt60=1.85, predelay=0.018, bright=4300, low_cut=120)
    elif name == "hall_big":
        ir = make_ir(104, rt60=2.4, predelay=0.024, bright=3900, low_cut=110)
    elif name == "dark":
        ir = make_ir(105, rt60=2.1, predelay=0.022, bright=2400, low_cut=90)
    elif name == "crypt":
        ir = make_ir(106, rt60=2.8, predelay=0.03, bright=1900, low_cut=80)
    else:
        raise KeyError(name)
    _IR_CACHE[name] = ir
    return ir


# --------------------------------------------------------------------------
# One-shot mixer (SFX / stingers)
# --------------------------------------------------------------------------
class ShotMix:
    def __init__(self, duration, ir=None, wet=0.0):
        self.n = int(round(duration * SR))
        self.duration = self.n / SR
        self.dry = np.zeros((self.n, 2), dtype=np.float64)
        self.ir = ir
        self.wet = float(wet)
        self.send = np.zeros((self.n, 2), dtype=np.float64) if ir is not None else None

    def add(self, sig, t, gain=1.0, pan=0.0, send=0.0):
        st = to_stereo(np.asarray(sig, dtype=np.float64), pan)
        start = int(round(t * SR))
        if start >= self.n or start + len(st) <= 0:
            return
        s0 = max(0, -start)
        d0 = max(0, start)
        m = min(len(st) - s0, self.n - d0)
        if m <= 0:
            return
        block = st[s0:s0 + m] * gain
        self.dry[d0:d0 + m] += block
        if self.send is not None and send > 0.0:
            self.send[d0:d0 + m] += block * send

    def finalize(self, fade_seconds=0.03, fade_out=None, fade_in_seconds=0.0005, hp=28.0, lp=16000.0,
                 peak=TARGET_PEAK_DB, master_drive=None, tone_high_db=0.0, tone_lowmid_db=0.0,
                 tone_high_fc=1600.0, tone_lowmid_fc=280.0):
        if fade_out is not None:
            fade_seconds = fade_out
        mix = self.dry.copy()
        if self.send is not None and self.wet > 0.0:
            for ch in range(2):
                mix[:, ch] += self.wet * fft_convolve_linear(self.send[:, ch], self.ir[:, ch], self.n)
        if hp is not None or lp is not None or tone_high_db or tone_lowmid_db:
            def H(f):
                h = np.ones_like(f)
                if hp is not None:
                    h = h * H_highpass(f, hp, 2.0)
                if lp is not None:
                    h = h * H_lowpass(f, lp, 2.0)
                if tone_high_db or tone_lowmid_db:
                    h = h * H_tone(f, high_db=tone_high_db, lowmid_db=tone_lowmid_db,
                                   high_fc=tone_high_fc, lowmid_fc=tone_lowmid_fc)
                return h
            mix = fft_filter(mix, H, pad_seconds=0.03)
        if fade_in_seconds > 0:
            fade_in_inplace(mix, fade_in_seconds)
        if fade_seconds > 0:
            fade_out_inplace(mix, fade_seconds)
        if master_drive is not None:
            mix = np.tanh(mix / max(float(np.max(np.abs(mix))), 1e-9) * master_drive) / math.tanh(master_drive)
        return normalize_peak_db(mix, peak)


# --------------------------------------------------------------------------
# Instruments
# --------------------------------------------------------------------------
def pluck(freq, dur=2.0, kind="lute", vel=0.8, bright=0.6, seed=0, pan=0.0):
    """Modal plucked string: warm medieval lute or longer-ringing harp."""
    rng = np.random.default_rng(seed)
    n = max(128, int(round(dur * SR)))
    t = np.arange(n, dtype=np.float64) / SR
    if kind == "lute":
        courses, detune = 2, 0.0017
        tau_base = 0.74 * (220.0 / freq) ** 0.28
        pos, kmax, inharm, damp = 0.215, 18, 0.00012, 0.24
        noise_g = 0.10
        peaks = [(180, 0.75, 65), (310, 0.50, 85), (570, 0.38, 130), (940, 0.22, 180)]
        lp_fc = 5200.0 + 2600.0 * bright
        hp_fc, base_tilt, tilt = 85.0, 0.11, 0.33
    elif kind == "harp":
        courses, detune = 1, 0.0
        tau_base = 1.25 * (220.0 / freq) ** 0.30
        pos, kmax, inharm, damp = 0.29, 20, 0.00005, 0.13
        noise_g = 0.06
        peaks = [(210, 0.60, 95), (480, 0.40, 150), (980, 0.22, 220)]
        lp_fc = 6200.0 + 3000.0 * bright
        hp_fc, base_tilt, tilt = 95.0, 0.05, 0.30
    else:
        raise ValueError(kind)

    sig = np.zeros((n, 2), dtype=np.float64)
    for c in range(courses):
        f = freq * (1.0 + detune * c) * (1.0 + rng.uniform(-0.0004, 0.0004))
        s = np.zeros(n, dtype=np.float64)
        K = min(kmax, int(0.45 * SR / f))
        for k in range(1, K + 1):
            fk = k * f * math.sqrt(1.0 + inharm * k * k)
            if fk > 0.45 * SR:
                break
            amp = abs(math.sin(math.pi * k * pos)) / (k ** 0.9)
            amp *= math.exp(-k * (base_tilt + tilt * (1.0 - bright)))
            if k > 8 and amp < 0.0012:
                break
            tau = max(0.012, tau_base / (1.0 + damp * ((k - 1) ** 1.15)))
            s += amp * np.sin(2.0 * math.pi * fk * t) * np.exp(-t / tau)
        s = norm_peak_linear(s)
        nn = min(n, int(0.035 * SR))
        tn = np.arange(nn, dtype=np.float64) / SR
        nz = rng.standard_normal(nn) * np.exp(-tn / 0.005)
        nz = fft_filter(nz, lambda ff: H_bandpass(ff, 700.0, 5200.0, 2.0), pad_seconds=0.02)
        nz = norm_peak_linear(nz)
        s[:nn] += noise_g * nz
        na = max(2, int(0.0018 * SR))
        s[:na] *= cos_ramp_up(na)
        if courses == 2:
            pp = float(np.clip(pan + (-0.10 if c == 0 else 0.10), -1.0, 1.0))
            cg = 0.62 if c == 0 else 0.56
        else:
            pp, cg = pan, 1.0
        sig += cg * pan_mono(s, pp)
    sig = fft_filter(sig, lambda ff: H_body(ff, peaks, lp_fc, hp_fc, 2.0), pad_seconds=0.1)
    fade_out_inplace(sig, min(0.035, 0.15 * dur))
    return norm_peak_linear(sig, vel)


def bowed(freq, dur, kind="cello", vel=0.8, bright=0.5, attack=0.18, release=0.4,
          vibrato=0.004, voices=3, width=0.42, seed=0, pan=0.0, noise_g=0.035):
    """Ensemble bowed string note (soft saw ensemble, body EQ, bow rosin)."""
    rng = np.random.default_rng(seed)
    total = float(dur) + float(release)
    n = max(128, int(round(total * SR)))
    t = np.arange(n, dtype=np.float64) / SR
    env = ar_env(n, int(round(attack * SR)), int(round(dur * SR)))
    sig = np.zeros((n, 2), dtype=np.float64)
    for v in range(voices):
        det = 2.0 ** (rng.uniform(-5.0, 5.0) / 1200.0)
        rate = 4.5 + rng.uniform(0.0, 1.1)
        vd = vibrato * rng.uniform(0.6, 1.0)
        v_env = 1.0 - np.exp(-t / 0.16)
        f_t = freq * det * (1.0 + vd * v_env * np.sin(2.0 * math.pi * rate * t + rng.uniform(0.0, 2.0 * math.pi)))
        f_t *= 1.0 - 0.006 * np.exp(-t / 0.025)
        s = saw_fast_osc(f_t, n, phase0=rng.uniform(0.0, 1.0))
        s *= 1.0 + 0.045 * np.sin(2.0 * math.pi * rng.uniform(0.22, 0.6) * t + rng.uniform(0.0, 2.0 * math.pi))
        if voices > 1:
            pp = float(np.clip(pan + width * ((v / (voices - 1)) * 2.0 - 1.0), -1.0, 1.0))
        else:
            pp = pan
        sig += pan_mono(s, pp) / voices
    sig /= max(rms(sig), 1e-12)
    nz = band_noise(n, rng, 1200.0, 4600.0, order=2.0, linear=True)
    sig += noise_g * pan_mono(nz, pan)
    sig *= env[:, None]
    if kind == "viola":
        fc = 950.0 + 2800.0 * bright
        peaks = [(210, 0.50, 70), (360, 0.45, 90), (700, 0.25, 160), (1300, 0.12, 250)]
    else:  # cello / low strings
        fc = 760.0 + 2500.0 * bright
        peaks = [(170, 0.55, 65), (275, 0.45, 85), (520, 0.28, 140), (1050, 0.12, 230)]
    sig = fft_filter(sig, lambda ff: H_body(ff, peaks, fc, 42.0, 2.0), pad_seconds=0.08)
    return norm_peak_linear(sig, vel)


def spiccato(freq, dur=0.17, vel=0.8, bright=0.5, seed=0, pan=0.0):
    """Short, biting bowed-string stroke for low ostinati."""
    rng = np.random.default_rng(seed)
    n = max(128, int(round(dur * SR)))
    t = np.arange(n, dtype=np.float64) / SR
    sig = np.zeros((n, 2), dtype=np.float64)
    for v in range(2):
        det = 2.0 ** (rng.uniform(-3.0, 3.0) / 1200.0)
        f_t = freq * det * (1.0 + 0.014 * np.exp(-t / 0.012))
        s = saw_osc(f_t, n, phase0=rng.uniform(0.0, 1.0))
        sig += pan_mono(s, float(np.clip(pan + (-0.12 if v == 0 else 0.12), -1.0, 1.0))) / 2.0
    sig /= max(rms(sig), 1e-12)
    env = (1.0 - np.exp(-t / 0.004)) * np.exp(-t / 0.060)
    env *= ar_env(n, int(0.004 * SR), max(1, n - int(0.05 * SR)))
    # The final ar_env gives a clean endpoint; combine with exponential bow ring.
    az = band_noise(n, rng, 900.0, 4200.0, order=2.0, linear=True)
    sig += 0.035 * pan_mono(az, pan)
    sig *= env[:, None]
    fc = 620.0 + 2300.0 * bright
    peaks = [(165, 0.45, 65), (280, 0.4, 90), (540, 0.22, 150)]
    sig = fft_filter(sig, lambda ff: H_body(ff, peaks, fc, 45.0, 2.0), pad_seconds=0.06)
    return norm_peak_linear(sig, vel)


def warm_pad(freq, dur, vel=0.5, attack=0.7, release=1.1, bright=0.3, seed=0,
             voices=3, width=0.5, pan=0.0, sub=0.32):
    """Warm detuned saw pad with sub reinforcement, low-passed and gentle."""
    rng = np.random.default_rng(seed)
    total = float(dur) + float(release)
    n = max(128, int(round(total * SR)))
    t = np.arange(n, dtype=np.float64) / SR
    env = ar_env(n, int(round(attack * SR)), int(round(dur * SR)))
    sig = np.zeros((n, 2), dtype=np.float64)
    for v in range(voices):
        det = 2.0 ** (rng.uniform(-5.0, 5.0) / 1200.0)
        rate = rng.uniform(0.12, 0.34)
        depth = rng.uniform(0.0015, 0.003)
        f_t = freq * det * (1.0 + depth * np.sin(2.0 * math.pi * rate * t + rng.uniform(0.0, 2.0 * math.pi)))
        s = saw_fast_osc(f_t, n, phase0=rng.uniform(0.0, 1.0))
        s *= 1.0 + 0.055 * np.sin(2.0 * math.pi * rng.uniform(0.08, 0.2) * t + rng.uniform(0.0, 2.0 * math.pi))
        if voices > 1:
            pp = float(np.clip(pan + width * ((v / (voices - 1)) * 2.0 - 1.0), -1.0, 1.0))
        else:
            pp = pan
        sig += pan_mono(s, pp) / voices
    sub_sig = np.sin(2.0 * math.pi * freq * t + rng.uniform(0.0, 2.0 * math.pi)) * sub
    sig[:, 0] += sub_sig
    sig[:, 1] += sub_sig
    sig *= env[:, None]
    cutoff = 390.0 + 1300.0 * bright
    sig = fft_filter(
        sig,
        lambda ff: H_lowpass(ff, cutoff, 2.0) * H_highpass(ff, 32.0, 2.0)
        * (1.0 + 0.35 / (1.0 + ((ff - 230.0) / 120.0) ** 2)),
        pad_seconds=0.08,
    )
    fade_out_inplace(sig, min(0.05, 0.2 * max(release, 0.05)))
    return norm_peak_linear(sig, vel)


VOWELS = {
    "oh": [(430.0, 1.00, 120.0), (820.0, 0.50, 150.0), (2300.0, 0.10, 320.0)],
    "ah": [(650.0, 1.00, 140.0), (1080.0, 0.55, 170.0), (2500.0, 0.18, 300.0), (3300.0, 0.08, 350.0)],
    "oo": [(330.0, 1.00, 90.0), (700.0, 0.35, 130.0), (2200.0, 0.05, 300.0)],
    "dark": [(400.0, 1.00, 130.0), (720.0, 0.45, 150.0), (2100.0, 0.08, 350.0)],
}


def choir_note(freq, dur, vel=0.45, vowel="oh", attack=1.0, release=1.8, seed=0,
               voices=5, width=0.72, pan=0.0, bright=0.5):
    """Distant wordless choir pad note: detuned saw ensemble through vowel formants."""
    rng = np.random.default_rng(seed)
    total = float(dur) + float(release)
    n = max(256, int(round(total * SR)))
    t = np.arange(n, dtype=np.float64) / SR
    env = ar_env(n, int(round(attack * SR)), int(round(dur * SR)))
    sig = np.zeros((n, 2), dtype=np.float64)
    for v in range(voices):
        det = 2.0 ** (rng.uniform(-9.0, 9.0) / 1200.0 + (v - (voices - 1) / 2.0) * 0.0015)
        rate = rng.uniform(4.2, 5.4)
        vd = rng.uniform(0.004, 0.007)
        drift_rate = rng.uniform(0.18, 0.55)
        f_t = freq * det * (1.0 + vd * np.sin(2.0 * math.pi * rate * t + rng.uniform(0.0, 2.0 * math.pi))
                            + 0.0025 * np.sin(2.0 * math.pi * drift_rate * t + rng.uniform(0.0, 2.0 * math.pi)))
        s = saw_fast_osc(f_t, n, phase0=rng.uniform(0.0, 1.0))
        s *= 1.0 + 0.07 * np.sin(2.0 * math.pi * rng.uniform(0.15, 0.45) * t + rng.uniform(0.0, 2.0 * math.pi))
        if voices > 1:
            pp = float(np.clip(pan + width * ((v / (voices - 1)) * 2.0 - 1.0), -1.0, 1.0))
        else:
            pp = pan
        sig += pan_mono(s, pp) / voices
    sig /= max(rms(sig), 1e-12)
    nz = band_noise(n, rng, 350.0, 4500.0, order=1.5, stereo=True, linear=True)
    sig += 0.052 * nz
    sig *= env[:, None]
    peaks = VOWELS[vowel]
    cutoff = 2500.0 + 2400.0 * bright

    def H(ff):
        fshape = np.full_like(ff, 0.025)
        for fc, gain, bw in peaks:
            fshape += gain / (1.0 + ((ff - fc) / bw) ** 2)
        return H_highpass(ff, 70.0, 1.5) * H_lowpass(ff, cutoff, 2.0) * fshape

    sig = fft_filter(sig, H, pad_seconds=0.12)
    fade_out_inplace(sig, min(0.08, 0.25 * max(release, 0.05)))
    return norm_peak_linear(sig, vel)


BELL_SPECS = {
    "church": {
        "ratios": [0.5, 1.0, 1.183, 1.506, 2.0, 2.514, 2.662, 3.011, 4.166, 5.433, 6.796, 8.215],
        "amps": [0.55, 1.0, 0.43, 0.34, 0.52, 0.23, 0.17, 0.14, 0.09, 0.06, 0.04, 0.028],
        "taus": [2.0, 1.45, 1.1, 0.95, 0.82, 0.58, 0.52, 0.46, 0.34, 0.27, 0.21, 0.17],
    },
    "toll": {
        "ratios": [0.5, 1.0, 1.183, 1.506, 2.0, 2.4, 3.0, 4.0, 5.33, 6.8, 8.5],
        "amps": [0.25, 1.0, 0.45, 0.30, 0.60, 0.36, 0.40, 0.34, 0.26, 0.17, 0.10],
        "taus": [1.5, 1.4, 1.05, 0.85, 0.85, 0.75, 0.70, 0.62, 0.52, 0.42, 0.32],
    },
    "gong": {
        "ratios": [0.5, 1.0, 1.47, 2.0, 2.52, 3.0, 3.55, 4.2, 5.1, 6.2, 7.6],
        "amps": [0.50, 0.80, 0.50, 0.45, 0.34, 0.30, 0.22, 0.18, 0.12, 0.08, 0.05],
        "taus": [1.8, 1.5, 1.2, 1.0, 0.85, 0.72, 0.60, 0.50, 0.40, 0.32, 0.25],
    },
    "chime": {
        "ratios": [1.0, 2.0, 2.76, 4.02, 5.4, 6.8, 8.9],
        "amps": [1.0, 0.45, 0.34, 0.24, 0.17, 0.11, 0.07],
        "taus": [1.5, 1.1, 0.86, 0.68, 0.52, 0.42, 0.33],
    },
}


def bell(freq, dur=5.0, kind="church", vel=0.7, bright=0.45, seed=0, pan=0.0,
         cutoff=None, beating=0.0010, strike=0.07):
    """Inharmonic struck bell / chime / gong."""
    rng = np.random.default_rng(seed)
    spec = BELL_SPECS[kind]
    n = max(256, int(round(dur * SR)))
    t = np.arange(n, dtype=np.float64) / SR
    base_tau = (dur / 5.5) * (220.0 / freq) ** 0.25
    sig = np.zeros(n, dtype=np.float64)
    for r, a, tm in zip(spec["ratios"], spec["amps"], spec["taus"]):
        fk = freq * r
        if fk > 0.45 * SR:
            continue
        tau = max(0.015, base_tau * tm)
        bt = beating * rng.uniform(0.55, 1.45) * (0.8 + 0.4 * min(r, 4.0))
        sig += a * 0.5 * (np.sin(2.0 * math.pi * fk * (1.0 + bt) * t)
                          + np.sin(2.0 * math.pi * fk * (1.0 - bt) * t + 0.2)) * np.exp(-t / tau)
    sig = norm_peak_linear(sig)
    if strike > 0:
        nn = min(n, int(0.035 * SR))
        tn = np.arange(nn, dtype=np.float64) / SR
        nz = rng.standard_normal(nn) * np.exp(-tn / 0.008)
        nz = fft_filter(nz, lambda ff: H_bandpass(ff, 250.0, 2800.0, 2.0), pad_seconds=0.02)
        sig[:nn] += strike * norm_peak_linear(nz)
    if cutoff is None:
        cutoff = 1700.0 + 6500.0 * bright
    sig = fft_filter(sig, lambda ff: H_lowpass(ff, cutoff, 2.0) * H_highpass(ff, 35.0, 2.0), pad_seconds=0.1)
    na = max(2, int(0.0015 * SR))
    sig[:na] *= cos_ramp_up(na)
    fade_out_inplace(sig, min(0.25, 0.15 * dur))
    return pan_mono(norm_peak_linear(sig, vel), pan)


MEMBRANE_RATIOS = [1.0, 1.593, 2.136, 2.296, 2.653, 2.918, 3.156, 3.501]


def synth_drum(f0, dur, vel=0.7, seed=0, pan=0.0, pitch_drop=0.25, bend_tau=0.016, tau=0.12,
               gains=(1.0, 0.36, 0.22, 0.15, 0.09, 0.06), taus=(1.0, 0.62, 0.52, 0.45, 0.38, 0.32),
               noise_lo=180.0, noise_hi=1800.0, noise_g=0.25, noise_tau=0.022, noise_attack=0.0,
               drive=1.0, attack=0.002, click=0.0, lp_fc=None, hp_fc=30.0, tonal=1.0):
    """Modal membrane drum with pitch bend, noise skin, saturation and EQ."""
    rng = np.random.default_rng(seed)
    n = max(256, int(round(dur * SR)))
    t = np.arange(n, dtype=np.float64) / SR
    phase = 2.0 * math.pi * f0 * (t + pitch_drop * bend_tau * (1.0 - np.exp(-t / bend_tau)))
    sig = np.zeros(n, dtype=np.float64)
    for i, (gm, tm) in enumerate(zip(gains, taus)):
        r = MEMBRANE_RATIOS[i % len(MEMBRANE_RATIOS)]
        if f0 * r > 0.45 * SR:
            continue
        sig += gm * np.sin(r * phase) * np.exp(-t / (tau * tm))
    sig *= 1.0 - np.exp(-t / max(attack, 1e-4))
    sig = norm_peak_linear(sig) * tonal
    if noise_g > 0:
        nz = rng.standard_normal(n)
        if noise_attack > 0:
            nz *= 1.0 - np.exp(-t / noise_attack)
        nz *= np.exp(-t / max(noise_tau, 1e-4))
        nz = fft_filter(nz, lambda ff: H_bandpass(ff, noise_lo, noise_hi, 2.0), pad_seconds=0.04)
        sig += noise_g * norm_peak_linear(nz)
    if click > 0:
        nn = min(n, int(0.012 * SR))
        tn = np.arange(nn, dtype=np.float64) / SR
        ck = rng.standard_normal(nn) * np.exp(-tn / 0.0015)
        ck = fft_filter(ck, lambda ff: H_bandpass(ff, 900.0, 6000.0, 2.0), pad_seconds=0.01)
        sig[:nn] += click * norm_peak_linear(ck)
    sig = norm_peak_linear(sig)
    if drive != 1.0:
        sig = np.tanh(sig * drive) / math.tanh(drive)
    if lp_fc is not None or hp_fc is not None:
        sig = fft_filter(
            sig,
            lambda ff: H_highpass(ff, hp_fc, 2.0) * (H_lowpass(ff, lp_fc, 2.0) if lp_fc else 1.0),
            pad_seconds=0.04,
        )
    fade_out_inplace(sig, min(0.025, 0.15 * dur))
    return pan_mono(norm_peak_linear(sig, vel), pan)


def frame_drum(vel=0.5, center=True, seed=0, pan=0.0, f0=None, dur=None):
    """Soft hand-played frame drum: 'dum' (center) or 'tek' (edge)."""
    if center:
        return synth_drum(f0 or 94.0, dur or 0.50, vel=vel, seed=seed, pan=pan, pitch_drop=0.22,
                          bend_tau=0.015, tau=0.115, gains=(1.0, 0.34, 0.20, 0.13, 0.08, 0.05),
                          noise_lo=160.0, noise_hi=1600.0, noise_g=0.20, noise_tau=0.020, drive=1.0,
                          attack=0.004, click=0.0, lp_fc=3200.0, hp_fc=48.0)
    return synth_drum(f0 or 196.0, dur or 0.28, vel=vel, seed=seed, pan=pan, pitch_drop=0.10,
                      bend_tau=0.010, tau=0.050, gains=(1.0, 0.50, 0.32, 0.22, 0.15, 0.10),
                      noise_lo=900.0, noise_hi=4300.0, noise_g=0.55, noise_tau=0.018, drive=1.0,
                      attack=0.0015, click=0.14, lp_fc=6800.0, hp_fc=170.0)


def war_drum(vel=0.7, style="battle", seed=0, pan=0.0, f0=None):
    """Deep frame/war drums for combat, boss, and title heartbeat."""
    if style == "battle":
        return synth_drum(f0 or 58.0, 1.10, vel=vel, seed=seed, pan=pan, pitch_drop=0.52, bend_tau=0.022,
                          tau=0.30, gains=(1.0, 0.42, 0.28, 0.20, 0.13, 0.08),
                          taus=(1.0, 0.58, 0.46, 0.40, 0.33, 0.28), noise_lo=80.0, noise_hi=1200.0,
                          noise_g=0.34, noise_tau=0.030, noise_attack=0.002, drive=1.7, attack=0.0025,
                          click=0.22, lp_fc=2300.0, hp_fc=30.0)
    if style == "boss":
        return synth_drum(f0 or 45.0, 1.35, vel=vel, seed=seed, pan=pan, pitch_drop=0.85, bend_tau=0.030,
                          tau=0.43, gains=(1.0, 0.46, 0.30, 0.22, 0.15, 0.10),
                          taus=(1.0, 0.60, 0.50, 0.43, 0.36, 0.30), noise_lo=55.0, noise_hi=900.0,
                          noise_g=0.38, noise_tau=0.038, noise_attack=0.002, drive=2.2, attack=0.003,
                          click=0.28, lp_fc=1650.0, hp_fc=26.0)
    if style == "taiko":
        return synth_drum(f0 or 82.0, 0.56, vel=vel, seed=seed, pan=pan, pitch_drop=0.38, bend_tau=0.016,
                          tau=0.16, gains=(1.0, 0.42, 0.26, 0.18, 0.11, 0.07),
                          taus=(1.0, 0.60, 0.50, 0.42, 0.35, 0.30), noise_lo=110.0, noise_hi=1500.0,
                          noise_g=0.32, noise_tau=0.024, noise_attack=0.0015, drive=1.5, attack=0.002,
                          click=0.2, lp_fc=2600.0, hp_fc=42.0)
    if style == "title":
        return synth_drum(f0 or 52.0, 1.5, vel=vel, seed=seed, pan=pan, pitch_drop=0.42, bend_tau=0.030,
                          tau=0.44, gains=(1.0, 0.34, 0.20, 0.13, 0.08, 0.05),
                          taus=(1.0, 0.60, 0.50, 0.42, 0.35, 0.30), noise_lo=60.0, noise_hi=750.0,
                          noise_g=0.14, noise_tau=0.040, noise_attack=0.003, drive=1.25, attack=0.004,
                          click=0.10, lp_fc=1000.0, hp_fc=28.0)
    raise ValueError(style)


def timpani(freq, dur=1.4, vel=0.7, seed=0, pan=0.0):
    """Tuned kettle drum (approx. harmonic membrane modes, soft mallet noise)."""
    return synth_drum(freq, dur, vel=vel, seed=seed, pan=pan, pitch_drop=0.055, bend_tau=0.04, tau=dur * 0.27,
                      gains=(1.0, 0.45, 0.30, 0.20, 0.12, 0.08),
                      taus=(1.0, 0.72, 0.60, 0.50, 0.42, 0.36), noise_lo=100.0, noise_hi=1000.0,
                      noise_g=0.22, noise_tau=0.024, noise_attack=0.002, drive=1.15, attack=0.0025,
                      click=0.14, lp_fc=2500.0, hp_fc=35.0)


def shaker(vel=0.35, seed=0, pan=0.0, dur=0.10, lo=2800.0, hi=7500.0, attack=0.005, decay=0.030):
    rng = np.random.default_rng(seed)
    n = max(64, int(round(dur * SR)))
    t = np.arange(n, dtype=np.float64) / SR
    nz = band_noise(n, rng, lo, hi, order=2.0, linear=True)
    env = (1.0 - np.exp(-t / max(attack, 1e-4))) * np.exp(-t / max(decay, 1e-4))
    nr = min(n, int(0.015 * SR))
    env[n - nr:] *= cos_ramp_down(nr)
    sig = norm_peak_linear(nz * env)
    return pan_mono(sig * vel, pan)


def horn(freq, dur, vel=0.8, attack=0.12, release=0.35, bright=0.6, swell_arc=0.0, seed=0,
         pan=0.0, voices=2, sub=0.22):
    """Brass-like war horn: detuned saws crossfaded dark -> bright with the envelope."""
    rng = np.random.default_rng(seed)
    total = float(dur) + float(release)
    n = max(256, int(round(total * SR)))
    t = np.arange(n, dtype=np.float64) / SR
    raw = np.zeros((n, 2), dtype=np.float64)
    for v in range(voices):
        det = 2.0 ** (rng.uniform(-4.5, 4.5) / 1200.0)
        rate = 4.7 + rng.uniform(0.0, 0.5)
        v_env = 1.0 - np.exp(-t / 0.22)
        f_t = freq * det * (1.0 + 0.0028 * v_env * np.sin(2.0 * math.pi * rate * t + rng.uniform(0.0, 2.0 * math.pi)))
        f_t *= 1.0 - 0.0045 * np.exp(-t / 0.035)
        s = saw_osc(f_t, n, phase0=rng.uniform(0.0, 1.0))
        if voices > 1:
            pp = float(np.clip(pan + 0.18 * ((v / (voices - 1)) * 2.0 - 1.0), -1.0, 1.0))
        else:
            pp = pan
        raw += pan_mono(s, pp) / voices
    raw /= max(rms(raw), 1e-12)
    fc_dark = 260.0 + 450.0 * bright
    fc_bright = 950.0 + 3900.0 * bright
    dark = fft_filter(raw, lambda ff: H_lowpass(ff, fc_dark, 2.0) * H_highpass(ff, 45.0, 2.0), pad_seconds=0.08)
    brt = fft_filter(raw, lambda ff: H_lowpass(ff, fc_bright, 2.0) * H_highpass(ff, 80.0, 2.0), pad_seconds=0.08)
    dark /= max(rms(dark), 1e-12)
    brt /= max(rms(brt), 1e-12)
    env = ar_env(n, int(round(attack * SR)), int(round(dur * SR)))
    if swell_arc > 0.0:
        u = np.clip(t / max(total, 1e-4), 0.0, 1.0)
        env *= 1.0 - swell_arc + swell_arc * np.sin(np.pi * u) ** 0.8
    # brightness envelope: blooms with attack, relaxes on release
    benv = ar_env(n, int(round(min(attack * 1.1, max(attack, 0.02)) * SR)), int(round(dur * SR)))
    benv = 0.10 + 0.90 * benv
    benv = benv[:, None]
    mix = dark * np.cos(benv * (math.pi / 2.0)) + brt * np.sin(benv * (math.pi / 2.0))
    sub_sig = np.sin(2.0 * math.pi * freq * t + 0.2) * sub
    mix[:, 0] += sub_sig
    mix[:, 1] += sub_sig
    # air / breath noise
    nz = band_noise(n, rng, 350.0, 2400.0, order=2.0, linear=True)
    mix += 0.018 * pan_mono(nz, pan)
    mix *= env[:, None]
    # gentle brass-body EQ and low-pass for safety
    mix = fft_filter(
        mix,
        lambda ff: H_lowpass(ff, 5200.0, 2.0) * (1.0 + 0.22 / (1.0 + ((ff - 430.0) / 160.0) ** 2)),
        pad_seconds=0.08,
    )
    fade_out_inplace(mix, min(0.04, 0.25 * max(release, 0.02)))
    return norm_peak_linear(mix, vel)


def periodic_drone(n, notes, cutoff=520.0, harmonics=9, seed=0, df_spread=4, lfo_depth=0.22):
    """Seamless whole-loop drone. Frequencies & LFOs are locked to integer cycles per loop.

    Three slightly detuned saw voices per note are phase-modulated with integer-cycle
    vibrato, then circularly low-passed: every component is exactly periodic over the loop.
    """
    rng = np.random.default_rng(seed)
    T = n / SR
    t = np.arange(n, dtype=np.float64) / SR
    out = np.zeros((n, 2), dtype=np.float64)
    for freq, amp, pan in notes:
        base_cycles = int(round(freq * T))
        for v in range(3):
            cycles = base_cycles + (v - 1) * df_spread
            c_vib = int(rng.integers(2, 6))
            phi0 = rng.uniform(0.0, 1.0)
            vib_ph = rng.uniform(0.0, 2.0 * math.pi)
            phase = (cycles * (t / T) + phi0 + (0.55 / (2.0 * math.pi)) * np.sin(2.0 * math.pi * c_vib * t / T + vib_ph))
            s = 2.0 * (phase - np.floor(phase)) - 1.0
            c1 = int(rng.integers(1, 4))
            c2 = int(rng.integers(3, 7))
            lfo = 1.0 + lfo_depth * (0.6 * np.sin(2.0 * math.pi * c1 * t / T + rng.uniform(0, 2 * math.pi))
                                     + 0.4 * np.sin(2.0 * math.pi * c2 * t / T + rng.uniform(0, 2 * math.pi)))
            s *= lfo
            if v == 1:
                s *= 1.18
            pp = float(np.clip(pan + (v - 1) * 0.22, -1.0, 1.0))
            out += amp * pan_mono(s, pp) / 3.0
        # reinforce the fundamental with a pure periodic sine
        sub = np.sin(2.0 * math.pi * base_cycles * t / T + rng.uniform(0, 2 * math.pi))
        out += amp * 0.42 * (pan_mono(sub, pan) + pan_mono(sub, -pan)) * 0.5
    # gentle sub cleanup + warm low-pass, circular so loop stays exact
    out = fft_filter(
        out,
        lambda f: H_lowpass(f, cutoff * 1.25, 2.0) * H_highpass(f, 28.0, 2.0)
        * (1.0 + 0.38 / (1.0 + ((f - 190.0) / 110.0) ** 2)),
        circular=True,
    )
    return norm_peak_linear(out)


# --------------------------------------------------------------------------
# SFX primitives
# --------------------------------------------------------------------------
def pitch_drop_sine(f_start, f_end, dur, tau, bend=0.02, drive=1.0, attack=0.0015, harm2=0.0):
    """Peak-normalized pitched-down sine thump with exponential decay."""
    n = max(64, int(round(dur * SR)))
    t = np.arange(n, dtype=np.float64) / SR
    phase = 2.0 * math.pi * (f_end * t + (f_start - f_end) * bend * (1.0 - np.exp(-t / bend)))
    sig = np.sin(phase)
    if harm2:
        sig += harm2 * np.sin(2.0 * phase + 0.3)
    sig *= (1.0 - np.exp(-t / max(attack, 1e-4))) * np.exp(-t / max(tau, 1e-4))
    if drive != 1.0:
        sig = np.tanh(sig * drive) / math.tanh(drive)
    fade_out_inplace(sig, min(0.02, 0.2 * dur))
    return norm_peak_linear(sig)


def modal_metal(freqs, amps, taus, dur, seed=0, beat=0.0012, rise=0.0, decay_curve=0.0):
    """Inharmonic metallic ring: partials (optionally beating pairs)."""
    rng = np.random.default_rng(seed)
    n = max(64, int(round(dur * SR)))
    t = np.arange(n, dtype=np.float64) / SR
    sig = np.zeros(n, dtype=np.float64)
    for f, a, tau in zip(freqs, amps, taus):
        if f > 0.46 * SR:
            continue
        if beat > 0:
            bt = beat * rng.uniform(0.6, 1.4)
            sig += a * 0.5 * (np.sin(2.0 * math.pi * f * (1.0 + bt) * t + rng.uniform(0, 6.28))
                              + np.sin(2.0 * math.pi * f * (1.0 - bt) * t + rng.uniform(0, 6.28))) * np.exp(-t / tau)
        else:
            sig += a * np.sin(2.0 * math.pi * f * t + rng.uniform(0, 6.28)) * np.exp(-t / tau)
    if rise > 0:
        sig *= 1.0 - np.exp(-t / rise)
    else:
        na = max(2, int(0.0008 * SR))
        sig[:na] *= cos_ramp_up(na)
    fade_out_inplace(sig, min(0.03, 0.2 * dur))
    return norm_peak_linear(sig)


def add_horn(m, note, t, dur, gain=0.5, pan=0.0, bright=0.65, attack=0.04, release=0.2,
             swell_arc=0.06, seed=0, send=0.35, voices=2, sub=0.22):
    sig = horn(gfreq(note), dur, vel=1.0, attack=attack, release=release, bright=bright,
               swell_arc=swell_arc, seed=seed, pan=pan, voices=voices, sub=sub)
    m.add(sig, t, gain=gain, send=send)


def add_choir(m, note, t, dur, gain=0.12, vowel="oh", attack=0.15, release=0.25,
              bright=0.45, seed=0, pan=0.0, send=0.45, vel=1.0, voices=4):
    sig = choir_note(gfreq(note), dur, vel=vel, vowel=vowel, attack=attack, release=release,
                     seed=seed, voices=voices, pan=pan, bright=bright)
    m.add(sig, t, gain=gain, send=send)


# --------------------------------------------------------------------------
# SFX definitions
# --------------------------------------------------------------------------
def sfx_click():
    m = ShotMix(0.08, get_ir("room"), 0.30)
    rng = np.random.default_rng(7001)
    t = tgrid(0.08)
    sig = (0.80 * np.sin(2.0 * math.pi * 1650.0 * t) * np.exp(-t / 0.011)
           + 0.42 * np.sin(2.0 * math.pi * 2780.0 * t + 0.4) * np.exp(-t / 0.006)
           + 0.24 * np.sin(2.0 * math.pi * 4320.0 * t) * np.exp(-t / 0.0045)
           + 0.25 * np.sin(2.0 * math.pi * 520.0 * t) * np.exp(-t / 0.008))
    sig *= 1.0 - np.exp(-t / 0.0006)
    nz = noise_burst(0.03, rng, 1800.0, 6000.0, attack=0.0003, decay=0.0035)
    sig[:len(nz)] += 0.50 * nz
    sig = fft_filter(sig, lambda f: H_lowpass(f, 8500.0, 2.0) * H_highpass(f, 180.0, 1.0), pad_seconds=0.02)
    m.add(norm_peak_linear(sig), 0.0, gain=0.9, send=0.18)
    return m.finalize(fade_out=0.02, lp=12000.0)


def sfx_hover():
    m = ShotMix(0.05)
    rng = np.random.default_rng(7002)
    t = tgrid(0.05)
    sig = (0.70 * np.sin(2.0 * math.pi * 1280.0 * t) * np.exp(-t / 0.007)
           + 0.24 * np.sin(2.0 * math.pi * 1920.0 * t + 0.3) * np.exp(-t / 0.004)
           + 0.20 * np.sin(2.0 * math.pi * 620.0 * t) * np.exp(-t / 0.010))
    sig *= 1.0 - np.exp(-t / 0.0008)
    nz = noise_burst(0.02, rng, 1100.0, 3200.0, attack=0.0004, decay=0.003)
    sig[:len(nz)] += 0.35 * nz
    sig = fft_filter(sig, lambda f: H_lowpass(f, 5200.0, 2.0) * H_highpass(f, 220.0, 1.0), pad_seconds=0.02)
    m.add(norm_peak_linear(sig), 0.0, gain=0.9)
    return m.finalize(fade_out=0.012, lp=9000.0)


def _token_clink(rng, ring=1.0, pscale=1.0, dur=0.20):
    n = int(round(dur * SR))
    t = np.arange(n, dtype=np.float64) / SR
    stone = (0.42 * np.sin(2.0 * math.pi * 420.0 * pscale * t + 0.2) * np.exp(-t / (0.024 * ring))
             + 0.80 * np.sin(2.0 * math.pi * 780.0 * pscale * t) * np.exp(-t / (0.020 * ring))
             + 0.52 * np.sin(2.0 * math.pi * 1240.0 * pscale * t + 0.3) * np.exp(-t / (0.012 * ring))
             + 0.36 * np.sin(2.0 * math.pi * 2150.0 * pscale * t) * np.exp(-t / (0.008 * ring)))
    metal = (0.36 * np.sin(2.0 * math.pi * 3120.0 * pscale * t) * np.exp(-t / (0.045 * ring))
             + 0.26 * np.sin(2.0 * math.pi * 4390.0 * pscale * t + 0.4) * np.exp(-t / (0.035 * ring))
             + 0.16 * np.sin(2.0 * math.pi * 6150.0 * pscale * t + 1.0) * np.exp(-t / (0.025 * ring)))
    sig = stone + 0.86 * metal
    sig *= 1.0 - np.exp(-t / 0.0006)
    nz = noise_burst(0.035, rng, 600.0, 5600.0, attack=0.0003, decay=0.006)
    sig[:len(nz)] += 0.68 * nz
    sig = fft_filter(sig, lambda f: H_lowpass(f, 10500.0, 2.0) * H_highpass(f, 150.0, 1.0), pad_seconds=0.03)
    fade_out_inplace(sig, 0.025)
    return norm_peak_linear(sig)


def sfx_drop():
    m = ShotMix(0.35, get_ir("room"), 0.24)
    rng = np.random.default_rng(7101)
    th = pitch_drop_sine(152.0, 78.0, 0.24, tau=0.040, bend=0.016, drive=1.35)
    m.add(th, 0.002, gain=0.48, pan=0.0, send=0.14)
    chunk = noise_burst(0.12, rng, 180.0, 950.0, attack=0.001, decay=0.028, order=2.0)
    m.add(chunk, 0.0, gain=0.44, pan=0.0, send=0.15)
    hits = [(0.000, 0.95, 1.00, 1.0, -0.08), (0.058, 0.64, 0.94, 0.72, 0.12),
            (0.100, 0.40, 1.06, 0.52, -0.04), (0.136, 0.24, 0.98, 0.40, 0.06)]
    for i, (t0, g, ps, ring, pan) in enumerate(hits):
        c = _token_clink(rng, ring=ring, pscale=ps)
        m.add(c, t0, gain=g, pan=pan, send=0.2)
    return m.finalize(fade_out=0.04, lp=11500.0)


def sfx_match_player():
    m = ShotMix(1.0, get_ir("hall"), 0.42)
    rng = np.random.default_rng(7201)
    th = pitch_drop_sine(108.0, 55.0, 0.6, tau=0.110, bend=0.025, drive=1.35)
    m.add(th, 0.0, gain=0.78, send=0.12)
    # ascending four-note chime (D major sonority)
    notes = [("D5", 0.00, 0.54, -0.26), ("F#5", 0.055, 0.56, -0.09),
             ("A5", 0.112, 0.60, 0.09), ("D6", 0.172, 0.76, 0.22)]
    for i, (nn, t0, g, pan) in enumerate(notes):
        sig = bell(nf(nn), dur=0.86, kind="chime", vel=1.0, bright=0.8, seed=7210 + i, pan=pan,
                   cutoff=7800.0, strike=0.06)
        m.add(sig, t0, gain=g, send=0.46)
    # sword ring ("shing"): rising inharmonic metal + airy shimmer
    dur = 0.80
    n = int(dur * SR)
    t = np.arange(n, dtype=np.float64) / SR
    sw = np.zeros(n, dtype=np.float64)
    for j, (f, a, tau) in enumerate(zip([1850.0, 2560.0, 3390.0, 4210.0, 5240.0, 6530.0, 7900.0],
                                        [0.62, 0.55, 0.46, 0.38, 0.28, 0.20, 0.12],
                                        [0.34, 0.30, 0.25, 0.21, 0.16, 0.12, 0.09])):
        bt = 0.0009 + 0.0003 * j
        ph = rng.uniform(0.0, 2.0 * math.pi)
        sw += a * 0.5 * (np.sin(2.0 * math.pi * f * (1.0 + bt) * t + ph)
                         + np.sin(2.0 * math.pi * f * (1.0 - bt) * t + ph + 0.3)) * np.exp(-t / tau)
    sw *= 1.0 - np.exp(-t / 0.016)
    air = band_noise(n, rng, 3000.0, 9800.0, order=2.0, linear=True)
    air *= (1.0 - np.exp(-t / 0.045)) * np.exp(-t / 0.155)
    shing = sw / max(rms(sw), 1e-12) + 0.32 * air
    shing = fft_filter(shing, lambda f: H_highpass(f, 1100.0, 2.0) * H_lowpass(f, 10500.0, 2.0), pad_seconds=0.05)
    fade_out_inplace(shing, 0.12)
    m.add(norm_peak_linear(shing), 0.042, gain=0.31, pan=0.22, send=0.46)
    # tiny high glints for lift
    for i, (nn, t0, g, pan) in enumerate([("A6", 0.30, 0.085, -0.3), ("D7", 0.385, 0.070, 0.3),
                                         ("F#6", 0.46, 0.060, 0.0)]):
        gl = bell(nf(nn) if nn != "D7" else 2349.3, dur=0.40, kind="chime", vel=1.0, bright=0.9,
                  seed=7230 + i, pan=pan, cutoff=10500.0, strike=0.03)
        m.add(gl, t0, gain=g, send=0.5)
    return m.finalize(fade_out=0.07, lp=13500.0)


def sfx_match_enemy():
    m = ShotMix(1.0, get_ir("dark"), 0.46)
    rng = np.random.default_rng(7301)
    boom = pitch_drop_sine(84.0, 43.0, 0.78, tau=0.18, bend=0.045, drive=1.85, harm2=0.18)
    m.add(boom, 0.0, gain=0.60, send=0.18)
    low = noise_burst(0.55, rng, 55.0, 480.0, attack=0.004, decay=0.15, order=2.0)
    m.add(low, 0.0, gain=0.15, send=0.12)
    notes = [("D4", 0.030, 0.55, 0.55, -0.14), ("C4", 0.130, 0.58, 0.59, 0.12),
             ("Bb3", 0.230, 0.62, 0.64, -0.07), ("F#3", 0.334, 0.95, 0.80, 0.08)]
    for i, (nn, t0, dur, g, pan) in enumerate(notes):
        sig = bell(nf(nn), dur=dur, kind="toll", vel=1.0, bright=0.50, seed=7310 + i, pan=pan,
                   cutoff=4400.0, strike=0.11, beating=0.0014)
        m.add(sig, t0, gain=g, send=0.5)
    # faint tritone shadow noise
    nz = noise_burst(0.5, rng, 220.0, 1100.0, attack=0.06, decay=0.2, order=2.0)
    m.add(nz, 0.36, gain=0.08, pan=-0.2, send=0.4)
    return m.finalize(fade_out=0.08, lp=10500.0)


def sfx_hit():
    m = ShotMix(0.40, get_ir("room"), 0.22)
    rng = np.random.default_rng(7401)
    th = pitch_drop_sine(170.0, 88.0, 0.24, tau=0.036, bend=0.015, drive=1.9, harm2=0.25)
    m.add(th, 0.0, gain=0.48, send=0.10)
    meat = noise_burst(0.25, rng, 170.0, 1250.0, attack=0.0012, decay=0.040, order=2.0)
    m.add(meat, 0.0, gain=0.86, send=0.13)
    knock = noise_burst(0.20, rng, 300.0, 1100.0, attack=0.0015, decay=0.032, order=2.0)
    m.add(knock, 0.003, gain=0.62, pan=-0.04, send=0.12)
    # armour / bone crunch: granular high-mid crackle
    n = int(0.16 * SR)
    t = np.arange(n, dtype=np.float64) / SR
    nz = band_noise(n, rng, 800.0, 4800.0, order=2.0, linear=True)
    g_env = 0.18 * np.exp(-t / 0.035)
    for _ in range(11):
        tau_i = rng.uniform(0.004, 0.02)
        amp_i = rng.uniform(0.35, 1.0) * math.exp(-tau_i / 0.035)
        g_env += amp_i * np.exp(-((t - tau_i) / 0.008) ** 2)
    crunch = nz * g_env
    crunch = fft_filter(crunch, lambda f: H_highpass(f, 550.0, 2.0) * H_lowpass(f, 6500.0, 2.0), pad_seconds=0.03)
    fade_out_inplace(crunch, 0.025)
    m.add(norm_peak_linear(crunch), 0.004, gain=0.72, pan=0.12, send=0.12)
    tick = modal_metal([2350.0, 3180.0, 4260.0], [0.6, 0.4, 0.25], [0.022, 0.018, 0.012], 0.12, seed=7411, beat=0.001)
    m.add(tick, 0.005, gain=0.27, pan=-0.15, send=0.15)
    return m.finalize(fade_out=0.035, lp=12000.0, master_drive=1.22)


def sfx_block():
    m = ShotMix(0.50, get_ir("room"), 0.32)
    rng = np.random.default_rng(7501)
    th = pitch_drop_sine(165.0, 82.0, 0.26, tau=0.040, bend=0.014, drive=1.45)
    m.add(th, 0.0, gain=0.32, send=0.08)
    imp = noise_burst(0.08, rng, 600.0, 6000.0, attack=0.0004, decay=0.014, order=2.0)
    m.add(imp, 0.0, gain=0.52, pan=0.0, send=0.16)
    base = 500.0
    ratios = [1.0, 1.47, 2.09, 2.56, 3.23, 4.41, 5.18, 6.20, 7.30, 8.90, 10.40]
    amps = [0.70, 0.65, 0.58, 0.52, 0.48, 0.42, 0.36, 0.30, 0.24, 0.18, 0.12]
    taus = [0.22, 0.20, 0.18, 0.165, 0.15, 0.13, 0.115, 0.10, 0.085, 0.07, 0.055]
    clang = modal_metal([base * x for x in ratios], amps, taus, 0.48, seed=7510, beat=0.0017, rise=0.0012)
    clang = fft_filter(clang, lambda f: H_highpass(f, 250.0, 2.0) * H_lowpass(f, 11000.0, 2.0), pad_seconds=0.04)
    m.add(norm_peak_linear(clang), 0.0, gain=0.86, pan=0.05, send=0.30)
    shim = noise_burst(0.22, rng, 3000.0, 8200.0, attack=0.001, decay=0.050, order=2.0)
    m.add(shim, 0.002, gain=0.34, pan=-0.12, send=0.28)
    # short low ring layer for weight
    low_ring = modal_metal([238.0, 356.0, 498.0], [0.8, 0.5, 0.3], [0.16, 0.12, 0.09], 0.40, seed=7511, beat=0.0008)
    m.add(low_ring, 0.003, gain=0.14, pan=0.0, send=0.12)
    return m.finalize(fade_out=0.05, lp=12500.0)


def sfx_heal():
    m = ShotMix(0.70, get_ir("hall"), 0.45)
    rng = np.random.default_rng(7601)
    # warm rising pad bed (Csus2/add9 colour)
    n = int(0.70 * SR)
    t = np.arange(n, dtype=np.float64) / SR
    pad = np.zeros((n, 2), dtype=np.float64)
    for i, (nn, a, pan) in enumerate([("C4", 0.55, -0.25), ("G4", 0.42, 0.25), ("D5", 0.38, -0.12),
                                      ("E5", 0.30, 0.14), ("G5", 0.18, 0.0)]):
        f = nf(nn)
        vib = 1.0 + 0.002 * np.sin(2.0 * math.pi * (3.8 + 0.3 * i) * t + i)
        s = np.sin(2.0 * math.pi * np.cumsum(f * vib) / SR + 0.13 * np.sin(2.0 * math.pi * 2 * f * t))
        s += 0.22 * np.sin(2.0 * math.pi * 2.0 * np.cumsum(f * vib) / SR + 0.4)
        s *= a
        pad += to_stereo(s, pan)
    env = (1.0 - np.exp(-t / 0.14)) * (0.35 + 0.65 * np.exp(-t / 0.42))
    env *= np.minimum(1.0, (0.70 - t) / 0.16).clip(0.0, 1.0)
    pad *= env[:, None]
    pad = fft_filter(pad, lambda f: H_lowpass(f, 2800.0, 2.0) * H_highpass(f, 110.0, 2.0), pad_seconds=0.05)
    m.add(norm_peak_linear(pad), 0.0, gain=0.36, send=0.35)
    # rising shimmer chimes
    sparkles = [("C5", 0.035, 0.22, -0.35), ("D5", 0.095, 0.24, 0.30), ("E5", 0.155, 0.25, -0.20),
                ("G5", 0.220, 0.27, 0.25), ("C6", 0.290, 0.29, -0.12), ("E6", 0.360, 0.30, 0.18),
                ("G6", 0.430, 0.26, 0.0)]
    for i, (nn, t0, g, pan) in enumerate(sparkles):
        s = bell(nf(nn), dur=0.42, kind="chime", vel=1.0, bright=0.66, seed=7610 + i, pan=pan,
                 cutoff=6500.0, strike=0.045, beating=0.0008)
        m.add(s, t0, gain=g, send=0.42)
    # gentle upward airy gliss
    ng = int(0.42 * SR)
    tg = np.arange(ng, dtype=np.float64) / SR
    f0, f1 = 520.0, 1250.0
    gl_ph = 2.0 * math.pi * (f0 * tg + (f1 - f0) * tg * tg / (2.0 * 0.42))
    gl = (np.sin(gl_ph) + 0.25 * np.sin(2.0 * gl_ph)) * np.sin(np.pi * tg / 0.42) ** 1.5
    gl *= np.exp(-tg / 0.30)
    m.add(norm_peak_linear(gl), 0.03, gain=0.075, pan=0.0, send=0.4)
    return m.finalize(fade_out=0.07, lp=12500.0)


def sfx_spell():
    m = ShotMix(0.80, get_ir("hall"), 0.48)
    rng = np.random.default_rng(7701)
    # upward arcane whoosh built from staggered resonant noise layers
    layers = [(0.000, 0.30, 260.0, 700.0, 0.070, 0.11, 0.26, -0.45),
              (0.060, 0.28, 520.0, 1300.0, 0.060, 0.10, 0.25, -0.20),
              (0.120, 0.26, 950.0, 2200.0, 0.055, 0.095, 0.25, 0.05),
              (0.180, 0.28, 1700.0, 3500.0, 0.055, 0.095, 0.27, 0.25),
              (0.245, 0.28, 2600.0, 5200.0, 0.050, 0.085, 0.25, 0.40),
              (0.310, 0.28, 1300.0, 2500.0, 0.060, 0.10, 0.19, 0.10),
              (0.380, 0.32, 600.0, 1400.0, 0.080, 0.13, 0.14, -0.15)]
    for i, (t0, dur, lo, hi, att, dec, g, pan) in enumerate(layers):
        nz = noise_burst(dur, rng, lo, hi, attack=att, decay=dec, order=2.0)
        # shape a little extra fade-in/out for a smooth whoosh
        m.add(nz, t0, gain=g, pan=pan, send=0.36)
    # arcane low swell
    t = tgrid(0.80)
    fsub = 64.0 + 28.0 * np.clip(t / 0.38, 0.0, 1.0) ** 1.5
    sub = np.sin(2.0 * math.pi * np.cumsum(fsub) / SR) * np.sin(np.pi * np.clip(t / 0.72, 0.0, 1.0)) ** 1.4
    m.add(norm_peak_linear(sub), 0.0, gain=0.22, pan=0.0, send=0.1)
    # rising glissandi (spell shimmer)
    for i, (f0, f1, t0, dur, g, pan) in enumerate([(620.0, 2300.0, 0.16, 0.34, 0.085, -0.25),
                                                    (930.0, 3300.0, 0.23, 0.34, 0.065, 0.25)]):
        ng = int(dur * SR)
        tg = np.arange(ng, dtype=np.float64) / SR
        ph = 2.0 * math.pi * (f0 * tg + (f1 - f0) * tg * tg / (2.0 * dur))
        gl = (np.sin(ph) + 0.2 * np.sin(2.0 * ph)) * (np.sin(np.pi * tg / dur) ** 1.2) * np.exp(-tg / (dur * 0.9))
        m.add(norm_peak_linear(gl), t0, gain=g, pan=pan, send=0.45)
    # sparkles, denser in the upper half
    r2 = np.random.default_rng(7702)
    pitches = ["A5", "C6", "D6", "E6", "G6", "A6", "C7", "D7"]
    for i in range(14):
        frac = i / 13.0
        t0 = 0.20 + 0.50 * (frac ** 0.85) + r2.uniform(-0.012, 0.012)
        nn = pitches[int(r2.integers(0, len(pitches)))]
        f = nf(nn) if nn != "D7" else 2349.3
        dur = r2.uniform(0.22, 0.36)
        g = r2.uniform(0.070, 0.125)
        s = bell(f, dur=dur, kind="chime", vel=1.0, bright=0.85, seed=7720 + i,
                 pan=float(r2.uniform(-0.65, 0.65)), cutoff=9500.0, strike=0.035, beating=0.0012)
        m.add(s, t0, gain=g, send=0.5)
    return m.finalize(fade_out=0.07, lp=12500.0)


def sfx_potion():
    m = ShotMix(0.50, get_ir("room"), 0.24)
    rng = np.random.default_rng(7801)
    pop = pitch_drop_sine(520.0, 168.0, 0.16, tau=0.024, bend=0.009, drive=1.2, attack=0.0008)
    m.add(pop, 0.004, gain=0.82, pan=0.0, send=0.14)
    click = noise_burst(0.03, rng, 800.0, 4200.0, attack=0.0003, decay=0.004)
    m.add(click, 0.004, gain=0.32, pan=0.05, send=0.2)
    glass = modal_metal([1850.0, 2730.0, 4010.0, 5230.0], [0.55, 0.40, 0.28, 0.16],
                        [0.070, 0.055, 0.042, 0.032], 0.22, seed=7810, beat=0.0015, rise=0.001)
    m.add(glass, 0.018, gain=0.22, pan=0.16, send=0.25)
    # fizz: filtered noise with bubbly envelope
    n = int(0.455 * SR)
    t = np.arange(n, dtype=np.float64) / SR
    nz = band_noise(n, rng, 2300.0, 7600.0, order=2.0, stereo=True, linear=True)
    mod = fft_filter(rng.standard_normal(n), lambda f: H_lowpass(f, 55.0, 1.5), circular=False, pad_seconds=0.05)
    mod = mod / max(float(np.std(mod)), 1e-9)
    bub = np.clip(0.78 + 0.42 * mod, 0.18, 1.9)
    # small random fissure pops within fizz
    pops = np.zeros(n, dtype=np.float64)
    for _ in range(18):
        idx = int(rng.uniform(0.02, 0.42) * SR)
        pops[idx] = rng.uniform(0.4, 1.2)
    pops = fft_filter(pops, lambda f: H_lowpass(f, 160.0, 1.5), circular=False, pad_seconds=0.02)
    pops = pops / max(float(np.max(np.abs(pops))), 1e-9)
    env = (1.0 - np.exp(-t / 0.018)) * np.exp(-t / 0.17) * bub * (1.0 + 0.6 * pops)
    env *= np.minimum(1.0, (0.455 - t) / 0.06).clip(0.0, 1.0)
    fizz = nz * env[:, None]
    fizz = fft_filter(fizz, lambda f: H_highpass(f, 1800.0, 2.0) * H_lowpass(f, 9500.0, 2.0), pad_seconds=0.04)
    m.add(norm_peak_linear(fizz), 0.035, gain=0.32, pan=0.0, send=0.18)
    # a couple of liquid blips
    for i, (t0, f0, f1, g, pan) in enumerate([(0.105, 620.0, 980.0, 0.10, -0.25), (0.19, 850.0, 1320.0, 0.085, 0.28),
                                              (0.27, 550.0, 860.0, 0.07, 0.1)]):
        bl = pitch_drop_sine(f1, f0, 0.055, tau=0.022, bend=0.018, attack=0.002)  # reversed fall = bubble rise
        # flip envelope shape to rise in pitch: rebuild explicitly
        nb = len(bl)
        tb = np.arange(nb, dtype=np.float64) / SR
        ph = 2.0 * math.pi * (f0 * tb + (f1 - f0) * tb * tb / (2.0 * 0.055))
        bl = np.sin(ph) * (1.0 - np.exp(-tb / 0.003)) * np.exp(-tb / 0.022)
        fade_out_inplace(bl, 0.01)
        m.add(norm_peak_linear(bl), t0, gain=g, pan=pan, send=0.2)
    return m.finalize(fade_out=0.045, lp=11500.0)


def sfx_turn():
    m = ShotMix(0.40, get_ir("room"), 0.26)
    rng = np.random.default_rng(7901)
    sw1 = noise_burst(0.24, rng, 1100.0, 4200.0, attack=0.070, decay=0.070, order=2.0)
    m.add(sw1, 0.0, gain=0.55, pan=-0.22, send=0.22)
    sw2 = noise_burst(0.22, rng, 1700.0, 5600.0, attack=0.050, decay=0.058, order=2.0)
    m.add(sw2, 0.060, gain=0.42, pan=0.22, send=0.22)
    crackle = noise_burst(0.14, rng, 650.0, 2600.0, attack=0.006, decay=0.035, order=2.0)
    m.add(crackle, 0.015, gain=0.17, pan=0.0, send=0.15)
    # soft horn cue (open fifth D3 + A3) under the page turn
    add_horn(m, "D3", 0.072, dur=0.13, gain=0.50, pan=-0.18, bright=0.30, attack=0.050,
             release=0.16, swell_arc=0.2, seed=7910, send=0.32, sub=0.18)
    add_horn(m, "A3", 0.072, dur=0.13, gain=0.42, pan=0.18, bright=0.30, attack=0.050,
             release=0.16, swell_arc=0.2, seed=7911, send=0.32, sub=0.15)
    return m.finalize(fade_out=0.045, lp=10500.0)


def sfx_levelup():
    m = ShotMix(1.2, get_ir("hall"), 0.42)
    rng = np.random.default_rng(8001)
    # quick brass fanfare: D4 - F#4 - A4 - D5 (D major)
    add_horn(m, "D4", 0.00, dur=0.100, gain=0.52, pan=-0.14, bright=0.70, attack=0.022, release=0.08,
             swell_arc=0.03, seed=8010, send=0.32)
    add_horn(m, "F#4", 0.11, dur=0.100, gain=0.54, pan=-0.06, bright=0.72, attack=0.022, release=0.08,
             swell_arc=0.03, seed=8011, send=0.32)
    add_horn(m, "A4", 0.22, dur=0.105, gain=0.57, pan=0.04, bright=0.74, attack=0.022, release=0.08,
             swell_arc=0.03, seed=8012, send=0.32)
    add_horn(m, "A3", 0.00, dur=0.31, gain=0.26, pan=0.22, bright=0.50, attack=0.04, release=0.12,
             swell_arc=0.15, seed=8013, send=0.3)
    add_horn(m, "D3", 0.00, dur=0.31, gain=0.28, pan=-0.24, bright=0.50, attack=0.04, release=0.12,
             swell_arc=0.15, seed=8014, send=0.3)
    # final chord and top line
    add_horn(m, "D5", 0.34, dur=0.46, gain=0.68, pan=0.0, bright=0.82, attack=0.035, release=0.27,
             swell_arc=0.05, seed=8015, send=0.36)
    add_horn(m, "F#4", 0.34, dur=0.46, gain=0.34, pan=-0.25, bright=0.67, attack=0.04, release=0.27,
             swell_arc=0.08, seed=8016, send=0.34)
    add_horn(m, "A4", 0.34, dur=0.46, gain=0.36, pan=0.24, bright=0.67, attack=0.04, release=0.27,
             swell_arc=0.08, seed=8017, send=0.34)
    add_horn(m, "D3", 0.34, dur=0.46, gain=0.34, pan=0.05, bright=0.53, attack=0.05, release=0.27,
             swell_arc=0.1, seed=8018, send=0.3)
    # timpani + chimes
    m.add(timpani(nf("D2"), dur=1.0, vel=1.0, seed=8020), 0.0, gain=0.28, send=0.2)
    m.add(timpani(nf("D2"), dur=1.1, vel=1.0, seed=8021), 0.34, gain=0.66, send=0.2)
    for i, (nn, g, pan) in enumerate([("D6", 0.22, -0.25), ("A6", 0.16, 0.25), ("D5", 0.18, 0.0), ("F#6", 0.13, 0.1)]):
        f = nf(nn) if nn != "A6" else 1760.0
        ch = bell(f, dur=0.78, kind="chime", vel=1.0, bright=0.86, seed=8030 + i, pan=pan,
                  cutoff=11000.0, strike=0.05)
        m.add(ch, 0.345, gain=g, send=0.45)
    shim = noise_burst(0.5, rng, 4200.0, 10500.0, attack=0.015, decay=0.17, order=2.0)
    m.add(shim, 0.345, gain=0.12, pan=0.0, send=0.4)
    return m.finalize(fade_out=0.09, lp=14000.0, tone_high_db=2.0, tone_lowmid_db=-0.9)


def _coin_clink(rng, ring=1.0, pscale=1.0, pan=0.0, dur=0.22):
    base = [3120.0, 3890.0, 5210.0, 6480.0, 7920.0, 9350.0]
    amps = [0.70, 0.60, 0.42, 0.32, 0.22, 0.14]
    taus = [0.075, 0.062, 0.052, 0.042, 0.034, 0.026]
    sig = modal_metal([b * pscale for b in base], amps, [t * ring for t in taus], dur, seed=int(rng.integers(1, 1_000_000)),
                      beat=0.0022, rise=0.0008)
    nz = noise_burst(0.03, rng, 2800.0, 9000.0, attack=0.0003, decay=0.0035)
    sig[:len(nz)] += 0.5 * nz
    sig = fft_filter(sig, lambda f: H_highpass(f, 900.0, 2.0) * H_lowpass(f, 12500.0, 2.0), pad_seconds=0.03)
    fade_out_inplace(sig, 0.03)
    return norm_peak_linear(sig), pan


def sfx_coin():
    m = ShotMix(0.30, get_ir("room"), 0.24)
    rng = np.random.default_rng(8101)
    hits = [(0.000, 0.92, 1.00, 1.0, -0.12), (0.047, 0.58, 1.035, 0.72, 0.15),
            (0.096, 0.34, 0.975, 0.52, -0.04), (0.136, 0.18, 1.05, 0.38, 0.1)]
    for t0, g, ps, ring, pan in hits:
        c, pp = _coin_clink(rng, ring=ring, pscale=ps, pan=pan, dur=0.20)
        m.add(c, t0, gain=g, pan=pp, send=0.22)
    return m.finalize(fade_out=0.04, lp=13000.0)


def sfx_error():
    m = ShotMix(0.20, get_ir("room"), 0.16)
    rng = np.random.default_rng(8201)
    th = pitch_drop_sine(124.0, 66.0, 0.18, tau=0.044, bend=0.022, drive=1.55, harm2=0.2)
    m.add(th, 0.0, gain=0.80, send=0.1)
    n = int(0.20 * SR)
    t = np.arange(n, dtype=np.float64) / SR
    # muted low two-pulse buzz (minor second beating, low-passed, each pulse decays)
    f1, f2 = 104.0, 110.5
    buzz = 0.55 * saw_osc(f1, n, 0.1) + 0.45 * saw_osc(f2, n, 0.47)
    gate = np.zeros(n, dtype=np.float64)
    for (a, b) in [(0.004, 0.070), (0.088, 0.162)]:
        ia, ib = int(a * SR), int(b * SR)
        tt = np.arange(ib - ia, dtype=np.float64) / SR
        seg = np.exp(-tt / 0.034)
        na = int(0.004 * SR)
        seg[:na] *= cos_ramp_up(na)
        seg[-int(0.008 * SR):] *= cos_ramp_down(int(0.008 * SR))
        gate[ia:ib] = seg
    buzz = np.tanh(fft_filter(buzz, lambda f: H_lowpass(f, 500.0, 2.0) * H_highpass(f, 55.0, 2.0), pad_seconds=0.03) * 2.0)
    buzz *= gate
    fade_out_inplace(buzz, 0.02)
    m.add(norm_peak_linear(buzz), 0.0, gain=0.38, pan=0.0, send=0.12)
    click = noise_burst(0.04, rng, 300.0, 1600.0, attack=0.001, decay=0.010, order=2.0)
    m.add(click, 0.0, gain=0.32, pan=0.0, send=0.1)
    return m.finalize(fade_out=0.018, lp=5200.0)


def sfx_victory():
    dur = 3.6
    m = ShotMix(dur, get_ir("hall_big"), 0.52)
    rng = np.random.default_rng(8301)
    # timpani and drum skeleton
    m.add(timpani(nf("D2"), dur=1.0, vel=1.0, seed=8310), 0.00, gain=0.34, pan=-0.08, send=0.2)
    m.add(timpani(nf("G2"), dur=1.0, vel=1.0, seed=8311), 0.84, gain=0.36, pan=0.08, send=0.2)
    m.add(timpani(nf("A2"), dur=1.0, vel=1.0, seed=8312), 1.34, gain=0.42, pan=-0.05, send=0.2)
    m.add(timpani(nf("D2"), dur=1.8, vel=1.0, seed=8313), 1.74, gain=0.72, pan=0.0, send=0.25)
    m.add(war_drum(vel=1.0, style="title", seed=8314), 1.74, gain=0.38, pan=0.0, send=0.2)
    for i, (t0, g) in enumerate([(0.44, 0.22), (0.80, 0.28), (1.28, 0.3)]):
        m.add(frame_drum(center=False, vel=1.0, seed=8320 + i, pan=-0.25 + 0.25 * i), t0, gain=g, send=0.25)
    # horn melody
    # I (D) fanfare -> IV (G) -> V (A) -> I (D)
    add_horn(m, "D4", 0.00, dur=0.19, gain=0.56, pan=-0.1, bright=0.64, attack=0.03, release=0.08, swell_arc=0.03, seed=8330, send=0.36)
    add_horn(m, "F#4", 0.24, dur=0.17, gain=0.56, pan=0.05, bright=0.64, attack=0.03, release=0.08, swell_arc=0.03, seed=8331, send=0.36)
    add_horn(m, "A4", 0.48, dur=0.26, gain=0.60, pan=0.12, bright=0.66, attack=0.03, release=0.10, swell_arc=0.04, seed=8332, send=0.36)
    # low support first phrase
    add_horn(m, "D3", 0.00, dur=0.66, gain=0.30, pan=-0.22, bright=0.42, attack=0.06, release=0.18, swell_arc=0.18, seed=8333, send=0.3)
    add_horn(m, "A3", 0.00, dur=0.66, gain=0.26, pan=0.22, bright=0.42, attack=0.06, release=0.18, swell_arc=0.18, seed=8334, send=0.3)
    # G chord (IV) with B4 melody
    add_horn(m, "B4", 0.84, dur=0.34, gain=0.63, pan=-0.06, bright=0.68, attack=0.035, release=0.10, swell_arc=0.04, seed=8335, send=0.36)
    add_horn(m, "G3", 0.82, dur=0.44, gain=0.30, pan=-0.24, bright=0.44, attack=0.05, release=0.14, swell_arc=0.14, seed=8336, send=0.3)
    add_horn(m, "D4", 0.82, dur=0.44, gain=0.28, pan=0.18, bright=0.48, attack=0.05, release=0.14, swell_arc=0.14, seed=8337, send=0.3)
    add_horn(m, "G4", 0.82, dur=0.44, gain=0.26, pan=0.02, bright=0.50, attack=0.05, release=0.14, swell_arc=0.14, seed=8338, send=0.3)
    # A chord (V) with C#5 melody
    add_horn(m, "C#5", 1.34, dur=0.28, gain=0.68, pan=0.10, bright=0.70, attack=0.03, release=0.10, swell_arc=0.04, seed=8339, send=0.36)
    add_horn(m, "A3", 1.32, dur=0.36, gain=0.32, pan=-0.24, bright=0.46, attack=0.045, release=0.12, swell_arc=0.14, seed=8340, send=0.3)
    add_horn(m, "E4", 1.32, dur=0.36, gain=0.30, pan=0.20, bright=0.48, attack=0.045, release=0.12, swell_arc=0.14, seed=8341, send=0.3)
    add_horn(m, "A4", 1.32, dur=0.36, gain=0.28, pan=0.0, bright=0.52, attack=0.045, release=0.12, swell_arc=0.14, seed=8342, send=0.3)
    # final D major chord
    add_horn(m, "D5", 1.74, dur=0.95, gain=0.74, pan=0.04, bright=0.76, attack=0.035, release=0.55, swell_arc=0.06, seed=8343, send=0.4)
    add_horn(m, "F#5", 1.74, dur=0.95, gain=0.38, pan=-0.16, bright=0.68, attack=0.04, release=0.55, swell_arc=0.08, seed=8344, send=0.36)
    add_horn(m, "D4", 1.74, dur=0.95, gain=0.36, pan=0.22, bright=0.56, attack=0.045, release=0.55, swell_arc=0.1, seed=8345, send=0.32)
    add_horn(m, "A4", 1.74, dur=0.95, gain=0.38, pan=-0.05, bright=0.58, attack=0.045, release=0.55, swell_arc=0.1, seed=8346, send=0.32)
    add_horn(m, "D3", 1.74, dur=0.95, gain=0.44, pan=0.08, bright=0.46, attack=0.05, release=0.55, swell_arc=0.12, seed=8347, send=0.3)
    add_horn(m, "A3", 1.74, dur=0.95, gain=0.34, pan=-0.25, bright=0.46, attack=0.05, release=0.55, swell_arc=0.12, seed=8348, send=0.3)
    # choir swells under the cadence
    for i, (nn, t0, dd, rr, g, pan) in enumerate([("G3", 0.82, 0.42, 0.25, 0.12, -0.3), ("D4", 0.82, 0.42, 0.25, 0.11, 0.2),
                                                   ("G4", 0.82, 0.42, 0.25, 0.10, 0.0), ("B4", 0.82, 0.42, 0.25, 0.09, 0.35),
                                                   ("A3", 1.32, 0.36, 0.25, 0.12, -0.25), ("E4", 1.32, 0.36, 0.25, 0.11, 0.25),
                                                   ("A4", 1.32, 0.36, 0.25, 0.10, 0.0), ("C#5", 1.32, 0.36, 0.25, 0.09, 0.15),
                                                   ("D3", 1.72, 0.95, 0.7, 0.13, 0.0), ("A3", 1.72, 0.95, 0.7, 0.12, -0.3),
                                                   ("D4", 1.72, 0.95, 0.7, 0.12, 0.3), ("F#4", 1.72, 0.95, 0.7, 0.11, -0.15),
                                                   ("A4", 1.72, 0.95, 0.7, 0.10, 0.2)]):
        add_choir(m, nn, t0, dur=dd, gain=g, vowel="ah", attack=0.12, release=rr, bright=0.55,
                  seed=8350 + i, pan=pan, send=0.5, voices=3)
    # bells and shimmer
    for i, (nn, t0, d, g, pan) in enumerate([("D6", 1.745, 1.5, 0.20, -0.2), ("A6", 1.76, 1.4, 0.11, 0.25),
                                              ("D5", 1.745, 2.0, 0.16, 0.1), ("D3", 1.74, 2.2, 0.26, 0.0)]):
        f = nf(nn) if nn != "A6" else 1760.0
        kind = "church" if nn == "D3" else "chime"
        b = bell(f, dur=d, kind=kind, vel=1.0, bright=0.52 if kind == "church" else 0.8,
                 seed=8370 + i, pan=pan, cutoff=8500.0 if kind == "chime" else 3300.0, strike=0.06)
        m.add(b, t0, gain=g, send=0.5)
    shim = noise_burst(1.1, rng, 4000.0, 10500.0, attack=0.05, decay=0.40, order=2.0)
    m.add(shim, 1.74, gain=0.115, pan=0.0, send=0.5)
    # bright victorious sparkle arpeggio after the final chord lands
    for i, (nn, f) in enumerate([("D6", 1174.66), ("F#6", 1479.98), ("A6", 1760.0), ("D7", 2349.32)]):
        ch = bell(f, dur=1.25, kind="chime", vel=1.0, bright=0.9, seed=8390 + i,
                  pan=-0.35 + 0.23 * i, cutoff=11500.0, strike=0.04, beating=0.0012)
        m.add(ch, 1.86 + 0.085 * i, gain=0.15 + 0.02 * i, send=0.55)
    return m.finalize(fade_seconds=0.65, lp=14000.0, tone_high_db=2.8, tone_lowmid_db=-1.2)


def sfx_defeat():
    dur = 4.0
    m = ShotMix(dur, get_ir("crypt"), 0.56)
    rng = np.random.default_rng(8401)
    # warm/choir chord scaffold: Dm -> Bb -> A -> Dm
    chords = [(0.00, 0.55, 0.35, [("D3", 0.22, -0.25), ("A3", 0.20, 0.2), ("D4", 0.18, 0.0), ("F4", 0.15, 0.25)]),
              (0.52, 0.90, 0.35, [("Bb2", 0.22, -0.2), ("F3", 0.20, 0.2), ("Bb3", 0.18, 0.0), ("D4", 0.17, -0.15)]),
              (1.34, 0.76, 0.35, [("A2", 0.22, -0.2), ("E3", 0.20, 0.2), ("A3", 0.18, 0.0), ("C#4", 0.16, 0.2)]),
              (2.08, 1.20, 0.60, [("D2", 0.20, 0.0), ("A2", 0.20, -0.25), ("D3", 0.21, 0.2), ("F3", 0.19, 0.0),
                                   ("A3", 0.18, 0.25), ("D4", 0.15, -0.12)])]
    ci = 0
    for t0, dd, rr, notes in chords:
        for nn, g, pan in notes:
            pw = warm_pad(nf(nn), dur=dd, vel=1.0, attack=0.16, release=rr, bright=0.26,
                          seed=8410 + ci, voices=3, pan=pan, width=0.35, sub=0.18)
            m.add(pw, t0, gain=g * 0.62, send=0.35)
            if ci >= 4:  # choir joins for the second half
                add_choir(m, nn, t0, dur=dd, gain=g * 0.72, vowel="oh", attack=0.16, release=rr,
                          bright=0.4, seed=8460 + ci * 7, pan=pan, send=0.5)
            ci += 1
    # tolling bell at start and final cadence
    b1 = bell(nf("D3"), dur=3.4, kind="church", vel=1.0, bright=0.26, seed=8480, pan=-0.1, cutoff=2450.0, strike=0.06)
    m.add(b1, 0.0, gain=0.24, send=0.55)
    b2 = bell(nf("D3"), dur=2.2, kind="church", vel=1.0, bright=0.3, seed=8481, pan=0.08, cutoff=2700.0, strike=0.08)
    m.add(b2, 2.06, gain=0.42, send=0.55)
    # descending horn line
    melody = [("D4", 0.00, 0.48, 0.58, -0.08), ("C4", 0.54, 0.40, 0.52, 0.08),
              ("Bb3", 1.00, 0.46, 0.55, 0.0), ("A3", 1.52, 0.54, 0.58, -0.08),
              ("F3", 2.14, 0.34, 0.50, 0.06), ("D3", 2.54, 0.80, 0.62, 0.0)]
    for i, (nn, t0, dd, g, pan) in enumerate(melody):
        add_horn(m, nn, t0, dur=dd, gain=g, pan=pan, bright=0.42, attack=0.055, release=0.24,
                 swell_arc=0.12, seed=8490 + i, send=0.42, voices=2, sub=0.25)
    # low strings doubling the final descent
    m.add(bowed(nf("D3"), dur=1.1, kind="cello", vel=1.0, bright=0.3, attack=0.2, release=0.7,
                seed=8500, pan=0.12), 2.05, gain=0.25, send=0.4)
    # soft funeral drum on the final chord
    m.add(war_drum(vel=1.0, style="title", seed=8501), 2.08, gain=0.42, pan=0.0, send=0.18)
    return m.finalize(fade_seconds=0.95, lp=8500.0, tone_high_db=0.9, tone_lowmid_db=-0.6)


# --------------------------------------------------------------------------
# Loop mixer (seamless music rendering)
# --------------------------------------------------------------------------
class LoopMix:
    """Circular multi-bus mix: events and reverb tails wrap seamlessly."""

    def __init__(self, name, duration, buses=None, seed=0, tone_high_db=3.5, tone_lowmid_db=-1.5,
                 tone_high_fc=1700.0, tone_lowmid_fc=290.0, tone_lowmid_width=0.8,
                 tone_mid_db=0.0, tone_mid_fc=2200.0, tone_mid_width=0.75):
        self.name = name
        self.n = int(round(duration * SR))
        self.duration = self.n / SR
        self.dry = np.zeros((self.n, 2), dtype=np.float64)
        self.buses = buses or {}  # name -> (ir, wet_gain)
        self.sends = {k: np.zeros((self.n, 2), dtype=np.float64) for k in self.buses}
        self.rng = np.random.default_rng(seed)
        self.group_energy = {}
        self.tone_params = dict(high_db=tone_high_db, lowmid_db=tone_lowmid_db, high_fc=tone_high_fc,
                                lowmid_fc=tone_lowmid_fc, lowmid_width=tone_lowmid_width,
                                mid_db=tone_mid_db, mid_fc=tone_mid_fc, mid_width=tone_mid_width)

    def seed(self) -> int:
        return int(self.rng.integers(1, 2 ** 31 - 1))

    def _track_group(self, group, block):
        if group is not None:
            self.group_energy[group] = self.group_energy.get(group, 0.0) + float(np.sum(block * block))

    def add(self, sig, t, gain=1.0, pan=0.0, sends=None, group=None):
        st = to_stereo(np.asarray(sig, dtype=np.float64), pan)
        m = st.shape[0]
        if m > self.n:
            raise ValueError(f"event longer than loop ({m} > {self.n})")
        start = int(round(t * SR)) % self.n
        idx = (start + np.arange(m)) % self.n
        block = st * gain
        self.dry[idx] += block
        if sends:
            for bname, amt in sends.items():
                if amt:
                    self.sends[bname][idx] += block * amt
        self._track_group(group, block)

    def add_full(self, sig, gain=1.0, sends=None, group=None):
        sig = np.asarray(sig, dtype=np.float64)
        assert len(sig) == self.n
        block = sig * gain
        self.dry += block
        if sends:
            for bname, amt in sends.items():
                if amt:
                    self.sends[bname] += block * amt
        self._track_group(group, block)

    def render(self, debug=False, master_highpass=27.0, master_lowpass=15500.0):
        dry_energy = float(np.sum(self.dry * self.dry))
        mix = self.dry.copy()
        wet_energy = 0.0
        for bname, (ir, wet) in self.buses.items():
            buf = self.sends[bname]
            for ch in range(2):
                w = wet * fft_convolve_circular(buf[:, ch], ir[:, ch])
                mix[:, ch] += w
                wet_energy += float(np.sum(w * w))
        tp = self.tone_params
        mix = fft_filter(
            mix,
            lambda f: H_highpass(f, master_highpass, 2.0) * H_lowpass(f, master_lowpass, 2.0)
            * H_tone(f, **tp),
            circular=True,
        )
        out = normalize_peak_db(mix, TARGET_PEAK_DB)
        if debug:
            n = self.n
            dry_rms = math.sqrt(dry_energy / (2.0 * n))
            wet_rms = math.sqrt(wet_energy / (2.0 * n))
            print(f"    [{self.name}] dry {20*math.log10(max(dry_rms,1e-12)):+.1f} dB, wet {20*math.log10(max(wet_rms,1e-12)):+.1f} dB")
            for k in sorted(self.group_energy, key=lambda kk: -self.group_energy[kk]):
                g_rms = math.sqrt(self.group_energy[k] / (2.0 * n))
                print(f"      {k:12s} {20*math.log10(max(g_rms,1e-12)):+.1f} dB (pre-master dry)")
        return out


def chord_runs(chords):
    """[(start_bar_0based, n_bars, chord)] for consecutive identical chords."""
    runs = []
    s = 0
    for i in range(1, len(chords) + 1):
        if i == len(chords) or chords[i] != chords[s]:
            runs.append((s, i - s, chords[s]))
            s = i
    return runs


def section_scale(bar, bounds):
    """bounds: list of (first_bar_1based, scale) sorted; returns matching scale."""
    s = bounds[0][1]
    for b, v in bounds:
        if bar >= b:
            s = v
    return s


# --------------------------------------------------------------------------
# Music pieces
# --------------------------------------------------------------------------
def title_track():
    """title.ogg — 64 BPM, 16 bars: somber, epic main theme in D minor."""
    bpm = 64.0
    spb = 60.0 / bpm
    bar = 4.0 * spb
    n_bars = 16
    duration = n_bars * bar
    buses = {
        "hall": (make_ir(1101, rt60=3.3, predelay=0.028, bright=3400, low_cut=110), 0.95),
        "cathedral": (make_ir(1102, rt60=5.2, predelay=0.045, bright=2500, low_cut=90), 0.95),
    }
    loop = LoopMix("title", duration, buses, seed=1100, tone_high_db=4.0, tone_lowmid_db=-2.0,
                   tone_high_fc=1700.0, tone_lowmid_fc=290.0, tone_mid_db=1.5, tone_mid_fc=2200.0)
    S_HALL = {"hall": 0.32}
    S_CATH = {"cathedral": 0.55}
    S_MIX = {"hall": 0.20, "cathedral": 0.38}

    def tp(bar1, beat=0.0):
        return ((bar1 - 1) * 4.0 + beat) * spb

    chords = ["Dm", "Dm", "Bb", "C",
              "Dm", "Bb", "F", "A",
              "Bb", "F", "Gm", "A",
              "Dm", "Bb", "Gm", "A"]
    pad_voic = {
        "Dm": ["D2", "A2", "D3", "F3", "A3"],
        "Bb": ["Bb1", "F2", "Bb2", "D3", "F3"],
        "C": ["C2", "G2", "C3", "E3", "G3"],
        "F": ["F2", "C3", "F3", "A3", "C4"],
        "Gm": ["G2", "D3", "G3", "Bb3", "D4"],
        "A": ["A1", "E2", "A2", "C#3", "E3"],
    }
    choir_voic = {
        "Dm": ["D3", "A3", "D4", "F4"],
        "Bb": ["Bb3", "D4", "F4", "Bb4"],
        "C": ["C4", "E4", "G4", "C5"],
        "F": ["C4", "F4", "A4", "C5"],
        "Gm": ["G3", "D4", "G4", "Bb4"],
        "A": ["A3", "C#4", "E4", "A4"],
    }

    # --- continuous, loop-locked drone (D pedal + fifth + octave) ---
    drone = periodic_drone(loop.n, [(nf("D2"), 1.0, 0.0), (nf("A2"), 0.52, 0.15), (nf("D3"), 0.28, -0.15)],
                           cutoff=470.0, harmonics=9, seed=loop.seed(), df_spread=4, lfo_depth=0.24)
    loop.add_full(drone, gain=0.190, sends={"hall": 0.28}, group="drone")

    # --- warm pad bed, merged runs ---
    pad_weights = [0.95, 0.9, 0.82, 0.68, 0.56]
    pad_section = [(1, 0.82), (5, 0.9), (9, 1.0), (13, 1.08)]
    for s0, nb, ch in chord_runs(chords):
        t0 = s0 * bar
        hold = nb * bar
        sc = section_scale(s0 + 1, pad_section)
        notes = pad_voic[ch]
        for i, nn in enumerate(notes):
            w = pad_weights[i % len(pad_weights)]
            pan = (-0.32 + 0.64 * i / max(1, len(notes) - 1)) * 0.8
            sig = warm_pad(nf(nn), dur=hold + 0.26, vel=1.0, attack=0.65, release=1.0, bright=0.30,
                           seed=loop.seed(), voices=3, width=0.38, pan=float(pan), sub=0.34)
            loop.add(sig, t0 - 0.26, gain=0.155 * sc * w, sends=S_HALL, group="pad")

    # --- choir pad (enters mysteriously, swells toward the close) ---
    choir_section = [(1, 0.30), (3, 0.42), (5, 0.64), (9, 0.86), (13, 1.05)]
    for bar0, ch in enumerate(chords):
        bar1 = bar0 + 1
        sc = section_scale(bar1, choir_section)
        vowel = "ah" if bar1 >= 13 else "oh"
        t0 = bar0 * bar
        for i, nn in enumerate(choir_voic[ch]):
            w = [0.95, 0.88, 0.78, 0.68][i % 4]
            pan = -0.25 + 0.5 * i / 3.0
            sig = choir_note(nf(nn), dur=bar + 0.38, vel=1.0, vowel=vowel, attack=0.72, release=1.35,
                             seed=loop.seed(), voices=5, width=0.68, pan=float(pan), bright=0.42 if vowel == "oh" else 0.5)
            loop.add(sig, t0 - 0.38, gain=0.146 * sc * w, sends=S_MIX, group="choir")

    # --- low bowed roots (bass-string depth) ---
    low_section = [(1, 0.0), (5, 0.72), (9, 0.88), (13, 1.0)]
    for s0, nb, ch in chord_runs(chords):
        bar1 = s0 + 1
        sc = section_scale(bar1, low_section)
        if sc <= 0.0:
            continue
        root = pad_voic[ch][0]
        hold = nb * bar
        sig = bowed(nf(root), dur=hold + 0.10, kind="cello", vel=1.0, bright=0.26, attack=0.32, release=0.65,
                    vibrato=0.002, voices=3, width=0.25, seed=loop.seed(), pan=0.0, noise_g=0.02)
        loop.add(sig, s0 * bar - 0.06, gain=0.150 * sc, sends={"hall": 0.26}, group="low_strings")

    # --- lute: intro fragments, theme A (bars 5-8), arpeggios (9-12), variation (13-16) ---
    def add_lute(bar1, beat, nn, vel, gain=0.385, dur=2.1, bright=0.66, pan=-0.10, sends=None, group="lute"):
        sig = pluck(nf(nn), dur=dur, kind="lute", vel=vel, bright=bright, seed=loop.seed(), pan=pan)
        loop.add(sig, tp(bar1, beat), gain=gain, sends=sends or {"hall": 0.34, "cathedral": 0.08}, group=group)

    intro_frag = [(1, 2.5, "A3", 0.62), (1, 3.5, "D4", 0.68),
                  (2, 0.5, "F4", 0.64), (2, 2.0, "E4", 0.60), (2, 3.0, "D4", 0.68),
                  (3, 0.0, "F4", 0.62), (3, 1.5, "D4", 0.64), (3, 2.0, "Bb4", 0.72), (3, 3.0, "A4", 0.60),
                  (4, 0.5, "G4", 0.64), (4, 2.0, "E4", 0.60), (4, 3.0, "C4", 0.66)]
    for b, bt, nn, v in intro_frag:
        add_lute(b, bt, nn, v, gain=0.34, dur=2.3, bright=0.58, sends={"hall": 0.40, "cathedral": 0.12}, group="lute")

    theme_a = [(5, 0.0, "D4", .9), (5, 1.0, "F4", .72), (5, 1.5, "A4", .92), (5, 2.5, "G4", .72), (5, 3.0, "F4", .72), (5, 3.5, "E4", .68),
               (6, 0.0, "D4", .85), (6, 1.5, "F4", .70), (6, 2.0, "Bb4", .92), (6, 3.0, "A4", .76), (6, 3.5, "F4", .68),
               (7, 0.0, "C4", .82), (7, 1.0, "F4", .70), (7, 1.5, "A4", .86), (7, 2.5, "G4", .72), (7, 3.0, "F4", .72),
               (8, 0.0, "E4", .86), (8, 1.5, "A4", .86), (8, 2.5, "G4", .72), (8, 3.0, "E4", .76), (8, 3.5, "C#4", .68)]
    for b, bt, nn, v in theme_a:
        add_lute(b, bt, nn, v, group="lute")

    # bar 9-12: harp-like broken chords under the cello melody
    arps = {
        9: ["F4", "D4", "Bb3", "D4", "F4", "D4", "Bb3", "D4"],
        10: ["A4", "F4", "C4", "F4", "A4", "F4", "C4", "F4"],
        11: ["Bb4", "G4", "D4", "G4", "Bb4", "G4", "D4", "G4"],
        12: ["A4", "E4", "C#4", "E4", "A4", "E4", "C#4", "E4"],
    }
    arp_vel = [0.64, 0.46, 0.52, 0.48, 0.60, 0.46, 0.52, 0.48]
    for b in range(9, 13):
        for k, nn in enumerate(arps[b]):
            sig = pluck(nf(nn), dur=1.9, kind="harp", vel=arp_vel[k], bright=0.56, seed=loop.seed(), pan=-0.28)
            loop.add(sig, tp(b, k * 0.5), gain=0.235, sends={"hall": 0.38, "cathedral": 0.10}, group="harp")

    theme_c = [(13, 0.0, "D4", .9), (13, 1.0, "F4", .72), (13, 1.5, "A4", .92), (13, 2.5, "D5", .82), (13, 3.0, "C5", .72), (13, 3.5, "A4", .78),
               (14, 0.0, "Bb4", .90), (14, 1.0, "F4", .72), (14, 1.5, "D5", .85), (14, 2.5, "C5", .74), (14, 3.0, "Bb4", .76), (14, 3.5, "A4", .70),
               (15, 0.0, "G4", .88), (15, 1.0, "Bb4", .74), (15, 1.5, "D5", .86), (15, 2.5, "C5", .74), (15, 3.0, "Bb4", .76), (15, 3.5, "A4", .70),
               (16, 0.0, "A4", .88), (16, 1.5, "E4", .74), (16, 2.0, "C#4", .68), (16, 2.5, "E4", .72), (16, 3.0, "A4", .80), (16, 3.5, "E4", .70)]
    for b, bt, nn, v in theme_c:
        add_lute(b, bt, nn, v, gain=0.405, bright=0.68, group="lute")

    # --- cello melody (bars 9-12) + low counter line (13-16) ---
    def add_bowed(bar1, beat, beats, nn, vel_gain, pan=0.12, gain=0.34, bright=0.52, attack=0.20, release=0.34, group="cello"):
        d = beats * spb
        atk = min(attack, 0.45 * d)
        sig = bowed(nf(nn), dur=d * 0.97, kind="cello", vel=1.0, bright=bright, attack=atk, release=release,
                    vibrato=0.0045, voices=3, width=0.36, seed=loop.seed(), pan=pan, noise_g=0.03)
        loop.add(sig, tp(bar1, beat), gain=gain * vel_gain, sends={"hall": 0.38, "cathedral": 0.15}, group=group)

    cello_b = [(9, 0.0, 1.5, "D4", .95), (9, 1.5, 1.0, "F4", .85), (9, 2.5, 1.5, "G4", .95),
               (10, 0.0, 1.5, "A4", .98), (10, 1.5, 1.0, "G4", .86), (10, 2.5, 1.5, "F4", .90),
               (11, 0.0, 1.5, "Bb4", 1.0), (11, 1.5, 1.0, "A4", .90), (11, 2.5, 1.5, "G4", .90),
               (12, 0.0, 1.5, "A4", .98), (12, 1.5, 1.0, "E4", .85), (12, 2.5, 1.5, "C#4", .82)]
    for b, bt, bt_len, nn, v in cello_b:
        add_bowed(b, bt, bt_len, nn, v, pan=0.12, gain=0.355, bright=0.54, attack=0.22, release=0.34, group="cello")

    cello_low = [(13, 0.0, 2.0, "D3", .95), (13, 2.0, 2.0, "A3", .85),
                 (14, 0.0, 2.0, "Bb3", .92), (14, 2.0, 2.0, "F3", .85),
                 (15, 0.0, 2.0, "G3", .92), (15, 2.0, 2.0, "D3", .85),
                 (16, 0.0, 2.0, "A3", .95), (16, 2.0, 2.0, "E3", .85)]
    for b, bt, bt_len, nn, v in cello_low:
        add_bowed(b, bt, bt_len, nn, v, pan=0.16, gain=0.285, bright=0.44, attack=0.18, release=0.36, group="cello")

    # --- soft low horns at the climax (bars 13-16) ---
    horn_pad = [(13, 0.0, 4.0, "D3", 0.90), (13, 0.0, 4.0, "A3", 0.82),
                (14, 0.0, 4.0, "Bb2", 0.86), (14, 0.0, 4.0, "F3", 0.84),
                (15, 0.0, 4.0, "G2", 0.88), (15, 0.0, 4.0, "D3", 0.84),
                (16, 0.0, 4.0, "A2", 0.86), (16, 0.0, 4.0, "E3", 0.82)]
    for i, (b, bt, beats, nn, v) in enumerate(horn_pad):
        d = beats * spb
        sig = horn(nf(nn), dur=d * 0.92, vel=1.0, attack=0.38, release=0.45, bright=0.38, swell_arc=0.18,
                   seed=loop.seed(), pan=-0.26 if i % 2 == 0 else 0.26, voices=2, sub=0.22)
        loop.add(sig, tp(b, bt), gain=0.235 * v, sends={"hall": 0.28, "cathedral": 0.28}, group="horns")

    # --- bells & chimes ---
    b1 = bell(nf("D3"), dur=7.6, kind="church", vel=1.0, bright=0.34, seed=loop.seed(), pan=-0.16, cutoff=4000.0, strike=0.07)
    loop.add(b1, tp(1, 0.0), gain=0.270, sends={"cathedral": 0.75, "hall": 0.20}, group="bells")
    b2 = bell(nf("A2"), dur=7.4, kind="church", vel=1.0, bright=0.32, seed=loop.seed(), pan=0.16, cutoff=3800.0, strike=0.07)
    loop.add(b2, tp(9, 0.0), gain=0.250, sends={"cathedral": 0.75, "hall": 0.20}, group="bells")
    b3 = bell(nf("D3"), dur=8.0, kind="church", vel=1.0, bright=0.37, seed=loop.seed(), pan=-0.10, cutoff=4300.0, strike=0.08)
    loop.add(b3, tp(13, 0.0), gain=0.300, sends={"cathedral": 0.75, "hall": 0.20}, group="bells")
    for (b, bt, nn, g, pan) in [(5, 0.0, "D5", 0.130, 0.28), (5, 2.5, "A4", 0.095, -0.25), (8, 3.0, "E5", 0.090, 0.3)]:
        ch = bell(nf(nn), dur=2.4, kind="chime", vel=1.0, bright=0.58, seed=loop.seed(), pan=pan, cutoff=7500.0, strike=0.04)
        loop.add(ch, tp(b, bt), gain=g, sends={"cathedral": 0.62, "hall": 0.22}, group="bells")

    # --- sparse solemn percussion ---
    def add_frame(bar1, beat, center, vel, gain=0.50, pan=None, sends=None):
        sd = loop.seed()
        pp = (0.0 if center else 0.22) if pan is None else pan
        if center:
            sig = frame_drum(vel=vel, center=True, seed=sd, pan=pp)
        else:
            sig = frame_drum(vel=vel, center=False, seed=sd, pan=pp)
        loop.add(sig, tp(bar1, beat), gain=gain, sends=sends or {"hall": 0.20, "cathedral": 0.08}, group="drums")

    for b in range(5, 9):
        add_frame(b, 0.0, True, 0.34)
        add_frame(b, 2.5, True, 0.24, pan=0.05)
        add_frame(b, 1.5, False, 0.12, pan=0.25)
    for b in range(9, 13):
        add_frame(b, 0.0, True, 0.38)
        add_frame(b, 2.5, True, 0.28, pan=0.04)
        add_frame(b, 1.5, False, 0.15, pan=0.25)
        add_frame(b, 3.25, False, 0.11, pan=0.22)
    for i, b in enumerate(range(13, 17)):
        wd = war_drum(vel=1.0, style="title", seed=loop.seed())
        loop.add(wd, tp(b, 0.0), gain=0.44 + 0.03 * min(i, 2), pan=0.0, sends={"hall": 0.22, "cathedral": 0.10}, group="drums")
        add_frame(b, 2.5, True, 0.24, pan=0.05)
        add_frame(b, 1.5, False, 0.14, pan=0.24)
        if b in (15, 16):
            add_frame(b, 3.5, False, 0.12, pan=0.26)

    # --- embers: soft fire-air bed + sparse crackles ---
    rng = np.random.default_rng(1150)
    T = loop.duration
    tt = np.arange(loop.n, dtype=np.float64) / SR
    air = band_noise(loop.n, rng, 800.0, 5200.0, order=1.1, stereo=True, linear=False)
    lfo = 0.55 + 0.25 * np.sin(2.0 * math.pi * 5.0 * tt / T + 0.4) + 0.20 * np.sin(2.0 * math.pi * 11.0 * tt / T + 1.3)
    loop.add_full(air * lfo[:, None], gain=0.015, sends={"hall": 0.25}, group="embers")
    n_crack = 54
    for _ in range(n_crack):
        dur_c = rng.uniform(0.008, 0.028)
        nc = max(32, int(dur_c * SR))
        tc = np.arange(nc, dtype=np.float64) / SR
        lo = rng.uniform(1100.0, 2400.0)
        nz = band_noise(nc, rng, lo, lo * rng.uniform(1.8, 2.6), order=2.0, linear=True)
        env = np.exp(-tc / rng.uniform(0.0025, 0.007))
        env[:max(2, int(0.0006 * SR))] *= cos_ramp_up(max(2, int(0.0006 * SR)))
        env[-4:] *= np.linspace(1, 0, 4)
        pop = norm_peak_linear(nz * env)
        tc0 = float(rng.uniform(0.0, loop.duration))
        g = float(rng.uniform(0.008, 0.032))
        pp = float(rng.uniform(-0.7, 0.7))
        loop.add(pop, tc0, gain=g, pan=pp, sends={"hall": 0.25}, group="embers")

    return loop.render(debug=bool(os.environ.get("OATHFALL_MIX_DEBUG"))), "OATHFALL — Oath of Embers (Title Theme)"


def map_track():
    """map.ogg — 88 BPM, 24 bars: wandering, mysterious map theme in A Dorian."""
    bpm = 88.0
    spb = 60.0 / bpm
    bar = 4.0 * spb
    sixteenth = spb * 0.25
    n_bars = 24
    duration = n_bars * bar
    buses = {
        "hall": (make_ir(1201, rt60=2.7, predelay=0.022, bright=3800, low_cut=110), 0.95),
        "room": (make_ir(1202, rt60=0.95, predelay=0.007, bright=3600, low_cut=150), 0.62),
    }
    loop = LoopMix("map", duration, buses, seed=1200, tone_high_db=4.2, tone_lowmid_db=-2.3,
                   tone_high_fc=1650.0, tone_lowmid_fc=300.0, tone_mid_db=2.2, tone_mid_fc=2100.0)

    def tp(bar1, beat=0.0):
        return ((bar1 - 1) * 4.0 + beat) * spb

    chords = ["Am", "Am", "C", "G",
              "Am", "C", "G", "D", "Am", "Em", "F", "G",
              "C", "G", "Am", "Em", "F", "C", "D", "Em",
              "Am", "F", "G", "Am"]
    pad_voic = {
        "Am": ["A2", "E3", "A3", "C4", "E4"],
        "C": ["C3", "G3", "C4", "E4", "G4"],
        "G": ["G2", "D3", "G3", "B3", "D4"],
        "D": ["D2", "A2", "D3", "F#3", "A3"],
        "Em": ["E2", "B2", "E3", "G3", "B3"],
        "F": ["F2", "C3", "F3", "A3", "C4"],
    }
    harp_notes = {
        "Am": ["A3", "E4", "A4", "C5", "E5"],
        "C": ["C4", "G4", "C5", "E5", "G5"],
        "G": ["G3", "D4", "G4", "B4", "D5"],
        "D": ["D3", "A3", "D4", "F#4", "A4", "D5"],
        "Em": ["E3", "B3", "E4", "G4", "B4", "E5"],
        "F": ["F3", "C4", "F4", "A4", "C5", "F5"],
    }
    choir_b = {
        "C": ["C4", "E4", "G4"], "G": ["G3", "B3", "D4"], "Am": ["A3", "C4", "E4"],
        "Em": ["E3", "B3", "E4"], "F": ["F3", "A3", "C4"], "D": ["D4", "F#4", "A4"],
    }

    # --- warm loop-locked A/E drone ---
    drone = periodic_drone(loop.n, [(nf("A2"), 1.0, 0.0), (nf("E3"), 0.48, 0.15), (nf("A3"), 0.22, -0.15)],
                           cutoff=520.0, seed=loop.seed(), df_spread=4, lfo_depth=0.22)
    loop.add_full(drone, gain=0.165, sends={"hall": 0.30}, group="drone")

    # --- warm pad bed ---
    pad_weights = [0.95, 0.9, 0.82, 0.68, 0.56]
    pad_section = [(1, 0.84), (5, 0.94), (13, 1.0), (21, 1.02)]
    for s0, nb, ch in chord_runs(chords):
        t0 = s0 * bar
        hold = nb * bar
        sc = section_scale(s0 + 1, pad_section)
        for i, nn in enumerate(pad_voic[ch]):
            w = pad_weights[i % len(pad_weights)]
            pan = (-0.30 + 0.60 * i / 4.0) * 0.85
            sig = warm_pad(nf(nn), dur=hold + 0.24, vel=1.0, attack=0.55, release=0.9, bright=0.34,
                           seed=loop.seed(), voices=3, width=0.40, pan=float(pan), sub=0.32)
            loop.add(sig, t0 - 0.24, gain=0.152 * sc * w, sends={"hall": 0.30}, group="pad")

    # --- low bowed roots (soft cello/bass cushion) ---
    low_section = [(1, 0.0), (3, 0.60), (5, 0.82), (13, 0.94), (21, 1.0)]
    for s0, nb, ch in chord_runs(chords):
        sc = section_scale(s0 + 1, low_section)
        if sc <= 0:
            continue
        root = pad_voic[ch][0]
        sig = bowed(nf(root), dur=nb * bar + 0.10, kind="cello", vel=1.0, bright=0.24, attack=0.30,
                    release=0.6, vibrato=0.0018, voices=3, width=0.25, seed=loop.seed(), pan=0.0, noise_g=0.02)
        loop.add(sig, s0 * bar - 0.06, gain=0.11 * sc, sends={"hall": 0.24}, group="low_strings")

    # --- harp arpeggios (wandering 8ths) ---
    pat5 = [0, 2, 1, 3, 2, 4, 3, 1]
    pat6 = [1, 3, 2, 4, 3, 5, 4, 2]
    accents = [0.85, 0.62, 0.70, 0.62, 0.80, 0.62, 0.70, 0.64]
    for bar1 in range(1, 25):
        ch = chords[bar1 - 1]
        hnotes = harp_notes[ch]
        pat = pat6 if len(hnotes) == 6 else pat5
        if bar1 <= 2:
            # sparse intro: 6 gentle notes, room to breathe
            for k, (beat, idx) in enumerate(zip([0.0, 0.5, 1.0, 1.5, 2.5, 3.0], [0, 1, 2, 3, 2, 1])):
                nn = hnotes[pat[idx]]
                sig = pluck(nf(nn), dur=2.1, kind="harp", vel=0.56, bright=0.60, seed=loop.seed(), pan=-0.24)
                loop.add(sig, tp(bar1, beat), gain=0.21, sends={"hall": 0.40, "room": 0.08}, group="harp")
        else:
            sc = 0.88 if bar1 <= 4 else 1.0
            for k in range(8):
                nn = hnotes[pat[k]]
                vel = accents[k] * sc * (1.0 + float(loop.rng.normal(0, 0.025)))
                sig = pluck(nf(nn), dur=1.85, kind="harp", vel=float(np.clip(vel, 0.2, 1.0)), bright=0.62,
                            seed=loop.seed(), pan=-0.24)
                loop.add(sig, tp(bar1, k * 0.5), gain=0.198, sends={"hall": 0.38, "room": 0.08}, group="harp")

    # --- lute melody ---
    def add_lute(bar1, beat, nn, vel, gain=0.395, dur=2.0, bright=0.66, pan=0.12):
        sig = pluck(nf(nn), dur=dur, kind="lute", vel=vel, bright=bright, seed=loop.seed(), pan=pan)
        loop.add(sig, tp(bar1, beat), gain=gain, sends={"hall": 0.38, "room": 0.06}, group="lute")

    for bt, nn, v in [(2.0, "B4", 0.64), (2.5, "A4", 0.62), (3.0, "G4", 0.66), (3.5, "D4", 0.72)]:
        add_lute(4, bt, nn, v, gain=0.34, bright=0.62)

    melody = [
        # A (bars 5-12)
        (5, 0.0, "A4", .88), (5, 1.5, "B4", .70), (5, 2.0, "C5", .86), (5, 3.0, "B4", .70), (5, 3.5, "A4", .72),
        (6, 0.0, "G4", .84), (6, 1.0, "E4", .68), (6, 1.5, "G4", .70), (6, 2.0, "C5", .86), (6, 3.0, "B4", .72), (6, 3.5, "G4", .68),
        (7, 0.0, "D5", .90), (7, 1.0, "B4", .72), (7, 1.5, "G4", .80), (7, 2.5, "A4", .70), (7, 3.0, "B4", .82),
        (8, 0.0, "A4", .88), (8, 1.5, "F#4", .70), (8, 2.0, "E4", .68), (8, 2.5, "F#4", .70), (8, 3.0, "A4", .82),
        (9, 0.0, "C5", .86), (9, 1.0, "A4", .70), (9, 1.5, "E4", .68), (9, 2.0, "A4", .82), (9, 3.0, "C5", .74), (9, 3.5, "B4", .72),
        (10, 0.0, "B4", .88), (10, 1.5, "G4", .70), (10, 2.0, "E4", .80), (10, 3.0, "G4", .70), (10, 3.5, "B4", .74),
        (11, 0.0, "A4", .84), (11, 1.0, "C5", .76), (11, 1.5, "A4", .70), (11, 2.0, "F4", .80), (11, 3.0, "A4", .72), (11, 3.5, "C5", .78),
        (12, 0.0, "B4", .88), (12, 1.5, "D5", .78), (12, 2.0, "B4", .72), (12, 2.5, "A4", .70), (12, 3.0, "G4", .70), (12, 3.5, "A4", .74),
        # B (bars 13-20)
        (13, 0.0, "E4", .82), (13, 1.0, "G4", .70), (13, 1.5, "C5", .84), (13, 2.5, "B4", .72), (13, 3.0, "G4", .80),
        (14, 0.0, "D5", .88), (14, 1.0, "B4", .72), (14, 1.5, "A4", .70), (14, 2.0, "G4", .80), (14, 3.0, "B4", .72), (14, 3.5, "D5", .78),
        (15, 0.0, "E5", .90), (15, 1.5, "C5", .76), (15, 2.0, "A4", .82), (15, 3.0, "B4", .74), (15, 3.5, "C5", .78),
        (16, 0.0, "B4", .84), (16, 1.0, "G4", .70), (16, 1.5, "E4", .68), (16, 2.0, "G4", .70), (16, 2.5, "B4", .74), (16, 3.0, "D5", .84),
        (17, 0.0, "C5", .86), (17, 1.0, "A4", .72), (17, 1.5, "F4", .70), (17, 2.0, "A4", .80), (17, 3.0, "C5", .76), (17, 3.5, "D5", .80),
        (18, 0.0, "E5", .90), (18, 1.5, "D5", .76), (18, 2.0, "C5", .84), (18, 3.0, "G4", .78),
        (19, 0.0, "F#4", .72), (19, 0.5, "A4", .74), (19, 1.0, "D5", .86), (19, 2.0, "E5", .80), (19, 2.5, "D5", .78), (19, 3.0, "A4", .72), (19, 3.5, "F#4", .70),
        (20, 0.0, "E4", .80), (20, 1.0, "G4", .70), (20, 1.5, "B4", .74), (20, 2.0, "D5", .86), (20, 3.0, "B4", .74), (20, 3.5, "A4", .72),
        # C (bars 21-24)
        (21, 0.0, "A4", .88), (21, 1.5, "B4", .72), (21, 2.0, "C5", .86), (21, 3.0, "E5", .86),
        (22, 0.0, "C5", .86), (22, 1.0, "A4", .72), (22, 1.5, "C5", .76), (22, 2.0, "D5", .86), (22, 3.0, "C5", .76), (22, 3.5, "A4", .70),
        (23, 0.0, "B4", .86), (23, 1.0, "D5", .78), (23, 1.5, "B4", .72), (23, 2.0, "A4", .82), (23, 3.0, "G4", .80),
        (24, 0.0, "E4", .80), (24, 1.0, "A4", .84), (24, 2.0, "E4", .70), (24, 2.5, "D4", .68), (24, 3.0, "E4", .72), (24, 3.5, "A4", .76),
    ]
    for b, bt, nn, v in melody:
        add_lute(b, bt, nn, v)

    # --- soft "oo" choir in the B section (bars 13-20) for mystery ---
    for bar1 in range(13, 21):
        ch = chords[bar1 - 1]
        t0 = (bar1 - 1) * bar
        for i, nn in enumerate(choir_b[ch]):
            sig = choir_note(nf(nn), dur=bar + 0.35, vel=1.0, vowel="oo", attack=0.85, release=1.35,
                             seed=loop.seed(), voices=4, width=0.65, pan=-0.25 + 0.25 * i, bright=0.36)
            loop.add(sig, t0 - 0.35, gain=0.085 * [1.0, 0.88, 0.76][i], sends={"hall": 0.50}, group="choir")

    # --- soft hand drums ---
    main_pat = [(0, True, 0.68), (3, False, 0.28), (6, False, 0.42), (8, True, 0.55),
                (11, False, 0.30), (13, True, 0.28), (14, False, 0.46), (15, False, 0.25)]
    alt_pat = [(0, True, 0.68), (3, False, 0.30), (6, False, 0.42), (8, True, 0.52),
               (10, False, 0.26), (11, False, 0.30), (13, True, 0.30), (14, False, 0.48), (15, False, 0.26)]
    intro1 = [(0, True, 0.45), (8, True, 0.32), (14, False, 0.20)]
    intro2 = [(0, True, 0.55), (6, False, 0.32), (8, True, 0.42), (14, False, 0.36)]

    def add_frame(bar1, step, center, vel, gain_c=0.70, gain_e=0.62, tscale=1.0):
        sd = loop.seed()
        t0 = (bar1 - 1) * bar + step * sixteenth + float(loop.rng.normal(0.0, 0.0022))
        v = float(np.clip(vel * tscale * (1.0 + loop.rng.normal(0.0, 0.03)), 0.05, 1.0))
        if center:
            sig = frame_drum(vel=v, center=True, seed=sd, pan=0.06)
            loop.add(sig, t0, gain=gain_c, sends={"hall": 0.18, "room": 0.15}, group="drums")
        else:
            sig = frame_drum(vel=v, center=False, seed=sd, pan=0.27)
            loop.add(sig, t0, gain=gain_e, sends={"hall": 0.22, "room": 0.12}, group="drums")

    for bar1 in range(1, 25):
        if bar1 <= 2:
            for step, c, v in intro1:
                add_frame(bar1, step, c, v, tscale=0.88)
        elif bar1 <= 4:
            for step, c, v in intro2:
                add_frame(bar1, step, c, v, tscale=0.92)
        else:
            pat = alt_pat if 13 <= bar1 <= 20 else main_pat
            sc = 0.90 if bar1 <= 12 else (1.0 if bar1 <= 20 else 1.03)
            for step, c, v in pat:
                add_frame(bar1, step, c, v, tscale=sc)

    # --- soft rattle / shaker 8ths ---
    sh_vel = [0.42, 0.22, 0.34, 0.24, 0.40, 0.22, 0.34, 0.26]
    for bar1 in range(1, 25):
        if bar1 <= 2:
            steps = [0, 8]
        elif bar1 <= 4:
            steps = [0, 4, 8, 12]
        else:
            steps = [0, 2, 4, 6, 8, 10, 12, 14]
        sc = 0.85 if bar1 <= 4 else (1.0 if bar1 <= 12 else 1.06)
        for j, step in enumerate(steps):
            v = sh_vel[(step // 2) % 8] if (bar1 > 4) else (0.34 if step in (0, 8) else 0.24)
            v *= sc * (1.0 + float(loop.rng.normal(0.0, 0.04)))
            t0 = (bar1 - 1) * bar + step * sixteenth + float(loop.rng.normal(0.0, 0.002))
            sig = shaker(vel=float(np.clip(v, 0.05, 0.7)), seed=loop.seed(), pan=0.33, dur=0.11,
                         lo=2600.0, hi=7200.0, attack=0.005, decay=0.032)
            loop.add(sig, t0, gain=0.42, sends={"hall": 0.16, "room": 0.10}, group="shaker")

    # --- very soft distant chimes + night air ---
    for (b, bt, nn, g, pan) in [(1, 0.0, "A4", 0.100, 0.22), (13, 0.0, "E5", 0.115, -0.22), (21, 0.0, "A4", 0.120, 0.18)]:
        ch = bell(nf(nn), dur=3.2, kind="chime", vel=1.0, bright=0.60, seed=loop.seed(), pan=pan, cutoff=7200.0, strike=0.04)
        loop.add(ch, tp(b, bt), gain=g, sends={"hall": 0.62}, group="chimes")

    rng = np.random.default_rng(1250)
    T = loop.duration
    tt = np.arange(loop.n, dtype=np.float64) / SR
    air = band_noise(loop.n, rng, 170.0, 1100.0, order=1.15, stereo=True, linear=False)
    lfo = (0.58 + 0.24 * np.sin(2.0 * math.pi * 4.0 * tt / T + 0.6) + 0.18 * np.sin(2.0 * math.pi * 9.0 * tt / T + 1.7))
    loop.add_full(air * lfo[:, None], gain=0.015, sends={"hall": 0.34}, group="air")

    return loop.render(debug=bool(os.environ.get("OATHFALL_MIX_DEBUG"))), "OATHFALL — The Long Road (World Map)"


def battle_track():
    """battle.ogg — 104 BPM, 32 bars: tense, driving combat loop in D minor."""
    bpm = 104.0
    spb = 60.0 / bpm
    bar = 4.0 * spb
    s16 = spb * 0.25
    n_bars = 32
    duration = n_bars * bar
    buses = {
        "hall": (make_ir(1301, rt60=2.15, predelay=0.020, bright=4000, low_cut=100), 0.95),
        "room": (make_ir(1302, rt60=0.95, predelay=0.006, bright=3500, low_cut=145), 0.62),
        "big": (make_ir(1303, rt60=2.75, predelay=0.030, bright=3000, low_cut=80), 0.92),
    }
    loop = LoopMix("battle", duration, buses, seed=1300, tone_high_db=4.2, tone_lowmid_db=-2.0,
                   tone_high_fc=1550.0, tone_lowmid_fc=280.0, tone_mid_db=1.8, tone_mid_fc=2100.0)

    def tp(bar1, beat=0.0):
        return ((bar1 - 1) * 4.0 + beat) * spb

    def ts(bar1, step):
        return ((bar1 - 1) * 16.0 + step) * s16

    chords = ["Dm", "Dm", "Bb", "C",
              "Dm", "Dm", "Bb", "C", "Dm", "F", "Gm", "A",
              "Bb", "C", "Dm", "Dm", "Gm", "Bb", "C", "A",
              "Dm", "Dm", "Bb", "C", "Dm", "F", "Gm", "A",
              "Bb", "C", "Dm", "A"]
    pad_voic = {
        "Dm": ["D3", "A3", "D4", "F4"],
        "Bb": ["Bb2", "F3", "Bb3", "D4"],
        "C": ["C3", "G3", "C4", "E4"],
        "F": ["F3", "C4", "F4", "A4"],
        "Gm": ["G2", "D3", "G3", "Bb3", "D4"],
        "A": ["A2", "E3", "A3", "C#4", "E4"],
    }
    root_note = {"Dm": "D2", "Bb": "Bb1", "C": "C2", "F": "F2", "Gm": "G2", "A": "A1"}

    # --- sustained string pad (comes in gently during intro, fuller later) ---
    pad_weights = [0.95, 0.9, 0.82, 0.68, 0.56]
    pad_section = [(1, 0.55), (5, 0.86), (13, 0.95), (21, 1.0), (29, 1.03)]
    for s0, nb, ch in chord_runs(chords):
        t0 = s0 * bar
        hold = nb * bar
        sc = section_scale(s0 + 1, pad_section)
        for i, nn in enumerate(pad_voic[ch]):
            w = pad_weights[i % len(pad_weights)]
            pan = (-0.30 + 0.60 * i / max(1, len(pad_voic[ch]) - 1)) * 0.8
            sig = warm_pad(nf(nn), dur=hold + 0.24, vel=1.0, attack=0.36, release=0.48, bright=0.50,
                           seed=loop.seed(), voices=3, width=0.4, pan=float(pan), sub=0.28)
            loop.add(sig, t0 - 0.22, gain=0.120 * sc * w, sends={"hall": 0.27, "big": 0.15}, group="pad")

    # --- driving 16th-note low string ostinato ---
    pat_a = [0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 1, 0, 2]
    pat_b = [0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 1, 0, 0, 2, 1]
    acc = [1.0, 0.52, 0.68, 0.55, 0.88, 0.52, 0.68, 0.58,
           0.94, 0.52, 0.68, 0.55, 0.88, 0.58, 0.72, 0.64]
    ost_section = [(1, 0.80), (3, 0.88), (5, 1.0), (13, 1.04), (21, 1.06), (29, 1.08)]
    for bar1 in range(1, 33):
        ch = chords[bar1 - 1]
        root = nf(root_note[ch])
        pat = pat_a if bar1 % 2 == 1 else pat_b
        sc = section_scale(bar1, ost_section)
        for step in range(16):
            sem = pat[step]
            if sem == 0:
                tf = root
            elif sem == 1:
                tf = root * 1.4983
            else:
                tf = root * 2.0
            vel = acc[step] * sc
            if sem == 2:
                vel *= 0.93
            t0 = ts(bar1, step) + float(loop.rng.normal(0.0, 0.0018))
            vlo = float(np.clip(vel * (1.0 + loop.rng.normal(0.0, 0.025)), 0.1, 1.0))
            lo = spiccato(tf, dur=0.155, vel=vlo, bright=0.58, seed=loop.seed(), pan=-0.14)
            hi = spiccato(tf * 2.0, dur=0.155, vel=vlo, bright=0.60, seed=loop.seed(), pan=0.14)
            loop.add(lo, t0, gain=0.400 * sc, sends={"room": 0.10, "hall": 0.12, "big": 0.08}, group="ostinato")
            loop.add(hi, t0, gain=0.240 * sc, sends={"room": 0.14, "hall": 0.16}, group="ostinato")

    # --- horn swells ---
    def swell(bar1, beat, beats, notes, vel, bright):
        d = beats * spb
        atk = float(np.clip(d * 0.28, 0.08, 0.46))
        rel = float(np.clip(d * 0.22, 0.14, 0.40))
        for i, nn in enumerate(notes):
            sig = horn(nf(nn), dur=d * 0.93, vel=1.0, attack=atk, release=rel, bright=bright + 0.06, swell_arc=0.18,
                       seed=loop.seed(), pan=-0.24 if i % 2 == 0 else 0.24, voices=2, sub=0.23)
            loop.add(sig, tp(bar1, beat), gain=0.275 * vel, sends={"hall": 0.28, "big": 0.34}, group="horns")

    horn_swells = [
        (3, 0, 4, ["Bb2", "F3"], .56, .48), (4, 0, 4, ["C3", "G3"], .60, .52),
        (5, 0, 6, ["D3", "A3"], .70, .56), (7, 0, 4, ["Bb2", "F3"], .66, .55),
        (8, 0, 4, ["C3", "G3"], .70, .58), (9, 0, 6, ["D3", "A3"], .78, .62),
        (11, 0, 4, ["G3", "D4"], .76, .62), (12, 0, 4, ["A2", "E3"], .82, .65),
        (13, 0, 6, ["Bb2", "F3"], .80, .60), (15, 0, 6, ["D3", "A3"], .80, .60),
        (17, 0, 6, ["G2", "D3"], .80, .62), (19, 0, 4, ["C3", "G3"], .82, .64),
        (20, 0, 4, ["A2", "E3"], .86, .66), (21, 0, 6, ["D3", "A3"], .88, .66),
        (23, 0, 4, ["Bb2", "F3"], .82, .62), (24, 0, 4, ["C3", "G3"], .85, .64),
        (25, 0, 6, ["D3", "A3"], .88, .68), (27, 0, 4, ["G3", "D4"], .84, .65),
        (28, 0, 4, ["A2", "E3"], .86, .66), (29, 0, 4, ["Bb2", "F3"], .88, .66),
        (30, 0, 4, ["C3", "G3"], .88, .66), (31, 0, 4, ["D3", "A3"], .88, .68),
        (32, 0, 4, ["A2", "E3"], .90, .70),
    ]
    for args in horn_swells:
        swell(*args)

    # --- bowed melody in A' (bars 21-28) ---
    melody = [
        (21, 0.0, 1.5, "D4"), (21, 1.5, 0.5, "E4"), (21, 2.0, 1.0, "F4"), (21, 3.0, 1.0, "A4"),
        (22, 0.0, 1.5, "G4"), (22, 1.5, 0.5, "F4"), (22, 2.0, 1.0, "E4"), (22, 3.0, 1.0, "D4"),
        (23, 0.0, 1.5, "F4"), (23, 1.5, 0.5, "G4"), (23, 2.0, 1.5, "A4"), (23, 3.5, 0.5, "F4"),
        (24, 0.0, 1.5, "E4"), (24, 1.5, 0.5, "G4"), (24, 2.0, 1.5, "C5"), (24, 3.5, 0.5, "B4"),
        (25, 0.0, 1.0, "A4"), (25, 1.0, 0.5, "G4"), (25, 1.5, 0.5, "F4"), (25, 2.0, 1.0, "E4"), (25, 3.0, 1.0, "D4"),
        (26, 0.0, 1.5, "C4"), (26, 1.5, 0.5, "F4"), (26, 2.0, 2.0, "A4"),
        (27, 0.0, 1.0, "Bb4"), (27, 1.0, 1.0, "A4"), (27, 2.0, 1.0, "G4"), (27, 3.0, 1.0, "D4"),
        (28, 0.0, 2.0, "E4"), (28, 2.0, 1.0, "C#4"), (28, 3.0, 1.0, "A3"),
    ]
    for bar1, beat, beats, nn in melody:
        d = beats * spb
        sig = bowed(nf(nn), dur=d * 0.94, kind="cello", vel=1.0, bright=0.52, attack=min(0.10, 0.45 * d),
                    release=0.18, vibrato=0.003, voices=2, width=0.3, seed=loop.seed(), pan=0.08, noise_g=0.03)
        loop.add(sig, tp(bar1, beat), gain=0.350, sends={"hall": 0.34, "big": 0.14}, group="melody")

    # --- percussion ---
    def add_war(bar1, step, vel, gain=0.50, jitter=0.0022, pan=0.0, seed_pan=0.0, group="drums", big=0.12):
        sd = loop.seed()
        v = float(np.clip(vel * (1.0 + loop.rng.normal(0.0, 0.03)), 0.08, 1.0))
        sig = war_drum(vel=v, style="battle", seed=sd, pan=pan)
        t0 = ts(bar1, step) + float(loop.rng.normal(0.0, jitter))
        loop.add(sig, t0, gain=gain, sends={"hall": 0.14, "big": big, "room": 0.08}, group=group)

    def add_fc(bar1, step, vel, gain=0.42):
        sd = loop.seed()
        v = float(np.clip(vel * (1.0 + loop.rng.normal(0.0, 0.035)), 0.05, 1.0))
        sig = frame_drum(vel=v, center=True, seed=sd, pan=0.05)
        t0 = ts(bar1, step) + float(loop.rng.normal(0.0, 0.0025))
        loop.add(sig, t0, gain=gain, sends={"hall": 0.15, "room": 0.16}, group="drums")

    def add_fe(bar1, step, vel, gain=0.58, pan=0.27):
        sd = loop.seed()
        v = float(np.clip(vel * (1.0 + loop.rng.normal(0.0, 0.045)), 0.05, 1.0))
        sig = frame_drum(vel=v, center=False, seed=sd, pan=pan)
        t0 = ts(bar1, step) + float(loop.rng.normal(0.0, 0.0025))
        loop.add(sig, t0, gain=gain, sends={"hall": 0.19, "room": 0.14}, group="drums")

    def add_taiko(bar1, step, vel, gain=0.44, pan=0.0):
        sd = loop.seed()
        v = float(np.clip(vel * (1.0 + loop.rng.normal(0.0, 0.035)), 0.05, 1.0))
        sig = war_drum(vel=v, style="taiko", seed=sd, pan=pan)
        t0 = ts(bar1, step) + float(loop.rng.normal(0.0, 0.0025))
        loop.add(sig, t0, gain=gain, sends={"hall": 0.16, "room": 0.10, "big": 0.08}, group="drums")

    def add_shk(bar1, step, vel, gain=0.72, pan=0.34):
        v = float(np.clip(vel * (1.0 + loop.rng.normal(0.0, 0.05)), 0.04, 0.8))
        sig = shaker(vel=v, seed=loop.seed(), pan=pan, dur=0.10, lo=2800.0, hi=7600.0, attack=0.005, decay=0.030)
        t0 = ts(bar1, step) + float(loop.rng.normal(0.0, 0.002))
        loop.add(sig, t0, gain=gain, sends={"hall": 0.14, "room": 0.10}, group="shaker")

    for bar1 in range(1, 33):
        if bar1 <= 2:
            add_war(bar1, 0, 1.0, gain=0.55)
            add_war(bar1, 8, 0.90, gain=0.55)
            add_fc(bar1, 4, 0.42)
            add_fc(bar1, 12, 0.48)
            add_fe(bar1, 15, 0.36)
        elif bar1 <= 4:
            for st, vv in [(0, 1.0), (6, .62), (8, .88), (14, .68)]:
                add_war(bar1, st, vv, gain=0.55)
            for st, vv in [(4, .50), (12, .55)]:
                add_fc(bar1, st, vv)
            for st, vv in [(2, .30), (5, .38), (7, .34), (11, .44), (15, .48)]:
                add_fe(bar1, st, vv)
        else:
            for st, vv in [(0, 1.0), (6, .68), (8, .90), (14, .72)]:
                add_war(bar1, st, vv)
            for st, vv in [(4, .58), (12, .62)]:
                add_fc(bar1, st, vv)
            for st, vv in [(2, .32), (5, .42), (7, .36), (9, .34), (11, .48), (13, .42), (15, .56)]:
                add_fe(bar1, st, vv)
            if bar1 >= 13:
                for st, vv in [(3, .40), (10, .46), (13, .42)]:
                    add_taiko(bar1, st, vv, pan=-0.18 if st == 3 else 0.18)
        # phrase-end drum fills
        if bar1 in (4, 12, 20, 28, 32):
            k = 1.0 if bar1 != 32 else 1.08
            for j, (st, vv) in enumerate([(12, .50), (13, .58), (14, .70), (15, .86)]):
                add_taiko(bar1, st, vv * k, gain=0.42, pan=-0.28 + 0.18 * j)
            add_war(bar1, 15, 0.72 * k, gain=0.48)
        # soft rattle / shaker
        if bar1 <= 2:
            for st in (0, 4, 8, 12):
                add_shk(bar1, st, 0.34)
        elif bar1 <= 4:
            for st in (0, 2, 4, 6, 8, 10, 12, 14):
                add_shk(bar1, st, 0.24 + (0.18 if st in (4, 12) else 0.0))
        else:
            for st in (0, 2, 4, 6, 8, 10, 12, 14):
                vv = 0.26 + (0.14 if st in (4, 12) else 0.0) + (0.05 if st == 8 else 0.0)
                add_shk(bar1, st, vv)
            if bar1 >= 13:
                for st in (3, 7, 11, 15):
                    add_shk(bar1, st, 0.16, gain=0.55)

    # --- deep section booms + distant gong accents ---
    for bar1, bg, gg in [(1, 0.0, 0.160), (5, 0.12, 0.175), (13, 0.15, 0.190), (21, 0.16, 0.200), (29, 0.15, 0.190)]:
        if bg > 0:
            sig = war_drum(vel=1.0, style="boss", seed=loop.seed(), pan=0.0)
            loop.add(sig, tp(bar1, 0.0), gain=bg, sends={"hall": 0.14, "big": 0.22}, group="drums")
        gong = bell(nf("D3"), dur=4.8, kind="gong", vel=1.0, bright=0.40, seed=loop.seed(), pan=-0.12,
                    cutoff=3600.0, strike=0.09, beating=0.0014)
        loop.add(gong, tp(bar1, 0.0), gain=gg, sends={"big": 0.55, "hall": 0.22}, group="gong")

    return loop.render(debug=bool(os.environ.get("OATHFALL_MIX_DEBUG"))), "OATHFALL — Iron Verdict (Battle)"


def boss_track():
    """boss.ogg — 120 BPM, 36 bars: heavier, darker final-boss variant in C minor."""
    bpm = 120.0
    spb = 60.0 / bpm
    bar = 4.0 * spb
    s16 = spb * 0.25
    n_bars = 36
    duration = n_bars * bar
    buses = {
        "hall_big": (make_ir(1401, rt60=3.0, predelay=0.028, bright=3000, low_cut=90), 0.95),
        "room": (make_ir(1402, rt60=1.0, predelay=0.006, bright=3000, low_cut=120), 0.62),
        "crypt": (make_ir(1403, rt60=4.2, predelay=0.040, bright=2100, low_cut=70), 0.95),
    }
    loop = LoopMix("boss", duration, buses, seed=1400, tone_high_db=4.5, tone_lowmid_db=-2.4,
                   tone_high_fc=1550.0, tone_lowmid_fc=280.0, tone_mid_db=2.2, tone_mid_fc=2000.0)

    def tp(bar1, beat=0.0):
        return ((bar1 - 1) * 4.0 + beat) * spb

    def ts(bar1, step):
        return ((bar1 - 1) * 16.0 + step) * s16

    chords = ["Cm", "Cm", "Ab", "G",
              "Cm", "Cm", "Ab", "G", "Cm", "Eb", "Db", "G",
              "Ab", "Bb", "Cm", "Cm", "Ab", "Fm", "Db", "G",
              "Cm", "Eb", "Ab", "G", "Fm", "Db", "G", "G",
              "Cm", "Cm", "Ab", "G", "Cm", "Eb", "Db", "G"]
    pad_voic = {
        "Cm": ["C2", "G2", "C3", "Eb3", "G3"],
        "Db": ["Db2", "Ab2", "Db3", "F3", "Ab3"],
        "Eb": ["Eb2", "Bb2", "Eb3", "G3", "Bb3"],
        "Ab": ["Ab2", "Eb3", "Ab3", "C4", "Eb4"],
        "G": ["G2", "D3", "G3", "B3", "D4"],
        "Bb": ["Bb2", "F3", "Bb3", "D4", "F4"],
        "Fm": ["F2", "C3", "F3", "Ab3", "C4"],
    }
    choir_voic = {
        "Cm": ["C3", "G3", "C4", "Eb4", "G4"],
        "Db": ["Db3", "Ab3", "Db4", "F4", "Ab4"],
        "Eb": ["Eb3", "Bb3", "Eb4", "G4", "Bb4"],
        "Ab": ["Ab3", "C4", "Eb4", "Ab4", "C5"],
        "G": ["G3", "B3", "D4", "G4", "B4"],
        "Bb": ["Bb3", "D4", "F4", "Bb4", "D5"],
        "Fm": ["F3", "C4", "F4", "Ab4", "C5"],
    }
    root_note = {"Cm": "C2", "Db": "Db2", "Eb": "Eb2", "Ab": "Ab2", "G": "G2", "Bb": "Bb2", "Fm": "F2"}

    # --- dark warm pad bed ---
    pad_weights = [0.95, 0.9, 0.82, 0.68, 0.56]
    pad_section = [(1, 0.82), (5, 0.92), (13, 0.97), (21, 0.95), (25, 1.0), (29, 1.04)]
    for s0, nb, ch in chord_runs(chords):
        t0 = s0 * bar
        hold = nb * bar
        sc = section_scale(s0 + 1, pad_section)
        for i, nn in enumerate(pad_voic[ch]):
            w = pad_weights[i % len(pad_weights)]
            pan = (-0.30 + 0.60 * i / max(1, len(pad_voic[ch]) - 1)) * 0.8
            sig = warm_pad(nf(nn), dur=hold + 0.25, vel=1.0, attack=0.55, release=0.85, bright=0.33,
                           seed=loop.seed(), voices=3, width=0.38, pan=float(pan), sub=0.35)
            loop.add(sig, t0 - 0.24, gain=0.150 * sc * w, sends={"hall_big": 0.24, "crypt": 0.14}, group="pad")

    # --- choir-like minor pad: section-dependent vowel, dynamics, merged runs ---
    def choir_params(bar1):
        if bar1 <= 4:
            return 0.30, "oo", 0.38, 0.9, 1.5
        if bar1 <= 12:
            return 0.72, "oh", 0.47, 0.8, 1.4
        if bar1 <= 20:
            return 0.90, "oh", 0.51, 0.65, 1.3
        if bar1 <= 24:
            return 0.98, "oh", 0.53, 0.65, 1.35
        if bar1 <= 28:
            return 1.0, "ah", 0.55, 0.65, 1.35
        return 1.04, "ah", 0.57, 0.55, 1.25

    cweights = [0.95, 0.9, 0.82, 0.72, 0.64]
    for s0, nb, ch in chord_runs(chords):
        bar1 = s0 + 1
        sc, vowel, bright, atk, rel = choir_params(bar1)
        t0 = s0 * bar
        hold = nb * bar
        pre = 0.34
        for i, nn in enumerate(choir_voic[ch]):
            w = cweights[i % len(cweights)]
            pan = -0.30 + 0.60 * i / max(1, len(choir_voic[ch]) - 1)
            sig = choir_note(nf(nn), dur=hold + pre, vel=1.0, vowel=vowel, attack=atk, release=rel,
                             seed=loop.seed(), voices=4, width=0.66, pan=float(pan), bright=bright)
            loop.add(sig, t0 - pre, gain=0.145 * sc * w, sends={"crypt": 0.55, "hall_big": 0.16}, group="choir")

    # --- deep driving 16th-note string ostinato ---
    pat_a = [0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 1, 2, 1]
    pat_b = [0, 0, 1, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 2, 1]
    acc = [1.0, 0.50, 0.66, 0.52, 0.90, 0.50, 0.66, 0.56,
           0.96, 0.50, 0.66, 0.52, 0.90, 0.56, 0.72, 0.64]
    ost_section = [(1, 0.86), (5, 1.0), (13, 1.04), (23, 1.05), (29, 1.09)]
    for bar1 in range(1, 37):
        ch = chords[bar1 - 1]
        root = nf(root_note[ch])
        half_time = bar1 in (21, 22)
        if half_time:
            sc = 0.72
            steps = list(range(0, 16, 2))
            tones = [0, 0, 0, 1, 0, 0, 2, 1]
            vels = [1.0, 0.62, 0.80, 0.62, 0.90, 0.62, 0.78, 0.66]
        else:
            sc = section_scale(bar1, ost_section)
            steps = list(range(16))
            pat = pat_a if bar1 % 2 == 1 else pat_b
            tones = pat
            vels = acc
        for si, step in enumerate(steps):
            sem = tones[si]
            if sem == 0:
                tf = root
            elif sem == 1:
                tf = root * 1.4983
            else:
                tf = root * 2.0
            vel = vels[si] * sc * (0.93 if sem == 2 else 1.0)
            t0 = ts(bar1, step) + float(loop.rng.normal(0.0, 0.0016))
            vlo = float(np.clip(vel * (1.0 + loop.rng.normal(0.0, 0.025)), 0.1, 1.0))
            lo = spiccato(tf, dur=0.135, vel=vlo, bright=0.58, seed=loop.seed(), pan=-0.14)
            hi = spiccato(tf * 2.0, dur=0.135, vel=vlo, bright=0.58, seed=loop.seed(), pan=0.14)
            ost_g = 0.72 if half_time else 1.0
            loop.add(lo, t0, gain=0.425 * sc * ost_g, sends={"room": 0.10, "hall_big": 0.10, "crypt": 0.06}, group="ostinato")
            loop.add(hi, t0, gain=0.255 * sc * ost_g, sends={"room": 0.12, "hall_big": 0.14}, group="ostinato")

    # --- ominous low horn motif (bars 5-8, reprised at 29-32) ---
    motif = [(0.0, 1.5, "C3", .95), (1.5, 0.5, "Eb3", .82), (2.0, 1.0, "G3", .90), (3.0, 1.0, "Ab3", .86),
             (4.0, 2.0, "G3", .95), (6.0, 1.0, "Eb3", .82), (7.0, 1.0, "C3", .85),
             (8.0, 1.5, "Ab2", .95), (9.5, 0.5, "C3", .82), (10.0, 1.0, "Eb3", .88), (11.0, 1.0, "C3", .80),
             (12.0, 2.0, "G2", .98), (14.0, 1.0, "D3", .86), (15.0, 1.0, "G2", .90)]

    def add_motif(start_bar1, gain_scale):
        for i, (relbeat, beats, nn, v) in enumerate(motif):
            d = beats * spb
            sig = horn(nf(nn), dur=d * 0.88, vel=1.0, attack=min(0.085, 0.32 * d), release=0.16,
                       bright=0.53, swell_arc=0.14, seed=loop.seed(),
                       pan=-0.14 if relbeat < 8 else (0.10 if relbeat < 12 else -0.06), voices=2, sub=0.27)
            loop.add(sig, tp(start_bar1, 0.0) + relbeat * spb, gain=0.440 * gain_scale * v,
                     sends={"hall_big": 0.26, "crypt": 0.20}, group="horn_motif")

    add_motif(5, 1.0)
    add_motif(29, 1.13)

    # --- supporting horn swells ---
    def swell(bar1, beat, beats, notes, vel, bright):
        d = beats * spb
        atk = float(np.clip(d * 0.28, 0.09, 0.46))
        rel = float(np.clip(d * 0.22, 0.14, 0.38))
        for i, nn in enumerate(notes):
            sig = horn(nf(nn), dur=d * 0.93, vel=1.0, attack=atk, release=rel, bright=bright + 0.06, swell_arc=0.20,
                       seed=loop.seed(), pan=-0.24 if i % 2 == 0 else 0.24, voices=2, sub=0.25)
            loop.add(sig, tp(bar1, beat), gain=0.330 * vel, sends={"hall_big": 0.28, "crypt": 0.24}, group="horns")

    horn_swells = [
        (9, 0, 6, ["C3", "G3"], .80, .50), (11, 0, 4, ["Db3", "Ab3"], .82, .52),
        (13, 0, 6, ["Ab2", "Eb3"], .84, .52), (15, 0, 6, ["C3", "G3"], .86, .54),
        (17, 0, 6, ["Ab2", "F3"], .82, .50), (19, 0, 4, ["Db3", "Ab3"], .86, .54),
        (20, 0, 4, ["G2", "D3"], .90, .56), (21, 0, 8, ["C3", "G3"], .80, .48),
        (23, 0, 4, ["Ab2", "Eb3"], .84, .52), (24, 0, 4, ["G2", "D3"], .86, .54),
        (25, 0, 4, ["F2", "C3"], .86, .54), (26, 0, 4, ["Db3", "Ab3"], .88, .56),
        (27, 0, 8, ["G2", "D3"], .90, .58), (33, 0, 4, ["C3", "G3"], .88, .56),
        (34, 0, 4, ["Eb3", "Bb3"], .86, .54), (35, 0, 4, ["Db3", "Ab3"], .90, .58),
        (36, 0, 4, ["G2", "D3"], .92, .60),
    ]
    for args in horn_swells:
        swell(*args)

    # --- heavy drums ---
    def add_boss(bar1, step, vel, gain=0.47, jitter=0.0022, f0=None, extra_big=0.0, group="drums"):
        sd = loop.seed()
        v = float(np.clip(vel * (1.0 + loop.rng.normal(0.0, 0.03)), 0.08, 1.0))
        sig = war_drum(vel=v, style="boss", seed=sd, pan=0.0, f0=f0)
        t0 = ts(bar1, step) + float(loop.rng.normal(0.0, jitter))
        loop.add(sig, t0, gain=gain, sends={"room": 0.10, "hall_big": 0.12, "crypt": 0.06}, group=group)

    def add_taiko(bar1, step, vel, gain=0.45, pan=0.0):
        sd = loop.seed()
        v = float(np.clip(vel * (1.0 + loop.rng.normal(0.0, 0.035)), 0.05, 1.0))
        sig = war_drum(vel=v, style="taiko", seed=sd, pan=pan, f0=74.0)
        t0 = ts(bar1, step) + float(loop.rng.normal(0.0, 0.0025))
        loop.add(sig, t0, gain=gain, sends={"room": 0.12, "hall_big": 0.14, "crypt": 0.06}, group="drums")

    def add_fe(bar1, step, vel, gain=0.60, pan=0.28):
        sd = loop.seed()
        v = float(np.clip(vel * (1.0 + loop.rng.normal(0.0, 0.045)), 0.05, 1.0))
        sig = frame_drum(vel=v, center=False, seed=sd, pan=pan)
        t0 = ts(bar1, step) + float(loop.rng.normal(0.0, 0.0025))
        loop.add(sig, t0, gain=gain, sends={"room": 0.14, "hall_big": 0.16}, group="drums")

    def add_rattle(bar1, step, vel, gain=0.70):
        v = float(np.clip(vel * (1.0 + loop.rng.normal(0.0, 0.05)), 0.025, 0.8))
        sig = shaker(vel=v, seed=loop.seed(), pan=0.33, dur=0.075, lo=1700.0, hi=5600.0, attack=0.004, decay=0.024)
        t0 = ts(bar1, step) + float(loop.rng.normal(0.0, 0.002))
        loop.add(sig, t0, gain=gain, sends={"room": 0.10, "hall_big": 0.14}, group="rattle")

    r16 = [0.34, 0.14, 0.22, 0.14, 0.30, 0.14, 0.22, 0.16, 0.34, 0.14, 0.22, 0.14, 0.30, 0.14, 0.24, 0.18]
    r8 = [0.36, 0.20, 0.30, 0.20, 0.34, 0.20, 0.30, 0.22]

    for bar1 in range(1, 37):
        if bar1 in (21, 22):
            # half-time breakdown, then a fill back into the full groove
            add_boss(bar1, 0, 1.0)
            add_boss(bar1, 10, 0.72)
            add_taiko(bar1, 7, 0.46, pan=-0.15)
            for j, st in enumerate((0, 2, 4, 6, 8, 10, 12, 14)):
                add_rattle(bar1, st, r8[j], gain=0.55)
            if bar1 == 22:
                for j, (st, vv) in enumerate([(12, .50), (13, .58), (14, .70), (15, .86)]):
                    add_taiko(bar1, st, vv, pan=-0.26 + 0.17 * j)
                add_boss(bar1, 15, 0.74, gain=0.52)
            continue
        if bar1 <= 2:
            add_boss(bar1, 0, 1.0)
            add_boss(bar1, 8, 0.90)
            add_taiko(bar1, 4, 0.46, pan=0.18)
            add_taiko(bar1, 12, 0.50, pan=-0.18)
            for st in (0, 4, 8, 12):
                add_rattle(bar1, st, 0.34)
        elif bar1 <= 4:
            for st, vv in [(0, 1.0), (6, .62), (8, .90), (14, .66)]:
                add_boss(bar1, st, vv)
            for st, vv in [(4, .48), (10, .44), (12, .52)]:
                add_taiko(bar1, st, vv, pan=0.15 if st % 2 == 0 else -0.15)
            for j, st in enumerate((0, 2, 4, 6, 8, 10, 12, 14)):
                add_rattle(bar1, st, r8[j] * 0.9)
        else:
            for st, vv in [(0, 1.0), (6, .66), (8, .90), (14, .72)]:
                add_boss(bar1, st, vv)
            for st, vv in [(4, .52), (7, .40), (10, .50), (12, .56), (15, .58)]:
                add_taiko(bar1, st, vv, pan=-0.18 if st in (7, 15) else 0.18)
            for st, vv in [(2, .30), (5, .38), (9, .32), (11, .42), (13, .40)]:
                add_fe(bar1, st, vv)
            if bar1 <= 12:
                for j, st in enumerate((0, 2, 4, 6, 8, 10, 12, 14)):
                    add_rattle(bar1, st, r8[j] * 1.0)
            else:
                for st in range(16):
                    add_rattle(bar1, st, r16[st])
        # phrase-end fills
        if bar1 in (4, 12, 20, 28, 36):
            k = 1.08 if bar1 == 36 else 1.0
            for j, (st, vv) in enumerate([(12, .48), (13, .56), (14, .68), (15, .84)]):
                add_taiko(bar1, st, vv * k, pan=-0.26 + 0.17 * j)
            add_boss(bar1, 15, 0.72 * k, gain=0.50)

    # --- abyssal booms, gongs, crypt air ---
    for bar1, extra, gg in [(1, 0.15, 0.170), (13, 0.18, 0.190), (21, 0.19, 0.205), (29, 0.18, 0.190)]:
        big = war_drum(vel=1.0, style="boss", seed=loop.seed(), pan=0.0, f0=42.0)
        loop.add(big, tp(bar1, 0.0), gain=extra, sends={"hall_big": 0.14, "crypt": 0.08}, group="drums")
        gong = bell(nf("C3"), dur=5.6, kind="gong", vel=1.0, bright=0.38, seed=loop.seed(), pan=-0.12,
                    cutoff=3400.0, strike=0.09, beating=0.0015)
        loop.add(gong, tp(bar1, 0.0), gain=gg, sends={"crypt": 0.62, "hall_big": 0.25}, group="gong")

    rng = np.random.default_rng(1450)
    T = loop.duration
    tt = np.arange(loop.n, dtype=np.float64) / SR
    air = band_noise(loop.n, rng, 140.0, 760.0, order=1.1, stereo=True, linear=False)
    lfo = 0.56 + 0.24 * np.sin(2.0 * math.pi * 3.0 * tt / T + 0.8) + 0.20 * np.sin(2.0 * math.pi * 7.0 * tt / T + 2.1)
    loop.add_full(air * lfo[:, None], gain=0.016, sends={"crypt": 0.40}, group="air")

    return loop.render(debug=bool(os.environ.get("OATHFALL_MIX_DEBUG"))), "OATHFALL — The Hollow Crown (Boss)"


MUSIC_TRACKS = {
    "title": title_track,
    "map": map_track,
    "battle": battle_track,
    "boss": boss_track,
}


# --------------------------------------------------------------------------
# Output helpers / verification
# --------------------------------------------------------------------------
def write_wav(path: Path, audio: np.ndarray, peak_db: float = TARGET_PEAK_DB) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    a = normalize_peak_db(np.asarray(audio, dtype=np.float64), peak_db)
    a = np.clip(a, -1.0, 1.0)
    pcm = np.round(a * 32767.0).astype("<i2")
    ch = 2 if a.ndim == 2 else 1
    with wave.open(str(path), "wb") as w:
        w.setnchannels(ch)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())


def decode_ogg(path: Path, channels: int = 2) -> np.ndarray:
    cmd = ["ffmpeg", "-hide_banner", "-loglevel", "error", "-i", str(path),
           "-f", "f32le", "-ac", str(channels), "-ar", str(SR), "pipe:1"]
    p = subprocess.run(cmd, check=True, stdout=subprocess.PIPE)
    return np.frombuffer(p.stdout, dtype="<f4").reshape(-1, channels).astype(np.float64)


def encode_ogg_raw(audio: np.ndarray, path: Path, quality: int = VORBIS_Q, title: str | None = None) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    a = np.ascontiguousarray(np.asarray(audio, dtype="<f4"))
    if a.ndim == 1:
        a = np.stack((a, a), axis=1)
        a = np.ascontiguousarray(a)
    # +bitexact and a fixed Ogg serial make repeated runs bit-identical.
    cmd = ["ffmpeg", "-hide_banner", "-loglevel", "error", "-y",
           "-f", "f32le", "-ar", str(SR), "-ac", "2", "-i", "pipe:0",
           "-map_metadata", "-1", "-c:a", "libvorbis", "-q:a", str(quality),
           "-fflags", "+bitexact", "-serial_offset", "0"]
    if title:
        cmd += ["-metadata:s:a:0", f"title={title}",
                "-metadata:s:a:0", "artist=OATHFALL (procedural synthesis)",
                "-metadata:s:a:0", "comment=Original procedural audio generated by tools/audio/generate_audio.py"]
    cmd.append(str(path))
    subprocess.run(cmd, input=a.tobytes(), check=True)


def encode_ogg_normalized(audio: np.ndarray, path: Path, peak_db: float = TARGET_PEAK_DB,
                          quality: int = VORBIS_Q, title: str | None = None) -> np.ndarray:
    """Encode to Vorbis, measuring the *decoded* peak and compensating encoder overshoot."""
    a = np.asarray(audio, dtype=np.float64)
    target = 10.0 ** (peak_db / 20.0)
    gain = target / max(float(np.max(np.abs(a))), 1e-12)
    best = None  # (abs error dB, gain, decoded)
    tol = 0.10
    dbg = bool(os.environ.get("OATHFALL_ENCODE_DEBUG"))
    for it in range(12):
        encode_ogg_raw(a * gain, path, quality=quality, title=title)
        dec = decode_ogg(path)
        pk = float(np.max(np.abs(dec)))
        pk_db = 20.0 * math.log10(max(pk, 1e-12))
        err = pk_db - peak_db
        if dbg:
            print(f"    [ogg] {path.name} iter {it}: decoded peak {pk_db:+.3f} dBFS (target {peak_db:+.1f})")
        if best is None or abs(err) < best[0]:
            best = (abs(err), gain, dec)
        if abs(err) <= tol:
            return dec
        step = float(np.clip(err, -1.2, 1.2))
        gain *= 10.0 ** (-0.7 * step / 20.0)
    # fall back to the closest candidate found
    if best is not None and best[0] > tol:
        # If the last encoding is already the best saved, avoid another pass.
        last_pk = 20.0 * math.log10(max(float(np.max(np.abs(dec))), 1e-12))
        if abs(last_pk - peak_db) > best[0] + 1e-9:
            encode_ogg_raw(a * best[1], path, quality=quality, title=title)
            return decode_ogg(path)
    return best[2] if best is not None else dec


SFX_SPECS = [
    ("click", sfx_click, "wav"),
    ("hover", sfx_hover, "wav"),
    ("drop", sfx_drop, "wav"),
    ("match_player", sfx_match_player, "wav"),
    ("match_enemy", sfx_match_enemy, "wav"),
    ("hit", sfx_hit, "wav"),
    ("block", sfx_block, "wav"),
    ("heal", sfx_heal, "wav"),
    ("spell", sfx_spell, "wav"),
    ("potion", sfx_potion, "wav"),
    ("turn", sfx_turn, "wav"),
    ("levelup", sfx_levelup, "wav"),
    ("coin", sfx_coin, "wav"),
    ("error", sfx_error, "wav"),
    ("victory", sfx_victory, "ogg"),
    ("defeat", sfx_defeat, "ogg"),
]


def generate_sfx(selected=None):
    SFX_DIR.mkdir(parents=True, exist_ok=True)
    results = []
    for name, fn, ext in SFX_SPECS:
        if selected and name not in selected:
            continue
        audio = fn()
        path = SFX_DIR / f"{name}.{ext}"
        if ext == "wav":
            write_wav(path, audio, TARGET_PEAK_DB)
            dec = audio
        else:
            dec = encode_ogg_normalized(audio, path, TARGET_PEAK_DB, quality=6, title=f"OATHFALL — {name}")
        results.append({"file": str(path.relative_to(ROOT)), "dur": len(dec) / SR,
                        "peak_db": round(peak_db(dec), 2), "rms_db": round(20 * math.log10(max(rms(dec), 1e-12)), 2)})
        print(f"  sfx/{path.name:18s} {results[-1]['dur']:5.2f}s  peak {results[-1]['peak_db']:+.2f} dBFS  rms {results[-1]['rms_db']:+.1f} dBFS")
    return results


def generate_music(selected=None):
    MUSIC_DIR.mkdir(parents=True, exist_ok=True)
    results = []
    for name, fn in MUSIC_TRACKS.items():
        if selected and name not in selected:
            continue
        print(f"  composing {name} ...", flush=True)
        audio, title = fn()
        path = MUSIC_DIR / f"{name}.ogg"
        dec = encode_ogg_normalized(audio, path, TARGET_PEAK_DB, quality=VORBIS_Q, title=title)
        results.append({"file": str(path.relative_to(ROOT)), "dur": len(dec) / SR,
                        "peak_db": round(peak_db(dec), 2), "rms_db": round(20 * math.log10(max(rms(dec), 1e-12)), 2)})
        print(f"  music/{path.name:14s} {results[-1]['dur']:6.2f}s  peak {results[-1]['peak_db']:+.2f} dBFS  rms {results[-1]['rms_db']:+.1f} dBFS")
    return results


def main():
    ap = argparse.ArgumentParser(description="Generate OATHFALL procedural audio.")
    ap.add_argument("--only", default="all",
                    help="all, music, sfx, or a comma-separated list of asset names")
    args = ap.parse_args()
    only = args.only.strip().lower()
    selected = {s.strip() for s in only.split(",") if s.strip()}
    if shutil.which("ffmpeg") is None:
        print("ffmpeg is required for OGG encoding/decoding", file=sys.stderr)
        sys.exit(1)
    music_names = set(MUSIC_TRACKS.keys())
    sfx_names = {n for n, _, _ in SFX_SPECS}
    sel_music = None
    sel_sfx = None
    if only == "music":
        sel_music, sel_sfx = None, set()
    elif only == "sfx":
        sel_music, sel_sfx = set(), None
    elif only in ("all", "everything"):
        sel_music, sel_sfx = None, None
    else:
        sel_music = {s for s in selected if s in music_names}
        sel_sfx = {s for s in selected if s in sfx_names}
        if not sel_music and not sel_sfx:
            ap.error(f"Unknown asset selection: {args.only!r}")
    print("Generating OATHFALL audio ...")
    out = []
    if sel_music is None or sel_music:
        out += generate_music(sel_music)
    if sel_sfx is None or sel_sfx:
        out += generate_sfx(sel_sfx)
    print(f"Done: {len(out)} files.")


if __name__ == "__main__":
    main()
