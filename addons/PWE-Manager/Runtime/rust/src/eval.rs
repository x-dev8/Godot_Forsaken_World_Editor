// Auswertung eines Decals (100 / 101 / 102) zu einer GFX-Zeit: Ecken, Bildkoordinaten und Farbe auf der CPU, wie der
// dynamische Vertex-Puffer des Originals. Die Rechnung ist die des Universal-Shaders der Knoten-Decals
// (gfx_universal_decal.gd GLSL_VERTEX / _fragment, BILLBOARD_Z / BILLBOARD_NORMAL) in derselben Reihenfolge und in f32 wie
// auf der Grafikkarte - nur je Element einmal statt je Ecke und Bild auf der GPU.

use crate::program::*;

pub type V3 = [f32; 3];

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
// v + 2 * cross(q.xyz, cross(q.xyz, v) + q.w * v)
#[inline]
fn qrot(q: [f32; 4], v: V3) -> V3 {
    let qv = [q[0], q[1], q[2]];
    add(v, mul(cross(qv, add(cross(qv, v), mul(v, q[3]))), 2.0))
}
pub fn qrot_pub(q: [f32; 4], v: V3) -> V3 {
    qrot(q, v)
}
// GLSL mod
#[inline]
fn gmod(x: f32, y: f32) -> f32 {
    x - y * (x / y).floor()
}
#[inline]
fn fract(x: f32) -> f32 {
    x - x.floor()
}

fn hash12(p: f32) -> f32 {
    fract((p * 12.9898).sin() * 43758.5453)
}
fn noise1d(p: f32) -> f32 {
    let i = p.floor();
    let f = fract(p);
    let s = f * f * (3.0 - 2.0 * f);
    hash12(i) * (1.0 - s) + hash12(i + 1.0) * s
}
fn fbm1d(mut x: f32, octaves: i32, persistence: f32) -> f32 {
    let mut v = 0.0;
    let mut a = 0.5;
    for i in 0..8 {
        if i >= octaves {
            break;
        }
        v += a * noise1d(x);
        x *= 2.0;
        a *= persistence;
    }
    v
}

fn mix4(a: [f32; 4], b: [f32; 4], t: f32) -> [f32; 4] {
    [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t]
}

// decal_stage: Count Stufen (108 Farbe / 111 Scale), danach der letzte Zielwert
fn decal_stage(c: &CtrlEntry, t_ms: f32) -> [f32; 4] {
    let count = c.b[1] as i32;
    let mut v_out = c.stages[0];
    let mut cur = 0.0f32;
    for k in 1..=5i32 {
        if count >= k && (k == 1 || t_ms > cur - 0.0001) {
            let ts = (if k < 5 { c.a[(k - 1) as usize] } else { c.b[0] }).max(0.0001);
            if t_ms <= cur + ts {
                v_out = mix4(c.stages[(k - 1) as usize], c.stages[k as usize], (t_ms - cur) / ts);
            }
            cur += ts;
        }
    }
    if t_ms > cur {
        v_out = c.stages[count.clamp(0, 5) as usize];
    }
    v_out
}

// Zeit des Elements (v_current_time) zur GFX-Zeit active (ms)
pub fn element_time(d: &Decal, active: f32, global_loop: f32) -> f32 {
    elem_time(d.start, d.total, d.repeat, d.delay, active, global_loop)
}

// dasselbe mit den Werten eines Elements (auch Partikel, gfx_keypoint_eval.gd element_time)
pub fn elem_time(start: f32, total: f32, repeat: f32, delay: f32, active: f32, global_loop: f32) -> f32 {
    let loop_active = (total - start).max(0.001);
    let loop_full = loop_active + delay.max(0.0);
    if total <= 0.0 {
        return active;
    }
    let mut t_global = active;
    if repeat >= 0.0 {
        t_global = gmod(active, global_loop.max(0.001));
    }
    let since = t_global - start;
    if since < 0.0 {
        return t_global;
    }
    let current_loop = (since / loop_full).floor();
    if repeat >= 0.0 && current_loop >= repeat {
        t_global
    } else {
        start + gmod(since, loop_full)
    }
}

