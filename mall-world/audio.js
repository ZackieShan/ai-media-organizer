// Most of the sound is synthesised: the PA system playing something you almost
// recognise, the ocean, two slightly different tones (one per ear), applause.
// A few short room-tone loops (fluorescent hum, air handling, lift motor, an
// easy-listening radio, a split-flap board) are samples from Fio (MIT, see README).

export function createAudio() {
  let ctx = null, master = null, noiseBuf = null;
  const bus = {};
  const target = { ocean: 0, indoor: 1, arcade: 0, tones: 0.22, hum: 0, air: 0, lift: 0, radio: 0, clock: 0, party: 0, muzak: 0.5 };
  const samples = {};
  let scrapeGain = null, muzakTimer = null, alive = false;

  function noise(seconds = 2) {
    const b = ctx.createBuffer(1, ctx.sampleRate * seconds, ctx.sampleRate), d = b.getChannelData(0);
    let last = 0;
    for (let i = 0; i < d.length; i++) { const w = Math.random() * 2 - 1; last = (last + 0.02 * w) / 1.02; d[i] = w * 0.5 + last * 6; }
    return b;
  }
  function gain(v, to) { const g = ctx.createGain(); g.gain.value = v; g.connect(to || master); return g; }
  function loopNoise(to, type, freq, q = 0.7) {
    const s = ctx.createBufferSource(); s.buffer = noiseBuf; s.loop = true;
    const f = ctx.createBiquadFilter(); f.type = type; f.frequency.value = freq; f.Q.value = q;
    s.connect(f).connect(to); s.start();
    return f;
  }
  function tone(freq, type, to, when = 0) { const o = ctx.createOscillator(); o.type = type; o.frequency.value = freq; o.connect(to); o.start(ctx.currentTime + when); return o; }

  function start() {
    if (ctx) { ctx.resume(); master.gain.setTargetAtTime(0.9, ctx.currentTime, 0.8); return; }
    const AC = window.AudioContext || window.webkitAudioContext;
    if (!AC) return;
    try { ctx = new AC(); } catch (e) { return; }
    alive = true;
    master = ctx.createGain(); master.gain.value = 0;
    master.connect(ctx.destination);
    master.gain.linearRampToValueAtTime(0.9, ctx.currentTime + 3);
    noiseBuf = noise(3);

    // --- indoors: air handling + mains hum
    bus.indoor = gain(1);
    loopNoise(gain(0.05, bus.indoor), 'lowpass', 260);
    const hum = gain(0.012, bus.indoor);
    tone(60, 'sine', hum); tone(120, 'sine', gain(0.5, hum)); tone(180, 'sine', gain(0.12, hum));

    // --- echo for the PA system
    const delay = ctx.createDelay(1.5); delay.delayTime.value = 0.43;
    const fb = gain(0.55, delay);
    const damp = ctx.createBiquadFilter(); damp.type = 'lowpass'; damp.frequency.value = 1500;
    delay.connect(damp).connect(fb);
    bus.muzak = gain(0.5, bus.indoor);
    const pa = ctx.createBiquadFilter(); pa.type = 'bandpass'; pa.frequency.value = 900; pa.Q.value = 0.5;
    pa.connect(bus.muzak); delay.connect(pa);
    bus.muzakIn = gain(1, delay); bus.muzakIn.connect(pa);
    scheduleMuzak();

    // --- the ocean
    bus.ocean = gain(0);
    const sea = gain(0.16, bus.ocean);
    loopNoise(sea, 'lowpass', 520);
    const lfo = ctx.createOscillator(); lfo.frequency.value = 0.11; const depth = ctx.createGain(); depth.gain.value = 0.09;
    lfo.connect(depth).connect(sea.gain); lfo.start();

    // --- arcade: detuned square blips, far away
    bus.arcade = gain(0);
    const blip = gain(0.016, bus.arcade);
    [311, 415, 523].forEach((f, i) => {
      const o = tone(f, 'square', blip);
      const l = ctx.createOscillator(); l.frequency.value = 0.9 + i * 0.63; const d = ctx.createGain(); d.gain.value = f * 0.25;
      l.connect(d).connect(o.frequency); l.start();
    });

    // --- a tone in the left ear, a different tone in the right
    bus.tones = gain(0);
    const merger = ctx.createChannelMerger(2); merger.connect(bus.tones);
    const tl = gain(0.035, null), tr = gain(0.035, null);
    tl.disconnect(); tr.disconnect();
    tl.connect(merger, 0, 0); tr.connect(merger, 0, 1);
    tone(200, 'sine', tl); tone(204, 'sine', tr);

    // --- room tone samples (looped), each on its own fader
    const wet = ctx.createBiquadFilter(); wet.type = 'bandpass'; wet.frequency.value = 1100; wet.Q.value = 0.45; wet.connect(delay); wet.connect(master);
    const loops = { hum: ['fluorescent_hum', 0.5], air: ['aircon_whoosh', 0.35], lift: ['lift_hum', 0.8], clock: ['clock_tick', 0.6], radio: ['radio_easy', 0.5] };
    for (const k in loops) bus[k] = gain(0, k === 'radio' ? wet : master);
    const all = ['fluorescent_hum', 'aircon_whoosh', 'lift_hum', 'clock_tick', 'radio_easy', 'vending_hum', 'splitflap_many_1', 'splitflap_few_2', 'door_swing_open', 'door_slide'];
    all.forEach((n) => fetch(`./assets/audio/${n}.wav`).then((r) => r.ok ? r.arrayBuffer() : Promise.reject()).then((b) => ctx.decodeAudioData(b)).then((buf) => {
      samples[n] = buf;
      for (const k in loops) if (loops[k][0] === n) { const src = ctx.createBufferSource(); src.buffer = buf; src.loop = true; src.connect(gain(loops[k][1], bus[k])); src.start(); }
    }).catch(() => {}));

    // --- a party a long way up: bass through a wall, and a crowd that is not there
    bus.party = gain(0);
    const thump = gain(0, bus.party); tone(52, 'sine', thump);
    const beat = ctx.createOscillator(); beat.type = 'square'; beat.frequency.value = 2.05; const bd = ctx.createGain(); bd.gain.value = 0.12; beat.connect(bd).connect(thump.gain); beat.start();
    loopNoise(gain(0.05, bus.party), 'bandpass', 700, 0.6);
  }
  function play(name, vol = 0.5, rate = 1) {
    if (!ctx || !samples[name]) return false;
    const src = ctx.createBufferSource(); src.buffer = samples[name]; src.playbackRate.value = rate;
    src.connect(gain(vol)); src.start();
    return true;
  }

  // slow, wrong, half-remembered music
  const SCALE = [261.63, 293.66, 329.63, 392.0, 440.0, 493.88, 523.25, 587.33];
  let bar = 0;
  function scheduleMuzak() {
    if (!alive) return;
    const chords = [[0, 2, 4], [3, 5, 7], [1, 3, 5], [0, 2, 5]];
    const ch = chords[bar % chords.length]; bar++;
    const t0 = ctx.currentTime + 0.05;
    ch.forEach((n, i) => note(SCALE[n] / 2, t0 + i * 0.02, 3.4, 0.05, 'triangle'));
    for (let k = 0; k < 4; k++) if (Math.random() < 0.75) note(SCALE[Math.min(7, ch[Math.floor(Math.random() * 3)] + (Math.random() < 0.3 ? 1 : 0))] * (Math.random() < 0.25 ? 2 : 1), t0 + k * 0.9 + Math.random() * 0.05, 1.5, 0.06, 'sine');
    muzakTimer = setTimeout(scheduleMuzak, 3600);
  }
  function note(f, t, dur, vol, type) {
    const o = ctx.createOscillator(), g = ctx.createGain();
    o.type = type; o.frequency.setValueAtTime(f * 0.994, t);
    o.frequency.linearRampToValueAtTime(f * (1 + (Math.random() - 0.5) * 0.012), t + dur);   // warped tape
    g.gain.setValueAtTime(0, t); g.gain.linearRampToValueAtTime(vol, t + 0.12); g.gain.exponentialRampToValueAtTime(0.0008, t + dur);
    o.connect(g).connect(bus.muzakIn); o.start(t); o.stop(t + dur + 0.05);
  }

  function burst({ type = 'bandpass', freq = 1000, q = 1, vol = 0.2, dur = 0.08, when = 0, to = master }) {
    if (!ctx) return;
    const s = ctx.createBufferSource(); s.buffer = noiseBuf;
    const f = ctx.createBiquadFilter(); f.type = type; f.frequency.value = freq; f.Q.value = q;
    const g = ctx.createGain(), t = ctx.currentTime + when;
    g.gain.setValueAtTime(vol, t); g.gain.exponentialRampToValueAtTime(0.0008, t + dur);
    s.connect(f).connect(g).connect(to); s.start(t, Math.random() * 2, dur + 0.05);
  }
  function ping(freq, when, dur, vol, type = 'sine') {
    if (!ctx) return;
    const o = ctx.createOscillator(), g = ctx.createGain(), t = ctx.currentTime + when;
    o.type = type; o.frequency.value = freq;
    g.gain.setValueAtTime(vol, t); g.gain.exponentialRampToValueAtTime(0.0008, t + dur);
    o.connect(g).connect(master); o.start(t); o.stop(t + dur + 0.05);
  }

  return {
    start,
    step(surface) {
      if (surface === 'sand') burst({ type: 'lowpass', freq: 700, vol: 0.10, dur: 0.16 });
      else { burst({ type: 'bandpass', freq: 1700 + Math.random() * 500, q: 1.2, vol: 0.085, dur: 0.05 }); burst({ type: 'lowpass', freq: 180, vol: 0.14, dur: 0.07 }); }
    },
    chime(i = 0) { [0, 4, 7, 12].forEach((s, k) => ping(523.25 * Math.pow(2, (s + i) / 12), k * 0.11, 1.6, 0.085)); },
    sting() { ping(55, 0, 2.2, 0.3, 'sawtooth'); ping(58.3, 0, 2.2, 0.25, 'sawtooth'); burst({ type: 'lowpass', freq: 400, vol: 0.5, dur: 1.2 }); },
    thud() { burst({ type: 'lowpass', freq: 140, vol: 0.5, dur: 0.18 }); ping(70, 0, 0.25, 0.2); },
    door() { burst({ type: 'lowpass', freq: 220, vol: 0.5, dur: 0.3 }); burst({ type: 'bandpass', freq: 600, q: 0.6, vol: 0.18, dur: 1.6, when: 0.15 }); ping(1318, 0.3, 2.5, 0.03); },
    bell() { ping(1568, 0, 1.4, 0.12); ping(1568 * 2.01, 0, 0.9, 0.04); ping(1568, 0.32, 1.6, 0.12); ping(1568 * 2.01, 0.32, 0.9, 0.04); },
    applause(amount = 1) {
      const n = Math.round(160 * amount);
      for (let i = 0; i < n; i++) burst({ freq: 1100 + Math.random() * 1700, q: 1.4, vol: 0.05 + Math.random() * 0.05, dur: 0.035, when: Math.random() * 3.2 * (0.5 + amount / 2) + Math.random() * 0.4 });
    },
    play,
    flap(n = 6) { for (let i = 0; i < n; i++) setTimeout(() => play(Math.random() < 0.5 ? 'splitflap_many_1' : 'splitflap_few_2', 0.35, 0.9 + Math.random() * 0.25), i * 90 + Math.random() * 60); },
    slide() { if (!play('door_slide', 0.5)) burst({ type: 'bandpass', freq: 500, q: 0.7, vol: 0.2, dur: 0.9 }); },
    swing() { if (!play('door_swing_open', 0.6)) burst({ type: 'lowpass', freq: 300, vol: 0.3, dur: 0.4 }); },
    ding() { ping(1046.5, 0, 1.8, 0.09); ping(784, 0.28, 2.2, 0.08); },
    rumble(v) { if (ctx && bus.lift) bus.lift.gain.setTargetAtTime(v, ctx.currentTime, 0.3); },
    knock() { burst({ type: 'lowpass', freq: 160, vol: 0.5, dur: 0.12 }); burst({ type: 'lowpass', freq: 160, vol: 0.4, dur: 0.12, when: 0.22 }); },
    murmur(n = 3) { for (let i = 0; i < n; i++) burst({ type: 'bandpass', freq: 320 + Math.random() * 260, q: 3, vol: 0.16, dur: 0.16 + Math.random() * 0.1, when: i * 0.19 }); },
    mix(m) {
      if (!ctx) return;
      for (const k in m) if (bus[k] && Math.abs(target[k] - m[k]) > 0.001) { target[k] = m[k]; bus[k].gain.setTargetAtTime(m[k], ctx.currentTime, 0.8); }
    },
    fadeOut() { if (ctx) { master.gain.setTargetAtTime(0.25, ctx.currentTime, 1.5); } },
  };
}
