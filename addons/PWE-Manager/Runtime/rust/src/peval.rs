// Partikel eines Partikel-Elements (120 / 121 / 123 / 124; Performance-Fahrplan 3, C2a) zu einer GFX-Zeit auf der CPU: dieselbe
// Rechnung wie der Universal-Shader der Knoten-Partikel (create_id_120.gd: vertex(), eval_particle, emitter_state,
// _gen_universal_affectors, Emitter-Hooks der create_id_12x.gd; CPU-Fassung gfx_particle_eval.gd) in f32 - zustandslos:
// jeder Platz des Pools rechnet aus Emissionsnummer, Alter und dem 32-Bit-Zufall (seed) seinen Partikel. Ausgabe je Partikel
// vier Ecken in Weltkoordinaten (Billboard zur Kamera, 3D-Fläche oder entlang der Flugrichtung), Bildkoordinaten der
// Bildfolge und die Farbe - direkt für die Bündel (draw.rs Batch).
// Ungebundene Partikel (IsBind 0, G7): Angelica speichert sie mit absoluter Lage (IsParticlePosAbs) - bewegt sich die GFX,
// bleiben sie dort, wo sie ausgestoßen wurden. Dafür gibt der Effekt-Manager je Instanz eine Lage-Geschichte (Trail: Lage der
// GFX vor age s im Raum von jetzt); ohne sie rechnen sie mit der jetzigen Lage (feste GFX der Karte, Abspieler im Editor).

use godot::prelude::{Transform3D, Vector3};

use crate::eval::{elem_time, fbm1d_pub, Quad};
use crate::program::*;

type V3 = [f32; 3];
type Q = [f32; 4];

const TAU: f32 = std::f32::consts::TAU;
const PI: f32 = std::f32::consts::PI;
const AX_X: V3 = [1.0, 0.0, 0.0];
const AX_Y: V3 = [0.0, 1.0, 0.0];
const AX_Z: V3 = [0.0, 0.0, 1.0];
const QI: Q = [0.0, 0.0, 0.0, 1.0];

#[inline]
fn add(a: V3, b: V3) -> V3 {
    [a[0] + b[0], a[1] + b[1], a[2] + b[2]]
}
#[inline]
fn sub(a: V3, b: V3) -> V3 {
    [a[0] - b[0], a[1] - b[1], a[2] - b[2]]
}
#[inline]
fn mul(a: V3, s: f32) -> V3 {
    [a[0] * s, a[1] * s, a[2] * s]
}
#[inline]
fn mulv(a: V3, b: V3) -> V3 {
    [a[0] * b[0], a[1] * b[1], a[2] * b[2]]
}
#[inline]
fn dot(a: V3, b: V3) -> f32 {
    a[0] * b[0] + a[1] * b[1] + a[2] * b[2]
}
#[inline]
fn cross(a: V3, b: V3) -> V3 {
    [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]]
}
#[inline]
fn length(a: V3) -> f32 {
    dot(a, a).sqrt()
}
#[inline]
fn normalize(a: V3) -> V3 {
    let l = length(a);
    if l > 0.0 {
        mul(a, 1.0 / l)
    } else {
        a
    }
}
#[inline]
fn lerp(a: f32, b: f32, t: f32) -> f32 {
    a + (b - a) * t
}
// GLSL mod
#[inline]
fn gmod(x: f32, y: f32) -> f32 {
    x - y * (x / y).floor()
}
// quat_mul(a, b) == A3DQUATERNION a * b
fn qmul(a: Q, b: Q) -> Q {
    let av = [a[0], a[1], a[2]];
    let bv = [b[0], b[1], b[2]];
    let v = add(add(mul(bv, a[3]), mul(av, b[3])), cross(av, bv));
    [v[0], v[1], v[2], a[3] * b[3] - dot(av, bv)]
}
fn qaxis(axis: V3, angle: f32) -> Q {
    let l = length(axis);
    if l < 0.000001 {
        return QI;
    }
    let (s, c) = (angle * 0.5).sin_cos();
    let a = mul(axis, s / l);
    [a[0], a[1], a[2], c]
}
fn qrot(q: Q, v: V3) -> V3 {
    let u = [q[0], q[1], q[2]];
    add(v, mul(cross(u, add(cross(u, v), mul(v, q[3]))), 2.0))
}

// Zufall wie im Shader: uint-Hash aus Emission, Schlüssel und Random_Seed -> 0..1
fn rnd(seed: u32, idx: f32, k: f32) -> f32 {
    let mut h = (idx as u32)
        .wrapping_mul(747796405)
        .wrapping_add((k as u32).wrapping_mul(2891336453))
        .wrapping_add(seed.wrapping_mul(277803737));
    h ^= h >> 16;
    h = h.wrapping_mul(2246822519);
    h ^= h >> 13;
    h = h.wrapping_mul(3266489917);
    h ^= h >> 16;
    h as f32 / 4294967295.0
}
fn srnd(seed: u32, idx: f32, k: f32) -> f32 {
    rnd(seed, idx, k) * 2.0 - 1.0
}

// A3DParticleEmitter::GenDirection: +Z, zufällig um bis zu angle gekippt (gebunden ohne Emitter-Drehung)
fn gen_direction(p: &Particle, e_idx: f32, is_bind: bool, parent_rot: Q) -> V3 {
    let mut d = AX_Z;
    if p.angle != 0.0 {
        let az = rnd(p.seed, e_idx, 1.0) * TAU;
        d = qrot(qaxis([az.cos(), az.sin(), 0.0], rnd(p.seed, e_idx, 2.0) * p.angle), d);
    }
    if is_bind {
        d
    } else {
        qrot(parent_rot, d)
    }
}

