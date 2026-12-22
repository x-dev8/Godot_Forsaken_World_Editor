// Flächen einer übersetzten GFX zeichnen - geteilt von FwGfxPlayer (player.rs, ein Knoten je GFX) und FwGfxManager
// (manager.rs, Instanzen ohne Knoten). Ein ArrayMesh je gezeichneter GFX: je Decal eine Fläche (Surface, 4 Ecken, beim
// Kreuz 102 8) mit dynamischen Puffern; je Bild rechnet eval.rs Ecken, Bildkoordinaten und Farbe auf der CPU, write()
// schreibt sie in die vorhandenen Puffer (RenderingServer.mesh_surface_update_*_region) - keine Speicher-Anforderung beim
// Abspielen.
// Farbe: COLOR (RGBA8, 0..1) mal UV2.x (Helligkeit über 1, z.B. CtrlType 105 / 107), damit nichts abgeschnitten wird.
// GFX-Alpha steckt im Alpha der Vertex-Farbe (wie ALPHA *= GFX_Alpha der Knoten-Shader); bis HIDE_ALPHA zeichnet die GFX gar
// nicht (A3DGFXEx::Render, gfx_parser.gd HIDE_ALPHA). So teilen sich alle Kopien einer GFX die Materialien.

use godot::classes::mesh::{ArrayType, PrimitiveType};
use godot::classes::rendering_server::ArrayFormat as RsFormat;
use godot::classes::{ArrayMesh, RenderingServer};
use godot::prelude::*;

use crate::eval::{self, Quad};
use crate::peval::{self, Cam};
use crate::program::{Program, Ribbon, EL_NO_FADE, RB_DUMMY, RB_LTN, RB_PHYS};

pub const HIDE_ALPHA: f32 = 0.05;

#[derive(Clone, Default)]
pub struct Layout {
    pub corners: usize,
    v_stride: usize,
    v_off: usize,
    a_stride: usize,
    color_off: usize,
    uv_off: usize,
    uv2_off: usize,
    pub shown: bool,
    pub ok: bool, // Aufbau wie erwartet (Position f32 x 3, Farbe RGBA8, UV / UV2 f32 x 2), sonst wird die Fläche nicht beschrieben
}

// Platz eines Bands in Vierecken: das Stück eines Bands bzw. die Bänder aller Partikel (RB_DUMMY)
pub fn ribbon_cap(p: &Program, r: &Ribbon) -> usize {
    if r.rflags & RB_DUMMY != 0 {
        p.particles.get(r.emitter as usize).map(|q| crate::ptrail::max_quads(r, q)).unwrap_or(0)
    } else if r.rflags & RB_LTN != 0 {
        crate::ltrail::max_quads(r)
    } else if r.rflags & RB_PHYS != 0 {
        crate::phys::max_quads(r)
    } else {
        crate::ribbon::max_quads(r, p.global_loop)
    }
}

// Vierecke eines Bands, das selbst zeichnet: 110 (ribbon.rs), Blitz-Schweif 180 (ltrail.rs) oder Physik-Partikel 220 (phys.rs,
// axes = Rechts und Oben der Kamera im Raum der GFX, grid.rs cam_axes)
#[allow(clippy::too_many_arguments)]
pub fn own_ribbon_quads(r: &Ribbon, active: f32, global_loop: f32, g_scale: f32, axes: &[[f32; 3]; 2], gfx_alpha: f32,
                        trail: Option<&crate::peval::Trail>, q: &mut Quad, out: &mut dyn FnMut(&Quad)) {
    if r.rflags & RB_LTN != 0 {
        crate::ltrail::ltn_trail_quads(r, active, global_loop, g_scale, gfx_alpha, trail, q, out);
    } else if r.rflags & RB_PHYS != 0 {
        crate::phys::phys_quads(r, active, global_loop, g_scale, axes, gfx_alpha, q, out);
    } else {
        crate::ribbon::ribbon_quads(r, active, global_loop, gfx_alpha, trail, q, out);
    }
}

// Rechnet der Effekt-Manager das Band in seinem Partikel-Shader (G5)? 180 und 220 bleiben auf dem Prozessor (je < 40 GFX)
pub fn ribbon_on_gpu(p: &Program, r: &Ribbon) -> bool {
    if r.rflags & RB_DUMMY != 0 {
        p.particles.get(r.emitter as usize).map(crate::ptrail::on_gpu).unwrap_or(false)
    } else {
        crate::ribbon::on_gpu(r)
    }
}

// Länge der Lage-Geschichte für ein Band mit Bind 0 in s: SegLife, beim Blitz-Schweif dazu die Kette vor dem ältesten Punkt
pub fn ribbon_history_s(r: &Ribbon) -> f32 {
    let chain = if r.rflags & RB_LTN != 0 { crate::ltrail::CHAIN as f32 * crate::ltrail::TICK_MS } else { 0.0 };
    (r.seg_life + chain) / 1000.0
}

