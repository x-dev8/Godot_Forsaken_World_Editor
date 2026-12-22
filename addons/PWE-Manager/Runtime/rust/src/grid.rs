// Gitter 210 (A3DGridDecalEx) auf der CPU wie der Shader der Knoten-GFX (GFX/create_id_210.gd Hooks auf dem Rahmen von
// create_id_140.gd, Keypoint-Zustand wie gfx_keypoint_shader.gd über kpeval.rs):
//   - Zeit und Sichtbarkeit wie die Ringe; Keypoint-Zustand ab StartTime.
//   - Punkt: aus der Datei oder der Grid-Animation (Schlüssel nach Zeit ab StartTime gemischt, Farbe abgerundet).
//   - Farbe: (Punktfarbe * Keypoint-Farbe) >> 8 je Kanal (_setColorComposed), unter Keypoint-Alpha 5 nichts (Update_3D).
//   - Lage: GetTranMatrix(kp) = Richtung * Rad_2D um Z + Position (AffByScl: danach * Scale); RotFromView: Achsen aus der
//     Keypoint-Richtung (lokales Z) und der Blickrichtung, Scale nur mit AffByScl - hier im Raum der GFX gerechnet (der
//     Maßstab der GFX kommt mit der Lage der Instanz dazu).
//   - Textur: U über die Spalten, V über die Zeilen (Spiegeln), Bildfolge bzw. Kacheln ab StartTime, dann UVExchg.
//   - 211 (GR_SCREEN, create_id_211.gd): dieselben Punkte flach zum Bildschirm um den Ort des Keypoints.
// Je Feld ein Viereck mit der Diagonale des Index-Puffers der Knoten (0, 1, 2 / 1, 3, 2), Farbe je Ecke.

use crate::eval::Quad;
use crate::kpeval;
use crate::program::*;
use godot::builtin::{Transform3D, Vector3};

fn qmul(a: [f64; 4], b: [f64; 4]) -> [f64; 4] {
    [
        a[3] * b[0] + a[0] * b[3] + a[1] * b[2] - a[2] * b[1],
        a[3] * b[1] + a[1] * b[3] + a[2] * b[0] - a[0] * b[2],
        a[3] * b[2] + a[2] * b[3] + a[0] * b[1] - a[1] * b[0],
        a[3] * b[3] - a[0] * b[0] - a[1] * b[1] - a[2] * b[2],
    ]
}
fn cross(a: [f64; 3], b: [f64; 3]) -> [f64; 3] {
    [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]]
}
fn norm(a: [f64; 3]) -> [f64; 3] {
    let l = (a[0] * a[0] + a[1] * a[1] + a[2] * a[2]).sqrt().max(0.000001);
    [a[0] / l, a[1] / l, a[2] / l]
}
fn gmod(x: f32, y: f32) -> f32 {
    x - y * (x / y).floor()
}

// Rechts und Oben der Kamera im Raum der GFX (Länge 1): der Maßstab der GFX kommt mit der Lage der Instanz dazu
pub fn cam_axes(world: &Transform3D, cam: &crate::peval::Cam) -> [[f32; 3]; 2] {
    let inv = world.basis.inverse();
    let ax = |v: [f32; 3]| {
        let d = inv * Vector3::new(v[0], v[1], v[2]);
        let l = d.length().max(0.000001);
        [d.x / l, d.y / l, d.z / l]
    };
    [ax(cam.right), ax(cam.up)]
}

// Höchstens so viele Vierecke: ein Feld je Viereck
pub fn max_quads(g: &Grid) -> usize {
    (g.w.max(1) as usize - 1) * (g.h.max(1) as usize - 1)
}

