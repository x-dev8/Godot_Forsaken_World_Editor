// Kopien an Partikeln (DummyEle) auf der Grafikkarte (Performance-Fahrplan 4, G5): Decals, Gitter und Ringe der Unter-GFX.
// Vorher lief je Partikel eine Kind-Instanz mit allen Elementen auf dem Prozessor: 15 Monster mit der Albtraum-Essenz
// (噩梦精华.gfx) hatten 765 Kopien zu 5 Gittern = 3.800 Zustände und Zeilen je Bild, die magischen Schilde 340 Kopien zu 3
// Decals. Jetzt
//   - rechnet der Prozessor je Kopie nur ihre Lage aus dem Partikel (manager.rs drive_dummies; peval.rs Birth: die
//     Startwerte eines Partikels einmal in seinem Leben) und schreibt einen Rahmen (frame, FRAME Texel),
//   - steht je Element der Unter-GFX EINE Zeile in der Emitter-Tabelle (gpu.rs COPY_MARK) für alle Kopien aller Instanzen,
//   - liest der Shader (fw_gfx.gd PARTICLE_SHADER copy_vertex) den Zustand des Elements zum Alter der Kopie aus einer Tabelle,
//     die hier einmal je Unter-GFX gerechnet wird (block): eine Kopie lebt nur so lange wie ihr Partikel, also ist der
//     Zeitraum kurz und bekannt.
// Warum nicht auch die Lage im Shader: der rechnet je ECKE. Ein Partikel mit eigener Fläche hat 4, eine Kopie der
// Albtraum-Essenz 500 Ecken - 375.000 Partikel-Rechnungen je Bild statt 765.
// Partikel, Bänder, Blitze, Modelle, Lichter, Klänge und Container in der Unter-GFX brauchen weiter die Kind-Instanz (manager.rs
// CopySet alone); sie lässt dann Decals, Gitter und Ringe aus.
//
// Block eines Elements (Texel ab seinem Versatz P in der Programm-Textur):
//   0 (Art KIND_*, Proben, Texel je Probe, Schalter CF_*)
//   1 (StartTime, Ende ms, RepeatCount, RepeatDelay)
//   2 (Spalten, Zeilen, Bildfolge ms, 0)   3 (Verschieben u, v je s, 0, 0)
//   4 Gitter (Spalten, Zeilen der Punkte, Versatz ihres Blocks gpu.rs grid_block, 0); Decal (Anker x, y, 0, 0);
//     Ring (Radius unten, oben, Höhe unten, oben) bzw. Paraboloid (Coeff, Höhe, Ringe, Felder)
//   5 Ring (Segmente, 1 = RadScale fest, 1 = HeiScale fest, 1 = Paraboloid)
//   dann je Probe: (Ort, Scale bzw. Rad_2D des Decals), Drehung, Farbe, (Zeit ms, Breite, Höhe des Decals, 0) und bei Decals mit
//   RotFromView und Bewegung oder Bahn (Bewegung, 0), Drehung der Fläche durch die Bahn
// Proben stehen, wo sich der Verlauf ändert (table): dazwischen ist er auf TOL genau gerade. Rauschen (CtrlType 107 / 109): in
// gleichen Abständen; ist seine Welle dafür zu kurz (WaveLen meist 1 ms: jedes Bild ein neuer Wert), gilt je Probe ihr Wert
// (CF_HOLD), gemischt wäre er zahmer als im Original.

use godot::prelude::{Transform3D, Vector3};

use crate::eval::{self, V3};
use crate::kpeval;
use crate::program::*;

type T4 = [f32; 4];

pub const FRAME: usize = 4; // Texel je Kopie
pub const HEAD: usize = 6;
pub const KIND_GRID: f32 = 0.0;
pub const KIND_DECAL: f32 = 1.0;
pub const KIND_RING: f32 = 2.0;
pub const CF_ENDLESS: u32 = 1;
pub const CF_NO_FADE: u32 = 2;
pub const CF_TILE: u32 = 4;
pub const CF_U_REV: u32 = 8;
pub const CF_V_REV: u32 = 16;
pub const CF_UV_EXCHG: u32 = 32;
pub const CF_HALF: u32 = 64; // Warp: Alpha * 0,5 (3D-Flächen)
pub const CF_VIEW: u32 = 128; // Decal RotFromView
pub const CF_BOARD: u32 = 256; // Decal 101: zur Kamera
pub const CF_SURFACE: u32 = 512; // Decal auf dem Boden
pub const CF_CROSS: u32 = 1024; // Decal 102: zweite Fläche
pub const CF_SCREEN: u32 = 2048; // Decal 101 mit Warp: Stärke aus der Größe auf dem Bild

