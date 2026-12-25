// Gym equipment from simple shapes. Every part: {part, color, p, R, s?}; rods and pills stand along Y.
import { add, sub, mul, mad, len, norm, I, mm, rx, rz, app, basis } from './math.mjs';

const UP = [0, 1, 0];
/** A rotation that lays Y along `axis`. */
export const along = axis => { const y = norm(axis), h = Math.abs(y[1]) > 0.9 ? [1, 0, 0] : UP, b = basis(y, h); return [b[1], b[0], mul(b[2], -1)]; };
export const rod = (p, axis, r, h, color = 'steel') => ({ part: { rod: [r, h] }, color, p, R: along(axis) });
export const pill = (p, axis, r, h, color = 'pad') => ({ part: { pill: [r, h] }, color, p, R: along(axis) });
export const box = (p, size, color = 'dark', R = I) => ({ part: { box: size }, color, p, R });
/** A straight piece between two points. It's 1 m long and stretched by `s`, so its length can change during the movement. */
export const link = (a, b, r = 0.02, color = 'dark') => ({ part: { rod: [r, 1] }, color, p: mul(add(a, b), 0.5), R: along(sub(b, a)), s: len(sub(b, a)) });
export const cable = (a, b) => link(a, b, 0.005, 'cable');

const X = [1, 0, 0];
export const barbell = (c, { plate = 0.225, axis = X, half = 0.8 } = {}) => [
  rod(c, axis, 0.014, half * 2 + 0.14),
  ...[-1, 1].flatMap(s => [rod(mad(c, axis, s * (half - 0.02)), axis, plate, 0.045, 'plate'), rod(mad(c, axis, s * (half + 0.022)), axis, plate * 0.72, 0.035, 'dark'),
    rod(mad(c, axis, s * (half - 0.055)), axis, 0.03, 0.02)]),
];
export const dumbbell = (c, axis = X) => [rod(c, axis, 0.015, 0.16),
  ...[-1, 1].map(s => rod(mad(c, axis, s * 0.105), axis, 0.058, 0.075, 'plate'))];
/** A handle at the end of a cable. */
export const handle = (c, axis = X, l = 0.15) => rod(c, axis, 0.016, l);
/** A padded bench: `from` and `to` are the middle of the pad's top at each end. */
export function pad(from, to, width = 0.28, thick = 0.07) {
  const d = sub(to, from), z = norm(d), x = X, y = [z[1] * x[2] - z[2] * x[1], z[2] * x[0] - z[0] * x[2], z[0] * x[1] - z[1] * x[0]];
  const up = y[1] < 0 ? mul(y, -1) : y, R = [x, up, y[1] < 0 ? mul(z, -1) : z];
  return box(mad(mul(add(from, to), 0.5), up, -thick / 2), [width, thick, +len(d).toFixed(3)], 'pad', R);
}
/** Legs from the floor up to a height. */
export const post = (x, z, h, r = 0.025) => rod([x, h / 2, z], UP, r, h, 'dark');
export const flatBench = (z0, z1, h = 0.43) => [pad([0, h, z0], [0, h, z1]), ...[z0 + 0.12, z1 - 0.12].flatMap(z => [post(0, z, h - 0.07), box([0, 0.02, z], [0.42, 0.04, 0.05])])];
/** The column a cable comes out of. */
export const tower = (x, z, h = 2.1) => [box([x, h / 2, z], [0.12, h, 0.1]), box([x, 0.03, z], [0.5, 0.06, 0.3]), box([x, 0.45, z], [0.2, 0.6, 0.14], 'plate')];
export const pulley = p => rod(p, X, 0.045, 0.03, 'steel');
