// The dream, in the order it goes. Each stage is a place; walking is the only verb.
//
//   mall -> ride (the glass lift) -> hall (the hall that does not end, the escalator)
//   -> upper (windows on the sea, cinema, department store, break room, staff hallway)
//   -> bath (the toilets) -> hosp (hospital corridor, airport) -> beach (trolley) -> school

import { THREE, world, zones, extras, scene, camera, dyn, adopt, Repeater, buildSigns, setPortal, clearPortal, LOW, fx as FX, patch, setZoneLight } from './engine.js';
import { play, walkTo, face } from './people.js';

const clamp = (v, a, b) => Math.max(a, Math.min(b, v));
const smooth = (a, b, v) => { const t = clamp((v - a) / (b - a), 0, 1); return t * t * (3 - 2 * t); };
const dist = (ax, az, bx, bz) => Math.hypot(ax - bx, az - bz);
const SHORE_Y = -600;                           // see blender/zones_b.py
const uz = (y) => -(y + SHORE_Y);               // upper level / shore: build y -> game z
const folk = (zone, f) => ((zones[zone] && zones[zone].people) || []).filter((q) => q && (!f || f(q)));
const show = (name, on) => { if (zones[name]) zones[name].group.visible = on; };

export const stageDefs = {};
export const dbg = {};           // internals, for ?debug

// ----------------------------------------------------------------- doors
function makeDoor(name, zoneName, x, y, z, closed, swing) {
  const g = new THREE.Group(), n = extras[name];
  if (n) { adopt(n, zoneName); g.add(n); }
  g.position.set(x, y, z); g.rotation.y = closed;
  (zones[zoneName] ? zones[zoneName].group : scene).add(g);
  return { g, open: 0, want: 0, closed, swing };
}
function swingDoor(d, dt, rate = 1.5) {
  if (!d) return 0;
  d.open += clamp(d.want - d.open, -dt * rate, dt * rate);
  const e = d.open * d.open * (3 - 2 * d.open);
  d.g.rotation.y = d.closed + e * d.swing;
  return d.open;
}
const doors = {};

// ----------------------------------------------------------------- the lift
const lift = { x: 0, z: 9.4, open: 0, want: 0, l: null, r: null, sleeve: null, u: null };
function initLift() {
  if (!zones.lift) return;
  const lp = world.mall && world.mall.lift ? world.mall.lift.p : [0, 0, 9.4];
  lift.x = lp[0]; lift.z = lp[2];
  for (const [k, name] of [['l', 'lift_door_l'], ['r', 'lift_door_r']]) {
    const n = extras[name];
    if (n) { adopt(n, 'lift'); zones.lift.group.add(n); lift[k] = n; }
  }
  // what goes past the glass: storeys, then the same storeys sideways
  lift.u = { uDrop: { value: 0 }, uSide: { value: 0 }, uBlur: { value: new THREE.Vector2() }, uGlow: { value: 1 }, uSideAmt: { value: 0 } };
  const mat = new THREE.ShaderMaterial({
    uniforms: lift.u, side: THREE.DoubleSide, fog: false,
    vertexShader: 'varying vec3 vW; varying vec3 vN; void main(){ vec4 w = modelMatrix * vec4(position, 1.0); vW = w.xyz; vN = normalize(mat3(modelMatrix) * normal); gl_Position = projectionMatrix * viewMatrix * w; }',
    fragmentShader: `
      varying vec3 vW; varying vec3 vN;
      uniform float uDrop, uSide, uGlow, uSideAmt; uniform vec2 uBlur;
      float hash(vec2 p){ return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
      vec3 storey(vec2 p){
        float fy = p.y / 3.8, fl = fract(fy), id = floor(fy);
        float cx = p.x / 5.2, cl = fract(cx), cid = floor(cx);
        float h = hash(vec2(cid, id));
        vec3 c = vec3(0.010, 0.011, 0.012);
        float open = step(0.13, fl) * step(fl, 0.87) * step(0.05, cl) * step(cl, 0.95);
        float lit = step(0.3, h);
        vec3 room = mix(vec3(0.03, 0.028, 0.026), vec3(0.42, 0.36, 0.27), smoothstep(0.5, 0.87, fl)) * (0.12 + 0.88 * lit);
        room *= 0.6 + 0.8 * vec3(hash(vec2(id, cid)), hash(vec2(cid + 3.0, id)), hash(vec2(id + 7.0, cid + 1.0)));
        float lamp = step(0.80, fl) * step(fl, 0.835) * step(0.15, fract(cx * 3.0)) * step(fract(cx * 3.0), 0.7);
        float gate = step(0.5, fract(p.x * 9.0)) * step(0.5, hash(vec2(cid + 11.0, id))) * 0.5;
        c = mix(c, room * (1.0 - gate), open);
        c += vec3(2.4, 2.2, 1.7) * lamp * open * lit;
        return c;
      }
      void main(){
        vec2 p = abs(vN.x) > 0.5 ? vec2(vW.z + uSide, vW.y + uDrop) : vec2(vW.x, vW.y + uDrop);
        vec3 c = vec3(0.0);
        for (int i = 0; i < 9; i++) { float k = (float(i) + 0.5) / 9.0 - 0.5; c += storey(p + uBlur * k); }
        c /= 9.0;
        if (abs(vN.x) < 0.5) c *= 1.0 - 0.9 * uSideAmt;
        gl_FragColor = vec4(c * uGlow, 1.0);
      }`,
  });
  const g = new THREE.Group();
  const wall = (w, x, z, ry) => { const m = new THREE.Mesh(new THREE.PlaneGeometry(w, 44), mat); m.position.set(x, 3, z); m.rotation.y = ry; g.add(m); };
  wall(4.0, 2.25, 0.42, -Math.PI / 2); wall(4.0, -2.25, 0.42, Math.PI / 2); wall(4.5, 0, 2.42, Math.PI);
  g.visible = false;
  zones.lift.group.add(g);
  lift.sleeve = g;
  zones.lift.group.position.set(lift.x, 0, lift.z);
}
function liftSolid(c) { c.addColliders(zones.lift.def.colliders, lift.x, lift.z); }
function liftTick(c, dt) {
  lift.open += clamp(lift.want - lift.open, -dt / 0.9, dt / 0.9);
  const e = lift.open * lift.open * (3 - 2 * lift.open);
  if (lift.l) lift.l.position.x = -0.54 * e;
  if (lift.r) lift.r.position.x = 0.54 * e;
  if (lift.open < 0.7) c.dynColliders.push([lift.x - 0.6, lift.z - 1.53, lift.x + 0.6, lift.z - 1.39]);
}
const inCar = (p) => Math.abs(p.x - lift.x) < 1.05 && Math.abs(p.z - lift.z) < 1.3;
function intoCar(p) { p.x = lift.x; p.z = lift.z + 0.2; p.yaw = 0; p.pitch = 0; p.y = 0; }

