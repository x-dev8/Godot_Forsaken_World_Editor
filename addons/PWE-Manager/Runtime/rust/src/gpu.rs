// Partikel auf der Grafikkarte (Performance-Fahrplan 4, G1 - G3): der Effekt-Manager rechnet Partikel nicht mehr je Bild auf
// dem Prozessor (peval.rs bleibt die Vergleichsrechnung und der Weg des Abspielers im Editor), sondern
//   G1  Programm-Textur: je Partikel-Element einer Vorlage einmal ein Block mit allen Werten (particle_block, RGBA32F,
//       PROG_W Texel je Zeile), beim Vorbereiten angehängt, ändert sich danach nie
//   G2  Emitter-Tabelle: Texel 0 = (erster Texel der Lage-Geschichten, 0, 0, 0), dann je Bild eine Zeile (EMIT_ROW Texel)
//       je sichtbarem, aktivem Emitter, nach Bündeln geordnet (ab Texel 1 + Zeile * EMIT_ROW):
//         0 (erster Platz im Bündel, Versatz des Programms, Pool, Versatz der Lage-Geschichte oder -1)
//         1 (Element-Zeit ms, Zeit seit StartTime s, letzte Emission, Alpha der GFX)
//         2 - 4 Lage der GFX in der Welt (Zeilen der Matrix: Basis + Ort)
//         5 (Emitter jetzt: Ort, Scale)  6 Drehung  7 (Rad_2D, Alpha, Maßstab der GFX, Proben der Lage-Geschichte)
//       dahinter je Instanz mit ungebundenen Partikeln ihre Lage-Geschichte (G7, je Probe (Versatz, Alter s), Drehung)
//   G3  je Material ein MultiMesh aus einem Viereck: sichtbare Anzahl = Summe der Pools der Emitter in diesem Bündel; der
//       Vertex-Shader (Runtime/fw_gfx.gd PARTICLE_SHADER) sucht aus INSTANCE_ID per Halbieren seinen Emitter und Platz und
//       rechnet das Partikel wie peval.rs (tote Plätze fallen auf einen Punkt zusammen).
//   Gitter 210 / 211 (G5) laufen über dieselben Bündel, Texturen und denselben Shader: Block grid_block (Kopf, dann je Punkt
//       Ort und Farbe, bei einer Grid-Animation je Schlüssel), Zeile grid_row; ein Platz ist ein Feld des Gitters. Erkennung:
//       Texel 0.w = GRID_MARK. Albtraum-Essenz (噩梦精华.gfx: je Monster ~50 Kopien einer Unter-GFX mit 5 Gittern zu 25 Feldern)
//       kostete auf dem Prozessor 0,4 ms je Monster und Bild.
//   Bänder 110 (G5) ebenso: Block ribbon_block (Tabelle aller Stücke, ribbon.rs), Zeile ribbon_row (RIBBON_MARK), ein Platz
//       ist ein Viereck im gezeigten Stück. Bänder an Partikeln (ptrail.rs): Block trail_block mit Verweis auf den Block des
//       Partikel-Elements, Zeile trail_row (TRAIL_MARK), ein Platz ist ein Stück am Band eines Partikels - seine Bahn rechnet
//       eval_particle des Shaders. 神族水之乐章地面风.gfx kostete auf dem Prozessor 3,1 ms je Bild.
//   Ringe 140 und Paraboloide 190 (G5): nur eine Zeile (ring_row, RING_MARK), ohne Block; ein Platz ist ein Segment.
//   Blitze 150 / 152 (G5): Zeile ltn_row (LTN_MARK), dazu je Bild ihre Punkte hinter den Lage-Geschichten (ltn_data: Kopf von
//       3 Texeln, dann je Paar Ort und w); ein Platz ist ein Viereck zwischen zwei Paaren. Das Teure, das Rauschen der Punkte
//       (ltn.rs build_path), rechnet der Prozessor nur je neuem Pfad (Interval, meist 100 ms) und behält es (PathCache).
//   Kopien an Partikeln (G5, copies.rs): je Element der Unter-GFX eine Zeile (copy_row, COPY_MARK) für alle Kopien aller Instanzen,
//       ihre Lagen (Rahmen) hinter den Lage-Geschichten; ein Platz ist ein Viereck einer Kopie.
// Prozessor je Bild: eine Zeile je Emitter statt je Partikel - unabhängig von der Pool-Größe.

use godot::classes::image::Format as ImgFormat;
use godot::classes::rendering_server::{MultimeshTransformFormat, ShadowCastingSetting};
use godot::classes::{Image, ImageTexture, Material, RenderingServer};
use godot::prelude::*;
use std::collections::HashMap;

use crate::program::*;

