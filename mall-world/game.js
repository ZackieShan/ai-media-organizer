// THE MALL WORLD
// A small walk through a mall that thousands of strangers dream about.
// The mall itself (geometry, materials, baked lighting) comes from Blender:
// see blender/build_mall.py. This file is the dream that happens inside it.

import * as THREE from 'three';
import { GLTFLoader } from 'three/addons/loaders/GLTFLoader.js';
import { createAudio } from './audio.js';

const $ = (id) => document.getElementById(id);
const canvas = $('c');
const params = new URLSearchParams(location.search);
const TOUCH = matchMedia('(pointer: coarse)').matches;

// ---------------------------------------------------------------- renderer
const renderer = new THREE.WebGLRenderer({ canvas, antialias: true, powerPreference: 'high-performance' });
renderer.setPixelRatio(Math.min(devicePixelRatio || 1, TOUCH ? 1.5 : 2));
renderer.toneMapping = THREE.ACESFilmicToneMapping;
renderer.toneMappingExposure = 1.05;

const HAZE = new THREE.Color(0.80, 0.84, 0.83);
const scene = new THREE.Scene();
scene.background = HAZE.clone();
scene.fog = new THREE.FogExp2(HAZE.clone(), 0.0105);

const camera = new THREE.PerspectiveCamera(72, 1, 0.07, 4000);
camera.rotation.order = 'YXZ';
scene.add(camera);

function resize() {
  const w = innerWidth, h = innerHeight;
  renderer.setSize(w, h, false);
  camera.aspect = w / h;
  camera.fov = w < h ? 92 : 72;            // held upright, a phone needs a wider lens
  camera.updateProjectionMatrix();
}
addEventListener('resize', resize);
resize();

// lights only touch the things that move; the mall itself is baked
scene.add(new THREE.HemisphereLight(0xfff6e8, 0x8f8a80, 2.1));
const keyLight = new THREE.DirectionalLight(0xffffff, 0.9);
keyLight.position.set(0.3, 1, 0.5);
scene.add(keyLight);

// ------------------------------------------------------------------- state
const audio = createAudio();
let world = null;
const state = {
  mode: 'title',          // title | play | caught | ending | end
  cards: [false, false, false, false, false],
  seen: {},               // one-shot messages already shown
  awake: false,           // mannequins start moving after the first card
  doorOpen: 0,            // 0 closed .. 1 open
  outside: false,
  trolley: 'away',        // away | coming | waiting
  time: 0,
  caught: 0,
  startedAt: 0,
};
const player = { x: 0, z: 0, yaw: 0, pitch: 0, vx: 0, vz: 0, bob: 0, stride: 0, r: 0.32, eye: 1.62 };
const keys = {};
const input = { mx: 0, mz: 0, lookX: 0, lookY: 0, run: false };

const CARD_KINDS = ['circle', 'cross', 'waves', 'square', 'star'];
const CARD_LINES = [
  'a card. somebody holds one up with its back to you and asks which one it is.',
  'nobody ever tells you if you were right.',
  'a tone plays in your left ear. a different tone plays in your right.',
  'they said it was a hearing test.',
  'you remember a small cup of something pink.',
];

// --------------------------------------------------------------- messages
const msgEl = $('msg');
const msgQueue = [];
let msgUntil = 0, msgGap = 0;
function say(text, hold = 4.6) { msgQueue.push({ text, hold }); }
function sayOnce(key, text, hold) { if (state.seen[key]) return false; state.seen[key] = true; say(text, hold); return true; }
function updateMessages(t) {
  if (msgUntil && t > msgUntil) { msgEl.classList.remove('on'); msgUntil = 0; msgGap = t + 0.9; }
  if (!msgUntil && t > msgGap && msgQueue.length) {
    const m = msgQueue.shift();
    msgEl.textContent = m.text;
    msgEl.classList.add('on');
    msgUntil = t + m.hold;
  }
}
function clearMessages() { msgQueue.length = 0; msgEl.classList.remove('on'); msgUntil = 0; }

const fadeEl = $('fade');
function fade(to, color = '#000', ms = 1400) {
  fadeEl.style.backgroundColor = color;
  fadeEl.style.transitionDuration = ms + 'ms, 200ms';
  fadeEl.style.opacity = to;
}
const wait = (ms) => new Promise((r) => setTimeout(r, ms));

function drawHud() {
  document.querySelectorAll('#cards svg').forEach((el, i) => el.classList.toggle('got', state.cards[i]));
}

// ----------------------------------------------------------------- loading
const bar = document.querySelector('#bar i');
const progress = { glb: 0, lm: 0 };
const setBar = () => { bar.style.width = Math.round((progress.glb * 0.5 + progress.lm * 0.5) * 100) + '%'; };

const maxTex = renderer.capabilities.maxTextureSize;
const smallLm = TOUCH || maxTex < 4096 || (navigator.deviceMemory && navigator.deviceMemory < 4) || params.has('2k');

function loadTexture(url) {
  return new Promise((res, rej) => new THREE.TextureLoader().load(url, (t) => { progress.lm = 1; setBar(); res(t); }, undefined, rej));
}
function loadGLB(url) {
  return new Promise((res, rej) => new GLTFLoader().load(url, res, (e) => { if (e.total) { progress.glb = e.loaded / e.total; setBar(); } }, rej));
}

const protos = {};
const dyn = { cards: [], mannequins: [], family: [], shoppers: [], signs: [], screens: [], water: [] };
let door = null, trolley = null, movie = null, familyUniforms = null;