// Punkt idx zur Zeit t (ms ab StartTime): Lage und Farbe (0..255) aus der Datei bzw. der Grid-Animation (GetValue)
fn point(g: &Grid, idx: usize, t: f32) -> ([f64; 3], [f64; 4]) {
    let n = g.points.len();
    let nk = g.key_times.len();
    if nk == 0 || g.keys.len() < nk * n {
        let p = g.points[idx];
        return ([p[0] as f64, p[1] as f64, p[2] as f64], [p[3] as f64, p[4] as f64, p[5] as f64, p[6] as f64]);
    }
    let (mut a, mut b, mut r) = (0usize, 0usize, 0.0f32);
    if nk > 1 {
        if t < g.key_times[0] {
        } else if t >= g.key_times[nk - 1] {
            a = nk - 1;
            b = a;
        } else {
            for k in 1..nk {
                if t < g.key_times[k] {
                    a = k - 1;
                    b = k;
                    r = (t - g.key_times[a]) / (g.key_times[b] - g.key_times[a]);
                    break;
                }
            }
        }
    }
    let (pa, pb) = (g.keys[a * n + idx], g.keys[b * n + idx]);
    let mix = |k: usize| pa[k] * (1.0 - r) + pb[k] * r;
    ([mix(0) as f64, mix(1) as f64, mix(2) as f64], [mix(3).floor() as f64, mix(4).floor() as f64, mix(5).floor() as f64,
        mix(6).floor() as f64])
}

