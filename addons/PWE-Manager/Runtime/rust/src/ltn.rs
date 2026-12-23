// Blitz 150 / 152 (Performance-Fahrplan 4, S3c) auf der CPU wie der Shader der Knoten-GFX (GFX/create_id_150.gd,
// create_id_152.gd auf dem Rahmen von create_id_140.gd): je Punktpaar i Ort, Richtung "oben" zur Kamera (view_up), Breite
// und Alpha; Vierecke zwischen den Paaren i und i + 1 mit derselben Diagonale wie das Netz der Knoten (Paar i oben - Paar
// i + 1 unten). Zeit, Bildfolge / Kacheln / Spiegeln / Tausch wie der Rahmen. Rauschen: dieselben sin()-Hashes in f32 wie
// der Knoten-Shader (die Grafikkarte rechnet sin() bei großen Argumenten anders - Zufall bleibt Zufall; Bildvergleiche
// laufen ohne Ausschlag).
//   gebogen 150  Punkte der Kurve (compile.rs: InitBuf), Paar k = Kurvenpunkt k + Ausschlag, Up mit Vorzeichen-Abgleich
//   gerade 150   StartPos -> EndPos in der Lage des Keypoints (Pos1Enable / Pos2Enable: wie sie sind), LightNum Blitze im
//                Zickzack; Ausschlag und Wellen in m der Welt (durch den Maßstab der GFX)
//   gebogen 152  wie 150 gebogen, dazu nachwachsende Punkte, Schweif, Band oben / mittig / unten
// Aufteilung (G5): ltn_state = Zustand zu einer Zeit, build_path = die zitternden Punkte mit dem Rauschen (gelten bis zum
// nächsten Neubau, Interval ms), lightning_quads = Vierecke daraus auf dem Prozessor (Abspieler, Vergleich). Der
// Effekt-Manager behält die Pfade und lässt den Rest den Partikel-Shader rechnen (gpu.rs ltn_block / ltn_row, fw_gfx.gd
// ltn_vertex).

use crate::eval::{elem_time, Quad};
use crate::kpeval;
use crate::program::*;

type V3 = [f32; 3];
type Q = [f32; 4];

const PI: f32 = std::f32::consts::PI;
const TAU: f32 = std::f32::consts::TAU;

fn add(a: V3, b: V3) -> V3 {
    [a[0] + b[0], a[1] + b[1], a[2] + b[2]]
}
fn sub(a: V3, b: V3) -> V3 {
    [a[0] - b[0], a[1] - b[1], a[2] - b[2]]
}
fn mul(a: V3, s: f32) -> V3 {
    [a[0] * s, a[1] * s, a[2] * s]
}
fn dot(a: V3, b: V3) -> f32 {
    a[0] * b[0] + a[1] * b[1] + a[2] * b[2]
}
fn cross(a: V3, b: V3) -> V3 {
    [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]]
}
fn length(a: V3) -> f32 {
    dot(a, a).sqrt()
}
fn safe_norm(v: V3) -> V3 {
    let l = length(v);
    if l > 0.000001 {
        mul(v, 1.0 / l)
    } else {
        [0.0; 3]
    }
}
// CalcVertVec: beliebiger Vektor senkrecht zu d
pub fn calc_vert_vec(d: V3) -> V3 {
    safe_norm(if d[1].abs() > 0.999 { cross(d, [1.0, 0.0, 0.0]) } else { cross([0.0, 1.0, 0.0], d) })
}
fn quat_axis(axis: V3, angle: f32) -> Q {
    let l = length(axis);
    if l < 0.000001 {
        return [0.0, 0.0, 0.0, 1.0];
    }
    let (s, c) = (angle * 0.5).sin_cos();
    [axis[0] / l * s, axis[1] / l * s, axis[2] / l * s, c]
}
fn quat_rot(q: Q, v: V3) -> V3 {
    let u = [q[0], q[1], q[2]];
    add(v, mul(cross(u, add(cross(u, v), mul(v, q[3]))), 2.0))
}
fn quat_mul(a: Q, b: Q) -> Q {
    let (av, bv) = ([a[0], a[1], a[2]], [b[0], b[1], b[2]]);
    let v = add(add(mul(bv, a[3]), mul(av, b[3])), cross(av, bv));
    [v[0], v[1], v[2], a[3] * b[3] - dot(av, bv)]
}
fn fract(x: f32) -> f32 {
    x - x.floor()
}
fn gmod(x: f32, y: f32) -> f32 {
    x - y * (x / y).floor()
}
fn mix(a: f32, b: f32, t: f32) -> f32 {
    a + (b - a) * t
}