// Vierecke eines Bands ohne Lage-Geschichte, auch der Bänder an Partikeln (Maßstab der GFX 1)
#[allow(clippy::too_many_arguments)]
pub fn any_ribbon_quads(p: &Program, r: &Ribbon, active: f32, global_loop: f32, axes: &[[f32; 3]; 2], gfx_alpha: f32, q: &mut Quad,
                        out: &mut dyn FnMut(&Quad)) {
    if r.rflags & RB_DUMMY != 0 {
        if let Some(part) = p.particles.get(r.emitter as usize) {
            crate::ptrail::trail_quads(r, part, active, global_loop, 1.0, gfx_alpha, None, q, out);
        }
    } else {
        own_ribbon_quads(r, active, global_loop, 1.0, axes, gfx_alpha, None, q, out);
    }
}

// Netz mit einer Fläche je Decal und je Partikel-Element (Pool-Größe Vierecke) -> (Netz, Aufbau je Fläche, Fehler oder "")
pub fn build_mesh(p: &Program) -> (Gd<ArrayMesh>, Vec<Layout>, String) {
    let mut mesh = ArrayMesh::new_gd();
    let mut layouts = Vec::with_capacity(p.decals.len() + p.particles.len());
    let mut error = String::new();
    let rs = RenderingServer::singleton();
    let sizes: Vec<usize> = p.decals.iter().map(|d| if d.kind == 102 { 8 } else { 4 })
        .chain(p.particles.iter().map(|q| (q.pool.max(1) as usize) * 4))
        .chain(p.rings.iter().map(|r| (if r.sects == 0 { crate::ring::DEFAULT_SECTS } else { r.sects }) as usize * 4))
        .chain(p.ribbons.iter().map(|r| ribbon_cap(p, r).max(1) * 4))
        .chain(p.grids.iter().map(|g| crate::grid::max_quads(g).max(1) * 4))
        .chain(p.lightnings.iter().map(|l| crate::ltn::max_quads(l).max(1) * 4))
        .collect();
    for corners in sizes {
        let mut verts = PackedVector3Array::new();
        let mut uvs = PackedVector2Array::new();
        let mut cols = PackedColorArray::new();
        let mut idx = PackedInt32Array::new();
        for _ in 0..corners {
            verts.push(Vector3::ZERO);
            uvs.push(Vector2::ZERO);
            cols.push(Color::WHITE);
        }
        for q in 0..corners / 4 {
            let b = (q * 4) as i32;
            for k in [0, 1, 2, 0, 2, 3] {
                idx.push(b + k);
            }
        }
        let mut arrays = VarArray::new();
        arrays.resize(ArrayType::MAX.ord() as usize, &Variant::nil());
        arrays.set(ArrayType::VERTEX.ord() as usize, &verts.to_variant());
        arrays.set(ArrayType::TEX_UV.ord() as usize, &uvs.to_variant());
        arrays.set(ArrayType::TEX_UV2.ord() as usize, &uvs.to_variant());
        arrays.set(ArrayType::COLOR.ord() as usize, &cols.to_variant());
        arrays.set(ArrayType::INDEX.ord() as usize, &idx.to_variant());
        mesh.add_surface_from_arrays_ex(PrimitiveType::TRIANGLES, &arrays)
            .flags(godot::classes::mesh::ArrayFormat::FLAG_USE_DYNAMIC_UPDATE)
            .done();
        let s = mesh.get_surface_count() - 1;
        let fmt = RsFormat::from_ord(mesh.surface_get_format(s).ord());
        let n = corners as i32;
        let mut l = Layout {
            corners,
            v_stride: rs.mesh_surface_get_format_vertex_stride(fmt, n) as usize,
            v_off: rs.mesh_surface_get_format_offset(fmt, n, ArrayType::VERTEX.ord()) as usize,
            a_stride: rs.mesh_surface_get_format_attribute_stride(fmt, n) as usize,
            color_off: rs.mesh_surface_get_format_offset(fmt, n, ArrayType::COLOR.ord()) as usize,
            uv_off: rs.mesh_surface_get_format_offset(fmt, n, ArrayType::TEX_UV.ord()) as usize,
            uv2_off: rs.mesh_surface_get_format_offset(fmt, n, ArrayType::TEX_UV2.ord()) as usize,
            shown: true,
            ok: false,
        };
        l.ok = l.v_off + 12 <= l.v_stride
            && l.uv_off == l.color_off + 4 // Farbe als RGBA8
            && l.color_off + 4 <= l.a_stride
            && l.uv_off + 8 <= l.a_stride
            && l.uv2_off + 8 <= l.a_stride;
        if !l.ok && error.is_empty() {
            error = format!("unerwarteter Aufbau der Fläche (Vertex {} / {}, Attribute {} / {} / {} / {})",
                l.v_off, l.v_stride, l.color_off, l.uv_off, l.uv2_off, l.a_stride);
        }
        layouts.push(l);
    }
    (mesh, layouts, error)
}

// Arbeitsspeicher fürs Schreiben (einmal je Abspieler / Manager, wächst bis zur größten Fläche)
#[derive(Default)]
pub struct Writer {
    pub quad: Quad,
    vbuf: Vec<u8>,
    abuf: Vec<u8>,
}