pub const CF_HOLD: u32 = 4096; // Rauschen: zwischen den Proben nicht mischen

const MAX_SAMPLES: usize = 512;
const MIN_STEPS: [f32; 2] = [2.0, 8.0]; // ms: feiner wird nicht geteilt; zu viele Proben (Rauschen): gröber, etwa ein Bild
const NOISE_STEP: f32 = 16.0; // ms: gröber darf Rauschen nicht stehen (ein Bild)
const TOL_COLOR: f32 = 0.004; // 1 von 255
const TOL_ROT: f32 = 0.0005;
const TOL_SIZE: f32 = 0.0005; // Ort und Größe: Anteil der Größe des Elements

pub struct Flat {
    pub data: Vec<T4>,
    pub quads: usize, // Vierecke je Kopie
    pub reach: f32,   // weitester Punkt vom Ursprung der Kopie
}

// Eine Kopie: Lage in der Welt (Zeilen der Matrix), (Zeit der Unter-GFX ms, Alpha, Tönung, 1 = blendet aus)
pub fn frame(world: &Transform3D, time_ms: f32, alpha: f32, tint: [f32; 3], fading: bool) -> [T4; FRAME] {
    let r = world.basis.rows;
    let o = world.origin;
    let t = tint.map(|v| (v * 255.0).round().max(0.0).min(255.0));
    [
        [r[0].x, r[0].y, r[0].z, o.x],
        [r[1].x, r[1].y, r[1].z, o.y],
        [r[2].x, r[2].y, r[2].z, o.z],
        [time_ms, alpha, t[0] * 65536.0 + t[1] * 256.0 + t[2], if fading { 1.0 } else { 0.0 }],
    ]
}

fn length(v: V3) -> f32 {
    (v[0] * v[0] + v[1] * v[1] + v[2] * v[2]).sqrt()
}
fn qmul(a: T4, b: T4) -> T4 {
    [
        a[3] * b[0] + a[0] * b[3] + a[1] * b[2] - a[2] * b[1],
        a[3] * b[1] + a[1] * b[3] + a[2] * b[0] - a[0] * b[2],
        a[3] * b[2] + a[2] * b[3] + a[0] * b[1] - a[1] * b[0],
        a[3] * b[3] - a[0] * b[0] - a[1] * b[1] - a[2] * b[2],
    ]
}

// Zustand eines Blocks zur Elementzeit span wie im Shader copy_vertex (Tests): die Texel einer Probe
#[cfg(test)]
pub fn sample(data: &[T4], span: f32) -> Vec<T4> {
    let (n, stride) = (data[0][1] as usize, data[0][2] as usize);
    let at = |i: usize| &data[HEAD + i * stride..HEAD + (i + 1) * stride];
    let lo = (0..n).rev().find(|&i| at(i)[3][0] <= span).unwrap_or(0);
    if lo + 1 >= n || data[0][3] as u32 & CF_HOLD != 0 {
        return at(lo).to_vec();
    }
    let (a, b) = (at(lo), at(lo + 1));
    let f = ((span - a[3][0]) / (b[3][0] - a[3][0]).max(0.0001)).max(0.0).min(1.0);
    between(a, b, f, &[1, 5])
}