fn rgb2hsv(c: V3) -> V3 {
    let k = [0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0];
    let mix4 = |a: [f32; 4], b: [f32; 4], t: f32| [lerp(a[0], b[0], t), lerp(a[1], b[1], t), lerp(a[2], b[2], t), lerp(a[3], b[3], t)];
    let p = mix4([c[2], c[1], k[3], k[2]], [c[1], c[2], k[0], k[1]], if c[2] <= c[1] { 1.0 } else { 0.0 });
    let q = mix4([p[0], p[1], p[3], c[0]], [c[0], p[1], p[2], p[0]], if p[0] <= c[0] { 1.0 } else { 0.0 });
    let d = q[0] - q[3].min(q[1]);
    [(q[2] + (q[3] - q[1]) / (6.0 * d + 1.0e-10)).abs(), d / (q[0] + 1.0e-10), q[0]]
}
fn hsv2rgb(c: V3) -> V3 {
    let fp = |x: f32| x - x.floor();
    let p = [(fp(c[0] + 1.0) * 6.0 - 3.0).abs(), (fp(c[0] + 2.0 / 3.0) * 6.0 - 3.0).abs(), (fp(c[0] + 1.0 / 3.0) * 6.0 - 3.0).abs()];
    let t = p.map(|v| (v - 1.0).clamp(0.0, 1.0));
    [c[2] * lerp(1.0, t[0], c[1]), c[2] * lerp(1.0, t[1], c[1]), c[2] * lerp(1.0, t[2], c[1])]
}

// Laufzeit einer CtrlMethod in ihrem KeyPoint (ctrl_run) -> (t_run, duration)
fn ctrl_run(c: &CtrlEntry, t_elem: f32) -> f32 {
    let kp_time = (t_elem - c.base).max(0.0);
    let mut t_run = (kp_time - c.start).max(0.0);
    if c.end >= 0.0 {
        t_run = t_run.min((c.end - c.start).max(0.0));
    } else if c.dur != -1.0 {
        t_run = t_run.min((c.dur - c.start).max(0.0));
    }
    t_run
}

// stage_value: mehrstufiger Übergang (108 Farbe / 111 Scale); None = Count 0
fn stage_value(c: &CtrlEntry, t_ms: f32) -> Option<[f32; 4]> {
    let stages = c.b[2] as i32;
    let stage_cnt = c.b[1] as i32;
    let mut v_out = c.stages[0];
    let mut stage_t = 0.0f32;
    let mut done = false;
    for s in 0..5i32 {
        if s >= stages {
            break;
        }
        if !done && stage_cnt >= s + 1 {
            let ts = (if s < 4 { c.a[s as usize] } else { c.b[0] }).max(0.0001);
            if t_ms <= stage_t + ts {
                let t = ((t_ms - stage_t) / ts).clamp(0.0, 1.0);
                let a = c.stages[s as usize];
                let b = c.stages[s as usize + 1];
                v_out = [lerp(a[0], b[0], t), lerp(a[1], b[1], t), lerp(a[2], b[2], t), lerp(a[3], b[3], t)];
                done = true;
            }
            stage_t += ts;
        }
    }
    if !done && stages > 0 {
        if stage_cnt >= 1 && stage_cnt <= stages {
            v_out = c.stages[stage_cnt as usize];
        }
        if stage_cnt > stages {
            v_out = c.stages[stages as usize];
        }
    }
    if stage_cnt > 0 {
        Some(v_out)
    } else {
        None
    }
}

#[derive(Clone, Copy)]
pub struct Emitter {
    pub pos: V3,
    pub rot: Q,
    pub scale: f32,
    pub rad: f32,
    pub alpha: f32,
}

// GetCurKeyPoint: KeyPoint 0 + CtrlMethods zur Element-Zeit (s)
pub fn emitter_state(p: &Particle, t_elem: f32) -> Emitter {
    let origin = if p.pa(PA_ORIGIN) { p.kp0_pos } else { [0.0; 3] };
    let mut e = Emitter { pos: origin, rot: p.kp0_dir, scale: p.kp0_scale, rad: p.kp0_rad, alpha: p.kp0_alpha };
    let mut offset = [0.0; 3];
    for c in &p.ctrls {
        let t_run = ctrl_run(c, t_elem);
        let dist = c.vel * t_run + 0.5 * c.acc * t_run * t_run;
        let a3 = [c.a[0], c.a[1], c.a[2]];
        match c.ty {
            100 => {
                let dir = if length(a3) > 0.0001 { normalize(a3) } else { [0.0; 3] };
                if !c.blocked {
                    offset = add(offset, mul(dir, dist));
                }
            }
            101 => e.rad += dist,
            104 => {
                let diff = sub(origin, a3);
                let dir = if length(diff) > 0.0001 { normalize(diff) } else { [0.0; 3] };
                if !c.blocked {
                    offset = add(offset, mul(dir, dist));
                }
            }
            105 => e.alpha = (e.alpha + c.a[3] * t_run).clamp(0.0, 1.0),
            106 => e.scale = (e.scale + c.a[0] * t_run).max(c.a[1]).min(c.a[2]),
            107 => {
                let n = fbm1d_pub(t_run * c.b[1].max(0.001), c.b[3] as i32, c.b[2]);
                let flicker = (1.0 + (n - 0.5) * c.b[0] * 0.001 * 2.0).max(0.0);
                e.alpha = (c.a[3] * flicker).clamp(0.0, 1.0);
            }
            108 | 111 => {
                if let Some(v) = stage_value(c, t_run * 1000.0) {
                    if c.ty == 108 {
                        e.alpha = v[3].clamp(0.0, 1.0);
                    } else {
                        e.scale = v[0];
                    }
                }
            }
            109 => {
                let n = fbm1d_pub((t_run * 1000.0) / c.b[1].max(0.001), c.b[3] as i32, c.b[2]);
                e.scale += n * c.b[0];
            }
            _ => {}
        }
    }
    for o in &p.orbits {
        let c = CtrlEntry { start: o.start, end: o.end, base: o.base, dur: o.dur, ..Default::default() };
        let t_run = ctrl_run(&c, t_elem);
        let angle = o.vel * t_run + 0.5 * o.acc * t_run * t_run;
        let q = qaxis(o.axis, angle);
        e.pos = add(qrot(q, sub(e.pos, o.pos)), o.pos);
        if o.ty == 102 {
            e.rot = qmul(q, e.rot);
        }
    }
    e.pos = add(e.pos, offset);
    // Pfad 110 (S3g): Ort und Richtung des Emitters aus den Keypoints wie das Original (kpeval.rs, wie path_pose im Shader)
    if !p.path.is_empty() {
        let st = crate::kpeval::evaluate(&p.path, (t_elem * 1000.0) as f64);
        e.pos = st.pos.map(|v| v as f32);
        e.rot = st.dir.map(|v| v as f32);
    }
    e
}

