// Band 110 (A3DTrail) auf der CPU wie der Universal-Shader der Knoten-GFX (GFX/gfx_universal_decal.gd TRAIL_CURVE,
// TRAIL_VERTEX, TRAIL_WORLD, TRAIL_FRAGMENT; Netz aus create_id_110.gd: PlaneMesh mit 98 Querschnitten über UV.x):
//   - Querschnitt k hat die Geburtszeit b = k / 97 * aktive Dauer; seine Lage ist get_curve_data(b): Keypoint 0 plus die
//     linearen CtrlMethods (100 / 104), dann die Bahnen 102 / 103 (drehen auch die Fläche), Drehung 101 um Z, Farbe 105 /
//     107 / 108 (zwei Stufen), Breite 106 / 109 / 111 (eine Stufe).
//   - Mit Pfad 110 (S3g) wie das Original (A3DTrail hängt je Tick ein Stück an GetTranMatrix(GetCurKeyPoint) an): Ort und
//     Richtung des Querschnitts aus den Keypoints (kpeval.rs, Bezier-Kurve absolut, CalcDir, Bahnen und Bewegungen samt
//     Sprung auf den Pfad), der Ort ohne Keypoint-Scale; Farbe, Breite und Drehung 101 wie oben, die Form des Querschnitts
//     wie die Knoten (Keypoints ohne Richtung 90 Grad um X, Bahnen drehen darauf weiter, CalcDir ersetzt die Richtung). Die
//     Knoten schoben die Fläche nur linear zwischen den Pfad-Punkten.
//   - Breite zwischen OrgPos2.zyx und OrgPos1.zyx (sonst ein Quadrat), gedreht um (0,5, 0,5, 0,5, 0,5) und Keypoint 0
//     (ohne Richtung: 90 Grad um X), dann die Drehung der Bahnen; mal Scale von Keypoint 0. Bind 0: jeder Querschnitt dort,
//     wo die GFX vor (jetzt - b) s war (Lage-Geschichte).
//   - Gezeigt wird das Stück zwischen jetzt - SegLife und jetzt, an beiden Enden über FadeLength * SegLife weich (smoothstep
//     je Pixel im Knoten-Shader); die Textur läuft mit (V = Anteil am Stück), Spiegeln, Bildfolge / Kacheln, Tausch.
// Je Bild nur die Querschnitte im gezeigten Stück; zwischen zwei Querschnitten wird die Lage wie im Netz der Knoten linear
// gemischt, je Segment drei Streifen über die Breite mit der Diagonale des PlaneMesh (UV läuft dort rückwärts: Dreiecke
// (i-1, j-1)-(i, j-1)-(i-1, j) und (i, j-1)-(i, j)-(i-1, j) -> Diagonale von früher Geburt / unten nach später Geburt / oben).
// Geschnitten wird nur am Kopf und am Schwanz; die Maske (je Pixel im Knoten-Shader) mischt sich je Ecke. Teilungen innerhalb
// eines Segments (FADE_STEPS > 0) ändern die Dreiecke und verziehen die Textur stärker, als die genauere Maske gewinnt
// (Bildvergleich: 火枪-虚弱打击蓄力地面zi mit 6 Teilungen 3,1 / 255, mit 12 3,9, ohne 1,6).
// Die Querschnitte hängen nur von ihrer Geburtszeit ab: der Effekt-Manager legt sie einmal in die Programm-Textur (sections,
// gpu.rs ribbon_block) und rechnet je Bild nur noch das Fenster (window) - Lage, Farbe, Maske und Textur sein Shader (fw_gfx.gd
// PARTICLE_SHADER ribbon_vertex). ribbon_quads bleibt für den Abspieler, die Ausnahmen aus on_gpu und als Vergleichsrechnung.

use crate::eval::{elem_time, fbm1d_pub, Quad};
use crate::peval::Trail;
use crate::program::*;

type V3 = [f32; 3];
type M3 = [V3; 3]; // Spalten