// Zufall je Pfad-Neubau (a_Random) und Hash des Rauschens wie im Knoten-Shader
fn ltn_rnd(n: f32, seed: f32) -> f32 {
    fract((n * 91.3458 + seed * 1.731).sin() * 47453.5453)
}
fn ltn_hash(n: f32, ch: f32, seed: f32) -> f32 {
    fract((n * 127.1 + ch * 311.7 + seed * 0.0131).sin() * 43758.5453) * 2.0 - 1.0
}

struct Noise {
    seed: f32,
    buf: f32,
    amp: f32,
    wave: f32,
    pers: f32,
    oct: i32,
}

impl Noise {
    fn vnoise(&self, x: f32, ch: f32) -> f32 {
        let i = x.floor();
        let f = x - i;
        mix(ltn_hash(gmod(i, self.buf), ch, self.seed), ltn_hash(gmod(i + 1.0, self.buf), ch, self.seed), f * f * (3.0 - 2.0 * f))
    }
    // APerlinNoise1D(BufLen, Amplitude, WaveLen, Persistence, OctaveNum) - angenähert, Kanal ch
    fn perlin(&self, x: f32, ch: f32) -> f32 {
        let mut v = 0.0;
        let mut amp = self.amp;
        let mut freq = 1.0 / self.wave.max(1.0);
        for o in 0..8 {
            if o >= self.oct {
                break;
            }
            v += amp * self.vnoise(x * freq, ch * 7.0 + o as f32 * 13.0);
            amp *= self.pers;
            freq *= 2.0;
        }
        v
    }
}

// filter() in A3DGFXLightning.cpp: 0 Dreieck, 1 Rechteck, 2 Sinus, 3 Trapez
fn ltn_filter(ty: u32, mut d: f32, v: f32) -> f32 {
    if d < 0.0 {
        return v;
    }
    if d > 1.0 {
        d -= d.floor();
    }
    match ty {
        0 => 2.0 * if d > 0.5 { 1.0 - d } else { d },
        2 => v * (d * PI).sin(),
        3 => v * if d < 0.2 { d * 5.0 } else if d > 0.8 { (1.0 - d) * 5.0 } else { 1.0 },
        _ => v,
    }
}

// Start -> Mitte -> Ende
fn ltn_mid(r: f32, s: f32, m: f32, e: f32) -> f32 {
    if r < 0.5 {
        mix(s, m, r * 2.0)
    } else {
        mix(m, e, (r - 0.5) * 2.0)
    }
}

// Paare (Punkt, oben, Breite, Alpha, U) und wie das Band zu den Paaren liegt (Versatz unten / oben)
struct Pair {
    pos: V3,
    up: V3,
    width: f32,
    alpha: f32,
    ratio: f32,
}

fn valid(l: &Lightning) -> bool {
    l.segs >= 2 && l.light_num >= 1
}

// Höchstens so viele Vierecke zeichnet der Blitz (Paare - 1) - Platz in den Bündeln je Instanz
pub fn max_quads(l: &Lightning) -> usize {
    if !valid(l) {
        return 0;
    }
    if l.lt(LT_CURVED) {
        l.segs as usize
    } else {
        (l.segs * l.light_num) as usize
    }
}

fn ipos(l: &Lightning, k: usize) -> V3 {
    l.curve[k * 3]
}
fn idir(l: &Lightning, k: usize) -> V3 {
    l.curve[k * 3 + 1]
}
fn iup(l: &Lightning, k: usize) -> V3 {
    l.curve[k * 3 + 2]
}