pub struct Frame {
    pub active: f32,      // GFX-Zeit in ms
    pub global_loop: f32, // GlobalLoopTime (beim Einmal-Abspielen NO_LOOP_MS)
    pub cam: [f32; 3],    // Kamera im Raum der GFX
    pub gfx_alpha: f32,   // DefaultAlpha * Alpha des Spiels (* Ausblenden)
    pub fading: bool,     // Ausblenden läuft: Elemente mit CanDoFadeOut 0 sind weg
    pub world: Transform3D,          // Lage der GFX in der Welt (Partikel: Billboards, Maßstab)
    pub cam_xf: Option<Transform3D>, // Kamera in der Welt (Partikel)
}

impl Writer {
    // Alle Flächen für ein Bild schreiben -> Hülle der sichtbaren Ecken (Raum der GFX)
    pub fn write(&mut self, rid: Rid, p: &Program, layouts: &mut [Layout], f: &Frame) -> Aabb {
        let mut rs = RenderingServer::singleton();
        let mut lo = [f32::MAX; 3];
        let mut hi = [f32::MIN; 3];
        let hidden = f.gfx_alpha <= HIDE_ALPHA;
        for (i, d) in p.decals.iter().enumerate() {
            let l = layouts[i].clone();
            if !l.ok {
                continue;
            }
            if hidden || (f.fading && d.has(EL_NO_FADE)) {
                self.quad.visible = false;
            } else {
                eval::evaluate(d, f.active, f.global_loop, f.cam, &mut self.quad);
                self.quad.color[3] *= f.gfx_alpha;
            }
            let q = &self.quad;
            if !q.visible && !l.shown {
                continue; // schon leer
            }
            self.vbuf.clear();
            self.vbuf.resize(l.v_stride * l.corners, 0);
            self.abuf.clear();
            self.abuf.resize(l.a_stride * l.corners, 0);
            if q.visible {
                let c = q.color;
                let bright = c[0].max(c[1]).max(c[2]).max(1.0);
                let rgba = [c[0] / bright, c[1] / bright, c[2] / bright, c[3]]
                    .map(|v| (v.clamp(0.0, 1.0) * 255.0).round() as u8);
                for k in 0..l.corners {
                    let v = q.pos[k];
                    for a in 0..3 {
                        lo[a] = lo[a].min(v[a]);
                        hi[a] = hi[a].max(v[a]);
                    }
                    let vo = k * l.v_stride + l.v_off;
                    for a in 0..3 {
                        self.vbuf[vo + a * 4..vo + a * 4 + 4].copy_from_slice(&v[a].to_le_bytes());
                    }
                    let ao = k * l.a_stride;
                    self.abuf[ao + l.color_off..ao + l.color_off + 4].copy_from_slice(&rgba);
                    let uv = q.uv[k % 4];
                    self.abuf[ao + l.uv_off..ao + l.uv_off + 4].copy_from_slice(&uv[0].to_le_bytes());
                    self.abuf[ao + l.uv_off + 4..ao + l.uv_off + 8].copy_from_slice(&uv[1].to_le_bytes());
                    let u2 = uv2_of(q, k, bright);
                    self.abuf[ao + l.uv2_off..ao + l.uv2_off + 4].copy_from_slice(&u2[0].to_le_bytes());
                    self.abuf[ao + l.uv2_off + 4..ao + l.uv2_off + 8].copy_from_slice(&u2[1].to_le_bytes()); // S3f: Elementzeit (Pixel-Shader)
                }
            }
            // unsichtbar: alle Ecken auf 0 -> Dreiecke ohne Fläche
            rs.mesh_surface_update_vertex_region(rid, i as i32, 0, &PackedByteArray::from(self.vbuf.as_slice()));
            rs.mesh_surface_update_attribute_region(rid, i as i32, 0, &PackedByteArray::from(self.abuf.as_slice()));
            layouts[i].shown = q.visible;
        }
        // Partikel: Vierecke in Weltkoordinaten (peval.rs), zurück in den Raum der GFX
        let nd = p.decals.len();
        if !p.particles.is_empty() {
            let cam = Cam::from(f.cam_xf);
            let inv = f.world.affine_inverse();
            for (j, part) in p.particles.iter().enumerate() {
                let l = layouts[nd + j].clone();
                if !l.ok {
                    continue;
                }
                let cap = l.corners / 4;
                self.vbuf.clear();
                self.vbuf.resize(l.v_stride * l.corners, 0);
                self.abuf.clear();
                self.abuf.resize(l.a_stride * l.corners, 0);
                let mut n = 0usize;
                if !hidden && !(f.fading && part.has(EL_NO_FADE)) && !part.pa(crate::program::PA_DUMMY) {
                    let (vbuf, abuf) = (&mut self.vbuf, &mut self.abuf);
                    let mut q = Quad::default();
                    peval::particle_quads(part, f.active, f.global_loop, &f.world, &cam, f.gfx_alpha, None, &mut q, &mut |qd: &Quad| {
                        if n >= cap {
                            return;
                        }
                        let c = qd.color;
                        let bright = c[0].max(c[1]).max(c[2]).max(1.0);
                        let rgba = [c[0] / bright, c[1] / bright, c[2] / bright, c[3]].map(|v| (v.clamp(0.0, 1.0) * 255.0).round() as u8);
                        for k in 0..4 {
                            let w = inv * Vector3::new(qd.pos[k][0], qd.pos[k][1], qd.pos[k][2]);
                            let v = [w.x, w.y, w.z];
                            for a in 0..3 {
                                lo[a] = lo[a].min(v[a]);
                                hi[a] = hi[a].max(v[a]);
                            }
                            let vo = (n * 4 + k) * l.v_stride + l.v_off;
                            for a in 0..3 {
                                vbuf[vo + a * 4..vo + a * 4 + 4].copy_from_slice(&v[a].to_le_bytes());
                            }
                            let ao = (n * 4 + k) * l.a_stride;
                            abuf[ao + l.color_off..ao + l.color_off + 4].copy_from_slice(&rgba);
                            abuf[ao + l.uv_off..ao + l.uv_off + 4].copy_from_slice(&qd.uv[k][0].to_le_bytes());
                            abuf[ao + l.uv_off + 4..ao + l.uv_off + 8].copy_from_slice(&qd.uv[k][1].to_le_bytes());
                            let u2 = uv2_of(qd, k, bright);
                            abuf[ao + l.uv2_off..ao + l.uv2_off + 4].copy_from_slice(&u2[0].to_le_bytes());
                            abuf[ao + l.uv2_off + 4..ao + l.uv2_off + 8].copy_from_slice(&u2[1].to_le_bytes()); // S3f: Elementzeit (Pixel-Shader)
                        }
                        n += 1;
                    });
                }
                if n == 0 && !l.shown {
                    continue;
                }
                rs.mesh_surface_update_vertex_region(rid, (nd + j) as i32, 0, &PackedByteArray::from(self.vbuf.as_slice()));
                rs.mesh_surface_update_attribute_region(rid, (nd + j) as i32, 0, &PackedByteArray::from(self.abuf.as_slice()));
                layouts[nd + j].shown = n > 0;
            }
        }
        // Ringe 140 (G8a): Vierecke schon im Raum der GFX
        let nr = nd + p.particles.len();
        for (j, ring) in p.rings.iter().enumerate() {
            let l = layouts[nr + j].clone();
            if !l.ok {
                continue;
            }
            let cap = l.corners / 4;
            self.vbuf.clear();
            self.vbuf.resize(l.v_stride * l.corners, 0);
            self.abuf.clear();
            self.abuf.resize(l.a_stride * l.corners, 0);
            let mut n = 0usize;
            if !hidden && !(f.fading && ring.has(EL_NO_FADE)) {
                let (vbuf, abuf) = (&mut self.vbuf, &mut self.abuf);
                let mut q = Quad::default();
                crate::ring::ring_quads(ring, f.active, f.global_loop, f.gfx_alpha, [1.0; 3], &mut q, &mut |qd: &Quad| {
                    if n >= cap {
                        return;
                    }
                    let c = qd.color;
                    let bright = c[0].max(c[1]).max(c[2]).max(1.0);
                    let rgba = [c[0] / bright, c[1] / bright, c[2] / bright, c[3]].map(|v| (v.clamp(0.0, 1.0) * 255.0).round() as u8);
                    for k in 0..4 {
                        let v = qd.pos[k];
                        for a in 0..3 {
                            lo[a] = lo[a].min(v[a]);
                            hi[a] = hi[a].max(v[a]);
                        }
                        let vo = (n * 4 + k) * l.v_stride + l.v_off;
                        for a in 0..3 {
                            vbuf[vo + a * 4..vo + a * 4 + 4].copy_from_slice(&v[a].to_le_bytes());
                        }
                        let ao = (n * 4 + k) * l.a_stride;
                        abuf[ao + l.color_off..ao + l.color_off + 4].copy_from_slice(&rgba);
                        abuf[ao + l.uv_off..ao + l.uv_off + 4].copy_from_slice(&qd.uv[k][0].to_le_bytes());
                        abuf[ao + l.uv_off + 4..ao + l.uv_off + 8].copy_from_slice(&qd.uv[k][1].to_le_bytes());
                        let u2 = uv2_of(qd, k, bright);
                        abuf[ao + l.uv2_off..ao + l.uv2_off + 4].copy_from_slice(&u2[0].to_le_bytes());
                        abuf[ao + l.uv2_off + 4..ao + l.uv2_off + 8].copy_from_slice(&u2[1].to_le_bytes()); // S3f: Elementzeit (Pixel-Shader)
                    }
                    n += 1;
                });
            }
            if n == 0 && !l.shown {
                continue;
            }
            rs.mesh_surface_update_vertex_region(rid, (nr + j) as i32, 0, &PackedByteArray::from(self.vbuf.as_slice()));
            rs.mesh_surface_update_attribute_region(rid, (nr + j) as i32, 0, &PackedByteArray::from(self.abuf.as_slice()));
            layouts[nr + j].shown = n > 0;
        }
        // Bänder 110: Vierecke im Raum der GFX, Farbe je Ecke (ohne Lage-Geschichte)
        let nb = nr + p.rings.len();
        let axes = crate::grid::cam_axes(&f.world, &crate::peval::Cam::from(f.cam_xf));
        for (j, rb) in p.ribbons.iter().enumerate() {
            let l = layouts[nb + j].clone();
            if !l.ok {
                continue;
            }
            let cap = l.corners / 4;
            self.vbuf.clear();
            self.vbuf.resize(l.v_stride * l.corners, 0);
            self.abuf.clear();
            self.abuf.resize(l.a_stride * l.corners, 0);
            let mut n = 0usize;
            if !hidden && !(f.fading && rb.has(EL_NO_FADE)) {
                let (vbuf, abuf) = (&mut self.vbuf, &mut self.abuf);
                let mut q = Quad::default();
                any_ribbon_quads(p, rb, f.active, f.global_loop, &axes, f.gfx_alpha, &mut q, &mut |qd: &Quad| {
                    if n >= cap {
                        return;
                    }
                    for k in 0..4 {
                        let (rgba, bright) = corner_rgba(if qd.per_corner { qd.ccol[k] } else { qd.color });
                        let v = qd.pos[k];
                        for a in 0..3 {
                            lo[a] = lo[a].min(v[a]);
                            hi[a] = hi[a].max(v[a]);
                        }
                        let vo = (n * 4 + k) * l.v_stride + l.v_off;
                        for a in 0..3 {
                            vbuf[vo + a * 4..vo + a * 4 + 4].copy_from_slice(&v[a].to_le_bytes());
                        }
                        let ao = (n * 4 + k) * l.a_stride;
                        abuf[ao + l.color_off..ao + l.color_off + 4].copy_from_slice(&rgba);
                        abuf[ao + l.uv_off..ao + l.uv_off + 4].copy_from_slice(&qd.uv[k][0].to_le_bytes());
                        abuf[ao + l.uv_off + 4..ao + l.uv_off + 8].copy_from_slice(&qd.uv[k][1].to_le_bytes());
                        let u2 = uv2_of(qd, k, bright);
                        abuf[ao + l.uv2_off..ao + l.uv2_off + 4].copy_from_slice(&u2[0].to_le_bytes());
                        abuf[ao + l.uv2_off + 4..ao + l.uv2_off + 8].copy_from_slice(&u2[1].to_le_bytes()); // S3f: Elementzeit (Pixel-Shader)
                    }
                    n += 1;
                });
            }
            if n == 0 && !l.shown {
                continue;
            }
            rs.mesh_surface_update_vertex_region(rid, (nb + j) as i32, 0, &PackedByteArray::from(self.vbuf.as_slice()));
            rs.mesh_surface_update_attribute_region(rid, (nb + j) as i32, 0, &PackedByteArray::from(self.abuf.as_slice()));
            layouts[nb + j].shown = n > 0;
        }
        // Gitter 210: Vierecke im Raum der GFX, Farbe je Ecke
        let ng = nr + p.rings.len() + p.ribbons.len();
        for (j, gd) in p.grids.iter().enumerate() {
            let l = layouts[ng + j].clone();
            if !l.ok {
                continue;
            }
            let cap = l.corners / 4;
            self.vbuf.clear();
            self.vbuf.resize(l.v_stride * l.corners, 0);
            self.abuf.clear();
            self.abuf.resize(l.a_stride * l.corners, 0);
            let mut n = 0usize;
            if !hidden && !(f.fading && gd.has(EL_NO_FADE)) {
                let (vbuf, abuf) = (&mut self.vbuf, &mut self.abuf);
                let mut q = Quad::default();
                crate::grid::grid_quads(gd, f.active, f.global_loop, f.cam, &axes, f.gfx_alpha, &mut q, &mut |qd: &Quad| {
                    if n >= cap {
                        return;
                    }
                    for k in 0..4 {
                        let (rgba, bright) = corner_rgba(if qd.per_corner { qd.ccol[k] } else { qd.color });
                        let v = qd.pos[k];
                        for a in 0..3 {
                            lo[a] = lo[a].min(v[a]);
                            hi[a] = hi[a].max(v[a]);
                        }
                        let vo = (n * 4 + k) * l.v_stride + l.v_off;
                        for a in 0..3 {
                            vbuf[vo + a * 4..vo + a * 4 + 4].copy_from_slice(&v[a].to_le_bytes());
                        }
                        let ao = (n * 4 + k) * l.a_stride;
                        abuf[ao + l.color_off..ao + l.color_off + 4].copy_from_slice(&rgba);
                        abuf[ao + l.uv_off..ao + l.uv_off + 4].copy_from_slice(&qd.uv[k][0].to_le_bytes());
                        abuf[ao + l.uv_off + 4..ao + l.uv_off + 8].copy_from_slice(&qd.uv[k][1].to_le_bytes());
                        let u2 = uv2_of(qd, k, bright);
                        abuf[ao + l.uv2_off..ao + l.uv2_off + 4].copy_from_slice(&u2[0].to_le_bytes());
                        abuf[ao + l.uv2_off + 4..ao + l.uv2_off + 8].copy_from_slice(&u2[1].to_le_bytes()); // S3f: Elementzeit (Pixel-Shader)
                    }
                    n += 1;
                });
            }
            if n == 0 && !l.shown {
                continue;
            }
            rs.mesh_surface_update_vertex_region(rid, (ng + j) as i32, 0, &PackedByteArray::from(self.vbuf.as_slice()));
            rs.mesh_surface_update_attribute_region(rid, (ng + j) as i32, 0, &PackedByteArray::from(self.abuf.as_slice()));
            layouts[ng + j].shown = n > 0;
        }
        // Blitze 150 / 152 (S3c): Vierecke im Raum der GFX, Farbe je Ecke
        let nl = nr + p.rings.len() + p.ribbons.len() + p.grids.len();
        let g_scale = f.world.basis.col_a().length();
        for (j, lt) in p.lightnings.iter().enumerate() {
            let l = layouts[nl + j].clone();
            if !l.ok {
                continue;
            }
            let cap = l.corners / 4;
            self.vbuf.clear();
            self.vbuf.resize(l.v_stride * l.corners, 0);
            self.abuf.clear();
            self.abuf.resize(l.a_stride * l.corners, 0);
            let mut n = 0usize;
            if !hidden && !(f.fading && lt.has(EL_NO_FADE)) {
                let (vbuf, abuf) = (&mut self.vbuf, &mut self.abuf);
                let mut q = Quad::default();
                crate::ltn::lightning_quads(lt, f.active, f.global_loop, f.cam, g_scale, f.gfx_alpha, &mut q, &mut |qd: &Quad| {
                    if n >= cap {
                        return;
                    }
                    for k in 0..4 {
                        let (rgba, bright) = corner_rgba(if qd.per_corner { qd.ccol[k] } else { qd.color });
                        let v = qd.pos[k];
                        for a in 0..3 {
                            lo[a] = lo[a].min(v[a]);
                            hi[a] = hi[a].max(v[a]);
                        }
                        let vo = (n * 4 + k) * l.v_stride + l.v_off;
                        for a in 0..3 {
                            vbuf[vo + a * 4..vo + a * 4 + 4].copy_from_slice(&v[a].to_le_bytes());
                        }
                        let ao = (n * 4 + k) * l.a_stride;
                        abuf[ao + l.color_off..ao + l.color_off + 4].copy_from_slice(&rgba);
                        abuf[ao + l.uv_off..ao + l.uv_off + 4].copy_from_slice(&qd.uv[k][0].to_le_bytes());
                        abuf[ao + l.uv_off + 4..ao + l.uv_off + 8].copy_from_slice(&qd.uv[k][1].to_le_bytes());
                        let u2 = uv2_of(qd, k, bright);
                        abuf[ao + l.uv2_off..ao + l.uv2_off + 4].copy_from_slice(&u2[0].to_le_bytes());
                        abuf[ao + l.uv2_off + 4..ao + l.uv2_off + 8].copy_from_slice(&u2[1].to_le_bytes()); // S3f: Elementzeit (Pixel-Shader)
                    }
                    n += 1;
                });
            }
            if n == 0 && !l.shown {
                continue;
            }
            rs.mesh_surface_update_vertex_region(rid, (nl + j) as i32, 0, &PackedByteArray::from(self.vbuf.as_slice()));
            rs.mesh_surface_update_attribute_region(rid, (nl + j) as i32, 0, &PackedByteArray::from(self.abuf.as_slice()));
            layouts[nl + j].shown = n > 0;
        }
        if lo[0] <= hi[0] {
            Aabb::new(Vector3::new(lo[0], lo[1], lo[2]), Vector3::new(hi[0] - lo[0], hi[1] - lo[1], hi[2] - lo[2])).grow(0.01)
        } else {
            Aabb::new(Vector3::ZERO, Vector3::new(0.001, 0.001, 0.001)).grow(0.01)
        }
    }
}

