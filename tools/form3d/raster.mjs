// A tiny software renderer, for looking at the movements without a Mac.
import zlib from 'node:zlib';
import { sub, cross, norm, dot, mm, rx, ry, app, tr } from './math.mjs';

export class Canvas {
  constructor(w, h, bg = [16, 26, 22]) {
    this.w = w; this.h = h; this.rgb = new Uint8Array(w * h * 3);
    for (let i = 0; i < w * h; i++) this.rgb.set(bg, i * 3);
  }
  /** tris: [{v:[a,b,c], n?:[na,nb,nc], c:[r,g,b] or three of them}] drawn into a rectangle, seen from yaw/pitch. */
  draw(tris, { x, y, w, h, yaw = 35, pitch = 12, center = [0, 0.9, 0], span = 2.2, eye = 1e6 }) {
    const depth = new Float32Array(w * h).fill(-1e9), view = mm(rx(pitch), ry(-yaw)), scale = h / span;
    const light = norm([-0.35, 0.75, 0.6]), rim = norm([0.8, 0.3, -0.5]);
    for (const t of tris) {
      const p = t.v.map(v => { const q = app(view, sub(v, center)), near = scale * eye / (eye - q[2]); return [w / 2 + q[0] * near, h / 2 - q[1] * near, q[2]]; });
      const area = (p[1][0] - p[0][0]) * (p[2][1] - p[0][1]) - (p[2][0] - p[0][0]) * (p[1][1] - p[0][1]);
      if (Math.abs(area) < 1e-6) continue;
      const flat = norm(cross(sub(t.v[1], t.v[0]), sub(t.v[2], t.v[0])));
      const shade = (t.n ?? [flat, flat, flat]).map(n => { const q = app(view, n); return 0.22 + 0.75 * Math.max(0, dot(q, light)) + 0.3 * Math.max(0, dot(q, rim)); });
      const col = Array.isArray(t.c[0]) ? t.c : [t.c, t.c, t.c];
      const x0 = Math.max(0, Math.floor(Math.min(p[0][0], p[1][0], p[2][0]))), x1 = Math.min(w - 1, Math.ceil(Math.max(p[0][0], p[1][0], p[2][0])));
      const y0 = Math.max(0, Math.floor(Math.min(p[0][1], p[1][1], p[2][1]))), y1 = Math.min(h - 1, Math.ceil(Math.max(p[0][1], p[1][1], p[2][1])));
      for (let j = y0; j <= y1; j++) for (let i = x0; i <= x1; i++) {
        const X = i + 0.5, Y = j + 0.5;
        const a = ((p[1][0] - X) * (p[2][1] - Y) - (p[2][0] - X) * (p[1][1] - Y)) / area;
        const b = ((p[2][0] - X) * (p[0][1] - Y) - (p[0][0] - X) * (p[2][1] - Y)) / area, c = 1 - a - b;
        if (a < 0 || b < 0 || c < 0) continue;
        const z = a * p[0][2] + b * p[1][2] + c * p[2][2], k = j * w + i;
        if (z <= depth[k]) continue;
        depth[k] = z;
        const s = a * shade[0] + b * shade[1] + c * shade[2], o = ((y + j) * this.w + x + i) * 3;
        for (let q = 0; q < 3; q++) this.rgb[o + q] = Math.min(255, (a * col[0][q] + b * col[1][q] + c * col[2][q]) * s);
      }
    }
  }
  png() {
    const raw = Buffer.alloc((this.w * 3 + 1) * this.h);
    for (let j = 0; j < this.h; j++) Buffer.from(this.rgb.buffer, j * this.w * 3, this.w * 3).copy(raw, j * (this.w * 3 + 1) + 1);
    const chunk = (type, data) => {
      const b = Buffer.concat([Buffer.from(type), data]), out = Buffer.alloc(b.length + 8);
      out.writeUInt32BE(data.length, 0); b.copy(out, 4); out.writeUInt32BE(zlib.crc32(b) >>> 0, b.length + 4); return out;
    };
    const head = Buffer.alloc(13); head.writeUInt32BE(this.w, 0); head.writeUInt32BE(this.h, 4); head.set([8, 2, 0, 0, 0], 8);
    return Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk('IHDR', head), chunk('IDAT', zlib.deflateSync(raw)), chunk('IEND', Buffer.alloc(0))]);
  }
}

/** Triangles for the simple shapes the app draws with SceneKit. Cylinders and capsules stand along Y. */
export function shape(part) {
  const out = [], push = (a, b, c) => out.push([a, b, c]), quad = (a, b, c, d) => { push(a, b, c); push(a, c, d); };
  if (part.box) {
    const [x, y, z] = part.box.map(v => v / 2), p = (i, j, k) => [i * x, j * y, k * z];
    for (const s of [-1, 1]) {
      const f = (a, b, c, d) => s > 0 ? quad(a, b, c, d) : quad(d, c, b, a);
      f(p(-1, -1, s), p(1, -1, s), p(1, 1, s), p(-1, 1, s));
      f(p(s, -1, 1), p(s, -1, -1), p(s, 1, -1), p(s, 1, 1));
      f(p(-1, s, 1), p(1, s, 1), p(1, s, -1), p(-1, s, -1));
    }
  } else {
    const N = 14, ring = (r, y) => Array.from({ length: N }, (_, i) => [r * Math.cos(i / N * 2 * Math.PI), y, r * Math.sin(i / N * 2 * Math.PI)]);
    const rings = [];
    if (part.ball) { for (let i = 0; i <= 8; i++) rings.push(ring(part.ball * Math.sin(i / 8 * Math.PI), -part.ball * Math.cos(i / 8 * Math.PI))); }
    else {
      const [r, h, r2 = r] = part.rod ?? part.pill;
      if (part.pill) for (let i = 0; i <= 4; i++) rings.push(ring(r * Math.sin(i / 8 * Math.PI), -h / 2 + r - r * Math.cos(i / 8 * Math.PI)));
      else rings.push(ring(0, -h / 2), ring(r, -h / 2));
      if (part.pill) for (let i = 4; i <= 8; i++) rings.push(ring(r * Math.sin(i / 8 * Math.PI), h / 2 - r - r * Math.cos(i / 8 * Math.PI)));
      else rings.push(ring(r2, h / 2), ring(0, h / 2));
    }
    for (let k = 0; k + 1 < rings.length; k++) for (let i = 0; i < N; i++) {
      const j = (i + 1) % N; quad(rings[k][i], rings[k + 1][i], rings[k + 1][j], rings[k][j]);
    }
  }
  return out;
}
