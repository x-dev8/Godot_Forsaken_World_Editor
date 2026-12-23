// Ring 140 (G8a, A3DGFXRing) auf der CPU wie der Shader der Knoten-GFX (GFX/create_id_140.gd _gen_vertex_body, Zeit und
// Bildfolge wie dort, Keypoint-Zustand wie gfx_keypoint_shader.gd über kpeval.rs):
//   unterer Radius = Radius + Height/2 * tan(Pitch), oberer = Radius - Height/2 * tan(Pitch) (tan auf ±Radius / (Height/2)
//   begrenzt, siehe tan_limited), Y von -Height/2 bis +Height/2 (OrgAtCenter) bzw. 0 bis Height; Welt = Scale(RadScale, HeiScale, RadScale),
//   gedreht um Keypoint-Richtung * Rad_2D um Y, plus Keypoint-Position. Textur: U einmal um den Ring, V oben 0 / unten 1.
// Paraboloid 190 (S3i, RI_PARABOLOID, wie create_id_190.gd): n Ringe zu 24 Feldern, Ring i bei z = i * Höhe / n mit Radius
// sqrt(Coeff * z), Rad_2D um Z; Textur radial von oben (Mitte = Bildmitte).
// Je Segment ein Viereck im Raum der GFX; die Diagonale wie im Netz der Knoten (unten i+1 - oben i), damit die Textur auf
// den Trapezen eines Kegels genauso verzerrt.

use crate::eval::Quad;
use crate::kpeval;
use crate::program::{Ring, EL_ENDLESS, EL_TILE, PARABOLOID_SEGS, RI_NO_HEI_SCALE, RI_NO_RAD_SCALE, RI_ORG_CENTER, RI_PARABOLOID};

pub const DEFAULT_SECTS: u32 = 36; // _default_sects in A3DGFXRing.cpp

// tan(Pitch) begrenzt wie A3DGFXRing.cpp: die Grenze ist negativ, wenn nur Radius oder nur Height negativ ist (f32::clamp bräche
// da ab), und bei Height 0 unendlich
fn tan_limited(tan: f32, limit: f32) -> f32 {
    if tan > limit {
        limit
    } else if tan < -limit {
        -limit
    } else {
        tan
    }
}

// Zustand eines Rings zu einer Zeit: alles, was für jedes Viereck gleich ist (Prozessor: ring_quads, Grafikkarte: gpu.rs
// ring_row und ring_vertex in fw_gfx.gd)
pub struct RingState {
    pub t_el: f32,       // ms seit StartTime
    pub color: [f32; 4], // Farbe des Keypoints (ohne Alpha der GFX und Tönung)
    pub rot: [f64; 4],
    pub pos: [f64; 3],
    pub scale: f32,      // Scale des Keypoints
    // Kegel: Radius unten / oben, Höhe unten / oben, schon mal RadScale / HeiScale
    pub r_bot: f32,
    pub r_top: f32,
    pub y_bot: f32,
    pub y_top: f32,
    pub uv: [f32; 4],    // Bildkoordinaten (u * x + y, v * z + w): Bildfolge ab StartTime bzw. Kacheln mit Verschieben
}

pub fn segments(r: &Ring) -> u32 {
    if r.sects == 0 { DEFAULT_SECTS } else { r.sects }
}

// Paraboloid 190 (S3i)
pub fn shell(r: &Ring) -> bool {
    r.rflags & RI_PARABOLOID != 0
}

// Ringe eines Paraboloids zu PARABOLOID_SEGS Feldern
pub fn shell_rings(r: &Ring) -> u32 {
    (segments(r) / PARABOLOID_SEGS).max(1)
}

// Vierecke eines Rings
pub fn max_quads(r: &Ring) -> usize {
    (if shell(r) { shell_rings(r) * PARABOLOID_SEGS } else { segments(r) }) as usize
}

// Form eines Kegels ohne Scale: Radius unten / oben, Höhe unten / oben
pub fn form(r: &Ring) -> (f32, f32, f32, f32) {
    let half_h = 0.5 * r.height;
    let d_radius = half_h * tan_limited(r.pitch.tan(), r.radius / half_h);
    let (y_top, y_bot) = if r.rflags & RI_ORG_CENTER != 0 { (half_h, -half_h) } else { (r.height, 0.0) };
    (r.radius + d_radius, r.radius - d_radius, y_bot, y_top)
}