pub const PROG_W: usize = 256; // Texel je Zeile der Programm-Textur
pub const EMIT_W: usize = 256; // Texel je Zeile der Emitter-Tabelle
// Mindestgröße der Emitter-Tabelle (64 KB): wächst sie, bekommen alle Materialien die neue Textur (einmalig ~12 ms) - so fallen die
// ersten Sprünge 1, 2, 4, 8 weg
pub const EMIT_ROWS: usize = 16;
pub const EMIT_ROW: usize = 8; // Texel je Emitter
pub const P_HEAD: usize = 19; // Kopf eines Programm-Blocks (17: Affectors, Proben und Abstand der BindEle-Tabelle)
pub const P_CTRL: usize = 10; // je CtrlMethod / Affector
pub const P_ORBIT: usize = 4; // je Bahn
pub const GRID_MARK: f32 = -2.0; // Zeile eines Gitters (Texel 0.w; Partikel: Versatz der Lage-Geschichte oder -1)
pub const RIBBON_MARK: f32 = -3.0; // Zeile eines Bands 110
pub const TRAIL_MARK: f32 = -4.0; // Zeile der Bänder an den Partikeln eines Elements
pub const RING_MARK: f32 = -5.0; // Zeile eines Rings 140 / Paraboloids 190
pub const LTN_MARK: f32 = -6.0; // Zeile eines Blitzes 150 / 152
pub const COPY_MARK: f32 = -7.0; // Zeile eines Elements aller Kopien einer Unter-GFX an Partikeln (copies.rs)
pub const LTN_HEAD: usize = 3; // Texel vor den Punkten eines Blitzes
const PATHS_MAX: usize = 2048; // so viele Blitz-Pfade je Hälfte des Speichers (meist 20 Punkte zu 16 Byte)
const MIN_INSTANCES: usize = 256;

type T4 = [f32; 4];

fn f(v: u32) -> f32 {
    v as f32 // ganze Zahlen < 2^24 sind in f32 genau
}

fn ctrl_texels(out: &mut Vec<T4>, c: &CtrlEntry) {
    out.push([f(c.ty), if c.blocked { 1.0 } else { 0.0 }, c.start, c.end]);
    out.push([c.base, c.dur, c.vel, c.acc]);
    out.push(c.a);
    out.push(c.b);
    for s in &c.stages {
        out.push(*s);
    }
}

// G5: Block eines Gitters: (Spalten, Zeilen, Schalter: 1 UVExchg / 2 Alpha * 0,5 beim Warp / 4 Animation, 0), dann je Punkt
// (Ort, 0), (Farbe 0..255) - bei einer Animation alle Punkte des ersten Schlüssels, dann des nächsten ...
pub fn grid_block(g: &Grid) -> Vec<T4> {
    let animated = crate::grid::key_at(g, 0.0).is_some();
    let points = if animated { &g.keys } else { &g.points };
    let mut o: Vec<T4> = Vec::with_capacity(1 + points.len() * 2);
    let flags = if g.has(EL_UV_EXCHG) { 1.0 } else { 0.0 } + if g.has(EL_WARP) { 2.0 } else { 0.0 } + if animated { 4.0 } else { 0.0 };
    o.push([f(g.w), f(g.h), flags, 0.0]);
    for p in points {
        o.push([p[0], p[1], p[2], 0.0]);
        o.push([p[3], p[4], p[5], p[6]]);
    }
    o
}

// G5: Zeile eines Gitters: 0 (erster Platz, Versatz des Blocks, Felder, GRID_MARK), 1 (Elementzeit ms, erster Punkt des
// Schlüssels davor / danach, Alpha der GFX), 2 - 4 Lage in der Welt (samt Keypoint), 5 Farbe des Keypoints 0..255,
// 6 Bildkoordinaten (u * x + y, v * z + w), 7 (Anteil des Schlüssels danach, 0, 0, 0)
pub fn grid_row(g: &Grid, st: &crate::grid::GridState, slots: usize, prog_off: i32, gfx_alpha: f32, world: &Transform3D) -> [T4; EMIT_ROW] {
    let v3 = |v: [f64; 3]| Vector3::new(v[0] as f32, v[1] as f32, v[2] as f32);
    let xf = *world * Transform3D::new(Basis::from_cols(v3(st.m[0]), v3(st.m[1]), v3(st.m[2])), v3(st.o));
    let r = xf.basis.rows;
    let o = xf.origin;
    let n = g.points.len();
    let (a, b, t) = crate::grid::key_at(g, st.span).unwrap_or((0, 0, 0.0));
    [
        [slots as f32, prog_off as f32, crate::grid::max_quads(g) as f32, GRID_MARK],
        [st.span, (a * n) as f32, (b * n) as f32, gfx_alpha],
        [r[0].x, r[0].y, r[0].z, o.x],
        [r[1].x, r[1].y, r[1].z, o.y],
        [r[2].x, r[2].y, r[2].z, o.z],
        st.diffuse.map(|c| c as f32),
        st.uv,
        [t, 0.0, 0.0, 0.0],
    ]
}

