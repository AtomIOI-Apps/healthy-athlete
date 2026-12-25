// How each exercise is done. A movement is a function of u: 0 = where the rep starts, 1 = the far end.
// `lift` says whether going from 0 to 1 is the hard part (a curl) or the way down (a squat).
import { V, add, sub, mul, mad, mix, lerp, norm, app, mm, tr, rx, ry, rz, I, cross, len, reject } from './math.mjs';
import { rod, pill, box, link, cable, barbell, dumbbell, handle, pad, post, flatBench, tower, pulley } from './props.mjs';

const mir = v => [-v[0], v[1], v[2]];
const both = f => [f(1), f(-1)].flat();
const IN = [-1, 0, 0], OUT = [1, 0, 0], FWD = [0, 0, 1], UP = [0, 1, 0], DOWN = [0, -1, 0], BACK = [0, 0, -1];
const sin = d => Math.sin(d * Math.PI / 180), cos = d => Math.cos(d * Math.PI / 180);
/** In the plane of the body's side: 0° = straight down, 90° = forward, 180° = up. */
const swing = d => [0, -cos(d), sin(d)];

export function makeMoves(rig) {
  const A = rig.ankle, REACH = rig.upperArm + rig.foreArm + rig.gripAlong, rest = rig.rest;
  const idle = { point: [0.3, 0.8, 0], dir: DOWN, palm: IN, elbow: BACK };
  /** Where a spot on the resting body ends up. */
  const at = (spec, bone, p) => {
    const { R, P } = rig.solve({ leg: { ankle: [0.1, A, 0] }, arm: idle, ...spec });
    return add(P[bone], app(R[bone], sub(p, rest[bone])));
  };
  const shoulder = spec => at(spec, 'thorax', rest.upperArmL);
  /** Moves the body so that a point of it is at `target` ([null, y, z]; null = leave alone). */
  const pin = (spec, bone, p, target) => {
    const now = at(spec, bone, p), q = spec.pelvis.p.map((v, i) => target[i] == null ? v : v + target[i] - now[i]);
    return { ...spec, pelvis: { ...spec.pelvis, p: q } };
  };
  const feet = (x = 0.13, z = 0, yaw = 10, knee = [0.25, 0, 1]) => ({ ankle: [x, A, z], yaw, knee });
  const standing = (o = {}) => ({ pelvis: { p: [0, rest.pelvis[1] - 0.012, 0], pitch: o.lean ?? 0 }, lumbar: o.lumbar ?? 0, thorax: o.thorax ?? 0, neck: o.neck ?? 0, leg: o.leg ?? feet() });
  /** Up on the balls of the feet by `pitch` degrees; the ball stays on `ball`. */
  const tiptoe = (ball, pitch, yaw = 0) => {
    const v = sub(rest.toesL, rest.footL), R = mm(ry(yaw), rx(pitch));
    return { ankle: sub(ball, app(R, v)), pitch, yaw, toes: -pitch };
  };
  const SEAT = 0.47, SIT = 0.095; // seat height, and hip joint above it
  const seated = (o = {}) => ({
    pelvis: { p: [0, (o.seat ?? SEAT) + SIT + rig.hipDrop, 0], pitch: o.lean ?? 0 }, lumbar: o.lumbar ?? 0, thorax: o.thorax ?? 0, neck: o.neck ?? 0,
    leg: o.leg ?? feet(0.17, 0.42, 8, [0.15, 1, 0.6]),
  });
  /** Lying face up on a pad whose top is at `h`, head toward -Z. `tilt` raises the head end. */
  const DEEP = 0.115; // from the spine to the skin of the back
  const lying = (h = 0.43, tilt = 0, o = {}) => ({
    pelvis: { p: [0, h + DEEP * cos(tilt), DEEP * sin(tilt)], pitch: -90 + tilt }, lumbar: -6, thorax: 0, neck: o.neck ?? 4,
    leg: o.leg ?? { ankle: [0.27, A, 0.36], yaw: 18, knee: [0.35, 1, 0.5] },
  });
  const seat = (h = SEAT, back = null, z = 0) => [
    pad([0, h, z - 0.2], [0, h, z + 0.2], 0.36), post(0, z, h - 0.07, 0.04), box([0, 0.02, z], [0.45, 0.04, 0.5]),
    ...(back == null ? [] : [pad(add([0, h + 0.1, z - DEEP - 0.03], mul([0, cos(back), -sin(back)], 0.0)), add([0, h + 0.1, z - DEEP - 0.03], mul([0, cos(back), -sin(back)], 0.62)), 0.3)]),
  ];
  const gripArm = (p, thumb, elbow, o = {}) => ({ at: p, thumb, elbow, ...o });
  /** The far end of a forearm that turns about a still elbow. */
  const fore = (elbow, dir) => mad(elbow, dir, rig.foreArm + rig.gripAlong);
  const elbowOf = (spec, dir) => mad(shoulder(spec), norm(dir), rig.upperArm);
  const line = p => [p, mir(p)];

  // ---------- Squats and hinges ----------
  const squatBody = (u, { deep = 0.47, lean = 36, w = 0.19, yaw = 18, mid = 0.05, spot }) => {
    const spec = { ...standing({ lean: lerp(3, lean, u), neck: lerp(0, -lean * 0.45, u), leg: { ...feet(w, 0, yaw), knee: [0.42, 0, 1] } }) };
    spec.pelvis.p = [0, lerp(rest.pelvis[1] - 0.02, deep + rig.hipDrop, u), 0];
    return pin(spec, 'thorax', spot, [null, null, mid]);
  };
  const squat = o => u => {
    const front = o.front, spot = o.spot ?? (front ? [0, 1.47, 0.112] : [0, 1.455, -0.115]);
    const spec = squatBody(u, { ...o, spot });
    const c = at(spec, 'thorax', spot), g = add(c, [front ? 0.23 : 0.36, 0, 0]);
    spec.arm = front ? { ...gripArm(add(g, [0, 0.015, 0]), IN, [0.25, 0.25, 1], { dir: [0, 0.75, -0.6], curl: 0.75 }) } : gripArm(g, IN, [0.35, -1, -0.45]);
    return { spec, props: barbell(c) };
  };
  const goblet = u => {
    const spot = [0, 1.27, 0.23], spec = squatBody(u, { deep: 0.44, lean: 24, spot, mid: 0.13, w: 0.21, yaw: 22 }), c = at(spec, 'thorax', spot);
    spec.arm = { point: add(c, [0.06, 0.0, -0.02]), dir: [-0.15, 1, 0.1], palm: [-1, 0, 0.3], elbow: [0.2, -1, 0.2], curl: 0.35 };
    return { spec, props: [rod(c, UP, 0.017, 0.2), rod(add(c, [0, 0.11, 0]), UP, 0.085, 0.08, 'plate'), rod(add(c, [0, -0.11, 0]), UP, 0.085, 0.08, 'plate')] };
  };
  /** Bar hanging from straight arms; the lean and the bar's height set where the hips go. */
  const hang = ({ low, lean0 = 2, lean1, x = 0.24, w = 0.13, yaw = 8, z = 0.115, thumb = IN, top, neck = -0.35, kneeOut = 0.2, over = 0.02, limp = 0.985, make }) => u => {
    const lean = lerp(lean0, lean1, u), y1 = low;
    let spec = { ...standing({ lean, neck: lean * neck, leg: { ...feet(w, -0.05, yaw), knee: [kneeOut, 0, 1] } }) };
    const sh0 = shoulder(spec), drop = Math.sqrt((REACH * limp) ** 2 - (x - rest.upperArmL[0]) ** 2);
    const y0 = top ?? rest.upperArmL[1] - 0.015 - drop, y = lerp(y0, y1, u);
    spec = pin(spec, 'thorax', rest.upperArmL, [null, y + drop, z + over * u]);
    const g = [x, y, z];
    spec.arm = gripArm(g, thumb, [0.6, 0, -1]);
    return { spec, props: make ? make(g) : barbell([0, y, z]) };
  };
  const trapBar = g => { const c = [0, g[1], g[2]]; return [
    ...both(s => [rod([s * g[0], g[1], g[2]], FWD, 0.016, 0.3), link([s * g[0], g[1], g[2] + 0.15], [s * 0.42, g[1], g[2] + 0.33], 0.015, 'steel'), link([s * g[0], g[1], g[2] - 0.15], [s * 0.42, g[1], g[2] - 0.33], 0.015, 'steel'),
      link([s * 0.42, g[1], g[2] + 0.33], [s * 0.62, g[1], g[2]], 0.015, 'steel'), link([s * 0.42, g[1], g[2] - 0.33], [s * 0.62, g[1], g[2]], 0.015, 'steel'),
      rod([s * 0.72, g[1], g[2]], OUT, 0.02, 0.24), rod([s * 0.72, g[1], g[2]], OUT, 0.225, 0.045, 'plate')]),
    ...[1, -1].map(s => link([-0.42, c[1], c[2] + s * 0.33], [0.42, c[1], c[2] + s * 0.33], 0.015, 'steel'))]; };
  const twoDB = (axis = X1) => g => both(s => dumbbell(s === 1 ? g : mir(g), axis));
  const X1 = OUT;
  const goodMorning = u => {
    const spot = [0, 1.455, -0.115], lean = lerp(3, 68, u);
    let spec = standing({ lean, neck: -lean * 0.35, leg: { ...feet(0.16, 0, 10) } });
    spec.pelvis.p = [0, lerp(rest.pelvis[1] - 0.02, 0.90, u), lerp(0, -0.24, u)];
    const c = at(spec, 'thorax', spot); spec.arm = gripArm(add(c, [0.36, 0, 0]), IN, [0.35, -1, -0.6]);
    return { spec, props: barbell(c) };
  };

  // ---------- One leg at a time ----------
  const split = ({ front = 0.42, back = -0.42, drop = 0.36, lean = 8, raised = 0, arms = 'db' }) => u => {
    const spec = standing({ lean: lerp(lean * 0.6, lean, u), neck: -lean * 0.4 });
    spec.pelvis.p = [0, rest.pelvis[1] - 0.09 - drop * u, lerp(0.0, 0.03, u) + (raised ? 0.12 : 0)];
    const rear = raised ? { ankle: [-0.12, raised + 0.07, back - 0.16], pitch: 125, knee: [-0.1, -0.6, 1], toes: 0 } : { ...tiptoe([-0.12, 0.025, back], lerp(42, 52, u)), knee: [-0.05, -0.3, 1] };
    spec.legs = { L: { ankle: [0.12, A, front], yaw: 4, knee: [0.06, 0.2, 1] }, R: rear };
    const g = add(shoulder(spec), [0.09, -REACH * 0.98, 0.0]);
    spec.arm = gripArm(g, FWD, [0.3, 0, -1]);
    return { spec, props: [...both(s => dumbbell(s === 1 ? g : mir(g), FWD)), ...(raised ? [box([0, raised - 0.035, back - 0.2], [0.9, 0.07, 0.3], 'pad'), ...both(s => post(s * 0.35, back - 0.2, raised - 0.07))] : [])] };
  };
  const stepUp = u => {
    const h = 0.4, spec = standing({ lean: lerp(26, 3, u), neck: lerp(-10, 0, u) });
    spec.pelvis.p = [0, lerp(rest.pelvis[1] - 0.06, rest.pelvis[1] + h - 0.02, u), lerp(-0.12, 0.27, u)];
    spec.legs = { L: { ankle: [0.11, h + A, 0.25], yaw: 3, knee: [0.05, 0.3, 1] },
      R: { ankle: mix([-0.11, A + 0.03, -0.22], [-0.11, h + A + 0.03, 0.17], u), pitch: lerp(20, 8, u), toes: lerp(-20, -8, u), knee: [-0.05, 0.1, 1] } };
    spec.legs.R.ankle[2] -= Math.sin(u * Math.PI) * 0.09;
    const g = add(shoulder(spec), [0.09, -REACH * 0.98, 0]); spec.arm = gripArm(g, FWD, [0.3, 0, -1]);
    return { spec, props: [...both(s => dumbbell(s === 1 ? g : mir(g), FWD)), box([0, h / 2, 0.34], [0.6, h, 0.45])] };
  };

  // ---------- Leg machines ----------
  const incline = (o) => u => { // leg press: the sled slides away along a 45° rail
    const d = norm([0, 1, 1]), hip = [0, 0.42, 0], spec = { pelvis: { p: hip, pitch: -48 + 0 }, lumbar: 8, thorax: 4, neck: 14 };
    const far = lerp(0.82, 0.43, u), c = add(add(hip, mul(d, far)), mul([0, 1, -1], 0.02));
    spec.leg = { ankle: [0.17, c[1], c[2]], pitch: -135, yaw: -0, knee: [0.45, 1, -0.6] };
    spec.arm = gripArm([0.29, 0.36, 0.06], FWD, [0.5, 0.2, -1]);
    const n = [0, 1, -1].map(v => v / Math.SQRT2), foot = add(c, mul(d, A + 0.03)), R = mm(I, rx(-45));
    return { spec, props: [box(add(foot, mul(n, 0.05)), [0.62, 0.5, 0.05], 'dark', rx(45)), ...both(s => rod(add(foot, add(mul(d, 0.12), [s * 0.42, 0, 0])), OUT, 0.2, 0.09, 'plate')),
      rod(add(foot, mul(d, 0.12)), OUT, 0.02, 0.98), ...both(s => link([s * 0.3, 0.12, 0.25], [s * 0.3, 1.32, 1.45], 0.025)), post(0.3, 1.4, 1.27), post(-0.3, 1.4, 1.27),
      pad([0, 0.42 - 0.14, 0.08], [0, 1.0, -0.66], 0.4), pad([0, 0.3, 0.0], [0, 0.33, 0.24], 0.4), post(0, -0.45, 0.68, 0.03), ...both(s => rod([s * 0.29, 0.36, 0.06], FWD, 0.015, 0.14))] };
  };
  const hack = u => {
    const t = 18, axis = [0, cos(t), -sin(t)], low = 0.40, hip = add([0, rig.ankle, -0.10], mul(axis, lerp(0.80, low, u)));
    const spec = { pelvis: { p: hip, pitch: -t }, lumbar: 0, thorax: 0, neck: 8, leg: { ...feet(0.18, 0.08, 12), knee: [0.35, 0, 1] } };
    const s0 = shoulder(spec), p = add(s0, [0.05, 0.075, 0.13]); spec.arm = gripArm(p, IN, [0.3, -1, 0.3], { dir: [0, 0.6, 0.5] });
    const back = mul([0, sin(t), cos(t)], -DEEP - 0.01), a = add(hip, add(back, mul(axis, -0.08))), b = add(hip, add(back, mul(axis, 0.6)));
    return { spec, props: [pad(a, b, 0.34), ...both(s => pill(add(s0, [s === 1 ? -0.03 : -2 * s0[0] + 0.03, 0.085, 0.0]), [0, -sin(t), -cos(t)], 0.045, 0.24)), ...both(s => rod([s * p[0], p[1], p[2]], OUT, 0.015, 0.14)),
      ...both(s => link([s * 0.3, 0.05, -0.16], [s * 0.3, 1.75, -0.72], 0.025)), box([0, 0.02, 0.08], [0.75, 0.04, 0.5]), ...both(s => rod(add(mix(a, b, 0.35), [s * 0.4, 0, -0.1]), OUT, 0.2, 0.09, 'plate')), rod(add(mix(a, b, 0.35), [0, 0, -0.1]), OUT, 0.02, 0.9)] };
  };
  const sitGrip = (spec, props) => { spec.arm = gripArm([0.25, SEAT + 0.02, 0.02], FWD, [0.3, 0.1, -1]); return { spec, props: [...props, ...both(s => rod([s * 0.25, SEAT + 0.02, 0.02], FWD, 0.015, 0.14))] }; };
  const kneeMachine = (a0, a1, over) => u => {
    const spec = seated({ seat: 0.55, lean: -14, neck: 8 }), hip = at(spec, 'pelvis', rest.thighL), ang = lerp(a0, a1, u);
    const knee = add(hip, [0.03, 0.0, rig.thigh * 0.999]), d = swing(ang), ankle = mad(knee, d, rig.shin);
    spec.leg = { ankle, follow: true, knee: [0.02, 1, 0.0] };
    if (ang > 80) spec.leg.ankle = mad(knee, d, rig.shin * 0.995);
    const front = [0, -d[2], d[1]].map(v => -v), roll = add([0, ankle[1], ankle[2]], add(mul(front, over ? -0.085 : 0.1), mul(d, -0.05))), k = [0, knee[1], knee[2]];
    const out = sitGrip(spec, [pad([0, 0.55, -0.2], [0, 0.55, 0.36], 0.4), pad([0, 0.62, -0.17], add([0, 0.62, -0.17], mul([0, cos(14), -sin(14)], 0.62)), 0.34), post(0, 0, 0.48, 0.04), box([0, 0.02, 0.05], [0.5, 0.04, 0.8]),
      rod(roll, OUT, 0.05, 0.36, 'pad'), ...[1].flatMap(s => [link(add(k, [s * 0.24, 0, 0]), add(roll, [s * 0.24, 0, 0]), 0.018), rod(add(roll, [s * 0.12, 0, 0]), OUT, 0.014, 0.25), rod(add(k, [s * 0.26, 0, 0]), OUT, 0.07, 0.05, 'plate')]),
      ...(over ? [rod([0, 0.55 + 0.2, 0.3], OUT, 0.045, 0.36, 'pad')] : [])]);
    out.spec.arm = gripArm([0.25, 0.57, 0.02], FWD, [0.3, 0.1, -1]); out.props = out.props.slice(0, -2).concat(both(s => rod([s * 0.25, 0.57, 0.02], FWD, 0.015, 0.14)));
    return out;
  };
  const lyingCurl = u => {
    const h = 0.62, spec = { pelvis: { p: [0, h + 0.1, 0], pitch: 90 }, lumbar: -4, thorax: -4, neck: -20 }, hip = at(spec, 'pelvis', rest.thighL), ang = lerp(6, 118, u);
    const knee = add(hip, [0.0, -0.02, -rig.thigh * 0.995]), d = [0, sin(ang), -cos(ang)], ankle = mad(knee, d, rig.shin * 0.99);
    spec.leg = { ankle, follow: 18, knee: [0.02, -1, -0.05] };
    spec.arm = gripArm([0.2, h - 0.14, 0.62], IN, [1, -0.2, 0.2]);
    const back = [0, cos(ang), sin(ang)], roll = add([0, ankle[1], ankle[2]], add(mul(back, 0.085), mul(d, -0.04))), k = [0, knee[1], knee[2]];
    return { spec, props: [pad([0, h, -0.4], [0, h, 0.66], 0.36), ...[-0.25, 0.45].flatMap(z => [post(0, z, h - 0.07), box([0, 0.02, z], [0.5, 0.04, 0.06])]), rod(roll, OUT, 0.05, 0.34, 'pad'),
      link(add(k, [0.25, 0, 0]), add(roll, [0.25, 0, 0]), 0.018), rod(add(roll, [0.12, 0, 0]), OUT, 0.014, 0.26), rod(add(k, [0.27, 0, 0]), OUT, 0.07, 0.05, 'plate'), rod([0, h - 0.14, 0.62], OUT, 0.015, 0.5)] };
  };
  const hipMachine = (a0, a1, inside) => u => {
    const a = lerp(a0, a1, u), spec = seated({ lean: -12, neck: 6 }), hip = at(spec, 'pelvis', rest.thighL);
    const d = [sin(a), 0, cos(a)], knee = mad(hip, d, rig.thigh), ankle = add(knee, add(mul(d, 0.05), [0, -rig.shin * 0.985, 0]));
    spec.leg = { ankle, yaw: a, knee: add(d, [0, 0.9, 0]) };
    const side = [cos(a), 0, -sin(a)], c = add(mad(hip, d, rig.thigh * 0.86), mul(side, inside ? -0.1 : 0.1));
    return sitGrip(spec, [...seat(SEAT, 12), ...both(s => { const m = s === 1 ? v => v : mir; return [{ part: { box: [0.04, 0.2, 0.2] }, color: 'pad', p: m(c), R: ry(s * a) }, link(m(add(c, [0, -0.1, 0])), m([0.1, 0.2, 0.05]), 0.018)]; })]);
  };
  const calfStand = u => {
    const pitch = lerp(-16, 34, u), leg = { ...tiptoe([0.1, 0.16, 0.06], pitch), knee: [0.05, 0, 1] }, spec = standing({ leg });
    spec.pelvis.p = [0, leg.ankle[1] + rest.pelvis[1] - A - 0.008, 0.03 + leg.ankle[2] * 0.4]; const s0 = shoulder(spec), g = add(s0, [0.08, 0.03, 0.2]);
    spec.arm = gripArm(g, IN, [0.3, -1, 0], { dir: [0, 0.7, 0.6] });
    return { spec, props: [box([0, 0.065, 0.12], [0.6, 0.13, 0.2]), ...both(s => pill(add([s * (s0[0] - 0.03), s0[1] + 0.09, s0[2] + 0.04], [0, 0, 0]), FWD, 0.045, 0.3)), ...both(s => link([s * 0.15, s0[1] + 0.09, 0.18], [s * 0.15, s0[1] + 0.09, 0.5], 0.02)),
      ...both(s => rod([s * g[0], g[1], g[2]], OUT, 0.015, 0.16)), box([0, 1.0, 0.55], [0.4, 2.0, 0.08]), box([0, 0.03, 0.3], [0.6, 0.06, 0.6])] };
  };
  const calfSit = u => {
    const pitch = lerp(-16, 30, u), spec = seated({ seat: 0.47, lean: 4 }), leg = { ...tiptoe([0.12, 0.13, 0.48], pitch), knee: [0.05, 1, 0.3] }; spec.leg = leg;
    const { P } = rig.solve({ ...spec, arm: idle }), k = P.shinL, p = [0, k[1] + 0.075, k[2] - 0.05]; spec.arm = gripArm([0.1, p[1] + 0.13, p[2] + 0.1], IN, [0.6, -1, -0.3]);
    return { spec, props: [...seat(0.47), box([0, 0.05, 0.54], [0.5, 0.1, 0.18]), rod(p, OUT, 0.05, 0.42, 'pad'), rod([0, p[1] + 0.13, p[2] + 0.1], OUT, 0.015, 0.4), link(p, [0, p[1] + 0.13, p[2] + 0.1], 0.018), link(p, [0, p[1] - 0.06, 0.85], 0.02), post(0, 0.85, 0.45), ...both(s => rod([s * 0.13, p[1] - 0.03, 0.72], OUT, 0.12, 0.05, 'plate'))] };
  };
  const thrust = ({ bar = true, bench = true }) => u => {
    const pivotY = bench ? 0.5 : 0.13, z0 = -0.42, hipY = lerp(bench ? 0.24 : 0.13, bench ? 0.52 : 0.33, u), L = len(sub(rest.thorax, rest.pelvis)) + 0.1;
    const phi = Math.asin((pivotY - hipY) / L) * 180 / Math.PI, d = [0, sin(phi), -cos(phi)], hip = sub([0, pivotY, z0], mul(d, L));
    const spec = { pelvis: { p: hip, pitch: -(90 - phi) }, lumbar: 0, thorax: bench ? lerp(4, 0, u) : 6, neck: bench ? lerp(20, 42, u) : -phi + 2, leg: { ankle: [0.16, A, bench ? 0.36 : 0.27], yaw: 12, knee: [0.3, 1, 0.5] } };
    const c = at(spec, 'pelvis', [0, 0.95, 0.165]);
    if (bar) spec.arm = gripArm(add(c, [0.34, 0, 0]), IN, [0.6, 0.6, -0.6]); else spec.arm = { point: [0.3, 0.05, shoulder(spec)[2] + 0.46], dir: FWD, palm: DOWN, elbow: [1, 0, 0] };
    return { spec, props: [...(bench ? [box([0, 0.37, -0.55], [1.0, 0.09, 0.3], 'pad'), ...both(s => post(s * 0.35, -0.55, 0.33))] : []), ...(bar ? [...barbell(c), rod(c, OUT, 0.045, 0.4, 'pad')] : [])] };
  };

  // ---------- Presses ----------
  /** Lying presses: the hands go from over the shoulders down to the chest. */
  const press = ({ tilt = 0, x = 0.4, down = [0.17, 0.05], thumb = IN, elbow = [0.8, -0.6, 0.45], db, close, spread = 0 }) => u => {
    const spec = lying(0.43, tilt), sh = shoulder(spec), n = [0, cos(tilt), sin(tilt)], axis = [0, sin(tilt), -cos(tilt)];
    // `down`: how far in front of the shoulder joints the bar stops, and how far toward the feet.
    const drop = Math.sqrt(Math.max(0, (REACH * 0.985) ** 2 - (x - spread - sh[0]) ** 2));
    const top = add([x - spread, sh[1], sh[2]], [0, drop, 0]), low = add([x, sh[1], sh[2]], add(mul(n, down[0]), mul(axis, -down[1])));
    const g = mix(top, low, u); if (spread) g[0] += Math.sin(u * Math.PI) * 0.02;
    const pole = add(mul(OUT, elbow[0]), add(mul(n, elbow[1]), mul(axis, -elbow[2]))), th = db ? norm([-1, 0, -0.25]) : thumb;
    spec.arm = gripArm(g, th, pole, { dir: UP });
    const a = [0, 0.43, 0.22], back = [0, 0.43 - 0.0, 0], end = mad([0, 0.43, 0], axis, 0.78);
    const bench = tilt ? [pad([0, 0.43, -0.02], [0, 0.45, 0.28]), pad(mad(back, axis, 0.03), end), post(0, 0.12, 0.37), link([0, 0.1, -0.1], mad(end, axis, -0.25), 0.03), box([0, 0.02, 0.1], [0.45, 0.04, 0.05]), box([0, 0.02, -0.5], [0.45, 0.04, 0.05]), link([0, 0.03, 0.1], [0, 0.03, -0.5], 0.025)] : flatBench(-0.78, 0.24);
    if (db) return { spec, props: [...bench, ...dumbbell(g, th), ...dumbbell(mir(g), mir(th))] };
    const c = [0, g[1], g[2]], rack = tilt ? -0.66 : -0.68;
    return { spec, props: [...bench, ...barbell(c), ...both(s => [post(s * 0.56, rack, 1.05), box([s * 0.56, 0.02, rack], [0.08, 0.04, 0.5]), box([s * 0.56, 1.03, rack + 0.04], [0.04, 0.03, 0.12], 'steel')])] };
  };
  const flye = ({ cables }) => u => { // 0 = arms wide, 1 = together
    if (cables) {
      const spec = standing({ lean: 12, neck: -4 }); spec.pelvis.p[1] -= 0.03; spec.pelvis.p[2] = 0.05;
      spec.legs = { L: { ankle: [0.1, A, 0.24], yaw: 5, knee: [0.05, 0, 1] }, R: { ...tiptoe([-0.12, 0.025, -0.12], 22), knee: [-0.1, 0, 1] } };
      const sh = shoulder(spec), a = lerp(82, -14, u), r = REACH * 0.9, g = add(sh, [r * sin(a), lerp(-0.02, -0.2, u), r * cos(a) * 0.97]);
      spec.arm = gripArm(g, [0, 1, 0.1], [0.6, 0.25, -1]);
      return { spec, props: [...both(s => { const m = s === 1 ? v => v : mir; return [...tower(s * 1.05, -0.2, 2.0), cable(m([0.98, 1.55, -0.2]), m(g)), handle(m(g), UP, 0.13)]; })] };
    }
    const spec = lying(), sh = shoulder(spec), a = lerp(80, 4, u), r = REACH * 0.93, g = add(sh, [r * sin(a) - 0.02, r * cos(a) + 0.01, 0.03]);
    spec.arm = gripArm(g, [0, 0, -1], [0.8, -1, 0.1]);
    return { spec, props: [...flatBench(-0.78, 0.24), ...dumbbell(g, FWD), ...dumbbell(mir(g), FWD)] };
  };
  const pecDeck = ({ reverse }) => u => {
    const spec = seated({ lean: reverse ? 4 : -4 }), sh = shoulder(spec), r = REACH * 0.92, a = reverse ? lerp(6, 86, u) : lerp(84, 4, u);
    if (reverse) spec.leg = feet(0.25, 0.32, 20, [0.6, 1, 0.6]);
    const g = add(sh, [r * sin(a) - 0.04 * cos(a), -0.02, r * cos(a)]);
    spec.arm = gripArm(g, UP, reverse ? [0.8, 0.1, -0.6] : [0.8, -0.1, -1]);
    return { spec, props: [...seat(SEAT, reverse ? null : 2), ...(reverse ? [pad([0, 0.7, 0.17], [0, 1.2, 0.2], 0.24), post(0, 0.24, 0.9)] : []), ...both(s => { const m = s === 1 ? v => v : mir; return [handle(m(g), UP, 0.16), link(m(add(g, [0, 0.1, 0])), m([0.16, sh[1] + 0.5, sh[2]]), 0.018)]; }),
      box([0, sh[1] + 0.52, (sh[2] + (reverse ? 0.62 : -0.42)) / 2], [0.5, 0.06, reverse ? 0.7 : 0.5]), box([0, 0.8, reverse ? 0.62 : -0.42], [0.5, 1.6, 0.1])] };
  };
  const machinePress = ({ up, x = 0.36 }) => u => {
    const spec = seated({ lean: up ? -4 : -6, neck: 2 }), sh = shoulder(spec);
    const a = up ? add(sh, [x - sh[0], 0.04, 0.10]) : add(sh, [x - sh[0], -0.11, 0.17]), b = up ? add(sh, [x - 0.08 - sh[0], REACH * 0.96, 0.05]) : add(sh, [x - 0.06 - sh[0], -0.09, REACH * 0.96]);
    const g = mix(a, b, u); spec.arm = gripArm(g, IN, up ? [0.9, -1, 0.35] : [0.9, -0.55, -0.6]);
    return { spec, props: [...seat(SEAT, 4), box([0, 0.9, -0.44], [0.55, 1.8, 0.1]), ...both(s => { const m = s === 1 ? v => v : mir; return [handle(m(g), OUT, 0.18), link(m(add(g, [0.1, 0, 0])), m(up ? [0.44, sh[1] + 0.2, -0.42] : [0.44, 0.62, -0.36]), 0.02)]; })] };
  };
  const overhead = ({ db, sit }) => u => {
    const spec = sit ? seated({ lean: -5, neck: 0 }) : standing({ lean: -2, leg: feet(0.16, 0, 10) }), sh = shoulder(spec);
    const a = db ? add(sh, [0.17, 0.07, 0.02]) : [0.27, sh[1] + 0.03, sh[2] + 0.155], b = db ? add(sh, [0.03, REACH * 0.985, 0.0]) : [0.27, sh[1] + REACH * 0.97, sh[2] + 0.01];
    const g = mix(a, b, u); if (!db) g[2] += Math.sin(u * Math.PI) * 0.055; else g[0] += Math.sin(u * Math.PI) * 0.03;
    if (!db) spec.neck = -9 * Math.sin(u * Math.PI);
    spec.arm = gripArm(g, IN, db ? [1, -0.8, 0.25] : [0.6, -1, 0.35], { dir: UP });
    return { spec, props: [...(sit ? [...seat(SEAT, 5)] : []), ...(db ? both(s => dumbbell(s === 1 ? g : mir(g))) : barbell([0, g[1], g[2]]))] };
  };
  const pushUp = ({ knees }) => u => {
    const S = lerp(0.60, 0.245, u), toe = 0.115, legL = rest.pelvis[1] - A, up = len(sub(rest.neck, rest.pelvis)) - 0.06;
    const a = Math.asin((S - toe) / (legL + up)) * 180 / Math.PI, d = [0, sin(a), cos(a)], heel = [0, toe, -0.92];
    const spec = { pelvis: { p: mad(heel, d, legL - 0.005), pitch: 90 - a }, lumbar: 0, thorax: 0, neck: -10, leg: { ankle: [0.1, toe, -0.92], pitch: 78, toes: -68, knee: [0, -1, 0.02] } };
    spec.arm = { point: [0.27, 0.05, 0.40], dir: [-0.05, 0, 1], palm: DOWN, elbow: [0.75, 0.5, -1] };
    return { spec, props: [] };
  };
  const dip = u => {
    const h = 1.12, spec = { pelvis: { p: [0, 0, 0], pitch: lerp(6, 24, u) }, lumbar: 0, thorax: 0, neck: -8 };
    const s = pin(spec, 'thorax', rest.upperArmL, [null, lerp(h + REACH * 0.955, h + 0.23, u), lerp(0.02, 0.11, u)]), p = s.pelvis.p;
    s.leg = { ankle: [0.08, p[1] - 0.62, p[2] - 0.42], pitch: 60, knee: [0.05, -0.2, 1] };
    s.arm = gripArm([0.29, h, 0], FWD, [0.25, 0.2, -1], { dir: DOWN });
    return { spec: s, props: both(q => [rod([q * 0.29, h, 0], FWD, 0.02, 0.6), post(q * 0.29, 0.28, h), post(q * 0.29, -0.28, h), box([q * 0.29, 0.02, 0], [0.06, 0.04, 0.8])]) };
  };

  // ---------- Pulls ----------
  const pulldown = ({ x = 0.4, thumb = IN, neutral, bar = 1.0 }) => u => {
    const spec = seated({ lean: lerp(-6, -16, u), neck: lerp(-8, 0, u), leg: feet(0.17, 0.34, 8, [0.15, 1, 0.6]) }), sh = shoulder(spec);
    const top = [x, sh[1] + Math.sqrt((REACH * 0.985) ** 2 - (x - sh[0]) ** 2) + 0.03, sh[2] + 0.12], low = [x, sh[1] - 0.01, sh[2] + 0.2], g = mix(top, low, u);
    spec.arm = gripArm(g, neutral ? BACK : thumb, x > 0.3 ? [0.7, -1, -0.1] : [0.2, -1, 0.15], { shrug: lerp(6, -8, u) });
    const c = [0, g[1] + (neutral ? 0.09 : 0), g[2]];
    return { spec, props: [...seat(SEAT), rod([0, 0.71, 0.27], OUT, 0.055, 0.44, 'pad'), post(0, 0.4, 0.7), link([0, 0.7, 0.4], [0, 0.71, 0.27], 0.02), cable([0, 2.12, 0.16], c), ...(neutral ? both(s => [rod([s * x, g[1], g[2]], FWD, 0.015, 0.14), link([s * x, g[1], g[2]], c, 0.01, 'steel')]) : [rod(c, OUT, 0.015, bar)]),
      box([0, 1.09, 0.72], [0.14, 2.18, 0.12]), box([0, 2.16, 0.42], [0.1, 0.07, 0.62]), pulley([0, 2.12, 0.16]), box([0, 0.03, 0.5], [0.5, 0.06, 0.7]), box([0, 0.5, 0.72], [0.24, 0.6, 0.16], 'plate')] };
  };
  const pullUp = ({ x = 0.36, thumb = IN, neutral }) => u => {
    const h = 2.28, spec = { pelvis: { p: [0, 0, 0], pitch: lerp(0, -12, u) }, lumbar: 0, thorax: lerp(0, -6, u), neck: lerp(-6, -4, u) };
    const reach = Math.sqrt((REACH * 0.985) ** 2 - (x - rest.upperArmL[0]) ** 2), s = pin(spec, 'thorax', rest.upperArmL, [null, h - lerp(reach + 0.035, 0.07, u), lerp(-0.03, -0.2, u)]), p = s.pelvis.p;
    s.leg = { ankle: [0.08, p[1] - 0.76, p[2] - lerp(0.2, 0.16, u)], pitch: 55, knee: [0.05, 0, 1] };
    s.arm = gripArm([x, h, 0], neutral ? BACK : thumb, x > 0.3 ? [0.7, -1, -0.05] : [0.2, -1, 0.3], { shrug: lerp(8, -8, u), dir: UP });
    return { spec: s, props: [rod([0, h, neutral ? -0.12 : 0], OUT, 0.017, 1.3), ...(neutral ? both(q => rod([q * x, h, 0], FWD, 0.017, 0.24)) : []), ...both(q => [post(q * 0.62, 0.0, h + 0.02), box([q * 0.62, 0.02, 0], [0.08, 0.04, 0.8])])] };
  };
  const straightArm = u => {
    const spec = standing({ lean: 22, neck: -8 }); spec.pelvis.p = [0, rest.pelvis[1] - 0.03, -0.1]; const sh = shoulder(spec), g = add(sh, mul(swing(lerp(118, 8, u)), REACH * 0.96)); g[0] = 0.2;
    spec.arm = gripArm(g, IN, [0.8, 0.3, -0.6]);
    return { spec, props: [...tower(0, 0.85, 2.1), pulley([0, 1.95, 0.76]), cable([0, 1.95, 0.76], [0, g[1], g[2]]), rod([0, g[1], g[2]], OUT, 0.015, 0.6)] };
  };
  const bentRow = ({ lean = 62, x = 0.3, thumb = IN, belly = [1.1, 0.17], drop = 0, make, limp = 0.985 }) => u => {
    let spec = standing({ lean, neck: -20, leg: { ...feet(0.15, -0.04, 10) } }); const y = lerp(0, 1, u);
    spec.pelvis.p = [0, 0.87 - drop, 0]; spec = pin(spec, 'thorax', rest.upperArmL, [null, null, 0.24]);
    const sh = shoulder(spec), down = Math.sqrt((REACH * limp) ** 2 - (x - sh[0]) ** 2), a = [x, sh[1] - down, sh[2] - 0.04], b = at(spec, 'lumbar', [0, belly[0], belly[1]]); b[0] = x; const g = mix(a, b, u);
    spec.arm = gripArm(g, thumb, [0.45, 1, -0.6], { forward: lerp(8, -10, u) });
    return { spec, props: make ? make(g, spec) : barbell([0, g[1], g[2]]) };
  };
  const tBar = g => { const end = [0, 0.06, -1.05], c = [0, g[1] - 0.03, g[2]], d = norm(sub(c, end)), tip = mad(c, d, 0.3); return [link(end, tip, 0.016, 'steel'), rod(mad(c, d, 0.16), d, 0.2, 0.05, 'plate'), rod(mad(c, d, 0.22), d, 0.2, 0.05, 'plate'), box(end, [0.2, 0.1, 0.16]), ...both(s => [rod([s * g[0], g[1], g[2]], FWD, 0.015, 0.14), link([s * g[0], g[1], g[2]], c, 0.012, 'steel')])]; };
  /** Lying face down on an incline bench, or leaning into a chest pad. */
  const chestRow = ({ lean, machine, thumb = FWD, x = 0.27 }) => u => {
    const spec = machine ? seated({ lean: 6, neck: -2, leg: feet(0.24, 0.36, 15, [0.5, 1, 0.6]) }) : { pelvis: { p: [0, 0.76, -0.24], pitch: lean }, lumbar: 0, thorax: -3, neck: -14, leg: { ...tiptoe([0.2, 0.025, -0.72], 40), knee: [0.2, -0.4, 1] } };
    const sh = shoulder(spec), a = machine ? add(sh, [x - sh[0], -0.08, REACH * 0.965]) : add(sh, [0.02, -REACH * 0.985, 0.02]), b = machine ? add(sh, [x + 0.02 - sh[0], -0.22, 0.1]) : add(sh, [0.09, -0.22, -0.2]), g = mix(a, b, u);
    const th = machine ? UP : thumb; spec.arm = gripArm(g, th, machine ? [0.45, -0.35, -1] : [0.4, 1, -0.7], { forward: lerp(10, -12, u) });
    if (machine) return { spec, props: [...seat(SEAT), pad([0, 0.72, 0.175], [0, 1.13, 0.215], 0.26), link([0, 0.95, 0.27], [0, 0.95, 0.8], 0.025), box([0, 0.8, 0.86], [0.5, 1.6, 0.1]), ...both(s => { const m = s === 1 ? v => v : mir; return [handle(m(g), UP, 0.16), link(m(add(g, [0, 0.09, 0])), m([0.34, 1.5, 0.82]), 0.018)]; })] };
    const p = q => at(spec, 'thorax', [0, q, 0.15]), hi = p(1.46), lo = p(0.92);
    return { spec, props: [pad(lo, hi, 0.28), link([0, 0.05, 0.36], mix(lo, hi, 0.75), 0.03), post(0, lo[2] + 0.02, lo[1] - 0.05), link([0, 0.04, lo[2]], [0, 0.04, 0.4], 0.025), box([0, 0.02, 0.4], [0.45, 0.04, 0.05]), box([0, 0.02, lo[2]], [0.45, 0.04, 0.05]), ...both(s => dumbbell(s === 1 ? g : mir(g), th))] };
  };
  const cableRow = u => {
    const spec = { ...seated({ seat: 0.34, lean: lerp(10, -4, u), neck: 0 }) }; spec.leg = { ankle: [0.13, 0.36, 0.72], pitch: -22, knee: [0.25, 1, 0] };
    const sh = shoulder(spec), a = [0.055, sh[1] - 0.2, sh[2] + REACH * 0.92], b = [0.06, sh[1] - 0.32, sh[2] + 0.2], g = mix(a, b, u);
    spec.arm = gripArm(g, UP, [0.3, -0.45, -1], { forward: lerp(12, -12, u) });
    return { spec, props: [pad([0, 0.34, -0.3], [0, 0.34, 0.35], 0.32), post(0, -0.15, 0.27), post(0, 0.25, 0.27), box([0, 0.33, 0.95], [0.5, 0.32, 0.03], 'dark', rx(-22)), ...tower(0, 1.12, 1.6), cable([0, 0.72, 1.06], [0, g[1], g[2] + 0.09]), ...both(s => [handle([s * g[0], g[1], g[2]], UP, 0.13), link([s * g[0], g[1] + 0.05, g[2]], [0, g[1], g[2] + 0.09], 0.008, 'steel'), link([s * g[0], g[1] - 0.05, g[2]], [0, g[1], g[2] + 0.09], 0.008, 'steel')])] };
  };
  const oneArmRow = u => {
    const h = 0.43, spec = { pelvis: { p: [0.02, 0.82, -0.2], pitch: 74 }, lumbar: 0, thorax: 0, neck: -22, twist: 0 };
    spec.legs = { L: { ankle: [0.27, A, -0.24], yaw: 10, knee: [0.3, 0, 1] }, R: { ankle: [-0.13, h + 0.07, -0.55], pitch: 88, knee: [0, -0.8, 1] } };
    const sh = shoulder(spec), a = add(sh, [0.02, -REACH * 0.985, 0]), b = add(sh, [0.04, -0.2, -0.3]), g = mix(a, b, u), o = mir(sh);
    spec.arms = { L: gripArm(g, FWD, [0.25, 1, -0.6], { forward: lerp(8, -10, u) }), R: { point: [-0.17, h + 0.045, 0.3], dir: FWD, palm: DOWN, elbow: [-1, 0, -0.4] } };
    return { spec, props: [box([-0.15, h - 0.035, -0.06], [0.28, 0.07, 1.2], 'pad'), ...[-0.5, 0.4].flatMap(z => [post(-0.15, z, h - 0.07), box([-0.15, 0.02, z], [0.42, 0.04, 0.05])]), ...dumbbell(g, FWD)] };
  };
  const facePull = u => {
    const spec = standing({ lean: lerp(4, -4, u) }), sh = shoulder(spec), a = [0.05, sh[1] + 0.06, sh[2] + REACH * 0.95], b = [0.25, sh[1] + 0.17, sh[2] + 0.13], g = mix(a, b, u);
    spec.arm = gripArm(g, norm([lerp(0, 0.25, u), lerp(0.4, 0.9, u), lerp(-1, -0.4, u)]), [1, lerp(0, 0.05, u), -0.35]);
    const k = [0, g[1] + 0.01, g[2] + 0.17];
    return { spec, props: [...tower(0, 1.3, 2.1), pulley([0, 1.6, 1.22]), cable([0, 1.6, 1.22], k), ...both(s => cable([s * g[0], g[1], g[2]], k)), ...both(s => ({ ...rod([s * g[0], g[1], g[2]], FWD, 0.016, 0.1, 'cable') }))] };
  };
  const backExt = u => {
    const lean = lerp(42, 112, u), hip = [0, 0.95, 0.05], spec = { pelvis: { p: hip, pitch: lerp(42, 100, u) }, lumbar: lerp(0, 8, u), thorax: lerp(0, 6, u), neck: -4 }, d = norm([0, -0.78, -0.62]);
    spec.leg = { ankle: add(at(spec, 'pelvis', rest.thighL), mul(d, (rig.thigh + rig.shin) * 0.992)), pitch: 38, knee: [0, -0.3, 1] };
    const c = at(spec, 'thorax', [0.06, 1.33, 0.15]); spec.arm = { point: add(c, [0.02, 0, 0]), dir: app(rx(lean), [-1, 0.45, 0.05]), palm: app(rx(lean), [0, 0, -1]), elbow: app(rx(lean), [0.8, -1, 0]) };
    const n = norm([0, -0.62, 0.78]), t = at(spec, 'pelvis', rest.thighL), a = spec.leg.ankle, q = [0, t[1], t[2]], k = add(add(q, mul(d, 0.17)), mul(n, 0.13));
    return { spec, props: [pad(add(k, mul(d, 0.12)), add(k, mul(d, -0.14)), 0.36), link([0, 0.05, k[2]], k, 0.03), rod([0, a[1] + 0.06, a[2] - 0.09], OUT, 0.045, 0.4, 'pad'), link([0, 0.04, a[2] - 0.12], [0, a[1] + 0.06, a[2] - 0.09], 0.025), box([0, a[1] - A - 0.01, a[2] + 0.08], [0.4, 0.03, 0.3], 'dark', rx(38)), link([0, 0.04, a[2] - 0.2], [0, 0.04, k[2] + 0.15], 0.03), box([0, 0.02, a[2] - 0.2], [0.55, 0.04, 0.06]), box([0, 0.02, k[2] + 0.15], [0.55, 0.04, 0.06])] };
  };

  // ---------- Shoulders ----------
  const raise = ({ side, cables, a1 = 88 }) => u => {
    const spec = standing({ lean: side ? 5 : 0 }), sh = shoulder(spec), a = lerp(10, a1, u), r = REACH * 0.965;
    const g = side ? add(sh, [r * sin(a), -r * cos(a), 0.1 * sin(a) + 0.04]) : add(sh, [0.02, -r * cos(a), r * sin(a) + 0.03 * cos(a)]), th = side ? norm([0, -0.12 * u, 1]) : IN;
    spec.arm = gripArm(g, th, side ? [0.1, -0.2, -1] : [1, -0.2, -0.2]);
    if (cables) {
      spec.arms = { L: spec.arm, R: { point: [-0.33, 0.93, 0.03], dir: [-0.05, -1, 0.1], palm: [1, 0, 0], elbow: [-0.3, 0, -1] } }; delete spec.arm;
      return { spec, props: [...tower(-0.7, 0.12, 2.0), pulley([-0.62, 0.2, 0.12]), cable([-0.62, 0.2, 0.12], g), handle(g, th)] };
    }
    return { spec, props: both(s => dumbbell(s === 1 ? g : mir(g), s === 1 ? th : mir(th))) };
  };
  const rearFly = u => {
    let spec = standing({ lean: 72, neck: -20 }); spec.pelvis.p[1] = 0.88; spec = pin(spec, 'thorax', rest.upperArmL, [null, null, 0.26]);
    const sh = shoulder(spec), a = lerp(4, 84, u), r = REACH * 0.93, g = add(sh, [r * sin(a) - 0.05 * cos(a), -r * cos(a), 0.02]);
    spec.arm = gripArm(g, FWD, [0.4, 1, -0.4]); return { spec, props: both(s => dumbbell(s === 1 ? g : mir(g), FWD)) };
  };
  const upright = u => {
    const spec = standing(), sh = shoulder(spec), g = mix([0.2, sh[1] - REACH * 0.98, sh[2] + 0.13], [0.24, sh[1] - 0.2, sh[2] + 0.17], u);
    spec.arm = gripArm(g, IN, [1, lerp(0.1, 0.42, u), 0.1], { dir: [0, -1, 0.1] }); return { spec, props: barbell([0, g[1], g[2]], { plate: 0.16 }) };
  };
  const shrug = ({ bar }) => u => {
    const spec = standing(), sh = shoulder(spec), lift = lerp(0, 0.07, u), g = bar ? [0.26, sh[1] - REACH * 0.985 + lift, sh[2] + 0.13] : add(sh, [0.08, -REACH * 0.985 + lift, 0.02]);
    spec.arm = gripArm(g, bar ? IN : FWD, [0.5, 0, -1], { shrug: lerp(-2, 24, u) }); return { spec, props: bar ? barbell([0, g[1], g[2]]) : both(s => dumbbell(s === 1 ? g : mir(g), FWD)) };
  };

  // ---------- Arms ----------
  const curl = ({ kind = 'bar', x = 0.0 }) => u => {
    const inc = kind === 'incline', spec = inc ? { ...lying(0.47, 58), neck: 8 } : standing({ lean: 0 });
    if (inc) { spec.leg = feet(0.2, 0.42, 10, [0.2, 1, 0.6]); }
    const E = elbowOf(spec, [0.1 + x, -1, inc ? -0.05 : 0.02]), g = fore(E, swing(lerp(inc ? 8 : 14, inc ? 128 : 138, u)));
    const th = kind === 'hammer' || kind === 'rope' ? (u => swing(lerp(14, 138, u) + 90))(u) : OUT;
    if (kind === 'hammer') { spec.arm = gripArm(g, th, [0.15, -0.3, -1]); return { spec, props: both(s => dumbbell(s === 1 ? g : mir(g), th)) }; }
    spec.arm = gripArm(g, th, [0.15, -0.3, -1]);
    const c = [0, g[1], g[2]];
    if (kind === 'db' || inc) { const ax = 58, d = [0, sin(ax), -cos(ax)], b0 = [0, 0.47, 0]; return { spec, props: [...both(s => dumbbell(s === 1 ? g : mir(g))), ...(inc ? [pad(mad(b0, d, 0.03), mad(b0, d, 0.8)), pad([0, 0.47, -0.02], [0, 0.49, 0.28]), post(0, 0.12, 0.4), link([0, 0.05, -0.55], mad(b0, d, 0.55), 0.03), box([0, 0.02, 0.12], [0.45, 0.04, 0.05]), box([0, 0.02, -0.55], [0.45, 0.04, 0.05]), link([0, 0.03, 0.12], [0, 0.03, -0.55], 0.025)] : [])] }; }
    if (kind === 'cable') return { spec, props: [...tower(0, 0.75, 1.6), pulley([0, 0.16, 0.66]), cable([0, 0.16, 0.66], c), rod(c, OUT, 0.015, 0.66)] };
    return { spec, props: barbell(c, { plate: 0.16 }) };
  };
  const preacher = u => {
    const spec = seated({ lean: 14, neck: -2, leg: feet(0.24, 0.32, 14, [0.5, 1, 0.6]) }), sh = shoulder(spec), t = 48, d = swing(t), E = add(sh, add(mul(d, rig.upperArm * 0.995), [0.0, 0, 0])), g = fore(E, swing(lerp(t + 8, t + 128, u)));
    spec.arm = gripArm(g, OUT, [0, -1, -0.7]); const n = [0, sin(t), cos(t)].map(v => v * 0.065), a = sub(add(sh, mul(d, 0.10)), n), b = sub(mad(E, d, 0.07), n), m = v => [0, v[1], v[2]];
    return { spec, props: [...seat(SEAT), pad(m(b), m(a), 0.5, 0.06), post(0, m(b)[2] - 0.1, m(b)[1] - 0.02, 0.03), box([0, 0.02, m(b)[2] - 0.1], [0.55, 0.04, 0.3]), ...barbell([0, g[1], g[2]], { plate: 0.13, half: 0.55 })] };
  };
  const pushdown = ({ rope }) => u => {
    const spec = standing({ lean: 9, neck: -2 }); spec.pelvis.p[2] = -0.04; const E = elbowOf(spec, [0.05, -1, 0.1]), g = fore(E, swing(lerp(112, 8, u))); g[0] = rope ? lerp(0.07, 0.2, u) : 0.2;
    spec.arm = gripArm(g, rope ? norm([0, 1, lerp(-0.3, 1.2, u)]) : IN, [0.12, -0.2, -1]); const c = [0, rope ? g[1] + 0.13 : g[1], g[2] + (rope ? 0.02 : 0)];
    return { spec, props: [...tower(0, 0.75, 2.1), pulley([0, 1.95, 0.66]), cable([0, 1.95, 0.66], c), ...(rope ? both(s => [cable([s * g[0], g[1], g[2]], c), rod([s * g[0], g[1] - 0.04, g[2]], UP, 0.018, 0.05, 'dark')]) : [rod(c, OUT, 0.015, 0.55)])] };
  };
  const skull = u => {
    const spec = lying(), sh = shoulder(spec), E = add(sh, mul(norm([-0.05, 1, -0.22]), rig.upperArm)), a = lerp(8, 118, u), g = fore(E, [0, cos(a), -sin(a)]); g[0] = 0.15;
    spec.arm = gripArm(g, IN, [0.25, 1, 0.8]); return { spec, props: [...flatBench(-0.78, 0.24), ...barbell([0, g[1], g[2]], { plate: 0.13, half: 0.55 })] };
  };
  const overheadExt = ({ cables }) => u => {
    const spec = cables ? standing({ lean: 24, neck: -6 }) : seated({ lean: -2 });
    if (cables) { spec.pelvis.p = [0, rest.pelvis[1] - 0.08, 0.02]; spec.legs = { L: { ankle: [0.11, A, 0.32], yaw: 4, knee: [0.05, 0, 1] }, R: { ...tiptoe([-0.12, 0.025, -0.22], 30), knee: [-0.05, 0, 1] } }; }
    const sh = shoulder(spec), t = cables ? 148 : 172, d = swing(t), E = add(sh, mul(norm(add(d, [0.08, 0, 0])), rig.upperArm)), g = fore(E, swing(lerp(t + 118, t + 6, u)));
    if (cables) { g[0] = 0.09; spec.arm = gripArm(g, UP, [0.35, 0.5, 1]); const c = [0, g[1] + 0.05, g[2] - 0.12]; return { spec, props: [...tower(0, -0.95, 2.1), pulley([0, 1.35, -0.86]), cable([0, 1.35, -0.86], c), ...both(s => cable([s * g[0], g[1], g[2]], c))] }; }
    g[0] = 0.045; spec.arm = { point: add(g, [0.0, -0.05, 0]), dir: norm(add(swing(lerp(t + 118, t + 6, u)), [-0.25, 0.3, 0])), palm: norm(add(cross([-1, 0, 0], swing(lerp(t + 118, t + 6, u))), [-0.3, 0, 0])), elbow: [0.3, 1, 0.9], curl: 0.4 };
    const f = swing(lerp(t + 118, t + 6, u)), c = [0, g[1] + f[1] * 0.02, g[2] + f[2] * 0.02], ax = f; return { spec, props: [...seat(SEAT, 3), rod(mad(c, ax, -0.02), ax, 0.016, 0.2), rod(mad(c, ax, 0.1), ax, 0.07, 0.08, 'plate'), rod(mad(c, ax, -0.13), ax, 0.07, 0.08, 'plate')] };
  };

  // ---------- Core ----------
  const floorBody = (o = {}) => ({ pelvis: { p: [0, DEEP - 0.005, 0], pitch: -90 }, lumbar: 0, thorax: 0, neck: 0, leg: { ankle: [0.13, A, 0.5], yaw: 5, knee: [0.1, 1, 0.2] }, ...o });
  const crunch = u => {
    const spec = floorBody({ lumbar: lerp(0, 10, u), thorax: lerp(0, 24, u), neck: lerp(4, 14, u) }), h = at(spec, 'head', add(rest.head, [0.1, 0.05, 0.0])), { R } = rig.solve({ ...spec, arm: idle });
    spec.arm = { point: h, dir: app(R.head, [-0.7, 0.4, -0.5]), palm: app(R.head, [-0.8, 0, 0.3]), elbow: app(R.thorax, [1, 0.35, 0.15]), curl: 0.2 }; return { spec, props: [] };
  };
  const plank = u => {
    const S = 0.36, toe = 0.115, legL = rest.pelvis[1] - A, up = len(sub(rest.neck, rest.pelvis)) - 0.06, a = Math.asin((S - toe) / (legL + up)) * 180 / Math.PI, d = [0, sin(a), cos(a)];
    const b = u * 0.008, spec = { pelvis: { p: add(mad([0, toe, -0.92], d, legL - 0.005), [0, b, 0]), pitch: 90 - a }, lumbar: 0, thorax: 0, neck: -6, leg: { ankle: [0.1, toe, -0.92], pitch: 80, toes: -70, knee: [0, -1, 0.02] } }, sh = shoulder(spec);
    spec.arm = { point: [0.13, 0.05, sh[2] + rig.foreArm * 0.98], dir: FWD, palm: DOWN, elbow: [0.05, -1, -0.6] }; return { spec, props: [] };
  };
  const cableCrunch = u => {
    const pit = lerp(12, 34, u), spec = { pelvis: { p: [0, 0, 0], pitch: pit }, lumbar: lerp(0, 30, u), thorax: lerp(2, 30, u), neck: lerp(6, 16, u) };
    spec.pelvis.p = [0, 0.05 + rig.thigh * cos(8) + rig.hipDrop, -rig.thigh * sin(lerp(2, 14, u))];
    spec.leg = { ankle: [0.12, 0.075, -0.02 - rig.shin * 0.99], pitch: 92, knee: [0, -0.2, 1] };
    const { R } = rig.solve({ ...spec, arm: idle }), g = at(spec, 'head', add(rest.head, [0.1, 0.08, 0.11])); spec.arm = gripArm(g, app(R.head, [0, 1, 0]), app(R.thorax, [0.5, -0.4, 1]));
    const c = add(at(spec, 'head', add(rest.head, [0, 0.26, 0.12])), [0, 0, 0]); return { spec, props: [...tower(0, 0.85, 2.1), pulley([0, 1.95, 0.76]), cable([0, 1.95, 0.76], c), ...both(s => cable([s * g[0], g[1], g[2]], c))] };
  };
  const legRaise = u => {
    const h = 2.28, x = 0.27, pitch = lerp(0, -22, u); let spec = { pelvis: { p: [0, 0, 0], pitch }, lumbar: lerp(0, 14, u), thorax: lerp(0, 8, u), neck: 4 };
    const reach = Math.sqrt((REACH * 0.985) ** 2 - (x - rest.upperArmL[0]) ** 2); spec = pin(spec, 'thorax', rest.upperArmL, [null, h - reach - 0.035, -0.03]);
    const hip = at(spec, 'pelvis', rest.thighL), L = (rig.thigh + rig.shin) * 0.98; spec.leg = { ankle: add(hip, mul(swing(lerp(2, 92, u)), L)), pitch: lerp(50, -40, u), knee: norm([0, sin(lerp(2, 92, u)), cos(lerp(2, 92, u))]) };
    spec.arm = gripArm([x, h, 0], IN, [0.7, -0.6, -0.1], { shrug: 4, dir: UP }); return { spec, props: [rod([0, h, 0], OUT, 0.017, 1.3), ...both(q => [post(q * 0.62, 0, h + 0.02), box([q * 0.62, 0.02, 0], [0.08, 0.04, 0.8])])] };
  };
  const twist = u => {
    const t = lerp(-38, 38, u), spec = { pelvis: { p: [0, 0.115, 0], pitch: -38 }, lumbar: 6, thorax: 8, neck: 6, twist: t, leg: { ankle: [0.1, 0.2, 0.62], pitch: -10, knee: [0.05, 1, 0.1] } };
    const c = at(spec, 'thorax', [0, 1.16, 0.34]), { R } = rig.solve({ ...spec, arm: idle }), side = R.thorax[0], up = R.thorax[1], f = R.thorax[2];
    const hold = s => ({ point: add(c, mul(side, s * 0.075)), dir: norm(add(f, mul(side, -s * 0.3))), palm: mul(side, -s), elbow: add(mul(side, s), mul(up, -0.6)), curl: 0.4 }); spec.arms = { L: hold(1), R: hold(-1) };
    return { spec, props: [{ part: { rod: [0.1, 0.05] }, color: 'plate', p: add(c, mul(f, 0.09)), R: (r => [r[1], r[0], mul(r[2], -1)])([side, f, up]) }] };
  };
  const wheel = u => {
    const g = [0.12, 0.1, lerp(0.42, 1.08, u)], knee = [0, 0.05, 0], a = lerp(28, 62, u), spec = { pelvis: { p: add(knee, [0, rig.thigh * cos(a) + 0.02, rig.thigh * sin(a) - lerp(0.12, 0, u)]), pitch: lerp(74, 84, u) }, lumbar: lerp(8, 0, u), thorax: lerp(8, -2, u), neck: -4 };
    spec.pelvis.p = add([0, 0.06, 0], [0, rig.thigh * cos(a) + 0.03, rig.thigh * sin(a) - 0.0]); spec.leg = { ankle: [0.1, 0.075, -rig.shin * 0.985], pitch: 92, knee: [0, -0.6, 1] };
    const sh = shoulder(spec), dy = sh[1] - g[1], far = Math.sqrt(Math.max(0, (REACH * 0.985) ** 2 - dy * dy)); g[2] = sh[2] + far; spec.arm = gripArm(g, IN, [1, 0.3, 0]);
    return { spec, props: [rod([0, g[1], g[2]], OUT, 0.014, 0.4), rod([0, g[1], g[2]], OUT, 0.095, 0.045, 'plate')] };
  };
  const kbSwing = u => {
    const lean = lerp(58, 0, u); let spec = standing({ lean, neck: -lean * 0.35, leg: { ...feet(0.2, -0.04, 14) } }); spec.pelvis.p = [0, lerp(0.80, rest.pelvis[1] - 0.02, u), lerp(-0.24, 0.02, u)];
    const sh = shoulder(spec), g = add(sh, mul(swing(lerp(-32, 84, u)), REACH * 0.95)); g[0] = 0.06; spec.arm = gripArm(g, IN, [0.8, 0, -0.6]); const d = norm(sub(g, [g[0], sh[1], sh[2]])), c = [0, g[1], g[2]];
    return { spec, props: [rod(c, OUT, 0.016, 0.2), ...both(s => link(add(c, [s * 0.09, 0, 0]), add(mad(c, d, 0.09), [s * 0.06, 0, 0]), 0.014, 'dark')), { part: { ball: 0.105 }, color: 'plate', p: mad(c, d, 0.17), R: I }] };
  };
  const kickback = u => {
    const spec = standing({ lean: 24, neck: -8 }); spec.pelvis.p = [0, rest.pelvis[1] - 0.03, -0.1]; const hip = at(spec, 'pelvis', rest.thighL), L = (rig.thigh + rig.shin) * 0.975;
    const g = [0.2, 1.12, 0.42]; spec.arm = gripArm(g, IN, [0.8, -0.6, -0.4]); const a = lerp(6, -46, u), an = add(hip, mul(swing(a), L));
    spec.legs = { L: { ankle: an, pitch: lerp(4, 44, u), knee: [0.05, 0.1, 1] }, R: { ankle: [-0.11, A, -0.06], yaw: 0, knee: [-0.1, 0, 1] } };
    return { spec, props: [...tower(0.0, 0.66, 2.0), rod([0, 1.12, 0.42], OUT, 0.015, 0.55), link([0, 1.12, 0.42], [0, 1.12, 0.62], 0.02), pulley([0.1, 0.14, 0.58]), cable([0.1, 0.14, 0.58], add(an, [0, 0.03, 0.05])), rod(add(an, [0, 0.03, 0]), swing(a), 0.058, 0.05, 'dark')] };
  };

  const M = (id, title, pose, o) => ({ id, title, pose, ...o });
  const hard = true; // from 0 to 1 is the lift
  return [
    M('bench-press', 'Bench press', press({ down: [0.17, 0.09] }), { on: ['chest'], also: ['frontDelts', 'triceps'], yaw: 50, cues: ['Pull your shoulder blades back and down, and keep them there', 'Lower the bar to your lower chest, elbows about 45–60° from your sides', 'Drive your feet into the floor and press up and slightly back'], avoid: 'Bouncing the bar off your chest or flaring your elbows straight out' }),
    M('close-grip-bench', 'Close-grip bench press', press({ x: 0.22, down: [0.18, 0.15], elbow: [0.25, -0.6, 0.8] }), { on: ['triceps'], also: ['chest', 'frontDelts'], yaw: 50, cues: ['Grip the bar at shoulder width, no closer', 'Keep your elbows tucked by your ribs on the way down', 'Touch low on your chest, then press until your arms are straight'], avoid: 'Gripping so narrow that your wrists bend' }),
    M('incline-bench', 'Incline bench press', press({ tilt: 32, down: [0.16, 0.0] }), { on: ['chest', 'frontDelts'], also: ['triceps'], yaw: 55, cues: ['Set the bench to about 30°', 'Lower the bar to your upper chest, just below the collarbones', 'Press straight up so the bar finishes over your shoulders'], avoid: 'Lifting your hips off the seat to finish the rep' }),
    M('db-bench', 'Dumbbell bench press', press({ x: 0.42, spread: 0.2, down: [0.1, 0.15], db: true }), { on: ['chest'], also: ['frontDelts', 'triceps'], yaw: 50, cues: ['Start with the dumbbells over your shoulders, wrists stacked', 'Lower until your upper arms are level with the bench or just below', 'Press up and slightly in without banging the weights together'], avoid: 'Letting the dumbbells drift out past your elbows' }),
    M('incline-db-press', 'Incline dumbbell press', press({ tilt: 32, x: 0.42, spread: 0.2, down: [0.09, 0.08], db: true }), { on: ['chest', 'frontDelts'], also: ['triceps'], yaw: 55, cues: ['Set the bench to about 30° and pin your shoulder blades back', 'Lower the dumbbells beside your upper chest, forearms vertical', 'Press up until they are over your shoulders'], avoid: 'Setting the bench so steep that it turns into a shoulder press' }),
    M('chest-press-machine', 'Machine chest press', machinePress({}), { on: ['chest'], also: ['frontDelts', 'triceps'], lift: hard, yaw: 55, cues: ['Set the seat so the handles line up with mid-chest', 'Keep your shoulder blades against the pad as you press', 'Let the handles come back slowly until you feel a stretch'], avoid: 'Letting your shoulders roll forward at the end' }),
    M('chest-fly', 'Dumbbell fly', flye({}), { on: ['chest'], also: ['frontDelts'], lift: hard, yaw: 25, cues: ['Keep a slight, fixed bend in your elbows', 'Open your arms wide until you feel your chest stretch', 'Bring the weights together as if hugging a barrel'], avoid: 'Bending your elbows more on the way up, which turns it into a press' }),
    M('cable-fly', 'Cable fly', flye({ cables: true }), { on: ['chest'], also: ['frontDelts'], lift: hard, yaw: 30, cues: ['Step forward so the cables pull your arms back', 'Keep your chest up and your elbows slightly bent', 'Sweep your hands together and squeeze for a moment'], avoid: 'Leaning your whole body into each rep' }),
    M('pec-deck', 'Pec deck', pecDeck({}), { on: ['chest'], also: ['frontDelts'], lift: hard, yaw: 40, cues: ['Set the seat so your hands are at chest height', 'Keep your back flat on the pad and your chest up', 'Bring the handles together, squeeze, then open slowly'], avoid: 'Letting the weight yank your arms back past your shoulders' }),
    M('push-up', 'Push-up', pushUp({}), { on: ['chest'], also: ['triceps', 'frontDelts', 'abs'], yaw: 65, cues: ['Hands just wider than your shoulders, body in one straight line', 'Squeeze your glutes and brace your stomach', 'Lower until your chest is just off the floor, elbows about 45° out'], avoid: 'Letting your hips sag or your head drop' }),
    M('dip', 'Dip', dip, { on: ['chest', 'triceps'], also: ['frontDelts'], yaw: 60, cues: ['Start with straight arms and your shoulders pressed down', 'Lean forward a little and lower until your upper arms are about level', 'Press back up without swinging your legs'], avoid: 'Dropping so deep that your shoulders roll forward' }),

    M('overhead-press', 'Overhead press', overhead({}), { on: ['frontDelts', 'sideDelts'], also: ['triceps', 'traps'], lift: hard, yaw: 40, cues: ['Start with the bar on your collarbones, forearms vertical', 'Squeeze your glutes and keep your ribs down', 'Move your head back, press straight up, then push your head through'], avoid: 'Leaning back to turn it into an incline press' }),
    M('db-shoulder-press', 'Dumbbell shoulder press', overhead({ db: true, sit: true }), { on: ['frontDelts', 'sideDelts'], also: ['triceps'], lift: hard, yaw: 30, cues: ['Start with the dumbbells at ear height, elbows slightly in front', 'Press up until your arms are straight over your shoulders', 'Lower under control back to your ears'], avoid: 'Arching your lower back off the pad' }),
    M('shoulder-press-machine', 'Machine shoulder press', machinePress({ up: true, x: 0.32 }), { on: ['frontDelts', 'sideDelts'], also: ['triceps'], lift: hard, yaw: 40, cues: ['Set the seat so the handles start at shoulder height', 'Keep your back on the pad and your ribs down', 'Press up smoothly and stop just short of locking hard'], avoid: 'Shrugging your shoulders up to your ears' }),
    M('lateral-raise', 'Lateral raise', raise({ side: true }), { on: ['sideDelts'], also: ['traps'], lift: hard, yaw: 15, cues: ['Lean forward slightly, elbows a little bent', 'Raise your arms out to the sides, leading with your elbows', 'Stop at shoulder height and lower slowly'], avoid: 'Swinging the weights or shrugging them up' }),
    M('cable-lateral-raise', 'Cable lateral raise', raise({ side: true, cables: true }), { on: ['sideDelts'], also: ['traps'], lift: hard, yaw: 15, cues: ['Set the pulley low and stand side-on to it', 'Raise your arm out to shoulder height, elbow slightly bent', 'Lower slowly and keep the cable tight at the bottom'], avoid: 'Leaning away to throw the weight up' }),
    M('front-raise', 'Front raise', raise({ side: false }), { on: ['frontDelts'], also: ['sideDelts'], lift: hard, yaw: 55, cues: ['Stand tall with your ribs down', 'Raise the weights to shoulder height with nearly straight arms', 'Lower slowly to your thighs'], avoid: 'Rocking back to start the rep' }),
    M('rear-delt-fly', 'Rear delt fly', rearFly, { on: ['rearDelts'], also: ['upperBack', 'traps'], lift: hard, yaw: 30, cues: ['Hinge until your back is nearly level with the floor', 'Open your arms wide with a slight bend in the elbows', 'Think about reaching out to the walls, not up'], avoid: 'Squeezing your shoulder blades hard, which shifts the work to your back' }),
    M('reverse-pec-deck', 'Reverse pec deck', pecDeck({ reverse: true }), { on: ['rearDelts'], also: ['upperBack'], lift: hard, yaw: 145, cues: ['Sit facing the pad with the handles at shoulder height', 'Sweep your arms out and back with your elbows slightly bent', 'Stop when your arms are in line with your body'], avoid: 'Pushing your chest off the pad to finish' }),
    M('face-pull', 'Face pull', facePull, { on: ['rearDelts', 'upperBack'], also: ['traps', 'biceps'], lift: hard, yaw: 50, cues: ['Set the rope at about face height', 'Pull toward your eyes and spread the rope apart', 'Finish with your elbows high and knuckles pointing back'], avoid: 'Using so much weight that you lean back' }),
    M('upright-row', 'Upright row', upright, { on: ['sideDelts', 'traps'], also: ['biceps'], lift: hard, yaw: 25, cues: ['Hold the bar at about shoulder width', 'Lead with your elbows and keep the bar close', 'Stop when your elbows reach shoulder height'], avoid: 'Pulling higher than your shoulders, which can pinch them' }),
    M('shrug', 'Shrug', shrug({}), { on: ['traps'], also: ['forearms'], lift: hard, yaw: 25, cues: ['Stand tall with your arms straight', 'Lift your shoulders straight up toward your ears', 'Pause at the top, then lower all the way'], avoid: 'Rolling your shoulders in circles' }),
    M('barbell-shrug', 'Barbell shrug', shrug({ bar: true }), { on: ['traps'], also: ['forearms'], lift: hard, yaw: 25, cues: ['Hold the bar just outside your thighs, arms straight', 'Lift your shoulders straight up toward your ears', 'Pause at the top, then lower all the way'], avoid: 'Bending your elbows to help the bar up' }),

    M('deadlift', 'Deadlift', hang({ low: 0.225, lean1: 60 }), { on: ['glutes', 'hamstrings', 'lowerBack'], also: ['quads', 'lats', 'traps', 'forearms'], start: 1, yaw: 65, cues: ['Bar over the middle of your feet, shoulders just in front of it', 'Brace your stomach and pull the slack out of the bar', 'Push the floor away and keep the bar against your legs'], avoid: 'Rounding your lower back or yanking the bar off the floor' }),
    M('sumo-deadlift', 'Sumo deadlift', hang({ low: 0.225, lean1: 46, x: 0.17, w: 0.34, yaw: 38, kneeOut: 1.1, z: 0.07 }), { on: ['glutes', 'quads', 'adductors'], also: ['hamstrings', 'lowerBack', 'traps'], start: 1, yaw: 25, cues: ['Take a wide stance with your toes turned out', 'Push your knees out over your toes and lift your chest', 'Drive through the floor and lock out hips and knees together'], avoid: 'Letting your hips shoot up before the bar moves' }),
    M('trap-bar-deadlift', 'Trap bar deadlift', hang({ low: 0.225, lean1: 47, x: 0.3, z: 0.03, thumb: FWD, over: 0, make: trapBar }), { on: ['glutes', 'quads', 'hamstrings'], also: ['lowerBack', 'traps', 'forearms'], start: 1, yaw: 55, cues: ['Stand in the middle and grip the center of the handles', 'Sit your hips down, chest up, arms long', 'Push the floor away and stand tall'], avoid: 'Leaning back at the top' }),
    M('romanian-deadlift', 'Romanian deadlift', hang({ low: 0.43, lean1: 72 }), { on: ['hamstrings', 'glutes'], also: ['lowerBack', 'forearms'], yaw: 70, cues: ['Start tall with soft knees', 'Push your hips back and slide the bar down your thighs', 'Stop when your hamstrings are tight, around mid-shin, then drive your hips forward'], avoid: 'Bending your knees more to reach lower, or rounding your back' }),
    M('db-romanian-deadlift', 'Dumbbell Romanian deadlift', hang({ low: 0.43, lean1: 72, x: 0.2, make: twoDB() }), { on: ['hamstrings', 'glutes'], also: ['lowerBack', 'forearms'], yaw: 70, cues: ['Hold the dumbbells in front of your thighs, knees soft', 'Push your hips back and keep the weights close to your legs', 'Stop when your hamstrings are tight, then stand up tall'], avoid: 'Turning it into a squat by bending your knees' }),
    M('good-morning', 'Good morning', goodMorning, { on: ['hamstrings', 'glutes'], also: ['lowerBack'], yaw: 70, cues: ['Set the bar on your upper back as for a squat', 'Push your hips back with soft knees and a flat back', 'Go down until you feel your hamstrings, then stand up'], avoid: 'Loading it like a squat; start light' }),
    M('kettlebell-swing', 'Kettlebell swing', kbSwing, { on: ['glutes', 'hamstrings'], also: ['lowerBack', 'abs'], lift: hard, fast: true, yaw: 65, cues: ['Hinge and hike the bell back between your legs', 'Snap your hips forward and stand tall', 'Let the bell float to chest height; your arms only guide it'], avoid: 'Squatting it or lifting it with your arms' }),
    M('back-extension', 'Back extension', backExt, { on: ['lowerBack', 'glutes'], also: ['hamstrings'], start: 1, yaw: 65, cues: ['Set the pad just below your hip bones', 'Fold at your hips with a flat back', 'Squeeze your glutes to come up until your body is straight'], avoid: 'Swinging up past a straight line' }),

    M('back-squat', 'Back squat', squat({}), { on: ['quads', 'glutes'], also: ['hamstrings', 'adductors', 'lowerBack'], yaw: 55, cues: ['Bar on your upper back, feet about shoulder width, toes slightly out', 'Sit down between your hips, knees over your toes', 'Go to thighs level or lower, then drive up through your whole foot'], avoid: 'Knees caving in or heels lifting' }),
    M('front-squat', 'Front squat', squat({ front: true, lean: 18, deep: 0.44 }), { on: ['quads'], also: ['glutes', 'abs', 'upperBack'], yaw: 50, cues: ['Rest the bar on the front of your shoulders, elbows high', 'Sit straight down and keep your chest up', 'Drive up while leading with your elbows'], avoid: 'Letting your elbows drop so the bar rolls forward' }),
    M('goblet-squat', 'Goblet squat', goblet, { on: ['quads', 'glutes'], also: ['adductors', 'abs'], yaw: 45, cues: ['Hold the dumbbell upright against your chest', 'Sit down between your knees with your chest up', 'Push through your whole foot to stand'], avoid: 'Letting the weight pull you forward' }),
    M('hack-squat', 'Hack squat', hack, { on: ['quads'], also: ['glutes'], yaw: 65, cues: ['Back and hips flat on the pad, feet in the middle of the platform', 'Lower slowly until your thighs are at least level with the platform', 'Push through your whole foot without locking hard at the top'], avoid: 'Letting your hips peel off the pad' }),
    M('leg-press', 'Leg press', incline({}), { on: ['quads', 'glutes'], also: ['hamstrings', 'adductors'], yaw: 95, cues: ['Feet about shoulder width in the middle of the plate', 'Lower until your knees are bent about 90° or a little more', 'Push through your whole foot and stop just short of locking out'], avoid: 'Going so deep that your lower back curls off the pad' }),
    M('leg-extension', 'Leg extension', kneeMachine(-12, 84, false), { on: ['quads'], lift: hard, yaw: 65, cues: ['Line your knees up with the machine’s hinge', 'Straighten your legs and squeeze for a moment', 'Lower slowly, all the way down'], avoid: 'Kicking the weight up and letting it drop' }),
    M('seated-leg-curl', 'Seated leg curl', kneeMachine(82, -22, true), { on: ['hamstrings'], also: ['calves'], lift: hard, yaw: 65, cues: ['Line your knees up with the hinge and lock the thigh pad down', 'Curl your heels under the seat', 'Let your legs straighten slowly to a full stretch'], avoid: 'Lifting your hips off the seat' }),
    M('lying-leg-curl', 'Lying leg curl', lyingCurl, { on: ['hamstrings'], also: ['calves'], lift: hard, yaw: 65, cues: ['Lie with your knees just past the edge of the pad', 'Keep your hips pressed down as you curl', 'Bring your heels toward your glutes, then lower slowly'], avoid: 'Letting your hips pop up' }),
    M('lunge', 'Lunge', split({}), { on: ['quads', 'glutes'], also: ['hamstrings', 'adductors'], yaw: 65, cues: ['Take a long enough step that both knees can bend to about 90°', 'Drop straight down until your back knee is just off the floor', 'Push through your front foot to come up'], avoid: 'Letting your front knee cave in' }),
    M('split-squat', 'Bulgarian split squat', split({ raised: 0.43, front: 0.46, back: -0.4, drop: 0.33, lean: 16 }), { on: ['quads', 'glutes'], also: ['hamstrings', 'adductors'], yaw: 65, cues: ['Rest the top of your back foot on a bench', 'Lean forward slightly and lower straight down', 'Push through your front foot; the back leg only helps you balance'], avoid: 'Standing so close to the bench that your front heel lifts' }),
    M('step-up', 'Step-up', stepUp, { on: ['quads', 'glutes'], also: ['hamstrings'], lift: hard, yaw: 65, cues: ['Put your whole foot on the box', 'Lean forward a little and push through that foot', 'Stand tall, then lower yourself slowly'], avoid: 'Jumping off your back foot' }),
    M('hip-thrust', 'Hip thrust', thrust({}), { on: ['glutes'], also: ['hamstrings', 'quads'], lift: hard, yaw: 65, cues: ['Rest your shoulder blades on the bench, bar over your hips', 'Chin tucked, drive through your heels', 'Finish with your shins vertical and body level, and squeeze'], avoid: 'Arching your lower back at the top' }),
    M('glute-bridge', 'Glute bridge', thrust({ bar: false, bench: false }), { on: ['glutes'], also: ['hamstrings'], lift: hard, yaw: 65, cues: ['Lie on your back with your heels close to your hips', 'Push through your heels and lift your hips', 'Make a straight line from shoulders to knees and squeeze'], avoid: 'Pushing up with your lower back' }),
    M('glute-kickback', 'Cable glute kickback', kickback, { on: ['glutes'], also: ['hamstrings'], lift: hard, yaw: 65, cues: ['Hold the machine and lean forward slightly', 'Push your heel back with a nearly straight leg', 'Squeeze at the top and return slowly'], avoid: 'Arching your back to lift the leg higher' }),
    M('hip-abduction', 'Hip abduction', hipMachine(6, 40, false), { on: ['glutes'], lift: hard, yaw: 40, cues: ['Sit back with your knees against the pads', 'Push your knees apart as far as you can', 'Pause, then come back slowly'], avoid: 'Letting the weight stack slam between reps' }),
    M('hip-adduction', 'Hip adduction', hipMachine(42, 7, true), { on: ['adductors'], lift: hard, yaw: 20, cues: ['Start with your legs apart at a comfortable stretch', 'Squeeze your knees together', 'Open slowly and stay in control'], avoid: 'Starting so wide that it hurts your groin' }),
    M('standing-calf-raise', 'Standing calf raise', calfStand, { on: ['calves'], lift: hard, yaw: 60, cues: ['Balls of your feet on the step, legs nearly straight', 'Rise as high as you can and pause', 'Lower your heels below the step for a full stretch'], avoid: 'Bouncing out of the bottom' }),
    M('seated-calf-raise', 'Seated calf raise', calfSit, { on: ['calves'], lift: hard, yaw: 60, cues: ['Pad on your lower thighs, balls of your feet on the step', 'Push up as high as you can and pause', 'Lower slowly until your calves stretch'], avoid: 'Short, bouncy reps' }),

    M('barbell-row', 'Bent-over row', bentRow({}), { on: ['lats', 'upperBack'], also: ['rearDelts', 'biceps', 'lowerBack'], lift: hard, yaw: 60, cues: ['Hinge forward with a flat back and soft knees', 'Pull the bar to your belly button, elbows going back', 'Lower until your arms are straight'], avoid: 'Standing up a little more with every rep' }),
    M('chest-supported-row', 'Chest-supported row', chestRow({ lean: 52 }), { on: ['upperBack', 'lats'], also: ['rearDelts', 'biceps'], lift: hard, yaw: 60, cues: ['Keep your chest on the pad the whole time', 'Pull your elbows back toward your hips', 'Squeeze, then let your arms hang and shoulders stretch'], avoid: 'Lifting your chest to move more weight' }),
    M('machine-row', 'Machine row', chestRow({ machine: true }), { on: ['upperBack', 'lats'], also: ['rearDelts', 'biceps'], lift: hard, yaw: 60, cues: ['Set the chest pad so you can just reach the handles', 'Pull your elbows back and squeeze your shoulder blades', 'Reach forward slowly for a full stretch'], avoid: 'Leaning back off the pad' }),
    M('db-row', 'One-arm dumbbell row', oneArmRow, { on: ['lats', 'upperBack'], also: ['rearDelts', 'biceps'], lift: hard, yaw: 60, cues: ['Hand and knee on the bench, back flat', 'Pull your elbow toward your hip', 'Lower until your arm is straight and your shoulder stretches'], avoid: 'Twisting your body to heave the weight up' }),
    M('t-bar-row', 'T-bar row', bentRow({ lean: 54, x: 0.075, thumb: FWD, belly: [1.16, 0.2], make: tBar }), { on: ['upperBack', 'lats'], also: ['rearDelts', 'biceps', 'lowerBack'], lift: hard, yaw: 60, cues: ['Straddle the bar and hinge with a flat back', 'Pull the handle to your upper stomach', 'Lower until your arms are straight without rounding'], avoid: 'Using your hips to bounce the weight up' }),
    M('seated-cable-row', 'Seated cable row', cableRow, { on: ['upperBack', 'lats'], also: ['rearDelts', 'biceps'], lift: hard, yaw: 65, cues: ['Sit tall with your knees slightly bent', 'Pull the handle to your stomach, elbows close', 'Reach forward to stretch without rounding your lower back'], avoid: 'Rocking back and forth' }),
    M('lat-pulldown', 'Lat pulldown', pulldown({}), { on: ['lats'], also: ['upperBack', 'biceps', 'rearDelts'], lift: hard, yaw: 145, cues: ['Lock your thighs under the pad and lean back slightly', 'Pull the bar to your upper chest, elbows toward your ribs', 'Let it rise slowly until your arms are straight'], avoid: 'Leaning far back or pulling the bar behind your neck' }),
    M('close-grip-pulldown', 'Close-grip pulldown', pulldown({ x: 0.075, neutral: true }), { on: ['lats'], also: ['upperBack', 'biceps'], lift: hard, yaw: 145, cues: ['Hold the handle with your palms facing each other', 'Pull it to your upper chest and keep your elbows in front', 'Let it rise slowly to a full stretch'], avoid: 'Turning it into a row by leaning back' }),
    M('pull-up', 'Pull-up', pullUp({}), { on: ['lats'], also: ['upperBack', 'biceps', 'forearms'], lift: hard, yaw: 145, cues: ['Hang with straight arms, palms facing away', 'Pull your shoulders down, then your elbows to your ribs', 'Get your chin over the bar and lower all the way'], avoid: 'Kicking or swinging to get up' }),
    M('chin-up', 'Chin-up', pullUp({ x: 0.2, thumb: OUT }), { on: ['lats', 'biceps'], also: ['upperBack', 'forearms'], lift: hard, yaw: 145, cues: ['Hang at shoulder width, palms facing you', 'Pull your elbows down in front of you', 'Get your chin over the bar and lower all the way'], avoid: 'Stopping short of straight arms at the bottom' }),
    M('straight-arm-pulldown', 'Straight-arm pulldown', straightArm, { on: ['lats'], also: ['triceps', 'abs'], lift: hard, yaw: 65, cues: ['Lean forward a little with your arms nearly straight', 'Sweep the bar down to your thighs', 'Let it rise until you feel your lats stretch'], avoid: 'Bending your elbows and pressing it down' }),

    M('barbell-curl', 'Barbell curl', curl({}), { on: ['biceps'], also: ['forearms'], lift: hard, yaw: 50, cues: ['Stand tall with your elbows by your sides', 'Curl the bar up without moving your upper arms', 'Lower slowly until your arms are straight'], avoid: 'Swinging your hips to start the rep' }),
    M('db-curl', 'Dumbbell curl', curl({ kind: 'db' }), { on: ['biceps'], also: ['forearms'], lift: hard, yaw: 45, cues: ['Palms facing up, elbows by your sides', 'Curl up and squeeze at the top', 'Lower slowly until your arms are straight'], avoid: 'Letting your elbows drift forward' }),
    M('hammer-curl', 'Hammer curl', curl({ kind: 'hammer' }), { on: ['biceps', 'forearms'], lift: hard, yaw: 45, cues: ['Hold the dumbbells with your palms facing in', 'Curl up with your thumbs leading', 'Keep your elbows still and lower slowly'], avoid: 'Turning your wrists or swinging' }),
    M('incline-curl', 'Incline dumbbell curl', curl({ kind: 'incline' }), { on: ['biceps'], also: ['forearms'], lift: hard, yaw: 55, cues: ['Lie back on the bench and let your arms hang straight down', 'Curl up without letting your elbows swing forward', 'Lower all the way for a full stretch'], avoid: 'Lifting your shoulders off the bench' }),
    M('preacher-curl', 'Preacher curl', preacher, { on: ['biceps'], also: ['forearms'], lift: hard, yaw: 55, cues: ['Upper arms flat on the pad, armpits at the top edge', 'Curl up until your forearms are nearly vertical', 'Lower slowly until your arms are almost straight'], avoid: 'Dropping into the bottom, where your elbows take the load' }),
    M('cable-curl', 'Cable curl', curl({ kind: 'cable' }), { on: ['biceps'], also: ['forearms'], lift: hard, yaw: 55, cues: ['Stand close to the machine with your elbows by your sides', 'Curl the bar up and squeeze', 'Lower slowly and keep the cable tight'], avoid: 'Leaning back against the weight' }),
    M('triceps-pushdown', 'Triceps pushdown', pushdown({}), { on: ['triceps'], lift: hard, yaw: 50, cues: ['Pin your elbows to your sides', 'Push down until your arms are straight and squeeze', 'Let the bar rise to about chest height'], avoid: 'Leaning over the bar to push with your body' }),
    M('rope-pushdown', 'Rope pushdown', pushdown({ rope: true }), { on: ['triceps'], lift: hard, yaw: 50, cues: ['Pin your elbows to your sides', 'Push down and spread the rope apart at the bottom', 'Let it rise slowly to about chest height'], avoid: 'Letting your elbows drift forward' }),
    M('skull-crusher', 'Skull crusher', skull, { on: ['triceps'], yaw: 55, cues: ['Tilt your upper arms slightly back toward your head', 'Bend only at the elbows and lower the bar to just behind your forehead', 'Straighten your arms without moving your shoulders'], avoid: 'Letting your elbows flare out' }),
    M('overhead-triceps', 'Overhead triceps extension', overheadExt({}), { on: ['triceps'], lift: hard, yaw: 60, cues: ['Hold one dumbbell overhead with both hands', 'Lower it behind your head and feel the stretch', 'Straighten your arms and keep your elbows pointing forward'], avoid: 'Arching your lower back' }),
    M('cable-overhead-triceps', 'Cable overhead extension', overheadExt({ cables: true }), { on: ['triceps'], lift: hard, yaw: 65, cues: ['Face away from the machine with one foot forward', 'Start with your hands behind your head, elbows bent', 'Straighten your arms forward and up without moving your upper arms'], avoid: 'Pushing with your whole body' }),

    M('crunch', 'Crunch', crunch, { on: ['abs'], also: ['obliques'], lift: hard, yaw: 65, cues: ['Lower back on the floor, hands lightly behind your head', 'Curl your ribs toward your hips', 'Lower slowly without relaxing'], avoid: 'Pulling on your neck' }),
    M('cable-crunch', 'Cable crunch', cableCrunch, { on: ['abs'], also: ['obliques'], lift: hard, yaw: 65, cues: ['Kneel and hold the rope beside your head', 'Curl your ribs down toward your hips', 'Keep your hips still and come up slowly'], avoid: 'Sitting back and pulling with your arms' }),
    M('plank', 'Plank', plank, { on: ['abs'], also: ['obliques', 'glutes', 'frontDelts'], hold: true, yaw: 65, cues: ['Elbows under your shoulders', 'Squeeze your glutes and pull your ribs down', 'Hold one straight line and keep breathing'], avoid: 'Letting your hips sag or pike up' }),
    M('hanging-leg-raise', 'Hanging leg raise', legRaise, { on: ['abs'], also: ['obliques', 'forearms'], lift: hard, yaw: 65, cues: ['Hang with straight arms and tight shoulders', 'Raise your legs and curl your hips up', 'Lower slowly and stop any swing'], avoid: 'Swinging your legs up' }),
    M('russian-twist', 'Russian twist', twist, { on: ['obliques'], also: ['abs'], lift: hard, even: true, yaw: 30, cues: ['Lean back with a long spine', 'Turn your ribs and shoulders, not just your arms', 'Move slowly from side to side'], avoid: 'Rounding your back' }),
    M('ab-wheel', 'Ab wheel rollout', wheel, { on: ['abs'], also: ['lats', 'obliques'], yaw: 65, cues: ['Start on your knees with your hips tucked under', 'Roll out as far as you can with a flat back', 'Pull back with your abs'], avoid: 'Letting your lower back sag' }),
  ];
}
