// Keypoint-Zustand auf der CPU für Elemente ohne Fläche (G8a: Licht 130) - Port von GFX/gfx_keypoint_eval.gd
// (A3DGFXKeyPointSet::TickAnimation / GetCurKeyPoint) und der Zeitrechnung der Treiber (gfx_light_130.gd apply_time).
// Gerechnet in f64 wie GDScript (Skalare); die Knoten speichern Vektoren und Farben in f32 - die Abweichung bleibt bei 1e-6.
//  - InterpolateMode != 0: Mischung Keypoint i -> i + 1, CtrlMethods ruhen.
//  - InterpolateMode 0: der Zustand läuft weiter, die CtrlMethods wirken analytisch darauf.
//  - Lineare Bewegungen verschieben die Drehzentren mit (ProcData.m_vAxisOff).
//  - GetCurKeyPoint addiert das Scale-Rauschen (CtrlType 109) zum Scale.
// CtrlEntry-Werte wie compile.rs particle_entry: 100 a = Dir, 102 / 103 a = Pos, b = Axis, 104 a = Pos, 105 a = Änderung je s
// (RGBA, 0..1), 106 a = (je s, Minimum, Maximum), 107 a = BaseColor, b = (Amplitude, WaveLen, Persistence, Oktaven),
// 108 / 111 a + b.x = Zeiten (ms), b.y = Count, b.z = Stufen, b.w = AlphaOnly, stages = Farben / Scale (x).

use crate::program::{CtrlEntry, KeyPoint, KpCurve, Light, EL_ENDLESS, LI_ALPHA_ENERGY, LI_POINT};

const INFINITE_SPAN_SEC: f64 = 4294967.295; // TimeSpan -1 = 0xFFFFFFFF ms

#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct KpState {
    pub pos: [f64; 3],
    pub dir: [f64; 4], // Quaternion x, y, z, w
    pub color: [f64; 4],
    pub scale: f64,
    pub rad: f64,
}

// Zustand eines Lichts zu einer Zeit: Lage im Raum der GFX (Spalten der Drehung, Ort), Farbe, Energie
#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct LightState {
    pub on: bool,
    pub basis: [[f64; 3]; 3], // Spalten x, y, z
    pub origin: [f64; 3],
    pub color: [f64; 3],
    pub energy: f64,
}

fn fmod(a: f64, b: f64) -> f64 {
    a % b // wie C fmod / GDScript fmod (Vorzeichen von a)
}

// Element-Zeit in ms zur globalen Zeit active (gfx_keypoint_eval.gd element_time)
pub fn element_time(active: f64, global_loop: f64, start: f64, total: f64, repeat: f64, delay: f64) -> f64 {
    let loop_active = (total - start).max(0.001);
    let loop_full = loop_active + delay.max(0.0);
    if total <= 0.0 {
        return active;
    }
    let mut t_global = active;
    if repeat >= 0.0 {
        t_global = fmod(active, global_loop.max(0.001));
    }
    let since = t_global - start;
    if since < 0.0 {
        return t_global;
    }
    let current_loop = (since / loop_full).floor();
    if repeat >= 0.0 && current_loop >= repeat {
        return t_global;
    }
    start + fmod(since, loop_full)
}

fn state_of(kp: &KeyPoint) -> KpState {
    KpState {
        pos: kp.pos.map(|v| v as f64),
        dir: kp.dir.map(|v| v as f64),
        color: kp.color.map(|v| v as f64),
        scale: kp.scale as f64,
        rad: kp.rad as f64,
    }
}

// span_ms = Zeit seit StartTime
pub fn evaluate(kps: &[KeyPoint], span_ms: f64) -> KpState {
    let mut st = state_of(&kps[0]);
    let mut noise = 0.0;
    let mut axis_off = [0.0f64; 3];
    let mut remaining = span_ms;
    let last = kps.len() - 1;
    for i in 0..kps.len() {
        let kp = &kps[i];
        let ts = kp.span as f64;
        let infinite = ts < 0.0;
        let inside = infinite || remaining < ts || i == last;
        let t_in = if inside { remaining } else { ts };
        if kp.interp != 0 {
            if i == last {
                st = state_of(kp);
            } else {
                let portion = if infinite { 0.0 } else { (t_in / ts.max(0.001)).clamp(0.0, 1.0) };
                interpolate(&mut st, kp, &kps[i + 1], portion);
            }
        } else {
            let kp_span_sec = if infinite { INFINITE_SPAN_SEC } else { ts / 1000.0 };
            axis_off = process_ctrls(&kp.ctrls, &kp.curves, &mut st, &mut noise, t_in / 1000.0, kp_span_sec, axis_off);
        }
        if inside {
            break;
        }
        remaining -= ts;
    }
    st.scale += noise;
    st
}

