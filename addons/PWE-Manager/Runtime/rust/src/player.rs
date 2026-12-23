// FwGfxPlayer: spielt ein GFX-Kompilat (program.rs) nativ ab (Performance-Fahrplan 3, N2 Durchstich).
// Ein MeshInstance3D mit einem eigenen ArrayMesh; Aufbau und Schreiben der Flächen in draw.rs (geteilt mit dem
// Effekt-Manager manager.rs). Materialien setzt die Anbindung in GDScript (Runtime/fw_gfx.gd: fester Shader, Textur,
// Mischmodus, Zeichenrang), geteilt von allen Kopien derselben GFX.
// Zeit: time_ms ist GFX-Zeit (mit PlaySpeed der Datei); playing lässt sie mit PlaySpeed * play_speed laufen, looping hält sie
// innerhalb eines Durchlaufs (Player im Editor).

use godot::classes::{ArrayMesh, Camera3D, IMeshInstance3D, Material, MeshInstance3D};
use godot::prelude::*;

use crate::draw::{self, Frame, Layout, Writer};
use crate::eval::{self, Quad};
use crate::pack;
use crate::program::Program;
use crate::FwGfxPack;

#[derive(GodotClass)]
#[class(tool, init, base = MeshInstance3D)]
pub struct FwGfxPlayer {
    base: Base<MeshInstance3D>,
    /// GFX-Zeit in ms (mit PlaySpeed der Datei)
    #[var]
    time_ms: f64,
    /// Zeit läuft selbst
    #[var]
    #[init(val = true)]
    playing: bool,
    /// Zeit nach einem Durchlauf wieder bei 0 (Player)
    #[var]
    looping: bool,
    /// SetPlaySpeed des Spiels (zusätzlich zu PlaySpeed der Datei)
    #[var]
    #[init(val = 1.0)]
    play_speed: f64,
    /// SetAlpha des Spiels (zusätzlich zu DefaultAlpha der Datei)
    #[var]
    #[init(val = 1.0)]
    alpha: f64,
    /// Kamera für die Billboards; leer = Kamera des Viewports
    #[var]
    camera: Option<Gd<Camera3D>>,
    prog: Option<Program>,
    mesh: Option<Gd<ArrayMesh>>,
    layouts: Vec<Layout>,
    writer: Writer,
    last_usec: i64,
    error: GString,
}

#[godot_api]
impl IMeshInstance3D for FwGfxPlayer {
    fn process(&mut self, delta: f64) {
        if self.prog.is_none() {
            return;
        }
        if self.playing {
            let file_speed = self.prog.as_ref().map(|p| p.play_speed as f64).unwrap_or(1.0);
            self.time_ms += delta * 1000.0 * file_speed * self.play_speed;
            if self.looping {
                let len = self.length_ms();
                if len > 0.0 && self.time_ms >= len {
                    self.time_ms %= len;
                }
            }
        }
        self.refresh();
    }
}

#[godot_api]
impl FwGfxPlayer {
    /// GFX eines geöffneten Pakets (FwGfxPack) laden; baut die Flächen. false: error()
    #[func]
    fn load_from_pack(&mut self, mut pack: Gd<FwGfxPack>, path: GString) -> bool {
        let r = pack.bind_mut().program_of(&path.to_string());
        match r {
            Ok(p) => {
                self.error = GString::new();
                self.build(p);
                true
            }
            Err(e) => {
                self.error = GString::from(&e);
                self.prog = None;
                false
            }
        }
    }

    /// Einzelne übersetzte GFX laden (Bytes von FwGfxRuntime.compile_gfx: Paket mit einem Eintrag); baut die Flächen.
    /// false: error()
    #[func]
    fn load_program(&mut self, data: PackedByteArray) -> bool {
        match pack::read_single(data.as_slice()) {
            Ok(p) => {
                self.error = GString::new();
                self.build(p);
                true
            }
            Err(e) => {
                self.error = GString::from(&e);
                self.prog = None;
                false
            }
        }
    }

    #[func]
    fn error(&self) -> GString {
        self.error.clone()
    }

    #[func]
    fn element_count(&self) -> i32 {
        self.prog.as_ref().map(|p| (p.decals.len() + p.particles.len() + p.rings.len() + p.ribbons.len() + p.grids.len()
            + p.lightnings.len()) as i32)
            .unwrap_or(0)
    }

