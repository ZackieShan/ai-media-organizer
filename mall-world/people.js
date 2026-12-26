// The people in the mall. They look like people. They have no faces.
// Models and animation clips come from blender/people.py (assets/people/*.glb).

import { THREE, loadGLB, zones, camera, world, patch } from './engine.js';
import * as SkeletonUtils from 'three/addons/utils/SkeletonUtils.js';

export const people = { ready: false, info: {}, models: {}, list: [], time: 0 };
const WHO = ['man_a', 'man_b', 'woman_a', 'woman_b', 'boy', 'girl'];

export async function loadPeople() {
  try {
    people.info = await fetch('./assets/people/people.json').then((r) => { if (!r.ok) throw new Error('no people'); return r.json(); });
    const glbs = await Promise.all(WHO.map((w) => loadGLB(`./assets/people/${w}.glb`)));
    WHO.forEach((w, i) => {
      const g = glbs[i], clips = {};
      for (const c of g.animations) clips[c.name.replace(/^.*[|.]/, '')] = c;
      people.models[w] = { scene: g.scene, clips, info: (people.info[w] || people.info.models?.[w] || {}) };
    });
    people.ready = true;
  } catch (e) { console.warn('people not loaded:', e.message || e); }
  return people.ready;
}

// a soft dark patch under each of them, so they stand on the floor
let blobTex = null;
function blob() {
  if (!blobTex) {
    const c = document.createElement('canvas'); c.width = c.height = 64;
    const g = c.getContext('2d'), gr = g.createRadialGradient(32, 32, 2, 32, 32, 31);
    gr.addColorStop(0, 'rgba(0,0,0,0.55)'); gr.addColorStop(0.6, 'rgba(0,0,0,0.25)'); gr.addColorStop(1, 'rgba(0,0,0,0)');
    g.fillStyle = gr; g.fillRect(0, 0, 64, 64);
    blobTex = new THREE.CanvasTexture(c);
  }
  const m = new THREE.Mesh(new THREE.PlaneGeometry(0.95, 0.95), new THREE.MeshBasicMaterial({ map: blobTex, transparent: true, depthWrite: false, polygonOffset: true, polygonOffsetFactor: -2, polygonOffsetUnits: -2 }));
  m.rotation.x = -Math.PI / 2; m.position.y = 0.012; m.renderOrder = 2;
  return m;
}

// How each part of a person takes the light: skin lets a little through and glows at the edges,
// cloth has a weave and a soft bright rim, hair is coarse.   [albedo, roughness, bump (m), grain (1/m)]
const PART = {
  skin: { detail: [0.10, 0.12, 0.0005, 85], rim: 0.42, trans: [0.50, 0.15, 0.09] },
  hair: { detail: [0.30, 0.30, 0.0020, 75], rim: 0.55 },
  top: { detail: [0.13, 0.08, 0.0010, 110], rim: 0.5, trans: [0.07, 0.07, 0.07] },
  bottom: { detail: [0.13, 0.08, 0.0010, 110], rim: 0.45 },
  shoes: { detail: [0.10, 0.25, 0.0005, 40], rim: 0.2 },
};
// what is wrong with the family at the table: it moves under the skin
const crawlExtra = (uniform) => (sh) => {
  sh.uniforms.uCrawl = uniform;
  sh.vertexShader = sh.vertexShader.replace('#include <common>', '#include <common>\nuniform float uCrawl; varying vec3 vRest;')
    .replace('#include <begin_vertex>', `#include <begin_vertex>
      vRest = position;
      float cw = sin(position.y * 70.0 + uTime * 2.3 + sin(position.x * 50.0 - uTime * 1.3) * 2.0) * sin(position.z * 60.0 + uTime * 1.7);
      transformed += normal * cw * 0.007 * uCrawl;`);
  sh.fragmentShader = sh.fragmentShader.replace('#include <common>', '#include <common>\nuniform float uCrawl; varying vec3 vRest;')
    .replace('#include <color_fragment>', `#include <color_fragment>
      float cv = sin(vRest.y * 46.0 + uTime * 1.1 + sin(vRest.x * 38.0 + uTime * 0.7) * 2.5) * sin(vRest.x * 31.0 - uTime * 0.9 + vRest.z * 44.0);
      float cm = smoothstep(0.35, 0.95, cv) * uCrawl;
      diffuseColor.rgb = mix(diffuseColor.rgb, diffuseColor.rgb * vec3(0.42, 0.34, 0.50), cm);`);
};

