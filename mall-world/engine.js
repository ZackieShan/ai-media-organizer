// THE MALL WORLD - rendering engine.
// Everything the dream is made of comes out of Blender (see blender/): geometry,
// materials, baked lightmaps and reflection probes. This file loads it and makes
// it look like a photograph somebody took and does not remember taking.

import * as THREE from 'three';
import { GLTFLoader } from 'three/addons/loaders/GLTFLoader.js';

export const $ = (id) => document.getElementById(id);
export const canvas = $('c');
export const params = new URLSearchParams(location.search);
export const TOUCH = matchMedia('(pointer: coarse)').matches;
export const LOW = params.has('low') || (TOUCH && !params.has('high'));

export const renderer = new THREE.WebGLRenderer({ canvas, antialias: false, powerPreference: 'high-performance', depth: false, stencil: false });
renderer.setPixelRatio(1);
renderer.autoClear = false;
renderer.toneMapping = THREE.NoToneMapping;

export const scene = new THREE.Scene();
scene.fog = new THREE.FogExp2(0x8a8f8c, 0.004);
export const portalScene = new THREE.Scene();
portalScene.fog = new THREE.FogExp2(0x8a8f8c, 0.004);
const maskScene = new THREE.Scene();

export const camera = new THREE.PerspectiveCamera(72, 1, 0.06, 5000);
camera.rotation.order = 'YXZ';
scene.add(camera);

export let world = null;
export const zones = {};          // name -> { name, def, group, env, probe, meshes: [], repeater }
export const extras = {};         // free-standing objects from the build (doors, lift doors, ...)
export const dyn = { screens: [], signs: [], water: [], sky: null, emit: {} };
let LM = 4, aniso = 4;

// What every surface may need to know: the time, where the sun is, where the water is.
const SUN_COLOR = new THREE.Color(1.0, 0.90, 0.74).multiplyScalar(7.0);
const SKY_AMB = new THREE.Color(0.72, 0.84, 1.0).multiplyScalar(0.9 * Math.PI);
export const G = {
  uTime: { value: 0 },
  uSunDir: { value: new THREE.Vector3(0, 1, 0) }, uSunColor: { value: SUN_COLOR.clone() },
  uSunMatrix: { value: new THREE.Matrix4() }, uSunMap: { value: null }, uSunInfo: { value: new THREE.Vector4(1 / 2048, 0, 100, 0.0003) },
  uSkyAmb: { value: SKY_AMB.clone() }, uBounce: { value: 0.16 },
  uPool: { value: new THREE.Vector4(0, 0, 0, 0) },            // the fountain: x, z, radius, water height
  uShore: { value: new THREE.Vector4(0, -0.045, 0.035, 0.0006) },   // the sea: where the sand starts to fall, water level, slope, curve
};
// shadows: draw the sun's shadows this frame; mirror: { y, hide: [groups] } for a sheet of water to reflect in; ao: contact shading
export const fx = { shadows: false, mirror: null };

// ------------------------------------------------------------- post-processing
const post = {
  exposure: 1.0, bloom: 0.55, grain: 0.055, vignette: 0.55, ca: 0.0035, distort: 0.045,
  tint: new THREE.Color(1, 1, 1), lift: new THREE.Color(0.015, 0.018, 0.016), sat: 0.92, fade: 0, fadeColor: new THREE.Color(0, 0, 0),
  warp: 0, ao: LOW || params.has('noao') ? 0 : 0.85,
};
export { post };

let rtMain = null;
const rtBloom = [];
const quadGeo = new THREE.BufferGeometry();
quadGeo.setAttribute('position', new THREE.BufferAttribute(new Float32Array([-1, -1, 0, 3, -1, 0, -1, 3, 0]), 3));
const quadCam = new THREE.OrthographicCamera(-1, 1, 1, -1, 0, 1);
const quadVS = 'varying vec2 vUv; void main(){ vUv = position.xy * 0.5 + 0.5; gl_Position = vec4(position.xy, 0.0, 1.0); }';
const mkPass = (fs, uniforms) => new THREE.Mesh(quadGeo, new THREE.ShaderMaterial({ vertexShader: quadVS, fragmentShader: fs, uniforms, depthTest: false, depthWrite: false }));
const passBright = mkPass(`
  varying vec2 vUv; uniform sampler2D t; uniform vec2 px; uniform float uExp;
  void main(){
    vec3 c = (texture2D(t, vUv + px * vec2(-1.,-1.)).rgb + texture2D(t, vUv + px * vec2(1.,-1.)).rgb + texture2D(t, vUv + px * vec2(-1.,1.)).rgb + texture2D(t, vUv + px * vec2(1.,1.)).rgb) * 0.25;
    c = min(c, vec3(40.0));
    float l = max(c.r, max(c.g, c.b)) * uExp;        // only what is brighter than white, as exposed, glows
    float k = smoothstep(0.9, 2.2, l);
    gl_FragColor = vec4(c * k, 1.0);
  }`, { t: { value: null }, px: { value: new THREE.Vector2() }, uExp: { value: 1 } });
const passBlur = mkPass(`
  varying vec2 vUv; uniform sampler2D t; uniform vec2 dir;
  void main(){
    vec3 c = texture2D(t, vUv).rgb * 0.227027;
    c += (texture2D(t, vUv + dir * 1.3846).rgb + texture2D(t, vUv - dir * 1.3846).rgb) * 0.316216;
    c += (texture2D(t, vUv + dir * 3.2308).rgb + texture2D(t, vUv - dir * 3.2308).rgb) * 0.070270;
    gl_FragColor = vec4(c, 1.0);
  }`, { t: { value: null }, dir: { value: new THREE.Vector2() } });
// Contact shading from the depth buffer: corners, gaps, and where things stand on the floor go darker.
const AO_COMMON = `
  varying vec2 vUv; uniform sampler2D tDepth; uniform vec4 uProj;      // near, far, tan(fov/2) * aspect, tan(fov/2)
  float viewZ(vec2 uv){ float d = texture2D(tDepth, uv).r; return uProj.x * uProj.y / ((uProj.y - uProj.x) * d - uProj.y); }
  vec3 vpos(vec2 uv){ float z = viewZ(uv); return vec3((uv * 2.0 - 1.0) * uProj.zw * -z, z); }`;
const passAO = mkPass(AO_COMMON + `
  uniform vec2 uPx; uniform float uRadius;
  float ign(vec2 p){ return fract(52.9829189 * fract(dot(p, vec2(0.06711056, 0.00583715)))); }
  void main(){
    vec3 P = vpos(vUv);
    if (P.z < -60.0) { gl_FragColor = vec4(1.0); return; }
    // the surface's facing, from its neighbours (whichever side does not jump across an edge)
    vec3 Pr = vpos(vUv + vec2(uPx.x, 0.0)), Pl = vpos(vUv - vec2(uPx.x, 0.0)), Pu = vpos(vUv + vec2(0.0, uPx.y)), Pd = vpos(vUv - vec2(0.0, uPx.y));
    vec3 dx = abs(Pr.z - P.z) < abs(P.z - Pl.z) ? Pr - P : P - Pl;
    vec3 dy = abs(Pu.z - P.z) < abs(P.z - Pd.z) ? Pu - P : P - Pd;
    vec3 N = normalize(cross(dx, dy));
    float rad = uRadius * (0.7 + 0.03 * -P.z);
    vec2 ruv = min(rad / (-P.z * uProj.zw) * 0.5, vec2(0.11));
    float ang = ign(gl_FragCoord.xy) * 6.2831853, sum = 0.0;
    for (int i = 0; i < 12; i++) {
      float r = sqrt((float(i) + 0.5) / 12.0), a = float(i) * 2.39996 + ang;
      vec3 v = vpos(vUv + vec2(cos(a), sin(a)) * r * ruv) - P;
      float vv = dot(v, v);
      sum += max(0.0, dot(v, N) - 0.015 - 0.004 * -P.z) / (vv + 0.004) * smoothstep(rad * rad * 2.5, rad * rad, vv);
    }
    float ao = clamp(1.0 - sum * rad * 0.13, 0.0, 1.0);
    gl_FragColor = vec4(mix(ao, 1.0, smoothstep(35.0, 60.0, -P.z)));
  }`, { tDepth: { value: null }, uProj: { value: new THREE.Vector4() }, uPx: { value: new THREE.Vector2() }, uRadius: { value: 0.55 } });
const passAOBlur = mkPass(AO_COMMON + `
  uniform sampler2D t; uniform vec2 dir;
  void main(){
    float z0 = viewZ(vUv), sum = texture2D(t, vUv).r * 0.28, w = 0.28;
    for (int i = 1; i <= 3; i++) {
      float k0 = i == 1 ? 0.22 : (i == 2 ? 0.10 : 0.04);
      for (int s = 0; s < 2; s++) {
        vec2 uv = vUv + dir * (float(i) * 1.45) * (s == 0 ? 1.0 : -1.0);
        float k = k0 * step(abs(viewZ(uv) - z0), 0.12 - 0.04 * z0);       // not across an edge
        sum += texture2D(t, uv).r * k; w += k;
      }
    }
    gl_FragColor = vec4(sum / w);
  }`, { tDepth: { value: null }, uProj: passAO.material.uniforms.uProj, t: { value: null }, dir: { value: new THREE.Vector2() } });
const rtAO = [];

