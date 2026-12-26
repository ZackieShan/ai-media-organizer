"""Renders the synthesised sounds of the dream to assets/audio/synth_*.wav (the native game plays them back;
the browser version makes the same sounds as it runs).

    python3 tools/make_audio.py

The PA system playing something you almost recognise, the ocean, two slightly different tones (one for each ear),
a party a long way up, applause, footsteps. Needs numpy only.
"""
import json
import os
import wave

import numpy as np

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "audio")
SR = 22050
rng = np.random.default_rng(1998)


def brown(n):
    """The same noise the browser version uses: white, with a slow wander under it."""
    w = rng.uniform(-1, 1, n)
    out = np.empty(n)
    last = 0.0
    for i in range(n):
        last = (last + 0.02 * w[i]) / 1.02
        out[i] = w[i] * 0.5 + last * 6
    return out


def biquad(x, kind, freq, q=0.7071, sr=SR):
    """One two-pole filter, as in the Web Audio API."""
    w0 = 2 * np.pi * freq / sr
    cw, sw = np.cos(w0), np.sin(w0)
    alpha = sw / (2 * q)
    if kind == "lowpass":
        b = [(1 - cw) / 2, 1 - cw, (1 - cw) / 2]
    elif kind == "bandpass":
        b = [alpha, 0.0, -alpha]
    else:
        raise ValueError(kind)
    a = [1 + alpha, -2 * cw, 1 - alpha]
    b0, b1, b2 = (v / a[0] for v in b)
    a1, a2 = a[1] / a[0], a[2] / a[0]
    y = np.empty_like(x)
    x1 = x2 = y1 = y2 = 0.0
    for i in range(len(x)):
        v = b0 * x[i] + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
        x2, x1, y2, y1 = x1, x[i], y1, v
        y[i] = v
    return y


def looped(make, seconds, sr=SR):
    """Run a filter chain twice round a loop and keep the second lap, so the end meets the start."""
    n = int(round(seconds * sr))
    return make(n * 2)[n:]


def tt(n, sr=SR):
    return np.arange(n) / sr


def save(name, data, sr=SR, peak=0.9, table=None, gain=1.0, loop=False):
    data = np.asarray(data, dtype=np.float64)
    top = float(np.max(np.abs(data))) or 1.0
    k = peak / top
    pcm = np.clip(data * k * 32767.0, -32767, 32767).astype("<i2")
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as f:
        f.setnchannels(1 if pcm.ndim == 1 else pcm.shape[1])
        f.setsampwidth(2)
        f.setframerate(sr)
        f.writeframes(pcm.tobytes())
    if table is not None:
        # how loud to play the file so that it is as loud as it was made
        table[name] = {"gain": round(gain / k, 5), "loop": loop, "seconds": round(len(pcm) / sr, 3)}
    print(f"{name:20s} {len(pcm) / sr:6.2f} s  gain {gain / k:.4f}")


def env_exp(n, vol, dur, sr=SR):
    """setValueAtTime(vol) then exponentialRampToValueAtTime(0.0008, dur)."""
    t = tt(n, sr)
    return vol * (0.0008 / vol) ** np.clip(t / dur, 0, 1)


def burst(kind, freq, q, vol, dur, noise, sr=SR):
    n = int((dur + 0.05) * sr)
    start = int(rng.uniform(0, len(noise) - n - 1))
    return biquad(noise[start:start + n], kind, freq, q) * env_exp(n, vol, dur)


def ping(freq, dur, vol, sr=SR):
    n = int((dur + 0.05) * sr)
    return np.sin(2 * np.pi * freq * tt(n)) * env_exp(n, vol, dur)


def mixdown(parts, sr=SR):
    """parts: [(start seconds, samples)]"""
    n = max(int(s * sr) + len(d) for s, d in parts)
    out = np.zeros(n)
    for s, d in parts:
        i = int(s * sr)
        out[i:i + len(d)] += d
    return out


