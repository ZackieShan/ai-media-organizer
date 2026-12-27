"""The teacher's voice: makes assets/audio/voice_*.wav from the recordings in tools/voice_src/.

The recordings are speech generated with Layer (layer.ai; an ElevenLabs library voice), one file per line:
    there  "There you are."                        card    "I am looking at a card. Tell me what is on it."
    drink  "Drink this first."                     lights  "Watch the lights. Then show me."
    phones "Put these on. Tell me which ear."      all     "That's all for today."
    good   "Good."                                 well    "You did very well. You always do."
    again  "Let's begin again."                    office  "To the office, please."  (the school loudspeaker)
Each is trimmed, levelled and given the small room it is said in; the last is put through a ceiling loudspeaker.

The department store's two employees (two other library voices, bright ones) say three things each, cf_* and cm_*:
    1  "Are you finding everything alright?"   2  "How are you today?"   3  "Can I help you find anything today?"

    python3 tools/make_voices.py        (needs ffmpeg and numpy)
"""
import os, subprocess, sys, wave
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, "voice_src")
OUT = os.path.join(HERE, "..", "assets", "audio")
SR = 44100


def read(path):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-f", "f32le", "-ac", "1", "-ar", str(SR), "-"], capture_output=True, check=True).stdout
    return np.frombuffer(raw, dtype=np.float32).astype(np.float64)


def trim(a, pad=0.06):
    hop = SR // 100
    env = np.array([np.sqrt(np.mean(a[i:i + hop] ** 2)) for i in range(0, len(a) - hop, hop)])
    loud = np.nonzero(env > max(env.max() * 0.03, 1e-4))[0]
    i0 = max(0, loud[0] * hop - int(pad * SR))
    i1 = min(len(a), (loud[-1] + 1) * hop + int(pad * 3 * SR))
    a = a[i0:i1].copy()
    f = int(0.02 * SR)
    a[:f] *= np.linspace(0, 1, f)
    a[-f * 4:] *= np.linspace(1, 0, f * 4)
    return a


def level(a, rms=0.09):
    """The same loudness for every line, measured where she is speaking."""
    hop = SR // 50
    env = np.array([np.sqrt(np.mean(a[i:i + hop] ** 2)) for i in range(0, len(a) - hop, hop)])
    speaking = env[env > env.max() * 0.15]
    a = a * (rms / max(np.sqrt(np.mean(speaking ** 2)), 1e-6))
    return np.tanh(a * 1.2) / 1.2 if np.abs(a).max() > 0.9 else a


def band(a, lo, hi):
    spec = np.fft.rfft(a)
    f = np.fft.rfftfreq(len(a), 1.0 / SR)
    g = 1.0 / np.sqrt(1.0 + (lo / np.maximum(f, 1.0)) ** 6) / np.sqrt(1.0 + (f / hi) ** 6)
    return np.fft.irfft(spec * g, len(a))


def room(a, taps, tail=0.25):
    """A few early echoes off near walls: [(seconds, gain), ...]."""
    out = np.concatenate([a, np.zeros(int(tail * SR))])
    for dt, g in taps:
        d = int(dt * SR)
        out[d:d + len(a)] += band(a, 200, 3500) * g
    return out


def loudspeaker(a):
    """A paging horn in a school corridor: narrow, a little overdriven, ringing down a long hall."""
    a = band(a, 450, 2900)
    a = np.tanh(a * 9.0) * 0.16
    a = band(a, 450, 3200)
    rng = np.random.default_rng(7)
    out = np.concatenate([np.zeros(int(0.05 * SR)), a, np.zeros(int(1.6 * SR))])
    wet = np.zeros_like(out)
    for k in range(60):                              # the corridor
        d = int((0.05 + 1.4 * rng.random() ** 1.5) * SR)
        g = 0.22 * np.exp(-3.2 * d / SR) * rng.choice([-1, 1])
        wet[d:d + len(a)] += a[:len(wet) - d][:len(a)] * g
    out += band(wet, 300, 2200)
    hum = np.sin(2 * np.pi * 120 * np.arange(len(out)) / SR) * 0.004      # the amplifier is on
    env = np.minimum(1.0, np.minimum(np.arange(len(out)) / (0.02 * SR), (len(out) - np.arange(len(out))) / (0.3 * SR)))
    return (out + hum) * env


def write(name, a):
    a = np.clip(a, -1, 1)
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((a * 32767).astype(np.int16).tobytes())
    print("%-14s %.2f s  peak %.2f" % (name, len(a) / SR, np.abs(a).max()))


for f in sorted(os.listdir(SRC)):
    if not f.endswith(".mp3"):
        continue
    name = f[:-4]
    a = level(trim(read(os.path.join(SRC, f))))
    if name == "office":
        write("voice_office", loudspeaker(a))
    else:
        write("voice_" + name, room(a, [(0.011, 0.20), (0.019, -0.14), (0.031, 0.10), (0.047, 0.06)]))