// G5: Zeile eines Rings (ring.rs RingState): 0 (erster Platz, 0, Vierecke, RING_MARK), 2 - 4 Lage in der Welt (samt Keypoint),
// 5 Farbe (samt Alpha der GFX und Tönung), 6 Bildkoordinaten (u * x + y, v * z + w); Kegel: 1 (Elementzeit ms, Radius unten,
// oben, Höhe unten), 7 (Segmente, Höhe oben, 0, 0); Paraboloid: 1 (Elementzeit ms, Coeff, Höhe, Scale), 7 (Ringe, Segmente je
// Ring, 0, 1)
pub fn ring_row(r: &Ring, st: &crate::ring::RingState, slots: usize, gfx_alpha: f32, tint: [f32; 3], world: &Transform3D) -> [T4; EMIT_ROW] {
    let col = |v: [f64; 3]| {
        let w = crate::kpeval::qrot(st.rot, v);
        Vector3::new(w[0] as f32, w[1] as f32, w[2] as f32)
    };
    let basis = Basis::from_cols(col([1.0, 0.0, 0.0]), col([0.0, 1.0, 0.0]), col([0.0, 0.0, 1.0]));
    let xf = *world * Transform3D::new(basis, Vector3::new(st.pos[0] as f32, st.pos[1] as f32, st.pos[2] as f32));
    let m = xf.basis.rows;
    let o = xf.origin;
    let c = st.color;
    let (form, form2) = if crate::ring::shell(r) {
        ([st.t_el, r.radius, r.height, st.scale], [f(crate::ring::shell_rings(r)), f(PARABOLOID_SEGS), 0.0, 1.0])
    } else {
        ([st.t_el, st.r_bot, st.r_top, st.y_bot], [f(crate::ring::segments(r)), st.y_top, 0.0, 0.0])
    };
    [
        [slots as f32, 0.0, crate::ring::max_quads(r) as f32, RING_MARK],
        form,
        [m[0].x, m[0].y, m[0].z, o.x],
        [m[1].x, m[1].y, m[1].z, o.y],
        [m[2].x, m[2].y, m[2].z, o.z],
        // wie die Vertex-Farbe des Prozessor-Wegs (draw.rs corner_rgba): nichts unter 0, Alpha höchstens 1
        [(c[0] * tint[0]).max(0.0), (c[1] * tint[1]).max(0.0), (c[2] * tint[2]).max(0.0), (c[3] * gfx_alpha).max(0.0).min(1.0)],
        st.uv,
        form2,
    ]
}

// Radius der Kugel um den Ort des Keypoints, in der der Ring liegt (Raum der GFX)
pub fn ring_reach(r: &Ring, st: &crate::ring::RingState) -> f32 {
    let (a, b) = if crate::ring::shell(r) {
        ((r.radius * r.height).max(0.0).sqrt() * st.scale, r.height * st.scale)
    } else {
        (st.r_bot.abs().max(st.r_top.abs()), st.y_bot.abs().max(st.y_top.abs()))
    };
    (a * a + b * b).sqrt()
}

// G5: Zeile eines Blitzes (ltn.rs LtnState): 0 (erster Platz, Versatz seiner Daten hinter den Zeilen, Vierecke, LTN_MARK),
// 1 (Elementzeit ms, Schalter: 1 gebogen / 2 UseNormal / 4 UVExchg / 8 Schweif blendet aus, aktive Zeit ms, ms je Punkt),
// 2 - 4 Lage in der Welt, 5 Farbe (samt Alpha der GFX), 6 Bildkoordinaten, 7 (Breite Anfang, Ende, Mitte, Leben der Punkte ms)
pub fn ltn_row(l: &Lightning, st: &crate::ltn::LtnState, slots: usize, data_off: usize, gfx_alpha: f32, world: &Transform3D) -> [T4; EMIT_ROW] {
    let m = world.basis.rows;
    let o = world.origin;
    let c = st.color;
    let bent = crate::ltn::curved(l);
    let per = crate::ltn::grow_step(l);
    let flags = if bent { 1.0 } else { 0.0 } + if bent && l.lt(LT_USE_NORMAL) { 2.0 } else { 0.0 }
        + if l.has(EL_UV_EXCHG) { 4.0 } else { 0.0 } + if l.lt(LT_TAIL_FADE) && per > 0.0 { 8.0 } else { 0.0 };
    [
        [slots as f32, data_off as f32, (st.pairs - 1) as f32, LTN_MARK],
        [st.t_el, flags, st.lx_t, per],
        [m[0].x, m[0].y, m[0].z, o.x],
        [m[1].x, m[1].y, m[1].z, o.y],
        [m[2].x, m[2].y, m[2].z, o.z],
        [c[0].max(0.0), c[1].max(0.0), c[2].max(0.0), c[3] * gfx_alpha],
        st.uv,
        [l.width[0] * st.scale, l.width[1] * st.scale, l.width[2] * st.scale, crate::ltn::verts_life(l)],
    ]
}