pub fn fbm1d_pub(x: f32, octaves: i32, persistence: f32) -> f32 {
    fbm1d(x, octaves, persistence)
}

#[derive(Clone)] // Kopien nur in den Tests
pub struct Quad {
    pub visible: bool,
    pub pos: [V3; 8], // 0..4 Fläche, 4..8 zweite Fläche des Kreuzes (102)
    pub uv: [[f32; 2]; 4],
    pub color: [f32; 4],
    pub corners: usize, // 4 oder 8
    pub per_corner: bool,       // Bänder 110: Farbe je Ecke (ccol) statt color
    pub ccol: [[f32; 4]; 4],
    pub t_el: f32, // S3f: Elementzeit in ms seit StartTime (Pixel-Shader der .sdr, UV2.y) wie v_current_time - LocalStartTime
    // Bildschirm-Warp (A3DTLWARPVERTEX: Decal 101, Partikel ohne 3DParticle): UV2 = wuv statt (Helligkeit, Elementzeit) - die
    // Fläche von 0 nach 1 (x entlang der Breite, y entlang der Höhe); der Warp-Shader liest daraus ihre Größe auf dem Bild
    // (gfx_parser.gd warp_fragment)
    pub warp_tl: bool,
    pub wuv: [[f32; 2]; 4],
}

const CORNER_UV: [[f32; 2]; 4] = [[0.0, 0.0], [1.0, 0.0], [1.0, 1.0], [0.0, 1.0]];

// Zustand eines Decals aus seinen Keypoints, unabhängig von Kamera und BindEle (evaluate; als Tabelle für die Kopien an
// Partikeln: copies.rs)
pub struct DecalState {
    pub color: [f32; 4],
    pub target: V3,          // Mittelpunkt samt Bahnen ...
    pub offset: V3,          // ... und Bewegung (RotFromView richtet sich nach dem Mittelpunkt ohne sie)
    pub rot: [f32; 4],       // Richtung des Keypoints
    pub orbit_rot: Vec<(V3, f32, f32)>, // Drehungen der Fläche durch Bahnen 102: (Achse, cos, sin)
    pub rot_z: f32,
    pub scale: [f32; 2],     // Breite / Höhe (CtrlMethods, ohne die Scale von Keypoint 0)
}