// Zustand eines Blitzes zu einer Zeit
pub struct LtnState {
    pub t_el: f32,       // ms seit StartTime
    pub color: [f32; 4], // Farbe des Keypoints (Alpha ohne das der GFX)
    pub scale: f32,      // Scale des Keypoints (Breite)
    pub f_start: f32,    // Anfang im Rauschen: je Pfad-Neubau (Interval ms) eine ganze Zahl 0 .. 1022
    pub fwaves: f32,     // Wellen über die ganze Länge
    pub first: usize,    // 152: erster gezeigter Punkt
    pub pairs: usize,    // Punktpaare (Vierecke + 1), mindestens 2
    pub lx_t: f32,       // 152: aktive Zeit in ms (nachwachsende Punkte, Schweif)
    pub vs: V3,          // gerade: Anfang und Ende im Raum der GFX, Ausschlag
    pub ve: V3,
    pub amp: f32,
    pub uv: [f32; 4],    // Bildkoordinaten: (Anteil * x + y, unten 1 / oben 0 * z + w), danach Tausch
}

pub fn curved(l: &Lightning) -> bool {
    l.lt(LT_CURVED) && l.curve.len() == (l.segs as usize + 1) * 3
}

// 152 gebogen (A3DGFXLightningEx): Zeit je nachwachsendem Punkt in ms, 0 = wächst nicht
pub fn grow_step(l: &Lightning) -> f32 {
    if l.kind == 152 && curved(l) && l.lt(LT_APPEND) {
        (l.kp0_span / (l.segs + 1) as f32).trunc()
    } else {
        0.0
    }
}

pub fn verts_life(l: &Lightning) -> f32 {
    l.verts_life.max(1.0)
}

// Versatz des Bands unten / oben in Breiten: 150 mittig, 152 nach renderside
pub fn sides(l: &Lightning) -> [f32; 2] {
    match if l.kind == 152 && curved(l) { l.render_side } else { 0 } {
        1 => [0.0, 2.0],
        2 => [-2.0, 0.0],
        _ => [-1.0, 1.0],
    }
}

// Rechnet der Effekt-Manager ihn im Partikel-Shader?
pub fn on_gpu(l: &Lightning) -> bool {
    valid(l) && !l.keypoints.is_empty() && l.lt(LT_CURVED) == curved(l)
}