const passFinal = mkPass(`
  varying vec2 vUv;
  uniform sampler2D tScene, tB1, tB2, tB3, tAO;
  uniform float uTime, uExposure, uBloom, uGrain, uVig, uCA, uDistort, uSat, uFade, uWarp, uAO;
  uniform vec3 uTint, uLift, uFadeColor; uniform vec2 uRes;
  float hash(vec2 p){ vec3 p3 = fract(vec3(p.xyx) * .1031); p3 += dot(p3, p3.yzx + 33.33); return fract((p3.x + p3.y) * p3.z); }
  // ACES filmic tone mapping: the reference transform as fitted by Stephen Hill (sRGB in, sRGB out).
  const mat3 ACES_IN = mat3(0.59719, 0.07600, 0.02840, 0.35458, 0.90834, 0.13383, 0.04823, 0.01566, 0.83777);
  const mat3 ACES_OUT = mat3(1.60475, -0.10208, -0.00327, -0.53108, 1.10813, -0.07276, -0.07367, -0.00605, 1.07602);
  vec3 film(vec3 x){
    x = ACES_IN * (max(x, 0.0) / 0.6);
    x = (x * (x + 0.0245786) - 0.000090537) / (x * (0.983729 * x + 0.4329510) + 0.238081);
    return clamp(ACES_OUT * x, 0.0, 1.0);
  }
  void main(){
    vec2 c = vUv - 0.5;
    float asp = uRes.x / uRes.y;
    float r2 = dot(c * vec2(1.0, 1.0 / asp) * 1.2, c * vec2(1.0, 1.0 / asp) * 1.2);
    vec2 uv = 0.5 + c * (1.0 - uDistort * 0.35 + uDistort * dot(c, c));
    uv += uWarp * 0.012 * vec2(sin(uv.y * 9.0 + uTime * 1.3), cos(uv.x * 7.0 + uTime * 1.1));
    vec2 ca = c * uCA * (0.4 + dot(c, c) * 3.0);
    vec3 col = vec3(texture2D(tScene, uv + ca).r, texture2D(tScene, uv).g, texture2D(tScene, uv - ca).b);
    if (uAO > 0.0) {        // lamps and windows are not shaded by what stands near them
      float lit = max(col.r, max(col.g, col.b)) * uExposure;
      col *= mix(1.0, texture2D(tAO, uv).r, uAO * (1.0 - smoothstep(1.4, 4.0, lit)));
    }
    vec3 bloom = texture2D(tB1, uv).rgb * 0.45 + texture2D(tB2, uv).rgb * 0.33 + texture2D(tB3, uv).rgb * 0.22;
    col += bloom * uBloom;
    col *= uExposure * uTint;
    col = film(col);
    float l = dot(col, vec3(0.2126, 0.7152, 0.0722));
    col = mix(vec3(l), col, uSat);
    col = col * (1.0 - uLift) + uLift;
    col *= 1.0 - uVig * smoothstep(0.12, 0.62, r2);
    float g = hash(vUv * uRes + fract(uTime * 7.31) * 173.0) + hash(vUv * uRes * 0.5 + fract(uTime * 3.7) * 91.0) - 1.0;
    col += g * uGrain * (1.15 - l);
    col = mix(col, uFadeColor, uFade);
    col = mix(col * 12.92, 1.055 * pow(max(col, 0.0), vec3(1.0 / 2.4)) - 0.055, step(0.0031308, col));
    gl_FragColor = vec4(col, 1.0);
  }`, {
  tScene: { value: null }, tB1: { value: null }, tB2: { value: null }, tB3: { value: null }, tAO: { value: null }, uAO: { value: 0 },
  uTime: { value: 0 }, uExposure: { value: 1 }, uBloom: { value: 0.5 }, uGrain: { value: 0.05 }, uVig: { value: 0.5 }, uCA: { value: 0.003 },
  uDistort: { value: 0.04 }, uSat: { value: 1 }, uFade: { value: 0 }, uWarp: { value: 0 },
  uTint: { value: post.tint }, uLift: { value: post.lift }, uFadeColor: { value: post.fadeColor }, uRes: { value: new THREE.Vector2(1, 1) },
});

// When frames keep coming slowly the picture is drawn smaller (never below half size). It only ever steps down, so it cannot hunt.
let autoScale = 1;
const gov = { ema: 16, slow: 0 };
export function govern(seconds) {
  if (params.has('scale') || document.hidden) return;
  gov.ema += (Math.min(250, seconds * 1000) - gov.ema) * 0.05;
  gov.slow = gov.ema > 30 ? gov.slow + seconds : 0;
  if (gov.slow > 2.5 && autoScale > 0.5) { autoScale = Math.max(0.5, autoScale * 0.84); gov.slow = 0; gov.ema = 22; resize(); }
}

export function resize() {
  const w = innerWidth, h = innerHeight;
  const dpr = Math.min(devicePixelRatio || 1, LOW ? 1.25 : 1.5);
  const scale = +(params.get('scale') || (LOW ? 0.8 : 1) * autoScale);
  const W = Math.max(64, Math.round(w * dpr * scale)), H = Math.max(64, Math.round(h * dpr * scale));
  renderer.setSize(Math.round(w * dpr), Math.round(h * dpr), false);
  camera.aspect = w / h;
  camera.fov = w < h ? 90 : 70;            // held upright, a phone needs a wider lens
  camera.updateProjectionMatrix();
  if (rtMain) rtMain.dispose();
  let depthTexture = null;
  if (post.ao > 0) { depthTexture = new THREE.DepthTexture(W, H, THREE.UnsignedInt248Type); depthTexture.format = THREE.DepthStencilFormat; }
  rtMain = new THREE.WebGLRenderTarget(W, H, { type: THREE.HalfFloatType, samples: LOW ? 0 : 4, depthBuffer: true, stencilBuffer: true, depthTexture });
  rtAO.forEach((r) => r.dispose());
  rtAO.length = 0;
  if (post.ao > 0) for (let i = 0; i < 2; i++) rtAO.push(new THREE.WebGLRenderTarget(W >> 1, H >> 1, { depthBuffer: false }));
  if (mirror.rt) mirror.rt.dispose();
  mirror.rt = LOW ? null : new THREE.WebGLRenderTarget(W >> 1, H >> 1, { type: THREE.HalfFloatType, depthBuffer: true });
  mirrorU.tMirror.value = mirror.rt ? mirror.rt.texture : null;
  rtBloom.forEach((r) => r.dispose());
  rtBloom.length = 0;
  for (let i = 0; i < 4; i++) {
    const d = 2 << i;
    const mk = () => new THREE.WebGLRenderTarget(Math.max(2, W / d | 0), Math.max(2, H / d | 0), { type: THREE.HalfFloatType, depthBuffer: false });
    rtBloom.push(mk(), mk());
  }
  passFinal.material.uniforms.uRes.value.set(W, H);
}
addEventListener('resize', resize);

function runPass(mesh, target) {
  renderer.setRenderTarget(target);
  renderer.render(mesh, quadCam);
}

// ---------------------------------------------------------------- the sun's shadows
// One depth picture taken from the sun, of whatever stands on the beach around you.
const SUN_RES = LOW ? 1024 : 2048, SUN_R = LOW ? 45 : 70, SUN_DEPTH = 280;
const sunCam = new THREE.OrthographicCamera(-SUN_R, SUN_R, SUN_R, -SUN_R, 1, SUN_DEPTH);
sunCam.layers.set(2);
const sunDepthMat = new THREE.MeshBasicMaterial({ colorWrite: false, side: THREE.DoubleSide });
let rtSun = null;
const _a = new THREE.Vector3(), _b = new THREE.Vector3(), _c = new THREE.Vector3(), _m4 = new THREE.Matrix4();
const HALF = new THREE.Matrix4().set(0.5, 0, 0, 0.5, 0, 0.5, 0, 0.5, 0, 0, 0.5, 0.5, 0, 0, 0, 1);
function renderSun() {
  if (!rtSun) {
    rtSun = new THREE.WebGLRenderTarget(SUN_RES, SUN_RES, { depthBuffer: true, depthTexture: new THREE.DepthTexture(SUN_RES, SUN_RES, THREE.UnsignedIntType) });
    G.uSunMap.value = rtSun.depthTexture;
  }
  const d = G.uSunDir.value, tex = 2 * SUN_R / SUN_RES;
  sunCam.position.set(0, 0, 0); sunCam.up.set(0, 1, 0); sunCam.lookAt(-d.x, -d.y, -d.z); sunCam.updateMatrixWorld();
  _a.setFromMatrixColumn(sunCam.matrixWorld, 0); _b.setFromMatrixColumn(sunCam.matrixWorld, 1);
  // the map moves with you in whole texels, or the shadows would crawl as you walk
  _c.set(camera.position.x, 0, camera.position.z);
  const u = Math.round(_c.dot(_a) / tex) * tex, v = Math.round(_c.dot(_b) / tex) * tex;
  sunCam.position.copy(_a).multiplyScalar(u).addScaledVector(_b, v).addScaledVector(d, _c.dot(d) + SUN_DEPTH * 0.5);
  sunCam.updateMatrixWorld();
  sunCam.matrixWorldInverse.copy(sunCam.matrixWorld).invert();
  G.uSunMatrix.value.copy(HALF).multiply(sunCam.projectionMatrix).multiply(sunCam.matrixWorldInverse);
  G.uSunInfo.value.set(1 / SUN_RES, 1, SUN_DEPTH * 0.03 / tex, 0.07 / SUN_DEPTH);
  renderer.setRenderTarget(rtSun);
  renderer.clear(true, true, false);
  scene.overrideMaterial = sunDepthMat;
  renderer.render(scene, sunCam);
  scene.overrideMaterial = null;
}

// ------------------------------------------------------------ still water is a mirror
// The world is drawn a second time from under the water's surface, looking up; the water shows that picture.
const mirror = { cam: new THREE.PerspectiveCamera(), rt: null, plane: new THREE.Plane(), clip: new THREE.Vector4(), q: new THREE.Vector4(), sheets: [] };
const mirrorU = { tMirror: { value: null }, uMirrorMatrix: { value: new THREE.Matrix4() }, uMirrorOn: { value: 0 } };
function renderMirror(def) {
  const y = def.y, cp = camera.position;
  if (!mirror.rt || cp.y <= y + 0.02) return false;
  const vc = mirror.cam;
  _m4.extractRotation(camera.matrixWorld);
  _a.set(0, 0, -1).applyMatrix4(_m4).add(cp);                 // a point the camera looks at
  vc.position.set(cp.x, 2 * y - cp.y, cp.z);
  vc.up.set(0, 1, 0).applyMatrix4(_m4); vc.up.y *= -1;
  vc.lookAt(_a.x, 2 * y - _a.y, _a.z);
  vc.updateMatrixWorld();
  vc.matrixWorldInverse.copy(vc.matrixWorld).invert();
  vc.projectionMatrix.copy(camera.projectionMatrix);
  mirrorU.uMirrorMatrix.value.copy(HALF).multiply(vc.projectionMatrix).multiply(vc.matrixWorldInverse);
  // tilt the near plane to lie in the water, so nothing from below the surface gets into the picture
  mirror.plane.set(_b.set(0, 1, 0), -y).applyMatrix4(vc.matrixWorldInverse);
  const cl = mirror.clip.set(mirror.plane.normal.x, mirror.plane.normal.y, mirror.plane.normal.z, mirror.plane.constant);
  const pe = vc.projectionMatrix.elements, q = mirror.q;
  q.set((Math.sign(cl.x) + pe[8]) / pe[0], (Math.sign(cl.y) + pe[9]) / pe[5], -1, (1 + pe[10]) / pe[14]);
  cl.multiplyScalar(2 / cl.dot(q));
  pe[2] = cl.x; pe[6] = cl.y; pe[10] = cl.z + 1 - 0.003; pe[14] = cl.w;
  vc.projectionMatrixInverse.copy(vc.projectionMatrix).invert();
  const hidden = [];
  for (const o of [...(def.hide || []), ...mirror.sheets]) if (o && o.visible) { o.visible = false; hidden.push(o); }     // water does not show in itself
  renderer.setRenderTarget(mirror.rt);
  renderer.setClearColor(scene.fog.color, 1);
  renderer.clear(true, true, false);
  renderer.render(scene, vc);
  for (const o of hidden) o.visible = true;
  return true;
}

