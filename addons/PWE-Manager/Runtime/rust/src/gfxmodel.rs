// Modelle der GFX (Element 160) auf der Grafikkarte (Performance-Fahrplan 4, G5). Vorher lief je Modell und Instanz ein Knoten-
// Treiber (GFX/gfx_model_160.gd): eigenes Modell mit Skelett und AnimationPlayer, eigene Materialien, je Bild ein Skript-Aufruf
// (fw_apply), das Abtasten der Aktion, das Häuten und ein Zeichenaufruf je Fläche. Jetzt
//   - backt bake() eine Aktion einmal in eine Textur (Zeile je Bild, je Bind eines Netzes die drei Zeilen der Matrix
//     Knochen-Lage * Bind-Pose, wie ECM/angelica_gpu_anim.gd bei den Figuren); Runtime/fw_gfx_mesh.gd hält sie je Modell und Aktion,
//   - gibt es je Modell-Element einer Vorlage einen ModelSet: je Fläche des Modells ein MultiMesh aus dem Netz selbst mit dem
//     Material des Elements - ein Zeichenaufruf für alle Instanzen der Vorlage,
//   - schreibt der Prozessor je Instanz nur MODEL_FRAME Texel hinter die Emitter-Zeilen (frame): Lage in der Welt, Farbe, Zeile
//     der Aktion, Elementzeit; bei den Pixel-Shadern fur / streamlight dazu c0 - c4 (eps_at).
// Die Lagen der MultiMeshes bleiben die Einheitsmatrix: der Vertex-Shader (fw_gfx_mesh.gd SKIN) rechnet die Ecken in die Welt.
// Halter-Knoten (fw_gfx_model.gd) brauchen nur noch ganze Spielmodelle (230, fw_gfx_ecm.gd) und der Vergleich (gpu_models = false).

use godot::classes::rendering_server::{MultimeshTransformFormat, ShadowCastingSetting};
use godot::classes::{Animation, Material, Mesh, RenderingServer, Skeleton3D};
use godot::prelude::*;

use crate::program::PsTrack;

type T4 = [f32; 4];

pub const MODEL_FRAME: usize = 5; // Texel je Modell und Bild
pub const EPS_N: usize = 5; // dazu c0 - c4 der Pixel-Shader mit Konstanten (Modus 8 / 9)
const END_EPS: f64 = 0.0001; // s: letztes Bild knapp vor dem Ende abgetastet (eine Schleife springt bei der Länge auf den Anfang)
const MAX_ROWS: usize = 8192;
const BAKE_TOL: f32 = 0.0005; // gemischte Matrizen zwischen zwei Zeilen höchstens so weit daneben (Anteil der Modellgröße)
const BAKE_DEPTH: u32 = 5; // so oft halbiert zwischen zwei Schlüsseln der Aktion
const BAKE_SPAN: usize = 24; // höchstens so viele Abtastungen fasst eine Zeile zusammen
const ORDER_OFFSET: f32 = 0.0005; // m
const RANK_OFFSET: f32 = 0.005; // m
const HOLD_EPS: f64 = 0.0001; // s: gehaltenes letztes Bild (gfx_model_160.gd _apply_action)

// Zeile (mit Bruchteil) der Aktion zur Aktionszeit ms wie gfx_model_160.gd _apply_action: times = Zeit (s) je Zeile; nach loops
// Durchläufen (0 zählt wie 1) hält das letzte Bild, loops < 0 = endlos
pub fn action_row(action_ms: f64, length: f64, times: &[f32], loops: i32) -> f32 {
    if length <= 0.0 || times.len() < 2 {
        return 0.0;
    }
    let mut pos = action_ms / 1000.0;
    if loops >= 0 && pos >= length * loops.max(1) as f64 {
        pos = (length - HOLD_EPS).max(0.0);
    } else {
        pos %= length;
    }
    let pos = pos.max(0.0) as f32;
    let k = times.partition_point(|t| *t <= pos);
    if k == 0 {
        return 0.0;
    }
    if k == times.len() {
        return (k - 1) as f32;
    }
    (k - 1) as f32 + (pos - times[k - 1]) / (times[k] - times[k - 1]).max(0.000001)
}