// g_scale = Maßstab der GFX in der Welt (gerader Blitz: Ausschlag in m der Welt), ends = Anfang und Ende vom Spiel (Raum der GFX)
// statt StartPos / EndPos. None: er zeichnet gerade nichts
pub fn ltn_state(l: &Lightning, active: f32, global_loop: f32, g_scale: f32, ends: Option<(V3, V3)>) -> Option<LtnState> {
    if !valid(l) || l.keypoints.is_empty() {
        return None;
    }
    let cur = elem_time(l.start, l.total, l.repeat, l.delay, active, global_loop);
    if !(l.has(EL_ENDLESS) || (cur >= l.start && cur <= l.total)) {
        return None;
    }
    let elapsed = (cur - l.start).max(0.0);
    let mut st = kpeval::evaluate(&l.keypoints, elapsed as f64);
    if !crate::bind::apply(l.bind.as_deref(), &mut st, active as f64, global_loop as f64) {
        return None; // BindEle: Ziel nicht aktiv
    }
    // Pfad-Neubau alle Interval ms
    let epoch = (elapsed / l.interval.max(50.0)).floor();
    let segs = l.segs as usize;
    let mut out = LtnState {
        t_el: elapsed,
        color: st.color.map(|v| v as f32),
        scale: st.scale as f32,
        f_start: (ltn_rnd(epoch, l.seed as f32) * 1023.0).floor(),
        fwaves: 0.0,
        first: 0,
        pairs: segs + 1,
        lx_t: 0.0,
        vs: [0.0; 3],
        ve: [0.0; 3],
        amp: l.amplitude,
        uv: uv_map(l, elapsed),
    };
    if curved(l) {
        out.fwaves = l.curve_len / l.wave_len.max(0.000001);
        if l.kind == 152 {
            // A3DGFXLightningEx: aktive Zeit (ResetLoopEnd: je Wiederholung neu), nachwachsende Punkte, Schweif
            out.lx_t = if l.total <= 0.0 || l.has(EL_ENDLESS) {
                elapsed
            } else {
                let t_g = if l.repeat >= 0.0 { gmod(active, global_loop.max(0.001)) } else { active };
                let t_s = (t_g - l.start).max(0.0);
                let loop_active = (l.total - l.start).max(0.001);
                let loop_full = loop_active + l.delay.max(0.0);
                let mut lx_loop = (t_s / loop_full).floor();
                let lx_in = gmod(t_s, loop_full).min(loop_active);
                if l.repeat >= 0.0 {
                    lx_loop = lx_loop.min(l.repeat - 1.0);
                }
                if l.lt(LT_RESET_LOOP) { lx_in } else { lx_loop * loop_active + lx_in }
            };
            if l.lt(LT_APPEND) {
                let per = grow_step(l);
                if per <= 0.0 {
                    return None;
                }
                let added = ((segs + 1) as f32).min((out.lx_t / per).floor()) as i64;
                if l.lt(LT_TAIL_GONE) {
                    out.first = ((out.lx_t - verts_life(l)) / per).floor().max(0.0) as usize;
                }
                out.pairs = (added - out.first as i64).max(0) as usize;
            }
        }
    } else {
        // gerade: GetTranMatrix(kp); Pos1Enable / Pos2Enable: Positionen wie sie sind
        let rot = quat_mul(st.dir.map(|v| v as f32), quat_axis([0.0, 0.0, 1.0], st.rad as f32));
        let k_pos = st.pos.map(|v| v as f32);
        let (s, e) = ends.unwrap_or((l.start_pos, l.end_pos));
        let ext = l.lt(LT_EXT_POS);
        out.vs = if ext { s } else { add(quat_rot(rot, s), k_pos) };
        out.ve = if ext { e } else { add(quat_rot(rot, e), k_pos) };
        // Angelica rechnet den geraden Blitz in Weltkoordinaten: Abstand und Ausschlag in m der Welt. Gerundet, damit eine
        // gedrehte GFX (Maßstab mit Rundungsfehlern) ihren Pfad behält
        let w_scale = g_scale.max(0.000001);
        out.amp /= w_scale;
        out.fwaves = (length(sub(e, s)) * w_scale / l.wave_len.max(0.000001) * 1024.0).round() / 1024.0;
        out.pairs = segs * l.light_num as usize + 1;
    }
    if out.pairs < 2 { None } else { Some(out) }
}

// Bildkoordinaten (Rahmen der Ringe): Bildfolge ab StartTime bzw. Kacheln, Spiegeln
fn uv_map(l: &Lightning, elapsed: f32) -> [f32; 4] {
    let cols = l.tex_col.max(1.0);
    let rows = l.tex_row.max(1.0);
    let mut uv = if l.has(EL_TILE) {
        [cols, elapsed / 1000.0 * l.speed1, rows, elapsed / 1000.0 * l.speed2]
    } else {
        let frame = gmod((elapsed / l.tex_interval.max(1.0)).floor(), cols * rows);
        [1.0 / cols, gmod(frame, cols) / cols, 1.0 / rows, (frame / cols).floor() / rows]
    };
    if l.has(EL_U_REV) {
        uv = [-uv[0], uv[1] + uv[0], uv[2], uv[3]];
    }
    if l.has(EL_V_REV) {
        uv = [uv[0], uv[1], -uv[2], uv[3] + uv[2]];
    }
    uv
}

// Die zitternden Punkte eines Pfads. Gebogen: Punkt k (0 .. Segs - 1) = Kurvenpunkt k + 1 mit Ausschlag, im Raum der GFX; Kugel
// um Kurve und Punkte. Gerade: je Zwischenpunkt der Ausschlag (Anteil auf "oben", Anteil quer dazu) ohne Amplitude; Radius =
// größter Ausschlag
pub struct Path {
    pub points: Vec<[f32; 4]>,
    pub center: V3,
    pub radius: f32,
}

