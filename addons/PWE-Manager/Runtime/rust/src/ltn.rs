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

// Vierecke des Blitzes zur GFX-Zeit active (ms) im Raum der GFX; cam = Kamera im Raum der GFX, g_scale = Maßstab der GFX
// in der Welt (gerader Blitz: Ausschlag in m der Welt), gfx_alpha schon mit DefaultAlpha. out bekommt jedes Viereck (Farbe
// je Ecke).
#[allow(clippy::too_many_arguments)]
pub fn lightning_quads(l: &Lightning, active: f32, global_loop: f32, cam: V3, g_scale: f32, gfx_alpha: f32, q: &mut Quad,
                       out: &mut dyn FnMut(&Quad)) {
    q.warp_tl = false; // Blitze kennen keinen Warp (A3DGFXLightning ohne DrawToBuffer)
    if !valid(l) || l.keypoints.is_empty() {
        return;
    }
    let cur = elem_time(l.start, l.total, l.repeat, l.delay, active, global_loop);
    if !(l.has(EL_ENDLESS) || (cur >= l.start && cur <= l.total)) {
        return;
    }
    let elapsed = (cur - l.start).max(0.0);
    q.t_el = elapsed; // S3f: Elementzeit (Pixel-Shader)
    let mut st = kpeval::evaluate(&l.keypoints, elapsed as f64);
    if !crate::bind::apply(l.bind.as_deref(), &mut st, active as f64, global_loop as f64) {
        return; // BindEle: Ziel nicht aktiv
    }
    let k_scale = st.scale as f32;
    let k_color = st.color.map(|v| v as f32);
    let curved = l.lt(LT_CURVED) && l.curve.len() == (l.segs as usize + 1) * 3;

    // Pfad-Neubau alle Interval ms
    let noise = Noise { seed: l.seed as f32, buf: l.buf_len.max(1.0), amp: l.noise_amp, wave: l.noise_wave, pers: l.persistence,
        oct: l.octaves as i32 };
    let interval = l.interval.max(50.0);
    let epoch = (elapsed / interval).floor();
    let f_start = (ltn_rnd(epoch, noise.seed) * 1023.0).floor();
    let mut amp = l.amplitude;
    let segs = l.segs as usize;
    let sf = segs as f32;
    let (w_start, w_end, w_mid) = (l.width[0] * k_scale, l.width[1] * k_scale, l.width[2] * k_scale);
    let (a_start, a_end, a_mid) = (l.alpha[0], l.alpha[1], l.alpha[2]);
    let use_normal = l.lt(LT_USE_NORMAL);
    let face = |p: V3| if use_normal { l.normal } else { sub(p, cam) };

    let mut pairs: Vec<Pair> = Vec::with_capacity(segs * l.light_num as usize + 1);
    // Versatz unten / oben (in Breiten): 150 mittig, 152 nach renderside
    let mut offs = [-1.0f32, 1.0];
    if l.kind == 152 && curved {
        // --- A3DGFXLightningEx: aktive Zeit (ResetLoopEnd: je Wiederholung neu), nachwachsende Punkte, Schweif ---
        let lx_t = if l.total <= 0.0 || l.has(EL_ENDLESS) {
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
        let life = l.verts_life.max(1.0);
        let n_pairs = segs + 1;
        let mut first = 0usize;
        let mut count = n_pairs as i64;
        let mut per = 0.0f32;
        let grow = l.lt(LT_APPEND);
        if grow {
            per = (l.kp0_span / n_pairs as f32).trunc();
            if per <= 0.0 {
                count = 0;
            } else {
                let added = (n_pairs as f32).min((lx_t / per).floor()) as i64;
                if l.lt(LT_TAIL_GONE) {
                    first = ((lx_t - life) / per).floor().max(0.0) as usize;
                }
                count = (added - first as i64).max(0);
            }
        }
        if count <= 0 {
            return;
        }
        let count = count as usize;
        let fwaves = l.curve_len / l.wave_len.max(0.000001);
        let fseg = fwaves / sf;
        let k0 = first.min(segs);
        let rand_pos = |k: usize| -> V3 {
            let fin = k as f32 / sf;
            let x = f_start + k as f32 * fseg;
            let qr = quat_axis(idir(l, k + 1), noise.perlin(x, 0.0) * TAU);
            add(ipos(l, k + 1), mul(quat_rot(qr, iup(l, k)), ltn_filter(l.filter, fin, noise.perlin(x, 1.0)) * amp))
        };
        let mut last = ipos(l, k0);
        let mut last_up = safe_norm(cross(idir(l, k0), face(last)));
        for vis in 0..count {
            if vis > 0 {
                let nidx = k0 + vis;
                let p = if vis == count - 1 { ipos(l, nidx) } else { rand_pos(nidx) };
                let mut nu = safe_norm(cross(sub(p, last), face(p)));
                if dot(nu, last_up) < 0.0 {
                    nu = mul(nu, -1.0);
                }
                last = p;
                last_up = nu;
            }
            let ratio = if count > 1 { vis as f32 / (count - 1) as f32 } else { 0.0 };
            let (width, mut alpha) = if vis == 0 {
                (w_start, a_start)
            } else if vis == count - 1 {
                (w_end, a_end)
            } else {
                (ltn_mid(ratio, w_start, w_mid, w_end), ltn_mid(ratio, a_start, a_mid, a_end))
            };
            if l.lt(LT_TAIL_FADE) && grow && per > 0.0 {
                let age = (lx_t - (k0 + vis + 1) as f32 * per).clamp(0.0, life);
                alpha *= 1.0 - age / life;
            }
            pairs.push(Pair { pos: last, up: last_up, width, alpha, ratio });
        }
        offs = match l.render_side {
            1 => [0.0, 2.0],
            2 => [-2.0, 0.0],
            _ => [-1.0, 1.0],
        };
    } else if curved {
        // --- RenderCurveMethod: entlang des Kurvenpfads, ohne Keypoint-Lage ---
        let fwaves = l.curve_len / l.wave_len.max(0.000001);
        let fseg = fwaves / sf;
        let last_pair = (segs * l.light_num as usize) as f32;
        let mut last = ipos(l, 0);
        let mut last_up = safe_norm(cross(idir(l, 0), face(last)));
        for i in 0..=segs {
            if i > 0 {
                let p = if i >= segs {
                    ipos(l, segs)
                } else {
                    let k = i - 1;
                    let fin = k as f32 / sf;
                    let x = f_start + k as f32 * fseg;
                    let qr = quat_axis(idir(l, k + 1), noise.perlin(x, 0.0) * TAU);
                    add(ipos(l, k + 1), mul(quat_rot(qr, iup(l, k)), ltn_filter(l.filter, fin, noise.perlin(x, 1.0)) * amp))
                };
                let mut nu = safe_norm(cross(sub(p, last), face(p)));
                if dot(nu, last_up) < 0.0 {
                    nu = mul(nu, -1.0);
                }
                last = p;
                last_up = nu;
            }
            let ratio = i as f32 / last_pair;
            let (width, alpha) = if i == 0 {
                (w_start, a_start)
            } else if i == segs {
                (w_end, a_end)
            } else {
                (ltn_mid(ratio, w_start, w_mid, w_end), ltn_mid(ratio, a_start, a_mid, a_end))
            };
            pairs.push(Pair { pos: last, up: last_up, width, alpha, ratio });
        }
    } else {
        // --- gerade: GetTranMatrix(kp); Pos1Enable / Pos2Enable: Positionen wie sie sind ---
        let k_dir = st.dir.map(|v| v as f32);
        let k_pos = st.pos.map(|v| v as f32);
        let rot = quat_mul(k_dir, quat_axis([0.0, 0.0, 1.0], st.rad as f32));
        let ext = l.lt(LT_EXT_POS);
        let vs = if ext { l.start_pos } else { add(quat_rot(rot, l.start_pos), k_pos) };
        let ve = if ext { l.end_pos } else { add(quat_rot(rot, l.end_pos), k_pos) };
        let d = sub(ve, vs);
        let dist = length(d);
        let dir = safe_norm(d);
        let up = calc_vert_vec(dir);
        // Angelica rechnet den geraden Blitz in Weltkoordinaten: Abstand und Ausschlag in m der Welt
        let w_scale = g_scale.max(0.000001);
        amp /= w_scale;
        let fwaves = dist * w_scale / l.wave_len.max(0.000001);
        let fseg = fwaves / sf;
        let n = segs * l.light_num as usize;
        let last_pair = n as f32;
        for i in 0..=n {
            let n_mod = i % (segs * 2);
            let ratio = i as f32 / last_pair;
            let pair = if n_mod == 0 {
                Pair { pos: vs, up: safe_norm(cross(dir, sub(vs, cam))), width: w_start, alpha: a_start, ratio }
            } else if n_mod == segs {
                Pair { pos: ve, up: safe_norm(cross(dir, sub(ve, cam))), width: w_end, alpha: a_end, ratio }
            } else {
                // Zickzack: gerade Blitze laufen S -> E, ungerade E -> S
                let n_mod_seg = i % segs;
                let portion = (if (i / segs) % 2 == 1 { segs - n_mod_seg } else { n_mod_seg }) as f32 / sf;
                let n_count = i - ((i - 1) / segs + 1);
                let fin = n_count as f32 / sf;
                let x = f_start + n_count as f32 * fseg;
                let rand_up = quat_rot(quat_axis(dir, noise.perlin(x, 0.0) * TAU), up);
                let pos = add(add(vs, mul(dir, portion * dist)), mul(rand_up, ltn_filter(l.filter, fin, noise.perlin(x, 1.0)) * amp));
                Pair {
                    pos,
                    up: safe_norm(cross(dir, sub(pos, cam))),
                    width: ltn_mid(portion, w_start, w_mid, w_end),
                    alpha: ltn_mid(portion, a_start, a_mid, a_end),
                    ratio,
                }
            };
            pairs.push(pair);
        }
    }
    if pairs.len() < 2 {
        return;
    }

    // Bildkoordinaten (Rahmen der Ringe): Bildfolge ab StartTime bzw. Kacheln, dann Tausch
    let cols = l.tex_col.max(1.0);
    let rows = l.tex_row.max(1.0);
    let interval_tex = l.tex_interval.max(1.0);
    let frame = gmod((elapsed / interval_tex).floor(), cols * rows);
    let tile = l.has(EL_TILE);
    let shift = [elapsed / 1000.0 * l.speed1, elapsed / 1000.0 * l.speed2];
    let uv_of = |ratio: f32, side: usize| -> [f32; 2] {
        let cu = if l.has(EL_U_REV) { 1.0 - ratio } else { ratio };
        let cv = if (side == 0) != l.has(EL_V_REV) { 1.0 } else { 0.0 };
        let mut uv = if tile {
            [cu * cols + shift[0], cv * rows + shift[1]]
        } else {
            [(gmod(frame, cols) + cu) / cols, ((frame / cols).floor() + cv) / rows]
        };
        if l.has(EL_UV_EXCHG) {
            uv = [uv[1], uv[0]];
        }
        uv
    };
    let corner = |p: &Pair, side: usize| -> (V3, [f32; 4], [f32; 2]) {
        let pos = add(p.pos, mul(p.up, p.width * offs[side]));
        (pos, [k_color[0], k_color[1], k_color[2], p.alpha * k_color[3] * gfx_alpha], uv_of(p.ratio, side))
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