// A doorway that opens on somewhere else: the far zone is drawn only through the opening.
const maskGeo = new THREE.PlaneGeometry(1, 1);
const maskA = new THREE.Mesh(maskGeo, new THREE.MeshBasicMaterial({ colorWrite: false, depthWrite: false, stencilWrite: true, stencilRef: 1,
  stencilFunc: THREE.AlwaysStencilFunc, stencilZPass: THREE.ReplaceStencilOp, side: THREE.DoubleSide }));
const maskB = new THREE.Mesh(maskGeo, new THREE.ShaderMaterial({
  vertexShader: 'void main(){ gl_Position = projectionMatrix * modelViewMatrix * vec4(position, 1.0); }',
  fragmentShader: 'void main(){ gl_FragColor = vec4(0.0); gl_FragDepth = 1.0; }',
  colorWrite: false, depthWrite: true, depthFunc: THREE.AlwaysDepth, stencilWrite: true, stencilRef: 1, stencilFunc: THREE.EqualStencilFunc, side: THREE.DoubleSide }));
maskB.renderOrder = 1;
maskScene.add(maskA, maskB);
export const portal = { on: false, zone: null };

export function setPortal(zoneNames, quad) {
  // quad: { pos: Vector3 (centre), yaw, w, h } in the near world;  zoneNames: far zones, already placed by the caller
  clearPortal();
  portal.on = true;
  portal.zones = zoneNames.map((n) => zones[n]);
  for (const z of portal.zones) {
    portalScene.add(z.group);
    z.group.visible = true;
    stencilOn(z.group, true);
  }
  for (const m of [maskA, maskB]) { m.position.copy(quad.pos); m.rotation.set(0, quad.yaw, 0); m.scale.set(quad.w, quad.h, 1); m.updateMatrixWorld(); }
}
export function clearPortal() {
  if (!portal.on) return;
  for (const z of portal.zones) { stencilOn(z.group, false); scene.add(z.group); }
  portal.on = false;
}
function stencilOn(root, on) {
  root.traverse((o) => {
    if (!o.isMesh && !o.isSkinnedMesh) return;
    for (const m of Array.isArray(o.material) ? o.material : [o.material]) {
      m.stencilWrite = on; m.stencilFunc = on ? THREE.EqualStencilFunc : THREE.AlwaysStencilFunc; m.stencilRef = 1;
      m.stencilFail = m.stencilZFail = m.stencilZPass = THREE.KeepStencilOp;
    }
  });
}

export function render(t) {
  G.uTime.value = t;
  if (fx.shadows) renderSun(); else G.uSunInfo.value.y = 0;
  mirrorU.uMirrorOn.value = fx.mirror && renderMirror(fx.mirror) ? 1 : 0;
  renderer.setRenderTarget(rtMain);
  renderer.setClearColor(scene.fog.color, 1);
  renderer.clear(true, true, true);
  renderer.render(scene, camera);
  if (portal.on) {
    renderer.render(maskScene, camera);
    renderer.render(portalScene, camera);
  }
  const f = passFinal.material.uniforms;
  if (post.ao > 0 && rtAO.length) {
    const a = passAO.material.uniforms, b = passAOBlur.material.uniforms, th = Math.tan(camera.fov * Math.PI / 360);
    a.tDepth.value = b.tDepth.value = rtMain.depthTexture;
    a.uProj.value.set(camera.near, camera.far, th * camera.aspect, th);
    a.uPx.value.set(1 / rtMain.width, 1 / rtMain.height);
    runPass(passAO, rtAO[0]);
    b.t.value = rtAO[0].texture; b.dir.value.set(1 / rtAO[0].width, 0); runPass(passAOBlur, rtAO[1]);
    b.t.value = rtAO[1].texture; b.dir.value.set(0, 1 / rtAO[0].height); runPass(passAOBlur, rtAO[0]);
    f.tAO.value = rtAO[0].texture; f.uAO.value = post.ao;
  } else f.uAO.value = 0;
  // bloom chain
  const u = passBright.material.uniforms;
  u.t.value = rtMain.texture; u.px.value.set(0.5 / rtMain.width, 0.5 / rtMain.height); u.uExp.value = post.exposure;
  runPass(passBright, rtBloom[0]);
  let src = rtBloom[0];
  for (let i = 1; i < 4; i++) {
    const a = rtBloom[i * 2], b = rtBloom[i * 2 + 1];
    passBlur.material.uniforms.t.value = src.texture; passBlur.material.uniforms.dir.value.set(1 / a.width, 0);
    runPass(passBlur, b);
    passBlur.material.uniforms.t.value = b.texture; passBlur.material.uniforms.dir.value.set(0, 1 / a.height);
    runPass(passBlur, a);
    src = a;
  }
  f.tScene.value = rtMain.texture; f.tB1.value = rtBloom[2].texture; f.tB2.value = rtBloom[4].texture; f.tB3.value = rtBloom[6].texture;
  f.uTime.value = t; f.uExposure.value = post.exposure; f.uBloom.value = post.bloom; f.uGrain.value = post.grain; f.uVig.value = post.vignette;
  f.uCA.value = post.ca; f.uDistort.value = post.distort; f.uSat.value = post.sat; f.uFade.value = post.fade; f.uWarp.value = post.warp;
  runPass(passFinal, null);
}

// A small copy of the frame just drawn: the cinema collects these.
export function capture(target) {
  passBlur.material.uniforms.t.value = rtMain.texture; passBlur.material.uniforms.dir.value.set(0, 0);
  runPass(passBlur, target);
}
export const lightMaps = {};
export function trimLightmaps(used) { for (const a in lightMaps) if (!used.has(a)) lightMaps[a].dispose(); }

// The cinema films whatever you are looking at.
export function renderTo(target, cam, fogDensity) {
  const d = scene.fog.density;
  if (fogDensity != null) scene.fog.density = fogDensity;
  renderer.setRenderTarget(target);
  renderer.setClearColor(scene.fog.color, 1);
  renderer.clear(true, true, true);
  renderer.render(scene, cam);
  scene.fog.density = d;
}