fn lerp(a: f64, b: f64, f: f64) -> f64 {
    a + (b - a) * f
}

// A3DGFXKeyPointSet::Interpolate (Richtung nur bei enumInterpAll = 1)
fn interpolate(st: &mut KpState, k1: &KeyPoint, k2: &KeyPoint, f: f64) {
    for c in 0..4 {
        st.color[c] = lerp(k1.color[c] as f64, k2.color[c] as f64, f);
    }
    st.rad = lerp(k1.rad as f64, k2.rad as f64, f);
    st.scale = lerp(k1.scale as f64, k2.scale as f64, f);
    for c in 0..3 {
        st.pos[c] = lerp(k1.pos[c] as f64, k2.pos[c] as f64, f);
    }
    if k1.interp == 1 {
        st.dir = slerp(k1.dir.map(|v| v as f64), k2.dir.map(|v| v as f64), f);
    }
}

fn v3(a: &[f32; 4]) -> [f64; 3] {
    [a[0] as f64, a[1] as f64, a[2] as f64]
}

fn add(a: [f64; 3], b: [f64; 3]) -> [f64; 3] {
    [a[0] + b[0], a[1] + b[1], a[2] + b[2]]
}

fn sub(a: [f64; 3], b: [f64; 3]) -> [f64; 3] {
    [a[0] - b[0], a[1] - b[1], a[2] - b[2]]
}

fn mul(a: [f64; 3], s: f64) -> [f64; 3] {
    [a[0] * s, a[1] * s, a[2] * s]
}

fn len(a: [f64; 3]) -> f64 {
    (a[0] * a[0] + a[1] * a[1] + a[2] * a[2]).sqrt()
}

fn cross(a: [f64; 3], b: [f64; 3]) -> [f64; 3] {
    [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]]
}

// Quaternion(Achse normiert, Winkel)
fn quat_axis(axis: [f64; 3], angle: f64) -> [f64; 4] {
    let (s, c) = (angle * 0.5).sin_cos();
    [axis[0] * s, axis[1] * s, axis[2] * s, c]
}

fn qmul(a: [f64; 4], b: [f64; 4]) -> [f64; 4] {
    [
        a[3] * b[0] + a[0] * b[3] + a[1] * b[2] - a[2] * b[1],
        a[3] * b[1] + a[1] * b[3] + a[2] * b[0] - a[0] * b[2],
        a[3] * b[2] + a[2] * b[3] + a[0] * b[1] - a[1] * b[0],
        a[3] * b[3] - a[0] * b[0] - a[1] * b[1] - a[2] * b[2],
    ]
}

pub fn qrot(q: [f64; 4], v: [f64; 3]) -> [f64; 3] {
    let u = [q[0], q[1], q[2]];
    let t = mul(cross(u, v), 2.0);
    add(add(v, mul(t, q[3])), cross(u, t))
}

fn qnorm(q: [f64; 4]) -> [f64; 4] {
    let l = (q[0] * q[0] + q[1] * q[1] + q[2] * q[2] + q[3] * q[3]).sqrt();
    if l > 0.0 {
        q.map(|v| v / l)
    } else {
        q
    }
}

// Godot Quaternion.slerp
fn slerp(a: [f64; 4], b: [f64; 4], w: f64) -> [f64; 4] {
    let mut cosom = a[0] * b[0] + a[1] * b[1] + a[2] * b[2] + a[3] * b[3];
    let mut to = b;
    if cosom < 0.0 {
        cosom = -cosom;
        to = b.map(|v| -v);
    }
    let (s0, s1) = if 1.0 - cosom > 0.00001 {
        let omega = cosom.acos();
        let sinom = omega.sin();
        (((1.0 - w) * omega).sin() / sinom, (w * omega).sin() / sinom)
    } else {
        (1.0 - w, w)
    };
    [s0 * a[0] + s1 * to[0], s0 * a[1] + s1 * to[1], s0 * a[2] + s1 * to[2], s0 * a[3] + s1 * to[3]]
}