    /// Anzahl der Elemente je Art (für Tests): Decals, Partikel, Ringe, Bänder, Gitter, Blitze - in dieser Reihenfolge zählt
    /// element_corners
    #[func]
    fn kind_counts(&self) -> PackedInt32Array {
        let mut out = PackedInt32Array::new();
        if let Some(p) = &self.prog {
            for n in [p.decals.len(), p.particles.len(), p.rings.len(), p.ribbons.len(), p.grids.len(), p.lightnings.len()] {
                out.push(n as i32);
            }
        }
        out
    }

    /// Ende eines Durchlaufs in GFX-ms
    #[func]
    fn length_ms(&self) -> f64 {
        self.prog.as_ref().map(|p| p.length_ms() as f64).unwrap_or(0.0)
    }

    #[func]
    fn default_alpha(&self) -> f64 {
        self.prog.as_ref().map(|p| p.default_alpha as f64).unwrap_or(1.0)
    }

    #[func]
    fn default_scale(&self) -> f64 {
        self.prog.as_ref().map(|p| p.default_scale as f64).unwrap_or(1.0)
    }

    /// Was die Anbindung für das Material eines Elements braucht
    #[func]
    fn element_info(&self, i: i32) -> VarDictionary {
        self.prog.as_ref().map(|p| element_info(p, i as usize)).unwrap_or_default()
    }

    #[func]
    fn set_element_material(&mut self, i: i32, material: Option<Gd<Material>>) {
        if (i as usize) < self.layouts.len() {
            self.base_mut().set_surface_override_material(i, material.as_ref());
        }
    }

    /// Flächen jetzt für time_ms rechnen (ohne die Zeit weiterzuschalten), z.B. nach dem Setzen der Zeit
    #[func]
    fn update_now(&mut self) {
        self.refresh();
    }

    /// Dauer der letzten Aktualisierung (Rechnen + Puffer schreiben) in µs
    #[func]
    fn last_update_usec(&self) -> i64 {
        self.last_usec
    }

    /// Ecken eines Elements zur aktuellen Zeit (für Tests): leer = unsichtbar
    #[func]
    fn element_corners(&mut self, i: i32) -> PackedVector3Array {
        let mut out = PackedVector3Array::new();
        let cam = self.camera_local();
        let (world, cam_xf) = self.world_and_camera();
        if let Some(p) = &self.prog {
            if let Some(d) = p.decals.get(i as usize) {
                let mut q = Quad::default();
                eval::evaluate(d, self.time_ms as f32, p.global_loop, cam, &mut q);
                if q.visible {
                    for k in 0..q.corners {
                        out.push(Vector3::new(q.pos[k][0], q.pos[k][1], q.pos[k][2]));
                    }
                }
            } else if let Some(lt) = (i as usize).checked_sub(p.decals.len() + p.particles.len() + p.rings.len() + p.ribbons.len()
                + p.grids.len()).and_then(|k| p.lightnings.get(k)) {
                // Blitz 150 / 152: Ecken aller Vierecke im Raum der GFX
                let mut q = Quad::default();
                let g_scale = world.basis.col_a().length();
                crate::ltn::lightning_quads(lt, self.time_ms as f32, p.global_loop, cam, g_scale, 1.0, None, &mut q, &mut |qd: &Quad| {
                    for k in 0..4 {
                        out.push(Vector3::new(qd.pos[k][0], qd.pos[k][1], qd.pos[k][2]));
                    }
                });
            } else if let Some(g) = (i as usize).checked_sub(p.decals.len() + p.particles.len() + p.rings.len() + p.ribbons.len())
                .and_then(|k| p.grids.get(k)) {
                // Gitter 210: Ecken aller Felder im Raum der GFX
                let mut q = Quad::default();
                crate::grid::grid_quads(g, self.time_ms as f32, p.global_loop, cam,
                    &crate::grid::cam_axes(&world, &crate::peval::Cam::from(cam_xf)), 1.0, &mut q, &mut |qd: &Quad| {
                    for k in 0..4 {
                        out.push(Vector3::new(qd.pos[k][0], qd.pos[k][1], qd.pos[k][2]));
                    }
                });
            } else if let Some(r) = (i as usize).checked_sub(p.decals.len() + p.particles.len() + p.rings.len())
                .and_then(|k| p.ribbons.get(k)) {
                // Band 110: Ecken des gezeigten Stücks im Raum der GFX (ohne Lage-Geschichte)
                let mut q = Quad::default();
                crate::draw::any_ribbon_quads(p, r, self.time_ms as f32, p.global_loop,
                    &crate::grid::cam_axes(&world, &crate::peval::Cam::from(cam_xf)), 1.0, &mut q, &mut |qd: &Quad| {
                    for k in 0..4 {
                        out.push(Vector3::new(qd.pos[k][0], qd.pos[k][1], qd.pos[k][2]));
                    }
                });
            } else if let Some(r) = (i as usize).checked_sub(p.decals.len() + p.particles.len()).and_then(|k| p.rings.get(k)) {
                // Ring (G8a): Ecken aller Segmente im Raum der GFX
                let mut q = Quad::default();
                crate::ring::ring_quads(r, self.time_ms as f32, p.global_loop, 1.0, [1.0; 3], &mut q, &mut |qd: &Quad| {
                    for k in 0..4 {
                        out.push(Vector3::new(qd.pos[k][0], qd.pos[k][1], qd.pos[k][2]));
                    }
                });
            } else if let Some(part) = p.particles.get(i as usize - p.decals.len()) {
                // Partikel: Ecken aller lebenden Partikel im Raum der GFX
                let inv = world.affine_inverse();
                let mut q = Quad::default();
                crate::peval::particle_quads(part, self.time_ms as f32, p.global_loop, &world, &crate::peval::Cam::from(cam_xf), 1.0, None,
                    &mut q, &mut |qd: &Quad| {
                        for k in 0..4 {
                            out.push(inv * Vector3::new(qd.pos[k][0], qd.pos[k][1], qd.pos[k][2]));
                        }
                    });
            }
        }
        out
    }
}