// =================================================================== 1. the mall
const MALL = ['cw', 'ce', 'shops_w', 'shops_e', 'arcade', 'court', 'food'];
let M = {};
stageDefs.mall = {
  zones: [...MALL, 'lift'], sky: true,
  grade: { exposure: 1.0, fog: [0.42, 0.42, 0.38], density: 0.006, tint: [1.0, 0.99, 0.95], bloom: 0.55, grain: 0.055, sat: 0.9, warp: 0 },
  enter(c) {
    const sp = world.mall.spawn, p = c.player;
    Object.assign(p, { x: sp[0], z: sp[2], yaw: sp[3], pitch: 0, y: 0 });
    M = { t: 0, walked: 0, leaving: 0 };
    setZoneLight('lift', 'court', 1);
    lift.want = lift.open = 0;
    if (zones.lift) { zones.lift.group.position.set(lift.x, 0, lift.z); lift.sleeve.visible = false; liftSolid(c); }
    c.sayOnce('start', 'you are standing outside a clothing store.', 4);
    c.sayOnce('start2', 'you know this place. you have never been here.', 5);
  },
  update(c, dt, t, moved) {
    const p = c.player, S = c.S, mw = world.mall;
    M.t += dt; M.walked += moved;
    // near the fountain, its water is a mirror
    const fo = mw.fountain;
    FX.mirror = fo && dist(p.x, p.z, fo.p[0], fo.p[2]) < 40 ? (M.pool = M.pool || { y: fo.y }) : null;
    if (mw.candles && c.inRect(mw.candles, p.x, p.z, 1.5)) c.sayOnce('candles', 'a candle store. cinnamon.', 4);
    if (M.walked > 14) c.sayOnce('gates', 'some of the stores have their gates down. the lights are on. everything is in stock.', 6);
    if (M.walked > 40) c.sayOnce('loops', 'people shop. people eat. they walk past as if you were not there.', 6);
    if (M.walked > 75) c.sayOnce('loops2', 'you have seen that one walk past before.', 5);

    // the family in the food court
    const ft = zones.food && zones.food.def.familyTable;
    if (ft) {
      const fam = folk('food', (q) => q.def.family), d = dist(p.x, p.z, ft[0], ft[2]);
      if (d < 7.5 && !M.frozen) { M.frozen = true; fam.forEach((q) => { q.frozen = true; }); c.sayOnce('fam', 'the family at the table has stopped moving.', 5); }
      if (d > 11 && M.frozen) { M.frozen = false; fam.forEach((q) => { q.frozen = false; }); }
      const k = M.frozen ? smooth(5.0, 2.4, d) : 0;
      fam.forEach((q) => { q.crawl.value += (k - q.crawl.value) * Math.min(1, dt * 1.5); });
      if (M.frozen && d < 3.8) { if (c.sayOnce('skin', 'closer. something is moving under their skin.', 5)) c.audio.mix({ tones: 0.6 }); S.seen.family = true; }
      if (d < 5.5) S.seen.family = true;
    } else S.seen.family = true;
    if (M.t > 170) S.seen.family = true;
    if (S.seen.family && M.walked > 6) c.sayOnce('liftHint', 'there is a glass elevator by the fountain.', 5);

    // the lift
    if (zones.lift) {
      const near = dist(p.x, p.z, lift.x, lift.z - 2.2) < 5.5 || inCar(p);
      if (M.leaving) {
        M.leaving += dt; lift.want = 0;
        if (M.leaving > 1.6) { if (inCar(p)) { c.goStage('ride', { keep: true }); return; } M.leaving = 0; }
      } else {
        const was = lift.want;
        lift.want = S.seen.family && near ? 1 : 0;
        if (lift.want && !was) c.audio.slide();
        if (inCar(p) && lift.open > 0.9) c.prompt('press a button', () => { M.leaving = 0.001; c.audio.slide(); });
        else c.prompt('', null);
      }
      liftTick(c, dt);
    }
    c.audio.mix({ indoor: 1, muzak: 0.5, ocean: 0, arcade: 0, tones: M.frozen ? 0.45 : 0.15, hum: 0.12, air: 0.3, lift: 0, radio: 0, clock: 0, party: 0 });
  },
  reset() {
    M = {};
    folk('food').forEach((q) => { q.frozen = false; q.crawl.value = 0; });
    resetAll();
  },
};

// =================================================================== 2. the lift goes down, then sideways
let R = {};
stageDefs.ride = {
  zones: ['lift'],
  grade: { exposure: 0.95, fog: [0.012, 0.013, 0.015], density: 0.0005, tint: [0.97, 1.0, 1.02], bloom: 0.85, grain: 0.07, sat: 0.85, warp: 0 },
  enter(c, o) {
    if (!o.keep) intoCar(c.player);
    R = { t: 0 };
    setZoneLight('lift', 'lift', 0);
    lift.want = lift.open = 0;
    lift.sleeve.visible = true;
    Object.assign(lift.u.uGlow, { value: 1 }); lift.u.uDrop.value = 0; lift.u.uSide.value = 0; lift.u.uSideAmt.value = 0;
    zones.lift.group.position.set(lift.x, 0, lift.z);
    liftSolid(c);
    c.fade(0.9, '#000', 0); c.fade(0, '#000', 700);
    c.audio.thud();
  },
  update(c, dt) {
    const t = (R.t += dt);
    const vd = 27 * (smooth(0.3, 2.6, t) - smooth(7.6, 9.4, t));
    const vs = 15 * (smooth(10.6, 12.4, t) - smooth(16.2, 18.2, t));
    lift.u.uDrop.value += vd * dt; lift.u.uSide.value += vs * dt;
    lift.u.uBlur.value.set(vs * 0.035, vd * 0.035);
    lift.u.uSideAmt.value = smooth(10.0, 11.5, t);
    const jolt = Math.max(0, 1 - t * 2) + Math.max(0, 1 - Math.abs(t - 9.6) * 2.5) + Math.max(0, 1 - Math.abs(t - 18.4) * 2.5);
    c.cam.shake = 0.9 * vd / 27 + 0.5 * vs / 15 + 1.6 * jolt;
    c.cam.lift = 0.05 * (smooth(0.3, 1.2, t) - smooth(2.0, 3.2, t)) - 0.06 * (smooth(7.8, 8.6, t) - smooth(9.0, 9.8, t));
    c.cam.roll = -0.022 * (smooth(10.6, 11.6, t) - smooth(12.2, 13.4, t)) + 0.02 * (smooth(16.2, 17.2, t) - smooth(17.8, 18.8, t));
    c.setGrade({ warp: 0.22 * vd / 27 });
    c.audio.rumble(0.85 * vd / 27 + 0.6 * vs / 15);
    c.audio.mix({ indoor: 0.15, muzak: 0, tones: 0.5, hum: 0.1, air: 0 });
    if (t > 1.2) c.sayOnce('drop', 'the car drops.', 3);
    if (t > 5.0) c.sayOnce('fifty', 'fifty floors. you stop counting.', 4);
    if (t > 10.4) c.sayOnce('side', 'it stops. then it starts to move sideways.', 4.5);
    liftTick(c, dt);
    if (t > 19.4) { c.cam.shake = 0; c.audio.rumble(0); c.goStage('hall', { keep: true }); }
  },
  exit(c) { c.audio.rumble(0); c.setGrade({ warp: 0 }); },
};