// CtrlMethods eines Keypoints analytisch über die Keypoint-Zeit t (s) -> neuer Achs-Versatz
fn process_ctrls(ctrls: &[CtrlEntry], curves: &[KpCurve], st: &mut KpState, noise: &mut f64, t: f64, kp_span_sec: f64,
    axis_off: [f64; 3]) -> [f64; 3] {
    let mut lin = [0.0f64; 3];
    let mut jump = [0.0f64; 3]; // CurveMove 110 (S3g): Sprung auf den Pfad, verschiebt auch die Drehzentren danach
    let mut p_rel = st.pos;
    for c in ctrls {
        let s = c.start as f64;
        let e = c.end as f64;
        if t < s || (e >= 0.0 && s > e) {
            continue;
        }
        let a0 = s;
        let a1 = if e < 0.0 { t } else { t.min(e) };
        let dist = if (100..=104).contains(&c.ty) {
            c.vel as f64 * (a1 - a0) + 0.5 * c.acc as f64 * (a1 * a1 - a0 * a0)
        } else {
            0.0
        };
        match c.ty {
            100 => lin = add(lin, mul(v3(&c.a), dist)),
            101 => st.rad += dist,
            102 | 103 => {
                let axis = v3(&c.b);
                let l = len(axis);
                if l > 0.000001 && dist != 0.0 {
                    let q = quat_axis(mul(axis, 1.0 / l), dist);
                    let ctr = add(add(v3(&c.a), axis_off), jump);
                    p_rel = add(qrot(q, sub(p_rel, ctr)), ctr);
                    if c.ty == 102 {
                        st.dir = qnorm(qmul(q, st.dir));
                    }
                }
            }
            104 => {
                if c.vel != 0.0 {
                    let ctr = add(add(v3(&c.a), axis_off), jump);
                    let r = sub(p_rel, ctr);
                    let rl = len(r);
                    if rl > 0.000001 {
                        p_rel = add(ctr, mul(r, (rl + dist).max(0.0) / rl));
                    }
                }
            }
            105 => {
                for k in 0..4 {
                    st.color[k] = (st.color[k] + c.a[k] as f64 * (a1 - a0)).clamp(0.0, 1.0);
                }
            }
            106 => {
                st.scale = (st.scale + c.a[0] as f64 * (a1 - a0)).max(c.a[1] as f64).min(c.a[2] as f64);
            }
            107 => {
                let n = fbm1d(a1 * 1000.0 / (c.b[1] as f64).max(1.0), c.b[3] as i32, c.b[2] as f64);
                st.color = [c.a[0] as f64, c.a[1] as f64, c.a[2] as f64,
                    (c.a[3] as f64 + (n * 2.0 - 1.0) * c.b[0] as f64 / 255.0).clamp(0.0, 1.0)];
            }
            108 => {
                let n = stages(c);
                if n > 0 {
                    let col = stage_value(c, n, a1 * 1000.0, 4);
                    if c.b[3] != 0.0 {
                        st.color[3] = col[3];
                    } else {
                        st.color = col;
                    }
                }
            }
            109 => {
                *noise = fbm1d(a1 * 1000.0 / (c.b[1] as f64).max(0.001), c.b[3] as i32, c.b[2] as f64) * c.b[0] as f64;
            }
            110 => {
                // CurveMove: Position absolut auf den Pfad (Ratio = Zeit / Keypoint-Dauer), CalcDir: Ausrichtung des Pfads
                if let Some(cv) = curves.get(c.b[0] as usize) {
                    let (new_pos, q) = curve_point(cv, a1 / kp_span_sec.max(0.000001));
                    jump = add(jump, sub(new_pos, add(p_rel, lin)));
                    p_rel = sub(new_pos, lin);
                    if c.b[2] != 0.0 {
                        st.dir = q;
                    }
                }
            }
            111 => {
                let n = stages(c);
                if n > 0 {
                    st.scale = stage_value(c, n, a1 * 1000.0, 1)[0];
                }
            }
            _ => {}
        }
    }
    st.pos = add(p_rel, lin);
    add(add(axis_off, lin), jump)
}

// A3DGFXCtrlCurveMove::GetInterpPoint wie gfx_curve_path.gd interp_point: Abschnitt nach dem Anteil der Bogenlänge, Ort linear,
// Ausrichtung slerp; nach dem letzten Punkt dieser
fn curve_point(cv: &KpCurve, ratio: f64) -> ([f64; 3], [f64; 4]) {
    let n = cv.points.len();
    let p = |i: usize| cv.points[i].map(|v| v as f64);
    let q = |i: usize| cv.quats.get(i).copied().unwrap_or([0.0, 0.0, 0.0, 1.0]).map(|v| v as f64);
    let r = |i: usize| cv.ratios.get(i).copied().unwrap_or(0.0) as f64;
    if n == 0 {
        return ([0.0; 3], [0.0, 0.0, 0.0, 1.0]);
    }
    let mut cur = 0;
    while cur + 1 < n {
        if ratio <= r(cur + 1) {
            break;
        }
        cur += 1;
    }
    if cur + 1 >= n {
        return (p(n - 1), q(n - 1));
    }
    let f = (ratio - r(cur)) / (r(cur + 1) - r(cur)).max(0.000001);
    let (a, b) = (p(cur), p(cur + 1));
    ([a[0] + (b[0] - a[0]) * f, a[1] + (b[1] - a[1]) * f, a[2] + (b[2] - a[2]) * f], slerp(q(cur), q(cur + 1), f))
}