// InitParticle der Emitter -> (p_rel, move_dir, p_rot)
fn emitter_init(p: &Particle, e_idx: f32, is_bind: bool, ee_rot: Q, ee_scale: f32, par_dir: Q) -> (V3, V3, Q) {
    let s = p.seed;
    let area = |u: V3| {
        let local = mul(mulv(u, p.area), 0.5);
        if is_bind {
            local
        } else {
            qrot(ee_rot, mul(local, ee_scale))
        }
    };
    let rot0 = if is_bind { QI } else { par_dir };
    match p.kind {
        121 => {
            let u = if p.pa(PA_SURFACE) {
                let sz = p.area;
                let mut s1 = sz[0] * sz[1];
                let mut s2 = sz[1] * sz[2];
                let s_sum = (s1 + s2 + sz[2] * sz[0]).max(0.000001);
                s1 /= s_sum;
                s2 /= s_sum;
                let side = if rnd(s, e_idx, 14.0) < 0.5 { -1.0 } else { 1.0 };
                let f_rand = rnd(s, e_idx, 11.0);
                if f_rand < s1 {
                    [srnd(s, e_idx, 12.0), srnd(s, e_idx, 13.0), side]
                } else if f_rand < s2 {
                    [side, srnd(s, e_idx, 12.0), srnd(s, e_idx, 13.0)]
                } else {
                    [srnd(s, e_idx, 12.0), side, srnd(s, e_idx, 13.0)]
                }
            } else {
                [srnd(s, e_idx, 11.0), srnd(s, e_idx, 12.0), srnd(s, e_idx, 13.0)]
            };
            (area(u), gen_direction(p, e_idx, is_bind, ee_rot), rot0)
        }
        123 => {
            let surface = p.pa(PA_SURFACE);
            let mut move_dir = [0.0; 3];
            let mut gen_dir = true;
            let u = if p.pa(PA_AVG_GEN) {
                let a_delta = TAU / p.alpha_seg.max(1.0);
                let b_delta = PI / p.beta_seg.max(1.0);
                let cycle = p.avg_cycle;
                let k = gmod(e_idx, cycle);
                let (mut alpha, mut beta) = (0.0, 0.0);
                if k > cycle - 1.5 {
                    beta = PI;
                } else if k > 0.5 {
                    let m = k - 1.0;
                    let n = p.avg_ring;
                    beta = (1.0 + (m / n).floor()) * b_delta;
                    alpha = gmod(m, n) * a_delta;
                }
                let v = qrot(qaxis(AX_Y, alpha), qrot(qaxis(AX_X, beta), AX_Y));
                mul(v, if surface { 1.0 } else { rnd(s, e_idx, 13.0) })
            } else if surface {
                let mut v = qrot(qaxis(AX_Y, rnd(s, e_idx, 11.0) * TAU), AX_X);
                v = qrot(qaxis(v, rnd(s, e_idx, 12.0) * TAU), AX_Y);
                move_dir = mul(v, -1.0);
                gen_dir = false;
                v
            } else {
                let z = srnd(s, e_idx, 11.0);
                let phi = rnd(s, e_idx, 12.0) * TAU;
                let rxy = (1.0 - z * z).max(0.0).sqrt();
                mul([rxy * phi.cos(), rxy * phi.sin(), z], rnd(s, e_idx, 13.0).powf(1.0 / 3.0))
            };
            if gen_dir {
                move_dir = gen_direction(p, e_idx, is_bind, ee_rot);
            }
            (area(u), move_dir, rot0)
        }
        124 => {
            let u = if p.pa(PA_AVG_GEN) {
                let a_delta = TAU / p.alpha_seg.max(1.0);
                let b_seg = p.beta_seg.max(1.0);
                let n = p.avg_ring;
                let k = gmod(e_idx, p.avg_cycle);
                let ring = (k / n).floor();
                let v = qrot(qaxis(AX_Z, gmod(k, n) * a_delta), [0.0, 1.0, 1.0 - 2.0 * ring / b_seg]);
                mul(v, if p.pa(PA_SURFACE) { 1.0 } else { rnd(s, e_idx, 13.0) })
            } else if p.pa(PA_SURFACE) {
                let phi = rnd(s, e_idx, 11.0) * TAU;
                [phi.cos(), phi.sin(), srnd(s, e_idx, 12.0)]
            } else {
                let r = rnd(s, e_idx, 11.0).sqrt();
                let phi = rnd(s, e_idx, 12.0) * TAU;
                [r * phi.cos(), r * phi.sin(), srnd(s, e_idx, 13.0)]
            };
            (area(u), gen_direction(p, e_idx, is_bind, ee_rot), rot0)
        }
        122 => {
            // A3DMultiPlaneEmitter::InitParticle (create_id_122.gd): zufällige Stichprobe auf den Flächen des Referenzmodells im
            // Raum der GFX (ohne Emitter-Lage)
            let n = p.curve.len() / 2;
            let i = ((rnd(s, e_idx, 11.0) * n as f32) as usize).min(n.max(1) - 1) * 2;
            let v = p.curve.get(i).copied().unwrap_or([0.0; 4]);
            ([v[0], v[1], v[2]], gen_direction(p, e_idx, is_bind, ee_rot), p.par_ini)
        }
        125 => {
            // A3DCurveEmitter::InitParticle (create_id_125.gd): Ort auf der Kurve nach dem Anteil der Bogenlänge, im Schlauch
            // mit Radius senkrecht zur Abschnitts-Richtung; ungebunden nur skaliert, nicht gedreht
            let mut c_pos = [0.0; 3];
            if p.curve.len() >= 4 {
                let mut ratio = rnd(s, e_idx, 11.0);
                if p.pa(PA_AVG_GEN) {
                    let seg_num = p.avg_seg.max(1.0);
                    ratio = if p.pa(PA_AVG_SEQ) {
                        gmod(e_idx, p.avg_steps) / seg_num
                    } else if e_idx < 0.5 {
                        0.0
                    } else {
                        (rnd(s, e_idx, 14.0) * seg_num).floor() / seg_num
                    };
                }
                let (pos, seg) = curve_point(&p.curve, ratio);
                c_pos = pos;
                if p.radius > 0.001 {
                    let r = if p.pa(PA_SURFACE) { p.radius } else { p.radius * rnd(s, e_idx, 12.0) };
                    let e = p.curve[seg * 2 + 1];
                    let cd = [e[0], e[1], e[2]];
                    c_pos = add(c_pos, mul(qrot(qaxis(cd, rnd(s, e_idx, 13.0) * TAU), calc_vert_vec(cd)), r));
                }
            }
            (if is_bind { c_pos } else { mul(c_pos, ee_scale) }, gen_direction(p, e_idx, is_bind, ee_rot), rot0)
        }
        _ => {
            // 120: A3DPointEmitter
            let (move_dir, p_rot) = if p.pa(PA_SURFACE) {
                let r_az = rnd(s, e_idx, 1.0) * TAU;
                let up = [r_az.cos(), r_az.sin(), 0.0];
                let q = qmul(qaxis(up, PI * 0.5 - p.angle), qaxis(AX_Z, r_az));
                let pr = if is_bind { q } else { qmul(par_dir, q) };
                (qrot(pr, AX_Y), pr)
            } else {
                (gen_direction(p, e_idx, is_bind, ee_rot), rot0)
            };
            (mul(move_dir, 0.001), move_dir, p_rot)
        }
    }
}