// ------------------------------------------------------------------- materials
// Everything a surface does beyond what three.js gives it is added here, to the standard material:
// reflections that fit the room, baked light, grain and bumps where Blender left a flat colour,
// a bright edge, light coming through thin things, the sun with its shadows, light under water.
const NOISE = /* glsl */`
float h13( vec3 p ) { p = fract( p * 0.1031 ); p += dot( p, p.zyx + 31.32 ); return fract( ( p.x + p.y ) * p.z ); }
float vnoise( vec3 p ) {
  vec3 i = floor( p ), f = fract( p ); f = f * f * ( 3.0 - 2.0 * f );
  return mix( mix( mix( h13( i ), h13( i + vec3( 1, 0, 0 ) ), f.x ), mix( h13( i + vec3( 0, 1, 0 ) ), h13( i + vec3( 1, 1, 0 ) ), f.x ), f.y ),
              mix( mix( h13( i + vec3( 0, 0, 1 ) ), h13( i + vec3( 1, 0, 1 ) ), f.x ), mix( h13( i + vec3( 0, 1, 1 ) ), h13( i + vec3( 1, 1, 1 ) ), f.x ), f.y ), f.z );
}
float fbm3( vec3 p ) { return vnoise( p ) * 0.5 + vnoise( p * 2.03 + 7.1 ) * 0.3 + vnoise( p * 4.1 + 3.7 ) * 0.2; }`;
// Light through a rippled surface bunches up where the surface curves. For a height field h, the brightness
// on the floor below is 1 / |det( I - d * Hessian( h ) )|: here h is a handful of sine waves, so the Hessian is exact.
const CAUSTICS = /* glsl */`
float causticNet( vec2 p, float t ) {
  vec2 q = p + 0.35 * vec2( sin( p.y * 0.7 + t * 0.21 ), cos( p.x * 0.6 - t * 0.17 ) );
  float hxx = 0.0, hxy = 0.0, hyy = 0.0;
  for ( int i = 0; i < 6; i++ ) {
    float fi = float( i ), a = fi * 2.39996 + 0.5;
    vec2 d = vec2( cos( a ), sin( a ) );
    float s = sin( dot( d, q ) * ( 1.6 + fi * 0.83 ) + t * ( 0.7 + 0.19 * fi ) + fi * 2.1 ) * ( 0.30 / ( 1.0 + 0.35 * fi ) );
    hxx += s * d.x * d.x; hxy += s * d.x * d.y; hyy += s * d.y * d.y;
  }
  float det = ( 1.0 - hxx ) * ( 1.0 - hyy ) - hxy * hxy;
  return min( 0.62 / max( abs( det ), 0.09 ), 4.5 );
}`;
const SURF_PARS = /* glsl */`
varying vec3 vLocalPos; varying vec3 vWorldP;
uniform float uTime; uniform vec4 uDetail; uniform vec4 uSurf; uniform vec3 uTrans;
${NOISE}
#if defined( CAUSTIC_POOL ) || defined( CAUSTIC_SHORE )
  uniform vec4 uPool; uniform vec4 uShore;
  ${CAUSTICS}
#endif
#if defined( SUNLIT ) || defined( AMBIENT )
  uniform vec3 uSunDir; uniform vec3 uSunColor; uniform vec3 uSkyAmb; uniform float uBounce;
#endif
#ifdef SUNLIT
  uniform mat4 uSunMatrix; uniform highp sampler2D uSunMap; uniform vec4 uSunInfo;      // texel, on, softness, bias
  float ign( vec2 p ) { return fract( 52.9829189 * fract( dot( p, vec2( 0.06711056, 0.00583715 ) ) ) ); }
  // Shadows are sharp where a thing touches the ground and soft far from it: first find how far away
  // whatever is in the way is, then look around by that much.
  float sunShadow( vec3 wp, float ndl ) {
    if ( uSunInfo.y < 0.5 ) return 1.0;
    vec3 c = ( uSunMatrix * vec4( wp, 1.0 ) ).xyz;
    if ( c.x < 0.0 || c.x > 1.0 || c.y < 0.0 || c.y > 1.0 || c.z > 1.0 ) return 1.0;
    float bias = uSunInfo.w * ( 1.0 + 4.0 * ( 1.0 - clamp( ndl, 0.0, 1.0 ) ) );
    float ang = ign( gl_FragCoord.xy ) * 6.2831853, lit = 0.0;
    #ifdef SUN_SOFT
      float blk = 0.0, nb = 0.0;
      for ( int i = 0; i < 8; i++ ) {
        float r = sqrt( ( float( i ) + 0.5 ) / 8.0 ), a = float( i ) * 2.39996 + ang;
        float d = texture2D( uSunMap, c.xy + vec2( cos( a ), sin( a ) ) * r * uSunInfo.x * 9.0 ).r;
        if ( d < c.z - bias ) { blk += d; nb += 1.0; }
      }
      if ( nb < 0.5 ) return 1.0;
      float pen = clamp( ( c.z - blk / nb ) * uSunInfo.z, 1.3, 9.0 );
      for ( int i = 0; i < 16; i++ ) {
        float r = sqrt( ( float( i ) + 0.5 ) / 16.0 ), a = float( i ) * 2.39996 + ang;
        lit += step( c.z - bias, texture2D( uSunMap, c.xy + vec2( cos( a ), sin( a ) ) * r * uSunInfo.x * pen ).r );
      }
      lit /= 16.0;
    #else
      for ( int i = 0; i < 6; i++ ) {
        float r = sqrt( ( float( i ) + 0.5 ) / 6.0 ), a = float( i ) * 2.39996 + ang;
        lit += step( c.z - bias, texture2D( uSunMap, c.xy + vec2( cos( a ), sin( a ) ) * r * uSunInfo.x * 2.5 ).r );
      }
      lit /= 6.0;
    #endif
    vec2 e = min( c.xy, 1.0 - c.xy );
    return mix( 1.0, lit, smoothstep( 0.0, 0.05, min( e.x, e.y ) ) );
  }
#endif`;
const SURF_ALBEDO = /* glsl */`
#ifdef DETAIL
  // grain: a flat colour broken up, more where you are close enough to see it
  vec3 dP = fract( vLocalPos / 64.0 ) * 64.0 * uDetail.w;
  float dFp = length( fwidth( vLocalPos ) ) * uDetail.w;
  float dK = 1.0 - smoothstep( 0.2, 0.9, dFp ), dKf = 1.0 - smoothstep( 0.2, 0.9, dFp * 7.0 );
  float dF0 = vnoise( dP * 7.0 + 3.3 );
  float dN = ( fbm3( dP ) - 0.5 ) * dK, dF = ( dF0 - 0.5 ) * dKf;
  diffuseColor.rgb *= 1.0 + uDetail.x * ( dN * 1.7 + dF * 0.6 );
#endif
#ifdef MACRO
  diffuseColor.rgb *= 1.0 + uSurf.x * ( vnoise( vLocalPos * 0.37 ) + vnoise( vLocalPos * 1.31 + 5.0 ) - 1.0 );
#endif
#ifdef CAUSTIC_SHORE
  // sand the water has been on is darker
  float wetS = vWorldP.z - uShore.x + 1.1 * ( vnoise( vec3( vWorldP.x * 0.23, 0.0, uTime * 0.03 ) ) - 0.5 );
  float wet = smoothstep( -0.9, 0.9, wetS );
  diffuseColor.rgb *= mix( vec3( 1.0 ), vec3( 0.56, 0.54, 0.52 ), wet );
#endif`;
const SURF_ROUGH = /* glsl */`
#ifdef DETAIL
  roughnessFactor = clamp( roughnessFactor + uDetail.y * ( dN * 2.0 + dF * 0.8 ), 0.04, 1.0 );
#endif
#ifdef CAUSTIC_SHORE
  roughnessFactor = mix( roughnessFactor, 0.28, wet );
#endif`;
const SURF_NORMAL = /* glsl */`
#ifdef BUMP
  {
    // the same grain as relief: its slope in the object's own space, carried onto the surface as seen
    const float be = 0.35;
    vec3 bq = dP * 7.0 + 3.3, bq2 = dP * 1.6;
    float bh = vnoise( bq2 );
    vec3 gF = vec3( vnoise( bq + vec3( be, 0.0, 0.0 ) ), vnoise( bq + vec3( 0.0, be, 0.0 ) ), vnoise( bq + vec3( 0.0, 0.0, be ) ) ) - dF0;
    vec3 gC = vec3( vnoise( bq2 + vec3( be, 0.0, 0.0 ) ), vnoise( bq2 + vec3( 0.0, be, 0.0 ) ), vnoise( bq2 + vec3( 0.0, 0.0, be ) ) ) - bh;
    vec3 gO = ( gF * ( 7.0 * 0.35 * dKf ) + gC * ( 1.6 * 0.65 * dK ) ) * ( uDetail.w * uDetail.z / be );
    vec3 bsp = - vViewPosition;
    vec3 dpx = dFdx( bsp ), dpy = dFdy( bsp );
    float bhx = dot( gO, dFdx( vLocalPos ) ), bhy = dot( gO, dFdy( vLocalPos ) );
    vec3 r1 = cross( dpy, normal ), r2 = cross( normal, dpx );
    float bdet = dot( dpx, r1 );
    normal = normalize( abs( bdet ) * normal - sign( bdet ) * ( bhx * r1 + bhy * r2 ) );
  }
#endif`;
const PARS = /* glsl */`
#ifdef USE_ENVMAP
  uniform vec3 uBoxMin; uniform vec3 uBoxMax; uniform vec3 uProbePos; uniform float uUseBox; uniform mat3 uInvRot; uniform float uSpecOcc; uniform float uLmScale;
  vec3 getIBLIrradiance( const in vec3 normal ) {
    #ifdef ENVMAP_TYPE_PMREM
      vec3 worldNormal = transformNormalByInverseViewMatrix( normal, viewMatrix );
      vec4 envMapColor = textureLod( envMap, envMapRotation * worldNormal, ENVMAP_MAX_LOD );
      return PI * envMapColor.rgb * envMapIntensity;
    #else
      return vec3( 0.0 );
    #endif
  }
  vec3 getIBLRadiance( const in vec3 viewDir, const in vec3 normal, const in float roughness ) {
    #ifdef ENVMAP_TYPE_PMREM
      vec3 reflectVec = reflect( - viewDir, normal );
      reflectVec = normalize( mix( reflectVec, normal, pow4( roughness ) ) );
      reflectVec = uInvRot * transformDirectionByInverseViewMatrix( reflectVec, viewMatrix );
      if ( uUseBox > 0.5 ) {          // box-projected: the probe stands for a real room, so reflections line up with it
        vec3 d = reflectVec;
        d = vec3( abs( d.x ) < 1e-5 ? 1e-5 : d.x, abs( d.y ) < 1e-5 ? 1e-5 : d.y, abs( d.z ) < 1e-5 ? 1e-5 : d.z );
        vec3 t1 = ( uBoxMax - vLocalPos ) / d, t0 = ( uBoxMin - vLocalPos ) / d;
        vec3 tm = max( t0, t1 );
        float fa = max( min( min( tm.x, tm.y ), tm.z ), 0.0 );
        reflectVec = normalize( vLocalPos + d * fa - uProbePos );
      }
      vec4 envMapColor = textureLod( envMap, envMapRotation * reflectVec, roughnessToMip( roughness ) );
      return envMapColor.rgb * envMapIntensity;
    #else
      return vec3( 0.0 );
    #endif
  }
#endif`;
const MAPS = /* glsl */`
#if defined( RE_IndirectDiffuse )
  #ifdef USE_LIGHTMAP
    vec4 lightMapTexel = texture2D( lightMap, vLightMapUv );
    irradiance += lightMapTexel.rgb * lightMapIntensity;
  #endif
  #ifdef VLIGHT
    irradiance += vColor.rgb * vColor.rgb * uLmScale;     // stored as a square root, to keep the dark end
  #endif
  #if defined( IBL_DIFFUSE ) && defined( USE_ENVMAP )
    irradiance += getIBLIrradiance( geometryNormal ) * uSurf.z;
  #endif
  #ifdef CAUSTIC_POOL
    {
      // the fountain: light gathered into moving lines on the basin floor, and a faint echo of it thrown on whatever is near
      float prr = length( vWorldP.xz - uPool.xy );
      if ( uPool.z > 0.0 && prr < uPool.z + 6.0 && vWorldP.y < 6.0 ) {
        float cz = causticNet( ( vWorldP.xz + vWorldP.y * vec2( 0.31, 0.53 ) ) * 5.5, uTime * 0.9 );
        float under = step( vWorldP.y, uPool.w ) * step( prr, uPool.z );
        irradiance = irradiance * mix( 1.0, 0.42 + 0.62 * cz, under ) + vec3( 0.55, 0.85, 0.95 ) * cz * under * 0.9;
        float nearK = ( 1.0 - under ) * smoothstep( uPool.z + 6.0, uPool.z - 0.5, prr ) * smoothstep( 6.0, 0.8, vWorldP.y ) * smoothstep( uPool.w, uPool.w + 0.12, vWorldP.y );
        irradiance += vec3( 0.55, 0.85, 1.0 ) * max( cz - 0.75, 0.0 ) * nearK * 0.4;
      }
    }
  #endif
  #if defined( SUNLIT ) || defined( AMBIENT )
    {
      vec3 sunDirV = normalize( ( viewMatrix * vec4( uSunDir, 0.0 ) ).xyz );
      vec3 sunC = uSunColor, skyC = uSkyAmb;
      #ifdef CAUSTIC_SHORE
        float wDepth = uShore.y - vWorldP.y;             // how far under the water this sand lies
        if ( wDepth > 0.0 ) {
          float cz = causticNet( vWorldP.xz * 2.1, uTime * 0.8 );
          vec3 wTint = exp( - wDepth * vec3( 0.9, 0.22, 0.14 ) );      // water takes the red out of the light first
          sunC *= wTint * mix( 1.0, 0.4 + 0.7 * cz, smoothstep( 0.0, 0.1, wDepth ) * exp( - wDepth * 0.2 ) );
          skyC *= wTint;
        }
      #endif
      #ifdef AMBIENT
        irradiance += skyC;
      #endif
      #ifdef SUNLIT
        float sunNdl = dot( geometryNormal, sunDirV );
        IncidentLight sunL;
        sunL.direction = sunDirV; sunL.visible = true;
        sunL.color = sunC * sunShadow( vWorldP, sunNdl );
        RE_Direct( sunL, geometryPosition, geometryNormal, geometryViewDir, geometryClearcoatNormal, material, reflectedLight );
        // sunlit ground throws some of it back up under things
        irradiance += uSunColor * uBounce * clamp( 0.5 - 0.5 * transformDirectionByInverseViewMatrix( geometryNormal, viewMatrix ).y, 0.0, 1.0 );
        #ifdef TRANS
          irradiance += sunC * uTrans * clamp( - sunNdl, 0.0, 1.0 );           // straight through a thin sheet
        #endif
      #endif
    }
  #endif
  #if defined( TRANS ) && defined( USE_ENVMAP )
    irradiance += getIBLIrradiance( - geometryNormal ) * uTrans;               // the light on the far side, coming through
  #endif
#endif
#if defined( USE_ENVMAP ) && defined( RE_IndirectSpecular )
  vec3 iblRadiance = getIBLRadiance( geometryViewDir, geometryNormal, material.roughness );
  #if defined( RE_IndirectDiffuse )
    iblRadiance *= clamp( dot( irradiance, vec3( 0.3333 ) ) * uSpecOcc, 0.0, 1.0 );
  #endif
  radiance += iblRadiance;
#endif`;
const SURF_RIM = /* glsl */`
#ifdef RIM
  {
    // Fresnel rim: seen edge-on, a surface picks up the light of the room behind it
    float rimF = pow( 1.0 - clamp( dot( geometryNormal, geometryViewDir ), 0.0, 1.0 ), 3.0 );
    vec3 rimL = vec3( 0.0 );
    #ifdef USE_ENVMAP
      rimL = getIBLIrradiance( normalize( geometryNormal - geometryViewDir * 0.6 ) ) * RECIPROCAL_PI;
    #endif
    #ifdef SUNLIT
      rimL += ( uSkyAmb + uSunColor * 0.35 ) * RECIPROCAL_PI;
    #endif
    outgoingLight += rimL * rimF * uSurf.y * ( 0.3 + 0.7 * diffuseColor.rgb );
  }
#endif`;
const WAVE_VS = /* glsl */`
#ifdef WAVE
  {
    float wu = uv.x;                       // 0 at the pole, 1 at the free edge
    float wph = position.x * 0.9;
    float wv = sin( wu * 7.0 - uTime * 4.2 + wph ) * 0.5 + sin( wu * 12.0 - uTime * 6.1 + wph * 1.7 + uv.y * 2.0 ) * 0.25;
    transformed.z += wv * 0.26 * wu;
    transformed.y -= wu * wu * 0.2 * ( 1.0 + 0.3 * sin( uTime * 1.3 + wph ) );
    transformed.x -= wu * 0.07 * ( 1.0 - cos( wv * 2.0 ) );
  }
#endif`;
// the cloth's normal leans with the ripple, so the folds catch the light (the flags are 1.9 m long)
const WAVE_N = /* glsl */`
#ifdef WAVE
  {
    float wu = uv.x, wph = position.x * 0.9;
    float a1 = wu * 7.0 - uTime * 4.2 + wph, a2 = wu * 12.0 - uTime * 6.1 + wph * 1.7 + uv.y * 2.0;
    float wv = sin( a1 ) * 0.5 + sin( a2 ) * 0.25;
    float dwv = cos( a1 ) * 0.5 * ( 7.0 / 1.9 + 0.9 ) + cos( a2 ) * 0.25 * ( 12.0 / 1.9 + 1.53 );
    float slope = 0.26 * ( dwv * wu + wv / 1.9 );
    objectNormal = normalize( objectNormal - vec3( slope * objectNormal.z, 0.0, 0.0 ) );
  }
#endif`;

