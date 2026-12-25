// Which muscle each point of the resting body belongs to. Names match `Muscle` in AthleteKit.
import { sub, dot, norm, len, mad, cross, clamp } from './math.mjs';
import { BONES } from './rig.mjs';

export const MUSCLES = ['chest', 'frontDelts', 'sideDelts', 'rearDelts', 'biceps', 'triceps', 'forearms', 'abs', 'obliques', 'traps', 'upperBack', 'lats', 'lowerBack', 'glutes', 'quads', 'hamstrings', 'adductors', 'calves'];

/** Where a point sits along a limb (0 to 1), and which way it faces from the middle of it. */
function limb(p, a, b) {
  const d = sub(b, a), l = len(d), axis = norm(d), t = dot(sub(p, a), axis) / l;
  const side = norm(cross([0, 0, 1], axis)), out = side[0] < 0 ? side.map(v => -v) : side, r = norm(sub(p, mad(a, axis, t * l)));
  return { t, front: r[2], out: dot(r, out) };
}

function muscle(p, bones, j) {
  const [x, y, z] = p, has = n => bones[n] ?? 0;
  const arm = has('upperArm'), fore = has('foreArm') + has('foreArmTwist');
  if (has('hand') + has('fingers1') + has('fingers2') + has('thumb') > 0.5 || has('foot') + has('toes') > 0.5) return null;
  if (fore > 0.5) { const f = limb(p, j.foreArmL, j.handL); return f.t > 0.06 && f.t < 0.86 ? 'forearms' : null; }
  const u = limb(p, j.upperArmL, j.foreArmL);
  // The shoulder cap reaches lowest on the outside of the arm.
  const capEnd = 0.34 + 0.24 * u.out - 0.05 * Math.abs(u.front);
  if (x > 0.165 + Math.max(0, 1.46 - y) * 0.42 && y > 1.2 && (arm > 0.3 || has('clavicle') > 0.3)) {
    if (u.t < capEnd && u.out > -0.55) return u.front > 0.42 ? 'frontDelts' : u.front < -0.5 ? 'rearDelts' : 'sideDelts';
    if (arm > 0.4) return u.t > 0.93 ? null : u.front > 0.05 - 0.25 * u.out ? 'biceps' : 'triceps';
  }
  if (arm > 0.6) return u.t > 0.93 ? null : u.front > 0.05 ? 'biceps' : 'triceps';
  const shin = limb(p, j.shinL, j.footL);
  if (has('shin') > 0.5 && y < j.shinL[1]) return shin.t > 0.06 && shin.t < 0.66 && (shin.front < 0.1 || (shin.out < -0.75 && shin.front < 0.45)) ? 'calves' : null;

  const mid = y > 1.2 ? 0.0 : 0.012, back = z < mid - 0.01;
  if (y > 0.86 && !(y < 0.93 && has('thigh') > 0.55 && !back)) {
    if (y > 1.63) return null;
    if (back) {
      const trap = y > 1.475 ? 0.19 - Math.max(0, y - 1.5) * 1.1 : 0.17 * clamp((y - 1.24) / 0.235, 0, 1);
      if (x < trap && y > 1.24) return 'traps';
      if (y > 1.27 + 0.12 * Math.max(0, x - 0.08) && y < 1.475 && x < 0.2 && z < -0.02) return 'upperBack';
      if (y > 1.09 + Math.max(0, 0.11 - x) * 1.5 && y < 1.36) return 'lats';
      if (y < 1.075 - Math.max(0, 0.05 - x) * 0.9) return y > 0.875 && y < 1.075 ? 'glutes' : null;
      if (x < 0.085) return 'lowerBack';
      return 'obliques';
    }
    if (y > 1.5) return z < 0.045 && y < 1.6 ? 'traps' : null;
    if (y > 1.268 + Math.max(0, x - 0.1) * 0.55) return y < 1.497 - 0.25 * Math.max(0, 0.06 - x) && z > 0.03 ? 'chest' : y > 1.46 ? 'traps' : 'lats';
    if (x < 0.074 - Math.max(0, 1.03 - y) * 0.35 && y > 0.955) return 'abs';
    if (y > 1.02 - (x - 0.07) * 0.1 && x > 0.05) return z < 0.035 && y > 1.16 ? 'lats' : 'obliques';
    if (y > 0.96 && z < 0.045 && x > 0.12) return 'glutes';
    if (x > 0.06 + Math.max(0, y - 0.9) * 0.9 && y < 0.985) return 'quads';
    return null;
  }
  const q = limb(p, j.thighL, j.shinL);
  if (q.t > 0.93) return null;
  if (y > 0.862 && q.front < -0.1) return 'glutes';
  if (q.out < -0.5 && q.t < 0.62 && q.front > -0.55 && q.front < 0.8 - q.t * 0.6) return 'adductors';
  if (q.front < -0.18 + (q.out > 0 ? -0.12 : 0.12)) return 'hamstrings';
  return q.t < 0.88 ? 'quads' : null;
}

export function paint({ p, tris, skin, joints }) {
  const near = p.map(() => new Set());
  for (const t of tris) for (let i = 0; i < 3; i++) { near[t[i]].add(t[(i + 1) % 3]); near[t[(i + 1) % 3]].add(t[i]); }
  let w = p.map((v, i) => {
    const bones = {}; for (const [b, x] of skin[i]) { const n = BONES[b].name.replace(/[LR]$/, ''); bones[n] = (bones[n] ?? 0) + x; }
    const m = (bones.head ?? 0) > 0.6 ? null : muscle([Math.abs(v[0]), v[1], v[2]], bones, joints), row = new Float32Array(MUSCLES.length);
    if (m) row[MUSCLES.indexOf(m)] = 1; return row;
  });
  // Soft borders: each point leans toward its neighbors a few times.
  for (let k = 0; k < 2; k++) w = w.map((row, i) => { const o = row.map(v => v * 0.4), n = [...near[i]]; for (const j of n) for (let m = 0; m < o.length; m++) o[m] += w[j][m] * 0.6 / n.length; return o; });
  const groups = w.map(row => [...row].map((v, m) => [m, +v.toFixed(3)]).filter(g => g[1] > 0.06).sort((a, b) => b[1] - a[1]).slice(0, 3));
  // Short shorts, so the figure is dressed.
  const shorts = p.map(([x, y, z], i) => { const hand = skin[i].some(([b]) => /hand|finger|thumb|fore/i.test(BONES[b].name)); return !hand && y < (z < 0.02 ? 1.05 : 1.01) && y > 0.80 + Math.abs(x) * 0.1 ? 1 : 0; });
  return { groups, shorts };
}
