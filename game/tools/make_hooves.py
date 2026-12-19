"""Звуки копыт скинволкера: python game/tools/make_hooves.py
Удар раздвоенного копыта = два костяных щелчка подряд + отклик пола + царапанье."""
import os
import wave
import numpy as np

SR = 44100
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "audio", "cutscenes")


def band(x, lo, hi):
    f = np.fft.rfft(x)
    fr = np.fft.rfftfreq(len(x), 1 / SR)
    g = 1 / (1 + (np.maximum(fr, 1) / hi) ** 6) * (1 - 1 / (1 + (np.maximum(fr, 1) / lo) ** 6))
    return np.fft.irfft(f * g, len(x))


def modes(t, at, freqs, rng):
    """Набор затухающих мод: (частота, громкость, время затухания)."""
    y = np.zeros_like(t)
    d = np.maximum(t - at, 0)
    on = (t >= at) * np.minimum(d / 0.0006, 1)
    for f, a, tau in freqs:
        f *= rng.uniform(0.95, 1.05)
        y += on * a * rng.uniform(0.8, 1.2) * np.sin(2 * np.pi * f * d + rng.uniform(0, 1)) * np.exp(-d / tau)
    return y


def hoof(kind, seed):
    rng = np.random.default_rng(seed)
    n = int(SR * (0.5 if kind == "muffled" else 0.45))
    t = np.arange(n) / SR
    noise = rng.standard_normal(n)
    y = np.zeros(n)
    # Две половины копыта касаются пола не одновременно
    for at, amp in [(0.006, 1.0), (0.006 + rng.uniform(0.016, 0.028), 0.6)]:
        d = np.maximum(t - at, 0)
        on = (t >= at).astype(float)
        click = band(noise * on * np.exp(-d / 0.004), 900, 6500) * 1.1
        horn = modes(t, at, [(1180, 0.42, 0.013), (1890, 0.26, 0.009), (2960, 0.13, 0.006)], rng)
        y += amp * (click + horn) * {"wood": 1.0, "ground": 0.35, "muffled": 1.0}[kind]
        if kind != "ground":
            y += amp * modes(t, at, [(96, 0.5, 0.07), (172, 0.6, 0.06), (318, 0.5, 0.042), (545, 0.36, 0.028), (810, 0.22, 0.018)], rng)
        else:
            y += amp * modes(t, at, [(78, 0.75, 0.045), (140, 0.5, 0.035), (260, 0.25, 0.02)], rng)
            y += amp * 0.9 * band(noise[::-1] * on * np.exp(-d / 0.022), 350, 3200)
    # Царапанье края копыта после удара
    s0 = rng.uniform(0.07, 0.1)
    env = np.exp(-((t - s0 - 0.04) / 0.03) ** 2) * (0.6 + 0.4 * np.sin(2 * np.pi * rng.uniform(55, 80) * t))
    y += band(rng.standard_normal(n), 1200, 4200) * env * (0.1 if kind != "ground" else 0.16)
    if kind == "wood":
        # Короткое эхо пустого дома
        for dl, g in [(0.031, 0.16), (0.057, 0.1), (0.089, 0.06)]:
            k = int(dl * SR)
            y[k:] += g * band(y, 120, 1800)[:-k]
    if kind == "muffled":
        y = band(y, 70, 620)
    y *= np.minimum(1, (n - np.arange(n)) / (0.03 * SR))
    peak = {"wood": 0.68, "ground": 0.6, "muffled": 0.63}[kind]
    y = y / np.abs(y).max() * peak
    return (np.repeat(y[:, None], 2, 1) * 32767).astype("<i2")


if __name__ == "__main__":
    for kind in ("wood", "ground", "muffled"):
        for i in range(1, 5):
            with wave.open(os.path.join(OUT, f"hoof_{kind}_{i}.wav"), "wb") as w:
                w.setnchannels(2)
                w.setsampwidth(2)
                w.setframerate(SR)
                w.writeframes(hoof(kind, i * 31 + len(kind)).tobytes())