// ====================================================================================================================
// Gebündeltes Zeichnen (Performance-Fahrplan 3, C3; FwGfxManager): wie die Render-Slots des Originals
// (A3DGFXRenderSlotMan: ein dynamischer Vertex-Puffer je Textur / Mischmodus, alle GFX schreiben ihre Flächen hinein) ein
// Netz je Material mit Platz für cap Vierecke, Ecken in Weltkoordinaten. Je Bild: begin(), push() je sichtbarer Fläche,
// flush() schreibt die benutzten Vierecke in zwei Aufrufen (Vertex- und Attribut-Puffer) - statt zwei je Element und GFX.
// Platz: demand = Vierecke der laufenden Instanzen (start / stop im Manager), grow() legt ein größeres Netz an (die einzige
// Speicher-Anforderung, beim Abspielen nur, wenn der Vorrat - reserve() - nicht reicht).
// ====================================================================================================================
pub const BATCH_MIN_QUADS: usize = 16;

pub struct Batch {
    pub material: Gd<godot::classes::Material>,
    pub mesh: Gd<ArrayMesh>,
    pub inst: Rid,
    pub cap: usize,    // Vierecke im Netz
    pub demand: usize, // Vierecke der laufenden Instanzen
    pub count: usize,  // in diesem Bild geschrieben
    prev: usize,       // im vorigen Bild geschrieben (Rest wird geleert)
    lay: Layout,
    vbuf: Vec<u8>,
    abuf: Vec<u8>,
    lo: [f32; 3],
    hi: [f32; 3],
}

