// Blitz-Schweif 180 (A3DLtnTrail) auf der CPU wie der Shader der Knoten-GFX (GFX/create_id_180.gd): alle 40 ms hängt das
// Element einen Punkt an - AddPoint ersetzt den alten Endpunkt durch einen Zwischenpunkt (Zufalls-Anteil zwischen dem letzten
// und der neuen Lage, dazu ein Querversatz Amp .. Amp_2 um die Bewegungsrichtung) und setzt den neuen Endpunkt genau.
//   - Jeder Eintrag zeichnet die Kante Pos -> Pos_2 (V 0 / 1) in seiner gemischten Richtung, U läuft 0, 0,2 .. 1,0, 0,2 ..
//   - Alpha = Keypoint-Alpha * Restleben / SegLife; ohne Bildfolge, ohne Keypoint-Scale (GetTranMatrix).
//   - Bind 0: die Punkte bleiben in der Welt liegen (Lage-Geschichte des Managers), der Ausschlag ist in m der Welt.
// Statt einer Liste über die Bilder rechnet das hier jedes Bild aus der Zeit: Punkte im Raster TICK_MS, der Zickzack je Punkt
// ab dem Kettenanfang bzw. CHAIN Schritte zurück (ältere wirken je Schritt nur mit Faktor 1 - Zufall), Zufall je Punkt aus
// dem Hash des Knoten-Shaders. Das Band (Ribbon mit RB_LTN) trägt: org1 / org2 = Pos / Pos_2, extra = [Amp, Amp_2, Zufall],
// path = alle Keypoints.

use crate::eval::Quad;
use crate::kpeval;
use crate::peval::Trail;
use crate::program::*;

type V3 = [f32; 3];
type Q = [f32; 4];

pub const TICK_MS: f32 = 40.0; // _inner_tick
pub const CHAIN: usize = 16;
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
fn cross(a: V3, b: V3) -> V3 {
    [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]]
}
fn length(a: V3) -> f32 {
    (a[0] * a[0] + a[1] * a[1] + a[2] * a[2]).sqrt()
}
fn norm(v: V3) -> V3 {
    let l = length(v);
    if l > 0.000001 {
        mul(v, 1.0 / l)
    } else {
        [0.0; 3]
    }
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
    [
        a[3] * b[0] + a[0] * b[3] + a[1] * b[2] - a[2] * b[1],
        a[3] * b[1] - a[0] * b[2] + a[1] * b[3] + a[2] * b[0],
        a[3] * b[2] + a[0] * b[1] - a[1] * b[0] + a[2] * b[3],
        a[3] * b[3] - a[0] * b[0] - a[1] * b[1] - a[2] * b[2],
    ]
}
fn slerp(a: Q, mut b: Q, t: f32) -> Q {
    let mut c = a[0] * b[0] + a[1] * b[1] + a[2] * b[2] + a[3] * b[3];
    if c < 0.0 {
        b = b.map(|v| -v);
        c = -c;
    }
    let (wa, wb) = if c > 0.9995 {
        (1.0 - t, t)
    } else {
        let th = c.clamp(-1.0, 1.0).acos();
        let s = th.sin();
        (((1.0 - t) * th).sin() / s, (t * th).sin() / s)
    };
    let mut r = [0.0; 4];
    for k in 0..4 {
        r[k] = a[k] * wa + b[k] * wb;
    }
    let l = (r[0] * r[0] + r[1] * r[1] + r[2] * r[2] + r[3] * r[3]).sqrt().max(0.000001);
    r.map(|v| v / l)
}
// CalcVertVec: beliebiger Vektor senkrecht zu d
fn vert_vec(d: V3) -> V3 {
    norm(if d[1].abs() > 0.999 { cross(d, [1.0, 0.0, 0.0]) } else { cross([0.0, 1.0, 0.0], d) })
}
// _UnitRandom() je Punkt n und Aufruf ch (0 Anteil, 1 Winkel, 2 Ausschlag, 3 .. 5 Startversatz)
pub fn rnd(n: i64, ch: u32, seed: u32) -> f32 {
    let mut h = (n as i32 as u32).wrapping_mul(747796405).wrapping_add(ch.wrapping_mul(2891336453))
        .wrapping_add(seed.wrapping_mul(2654435761));
    h = ((h >> ((h >> 28) + 4)) ^ h).wrapping_mul(277803737);
    h = (h >> 22) ^ h;
    (h % 16777216) as f32 / 16777216.0
}
// U des Eintrags m der Kette: 0 am Anfang, dann je + 0,2, über 1,0 hinaus - 1,0
fn tex_u(m: i64) -> f32 {
    if m < 1 {
        0.0
    } else {
        0.2 * (1 + (m - 1) % 5) as f32
    }
}