// Stufen einer 108 / 111: Count (höchstens 5) und vorhandene Zeiten / Werte
fn stages(c: &CtrlEntry) -> usize {
    let count = (c.b[1] as i32).clamp(0, 5) as usize;
    count.min(c.b[2].max(0.0) as usize)
}

fn stage_time(c: &CtrlEntry, k: usize) -> f64 {
    (if k < 4 { c.a[k] } else { c.b[0] }) as f64
}

// A3DGFXCtrlClTrans / A3DGFXCtrlScaleTrans::Process (Zeit in ms): Farb- oder Scale-Stufen
fn stage_value(c: &CtrlEntry, count: usize, t_ms: f64, comps: usize) -> [f64; 4] {
    let mut seg = 0;
    let mut span = t_ms;
    while seg < count {
        let ts = stage_time(c, seg);
        if span < ts {
            break;
        }
        span -= ts;
        seg += 1;
    }
    let mut portion = 1.0;
    if seg >= count {
        seg = count - 1;
    } else {
        portion = (span / stage_time(c, seg).max(0.0001)).min(1.0);
    }
    let mut out = [0.0f64; 4];
    for k in 0..comps {
        out[k] = lerp(c.stages[seg][k] as f64, c.stages[seg + 1][k] as f64, portion);
    }
    out
}

// Gleiches Rauschen wie die Knoten (gfx_keypoint_eval.gd _fbm1d, CtrlType 107 / 109)
pub fn fbm1d(mut x: f64, octaves: i32, persistence: f64) -> f64 {
    let mut v = 0.0;
    let mut a = 0.5;
    for _ in 0..octaves.min(8).max(0) {
        v += a * noise1d(x);
        x *= 2.0;
        a *= persistence;
    }
    v
}

fn noise1d(p: f64) -> f64 {
    let i = p.floor();
    let f = p - i;
    lerp(hash12(i), hash12(i + 1.0), f * f * (3.0 - 2.0 * f))
}

fn hash12(p: f64) -> f64 {
    let v = (p * 12.9898).sin() * 43758.5453;
    let r = v % 1.0;
    if r < 0.0 {
        r + 1.0
    } else {
        r
    }
}

// Licht zur GFX-Zeit active_ms (gfx_light_130.gd apply_time): aus vor StartTime, in der RepeatDelay-Pause und nach dem Ende
pub fn light_state(l: &Light, active_ms: f64, global_loop: f64) -> LightState {
    let mut out = LightState::default();
    if l.keypoints.is_empty() {
        return out;
    }
    let (start, total) = (l.start as f64, l.total as f64);
    let t = element_time(active_ms, global_loop, start, total, l.repeat as f64, l.delay as f64);
    if !(l.flags & EL_ENDLESS != 0 || (t >= start && t <= total)) {
        return out;
    }
    let mut st = evaluate(&l.keypoints, t - start);
    if !crate::bind::apply(l.bind.as_deref(), &mut st, active_ms, global_loop) {
        return out; // BindEle: Ziel nicht aktiv - Licht aus
    }
    out.on = true;
    out.basis = [[1.0, 0.0, 0.0], [0.0, 1.0, 0.0], [0.0, 0.0, 1.0]];
    if l.kind != LI_POINT {
        // Angelica leuchtet entlang +Z der Keypoint-Richtung, Godot-Lichter entlang -Z (Basis.looking_at)
        let d = qrot(st.dir, [0.0, 0.0, 1.0]);
        let dl = len(d);
        if dl > 0.000001 {
            let dir = mul(d, 1.0 / dl);
            let up = if dir[1].abs() > 0.999 { [1.0, 0.0, 0.0] } else { [0.0, 1.0, 0.0] };
            let z = mul(dir, -1.0);
            let x0 = cross(up, z);
            let x = mul(x0, 1.0 / len(x0).max(1e-12));
            let y = cross(z, x);
            out.basis = [x, y, z];
        }
    }
    out.origin = st.pos;
    out.color = [st.color[0], st.color[1], st.color[2]];
    out.energy = l.energy as f64 * if l.flags & LI_ALPHA_ENERGY != 0 { st.color[3] * 2.0 } else { 1.0 };
    out
}