const IDENT3 = new THREE.Matrix3();
// opts: vlight (baked light in vertex colours), noBox, specOcc, ibl (diffuse light from the probe), detail [albedo, roughness, bump m, scale 1/m],
// macro, rim, trans [r, g, b], sunlit, ambient, caustic 'POOL' | 'SHORE', wave, extra(shader), key
export function patch(mat, zone, opts = {}) {
  const pr = zone && zone.probe;
  const box = pr && pr.box && !opts.noBox;
  const d = opts.detail;
  mat.userData.u = {
    uBoxMin: { value: box ? new THREE.Vector3(pr.box[0], pr.box[1], pr.box[2]) : new THREE.Vector3() },
    uBoxMax: { value: box ? new THREE.Vector3(pr.box[3], pr.box[4], pr.box[5]) : new THREE.Vector3() },
    uProbePos: { value: pr ? new THREE.Vector3(...pr.pos) : new THREE.Vector3() },
    uUseBox: { value: box ? 1 : 0 }, uInvRot: { value: zone ? zone.invRot : IDENT3 }, uSpecOcc: { value: opts.specOcc ?? 0.9 }, uLmScale: { value: LM * Math.PI },
    uDetail: { value: new THREE.Vector4(...(d || [0, 0, 0, 1])) }, uSurf: { value: new THREE.Vector4(opts.macro || 0, opts.rim || 0, opts.ibl ? 1 : 0, 0) },
    uTrans: { value: new THREE.Color(...(opts.trans || [0, 0, 0])) },
  };
  const defs = {};
  if (opts.vlight) defs.VLIGHT = 1;
  if (opts.ibl) defs.IBL_DIFFUSE = 1;
  if (d) defs.DETAIL = 1;
  if (d && d[2] > 0 && !LOW) defs.BUMP = 1;
  if (opts.macro) defs.MACRO = 1;
  if (opts.rim) defs.RIM = 1;
  if (opts.trans) defs.TRANS = 1;
  if (opts.sunlit) { defs.SUNLIT = 1; if (!LOW) defs.SUN_SOFT = 1; }
  if (opts.ambient) defs.AMBIENT = 1;
  if (opts.caustic) defs['CAUSTIC_' + opts.caustic] = 1;
  if (opts.wave) defs.WAVE = 1;
  mat.defines = Object.assign(mat.defines || {}, defs);
  mat.onBeforeCompile = (sh) => {
    Object.assign(sh.uniforms, mat.userData.u, G);
    sh.vertexShader = sh.vertexShader.replace('#include <common>', '#include <common>\nvarying vec3 vLocalPos; varying vec3 vWorldP; uniform float uTime;')
      .replace('#include <beginnormal_vertex>', '#include <beginnormal_vertex>' + WAVE_N)
      .replace('#include <begin_vertex>', '#include <begin_vertex>\nvLocalPos = position;' + WAVE_VS)
      .replace('#include <project_vertex>', `#include <project_vertex>
        { vec4 wpS = vec4( transformed, 1.0 );
        #ifdef USE_INSTANCING
          wpS = instanceMatrix * wpS;
        #endif
        vWorldP = ( modelMatrix * wpS ).xyz; }`);
    sh.fragmentShader = sh.fragmentShader.replace('#include <common>', '#include <common>\n' + SURF_PARS)
      .replace('#include <envmap_physical_pars_fragment>', PARS)
      .replace('#include <map_fragment>', '#include <map_fragment>\n' + SURF_ALBEDO)
      .replace('#include <roughnessmap_fragment>', '#include <roughnessmap_fragment>\n' + SURF_ROUGH)
      .replace('#include <normal_fragment_maps>', '#include <normal_fragment_maps>\n' + SURF_NORMAL)
      .replace('#include <lights_fragment_maps>', MAPS)
      .replace('#include <opaque_fragment>', SURF_RIM + '\n#include <opaque_fragment>');
    if (opts.vlight) sh.fragmentShader = sh.fragmentShader.replace('#include <color_fragment>', '');
    if (opts.extra) opts.extra(sh);
  };
  mat.customProgramCacheKey = () => 'mw' + Object.keys(defs).join('.') + (opts.key || '');
  return mat;
}

// How a surface that left Blender as one flat colour should be broken up: [albedo, roughness, bump (m), grain (1/m)].
function surfaceOf(name) {
  const n = name.toLowerCase();
  if (/flag/.test(n)) return { detail: [0.10, 0.06, 0.0010, 70], trans: [0.75, 0.75, 0.75], wave: true };
  if (/plant|leaf|leaves|frond|palm|foliage|yucca|fern/.test(n)) return { detail: [0.30, 0.22, 0.0015, 16], trans: [0.30, 0.50, 0.10] };
  if (/chrome|metal|pole|brass|steel|coaster$|alumin|iron/.test(n)) return { detail: [0.05, 0.20, 0.0004, 9] };
  if (/rust|grime|stain/.test(n)) return { detail: [0.42, 0.32, 0.0025, 7] };
  if (/porcelain|ceramic/.test(n)) return { detail: [0.06, 0.10, 0.0003, 6] };
  if (/cloth|fabric|seat_red|seat_blue|curtain|cushion|towel/.test(n)) return { detail: [0.14, 0.08, 0.0012, 60], trans: [0.10, 0.10, 0.10] };
  if (/paper/.test(n)) return { detail: [0.08, 0.05, 0.0004, 30], trans: [0.30, 0.30, 0.27] };
  if (/soil|bark|asphalt|rubber/.test(n)) return { detail: [0.38, 0.2, 0.004, 22] };
  return { detail: [0.07, 0.10, 0.0005, 5.5] };
}

