"""Makes the game's recorded sounds, assets/audio/sfx_*.wav and sfx.json, from the recordings in tools/sfx_src/
(generated with Layer by tools/get_sfx.py). A sound named sfx_X is played in place of the synthesised synth_X
(see native/audio.gd), at the loudness the synthesised one had, so the mix does not move.

    python3 tools/make_sfx.py        (needs ffmpeg and numpy)
"""
import json, os, subprocess, wave
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, "sfx_src")
OUT = os.path.join(HERE, "..", "assets", "audio")
SR = 44100
table = {}
synth = json.load(open(os.path.join(OUT, "synth.json")))


def read(name):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", os.path.join(SRC, name + ".mp3"), "-f", "f32le", "-ac", "1", "-ar", str(SR), "-"], capture_output=True, check=True).stdout
    return np.frombuffer(raw, dtype=np.float32).astype(np.float64)


def old(name):
    """Peak and loudness of the synthesised sound this replaces, as the game plays it."""
    p = os.path.join(OUT, name + ".wav")
    if not os.path.exists(p):
        return None
    w = wave.open(p)
    a = np.frombuffer(w.readframes(w.getnframes()), dtype=np.int16).astype(np.float64) / 32768
    g = synth.get(name, {}).get("gain", 1.0)
    return np.abs(a).max() * g, np.sqrt(np.mean(a ** 2)) * g


def env(a, hop):
    return np.array([np.sqrt(np.mean(a[i:i + hop] ** 2)) for i in range(0, len(a) - hop, hop)])