// c0 - c4 zur Elementzeit t_ms (gfx_parser.gd ps_consts_at, g_GfxApplyPixelShaderConsts)
pub fn eps_at(tracks: &[PsTrack], t_ms: f64) -> [T4; EPS_N] {
    let mut out = [[0.0; 4]; EPS_N];
    let tick = t_ms.max(0.0) as i64;
    for tr in tracks {
        if tr.index < 0 || tr.index as usize >= EPS_N {
            continue;
        }
        let i = tr.index as usize;
        let Some(last) = tr.targets.last() else {
            out[i] = tr.value;
            continue;
        };
        let endless = tr.targets.iter().any(|t| t.0 == 0);
        let total: i64 = if endless { 0 } else { tr.targets.iter().map(|t| t.0.abs() as i64).sum() };
        let mut cur = tick;
        if total != 0 {
            if tr.loops < 0 || tick / total < tr.loops as i64 {
                cur = tick % total;
            } else {
                out[i] = last.1;
                continue;
            }
        }
        let mut acc = 0i64;
        let mut v = last.1;
        for (j, (iv, val)) in tr.targets.iter().enumerate() {
            let prev = if j == 0 { tr.value } else { tr.targets[j - 1].1 };
            if *iv == 0 {
                for k in 0..4 {
                    v[k] = prev[k] + val[k] * (cur as f32 * 0.001);
                }
                break;
            }
            acc += iv.abs() as i64;
            if cur > acc {
                continue;
            }
            if *iv < 0 {
                v = prev;
            } else {
                let co = (acc - cur) as f32 / *iv as f32;
                for k in 0..4 {
                    v[k] = prev[k] * co + val[k] * (1.0 - co);
                }
            }
            break;
        }
        out[i] = v;
    }
    out
}

// ---------------------------------------------------------------------------------------------------------------------
// Aktion backen
// ---------------------------------------------------------------------------------------------------------------------

// Ein Bind eines Netzes: Knochen, Bind-Pose, Hüllkugel des Netzes (Raum des Netzes)
pub struct Bind {
    pub bone: usize,
    pub pose: Transform3D,
    pub center: Vector3,
    pub radius: f32,
}

// Eine Fläche des Modells für ihre Hülle: ihre Binds, Hüllkugel ihrer Ecken (Raum des Netzes)
pub struct Part {
    pub binds: Vec<usize>,
    pub center: Vector3,
    pub radius: f32,
}

// Spuren eines Knochens in der Aktion (-1 = keine): der Rest bleibt in der Lage der Szene
#[derive(Clone, Copy)]
struct Tracks {
    pos: i32,
    rot: i32,
    scale: i32,
}

struct Rig {
    order: Vec<usize>, // Eltern vor Kindern
    parent: Vec<i32>,
    rest: Vec<(Vector3, Quaternion, Vector3)>, // Lage der Szene je Knochen
    tracks: Vec<Tracks>,
}

impl Rig {
    fn new(sk: &Gd<Skeleton3D>, anim: Option<&Gd<Animation>>) -> Option<Rig> {
        let n = sk.get_bone_count().max(0) as usize;
        let parent: Vec<i32> = (0..n).map(|b| sk.get_bone_parent(b as i32)).collect();
        let rest = (0..n as i32).map(|b| (sk.get_bone_pose_position(b), sk.get_bone_pose_rotation(b), sk.get_bone_pose_scale(b))).collect();
        let mut order = Vec::with_capacity(n);
        let mut done = vec![false; n];
        while order.len() < n {
            let before = order.len();
            for b in 0..n {
                if !done[b] && (parent[b] < 0 || done[parent[b] as usize]) {
                    done[b] = true;
                    order.push(b);
                }
            }
            if order.len() == before {
                return None; // Kreis im Skelett
            }
        }
        let mut tracks = vec![Tracks { pos: -1, rot: -1, scale: -1 }; n];
        if let Some(a) = anim {
            use godot::classes::animation::TrackType;
            for t in 0..a.get_track_count() {
                if !a.track_is_enabled(t) {
                    continue;
                }
                let b = sk.find_bone(&a.track_get_path(t).get_concatenated_subnames().to_string());
                if b < 0 {
                    continue;
                }
                let e = &mut tracks[b as usize];
                match a.track_get_type(t) {
                    TrackType::POSITION_3D => e.pos = t,
                    TrackType::ROTATION_3D => e.rot = t,
                    TrackType::SCALE_3D => e.scale = t,
                    _ => {}
                }
            }
        }
        Some(Rig { order, parent, rest, tracks })
    }