// Zeiten (ms ab Beginn), an denen CtrlMethods einsetzen, enden oder ihre Stufe wechseln; at = Beginn des Keypoints
fn ctrl_breaks(out: &mut Vec<f32>, c: &CtrlEntry, at: f32) {
    let s = at + c.start * 1000.0;
    out.push(s);
    if c.end >= 0.0 {
        out.push(at + c.end * 1000.0);
    }
    if matches!(c.ty, 108 | 111) {
        let mut t = s;
        for k in 0..5 {
            t += if k < 4 { c.a[k] } else { c.b[0] };
            out.push(t);
        }
    }
    if c.ty == 106 && c.a[0] != 0.0 {
        // Grenzen: hängen vom Wert davor ab, bei Scale 1 zu Beginn genau, sonst findet sie das Teilen
        for lim in [c.a[1], c.a[2]] {
            out.push(s + (lim - 1.0) / c.a[0] * 1000.0);
        }
    }
}

fn keypoint_breaks(kps: &[KeyPoint]) -> Vec<f32> {
    let mut out = Vec::new();
    let mut at = 0.0;
    for k in kps {
        for c in &k.ctrls {
            ctrl_breaks(&mut out, c, at);
        }
        if k.span < 0.0 {
            break;
        }
        at += k.span;
        out.push(at);
    }
    out
}

// Zwischen zwei Proben wie im Shader: linear, die Drehungen (rots) normiert
fn between(a: &[T4], b: &[T4], f: f32, rots: &[usize]) -> Vec<T4> {
    a.iter().zip(b.iter()).enumerate().map(|(i, (x, y))| {
        let mut o = [0.0; 4];
        for k in 0..4 {
            o[k] = x[k] + (y[k] - x[k]) * f;
        }
        if rots.contains(&i) {
            let l = (o[0] * o[0] + o[1] * o[1] + o[2] * o[2] + o[3] * o[3]).sqrt().max(1e-12);
            o = o.map(|v| v / l);
        }
        o
    }).collect()
}

fn near(a: &[T4], b: &[T4], tol: &[T4]) -> bool {
    a.iter().zip(b.iter()).zip(tol.iter()).all(|((x, y), t)| (0..4).all(|k| (x[k] - y[k]).abs() <= t[k]))
}

// Verlauf f über 0 .. end (ms) als Proben: erst an den Umbrüchen (davor und danach, für Sprünge), dann geteilt, bis jede Mitte auf tol
// stimmt, dann ohne die überflüssigen. Texel 3 jeder Probe trägt die Zeit. None: mehr als MAX_SAMPLES
// wave: kürzeste Welle des Rauschens (ms, 0 = keins). Dazu CF_HOLD oder 0
fn table(f: &dyn Fn(f32) -> Vec<T4>, end: f32, breaks: Vec<f32>, rots: &[usize], tol: &[T4], wave: f32) -> Option<(Vec<Vec<T4>>, u32)> {
    if wave > 0.0 && end > 0.0 {
        let step = (wave * 0.25).max(MIN_STEPS[0]).max(end / (MAX_SAMPLES as f32 * 0.9));
        if step > NOISE_STEP && step > wave * 0.5 {
            return None;
        }
        let hold = step > wave * 0.5;
        let mut b = breaks;
        b.extend((0..(end / step) as usize).map(|i| i as f32 * step));
        return table_at(f, end, b, rots, tol, f32::MAX, hold).map(|t| (t, if hold { CF_HOLD } else { 0 }));
    }
    MIN_STEPS.iter().find_map(|&step| table_at(f, end, breaks.clone(), rots, tol, step, false)).map(|t| (t, 0))
}

// Kürzeste Welle des Rauschens in ms (0 = keins); decal: 107 zählt dort Wellen je Sekunde (eval.rs), sonst ms (kpeval.rs)
fn noise_wave<'a>(ctrls: impl Iterator<Item = &'a CtrlEntry>, decal: bool) -> f32 {
    let mut out = 0.0f32;
    for c in ctrls.filter(|c| matches!(c.ty, 107 | 109) && c.b[0] != 0.0) {
        let w = if c.ty == 107 && decal { 1000.0 / c.b[1].max(0.001) } else { c.b[1].max(0.001) };
        let w = w / (1u32 << (c.b[3] as i32).max(1).min(8) - 1) as f32;
        out = if out > 0.0 { out.min(w) } else { w };
    }
    out
}

