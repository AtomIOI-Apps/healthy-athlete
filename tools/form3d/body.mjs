// The figure: loading it, and bending it into a pose.
import fs from 'node:fs';
import { add, sub, mul, app, norm, cross, lerp } from './math.mjs';
import { BONES } from './rig.mjs';
import { MUSCLES } from './muscles.mjs';

const folder = new URL('../../HealthyAthlete/Form3D/', import.meta.url);
export function load() {
  const { bones, palm } = JSON.parse(fs.readFileSync(new URL('Figure.json', folder))), file = fs.readFileSync(new URL('Figure.bin', folder));
  const data = file.buffer.slice(file.byteOffset, file.byteOffset + file.length), [n, t] = new Uint32Array(data, 4, 2);
  let at = 12; const take = (Kind, count, per) => { const a = new Kind(data.slice(at, at += count * per * Kind.BYTES_PER_ELEMENT)); return Array.from({ length: count }, (_, i) => [...a.subarray(i * per, (i + 1) * per)]); };
  const p = take(Float32Array, n, 3), tris = take(Uint16Array, t, 3), b = take(Uint8Array, n, 4), w = take(Uint8Array, n, 4), m = take(Uint8Array, n, 3), s = take(Uint8Array, n, 3), shorts = take(Uint8Array, n, 1);
  const pairs = (keys, shares) => keys.map((row, i) => row.map((k, j) => [k, shares[i][j] / 255]).filter(q => q[1] > 0));
  return { joints: Object.fromEntries(bones.filter(q => !q.name.endsWith('R')).map(q => [q.name, q.rest])), palm, p, tris, skin: pairs(b, w), groups: pairs(m, s), shorts: shorts.map(v => v[0] / 255) };
}
export const normals = (p, tris) => {
  const n = p.map(() => [0, 0, 0]);
  for (const [a, b, c] of tris) { const f = cross(sub(p[b], p[a]), sub(p[c], p[a])); for (const i of [a, b, c]) for (let k = 0; k < 3; k++) n[i][k] += f[k]; }
  return n.map(norm);
};
export const pose = (body, { R, P }) => {
  const rest = BONES.map(({ name }) => { const j = body.joints[name] ?? body.joints[name.slice(0, -1) + 'L']; return name.endsWith('R') ? [-j[0], j[1], j[2]] : j; });
  return body.p.map((v, i) => { let o = [0, 0, 0]; for (const [b, w] of body.skin[i]) o = add(o, mul(add(app(R[BONES[b].name], sub(v, rest[b])), P[BONES[b].name]), w)); return o; });
};
const SKIN = [158, 164, 168], SHORTS = [40, 46, 50], ON = [92, 240, 180], ALSO = [70, 150, 122];
const PALETTE = MUSCLES.map((_, i) => { const h = i * 137.5; return [0, 120, 240].map(o => 130 + 110 * Math.cos((h + o) * Math.PI / 180)); });
export function skin(body, solved, move) {
  const p = solved ? pose(body, solved) : body.p, n = normals(p, body.tris);
  const color = body.groups.map((g, i) => {
    let c = SKIN; c = c.map((v, k) => lerp(v, SHORTS[k], body.shorts[i]));
    for (const [m, w] of g) { const t = move === 'map' ? PALETTE[m] : move?.on.includes(MUSCLES[m]) ? ON : move?.also?.includes(MUSCLES[m]) ? ALSO : null; if (t) c = c.map((v, k) => v + (t[k] - v) * w); }
    return c;
  });
  return body.tris.map(t => ({ v: t.map(i => p[i]), n: t.map(i => n[i]), c: t.map(i => color[i]) }));
}