const EMIT_GAIN = { light_panel: 0.42, light_cool: 0.42, light_green: 0.45, light_warm: 0.45, light_dim: 0.6, light_strip: 0.5, daylight: 0.3, daylight_soft: 0.42,
  heat_lamp: 0.3, movie: 0.25, board: 0.8, exit_glow: 0.5, vend_glow: 0.5, hotel_top: 0.6, trolley_window: 0.9 };

// ------------------------------------------------------------------------ water
// Still water: a mirror of what is above it (more so the flatter you look at it), the sun's glitter,
// and, where it is shallow, what lies under it showing through.
function makeWater(kind, live) {
  const ocean = kind === 'ocean';
  return new THREE.ShaderMaterial({
    name: kind,
    uniforms: Object.assign(THREE.UniformsUtils.clone(THREE.UniformsLib.fog), {
      tMirror: mirrorU.tMirror, uMirrorMatrix: mirrorU.uMirrorMatrix, uMirrorOn: live ? mirrorU.uMirrorOn : { value: 0 },
      uTime: G.uTime, uSunDir: G.uSunDir, uSunColor: ocean ? G.uSunColor : { value: new THREE.Color(0, 0, 0) }, uShore: G.uShore,
      uKind: { value: ocean ? 0 : 1 },
      uDeep: { value: ocean ? new THREE.Color(0.012, 0.065, 0.085) : new THREE.Color(0.02, 0.07, 0.07) },
      uShallow: { value: ocean ? new THREE.Color(0.10, 0.34, 0.33) : new THREE.Color(0.06, 0.16, 0.15) },
      uAmb: { value: ocean ? SKY_AMB.clone().multiplyScalar(1.6) : new THREE.Color(1.7, 1.5, 1.2) },
      uFallback: { value: ocean ? new THREE.Color(0.62, 0.74, 0.86) : new THREE.Color(0.55, 0.50, 0.42) },
    }),
    vertexShader: /* glsl */`
      varying vec3 vWorld; varying vec4 vMirror; uniform mat4 uMirrorMatrix;
      #include <common>
      #include <fog_pars_vertex>
      void main() {
        vec4 wp = modelMatrix * vec4( position, 1.0 );
        vWorld = wp.xyz; vMirror = uMirrorMatrix * wp;
        vec4 mvPosition = viewMatrix * wp;
        gl_Position = projectionMatrix * mvPosition;
        #include <fog_vertex>
      }`,
    fragmentShader: /* glsl */`
      varying vec3 vWorld; varying vec4 vMirror;
      uniform sampler2D tMirror; uniform float uMirrorOn, uTime, uKind;
      uniform vec3 uSunDir, uSunColor, uDeep, uShallow, uAmb, uFallback; uniform vec4 uShore;
      #include <common>
      #include <fog_pars_fragment>
      float h21( vec2 p ) { vec3 p3 = fract( vec3( p.xyx ) * .1031 ); p3 += dot( p3, p3.yzx + 33.33 ); return fract( ( p3.x + p3.y ) * p3.z ); }
      float vn( vec2 p ) { vec2 i = floor( p ), f = fract( p ); f = f * f * ( 3. - 2. * f );
        return mix( mix( h21( i ), h21( i + vec2( 1, 0 ) ), f.x ), mix( h21( i + vec2( 0, 1 ) ), h21( i + vec2( 1, 1 ) ), f.x ), f.y ); }
      // the slope of the ripples: travelling sines whose paths are bent by slow noise
      vec2 slope( vec2 p, float t ) {
        vec2 q = p + 1.3 * vec2( vn( p * 0.19 + t * 0.03 ), vn( p * 0.19 + 9.1 - t * 0.02 ) );
        vec2 g = vec2( 0.0 );
        for ( int i = 0; i < 6; i++ ) {
          float fi = float( i ), a = fi * 2.2 + 0.6;
          vec2 d = vec2( cos( a ), sin( a ) );
          g += d * cos( dot( d, q ) * ( 0.9 + fi * 1.45 ) + t * ( 0.8 + 0.4 * fi ) + fi * 1.7 ) * ( 0.075 / ( 1.0 + 0.45 * fi ) );
        }
        return g;
      }
      void main() {
        vec3 V = cameraPosition - vWorld; float dist = length( V ); V /= dist;
        bool pool = uKind > 0.5;
        vec2 g = pool ? slope( vWorld.xz * 6.0, uTime * 1.1 ) * 0.45 : slope( vWorld.xz, uTime * 0.5 );
        g /= 1.0 + dist * 0.012;
        vec3 N = normalize( vec3( - g.x, 1.0, - g.y ) );
        float F = 0.02 + 0.98 * pow( 1.0 - max( dot( N, V ), 0.0 ), 5.0 );
        // the world above, in the water
        vec2 muv = vMirror.xy / vMirror.w + g * ( pool ? 0.10 : 0.55 ) / ( 1.0 + dist * 0.06 );
        vec3 refl = uMirrorOn > 0.5 ? texture2D( tMirror, clamp( muv, 0.002, 0.998 ) ).rgb : uFallback;
        // the sun on it
        float sd = max( dot( reflect( - V, N ), uSunDir ), 0.0 );
        vec3 glint = uSunColor * ( F * 6.0 + 0.03 ) * ( pow( sd, 900.0 ) * 40.0 + pow( sd, 50.0 ) * 0.22 );
        // how deep it is here
        float depth = 0.42;
        if ( ! pool ) { float s = max( vWorld.z - uShore.x, 0.0 ); depth = uShore.z * s + uShore.w * s * s + uShore.y; }
        float dd = max( depth, 0.0 );
        float op = 1.0 - exp( - dd * ( pool ? 1.3 : 1.5 ) );
        vec3 body = mix( uShallow, uDeep, 1.0 - exp( - dd * 0.45 ) ) * ( uAmb + uSunColor * 0.5 * max( uSunDir.y, 0.0 ) ) * RECIPROCAL_PI;
        float a = F + ( 1.0 - F ) * op;
        vec3 col = refl * F + glint + body * ( 1.0 - F ) * op;
        if ( ! pool ) {
          // where it runs out on the sand: a ragged edge and a line of foam
          float lap = 0.005 + 0.034 * vn( vWorld.xz * 0.13 + vec2( uTime * 0.01, 0.0 ) ) + 0.02 * vn( vWorld.xz * 1.1 + vec2( 0.0, uTime * 0.12 ) ) + 0.01 * ( 0.5 + 0.5 * sin( uTime * 0.6 + vWorld.x * 0.21 ) );
          float fl = depth - lap;                      // the water gives out a little short of where the sand meets it
          float foam = smoothstep( 0.07, 0.0, fl ) * smoothstep( 0.0, 0.012, fl ) * ( 0.35 + 0.65 * vn( vWorld.xz * 11.0 ) ) * 0.9;
          foam += smoothstep( 0.42, 0.62, vn( vWorld.xz * 0.8 + uTime * 0.04 ) * vn( vWorld.xz * 3.7 - uTime * 0.03 ) + 0.25 * vn( vWorld.xz * 17.0 ) ) * smoothstep( 0.45, 0.08, depth ) * 0.22;
          vec3 foamC = ( uAmb * 0.6 + uSunColor * max( uSunDir.y, 0.0 ) ) * RECIPROCAL_PI * 0.85;
          col = mix( col, foamC, foam ); a = mix( a, 1.0, foam );
          float edge = smoothstep( 0.0, 0.014, fl );
          col *= edge; a *= edge;
        }
        #ifdef USE_FOG
          float ff = 1.0 - exp( - fogDensity * fogDensity * vFogDepth * vFogDepth );
          col = mix( col, fogColor * a, ff );
        #endif
        gl_FragColor = vec4( col, a );
      }`,
    transparent: true, fog: true, depthWrite: false, premultipliedAlpha: true,
  });
}

// The wave behind the mall. The sun is behind it too: its face is in its own shadow, lit by the sky,
// and where the water thins toward the lip the light comes through it.
function makeWave(map) {
  return new THREE.ShaderMaterial({
    name: 'wave', side: THREE.DoubleSide,
    uniforms: { map: { value: map }, uSunDir: G.uSunDir, uSunColor: G.uSunColor, uSkyAmb: G.uSkyAmb },
    vertexShader: /* glsl */`
      varying vec2 vUv; varying vec3 vN; varying vec3 vW;
      void main() { vUv = uv; vN = mat3( modelMatrix ) * normal; vec4 wp = modelMatrix * vec4( position, 1.0 ); vW = wp.xyz; gl_Position = projectionMatrix * viewMatrix * wp; }`,
    fragmentShader: /* glsl */`
      uniform sampler2D map; uniform vec3 uSunDir, uSunColor, uSkyAmb; varying vec2 vUv; varying vec3 vN, vW;
      void main() {
        vec3 V = normalize( cameraPosition - vW ), N = normalize( vN );
        if ( dot( N, V ) < 0.0 ) N = - N;
        vec3 tex = texture2D( map, vUv ).rgb;
        float F = 0.02 + 0.98 * pow( 1.0 - max( dot( N, V ), 0.0 ), 5.0 );
        vec3 col = tex * uSkyAmb * 0.36;
        col = mix( col, uSkyAmb * 0.62, F * 0.55 );                        // the sky in its face
        float thin = smoothstep( 0.30, 0.97, 1.0 - vUv.y );       // glTF's v runs down: 0 is the lip
        float fwd = pow( max( dot( - V, uSunDir ), 0.0 ), 2.0 );
        col += uSunColor * mix( vec3( 0.05, 0.30, 0.27 ), vec3( 0.40, 0.72, 0.58 ), thin ) * thin * thin * ( 0.10 + 0.55 * fwd ) * ( 0.6 + 0.4 * tex.g / max( tex.b, 0.05 ) );
        gl_FragColor = vec4( col, 1.0 );
      }`,
  });
}