async function load() {
  const [w, gltf, lm] = await Promise.all([
    fetch('./assets/world.json').then((r) => r.json()),
    loadGLB('./assets/mall.glb'),
    loadTexture(smallLm ? './assets/lightmap_2k.webp' : './assets/lightmap.webp'),
  ]);
  world = w;
  progress.glb = 1; setBar();

  lm.flipY = false;
  lm.channel = 1;
  lm.colorSpace = THREE.SRGBColorSpace;
  lm.generateMipmaps = false;
  lm.minFilter = THREE.LinearFilter;
  const LM = world.lmRange;
  const aniso = Math.min(8, renderer.capabilities.getMaxAnisotropy());

  const each = (root, fn) => root.traverse((o) => { if (o.isMesh) fn(o); });
  const tex = (m) => { if (m.map) m.map.anisotropy = aniso; return m.map || null; };
  const EMIT_GAIN = { light_panel: 1.5, light_cool: 1.5, light_warm: 1.5, daylight: 4, water: 0.85, heat_lamp: 1.5 };

  const root = gltf.scene;
  for (const node of [...root.children]) {
    const name = node.name;
    if (name === 'baked') {
      each(node, (o) => {
        const m = o.material;
        o.material = new THREE.MeshBasicMaterial({ map: tex(m), color: m.color, lightMap: lm, lightMapIntensity: LM * Math.PI });
        if (/floor_teal|floor_aisle/.test(m.name)) { o.material.polygonOffset = true; o.material.polygonOffsetFactor = -2; o.material.polygonOffsetUnits = -4; }
      });
    } else if (name === 'props') {
      each(node, (o) => {
        const m = o.material;
        o.material = new THREE.MeshBasicMaterial({ map: tex(m), color: m.color.clone().multiplyScalar(LM), vertexColors: true });
      });
    } else if (name === 'emit') {
      each(node, (o) => {
        const m = o.material;
        const gain = EMIT_GAIN[m.name] ?? (m.name.startsWith('neon') ? 1.7 : 1.1);
        o.material = new THREE.MeshBasicMaterial({ color: m.emissive.clone().multiplyScalar(gain) });
        o.material.userData.base = o.material.color.clone();
        if (m.name.startsWith('screen_')) dyn.screens.push(o.material);
        if (m.name === 'water') dyn.water.push(o.material);
        if (m.name === 'daylight') dyn.daylight = o.material;
      });
    } else if (name === 'outdoor') {
      each(node, (o) => {
        const m = o.material;
        const far = /wave|hotel/.test(m.name);
        const c = m.name === 'hotel_lit' ? m.emissive.clone() : m.color.clone();
        if (/hotel/.test(m.name)) c.lerp(HAZE, 0.45);
        o.material = new THREE.MeshBasicMaterial({ map: tex(m), color: c, fog: !far, side: m.name === 'wave' ? THREE.DoubleSide : THREE.FrontSide });
        if (m.name === 'foam') { o.material.polygonOffset = true; o.material.polygonOffsetFactor = -2; o.material.polygonOffsetUnits = -4; }
      });
    } else if (name === 'gates') {
      each(node, (o) => { o.material = new THREE.MeshBasicMaterial({ map: tex(o.material), color: 0x8d8f94, alphaTest: 0.5, side: THREE.DoubleSide }); });
    } else if (name === 'glass') {
      each(node, (o) => { o.material = new THREE.MeshBasicMaterial({ color: 0xcdeef2, transparent: true, opacity: 0.1, depthWrite: false, side: THREE.DoubleSide }); o.renderOrder = 5; });
    } else if (name === 'screen') {
      each(node, (o) => { movie = o; });
    } else {
      each(node, (o) => {
        const m = o.material;
        o.material = new THREE.MeshLambertMaterial({ color: m.color });
        if (m.emissiveIntensity > 0 && m.emissive.getHex()) { o.material.emissive = m.emissive.clone(); o.material.emissiveIntensity = 0.9; }
      });
      if (name === 'door') door = node; else { protos[name] = node; root.remove(node); }
    }
  }
  scene.add(root);
  root.updateMatrixWorld(true);

  buildSky();
  buildCards();
  buildMannequins();
  buildFamily();
  buildShoppers();
  buildSigns();
  buildMovie();
  buildTrolley();
  buildColliders();
  reset(true);

  renderer.compile(scene, camera);
  fade(0, '#000', 2200);
  const btn = $('enter');
  btn.disabled = false;
  btn.textContent = 'fall asleep';
  if (TOUCH) $('keys').innerHTML = 'left thumb to walk &nbsp;·&nbsp; right thumb to look<br>find the five cards. don\'t turn your back on the mannequins.';
  requestAnimationFrame(frame);
}

// --------------------------------------------------------------------- sky
function buildSky() {
  const geo = new THREE.SphereGeometry(3000, 32, 16);
  const pos = geo.attributes.position, col = new Float32Array(pos.count * 3);
  const zenith = new THREE.Color(0.42, 0.62, 0.90), c = new THREE.Color();
  const sun = new THREE.Vector3(...world.sun).normalize(), v = new THREE.Vector3();
  for (let i = 0; i < pos.count; i++) {
    v.fromBufferAttribute(pos, i).normalize();
    const h = Math.max(0, v.y);
    c.copy(HAZE).lerp(zenith, Math.pow(h, 0.55));
    const s = Math.max(0, v.dot(sun));
    c.lerp(new THREE.Color(1.6, 1.45, 1.15), Math.pow(s, 24) * 0.9);
    col.set([c.r, c.g, c.b], i * 3);
  }
  geo.setAttribute('color', new THREE.BufferAttribute(col, 3));
  const sky = new THREE.Mesh(geo, new THREE.MeshBasicMaterial({ vertexColors: true, side: THREE.BackSide, fog: false, depthWrite: false }));
  sky.renderOrder = -10;
  sky.frustumCulled = false;
  scene.add(sky);
  dyn.sky = sky;
}