pub fn put(d: &mut VarDictionary, key: &str, v: impl ToGodot) {
    d.set(&key.to_variant(), &v.to_variant());
}

// Pixel-Shader eines Elements (S3f) als "shader": {sdr, tex, consts: [{index, value, loops, targets: [[Intervall, Wert]]}]} -
// fw_gfx.gd baut daraus die Daten, die gfx_parser.gd apply_dissolve von den Knoten kennt
pub(crate) fn put_shader(d: &mut VarDictionary, p: &Program, list: u32, index: usize) {
    let Some(ps) = p.shaders.iter().find(|s| s.list == list && s.index as usize == index) else {
        return;
    };
    let v4 = |v: &[f32; 4]| Vector4::new(v[0], v[1], v[2], v[3]);
    let mut consts = VarArray::new();
    for c in &ps.consts {
        let mut cd = VarDictionary::new();
        put(&mut cd, "index", c.index as i64);
        put(&mut cd, "value", v4(&c.value));
        put(&mut cd, "loops", c.loops as i64);
        let mut tg = VarArray::new();
        for (iv, v) in &c.targets {
            let mut pair = VarArray::new();
            pair.push(&(*iv as i64).to_variant());
            pair.push(&v4(v).to_variant());
            tg.push(&pair.to_variant());
        }
        put(&mut cd, "targets", tg);
        consts.push(&cd.to_variant());
    }
    let mut sd = VarDictionary::new();
    put(&mut sd, "sdr", GString::from(&ps.sdr));
    put(&mut sd, "tex", GString::from(&ps.tex));
    put(&mut sd, "consts", consts);
    put(d, "shader", sd);
}

