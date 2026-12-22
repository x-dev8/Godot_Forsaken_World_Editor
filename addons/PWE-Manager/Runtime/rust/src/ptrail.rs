// Bänder an Partikeln (S3h): Partikel-Element mit DummyEle auf ein Band 110 mit IsDummy. Im Original bekommt jeder Partikel
// eine eigene Kopie des Bands (A3DParticleSystemEx::GenerateParticle Clone / Play) und hängt ihr je Tick ein Stück an
// (TickDummy -> A3DTrail::DummyTick -> AddTrailSeg); gezeichnet werden nur die Bänder lebender Partikel, die Partikel selbst
// nicht. Hier rechnet jedes Bild die Stücke aus der Uhr: der Partikel im Alter b (0 .. jetzt, höchstens SegLife zurück).
//   - Stück: Mitte (OrgPos1 + OrgPos2) / 2 ± (OrgPos2 - OrgPos1) / 2 * Partikel-Scale, dann mal Lage des Partikels - darin
//     steckt die Scale ein zweites Mal (SetDummyScale und DummyMatrix, wie im Original).
//   - Lage: Drehung des Partikels samt Rad_2D; Facing: +Z entlang der Flugrichtung im Raum des Emitters (_build_matrix);
//     gebunden dazu der Keypoint des Emitters zu dem Zeitpunkt. Ungebunden ohne Facing zählt der Maßstab der GFX nicht.
//   - Bind 0 (alle Schweif-Dummys der Spieldaten): ein Stück bleibt in der Welt, wo es entstand - bewegt sich die GFX,
//     kommt ihre Lage von damals aus der Lage-Geschichte (peval.rs Trail).
//   - Alpha: Partikel * Keypoint * GFX, mal Rest der SegLife, mal GFX noch einmal (FillVertexBuffer); V läuft mit dem Rest
//     der SegLife (Kopf 1), U über die Breite. Dummys ticken nicht: Bildfolge / Kacheln stehen auf dem ersten Feld.
// Die Knoten-GFX (gfx_dummy_particles.gd) zeichnen hier eingefrorene Kopien ohne Ausdehnung, also nichts.
// Der Effekt-Manager lässt sie seinen Partikel-Shader rechnen (on_gpu, gpu.rs trail_block / trail_row; fw_gfx.gd PARTICLE_SHADER):
// die Bahn des Partikels kennt der schon. trail_quads bleibt für den Abspieler, BindEle am Emitter und als Vergleichsrechnung.
// Stücke liegen im festen Abstand des Partikel-Alters (nicht der Bilder): das Band schwimmt nicht, wenn es weiterwächst.

use godot::prelude::Vector3;

use crate::eval::Quad;
use crate::peval::{self, Emitter, Trail};
use crate::program::*;

type V3 = [f32; 3];
type Q = [f32; 4];

const STEP_FINE: f32 = 0.025; // s: Partikel auf krummen Bahnen, bewegte GFX
const STEP_COARSE: f32 = 0.08; // s: geradeaus - dazwischen ändern sich nur Farbe und Größe
const MAX_FINE: f32 = 24.0; // Stücke je Partikel
const MAX_COARSE: f32 = 8.0;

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
fn qrot(q: Q, v: V3) -> V3 {
    let u = [q[0], q[1], q[2]];
    add(v, mul(cross(u, add(cross(u, v), mul(v, q[3]))), 2.0))
}
fn qinv(q: Q) -> Q {
    [-q[0], -q[1], -q[2], q[3]]
}

// Abstand der Stücke (s): krumm = fein
pub fn step(rb: &Ribbon, p: &Particle, fine: bool) -> f32 {
    let len = (rb.seg_life * 0.001).max(0.001).min(p.ttl.max(0.001));
    if fine {
        STEP_FINE.max(len / MAX_FINE)
    } else {
        STEP_COARSE.max(len / MAX_COARSE)
    }
}

// Kräfte, die den Partikel oder seinen Emitter von der Geraden abbringen
pub fn bends(p: &Particle) -> bool {
    p.affectors.iter().any(|c| matches!(c.ty, 102 | 103 | 104))
        || (p.pa(PA_BIND) && !fixed(p))
        || (p.pa(PA_DRAG) && !p.pa(PA_BIND))
}

// Emitter steht still (nichts an den Keypoints ändert ihn)
pub fn fixed(p: &Particle) -> bool {
    p.ctrls.is_empty() && p.orbits.is_empty() && p.path.is_empty() && p.bind.is_none()
}

// Höchstens so viele Vierecke je Instanz (Platz im Bündel)
pub fn max_quads(rb: &Ribbon, p: &Particle) -> usize {
    // eine bewegte GFX mit Lage-Geschichte rechnet fein
    p.pool as usize * pieces(rb, p, true)
}

// Höchstens so viele Vierecke je Partikel
pub fn pieces(rb: &Ribbon, p: &Particle, fine: bool) -> usize {
    let len = (rb.seg_life * 0.001).max(0.001).min(p.ttl.max(0.001));
    (len / step(rb, p, fine)).ceil() as usize + 1
}

// Über die Grafikkarte? Nicht mit BindEle am Emitter: dessen Lage zu früheren Zeiten kennt der Shader nicht
pub fn on_gpu(p: &Particle) -> bool {
    p.bind.is_none()
}