// Daten eines Blitzes: (Alpha Anfang, Ende, Mitte, erster gezeigter Punkt), (Kamera im Raum der GFX bzw. Normal, Versatz unten),
// (Richtung am ersten Paar, Versatz oben), dann die Paare (ltn.rs points)
pub fn ltn_data(l: &Lightning, st: &crate::ltn::LtnState, path: &crate::ltn::Path, cam: [f32; 3], out: &mut Vec<T4>) {
    let side = crate::ltn::sides(l);
    let face = if crate::ltn::curved(l) && l.lt(LT_USE_NORMAL) { l.normal } else { cam };
    let at = out.len();
    out.push([l.alpha[0], l.alpha[1], l.alpha[2], st.first as f32]);
    out.push([face[0], face[1], face[2], side[0]]);
    out.push([0.0; 4]);
    let d = crate::ltn::points(l, st, path, cam, out);
    out[at + 2] = [d[0], d[1], d[2], side[1]];
}

// Kugel um einen Blitz samt halber Breite (Mitte, Radius) im Raum der GFX
pub fn ltn_sphere(l: &Lightning, st: &crate::ltn::LtnState, path: &crate::ltn::Path) -> (Vector3, f32) {
    let side = crate::ltn::sides(l);
    let wide = l.width.iter().fold(0.0f32, |a, w| a.max(w.abs())) * st.scale.abs() * side[0].abs().max(side[1].abs());
    if crate::ltn::curved(l) {
        return (Vector3::new(path.center[0], path.center[1], path.center[2]), path.radius + wide);
    }
    let (a, b) = (Vector3::new(st.vs[0], st.vs[1], st.vs[2]), Vector3::new(st.ve[0], st.ve[1], st.ve[2]));
    ((a + b) * 0.5, (b - a).length() * 0.5 + path.radius * st.amp.abs() + wide)
}

// Pfade der Blitze (Vorlage, Blitz, Anfang im Rauschen, Wellen) -> Punkte: gelten für alle Instanzen einer Vorlage und kehren bei
// jedem Durchlauf wieder. Zwei Hälften: ist die neue voll, wird sie zur alten; was noch gebraucht wird, wandert zurück - so
// rechnet nie ein Bild alle Pfade auf einmal neu
#[derive(Default)]
pub struct PathCache {
    new: HashMap<(u32, u32, u32, u32), crate::ltn::Path>,
    old: HashMap<(u32, u32, u32, u32), crate::ltn::Path>,
    pub built: i64, // je gerechnete Pfade
}

impl PathCache {
    pub fn get(&mut self, tpl: usize, index: usize, l: &Lightning, st: &crate::ltn::LtnState) -> &crate::ltn::Path {
        let key = (tpl as u32, index as u32, st.f_start.to_bits(), st.fwaves.to_bits());
        if !self.new.contains_key(&key) {
            let path = self.old.remove(&key).unwrap_or_else(|| {
                self.built += 1;
                crate::ltn::build_path(l, st.f_start, st.fwaves)
            });
            if self.new.len() >= PATHS_MAX {
                self.old = std::mem::take(&mut self.new);
            }
            self.new.insert(key, path);
        }
        &self.new[&key]
    }

    pub fn clear(&mut self) {
        self.new.clear();
        self.old.clear();
    }
}

// G5: Kugel um alle Punkte eines Gitters (Mitte, Radius) im Raum der Punkte - Hülle des Bündels und Reichweite der Vorlage
pub fn grid_sphere(g: &Grid) -> (Vector3, f32) {
    let points = if crate::grid::key_at(g, 0.0).is_some() { &g.keys } else { &g.points };
    let (mut lo, mut hi) = (Vector3::splat(f32::MAX), Vector3::splat(f32::MIN));
    for p in points {
        let v = Vector3::new(p[0], p[1], p[2]);
        lo = lo.coord_min(v);
        hi = hi.coord_max(v);
    }
    ((lo + hi) * 0.5, (hi - lo).length() * 0.5)
}

// G5: Zeile eines Elements der Kopien an Partikeln: 0 (erster Platz, Versatz des Blocks copies.rs, Vierecke, COPY_MARK), 1 (Versatz
// der Rahmen hinter den Zeilen, Vierecke je Kopie, 0, 0)
pub fn copy_row(slots: usize, prog: i32, copies: usize, quads: usize, frames: usize) -> [T4; EMIT_ROW] {
    let mut r = [[0.0; 4]; EMIT_ROW];
    r[0] = [slots as f32, prog as f32, (copies * quads) as f32, COPY_MARK];
    r[1] = [frames as f32, quads as f32, 0.0, 0.0];
    r
}