// A3DGFXCtrlCurveMove::GetInterpPoint (lineare Suche ab Punkt 0) -> (Ort, Abschnitt); curve je Punkt (Ort, Anteil), Richtung
fn curve_point(curve: &[[f32; 4]], ratio: f32) -> (V3, usize) {
    let n = curve.len() / 2;
    let last = n - 1;
    let mut seg = 0;
    for i in 0..last {
        if ratio <= curve[(i + 1) * 2][3] {
            break;
        }
        seg = i + 1;
    }
    if seg >= last {
        let e = curve[last * 2];
        return ([e[0], e[1], e[2]], last);
    }
    let (a, b) = (curve[seg * 2], curve[seg * 2 + 2]);
    let f = (ratio - a[3]) / (b[3] - a[3]).max(0.000001);
    ([lerp(a[0], b[0], f), lerp(a[1], b[1], f), lerp(a[2], b[2], f)], seg)
}

// CalcVertVec: beliebiger Vektor senkrecht zu d (create_id_120.gd _calc_vert_vec_glsl)
fn calc_vert_vec(d: V3) -> V3 {
    let v = if d[1].abs() > 0.999 { cross(d, [1.0, 0.0, 0.0]) } else { cross([0.0, 1.0, 0.0], d) };
    if length(v) > 0.000001 {
        normalize(v)
    } else {
        [1.0, 0.0, 0.0]
    }
}

// Lage-Geschichte einer Instanz (G7): Proben neueste zuerst, Probe 0 = jetzt (Alter 0, keine Drehung, kein Versatz); wie
// gfx_parser.gd trail_at: zwischen zwei Proben linear (Drehung normiert gemischt), älter als die letzte = die letzte
pub const TRAIL_N: usize = 64;

pub struct Trail {
    pub n: usize,
    pub age: [f32; TRAIL_N], // s
    pub rot: [Q; TRAIL_N],
    pub off: [V3; TRAIL_N],
}

impl Default for Trail {
    fn default() -> Self {
        let mut t = Trail { n: 1, age: [0.0; TRAIL_N], rot: [QI; TRAIL_N], off: [[0.0; 3]; TRAIL_N] };
        t.clear();
        t
    }
}