def main():
    os.makedirs(OUT, exist_ok=True)
    table = {}
    noise = brown(SR * 6)

    # ---- indoors: air handling and mains hum
    n = SR * 8
    air = looped(lambda m: biquad(np.resize(brown(n), m), "lowpass", 260), 8) * 0.05
    t = tt(n)
    hum = 0.012 * (np.sin(2 * np.pi * 60 * t) + 0.5 * np.sin(2 * np.pi * 120 * t) + 0.12 * np.sin(2 * np.pi * 180 * t))
    save("synth_indoor", air + hum, table=table, loop=True)

    # ---- the ocean: it breathes, slowly (two breaths to the loop)
    secs = 2 / 0.11
    n = int(round(secs * SR))
    src = brown(n)
    sea = looped(lambda m: biquad(np.resize(src, m), "lowpass", 520), secs)
    sea *= 0.16 + 0.09 * np.sin(2 * np.pi * 0.11 * tt(n))
    save("synth_ocean", sea, table=table, loop=True)

    # ---- an arcade, far away: three square waves that cannot hold their notes
    n = SR * 10
    t = tt(n)
    arc = np.zeros(n)
    for f, l in ((311, 0.9), (415, 1.5), (523, 2.1)):
        phase = 2 * np.pi * f * t - (f * 0.25 / l) * (np.cos(2 * np.pi * l * t) - 1)
        arc += np.sign(np.sin(phase))
    arc = biquad(arc, "lowpass", 5200) * 0.016
    save("synth_arcade", arc, table=table, loop=True)

    # ---- a tone in the left ear, a different tone in the right
    n = SR * 2
    t = tt(n)
    tones = np.stack([np.sin(2 * np.pi * 200 * t), np.sin(2 * np.pi * 204 * t)], axis=1) * 0.035
    save("synth_tones", tones, table=table, loop=True)

    # ---- a party a long way up: bass through a wall, and a crowd that is not there
    n = SR * 8
    t = tt(n)
    beat = (t * 2.0) % 1.0
    thump = np.sin(2 * np.pi * 52 * t) * np.exp(-beat * 5.0) * 0.12
    src = brown(n)
    crowd = looped(lambda m: biquad(np.resize(src, m), "bandpass", 700, 0.6), 8)
    crowd *= 0.05 * (0.75 + 0.25 * np.sin(2 * np.pi * 0.25 * t) * np.sin(2 * np.pi * 0.125 * t + 1.0))
    save("synth_party", thump + crowd, table=table, loop=True)

    # ---- the PA: slow, wrong, half-remembered music, through a small speaker and a long echo
    scale = [261.63, 293.66, 329.63, 392.0, 440.0, 493.88, 523.25, 587.33]
    chords = [[0, 2, 4], [3, 5, 7], [1, 3, 5], [0, 2, 5]]
    bars, bar = 16, 3.6
    sr = 16000
    n = int(bars * bar * sr)
    dry = np.zeros(n)

    def note(f, t0, dur, vol, kind):
        m = int((dur + 0.05) * sr)
        t = np.arange(m) / sr
        f1 = f * (1 + (rng.random() - 0.5) * 0.012)                      # warped tape
        ph = 2 * np.pi * (f * 0.994 * t + (f1 - f * 0.994) * np.minimum(t, dur) ** 2 / (2 * dur))
        wav = np.sin(ph) if kind == "sine" else (2 / np.pi) * np.arcsin(np.sin(ph))
        env = np.where(t < 0.12, vol * t / 0.12, vol * (0.0008 / vol) ** np.clip((t - 0.12) / (dur - 0.12), 0, 1))
        i = int(t0 * sr)
        idx = (i + np.arange(m)) % n                                       # wraps: the tape is a loop
        np.add.at(dry, idx, wav * env)

    for b in range(bars):
        ch = chords[b % len(chords)]
        t0 = b * bar + 0.05
        for i, k in enumerate(ch):
            note(scale[k] / 2, t0 + i * 0.02, 3.4, 0.05, "triangle")
        for k in range(4):
            if rng.random() < 0.75:
                deg = min(7, ch[int(rng.random() * 3)] + (1 if rng.random() < 0.3 else 0))
                note(scale[deg] * (2 if rng.random() < 0.25 else 1), t0 + k * 0.9 + rng.random() * 0.05, 1.5, 0.06, "sine")

    def pa(m):
        x = np.resize(dry, m)
        d = int(0.43 * sr)
        # delay with a damped feedback path
        w0 = 2 * np.pi * 1500 / sr
        cw, sw = np.cos(w0), np.sin(w0)
        alpha = sw / (2 * 0.7071)
        a0 = 1 + alpha
        b0, b1, b2 = (1 - cw) / 2 / a0, (1 - cw) / a0, (1 - cw) / 2 / a0
        a1, a2 = -2 * cw / a0, (1 - alpha) / a0
        line = np.zeros(m)          # what goes into the delay
        wet = np.zeros(m)           # what comes out of it
        x1 = x2 = y1 = y2 = 0.0
        for i in range(m):
            out = line[i - d] if i >= d else 0.0
            wet[i] = out
            v = b0 * out + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
            x2, x1, y2, y1 = x1, out, y1, v
            line[i] = x[i] + 0.55 * v
        return biquad(x + wet, "bandpass", 900, 0.5, sr)

    muzak = looped(pa, bars * bar, sr)
    save("synth_muzak", muzak, sr=sr, table=table, loop=True)

    # ---- footsteps
    for i in range(5):
        tile = mixdown([(0, burst("bandpass", 1700 + rng.random() * 500, 1.2, 0.085, 0.05, noise)), (0, burst("lowpass", 180, 0.7071, 0.14, 0.07, noise))])
        save(f"synth_step_tile_{i}", tile, table=table)
    for i in range(4):
        save(f"synth_step_sand_{i}", burst("lowpass", 700, 0.7071, 0.10, 0.16, noise), table=table)

    # ---- things that happen once
    save("synth_thud", mixdown([(0, burst("lowpass", 140, 0.7071, 0.5, 0.18, noise)), (0, ping(70, 0.25, 0.2))]), table=table)
    save("synth_bell", mixdown([(0, ping(1568, 1.4, 0.12)), (0, ping(1568 * 2.01, 0.9, 0.04)), (0.32, ping(1568, 1.6, 0.12)), (0.32, ping(1568 * 2.01, 0.9, 0.04))]), table=table)
    save("synth_ding", mixdown([(0, ping(1046.5, 1.8, 0.09)), (0.28, ping(784, 2.2, 0.08))]), table=table)
    save("synth_knock", mixdown([(0, burst("lowpass", 160, 0.7071, 0.5, 0.12, noise)), (0.22, burst("lowpass", 160, 0.7071, 0.4, 0.12, noise))]), table=table)
    for i in range(4):
        # somebody speaking, with the words taken out
        parts = [(k * 0.19, burst("bandpass", 320 + rng.random() * 260, 3, 0.16, 0.16 + rng.random() * 0.1, noise)) for k in range(5)]
        save(f"synth_murmur_{i}", mixdown(parts), table=table)
    for name, amount in (("synth_applause", 1.0), ("synth_applause_few", 0.6)):
        parts = []
        for _ in range(round(160 * amount)):
            when = rng.random() * 3.2 * (0.5 + amount / 2) + rng.random() * 0.4
            parts.append((when, burst("bandpass", 1100 + rng.random() * 1700, 1.4, 0.05 + rng.random() * 0.05, 0.035, noise)))
        save(name, mixdown(parts), table=table)

    with open(os.path.join(OUT, "synth.json"), "w") as f:
        json.dump(table, f, indent=1)


if __name__ == "__main__":
    main()