// =================================================================== 3. the hall that does not end; the escalator
const hall = { rep: null, signs: [], nj: LOW ? 3 : 4, x: 0, capZ: 0, K: Infinity, J: -99, escZ: 0 };
const E = { cum: [], pts: [], len: 0, v: 1.12, off: 0, steps: null, gap: 0.42 };
let H = {};
const cellZ = (cj) => hall.capZ - 13 - 20 * cj;
function initHall() {
  if (!zones.hall) return;
  hall.rep = new Repeater(zones.hall, 0, hall.nj);
  for (let k = 0; k < 2 * hall.nj + 1; k++) {
    const recs = buildSigns(zones.hall);
    recs.forEach((r) => { r.base = r.g.position.clone(); });
    hall.signs.push(recs);
  }
  if (!zones.esc || !world.esc || !world.esc.path) return;
  const pts = [[0, 0], ...world.esc.path];
  E.pts = pts; E.cum = [0];
  for (let i = 1; i < pts.length; i++) E.cum.push(E.cum[i - 1] + Math.hypot(pts[i][0] - pts[i - 1][0], pts[i][1] - pts[i - 1][1]));
  E.len = E.cum[E.cum.length - 1];
  const geo = new THREE.BoxGeometry(1.08, 0.5, E.gap); geo.translate(0, -0.25, 0);
  const mat = patch(new THREE.MeshStandardMaterial({ color: 0x55585c, metalness: 0.9, roughness: 0.36, envMap: zones.esc.env, envMapIntensity: 1.2 }), zones.esc,
    { ibl: true, noBox: true, specOcc: 3, detail: [0.05, 0.2, 0.0004, 9] });
  E.steps = new THREE.InstancedMesh(geo, mat, Math.ceil(E.len / E.gap) + 1);
  E.steps.frustumCulled = false;
  zones.esc.group.add(E.steps);
}
function escAt(s) {
  s = clamp(s, 0, E.len);
  let i = 1;
  while (i < E.cum.length - 1 && E.cum[i] < s) i++;
  const a = E.pts[i - 1], b = E.pts[i], f = (s - E.cum[i - 1]) / Math.max(1e-6, E.cum[i] - E.cum[i - 1]);
  return [a[0] + (b[0] - a[0]) * f, a[1] + (b[1] - a[1]) * f, (b[1] - a[1]) / Math.max(1e-3, b[0] - a[0])];
}
const m4 = new THREE.Matrix4(), zero4 = new THREE.Matrix4().makeScale(0, 0, 0);
function stepsTick(dt) {
  if (!E.steps) return;
  E.off = (E.off + E.v * dt) % E.gap;
  for (let k = 0; k < E.steps.count; k++) {
    const s = k * E.gap + E.off;
    if (s < 0.3 || s > E.len - 0.25) { E.steps.setMatrixAt(k, zero4); continue; }
    const [y, z] = escAt(s);
    E.steps.setMatrixAt(k, m4.makeTranslation(0, z + 0.004, -y));
  }
  E.steps.instanceMatrix.needsUpdate = true;
}
function layoutHall(c, J) {
  hall.J = J;
  const n = hall.nj, J0 = Math.max(n, J), N = 2 * n + 1, list = [];
  for (let cj = J0 - n; cj <= J0 + n; cj++) {
    const vis = cj >= 0 && cj < hall.K;
    if (vis) list.push([hall.x, cellZ(cj)]);
    for (const r of hall.signs[((cj % N) + N) % N]) { r.g.visible = vis; r.g.position.set(r.base.x + hall.x, r.base.y, r.base.z + cellZ(cj)); }
  }
  hall.rep.place(list);
  c.colliders.length = 0;
  liftSolid(c);
  c.addColliders(zones.hall_cap.def.colliders, hall.x, hall.capZ);
  for (let cj = J - 1; cj <= J + 1; cj++) if (cj >= 0 && cj < hall.K) c.addColliders(zones.hall.def.colliders, hall.x, cellZ(cj));
  if (hall.K < Infinity) {
    c.addColliders(zones.esc.def.colliders, hall.x, hall.escZ);
    c.colliders.push([hall.x - 1.6, hall.escZ - 3.2, hall.x - 0.56, hall.escZ - 0.1], [hall.x + 0.56, hall.escZ - 3.2, hall.x + 1.6, hall.escZ - 0.1]);
  }
}
function placeEsc(c, K) {
  hall.K = K; hall.escZ = hall.capZ - 3 - 20 * K;
  zones.esc.group.position.set(hall.x, 0, hall.escZ);
  zones.esc.group.visible = true;
  layoutHall(c, hall.J);
}
stageDefs.hall = {
  zones: ['lift', 'hall_cap', 'hall', 'esc'],
  grade: { exposure: 1.0, fog: [0.47, 0.47, 0.43], density: 0.019, tint: [1.0, 0.99, 0.95], bloom: 0.6, grain: 0.06, sat: 0.88, warp: 0 },
  enter(c, o) {
    const p = c.player;
    if (!o.keep) intoCar(p);
    setZoneLight('lift', 'hall_cap', 1);
    hall.x = lift.x; hall.capZ = lift.z - 1.65; hall.K = Infinity;
    zones.lift.group.position.set(lift.x, 0, lift.z);
    zones.hall_cap.group.position.set(hall.x, 0, hall.capZ);
    zones.esc.group.visible = false;
    lift.sleeve.visible = true; lift.u.uGlow.value = 0.25; lift.u.uBlur.value.set(0, 0); lift.u.uSideAmt.value = 0;
    lift.want = lift.open = 0;
    H = { t: 0, far: 0, ride: null };
    layoutHall(c, 0);
    if (o.escalator) { placeEsc(c, 5); p.x = hall.x; p.z = hall.escZ + 6; p.yaw = 0; H.far = 200; }
  },
  update(c, dt, t) {
    const p = c.player;
    H.t += dt;
    if (H.t > 0.8 && !H.opened) { H.opened = true; lift.want = 1; c.audio.ding(); c.audio.slide(); }
    liftTick(c, dt);
    const north = hall.capZ - p.z;
    H.far = Math.max(H.far, north);
    if (!H.ride) {
      const J = Math.floor((north - 3) / 20);
      if (J !== hall.J) layoutHall(c, J);
      if (north > 1.5) c.sayOnce('hall1', 'the doors open on a part of the mall you have never seen.', 5);
      if (north > 30) c.sayOnce('hall2', 'a hundred storefronts. more. you cannot see the end of the hall.', 6);
      if (north > 85) c.sayOnce('hall3', 'every gate is down. every light is on.', 5);
      if (H.far > 128 && hall.K === Infinity) placeEsc(c, Math.max(hall.J, 0) + 5);
      if (hall.K < Infinity) {
        const ly = hall.escZ - p.z;
        if (ly > -45) c.sayOnce('esc0', 'an escalator.', 3.5);
        if (ly > 0.45 && Math.abs(p.x - hall.x) < 0.6) { H.ride = { s: ly }; c.S.lockMove = true; c.audio.rumble(0.25); }
      }
    } else {
      const r = H.ride, fwd = (c.keys.KeyW || c.keys.ArrowUp || c.input.mz < -0.3) ? 1 : 0;
      r.s += (E.v + fwd * 1.0) * dt;
      if (!fwd) { let rel = (((r.s - E.off) % E.gap) + E.gap) % E.gap; if (rel > E.gap / 2) rel -= E.gap; r.s -= rel * Math.min(1, dt * 5); }
      const [y, z, sl] = escAt(r.s), f = r.s / E.len;
      p.x += (hall.x - p.x) * Math.min(1, dt * 3); p.z = hall.escZ - y; p.y = z;
      const lim = -0.55 + 0.6 * smooth(0.5, 2.2, sl);
      if (p.pitch < lim) { p.pitch += (lim - p.pitch) * Math.min(1, dt * 9); if (sl > 1.2) c.sayOnce('down', 'you do not look down.', 4); }
      c.cam.shake = 0.12;
      c.sync();
      if (f > 0.16) c.sayOnce('esc1', 'it is taking a very long time.', 4.5);
      if (f > 0.42) c.sayOnce('esc2', 'it is getting steeper.', 4);
      if (f > 0.66) c.sayOnce('esc3', 'steeper.', 3);
      c.setGrade({ density: 0.019 + 0.02 * f, exposure: 1.0 + 0.5 * smooth(0.8, 1.0, f) });
      if (r.s > E.len - 1.4 && !r.out) {
        r.out = true;
        c.fade(1, '#fff', 1200);
        c.wait(1300).then(() => { if (c.S.stage === 'hall') c.goStage('upper'); });
      }
    }
    stepsTick(dt);
    c.audio.mix({ indoor: H.ride ? 0.5 : 0.9, muzak: H.ride ? 0.12 : 0.32, tones: H.ride ? 0.45 : 0.25, hum: 0.3, air: 0.25, radio: 0 });
  },
  exit(c) { c.audio.rumble(0); if (lift.sleeve) lift.sleeve.visible = false; },
};

// =================================================================== 4. the upper level
const UPPER = ['up_lobby', 'cinema', 'dept', 'breakroom', 'staffhall'];
let U = {};
const bath = { rep: null, ax: -34.6, az: uz(47.5), y: 14, ci: 1e9, cj: 1e9, pool: [], live: [], tried: new Set(), tries: 0, exit: null, half: false, base: 0,
  ni: LOW ? 3 : 4, nj: LOW ? 2 : 3, px: 9, pz: 5.6, A: 1.1, x0: -3.3, w: 1.3, n: 6 };