pub const COLS: usize = 98; // PlaneMesh subdivide_width 96 (create_id_110.gd)
pub const ROWS: usize = 3; // PlaneMesh subdivide_depth 2: drei Streifen über die Breite (die Textur verzieht je Dreieck)
const FADE_STEPS: usize = 0;
pub const MAX_QUADS: usize = ((COLS - 1) + 2 * FADE_STEPS + 6) * ROWS;

fn add(a: V3, b: V3) -> V3 {
    [a[0] + b[0], a[1] + b[1], a[2] + b[2]]
}
fn sub(a: V3, b: V3) -> V3 {
    [a[0] - b[0], a[1] - b[1], a[2] - b[2]]
}
fn mul(a: V3, s: f32) -> V3 {
    [a[0] * s, a[1] * s, a[2] * s]
}
fn cross(a: V3, b: V3) -> V3 {
    [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]]
}
fn length(a: V3) -> f32 {
    (a[0] * a[0] + a[1] * a[1] + a[2] * a[2]).sqrt()
}
fn normalize(a: V3) -> V3 {
    let l = length(a);
    if l > 0.0 {
        mul(a, 1.0 / l)
    } else {
        a
    }
}
fn lerp3(a: V3, b: V3, t: f32) -> V3 {
    add(a, mul(sub(b, a), t))
}
fn mix4(a: [f32; 4], b: [f32; 4], t: f32) -> [f32; 4] {
    [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t]
}
// v + 2 * cross(q.xyz, cross(q.xyz, v) + q.w * v) - ohne Normieren wie im Shader
fn qrot(q: [f32; 4], v: V3) -> V3 {
    let u = [q[0], q[1], q[2]];
    add(v, mul(cross(u, add(cross(u, v), mul(v, q[3]))), 2.0))
}
// Quaternionen (x, y, z, w) wie kpeval.rs - für die Lage des BindEle-Ziels (normiert)
fn qmul(a: [f32; 4], b: [f32; 4]) -> [f32; 4] {
    [
        a[3] * b[0] + a[0] * b[3] + a[1] * b[2] - a[2] * b[1],
        a[3] * b[1] - a[0] * b[2] + a[1] * b[3] + a[2] * b[0],
        a[3] * b[2] + a[0] * b[1] - a[1] * b[0] + a[2] * b[3],
        a[3] * b[3] - a[0] * b[0] - a[1] * b[1] - a[2] * b[2],
    ]
}
fn qrot_n(q: [f32; 4], v: V3) -> V3 {
    let l = (q[0] * q[0] + q[1] * q[1] + q[2] * q[2] + q[3] * q[3]).sqrt();
    if l < 1e-6 {
        return v;
    }
    qrot([q[0] / l, q[1] / l, q[2] / l, q[3] / l], v)
}
fn mv(m: &M3, v: V3) -> V3 {
    add(add(mul(m[0], v[0]), mul(m[1], v[1])), mul(m[2], v[2]))
}
fn mm(a: &M3, b: &M3) -> M3 {
    [mv(a, b[0]), mv(a, b[1]), mv(a, b[2])]
}
fn gmod(x: f32, y: f32) -> f32 {
    x - y * (x / y).floor()
}
fn smoothstep(e0: f32, e1: f32, x: f32) -> f32 {
    let t = ((x - e0) / (e1 - e0)).clamp(0.0, 1.0);
    t * t * (3.0 - 2.0 * t)
}
const I3: M3 = [[1.0, 0.0, 0.0], [0.0, 1.0, 0.0], [0.0, 0.0, 1.0]];