// ------------------------------------------------------------------- cards
function symbol(ctx, kind, cx, cy, s) {
  ctx.beginPath();
  if (kind === 'circle') ctx.arc(cx, cy, s, 0, 7);
  else if (kind === 'square') ctx.rect(cx - s * 0.9, cy - s * 0.9, s * 1.8, s * 1.8);
  else if (kind === 'cross') { ctx.moveTo(cx, cy - s); ctx.lineTo(cx, cy + s); ctx.moveTo(cx - s, cy); ctx.lineTo(cx + s, cy); }
  else if (kind === 'waves') {
    for (const dx of [-0.7, 0, 0.7]) {
      ctx.moveTo(cx + dx * s - s * 0.12, cy - s);
      ctx.bezierCurveTo(cx + dx * s + s * 0.5, cy - s * 0.4, cx + dx * s - s * 0.7, cy + s * 0.4, cx + dx * s + s * 0.12, cy + s);
    }
  } else if (kind === 'star') {
    for (let i = 0; i < 10; i++) {
      const a = -Math.PI / 2 + i * Math.PI / 5, r = i % 2 ? s * 0.45 : s * 1.1;
      ctx[i ? 'lineTo' : 'moveTo'](cx + Math.cos(a) * r, cy + Math.sin(a) * r);
    }
    ctx.closePath();
  } else if (kind === 'triangle') { ctx.moveTo(cx, cy - s); ctx.lineTo(cx + s, cy + s * 0.85); ctx.lineTo(cx - s, cy + s * 0.85); ctx.closePath(); }
  ctx.stroke();
}

function glowTexture() {
  const c = document.createElement('canvas'); c.width = c.height = 128;
  const g = c.getContext('2d'), grad = g.createRadialGradient(64, 64, 0, 64, 64, 64);
  grad.addColorStop(0, 'rgba(255,246,214,.9)'); grad.addColorStop(0.35, 'rgba(255,236,190,.28)'); grad.addColorStop(1, 'rgba(255,236,190,0)');
  g.fillStyle = grad; g.fillRect(0, 0, 128, 128);
  const t = new THREE.CanvasTexture(c); t.colorSpace = THREE.SRGBColorSpace; return t;
}

function buildCards() {
  const glow = glowTexture();
  world.cards.forEach((p, i) => {
    const c = document.createElement('canvas'); c.width = 192; c.height = 272;
    const g = c.getContext('2d');
    g.fillStyle = '#f7f2e4'; g.fillRect(0, 0, 192, 272);
    g.strokeStyle = '#1b1b20'; g.lineWidth = 3; g.strokeRect(10, 10, 172, 252);
    g.lineWidth = 12; g.lineCap = 'round'; g.lineJoin = 'round';
    symbol(g, CARD_KINDS[i], 96, 136, 52);
    const t = new THREE.CanvasTexture(c); t.colorSpace = THREE.SRGBColorSpace; t.anisotropy = 4;
    const face = new THREE.MeshBasicMaterial({ map: t, color: new THREE.Color(1.5, 1.5, 1.5) });
    const edge = new THREE.MeshBasicMaterial({ color: 0xf7f2e4 });
    const mesh = new THREE.Mesh(new THREE.BoxGeometry(0.27, 0.38, 0.012), [edge, edge, edge, edge, face, face]);
    const halo = new THREE.Sprite(new THREE.SpriteMaterial({ map: glow, blending: THREE.AdditiveBlending, depthWrite: false, transparent: true, fog: false }));
    halo.scale.set(1.7, 1.7, 1);
    const g3 = new THREE.Group();
    g3.add(mesh, halo);
    g3.position.set(p[0], p[1], p[2]);
    scene.add(g3);
    dyn.cards.push({ group: g3, mesh, halo, base: p[1], i });
  });
}

// --------------------------------------------------------------- mannequins
function instance(name, material) {
  const o = protos[name].clone(true);
  if (material) o.traverse((m) => { if (m.isMesh) m.material = material; });
  return o;
}

function buildMannequins() {
  const mat = new THREE.MeshLambertMaterial({ color: 0xe6e3dc });
  world.mannequins.forEach((m) => {
    const o = instance(m[4] ? 'mannequin_b' : 'mannequin_a', mat);
    scene.add(o);
    dyn.mannequins.push({ o, home: { x: m[0], z: m[2], yaw: m[3] }, x: m[0], z: m[2], seen: true, moved: 0 });
  });
}

function buildFamily() {
  familyUniforms = { uT: { value: 0 }, uK: { value: 0 } };
  const tints = [0x5a6f8c, 0x8c5a66, 0x6d8c5a, 0x8c7c5a];
  world.family.forEach((f, i) => {
    const mat = new THREE.MeshLambertMaterial({ color: tints[i % 4] });
    mat.onBeforeCompile = (sh) => {
      sh.uniforms.uT = familyUniforms.uT; sh.uniforms.uK = familyUniforms.uK;
      sh.vertexShader = 'varying vec3 vLocal;\n' + sh.vertexShader.replace('#include <begin_vertex>', '#include <begin_vertex>\nvLocal = position;');
      sh.fragmentShader = 'uniform float uT; uniform float uK; varying vec3 vLocal;\n' + sh.fragmentShader.replace('#include <color_fragment>',
        `#include <color_fragment>
         vec3 q = vLocal * 46.0;
         float scales = sin(q.x + sin(q.y * 0.7 + uT * 0.9)) * sin(q.y + uT * 0.6) * sin(q.z - uT * 0.4 + sin(q.x * 0.5));
         float creep = smoothstep(0.15, 0.6, scales) * uK * (0.55 + 0.45 * sin(vLocal.y * 5.0 - uT * 1.7));
         diffuseColor.rgb = mix(diffuseColor.rgb, vec3(0.10, 0.30, 0.17), creep);`);
    };
    const o = instance('seated', mat);
    o.position.set(f[0], 0, f[2]);
    o.rotation.y = f[3];
    if (i === 1 || i === 2) o.scale.setScalar(0.72);         // the kids
    scene.add(o);
    dyn.family.push({ o, yaw: f[3], phase: i * 1.7 });
  });
}