let movie = [];
function initUpper() {
  const u = world.upper;
  if (!u) return;
  bath.y = u.floor;
  movie = dyn.emit.movie || [];
  if (u.dept) doors.back = makeDoor('dept_back_door', 'dept', u.dept.back.hinge[0], u.floor, u.dept.back.hinge[1], 0, 1.5);
  if (u.hall) { const d = u.hall.bath_door; doors.bath = makeDoor('bath_door', 'staffhall', d.p[0], u.floor, d.p[2] + d.w / 2, Math.PI / 2, 1.45); }
}
function staffTick(c, dt, t, inside) {
  const p = c.player, d = world.upper.dept, eZ = d.entrance[2], depth = eZ - p.z;
  const staff = folk('dept', (q) => q.k === 'staff').sort((a, b) => a.def.p[0] - b.def.p[0]);
  if (!staff.length) return;
  let nd = 1e9;
  const fx = -Math.sin(p.yaw), fz = -Math.cos(p.yaw);
  staff.forEach((s, k) => {
    const ds = dist(s.x, s.z, p.x, p.z);
    s.look = ds < 18 ? 1 : 0;
    nd = Math.min(nd, ds);
    const seg = 10 / staff.length, x0 = -5 + k * seg;
    if (U.block && inside) {
      const tx = depth < 9 ? clamp(p.x, x0 + 0.32, x0 + seg - 0.32) : x0 + seg / 2, tz = eZ - 1.0;
      if (!s.posted) {      // they are never seen getting there
        const seen = ((s.x - p.x) * fx + (s.z - p.z) * fz) / (ds || 1) > 0.25, seenThere = ((tx - p.x) * fx + (tz - p.z) * fz) / (dist(tx, tz, p.x, p.z) || 1) > 0.25;
        if (!seen && !seenThere && dist(tx, tz, p.x, p.z) > 5) { s.x = tx; s.z = tz; s.posted = true; }
        else face(s, p.x, p.z, dt, 3);
      } else if (walkTo(s, tx, tz, dt, 3.4)) face(s, p.x, p.z, dt, 5);
    } else face(s, p.x, p.z, dt, 2.5);
  });
  if (inside && nd < 4.6 && t > (U.askAt || 0)) {
    U.askAt = t + 5.4; U.asks = (U.asks || 0) + 1;
    c.voice('\u201chow is your day going?\u201d', 2.8); c.audio.murmur(5);
    if (U.asks === 1) c.say('the staff see you.', 4);
  }
  if (inside && !U.block && ((U.asks >= 2 && depth > 7) || depth > 21)) U.block = true;
  if (U.block && staff.every((s) => s.posted)) { if (c.sayOnce('block', 'they are standing between you and the way you came in.', 5.5)) c.say('there is a door at the back.', 4.5); }
}
stageDefs.upper = {
  zones: [...UPPER, 'sea', 'beach'], solid: UPPER, sky: true, mirror: 'sea', mirrorHide: UPPER,
  grade: { exposure: 2.0, fog: [0.62, 0.70, 0.74], density: 0.0011, tint: [1.0, 1.0, 0.98], bloom: 0.5, grain: 0.055, sat: 0.9, warp: 0 },
  enter(c, o) {
    const u = world.upper, p = c.player, sp = u.spawn;
    Object.assign(p, { x: sp[0], y: u.floor, z: sp[2], yaw: sp[3], pitch: 0 });
    U = { t: 0, region: '', film: 0, frame: 0 };
    bath.base = c.colliders.length; bath.half = true; bath.ci = bath.cj = 1e9;
    show('bath', false);
    doors.back.open = doors.back.want = 0; doors.bath.open = doors.bath.want = 0;
    folk('breakroom').forEach((q) => { q.look = 0; play(q, 'sit', 0); });
    folk('dept', (q) => q.k === 'staff').forEach((s) => { s.posted = false; s.x = s.def.p[0]; s.z = s.def.p[1]; });
    if (o.at === 'hall') { p.x = 2; p.z = uz(47.5); p.yaw = Math.PI / 2; }
    if (o.at === 'dept') { p.x = 0; p.z = uz(20); p.yaw = 0; }
    c.fade(1, '#fff', 0); c.fade(0, '#fff', 2600);
    c.say('at the top, you do not know where anything is.', 5);
  },
  update(c, dt, t) {
    const u = world.upper, p = c.player;
    U.t += dt;
    const region = c.inRect(u.cinema, p.x, p.z) ? 'cinema' : c.inRect(u.dept.rect, p.x, p.z) ? 'dept' : c.inRect(u.breakroom.rect, p.x, p.z, 0.2) ? 'break'
      : c.inRect(u.hall.rect, p.x, p.z, 0.3) ? 'hall' : p.x < u.hall.rect[0] ? 'bath' : 'lobby';
    if (region !== U.region) {
      U.region = region;
      // eyes get used to each room: the dark-carpeted ones are exposed up, and the windows burn out
      c.setGrade(region === 'cinema' ? { exposure: 2.3, bloom: 0.8, sat: 0.8, grain: 0.08 } : region === 'hall' || region === 'bath' ? { exposure: 2.3, bloom: 0.5, sat: 0.75, grain: 0.07 }
        : region === 'dept' ? { exposure: 2.5, bloom: 0.45, sat: 0.9, grain: 0.055 } : region === 'break' ? { exposure: 1.5, bloom: 0.5, sat: 0.9, grain: 0.055 }
          : { exposure: 2.0, bloom: 0.5, sat: 0.9, grain: 0.055 });
    }
    c.audio.mix(region === 'cinema' ? { indoor: 0.25, muzak: 0, ocean: 0, tones: 0.55, hum: 0, air: 0.15, radio: 0, clock: 0 }
      : region === 'dept' ? { indoor: 0.9, muzak: 0.25, ocean: 0, tones: 0.2, hum: 0.2, air: 0.2, radio: 0.3, clock: 0 }
      : region === 'break' ? { indoor: 0.4, muzak: 0, ocean: 0, tones: 0.35, hum: 0.6, air: 0.1, radio: 0.12, clock: 0.6 }
      : region === 'hall' || region === 'bath' ? { indoor: 0.3, muzak: 0, ocean: 0, tones: 0.45, hum: 0.8, air: 0.45, radio: 0, clock: 0 }
      : { indoor: 0.7, muzak: 0.3, ocean: 0.14, tones: 0.2, hum: 0.1, air: 0.25, radio: 0, clock: 0 });

    // the wall of windows
    if (region === 'lobby' && c.inRect(u.windows, p.x, p.z, 1.5)) {
      if (c.sayOnce('sea1', 'a wall of windows. behind the mall there is an ocean.', 5.5)) { c.say('there is no door to it.', 4); c.say('the wave is as tall as a skyscraper. it does not move.', 6); }
    }
    // the cinema: one film
    if (movie.length) {
      U.film += dt;
      const mem = c.memories;
      if (mem.length && (U.film > 2.7 || !movie[0].map)) {
        U.film = 0; U.frame = (U.frame + 1) % mem.length;
        for (const m of movie) { const had = !!m.map; m.map = mem[U.frame].texture; if (!had) m.needsUpdate = true; }
      }
      const fl = (mem.length ? 1.5 : 0.35) * (0.9 + 0.12 * Math.sin(t * 33) * Math.sin(t * 7.3)) * (U.film < 0.12 ? 0.25 : 1);
      for (const m of movie) m.color.setScalar(fl);
    }
    if (region === 'cinema') {
      if (c.sayOnce('cine1', 'the cinema is showing one film.', 4.5)) { c.say('it is everything you have seen, through your own eyes.', 6); c.say('you do not stay.', 4); }
    }
    // the department store
    const inside = region === 'dept';
    if (inside) c.sayOnce('dept1', 'a department store. the shoppers never see you.', 5);
    if (zones.dept) staffTick(c, dt, t, inside);
    let want = '', act = null;
    const bk = u.dept.back, bx = bk.hinge[0] + bk.w / 2, bz = bk.hinge[1];
    if (doors.back.want === 0 && inside && dist(p.x, p.z, bx, bz) < 2.0) { want = 'leave through the back'; act = () => { doors.back.want = 1; c.audio.swing(); }; }
    if (swingDoor(doors.back, dt) < 0.75) c.dynColliders.push([bk.hinge[0], bz - 0.1, bk.hinge[0] + bk.w, bz + 0.1]);
    // the break room
    if (region === 'break') {
      if (!U.stood) {
        U.stood = t;
        folk('breakroom').forEach((q) => { play(q, 'stand_up', 0.15); q.look = 1; });
        c.say('everyone at the table stands up.', 4);
      }
      if (t > U.stood + 1.3 && t > (U.outAt || 0)) { U.outAt = t + 3.2; c.voice(U.outs ? '\u201cget out.\u201d' : '\u201cGET OUT.\u201d', 2.2); U.outs = (U.outs || 0) + 1; c.audio.murmur(3); c.cam.shake = 0.5; }
      c.cam.shake *= 0.94;
    } else if (U.stood) { c.cam.shake = 0; folk('breakroom').forEach((q) => face(q, p.x, p.z, dt, 2)); }
    // the staff hallway
    if (region === 'hall') {
      c.sayOnce('staff1', 'a hallway that is not for you.', 4);
      if (p.x < -9 && !U.voice) { U.voice = true; c.audio.knock(); c.voice('\u201cyou shouldn\u2019t be here.\u201d', 3.4); c.say('a voice, through the wall.', 4); }
      if (p.x < -21) c.sayOnce('staff2', 'the hallway ends at a door.', 4);
      const bd = u.hall.bath_door;
      if (doors.bath.want === 0 && dist(p.x, p.z, bd.p[0], bd.p[2]) < 1.9) { want = 'open the door'; act = () => { doors.bath.want = 1; c.audio.swing(); show('bath', true); zones.bath.group.position.set(0, bath.y, 0); layoutBath(c, true); }; }
    }
    const bd = u.hall.bath_door;
    if (swingDoor(doors.bath, dt) < 0.75) c.dynColliders.push([bd.p[0] - 0.1, bd.p[2] - bd.w / 2, bd.p[0] + 0.1, bd.p[2] + bd.w / 2]);
    c.prompt(want, act);
    // through it: the toilets. once you are in and not looking back, the door is not there any more
    if (doors.bath.want) {
      layoutBath(c, false);
      if (p.x < bd.p[0] - 0.4) c.sayOnce('bath1', 'a bathroom.', 3);
      const back = (bd.p[0] - p.x) * -Math.sin(p.yaw) + (bd.p[2] - p.z) * -Math.cos(p.yaw);
      if (p.x < bd.p[0] - 5.5 && back < 0) { c.goStage('bath', { keep: true }); }
    }
  },
};