// Vierecke aller Bänder zur GFX-Zeit active (ms) im Raum der GFX (Farbe je Ecke); g_scale = Maßstab der GFX in der Welt,
// trail = Lage-Geschichte
#[allow(clippy::too_many_arguments)]
pub fn trail_quads(rb: &Ribbon, p: &Particle, active: f32, global_loop: f32, g_scale: f32, gfx_alpha: f32, trail: Option<&Trail>,
                   q: &mut Quad, out: &mut dyn FnMut(&Quad)) {
    q.warp_tl = false;
    q.t_el = 0.0;
    let Some((_, t_now, emitted, en)) = peval::emission(p, active, global_loop) else {
        return;
    };
    let seg = (rb.seg_life * 0.001).max(0.001);
    let trail = trail.filter(|t| t.n > 1);
    let still = fixed(p);
    let st = step(rb, p, trail.is_some() || bends(p));
    let bound = p.pa(PA_BIND);
    let facing = p.pa(PA_FACING);
    let mid = mul(add(rb.org1, rb.org2), 0.5);
    let half = mul(sub(rb.org2, rb.org1), 0.5);
    let g = if g_scale.abs() > 0.000001 { g_scale } else { 1.0 };

    // Bildfeld: steht (Dummys ticken nicht)
    let (cols, rows) = (rb.tex_col.max(1.0), rb.tex_row.max(1.0));
    let (tw, th) = if rb.has(EL_TILE) { (cols, rows) } else { (1.0 / cols, 1.0 / rows) };
    let (us, ue) = if rb.has(EL_U_REV) { (tw, 0.0) } else { (0.0, tw) };
    let uv = |u: f32, portion: f32| -> [f32; 2] {
        let v = (if rb.has(EL_V_REV) { 1.0 - portion } else { portion }) * th;
        if rb.has(EL_UV_EXCHG) {
            [v, u]
        } else {
            [u, v]
        }
    };
    q.visible = true;
    q.corners = 4;
    q.per_corner = true;
    for slot in 0..p.pool {
        let Some((e_idx, age, t_emit)) = peval::slot_particle(p, slot, t_now, emitted) else {
            continue;
        };
        let lo = (age - seg).max(0.0);
        if age - lo < 0.0001 {
            continue; // erst ein Stück: noch kein Band
        }
        // Stück im Alter b -> (Ecke OrgPos1, Ecke OrgPos2, Farbe, Rest der SegLife)
        let piece = |b: f32| -> (V3, V3, [f32; 4], f32) {
            let back = age - b;
            let mut e: Emitter = if still || back <= 0.0 {
                en
            } else {
                peval::emission(p, active - back * 1000.0, global_loop).map(|x| x.3).unwrap_or(en)
            };
            let k_scale = e.scale;
            if let (Some(t), true) = (trail, p.pa(PA_DRAG) && !bound) {
                // Drag zieht zum Emitter von damals: seine Lage im Raum der GFX zur Emission
                let s = if p.pa(PA_SCALE_NO_OFF) || e.scale.abs() < 0.000001 { 1.0 } else { e.scale };
                let ((er, eo), (br, bo)) = (t.at(age), t.at(back));
                e.pos = mul(qrot(qinv(er), sub(add(qrot(br, mul(e.pos, s)), bo), eo)), 1.0 / s);
            }
            let pt = peval::eval_particle(p, e_idx, b, t_emit, &e, false, None);
            let (bx, by, bz) = if facing {
                let o = peval::eval_particle(p, e_idx, (b - 0.02).max(0.0), t_emit, &e, true, None);
                let md = sub(pt.pos, o.pos);
                let md = if length(md) > 0.000001 { md } else { pt.move_dir };
                let m = crate::manager::facing_basis(Vector3::new(md[0], md[1], md[2]));
                let s = pt.size * k_scale;
                let c = |v: Vector3| [v.x * s, v.y * s, v.z * s];
                (c(m.col_a()), c(m.col_b()), c(m.col_c()))
            } else {
                let s = if bound { pt.size } else { pt.size / g };
                let l = length(pt.ax_x);
                let z = if l > 0.000001 { mul(cross(pt.ax_x, pt.ax_y), 1.0 / l) } else { [0.0; 3] };
                (mul(pt.ax_x, s), mul(pt.ax_y, s), mul(z, s))
            };
            let place = |v: V3| -> V3 {
                let w = add(pt.pos, add(add(mul(bx, v[0]), mul(by, v[1])), mul(bz, v[2])));
                match trail {
                    Some(t) => {
                        let (r, o) = t.at(if bound { back } else { age });
                        add(qrot(r, w), o)
                    }
                    None => w,
                }
            };
            let h = mul(half, pt.size);
            let portion = ((seg - back) / seg).clamp(0.0, 1.0);
            let a = (pt.col[3] * e.alpha * gfx_alpha).clamp(0.0, 1.0) * portion * gfx_alpha;
            (place(sub(mid, h)), place(add(mid, h)), [pt.col[0], pt.col[1], pt.col[2], a], portion)
        };
        let mut last = piece(lo);
        let mut k = (lo / st).floor() as i32 + 1;
        loop {
            let at = k as f32 * st;
            k += 1;
            if at <= lo + 0.0005 {
                continue;
            }
            let end = at >= age - 0.0005;
            let next = piece(if end { age } else { at });
            if last.2[3].max(next.2[3]) * 255.0 >= 1.0 {
                // Streifen wie A3DPT_TRIANGLESTRIP: Diagonale OrgPos2 alt - OrgPos1 neu
                q.pos[0] = last.1;
                q.pos[1] = last.0;
                q.pos[2] = next.0;
                q.pos[3] = next.1;
                q.uv[0] = uv(ue, last.3);
                q.uv[1] = uv(us, last.3);
                q.uv[2] = uv(us, next.3);
                q.uv[3] = uv(ue, next.3);
                q.ccol[0] = last.2;
                q.ccol[1] = last.2;
                q.ccol[2] = next.2;
                q.ccol[3] = next.2;
                q.color = last.2;
                out(q);
            }
            last = next;
            if end {
                break;
            }
        }
    }
    q.per_corner = false;
}