    // Lagen aller Knochen im Raum des Skeletts zur Zeit s (wie Skeleton3D.get_bone_global_pose nach AnimationPlayer.seek)
    fn poses(&self, anim: Option<&Gd<Animation>>, s: f64, out: &mut Vec<Transform3D>) {
        out.resize(self.parent.len(), Transform3D::IDENTITY);
        for &b in &self.order {
            let (mut p, mut r, mut k) = self.rest[b];
            if let Some(a) = anim {
                let t = self.tracks[b];
                if t.pos >= 0 {
                    p = a.position_track_interpolate(t.pos, s);
                }
                if t.rot >= 0 {
                    r = a.rotation_track_interpolate(t.rot, s);
                }
                if t.scale >= 0 {
                    k = a.scale_track_interpolate(t.scale, s);
                }
            }
            let q = Basis::from_quaternion(r.normalized());
            let x = Transform3D::new(Basis::from_cols(q.col_a() * k.x, q.col_b() * k.y, q.col_c() * k.z), p);
            out[b] = if self.parent[b] >= 0 { out[self.parent[b] as usize] * x } else { x };
        }
    }
}

fn mix(a: &Transform3D, b: &Transform3D, f: f32) -> Transform3D {
    let m = |x: Vector3, y: Vector3| x * (1.0 - f) + y * f;
    Transform3D::new(Basis::from_cols(m(a.basis.col_a(), b.basis.col_a()), m(a.basis.col_b(), b.basis.col_b()),
        m(a.basis.col_c(), b.basis.col_c())), m(a.origin, b.origin))
}

// Größter Abstand zweier Lagen für Punkte bis r um c (Raum des Netzes)
fn gap(a: &Transform3D, b: &Transform3D, c: Vector3, r: f32) -> f32 {
    let d = |u: Vector3, v: Vector3| (u - v).length();
    (*a * c - *b * c).length()
        + r * (d(a.basis.col_a(), b.basis.col_a()).max(d(a.basis.col_b(), b.basis.col_b())).max(d(a.basis.col_c(), b.basis.col_c())))
}

pub struct Baked {
    pub times: Vec<f32>, // Zeit (s) je Zeile der Textur
    pub length: f64,
    pub data: Vec<f32>, // je Zeile je Bind 12 Werte (drei Zeilen der Matrix)
    pub bounds: Vec<f32>, // je Zeile Kugel um das Modell: Mitte, Radius
}

struct Line {
    t: f64,
    m: Vec<Transform3D>, // je Bind Knochen-Lage * Bind-Pose
}

// Liegt x zwischen den Zeilen a und b nah genug an ihrer Mischung?
fn between(a: &Line, b: &Line, x: &Line, binds: &[Bind], tol: f32) -> bool {
    let f = ((x.t - a.t) / (b.t - a.t).max(0.000001)) as f32;
    binds.iter().enumerate().all(|(i, k)| gap(&mix(&a.m[i], &b.m[i], f), &x.m[i], k.center, k.radius) <= tol)
}

