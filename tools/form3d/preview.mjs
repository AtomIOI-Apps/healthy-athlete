// node preview.mjs out.png [id…]: a sheet with the start, middle and end of each movement.
import fs from 'node:fs';
import { Rig } from './rig.mjs';
import { makeMoves } from './moves.mjs';
import { Canvas, shape } from './raster.mjs';
import { add, app } from './math.mjs';
import { load, skin } from './body.mjs';
import { framing, distance, LENS } from './frame.mjs';

export const COLORS = { steel: [190, 200, 205], dark: [70, 80, 84], pad: [44, 52, 58], plate: [52, 120, 98], cable: [150, 160, 160] };
const place = (tris, R, p, c, s) => tris.map(t => ({ v: t.map(v => add(app(R, s ? [v[0], v[1] * s, v[2]] : v), p)), c }));
export const propTris = props => props.flatMap(q => place(shape(q.part), q.R, q.p, COLORS[q.color], q.s));
const [out, ...ids] = process.argv.slice(2);
const body = load(), rig = new Rig(body.joints, body.palm), moves = makeMoves(rig).filter(m => !ids.length || ids.includes(m.id));
const S = +(process.env.SIZE ?? 230), views = (process.env.VIEWS ?? '0,1').split(',').map(Number), per = Math.max(1, Math.floor((process.env.WIDE ?? 1840) / (S * views.length)));
const img = new Canvas(S * views.length * per, S * Math.ceil(moves.length / per));
moves.forEach((m, k) => {
  const frames = Array.from({ length: 9 }, (_, i) => m.pose(i / 8));
  const slips = new Set();
  const solved = frames.map((f, i) => { const s = rig.solve(f.spec); s.slip.forEach(t => slips.add(`${i}:${t}`)); return s; });
  if (slips.size) console.log(m.id, [...slips].join(' '));
  const { center, size } = framing(body, m, frames, solved), eye = distance(size), span = 2 * LENS.tan * eye;
  views.forEach((u, j) => {
    const i = Math.round(u * 8), tris = [...propTris(frames[i].props), ...skin(body, solved[i], m), ...place(shape({ rod: [1.1, 0.004] }), [[1,0,0],[0,1,0],[0,0,1]], [center[0], -0.004, center[2]], [30, 46, 40])];
    img.draw(tris, { x: ((k % per) * views.length + j) * S, y: Math.floor(k / per) * S, w: S - 2, h: S - 2, yaw: +(process.env.YAW ?? m.yaw), pitch: LENS.pitch, center, span, eye });
  });
  console.log(`${Math.floor(k / per) + 1}.${k % per + 1} ${m.id}`);
});
fs.writeFileSync(out, img.png());