// Paare höchstens: Endpunkt, Kopf-Zwischenpunkt, lebende Punkte
pub fn max_quads(r: &Ribbon) -> usize {
    ((r.seg_life.max(1.0) / TICK_MS).ceil() as usize + 3).min(256) - 1
}

struct Chain<'a> {
    r: &'a Ribbon,
    trail: Option<&'a Trail>,
    j: i64,    // Punkte je Wiederholung
    full: f64, // ms je Wiederholung
    tau: f64,  // ms seit StartTime samt Wiederholungen
    seed: u32,
    amp: [f32; 2],
}

impl Chain<'_> {
    fn tick_time(&self, k: i64) -> f64 {
        (k / self.j) as f64 * self.full + (k % self.j) as f64 * TICK_MS as f64
    }
    fn amp_at(&self, n: i64, ch: u32) -> f32 {
        self.amp[0] + (self.amp[1] - self.amp[0]) * rnd(n, ch, self.seed)
    }
    // GetTranMatrix(kp) zur Keypoint-Zeit span; Bind 0: dort, wo die GFX vor age ms war
    fn point(&self, span: f64, age: f64) -> (V3, Q) {
        let st = kpeval::evaluate(&self.r.path, span);
        let mut p = st.pos.map(|v| v as f32);
        let mut q = quat_mul(st.dir.map(|v| v as f32), quat_axis([0.0, 0.0, 1.0], st.rad as f32));
        if let (true, Some(t)) = (self.r.rflags & RB_WORLD != 0, self.trail) {
            let (rot, off) = t.at((age * 0.001).max(0.0) as f32);
            p = add(quat_rot(rot, p), off);
            q = quat_mul(rot, q);
        }
        (p, q)
    }
    fn tick(&self, k: i64) -> (V3, Q) {
        self.point((k % self.j) as f64 * TICK_MS as f64, self.tau - self.tick_time(k))
    }
    // AddPoint: neuer Zwischenpunkt aus dem letzten und der neuen Lage
    fn step(&self, n: i64, to: (V3, Q), c: (V3, Q)) -> (V3, Q) {
        let portion = rnd(n, 0, self.seed);
        let dir = norm(sub(to.0, c.0));
        let side = mul(quat_rot(quat_axis(dir, rnd(n, 1, self.seed) * TAU), vert_vec(dir)), self.amp_at(n, 2));
        (add(add(mul(c.0, 1.0 - portion), mul(to.0, portion)), side), slerp(c.1, to.1, portion))
    }
}