// get_curve_data(t_elem_local in s) -> (Lage, Farbe, Breite - 1, Drehung, Rad_2D aus 101, Richtung vom Pfad)
fn curve(r: &Ribbon, t: f32) -> (V3, [f32; 4], f32, M3, f32, Option<[f32; 4]>) {
    let mut out_rot = I3;
    let mut offset = [0.0f32; 3];
    let mut rot_z = 0.0f32;
    let mut scale_off = 0.0f32;
    let mut color = r.kp0_color;
    for c in &r.ctrls {
        if c.ty == 0 {
            continue;
        }
        let kp_time = (t - c.base).max(0.0);
        let start = c.start;
        let end = c.end;
        let mut t_run = (kp_time - start).max(0.0);
        if end != -1.0 {
            t_run = t_run.min((end - start).max(0.0001));
        } else if c.dur != -1.0 {
            t_run = t_run.min((c.dur - start).max(0.0001));
        }
        let (vel, acc) = (c.vel, c.acc);
        let a3 = [c.a[0], c.a[1], c.a[2]];
        match c.ty {
            100 => {
                let dir = if length(a3) > 0.0001 { normalize(a3) } else { [0.0; 3] };
                let dist = vel * t_run + 0.5 * acc * t_run * t_run;
                if !c.blocked {
                    offset = add(offset, mul(dir, dist));
                }
            }
            101 => rot_z += vel * t_run + 0.5 * acc * t_run * t_run,
            104 => {
                let diff = sub(r.kp0_pos, a3);
                let dir = if length(diff) > 0.0001 { normalize(diff) } else { [0.0; 3] };
                let dist = vel * t_run + 0.5 * acc * t_run * t_run;
                if !c.blocked {
                    offset = add(offset, mul(dir, dist));
                }
            }
            105 => {
                let d = [c.a[0], c.a[1], c.a[3], c.a[2]];
                for k in 0..4 {
                    color[k] += d[k] * t_run;
                }
                for k in 0..3 {
                    color[k] = color[k].max(0.0);
                }
                color[3] = color[3].clamp(0.0, 1.0);
            }
            106 => {
                let ds = (c.a[0] * t_run).max(c.a[1] - 1.0).min(c.a[2] - 1.0);
                scale_off += ds;
            }
            107 => {
                let n = fbm1d_pub(t_run * c.b[1].max(0.001), c.b[3] as i32, c.b[2]);
                let flicker = (1.0 + (n - 0.5) * (c.b[0] * 0.001) * 2.0).max(0.0);
                color = c.a.map(|v| v * flicker);
            }
            108 => {
                // nur zwei Stufen (wie der Schweif der Knoten)
                let count = c.b[1] as i32;
                let t_ms = t_run * 1000.0;
                let mut cur = 0.0f32;
                let mut c_out = c.stages[0];
                if count >= 1 {
                    let ts = c.a[0].max(0.0001);
                    if t_ms <= cur + ts {
                        c_out = mix4(c.stages[0], c.stages[1], (t_ms - cur) / ts);
                    }
                    cur += ts;
                }
                if count >= 2 && t_ms > cur - 0.0001 {
                    let ts = c.a[1].max(0.0001);
                    if t_ms <= cur + ts {
                        c_out = mix4(c.stages[1], c.stages[2], (t_ms - cur) / ts);
                    }
                }
                color = c_out;
            }
            109 => {
                let n = fbm1d_pub(t_run * 1000.0 / c.b[1].max(0.001), c.b[3] as i32, c.b[2]);
                scale_off += n * c.b[0];
            }
            111 => {
                // nur eine Stufe
                let count = c.b[1] as i32;
                let t_ms = t_run * 1000.0;
                let mut s_out = c.stages[0][0];
                if count >= 1 {
                    let ts = c.a[0].max(0.0001);
                    if t_ms <= ts {
                        s_out = c.stages[0][0] + (c.stages[1][0] - c.stages[0][0]) * (t_ms / ts);
                    }
                }
                scale_off += s_out - 1.0;
            }
            _ => {}
        }
    }
    let (sz, cz) = rot_z.sin_cos();
    let rz: M3 = [[cz, sz, 0.0], [-sz, cz, 0.0], [0.0, 0.0, 1.0]];
    if !r.path.is_empty() {
        let st = crate::kpeval::evaluate(&r.path, (t * 1000.0) as f64);
        return (st.pos.map(|v| v as f32), color, scale_off, rz, rot_z, Some(st.dir.map(|v| v as f32)));
    }
    let mut target = add(r.kp0_pos, offset);
    for o in &r.orbits {
        let kp_time = (t - o.base).max(0.0);
        let mut t_run = (kp_time - o.start).max(0.0);
        if o.end != -1.0 {
            t_run = t_run.min((o.end - o.start).max(0.0));
        } else if o.dur != -1.0 {
            t_run = t_run.min((o.dur - o.start).max(0.0));
        }
        let angle = o.vel * t_run + 0.5 * o.acc * t_run * t_run;
        if length(o.axis) > 0.0001 && angle.abs() > 0.0001 {
            let k = normalize(o.axis);
            let (s, c) = angle.sin_cos();
            let ic = 1.0 - c;
            let rot_m: M3 = [
                [c + k[0] * k[0] * ic, k[1] * k[0] * ic + k[2] * s, k[2] * k[0] * ic - k[1] * s],
                [k[0] * k[1] * ic - k[2] * s, c + k[1] * k[1] * ic, k[2] * k[1] * ic + k[0] * s],
                [k[0] * k[2] * ic + k[1] * s, k[1] * k[2] * ic - k[0] * s, c + k[2] * k[2] * ic],
            ];
            out_rot = mm(&rot_m, &out_rot);
            target = add(mv(&rot_m, sub(target, o.pos)), o.pos);
        }
    }
    out_rot = mm(&out_rot, &rz);
    (target, color, scale_off, out_rot, rot_z, None)
}