export function spawn(def, zone, parent) {
  if (!people.ready) return null;
  const model = people.models[def.who] || people.models.man_a;
  const root = new THREE.Group();
  const body = SkeletonUtils.clone(model.scene);
  root.add(body);
  const p = { def, zone, root, body, info: model.info, mixer: new THREE.AnimationMixer(body), actions: {}, cur: null, head: null, neck: null,
    x: 0, z: 0, yaw: def.yaw || 0, y: def.y || 0, k: def.k, seg: 0, speed: model.info.walkSpeed || 1.0, frozen: false, look: 0, lookYaw: 0, lookPitch: 0,
    crawl: { value: 0 }, bump: true, phase: Math.random() * 10 };
  body.traverse((o) => {
    if (o.isBone) { const n = o.name.toLowerCase(); if (n === 'head') p.head = o; else if (n === 'neck') p.neck = o; }
    if (o.isMesh || o.isSkinnedMesh) {
      o.frustumCulled = false;
      const outdoors = zone && zone.def.cluster === 'shore';
      if (outdoors) o.layers.enable(2);          // they throw shadows
      const conv = (m) => {
        const c = m.clone();
        c.envMap = zone ? zone.env : null; c.envMapIntensity = 1.0;
        const opt = Object.assign({ ibl: true, noBox: true, specOcc: 1.2, sunlit: outdoors }, PART[m.name] || PART.top);
        if (def.family) { opt.extra = crawlExtra(p.crawl); opt.key = 'crawl'; }
        return patch(c, zone, opt);
      };
      o.material = Array.isArray(o.material) ? o.material.map(conv) : conv(o.material);
    }
  });
  for (const [name, clip] of Object.entries(model.clips)) {
    const a = p.mixer.clipAction(clip);
    if (name === 'stand_up') { a.setLoop(THREE.LoopOnce); a.clampWhenFinished = true; }
    p.actions[name] = a;
  }
  // standing up leaves the body a step in front of where it sat: carry the root there and go on standing
  p.mixer.addEventListener('finished', (ev) => {
    if (ev.action !== p.actions.stand_up) return;
    const adv = model.info.standUpAdvance || 0.33;
    p.x += Math.sin(p.yaw) * adv; p.z += Math.cos(p.yaw) * adv;
    play(p, 'idle', 0);
  });
  p.shadow = blob();
  root.add(p.shadow);
  if (def.path) { p.x = def.path[0][0]; p.z = def.path[0][1]; p.seg = 0; p.t = Math.random(); advance(p, 0); }
  else { p.x = def.p[0]; p.z = def.p[1]; }
  const clip = { walk: 'walk', browse: 'browse', sit: 'sit', eat: 'eat', idle: 'idle', staff: 'idle', applaud: 'sit', drive: 'drive' }[def.k] || 'idle';
  play(p, clip, 0);
  p.mixer.setTime(p.phase);            // nobody is in step
  root.position.set(p.x, p.y, p.z); root.rotation.y = p.yaw;
  (parent || (zone && zone.group)).add(root);
  people.list.push(p);
  return p;
}

export function play(p, name, fade = 0.3) {
  const a = p.actions[name] || p.actions.idle;
  if (!a || p.cur === a) return;
  a.reset(); a.play();
  if (p.cur) { if (fade > 0) p.cur.crossFadeTo(a, fade, false); else p.cur.stop(); }
  p.cur = a; p.clip = name;
}

function advance(p, dist) {
  const path = p.def.path, n = path.length;
  let a = path[p.seg], b = path[(p.seg + 1) % n];
  let len = Math.hypot(b[0] - a[0], b[1] - a[1]);
  p.t = (p.t || 0) + dist / Math.max(0.01, len);
  while (p.t >= 1) { p.t -= 1; p.seg = (p.seg + 1) % n; a = path[p.seg]; b = path[(p.seg + 1) % n]; len = Math.hypot(b[0] - a[0], b[1] - a[1]); }
  p.x = a[0] + (b[0] - a[0]) * p.t; p.z = a[1] + (b[1] - a[1]) * p.t;
  const want = Math.atan2(b[0] - a[0], b[1] - a[1]);
  let d = want - p.yaw; d = Math.atan2(Math.sin(d), Math.cos(d));
  p.yaw += d * Math.min(1, dist * 4 + 0.02);
}