// Kugel um Punkte (Mitte, Radius)
fn sphere(points: impl Iterator<Item = [f32; 3]>) -> (Vector3, f32) {
    let (mut lo, mut hi) = (Vector3::splat(f32::MAX), Vector3::splat(f32::MIN));
    for p in points {
        let v = Vector3::new(p[0], p[1], p[2]);
        lo = lo.coord_min(v);
        hi = hi.coord_max(v);
    }
    if lo.x > hi.x {
        return (Vector3::ZERO, 0.0);
    }
    ((lo + hi) * 0.5, (hi - lo).length() * 0.5)
}

// G5: Block eines Bands 110 (ribbon.rs Table), die Kugel um alle Stücke, Abstand zum Zeichnen und Anfang: (Abstand der Tabelle s,
// Abstände, SegLife s, 1 = UVExchg), (Dauer der Tabelle s, davon wiederholt s, Texel je Stück, 0), Farbe, dann je Stück (Ecke
// OrgPos1, 0), (Ecke OrgPos2, 0), bei wechselnder Farbe auch (Farbe). None: es zeichnet nie etwas
pub struct RibbonBlock {
    pub data: Vec<T4>,
    pub center: Vector3,
    pub radius: f32,
    pub step: f32, // ribbon.rs table_step
    pub from: f32, // Table::from
}

pub fn ribbon_block(r: &Ribbon, global_loop: f32) -> Option<RibbonBlock> {
    let t = crate::ribbon::build_table(r, global_loop)?;
    let first = t.pieces[0].color;
    let plain = t.pieces.iter().all(|p| p.color == first);
    let stride = if plain { 2 } else { 3 };
    let mut o: Vec<T4> = Vec::with_capacity(3 + t.pieces.len() * stride);
    o.push([t.step(), f(t.pieces.len() as u32 - 1), (r.seg_life * 0.001).max(0.001), if r.has(EL_UV_EXCHG) { 1.0 } else { 0.0 }]);
    o.push([t.cover, t.wrap, stride as f32, 0.0]);
    o.push(first);
    for p in &t.pieces {
        o.push([p.ends[0][0], p.ends[0][1], p.ends[0][2], 0.0]);
        o.push([p.ends[1][0], p.ends[1][1], p.ends[1][2], 0.0]);
        if !plain {
            o.push(p.color);
        }
    }
    let (center, radius) = sphere(t.pieces.iter().flat_map(|p| p.ends));
    Some(RibbonBlock { data: o, center, radius, step: crate::ribbon::table_step(&t), from: t.from })
}

// G5: Zeile eines Bands: 0 (erster Platz, Versatz des Blocks, Vierecke, RIBBON_MARK), 1 (Elementzeit ms, Alpha der GFX,
// Versatz und Proben der Lage-Geschichte), 2 - 4 Lage in der Welt, 5 (Anfang des gezeigten Stücks, Kopf, Schwanz in s, Abstand
// der Teilungen), 6 Bildkoordinaten (u * x + y, v * z + w), 7 (erste Teilung, wie viele, 0, 0)
pub fn ribbon_row(w: &crate::ribbon::Window, step: f32, uv: T4, slots: usize, off: i32, gfx_alpha: f32, trail: (f32, f32),
                  world: &Transform3D) -> [T4; EMIT_ROW] {
    let r = world.basis.rows;
    let o = world.origin;
    [
        [slots as f32, off as f32, (w.inner + 1) as f32, RIBBON_MARK],
        [w.t_el, gfx_alpha, trail.0, trail.1],
        [r[0].x, r[0].y, r[0].z, o.x],
        [r[1].x, r[1].y, r[1].z, o.y],
        [r[2].x, r[2].y, r[2].z, o.z],
        [w.lo, w.head, w.tail, step],
        uv,
        [w.first as f32, w.inner as f32, 0.0, 0.0],
    ]
}

// G5: Block der Bänder an Partikeln (ptrail.rs): 0 (Versatz des Partikel-Blocks, Schalter: 1 UVExchg / 2 V rückwärts / 4 immer
// fein / 8 Emitter steht, SegLife s, Bildhöhe), 1 (Mitte, U an OrgPos1), 2 (halbe Breite, U an OrgPos2), 3 (Abstand der Stücke
// fein, Stücke je Partikel fein, Abstand grob, Stücke grob)
pub fn trail_block(rb: &Ribbon, p: &Particle, prog_off: i32) -> Vec<T4> {
    use crate::ptrail::{bends, fixed, pieces, step};
    let (cols, rows) = (rb.tex_col.max(1.0), rb.tex_row.max(1.0));
    let (tw, th) = if rb.has(EL_TILE) { (cols, rows) } else { (1.0 / cols, 1.0 / rows) };
    let (us, ue) = if rb.has(EL_U_REV) { (tw, 0.0) } else { (0.0, tw) };
    let flags = if rb.has(EL_UV_EXCHG) { 1.0 } else { 0.0 } + if rb.has(EL_V_REV) { 2.0 } else { 0.0 }
        + if bends(p) { 4.0 } else { 0.0 } + if fixed(p) { 8.0 } else { 0.0 };
    let mid = |k: usize| (rb.org1[k] + rb.org2[k]) * 0.5;
    let half = |k: usize| (rb.org2[k] - rb.org1[k]) * 0.5;
    vec![
        [prog_off as f32, flags, (rb.seg_life * 0.001).max(0.001), th],
        [mid(0), mid(1), mid(2), us],
        [half(0), half(1), half(2), ue],
        [step(rb, p, true), pieces(rb, p, true) as f32, step(rb, p, false), pieces(rb, p, false) as f32],
    ]
}