impl Trail {
    pub fn clear(&mut self) {
        self.n = 1;
        self.age[0] = 0.0;
        self.rot[0] = QI;
        self.off[0] = [0.0; 3];
    }
    // Probe anhängen (Alter aufsteigend); false = voll
    pub fn push(&mut self, age: f32, rot: Q, off: V3) -> bool {
        if self.n >= TRAIL_N {
            return false;
        }
        self.age[self.n] = age;
        self.rot[self.n] = rot;
        self.off[self.n] = off;
        self.n += 1;
        true
    }
    // Lage vor age s: (Drehung, Versatz) im Raum der GFX von jetzt
    pub fn at(&self, age: f32) -> (Q, V3) {
        if age <= self.age[0] || self.n <= 1 {
            return (self.rot[0], self.off[0]);
        }
        for k in 1..self.n {
            if age <= self.age[k] {
                let f = (age - self.age[k - 1]) / (self.age[k] - self.age[k - 1]).max(0.0001);
                let off = add(self.off[k - 1], mul(sub(self.off[k], self.off[k - 1]), f));
                let q0 = self.rot[k - 1];
                let mut q1 = self.rot[k];
                if q0[0] * q1[0] + q0[1] * q1[1] + q0[2] * q1[2] + q0[3] * q1[3] < 0.0 {
                    q1 = [-q1[0], -q1[1], -q1[2], -q1[3]];
                }
                let q = [q0[0] + (q1[0] - q0[0]) * f, q0[1] + (q1[1] - q0[1]) * f, q0[2] + (q1[2] - q0[2]) * f,
                    q0[3] + (q1[3] - q0[3]) * f];
                let l = (q[0] * q[0] + q[1] * q[1] + q[2] * q[2] + q[3] * q[3]).sqrt().max(1e-12);
                return ([q[0] / l, q[1] / l, q[2] / l, q[3] / l], off);
            }
        }
        (self.rot[self.n - 1], self.off[self.n - 1])
    }
}

pub struct Part {
    pub pos: V3,  // Raum der GFX
    pub move_dir: V3,
    pub ax_x: V3, // 3D-Fläche
    pub ax_y: V3,
    pub size: f32,
    pub rad: f32,
    pub col: [f32; 4],
    pub k_scale: f32,
    pub k_alpha: f32,
}

// Startwerte eines Partikels (InitParticle): hängen nur von seiner Emission ab, ändern sich in seinem Leben nicht - die Kopien an
// Partikeln (DummyEle, manager.rs drive_dummies) behalten sie darum je Platz
#[derive(Clone, Copy, Debug)]
pub struct Birth {
    ee_world: V3, // Ort des Emitters zur Emission (samt Scale)
    axis_off: V3,
    p_rel: V3,
    move_dir: V3,
    p_rot: Q,
    size: f32,
    rad: f32,
    col: [f32; 4],
}

pub fn birth(p: &Particle, e_idx: f32, t_emit: f32) -> Birth {
    let s = p.seed;
    let is_bind = p.pa(PA_BIND);
    let mut ee = emitter_state(p, t_emit);
    if !is_bind {
        // BindEle: der ungebundene Partikel startet an Ort und Richtung des Ziels zu seiner Emission (Tabelle wie die GPU)
        if let Some(b) = crate::bind::table_pose(p, t_emit) {
            ee.pos = b.pos;
            ee.rot = b.rot;
        }
    }
    let ee_world = if p.pa(PA_SCALE_NO_OFF) { ee.pos } else { mul(ee.pos, ee.scale) };
    let par_dir = qmul(ee.rot, p.par_ini);
    let (p_rel, move_dir, p_rot) = emitter_init(p, e_idx, is_bind, ee.rot, ee.scale, par_dir);
    let size = lerp(p.scale_min, p.scale_max, rnd(s, e_idx, 3.0));
    let rad = lerp(p.rot_min, p.rot_max, rnd(s, e_idx, 4.0));
    let col = if p.pa(PA_HSV) {
        let f = rnd(s, e_idx, 5.0);
        let h_min = rgb2hsv([p.col_min[0], p.col_min[1], p.col_min[2]]);
        let h_max = rgb2hsv([p.col_max[0], p.col_max[1], p.col_max[2]]);
        let hue = if h_min[0] > h_max[0] {
            let x = h_min[0] * f + (1.0 + h_max[0]) * (1.0 - f);
            x - x.floor()
        } else {
            h_min[0] * f + h_max[0] * (1.0 - f)
        };
        let sv = [h_min[1] * f + h_max[1] * (1.0 - f), h_min[2] * f + h_max[2] * (1.0 - f)];
        let rgb = hsv2rgb([hue, sv[0], sv[1]]);
        [rgb[0], rgb[1], rgb[2], p.col_min[3] * f + p.col_max[3] * (1.0 - f)]
    } else {
        let mut c = [
            lerp(p.col_min[0], p.col_max[0], rnd(s, e_idx, 5.0)),
            lerp(p.col_min[1], p.col_max[1], rnd(s, e_idx, 6.0)),
            lerp(p.col_min[2], p.col_max[2], rnd(s, e_idx, 7.0)),
            lerp(p.col_min[3], p.col_max[3], rnd(s, e_idx, 8.0)),
        ];
        c[3] *= ee.alpha;
        c
    };
    let axis_off = if p.pa(PA_AXIS) && !is_bind { sub(qrot(ee.rot, p.axis_pos), p.axis_pos) } else { [0.0; 3] };
    Birth { ee_world, axis_off, p_rel, move_dir, p_rot, size, rad, col }
}