// Netz mit einer Fläche für cap Vierecke (Indizes fest, Ecken / Farben dynamisch) -> (Netz, Aufbau)
fn batch_mesh(cap: usize, material: &Gd<godot::classes::Material>) -> (Gd<ArrayMesh>, Layout) {
    let mut mesh = ArrayMesh::new_gd();
    let rs = RenderingServer::singleton();
    let n = cap * 4;
    let mut verts = PackedVector3Array::new();
    let mut uvs = PackedVector2Array::new();
    let mut cols = PackedColorArray::new();
    let mut idx = PackedInt32Array::new();
    verts.resize(n);
    uvs.resize(n);
    cols.resize(n);
    for q in 0..cap {
        let b = (q * 4) as i32;
        for k in [0, 1, 2, 0, 2, 3] {
            idx.push(b + k);
        }
    }
    let mut arrays = VarArray::new();
    arrays.resize(ArrayType::MAX.ord() as usize, &Variant::nil());
    arrays.set(ArrayType::VERTEX.ord() as usize, &verts.to_variant());
    arrays.set(ArrayType::TEX_UV.ord() as usize, &uvs.to_variant());
    arrays.set(ArrayType::TEX_UV2.ord() as usize, &uvs.to_variant());
    arrays.set(ArrayType::COLOR.ord() as usize, &cols.to_variant());
    arrays.set(ArrayType::INDEX.ord() as usize, &idx.to_variant());
    mesh.add_surface_from_arrays_ex(PrimitiveType::TRIANGLES, &arrays)
        .flags(godot::classes::mesh::ArrayFormat::FLAG_USE_DYNAMIC_UPDATE)
        .done();
    mesh.surface_set_material(0, Some(material));
    let fmt = RsFormat::from_ord(mesh.surface_get_format(0).ord());
    let nn = n as i32;
    let mut l = Layout {
        corners: n,
        v_stride: rs.mesh_surface_get_format_vertex_stride(fmt, nn) as usize,
        v_off: rs.mesh_surface_get_format_offset(fmt, nn, ArrayType::VERTEX.ord()) as usize,
        a_stride: rs.mesh_surface_get_format_attribute_stride(fmt, nn) as usize,
        color_off: rs.mesh_surface_get_format_offset(fmt, nn, ArrayType::COLOR.ord()) as usize,
        uv_off: rs.mesh_surface_get_format_offset(fmt, nn, ArrayType::TEX_UV.ord()) as usize,
        uv2_off: rs.mesh_surface_get_format_offset(fmt, nn, ArrayType::TEX_UV2.ord()) as usize,
        shown: false,
        ok: false,
    };
    l.ok = l.v_off + 12 <= l.v_stride
        && l.uv_off == l.color_off + 4
        && l.color_off + 4 <= l.a_stride
        && l.uv_off + 8 <= l.a_stride
        && l.uv2_off + 8 <= l.a_stride;
    (mesh, l)
}