function buildShoppers() {
  const tints = [0x3f4a5c, 0x5c3f4a, 0x4a5c3f];
  world.shoppers.forEach((path, i) => {
    const o = instance(i % 2 ? 'mannequin_b' : 'mannequin_a', new THREE.MeshLambertMaterial({ color: tints[i % 3] }));
    scene.add(o);
    const pts = path.map((p) => new THREE.Vector2(p[0], p[1]));
    const lens = pts.map((p, k) => p.distanceTo(pts[(k + 1) % pts.length]));
    dyn.shoppers.push({ o, pts, lens, total: lens.reduce((a, b) => a + b, 0), d: i * 7 });
  });
}

// ------------------------------------------------------------------- signs
// Words look like English until you try to read them. Then they become shapes.
function signTexture(w, h, color, shapes, seed) {
  let s = seed * 9301 + 49297;
  const rnd = () => ((s = (s * 9301 + 49297) % 233280) / 233280);
  const c = document.createElement('canvas'); c.height = 128; c.width = Math.round(128 * w / h);
  const g = c.getContext('2d');
  const css = `rgb(${color.map((v) => Math.round(v * 255)).join(',')})`;
  g.strokeStyle = g.fillStyle = css; g.shadowColor = css; g.shadowBlur = 14;
  g.lineCap = 'round'; g.lineJoin = 'round'; g.textAlign = 'center'; g.textBaseline = 'middle';
  const n = Math.max(2, Math.round(c.width / 92));
  const step = c.width / (n + 0.4);
  const letters = 'ABCDEFGHJKLMNPRSTUVXYZ';
  const kinds = ['circle', 'square', 'cross', 'waves', 'star', 'triangle'];
  for (let i = 0; i < n; i++) {
    const cx = step * (i + 0.7), cy = 64;
    g.save(); g.translate(cx, cy);
    if (shapes) {
      g.lineWidth = 9; symbol(g, kinds[Math.floor(rnd() * kinds.length)], 0, 0, 30);
    } else {
      g.font = `700 ${86}px "Helvetica Neue", Helvetica, Arial, sans-serif`;
      const r = rnd();
      g.scale(r < 0.28 ? -1 : 1, r > 0.8 ? -1 : 1);                       // some mirrored, some upside down
      const a = letters[Math.floor(rnd() * letters.length)], b = letters[Math.floor(rnd() * letters.length)];
      g.save(); g.beginPath(); g.rect(-60, -64, 120, 64 + (rnd() * 26 - 6)); g.clip(); g.fillText(a, 0, 4); g.restore();
      g.save(); g.beginPath(); g.rect(-60, rnd() * 20 - 6, 120, 80); g.clip(); g.fillText(b, 0, 4); g.restore();   // bottom half of another letter
    }
    g.restore();
  }
  const t = new THREE.CanvasTexture(c); t.colorSpace = THREE.SRGBColorSpace; t.anisotropy = 4;
  return t;
}

function buildSigns() {
  world.signs.forEach((s, i) => {
    const geo = new THREE.PlaneGeometry(s.w, s.h);
    const mk = (shapes) => new THREE.Mesh(geo, new THREE.MeshBasicMaterial({
      map: signTexture(s.w, s.h, s.c, shapes, i + 1), transparent: true, depthWrite: false, toneMapped: false, opacity: shapes ? 0 : 1 }));
    const words = mk(false), shapes = mk(true);
    const g = new THREE.Group();
    g.add(words, shapes);
    g.position.set(...s.p);
    g.rotation.y = s.yaw;
    g.translateZ(0.03);
    g.renderOrder = 3;
    scene.add(g);
    dyn.signs.push({ g, words, shapes, mix: 0, hold: 0, n: new THREE.Vector3(Math.sin(s.yaw), 0, Math.cos(s.yaw)), far: Math.max(9, s.w * 3.2) });
  });
}

// ----------------------------------------------------------- movie theatre
// One movie is playing. It's your life, shot through your own eyes.
const movieCam = new THREE.PerspectiveCamera(60, 13 / 3.8, 0.1, 400);
let rtA = null, rtB = null;
function buildMovie() {
  const mk = () => new THREE.WebGLRenderTarget(416, 122, { depthBuffer: true, type: THREE.HalfFloatType });
  rtA = mk(); rtB = mk();
  movie.material = new THREE.MeshBasicMaterial({ map: rtA.texture, color: new THREE.Color(1.5, 1.5, 1.65) });
}
function renderMovie() {
  const [x0, z0, x1, z1] = world.zones.theatre;
  const near = player.x > x0 - 14 && player.x < x1 + 14 && player.z > z0 - 4 && player.z < z1 + 16;
  if (!near) return;
  movieCam.position.copy(camera.position);
  movieCam.quaternion.copy(camera.quaternion);
  movieCam.updateMatrixWorld();
  movie.material.map = rtA.texture;                 // screen shows last frame while we film this one
  const fogD = scene.fog.density;
  renderer.setRenderTarget(rtB);
  renderer.render(scene, movieCam);
  renderer.setRenderTarget(null);
  scene.fog.density = fogD;
  [rtA, rtB] = [rtB, rtA];
  movie.material.map = rtA.texture;
}

// ------------------------------------------------------------------ trolley
function buildTrolley() {
  trolley = protos.trolley;
  trolley.position.set(world.trolley.from, 0, world.trolley.z);
  trolley.visible = false;
  scene.add(trolley);
}