fn table_at(f: &dyn Fn(f32) -> Vec<T4>, end: f32, mut breaks: Vec<f32>, rots: &[usize], tol: &[T4], min_step: f32, hold: bool)
        -> Option<Vec<Vec<T4>>> {
    let at = |t: f32, last: Option<&Vec<T4>>| -> Vec<T4> {
        let mut v = f(t);
        if let Some(l) = last {
            for &r in rots {
                // kürzester Weg: gleiches Vorzeichen wie die Probe davor
                if (0..4).map(|k| v[r][k] * l[r][k]).sum::<f32>() < 0.0 {
                    v[r] = v[r].map(|x| -x);
                }
            }
        }
        v[3][0] = t;
        v
    };
    if breaks.is_empty() || end <= 0.0 {
        return Some(vec![at(0.0, None)]);
    }
    breaks.push(0.0);
    breaks.push(end);
    let gap = if min_step == f32::MAX { 0.0 } else { 0.05 }; // Rauschen: dicht genug, ohne die Proben kurz davor
    let mut times: Vec<f32> = breaks.iter().flat_map(|&b| [b - gap, b]).filter(|t| *t >= 0.0 && *t <= end).collect();
    times.sort_by(|a, b| a.total_cmp(b));
    times.dedup();
    let mut out: Vec<Vec<T4>> = Vec::new();
    for t in times {
        let next = at(t, out.last());
        if let Some(last) = out.last().cloned() {
            // Stapel von rechts nach links: teilen, bis die Mitte (und die Viertel) auf der Geraden liegen
            let mut todo = vec![next];
            let mut left = last;
            while let Some(right) = todo.pop() {
                let (t0, t1) = (left[3][0], right[3][0]);
                let ok = t1 - t0 <= min_step || [0.25, 0.5, 0.75].iter().all(|&p| {
                    let v = at(t0 + (t1 - t0) * p, Some(&left));
                    near(&v, &between(&left, &right, p, rots), tol)
                });
                if ok {
                    out.push(right.clone());
                    left = right;
                    if out.len() > MAX_SAMPLES * 2 {
                        return None;
                    }
                } else {
                    let mid = at((t0 + t1) * 0.5, Some(&left));
                    let mut right = right;
                    for &r in rots {
                        if (0..4).map(|k| right[r][k] * mid[r][k]).sum::<f32>() < 0.0 {
                            right[r] = right[r].map(|x| -x);
                        }
                    }
                    todo.push(right);
                    todo.push(mid);
                }
            }
        } else {
            out.push(next);
        }
    }
    if hold {
        return (out.len() <= MAX_SAMPLES).then_some(out);
    }
    // Überflüssige weglassen: eine Probe, die mit allen seit der letzten behaltenen auf der Geraden zur nächsten liegt
    let mut keep: Vec<Vec<T4>> = vec![out[0].clone()];
    let mut from = 0;
    for i in 1..out.len() {
        if i + 1 < out.len() {
            let (a, b) = (&out[from], &out[i + 1]);
            let span = (b[3][0] - a[3][0]).max(1e-6);
            if (from + 1..=i).all(|j| near(&out[j], &between(a, b, (out[j][3][0] - a[3][0]) / span, rots), tol)) {
                continue;
            }
        }
        keep.push(out[i].clone());
        from = i;
    }
    // steht alles: eine Probe genügt
    if keep.len() == 2 && near(&keep[0], &keep[1], tol) {
        keep.pop();
    }
    (keep.len() <= MAX_SAMPLES).then_some(keep)
}

struct Common {
    start: f32,
    total: f32,
    repeat: f32,
    delay: f32,
    cols: f32,
    rows: f32,
    interval: f32,
    speed: [f32; 2],
}

fn uv_flags(flags: u32) -> u32 {
    [(EL_ENDLESS, CF_ENDLESS), (EL_NO_FADE, CF_NO_FADE), (EL_TILE, CF_TILE), (EL_U_REV, CF_U_REV), (EL_V_REV, CF_V_REV),
        (EL_UV_EXCHG, CF_UV_EXCHG)].iter().filter(|(e, _)| flags & e != 0).map(|(_, c)| c).sum()
}