const matCache = new Map();
function convert(src, part, zone, lightMap) {
  const key = zone.name + '|' + part + '|' + src.uuid;
  if (matCache.has(key)) return matCache.get(key);
  let m;
  const name = src.name || '';
  const outdoors = zone.def.cluster === 'shore';
  const pool = zone.name === 'court' ? 'POOL' : null;
  if (src.map) src.map.anisotropy = aniso;
  if (part === 'baked' || part === 'props' || part === 'object') {
    m = src.clone();
    m.name = name;
    m.envMap = zone.env; m.envMapIntensity = 1;
    if (part === 'baked') { m.lightMap = lightMap; m.lightMapIntensity = LM * Math.PI; m.vertexColors = false; }
    const vlight = part !== 'baked' && src.vertexColors;
    const o = src.map ? { macro: 0.11 } : surfaceOf(name);
    if (part !== 'baked') o.rim = o.wave ? 0 : 0.16;
    // the glass lift is baked in its dark shaft; standing in the mall it also takes the light of the room it is in (see setZoneLight)
    patch(m, zone, Object.assign(o, { vlight, noBox: part !== 'baked', specOcc: part === 'baked' ? 0.9 : 1.4, sunlit: outdoors && part !== 'baked', caustic: pool,
      ibl: zone.name === 'lift' && part !== 'baked' }));
    if (m.emissiveMap) { m.emissiveIntensity = 1; }
  } else if (part === 'emit') {
    const gain = EMIT_GAIN[name] ?? (name.startsWith('neon') ? 0.35 : name.startsWith('screen') ? 0.3 : 0.4);
    m = new THREE.MeshBasicMaterial({ color: src.emissive.clone().multiplyScalar(src.emissiveIntensity * gain), map: src.emissiveMap || null });
    m.name = name;
    m.userData.base = m.color.clone();
    if (name.startsWith('screen_')) dyn.screens.push(m);
    (dyn.emit[name] = dyn.emit[name] || []).push(m);
  } else if (part === 'glass') {
    if (name.startsWith('water')) {
      m = makeWater('pool', name === 'water');
      dyn.water.push(m);
    } else {
      m = new THREE.MeshStandardMaterial({ color: 0x000000, roughness: 0.03, metalness: 0, envMap: zone.env, transparent: true, blending: THREE.AdditiveBlending,
        depthWrite: false, side: THREE.DoubleSide });
      patch(m, zone, { specOcc: 100 });
    }
    m.name = name;
  } else if (part === 'gates') {
    m = new THREE.MeshBasicMaterial({ map: src.map, color: 0x4a4b4e, alphaTest: 0.5, side: THREE.DoubleSide, alphaToCoverage: !LOW });
    m.name = name;
  } else if (name === 'ocean') {
    m = makeWater('ocean', true);
    dyn.ocean = m;
  } else if (name === 'sand') {
    // the beach: lit by the sun and the sky as you watch, so shadows can fall on it and the sea can lie on it
    m = new THREE.MeshStandardMaterial({ map: src.map, roughness: 1, metalness: 0, envMap: zone.env });
    m.name = name;
    patch(m, zone, { noBox: true, specOcc: 0.25, sunlit: true, ambient: true, caustic: 'SHORE', macro: 0.16, detail: [0.05, 0.0, 0.0035, 7] });
  } else if (name === 'wave' && src.map) {
    m = makeWave(src.map);
  } else {     // unlit: far things
    const far = /wave|hotel/.test(name);
    m = new THREE.MeshBasicMaterial({ map: src.map, color: src.color.clone().multiplyScalar(1.9), fog: !far, side: name === 'wave' ? THREE.DoubleSide : THREE.FrontSide });
    if (src.emissiveMap) { m.map = src.emissiveMap; m.color.setScalar(2.2); }
    m.name = name;
  }
  matCache.set(key, m);
  return m;
}

// ----------------------------------------------------------------------- probes
function buildEnvs(img, info) {
  const envs = {};
  if (!img || !info || !info.probes) return envs;
  const c = document.createElement('canvas');
  c.width = img.width; c.height = img.height;
  const g = c.getContext('2d', { willReadFrequently: true });
  g.drawImage(img, 0, 0);
  const pm = new THREE.PMREMGenerator(renderer);
  const lut = new Float32Array(256);
  for (let i = 0; i < 256; i++) {
    const s = i / 255, lin = s <= 0.04045 ? s / 12.92 : Math.pow((s + 0.055) / 1.055, 2.4);
    lut[i] = Math.min(60, lin / Math.max(1e-3, 1 - lin));            // undo the Reinhard squeeze
  }
  const { w, h, rows, cols } = info;
  for (const [name, p] of Object.entries(info.probes)) {
    const r = Math.floor(p.i / cols), col = p.i % cols;
    const px = g.getImageData(col * w, (rows - 1 - r) * h, w, h).data;
    const data = new Uint16Array(w * h * 4);
    for (let y = 0; y < h; y++) {
      const srow = (h - 1 - y) * w * 4, drow = y * w * 4;
      for (let x = 0; x < w * 4; x += 4) {
        data[drow + x] = THREE.DataUtils.toHalfFloat(lut[px[srow + x]]);
        data[drow + x + 1] = THREE.DataUtils.toHalfFloat(lut[px[srow + x + 1]]);
        data[drow + x + 2] = THREE.DataUtils.toHalfFloat(lut[px[srow + x + 2]]);
        data[drow + x + 3] = 15360;       // 1.0
      }
    }
    const tex = new THREE.DataTexture(data, w, h, THREE.RGBAFormat, THREE.HalfFloatType);
    tex.mapping = THREE.EquirectangularReflectionMapping;
    tex.colorSpace = THREE.LinearSRGBColorSpace;
    tex.magFilter = tex.minFilter = THREE.LinearFilter;
    tex.needsUpdate = true;
    envs[name] = pm.fromEquirectangular(tex).texture;
    tex.dispose();
  }
  pm.dispose();
  return envs;
}

// ---------------------------------------------------------------------- loading
const prog = { done: 0, total: 1, cb: null };
const tick = () => { prog.done++; if (prog.cb) prog.cb(prog.done / prog.total); };
function loadTexture(url) {
  return new Promise((res, rej) => new THREE.TextureLoader().load(url, (t) => { tick(); res(t); }, undefined, rej));
}
function loadImage(url) {
  return new Promise((res) => { const i = new Image(); i.onload = () => { tick(); res(i); }; i.onerror = () => { tick(); res(null); }; i.src = url; });
}
export function loadGLB(url, onFrac) {
  return new Promise((res, rej) => new GLTFLoader().load(url, (g) => { tick(); res(g); }, (e) => { if (e.total && onFrac) onFrac(e.loaded / e.total); }, rej));
}

export async function loadWorld(onProgress) {
  world = await fetch('./assets/world.json').then((r) => r.json());
  LM = world.lmRange;
  aniso = Math.min(8, renderer.capabilities.getMaxAnisotropy());
  // five 4096-pixel light maps are ~450 MB on the GPU: only where there is clearly room for them (or with ?high)
  const small = !params.has('high') && (LOW || renderer.capabilities.maxTextureSize < 8192 || (navigator.deviceMemory && navigator.deviceMemory < 8) || params.has('2k'));
  prog.total = 2 + world.atlases.length + 7; prog.cb = onProgress;
  let glbFrac = 0;
  const [gltf, probeImg, ...lms] = await Promise.all([
    loadGLB('./assets/mall.glb', (f) => { glbFrac = f; if (onProgress) onProgress((prog.done + f * 3) / (prog.total + 3)); }),
    loadImage('./assets/probes.webp'),
    ...world.atlases.map((a) => loadTexture(`./assets/lightmap_${a}${small ? '_2k' : ''}.webp`)),
  ]);
  world.atlases.forEach((a, i) => {
    const lm = lms[i];
    lm.flipY = false; lm.channel = 1; lm.colorSpace = THREE.SRGBColorSpace; lm.generateMipmaps = false; lm.minFilter = THREE.LinearFilter;
    lightMaps[a] = lm;
  });
  G.uSunDir.value.set(...world.sun).normalize();
  const sea = world.shore && world.shore.sea, pool = world.mall && world.mall.fountain;
  if (sea) G.uShore.value.set(sea.z0, sea.level, sea.a, sea.b);
  if (pool) G.uPool.value.set(pool.p[0], pool.p[2], pool.r, pool.y);
  const envs = buildEnvs(probeImg, world.probes);
  const root = gltf.scene;
  root.updateMatrixWorld(true);

  for (const [name, def] of Object.entries(world.zones)) {
    const z = zones[name] = { name, def, group: new THREE.Group(), meshes: [], invRot: new THREE.Matrix3(), parts: {} };
    z.group.name = name;
    z.probe = world.probes && world.probes.probes ? world.probes.probes[def.probe] : null;
    z.env = envs[def.probe] || null;
    for (const part of def.parts) {
      const node = root.getObjectByName(`${name}__${part}`);
      if (!node) { console.warn('missing', name, part); continue; }
      const list = [];
      node.traverse((o) => { if (o.isMesh) list.push(o); });
      for (const o of list) {
        o.material = convert(o.material, part, z, lightMaps[def.atlas]);
        if (part === 'glass') o.renderOrder = 5;
        if (o.material.name === 'ocean') o.renderOrder = 4;
        if (o.material.isShaderMaterial && o.material.uniforms.tMirror) mirror.sheets.push(o);
        if (def.cluster === 'shore' && (part === 'props' || part === 'baked')) o.layers.enable(2);     // these throw shadows in the sun
        z.meshes.push(o);
      }
      z.parts[part] = node;
      z.group.add(node);
    }
    z.group.visible = false;
    scene.add(z.group);
  }
  // whatever is left are free-standing objects
  for (const node of [...root.children]) {
    extras[node.name] = node;
    root.remove(node);
  }
  buildSky();
  resize();
  return world;
}