// --------------------------------------------------------------- collisions
let colliders = [], doorCollider = null, trolleyCollider = null;
function buildColliders() {
  colliders = world.colliders.map((c) => c.slice());
  const d = world.door;
  doorCollider = [d.hinge[0], d.hinge[2] - 0.12, d.hinge[0] + d.w, d.hinge[2] + 0.12];
  colliders.push(doorCollider);
  trolleyCollider = [0, 0, 0, 0];
  colliders.push(trolleyCollider);
  for (const f of world.family) colliders.push([f[0] - 0.22, f[2] - 0.22, f[0] + 0.22, f[2] + 0.22]);
}
function collide(p, r) {
  for (let pass = 0; pass < 2; pass++) {
    for (let i = 0; i < colliders.length; i++) {
      const c = colliders[i];
      if (p.x < c[0] - r || p.x > c[2] + r || p.z < c[1] - r || p.z > c[3] + r) continue;
      const nx = Math.max(c[0], Math.min(p.x, c[2])), nz = Math.max(c[1], Math.min(p.z, c[3]));
      let dx = p.x - nx, dz = p.z - nz;
      const d2 = dx * dx + dz * dz;
      if (d2 >= r * r) continue;
      if (d2 > 1e-9) { const d = Math.sqrt(d2); p.x = nx + dx / d * r; p.z = nz + dz / d * r; }
      else {  // centre is inside the box: push out through the nearest side
        const l = p.x - c[0], rr = c[2] - p.x, t = p.z - c[1], b = c[3] - p.z, m = Math.min(l, rr, t, b);
        if (m === l) p.x = c[0] - r; else if (m === rr) p.x = c[2] + r; else if (m === t) p.z = c[1] - r; else p.z = c[3] + r;
      }
    }
  }
}
const inRect = (r, x, z, pad = 0) => x > r[0] - pad && x < r[2] + pad && z > r[1] - pad && z < r[3] + pad;

// -------------------------------------------------------------------- reset
function placePlayer() {
  player.x = world.spawn[0]; player.z = world.spawn[2]; player.yaw = world.spawn[3]; player.pitch = 0; player.vx = player.vz = 0;
}
function resetMannequins() {
  for (const m of dyn.mannequins) { m.x = m.home.x; m.z = m.home.z; m.detour = 0; m.o.position.set(m.x, 0, m.z); m.o.rotation.y = m.home.yaw; }
}
function reset(full) {
  placePlayer();
  resetMannequins();
  if (full) {
    state.cards.fill(false); state.seen = {}; state.awake = false; state.doorOpen = 0; state.outside = false;
    state.trolley = 'away'; state.caught = 0;
    trolley.visible = false; trolley.position.x = world.trolley.from;
    for (const c of dyn.cards) c.group.visible = true;
    $('end').classList.add('hidden');
  }
  drawHud();
}

// -------------------------------------------------------------------- input
addEventListener('keydown', (e) => {
  keys[e.code] = true;
  if (['ArrowUp', 'ArrowDown', 'ArrowLeft', 'ArrowRight', 'Space'].includes(e.code)) e.preventDefault();
});
addEventListener('keyup', (e) => { keys[e.code] = false; });
addEventListener('blur', () => { for (const k in keys) keys[k] = false; });

let locked = false, dragging = false;
function lock() {
  if (TOUCH || !canvas.requestPointerLock) return;
  try { const p = canvas.requestPointerLock(); if (p && p.catch) p.catch(() => {}); } catch (e) { /* drag-to-look still works */ }
}
document.addEventListener('pointerlockchange', () => {
  locked = document.pointerLockElement === canvas;
  $('pause').classList.toggle('hidden', locked || state.mode !== 'play' || !everLocked);
  if (locked) everLocked = true;
});
let everLocked = false;
$('pause').addEventListener('click', () => { lock(); $('pause').classList.add('hidden'); });
canvas.addEventListener('mousedown', () => { dragging = true; if (state.mode === 'play' && !locked) lock(); });
addEventListener('mouseup', () => { dragging = false; });
addEventListener('mousemove', (e) => {
  if (state.mode !== 'play' && state.mode !== 'caught') return;
  if (locked || dragging) { input.lookX += e.movementX; input.lookY += e.movementY; }
});

// touch: left thumb walks, right thumb looks
const stick = $('stick'), nub = stick.firstElementChild;
const touches = { move: null, look: null };
canvas.addEventListener('touchstart', (e) => {
  e.preventDefault();
  for (const t of e.changedTouches) {
    if (t.clientX < innerWidth * 0.45 && !touches.move) {
      touches.move = { id: t.identifier, x0: t.clientX, y0: t.clientY };
      stick.style.display = 'block'; stick.style.left = t.clientX + 'px'; stick.style.top = t.clientY + 'px'; nub.style.transform = '';
    } else if (!touches.look) touches.look = { id: t.identifier, x: t.clientX, y: t.clientY };
  }
}, { passive: false });
canvas.addEventListener('touchmove', (e) => {
  e.preventDefault();
  for (const t of e.changedTouches) {
    if (touches.move && t.identifier === touches.move.id) {
      let dx = (t.clientX - touches.move.x0) / 55, dy = (t.clientY - touches.move.y0) / 55;
      const l = Math.hypot(dx, dy); if (l > 1) { dx /= l; dy /= l; }
      input.mx = dx; input.mz = dy; input.run = l > 1.7;
      nub.style.transform = `translate(${dx * 40}px, ${dy * 40}px)`;
    } else if (touches.look && t.identifier === touches.look.id) {
      input.lookX += (t.clientX - touches.look.x) * 2.2; input.lookY += (t.clientY - touches.look.y) * 2.2;
      touches.look.x = t.clientX; touches.look.y = t.clientY;
    }
  }
}, { passive: false });
const touchEnd = (e) => {
  for (const t of e.changedTouches) {
    if (touches.move && t.identifier === touches.move.id) { touches.move = null; input.mx = input.mz = 0; input.run = false; stick.style.display = 'none'; }
    if (touches.look && t.identifier === touches.look.id) touches.look = null;
  }
};
canvas.addEventListener('touchend', touchEnd);
canvas.addEventListener('touchcancel', touchEnd);

// --------------------------------------------------------------- game flow
async function begin() {
  audio.start();
  $('title').classList.add('hidden');
  fade(1, '#000', 0);
  state.mode = 'play';
  state.startedAt = performance.now();
  lock();
  await wait(60);
  fade(0, '#000', 2600);
  $('cards').classList.add('on');
  setTimeout(() => { if (!locked && !TOUCH && state.mode === 'play') say('drag to look around. arrow keys turn.', 4); }, 9000);
  sayOnce('start', 'you don\'t remember falling asleep.');
  sayOnce('start2', 'it\'s familiar. but you\'ve never been here before. at least not when you were awake.', 5.5);
}
$('enter').addEventListener('click', begin);
$('again').addEventListener('click', async () => {
  fade(1, '#000', 0);
  $('end').classList.add('hidden');
  reset(true);
  clearMessages();
  await wait(700);
  state.mode = 'play';
  state.startedAt = performance.now();
  audio.start();
  lock();
  fade(0, '#000', 2600);
  sayOnce('start', 'you don\'t remember falling asleep.');
});