def fade(a, i=0.004, o=0.03):
    a = a.copy()
    n, m = int(i * SR), min(int(o * SR), len(a) // 2)
    a[:n] *= np.linspace(0, 1, n)
    a[-m:] *= np.linspace(1, 0, m)
    return a


def trim(a, pad=0.02, tail=0.12, floor=0.04):
    hop = SR // 200
    e = env(a, hop)
    loud = np.nonzero(e > max(e.max() * floor, 1e-4))[0]
    return fade(a[max(0, loud[0] * hop - int(pad * SR)):min(len(a), (loud[-1] + 1) * hop + int(tail * SR))], 0.004, tail)


def band(a, lo, hi):
    f = np.fft.rfftfreq(len(a), 1.0 / SR)
    g = 1.0 / np.sqrt(1.0 + (lo / np.maximum(f, 1.0)) ** 4) / np.sqrt(1.0 + (f / hi) ** 4)
    return np.fft.irfft(np.fft.rfft(a) * g, len(a))


def loop(a, cross=1.5):
    """Cut the silence an mp3 adds at each end and fold the end over the start, so it goes round without a seam."""
    a = a[int(0.06 * SR):len(a) - int(0.06 * SR)]
    n = int(cross * SR)
    k = np.linspace(0, 1, n)
    body = a[:len(a) - n].copy()
    body[:n] = a[:n] * np.sqrt(k) + a[len(a) - n:] * np.sqrt(1 - k)
    return body


def write(name, a, peak=None, rms=None, like=None, k=1.0, loop_=False):
    """Stored near full scale; `gain` in sfx.json brings it to the level wanted when played at volume 1."""
    a = a / max(np.abs(a).max(), 1e-9) * 0.89
    ref = old(like) if like else None
    if ref is not None:
        gain = ref[1] / np.sqrt(np.mean(a ** 2)) if loop_ else ref[0] / 0.89
    elif rms is not None:
        gain = rms / np.sqrt(np.mean(a ** 2))
    else:
        gain = (peak or 0.2) / 0.89
    gain *= k
    with wave.open(os.path.join(OUT, "sfx_" + name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((a * 32767).astype(np.int16).tobytes())
    table["sfx_" + name] = {"gain": round(float(gain), 5), "loop": loop_, "seconds": round(len(a) / SR, 3)}
    print("%-18s %6.2f s  gain %.3f" % ("sfx_" + name, len(a) / SR, gain))


def hits(a, want, length, gap=0.3):
    """The `want` cleanest separate hits (footsteps) in a recording, each `length` seconds from just before its start."""
    hop = SR // 400
    e = env(a, hop)
    th = e.max() * 0.12
    starts, i = [], 0
    while i < len(e):
        if e[i] > th and (i == 0 or e[max(0, i - int(0.08 * 400)):i].max() < th):
            starts.append(i)
            i += int(gap * 400)
        else:
            i += 1
    cuts = []
    for s in starts:
        c = a[max(0, s * hop - int(0.012 * SR)):s * hop + int(length * SR)]
        if len(c) > 0.6 * length * SR:
            cuts.append(c)
    cuts.sort(key=lambda c: -np.abs(c).max())
    cuts = cuts[1:want + 1] if len(cuts) > want else cuts[:want]          # not the loudest: it is often a stumble
    return [fade(c, 0.003, length * 0.4) for c in cuts]


# the beds
write("indoor", loop(read("bed_indoor")), like="synth_indoor", loop_=True)
write("ocean", loop(read("bed_ocean")), like="synth_ocean", loop_=True)
write("arcade", loop(band(read("bed_arcade"), 150, 4500)), like="synth_arcade", loop_=True)
write("party", loop(band(read("bed_party"), 40, 900)), like="synth_party", loop_=True)
m = read("muzak")
m = band(m[int(2.0 * SR):len(m) - int(3.0 * SR)], 220, 4200)                # as the ceiling speakers give it
wet = np.zeros(len(m) + SR)
rng = np.random.default_rng(3)
for _ in range(40):                                                       # ... into a big hard room
    d = int((0.03 + 0.9 * rng.random() ** 1.6) * SR)
    wet[d:d + len(m)] += m * 0.09 * np.exp(-3.0 * d / SR) * rng.choice([-1, 1])
write("muzak", loop(m + wet[:len(m)], 3.0), like="synth_muzak", loop_=True)
# footsteps
for kind, n, length, like, k in (("tile", 5, 0.26, "synth_step_tile_0", 1.0), ("sand", 4, 0.34, "synth_step_sand_0", 1.0), ("carpet", 4, 0.24, "synth_step_tile_0", 0.45)):
    got = hits(read("steps_" + kind), n, length)
    if len(got) < n:
        print("  only %d steps found in steps_%s" % (len(got), kind))
    for i in range(n):
        write("step_%s_%d" % (kind, i), got[i % len(got)], like=like, k=k)
# voices in the next room
a = read("murmur")
for i in range(4):
    at = int((0.6 + i * 1.75) * SR)
    write("murmur_%d" % i, fade(a[at:at + int(1.3 * SR)], 0.15, 0.4), like="synth_murmur_0", k=1.6)
# single sounds that take the place of synthesised ones
write("thud", trim(read("thud")), like="synth_thud")
write("knock", trim(read("knock")), like="synth_knock")
write("applause", fade(trim(read("applause"), tail=0.3), 0.05, 1.2), like="synth_applause")
write("applause_few", fade(trim(read("applause_few"), tail=0.3), 0.05, 1.0), like="synth_applause_few")
# new ones
for name, peak in (("lift_ding", 0.14), ("pa_chime", 0.16), ("tram_bell", 0.20), ("pa_click", 0.16), ("door_office", 0.26), ("chair", 0.16),
                   ("cup", 0.10), ("gulp", 0.12), ("phones", 0.12), ("tape", 0.20), ("card", 0.09), ("pencil", 0.07)):
    write(name, trim(read(name), tail=0.25), peak=peak)
# the toilets, and the rest of what happens on the way
write("flies", loop(read("flies"), 1.0), rms=0.030, loop_=True)
write("drips", loop(read("drips")), rms=0.035, loop_=True)
got = hits(read("steps_wet"), 4, 0.42)
for i in range(4):
    write("step_wet_%d" % i, got[i % len(got)], peak=0.16)
for name, peak in (("flush", 0.42), ("gurgle", 0.24), ("stall_rattle", 0.24), ("stall_burst", 0.32), ("lights_out", 0.42), ("ticket", 0.16),
                   ("flipboard", 0.16), ("scrape", 0.20)):
    write(name, trim(read(name), tail=0.3), peak=peak)
json.dump(table, open(os.path.join(OUT, "sfx.json"), "w"), indent=1)