// =================================================================== 5. the toilets
const bx = (ci) => bath.ax + bath.px * ci, bz = (cj) => bath.az - bath.pz * cj;
const hash3 = (a, b, k) => { let h = (Math.imul(a, 374761393) + Math.imul(b, 668265263) + Math.imul(k, 2246822519)) | 0; h = Math.imul(h ^ (h >>> 13), 1274126177); return ((h ^ (h >>> 16)) >>> 0) / 4294967296; };
function initBath() {
  if (!zones.bath) return;
  const b = world.bath || {};
  if (b.period) { bath.px = b.period[0]; bath.pz = b.period[1]; bath.A = b.aisle; bath.x0 = b.x0; bath.w = b.w; bath.n = b.n; }
  bath.rep = new Repeater(zones.bath, bath.ni, bath.nj);
  const src = extras.stall_door;
  if (src) adopt(src, 'bath');
  for (let k = 0; k < 44; k++) {
    const g = new THREE.Group();
    if (src) g.add(k ? src.clone() : src);
    g.visible = false;
    zones.bath.group.add(g);
    bath.pool.push({ g, key: '', x: 0, z: 0, open: 0 });
  }
}
function layoutBath(c, force) {
  const p = c.player;
  const ci = Math.round((p.x - bath.ax) / bath.px), cj = Math.round((bath.az - p.z) / bath.pz);
  if (!force && ci === bath.ci && cj === bath.cj) return;
  bath.ci = ci; bath.cj = cj;
  const list = [];
  for (let i = ci - bath.ni; i <= ci + bath.ni; i++) for (let j = cj - bath.nj; j <= cj + bath.nj; j++) if (!(bath.half && i > 0)) list.push([bx(i), bz(j)]);
  bath.rep.place(list);
  c.colliders.length = bath.base;
  for (let i = ci - 1; i <= ci + 1; i++) for (let j = cj - 1; j <= cj + 1; j++) if (!(bath.half && i > 0)) c.addColliders(zones.bath.def.colliders, bx(i), bz(j));
  // a few of the stalls have doors
  let n = 0;
  bath.live.length = 0;
  for (let i = ci - 3; i <= ci + 3; i++) for (let j = cj - 2; j <= cj + 2; j++) {
    if (bath.half && i > 0) continue;
    for (let k = 0; k < bath.n; k++) {
      if (hash3(i, j, k) > 0.12 || n >= bath.pool.length) continue;
      const d = bath.pool[n++];
      d.key = i + ',' + j + ',' + k;
      d.x = bx(i) + bath.x0 + k * bath.w + 0.3; d.z = bz(j) - bath.A;
      d.g.position.set(d.x, 0.2, d.z); d.g.visible = true;
      d.open = bath.exit === d.key ? 1 : 0; d.g.rotation.y = -1.45 * d.open;
      bath.live.push(d);
    }
  }
  for (; n < bath.pool.length; n++) bath.pool[n].g.visible = false;
}
let B = {};
stageDefs.bath = {
  zones: ['bath'],
  grade: { exposure: 2.6, fog: [0.10, 0.12, 0.10], density: 0.045, tint: [0.93, 1.0, 0.92], bloom: 0.45, grain: 0.085, sat: 0.7, warp: 0.04 },
  enter(c, o) {
    const p = c.player;
    p.y = bath.y;
    if (!o.keep) { p.x = bath.ax - 1; p.z = bath.az; p.yaw = Math.PI / 2; p.pitch = 0; }
    zones.bath.group.position.set(0, bath.y, 0);
    bath.half = false; bath.base = 0; bath.exit = null; bath.tries = 0; bath.tried.clear();
    B = { t: 0, portal: null, turned: false, yaw0: p.yaw, walked: 0 };
    layoutBath(c, true);
  },
  update(c, dt, t, moved) {
    const p = c.player;
    B.t += dt; B.walked += moved;
    layoutBath(c, false);
    if (!B.turned && Math.abs(Math.atan2(Math.sin(p.yaw - B.yaw0), Math.cos(p.yaw - B.yaw0))) > 1.9) { B.turned = true; c.say('you turn around. the door you came in by is gone.', 5.5); }
    if (B.walked > 9) c.sayOnce('bath2', 'stalls with no doors. hundreds of them. none of the toilets work.', 6);
    if (B.walked > 34) c.sayOnce('bath3', 'a few of the stalls do have doors.', 5);
    if (B.walked > 90 && !bath.exit) c.sayOnce('bath4', 'one of them must open.', 4);
    let want = '', act = null;
    for (const d of bath.live) {
      const isExit = bath.exit === d.key;
      if (isExit) { d.open = Math.min(1, d.open + dt * 1.4); d.g.rotation.y = -1.45 * d.open * d.open * (3 - 2 * d.open); }
      if (!isExit || d.open < 0.6) { if (Math.abs(d.x - p.x) < 6 && Math.abs(d.z - p.z) < 6) c.dynColliders.push([d.x, d.z - 0.05, d.x + 0.7, d.z + 0.05]); }
      if (!bath.exit && p.z > d.z && dist(p.x, p.z, d.x + 0.35, d.z + 0.5) < 1.1) {
        want = bath.tried.has(d.key) ? '' : 'try the door';
        act = () => {
          bath.tried.add(d.key); bath.tries++;
          if (bath.tries < 2) { c.audio.knock(); c.say('locked.', 2.5); return; }
          bath.exit = d.key; c.audio.swing();
          const h = world.hosp, X = d.x + 0.35, Z = d.z;
          for (const n of ['hosp', 'airport']) zones[n].group.position.set(X - h.entry[0], bath.y, Z - h.entry[2]);
          doors.hosp.open = doors.hosp.want = 1; swingDoor(doors.hosp, 0);
          setPortal(['hosp', 'airport'], { pos: new THREE.Vector3(X, bath.y + 0.975, Z), yaw: 0, w: 0.7, h: 1.95 });
          B.portal = { x: X, z: Z };
          c.say('this one opens. behind it is a hospital hallway.', 5.5);
        };
      }
    }
    c.prompt(want, act);
    if (B.portal && p.z < B.portal.z + 0.09 && Math.abs(p.x - B.portal.x) < 0.4) {
      const off = zones.hosp.group.position.clone();
      clearPortal();
      for (const n of ['hosp', 'airport']) zones[n].group.position.set(0, 0, 0);
      p.x -= off.x; p.z -= off.z;
      c.goStage('hosp', { keep: true });
      return;
    }
    // the lights are not well
    const fl = 0.86 + 0.14 * Math.sin(t * 50) * (Math.sin(t * 2.3) > 0.6 ? 1 : 0);
    for (const m of dyn.emit.light_dim || []) m.color.copy(m.userData.base).multiplyScalar(fl * (Math.sin(t * 0.9) > 0.92 ? 0.3 : 1));
    c.audio.mix({ indoor: 0.3, muzak: 0, ocean: 0, tones: 0.55, hum: 0.75, air: 0.2, radio: 0, clock: 0 });
  },
  exit() {
    clearPortal();
    for (const m of dyn.emit.light_dim || []) m.color.copy(m.userData.base);
  },
};