async function caught() {
  if (state.mode !== 'play') return;
  state.mode = 'caught';
  state.caught++;
  audio.sting();
  clearMessages();
  fade(1, '#000', 500);
  await wait(1700);
  reset(false);
  say(state.caught === 1 ? 'the next night, every part of the mall is restored.' : 'you don\'t remember falling asleep.', 4.2);
  state.mode = 'play';
  fade(0, '#000', 2400);
}

async function ending() {
  if (state.mode !== 'play') return;
  state.mode = 'ending';
  clearMessages();
  audio.applause(0.6);
  fade(1, '#f4f1ea', 2600);
  const lines = [
    'the driver says he\'ll take you wherever you want to go.',
    'he drives down the beach and back around the building.',
    'he tells you you\'re fine.',
    'then the trolley stops at a door you haven\'t tried.',
  ];
  msgEl.style.color = '#1d1b20'; msgEl.style.textShadow = 'none';
  await wait(2400);
  for (const l of lines) say(l, 3.6);
  await wait(lines.length * 4600 + 600);
  msgEl.style.color = ''; msgEl.style.textShadow = '';
  const mins = Math.max(1, Math.round((performance.now() - state.startedAt) / 60000));
  $('endstat').textContent = `${mins} minute${mins === 1 ? '' : 's'} asleep · woken by mannequins ${state.caught} time${state.caught === 1 ? '' : 's'}`;
  $('end').classList.remove('hidden');
  state.mode = 'end';
  if (document.exitPointerLock) document.exitPointerLock();
  audio.fadeOut();
}

// ------------------------------------------------------------------ update
const frustum = new THREE.Frustum(), projView = new THREE.Matrix4(), sphere = new THREE.Sphere(), v3 = new THREE.Vector3(), fwd = new THREE.Vector3();
let doorMsgAt = -99;

function updatePlayer(dt) {
  // look
  const sens = 0.0022;
  player.yaw -= input.lookX * sens; player.pitch -= input.lookY * sens;
  input.lookX = input.lookY = 0;
  const turn = (keys.ArrowLeft || keys.KeyQ ? 1 : 0) - (keys.ArrowRight || keys.KeyE ? 1 : 0);
  player.yaw += turn * 1.9 * dt;
  player.pitch = Math.max(-1.35, Math.min(1.35, player.pitch));

  // walk
  let mx = input.mx + (keys.KeyD ? 1 : 0) - (keys.KeyA ? 1 : 0);
  let mz = input.mz + (keys.KeyS || keys.ArrowDown ? 1 : 0) - (keys.KeyW || keys.ArrowUp ? 1 : 0);
  const l = Math.hypot(mx, mz); if (l > 1) { mx /= l; mz /= l; }
  const run = keys.ShiftLeft || keys.ShiftRight || input.run;
  const speed = run ? 5.6 : 3.3;
  const s = Math.sin(player.yaw), c = Math.cos(player.yaw);
  const tx = (mx * c + mz * s) * speed, tz = (-mx * s + mz * c) * speed;
  const k = 1 - Math.exp(-dt * 11);
  player.vx += (tx - player.vx) * k; player.vz += (tz - player.vz) * k;
  const ox = player.x, oz = player.z;
  const steps = Math.max(1, Math.ceil(dt / 0.02));          // small steps so a slow frame can't skip through a wall
  for (let i = 0; i < steps; i++) { player.x += player.vx * dt / steps; player.z += player.vz * dt / steps; collide(player, player.r); }
  for (const m of dyn.mannequins) {                        // mannequins are solid
    const dx = player.x - m.x, dz = player.z - m.z, d = Math.hypot(dx, dz);
    if (d < 0.6 && d > 0.001) { player.x = m.x + dx / d * 0.6; player.z = m.z + dz / d * 0.6; collide(player, player.r); }
  }
  const moved = Math.hypot(player.x - ox, player.z - oz);
  player.stride += moved;
  if (player.stride > (run ? 1.05 : 0.78)) { player.stride = 0; audio.step(state.outside ? 'sand' : 'tile'); }
  player.bob += moved * 2.0;

  camera.position.set(player.x, player.eye + Math.sin(player.bob * 2) * 0.035, player.z);
  camera.rotation.set(player.pitch, player.yaw, 0);
}

function updateCards(t) {
  for (const c of dyn.cards) {
    if (state.cards[c.i]) continue;
    c.group.position.y = c.base + Math.sin(t * 1.4 + c.i) * 0.07;
    c.mesh.rotation.y = t * 1.1 + c.i;
    c.halo.material.opacity = 0.55 + Math.sin(t * 2.3 + c.i * 2) * 0.2;
    const dx = c.group.position.x - player.x, dz = c.group.position.z - player.z;
    if (dx * dx + dz * dz < 1.15 * 1.15) {
      state.cards[c.i] = true;
      c.group.visible = false;
      audio.chime(c.i);
      drawHud();
      const n = state.cards.filter(Boolean).length;
      say(CARD_LINES[n - 1]);
      if (n === 1) { state.awake = true; say('behind you, something moves.', 3.6); }
      if (n === 5) say('now you know which door. the one with daylight around its edges.', 6);
    }
  }
}