impl Batch {
    // Neues Bündel im Szenario (unsichtbar, bis etwas darin steht)
    pub fn new(material: Gd<godot::classes::Material>, scenario: Rid) -> Batch {
        let (mesh, lay) = batch_mesh(BATCH_MIN_QUADS, &material);
        let mut rs = RenderingServer::singleton();
        let inst = rs.instance_create2(mesh.get_rid(), scenario);
        rs.instance_geometry_set_cast_shadows_setting(inst, godot::classes::rendering_server::ShadowCastingSetting::OFF);
        rs.instance_set_visible(inst, false);
        let (vs, as_) = (lay.v_stride, lay.a_stride);
        Batch {
            material, mesh, inst, cap: BATCH_MIN_QUADS, demand: 0, count: 0, prev: 0, lay,
            vbuf: vec![0; vs * BATCH_MIN_QUADS * 4], abuf: vec![0; as_ * BATCH_MIN_QUADS * 4],
            lo: [f32::MAX; 3], hi: [f32::MIN; 3],
        }
    }

    pub fn layout_ok(&self) -> bool {
        self.lay.ok
    }

    // Platz für mindestens want Vierecke (neues, größeres Netz; dieselbe Instanz) -> true, wenn neu angelegt
    pub fn grow(&mut self, want: usize) -> bool {
        if want <= self.cap {
            return false;
        }
        let cap = want.max(self.cap * 2).max(BATCH_MIN_QUADS);
        let (mesh, lay) = batch_mesh(cap, &self.material);
        let mut rs = RenderingServer::singleton();
        rs.instance_set_base(self.inst, mesh.get_rid());
        self.mesh = mesh;
        self.lay = lay;
        self.cap = cap;
        self.prev = 0; // das neue Netz ist leer
        self.vbuf = vec![0; self.lay.v_stride * cap * 4];
        self.abuf = vec![0; self.lay.a_stride * cap * 4];
        true
    }