// G5: Zeile der Bänder an Partikeln: 0 (erster Platz, Versatz des Blocks, Vierecke, TRAIL_MARK), 1 (Zeit seit StartTime s, letzte
// Emission, Alpha der GFX, Maßstab der GFX), 2 - 4 Lage in der Welt, 5 (Emitter jetzt: Ort, Scale), 6 Drehung, 7 (Rad_2D, Alpha,
// Versatz und Proben der Lage-Geschichte)
#[allow(clippy::too_many_arguments)]
pub fn trail_row(t_now: f32, emitted: f32, en: &crate::peval::Emitter, slots: usize, quads: usize, off: i32, gfx_alpha: f32,
                 g_scale: f32, trail: (f32, f32), world: &Transform3D) -> [T4; EMIT_ROW] {
    let r = world.basis.rows;
    let o = world.origin;
    [
        [slots as f32, off as f32, quads as f32, TRAIL_MARK],
        [t_now, emitted - 1.0, gfx_alpha, if g_scale.abs() > 0.000001 { g_scale } else { 1.0 }],
        [r[0].x, r[0].y, r[0].z, o.x],
        [r[1].x, r[1].y, r[1].z, o.y],
        [r[2].x, r[2].y, r[2].z, o.z],
        [en.pos[0], en.pos[1], en.pos[2], en.scale],
        en.rot,
        [en.rad, en.alpha, trail.0, trail.1],
    ]
}

// G1: Block eines Partikel-Elements (Aufbau muss PARTICLE_SHADER in fw_gfx.gd entsprechen)
pub fn particle_block(p: &Particle) -> Vec<T4> {
    let mut o: Vec<T4> = Vec::with_capacity(P_HEAD + (p.ctrls.len() + p.affectors.len()) * P_CTRL + p.orbits.len() * P_ORBIT);
    o.push([f(p.kind), f(p.flags), f(p.pflags), f(p.seed)]); // 0
    o.push([p.start, p.total, p.repeat, p.delay]); // 1
    o.push([f(p.pool), p.rate, p.ttl, p.quota]); // 2
    o.push([p.kp0_pos[0], p.kp0_pos[1], p.kp0_pos[2], p.kp0_scale]); // 3
    o.push(p.kp0_dir); // 4
    o.push([p.kp0_rad, p.kp0_alpha, p.speed, p.par_acc]); // 5
    o.push([p.acc_dir[0], p.acc_dir[1], p.acc_dir[2], p.acc]); // 6
    o.push([p.axis_pos[0], p.axis_pos[1], p.axis_pos[2], p.angle]); // 7
    o.push([p.scale_min, p.scale_max, p.rot_min, p.rot_max]); // 8
    o.push(p.col_min); // 9
    o.push(p.col_max); // 10
    o.push(p.par_ini); // 11
    o.push([p.area[0], p.area[1], p.area[2], p.drag_pow]); // 12
    o.push([p.alpha_seg, p.beta_seg, p.avg_ring, p.avg_cycle]); // 13
    o.push([p.width, p.height, p.org1, p.org2]); // 14
    o.push([p.zoff, p.tex_row, p.tex_col, p.tex_interval]); // 15
    o.push([p.speed1, p.speed2, f(p.ctrls.len() as u32), f(p.orbits.len() as u32)]); // 16
    // 17: Affectors; BindEle an ungebundenen Partikeln: Proben und Abstand (ms) der Tabelle hinter der Kurve (bind.rs emit_table)
    let n_tab = (p.bind_table.len() / 2) as f32;
    // 17.w: Keypoints mit Pfad 110 (S3g, path_block hinter der Tabelle)
    o.push([f(p.affectors.len() as u32), n_tab, if n_tab > 0.0 { p.bind_dt } else { 0.0 }, f(p.path.len() as u32)]); // 17
    o.push([p.radius, f((p.curve.len() / 2) as u32), p.avg_seg, p.avg_steps]); // 18: Kurven-Emitter 125
    for c in &p.ctrls {
        ctrl_texels(&mut o, c);
    }
    for b in &p.orbits {
        o.push([f(b.ty), b.start, b.end, b.base]);
        o.push([b.dur, b.vel, b.acc, 0.0]);
        o.push([b.pos[0], b.pos[1], b.pos[2], 0.0]);
        o.push([b.axis[0], b.axis[1], b.axis[2], 0.0]);
    }
    for c in &p.affectors {
        ctrl_texels(&mut o, c);
    }
    o.extend_from_slice(&p.curve); // 125: je Kurvenpunkt (Ort, Anteil), (Richtung, 0)
    o.extend_from_slice(&p.bind_table); // BindEle, IsBind 0: je Probe (Ort, 0), Drehung
    path_block(&mut o, &p.path);
    o
}