function updateMannequins(dt, t) {
  let scrape = 0;
  const n = state.cards.filter(Boolean).length;
  const speed = 1.15 + n * 0.14;
  const fx = -Math.sin(player.yaw), fz = -Math.cos(player.yaw);                     // where the dreamer is facing
  const cosHalf = Math.cos(Math.atan(Math.tan(camera.fov * Math.PI / 360) * camera.aspect) + 0.2);
  for (const m of dyn.mannequins) {
    const dx = player.x - m.x, dz = player.z - m.z, dist = Math.hypot(dx, dz);
    // "watched" = in front of you and inside the view; a sphere test alone would also count ones right behind your shoulder
    sphere.center.set(m.x, 0.95, m.z); sphere.radius = 0.95;
    const ahead = dist < 0.4 || (dx * fx + dz * fz) / dist < -cosHalf;
    const visible = dist < 55 && ahead && frustum.intersectsSphere(sphere);
    if (state.awake && !visible && state.mode === 'play' && !state.outside) {
      if (dist < 24 && dist > 0.01) {
        const ox = m.x, oz = m.z, ux = dx / dist, uz = dz / dist, want = speed * dt;
        // head straight for the dreamer; if something is in the way, sidle round it
        const k = m.detour > 0 ? 0.35 : 1, sgn = m.side || 1;
        m.x += (ux * k - uz * sgn * (1 - k)) * want; m.z += (uz * k + ux * sgn * (1 - k)) * want;
        collide(m, 0.3);
        let moved = Math.hypot(m.x - ox, m.z - oz);
        if (m.detour > 0) { m.detour -= dt; if (moved < want * 0.3) m.side = -sgn; }
        else if (moved < want * 0.45) { m.detour = 1.2; m.side = m.side || (Math.random() < 0.5 ? 1 : -1); }
        m.o.rotation.y = Math.atan2(dx, dz);
        if (moved > 0.0005) scrape = Math.max(scrape, 1 - dist / 16);
        if (dist < 0.72) caught();
      } else if (dist > 34) {          // drift home when nobody is near
        const hx = m.home.x - m.x, hz = m.home.z - m.z, hd = Math.hypot(hx, hz);
        if (hd > 0.05) { m.x += hx / hd * 0.8 * dt; m.z += hz / hd * 0.8 * dt; collide(m, 0.3); }
      }
    }
    m.o.position.set(m.x, 0, m.z);
  }
  audio.scrape(Math.max(0, scrape));
}

function updateFamily(dt, t) {
  const ft = world.familyTable, d = Math.hypot(player.x - ft[0], player.z - ft[2]);
  const frozen = d < 6.5;
  familyUniforms.uT.value = t;
  familyUniforms.uK.value += ((d < 3.4 ? 1 : 0) - familyUniforms.uK.value) * Math.min(1, dt * 0.5);
  for (const f of dyn.family) {
    if (!frozen) f.phase += dt;                 // they only move when you are far away
    f.o.rotation.y = f.yaw + Math.sin(f.phase * 0.9) * 0.12;
    f.o.rotation.x = Math.sin(f.phase * 1.7) * 0.05 + 0.04;
  }
  if (frozen) sayOnce('family', 'a family sits at a table. when you get close, they stop moving.');
  if (d < 3.4) sayOnce('family2', 'there is something changing on their skin. or underneath it.');
}

function updateShoppers(dt, t) {
  for (const s of dyn.shoppers) {
    s.d = (s.d + dt * 1.05) % s.total;
    let d = s.d, k = 0;
    while (d > s.lens[k]) { d -= s.lens[k]; k++; }
    const a = s.pts[k], b = s.pts[(k + 1) % s.pts.length], f = d / s.lens[k];
    s.o.position.set(a.x + (b.x - a.x) * f, Math.abs(Math.sin(t * 5.2 + k)) * 0.025, a.y + (b.y - a.y) * f);
    s.o.rotation.y = Math.atan2(b.x - a.x, b.y - a.y);
  }
}

function updateSigns(dt) {
  camera.getWorldDirection(fwd);
  for (const s of dyn.signs) {
    v3.copy(s.g.position).sub(camera.position);
    const dist = v3.length();
    const facing = -v3.dot(s.n) / dist;                  // are we in front of it
    const gaze = v3.normalize().dot(fwd);
    if (dist < s.far && facing > 0.25 && gaze > 0.985) s.hold += dt; else s.hold = Math.max(0, s.hold - dt * 0.35);
    const target = s.hold > 0.5 ? 1 : 0;
    if (target && s.mix < 0.05) sayOnce('signs', 'letters don\'t work here. once you try to read them, they become shapes.', 5.5);
    s.mix += (target - s.mix) * Math.min(1, dt * 2.2);
    s.words.material.opacity = 1 - s.mix; s.shapes.material.opacity = s.mix;
  }
}

function updateDoor(dt, t) {
  const d = world.door, cx = d.hinge[0] + d.w / 2, dz = player.z - d.hinge[2], dx = player.x - cx;
  const near = Math.abs(dx) < 1.2 && dz > -2.4 && dz < 0.5;
  const all = state.cards.every(Boolean);
  if (near && !all && t - doorMsgAt > 9) {
    doorMsgAt = t; audio.thud();
    const left = 5 - state.cards.filter(Boolean).length;
    say(`the door won't open. ${left === 5 ? 'you don\'t know enough yet.' : left + (left === 1 ? ' card is' : ' cards are') + ' still out there.'}`, 4);
  }
  if (near && all && state.doorOpen === 0) { state.doorOpen = 0.001; audio.door(); }
  if (state.doorOpen > 0 && state.doorOpen < 1) state.doorOpen = Math.min(1, state.doorOpen + dt * 0.7);
  const e = state.doorOpen * state.doorOpen * (3 - 2 * state.doorOpen);
  door.rotation.y = -e * 1.75;
  const z = world.door.hinge[2], open = state.doorOpen > 0.5;
  doorCollider[1] = open ? 9999 : z - 0.12; doorCollider[3] = open ? 9999 : z + 0.12;
  if (dyn.daylight) dyn.daylight.color.copy(dyn.daylight.userData.base).multiplyScalar(all ? 1.6 + Math.sin(t * 2) * 0.25 : 0.55);
}