// Was die Anbindung (Runtime/fw_gfx.gd) für das Material eines Elements braucht
pub fn element_info(p: &Program, i: usize) -> VarDictionary {
    use crate::program::{EL_BLEND_ADD, EL_NO_ZTEST, EL_SRC_ONE, EL_WARP, HEAD_2D_RENDER};
    let mut d = VarDictionary::new();
    let np = p.decals.len() + p.particles.len();
    if i >= np {
        // Ringe 140 (G8a, Elemente nach den Partikeln)
        let li = (i - np).wrapping_sub(p.rings.len() + p.ribbons.len() + p.grids.len());
        if let Some(e) = p.lightnings.get(li) {
            // Blitze 150 / 152 (S3c, nach den Gittern)
            put_shader(&mut d, p, crate::program::BL_LIGHTNING, li);
            let tex = if e.tex >= 0 { p.textures.get(e.tex as usize).cloned().unwrap_or_default() } else { String::new() };
            put(&mut d, "kind", e.kind as i64);
            put(&mut d, "texture", GString::from(&tex));
            put(&mut d, "blend_add", e.has(EL_BLEND_ADD));
            put(&mut d, "src_one", e.has(EL_SRC_ONE));
            put(&mut d, "z_off", e.has(EL_NO_ZTEST));
            put(&mut d, "warp", e.has(EL_WARP));
            put(&mut d, "gpu", crate::ltn::on_gpu(e)); // G5: der Effekt-Manager zeichnet ihn im Partikel-Shader
            put(&mut d, "priority", e.priority as i64);
            return d;
        }
        let gi = (i - np).wrapping_sub(p.rings.len() + p.ribbons.len());
        if let Some(e) = p.grids.get(gi) {
            // Gitter 210 (nach den Bändern)
            put_shader(&mut d, p, crate::program::BL_GRID, gi);
            let tex = if e.tex >= 0 { p.textures.get(e.tex as usize).cloned().unwrap_or_default() } else { String::new() };
            put(&mut d, "kind", 210i64);
            put(&mut d, "texture", GString::from(&tex));
            put(&mut d, "blend_add", e.has(EL_BLEND_ADD));
            put(&mut d, "src_one", e.has(EL_SRC_ONE));
            put(&mut d, "z_off", e.has(EL_NO_ZTEST));
            put(&mut d, "warp", e.has(EL_WARP));
            put(&mut d, "warp_tl", e.has(EL_WARP) && e.gflags & crate::program::GR_SCREEN != 0);
            put(&mut d, "gpu", crate::grid::on_gpu(e)); // G5: der Effekt-Manager rechnet es im Partikel-Shader
            put(&mut d, "priority", e.priority as i64);
            return d;
        }
        let bi = (i - np).wrapping_sub(p.rings.len());
        if let Some(e) = p.ribbons.get(bi) {
            // Bänder 110 (nach den Ringen)
            put_shader(&mut d, p, crate::program::BL_RIBBON, bi);
            let tex = if e.tex >= 0 { p.textures.get(e.tex as usize).cloned().unwrap_or_default() } else { String::new() };
            put(&mut d, "kind", 110i64);
            put(&mut d, "gpu", crate::draw::ribbon_on_gpu(p, e)); // G5: der Effekt-Manager rechnet es im Partikel-Shader
            put(&mut d, "texture", GString::from(&tex));
            put(&mut d, "blend_add", e.has(EL_BLEND_ADD));
            put(&mut d, "src_one", e.has(EL_SRC_ONE));
            put(&mut d, "z_off", e.has(EL_NO_ZTEST));
            put(&mut d, "warp", e.has(EL_WARP));
            put(&mut d, "priority", e.priority as i64);
            return d;
        }
        if let Some(e) = p.rings.get(i - np) {
            put_shader(&mut d, p, crate::program::BL_RING, i - np);
            let tex = if e.tex >= 0 { p.textures.get(e.tex as usize).cloned().unwrap_or_default() } else { String::new() };
            put(&mut d, "kind", 140i64);
            put(&mut d, "gpu", true); // G5: der Effekt-Manager rechnet ihn im Partikel-Shader
            put(&mut d, "texture", GString::from(&tex));
            put(&mut d, "blend_add", e.has(EL_BLEND_ADD));
            put(&mut d, "src_one", e.has(EL_SRC_ONE));
            put(&mut d, "z_off", e.has(EL_NO_ZTEST));
            put(&mut d, "warp", e.has(EL_WARP));
            put(&mut d, "priority", e.priority as i64);
        }
        return d;
    }
    if i >= p.decals.len() {
        // Partikel (Elemente nach den Decals)
        if let Some(e) = p.particles.get(i - p.decals.len()) {
            put_shader(&mut d, p, crate::program::BL_PARTICLE, i - p.decals.len());
            let tex = if e.tex >= 0 { p.textures.get(e.tex as usize).cloned().unwrap_or_default() } else { String::new() };
            put(&mut d, "kind", e.kind as i64);
            put(&mut d, "texture", GString::from(&tex));
            put(&mut d, "blend_add", e.has(EL_BLEND_ADD));
            put(&mut d, "src_one", e.has(EL_SRC_ONE));
            put(&mut d, "z_off", e.has(EL_NO_ZTEST));
            put(&mut d, "warp", e.has(EL_WARP));
            // 2D-Partikel: Bildschirm-Warp (A3DTLWARPVERTEX) - auf der CPU mit den Ecken in UV2 (eval.rs Quad.wuv), der
            // GPU-Shader rechnet ihn selbst
            put(&mut d, "warp_tl", e.has(EL_WARP) && !e.pa(crate::program::PA_3D));
            put(&mut d, "priority", e.priority as i64);
            // DummyEle: zeichnet selbst nichts (Kopien der Unter-GFX an den Partikeln, nur im Manager) - kein Material
            put(&mut d, "dummy", e.pa(crate::program::PA_DUMMY));
        }
        return d;
    }
    if let Some(e) = p.decals.get(i) {
        put_shader(&mut d, p, crate::program::BL_DECAL, i);
        let tex = if e.tex >= 0 { p.textures.get(e.tex as usize).cloned().unwrap_or_default() } else { String::new() };
        put(&mut d, "kind", e.kind as i64);
        put(&mut d, "texture", GString::from(&tex));
        put(&mut d, "blend_add", e.has(EL_BLEND_ADD));
        put(&mut d, "src_one", e.has(EL_SRC_ONE));
        put(&mut d, "z_off", p.head_flags & HEAD_2D_RENDER != 0);
        put(&mut d, "warp", e.has(EL_WARP));
        put(&mut d, "warp_tl", e.has(EL_WARP) && e.kind == 101); // Decal 101: Bildschirm-Warp (Ecken in UV2)
        put(&mut d, "priority", e.priority as i64);
    }
    d
}

