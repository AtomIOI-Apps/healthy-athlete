// node makebody.mjs <folder with the MakeHuman files>: writes Figure.bin and Figure.json, the figure every movement uses.
// The source is MakeHuman's CC0 base mesh; see README.md for the files and where they come from.
import fs from 'node:fs';
import path from 'node:path';
import { add, sub, mul, len, norm, cross, dot } from './math.mjs';
import { BONES, INDEX, Rig, locals } from './rig.mjs';
import { MUSCLES, paint } from './muscles.mjs';
import { normals } from './body.mjs';

const dir = process.argv[2], read = f => fs.readFileSync(path.join(dir, f), 'utf8');
const verts = [], faces = []; let group = '';
for (const line of read('base.obj').split('\n')) {
  const w = line.trim().split(/\s+/);
  if (w[0] === 'v') verts.push(w.slice(1, 4).map(Number));
  else if (w[0] === 'g') group = w[1];
  else if (w[0] === 'f' && ['body', 'helper-l-eye', 'helper-r-eye'].includes(group)) faces.push(w.slice(1).map(v => parseInt(v) - 1));
}
for (const f of ['caucasian-male-young.target', 'universal-male-young-maxmuscle-averageweight.target', 'male-young-maxmuscle-averageweight-idealproportions.target'])
  for (const line of read(f).split('\n')) {
    const w = line.trim().split(/\s+/); if (w.length !== 4 || w[0] === '#') continue;
    const v = verts[+w[0]]; for (let i = 0; i < 3; i++) v[i] += +w[i + 1];
  }

const used = [...new Set(faces.flat())].sort((a, b) => a - b), index = new Map(used.map((v, i) => [v, i]));
const lo = Math.min(...used.map(v => verts[v][1])), hi = Math.max(...used.map(v => verts[v][1])), scale = 1.8 / (hi - lo);
const place = v => [v[0] * scale, (v[1] - lo) * scale, v[2] * scale];
const skel = JSON.parse(read('default.mhskel')), joint = name => { const ids = skel.joints[name]; return place(mul(ids.reduce((s, i) => add(s, verts[i]), [0, 0, 0]), 1 / ids.length)); };
const head = b => joint(skel.bones[b].head), tail = b => joint(skel.bones[b].tail), avg = (...p) => mul(p.reduce(add), 1 / p.length);
const joints = {
  pelvis: head('spine05'), lumbar: head('spine04'), thorax: head('spine02'), neck: head('neck01'), head: head('head'),
  clavicleL: head('clavicle.L'), upperArmL: head('upperarm01.L'), foreArmL: head('lowerarm01.L'), foreArmTwistL: head('lowerarm02.L'), handL: head('wrist.L'),
  fingers1L: avg(head('finger2-1.L'), head('finger3-1.L'), head('finger4-1.L'), head('finger5-1.L')),
  fingers2L: avg(head('finger2-2.L'), head('finger3-2.L'), head('finger4-2.L'), head('finger5-2.L')), thumbL: head('finger1-1.L'),
  thighL: head('upperleg01.L'), shinL: head('lowerleg01.L'), footL: head('foot.L'), toesL: avg(head('toe2-1.L'), head('toe3-1.L')),
};
for (const k of ['pelvis', 'lumbar', 'thorax', 'neck', 'head']) joints[k][0] = 0;
// MakeHuman has far more bones than the movements need, so its weights are added up per bone here.
const bone = name => {
  const m = name.match(/^(.*)\.([LR])$/), n = m ? m[1] : name, s = m ? m[2] : '';
  if (['root', 'spine05'].includes(n) || n === 'pelvis') return 'pelvis';
  if (['spine04', 'spine03'].includes(n)) return 'lumbar';
  if (['spine02', 'spine01', 'breast'].includes(n)) return 'thorax';
  if (['clavicle', 'shoulder01'].includes(n)) return 'clavicle' + s;
  if (n.startsWith('neck')) return 'neck';
  if (n.startsWith('upperarm')) return 'upperArm' + s;
  if (n === 'lowerarm01') return 'foreArm' + s; if (n === 'lowerarm02') return 'foreArmTwist' + s;
  if (n === 'wrist' || n.startsWith('metacarpal')) return 'hand' + s;
  if (n.startsWith('finger1')) return 'thumb' + s;
  if (/^finger\d-1/.test(n)) return 'fingers1' + s; if (/^finger/.test(n)) return 'fingers2' + s;
  if (n.startsWith('upperleg')) return 'thigh' + s; if (n.startsWith('lowerleg')) return 'shin' + s;
  if (n === 'foot') return 'foot' + s; if (n.startsWith('toe')) return 'toes' + s;
  return 'head';
};
const weights = used.map(() => ({}));
for (const [name, list] of Object.entries(JSON.parse(read('default_weights.mhw')).weights))
  for (const [v, w] of list) { const i = index.get(v); if (i != null) { const b = bone(name); weights[i][b] = (weights[i][b] ?? 0) + w; } }