pub fn build_path(l: &Lightning, f_start: f32, fwaves: f32) -> Path {
    let noise = Noise { seed: l.seed as f32, buf: l.buf_len.max(1.0), amp: l.noise_amp, wave: l.noise_wave, pers: l.persistence,
        oct: l.octaves as i32 };
    let segs = l.segs as usize;
    let sf = segs as f32;
    let fseg = fwaves / sf;
    // Drehung um den Pfad und Ausschlag am Zwischenpunkt n
    let jitter = |n: usize| -> (f32, f32) {
        let x = f_start + n as f32 * fseg;
        (noise.perlin(x, 0.0) * TAU, ltn_filter(l.filter, n as f32 / sf, noise.perlin(x, 1.0)))
    };
    if !curved(l) {
        let points: Vec<[f32; 4]> = (0..(segs - 1) * l.light_num as usize).map(|n| {
            let (a, d) = jitter(n);
            [a.cos() * d, a.sin() * d, 0.0, 0.0]
        }).collect();
        let radius = points.iter().map(|p| (p[0] * p[0] + p[1] * p[1]).sqrt()).fold(0.0, f32::max);
        return Path { points, center: [0.0; 3], radius };
    }
    let points: Vec<[f32; 4]> = (0..segs).map(|k| {
        let (a, d) = jitter(k);
        let p = add(ipos(l, k + 1), mul(quat_rot(quat_axis(idir(l, k + 1), a), iup(l, k)), d * l.amplitude));
        [p[0], p[1], p[2], 0.0]
    }).collect();
    let (mut lo, mut hi) = ([f32::MAX; 3], [f32::MIN; 3]);
    for p in (0..=segs).map(|k| ipos(l, k)).chain(points.iter().map(|p| [p[0], p[1], p[2]])) {
        for a in 0..3 {
            lo[a] = lo[a].min(p[a]);
            hi[a] = hi[a].max(p[a]);
        }
    }
    Path { points, center: mul(add(lo, hi), 0.5), radius: length(sub(hi, lo)) * 0.5 }
}

// Punktpaare des Blitzes in diesem Bild an out (Raum der GFX; cam = Kamera dort), je Paar (Ort, w). Gebogen: w = Vorzeichen
// der Bandrichtung - das Band dreht sich von Paar zu Paar nie um mehr als 90 Grad, das geht nur der Reihe nach; gerade: w =
// Anteil auf der Strecke Anfang -> Ende. Rückgabe: Richtung am ersten Paar (gerade: überall)
pub fn points(l: &Lightning, st: &LtnState, path: &Path, cam: V3, out: &mut Vec<[f32; 4]>) -> V3 {
    let segs = l.segs as usize;
    if curved(l) {
        // --- RenderCurveMethod / A3DGFXLightningEx: entlang des Kurvenpfads, ohne Keypoint-Lage ---
        let ex = l.kind == 152;
        let dir = idir(l, st.first);
        let mut last = ipos(l, st.first);
        let mut last_up = safe_norm(cross(dir, face(l, last, cam)));
        out.push([last[0], last[1], last[2], 1.0]);
        for i in 1..st.pairs {
            let k = st.first + i;
            let p = if i == st.pairs - 1 {
                ipos(l, k)
            } else {
                // 152 nimmt den Zufallspunkt eins weiter (rand_pos(nidx) des Knoten-Shaders)
                let q = path.points[if ex { k } else { k - 1 }];
                [q[0], q[1], q[2]]
            };
            let mut nu = safe_norm(cross(sub(p, last), face(l, p, cam)));
            let mut sign = 1.0;
            if dot(nu, last_up) < 0.0 {
                nu = mul(nu, -1.0);
                sign = -1.0;
            }
            out.push([p[0], p[1], p[2], sign]);
            last = p;
            last_up = nu;
        }
        return dir;
    }
    // --- gerade: gerade Blitze laufen S -> E, ungerade E -> S (Zickzack) ---
    let d = sub(st.ve, st.vs);
    let dir = safe_norm(d);
    let up = mul(calc_vert_vec(dir), st.amp);
    let across = cross(dir, up);
    for i in 0..st.pairs {
        let n_mod = i % (segs * 2);
        let (p, portion) = if n_mod == 0 {
            (st.vs, 0.0)
        } else if n_mod == segs {
            (st.ve, 1.0)
        } else {
            let m = i % segs;
            let portion = (if (i / segs) % 2 == 1 { segs - m } else { m }) as f32 / segs as f32;
            let o = path.points[i - ((i - 1) / segs + 1)];
            (add(add(st.vs, mul(d, portion)), add(mul(up, o[0]), mul(across, o[1]))), portion)
        };
        out.push([p[0], p[1], p[2], portion]);
    }
    dir
}