impl FwGfxPlayer {
    fn build(&mut self, p: Program) {
        let (mesh, layouts, err) = draw::build_mesh(&p);
        if !err.is_empty() && self.error.is_empty() {
            self.error = GString::from(&err);
            godot_warn!("FwGfxPlayer: {}", err);
        }
        self.layouts = layouts;
        self.base_mut().set_mesh(&mesh);
        self.base_mut().set_cast_shadows_setting(godot::classes::geometry_instance_3d::ShadowCastingSetting::OFF);
        self.mesh = Some(mesh);
        self.prog = Some(p);
        self.refresh();
    }

    // Lage des Knotens in der Welt und der Kamera (Partikel); außerhalb des Baums IDENTITY / keine
    fn world_and_camera(&self) -> (Transform3D, Option<Transform3D>) {
        let cam = match &self.camera {
            Some(c) if c.is_instance_valid() => Some(c.clone()),
            _ => self.base().get_viewport().and_then(|v| v.get_camera_3d()),
        };
        let world = if self.base().is_inside_tree() { self.base().get_global_transform() } else { Transform3D::IDENTITY };
        let cam_xf = cam.filter(|c| c.is_inside_tree()).map(|c| c.get_global_transform());
        (world, cam_xf)
    }

    fn camera_local(&self) -> [f32; 3] {
        let cam = match &self.camera {
            Some(c) if c.is_instance_valid() => Some(c.clone()),
            _ => self.base().get_viewport().and_then(|v| v.get_camera_3d()),
        };
        let Some(cam) = cam else {
            return [0.0, 0.0, 10.0];
        };
        if !self.base().is_inside_tree() || !cam.is_inside_tree() {
            return [0.0, 0.0, 10.0];
        }
        let local = self.base().get_global_transform().affine_inverse() * cam.get_global_position();
        [local.x, local.y, local.z]
    }

    fn refresh(&mut self) {
        let t0 = std::time::Instant::now();
        let Some(p) = self.prog.take() else {
            return;
        };
        let Some(mesh) = self.mesh.clone() else {
            self.prog = Some(p);
            return;
        };
        let (world, cam_xf) = self.world_and_camera();
        let frame = Frame {
            active: self.time_ms as f32,
            global_loop: p.global_loop,
            cam: self.camera_local(),
            gfx_alpha: (self.alpha * p.default_alpha as f64) as f32,
            fading: false,
            world,
            cam_xf,
        };
        let aabb = self.writer.write(mesh.get_rid(), &p, &mut self.layouts, &frame);
        self.prog = Some(p);
        self.base_mut().set_custom_aabb(aabb);
        self.last_usec = t0.elapsed().as_micros() as i64;
    }
}