fn head(kind: f32, flags: u32, samples: &[Vec<T4>], c: &Common, form: T4, form2: T4) -> Vec<T4> {
    let mut o = vec![
        [kind, samples.len() as f32, samples[0].len() as f32, flags as f32],
        [c.start, c.total, c.repeat, c.delay],
        [c.cols.max(1.0), c.rows.max(1.0), c.interval.max(1.0), 0.0],
        [c.speed[0], c.speed[1], 0.0, 0.0],
        form,
        form2,
    ];
    for s in samples {
        o.extend_from_slice(s);
    }
    o
}

// So lange braucht ein Element Proben: need = längste Zeit einer Kopie, höchstens bis zu seinem Ende
// (EL_ENDLESS: weiter, dort ist das Ende meist der Beginn)
pub fn span_of(start: f32, total: f32, flags: u32, need: f32) -> f32 {
    let rest = (need - start).max(0.0);
    if total > 0.0 && flags & EL_ENDLESS == 0 { rest.min((total - start).max(0.0)) } else { rest }
}

// Gitter 210; points = Versatz seiner Punkte in der Programm-Textur (gpu.rs grid_block)
pub fn grid_block(g: &Grid, points: i32, need: f32) -> Result<Flat, &'static str> {
    if g.gflags & (GR_SCREEN | GR_ROT_FROM_VIEW) != 0 {
        return Err("Gitter zur Kamera");
    }
    if g.bind.is_some() {
        return Err("BindEle");
    }
    if !g.key_times.is_empty() {
        return Err("Gitter mit Animation");
    }
    if g.keypoints.is_empty() || !crate::grid::on_gpu(g) {
        return Err("Gitter ohne Punkte");
    }
    let (c, r) = crate::gpu::grid_sphere(g);
    let size = c.length() + r;
    let aff = g.gflags & GR_AFF_BY_SCL != 0;
    let f = |t: f32| -> Vec<T4> {
        let st = kpeval::evaluate(&g.keypoints, t as f64);
        let s = if aff { st.scale as f32 } else { 1.0 };
        let half = st.rad as f32 * 0.5;
        vec![
            [st.pos[0] as f32 * s, st.pos[1] as f32 * s, st.pos[2] as f32 * s, s],
            qmul(st.dir.map(|v| v as f32), [0.0, 0.0, half.sin(), half.cos()]),
            st.color.map(|v| v as f32),
            [0.0; 4],
        ]
    };
    let tol = [[TOL_SIZE * size.max(0.1), TOL_SIZE * size.max(0.1), TOL_SIZE * size.max(0.1), TOL_SIZE], [TOL_ROT; 4], [TOL_COLOR; 4],
        [f32::MAX; 4]];
    let wave = noise_wave(g.keypoints.iter().flat_map(|k| k.ctrls.iter()), false);
    let (samples, hold) = table(&f, span_of(g.start, g.total, g.flags, need), moving(&g.keypoints), &[1], &tol, wave).ok_or("zu viele Proben")?;
    let reach = samples.iter().map(|s| length([s[0][0], s[0][1], s[0][2]]) + size * s[0][3].abs()).fold(0.0, f32::max);
    let flags = hold | uv_flags(g.flags) | if g.has(EL_WARP) { CF_HALF } else { 0 };
    let c = Common { start: g.start, total: g.total, repeat: g.repeat, delay: g.delay, cols: g.tex_col, rows: g.tex_row,
        interval: g.tex_interval, speed: [g.speed1, g.speed2] };
    Ok(Flat { data: head(KIND_GRID, flags, &samples, &c, [g.w as f32, g.h as f32, points as f32, 0.0], [0.0; 4]),
        quads: crate::grid::max_quads(g), reach })
}

// Umbrüche einer Keypoint-Folge; leer = nichts ändert sich
fn moving(kps: &[KeyPoint]) -> Vec<f32> {
    if kps.len() == 1 && kps[0].ctrls.is_empty() { Vec::new() } else { keypoint_breaks(kps) }
}