// =================================================================== 6. a hospital hallway; an airport
let HP = {};
function initHosp() {
  const h = world.hosp;
  if (!h || !zones.hosp) return;
  doors.hosp = makeDoor('hosp_door', 'hosp', h.door.hinge[0], 0, h.door.hinge[1], 0, 1.5);
  doors.day = makeDoor('day_door', 'airport', h.day_door.hinge[0], 0, h.day_door.hinge[1], 0, -1.35);
  const dark = new THREE.Mesh(new THREE.PlaneGeometry(1.6, 2.4), new THREE.MeshBasicMaterial({ color: 0x020303, fog: false }));
  dark.position.set(h.entry[0], 1.2, h.entry[2] + 0.55); dark.rotation.y = Math.PI;
  zones.hosp.group.add(dark);
}
stageDefs.hosp = {
  zones: ['hosp', 'airport'],
  grade: { exposure: 1.0, fog: [0.55, 0.60, 0.57], density: 0.014, tint: [0.95, 1.0, 0.98], bloom: 0.6, grain: 0.06, sat: 0.8, warp: 0 },
  enter(c, o) {
    const h = world.hosp, p = c.player;
    p.y = 0;
    if (!o.keep) { p.x = h.entry[0]; p.z = h.entry[2] - 1.0; p.yaw = 0; p.pitch = 0; }
    for (const n of ['hosp', 'airport']) zones[n].group.position.set(0, 0, 0);
    HP = { t: 0, shut: false, opening: 0, flap: 0, pa: 14 };
    doors.hosp.open = doors.hosp.want = 1; doors.day.open = doors.day.want = 0;
    if (o.at === 'airport') { p.z = h.airport[3] - 3; HP.shut = true; doors.hosp.open = doors.hosp.want = 0; }
  },
  update(c, dt, t) {
    const h = world.hosp, p = c.player, ly = h.entry[2] - p.z;
    HP.t += dt;
    if (!HP.shut && ly > 1.4) { HP.shut = true; doors.hosp.want = 0; c.audio.swing(); c.wait(380).then(() => c.audio.thud()); }
    const o = swingDoor(doors.hosp, dt, 3.2);
    if (HP.shut && o < 0.6) c.dynColliders.push([h.entry[0] - 0.6, h.entry[2] - 0.12, h.entry[0] + 0.6, h.entry[2] + 0.12]);
    else c.dynColliders.push([h.entry[0] - 0.8, h.entry[2] + 0.3, h.entry[0] + 0.8, h.entry[2] + 0.5]);
    if (ly > 2.2) c.sayOnce('hosp1', 'a hospital hallway. the door shuts behind you.', 5);
    const f0 = h.entry[2] - h.flare[0], f1 = h.entry[2] - h.flare[1], k = smooth(f0, f1, ly);
    if (ly > f0 + 4) c.sayOnce('hosp2', 'the hallway is getting wider.', 4);
    const inAir = c.inRect(h.airport, p.x, p.z);
    if (inAir) { if (c.sayOnce('air1', 'it is an airport.', 3.5)) { c.say('you have a flight to catch.', 4); c.say('you cannot find your gate.', 4.5); } }
    c.setGrade({ density: 0.014 - 0.009 * k, exposure: 1.0 + 0.08 * k, sat: 0.8 + 0.08 * k });
    if (inAir) {
      HP.flap -= dt; HP.pa -= dt;
      if (HP.flap < 0) { HP.flap = 5 + Math.random() * 6; c.audio.flap(5 + Math.floor(Math.random() * 6)); }
      if (HP.pa < 0 && !HP.opening) { HP.pa = 24; c.audio.bell(); c.voice(HP.pas ? '\u201cthis is the last call for your flight.\u201d' : '\u201cyour flight is boarding. the gate has changed.\u201d', 4); HP.pas = 1; }
    }
    // the door at the far end
    const dd = h.day_door, far = dist(p.x, p.z, dd.p[0], dd.p[2]);
    let want = '', act = null;
    if (inAir && far < 16) c.sayOnce('day1', 'a door. there is daylight all around its edges.', 5);
    if (!HP.opening && far < 2.0) { want = 'open the door'; act = () => { HP.opening = 0.001; doors.day.want = 1; c.audio.swing(); }; }
    c.prompt(want, act);
    swingDoor(doors.day, dt, 0.9);
    if (!HP.opening) c.dynColliders.push([dd.hinge[0] - 0.1, dd.hinge[1] - 0.08, dd.hinge[0] + dd.w + 0.1, dd.hinge[1] + 0.08]);
    else {
      HP.opening += dt;
      c.setGrade({ exposure: 1.1 + HP.opening * 1.6, bloom: 0.6 + HP.opening });
      if (HP.opening > 0.9 && !HP.out) { HP.out = true; c.fade(1, '#fff', 1100); c.wait(1250).then(() => { if (c.S.stage === 'hosp') c.goStage('beach'); }); }
    }
    c.audio.mix(inAir ? { indoor: 0.8, muzak: 0.18, ocean: 0, tones: 0.2, hum: 0.15, air: 0.5, radio: 0, clock: 0 } : { indoor: 0.3, muzak: 0, ocean: 0, tones: 0.35, hum: 0.5, air: 0.35, radio: 0, clock: 0.35 });
  },
};

