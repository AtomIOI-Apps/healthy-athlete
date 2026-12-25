// The skeleton and the solver that turns "hands here, feet there" into joint rotations.
import { V, add, sub, mul, mad, dot, cross, len, norm, reject, clamp, I, app, mm, tr, quat, rx, ry, rz, axisAngle, align, twistAbout, lerp } from './math.mjs';

/** Parent of each bone. L/R pairs share a definition. `Twist` bones take half of the next joint's roll. */
const center = [['pelvis', null], ['lumbar', 'pelvis'], ['thorax', 'lumbar'], ['neck', 'thorax'], ['head', 'neck']];
const paired = [['clavicle', 'thorax'], ['upperArm', 'clavicle'], ['foreArm', 'upperArm'], ['foreArmTwist', 'foreArm'],
  ['hand', 'foreArmTwist'], ['fingers1', 'hand'], ['fingers2', 'fingers1'], ['thumb', 'hand'],
  ['thigh', 'pelvis'], ['shin', 'thigh'], ['foot', 'shin'], ['toes', 'foot']];
const isCenter = n => center.some(c => c[0] === n);
export const BONES = [...center.map(([name, parent]) => ({ name, parent })),
  ...['L', 'R'].flatMap(s => paired.map(([n, p]) => ({ name: n + s, parent: isCenter(p) ? p : p + s })))];
export const INDEX = Object.fromEntries(BONES.map((b, i) => [b.name, i]));

/** Each bone's turn relative to its parent, as the app stores it. */
export const locals = ({ R }) => BONES.map(({ name, parent }) => quat(parent ? mm(tr(R[parent]), R[name]) : R[name]));

export class Rig {
  /** `joints`: rest positions of the middle and left bones; `palm`: which way the left palm faces at rest. */
  constructor(joints, palm) {
    this.rest = {};
    for (const [k, p] of Object.entries(joints)) {
      this.rest[k] = p;
      if (k.endsWith('L')) this.rest[k.slice(0, -1) + 'R'] = [-p[0], p[1], p[2]];
    }
    const r = this.rest, d = (a, b) => len(sub(r[a], r[b]));
    this.upperArm = d('upperArmL', 'foreArmL'); this.foreArm = d('foreArmL', 'handL');
    this.thigh = d('thighL', 'shinL'); this.shin = d('shinL', 'footL');
    this.ankle = r.footL[1];
    this.palm = palm;
    this.hipDrop = r.pelvis[1] - r.thighL[1];
    /** From the wrist to the middle of a bar held in the fist: along the hand, and out of the palm. */
    this.gripAlong = 0.085; this.gripOut = 0.032;
  }

  offset(bone) { const b = BONES[INDEX[bone]]; return b.parent ? sub(this.rest[bone], this.rest[b.parent]) : this.rest[bone]; }

  /**
   * spec: pelvis {p, pitch, yaw, roll}, lumbar/thorax/neck/head pitch (+ = bend forward), twist, side,
   * leg/arm (left side, mirrored to the right) or legs/arms {L, R}.
   * leg: {ankle, yaw, pitch, knee, toes}; arm: {at, thumb, elbow, shrug, forward} or {point, dir, palm, ...} for open hands.
   */
  solve(spec) {
    const R = {}, P = {}, slip = [];
    const place = (bone, rot) => {
      const parent = BONES[INDEX[bone]].parent;
      P[bone] = parent ? add(P[parent], app(R[parent], this.offset(bone))) : spec.pelvis.p;
      R[bone] = rot;
    };
    const pel = spec.pelvis;
    place('pelvis', mm(ry(pel.yaw ?? 0), mm(rx(pel.pitch ?? 0), rz(pel.roll ?? 0))));
    const bend = (parent, pitch = 0, twist = 0, side = 0) => mm(R[parent], mm(ry(twist), mm(rx(pitch), rz(side))));
    place('lumbar', bend('pelvis', spec.lumbar, (spec.twist ?? 0) * 0.4, (spec.side ?? 0) * 0.5));
    place('thorax', bend('lumbar', spec.thorax, (spec.twist ?? 0) * 0.6, (spec.side ?? 0) * 0.5));
    place('neck', bend('thorax', (spec.neck ?? 0) * 0.5));
    place('head', bend('neck', (spec.neck ?? 0) * 0.5));

    for (const s of ['L', 'R']) {
      const side = s === 'L' ? 1 : -1, flip = v => side === 1 ? v : [-v[0], v[1], v[2]];
      const leg = spec.legs ? spec.legs[s] : spec.leg, legMirror = spec.legs ? (v => v) : flip;
      this.#leg(s, side, leg, legMirror, spec.legs ? 1 : side, R, P, place, slip);
      const arm = spec.arms ? spec.arms[s] : spec.arm, armMirror = spec.arms ? (v => v) : flip;
      this.#arm(s, side, arm, armMirror, R, P, place, slip);
    }
    return { R, P, slip };
  }