// Vierecke des Schweifs zur GFX-Zeit active (ms) im Raum der GFX, vom Kopf zum Ende; trail = Lage-Geschichte (Bind 0),
// g_scale = Maßstab der GFX, gfx_alpha schon mit DefaultAlpha. out bekommt jedes Viereck (Farbe je Ecke).
pub fn ltn_trail_quads(r: &Ribbon, active: f32, global_loop: f32, g_scale: f32, gfx_alpha: f32, trail: Option<&Trail>, q: &mut Quad,
                       out: &mut dyn FnMut(&Quad)) {
    q.warp_tl = false;
    if r.path.is_empty() {
        return;
    }
    let (start, total) = (r.start as f64, r.total as f64);
    let endless = r.has(EL_ENDLESS);
    let cur = kpeval::element_time(active as f64, global_loop as f64, start, total, r.repeat as f64, r.delay as f64);
    if !endless && (cur < start || cur > total) {
        return;
    }
    let span = (cur - start).max(0.0);
    let glob = if r.repeat >= 0.0 { active as f64 % (global_loop as f64).max(0.001) } else { active as f64 };
    let tau = (glob - start).max(0.0);
    let tick = TICK_MS as f64;
    let life = r.seg_life.max(1.0) as f64;
    let (mut j, mut full, mut lp) = (1i64 << 24, 0.0f64, 0i64);
    if !endless {
        let dur = (total - start).max(0.001);
        j = ((dur / tick).ceil() as i64).max(1);
        full = dur + (r.delay as f64).max(0.0);
        lp = (tau / full).floor() as i64;
    }
    let in_loop = tau - lp as f64 * full;
    let now = lp * j + ((in_loop / tick).floor() as i64).min(j - 1);
    // Kettenanfang: Start der GFX oder alle Punkte verloschen (Lücke zwischen den Wiederholungen)
    let gap = if endless { 0.0 } else { full - (j - 1) as f64 * tick };
    let first = if tick >= life { now } else if gap >= life { lp * j } else { 0 };
    // ältester lebender Punkt (Alter < SegLife)
    let target = tau - life;
    let mut kmin = 0i64;
    if target >= 0.0 {
        kmin = if endless {
            (target / tick).floor() as i64 + 1
        } else {
            let rt = (target / full).floor();
            let pt = target - rt * full;
            if pt >= (j - 1) as f64 * tick { (rt as i64 + 1) * j } else { rt as i64 * j + (pt / tick).floor() as i64 + 1 }
        };
    }
    let old = first.max(kmin);
    let inv = if r.rflags & RB_WORLD != 0 { 1.0 / g_scale.max(0.000001) } else { 1.0 };
    let ex = |k: usize| r.extra.get(k).copied().unwrap_or(0.0);
    let ch = Chain { r, trail, j, full, tau, seed: ex(2) as u32, amp: [ex(0) * inv, ex(1) * inv] };
    if !(tau > ch.tick_time(now) || now > first) || old > now {
        return;
    }
    // Lagen aller Punkte der Kette einmal
    let base = first.max(old - CHAIN as i64);
    let ticks: Vec<(V3, Q)> = (base..=now).map(|k| ch.tick(k)).collect();
    let at = |k: i64| ticks[(k - base) as usize];
    let origin = ch.tick(first).0;
    let center = |k: i64| -> (V3, Q) {
        let k0 = first.max(k - CHAIN as i64);
        let mut c = at(k0);
        if k0 > first && length(sub(origin, c.0)) > 0.00001 {
            // Der echte Zwischenpunkt bei k0 liegt neben dem Punkt: Startversatz in Größe des Ausschlags
            let th = rnd(k0, 3, ch.seed) * TAU;
            let z = rnd(k0, 4, ch.seed) * 2.0 - 1.0;
            let xy = (1.0 - z * z).max(0.0).sqrt();
            c.0 = add(c.0, mul([xy * th.cos(), xy * th.sin(), z], ch.amp_at(k0, 5)));
        }
        for kk in k0 + 1..=k {
            c = ch.step(kk, at(kk), c);
        }
        c
    };
    let color = kpeval::evaluate(&r.path, span).color.map(|v| v as f32);
    let edge = |c: (V3, Q), u: f32, age: f64| -> ([V3; 2], f32, f32) {
        ([add(quat_rot(c.1, r.org1), c.0), add(quat_rot(c.1, r.org2), c.0)], u, (1.0 - age / life).clamp(0.0, 1.0) as f32)
    };
    let end = ch.point(if endless { tau } else { in_loop }, 0.0);
    let mut prev = edge(end, tex_u(now - first + 2), 0.0);
    q.visible = true;
    q.corners = 4;
    q.per_corner = true;
    q.t_el = span as f32;
    let mut put = |a: &([V3; 2], f32, f32), b: &([V3; 2], f32, f32), q: &mut Quad| {
        // Ecken a unten, a oben, b oben, b unten: Diagonale a unten - b oben wie der Streifen der Knoten
        for (k, (e, side)) in [(a, 1usize), (a, 0), (b, 0), (b, 1)].iter().enumerate() {
            q.pos[k] = e.0[*side];
            q.uv[k] = [e.1, *side as f32];
            q.ccol[k] = [color[0], color[1], color[2], color[3] * e.2 * gfx_alpha];
        }
        q.color = q.ccol[0];
        out(q);
    };
    let head = edge(ch.step(now + 1, end, center(now)), tex_u(now - first + 1), 0.0);
    put(&prev, &head, q);
    prev = head;
    let mut left = max_quads(r).saturating_sub(1);
    let mut k = now;
    while k >= old && left > 0 {
        let e = edge(center(k), tex_u(k - first), tau - ch.tick_time(k));
        put(&prev, &e, q);
        prev = e;
        k -= 1;
        left -= 1;
    }
    q.per_corner = false;
}