pub fn ring_state(r: &Ring, active: f32, global_loop: f32) -> Option<RingState> {
    if r.keypoints.is_empty() {
        return None;
    }
    let (start, total) = (r.start as f64, r.total as f64);
    let cur = kpeval::element_time(active as f64, global_loop as f64, start, total, r.repeat as f64, r.delay as f64);
    if !(r.has(EL_ENDLESS) || (cur >= start && cur <= total)) {
        return None;
    }
    let span = (cur - start).max(0.0);
    let mut st = kpeval::evaluate(&r.keypoints, span);
    if !crate::bind::apply(r.bind.as_deref(), &mut st, active as f64, global_loop as f64) {
        return None; // BindEle: Ziel nicht aktiv
    }

    // Form
    let (r_bot, r_top, y_bot, y_top) = form(r);
    let k_scale = st.scale as f32;
    let rs = if r.rflags & RI_NO_RAD_SCALE != 0 { 1.0 } else { k_scale };
    let hs = if r.rflags & RI_NO_HEI_SCALE != 0 { 1.0 } else { k_scale };
    // Drehung: Keypoint-Richtung * (Rad_2D um Y, Paraboloid um Z)
    let (sr, cr) = (st.rad * 0.5).sin_cos();
    let qy = if shell(r) { [0.0, 0.0, sr, cr] } else { [0.0, sr, 0.0, cr] };
    let d = st.dir;
    let rot = [
        d[3] * qy[0] + d[0] * qy[3] + d[1] * qy[2] - d[2] * qy[1],
        d[3] * qy[1] + d[1] * qy[3] + d[2] * qy[0] - d[0] * qy[2],
        d[3] * qy[2] + d[2] * qy[3] + d[0] * qy[1] - d[1] * qy[0],
        d[3] * qy[3] - d[0] * qy[0] - d[1] * qy[1] - d[2] * qy[2],
    ];

    // Bildkoordinaten
    let cols = r.tex_col.max(1.0);
    let rows = r.tex_row.max(1.0);
    let el_ms = span as f32;
    let uv = if r.has(EL_TILE) {
        [cols, el_ms / 1000.0 * r.speed1, rows, el_ms / 1000.0 * r.speed2]
    } else {
        let frame = ((el_ms / r.tex_interval.max(1.0)).floor()) % (cols * rows);
        [1.0 / cols, (frame % cols) / cols, 1.0 / rows, (frame / cols).floor() / rows]
    };
    Some(RingState {
        t_el: el_ms,
        color: st.color.map(|c| c as f32),
        rot,
        pos: st.pos,
        scale: k_scale,
        r_bot: r_bot * rs,
        r_top: r_top * rs,
        y_bot: y_bot * hs,
        y_top: y_top * hs,
        uv,
    })
}

// Vierecke des Rings zur GFX-Zeit active (ms); out bekommt jedes Viereck (Raum der GFX, Farbe schon mal gfx_alpha und tint -
// der Farbe des Partikels, an dem der Ring als Kopie hängt, sonst weiß)
pub fn ring_quads(r: &Ring, active: f32, global_loop: f32, gfx_alpha: f32, tint: [f32; 3], q: &mut Quad,
                  out: &mut dyn FnMut(&Quad)) {
    q.warp_tl = false; // das Viereck teilt sich der Manager mit den Decals (eval.rs Quad.warp_tl)
    let Some(st) = ring_state(r, active, global_loop) else {
        return;
    };
    q.t_el = st.t_el; // S3f: Elementzeit (Pixel-Shader)
    let rot = st.rot;
    let k_scale = st.scale;
    let place = |radius: f32, y: f32, ang: f32| -> [f32; 3] {
        let w = kpeval::qrot(rot, [(radius * ang.cos()) as f64, y as f64, (radius * ang.sin()) as f64]);
        [(w[0] + st.pos[0]) as f32, (w[1] + st.pos[1]) as f32, (w[2] + st.pos[2]) as f32]
    };
    let uv_of = |u: f32, v: f32| -> [f32; 2] { [u * st.uv[0] + st.uv[1], v * st.uv[2] + st.uv[3]] };

    let sects = segments(r);
    q.visible = true;
    q.corners = 4;
    q.color = [st.color[0] * tint[0], st.color[1] * tint[1], st.color[2] * tint[2], st.color[3] * gfx_alpha];
    if shell(r) {
        let n = shell_rings(r);
        let ang = |j: u32| std::f32::consts::TAU / PARABOLOID_SEGS as f32 * (j % PARABOLOID_SEGS) as f32;
        // (Ecke im Raum der GFX, Bildkoordinate); verschiedene Vorzeichen von Coeff und Höhe: Radius 0 (wie die Knoten)
        let at = |i: u32, j: u32| -> ([f32; 3], [f32; 2]) {
            let part = i as f32 / n as f32;
            let z = r.height * part;
            let rad = (r.radius * z).max(0.0).sqrt();
            let (s, c) = ang(j).sin_cos();
            let w = kpeval::qrot(rot, [(rad * c * k_scale) as f64, (rad * s * k_scale) as f64, (z * k_scale) as f64]);
            ([(w[0] + st.pos[0]) as f32, (w[1] + st.pos[1]) as f32, (w[2] + st.pos[2]) as f32],
                uv_of(0.5 + 0.5 * part * c, 0.5 - 0.5 * part * s))
        };
        for i in 0..n {
            for j in 0..PARABOLOID_SEGS {
                // Diagonale außen j - innen j + 1 wie im Netz der Knoten
                for (k, (a, b)) in [(i + 1, j), (i + 1, j + 1), (i, j + 1), (i, j)].iter().enumerate() {
                    let (p, uv) = at(*a, *b);
                    q.pos[k] = p;
                    q.uv[k] = uv;
                }
                out(q);
            }
        }
        return;
    }
    for i in 0..sects {
        let u0 = i as f32 / sects as f32;
        let u1 = (i + 1) as f32 / sects as f32;
        let a0 = u0 * std::f32::consts::TAU;
        let a1 = u1 * std::f32::consts::TAU;
        // Ecken: unten i+1, oben i+1, oben i, unten i -> Dreiecke (0, 1, 2), (0, 2, 3) mit der Diagonale unten i+1 - oben i
        q.pos[0] = place(st.r_bot, st.y_bot, a1);
        q.pos[1] = place(st.r_top, st.y_top, a1);
        q.pos[2] = place(st.r_top, st.y_top, a0);
        q.pos[3] = place(st.r_bot, st.y_bot, a0);
        q.uv[0] = uv_of(u1, 1.0);
        q.uv[1] = uv_of(u1, 0.0);
        q.uv[2] = uv_of(u0, 0.0);
        q.uv[3] = uv_of(u0, 1.0);
        out(q);
    }
}