const skin = weights.map((w, i) => {
  let top = Object.entries(w).sort((a, b) => b[1] - a[1]).slice(0, 4); if (!top.length) top = [['head', 1]];
  const sum = top.reduce((s, t) => s + t[1], 0); return top.map(([b, x]) => [INDEX[b], x / sum]);
});
const p = used.map(v => place(verts[v]));
const tris = faces.flatMap(f => { const q = f.map(v => index.get(v)); return q.length === 4 ? [[q[0], q[1], q[2]], [q[0], q[2], q[3]]] : [q]; });
const { groups, shorts } = paint({ p, tris, skin, joints });
// Cloth stands off the skin a little.
{ const n = normals(p, tris); shorts.forEach((s, i) => { if (s) p[i] = add(p[i], mul(n[i], 0.006)); }); }
// Out of the palm: at right angles to the hand and to the line across the knuckles.
const across = sub(head('finger2-1.L'), head('finger5-1.L')), along = sub(joints.fingers1L, joints.handL);
let palm = norm(cross(along, across)); if (palm[1] > 0) palm = mul(palm, -1);
const body = { p, tris, skin, groups, shorts, joints, palm };
const out = new URL('../../HealthyAthlete/Form3D/', import.meta.url); fs.mkdirSync(out, { recursive: true });
const r = v => +v.toFixed(5), rig = new Rig(joints, palm), n = p.length;

// Figure.bin: "HAF1", number of points and of triangles, then positions, triangles, bones, weights, muscles, shares, shorts.
const bones = new Uint8Array(n * 4), parts = new Uint8Array(n * 4), muscles = new Uint8Array(n * 3).fill(255), shares = new Uint8Array(n * 3);
skin.forEach((s, i) => { let left = 255; s.forEach(([b, w], k) => { const q = Math.min(left, Math.round(w * 255)); bones[i * 4 + k] = b; parts[i * 4 + k] = q; left -= q; }); parts[i * 4] += left; });
groups.forEach((g, i) => g.forEach(([m, w], k) => { muscles[i * 3 + k] = m; shares[i * 3 + k] = Math.round(w * 255); }));
fs.writeFileSync(new URL('Figure.bin', out), Buffer.concat([Buffer.from('HAF1'), ...[new Uint32Array([n, tris.length]), new Float32Array(p.flat()), new Uint16Array(tris.flat()),
  bones, parts, muscles, shares, new Uint8Array(shorts.map(s => s * 255))].map(a => Buffer.from(a.buffer))]));

// Figure.json: the bones, and how they turn to stand relaxed with the arms a little away from the body.
const stand = rig.solve({ pelvis: { p: [0, rig.rest.pelvis[1] - 0.004, 0] }, leg: { ankle: [0.135, rig.ankle, 0], yaw: 8, knee: [0.2, 0, 1] },
  arm: { point: add(rig.rest.upperArmL, [0.2, -(rig.upperArm + rig.foreArm) * 0.92, 0.03]), dir: [0.12, -1, 0.08], palm: [-1, 0, 0.1], elbow: [0.3, 0, -1], curl: 0.22 } });
fs.writeFileSync(new URL('Figure.json', out), JSON.stringify({ muscles: MUSCLES, palm: palm.map(r),
  bones: BONES.map(b => ({ name: b.name, parent: BONES.findIndex(q => q.name === b.parent), rest: rig.rest[b.name].map(r) })),
  stand: { root: stand.P.pelvis.map(r), turns: locals(stand).map(q => q.map(r)) } }) + '\n');
console.log(n, 'points', tris.length, 'triangles');