// span = ms seit StartTime
pub fn decal_state(d: &Decal, span: f32) -> DecalState {
    let mut color = d.kp0_color;

    // --- CtrlMethods (Transform-Zeit = Element-Zeit) ---
    let mut offset: V3 = [0.0; 3];
    let mut rot_z = 0.0f32;
    let mut scale_off = [0.0f32; 2];
    let t_elem = (span * 0.001).max(0.0);
    let no1 = d.has(EL_NO_SCALE_1);
    let no2 = d.has(EL_NO_SCALE_2);
    let clamp_color = |c: &mut [f32; 4]| {
        for k in 0..3 {
            c[k] = c[k].max(0.0);
        }
        c[3] = c[3].clamp(0.0, 1.0);
    };
    for c in &d.ctrls {
        let kp_time = (t_elem - c.base).max(0.0);
        let mut t_run = (kp_time - c.start).max(0.0);
        let mut duration = 0.0f32;
        if c.end != -1.0 {
            duration = (c.end - c.start).max(0.0001);
            t_run = t_run.min(duration);
        } else if c.dur != -1.0 {
            duration = (c.dur - c.start).max(0.0001);
            t_run = t_run.min(duration);
        }
        let _ = duration;
        let dist = c.vel * t_run + 0.5 * c.acc * t_run * t_run;
        match c.ty {
            100 => {
                let a = [c.a[0], c.a[1], c.a[2]];
                let dir = if length(a) > 0.0001 { normalize(a) } else { [0.0; 3] };
                if !c.blocked {
                    offset = add(offset, mul(dir, dist));
                }
            }
            101 => rot_z += dist,
            104 => {
                let diff = sub(d.kp0_pos, [c.a[0], c.a[1], c.a[2]]);
                let dir = if length(diff) > 0.0001 { normalize(diff) } else { [0.0; 3] };
                if !c.blocked {
                    offset = add(offset, mul(dir, dist));
                }
            }
            105 => {
                let delta = [c.a[0], c.a[1], c.a[3], c.a[2]]; // vec4(A.r, A.g, A.a, A.b) wie der Shader
                for k in 0..4 {
                    color[k] += delta[k] * t_run;
                }
                clamp_color(&mut color);
            }
            106 => {
                let ds = (c.a[0] * t_run).max(c.a[1] - 1.0).min(c.a[2] - 1.0);
                if !no1 {
                    scale_off[0] += ds;
                }
                if !no2 {
                    scale_off[1] += ds;
                }
            }
            107 => {
                let n = fbm1d(t_run * c.b[1].max(0.001), c.b[3] as i32, c.b[2]);
                let flicker = (1.0 + (n - 0.5) * (c.b[0] * 0.001) * 2.0).max(0.0);
                color = [c.a[0] * flicker, c.a[1] * flicker, c.a[2] * flicker, c.a[3] * flicker];
                clamp_color(&mut color);
            }
            108 => {
                color = decal_stage(c, t_run * 1000.0);
                clamp_color(&mut color);
            }
            109 => {
                let ds = fbm1d((t_run * 1000.0) / c.b[1].max(0.001), c.b[3] as i32, c.b[2]) * c.b[0];
                if !no1 {
                    scale_off[0] += ds;
                }
                if !no2 {
                    scale_off[1] += ds;
                }
            }
            111 => {
                let ds = decal_stage(c, t_run * 1000.0)[0] - 1.0;
                if !no1 {
                    scale_off[0] += ds;
                }
                if !no2 {
                    scale_off[1] += ds;
                }
            }
            _ => {}
        }
    }

    // --- Bahnen 102 / 103: Mittelpunkt um den Drehpunkt, 102 dreht die Fläche mit ---
    let mut target = d.kp0_pos;
    let rot_from_view = d.has(EL_ROT_FROM_VIEW);
    let mut orbit_rot: Vec<(V3, f32, f32)> = Vec::new(); // (Achse, cos, sin) für die Fläche
    for o in &d.orbits {
        let kp_time = (t_elem - o.base).max(0.0);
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
            let vc = sub(target, o.pos);
            target = add(add(add(mul(vc, c), mul(cross(k, vc), s)), mul(k, dot(k, vc) * (1.0 - c))), o.pos);
            if o.ty == 102 {
                let mut va = o.axis;
                if rot_from_view {
                    va[1] = 0.0;
                }
                if length(va) > 0.0001 {
                    orbit_rot.push((normalize(va), c, s));
                }
            }
        }
    }

    // Pfad 110 (S3g): Ort und Richtung aus den Keypoints wie das Original (kpeval.rs, Position absolut auf der Kurve) statt
    // Keypoint 0 mit Bewegungen und Bahnen; Farbe, Größe und Drehung bleiben oben
    let mut q0 = d.kp0_dir;
    if !d.path.is_empty() {
        let st = crate::kpeval::evaluate(&d.path, span.max(0.0) as f64);
        target = st.pos.map(|v| v as f32);
        offset = [0.0; 3];
        orbit_rot.clear();
        q0 = st.dir.map(|v| v as f32);
    }
    DecalState { color, target, offset, rot: q0, orbit_rot, rot_z, scale: [(1.0 + scale_off[0]).max(0.0), (1.0 + scale_off[1]).max(0.0)] }
}