// Höchstens so viele Vierecke zeichnet das Band je Bild: Segmente im Fenster SegLife (geschnitten an Kopf und Schwanz) mal
// Streifen - Platz in den Bündeln je Instanz
pub fn max_quads(r: &Ribbon) -> usize {
    let dur = ((r.total - r.start) * 0.001).max(0.001);
    let col_w = dur / (COLS - 1) as f32;
    let seg = (r.seg_life / 1000.0).max(0.001).min(dur);
    let segs = ((seg / col_w).ceil() as usize + 2).min(COLS - 1) + 1;
    (segs * ROWS).min(MAX_QUADS)
}

// Über die Grafikkarte? Mit BindEle nur, wenn die Lage des Ziels zu jeder Geburt in jedem Durchlauf dieselbe ist (Band ohne
// Wiederholung, Ziel mit der GFX in einer Schleife)
pub fn on_gpu(r: &Ribbon) -> bool {
    if r.rflags & (RB_DUMMY | RB_LTN | RB_PHYS) != 0 {
        return false;
    }
    let mut link = r.bind.as_deref();
    if link.is_some() && !(r.repeat >= 0.0 && r.repeat <= 1.0) {
        return false;
    }
    while let Some(t) = link {
        if t.repeat < 0.0 {
            return false;
        }
        link = t.next.as_deref();
    }
    true
}

// Gezeigtes Stück eines Bands zu einer Zeit (s seit StartTime)
pub struct Window {
    pub t_el: f32,  // Elementzeit in ms
    pub tail: f32,  // jetzt - SegLife ...
    pub head: f32,  // ... bis jetzt
    pub lo: f32,    // gezeigt: davon der Teil zwischen 0 und der Dauer
    pub hi: f32,
    pub first: usize, // erster Querschnitt innerhalb (nach lo) ...
    pub inner: usize, // ... und wie viele (vor hi)
}

