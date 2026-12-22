#!/usr/bin/env python3
"""Renders Emberpit's sound effects. Every sound is synthesized from code (no samples), so they are ours to ship.

  python3 tools/make_sfx.py                  -> audio/sfx/*.wav   (needs numpy)
  python3 tools/make_sfx.py slam hit         -> only those sounds
  python3 tools/make_sfx.py --sheet out.png  -> also a picture of every waveform + spectrogram (needs Pillow)

A sound with variants is written as <id>_1.wav, <id>_2.wav, ...; scripts/audio.gd picks one at random.
All files come out equally loud (see `level`); how loud each one plays in the game is set in Audio.SOUNDS.
Phone speakers have no bass, so every heavy sound also carries its punch between 150 and 900 Hz.
"""
import os
import sys
import wave

import numpy as np

SR = 32000
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "audio", "sfx")
TAU = 2.0 * np.pi
rng = np.random.default_rng(1347)
SOUNDS = {}


def sound(name, variants=1, loop=False):
    def reg(f):
        SOUNDS[name] = (f, variants, loop)
        return f
    return reg


# ---------------------------------------------------------------- building blocks
def tt(d):
    return np.arange(int(round(d * SR))) / SR


def noise(d):
    return rng.standard_normal(int(round(d * SR))) * 0.35


