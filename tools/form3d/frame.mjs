// Where the camera stands, so the whole body and everything it moves stays in the picture.
// The numbers match FormScene.swift: a 26° view, looking down by 0.17 rad.
import { shape } from './raster.mjs';
import { skin } from './body.mjs';
import { add, sub, app, mm, rx, ry, mul } from './math.mjs';

const TAN = Math.tan(13 * Math.PI / 180), MARGIN = 1.12, TILT = 0.17 * 180 / Math.PI;
export const distance = size => size / 2 / TAN * MARGIN;
export const LENS = { pitch: TILT, tan: TAN };

export function framing(body, move, frames, solved) {
  const still = k => frames.every(f => JSON.stringify([f.props[k].p, f.props[k].R]) === JSON.stringify([frames[0].props[k].p, frames[0].props[k].R]));
  // Cables and machine arms may run out of the picture; bars, plates and hands may not.
  const held = frames[0].props.flatMap((q, k) => q.s || q.color === 'cable' || still(k) ? [] : [k]), pts = [];
  frames.forEach((f, i) => {
    for (const t of skin(body, solved[i], move)) pts.push(t.v[0]);
    for (const k of held) { const q = f.props[k]; for (const t of shape(q.part)) for (const v of t) pts.push(add(app(q.R, v), q.p)); }
  });
  const lo = [1e9, 1e9, 1e9], hi = [-1e9, -1e9, -1e9];
  for (const p of pts) for (let i = 0; i < 3; i++) { lo[i] = Math.min(lo[i], p[i]); hi[i] = Math.max(hi[i], p[i]); }
  const center = mul(add(lo, hi), 0.5), view = mm(rx(TILT), ry(-move.yaw));
  let d = 0;
  for (const p of pts) { const q = app(view, sub(p, center)); d = Math.max(d, q[2] + Math.max(Math.abs(q[0]), Math.abs(q[1])) / TAN); }
  return { center, size: d * 1.05 * 2 * TAN / MARGIN };
}