function updateTrolley(dt, t) {
  const tw = world.trolley;
  if (state.outside && state.trolley === 'away') {
    state.trolley = 'coming'; trolley.visible = true; trolley.position.x = tw.from;
    audio.bell();
    sayOnce('beach', 'you made it outside.', 4);
    sayOnce('beach2', 'there\'s nowhere to go but the water. then a trolley pulls up.', 5);
  }
  if (state.trolley === 'coming') {
    const stop = Math.max(-12, Math.min(52, player.x));
    const d = trolley.position.x - stop;
    trolley.position.x -= Math.min(9, Math.max(0.6, d * 0.9)) * dt;
    if (d < 0.15) { state.trolley = 'waiting'; audio.bell(); audio.applause(1); say('you get closer, and the passengers applaud.', 4.5); }
  }
  trolley.position.y = state.trolley === 'coming' ? Math.sin(t * 9) * 0.012 : 0;
  const x = trolley.position.x, z = tw.z;
  trolleyCollider[0] = x - 3.3; trolleyCollider[2] = x + 3.3; trolleyCollider[1] = z - 1.25; trolleyCollider[3] = z + 1.25;
  if (!trolley.visible) trolleyCollider[0] = trolleyCollider[2] = 9999;
  if (state.trolley === 'waiting' && Math.abs(player.x - x) < 1.6 && player.z < z && player.z > z - 2.3) ending();
}

const ZONE_LINES = {
  court: ['you walk past the fountain. you know exactly where you\'re going.', 5],
  food: ['the food court. everything is under the heat lamps. nobody is in line.', 5],
  windows: ['behind the mall there\'s an ocean. in the distance, a wave as tall as a skyscraper. it doesn\'t move.', 6.5],
  dept: ['they never move when you\'re watching them.', 4.5],
  arcade: ['every machine is mid-game. nobody is playing.', 4.5],
  theatre: ['one movie is playing. it\'s your life, shot through your own eyes.', 5.5],
  staff: ['a voice comes through the wall. it says: you shouldn\'t be here.', 5],
  candles: ['the candle store. it smells like cinnamon.', 4],
};

function updateZones(t) {
  for (const k in ZONE_LINES) {
    const z = world.zones[k];
    if (z && inRect(z, player.x, player.z, -0.6)) sayOnce('zone_' + k, ...ZONE_LINES[k]);
  }
  state.outside = state.doorOpen > 0.5 && player.z > world.door.hinge[2] + 0.4 && !inRect(world.zones.windows, player.x, player.z, 0.3);
  // sound follows the room
  const nearWindows = inRect(world.zones.windows, player.x, player.z) ? 0.35 : 0;
  audio.mix({ ocean: state.outside ? 1 : nearWindows, indoor: state.outside ? 0.12 : 1, arcade: inRect(world.zones.arcade, player.x, player.z, 3) ? 1 : 0,
    tones: inRect(world.zones.staff, player.x, player.z) ? 1 : 0.22 });
}

function updateAmbient(t) {
  dyn.screens.forEach((m, i) => { const f = 0.75 + 0.35 * Math.sin(t * (2.1 + i * 0.7) + i * 2) * Math.sin(t * 0.37 + i); m.color.copy(m.userData.base).multiplyScalar(f); });
  dyn.water.forEach((m, i) => { m.color.copy(m.userData.base).multiplyScalar(0.9 + 0.12 * Math.sin(t * 1.3 + i)); });
  dyn.sky.position.copy(camera.position);
}

let last = 0, frameNo = 0;
function frame(ms) {
  requestAnimationFrame(frame);
  const t = ms / 1000, dt = Math.min(0.1, t - last || 0.016);
  last = t; state.time = t; frameNo++;
  updateMessages(t);
  if (state.mode === 'play') {
    updatePlayer(dt);
    updateCards(t);
    updateDoor(dt, t);
    updateZones(t);
    updateTrolley(dt, t);
  } else if (state.mode === 'title') {
    // slow drift down the concourse behind the title
    camera.position.set(world.spawn[0] + 3 + Math.sin(t * 0.07) * 3, 1.62, world.spawn[2] - 1);
    camera.rotation.set(0.02, world.spawn[3] + Math.sin(t * 0.11) * 0.25, 0);
  }
  camera.updateMatrixWorld();
  projView.multiplyMatrices(camera.projectionMatrix, camera.matrixWorldInverse);
  frustum.setFromProjectionMatrix(projView);
  updateMannequins(dt, t);
  updateFamily(dt, t);
  updateShoppers(dt, t);
  updateSigns(dt);
  updateAmbient(t);
  if (frameNo % 2 === 0) renderMovie();
  renderer.render(scene, camera);
}

// a new version of the page should not wake the dreamer: keep the dream across reloads
window.claude?.hot?.snapshot?.(() => ({ cards: state.cards, x: player.x, z: player.z, yaw: player.yaw, awake: state.awake, playing: state.mode === 'play' }));

load().then(() => {
  const saved = window.claude?.hot?.data;
  if (saved && saved.playing && Array.isArray(saved.cards)) {
    state.cards = saved.cards.slice(0, 5); state.awake = !!saved.awake;
    for (const c of dyn.cards) c.group.visible = !state.cards[c.i];
    player.x = saved.x; player.z = saved.z; player.yaw = saved.yaw;
    drawHud();
  }
}).catch((e) => {
  console.error(e);
  $('tag').textContent = 'the mall would not load. ' + (location.protocol === 'file:' ? 'serve this folder over http (see README).' : String(e.message || e));
});

// handy for screenshots and tests:  ?debug  then  mall.go(x, z, yaw)
if (params.has('debug')) {
  window.mall = { state, player, camera, scene, renderer, world: () => world, dyn,
    go(x, z, yaw = player.yaw, pitch = 0) { player.x = x; player.z = z; player.yaw = yaw; player.pitch = pitch; },
    give(n = 5) { for (let i = 0; i < n; i++) { state.cards[i] = true; dyn.cards[i].group.visible = false; } state.awake = true; drawHud(); } };
}