// S3g: Pfad-Keypoints des Emitters für path_pose (PARTICLE_SHADER) wie kpeval.rs evaluate, nur Ort und Richtung: je Keypoint
// (TimeSpan ms, Interp, Anzahl CtrlMethods, 0), (Ort, 0), Richtung, je CtrlMethod für den Ort (100, 102 - 104, 110 in der
// Reihenfolge der Datei) (Art, Start, Ende, Vel), (a.xyz, Acc), b (110: Platz der Kurve ab dem Block, Punkte, CalcDir, 0);
// dahinter die Kurven, je Punkt (Ort, Anteil der Bogenlänge), Ausrichtung
fn path_block(o: &mut Vec<T4>, kps: &[KeyPoint]) {
    let moves = |c: &&CtrlEntry| matches!(c.ty, 100 | 102 | 103 | 104 | 110);
    let head: usize = kps.iter().map(|k| 3 + k.ctrls.iter().filter(moves).count() * 3).sum();
    let mut curves: Vec<T4> = Vec::new();
    for k in kps {
        let n = k.ctrls.iter().filter(moves).count();
        o.push([k.span, f(k.interp), f(n as u32), 0.0]);
        o.push([k.pos[0], k.pos[1], k.pos[2], 0.0]);
        o.push(k.dir);
        for c in k.ctrls.iter().filter(moves) {
            o.push([f(c.ty), c.start, c.end, c.vel]);
            o.push([c.a[0], c.a[1], c.a[2], c.acc]);
            let mut b = c.b;
            if c.ty == 110 {
                match k.curves.get(c.b[0] as usize) {
                    Some(cv) => {
                        b = [f((head + curves.len()) as u32), f(cv.points.len() as u32), c.b[2], 0.0];
                        for j in 0..cv.points.len() {
                            let pt = cv.points[j];
                            curves.push([pt[0], pt[1], pt[2], cv.ratios.get(j).copied().unwrap_or(0.0)]);
                            curves.push(cv.quats.get(j).copied().unwrap_or([0.0, 0.0, 0.0, 1.0]));
                        }
                    }
                    None => b = [0.0; 4],
                }
            }
            o.push(b);
        }
    }
    o.extend_from_slice(&curves);
}

// Wachsende RGBA32F-Textur aus Texeln (W je Zeile); die ImageTexture behält ihre RID, solange die Größe gleich bleibt
pub struct DataTex {
    pub w: usize,
    pub data: Vec<T4>,
    pub tex: Option<Gd<ImageTexture>>,
    rows: usize,
    pub replaced: bool, // neue Textur (Materialien brauchen den neuen Wert)
}

impl DataTex {
    pub fn new(w: usize) -> DataTex {
        DataTex { w, data: Vec::new(), tex: None, rows: 0, replaced: false }
    }

    // Inhalt hochladen (rows = so viele Zeilen wie nötig, mindestens min_rows; wächst in Zweierpotenzen)
    pub fn upload(&mut self, min_rows: usize) {
        let need = self.data.len().div_ceil(self.w).max(min_rows).max(1);
        let rows = if need <= self.rows { self.rows } else { need.next_power_of_two() };
        let mut bytes = PackedByteArray::new();
        bytes.resize(rows * self.w * 16);
        {
            let s = bytes.as_mut_slice();
            for (i, t) in self.data.iter().enumerate() {
                for k in 0..4 {
                    s[i * 16 + k * 4..i * 16 + k * 4 + 4].copy_from_slice(&t[k].to_le_bytes());
                }
            }
        }
        let Some(img) = Image::create_from_data(self.w as i32, rows as i32, false, ImgFormat::RGBAF, &bytes) else {
            return;
        };
        match &mut self.tex {
            Some(t) if rows == self.rows => t.update(&img),
            _ => {
                self.tex = ImageTexture::create_from_image(&img);
                self.rows = rows;
                self.replaced = true;
            }
        }
    }

    pub fn free(&mut self) {
        self.tex = None;
        self.data.clear();
        self.rows = 0;
    }
}

// G3: Bündel der GPU-Partikel eines Materials (MultiMesh aus einem Viereck, Instanz im Szenario der Welt)
pub struct PBatch {
    pub material: Gd<Material>,
    pub mm: Rid,
    pub inst: Rid,
    pub cap: usize,           // angelegte Instanzen (Plätze)
    pub rows: Vec<T4>,        // Emitter-Zeilen dieses Bilds
    pub slots: usize,         // Plätze dieses Bilds
    pub lo: [f32; 3],
    pub hi: [f32; 3],
    pub shown: bool,
}

