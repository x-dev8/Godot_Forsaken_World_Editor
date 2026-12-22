// Physik-Partikel 220 (A3DPhysEmitter, S3k) auf der CPU wie gfx_phys_220.gd: PhysX rechnet dort ein Fluid ohne Wechselwirkung,
// jedes Partikel fliegt für sich im PhysX-Takt (1/60 s) - Ausstoß mit fester Rate aus einer Fläche, Schwerkraft, Dämpfung,
// höchstens motion m je Schritt, Aufprall auf dem Boden (Höhe 0 der GFX) mit Rückprall und Reibung, Lebensdauer.
// Hier ohne gemerkten Zustand: jedes lebende Partikel fliegt je Bild von seinem Ausstoß bis jetzt (Lebensdauer * 60 Schritte,
// die eine GFX der Spieldaten hat 8 Partikel). Gerechnet wird in m, gedreht wie die GFX: Schwerkraft und Boden stehen damit
// senkrecht auf der GFX; Bewegung der GFX in der Welt gibt den Partikeln keinen Schwung (nur die der Keypoints).
// Zufall je Partikel aus dem Hash der Blitz-Schweife, nicht der von Godot: andere Bahnen als bei den Knoten, gleiche Verteilung.
// Das Band (Ribbon mit RB_PHYS) trägt: path = Keypoints, extra = die Werte unten (Paketbau: PhysParams aus der .gphy).

use crate::eval::Quad;
use crate::kpeval;
use crate::ltrail::rnd;
use crate::program::*;

type D3 = [f64; 3];

pub const STEP: f64 = 1.0 / 60.0; // APhysXSceneDesc::mTimeStep
const GRAVITY: f64 = -9.81;
const MAX_POOL: f32 = 1024.0; // A3DPhysEmitter::s_MaxSupportParticleNum
const TAU: f64 = std::f64::consts::TAU;

// extra: zuerst die Werte der Zeile PhysParams (Export/client_gfx.gd phys_line), dann die des Elements
pub const PARAMS: usize = 35;
const MAX_PARTICLES: usize = 0;
const MOTION: usize = 1;
const COLL_DIST: usize = 2;
const DAMPING: usize = 3;
const EXT_ACC: usize = 4;
const RESTITUTION: usize = 7;
const FRICTION: usize = 8;
const NO_GRAVITY: usize = 9;
const GROUND: usize = 10;
const BASIS: usize = 11; // drei Spalten
const ORIGIN: usize = 20;
const SHAPE: usize = 23; // 1 Rechteck, sonst Ellipse
const DIM: usize = 24;
const RANDOM_POS: usize = 26;
const ANGLE: usize = 29;
const VELOCITY: usize = 30;
const EMIT_MAX: usize = 31;
const RATE: usize = 32;
const LIFETIME: usize = 33;
const ENABLED: usize = 34;
const WIDTH: usize = 35;
const HEIGHT: usize = 36;
const SCALE: usize = 37;
const ROT: usize = 39;
const COLOR: usize = 41;
const FACE_VIEW: usize = 49;
const SEED: usize = 50;
pub const EXTRA: usize = 51;

fn add(a: D3, b: D3) -> D3 {
    [a[0] + b[0], a[1] + b[1], a[2] + b[2]]
}
fn mul(a: D3, s: f64) -> D3 {
    [a[0] * s, a[1] * s, a[2] * s]
}
fn len(a: D3) -> f64 {
    (a[0] * a[0] + a[1] * a[1] + a[2] * a[2]).sqrt()
}

// Partikel höchstens gleichzeitig (gfx_phys_220.gd pool_size)
pub fn max_quads(r: &Ribbon) -> usize {
    if r.extra.len() < EXTRA {
        return 0;
    }
    let x = &r.extra;
    let mut n = x[MAX_PARTICLES];
    if x[EMIT_MAX] > 0.0 {
        n = n.min(x[EMIT_MAX]);
    }
    if x[LIFETIME] > 0.0 {
        n = n.min((x[RATE] * (x[LIFETIME] + STEP as f32)).ceil() + 1.0);
    }
    n.clamp(1.0, MAX_POOL) as usize
}

// Aufprall: der Normal-Anteil prallt mit Restitution ab, tangential bremst die Reibung (Boden, Normale +Y)
fn bounce(v: &mut D3, restitution: f64, friction: f64) {
    if v[1] < 0.0 {
        *v = [v[0] * (1.0 - friction), -v[1] * restitution, v[2] * (1.0 - friction)];
    }
}