  /** Where the middle joint goes, and how far the end falls short of its target. */
  #bend(from, to, a, b, pole) {
    const d = sub(to, from), full = len(d), reach = clamp(full, Math.abs(a - b) + 0.01, (a + b) * 0.9985);
    const dir = norm(d), out = reject(pole, dir);
    const along = (a * a - b * b + reach * reach) / (2 * reach), h = Math.sqrt(Math.max(0, a * a - along * along));
    return { mid: mad(mad(from, dir, along), out, h), end: mad(from, dir, reach), short: Math.abs(full - reach) };
  }

  #leg(s, side, leg, m, yawSign, R, P, place, slip) {
    const rest = this.rest, hipRest = rest['thigh' + s], kneeRest = rest['shin' + s], ankleRest = rest['foot' + s];
    place('thigh' + s, I);
    const pole = norm(m(leg.knee ?? [0.25, 0, 1]));
    const { mid, end, short } = this.#bend(P['thigh' + s], m(leg.ankle), this.thigh, this.shin, pole);
    if (short > 0.004) slip.push(`foot${s} ${(short * 100).toFixed(1)}cm`);
    const fwd = [0, 0, 1];
    const bendDir = reject(sub(mid, mix2(P['thigh' + s], end)), norm(sub(end, P['thigh' + s])));
    const straight = len(sub(mid, mix2(P['thigh' + s], end))) < 0.02;
    const f = straight ? pole : bendDir;
    R['thigh' + s] = align(sub(kneeRest, hipRest), fwd, sub(mid, P['thigh' + s]), f);
    // The shin's front: the same plane, turned with the knee.
    const hinge = norm(cross(sub(mid, P['thigh' + s]), f)), hingeRest = norm(cross(sub(kneeRest, hipRest), fwd));
    place('shin' + s, align(sub(ankleRest, kneeRest), hingeRest, sub(end, mid), hinge));
    const footR = mm(ry((leg.yaw ?? 0) * yawSign), rx(leg.pitch ?? 0));
    place('foot' + s, leg.follow ? mm(R['shin' + s], rx(leg.follow === true ? 0 : leg.follow)) : footR);
    place('toes' + s, mm(R['foot' + s], rx(leg.toes ?? 0)));
  }

  #arm(s, side, arm, m, R, P, place, slip) {
    const rest = this.rest, shoulderRest = rest['upperArm' + s], elbowRest = rest['foreArm' + s], wristRest = rest['hand' + s];
    const goal = m(arm.at ?? arm.point), T = R.thorax;
    // The collarbone lifts and swings with the arm.
    const neutral = add(P.thorax, app(T, sub(shoulderRest, rest.thorax)));
    const local = app(tr(T), norm(sub(goal, neutral)));
    const lift = clamp((local[1] + 0.2) * 24, 0, 26) + (arm.shrug ?? 0), swing = clamp(local[2] * 10, -12, 10) + (arm.forward ?? 0);
    place('clavicle' + s, mm(T, mm(ry(-side * swing), rz(side * lift))));
    place('upperArm' + s, I);
    const shoulder = P['upperArm' + s], pole = norm(m(arm.elbow));
    const thumb = arm.thumb && norm(m(arm.thumb));
    let dir = norm(sub(goal, shoulder)), palm, wrist, joint;
    for (let i = 0; i < 12; i++) {
      if (thumb) {
        const wanted = arm.dir ? norm(m(arm.dir)) : dir;
        const hand = reject(wanted, thumb);
        palm = side === 1 ? cross(hand, thumb) : cross(thumb, hand);
        this.hand = hand;
        wrist = mad(mad(goal, hand, -this.gripAlong), palm, -this.gripOut);
        joint = this.#bend(shoulder, wrist, this.upperArm, this.foreArm, pole);
        joint.hand = hand;
      } else {
        palm = norm(m(arm.palm)); const hand = reject(m(arm.dir), palm);
        joint = this.#bend(shoulder, goal, this.upperArm, this.foreArm, pole);
        joint.hand = hand;
      }
      dir = norm(sub(joint.end, joint.mid));
    }
    if (joint.short > 0.004) slip.push(`hand${s} ${(joint.short * 100).toFixed(1)}cm`);
    // Elbows fold forward from the rest pose, about the same hinge for both halves of the arm.
    const upRest = norm(sub(elbowRest, shoulderRest)), loRest = norm(sub(wristRest, elbowRest));
    const hingeRest = norm(cross(upRest, [0, 0, 1]));
    const up = norm(sub(joint.mid, shoulder)), lo = norm(sub(joint.end, joint.mid));
    let hinge = cross(up, lo);
    hinge = len(hinge) < 0.06 ? norm(cross(up, mul(reject(pole, up), -1))) : norm(hinge);
    R['upperArm' + s] = align(upRest, hingeRest, up, hinge);
    place('foreArm' + s, align(loRest, hingeRest, lo, hinge));
    // Hand, then half its roll goes to the forearm.
    const handRest = norm(sub(rest['fingers1' + s], wristRest)), palmRest = side === 1 ? this.palm : [-this.palm[0], this.palm[1], this.palm[2]];
    const handR = align(handRest, palmRest, joint.hand, palm);
    const roll = twistAbout(mm(tr(R['foreArm' + s]), handR), loRest);
    place('foreArmTwist' + s, mm(R['foreArm' + s], axisAngle(loRest, roll * 0.6)));
    place('hand' + s, handR);
    const curl = arm.curl ?? (thumb ? 1 : 0.12);
    const knuckles = norm(cross(handRest, palmRest));
    place('fingers1' + s, mm(handR, axisAngle(knuckles, 78 * curl)));
    place('fingers2' + s, mm(R['fingers1' + s], axisAngle(knuckles, 95 * curl)));
    place('thumb' + s, mm(handR, axisAngle(handRest, (side === 1 ? 1 : -1) * 35 * curl)));
    this.roll = roll;
  }
}
const mix2 = (a, b) => [(a[0] + b[0]) / 2, (a[1] + b[1]) / 2, (a[2] + b[2]) / 2];