impl PBatch {
    pub fn new(material: Gd<Material>, scenario: Rid, quad: Rid) -> PBatch {
        let mut rs = RenderingServer::singleton();
        let mm = rs.multimesh_create();
        rs.multimesh_set_mesh(mm, quad);
        let inst = rs.instance_create2(mm, scenario);
        rs.instance_geometry_set_material_override(inst, material.get_rid());
        rs.instance_geometry_set_cast_shadows_setting(inst, ShadowCastingSetting::OFF);
        rs.instance_set_visible(inst, false);
        PBatch { material, mm, inst, cap: 0, rows: Vec::new(), slots: 0, lo: [f32::MAX; 3], hi: [f32::MIN; 3], shown: false }
    }

    pub fn begin(&mut self) {
        self.rows.clear();
        self.slots = 0;
        self.lo = [f32::MAX; 3];
        self.hi = [f32::MIN; 3];
    }

    // Hülle um eine Kugel erweitern (Welt)
    pub fn grow_bounds(&mut self, c: Vector3, r: f32) {
        let c = [c.x, c.y, c.z];
        for a in 0..3 {
            self.lo[a] = self.lo[a].min(c[a] - r);
            self.hi[a] = self.hi[a].max(c[a] + r);
        }
    }

    // Hülle um eine Schachtel erweitern (Welt)
    pub fn grow_box(&mut self, lo: [f32; 3], hi: [f32; 3]) {
        for a in 0..3 {
            self.lo[a] = self.lo[a].min(lo[a]);
            self.hi[a] = self.hi[a].max(hi[a]);
        }
    }

    // Plätze anlegen, Anzahl, Hülle, Bündel-Werte des Materials (erste Zeile, Anzahl Zeilen) -> 1, wenn gezeichnet
    pub fn flush(&mut self, rs: &mut Gd<RenderingServer>, first_row: usize) -> i64 {
        let n = self.slots;
        if n == 0 {
            if self.shown {
                rs.instance_set_visible(self.inst, false);
                rs.multimesh_set_visible_instances(self.mm, 0);
                self.shown = false;
            }
            return 0;
        }
        if n > self.cap {
            let cap = n.next_power_of_two().max(MIN_INSTANCES);
            rs.multimesh_allocate_data_ex(self.mm, cap as i32, MultimeshTransformFormat::TRANSFORM_3D).done();
            self.cap = cap;
        }
        rs.multimesh_set_visible_instances(self.mm, n as i32);
        let aabb = Aabb::new(Vector3::new(self.lo[0], self.lo[1], self.lo[2]),
            Vector3::new(self.hi[0] - self.lo[0], self.hi[1] - self.lo[1], self.hi[2] - self.lo[2]));
        rs.multimesh_set_custom_aabb(self.mm, aabb);
        let m = self.material.get_rid();
        rs.material_set_param(m, "fw_first", &(first_row as i32).to_variant());
        rs.material_set_param(m, "fw_rows", &((self.rows.len() / EMIT_ROW) as i32).to_variant());
        if !self.shown {
            rs.instance_set_visible(self.inst, true);
            self.shown = true;
        }
        1
    }

    pub fn free(&mut self) {
        let mut rs = RenderingServer::singleton();
        rs.free_rid(self.inst);
        rs.free_rid(self.mm);
    }
}

// Viereck des MultiMesh: Ecken über UV (0,0) (1,0) (1,1) (0,1) = oben links, oben rechts, unten rechts, unten links
pub fn quad_mesh() -> Rid {
    let mut rs = RenderingServer::singleton();
    let mesh = rs.mesh_create();
    let mut verts = PackedVector3Array::new();
    let mut uvs = PackedVector2Array::new();
    for (x, y) in [(0.0, 0.0), (1.0, 0.0), (1.0, 1.0), (0.0, 1.0)] {
        verts.push(Vector3::new(x - 0.5, 0.5 - y, 0.0));
        uvs.push(Vector2::new(x, y));
    }
    let idx = PackedInt32Array::from(&[0, 1, 2, 0, 2, 3]);
    let mut arrays = VarArray::new();
    use godot::classes::rendering_server::{ArrayType, PrimitiveType};
    arrays.resize(ArrayType::MAX.ord() as usize, &Variant::nil());
    arrays.set(ArrayType::VERTEX.ord() as usize, &verts.to_variant());
    arrays.set(ArrayType::TEX_UV.ord() as usize, &uvs.to_variant());
    arrays.set(ArrayType::INDEX.ord() as usize, &idx.to_variant());
    rs.mesh_add_surface_from_arrays(mesh, PrimitiveType::TRIANGLES, &arrays);
    mesh
}
