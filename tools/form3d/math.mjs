// Small vector, matrix and quaternion helpers. Y is up, the figure faces +Z, its left is +X. Meters.
export const V = (x = 0, y = 0, z = 0) => [x, y, z];
export const add = (a, b) => [a[0] + b[0], a[1] + b[1], a[2] + b[2]];
export const sub = (a, b) => [a[0] - b[0], a[1] - b[1], a[2] - b[2]];
export const mul = (a, s) => [a[0] * s, a[1] * s, a[2] * s];
export const mad = (a, b, s) => [a[0] + b[0] * s, a[1] + b[1] * s, a[2] + b[2] * s];
export const dot = (a, b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
export const cross = (a, b) => [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]];
export const len = a => Math.hypot(...a);
export const norm = a => { const l = len(a) || 1; return [a[0] / l, a[1] / l, a[2] / l]; };
export const lerp = (a, b, t) => a + (b - a) * t;
export const mix = (a, b, t) => [lerp(a[0], b[0], t), lerp(a[1], b[1], t), lerp(a[2], b[2], t)];
/** The part of `a` at right angles to the unit vector `n`, as a unit vector. */
export const reject = (a, n) => norm(mad(a, n, -dot(a, n)));
export const rad = d => d * Math.PI / 180;
export const clamp = (x, a, b) => Math.min(b, Math.max(a, x));

// 3×3 matrices are three column vectors.
export const I = [[1, 0, 0], [0, 1, 0], [0, 0, 1]];
export const app = (m, v) => [0, 1, 2].map(i => m[0][i] * v[0] + m[1][i] * v[1] + m[2][i] * v[2]);
export const mm = (a, b) => b.map(c => app(a, c));
export const tr = m => [0, 1, 2].map(i => [m[0][i], m[1][i], m[2][i]]);
export function axisAngle(axis, degrees) {
  const [x, y, z] = norm(axis), a = rad(degrees), c = Math.cos(a), s = Math.sin(a), t = 1 - c;
  return [[t * x * x + c, t * x * y + s * z, t * x * z - s * y],
          [t * x * y - s * z, t * y * y + c, t * y * z + s * x],
          [t * x * z + s * y, t * y * z - s * x, t * z * z + c]];
}
export const rx = d => axisAngle([1, 0, 0], d), ry = d => axisAngle([0, 1, 0], d), rz = d => axisAngle([0, 0, 1], d);
/** Axes with the first along `a` and the second as close to `b` as it can be. */
export function basis(a, b) { const x = norm(a), y = reject(b, x); return [x, y, cross(x, y)]; }
/** Turns the pair (a0, b0) onto (a, b). */
export const align = (a0, b0, a, b) => mm(basis(a, b), tr(basis(a0, b0)));
export function quat(m) {
  const [[a, b, c], [d, e, f], [g, h, i]] = m, t = a + e + i;
  let q;
  if (t > 0) { const s = Math.sqrt(t + 1) * 2; q = [(f - h) / s, (g - c) / s, (b - d) / s, s / 4]; }
  else if (a > e && a > i) { const s = Math.sqrt(1 + a - e - i) * 2; q = [s / 4, (d + b) / s, (g + c) / s, (f - h) / s]; }
  else if (e > i) { const s = Math.sqrt(1 + e - a - i) * 2; q = [(d + b) / s, s / 4, (h + f) / s, (g - c) / s]; }
  else { const s = Math.sqrt(1 + i - a - e) * 2; q = [(g + c) / s, (h + f) / s, s / 4, (b - d) / s]; }
  const l = Math.hypot(...q); return q.map(v => v / l);
}
/** The rotation part of `r` about `axis`, in degrees. */
export function twistAbout(r, axis) {
  const q = quat(r), d = dot(q, axis);
  let a = 2 * Math.atan2(d, q[3]) * 180 / Math.PI;
  if (a > 180) a -= 360; if (a < -180) a += 360;
  return a;
}