// Give a free-standing object (a door, the lift car's doors) the lighting of a zone.
export function adopt(node, zoneName, opts = {}) {
  const z = zones[zoneName];
  node.traverse((o) => {
    if (!o.isMesh) return;
    const src = o.material;
    if (src.emissiveIntensity > 0 && src.emissive.getHex() && !src.map) {
      o.material = new THREE.MeshBasicMaterial({ color: src.emissive.clone().multiplyScalar(src.emissiveIntensity * (EMIT_GAIN[src.name] ?? 0.4)) });
      return;
    }
    const m = src.clone();
    m.envMap = z ? z.env : null;
    if (src.vertexColors) patch(m, z, Object.assign(src.map ? { macro: 0.1 } : surfaceOf(src.name || ''), { vlight: true, noBox: true, specOcc: 1.4, rim: 0.16, ibl: zoneName === 'lift' }));
    else patch(m, z, Object.assign(src.map ? { macro: 0.1 } : surfaceOf(src.name || ''), { ibl: true, noBox: true, specOcc: 3, rim: 0.12 }));     // no baked light of its own: lit by the room's probe
    if (z) (z.adopted = z.adopted || []).push(o);
    if (opts.ibl != null) m.envMapIntensity = opts.ibl;
    o.material = m;
  });
  return node;
}

// A thing that moves between rooms (the lift) takes its reflections, and some of its light, from the room it is in.
export function setZoneLight(name, from, gain) {
  const z = zones[name], src = zones[from] || z;
  if (!z) return;
  const each = (o) => {
    for (const m of Array.isArray(o.material) ? o.material : [o.material]) {
      if (m.isMeshStandardMaterial && src.env) m.envMap = src.env;
      if (m.userData.u && m.defines && m.defines.IBL_DIFFUSE) m.userData.u.uSurf.value.z = gain;
    }
  };
  z.meshes.forEach(each); (z.adopted || []).forEach(each);
}

// ----------------------------------------------------- repeating (endless) zones
export class Repeater {
  // Draws a cell zone many times over, on a grid: i along +x, j along -z (the build's +y).
  constructor(zone, ni, nj) {
    this.zone = zone; this.ni = ni; this.nj = nj;
    this.px = zone.def.period[0]; this.py = zone.def.period[1];
    this.inst = [];
    const count = (2 * ni + 1) * (2 * nj + 1);
    for (const o of zone.meshes) {
      const im = new THREE.InstancedMesh(o.geometry, o.material, count);
      im.frustumCulled = false; im.renderOrder = o.renderOrder;
      im.matrixAutoUpdate = false;
      o.parent.add(im); o.visible = false;
      this.inst.push(im);
    }
    this.layout(() => false);
  }
  // put copies at these [x, z] places (in the zone group's space); the rest are not drawn
  place(list) {
    const m = new THREE.Matrix4(), n = Math.min(list.length, this.inst[0] ? this.inst[0].instanceMatrix.count : 0);
    for (const im of this.inst) {
      for (let k = 0; k < n; k++) im.setMatrixAt(k, m.makeTranslation(list[k][0], 0, list[k][1]));
      im.count = n;
      im.instanceMatrix.needsUpdate = true;
    }
  }
  layout(hidden) {
    const m = new THREE.Matrix4(), zero = new THREE.Matrix4().makeScale(0, 0, 0);
    let k = 0;
    for (let i = -this.ni; i <= this.ni; i++) for (let j = -this.nj; j <= this.nj; j++) {
      if (hidden(i, j)) m.copy(zero); else m.makeTranslation(i * this.px, 0, -j * this.py);
      for (const im of this.inst) im.setMatrixAt(k, m);
      k++;
    }
    for (const im of this.inst) im.instanceMatrix.needsUpdate = true;
  }
}

// -------------------------------------------------------------------------- sky
export const HAZE = new THREE.Color(0.62, 0.70, 0.74);
function buildSky() {
  const geo = new THREE.SphereGeometry(4000, 32, 16);
  const pos = geo.attributes.position, col = new Float32Array(pos.count * 3);
  const zenith = new THREE.Color(0.30, 0.48, 0.82), c = new THREE.Color();
  const sun = new THREE.Vector3(...world.sun).normalize(), v = new THREE.Vector3();
  for (let i = 0; i < pos.count; i++) {
    v.fromBufferAttribute(pos, i).normalize();
    const h = Math.max(0, v.y);
    c.copy(HAZE).lerp(zenith, Math.pow(h, 0.5));
    const s = Math.max(0, v.dot(sun));
    c.lerp(new THREE.Color(3.2, 2.9, 2.3), Math.pow(s, 30) * 0.9);
    col.set([c.r * 1.25, c.g * 1.25, c.b * 1.25], i * 3);
  }
  geo.setAttribute('color', new THREE.BufferAttribute(col, 3));
  const sky = new THREE.Mesh(geo, new THREE.MeshBasicMaterial({ vertexColors: true, side: THREE.BackSide, fog: false, depthWrite: false }));
  sky.renderOrder = -10;
  sky.frustumCulled = false;
  scene.add(sky);
  dyn.sky = sky;
}

// ------------------------------------------------------------------------ signs
// Words look like English until you try to read them. Then they become shapes.
export function symbol(ctx, kind, cx, cy, s) {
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
const LETTERS = 'ABCDEFGHJKLMNPRSTUVXYZ', KINDS = ['circle', 'square', 'cross', 'waves', 'star', 'triangle'];
function glyphRow(g, x0, x1, cy, size, shapes, rnd, weight = 700) {
  const step = size * 0.86;
  for (let x = x0 + step * 0.5; x < x1 - step * 0.3; x += step) {
    if (rnd() < 0.14) continue;           // word gaps
    g.save(); g.translate(x, cy);
    if (shapes) { g.lineWidth = Math.max(1.5, size * 0.1); symbol(g, KINDS[Math.floor(rnd() * KINDS.length)], 0, 0, size * 0.33); }
    else {
      g.font = `${weight} ${size}px "Helvetica Neue", Helvetica, Arial, sans-serif`;
      const r = rnd();
      g.scale(r < 0.28 ? -1 : 1, r > 0.8 ? -1 : 1);                       // some mirrored, some upside down
      const a = LETTERS[Math.floor(rnd() * LETTERS.length)], b = LETTERS[Math.floor(rnd() * LETTERS.length)];
      const cut = (rnd() * 0.3 - 0.07) * size;
      g.save(); g.beginPath(); g.rect(-size, -size, size * 2, size + cut); g.clip(); g.fillText(a, 0, size * 0.05); g.restore();
      g.save(); g.beginPath(); g.rect(-size, cut, size * 2, size); g.clip(); g.fillText(b, 0, size * 0.05); g.restore();   // bottom half of another letter
    }
    g.restore();
  }
}
export function signTexture(w, h, color, shapes, seed, kind = 'shop') {
  let s = seed * 9301 + 49297;
  const rnd = () => ((s = (s * 9301 + 49297) % 233280) / 233280);
  const c = document.createElement('canvas');
  const H = kind === 'menu' || kind === 'board' ? 192 : 128;
  c.height = H; c.width = Math.min(1024, Math.round(H * w / h));
  const g = c.getContext('2d');
  const css = `rgb(${color.map((v) => Math.round(Math.min(1, v) * 255)).join(',')})`;
  g.lineCap = 'round'; g.lineJoin = 'round'; g.textAlign = 'center'; g.textBaseline = 'middle';
  if (kind === 'menu' || kind === 'board') {
    g.fillStyle = kind === 'menu' ? '#16130f' : '#05070a'; g.fillRect(0, 0, c.width, H);
    g.strokeStyle = g.fillStyle = css;
    const rows = kind === 'menu' ? 6 : 7, colsN = kind === 'menu' ? 3 : 1;
    for (let cc = 0; cc < colsN; cc++) for (let r = 0; r < rows; r++) {
      const x0 = 10 + cc * c.width / colsN, x1 = (cc + 1) * c.width / colsN - 14, cy = (r + 0.62) * H / rows;
      const size = r === 0 && kind === 'menu' ? 22 : 15;
      glyphRow(g, x0, x0 + (x1 - x0) * (0.45 + rnd() * 0.3), cy, size, shapes, rnd, 600);
      glyphRow(g, x1 - 46, x1, cy, size, shapes, rnd, 600);
    }
  } else {
    if (kind === 'exit' || kind === 'small') { g.fillStyle = kind === 'exit' ? '#0a1f10' : '#14110c'; g.fillRect(0, 0, c.width, H); }
    g.strokeStyle = g.fillStyle = css; g.shadowColor = css; g.shadowBlur = 12;
    glyphRow(g, 6, c.width - 6, H / 2, kind === 'shop' ? 86 : 78, shapes, rnd);
  }
  const t = new THREE.CanvasTexture(c); t.colorSpace = THREE.SRGBColorSpace; t.anisotropy = 4;
  return t;
}

let signSeed = 1;
export function buildSigns(zone, offset) {
  const out = [];
  for (const s of zone.def.signs || []) {
    const geo = new THREE.PlaneGeometry(s.w, s.h);
    const seed = signSeed++;
    const opaque = s.k !== 'shop';
    const gain = s.k === 'shop' ? 2.6 : s.k === 'menu' ? 1.5 : 1.8;
    const mk = (shapes) => new THREE.Mesh(geo, new THREE.MeshBasicMaterial({
      map: signTexture(s.w, s.h, s.c, shapes, seed, s.k), transparent: true, depthWrite: false, opacity: shapes ? 0 : 1,
      color: new THREE.Color(gain, gain, gain), blending: opaque ? THREE.NormalBlending : THREE.NormalBlending }));
    const words = mk(false), shapes = mk(true);
    const g = new THREE.Group();
    g.add(words, shapes);
    g.position.set(s.p[0] + (offset ? offset.x : 0), s.p[1], s.p[2] + (offset ? offset.z : 0));
    g.rotation.y = s.yaw;
    g.translateZ(0.03);
    g.renderOrder = 3;
    zone.group.add(g);
    const rec = { g, words, shapes, mix: 0, hold: 0, n: new THREE.Vector3(Math.sin(s.yaw), 0, Math.cos(s.yaw)), far: Math.max(9, s.w * 3.2), zone, k: s.k };
    dyn.signs.push(rec); out.push(rec);
  }
  return out;
}

export function setZoneRotation(zone, yaw) {
  zone.group.rotation.y = yaw;
  const c = Math.cos(-yaw), s = Math.sin(-yaw);
  zone.invRot.set(c, 0, s, 0, 1, 0, -s, 0, c);
}

export { THREE };