// Vierecke des Gitters zur GFX-Zeit active (ms) im Raum der GFX; cam = Kamera im Raum der GFX (RotFromView), gfx_alpha
// schon mit DefaultAlpha, axes = Rechts und Oben der Kamera im Raum der GFX (cam_axes, Gitter 211). out bekommt jedes Viereck
// (Farbe je Ecke).
pub fn grid_quads(g: &Grid, active: f32, global_loop: f32, cam: [f32; 3], axes: &[[f32; 3]; 2], gfx_alpha: f32, q: &mut Quad,
                  out: &mut dyn FnMut(&Quad)) {
    let screen = g.gflags & GR_SCREEN != 0;
    q.warp_tl = screen && g.has(EL_WARP); // 2D: Bildschirm-Warp (A3DTLWARPVERTEX), 3D: A3DWARPVERTEX
    let (w, h) = (g.w as usize, g.h as usize);
    if g.keypoints.is_empty() || w < 2 || h < 2 || g.points.len() < w * h {
        return;
    }
    let (start, total) = (g.start as f64, g.total as f64);
    let cur = kpeval::element_time(active as f64, global_loop as f64, start, total, g.repeat as f64, g.delay as f64);
    if !(g.has(EL_ENDLESS) || (cur >= start && cur <= total)) {
        return;
    }
    let span = (cur - start).max(0.0);
    q.t_el = span as f32; // S3f: Elementzeit (Pixel-Shader)
    let mut st = kpeval::evaluate(&g.keypoints, span);
    if !crate::bind::apply(g.bind.as_deref(), &mut st, active as f64, global_loop as f64) {
        return; // BindEle: Ziel nicht aktiv
    }
    let diffuse = st.color.map(|c| (c * 255.0 + 0.5).floor());
    if diffuse[3] < 5.0 {
        return; // Update_3D: so durchsichtig zeichnet Angelica nichts
    }
    let aff = g.gflags & GR_AFF_BY_SCL != 0;
    let k_scale = st.scale;
    // Lage eines Gitterpunkts im Raum der GFX
    let place: Box<dyn Fn([f64; 3]) -> [f64; 3]> = if screen {
        // Fill_Verts_2D: Mitte = Keypoint-Ort, Größe = Bildschirm-Breite einer Einheit dort -> Fläche durch die Mitte
        // parallel zum Bildschirm; Rad_2D dreht im Uhrzeigersinn, Richtung / Scale / AffByScl / RotFromView wirken nicht
        let c = st.pos;
        let (s, co) = st.rad.sin_cos();
        let ax = *axes;
        Box::new(move |p: [f64; 3]| {
            let (x, y) = (p[0] * co + p[1] * s, p[1] * co - p[0] * s);
            let mut v = c;
            for k in 0..3 {
                v[k] += ax[0][k] as f64 * x + ax[1][k] as f64 * y;
            }
            v
        })
    } else if g.gflags & GR_ROT_FROM_VIEW != 0 {
        let c = st.pos;
        let mut dir = kpeval::qrot(st.dir, [0.0, 0.0, 1.0]);
        let mut view = [c[0] - cam[0] as f64, c[1] - cam[1] as f64, c[2] - cam[2] as f64];
        let mut up = cross(view, dir);
        view = cross(dir, up);
        dir = norm(dir);
        view = norm(view);
        up = norm(up);
        let s = if aff { k_scale } else { 1.0 };
        Box::new(move |p: [f64; 3]| {
            let mut v = [0.0; 3];
            for k in 0..3 {
                v[k] = c[k] + (-p[1] * dir[k] + p[0] * up[k] + p[2] * view[k]) * s;
            }
            v
        })
    } else {
        let half = st.rad * 0.5;
        let qz = [0.0, 0.0, half.sin(), half.cos()];
        let q = qmul(st.dir, qz);
        let pos = st.pos;
        Box::new(move |p: [f64; 3]| {
            let v = kpeval::qrot(q, p);
            let v = [v[0] + pos[0], v[1] + pos[1], v[2] + pos[2]];
            if aff {
                [v[0] * k_scale, v[1] * k_scale, v[2] * k_scale]
            } else {
                v
            }
        })
    };
    // Texturkoordinaten: Bildfolge bzw. Kacheln ab StartTime, dann Tausch
    let cols = g.tex_col.max(1.0);
    let rows = g.tex_row.max(1.0);
    let interval = g.tex_interval.max(1.0);
    let el_ms = span as f32;
    let frame = gmod((el_ms / interval).floor(), cols * rows);
    let uv_of = |col: usize, row: usize| -> [f32; 2] {
        let mut u = col as f32 / (w - 1) as f32;
        let mut v = row as f32 / (h - 1) as f32;
        if g.has(EL_U_REV) {
            u = 1.0 - u;
        }
        if g.has(EL_V_REV) {
            v = 1.0 - v;
        }
        let mut uv = if g.has(EL_TILE) {
            [u * cols + el_ms / 1000.0 * g.speed1, v * rows + el_ms / 1000.0 * g.speed2]
        } else {
            [(gmod(frame, cols) + u) / cols, ((frame / cols).floor() + v) / rows]
        };
        if g.has(EL_UV_EXCHG) {
            uv = [uv[1], uv[0]];
        }
        uv
    };
    // alle Punkte einmal
    let mut verts: Vec<([f32; 3], [f32; 4], [f32; 2])> = Vec::with_capacity(w * h);
    for row in 0..h {
        for col in 0..w {
            let (p, c) = point(g, row * w + col, el_ms);
            let v = place(p);
            let mut color = [0.0f32; 4];
            for k in 0..4 {
                color[k] = ((c[k] * diffuse[k] / 256.0).floor() / 255.0) as f32;
            }
            color[3] *= gfx_alpha;
            if g.has(EL_WARP) && !screen {
                color[3] *= 0.5; // Warp wie das Original: A3DGridDecalEx::DrawToBuffer Alpha * 0,5
            }
            verts.push(([v[0] as f32, v[1] as f32, v[2] as f32], color, uv_of(col, row)));
        }
    }
    q.visible = true;
    q.corners = 4;
    q.per_corner = true;
    for row in 0..h - 1 {
        for col in 0..w - 1 {
            let a = row * w + col;
            let (b, c, d) = (a + 1, a + w, a + w + 1);
            // Ecken b, d, c, a: Dreiecke (b, d, c) und (b, c, a) wie (i1 + 1, i3 + 1, i3) / (i1, i1 + 1, i3)
            for (k, i) in [b, d, c, a].iter().enumerate() {
                q.pos[k] = verts[*i].0;
                q.ccol[k] = verts[*i].1;
                q.uv[k] = verts[*i].2;
                q.wuv[k] = [(*i % w) as f32 / (w - 1) as f32, (*i / w) as f32 / (h - 1) as f32]; // Bildschirm-Warp
            }
            q.color = q.ccol[0];
            out(q);
        }
    }
    q.per_corner = false;
}