// Ring 140 / Paraboloid 190 (ring.rs ring_state)
pub fn ring_block(r: &Ring, need: f32) -> Result<Flat, &'static str> {
    if r.bind.is_some() {
        return Err("BindEle");
    }
    if r.keypoints.is_empty() {
        return Err("Ring ohne Keypoint");
    }
    let shell = crate::ring::shell(r);
    let (r_bot, r_top, y_bot, y_top) = crate::ring::form(r);
    let size = if shell { (r.radius * r.height).max(0.0).sqrt().hypot(r.height) } else {
        r_bot.abs().max(r_top.abs()).hypot(y_bot.abs().max(y_top.abs()))
    };
    let f = |t: f32| -> Vec<T4> {
        let st = kpeval::evaluate(&r.keypoints, t as f64);
        let (s, c) = (st.rad as f32 * 0.5).sin_cos();
        vec![
            [st.pos[0] as f32, st.pos[1] as f32, st.pos[2] as f32, st.scale as f32],
            qmul(st.dir.map(|v| v as f32), if shell { [0.0, 0.0, s, c] } else { [0.0, s, 0.0, c] }),
            st.color.map(|v| v as f32),
            [0.0; 4],
        ]
    };
    let e = TOL_SIZE * size.max(0.1);
    let wave = noise_wave(r.keypoints.iter().flat_map(|k| k.ctrls.iter()), false);
    let (samples, hold) = table(&f, span_of(r.start, r.total, r.flags, need), moving(&r.keypoints), &[1], &[[e, e, e, TOL_SIZE], [TOL_ROT; 4],
        [TOL_COLOR; 4], [f32::MAX; 4]], wave).ok_or("zu viele Proben")?;
    let reach = samples.iter().map(|s| length([s[0][0], s[0][1], s[0][2]]) + size * s[0][3].abs().max(1.0)).fold(0.0, f32::max);
    let c = Common { start: r.start, total: r.total, repeat: r.repeat, delay: r.delay, cols: r.tex_col, rows: r.tex_row,
        interval: r.tex_interval, speed: [r.speed1, r.speed2] };
    let (form, form2) = if shell {
        ([r.radius, r.height, crate::ring::shell_rings(r) as f32, PARABOLOID_SEGS as f32], [0.0, 0.0, 0.0, 1.0])
    } else {
        let on = |b: u32| if r.rflags & b != 0 { 1.0 } else { 0.0 };
        ([r_bot, r_top, y_bot, y_top], [crate::ring::segments(r) as f32, on(RI_NO_RAD_SCALE), on(RI_NO_HEI_SCALE), 0.0])
    };
    // Ring: Bildfolge und Kacheln, sonst keine Schalter der Bildkoordinaten
    Ok(Flat { data: head(KIND_RING, hold | uv_flags(r.flags & (EL_ENDLESS | EL_NO_FADE | EL_TILE)), &samples, &c, form, form2),
        quads: crate::ring::max_quads(r), reach })
}