// Ein Partikel: InitParticle + ApplyMotion + Affectors (eval_particle); en = Emitter jetzt
pub fn eval_particle(p: &Particle, e_idx: f32, age: f32, t_emit: f32, en: &Emitter, pos_only: bool, trail: Option<&Trail>)
    -> Part {
    grown(p, &birth(p, e_idx, t_emit), age, en, pos_only, trail)
}

// Der Partikel mit den Startwerten b im Alter age (s)
pub fn grown(p: &Particle, b: &Birth, age: f32, en: &Emitter, pos_only: bool, trail: Option<&Trail>) -> Part {
    let is_bind = p.pa(PA_BIND);
    let Birth { ee_world, axis_off, mut p_rel, move_dir, mut p_rot, size: mut p_size, rad: mut p_rad, col: mut p_col } = *b;
    let mut p_noise = 0.0;
    // ApplyMotion
    let mut lin = mul(move_dir, p.speed * age + 0.5 * p.par_acc * age * age);
    lin = add(lin, mul(p.acc_dir, 0.5 * p.acc * age * age));
    for c in &p.affectors {
        if !(age >= c.start && (c.end < 0.0 || c.start <= c.end)) {
            continue;
        }
        let a0 = c.start;
        let a1 = if c.end < 0.0 { age } else { age.min(c.end) };
        if pos_only && !matches!(c.ty, 100 | 102 | 103 | 104 | 110) {
            continue;
        }
        let dist = c.vel * (a1 - a0) + 0.5 * c.acc * (a1 * a1 - a0 * a0);
        let a3 = [c.a[0], c.a[1], c.a[2]];
        match c.ty {
            100 => lin = add(lin, mul(a3, dist)),
            101 => p_rad += dist,
            102 | 103 => {
                let ctr = add(a3, axis_off);
                let q = qaxis([c.b[0], c.b[1], c.b[2]], dist);
                p_rel = add(qrot(q, sub(p_rel, ctr)), ctr);
                if c.ty == 102 {
                    p_rot = qmul(q, p_rot);
                }
            }
            104 => {
                if c.vel != 0.0 {
                    let ctr = add(a3, axis_off);
                    let r = sub(p_rel, ctr);
                    let r_len = length(r);
                    if r_len > 0.000001 {
                        p_rel = add(ctr, mul(r, (r_len + dist).max(0.0) / r_len));
                    }
                }
            }
            105 => {
                for k in 0..4 {
                    p_col[k] = (p_col[k] + c.a[k] * (a1 - a0)).clamp(0.0, 1.0);
                }
            }
            106 => p_size = (p_size + c.a[0] * (a1 - a0)).max(c.a[1]).min(c.a[2]),
            107 => {
                let n = fbm1d_pub(a1 * 1000.0 / c.b[1].max(1.0), c.b[3] as i32, c.b[2]);
                p_col = [c.a[0], c.a[1], c.a[2], (c.a[3] + (n * 2.0 - 1.0) * c.b[0] / 255.0).clamp(0.0, 1.0)];
            }
            108 | 111 => {
                if let Some(v) = stage_value(c, a1 * 1000.0) {
                    if c.ty == 111 {
                        p_size = v[0];
                    } else if c.b[3] > 0.5 {
                        p_col[3] = v[3];
                    } else {
                        p_col = v;
                    }
                }
            }
            109 => p_noise = fbm1d_pub(a1 * 1000.0 / c.b[1].max(0.001), c.b[3] as i32, c.b[2]) * c.b[0],
            _ => {}
        }
    }
    let p_local = add(p_rel, lin);
    let q3 = qmul(p_rot, qaxis(AX_Z, p_rad));
    let mut ax_x = qrot(q3, AX_X);
    let mut ax_y = qrot(q3, AX_Y);
    let (pos, w_move) = if is_bind {
        let bind_rot = qmul(en.rot, qaxis(AX_Z, en.rad));
        let pos = if p.pa(PA_SCALE_NO_OFF) {
            add(qrot(bind_rot, mul(p_local, en.scale)), en.pos)
        } else {
            mul(add(qrot(bind_rot, p_local), en.pos), en.scale)
        };
        ax_x = mul(qrot(bind_rot, ax_x), en.scale);
        ax_y = mul(qrot(bind_rot, ax_y), en.scale);
        (pos, qrot(bind_rot, move_dir))
    } else {
        // ungebunden: Lage der GFX zur Emissionszeit (Lage-Geschichte; ohne sie die jetzige - wie die Knoten-GFX ohne
        // gfx_world_trail.gd)
        let (t_rot, t_off) = trail.map(|t| t.at(age)).unwrap_or((QI, [0.0; 3]));
        let emit_now = add(qrot(t_rot, ee_world), t_off);
        let mut pos = add(qrot(t_rot, add(ee_world, p_local)), t_off);
        if p.pa(PA_DRAG) {
            let en_world = if p.pa(PA_SCALE_NO_OFF) { en.pos } else { mul(en.pos, en.scale) };
            let portion = (age / p.ttl.max(0.0001)).clamp(0.0, 1.0).max(0.00001).powf(p.drag_pow);
            pos = add(pos, mul(sub(en_world, emit_now), 1.0 - portion));
        }
        ax_x = qrot(t_rot, ax_x);
        ax_y = qrot(t_rot, ax_y);
        (pos, qrot(t_rot, move_dir))
    };
    Part { pos, move_dir: w_move, ax_x, ax_y, size: p_size + p_noise, rad: p_rad, col: p_col, k_scale: en.scale, k_alpha: en.alpha }
}

// Kamera in der Welt (für Billboard und Facing)
pub struct Cam {
    pub pos: V3,
    pub right: V3,
    pub up: V3,
    pub back: V3,
}