// =================================================================== 7. the beach; the trolley
const tro = { state: 'away', path: null, s: 0, v: 0, x: 0, z: 0, yaw: 0, stop: null };
const coaster = { cars: null, cum: [], len: 0, u: 0 };
let BE = {};
function polyline(pts) {
  const cum = [0];
  for (let i = 1; i < pts.length; i++) cum.push(cum[i - 1] + Math.hypot(pts[i][0] - pts[i - 1][0], pts[i][1] - pts[i - 1][1]));
  return { pts, cum, len: cum[cum.length - 1] };
}
function along(pl, s) {
  s = clamp(s, 0, pl.len);
  let i = 1;
  while (i < pl.cum.length - 1 && pl.cum[i] < s) i++;
  const a = pl.pts[i - 1], b = pl.pts[i], f = (s - pl.cum[i - 1]) / Math.max(1e-6, pl.cum[i] - pl.cum[i - 1]);
  return [a[0] + (b[0] - a[0]) * f, a[1] + (b[1] - a[1]) * f, Math.atan2(-(b[1] - a[1]), b[0] - a[0])];
}
function initShore() {
  const sh = world.shore;
  if (!sh || !zones.beach) return;
  if (sh.coaster) {
    const pts = sh.coaster.pts, cum = [0];
    for (let i = 1; i <= pts.length; i++) { const a = pts[i - 1], b = pts[i % pts.length]; cum.push(cum[i - 1] + Math.hypot(b[0] - a[0], b[1] - a[1], b[2] - a[2])); }
    coaster.cum = cum; coaster.len = cum[cum.length - 1];
    const geo = new THREE.BoxGeometry(1.9, 0.8, 1.1); geo.translate(0, 0.55, 0);
    const paint = patch(new THREE.MeshStandardMaterial({ color: 0x9a1f1a, roughness: 0.45, metalness: 0.1, envMap: zones.beach.env }), zones.beach,
      { ibl: true, noBox: true, sunlit: true, rim: 0.2, detail: [0.08, 0.12, 0.0005, 6] });
    coaster.cars = new THREE.InstancedMesh(geo, paint, 10);
    coaster.cars.frustumCulled = false;
    coaster.cars.layers.enable(2);
    zones.beach.group.add(coaster.cars);
  }
}
const q1 = new THREE.Quaternion(), v1 = new THREE.Vector3(), v2 = new THREE.Vector3(), X1 = new THREE.Vector3(1, 0, 0), one = new THREE.Vector3(1, 1, 1);
function coasterTick(dt) {
  if (!coaster.cars) return;
  const pts = world.shore.coaster.pts, n = pts.length;
  const at = (s, out) => {
    s = ((s % coaster.len) + coaster.len) % coaster.len;
    let i = 1; while (i < n && coaster.cum[i] < s) i++;
    const a = pts[i - 1], b = pts[i % n], f = (s - coaster.cum[i - 1]) / Math.max(1e-6, coaster.cum[i] - coaster.cum[i - 1]);
    return out.set(a[0] + (b[0] - a[0]) * f, a[1] + (b[1] - a[1]) * f, a[2] + (b[2] - a[2]) * f);
  };
  at(coaster.u, v1);
  coaster.u += (7 + Math.max(0, 24 - v1.y) * 0.75) * dt;
  for (let k = 0; k < 10; k++) {
    const s = coaster.u - (k % 5) * 2.2 + (k >= 5 ? coaster.len * 0.5 : 0);
    at(s, v1); at(s + 0.6, v2);
    q1.setFromUnitVectors(X1, v2.sub(v1).normalize());
    coaster.cars.setMatrixAt(k, m4.compose(v1, q1, one));
  }
  coaster.cars.instanceMatrix.needsUpdate = true;
}
function troPlace(c) {
  const g = zones.trolley.group;
  g.position.set(tro.x, 0, tro.z); g.rotation.y = tro.yaw;
}
function troRun(dt, vmax, acc = 2.2) {
  const left = tro.path.len - tro.s;
  const want = Math.min(vmax, Math.sqrt(2 * acc * Math.max(0, left)) + 0.15);
  tro.v += clamp(want - tro.v, -acc * 2 * dt, acc * dt);
  tro.s = Math.min(tro.path.len, tro.s + tro.v * dt);
  const [x, z, yaw] = along(tro.path, tro.s);
  let dy = yaw - tro.yaw; dy = Math.atan2(Math.sin(dy), Math.cos(dy));
  const turn = dy * Math.min(1, dt * 1.6);
  tro.x = x; tro.z = z; tro.yaw += turn;
  return [left < 0.05, turn];
}
const seatWorld = (sx, sz) => [tro.x + sx * Math.cos(tro.yaw) + sz * Math.sin(tro.yaw), tro.z - sx * Math.sin(tro.yaw) + sz * Math.cos(tro.yaw)];
function trolleyTick(c, dt, t) {
  const p = c.player, sh = world.shore, T = zones.trolley.def.trolley, route = sh.route;
  const riders = folk('trolley', (q) => q.k === 'applaud');
  let want = '', act = null;
  if (tro.state === 'away') {
    show('trolley', false);
    const seen = (BE.park ? 1 : 0) + (BE.hotel ? 1 : 0) + (BE.water ? 1 : 0);
    if ((seen >= 2 && BE.water && BE.t > 40) || BE.t > 150 || BE.now) {
      const sx = clamp(p.x, route[2][0], route[4][0] - 8);
      tro.path = polyline([route[0], [sx, route[0][1]]]); tro.s = 0; tro.v = 9; tro.yaw = 0;
      tro.stop = [sx, route[0][1]]; tro.state = 'arriving';
      show('trolley', true);
      riders.forEach((q) => play(q, 'sit', 0));
      c.audio.bell();
      c.say('a bell. a trolley is coming down the beach.', 5);
    }
  } else if (tro.state === 'arriving') {
    const [done] = troRun(dt, 9);
    if (done) {
      tro.state = 'stopped'; tro.v = 0; BE.stopT = t;
      riders.forEach((q) => { play(q, 'applaud', 0.3); q.look = 1; });
      c.audio.applause(1);
      c.say('it pulls up. everyone on board is applauding you.', 5.5);
    }
  } else if (tro.state === 'stopped') {
    if (t > (BE.clap || 0)) { BE.clap = t + 3.4; c.audio.applause(0.6); }
    if (t > BE.stopT + 3 && !BE.offer) { BE.offer = true; c.voice('\u201ci can take you anywhere you want to go.\u201d', 4.5); }
    for (const col of zones.trolley.def.colliders) c.dynColliders.push([col[0] + tro.x, col[1] + tro.z, col[2] + tro.x, col[3] + tro.z]);
    if (dist(p.x, p.z, tro.x, tro.z + T.wide / 2 + 0.7) < 2.4) { want = 'get on'; act = () => { tro.state = 'boarding'; BE.board = 0; BE.from = [p.x, p.y, p.z]; c.S.lockMove = true; }; }
  } else if (tro.state === 'boarding') {
    BE.board += dt / 1.1;
    const k = smooth(0, 1, BE.board), [sx, sz] = seatWorld(T.seat[0], -T.seat[1]);
    p.x = BE.from[0] + (sx - BE.from[0]) * k; p.z = BE.from[2] + (sz - BE.from[2]) * k; p.y = T.deck * k;
    c.cam.lift = -0.42 * k;
    c.sync();
    if (BE.board >= 1) {
      tro.state = 'riding'; BE.rideT = 0;
      const rest = route.filter((r, i) => i >= 4 || r[0] > tro.x + 6);
      tro.path = polyline([[tro.x, tro.z], ...rest.filter((r) => r[0] > tro.x + 2 || r[1] < tro.z - 1)]); tro.s = 0; tro.v = 0;
      c.audio.bell();
      riders.forEach((q) => { q.look = 0; play(q, 'sit', 0.6); });
    }
  } else if (tro.state === 'riding') {
    BE.rideT += dt;
    const [done, turn] = troRun(dt, 6.2, 1.2);
    const [sx, sz] = seatWorld(T.seat[0], -T.seat[1]);
    p.x = sx; p.z = sz; p.y = T.deck; p.yaw += turn;
    c.cam.lift = -0.42; c.cam.shake = 0.1 * tro.v / 6;
    c.sync();
    const f = tro.s / tro.path.len;
    if (BE.rideT > 2.5) c.sayOnce('ride1', 'it drives down the beach, and around the building.', 5.5);
    if (f > 0.35 && !BE.fine1) { BE.fine1 = true; c.voice('\u201cyou\u2019re fine.\u201d', 3.2); }
    if (f > 0.7 && !BE.fine2) { BE.fine2 = true; c.voice('\u201cyou\u2019re going to be fine.\u201d', 3.6); }
    if (done) {
      tro.state = 'school'; BE.schoolT = t; c.cam.shake = 0;
      c.voice('\u201cthis is your stop.\u201d', 3.5);
      c.say('it stops at a door you have not tried.', 5);
    }
  } else if (tro.state === 'school') {
    if (!BE.off && t > BE.schoolT + 1.6) {
      BE.off = 0.001; BE.from = [p.x, p.y, p.z];
    }
    if (BE.off && BE.off < 1) {
      BE.off = Math.min(1, BE.off + dt / 1.2);
      const k = smooth(0, 1, BE.off), tx = tro.x - 2.3, tz = tro.z;
      p.x = BE.from[0] + (tx - BE.from[0]) * k; p.z = BE.from[2] + (tz - BE.from[2]) * k; p.y = BE.from[1] * (1 - k);
      c.cam.lift = -0.42 * (1 - k);
      c.sync();
      if (BE.off >= 1) { c.S.lockMove = false; c.say('a school. the doors are open.', 5); BE.leaveT = t + 5; tro.path = polyline([[tro.x, tro.z], [tro.x, tro.z - 60]]); tro.s = 0; tro.v = 0; }
    }
    if (BE.off >= 1 && t > BE.leaveT) { const [done] = troRun(dt, 7, 1.0); if (done) { tro.state = 'gone'; show('trolley', false); } }
  }
  if (tro.state !== 'away' && tro.state !== 'gone') troPlace(c);
  return [want, act];
}
function shoreAmbient(c, dt, t) {
  coasterTick(dt);
  for (const m of dyn.emit.hotel_top || []) m.color.copy(m.userData.base).multiplyScalar(0.75 + 0.35 * Math.sin(t * 8.2) * Math.sin(t * 1.3)).offsetHSL(0.03 * Math.sin(t * 0.7), 0, 0);
  if (dyn.ocean && dyn.ocean.normalMap) dyn.ocean.normalMap.offset.set(t * 0.004, t * 0.007);
}
stageDefs.beach = {
  zones: ['sea', 'beach', 'trolley', 'school', 'classroom'], sky: true, surface: 'sand', shadows: true, mirror: 'sea', mirrorHide: ['school', 'classroom'],
  skyGain: 1.9,
  grade: { exposure: 0.42, fog: [1.18, 1.33, 1.41], density: 0.0011, tint: [1.02, 1.0, 0.96], bloom: 0.7, grain: 0.05, sat: 0.97, warp: 0 },
  enter(c, o) {
    const sh = world.shore, p = c.player;
    Object.assign(p, { x: sh.spawn[0], y: 0, z: sh.spawn[2], yaw: sh.spawn[3], pitch: 0 });
    BE = { t: 0, now: !!o.trolley };
    tro.state = 'away';
    show('trolley', false);
    c.fade(1, '#fff', 0); c.fade(0, '#fff', 3000);
    c.say('the beach.', 3.5);
  },
  update(c, dt, t) {
    const sh = world.shore, p = c.player;
    BE.t += dt;
    const dPark = Math.max(0, sh.park[0] - 50 - p.x), dHotel = Math.max(0, p.x - (sh.hotel[0] + 12));
    if (dPark < 22 && !BE.park) { BE.park = true; c.say('an amusement park, past the beach. the rides are running.', 5.5); c.say('nobody is at the controls. pieces of the track are missing.', 6); }
    if (dHotel < 22 && !BE.hotel) { BE.hotel = true; c.say('a hotel on the shore. there is a party on the top floor.', 5.5); c.say('you can hear it. you cannot see anyone.', 5); }
    if (p.z > sh.water - 6 && !BE.water) { BE.water = true; c.say('there is nowhere left to go but the water.', 5.5); }
    if (BE.t > 9) c.sayOnce('beach2', 'the door you came out of has no handle on this side.', 5);
    // the sand goes on down under the water, and so do you, as far as you can
    const onRoad0 = tro.state === 'riding' || tro.state === 'school' || tro.state === 'boarding';
    if (!onRoad0) {
      const sea = sh.sea, s = sea ? Math.max(0, p.z - sea.z0) : 0;
      p.y = sea ? -(sea.a * s + sea.b * s * s) : 0;
      p.speedK = s > 2 ? 0.55 : 1;
    }
    const [want, act] = trolleyTick(c, dt, t);
    c.prompt(want, act);
    shoreAmbient(c, dt, t);
    const onRoad = tro.state === 'riding' || tro.state === 'school';
    c.audio.mix({ indoor: 0, muzak: 0, ocean: onRoad ? 0.6 : 1, tones: 0.12, hum: 0, air: 0, radio: 0, clock: 0,
      arcade: clamp(1.1 - dPark / 70, 0, 1) * 0.9, party: clamp(1.1 - dHotel / 60, 0, 1) });
    // the school door, round the side of the building
    const sd = sh.school_door;
    if (tro.state !== 'riding' && p.x < sd[0] - 0.25 && Math.abs(p.z - sd[2]) < 1.3 && p.z < sh.spawn[2] - 20) c.goStage('school', { keep: true });
  },
};