    pub fn begin(&mut self) {
        self.count = 0;
        self.lo = [f32::MAX; 3];
        self.hi = [f32::MIN; 3];
    }

    // Fläche(n) eines Elements in Weltkoordinaten anhängen (Kreuz 102: zwei Vierecke) -> false, wenn kein Platz
    pub fn push(&mut self, q: &Quad, xf: &Transform3D) -> bool {
        let quads = q.corners / 4;
        if !self.lay.ok || self.count + quads > self.cap {
            return false;
        }
        let l = &self.lay;
        let (rgba, bright) = corner_rgba(q.color);
        let first = self.count * 4;
        for k in 0..q.corners {
            let (rgba, bright) = if q.per_corner { corner_rgba(q.ccol[k % 4]) } else { (rgba, bright) };
            let p = q.pos[k];
            let w = *xf * Vector3::new(p[0], p[1], p[2]);
            let v = [w.x, w.y, w.z];
            for a in 0..3 {
                self.lo[a] = self.lo[a].min(v[a]);
                self.hi[a] = self.hi[a].max(v[a]);
            }
            let vo = (first + k) * l.v_stride + l.v_off;
            for a in 0..3 {
                self.vbuf[vo + a * 4..vo + a * 4 + 4].copy_from_slice(&v[a].to_le_bytes());
            }
            let ao = (first + k) * l.a_stride;
            self.abuf[ao + l.color_off..ao + l.color_off + 4].copy_from_slice(&rgba);
            let uv = q.uv[k % 4];
            self.abuf[ao + l.uv_off..ao + l.uv_off + 4].copy_from_slice(&uv[0].to_le_bytes());
            self.abuf[ao + l.uv_off + 4..ao + l.uv_off + 8].copy_from_slice(&uv[1].to_le_bytes());
            let u2 = uv2_of(q, k, bright);
            self.abuf[ao + l.uv2_off..ao + l.uv2_off + 4].copy_from_slice(&u2[0].to_le_bytes());
            self.abuf[ao + l.uv2_off + 4..ao + l.uv2_off + 8].copy_from_slice(&u2[1].to_le_bytes()); // S3f: Elementzeit (Pixel-Shader)
        }
        self.count += quads;
        true
    }