impl Cam {
    // aus der Lage der Kamera in der Welt; ohne Kamera: 10 m vor dem Ursprung auf +Z, Blick nach -Z
    pub fn from(xf: Option<Transform3D>) -> Cam {
        match xf {
            Some(c) => Cam {
                pos: v3(c.origin),
                right: normalize(v3(c.basis.col_a())),
                up: normalize(v3(c.basis.col_b())),
                back: normalize(v3(c.basis.col_c())),
            },
            None => Cam { pos: [0.0, 0.0, 10.0], right: AX_X, up: AX_Y, back: AX_Z },
        }
    }
}

fn v3(v: Vector3) -> V3 {
    [v.x, v.y, v.z]
}
fn xf_point(m: &Transform3D, p: V3) -> V3 {
    v3(*m * Vector3::new(p[0], p[1], p[2]))
}
fn xf_dir(m: &Transform3D, d: V3) -> V3 {
    v3(m.basis * Vector3::new(d[0], d[1], d[2]))
}

// Alle lebenden Partikel des Elements zur GFX-Zeit active (ms) als Vierecke in Weltkoordinaten; emit(Quad) je Partikel.
// world = Lage der GFX (mit Maßstab), gfx_alpha = Alpha der GFX (DefaultAlpha * Spiel * Ausblenden)
// Lebende Partikel zur GFX-Zeit active (ms): f(Emission, Alter s, Emissionszeit s, Element-Zeit ms, Partikel) je Platz des Pools
// Emission eines Partikel-Elements zur GFX-Zeit active (ms): (Element-Zeit ms, Uhr der Partikel s, Anzahl ausgestoßen,
// Emitter jetzt); None = nichts zu zeigen. Alter eines Partikels = Uhr - (Emission + 1) / Rate. BindEle (bind.rs
// particle_gate): Emitter an Ort und Richtung des Ziels, die Uhr läuft ab dessen Beginn, nach seinem Ende kommen keine
// Partikel dazu.
pub fn emission(p: &Particle, active: f32, global_loop: f32) -> Option<(f32, f32, f32, Emitter)> {
    let v_time = elem_time(p.start, p.total, p.repeat, p.delay, active, global_loop);
    let mut t_now = ((v_time - p.start) * 0.001).max(0.0);
    let elem_active = p.has(EL_ENDLESS) || (v_time >= p.start && v_time <= p.total);
    if !(p.pa(PA_EMIT) && elem_active && p.pool > 0 && p.rate > 0.0 && p.ttl > 0.0) {
        return None;
    }
    let mut en = emitter_state(p, t_now);
    let mut span = t_now;
    if let Some(t) = p.bind.as_deref() {
        let (pose, clock, overlap) = crate::bind::particle_gate(t, active as f64, global_loop as f64, t_now)?;
        en.pos = pose.pos;
        en.rot = pose.rot;
        t_now = clock;
        span = overlap;
    }
    let mut emitted = (span * p.rate + 0.0001).floor();
    if p.quota > 0.0 {
        emitted = emitted.min(p.quota);
    }
    Some((v_time, t_now, emitted, en))
}

pub fn for_each_particle(p: &Particle, active: f32, global_loop: f32, trail: Option<&Trail>,
    f: &mut dyn FnMut(f32, f32, f32, f32, Part)) {
    let Some((v_time, t_now, emitted, en)) = emission(p, active, global_loop) else {
        return;
    };
    for slot in 0..p.pool {
        if let Some((e_idx, age, t_emit)) = slot_particle(p, slot, t_now, emitted) {
            f(e_idx, age, t_emit, v_time, eval_particle(p, e_idx, age, t_emit, &en, false, trail));
        }
    }
}

// Partikel im Platz slot des Pools zur Uhr t_now (emission): (Emission, Alter s, Emissionszeit s); None = Platz leer
pub fn slot_particle(p: &Particle, slot: u32, t_now: f32, emitted: f32) -> Option<(f32, f32, f32)> {
    let pool = p.pool as f32;
    let e_last = emitted - 1.0;
    let slot = slot as f32;
    if e_last < slot {
        return None;
    }
    let e_idx = slot + pool * ((e_last - slot) / pool).floor();
    let t_emit = (e_idx + 1.0) / p.rate;
    let age = t_now - t_emit;
    if age < 0.0 || age >= p.ttl {
        return None;
    }
    Some((e_idx, age, t_emit))
}