// Aktion (None = Ruhelage) abtasten: binds über alle Netze. Zeilen an den
// Schlüsseln der Spuren (dort knicken die Bewegungen), dazwischen feiner, wo das Mischen der Matrizen sichtbar danebenläge, und
// zusammengefasst, wo es genau genug ist (eine ruhende Aktion braucht nur eine). Die Zeile zur Zeit sucht action_row
pub fn bake(sk: &Gd<Skeleton3D>, anim: Option<&Gd<Animation>>, binds: &[Bind], parts: &[Part]) -> Option<Baked> {
    let rig = Rig::new(sk, anim)?;
    if binds.iter().any(|b| b.bone >= rig.parent.len()) {
        return None;
    }
    let length = anim.map(|a| (a.get_length() as f64).max(0.001)).unwrap_or(1.0);
    let tol = binds.iter().map(|b| b.radius).fold(0.0f32, f32::max).max(0.01) * BAKE_TOL;
    let mut bones = Vec::new();
    let mut at = |t: f64| -> Line {
        rig.poses(anim, t, &mut bones);
        Line { t, m: binds.iter().map(|b| bones[b.bone] * b.pose).collect() }
    };
    let mut lines = vec![at(0.0)];
    if let Some(a) = anim {
        let end = (length - END_EPS).max(0.0);
        let mut keys: Vec<i64> = vec![(end * 1e5) as i64]; // in 1/100 ms
        for t in rig.tracks.iter().flat_map(|t| [t.pos, t.rot, t.scale]).filter(|t| *t >= 0) {
            keys.extend((0..a.track_get_key_count(t)).map(|k| (a.track_get_key_time(t, k) * 1e5).round() as i64));
        }
        keys.sort_unstable();
        keys.dedup_by(|b, a| *b - *a < 20); // näher als 0,2 ms: derselbe
        for k in keys {
            let t = (k as f64 / 1e5).min(end);
            if t > lines[lines.len() - 1].t + 0.0001 && lines.len() < MAX_ROWS {
                let mut stack = vec![(at(t), 0)];
                // solange die Mitte zwischen der letzten Zeile und der nächsten danebenliegt, erst die Mitte
                while let Some((next, depth)) = stack.pop() {
                    let prev = &lines[lines.len() - 1];
                    if depth < BAKE_DEPTH && lines.len() + stack.len() < MAX_ROWS {
                        let mid = at((prev.t + next.t) * 0.5);
                        if !between(prev, &next, &mid, binds, tol) {
                            stack.push((next, depth + 1));
                            stack.push((mid, depth + 1));
                            continue;
                        }
                    }
                    lines.push(next);
                }
            }
        }
        // zusammenfassen: von jeder behaltenen Zeile so weit wie möglich zur nächsten
        let mut keep = vec![0usize];
        let mut i = 0;
        while i + 1 < lines.len() {
            let mut j = i + 1;
            while j + 1 < lines.len() && j - i < BAKE_SPAN && (i + 1..=j).all(|x| between(&lines[i], &lines[j + 1], &lines[x], binds, tol)) {
                j += 1;
            }
            keep.push(j);
            i = j;
        }
        if lines[1..].iter().all(|l| l.m.iter().zip(&lines[0].m).zip(binds).all(|((x, y), b)| gap(x, y, b.center, b.radius) <= tol * 0.1)) {
            keep.truncate(1);
        }
        let mut k = keep.into_iter().peekable();
        let mut n = 0;
        lines.retain(|_| {
            let hit = k.peek() == Some(&n);
            if hit {
                k.next();
            }
            n += 1;
            hit
        });
    }
    let mut out = Baked { times: lines.iter().map(|l| l.t as f32).collect(), length, data: Vec::with_capacity(lines.len() * binds.len() * 12),
        bounds: Vec::with_capacity(lines.len() * 4) };
    for l in &lines {
        for x in &l.m {
            let (r, o) = (x.basis.rows, x.origin);
            out.data.extend_from_slice(&[r[0].x, r[0].y, r[0].z, o.x, r[1].x, r[1].y, r[1].z, o.y, r[2].x, r[2].y, r[2].z, o.z]);
        }
        let balls: Vec<(Vector3, f32)> = parts.iter().flat_map(|p| p.binds.iter().filter_map(|b| l.m.get(*b)).map(|x| {
            (*x * p.center, x.basis.col_a().length().max(x.basis.col_b().length()).max(x.basis.col_c().length()) * p.radius)
        })).collect();
        let lo = balls.iter().fold(Vector3::splat(f32::MAX), |m, (c, k)| m.coord_min(*c - Vector3::splat(*k)));
        let hi = balls.iter().fold(Vector3::splat(f32::MIN), |m, (c, k)| m.coord_max(*c + Vector3::splat(*k)));
        let c = if balls.is_empty() { Vector3::ZERO } else { (lo + hi) * 0.5 };
        out.bounds.extend_from_slice(&[c.x, c.y, c.z, balls.iter().map(|(p, k)| (*p - c).length() + k).fold(0.0f32, f32::max)]);
    }
    out.data.iter().all(|v| v.is_finite()).then_some(out)
}

// ---------------------------------------------------------------------------------------------------------------------
// Zeichnen
// ---------------------------------------------------------------------------------------------------------------------

// Eine Fläche des Modells: MultiMesh aus ihrem Netz, Instanz im Szenario der Welt (beim ersten Zeichnen angelegt)
pub struct Surface {
    pub mesh: Gd<Mesh>,
    pub material: Gd<Material>,
    pub shadow: bool, // deckend: wirft Schatten wie das MeshInstance3D des Halters
    rids: Option<(Rid, Rid)>, // MultiMesh, Instanz
    cap: usize,
    shown: bool,
    fresh: bool, // Datentextur noch nicht am Material
}