// None: das Band zeigt gerade nichts
pub fn window(r: &Ribbon, active: f32, global_loop: f32) -> Option<Window> {
    let v = ribbon_time(r, active, global_loop);
    if !r.has(EL_ENDLESS) && (v < r.start || v > r.total) {
        return None; // fragment(): discard
    }
    let seg = (r.seg_life / 1000.0).max(0.001);
    let dur = duration(r);
    let head = ((v - r.start) * 0.001).max(0.0);
    let tail = head - seg;
    let (lo, hi) = (tail.max(0.0), head.min(dur));
    if lo >= hi {
        return None;
    }
    let col_w = dur / (COLS - 1) as f32;
    let mut first = (lo / col_w).floor() as usize;
    while first as f32 * col_w - lo < 1e-6 {
        first += 1;
    }
    let mut end = ((hi / col_w).ceil() as usize + 1).min(COLS);
    while end > first && hi - (end - 1) as f32 * col_w < 1e-6 {
        end -= 1;
    }
    Some(Window { t_el: (v - r.start).max(0.0), tail, head, lo, hi, first, inner: end.saturating_sub(first) })
}

// Dauer des Bands in s (alle Querschnitte liegen gleichmäßig darin)
pub fn duration(r: &Ribbon) -> f32 {
    ((r.total - r.start) * 0.001).max(0.001)
}

// Bildkoordinaten zur Elementzeit elapsed (ms): (u * x + y, v * z + w), u über die Breite, v = Anteil am Stück; vor UVExchg
pub fn uv_map(r: &Ribbon, elapsed: f32) -> [f32; 4] {
    let cols = r.tex_col.max(1.0);
    let rows = r.tex_row.max(1.0);
    let (us, uo) = if r.has(EL_U_REV) { (-1.0, 1.0) } else { (1.0, 0.0) };
    let (vs, vo) = if r.has(EL_V_REV) { (-1.0, 1.0) } else { (1.0, 0.0) };
    if r.has(EL_TILE) {
        let t = elapsed / 1000.0;
        [us * cols, uo * cols + t * r.speed1, vs * rows, vo * rows + t * r.speed2]
    } else if cols > 1.0 || rows > 1.0 {
        let frame = gmod((elapsed / r.tex_interval.max(1.0)).floor(), cols * rows);
        let (fx, fy) = (gmod(frame, cols), (frame / cols).floor());
        [us / cols, (uo + fx) / cols, vs / rows, (vo + fy) / rows]
    } else {
        [us, uo, vs, vo]
    }
}

// Querschnitt zur Geburtszeit b = u * Dauer: (zwei Ecken (UV.y 0 / 1) ohne Lage-Geschichte und Versatz shift, Farbe, Ziel von
// BindEle da nicht aktiv); at = GFX-Zeit der Geburt in ms (nur für BindEle)
fn section(r: &Ribbon, u: f32, b: f32, at: f64, global_loop: f32) -> ([V3; 2], [f32; 4], bool) {
    // ohne Richtung (xyz 0) 90 Grad um X wie create_id_110.gd (mit Pfad schon in dessen Keypoints, compile.rs)
    let no_dir = |q: [f32; 4]| if length([q[0], q[1], q[2]]) < 0.001 { [0.707106, 0.0, 0.0, 0.707106] } else { q };
    let qd = no_dir(r.kp0_dir);
    let org = length(r.org1) > 0.001 || length(r.org2) > 0.001;
    let (o1, o2) = ([r.org1[2], r.org1[1], r.org1[0]], [r.org2[2], r.org2[1], r.org2[0]]);
    let (pos, color, sc, rot, rad, path_dir) = curve(r, b);
    // BindEle (bind.rs): die Lage des Ziels zur Geburt; A3DTrail::InnerTick nimmt eigene Lage * Lage des Ziels (dessen Richtung
    // samt dem eigenen Rad_2D wie GetTranMatrix)
    let bound = r.bind.as_deref().map(|t| {
        let on = crate::bind::pose(t, at, global_loop as f64, false);
        let p = on.or_else(|| crate::bind::pose(t, at, global_loop as f64, true)).unwrap();
        let (s2, c2) = (0.5 * rad).sin_cos();
        (qmul(p.rot, [0.0, 0.0, s2, c2]), p.pos, on.is_none())
    });
    let dw = 1.0 + sc;
    let mut corners = [[0.0f32; 3]; 2];
    for (row, y) in [0.0f32, 1.0].iter().enumerate() {
        let mut local = if org {
            mul(lerp3(o2, o1, *y), dw)
        } else {
            [0.0, (0.5 - y) * dw, (u - 0.5) * dw]
        };
        local = qrot([0.5, 0.5, 0.5, 0.5], local);
        local = qrot(path_dir.unwrap_or(qd), local);
        local = mv(&rot, local);
        let mut p = if path_dir.is_some() { add(pos, mul(local, r.kp0_scale)) } else { mul(add(pos, local), r.kp0_scale) };
        if let Some((bq, bp, _)) = bound {
            p = add(qrot_n(bq, p), bp);
        }
        corners[row] = p;
    }
    (corners, color, bound.map(|b| b.2).unwrap_or(false))
}