// cam: Kamera im Raum der GFX (inverse(MODEL_MATRIX) * Kamera)
pub fn evaluate(d: &Decal, active: f32, global_loop: f32, cam: V3, out: &mut Quad) {
    let cam = sub(cam, d.shift); // Kamera im Raum der (versetzten) Fläche
    let cur = element_time(d, active, global_loop);
    out.corners = if d.kind == 102 { 8 } else { 4 };
    out.visible = d.has(EL_ENDLESS) || (cur >= d.start && cur <= d.total);
    if !out.visible {
        return;
    }
    out.t_el = (cur - d.start).max(0.0);
    // BindEle (bind.rs): Ort und Richtung vom Ziel, aus solange es nicht aktiv ist
    let bound = match d.bind.as_deref() {
        Some(t) => match crate::bind::pose(t, active as f64, global_loop as f64, false) {
            Some(b) => Some(b),
            None => {
                out.visible = false;
                return;
            }
        },
        None => None,
    };
    let DecalState { color, mut target, mut offset, rot: mut q0, mut orbit_rot, rot_z, scale: [sx, sy] } = decal_state(d, cur - d.start);
    let rot_from_view = d.has(EL_ROT_FROM_VIEW);
    out.color = color;
    // Warp wie das Original (A3DDecalEx::DrawToBuffer): 3D-Decals 100 / 102 mit Alpha * 0,5, das Decal 101 auf dem Bildschirm
    // (Stärke aus seiner Größe auf dem Bild, Ecken der Fläche in UV2)
    out.warp_tl = d.has(EL_WARP) && d.kind == 101;
    out.wuv = CORNER_UV;
    if d.has(EL_WARP) && d.kind != 101 {
        out.color[3] *= 0.5;
    }

    // BindEle: Ort und Richtung des Ziels ersetzen die eigenen samt Bewegung und Bahnen (GetCurKeyPoint)
    if let Some(b) = bound {
        target = b.pos;
        offset = [0.0; 3];
        orbit_rot.clear();
        q0 = b.rot;
    }
    // Ausrichtung des Billboards (hängt nur vom Mittelpunkt ab, für alle Ecken gleich)
    let z_board = if rot_from_view {
        let look = sub(cam, target);
        let new_z = qrot(q0, [0.0, 0.0, 1.0]);
        let new_y = qrot(q0, [0.0, 1.0, 0.0]);
        let new_x = qrot(q0, [1.0, 0.0, 0.0]);
        let ty = sub(look, mul(new_z, dot(look, new_z)));
        if length(ty) > 0.001 {
            let ty = normalize(ty);
            let tx = normalize(cross(ty, new_z));
            Some((new_x, new_y, new_z, tx, ty))
        } else {
            None
        }
    } else {
        None
    };
    // MatchSurface: kein Kamera-Billboard (gfx_universal_decal.gd BILLBOARD_NORMAL)
    let surface = d.has(EL_SURFACE);
    let normal_board = if d.kind == 101 && !rot_from_view && !surface {
        let look = sub(cam, add(target, offset));
        if length(look) > 0.001 {
            let look = normalize(look);
            let mut up = [0.0, 1.0, 0.0];
            if dot(look, up).abs() > 0.999 {
                up = [1.0, 0.0, 0.0];
            }
            let right = normalize(cross(up, look));
            let up = normalize(cross(look, right));
            Some((right, up, look))
        } else {
            None
        }
    } else {
        None
    };

    let scale = d.kp0_scale;
    let (rs, rc) = rot_z.sin_cos();
    let rotate = !surface && rot_z.abs() > 0.0001;
    // MatchSurface (gfx_universal_decal.gd SURFACE): Breite nach rechts, Höhe nach vorn auf dem Boden, um Rad_2D (CtrlType 101)
    // gedreht; SurfaceUseParentDir dazu die waagrechte Richtung des Keypoints
    let (ss, sc) = if surface {
        let mut a = rot_z;
        if d.has(EL_SURFACE_PARENT_DIR) {
            let fz = qrot(q0, [0.0, 0.0, 1.0]);
            if (fz[0] * fz[0] + fz[2] * fz[2]).sqrt() > 0.0001 {
                a += fz[0].atan2(fz[2]);
            }
        }
        a.sin_cos()
    } else {
        (0.0, 1.0)
    };
    // Anker in x (OrgPt): nach der Keypoint-Richtung bzw. auf dem Boden wie das Original (A3DDecalEx::Fill_Verts_3D: -OrgPt * 2B
    // bis (1 - OrgPt) * 2B, z.B. die nach innen wachsenden Streifen des Sterns der Engelsharmonie); zur Kamera gedrehte Flächen
    // (101, RotFromView) gespiegelt wie unsere Welt (game/client/mirror_view.gd) - wie gfx_universal_decal.gd %ORGX%
    let org_x = if rot_from_view || (d.kind == 101 && !surface) { 1.0 - d.org1 } else { d.org1 };
    for k in 0..out.corners {
        let uv = CORNER_UV[k % 4];
        let mut lp: V3 = [0.0; 3];
        if d.has(EL_HAS_W) {
            lp[0] = (uv[0] - org_x) * (d.width * 2.0);
        }
        if d.has(EL_HAS_H) {
            lp[1] = ((1.0 - d.org2) - uv[1]) * (d.height * 2.0);
        }
        lp = mul(lp, scale);
        lp[0] *= sx;
        lp[1] *= sy;
        if rotate {
            let nx = lp[0] * rc - lp[1] * rs;
            let ny = lp[0] * rs + lp[1] * rc;
            lp[0] = nx;
            lp[1] = ny;
        }
        if k >= 4 {
            lp = [0.0, lp[1], -lp[0]]; // zweite Fläche des Kreuzes in der Ebene ZY
        }
        lp = if surface { [lp[0] * sc + lp[1] * ss, 0.0, -lp[0] * ss + lp[1] * sc] } else { qrot(q0, lp) };
        for (vk, c, s) in &orbit_rot {
            lp = add(add(mul(lp, *c), mul(cross(*vk, lp), *s)), mul(*vk, dot(*vk, lp) * (1.0 - c)));
        }
        if let Some((nx, ny, nz, tx, ty)) = z_board {
            let px = dot(lp, nx);
            let py = dot(lp, ny);
            let pz = dot(lp, nz);
            lp = add(add(mul(tx, -px), mul(nz, py)), mul(ty, pz));
        } else if let Some((r, u, l)) = normal_board {
            lp = add(add(mul(r, lp[0]), mul(u, lp[1])), mul(l, lp[2]));
        }
        out.pos[k] = add(add(add(lp, target), offset), d.shift);
    }

    // --- Bildkoordinaten (Fragment-Rechnung; linear in UV, deshalb je Ecke genau) ---
    let cols = d.tex_col.max(1.0);
    let rows = d.tex_row.max(1.0);
    let interval = d.tex_interval.max(1.0);
    let t_tex = (cur - d.start).max(0.0);
    for k in 0..4 {
        let mut uv = CORNER_UV[k];
        if d.has(EL_U_REV) {
            uv[0] = 1.0 - uv[0];
        }
        if d.has(EL_V_REV) {
            uv[1] = 1.0 - uv[1];
        }
        if d.has(EL_TILE) {
            uv[0] = uv[0] * cols + t_tex / 1000.0 * d.speed1;
            uv[1] = uv[1] * rows + t_tex / 1000.0 * d.speed2;
        } else if cols > 1.0 || rows > 1.0 {
            let total = cols * rows;
            let frame = gmod((t_tex / interval).floor(), total);
            let fx = gmod(frame, cols);
            let fy = (frame / cols).floor();
            uv[0] = uv[0] / cols + fx / cols;
            uv[1] = uv[1] / rows + fy / rows;
        }
        if d.has(EL_UV_EXCHG) {
            uv = [uv[1], uv[0]];
        }
        out.uv[k] = uv;
    }
}

impl Default for Quad {
    fn default() -> Self {
        Quad { visible: false, pos: [[0.0; 3]; 8], uv: [[0.0; 2]; 4], color: [1.0; 4], corners: 4, per_corner: false,
            ccol: [[1.0; 4]; 4], t_el: 0.0, warp_tl: false, wuv: CORNER_UV }
    }
}