// =================================================================== 8. the school
let SC = {};
stageDefs.school = {
  zones: ['sea', 'beach', 'trolley', 'school', 'classroom'], sky: true, shadows: true, skyGain: 1.9,
  grade: { exposure: 1.05, fog: [0.62, 0.66, 0.62], density: 0.004, tint: [1.03, 1.0, 0.93], bloom: 0.75, grain: 0.07, sat: 0.82, warp: 0 },
  enter(c, o) {
    const sh = world.shore, s = world.school, p = c.player;
    if (!o.keep) { Object.assign(p, { x: sh.school_door[0] - 1.2, z: sh.school_door[2], yaw: Math.PI / 2, pitch: 0 }); show('trolley', false); }
    else show('trolley', tro.state !== 'gone' && tro.state !== 'away');
    p.y = s.floor;
    SC = { t: 0 };
    c.say('inside, it is your elementary school.', 5.5);
  },
  update(c, dt, t) {
    const s = world.school, p = c.player;
    SC.t += dt;
    if (tro.state === 'school') trolleyTick(c, dt, t);
    shoreAmbient(c, dt, t);
    if (SC.t > 7) c.sayOnce('sch2', 'you know which coat hook was yours.', 5);
    const inClass = c.inRect(s.class, p.x, p.z);
    if (inClass) c.sayOnce('sch3', 'your classroom. your desk is where you left it.', 5.5);
    const d = dist(p.x, p.z, s.desk[0], s.desk[2]);
    if (inClass && d < 1.5 && !SC.end) {
      SC.end = 0.001; c.S.lockMove = true; c.clearMessages();
      c.say('this was never a dream.', 4.2);
      c.say('it is a memory.', 5);
    }
    if (SC.end) {
      SC.end += dt;
      c.setGrade({ exposure: 1.05 + SC.end * 0.22, bloom: 0.75 + SC.end * 0.12, sat: Math.max(0.3, 0.82 - SC.end * 0.05) });
      if (SC.end > 7.5 && !SC.out) { SC.out = true; c.fade(1, '#fff', 3200); c.wait(3400).then(() => c.endDream()); }
    }
    c.audio.mix({ indoor: 0.15, muzak: 0, ocean: inClass ? 0.08 : 0.2, tones: SC.end ? 0.5 : 0.2, hum: 0.3, air: 0, radio: 0, clock: 0.7, arcade: 0, party: 0 });
  },
};

// ------------------------------------------------------------------- set-up
function resetAll() {
  U = {}; B = {}; HP = {}; BE = {}; SC = {}; H = {}; R = {};
  tro.state = 'away';
  bath.tried.clear(); bath.tries = 0; bath.exit = null;
  clearPortal();
  for (const n of ['hosp', 'airport']) if (zones[n]) zones[n].group.position.set(0, 0, 0);
  for (const k in doors) { doors[k].open = doors[k].want = 0; swingDoor(doors[k], 0); }
  for (const m of movie) { m.map = null; m.needsUpdate = true; }
}
Object.assign(dbg, { lift, hall, bath, tro, doors, E });
stageDefs.mall.init = () => {
  initLift(); initHall(); initUpper(); initBath(); initHosp(); initShore();
  // a build with only some of the dream in it (blender/build_mall.py --only ...) still runs
  for (const [name, d] of Object.entries(stageDefs)) if (!d.zones.every((z) => zones[z])) console.warn('stage', name, 'is missing zones');
};