// walk somebody to a point (the stage decides where); returns true when there
export function walkTo(p, x, z, dt, speed = 1.5) {
  const dx = x - p.x, dz = z - p.z, d = Math.hypot(dx, dz);
  if (d < 0.08) { if (p.clip === 'walk') play(p, 'idle'); return true; }
  const st = Math.min(d, speed * dt);
  p.x += dx / d * st; p.z += dz / d * st;
  let dy = Math.atan2(dx, dz) - p.yaw; dy = Math.atan2(Math.sin(dy), Math.cos(dy));
  p.yaw += dy * Math.min(1, dt * 8);
  if (p.clip !== 'walk') play(p, 'walk');
  if (p.cur) p.cur.timeScale = speed / p.speed;
  return false;
}
export function face(p, x, z, dt, rate = 4) {
  let dy = Math.atan2(x - p.x, z - p.z) - p.yaw; dy = Math.atan2(Math.sin(dy), Math.cos(dy));
  p.yaw += dy * Math.min(1, dt * rate);
}

const v = new THREE.Vector3(), q = new THREE.Quaternion(), e = new THREE.Euler(0, 0, 0, 'YXZ'), w = new THREE.Vector3();
export function updatePeople(dt, t, player, dyn) {
  for (const p of people.list) {
    const g = p.zone ? p.zone.group : null;
    if (g && !g.visible) continue;
    p.root.getWorldPosition(w);
    const dx = w.x - player.x, dz = w.z - player.z, d2 = dx * dx + dz * dz;
    if (d2 > 70 * 70) { p.root.visible = false; continue; }
    p.root.visible = true;
    if (!p.frozen) {
      if (p.k === 'walk' && p.def.path) advance(p, p.speed * dt);
      p.mixer.update(dt);
    }
    p.root.position.set(p.x, p.y, p.z); p.root.rotation.y = p.yaw;
    // the ones who do see you turn their heads
    const want = p.look > 0 ? 1 : 0;
    p.lookAmt = (p.lookAmt || 0) + (want - (p.lookAmt || 0)) * Math.min(1, dt * 3);
    if (p.head && p.lookAmt > 0.01) {
      v.set(camera.position.x - w.x, 0, camera.position.z - w.z);
      let yaw = Math.atan2(v.x, v.z) - p.root.rotation.y - (p.root.parent ? p.root.parent.rotation.y : 0);
      yaw = Math.atan2(Math.sin(yaw), Math.cos(yaw));
      yaw = Math.max(-1.25, Math.min(1.25, yaw)) * p.lookAmt;
      const pitch = Math.max(-0.4, Math.min(0.4, Math.atan2(camera.position.y - (w.y + 1.55 * (p.info.height || 1.7) / 1.7), Math.sqrt(d2)))) * p.lookAmt;
      p.lookYaw += (yaw - p.lookYaw) * Math.min(1, dt * 5); p.lookPitch += (pitch - p.lookPitch) * Math.min(1, dt * 5);
      for (const [bone, k] of [[p.neck, 0.4], [p.head, 0.6]]) {
        if (!bone) continue;
        e.set(-p.lookPitch * k, p.lookYaw * k, 0);
        bone.quaternion.multiply(q.setFromEuler(e));
      }
    }
    // they walk as if you were not there: you are the one who gets out of the way
    if (dyn && p.bump && d2 < 9 && Math.abs(w.y - player.y) < 1) dyn.push([w.x - 0.24, w.z - 0.24, w.x + 0.24, w.z + 0.24]);
  }
}

export function populate() {
  if (!people.ready) return;
  for (const z of Object.values(zones)) {
    for (const def of z.def.people || []) {
      const p = spawn(def, z);
      (z.people = z.people || []).push(p);
    }
  }
}