// Wogegen sich das Band dreht: UseNormal (nur gebogen) oder der Blick zum Punkt
fn face(l: &Lightning, p: V3, cam: V3) -> V3 {
    if l.lt(LT_USE_NORMAL) && curved(l) { l.normal } else { sub(p, cam) }
}

// Vierecke des Blitzes zur GFX-Zeit active (ms) im Raum der GFX; cam = Kamera im Raum der GFX, g_scale und ends wie ltn_state,
// gfx_alpha schon mit DefaultAlpha. out bekommt jedes Viereck (Farbe je Ecke). Dieselbe Rechnung wie fw_gfx.gd ltn_vertex.
#[allow(clippy::too_many_arguments)]
pub fn lightning_quads(l: &Lightning, active: f32, global_loop: f32, cam: V3, g_scale: f32, gfx_alpha: f32, ends: Option<(V3, V3)>,
                       q: &mut Quad, out: &mut dyn FnMut(&Quad)) {
    q.warp_tl = false; // Blitze kennen keinen Warp (A3DGFXLightning ohne DrawToBuffer)
    let Some(st) = ltn_state(l, active, global_loop, g_scale, ends) else {
        return;
    };
    q.t_el = st.t_el; // S3f: Elementzeit (Pixel-Shader)
    let mut pts = Vec::with_capacity(st.pairs);
    let first_dir = points(l, &st, &build_path(l, st.f_start, st.fwaves), cam, &mut pts);
    let bent = curved(l);
    let (per, life) = (grow_step(l), verts_life(l));
    let fade = l.lt(LT_TAIL_FADE) && per > 0.0;
    let pairs: Vec<Pair> = (0..st.pairs).map(|i| {
        let pos = [pts[i][0], pts[i][1], pts[i][2]];
        let dir = if bent && i > 0 { sub(pos, [pts[i - 1][0], pts[i - 1][1], pts[i - 1][2]]) } else { first_dir };
        let up = safe_norm(cross(dir, face(l, pos, cam)));
        let ratio = i as f32 / (st.pairs - 1) as f32;
        let along = if bent { ratio } else { pts[i][3] };
        let mut alpha = ltn_mid(along, l.alpha[0], l.alpha[2], l.alpha[1]);
        if fade {
            let age = (st.lx_t - (st.first + i + 1) as f32 * per).max(0.0).min(life);
            alpha *= 1.0 - age / life;
        }
        Pair {
            pos,
            up: if bent { mul(up, pts[i][3]) } else { up },
            width: ltn_mid(along, l.width[0], l.width[2], l.width[1]) * st.scale,
            alpha,
            ratio,
        }
    }).collect();

    let offs = sides(l);
    let corner = |p: &Pair, side: usize| -> (V3, [f32; 4], [f32; 2]) {
        let pos = add(p.pos, mul(p.up, p.width * offs[side]));
        let uv = [p.ratio * st.uv[0] + st.uv[1], (if side == 0 { st.uv[2] } else { 0.0 }) + st.uv[3]];
        (pos, [st.color[0], st.color[1], st.color[2], p.alpha * st.color[3] * gfx_alpha],
            if l.has(EL_UV_EXCHG) { [uv[1], uv[0]] } else { uv })
    };
    q.visible = true;
    q.corners = 4;
    q.per_corner = true;
    for w in pairs.windows(2) {
        // Dreiecke wie das Netz der Knoten: (i unten, i oben, j unten) und (j unten, i oben, j oben) -> Ecken der Bündel
        // (0, 1, 2) / (0, 2, 3) mit 0 = i oben, 1 = i unten, 2 = j unten, 3 = j oben
        for (k, (p, side)) in [(&w[0], 1usize), (&w[0], 0), (&w[1], 0), (&w[1], 1)].iter().enumerate() {
            let (pos, col, uv) = corner(p, *side);
            q.pos[k] = pos;
            q.ccol[k] = col;
            q.uv[k] = uv;
        }
        q.color = q.ccol[0];
        out(q);
    }
    q.per_corner = false;
}