    // Benutztes in die Puffer schreiben (der Rest des vorigen Bilds wird zu Dreiecken ohne Fläche), Hülle, Sichtbarkeit.
    // -> 1, wenn das Bündel in diesem Bild gezeichnet wird
    pub fn flush(&mut self, rs: &mut Gd<RenderingServer>) -> i64 {
        let n = self.count.max(self.prev);
        if n == 0 {
            return 0;
        }
        let l = &self.lay;
        if self.prev > self.count {
            let (v0, v1) = (self.count * 4 * l.v_stride, self.prev * 4 * l.v_stride);
            self.vbuf[v0..v1].fill(0);
            let (a0, a1) = (self.count * 4 * l.a_stride, self.prev * 4 * l.a_stride);
            self.abuf[a0..a1].fill(0);
        }
        let rid = self.mesh.get_rid();
        rs.mesh_surface_update_vertex_region(rid, 0, 0, &PackedByteArray::from(&self.vbuf[..n * 4 * l.v_stride]));
        rs.mesh_surface_update_attribute_region(rid, 0, 0, &PackedByteArray::from(&self.abuf[..n * 4 * l.a_stride]));
        let drawn = self.count > 0;
        if drawn {
            let (lo, hi) = (self.lo, self.hi);
            let aabb = Aabb::new(Vector3::new(lo[0], lo[1], lo[2]), Vector3::new(hi[0] - lo[0], hi[1] - lo[1], hi[2] - lo[2]));
            rs.instance_set_custom_aabb(self.inst, aabb.grow(0.01));
        }
        rs.instance_set_visible(self.inst, drawn);
        self.prev = self.count;
        drawn as i64
    }

    pub fn free(&mut self) {
        RenderingServer::singleton().free_rid(self.inst);
    }
}

// Farbe als RGBA8 und Helligkeit über 1 (UV2.x; der Shader multipliziert wieder)
// UV2 einer Ecke: (Helligkeit, Elementzeit); beim Bildschirm-Warp die Ecke der Fläche (eval.rs Quad.wuv, gfx_parser.gd
// warp_fragment: die Größe auf dem Bild aus ihrer Änderung je Bildpunkt)
#[inline]
pub fn uv2_of(q: &Quad, k: usize, bright: f32) -> [f32; 2] {
    if q.warp_tl {
        q.wuv[k % 4]
    } else {
        [bright, q.t_el]
    }
}

pub fn corner_rgba(c: [f32; 4]) -> ([u8; 4], f32) {
    let bright = c[0].max(c[1]).max(c[2]).max(1.0);
    ([c[0] / bright, c[1] / bright, c[2] / bright, c[3]].map(|v| (v.clamp(0.0, 1.0) * 255.0).round() as u8), bright)
}