impl Surface {
    pub fn new(mesh: Gd<Mesh>, material: Gd<Material>, shadow: bool) -> Surface {
        Surface { mesh, material, shadow, rids: None, cap: 0, shown: false, fresh: true }
    }

    fn hide(&mut self, rs: &mut Gd<RenderingServer>) {
        if let (true, Some((_, inst))) = (self.shown, self.rids) {
            rs.instance_set_visible(inst, false);
            self.shown = false;
        }
    }

    // offset (Versatz in Godots Sortierung nach Entfernung): Modelle eines GFX an derselben Stelle in der Reihenfolge der Elemente wie
    // das Original (RegisterEleForRender), sonst Zufall; die Flächen eines Modells haben dieselbe Hülle und kommen wie die Flächen
    // eines MeshInstance3D (Halter): die letzte zuerst. Das Original zeichnet in der Reihenfolge der Datei, dafür mit Tiefe (WriteZ)
    // auch beim Ausblenden - die schreibt hier wie im Treiber nur ein Modell mit Pixel-Shader
    fn draw(&mut self, rs: &mut Gd<RenderingServer>, scenario: Rid, offset: f32, n: usize, aabb: Aabb, first: usize, data: Rid, renew: bool) {
        let (mm, inst) = match self.rids {
            Some(r) => r,
            None => {
                let mm = rs.multimesh_create();
                rs.multimesh_set_mesh(mm, self.mesh.get_rid());
                let inst = rs.instance_create2(mm, scenario);
                rs.instance_geometry_set_material_override(inst, self.material.get_rid());
                rs.instance_geometry_set_cast_shadows_setting(inst, if self.shadow { ShadowCastingSetting::ON } else { ShadowCastingSetting::OFF });
                rs.instance_set_pivot_data(inst, offset, true);
                self.shown = true;
                self.rids = Some((mm, inst));
                (mm, inst)
            }
        };
        if n > self.cap {
            let cap = n.next_power_of_two();
            rs.multimesh_allocate_data_ex(mm, cap as i32, MultimeshTransformFormat::TRANSFORM_3D).done();
            let one = [1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0f32];
            let all: PackedFloat32Array = one.iter().copied().cycle().take(cap * 12).collect();
            rs.multimesh_set_buffer(mm, &all);
            self.cap = cap;
        }
        rs.multimesh_set_visible_instances(mm, n as i32);
        rs.multimesh_set_custom_aabb(mm, aabb);
        let m = self.material.get_rid();
        rs.material_set_param(m, "fw_first", &(first as i32).to_variant());
        if self.fresh || renew {
            rs.material_set_param(m, "fw_emit", &data.to_variant());
            self.fresh = false;
        }
        if !self.shown {
            rs.instance_set_visible(inst, true);
            self.shown = true;
        }
    }

    fn free(&mut self) {
        if let Some((mm, inst)) = self.rids.take() {
            let mut rs = RenderingServer::singleton();
            rs.free_rid(inst);
            rs.free_rid(mm);
        }
    }
}

// Flächen, die dieselben Instanzen zeichnen: alle eines Elements, bzw. getrennt die voll deckenden und die ausblendenden (nur
// Modelle mit Reflexions-Shader: ihr Material ist deckend, beim Ausblenden zeichnet die durchsichtige Fassung)
#[derive(Default)]
pub struct Layer {
    pub surfaces: Vec<Surface>,
    frames: Vec<T4>,
    keys: Vec<f32>, // Abstand zur Kamera je Instanz (nur sort)
    count: usize,
    lo: Vector3, // Hülle aller Instanzen dieses Bilds
    hi: Vector3,
    offset: usize,
}

pub struct ModelSet {
    pub layers: Vec<Layer>,
    pub times: Vec<f32>, // Zeit (s) je Zeile der gebackenen Aktion
    pub length: f64, // s
    pub loops: i32,
    pub bounds: Vec<f32>, // je Zeile Kugel um das Modell (Raum des Modells): Mitte, Radius
    pub sort: bool, // durchsichtig gemischt: Instanzen von hinten nach vorn wie bisher Godot die einzelnen Modelle
    pub cull: bool, // wirft keinen Schatten: Instanzen außerhalb des Bilds weglassen
    pub eps: Vec<PsTrack>,
    pub has_eps: bool,
    pub rank: usize, // Platz unter den Modellen des GFX
}