// Decal 100 / 101 / 102 (eval.rs decal_state)
pub fn decal_block(d: &Decal, need: f32) -> Result<Flat, &'static str> {
    if d.bind.is_some() {
        return Err("BindEle");
    }
    let view = d.has(EL_ROT_FROM_VIEW);
    let surface = d.has(EL_SURFACE);
    if view && surface {
        return Err("Decal auf dem Boden mit RotFromView");
    }
    let board = d.kind == 101 && !view && !surface;
    let (w, h) = (if d.has(EL_HAS_W) { d.width * 2.0 } else { 0.0 }, if d.has(EL_HAS_H) { d.height * 2.0 } else { 0.0 });
    // Ort und Drehung der Fläche getrennt von der Bewegung nötig (RotFromView richtet sich nach dem Ort ohne sie)
    let moved = view && (d.orbits.iter().any(|o| o.ty == 102) || d.ctrls.iter().any(|c| matches!(c.ty, 100 | 104)));
    let f = |t: f32| -> Vec<T4> {
        let st = eval::decal_state(d, t);
        let mut orbit = [0.0, 0.0, 0.0, 1.0];
        for (axis, c, s) in &st.orbit_rot {
            let half = s.atan2(*c) * 0.5;
            orbit = qmul([axis[0] * half.sin(), axis[1] * half.sin(), axis[2] * half.sin(), half.cos()], orbit);
        }
        let q0 = st.rot;
        let mut rad = st.rot_z;
        if surface && d.has(EL_SURFACE_PARENT_DIR) {
            let z = eval::qrot_pub(q0, [0.0, 0.0, 1.0]);
            if (z[0] * z[0] + z[2] * z[2]).sqrt() > 0.0001 {
                rad += z[0].atan2(z[2]);
            }
        }
        let q = if view { q0 } else if surface { orbit } else { qmul(orbit, q0) };
        let l = (q[0] * q[0] + q[1] * q[1] + q[2] * q[2] + q[3] * q[3]).sqrt().max(1e-12);
        let at = |k: usize| st.target[k] + st.offset[k] + d.shift[k];
        let mut v = vec![
            [at(0), at(1), at(2), rad],
            q.map(|x| x / l),
            st.color,
            [0.0, w * d.kp0_scale * st.scale[0], h * d.kp0_scale * st.scale[1], 0.0],
        ];
        if moved {
            v.push([st.offset[0], st.offset[1], st.offset[2], 0.0]);
            v.push(qmul([-q0[0], -q0[1], -q0[2], q0[3]], qmul(orbit, q0)));
        }
        v
    };
    let mut breaks = Vec::new();
    for c in &d.ctrls {
        ctrl_breaks(&mut breaks, c, c.base * 1000.0);
        if c.dur >= 0.0 {
            breaks.push((c.base + c.dur) * 1000.0);
        }
    }
    for o in &d.orbits {
        breaks.push((o.base + o.start) * 1000.0);
        for e in [o.end, o.dur] {
            if e >= 0.0 {
                breaks.push((o.base + e) * 1000.0);
            }
        }
    }
    breaks.extend(moving(&d.path));
    let size = (w.hypot(h) * d.kp0_scale.abs()).max(0.05);
    let e = TOL_SIZE * size;
    let mut tol = vec![[e, e, e, TOL_ROT], [TOL_ROT; 4], [TOL_COLOR; 4], [f32::MAX, e, e, f32::MAX]];
    let mut rots = vec![1];
    if moved {
        tol.extend([[e; 4], [TOL_ROT; 4]]);
        rots.push(5);
    }
    let wave = noise_wave(d.ctrls.iter(), true).max(noise_wave(d.path.iter().flat_map(|k| k.ctrls.iter()), false));
    let (samples, hold) = table(&f, span_of(d.start, d.total, d.flags, need), breaks, &rots, &tol, wave).ok_or("zu viele Proben")?;
    let org = [if view || board { 1.0 - d.org1 } else { d.org1 }, 1.0 - d.org2];
    let far = org[0].abs().max((1.0 - org[0]).abs()).hypot(org[1].abs().max((1.0 - org[1]).abs()));
    let reach = samples.iter().map(|s| length([s[0][0], s[0][1], s[0][2]]) + s[3][1].abs().max(s[3][2].abs()) * far).fold(0.0, f32::max);
    let mut flags = hold | uv_flags(d.flags);
    for (on, bit) in [(view, CF_VIEW), (board, CF_BOARD), (surface, CF_SURFACE), (d.kind == 102, CF_CROSS),
        (d.has(EL_WARP) && d.kind != 101, CF_HALF), (d.has(EL_WARP) && d.kind == 101, CF_SCREEN)] {
        if on {
            flags |= bit;
        }
    }
    let c = Common { start: d.start, total: d.total, repeat: d.repeat, delay: d.delay, cols: d.tex_col, rows: d.tex_row,
        interval: d.tex_interval, speed: [d.speed1, d.speed2] };
    Ok(Flat { data: head(KIND_DECAL, flags, &samples, &c, [org[0], org[1], 0.0, 0.0], [0.0; 4]), quads: if d.kind == 102 { 2 } else { 1 }, reach })
}

// Kugel der Kopien in der Welt: Hülle erweitern
pub fn grow(lo: &mut [f32; 3], hi: &mut [f32; 3], o: Vector3, r: f32) {
    for (k, v) in [o.x, o.y, o.z].into_iter().enumerate() {
        lo[k] = lo[k].min(v - r);
        hi[k] = hi[k].max(v + r);
    }
}