def min_phase(mag):
    """Causal version of a magnitude response, so filtered hits keep a sharp front."""
    c = np.fft.irfft(np.log(np.maximum(mag, 1e-5)))
    m = len(c)
    w = np.zeros(m)
    w[0] = w[m // 2] = 1.0
    w[1:m // 2] = 2.0
    return np.exp(np.fft.rfft(c * w))


def shape(x, gain):
    """Filters x by a gain curve over frequency."""
    m = 1 << (int(np.ceil(np.log2(max(64, len(x))))) + 1)
    f = np.fft.rfftfreq(m, 1.0 / SR)
    return np.fft.irfft(np.fft.rfft(x, m) * min_phase(gain(np.maximum(f, 1.0))), m)[: len(x)]


def band(x, lo, hi, order=2):
    return shape(x, lambda f: 1.0 / np.sqrt((1 + (lo / f) ** (2 * order)) * (1 + (f / hi) ** (2 * order))))


def formants(x, peaks, floor=0.03):
    """A mouth or a body: resonances given as (Hz, width, gain)."""
    return shape(x, lambda f: floor + sum(g * np.exp(-(((f - c) / w) ** 2)) for c, w, g in peaks))


def ending(n):
    """1.0 with a short landing at the end, so nothing that is cut off clicks."""
    r = max(8, min(n // 5, int(0.05 * SR)))
    e = np.ones(n)
    e[-r:] = 0.5 + 0.5 * np.cos(np.linspace(0, np.pi, r))
    return e


def hit_env(d, attack, tau):
    t = tt(d)
    return np.minimum(1.0, t / max(attack, 1e-4)) * np.exp(-np.maximum(0.0, t - attack) / tau) * ending(len(t))


def swell(d, peak=0.5, sharp=2.0):
    """Rises to `peak` (0..1 of the length), then falls."""
    u = tt(d) / d
    return np.where(u < peak, (u / peak) ** sharp, np.maximum(0.0, (1 - u) / (1 - peak)) ** sharp)


def curve(d, *pts):
    """Straight lines through (time 0..1, value) points."""
    u = tt(d) / d
    return np.interp(u, [p[0] for p in pts], [p[1] for p in pts])


def tone(freq, harmonics=((1, 1.0),)):
    """Oscillator for a frequency curve (array)."""
    ph = TAU * np.cumsum(freq) / SR
    return sum(a * np.sin(k * ph) for k, a in harmonics)


def saw(freq, top=9000.0, tilt=1.0):
    ph = TAU * np.cumsum(freq) / SR
    y = np.zeros(len(freq))
    f0 = float(np.max(freq))
    for k in range(1, 80):
        if f0 * k > min(top, SR * 0.45):
            break
        y += np.sin(k * ph) / k ** tilt
    return 0.5 * y


def drop(d, f0, f1, tau):
    """A drum head: the pitch falls from f0 to f1."""
    return tone(f1 + (f0 - f1) * np.exp(-tt(d) / tau))


def modal(d, parts, attack=0.0008):
    """Struck wood, metal, glass or bone: a sum of ringing modes (Hz, decay s, gain)."""
    t = tt(d)
    y = np.zeros(len(t))
    for f, tau, a in parts:
        if f < SR * 0.47:
            y += a * np.exp(-t / tau) * np.sin(TAU * f * t + rng.uniform(0, TAU))
    return y * np.minimum(1.0, t / attack) * ending(len(t))


def whoosh(d, centre, amp, width=0.55, frame=1024):
    """Air: noise through a band whose centre (Hz curve) moves. `width` is in octaves-ish (log e)."""
    n = int(round(d * SR))
    hop = frame // 4
    win = np.hanning(frame)
    y = np.zeros(n + 2 * frame)
    src = rng.standard_normal(n + 2 * frame)
    lf = np.log(np.maximum(np.fft.rfftfreq(frame, 1.0 / SR), 1.0))
    for i in range(0, n + frame, hop):
        c = float(centre[min(max(i - frame // 2, 0), n - 1)])
        g = np.exp(-(((lf - np.log(c)) / width) ** 2)) / np.sqrt(c / 1000.0)
        y[i:i + frame] += win * np.fft.irfft(np.fft.rfft(src[i:i + frame] * win) * g, frame)
    return y[frame // 2: frame // 2 + n] * amp * 0.8


def drive(x, g):
    return np.tanh(x * g) / np.tanh(g)


def room(x, d=0.5, mix=0.25, lo=250.0, hi=4200.0, pre=0.012):
    """Stone-walled pit around the sound."""
    t = tt(d)
    ir = band(rng.standard_normal(len(t)) * np.exp(-t * 6.9 / d), lo, hi)
    ir /= np.sqrt(np.sum(ir ** 2)) + 1e-9
    p = int(pre * SR)
    n = len(x) + len(ir) + p
    m = 1 << int(np.ceil(np.log2(n)))
    wet = np.fft.irfft(np.fft.rfft(x, m) * np.fft.rfft(ir, m), m)[: n - p]
    y = np.zeros(n)
    y[: len(x)] += x
    y[p:] += wet * mix
    return y


def mix(d, *layers):
    """Adds (start s, signal) layers into d seconds."""
    y = np.zeros(int(round(d * SR)))
    for at, x in layers:
        i = int(at * SR)
        m = min(len(x), len(y) - i)
        if m > 0:
            y[i:i + m] += x[:m]
    return y * ending(len(y))


def grains(d, count, make, density=None):
    """Scatters small sounds over d seconds (rubble, crackle, shards). density: curve over 0..1."""
    y = np.zeros(int(round(d * SR)))
    at = rng.uniform(0, 1, count) if density is None else rng.choice(
        np.linspace(0, 1, 256, endpoint=False), count, p=density(np.linspace(0, 1, 256)) / np.sum(density(np.linspace(0, 1, 256))))
    for u in at:
        g = make(u)
        i = int(u * len(y))
        m = min(len(g), len(y) - i)
        y[i:i + m] += g[:m]
    return y


def fall(k):
    return lambda u: np.exp(-u * k)


# ---------------------------------------------------------------- materials
def coin(f=3100.0, tau=0.09, vel=1.0):
    parts = [(f, tau, 1.0), (f * 1.47, tau * 0.8, 0.7), (f * 2.09, tau * 0.6, 0.5), (f * 2.56, tau * 0.4, 0.35), (f * 3.4, tau * 0.3, 0.2)]
    return vel * modal(tau * 5, parts)


def bell(f, tau=0.7, vel=1.0):
    parts = [(f * 0.5, tau * 1.2, 0.22), (f, tau, 1.0), (f * 1.19, tau * 0.8, 0.25), (f * 1.5, tau * 0.7, 0.2),
             (f * 2.0, tau * 0.6, 0.45), (f * 2.74, tau * 0.4, 0.2), (f * 3.76, tau * 0.25, 0.12), (f * 5.4, tau * 0.12, 0.07)]
    return vel * modal(tau * 4, parts, 0.002)


def harp(f, tau=0.6, vel=1.0):
    parts = [(f * k * (1 + 0.0003 * k * k), tau / (0.6 + 0.4 * k), abs(np.sin(np.pi * k * 0.21)) / k ** 1.1) for k in range(1, 14)]
    return vel * 1.4 * modal(tau * 4, parts, 0.002)


def wood(f=420.0, vel=1.0):
    parts = [(f, 0.030, 1.0), (f * 1.62, 0.022, 0.6), (f * 2.41, 0.016, 0.5), (f * 3.3, 0.010, 0.4), (f * 4.9, 0.006, 0.3)]
    return vel * (modal(0.14, parts) + 0.5 * band(noise(0.14), 600, 5000) * hit_env(0.14, 0.0005, 0.006))


def stone(f=260.0, vel=1.0):
    parts = [(f, 0.020, 0.8), (f * 2.3, 0.013, 0.7), (f * 3.9, 0.008, 0.6), (f * 6.1, 0.005, 0.4)]
    return vel * (modal(0.1, parts) + 0.9 * band(noise(0.1), 400, 3600) * hit_env(0.1, 0.0005, 0.009))


def steel(f=1900.0, tau=0.35, vel=1.0):
    r = [1.0, 1.51, 2.27, 2.93, 3.71, 4.6, 5.3]
    parts = [(f * k * rng.uniform(0.985, 1.015), tau / (1 + 0.45 * i), 1.0 / (1 + 0.5 * i)) for i, k in enumerate(r)]
    return vel * modal(tau * 4, parts, 0.0006)


def glass(f=2600.0, tau=0.12, vel=1.0):
    parts = [(f * k, tau / (1 + 0.6 * i), 1.0 / (1 + i)) for i, k in enumerate([1.0, 1.73, 2.61, 3.4, 4.3])]
    return vel * modal(tau * 5, parts, 0.0005)


def thump(d, f0, f1, tau, punch=3.0):
    """A body blow: overtones for a phone speaker first, boom for headphones second."""
    x = drive(drop(d, f0, f1, tau * 0.45) * hit_env(d, 0.002, tau), punch)
    return 1.3 * shape(x, lambda f: (0.25 + (f / 260.0) ** 2) / (1 + (f / 260.0) ** 2) / np.sqrt(1 + (f / 1500.0) ** 2)) * hit_env(d, 0.0005, tau * 1.7)


def rubble(d, count, f0=180, f1=700, k=3.0):
    return grains(d, count, lambda u: stone(rng.uniform(f0, f1), rng.uniform(0.2, 1.0) * (1.05 - u)), fall(k))


def crackle(d, count, k=1.5, lo=1200, hi=7000):
    def pop(u):
        dur = rng.uniform(0.002, 0.012)
        return band(noise(0.03), lo, hi) * hit_env(0.03, 0.0004, dur) * rng.uniform(0.3, 1.6)
    return grains(d, count, pop, fall(k))


def horn(freqs, amp, bright=1.0):
    """War horn: the brighter partials speak only while it is blown hard."""
    y = np.zeros(len(freqs))
    ph = TAU * np.cumsum(freqs * (1 + 0.004 * np.sin(TAU * 5.1 * np.arange(len(freqs)) / SR) * amp)) / SR
    f0 = float(np.mean(freqs))
    for k in range(1, 40):
        if f0 * k > 6500:
            break
        y += np.sin(k * ph) / k ** 0.55 * np.exp(-(k * f0) / (260.0 + 1500.0 * bright * amp))
    y += 0.10 * band(noise(len(freqs) / SR), 300, 2500) * amp
    return formants(y * amp, [(520, 380, 1.0), (1150, 420, 0.55), (2100, 700, 0.25)], 0.12) * 1.2


def voices(notes, d, amp, vowel="ah"):
    """A few singers on the given pitches."""
    peaks = {"ah": [(730, 130, 1.0), (1090, 160, 0.6), (2440, 260, 0.25)], "oh": [(450, 110, 1.0), (800, 120, 0.5), (2830, 260, 0.1)],
             "oo": [(320, 90, 1.0), (800, 110, 0.25), (2300, 220, 0.05)]}[vowel]
    t = tt(d)
    y = np.zeros(len(t))
    for f in notes:
        for det in (-0.005, 0.0, 0.0055):
            vib = 1 + det + 0.0045 * np.sin(TAU * rng.uniform(4.6, 5.8) * t + rng.uniform(0, TAU)) * np.clip(t / 0.4, 0, 1)
            y += saw(f * vib, 5000, 1.15)
    y += 0.25 * band(rng.standard_normal(len(t)), 900, 4500)
    return formants(y / (2.0 * len(notes)), peaks) * amp


def growl(d, f, rough, amp, peaks):
    """An animal throat: a saw torn up by slow noise, through a moving mouth."""
    jit = band(rng.standard_normal(int(round(d * SR))), 12, 45, 1)
    jit /= np.max(np.abs(jit)) + 1e-9
    src = saw(f * (1 + 0.16 * rough * jit), 5200, 0.85) * (1 + 0.9 * rough * jit)
    src += 0.35 * rough * band(rng.standard_normal(len(src)), 250, 3200) * (0.6 + 0.4 * jit)
    return drive(formants(src, peaks) * amp, 2.6)


# ---------------------------------------------------------------- interface
@sound("click")
def _click(_i):
    return mix(0.11, (0, wood(760, 1.0)), (0.004, 0.35 * stone(1300)))


@sound("deny")
def _deny(_i):
    a = wood(210, 1.0) + 0.6 * drop(0.14, 190, 130, 0.03) * hit_env(0.14, 0.002, 0.045)
    b = wood(172, 1.0) + 0.6 * drop(0.14, 160, 105, 0.03) * hit_env(0.14, 0.002, 0.05)
    return mix(0.30, (0, a), (0.105, b))


@sound("buy")
def _buy(_i):
    lay = [(0.0, 0.8 * wood(330)), (0.0, 0.5 * band(noise(0.12), 500, 2600) * hit_env(0.12, 0.004, 0.03))]
    for k, (at, f) in enumerate([(0.035, 2950), (0.085, 3520), (0.15, 3950), (0.165, 3080)]):
        lay.append((at, coin(f, 0.085, 0.75 - 0.08 * k)))
    return mix(0.62, *lay)


@sound("sell")
def _sell(_i):
    lay = [(0.0, 0.35 * band(noise(0.15), 700, 3000) * hit_env(0.15, 0.01, 0.04))]
    for k in range(7):
        lay.append((0.02 + 0.043 * k + rng.uniform(0, 0.012), coin(rng.uniform(2700, 4100), 0.06, 0.8 - 0.07 * k)))
    return mix(0.66, *lay)


@sound("gold", 2)
def _gold(i):
    return mix(0.42, (0, coin([3300, 3700][i], 0.075, 0.8)), (0.055, coin([4100, 3050][i], 0.07, 0.55)))


@sound("rank")
def _rank(_i):
    y = mix(0.9, (0, harp(587.3, 0.35, 0.8)), (0.075, harp(880.0, 0.4, 0.9)), (0.15, bell(1174.7, 0.35, 0.55)),
            (0.0, 0.25 * whoosh(0.45, curve(0.45, (0, 1500), (1, 6500)), swell(0.45, 0.6))))
    return room(y, 0.5, 0.22)


@sound("level_up")
def _level_up(_i):
    lay = [(0.0, 0.35 * whoosh(0.8, curve(0.8, (0, 700), (0.7, 5200), (1, 6000)), swell(0.8, 0.65)))]
    for k, f in enumerate([293.7, 440.0, 587.3, 740.0, 880.0, 1174.7]):
        lay.append((0.065 * k, harp(f, 0.55, 0.75 + 0.05 * k)))
    lay.append((0.34, 0.9 * voices([587.3, 740.0, 880.0], 1.0, swell(1.0, 0.22, 1.3), "ah")))
    lay.append((0.39, bell(1174.7, 0.6, 0.5)))
    lay.append((0.36, 0.5 * thump(0.4, 180, 90, 0.12)))
    return room(mix(1.75, *lay), 0.8, 0.3)


@sound("item")
def _item(_i):
    pop = drop(0.07, 420, 980, 0.02) * hit_env(0.07, 0.002, 0.02)
    lay = [(0.0, 0.8 * pop), (0.0, 0.4 * wood(620))]
    for k in range(5):
        f0 = rng.uniform(260, 420)
        g = tone(f0 + (f0 * 1.3) * tt(0.06) / 0.06) * hit_env(0.06, 0.006, 0.02)
        lay.append((0.08 + 0.052 * k, 0.75 * g))
    for k, f in enumerate([880.0, 1108.7, 1318.5]):
        lay.append((0.30 + 0.05 * k, bell(f, 0.28, 0.35)))
    return room(mix(0.95, *lay), 0.4, 0.18)


@sound("relic")
def _relic(_i):
    lay = [(0.0, 0.8 * voices([220.0, 330.0, 440.0], 1.7, swell(1.7, 0.45, 1.4), "oh")),
           (0.0, 0.4 * whoosh(1.2, curve(1.2, (0, 400), (1, 4200)), swell(1.2, 0.7)))]
    for k, f in enumerate([659.3, 880.0, 987.8, 1318.5, 1760.0]):
        lay.append((0.5 + 0.09 * k, bell(f, 0.6, 0.45)))
    return room(mix(2.2, *lay), 1.1, 0.35)


@sound("tick")
def _tick(_i):
    return mix(0.05, (0, 0.8 * wood(1900)))


@sound("count")
def _count(_i):
    return mix(0.35, (0, wood(520, 0.8)), (0, bell(784.0, 0.11, 0.6)))


# ---------------------------------------------------------------- blows
@sound("hit", 4)
def _hit(i):
    f = [205, 180, 230, 192][i]
    y = 0.8 * thump(0.2, f, 78, 0.04, 3.2)
    y += 1.9 * band(noise(0.2), 900, [4200, 3300, 5200, 3700][i]) * hit_env(0.2, 0.0006, [0.014, 0.018, 0.011, 0.016][i])
    y += 1.5 * band(noise(0.2), 250, 1100) * hit_env(0.2, 0.001, 0.026)
    y += 0.22 * mix(0.2, (0.001, steel([1500, 1750, 1320, 1620][i], 0.035)))
    return y


@sound("slash", 3)
def _slash(i):
    d = [0.24, 0.27, 0.22][i]
    air = whoosh(d, curve(d, (0, 900), (0.4, [4300, 3600, 5000][i]), (1, 1300)), swell(d, 0.38, 1.6), 0.45)
    edge = steel([2350, 2050, 2600][i], 0.11, 0.34)
    body = thump(0.16, 190, 85, 0.035, 2.5)
    return mix(0.42, (0, 1.5 * air), (d * 0.36, edge), (d * 0.40, 0.55 * body), (d * 0.38, 0.4 * band(noise(0.1), 1500, 6500) * hit_env(0.1, 0.0005, 0.012)))


@sound("swing", 2)
def _swing(i):
    d = [0.34, 0.38][i]
    air = whoosh(d, curve(d, (0, 300), (0.45, [1500, 1250][i]), (1, 420)), swell(d, 0.45, 1.5), 0.6)
    return mix(d, (0, 1.7 * air), (d * 0.3, 0.35 * band(noise(0.15), 120, 500) * hit_env(0.15, 0.03, 0.04)))


@sound("crit", 2)
def _crit(i):
    y = mix(0.55, (0, 1.1 * thump(0.35, [240, 215][i], 62, 0.085, 4.0)), (0, 1.0 * band(noise(0.2), 700, 6500) * hit_env(0.2, 0.0005, 0.022)),
            (0.002, 0.55 * steel([1240, 1420][i], 0.2)), (0.018, 0.5 * band(noise(0.25), 200, 900) * hit_env(0.25, 0.002, 0.06)))
    return room(y, 0.3, 0.16)


@sound("impact", 3)
def _impact(i):
    f = [330, 290, 370][i]
    return mix(0.2, (0, 0.55 * thump(0.15, f, 120, 0.028, 2.0)), (0, 1.7 * band(noise(0.15), 800, [3200, 2600, 3800][i]) * hit_env(0.15, 0.0008, 0.016)))


@sound("hurt", 3)
def _hurt(i):
    y = 1.1 * thump(0.32, [165, 150, 178][i], 58, 0.08, 3.6)
    y += 1.7 * band(noise(0.32), 180, [900, 780, 1050][i]) * hit_env(0.32, 0.002, 0.045)
    y += 0.9 * band(noise(0.32), 1500, 4000) * hit_env(0.32, 0.0008, 0.012)
    y += 0.28 * growl(0.32, curve(0.32, (0, [205, 180, 225][i]), (1, 110)), 0.5, hit_env(0.32, 0.02, 0.07), [(560, 140, 1.0), (1050, 200, 0.5)])
    return y


@sound("block", 2)
def _block(i):
    f = [430, 510][i]
    parts = [(f * k, 0.20 / (1 + 0.25 * n), 1.0 / (1 + 0.3 * n)) for n, k in enumerate([1.0, 1.58, 2.24, 2.87, 3.9, 5.1, 6.7])]
    y = mix(0.6, (0, 0.8 * modal(0.55, parts)), (0, 0.6 * thump(0.2, 210, 95, 0.04, 3.0)), (0, 0.7 * band(noise(0.1), 1500, 7000) * hit_env(0.1, 0.0005, 0.009)))
    return room(y, 0.35, 0.18)


@sound("parry")
def _parry(_i):
    y = mix(1.0, (0, 0.9 * steel(2480, 0.36)), (0.006, 0.6 * steel(3350, 0.28)), (0, 0.6 * band(noise(0.1), 2000, 9000) * hit_env(0.1, 0.0004, 0.01)),
            (0.0, 0.4 * thump(0.2, 240, 110, 0.04)), (0.02, 0.35 * whoosh(0.35, curve(0.35, (0, 5200), (1, 1500)), swell(0.35, 0.2))))
    return room(y, 0.5, 0.22)


@sound("foe_die", 4)
def _foe_die(i):
    d = 0.5
    f = [240, 205, 270, 185][i]
    y = 0.65 * thump(d, f, 62, 0.07, 3.0)
    y += 0.6 * growl(d, curve(d, (0, f * 1.25), (0.5, f * 0.62), (1, f * 0.4)), 0.8, hit_env(d, 0.012, 0.085), [(620, 170, 1.0), (1300, 260, 0.6), (2500, 400, 0.2)])
    y += 0.55 * grains(d, 13, lambda u: stone(rng.uniform(420, 1500), rng.uniform(0.2, 0.9) * (1 - u)), fall(5))
    y += 0.35 * band(noise(d), 500, 2600) * hit_env(d, 0.004, 0.07)
    return y


@sound("big_die")
def _big_die(_i):
    d = 1.3
    y = mix(d, (0, 0.9 * thump(0.7, 150, 42, 0.2, 4.0)), (0.0, 0.9 * growl(1.0, curve(1.0, (0, 175), (0.35, 120), (1, 48)), 1.0, swell(1.0, 0.12, 1.2),
            [(480, 150, 1.0), (980, 230, 0.7), (2100, 420, 0.25)])), (0.18, 0.8 * rubble(1.0, 34)), (0.2, 0.7 * thump(0.5, 110, 40, 0.14, 3.5)))
    return room(y, 0.7, 0.25)


# ---------------------------------------------------------------- shots
@sound("shot_fire", 2)
def _shot_fire(i):
    d = 0.42
    air = whoosh(d, curve(d, (0, [520, 600][i]), (0.25, 1500), (1, 420)), swell(d, 0.2, 1.4), 0.8)
    flut = 1 + 0.5 * np.sin(TAU * [31, 27][i] * tt(d))
    return mix(d, (0, 1.4 * air * flut), (0, 0.55 * thump(0.2, 210, 95, 0.05)), (0.02, 0.5 * crackle(0.35, 16, 2.5)))


@sound("shot_ice", 2)
def _shot_ice(i):
    d = 0.42
    y = mix(d, (0, 0.8 * whoosh(0.3, curve(0.3, (0, 2200), (0.3, 6200), (1, 3000)), swell(0.3, 0.25), 0.4)), (0.0, glass([2350, 2700][i], 0.06, 0.6)),
            (0.03, glass([3500, 3150][i], 0.05, 0.45)), (0.065, glass([4300, 4700][i], 0.04, 0.3)), (0, 0.3 * thump(0.12, 420, 210, 0.03)))
    return y


@sound("shot_magic", 2)
def _shot_magic(i):
    d = 0.4
    f = curve(d, (0, [980, 880][i]), (0.18, 620), (1, 380))
    y = tone(f * (1 + 0.02 * np.sin(TAU * 23 * tt(d))), ((1, 1.0), (2, 0.4), (3, 0.16))) * hit_env(d, 0.006, 0.085)
    return mix(d, (0, 0.7 * y), (0, 0.8 * whoosh(0.3, curve(0.3, (0, 1200), (0.3, 3600), (1, 1000)), swell(0.3, 0.25), 0.5)), (0, 0.25 * bell(1760, 0.08)))


@sound("shot_time", 2)
def _shot_time(i):
    d = 0.4
    tick = 0.8 * modal(0.1, [(2900, 0.012, 1.0), (4350, 0.008, 0.7), (1450, 0.02, 0.6)])
    y = tone(curve(d, (0, [520, 580][i]), (1, [1050, 930][i])), ((1, 1.0), (2, 0.3))) * hit_env(d, 0.02, 0.09)
    return mix(d, (0, tick), (0.0, 0.5 * y), (0, 0.6 * whoosh(0.3, curve(0.3, (0, 2600), (1, 1200)), swell(0.3, 0.3), 0.4)))


@sound("shot_bow", 2)
def _shot_bow(i):
    f = [148, 165][i]
    t = tt(0.3)
    string = sum(np.exp(-t * (16 + 7 * k)) * np.sin(TAU * f * k * t) / k for k in range(1, 12))
    return mix(0.34, (0, 0.8 * string * np.minimum(1, t / 0.001)), (0, 0.9 * wood(340)), (0.008, 1.0 * whoosh(0.2, curve(0.2, (0, 3800), (1, 1500)), swell(0.2, 0.15), 0.4)))


@sound("shot_gun", 3)
def _shot_gun(i):
    d = 0.5
    y = mix(d, (0, 1.5 * band(noise(0.3), 350, [6500, 5600, 7200][i]) * hit_env(0.3, 0.0003, 0.016)), (0, 1.2 * thump(0.3, [310, 280, 340][i], 72, 0.055, 4.5)),
            (0.004, 0.8 * band(noise(0.45), 180, 1500) * hit_env(0.45, 0.002, 0.065)), (0.05, 0.25 * steel(2900, 0.03)))
    return room(drive(y, 1.8), 0.45, 0.22, 300, 3000)


@sound("shot_spit", 2)
def _shot_spit(i):
    d = 0.3
    f = curve(d, (0, [240, 300][i]), (0.3, 620), (1, 200))
    wet = tone(f * (1 + 0.25 * np.sin(TAU * 41 * tt(d))), ((1, 1.0), (2, 0.5), (3, 0.3))) * hit_env(d, 0.008, 0.05)
    return mix(d, (0, 0.8 * wet), (0, 1.1 * whoosh(0.22, curve(0.22, (0, 900), (0.4, 2600), (1, 700)), swell(0.22, 0.25), 0.7)))


@sound("shot_throw", 2)
def _shot_throw(i):
    d = 0.26
    return mix(d, (0, 1.6 * whoosh(d, curve(d, (0, 700), (0.35, [2600, 3100][i]), (1, 900)), swell(d, 0.35, 1.5), 0.45)), (0, 0.35 * wood([520, 610][i])))


@sound("shot_foe", 2)
def _shot_foe(i):
    d = 0.5
    f = curve(d, (0, [190, 170][i]), (0.3, 330), (1, 140))
    y = tone(f * (1 + 0.12 * np.sin(TAU * 17 * tt(d))), ((1, 1.0), (2, 0.6), (3, 0.4), (5, 0.2))) * swell(d, 0.22, 1.3)
    return mix(d, (0, 0.7 * y), (0, 0.7 * whoosh(d, curve(d, (0, 500), (0.3, 1900), (1, 500)), swell(d, 0.25), 0.5)))


# ---------------------------------------------------------------- casts, one per school
@sound("cast")
def _cast(_i):
    d = 0.5
    return room(mix(d, (0, 1.1 * whoosh(d, curve(d, (0, 500), (0.5, 3200), (1, 1200)), swell(d, 0.4), 0.5)), (0.05, 0.3 * bell(880, 0.12)), (0.1, 0.3 * bell(1318.5, 0.14))), 0.4, 0.2)


@sound("cast_fire")
def _cast_fire(_i):
    d = 0.85
    air = whoosh(d, curve(d, (0, 260), (0.25, 1700), (0.6, 800), (1, 300)), swell(d, 0.22, 1.2), 0.9)
    flut = 1 + 0.45 * band(rng.standard_normal(len(air)), 8, 30, 1) / 0.12
    return room(mix(d, (0, 1.7 * air * np.clip(flut, 0.2, 2.2)), (0.02, 0.8 * thump(0.4, 170, 60, 0.11, 3.0)), (0.05, 0.7 * crackle(0.75, 46, 2.2))), 0.5, 0.18)


@sound("cast_ice")
def _cast_ice(_i):
    d = 0.95
    shards = grains(0.7, 20, lambda u: glass(rng.uniform(2100, 5600), rng.uniform(0.05, 0.13), rng.uniform(0.15, 0.5)), fall(1.5))
    air = whoosh(0.8, curve(0.8, (0, 1500), (0.4, 5600), (1, 2600)), swell(0.8, 0.35), 0.45)
    return room(mix(d, (0, 0.8 * air), (0.03, 0.75 * shards), (0, 0.35 * thump(0.25, 300, 140, 0.06)), (0.05, 0.3 * bell(1568, 0.3))), 0.8, 0.3, 600, 7000)


@sound("cast_storm")
def _cast_storm(_i):
    d = 0.95
    t = tt(0.6)
    gate = (rng.uniform(0, 1, int(0.6 * 260) + 2)[(t * 260).astype(int)] > 0.45).astype(float)
    buzz = saw(np.full(len(t), 118.0), 7000, 0.6) * gate * np.exp(-t / 0.2)
    crack = band(noise(0.3), 1400, 9000) * hit_env(0.3, 0.0004, 0.02)
    roll = band(noise(0.9), 60, 480) * curve(0.9, (0, 0.2), (0.12, 1), (0.4, 0.6), (1, 0)) * 1.6
    return room(mix(d, (0, 0.55 * buzz), (0, 1.3 * crack), (0.07, 0.8 * crack[: len(crack)]), (0.02, roll)), 0.7, 0.22)


@sound("cast_swarm")
def _cast_swarm(_i):
    d = 0.8
    t = tt(d)
    y = np.zeros(len(t))
    for _k in range(6):
        f = rng.uniform(150, 260) * (1 + 0.09 * np.sin(TAU * rng.uniform(3, 8) * t + rng.uniform(0, TAU)))
        y += saw(f, 6000, 0.8) * swell(d, rng.uniform(0.25, 0.6), 1.2) * (0.6 + 0.4 * np.sin(TAU * rng.uniform(17, 34) * t))
    wet = grains(0.5, 7, lambda u: tone(curve(0.07, (0, rng.uniform(200, 420)), (1, rng.uniform(500, 900)))) * hit_env(0.07, 0.01, 0.02), fall(2))
    return mix(d, (0, 0.22 * formants(y, [(900, 500, 1.0), (2600, 900, 0.7)], 0.08)), (0, 0.9 * wet), (0, 0.4 * thump(0.25, 200, 90, 0.06)))


@sound("cast_shadow")
def _cast_shadow(_i):
    d = 0.8
    suck = whoosh(0.4, curve(0.4, (0, 420), (1, 3000)), (tt(0.4) / 0.4) ** 2.4, 0.5)
    hiss = whoosh(0.55, curve(0.55, (0, 3400), (1, 700)), hit_env(0.55, 0.004, 0.13), 0.5)
    low = tone(curve(0.6, (0, 150), (1, 70)), ((1, 1.0), (2, 0.5), (3, 0.35))) * hit_env(0.6, 0.004, 0.13)
    return room(mix(d, (0, 1.2 * suck), (0.27, 1.1 * hiss), (0.27, 0.6 * low), (0.27, 0.2 * steel(2100, 0.1))), 0.6, 0.25)


@sound("cast_holy")
def _cast_holy(_i):
    d = 1.15
    return room(mix(d, (0, 1.0 * voices([392.0, 493.9, 587.3, 784.0], 1.0, swell(1.0, 0.25, 1.3), "ah")), (0.02, bell(1174.7, 0.4, 0.5)), (0.06, bell(1568.0, 0.35, 0.35)),
                    (0, 0.5 * whoosh(0.6, curve(0.6, (0, 900), (1, 5600)), swell(0.6, 0.4)))), 0.9, 0.3)


@sound("cast_blood")
def _cast_blood(_i):
    d = 0.75
    beat = thump(0.3, 130, 48, 0.09, 4.0)
    wet = whoosh(0.5, curve(0.5, (0, 420), (0.35, 1500), (1, 320)), swell(0.5, 0.3), 0.6)
    drip = grains(0.5, 8, lambda u: tone(curve(0.05, (0, rng.uniform(350, 600)), (1, rng.uniform(700, 1200)))) * hit_env(0.05, 0.006, 0.014) * 0.6, fall(1.5))
    return room(mix(d, (0, beat), (0.14, 0.8 * beat), (0.03, 1.3 * wet), (0.1, 0.8 * drip)), 0.4, 0.18)


@sound("cast_time")
def _cast_time(_i):
    d = 1.0
    tick = modal(0.1, [(2700, 0.012, 1.0), (4050, 0.008, 0.7), (1350, 0.022, 0.6)])
    rev = (bell(1318.5, 0.2, 0.8) + mix(0.8, (0, bell(1975.5, 0.15, 0.5))))[::-1]
    lay = [(0.045 * k * (1 + 0.12 * k), 0.85 * tick) for k in range(6)]
    lay += [(0.0, 0.7 * rev[-int(0.62 * SR):]), (0.62, 0.5 * bell(987.8, 0.25)), (0.0, 0.45 * whoosh(0.7, curve(0.7, (0, 3800), (1, 900)), swell(0.7, 0.8)))]
    return room(mix(d, *lay), 0.6, 0.25)


@sound("cast_stone")
def _cast_stone(_i):
    d = 0.85
    grind = band(noise(0.5), 120, 900) * swell(0.5, 0.4) * (0.55 + 0.45 * np.sign(np.sin(TAU * 37 * tt(0.5) + 3 * np.sin(TAU * 5 * tt(0.5)))))
    return room(mix(d, (0, 1.4 * grind), (0.02, 0.8 * rubble(0.75, 26, 160, 620, 1.6)), (0.16, 1.0 * thump(0.45, 150, 52, 0.12, 4.0)), (0.16, 0.8 * stone(210))), 0.5, 0.2)


@sound("cast_steel")
def _cast_steel(_i):
    d = 0.6
    draw = whoosh(0.3, curve(0.3, (0, 2600), (1, 6800)), swell(0.3, 0.7), 0.3)
    return room(mix(d, (0, 0.9 * draw), (0.0, 0.25 * steel(3100, 0.12)), (0.13, 1.5 * whoosh(0.32, curve(0.32, (0, 700), (0.4, 3000), (1, 800)), swell(0.32, 0.4, 1.5), 0.5)), (0.14, 0.4 * steel(1850, 0.16))), 0.4, 0.18)


@sound("cast_soul")
def _cast_soul(_i):
    d = 1.1
    t = tt(1.0)
    y = np.zeros(len(t))
    for det in (-0.012, 0.0, 0.015):
        f = curve(1.0, (0, 330), (0.35, 494), (1, 294)) * (1 + det + 0.022 * np.sin(TAU * 5.6 * t + rng.uniform(0, TAU)))
        y += saw(f, 4200, 1.3)
    ghost = formants(y / 3.0 + 0.25 * band(rng.standard_normal(len(t)), 700, 3500), [(420, 110, 1.0), (980, 160, 0.4), (2500, 300, 0.12)]) * swell(1.0, 0.3, 1.2)
    return room(mix(d, (0, 1.2 * ghost), (0, 0.6 * whoosh(0.8, curve(0.8, (0, 500), (0.4, 1800), (1, 600)), swell(0.8, 0.35))), (0.02, 0.35 * bell(587.3, 0.3))), 1.0, 0.35)


@sound("cast_tech")
def _cast_tech(_i):
    d = 0.5
    lay = [(0.0, 0.7 * wood(480)), (0.0, 0.5 * steel(1650, 0.05))]
    for k in range(5):
        lay.append((0.05 + 0.032 * k, 0.55 * modal(0.05, [(1900 + 90 * k, 0.008, 1.0), (3300, 0.005, 0.6)])))
    lay.append((0.23, 0.9 * steel(1250, 0.07)))
    lay.append((0.23, 0.8 * wood(300)))
    return mix(d, *lay)


@sound("cast_beast")
def _cast_beast(_i):
    d = 0.75
    y = growl(d, curve(d, (0, 120), (0.25, 215), (1, 105)), 0.9, swell(d, 0.22, 1.1), [(560, 160, 1.0), (1250, 260, 0.65), (2600, 420, 0.25)])
    return room(mix(d, (0, 1.0 * y), (0, 0.5 * whoosh(0.4, curve(0.4, (0, 700), (0.4, 2600), (1, 900)), swell(0.4, 0.3)))), 0.4, 0.18)


@sound("shift")
def _shift(_i):
    d = 0.9
    y = growl(0.6, curve(0.6, (0, 90), (0.4, 230), (1, 130)), 1.0, swell(0.6, 0.35, 1.1), [(520, 160, 1.0), (1200, 260, 0.6)])
    return room(mix(d, (0, 1.2 * whoosh(0.6, curve(0.6, (0, 380), (0.5, 3600), (1, 700)), swell(0.6, 0.45), 0.5)), (0.08, 0.9 * y), (0.25, 0.6 * thump(0.4, 170, 60, 0.1)),
                    (0.22, 0.35 * bell(740, 0.3))), 0.6, 0.25)


# ---------------------------------------------------------------- the pit
@sound("slam", 2)
def _slam(i):
    d = 1.0
    y = mix(d, (0, 1.3 * thump(0.7, [175, 155][i], 38, 0.16, 5.0)), (0, 1.1 * band(noise(0.4), 150, [2600, 2100][i]) * hit_env(0.4, 0.0008, 0.05)),
            (0.03, 0.75 * rubble(0.9, 30, 170, 760, 3.2)), (0.02, 0.6 * band(noise(0.8), 80, 500) * hit_env(0.8, 0.01, 0.16)))
    return room(drive(y, 1.5), 0.5, 0.2)


@sound("explode", 2)
def _explode(i):
    d = 1.25
    y = mix(d, (0, 1.6 * band(noise(1.2), 60, 3800) * hit_env(1.2, 0.0008, 0.05)), (0, 1.4 * thump(0.9, [140, 160][i], 34, 0.2, 5.0)),
            (0.02, 1.3 * band(noise(1.2), 70, 750) * hit_env(1.2, 0.012, 0.24)), (0.12, 0.55 * crackle(1.1, 60, 2.2, 900, 5200)), (0.1, 0.4 * rubble(1.0, 16, 200, 900, 2.5)))
    return room(drive(y, 2.0), 0.8, 0.22, 150, 3000)


@sound("barrel", 3)
def _barrel(i):
    f = [250, 290, 225][i]
    lay = [(0, 1.0 * wood(f)), (0.012, 0.9 * wood(f * 1.5)), (0.0, 0.6 * thump(0.2, 180, 85, 0.05))]
    y = mix(0.6, *lay) + grains(0.6, 15, lambda u: wood(rng.uniform(380, 1500), rng.uniform(0.25, 0.8) * (1 - 0.8 * u)), fall(4.5))
    return y + 0.7 * mix(0.6, (0.004, band(noise(0.25), 900, 5000) * hit_env(0.25, 0.001, 0.03)))


@sound("knock", 2)
def _knock(i):
    return mix(0.2, (0, wood([300, 345][i], 1.0)), (0, 0.45 * thump(0.15, 190, 100, 0.035)))


@sound("orb")
def _orb(_i):
    d = 0.7
    t = tt(d)
    y = tone(curve(d, (0, 130), (0.3, 260), (1, 115)) * (1 + 0.09 * np.sin(TAU * 14 * t)), ((1, 1.0), (2, 0.7), (3, 0.5), (4, 0.25), (6, 0.12)))
    return room(mix(d, (0, 0.8 * y * swell(d, 0.25, 1.2)), (0, 0.9 * whoosh(d, curve(d, (0, 350), (0.3, 1700), (1, 420)), swell(d, 0.28), 0.6))), 0.6, 0.25)


@sound("beam")
def _beam(_i):
    d = 1.5
    t = tt(d)
    a = curve(d, (0, 0), (0.06, 1), (0.7, 0.85), (1, 0))
    buzz = saw(98.0 * (1 + 0.01 * np.sin(TAU * 7 * t)), 6500, 0.75) + saw(np.full(len(t), 147.5), 6500, 0.8)
    y = formants(buzz * (0.8 + 0.2 * np.sin(TAU * 29 * t)), [(420, 260, 1.0), (1500, 600, 0.8), (3400, 900, 0.5)], 0.1)
    return room(mix(d, (0, 0.55 * drive(y * a, 2.0)), (0, 0.7 * whoosh(d, np.full(len(t), 2600.0) + 700 * np.sin(TAU * 3 * t), a, 0.6)), (0, 0.7 * thump(0.4, 190, 60, 0.1))), 0.6, 0.18)


@sound("teleport")
def _teleport(_i):
    d = 0.75
    suck = whoosh(0.2, curve(0.2, (0, 700), (1, 4200)), (tt(0.2) / 0.2) ** 2, 0.45)
    out = whoosh(0.4, curve(0.4, (0, 4600), (1, 900)), hit_env(0.4, 0.002, 0.08), 0.45)
    lay = [(0, 1.1 * suck), (0.18, 1.2 * out), (0.18, 0.75 * thump(0.25, 260, 90, 0.055))]
    for k, f in enumerate([1760, 2349, 1568]):
        lay.append((0.19 + 0.035 * k, bell(f, 0.12, 0.28)))
    return room(mix(d, *lay), 0.5, 0.25)


@sound("portal", 2)
def _portal(i):
    d = 0.8
    y = tone(curve(d, (0, [90, 80][i]), (0.45, 190), (1, 70)), ((1, 1.0), (2, 0.6), (3, 0.4))) * swell(d, 0.4, 1.4)
    return room(mix(d, (0, 0.8 * y), (0, 1.0 * whoosh(d, curve(d, (0, 300), (0.45, 1300), (1, 350)), swell(d, 0.42), 0.6)), (0.34, 0.5 * thump(0.35, 150, 60, 0.08))), 0.6, 0.25)


@sound("heal")
def _heal(_i):
    lay = [(0, 0.5 * whoosh(0.8, curve(0.8, (0, 1200), (1, 5200)), swell(0.8, 0.45), 0.4)), (0.0, 0.5 * voices([440.0, 554.4, 659.3], 0.9, swell(0.9, 0.3, 1.3), "oo"))]
    for k, f in enumerate([659.3, 880.0, 1108.7]):
        lay.append((0.075 * k, bell(f, 0.35, 0.5)))
    return room(mix(1.1, *lay), 0.7, 0.28)


@sound("shatter", 2)
def _shatter(i):
    d = 0.7
    y = grains(d, 26, lambda u: glass(rng.uniform(1700, 6200), rng.uniform(0.02, 0.09), rng.uniform(0.25, 0.9) * (1.05 - u)), fall(5.5))
    return mix(d, (0, 0.9 * y), (0, 1.1 * band(noise(0.3), 1500, 8500) * hit_env(0.3, 0.0005, 0.03)), (0, 0.55 * thump(0.2, [320, 280][i], 130, 0.04)))


@sound("zap", 2)
def _zap(i):
    d = 0.6
    t = tt(0.35)
    gate = (rng.uniform(0, 1, int(0.35 * 420) + 2)[(t * 420).astype(int)] > 0.4).astype(float)
    buzz = saw(np.full(len(t), [131.0, 117.0][i]), 9000, 0.5) * gate * np.exp(-t / 0.075)
    return room(mix(d, (0, 0.5 * buzz), (0, 1.6 * band(noise(0.3), 1100, 10000) * hit_env(0.3, 0.0003, 0.014)), (0.028, 0.9 * band(noise(0.3), 1500, 9000) * hit_env(0.3, 0.0003, 0.011)),
                    (0, 0.8 * thump(0.3, 260, 70, 0.06, 4.0))), 0.5, 0.2)


@sound("trap", 2)
def _trap(i):
    f = [1350, 1200][i]
    return mix(0.42, (0, 0.8 * steel(f, 0.055)), (0.0, 0.8 * wood(380)), (0.042, 1.0 * steel(f * 0.82, 0.09)), (0.042, 0.8 * thump(0.15, 260, 120, 0.03)),
               (0.05, 0.3 * tone(curve(0.25, (0, 900), (1, 1500)) * (1 + 0.1 * np.sin(TAU * 40 * tt(0.25)))) * hit_env(0.25, 0.002, 0.05)))


@sound("blood", 2)
def _blood(i):
    d = 0.4
    drip = grains(d, 9, lambda u: tone(curve(0.05, (0, rng.uniform(280, 520)), (1, rng.uniform(600, 1100)))) * hit_env(0.05, 0.005, 0.014) * rng.uniform(0.3, 0.8), fall(3))
    return mix(d, (0, 1.4 * whoosh(0.25, curve(0.25, (0, [900, 1100][i]), (0.3, 1900), (1, 400)), hit_env(0.25, 0.004, 0.06), 0.7)), (0, 0.6 * thump(0.2, 190, 80, 0.045)), (0.03, 0.8 * drip))


@sound("soul", 2)
def _soul(i):
    d = 0.6
    f = [587.3, 659.3][i]
    y = tone(curve(d, (0, f), (0.5, f * 1.33), (1, f * 1.5)) * (1 + 0.012 * np.sin(TAU * 7 * tt(d))), ((1, 1.0), (2, 0.25))) * swell(d, 0.3, 1.4)
    return room(mix(d, (0, 0.5 * y), (0, 0.5 * whoosh(d, curve(d, (0, 900), (1, 3000)), swell(d, 0.4), 0.4))), 0.7, 0.35)


@sound("hatch", 2)
def _hatch(i):
    d = 0.5
    wet = grains(0.35, 9, lambda u: tone(curve(0.06, (0, rng.uniform(180, 360)), (1, rng.uniform(420, 800)))) * hit_env(0.06, 0.008, 0.018) * rng.uniform(0.5, 1.0), fall(2.5))
    chirp = tone(curve(0.16, (0, [900, 1050][i]), (0.4, 1700), (1, 1200)) * (1 + 0.1 * np.sin(TAU * 55 * tt(0.16))), ((1, 1.0), (2, 0.4))) * swell(0.16, 0.3)
    return mix(d, (0, 0.9 * wet), (0.0, 0.8 * band(noise(0.2), 500, 3000) * hit_env(0.2, 0.003, 0.03)), (0.17, 0.35 * chirp))


@sound("telegraph")
def _telegraph(_i):
    d = 0.55
    y = tone(curve(d, (0, 105), (1, 165)), ((1, 1.0), (2, 0.8), (3, 0.6), (4, 0.4), (5, 0.25))) * swell(d, 0.75, 1.3)
    return mix(d, (0, 0.8 * y * (0.7 + 0.3 * np.sin(TAU * 21 * tt(d)))), (0, 0.5 * whoosh(d, curve(d, (0, 300), (1, 1300)), swell(d, 0.8), 0.6)))


@sound("rumble")
def _rumble(_i):
    d = 1.9
    y = band(noise(d), 70, 420) * curve(d, (0, 0), (0.12, 1), (0.6, 0.8), (1, 0)) * 1.7
    return room(mix(d, (0, drive(y, 1.8)), (0.05, 0.8 * rubble(1.8, 46, 140, 600, 0.8)), (0.0, 0.8 * thump(0.7, 110, 40, 0.2, 4.0))), 0.6, 0.2)


@sound("seal")
def _seal(_i):
    d = 1.5
    t = tt(1.05)
    grind = band(noise(1.05), 110, 800) * curve(1.05, (0, 0), (0.1, 1), (0.85, 0.9), (1, 0.2)) * (0.6 + 0.4 * np.abs(np.sin(TAU * 9 * t + 2 * np.sin(TAU * 1.7 * t))))
    return room(mix(d, (0, 1.7 * grind), (0, 0.6 * rubble(1.0, 22, 150, 520, 0.4)), (1.0, 1.3 * thump(0.45, 140, 45, 0.12, 4.5)), (1.0, 1.0 * stone(190))), 0.8, 0.28)


@sound("chest")
def _chest(_i):
    creak_f = curve(0.4, (0, 210), (0.5, 330), (1, 270)) * (1 + 0.05 * np.sin(TAU * 11 * tt(0.4)))
    creak = formants(saw(creak_f, 5000, 0.8) * (np.sin(TAU * 34 * tt(0.4)) > -0.2), [(900, 260, 1.0), (1900, 400, 0.6)]) * swell(0.4, 0.5)
    lay = [(0, 0.7 * wood(260)), (0.02, 0.5 * creak), (0.36, 0.9 * wood(210))]
    for k in range(6):
        lay.append((0.42 + 0.05 * k, coin(rng.uniform(2700, 4200), 0.07, 0.6)))
    for k, f in enumerate([587.3, 740.0, 880.0, 1174.7]):
        lay.append((0.45 + 0.07 * k, bell(f, 0.45, 0.45)))
    return room(mix(1.6, *lay), 0.8, 0.3)


@sound("shrine")
def _shrine(_i):
    lay = [(0, 1.0 * voices([293.7, 349.2, 440.0], 1.6, swell(1.6, 0.3, 1.2), "oh")), (0, 0.4 * thump(0.5, 140, 60, 0.14)), (0, 0.4 * whoosh(1.2, curve(1.2, (0, 500), (1, 3600)), swell(1.2, 0.5)))]
    for k, f in enumerate([880.0, 698.5, 1174.7]):
        lay.append((0.1 + 0.14 * k, bell(f, 0.6, 0.45)))
    return room(mix(1.9, *lay), 1.2, 0.35)


@sound("stairs")
def _stairs(_i):
    lay = [(0.17 * k, (0.9 - 0.13 * k) * stone(190 + 14 * (k % 2))) for k in range(5)]
    lay += [(0.17 * k, (0.6 - 0.09 * k) * thump(0.2, 130, 70, 0.045)) for k in range(5)]
    lay.append((0.0, 0.6 * whoosh(1.2, curve(1.2, (0, 900), (1, 260)), swell(1.2, 0.5), 0.6)))
    return room(mix(1.2, *lay), 1.2, 0.4, 200, 2600)


# ---------------------------------------------------------------- voices of war
@sound("wave")
def _wave(_i):
    a = 0.55
    b = 1.25
    f1 = curve(a, (0, 138), (0.12, 146.8), (1, 146.8))
    f2 = curve(b, (0, 146.8), (0.06, 220.0), (0.9, 220.0), (1, 214))
    y = mix(1.9, (0, horn(f1, curve(a, (0, 0), (0.12, 0.9), (0.8, 0.75), (1, 0)), 0.8)), (0.5, horn(f2, curve(b, (0, 0), (0.08, 0.95), (0.35, 0.8), (0.7, 1.0), (1, 0)), 1.0)),
            (0.0, 0.7 * thump(0.5, 120, 55, 0.14, 3.0)), (0.5, 0.9 * thump(0.6, 120, 50, 0.17, 3.0)))
    return room(y, 1.3, 0.4, 200, 3200)


@sound("warcry")
def _warcry(_i):
    d = 0.95
    shout = np.zeros(int(d * SR))
    for base in (118, 141, 163, 187):
        f = curve(d, (0, base), (0.25, base * 1.45), (1, base * 1.05)) * rng.uniform(0.98, 1.02)
        shout += growl(d, f, 0.45, swell(d, 0.25, 1.0), [(690, 140, 1.0), (1180, 190, 0.7), (2550, 320, 0.3)])
    return room(mix(d, (0, 0.4 * shout), (0.0, 0.7 * thump(0.45, 150, 55, 0.12, 4.0))), 0.7, 0.28)


@sound("roar", 2)
def _roar(i):
    d = 1.6
    base = [92, 78][i]
    y = growl(d, curve(d, (0, base), (0.18, base * 1.9), (0.55, base * 1.45), (1, base * 0.7)), 1.0, curve(d, (0, 0), (0.1, 0.9), (0.3, 1), (0.65, 0.75), (1, 0)),
              [(430, 150, 1.0), (980, 260, 0.8), (1900, 420, 0.4), (3200, 600, 0.15)])
    z = growl(d, curve(d, (0, base * 1.5), (0.2, base * 2.6), (1, base * 1.1)), 1.0, swell(d, 0.3, 1.0), [(640, 200, 1.0), (1500, 320, 0.6)])
    return room(mix(d, (0, 0.9 * y), (0.03, 0.4 * z)), 1.0, 0.32)


@sound("boss")
def _boss(_i):
    d = 2.6
    gong = modal(2.4, [(98, 1.1, 1.0), (147, 0.9, 0.7), (213, 0.8, 0.8), (291, 0.6, 0.7), (402, 0.5, 0.6), (566, 0.35, 0.5), (811, 0.25, 0.35), (1190, 0.16, 0.25)], 0.006)
    base = 80.0
    y = growl(1.7, curve(1.7, (0, base), (0.2, base * 1.9), (0.6, base * 1.4), (1, base * 0.7)), 1.0, curve(1.7, (0, 0), (0.14, 0.9), (0.35, 1), (0.7, 0.7), (1, 0)),
              [(430, 150, 1.0), (980, 260, 0.75), (1900, 420, 0.35)])
    return room(mix(d, (0, 0.55 * gong), (0, 1.1 * thump(0.8, 130, 42, 0.2, 4.5)), (0.42, 0.95 * y)), 1.4, 0.35)


@sound("gong")
def _gong(_i):
    parts = [(131, 1.0, 1.0), (196, 0.9, 0.7), (274, 0.8, 0.9), (377, 0.7, 0.7), (512, 0.5, 0.6), (689, 0.45, 0.5), (931, 0.3, 0.45), (1287, 0.22, 0.3), (1820, 0.14, 0.2)]
    return room(mix(2.4, (0, 0.8 * modal(2.3, parts, 0.004)), (0, 0.8 * thump(0.5, 160, 60, 0.12, 3.5)), (0, 0.4 * band(noise(0.3), 800, 5000) * hit_env(0.3, 0.001, 0.04))), 1.2, 0.3)


@sound("clear")
def _clear(_i):
    notes = [(0.0, 293.7, 0.24), (0.16, 370.0, 0.24), (0.32, 440.0, 0.3), (0.5, 587.3, 0.95)]
    lay = [(at, 0.75 * horn(np.full(int(d * SR), f), curve(d, (0, 0), (0.08, 0.9), (0.7, 0.7), (1, 0)), 0.9)) for at, f, d in notes]
    lay.append((0.5, 0.6 * horn(np.full(int(0.95 * SR), 370.0), curve(0.95, (0, 0), (0.1, 0.7), (0.7, 0.6), (1, 0)), 0.7)))
    lay.append((0.5, 0.6 * horn(np.full(int(0.95 * SR), 220.0), curve(0.95, (0, 0), (0.1, 0.8), (0.7, 0.6), (1, 0)), 0.7)))
    lay += [(0.5, 0.8 * thump(0.6, 130, 55, 0.16, 3.0)), (0.0, 0.6 * thump(0.3, 140, 70, 0.08, 3.0)), (0.32, 0.6 * thump(0.3, 140, 70, 0.08, 3.0)), (0.5, bell(1174.7, 0.5, 0.35))]
    return room(mix(1.6, *lay), 1.1, 0.32, 200, 4000)


@sound("victory")
def _victory(_i):
    def blow(at, f, d, v=0.8, br=0.95):
        return (at, v * horn(np.full(int(d * SR), f), curve(d, (0, 0), (min(0.3, 0.03 / d), 0.95), (0.75, 0.75), (1, 0)), br))
    lay = [blow(0.0, 293.7, 0.2), blow(0.2, 293.7, 0.2), blow(0.4, 293.7, 0.2), blow(0.6, 440.0, 0.62), blow(1.2, 392.0, 0.2), blow(1.4, 440.0, 0.2), blow(1.6, 587.3, 1.7)]
    lay += [blow(0.6, 293.7, 0.62, 0.5), blow(1.6, 440.0, 1.7, 0.55), blow(1.6, 370.0, 1.7, 0.5), blow(1.6, 146.8, 1.7, 0.7)]
    lay += [(1.6, 0.8 * voices([293.7, 440.0, 587.3, 740.0], 1.8, swell(1.8, 0.2, 1.2), "ah"))]
    for at in (0.0, 0.2, 0.4, 0.6, 1.2, 1.4, 1.6):
        lay.append((at, 0.8 * thump(0.45, 130, 52, 0.12, 3.5)))
    lay += [(1.6, bell(1174.7, 0.8, 0.45)), (1.6, 0.5 * band(noise(1.4), 3000, 10000) * hit_env(1.4, 0.004, 0.35))]
    return room(mix(3.5, *lay), 1.4, 0.35, 200, 4200)


@sound("defeat")
def _defeat(_i):
    def blow(at, f, d, v=0.8):
        return (at, v * horn(curve(d, (0, f), (0.8, f), (1, f * 0.97)), curve(d, (0, 0), (0.12, 0.7), (0.7, 0.55), (1, 0)), 0.5))
    lay = [blow(0.0, 220.0, 0.75), blow(0.7, 207.7, 0.75), blow(1.4, 174.6, 0.75), blow(2.1, 146.8, 1.4), blow(2.1, 110.0, 1.4, 0.7), blow(0.0, 146.8, 0.75, 0.5), blow(1.4, 116.5, 0.75, 0.5)]
    lay += [(at, 0.9 * thump(0.7, 95, 42, 0.2, 3.5)) for at in (0.0, 0.7, 1.4, 2.1)]
    lay += [(2.1, 0.6 * voices([146.8, 174.6, 220.0], 1.4, swell(1.4, 0.25, 1.2), "oo"))]
    return room(mix(3.5, *lay), 1.5, 0.38, 150, 2600)


@sound("death")
def _death(_i):
    d = 2.0
    moan = growl(0.9, curve(0.9, (0, 210), (0.2, 225), (1, 82)), 0.55, swell(0.9, 0.15, 1.1), [(600, 140, 1.0), (1040, 190, 0.55), (2400, 300, 0.15)])
    toll = bell(220.0, 1.0, 0.8) + 0.5 * mix(4.0, (0, bell(330.0, 0.7)))
    return room(mix(d, (0, 1.2 * thump(0.8, 130, 40, 0.2, 4.5)), (0.02, 0.8 * moan), (0.12, 0.7 * toll[: int(1.8 * SR)]), (0.35, 0.8 * thump(0.5, 110, 45, 0.12, 3.5))), 1.3, 0.35, 150, 3000)


@sound("heartbeat")
def _heartbeat(_i):
    return mix(0.55, (0, 1.0 * thump(0.25, 120, 52, 0.055, 4.0)), (0.19, 0.75 * thump(0.25, 105, 48, 0.06, 4.0)))


@sound("thunder", 2)
def _thunder(i):
    d = 2.6
    roll = band(noise(d), 45, 520) * curve(d, (0, 0.1), (0.05, 1), (0.16, 0.45), (0.28, 0.85), (0.45, 0.4), (0.6, 0.5), (1, 0)) * 2.0
    crack = band(noise(0.5), 700, 6000) * hit_env(0.5, 0.002, 0.06)
    return room(mix(d, (0, drive(roll, 2.0)), (0, [0.9, 0.45][i] * crack), (0.09, 0.5 * crack)), 1.2, 0.25, 80, 2200)


# ---------------------------------------------------------------- ambience (seamless loops)
def looped(x, fade=0.5):
    """Folds the tail over the head so the end runs into the start."""
    n = int(fade * SR)
    u = np.linspace(0, 1, n)
    y = x[:-n].copy()
    y[:n] = x[:n] * np.sin(u * np.pi / 2) + x[-n:] * np.cos(u * np.pi / 2)
    return y


@sound("amb_fire", loop=True)
def _amb_fire(_i):
    d = 6.5
    t = tt(d)
    body = band(noise(d), 90, 650, 1) * (0.75 + 0.25 * np.sin(TAU * 0.9 * t) * np.sin(TAU * 0.37 * t + 1)) * 1.1
    hiss = band(noise(d), 2500, 9000, 1) * 0.12
    def pop(_u):
        big = rng.uniform() < 0.18
        return band(noise(0.06), 700 if big else 1700, 6500) * hit_env(0.06, 0.0004, rng.uniform(0.004, 0.02 if big else 0.008)) * rng.uniform(0.4, 2.6 if big else 1.4)
    return looped(body + hiss + 1.1 * grains(d, 95, pop))


@sound("amb_rain", loop=True)
def _amb_rain(_i):
    d = 5.5
    bed = band(noise(d), 900, 8500, 1) * 0.8 + band(noise(d), 200, 900, 1) * 0.35
    drops = grains(d, 420, lambda u: tone(np.full(int(0.012 * SR), rng.uniform(1300, 4200))) * hit_env(0.012, 0.001, 0.003) * rng.uniform(0.1, 0.5))
    return looped(bed + drops)


@sound("amb_wind", loop=True)
def _amb_wind(_i):
    d = 8.5
    c = curve(d, (0, 420), (0.18, 760), (0.33, 480), (0.55, 980), (0.72, 540), (0.88, 700), (1, 420))
    a = curve(d, (0, 0.55), (0.18, 0.95), (0.33, 0.6), (0.55, 1.0), (0.72, 0.6), (0.88, 0.8), (1, 0.55))
    return looped(whoosh(d, c, a, 0.33, 2048) + 0.5 * whoosh(d, c * 2.7, a ** 2, 0.18, 2048) + 0.5 * band(noise(d), 60, 260, 1))


@sound("amb_cave", loop=True)
def _amb_cave(_i):
    d = 9.5
    t = tt(d)
    low = tone(np.full(len(t), 73.4), ((1, 1.0), (2, 0.45), (3, 0.25))) * (0.7 + 0.3 * np.sin(TAU * t / 4.5)) * 0.2
    air = whoosh(d, 330 + 90 * np.sin(TAU * t / 4.5), np.full(len(t), 0.5), 0.45, 2048)
    def drip(_u):
        f = rng.uniform(900, 1900)
        return tone(curve(0.09, (0, f * 0.8), (0.3, f), (1, f * 1.25))) * hit_env(0.09, 0.002, 0.018) * rng.uniform(0.25, 0.8)
    wet = room(grains(d, 7, drip), 1.6, 0.8, 500, 5000, 0.05)[: len(t)]
    return looped(low + air + wet)


# ---------------------------------------------------------------- output
def loudness(x):
    """Loudest 100 ms after a rough ear curve."""
    y = shape(x, lambda f: (f / 700.0) ** 2 / (1 + (f / 700.0) ** 2) * 1.0 / np.sqrt(1 + (f / 9000.0) ** 4) + 0.12)
    k = int(0.1 * SR)
    p = np.convolve(y ** 2, np.ones(k) / k, mode="same") if len(y) > k else np.array([np.sum(y ** 2) / k])
    return float(np.sqrt(np.max(p)))


def level(x, loop):
    """Equal loudness for every sound, a soft ceiling instead of clipping, silence at both ends."""
    x = x - np.mean(x)
    x = x * (0.17 / (loudness(x) + 1e-9))
    x = np.where(np.abs(x) > 0.6, np.sign(x) * (0.6 + 0.37 * np.tanh((np.abs(x) - 0.6) / 0.37)), x)
    if not loop:
        cut = np.nonzero(np.abs(x) > 0.0012)[0]
        x = x[: min(len(x), cut[-1] + int(0.01 * SR))] if len(cut) else x
        a, r = int(0.0005 * SR), min(len(x) // 4, int(0.02 * SR))
        x[:a] *= np.linspace(0, 1, a)
        x[-r:] *= np.linspace(1, 0, r) ** 1.5
    return x


def write(path, x):
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((np.clip(x, -1, 1) * 32700).astype("<i2").tobytes())


def sheet(path, items):
    from PIL import Image, ImageDraw
    cw, ch, cols = 300, 150, 6
    rows = (len(items) + cols - 1) // cols
    im = Image.new("RGB", (cw * cols, ch * rows), (18, 16, 20))
    dr = ImageDraw.Draw(im)
    for k, (name, x) in enumerate(items):
        ox, oy = (k % cols) * cw, (k // cols) * ch
        frame = 512
        hop = max(64, len(x) // (cw - 10))
        cols_ = []
        for i in range(0, max(1, len(x) - frame), hop):
            s = np.abs(np.fft.rfft(x[i:i + frame] * np.hanning(frame)))
            cols_.append(20 * np.log10(s + 1e-4))
        a = np.array(cols_).T if cols_ else np.zeros((257, 1))
        lf = np.geomspace(60, SR / 2 - 100, 90)
        a = a[(lf / (SR / frame)).astype(int)][::-1]
        a = np.clip((a + 35) / 65, 0, 1)
        rgb = np.stack([a ** 0.8, a ** 1.6 * 0.8, a ** 3 * 0.6 + 0.08], -1)
        g = Image.fromarray((np.clip(rgb, 0, 1) * 255).astype(np.uint8)).resize((min(cw - 6, a.shape[1]), 90))
        im.paste(g, (ox + 2, oy + 16))
        st = max(1, len(x) // (cw - 6))
        for j in range(0, min(cw - 6, len(x) // st)):
            seg = x[j * st:(j + 1) * st]
            dr.line([(ox + 2 + j, oy + 128 - 20 * float(seg.max())), (ox + 2 + j, oy + 128 - 20 * float(seg.min()))], fill=(240, 180, 90))
        dr.text((ox + 4, oy + 2), "%s  %.2fs pk%.2f" % (name, len(x) / SR, np.max(np.abs(x))), fill=(255, 255, 255))
    im.save(path)


def main():
    args = sys.argv[1:]
    out_sheet = None
    if "--sheet" in args:
        i = args.index("--sheet")
        out_sheet = args[i + 1]
        del args[i:i + 2]
    os.makedirs(OUT, exist_ok=True)
    items = []
    total = 0
    for name, (f, variants, loop) in SOUNDS.items():
        if args and name not in args:
            continue
        for i in range(variants):
            # every file has its own seed, so rendering one sound alone gives the same result
            globals()["rng"] = np.random.default_rng([1347, i] + [ord(c) for c in name])
            x = level(f(i), loop)
            fn = "%s_%d" % (name, i + 1) if variants > 1 else name
            write(os.path.join(OUT, fn + ".wav"), x)
            items.append((fn, x))
            total += len(x)
    print("%d files, %.1f s of sound" % (len(items), total / SR))
    if out_sheet:
        sheet(out_sheet, items)


if __name__ == "__main__":
    main()