// Alle Querschnitte (für die Programm-Textur). War das Ziel von BindEle bei einer Geburt nicht aktiv, kam kein Stück dazu: der
// Querschnitt übernimmt den gültigen davor, am Anfang den ersten danach. Leer: das Ziel ist nie aktiv
pub fn sections(r: &Ribbon, global_loop: f32) -> Vec<([V3; 2], [f32; 4])> {
    let dur = duration(r);
    let all: Vec<([V3; 2], [f32; 4], bool)> = (0..COLS).map(|k| {
        let u = k as f32 / (COLS - 1) as f32;
        section(r, u, u * dur, r.start as f64 + (u * dur) as f64 * 1000.0, global_loop)
    }).collect();
    let Some(mut last) = all.iter().position(|s| !s.2) else {
        return Vec::new();
    };
    (0..COLS).map(|k| {
        if !all[k].2 {
            last = k;
        }
        (all[last].0, all[k].1)
    }).collect()
}

// Element-Zeit (v_current_time) der Bänder: wie die Decals (eval.rs elem_time)
pub fn ribbon_time(r: &Ribbon, active: f32, global_loop: f32) -> f32 {
    elem_time(r.start, r.total, r.repeat, r.delay, active, global_loop)
}

// Vierecke des Bands zur GFX-Zeit active (ms) im Raum der GFX; trail = Lage-Geschichte (Bind 0), gfx_alpha schon mit
// DefaultAlpha. out bekommt jedes Viereck (Farbe je Ecke).
pub fn ribbon_quads(r: &Ribbon, active: f32, global_loop: f32, gfx_alpha: f32, trail: Option<&Trail>, q: &mut Quad,
                    out: &mut dyn FnMut(&Quad)) {
    q.warp_tl = false; // 3D-Warp (A3DTrail::DrawToBuffer: Alpha), nie auf dem Bildschirm
    let Some(win) = window(r, active, global_loop) else {
        return;
    };
    q.t_el = win.t_el; // S3f: Elementzeit (Pixel-Shader)
    let (head, tail, lo, hi) = (win.head, win.tail, win.lo, win.hi);
    let seg = (r.seg_life / 1000.0).max(0.001);
    let dur = duration(r);
    let fade = (r.fade_len * seg).max(0.001);
    let col_w = dur / (COLS - 1) as f32;
    let k_lo = ((lo / col_w).floor() as usize).min(COLS - 2);
    let k_hi = ((hi / col_w).ceil() as usize).clamp(k_lo + 1, COLS - 1);
    // Querschnitte k_lo ..= k_hi: zwei Ecken (UV.y 0 / 1) und Farbe
    let mut verts: Vec<([V3; 2], [f32; 4])> = Vec::with_capacity(k_hi - k_lo + 1);
    let world = r.rflags & RB_WORLD != 0;
    let v = ribbon_time(r, active, global_loop);
    // Querschnitte, zu deren Geburt das Ziel von BindEle nicht aktiv war, übernehmen unten den nächsten gültigen (Fläche 0)
    let mut held: Vec<bool> = Vec::new();
    for k in k_lo..=k_hi {
        let u = k as f32 / (COLS - 1) as f32;
        let b = u * dur;
        let (mut corners, color, off) = section(r, u, b, active as f64 - ((v - r.start) as f64 - b as f64 * 1000.0), global_loop);
        held.push(off);
        let tr = if world { trail.map(|t| t.at(((v - r.start) * 0.001 - b).max(0.0))) } else { None };
        for p in &mut corners {
            if let Some((t_rot, t_off)) = tr {
                *p = add(qrot(t_rot, *p), t_off);
            }
            *p = add(*p, r.shift);
        }
        verts.push((corners, color));
    }
    if r.bind.is_some() && held.iter().any(|h| *h) {
        let Some(first) = held.iter().position(|h| !*h) else {
            return; // das Ziel war im ganzen Stück nicht aktiv
        };
        let mut last = first;
        for i in 0..verts.len() {
            if held[i] {
                verts[i].0 = verts[if i < first { first } else { last }].0;
            } else {
                last = i;
            }
        }
    }
    // Teilungen: Querschnitte im Stück, Ränder, weiche Enden
    let mut cuts: Vec<f32> = Vec::with_capacity(COLS + 2 * FADE_STEPS + 4);
    cuts.push(lo);
    cuts.push(hi);
    for k in k_lo..=k_hi {
        cuts.push(k as f32 * col_w);
    }
    for i in 1..=FADE_STEPS {
        cuts.push(tail + fade * i as f32 / FADE_STEPS as f32);
        cuts.push(head - fade * i as f32 / FADE_STEPS as f32);
    }
    cuts.retain(|c| *c >= lo && *c <= hi);
    cuts.sort_by(|a, b| a.partial_cmp(b).unwrap());
    cuts.dedup_by(|a, b| (*a - *b).abs() < 1e-6);
    // Lage, Farbe und Texturkoordinaten an einer Geburtszeit s, Zeile row
    let m = uv_map(r, win.t_el);
    let at = |s: f32, y: f32| -> (V3, [f32; 4], [f32; 2]) {
        let f = (s / col_w - k_lo as f32).clamp(0.0, (k_hi - k_lo) as f32);
        let i = (f.floor() as usize).min(k_hi - k_lo - 1);
        let w = f - i as f32;
        let (a, ca) = &verts[i];
        let (b, cb) = &verts[i + 1];
        let pos = lerp3(lerp3(a[0], a[1], y), lerp3(b[0], b[1], y), w);
        let mut c = mix4(*ca, *cb, w);
        let mask = smoothstep(tail, tail + fade, s) * smoothstep(head, head - fade, s);
        c[3] *= mask * gfx_alpha;
        let mut uv = [y * m[0] + m[1], ((s - tail) / seg).clamp(0.0, 1.0) * m[2] + m[3]];
        if r.has(EL_UV_EXCHG) {
            uv = [uv[1], uv[0]];
        }
        (pos, c, uv)
    };
    q.visible = true;
    q.corners = 4;
    q.per_corner = true;
    for w in cuts.windows(2) {
        let (s0, s1) = (w[0], w[1]);
        for j in 0..ROWS {
            let (y0, y1) = (j as f32 / ROWS as f32, (j + 1) as f32 / ROWS as f32);
            // Ecken 0-1-2 / 0-2-3 der Bündel: Diagonale 0 - 2 von (s0, y1) nach (s1, y0) wie im PlaneMesh
            for (k, (s, y)) in [(s0, y1), (s0, y0), (s1, y0), (s1, y1)].iter().enumerate() {
                let (p, c, uv) = at(*s, *y);
                q.pos[k] = p;
                q.ccol[k] = c;
                q.uv[k] = uv;
            }
            q.color = q.ccol[0];
            out(q);
        }
    }
    q.per_corner = false;
}