pub fn particle_quads(p: &Particle, active: f32, global_loop: f32, world: &Transform3D, cam: &Cam, gfx_alpha: f32,
    trail: Option<&Trail>, quad: &mut Quad, emit: &mut dyn FnMut(&Quad)) {
    let g_scale = world.basis.col_a().length(); // Maßstab der GFX samt Eltern
    let w_co = 1.0 - 2.0 * p.org1;
    let h_co = 1.0 - 2.0 * p.org2;
    let cols = p.tex_col.max(1.0);
    let rows = p.tex_row.max(1.0);
    let interval = p.tex_interval.max(1.0);
    let total_frames = cols * rows;
    let ns1 = p.has(EL_NO_SCALE_1);
    let ns2 = p.has(EL_NO_SCALE_2);
    // Ecken in der Reihenfolge der Bündel (oben links, oben rechts, unten rechts, unten links)
    const CORNERS: [[f32; 2]; 4] = [[-1.0, 1.0], [1.0, 1.0], [1.0, -1.0], [-1.0, -1.0]];
    // BindEle: der Emitter vor 20 ms (Flugrichtung) ist der jetzige - die Lage des Ziels damals kennt der Shader nicht
    let bound_en = if p.pa(PA_BIND_ELE) { emission(p, active, global_loop).map(|x| x.3) } else { None };
    for_each_particle(p, active, global_loop, trail, &mut |e_idx, age, t_emit, v_time, pt| {
        quad.t_el = (v_time - p.start).max(0.0); // S3f: Elementzeit des Emitters (Pixel-Shader) wie die Knoten-Partikel
        let alpha = pt.col[3] * pt.k_alpha;
        if alpha * 255.0 < 5.0 {
            return;
        }
        let mut cell = [[0.0f32; 2]; 4];
        quad.warp_tl = p.has(EL_WARP) && !p.pa(PA_3D); // Bildschirm-Warp der 2D-Partikel (A3DTLWARPVERTEX)
        if !p.pa(PA_3D) {
            // 2D (Fill_Vert_2D): Billboard zur Kamera, Drehung in der Bildebene, ZOffset zur Kamera hin
            let fw = if ns1 { p.width } else { p.width * pt.size * pt.k_scale * g_scale };
            let fh = if ns2 { p.height } else { p.height * pt.size * pt.k_scale * g_scale };
            let c = add(xf_point(world, pt.pos), mul(cam.back, p.zoff));
            let (sn, cs) = pt.rad.sin_cos();
            for (k, cn) in CORNERS.iter().enumerate() {
                let ox = (cn[0] + w_co) * fw;
                let oy = (cn[1] - h_co) * fh;
                let (rx, ry) = (ox * cs - oy * sn, ox * sn + oy * cs);
                quad.pos[k] = add(add(c, mul(cam.right, rx)), mul(cam.up, ry));
                cell[k] = [0.5 + 0.5 * cn[0], 0.5 - 0.5 * cn[1]];
                quad.wuv[k] = cell[k];
            }
        } else if p.pa(PA_FACING) {
            // 3D entlang der Flugrichtung (Fill_Vert_3D Facing), zur Kamera gedreht
            let age_prev = (age - 0.02).max(0.0);
            let en_prev = bound_en.unwrap_or_else(|| emitter_state(p, t_emit + age_prev));
            let o = eval_particle(p, e_idx, age_prev, t_emit, &en_prev, true, trail);
            let mut md = sub(o.pos, pt.pos);
            if length(md) < 0.000001 {
                md = mul(pt.move_dir, -1.0);
            }
            let fw = (if ns1 { p.width } else { p.width * pt.size }) * pt.k_scale * g_scale;
            let fh = (if ns2 { p.height } else { p.height * pt.size }) * pt.k_scale * g_scale;
            let c = xf_point(world, pt.pos);
            let md_w = normalize(xf_dir(world, md));
            let up = cross(sub(c, cam.pos), md_w);
            let up = if length(up) > 0.000001 { normalize(up) } else { cam.up };
            let ax = mul(md_w, fw);
            let ay = mul(up, fh);
            for (k, cn) in CORNERS.iter().enumerate() {
                quad.pos[k] = add(add(c, mul(ax, cn[0] + w_co)), mul(ay, cn[1] + h_co));
                cell[k] = [0.5 - 0.5 * cn[1], 0.5 - 0.5 * cn[0]];
            }
        } else {
            // 3D-Fläche in der Ausrichtung des Partikels (Fill_Vert_3D)
            let fw = if ns1 { p.width } else { p.width * pt.size };
            let fh = if ns2 { p.height } else { p.height * pt.size };
            let ax = mul(pt.ax_x, fw);
            let ay = mul(pt.ax_y, fh);
            let center = add(add(pt.pos, mul(ax, w_co)), mul(ay, h_co));
            for (k, cn) in CORNERS.iter().enumerate() {
                quad.pos[k] = xf_point(world, add(add(center, mul(ax, cn[0])), mul(ay, cn[1])));
                cell[k] = [0.5 - 0.5 * cn[1], 0.5 - 0.5 * cn[0]];
            }
        }
        // Bildkoordinaten: Spiegeln, Bildfolge (global oder je Partikel), Kacheln, Tausch
        let mut frame = 0.0f32;
        if p.pa(PA_PAR_UV) || p.pa(PA_RAND_TEX) {
            if p.pa(PA_RAND_TEX) {
                frame = ((rnd(p.seed, e_idx, 9.0) * rows).floor()).min(rows - 1.0) * cols
                    + ((rnd(p.seed, e_idx, 10.0) * cols).floor()).min(cols - 1.0);
            }
            if p.pa(PA_PAR_UV) {
                frame = gmod(frame + (age * 1000.0 / interval).floor(), total_frames);
            }
        } else {
            frame = gmod(((v_time - p.start).max(0.0) / interval).floor(), total_frames);
        }
        for k in 0..4 {
            let mut c = cell[k];
            if p.has(EL_U_REV) {
                c[0] = 1.0 - c[0];
            }
            if p.has(EL_V_REV) {
                c[1] = 1.0 - c[1];
            }
            let mut uv = [(gmod(frame, cols) + c[0]) / cols, ((frame / cols).floor() + c[1]) / rows];
            if p.has(EL_TILE) {
                let t = (v_time - p.start).max(0.0) / 1000.0;
                uv = [c[0] * cols + t * p.speed1, c[1] * rows + t * p.speed2];
            }
            if p.has(EL_UV_EXCHG) {
                uv = [uv[1], uv[0]];
            }
            quad.uv[k] = uv;
        }
        quad.visible = true;
        quad.corners = 4;
        quad.color = [pt.col[0], pt.col[1], pt.col[2], alpha * gfx_alpha];
        emit(quad);
    });
}