impl ModelSet {
    pub fn stride(&self) -> usize {
        MODEL_FRAME + if self.has_eps { EPS_N } else { 0 }
    }

    // Instanz dieses Bilds: Lage des Modells in der Welt, Farbe (Keypoint * Tönung, Alpha samt GFX), Aktions- und Elementzeit
    pub fn push(&mut self, world: &Transform3D, color: T4, action_ms: f64, el_ms: f64, cam: Option<Vector3>, frustum: &[Plane]) -> bool {
        let row = action_row(action_ms, self.length, &self.times, self.loops);
        let k = (row.round() as usize).min(self.bounds.len() / 4 - 1) * 4;
        let c = *world * Vector3::new(self.bounds[k], self.bounds[k + 1], self.bounds[k + 2]);
        let b = &world.basis;
        let r = self.bounds[k + 3] * b.col_a().length().max(b.col_b().length()).max(b.col_c().length());
        if self.cull && frustum.iter().any(|p| p.distance_to(c) > r) {
            return false;
        }
        let layer = if self.layers.len() > 1 && color[3] < 0.999 { 1 } else { 0 };
        let last = self.times.len().max(1) as f32 - 1.0;
        let eps = if self.has_eps { Some(eps_at(&self.eps, el_ms)) } else { None };
        let sort = self.sort || layer == 1;
        let l = &mut self.layers[layer];
        if l.count == 0 {
            l.lo = Vector3::splat(f32::MAX);
            l.hi = Vector3::splat(f32::MIN);
        }
        let m = b.rows;
        let o = world.origin;
        l.frames.extend_from_slice(&[[m[0].x, m[0].y, m[0].z, o.x], [m[1].x, m[1].y, m[1].z, o.y], [m[2].x, m[2].y, m[2].z, o.z], color,
            [row, last, el_ms as f32, 0.0]]);
        if let Some(e) = eps {
            l.frames.extend_from_slice(&e);
        }
        if sort {
            l.keys.push(cam.map(|k| k.distance_squared_to(c)).unwrap_or(0.0));
        }
        l.count += 1;
        l.lo = l.lo.coord_min(c - Vector3::splat(r));
        l.hi = l.hi.coord_max(c + Vector3::splat(r));
        true
    }

    // Instanzen dieses Bilds hinter die übrigen Daten der Emitter-Tabelle -> gezeichnete Modelle
    pub fn append(&mut self, data: &mut Vec<T4>) -> usize {
        let stride = self.stride();
        let mut n = 0;
        for l in self.layers.iter_mut() {
            l.offset = data.len();
            n += l.count;
            if l.keys.len() > 1 {
                let mut order: Vec<usize> = (0..l.count).collect();
                order.sort_by(|a, b| l.keys[*b].total_cmp(&l.keys[*a]));
                for k in order {
                    data.extend_from_slice(&l.frames[k * stride..(k + 1) * stride]);
                }
                l.frames.clear();
            } else {
                data.append(&mut l.frames);
            }
            l.keys.clear();
        }
        n
    }

    // Zeichnen: base = erster Texel der angehängten Daten in der Emitter-Tabelle, data = ihre Textur -> Zeichenaufrufe
    pub fn flush(&mut self, rs: &mut Gd<RenderingServer>, scenario: Option<Rid>, base: usize, data: Option<Rid>, renew: bool) -> i64 {
        let mut draws = 0;
        for l in self.layers.iter_mut() {
            let n = std::mem::take(&mut l.count);
            for (order, s) in l.surfaces.iter_mut().enumerate() {
                match (n > 0, scenario, data) {
                    (true, Some(sc), Some(d)) => {
                        s.draw(rs, sc, self.rank as f32 * RANK_OFFSET - order as f32 * ORDER_OFFSET, n, Aabb::new(l.lo, l.hi - l.lo), base + l.offset, d, renew);
                        draws += 1;
                    }
                    _ => {
                        s.fresh |= renew;
                        s.hide(rs);
                    }
                }
            }
        }
        draws
    }

    pub fn free(&mut self) {
        for s in self.layers.iter_mut().flat_map(|l| l.surfaces.iter_mut()) {
            s.free();
        }
    }
}
