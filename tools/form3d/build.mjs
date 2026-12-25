// node build.mjs: writes the movements the app loads, in HealthyAthlete/Form3D.
import fs from 'node:fs';
import { Rig, BONES, locals } from './rig.mjs';
import { makeMoves } from './moves.mjs';
import { load } from './body.mjs';
import { add, sub, mul, quat, len } from './math.mjs';

const out = new URL('../../HealthyAthlete/Form3D/', import.meta.url); fs.mkdirSync(out, { recursive: true });
const body = load(), rig = new Rig(body.joints, body.palm), r = (v, d = 4) => +v.toFixed(d);
const FRAMES = 17;

// ---- Forms.json + Forms.bin: every movement, sampled from one end of the rep to the other.
const numbers = []; // blocks of bytes
let offset = 0; const push = b => { numbers.push(b); const at = offset; offset += b.length; return at; };
const turn = q => Buffer.from(new Int16Array(q.map(v => Math.round(v * 32767))).buffer), floats = v => Buffer.from(new Float32Array(v).buffer);
const near = (a, b) => dotq(a, b) < 0 ? b.map(v => -v) : b, dotq = (a, b) => a.reduce((s, v, i) => s + v * b[i], 0);
let bad = 0;
const forms = makeMoves(rig).map(m => {
  const frames = Array.from({ length: FRAMES }, (_, i) => m.pose(i / (FRAMES - 1))), solved = frames.map(f => rig.solve(f.spec)), pts = solved.flatMap(s => Object.values(s.P));
  solved.forEach((s, i) => s.slip.forEach(t => { if (parseFloat(t.split(' ')[1]) > 1.5) { bad++; console.warn(m.id, i, t); } }));
  const turns = solved.map(locals); for (let i = 1; i < FRAMES; i++) turns[i] = turns[i].map((q, b) => near(turns[i - 1][b], q));
  const motion = push(Buffer.concat(solved.map((s, i) => Buffer.concat([floats(s.P.pelvis), ...turns[i].map(turn)]))));
  const props = frames[0].props.map((q, k) => {
    const all = frames.map(f => f.props[k]); let qs = all.map(a => quat(a.R)); for (let i = 1; i < FRAMES; i++) qs[i] = near(qs[i - 1], qs[i]);
    const still = all.every((a, i) => len(sub(a.p, q.p)) < 5e-4 && Math.abs(dotq(qs[i], qs[0])) > 0.999998 && Math.abs((a.s ?? 1) - (q.s ?? 1)) < 1e-3);
    if (all.some(a => JSON.stringify(a.part) !== JSON.stringify(q.part)) && !Object.values(q.part).flat().every((v, i) => all.every(a => Math.abs(Object.values(a.part).flat()[i] - v) < 0.012))) { bad++; console.warn(m.id, 'part', k, 'changes size', q.part); }
    const [kind, size] = Object.entries(q.part)[0], base = { kind, size: [size].flat().map(v => r(v)), color: q.color };
    return still ? { ...base, at: q.p.map(v => r(v)), turn: qs[0].map(v => r(v, 5)), ...(q.s ? { stretch: r(q.s) } : {}) }
      : { ...base, track: push(Buffer.concat(all.map((a, i) => Buffer.concat([floats([...a.p, a.s ?? 1]), turn(qs[i])])))) };
  });
  const lo = [0, 1, 2].map(i => Math.min(...pts.map(p => p[i]))), hi = [0, 1, 2].map(i => Math.max(...pts.map(p => p[i])));
  return { id: m.id, title: m.title, main: m.on, helping: m.also ?? [], cues: m.cues, avoid: m.avoid, yaw: m.yaw, lift: !!m.lift, start: m.start ?? 0, style: m.hold ? 'hold' : m.even ? 'even' : m.fast ? 'fast' : 'rep',
    center: mul(add(lo, hi), 0.5).map(v => r(v, 3)), size: r(Math.max(...sub(hi, lo)) + 0.3, 3), motion, props };
});
fs.writeFileSync(new URL('Forms.json', out), '{"frames":' + FRAMES + ',"forms":[\n' + forms.map(f => JSON.stringify(f)).join(',\n') + '\n]}\n');
fs.writeFileSync(new URL('Forms.bin', out), Buffer.concat(numbers));
console.log(forms.length, 'movements,', bad, 'problems');