// Vierecke zur GFX-Zeit active (ms) im Raum der GFX; axes = Rechts und Oben der Kamera (grid.rs cam_axes), g_scale = Maßstab
#[allow(clippy::too_many_arguments)]
pub fn phys_quads(r: &Ribbon, active: f32, global_loop: f32, g_scale: f32, axes: &[[f32; 3]; 2], gfx_alpha: f32, q: &mut Quad,
                  out: &mut dyn FnMut(&Quad)) {
    let x = &r.extra;
    if r.path.is_empty() || x.len() < EXTRA || x[ENABLED] == 0.0 || x[RATE] <= 0.0 {
        return;
    }
    let (start, total) = (r.start as f64, r.total as f64);
    let cur = kpeval::element_time(active as f64, global_loop as f64, start, total, r.repeat as f64, r.delay as f64);
    if !r.has(EL_ENDLESS) && (cur < start || cur > total) {
        return; // OnFinish gibt das Fluid frei
    }
    let span = (cur - start).max(0.0);
    let v = |i: usize| x[i] as f64;
    let v3 = |i: usize| [v(i), v(i + 1), v(i + 2)];
    let gs = (g_scale as f64).max(0.000001);
    // Emitter zum Schritt s: GetTranMatrix(kp) ohne Scale, darauf die relPose
    let pose = |s: i64| -> (D3, [D3; 3]) {
        let st = kpeval::evaluate(&r.path, s as f64 * STEP * 1000.0);
        let (sn, cs) = st.rad.sin_cos();
        let turn = |p: D3| kpeval::qrot(st.dir, [p[0] * cs - p[1] * sn, p[0] * sn + p[1] * cs, p[2]]);
        (add(mul(st.pos, gs), turn(v3(ORIGIN))), [turn(v3(BASIS)), turn(v3(BASIS + 3)), turn(v3(BASIS + 6))])
    };
    let now = (span / 1000.0 / STEP + 0.000001).floor() as i64;
    let per_step = v(RATE) * STEP;
    let emitted = (now as f64 * per_step + 0.00001).floor() as i64;
    let last = if x[EMIT_MAX] > 0.0 { emitted.min(x[EMIT_MAX] as i64) } else { emitted };
    let cap = max_quads(r) as i64;
    let life_steps = if x[LIFETIME] > 0.0 { ((v(LIFETIME) - 0.000001) / STEP).ceil() as i64 - 1 } else { 600 };
    let st = kpeval::evaluate(&r.path, span);
    let mut acc = v3(EXT_ACC);
    if x[NO_GRAVITY] == 0.0 {
        acc[1] += GRAVITY;
    }
    let seed = x[SEED] as u32;
    let mix = |a: usize, k: i64, ch: u32| v(a) + (v(a + 1) - v(a)) * rnd(k, ch, seed) as f64;
    q.warp_tl = false;
    q.visible = true;
    q.corners = 4;
    q.per_corner = false;
    q.t_el = span as f32;
    q.uv = [[0.0, 0.0], [1.0, 0.0], [1.0, 1.0], [0.0, 1.0]];
    for k in (last - cap).max(0)..last {
        // Schritt, in dem k voll wird; im selben Schritt fliegt es schon einmal
        let born = (((k + 1) as f64 - 0.00001) / per_step).ceil() as i64 - 1;
        let age = now - born;
        if age < 1 || age > life_steps {
            continue;
        }
        let un = |ch: u32| rnd(k, ch, seed) as f64;
        let sn = |ch: u32| un(ch) * 2.0 - 1.0;
        let (o, b) = pose(born);
        let mut p = if x[SHAPE] == 1.0 {
            [sn(0) * v(DIM), sn(1) * v(DIM + 1), 0.0]
        } else {
            let (rr, a) = (un(0).sqrt(), un(1) * TAU);
            [rr * a.cos() * v(DIM), rr * a.sin() * v(DIM + 1), 0.0]
        };
        for i in 0..3 {
            p[i] += sn(2 + i as u32) * v(RANDOM_POS + i);
        }
        let to = |d: D3| add(add(mul(b[0], d[0]), mul(b[1], d[1])), mul(b[2], d[2]));
        let cos_t = 1.0 + (v(ANGLE).abs().min(std::f64::consts::PI).cos() - 1.0) * un(5);
        let sin_t = (1.0 - cos_t * cos_t).max(0.0).sqrt();
        let phi = un(6) * TAU;
        let dir = to([sin_t * phi.cos(), sin_t * phi.sin(), cos_t]);
        let mut pos = add(o, to(p));
        let mut vel = mul(dir, v(VELOCITY) / len(dir).max(0.000001));
        if born > 0 {
            let before = pose(born - 1).0;
            vel = add(vel, mul(add(o, mul(before, -1.0)), 1.0 / STEP));
        }
        for _ in 0..age {
            vel = mul(add(vel, mul(acc, STEP)), (1.0 - v(DAMPING) * STEP).max(0.0));
            let mut d = mul(vel, STEP);
            let l = len(d);
            if l > v(MOTION) {
                d = mul(d, v(MOTION) / l);
            }
            pos = add(pos, d);
            if x[GROUND] != 0.0 && pos[1] < v(COLL_DIST) {
                pos[1] = v(COLL_DIST);
                bounce(&mut vel, v(RESTITUTION), v(FRICTION));
            }
        }
        // genRandColor: je Kanal int(Min * (1 - f) + Max * f); Alpha unter 5 zeichnet nicht
        let mut c = [0.0f32; 4];
        for i in 0..4 {
            let f = un(9 + i as u32);
            c[i] = ((v(COLOR + i) * 255.0 * (1.0 - f) + v(COLOR + 4 + i) * 255.0 * f + 0.0001).floor() / 255.0) as f32;
        }
        let a = ((c[3] * 255.0).round() as f64 * st.color[3]).floor();
        if a < 5.0 {
            continue;
        }
        c[3] = (a / 255.0) as f32 * gfx_alpha;
        q.color = c;
        let size = st.scale * mix(SCALE, k, 7); // im Raum der GFX (ihr Maßstab kommt mit der Lage)
        let (rs, rc) = mix(ROT, k, 8).sin_cos();
        let ax = if x[FACE_VIEW] == 1.0 { *axes } else { [[1.0, 0.0, 0.0], [0.0, 1.0, 0.0]] };
        for (i, (cx, cy)) in [(-1.0, 1.0), (1.0, 1.0), (1.0, -1.0), (-1.0, -1.0)].iter().enumerate() {
            let (w, h) = (cx * v(WIDTH) * size, cy * v(HEIGHT) * size);
            let (dx, dy) = (w * rc - h * rs, w * rs + h * rc);
            for j in 0..3 {
                q.pos[i][j] = (pos[j] / gs + ax[0][j] as f64 * dx + ax[1][j] as f64 * dy) as f32;
            }
        }
        out(q);
    }
}
