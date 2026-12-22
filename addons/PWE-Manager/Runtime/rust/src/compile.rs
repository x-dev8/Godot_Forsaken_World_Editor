// Übersetzer .gfx-Text -> Kompilat (Performance-Fahrplan 3, N2 Durchstich: nur Decals 100 / 101 / 102).
// Rechnet die Werte genau so aus den Daten wie der Knoten-Aufbau create_id_100.gd / create_id_101.gd mit dem Universal-
// Shader (gfx_universal_decal.gd _pack): Zeiten des Elements, GlobalLoopTime des Kopfs, Keypoint 0 als Grundzustand, die
// CtrlMethods aller Keypoints mit Beginn und Dauer ihres Keypoints, die Bahnen 102 / 103 getrennt.
// Was die native Laufzeit noch nicht kann, steht in problems - die GFX bleibt dann Knoten-Szene (Fahrplan C2). notes nennt,
// was wie bei den Knoten bewusst nicht zählt.

use godot::prelude::{Basis, Vector3};

use crate::program::*;
use crate::text::{self, Block, Ctrl, Element, GfxText};

pub struct Compiled {
    pub program: Program,
    pub problems: Vec<String>,
    pub notes: Vec<String>,
    // Ringe / Modelle an Partikeln (CO_ELEMENT): (Endung "#Elementnummer", GFX nur mit diesem Element) - der Paketbau hängt
    // sie unter "<Pfad>#n" dazu (with_subs)
    pub subs: Vec<(String, Program)>,
}

// Übersetzte GFX samt ihren Element-Kopien als Einträge eines Pakets: Verweise "#n" bekommen den Pfad der GFX davor
pub fn with_subs(path: &str, c: Compiled) -> Vec<(String, Program)> {
    let mut main = c.program;
    for co in main.containers.iter_mut().filter(|x| x.cflags & CO_ELEMENT != 0) {
        co.path = format!("{}{}", path, co.path);
    }
    let mut out = vec![(path.to_string(), main)];
    out.extend(c.subs.into_iter().map(|(end, p)| (format!("{}{}", path, end), p)));
    out
}

// Name eines Paket-Eintrags, der nur Kopien an Partikeln dient (kein Pfad der Spieldaten enthält "#")
pub fn is_sub(path: &str) -> bool {
    path.contains('#')
}

const CTRL_TYPES: [i32; 10] = [100, 101, 104, 105, 106, 107, 108, 109, 110, 111]; // Liste in create_id_100.gd
const LAYER_RANK: [(i32, i32); 9] = [(0, 0), (1, -1), (2, 1), (3, -2), (4, 2), (5, -3), (6, 3), (7, -4), (8, 4)];
const ORDER_STEP: i32 = 25;
const PRIORITY_MIN: i32 = -128; // Material.RENDER_PRIORITY_MIN (Warp)
const PRIORITY_MAX: i32 = 127;
const PARTICLE_KINDS: [i32; 6] = [120, 121, 122, 123, 124, 125]; // C2a, 125 (Kurve) seit S3b, 122 (Modellflächen) seit S3k
const CURVE_DIV: usize = 5; // _div_num in A3DGFXKeyPoint.cpp (gfx_curve_path.gd DIV_NUM)
const MAX_QUOTA: i64 = 750; // create_id_120.gd MAX_QUOTA (_max_quota in A3DParticleSystemEx.cpp)
const EMITTER_CTRLS: [i32; 10] = [100, 101, 104, 105, 106, 107, 108, 109, 110, 111]; // create_id_120.gd EMITTER_CTRL_TYPES
const AFFECTOR_CTRLS: [i32; 12] = [100, 101, 102, 103, 104, 105, 106, 107, 108, 109, 110, 111];

fn f(b: &Block, key: &str, def: f32) -> f32 {
    b.get(key).map(text::to_float).unwrap_or(def)
}

fn bit(cond: bool, b: u32) -> u32 {
    if cond {
        b
    } else {
        0
    }
}

// Zeiten eines Elements wie _create_sprite_with_shader / _get_max_time_for_header: (Start, Ende ohne Ersatz, endlos)
fn element_times(e: &Element) -> (f32, f32, bool) {
    let start = f(&e.data, "StartTime", 0.0);
    let mut total = start;
    let mut endless = false;
    for kp in &e.keypoints {
        if let Some(ts) = kp.data.get("TimeSpan") {
            let ts = text::to_float(ts);
            if ts == -1.0 {
                endless = true;
            } else if ts > 0.0 {
                total += ts;
            }
        }
    }
    (start, total, endless)
}

// Kamerawackeln, das nie wirkt: das Rauschen des Kopfs (CtrlType 112) endet bei EndTime 0 s, die GFX-Zeit ist beim ersten
// Wackel-Takt aber schon >= 2 ms (A3DGFXEx::TickAnimation: GFX_MIN_TICK_TIME, dann A3DGFXKeyPointCtrlBase::Tick: t <= EndTime) -
// z.B. die Fensterlichter 窗户框子光 der Städte
fn shake_never(h: &Block) -> bool {
    let end = f(h, "EndTime", -1.0);
    end >= 0.0 && end < 0.002 && f(h, "StartTime", 0.0) <= end
}

// Kopf-Schalter (S3a) wie gfx_data_node.gd _read_cfg: FaceToViewer / FadeByDist / NoChangeDir als Bits, ShakeCam nur mit dem
// Rauschen CtrlType 112 im Kopf (sonst wackelt auch der Knoten-Kopf nicht)
fn compile_head(h: &Block, p: &mut Program, notes: &mut Vec<String>) {
    let on = |k: &str| h.get(k).map(text::to_bool).unwrap_or(false);
    p.head_flags |= bit(on("FaceToViewer"), HEAD_FACE) | bit(on("FadeByDist"), HEAD_FADE) | bit(on("NoChangeDir"), HEAD_NO_DIR);
    if p.head_flags & HEAD_FADE != 0 {
        p.head.fade_start = f(h, "FadeStart", 10.0);
        p.head.fade_end = f(h, "FadeEnd", 50.0); // A3DGFXEx: m_fFadeStart 10, m_fFadeEnd 50
    }
    let shake = h.get("ShakeCam").map(text::to_int).unwrap_or(0);
    if shake == 0 {
        return;
    }
    if h.get("CtrlType").map(text::to_int) != Some(112) {
        notes.push("Kopf: ShakeCam ohne Rauschen (CtrlType 112) - wackelt nie (wie die Knoten)".to_string());
        return;
    }
    if shake_never(h) {
        notes.push("Kopf: ShakeCam mit EndTime 0 - wackelt nie (wie im Original)".to_string());
        return;
    }
    p.head_flags |= HEAD_SHAKE;
    p.head.shake = shake.clamp(0, u32::MAX as i64) as u32;
    p.head.shake_start = f(h, "StartTime", 0.0);
    p.head.shake_end = f(h, "EndTime", -1.0);
    p.head.shake_amp = f(h, "Amplitude", 2.0);
    p.head.shake_wave = f(h, "WaveLen", 1.0);
    p.head.shake_pers = f(h, "Persistence", 0.25);
    p.head.shake_oct = (f(h, "OctaveNum", 5.0) as i32) as f32;
    p.head.shake_period = (f(h, "ShakePeriod", 0.0) as i32) as f32;
    p.head.shake_by_dist = h.get("ShakeByDistance").map(text::to_bool).unwrap_or(true);
    p.head.shake_attenu = f(h, "ShakeCamAttenu", 30.0);
    p.head.shake_damp = (f(h, "ShakeDamp", 0.0) as i32).max(0) as u32;
}

pub fn compile(src: &str) -> Compiled {
    let gfx = text::parse(src);
    compile_parsed(&gfx)
}

pub fn compile_parsed(gfx: &GfxText) -> Compiled {
    let mut problems: Vec<String> = Vec::new();
    let mut notes: Vec<String> = Vec::new();
    let h = &gfx.header;
    let mut p = Program {
        play_speed: f(h, "PlaySpeed", 1.0),
        default_alpha: f(h, "DefaultAlpha", 1.0),
        default_scale: f(h, "DedaultScale", 1.0),
        head_flags: bit(h.get("2DRender").map(text::to_bool).unwrap_or(false), HEAD_2D_RENDER),
        ..Default::default()
    };
    compile_head(h, &mut p, &mut notes);
    // ohne Elemente (nur Kopf, S3e): zeichnet nichts und endet nicht von selbst - wie die Knoten-Szene (end_ms unendlich)

    // GlobalLoopTime: längstes nicht endloses Element aller Elemente der Datei
    let mut loop_ms = 0.0f32;
    for e in &gfx.elements {
        let (_, total, endless) = element_times(e);
        if !endless && total > loop_ms {
            loop_ms = total;
        }
    }
    p.global_loop = if loop_ms <= 0.0 { 3000.0 } else { loop_ms };

    // DummyEle (A3DGFXElement::SetDummyEle): Element an den Partikeln statt ihrer Flächen - der letzte Eintrag dieses Namens
    // (m_EleMap) und nur, wenn er IsDummy hat. Sonst (auch ohne Ziel) zeichnen die Partikel ihre Flächen und das Ziel sich
    // selbst; an anderen Elementen (Band, Container) wertet das Original DummyEle nicht aus (S3h).
    let dummy_of = |e: &Element| -> Option<usize> {
        let n = e.data.get("DummyEle").map(|v| v.trim()).filter(|v| !v.is_empty() && *v != "0")?;
        let t = gfx.elements.iter().rposition(|x| x.data.get("Name").map(|m| m.trim() == n).unwrap_or(false))?;
        if gfx.elements[t].data.get("IsDummy").map(text::to_bool).unwrap_or(false) { Some(t) } else { None }
    };
    let mut dummy_at: Vec<(usize, usize)> = Vec::new(); // (Element der Datei, Platz seines Dummy-Containers)
    let mut pending: Vec<(usize, usize)> = Vec::new(); // (Partikel, Element des Dummys)
    let mut subs: Vec<(String, Program)> = Vec::new();
    let mut owners: Vec<(usize, u32, usize)> = Vec::new(); // BindEle: (Element der Datei, Liste BL_*, Platz in der Liste)
    for (idx, e) in gfx.elements.iter().enumerate() {
        let name = e.data.get("Name").unwrap_or("").to_string();
        let label = format!("Element {} ({}, {})", idx + 1, e.id, name);
        if PARTICLE_KINDS.contains(&e.id) {
            let dummy = dummy_of(e);
            if dummy.is_none() && e.data.get("DummyEle").map(|v| !v.trim().is_empty() && v.trim() != "0").unwrap_or(false) {
                notes.push(format!("{}: DummyEle ohne Element mit IsDummy - die Partikel zeichnen sich selbst (wie im Original)", label));
            }
            if let Some(mut d) = compile_particle(e, idx, &mut p, &label, &mut problems, &mut notes, &gfx.header) {
                d.dummy = -1;
                if let Some(t) = dummy {
                    d.pflags |= PA_DUMMY;
                    let te = &gfx.elements[t];
                    let tl = format!("Element {} ({}, {})", t + 1, te.id, te.data.get("Name").unwrap_or(""));
                    match te.id {
                        200 => pending.push((p.particles.len(), t)),
                        110 => {
                            let mut own = te.clone();
                            own.data.set("IsDummy", "0");
                            if let Some(mut r) = compile_ribbon(&own, t, &mut p, &tl, &mut problems, &mut notes, &gfx.header) {
                                r.rflags |= RB_DUMMY | RB_WORLD;
                                r.emitter = p.particles.len() as i32;
                                p.ribbons.push(r);
                                if let Some(ps) = pixel_shader(te, BL_RIBBON, p.ribbons.len() - 1) {
                                    p.shaders.push(ps);
                                }
                                if te.data.get("Bind").map(|v| v.trim() != "0").unwrap_or(true) {
                                    notes.push(format!("{}: Bind am Band der Partikel - die Stücke bleiben in der Welt", tl));
                                }
                            }
                        }
                        140 | 160 | 190 => {
                            pending.push((p.particles.len(), t));
                            let end = format!("#{}", t + 1);
                            if !subs.iter().any(|s| s.0 == end) {
                                if let Some(sp) = compile_copy(te, t, &tl, &mut problems, &mut notes, &gfx.header) {
                                    subs.push((end, sp));
                                }
                            }
                        }
                        // Decals zeichnen als Dummy nichts: ohne eigenen Takt hat FillVertexBuffer keinen Keypoint
                        // (GetCurKeyPoint false); Partikel-Elemente ohne Takt haben keine Partikel
                        100..=102 | 120..=125 => {
                            notes.push(format!("{}: DummyEle mit Element-Art {} - zeichnet wie im Original nichts", label, te.id));
                        }
                        _ => problems.push(format!("{}: DummyEle mit Element-Art {} (Kopien an den Partikeln) noch nicht nativ",
                            label, te.id)),
                    }
                }
                p.particles.push(d);
                owners.push((idx, BL_PARTICLE, p.particles.len() - 1));
            }
            continue;
        }
        if e.id == 130 {
            if let Some(l) = compile_light(e, &label, &mut problems, &mut notes) {
                p.lights.push(l);
                owners.push((idx, BL_LIGHT, p.lights.len() - 1));
            }
            continue;
        }
        if e.id == 170 {
            if let Some(so) = compile_sound(e, &label, &mut problems, &mut notes) {
                p.sounds.push(so);
            }
            continue;
        }
        if e.id == 140 || e.id == 190 {
            if let Some(r) = compile_ring(e, idx, &mut p, &label, &mut problems, &mut notes, &gfx.header) {
                p.rings.push(r);
                owners.push((idx, BL_RING, p.rings.len() - 1));
            }
            continue;
        }
        if e.id == 210 || e.id == 211 {
            if let Some(g) = compile_grid(e, idx, &mut p, &label, &mut problems, &mut notes, &gfx.header) {
                p.grids.push(g);
                owners.push((idx, BL_GRID, p.grids.len() - 1));
            }
            continue;
        }
        if e.id == 160 || e.id == 230 {
            if let Some(m) = compile_model(e, idx, &label, &mut problems, &mut notes, &gfx.header) {
                p.models.push(m);
                owners.push((idx, BL_MODEL, p.models.len() - 1));
            }
            continue;
        }
        if e.id == 150 || e.id == 152 {
            if let Some(l) = compile_lightning(e, idx, &mut p, &label, &mut problems, &mut notes, &gfx.header) {
                p.lightnings.push(l);
                owners.push((idx, BL_LIGHTNING, p.lightnings.len() - 1));
            }
            continue;
        }
        if e.id == 110 {
            if let Some(r) = compile_ribbon(e, idx, &mut p, &label, &mut problems, &mut notes, &gfx.header) {
                p.ribbons.push(r);
                owners.push((idx, BL_RIBBON, p.ribbons.len() - 1));
            }
            continue;
        }
        if e.id == 180 || e.id == 220 {
            let make = if e.id == 180 { compile_ltn_trail } else { compile_phys };
            if let Some(r) = make(e, idx, &mut p, &label, &mut problems, &mut notes, &gfx.header) {
                p.ribbons.push(r);
                owners.push((idx, BL_RIBBON, p.ribbons.len() - 1));
            }
            continue;
        }
        if e.id == 200 {
            if gfx.elements.iter().any(|x| PARTICLE_KINDS.contains(&x.id) && dummy_of(x) == Some(idx)) {
                if let Some(c) = compile_dummy_container(e) {
                    p.containers.push(c);
                    dummy_at.push((idx, p.containers.len() - 1));
                }
                continue; // IsDummy: selbst nicht gezeichnet
            }
            if let Some(c) = compile_container(e, &label, &mut problems, &mut notes) {
                p.containers.push(c);
                owners.push((idx, BL_CONTAINER, p.containers.len() - 1));
            }
            continue;
        }
        if !(100..=102).contains(&e.id) {
            problems.push(format!("{}: Element-Art {} noch nicht nativ", label, e.id));
            continue;
        }
        match compile_decal(e, idx, &mut p, &label, &mut problems, &mut notes) {
            Some(d) => {
                p.decals.push(d);
                owners.push((idx, BL_DECAL, p.decals.len() - 1));
            }
            None => {}
        }
    }
    // Pixel-Shader der .sdr (S3f): Modus 1 - 6 an Decals, Partikeln, Ringen, Bändern, Gittern, Blitzen ins Programm; eine
    // unbekannte .sdr oder eine der Modell-Arten (ab 7) zeichnen die Knoten an diesen Elementen wie ohne - also auch hier nichts
    for &(idx, list, li) in &owners {
        if matches!(list, BL_DECAL | BL_PARTICLE | BL_RING | BL_RIBBON | BL_GRID | BL_LIGHTNING | BL_MODEL) {
            if let Some(ps) = pixel_shader(&gfx.elements[idx], list, li) {
                p.shaders.push(ps);
            }
        }
    }
    // BindEle: Bahn des Ziels an jedes gebundene Element (wie A3DGFXEx::UpdateBindEle über den Namen; gleiche Namen: der
    // letzte gilt wie in m_EleMap; fehlt das Ziel, ist das Element ungebunden)
    for (idx, list, li) in owners {
        let e = &gfx.elements[idx];
        let label = format!("Element {} ({}, {})", idx + 1, e.id, e.data.get("Name").unwrap_or(""));
        let Some(track) = bind_track(gfx, idx, &label, &mut problems, &mut notes) else {
            continue;
        };
        let b = Some(Box::new(track));
        match list {
            BL_DECAL => p.decals[li].bind = b,
            BL_PARTICLE => {
                p.particles[li].bind = b;
                p.particles[li].pflags |= PA_BIND_ELE;
                crate::bind::fill_table(&mut p.particles[li]);
            }
            BL_RING => p.rings[li].bind = b,
            BL_RIBBON => p.ribbons[li].bind = b,
            BL_GRID => p.grids[li].bind = b,
            BL_LIGHT => p.lights[li].bind = b,
            BL_LIGHTNING => p.lightnings[li].bind = b,
            BL_MODEL => p.models[li].bind = b,
            _ => p.containers[li].bind = b,
        }
    }
    // Ringe / Modelle an Partikeln: je Element ein Dummy-Container mit der angelegten GFX
    for (end, _) in &subs {
        p.containers.push(Container { cflags: CO_DUMMY | CO_GSCALE | CO_ELEMENT, play_speed: 1.0, path: end.clone(),
            ..Default::default() });
        dummy_at.push((end[1..].parse::<usize>().unwrap_or(1) - 1, p.containers.len() - 1));
    }
    // Partikel mit DummyEle: Index ihres Dummy-Containers (ohne GfxPath: keiner, sie zeigen nichts - wie die Knoten)
    for (j, t) in pending {
        p.particles[j].dummy = dummy_at.iter().find(|(e, _)| *e == t).map(|(_, i)| *i as i32).unwrap_or(-1);
    }
    canonical_textures(&mut p);
    Compiled { program: p, problems, notes, subs }
}

// GFX nur mit einem Ring / Paraboloid / Modell als Kopie an Partikeln (S3h, CO_ELEMENT): Lage = GetKeyPointMat(0) (Ort und
// Richtung von Keypoint 0, ohne Scale und Rad_2D) mal Lage des Partikels, Farbe nur die des Partikels; endlos, ohne
// CtrlMethods, Bildfolge / Kacheln stehen (Dummys ticken nicht), die Aktion eines Modells läuft ab der Emission
fn compile_copy(e: &Element, idx: usize, label: &str, problems: &mut Vec<String>, notes: &mut Vec<String>, head: &Block)
    -> Option<Program> {
    let mut own = e.clone();
    for (k, v) in [("IsDummy", "0"), ("StartTime", "0"), ("BindEle", ""), ("DummyEle", "")] {
        own.data.set(k, v);
    }
    own.keypoints.truncate(1);
    own.loose_ctrls.clear();
    if own.keypoints.is_empty() {
        own.keypoints.push(Default::default());
    }
    own.keypoints[0].data.set("TimeSpan", "-1");
    let plain = |kps: &mut Vec<KeyPoint>| {
        for k in kps.iter_mut() {
            k.color = [1.0; 4];
            k.scale = 1.0;
            k.rad = 0.0;
            k.ctrls.clear();
            k.curves.clear();
        }
    };
    let mut p = Program {
        play_speed: 1.0,
        default_alpha: 1.0,
        default_scale: 1.0,
        global_loop: 3000.0,
        head_flags: bit(head.get("2DRender").map(text::to_bool).unwrap_or(false), HEAD_2D_RENDER),
        ..Default::default()
    };
    if e.id == 160 {
        let mut m = compile_model(&own, idx, label, problems, notes, head)?;
        plain(&mut m.keypoints);
        m.mflags |= MO_FADE; // das Alpha kommt vom Partikel
        p.models.push(m);
        if let Some(ps) = pixel_shader(e, BL_MODEL, 0) {
            p.shaders.push(ps);
        }
    } else {
        let mut r = compile_ring(&own, idx, &mut p, label, problems, notes, head)?;
        plain(&mut r.keypoints);
        r.tex_interval = f32::MAX;
        r.speed1 = 0.0;
        r.speed2 = 0.0;
        p.rings.push(r);
        if let Some(ps) = pixel_shader(e, BL_RING, 0) {
            p.shaders.push(ps);
        }
    }
    Some(p)
}

// Texturen in der Reihenfolge, in der das Paket sie liest (Decals, Partikel, Ringe; pack.rs program) - sonst gäbe eine GFX mit
// einem Partikel vor einem Decal nach der Rundreise eine andere Reihenfolge (gleiche Verweise, aber nicht gleich)
fn canonical_textures(p: &mut Program) {
    let old = std::mem::take(&mut p.textures);
    let mut map: Vec<i32> = vec![-1; old.len()];
    let mut take = |t: &mut i32, out: &mut Vec<String>| {
        if *t >= 0 && (*t as usize) < old.len() {
            let i = *t as usize;
            if map[i] < 0 {
                out.push(old[i].clone());
                map[i] = (out.len() - 1) as i32;
            }
            *t = map[i];
        }
    };
    let mut out: Vec<String> = Vec::new();
    for d in p.decals.iter_mut() {
        take(&mut d.tex, &mut out);
    }
    for d in p.particles.iter_mut() {
        take(&mut d.tex, &mut out);
    }
    for d in p.rings.iter_mut() {
        take(&mut d.tex, &mut out);
    }
    for d in p.ribbons.iter_mut() {
        take(&mut d.tex, &mut out);
    }
    for d in p.grids.iter_mut() {
        take(&mut d.tex, &mut out);
    }
    for d in p.lightnings.iter_mut() {
        take(&mut d.tex, &mut out);
    }
    p.textures = out;
}

// Pixel-Shader eines Elements (S3f): ShaderFile mit Modus 1 - 6, an Modellen 1 - 9 (program.rs sdr_mode) samt ShaderTex und den
// PSConst-Spuren
// (Werte wie gfx_parser.gd _ps_value: bis zu 4 Zahlen mit Komma); None = keiner bzw. einer, den die Knoten nicht zeichnen
pub fn pixel_shader(e: &Element, list: u32, index: usize) -> Option<PixelShader> {
    let sdr = e.data.get("ShaderFile").unwrap_or("").trim().to_string();
    let mode = sdr_mode(&sdr);
    // Modelle (S3f Teil 2): auch die Modell-Arten 7 - 9 (高光, fur, streamlight ...) - gfx_model_160.gd baut sie
    let top = if list == BL_MODEL { 9 } else { 6 };
    if !(1..=top).contains(&mode) {
        return None;
    }
    let vec4 = |v: &str| {
        let mut out = [0.0f32; 4];
        for (k, part) in v.split(',').take(4).enumerate() {
            out[k] = part.trim().parse::<f32>().unwrap_or(0.0);
        }
        out
    };
    let int = |v: Option<&str>| v.map(|x| x.trim().parse::<i32>().unwrap_or(0)).unwrap_or(0);
    let consts = e.ps_consts.iter().map(|c| PsTrack {
        index: int(c.data.get("PSConstIndex")),
        value: vec4(c.data.get("PSConstValue").unwrap_or("")),
        loops: int(c.data.get("PSLoopCount")),
        targets: c.targets.iter().map(|t| (int(t.data.get("PSInterval")), vec4(t.data.get("PSConstValue").unwrap_or(""))))
            .collect(),
    }).collect();
    Some(PixelShader {
        list,
        index: index as u32,
        sdr,
        tex: e.data.get("ShaderTex").unwrap_or("").trim().to_string(),
        consts,
    })
}

fn compile_decal(e: &Element, idx: usize, p: &mut Program, label: &str, problems: &mut Vec<String>,
    notes: &mut Vec<String>) -> Option<Decal> {
    let d0 = &e.data;
    let n_before = problems.len();
    let truthy = |k: &str| d0.get(k).map(text::to_bool).unwrap_or(false);
    // Pixel-Shader (ShaderFile / PSConst): S3f, compile_parsed hängt sie über pixel_shader an (Modus 1 - 6)
    if !d0.has("Width") || !d0.has("Height") {
        problems.push(format!("{}: ohne Width / Height (Größe aus der Textur) noch nicht nativ", label));
    }
    if !e.affectors.is_empty() || !e.loose_ctrls.is_empty() {
        problems.push(format!("{}: Affektoren / CtrlMethods ohne Keypoint noch nicht nativ", label));
    }
    if truthy("IsDummy") {
        // Dummy-Elemente zeichnet Angelica nur als Kopien an Partikeln (create_id_200.gd build_elements blendet sie aus)
        notes.push(format!("{}: IsDummy - nicht gezeichnet", label));
        return None;
    }
    let ctrls: Vec<&Ctrl> = e.all_ctrls();
    // CurveMove 110 (S3g): path_keypoints - Ort und Richtung dann wie das Original (kpeval.rs)
    for c in &ctrls {
        if !CTRL_TYPES.contains(&c.ctype) && c.ctype != 102 && c.ctype != 103 {
            notes.push(format!("{}: CtrlType {} wird wie bei den Knoten nicht ausgewertet", label, c.ctype));
        }
    }
    if e.keypoints.len() > 1 {
        notes.push(format!("{}: {} Keypoints - wie bei den Knoten zählt Keypoint 0 als Grundzustand, die übrigen nur mit ihren CtrlMethods",
            label, e.keypoints.len()));
    }
    if problems.len() > n_before {
        return None;
    }

    let (start, total0, endless) = element_times(e);
    let total = if total0 <= start && !endless { start + 3000.0 } else { total0 };

    // Mischen: DestBlend 2 / 4 = additiv, SrcBlend 2 (ONE) zählt Alpha nicht (gfx_parser.gd apply_src_blend)
    // Warp: immer Alpha-Mischen (gfx_parser.gd warp_fragment: gezeigt wird nur das verschobene Bild)
    let warp = truthy("Warp");
    let dest = d0.get("DestBlend").unwrap_or("");
    let blend_add = (dest == "2" || dest == "4") && !warp;
    let src_one = d0.get("SrcBlend").unwrap_or("5").trim() == "2";

    // Zeichenrang wie gfx_parser.gd element_priority: Ebene * 25 + Platz in der Datei
    let layer = d0.get("RenderLayer").map(|v| text::to_int(v) as i32).unwrap_or(0);
    let rank = LAYER_RANK.iter().find(|(l, _)| *l == layer).map(|(_, r)| *r).unwrap_or(0);
    // Warp zuerst (WARP_PRIORITY), die übrigen GFX darüber - sonst deckte er sie mit dem bloßen Hintergrund zu
    let priority = if warp {
        PRIORITY_MIN
    } else {
        (rank * ORDER_STEP + (idx as i32).clamp(0, ORDER_STEP - 1)).clamp(PRIORITY_MIN + 1, PRIORITY_MAX)
    };

    let tex = match d0.get("TexFile") {
        Some(t) if !t.is_empty() => {
            let t = t.to_string();
            match p.textures.iter().position(|x| *x == t) {
                Some(i) => i as i32,
                None => {
                    p.textures.push(t);
                    (p.textures.len() - 1) as i32
                }
            }
        }
        _ => -1,
    };

    let mut d = Decal {
        kind: e.id as u32,
        priority,
        tex,
        flags: bit(blend_add, EL_BLEND_ADD)
            | bit(src_one, EL_SRC_ONE)
            | bit(endless, EL_ENDLESS)
            | bit(d0.has("Width"), EL_HAS_W)
            | bit(d0.has("Height"), EL_HAS_H)
            | bit(truthy("RotFromView"), EL_ROT_FROM_VIEW)
            | bit(d0.nth("NoScale", 0).map(text::to_bool).unwrap_or(false), EL_NO_SCALE_1)
            | bit(d0.nth("NoScale", 1).map(text::to_bool).unwrap_or(false), EL_NO_SCALE_2)
            | bit(truthy("TileMode"), EL_TILE)
            | bit(truthy("UReverse"), EL_U_REV)
            | bit(truthy("VReverse"), EL_V_REV)
            | bit(truthy("UVExchg"), EL_UV_EXCHG)
            | bit(d0.has("CanDoFadeOut") && !truthy("CanDoFadeOut"), EL_NO_FADE)
            | bit(total0 <= start && !endless, EL_ZERO_SPAN)
            | bit(truthy("MatchSurface"), EL_SURFACE)
            | bit(warp, EL_WARP)
            | bit(truthy("SurfaceUseParentDir"), EL_SURFACE_PARENT_DIR),
        start,
        total,
        // fehlende Hauptparameter: GLSL-Standard 0 (Universal-Shader ohne Ersatzwert)
        repeat: d0.get("RepeatCount").map(|v| text::to_int(v) as f32).unwrap_or(0.0),
        delay: d0.get("RepeatDelay").map(|v| text::to_int(v) as f32).unwrap_or(0.0),
        width: f(d0, "Width", 0.0),
        height: f(d0, "Height", 0.0),
        org1: d0.nth("OrgPt", 0).map(text::to_float).unwrap_or(0.5),
        org2: d0.nth("OrgPt", 1).map(text::to_float).unwrap_or(0.5),
        tex_row: d0.get("TexRow").map(|v| text::to_int(v) as f32).unwrap_or(0.0),
        tex_col: d0.get("TexCol").map(|v| text::to_int(v) as f32).unwrap_or(0.0),
        tex_interval: d0.get("TexInterval").map(|v| text::to_int(v) as f32).unwrap_or(50.0),
        speed1: d0.nth("TexSpeed", 0).map(text::to_float).unwrap_or(0.0),
        speed2: d0.nth("TexSpeed", 1).map(text::to_float).unwrap_or(0.0),
        kp0_color: [1.0, 1.0, 1.0, 1.0],
        kp0_dir: [0.0, 0.0, 0.0, 1.0],
        kp0_pos: [0.0; 3],
        kp0_scale: 1.0,
        ..Default::default()
    };
    if let Some(kp0) = e.keypoints.first() {
        let k = &kp0.data;
        if let Some(v) = k.get("Color") {
            d.kp0_color = text::argb_int(v);
        }
        if let Some(v) = k.get("Direction") {
            d.kp0_dir = text::to_vec::<4>(v);
        }
        if let Some(v) = k.get("Position") {
            d.kp0_pos = text::to_vec::<3>(v);
        }
        if let Some(v) = k.get("Scale") {
            d.kp0_scale = text::to_float(v);
        }
    }

    // Versatz wie create_id_100.gd am Ende: jede Fläche um Elementnummer * 0,001 entlang ihrer Blickrichtung (Richtung von
    // Keypoint 0 auf +Z; gegen Flimmern gleich liegender Flächen), auch die zweite Fläche des Kreuzes
    let q = d.kp0_dir;
    let len2 = q.iter().map(|v| v * v).sum::<f32>();
    let face = if e.keypoints.first().map(|k| k.data.has("Direction")).unwrap_or(false) && (len2 - 1.0).abs() <= 0.00001 {
        crate::eval::qrot_pub(q, [0.0, 0.0, 1.0])
    } else {
        [0.0, 0.0, 1.0]
    };
    let fl = (face[0] * face[0] + face[1] * face[1] + face[2] * face[2]).sqrt();
    let n = (idx + 1) as f32 * 0.001;
    if fl > 0.0 {
        d.shift = [face[0] / fl * n, face[1] / fl * n, face[2] / fl * n];
    }

    let (ctrls_e, orbits_e) = keypoint_ctrls(e, &ctrls);
    d.ctrls = ctrls_e;
    d.orbits = orbits_e;
    d.path = path_keypoints(e, &ctrls);
    Some(d)
}


// CtrlMethods der Keypoints wie create_id_100.gd / create_id_110.gd (_uinfo + gfx_universal_decal.gd _pack): Beginn und Dauer
// ihres Keypoints (Zählung über CtrlMethodCount; übrige: Beginn 0, offen), Bahnen 102 / 103 getrennt; Pfade 110 nicht hier
// (path_keypoints, S3g) - 100 / 104 im selben Keypoint wie ein Pfad sind gesperrt (blocked)
fn keypoint_ctrls(e: &Element, ctrls: &[&Ctrl]) -> (Vec<CtrlEntry>, Vec<OrbitEntry>) {
    let mut out: Vec<CtrlEntry> = Vec::new();
    let mut orbits: Vec<OrbitEntry> = Vec::new();
    // Beginn / Dauer des Keypoints je CtrlMethod (Zählung über CtrlMethodCount wie create_id_100.gd)
    let mut kp_of: Vec<(f32, f32)> = Vec::new();
    let mut cur = 0.0f32;
    for kp in &e.keypoints {
        let ts = kp.data.get("TimeSpan").map(text::to_float).unwrap_or(0.0);
        let ts_sec = if ts != -1.0 { ts * 0.001 } else { -1.0 };
        let n = kp.data.get("CtrlMethodCount").map(text::to_int).unwrap_or(0).max(0);
        for _ in 0..n {
            kp_of.push((cur, ts_sec));
        }
        if ts > 0.0 {
            cur += ts_sec;
        }
    }
    // nur Pfade, die GenPath annimmt (ab 3 Punkten) - sonst wirkt die CurveMove im Original gar nicht
    let path_bases: Vec<f32> = ctrls.iter().enumerate()
        .filter(|(_, c)| c.ctype == 110 && c.data.get("Count").map(text::to_int).unwrap_or(0) >= 3)
        .map(|(i, _)| kp_of.get(i).map(|x| x.0).unwrap_or(0.0)).collect();

    for (i, c) in ctrls.iter().enumerate() {
        let (base, dur) = kp_of.get(i).copied().unwrap_or((0.0, -1.0));
        let b = &c.data;
        let g = |k: &str| f(b, k, 0.0);
        if c.ctype == 102 || c.ctype == 103 {
            orbits.push(OrbitEntry {
                ty: c.ctype as u32,
                start: g("StartTime"),
                end: g("EndTime"),
                base,
                dur,
                vel: g("Vel"),
                acc: g("Acc"),
                pos: b.get("Pos").map(text::to_vec::<3>).unwrap_or([0.0; 3]),
                axis: b.get("Axis").map(text::to_vec::<3>).unwrap_or([0.0; 3]),
            });
            continue;
        }
        if !CTRL_TYPES.contains(&c.ctype) {
            continue;
        }
        let mut en = CtrlEntry {
            ty: c.ctype as u32,
            blocked: path_bases.contains(&base),
            start: g("StartTime"),
            end: g("EndTime"),
            base,
            dur,
            vel: g("Vel"),
            acc: g("Acc"),
            ..Default::default()
        };
        let v3 = |k: &str| {
            let v = b.get(k).map(text::to_vec::<3>).unwrap_or([0.0; 3]);
            [v[0], v[1], v[2], 0.0]
        };
        let color = |k: &str| b.get(k).map(text::argb_int).unwrap_or([0.0, 0.0, 0.0, 1.0]);
        match c.ctype {
            100 => en.a = v3("Dir"),
            110 => continue, // Pfad: path_keypoints
            104 => en.a = v3("Pos"),
            105 => {
                // ColorDelta "A, R, G, B" -> Color(r, g, b, a) (gfx_ctrl_105.gd), der Shader liest vec4(r, g, a, b)
                let parts: Vec<f32> = b.get("ColorDelta").unwrap_or("").split(',').map(text::to_float).collect();
                let c4 = if parts.len() >= 4 {
                    [parts[1] / 255.0, parts[2] / 255.0, parts[3] / 255.0, parts[0] / 255.0]
                } else {
                    [0.0, 0.0, 0.0, 1.0]
                };
                en.a = c4;
            }
            106 => en.a = v3("ScaleChage"),
            107 => {
                en.a = color("BaseColor");
                en.b = [g("Amplitude"), g("WaveLen"), g("Persistence"), b.get("OctaveNum").map(|v| text::to_int(v) as f32).unwrap_or(0.0)];
            }
            109 => {
                en.b = [g("Amplitude"), g("WaveLen"), g("Persistence"), b.get("OctaveNum").map(|v| text::to_int(v) as f32).unwrap_or(0.0)];
            }
            108 | 111 => {
                en.a = [b.nth("TimeSpan", 0), b.nth("TimeSpan", 1), b.nth("TimeSpan", 2), b.nth("TimeSpan", 3)]
                    .map(|v| v.map(text::to_float).unwrap_or(0.0));
                en.b = [b.nth("TimeSpan", 4).map(text::to_float).unwrap_or(0.0),
                    b.get("Count").map(|v| text::to_int(v) as f32).unwrap_or(0.0), 0.0, 0.0];
                let key = if c.ctype == 108 { "Color" } else { "Scale" };
                for s in 0..6 {
                    en.stages[s] = match b.nth(key, s) {
                        Some(v) if c.ctype == 108 => text::argb_int(v),
                        Some(v) => [text::to_float(v), 0.0, 0.0, 0.0],
                        None if c.ctype == 108 => [0.0, 0.0, 0.0, 1.0],
                        None => [0.0; 4],
                    };
                }
            }
            _ => {}
        }
        out.push(en);
    }
    (out, orbits)
}

// ---------------------------------------------------------------------------------------------------------------- Band

// Band 110 wie create_id_110.gd mit dem Universal-Shader (gfx_universal_decal.gd build_trail / _pack): Mischen, Zeichenrang,
// Warp, Tiefentest, Zeiten, SegLife, OrgPos1 / OrgPos2, Bildfolge / Kacheln, Keypoint 0 und die CtrlMethods (dazu Pfad 110),
// Bind 0 (Weltlage über die Lage-Geschichte), Versatz um die Elementnummer
#[allow(clippy::too_many_arguments)]
fn compile_ribbon(e: &Element, idx: usize, p: &mut Program, label: &str, problems: &mut Vec<String>, notes: &mut Vec<String>,
    head: &Block) -> Option<Ribbon> {
    let d0 = &e.data;
    let n_before = problems.len();
    let truthy = |k: &str| d0.get(k).map(text::to_bool).unwrap_or(false);
    // Pixel-Shader (ShaderFile / PSConst): S3f, compile_parsed hängt sie über pixel_shader an (Modus 1 - 6)
    // DummyEle am Band wertet das Original nicht aus (nur Partikel nutzen m_pDummy)
    if !e.loose_ctrls.is_empty() {
        problems.push(format!("{}: CtrlMethods ohne Keypoint noch nicht nativ", label));
    }
    // Warp (S3j): wie das Original nur das gezeigte Stück (A3DTrail hat nur die lebenden Stücke im Netz), Stärke = Alpha je
    // Ecke samt der weichen Enden wie die Knoten (v_base_color.a * mask). Der Knoten-Shader zeichnet das ganze Netz deckend
    // (Verschiebung 0 außerhalb des Stücks) und überdeckt dort andere Warp-Flächen (暗伤轨迹) - das bleibt den Knoten.
    if truthy("IsDummy") {
        notes.push(format!("{}: IsDummy - nicht gezeichnet", label));
        return None;
    }
    if problems.len() > n_before {
        return None;
    }
    if !e.affectors.is_empty() {
        notes.push(format!("{}: Affektoren am Band - wie bei den Knoten nicht ausgewertet", label));
    }
    let ctrls: Vec<&Ctrl> = e.all_ctrls();
    for c in &ctrls {
        if !CTRL_TYPES.contains(&c.ctype) && c.ctype != 102 && c.ctype != 103 {
            notes.push(format!("{}: CtrlType {} wird wie bei den Knoten nicht ausgewertet", label, c.ctype));
        }
    }
    let (start, total0, endless) = element_times(e);
    let zero = total0 <= start && !endless;
    let total = if zero { start + 3000.0 } else { total0 };
    let warp = truthy("Warp");
    let dest = d0.get("DestBlend").unwrap_or("");
    let blend_add = (dest == "2" || dest == "4") && !warp;
    let src_one = d0.get("SrcBlend").unwrap_or("5").trim() == "2";
    let two_d = head.get("2DRender").map(text::to_bool).unwrap_or(false);
    let layer = d0.get("RenderLayer").map(|v| text::to_int(v) as i32).unwrap_or(0);
    let rank = LAYER_RANK.iter().find(|(l, _)| *l == layer).map(|(_, r)| *r).unwrap_or(0);
    let priority = if warp {
        PRIORITY_MIN
    } else {
        (rank * ORDER_STEP + (idx as i32).clamp(0, ORDER_STEP - 1)).clamp(PRIORITY_MIN + 1, PRIORITY_MAX)
    };
    let tex = match d0.get("TexFile") {
        Some(t) if !t.is_empty() => {
            let t = t.to_string();
            match p.textures.iter().position(|x| *x == t) {
                Some(i) => i as i32,
                None => {
                    p.textures.push(t);
                    (p.textures.len() - 1) as i32
                }
            }
        }
        _ => -1,
    };
    let mut r = Ribbon {
        priority,
        tex,
        flags: bit(blend_add, EL_BLEND_ADD)
            | bit(src_one, EL_SRC_ONE)
            | bit(endless, EL_ENDLESS)
            | bit(truthy("TileMode"), EL_TILE)
            | bit(truthy("UReverse"), EL_U_REV)
            | bit(truthy("VReverse"), EL_V_REV)
            | bit(truthy("UVExchg"), EL_UV_EXCHG)
            | bit(d0.has("CanDoFadeOut") && !truthy("CanDoFadeOut"), EL_NO_FADE)
            | bit(zero, EL_ZERO_SPAN)
            | bit(two_d, EL_NO_ZTEST)
            | bit(warp, EL_WARP),
        rflags: bit(d0.get("Bind").map(|v| v.trim() == "0").unwrap_or(false), RB_WORLD),
        start,
        total,
        // fehlende Hauptparameter: GLSL-Standard 0 (Universal-Shader ohne Ersatzwert)
        repeat: d0.get("RepeatCount").map(|v| text::to_int(v) as f32).unwrap_or(0.0),
        delay: d0.get("RepeatDelay").map(|v| text::to_int(v) as f32).unwrap_or(0.0),
        seg_life: d0.get("SegLife").map(|v| text::to_int(v) as f32).unwrap_or(1000.0),
        fade_len: f(d0, "FadeLength", 0.15),
        org1: d0.get("OrgPos1").map(text::to_vec::<3>).unwrap_or([0.0; 3]),
        org2: d0.get("OrgPos2").map(text::to_vec::<3>).unwrap_or([0.0; 3]),
        tex_row: d0.get("TexRow").map(|v| text::to_int(v) as f32).unwrap_or(0.0),
        tex_col: d0.get("TexCol").map(|v| text::to_int(v) as f32).unwrap_or(0.0),
        tex_interval: d0.get("TexInterval").map(|v| text::to_int(v) as f32).unwrap_or(50.0),
        speed1: d0.nth("TexSpeed", 0).map(text::to_float).unwrap_or(0.0),
        speed2: d0.nth("TexSpeed", 1).map(text::to_float).unwrap_or(0.0),
        kp0_color: [1.0; 4],
        kp0_dir: [0.0, 0.0, 0.0, 1.0],
        kp0_pos: [0.0; 3],
        kp0_scale: 1.0,
        ..Default::default()
    };
    let mut face = [0.0f32, 0.0, 1.0];
    if let Some(kp0) = e.keypoints.first() {
        let k = &kp0.data;
        if let Some(v) = k.get("Color") {
            r.kp0_color = text::argb_int(v);
        }
        if let Some(v) = k.get("Direction") {
            r.kp0_dir = text::to_vec::<4>(v);
            face = crate::eval::qrot_pub(r.kp0_dir, [0.0, 0.0, 1.0]);
        }
        if let Some(v) = k.get("Position") {
            r.kp0_pos = text::to_vec::<3>(v);
        }
        if let Some(v) = k.get("Scale") {
            r.kp0_scale = text::to_float(v);
        }
    }
    // Versatz wie create_id_110.gd am Ende: Elementnummer * 0,001 entlang der Richtung von Keypoint 0
    let fl = (face[0] * face[0] + face[1] * face[1] + face[2] * face[2]).sqrt();
    let n = (idx + 1) as f32 * 0.001;
    if fl > 0.0 {
        r.shift = [face[0] / fl * n, face[1] / fl * n, face[2] / fl * n];
    }
    let (c, o) = keypoint_ctrls(e, &ctrls);
    r.ctrls = c;
    r.orbits = o;
    r.path = path_keypoints(e, &ctrls);
    // Keypoint ohne Richtung (xyz 0): 90 Grad um X wie create_id_110.gd (ribbon.rs) - schon hier als Grundrichtung, damit Bahnen
    // 102 darauf weiterdrehen wie bei den Knoten; CalcDir ersetzt sie wie eine gegebene Richtung
    for k in &mut r.path {
        if (k.dir[0] * k.dir[0] + k.dir[1] * k.dir[1] + k.dir[2] * k.dir[2]).sqrt() < 0.001 {
            k.dir = [std::f32::consts::FRAC_1_SQRT_2, 0.0, 0.0, std::f32::consts::FRAC_1_SQRT_2];
        }
    }
    Some(r)
}

// Blitz-Schweif 180 (S3k, A3DLtnTrail wie create_id_180.gd): als Band mit RB_LTN (ltrail.rs)
fn compile_ltn_trail(e: &Element, idx: usize, p: &mut Program, label: &str, problems: &mut Vec<String>, notes: &mut Vec<String>,
    head: &Block) -> Option<Ribbon> {
    let d0 = &e.data;
    let n_before = problems.len();
    let truthy = |k: &str| d0.get(k).map(text::to_bool).unwrap_or(false);
    if !e.loose_ctrls.is_empty() || !e.affectors.is_empty() {
        problems.push(format!("{}: Affektoren / CtrlMethods ohne Keypoint noch nicht nativ", label));
    }
    if d0.get("BindEle").map(|v| !v.trim().is_empty() && v.trim() != "0").unwrap_or(false) {
        problems.push(format!("{}: BindEle am Blitz-Schweif noch nicht nativ", label)); // in keiner GFX der Spieldaten
    }
    if problems.len() > n_before {
        return None;
    }
    if truthy("IsDummy") || e.keypoints.is_empty() {
        notes.push(format!("{}: IsDummy oder ohne Keypoints - nicht gezeichnet", label));
        return None;
    }
    if truthy("EnableMat") || truthy("EnablePos") {
        notes.push(format!("{}: EnableMat / EnablePos (Lage vom Spiel) - folgt wie bei den Knoten den Keypoints", label));
    }
    let nf = |k: &str, n: usize, def: f32| d0.nth(k, n).map(text::to_float).unwrap_or(def);
    let mut r = ribbon_base(e, idx, p, head);
    r.rflags = RB_LTN | bit(d0.get("Bind").map(|v| !text::to_bool(v)).unwrap_or(false), RB_WORLD);
    r.seg_life = d0.get("SegLife").map(|v| text::to_int(v) as f32).unwrap_or(1000.0);
    r.org1 = d0.nth("Pos", 0).map(text::to_vec::<3>).unwrap_or([0.0; 3]);
    r.org2 = d0.nth("Pos", 1).map(text::to_vec::<3>).unwrap_or([0.0; 3]);
    r.extra = vec![nf("Amp", 0, 0.05), nf("Amp", 1, 0.08), (godot_hash(&format!("Element_{}_0_ID_180", idx + 1)) & 0xFFFF) as f32];
    Some(r)
}

// Gemeinsames der Bänder mit eigenem Rechenweg (180, 220): Mischen, Textur, Zeichenrang, Zeiten, Keypoints
fn ribbon_base(e: &Element, idx: usize, p: &mut Program, head: &Block) -> Ribbon {
    let d0 = &e.data;
    let truthy = |k: &str| d0.get(k).map(text::to_bool).unwrap_or(false);
    let (start, total0, endless) = element_times(e);
    let zero = total0 <= start && !endless;
    let dest = d0.get("DestBlend").unwrap_or("");
    let layer = d0.get("RenderLayer").map(|v| text::to_int(v) as i32).unwrap_or(0);
    let rank = LAYER_RANK.iter().find(|(l, _)| *l == layer).map(|(_, r)| *r).unwrap_or(0);
    let tex = match d0.get("TexFile") {
        Some(t) if !t.is_empty() => match p.textures.iter().position(|x| x == t) {
            Some(i) => i as i32,
            None => {
                p.textures.push(t.to_string());
                (p.textures.len() - 1) as i32
            }
        },
        _ => -1,
    };
    let z_on = d0.get("ZEnable").map(text::to_bool).unwrap_or(true) && !head.get("2DRender").map(text::to_bool).unwrap_or(false);
    Ribbon {
        priority: (rank * ORDER_STEP + (idx as i32).clamp(0, ORDER_STEP - 1)).clamp(PRIORITY_MIN + 1, PRIORITY_MAX),
        tex,
        flags: bit(dest == "2" || dest == "4", EL_BLEND_ADD)
            | bit(d0.get("SrcBlend").unwrap_or("5").trim() == "2", EL_SRC_ONE)
            | bit(endless, EL_ENDLESS)
            | bit(d0.has("CanDoFadeOut") && !truthy("CanDoFadeOut"), EL_NO_FADE)
            | bit(zero, EL_ZERO_SPAN)
            | bit(!z_on, EL_NO_ZTEST),
        start,
        total: if zero { start + 3000.0 } else { total0 },
        repeat: d0.get("RepeatCount").map(|v| text::to_int(v) as f32).unwrap_or(1.0),
        delay: d0.get("RepeatDelay").map(|v| text::to_int(v) as f32).unwrap_or(0.0),
        kp0_color: [1.0; 4],
        kp0_dir: [0.0, 0.0, 0.0, 1.0],
        kp0_scale: 1.0,
        path: keypoints_of(e),
        ..Default::default()
    }
}

// Physik-Partikel 220 (S3k, A3DPhysEmitter wie create_id_220.gd): als Band mit RB_PHYS (phys.rs). Die Werte der .gphy neben der
// GFX schreibt der Paketbau als Zeile PhysParams hinter PhysDesc (Export/client_gfx.gd phys_line)
fn compile_phys(e: &Element, idx: usize, p: &mut Program, label: &str, problems: &mut Vec<String>, notes: &mut Vec<String>,
    head: &Block) -> Option<Ribbon> {
    let d0 = &e.data;
    let n_before = problems.len();
    let truthy = |k: &str| d0.get(k).map(text::to_bool).unwrap_or(false);
    let vals: Vec<f32> = d0.get("PhysParams").map(|v| v.split(',').map(text::to_float).collect()).unwrap_or_default();
    if vals.len() != crate::phys::PARAMS {
        problems.push(format!("{}: Physik-Partikel ohne PhysParams (Paketbau)", label));
    }
    let bound = d0.get("BindEle").map(|v| !v.trim().is_empty() && v.trim() != "0").unwrap_or(false);
    let tiles = ["TexRow", "TexCol"].iter().any(|k| d0.get(k).map(|v| text::to_int(v) > 1).unwrap_or(false));
    if !e.loose_ctrls.is_empty() || !e.affectors.is_empty() || bound || tiles || truthy("TileMode") || truthy("Warp") {
        problems.push(format!("{}: Affektoren / BindEle / Bildfolge / Warp an Physik-Partikeln noch nicht nativ", label)); // kommt nicht vor
    }
    if problems.len() > n_before {
        return None;
    }
    if truthy("IsDummy") || e.keypoints.is_empty() {
        notes.push(format!("{}: IsDummy oder ohne Keypoints - nicht gezeichnet", label));
        return None;
    }
    let mut r = ribbon_base(e, idx, p, head);
    r.rflags = RB_PHYS;
    r.extra = vals;
    let fl = |k: &str, def: f32| f(d0, k, def);
    r.extra.extend([fl("ParWidth", 1.0), fl("ParHeight", 1.0), fl("ScaleMin", 1.0), fl("ScaleMax", 1.0), fl("RotMin", 0.0), fl("RotMax", 0.0)]);
    for k in ["ColorMin", "ColorMax"] {
        r.extra.extend(d0.get(k).map(text::argb_int).unwrap_or([1.0; 4]));
    }
    r.extra.push(fl("IsFaceToView", 1.0));
    r.extra.push((godot_hash(&format!("Element_{}_0_ID_220", idx + 1)) & 0xFFFF) as f32);
    Some(r)
}

// ---------------------------------------------------------------------------------------------------------------- Licht

// Licht 130 (G8a) wie create_id_130.gd build_light_node: Typ, Reichweite, D3D-Dämpfung -> Godot (gleicher Wert und gleiche
// Steigung bei halber Range), Spot-Kegel, Glanz, Zeiten, Keypoints mit CtrlMethods (CtrlMethodCount je Keypoint)
fn compile_light(e: &Element, label: &str, problems: &mut Vec<String>, notes: &mut Vec<String>) -> Option<Light> {
    let d0 = &e.data;
    let n_before = problems.len();
    if !e.loose_ctrls.is_empty() {
        problems.push(format!("{}: CtrlMethods ohne Keypoint noch nicht nativ", label));
    }
    // CurveMove 110: S3g, keypoints_of baut die Pfade (kpeval.rs)
    if problems.len() > n_before {
        return None;
    }
    if e.keypoints.is_empty() {
        notes.push(format!("{}: Licht ohne Keypoints - leuchtet nie", label));
        return None;
    }
    let kind = match d0.get("LightType").map(text::to_int).unwrap_or(1) {
        2 => LI_SPOT,
        3 => LI_DIRECTIONAL,
        _ => LI_POINT,
    };
    let fd = |k: &str, def: f64| d0.get(k).map(|v| text::to_float(v) as f64).unwrap_or(def);
    let range = fd("Range", 10.0);
    let mut att = [
        d0.nth("Attenuation0", 0).map(|v| text::to_float(v) as f64).unwrap_or(0.0),
        d0.nth("Attenuation0", 1).map(|v| text::to_float(v) as f64).unwrap_or(0.1),
        d0.nth("Attenuation0", 2).map(|v| text::to_float(v) as f64).unwrap_or(0.0),
    ];
    let inner_use = d0.get("InnerUse").map(text::to_bool).unwrap_or(false);
    if inner_use {
        att = [0.0, 6.0 / range.max(0.001), 0.0]; // A3DGFXElement::SkinModelRenderAtOnce
    }
    let d = (range * 0.5).max(0.001);
    let denom = att[0] + att[1] * d + att[2] * d * d;
    let (decay, energy) = if denom <= 0.000001 {
        (0.0, 1.0)
    } else {
        let decay = (att[1] * d + 2.0 * att[2] * d * d) / denom;
        (decay, d.powf(decay) / denom)
    };
    let falloff = fd("FallOff", 1.0);
    let spot_att = if falloff <= 0.001 {
        64.0
    } else {
        ((1.0 / (1.0 - 0.5f64.powf(falloff))).ln() / 2.0f64.ln()).clamp(0.01, 64.0)
    };
    let spec = d0.get("Specular").map(text::argb_int).unwrap_or([0.0; 4]);

    // Zeiten wie _apply_time_settings (ohne Dauer: Start + 3000 ms)
    let start = d0.get("StartTime").map(text::to_float).unwrap_or(0.0);
    let mut total = start;
    let mut endless = false;
    for kp in &e.keypoints {
        if let Some(ts) = kp.data.get("TimeSpan") {
            let ts = text::to_float(ts);
            if ts == -1.0 {
                endless = true;
            } else if ts > 0.0 {
                total += ts;
            }
        }
    }
    let zero = total <= start && !endless;
    if zero {
        total = start + 3000.0;
    }

    let kps = keypoints_of(e);
    Some(Light {
        kind,
        flags: bit(endless, EL_ENDLESS) | bit(zero, EL_ZERO_SPAN) | bit(!inner_use, LI_ALPHA_ENERGY),
        start,
        total,
        repeat: d0.get("RepeatCount").map(|v| text::to_int(v) as f32).unwrap_or(1.0),
        delay: fd("RepeatDelay", 0.0) as f32,
        range: range as f32,
        decay: decay as f32,
        energy: if kind == LI_DIRECTIONAL { 1.0 } else { energy as f32 },
        specular: spec[0].max(spec[1]).max(spec[2]),
        spot_angle: (fd("Phi", 90.0) * 0.5).clamp(0.01, 179.9) as f32,
        spot_att: spot_att as f32,
        keypoints: kps,
        bind: None,
    })
}

// ----------------------------------------------------------------------------------------------------------- Klang

// Klang 170 (S3a) wie create_id_170.gd build_sound_node: Werte roh aus der Datei, fehlende Zeilen (ältere SoundVer) mit den
// Standardwerten aus GfxSoundParamInfo; Zeiten wie die Lichter (_apply_time_settings). Ohne Datei: spielt nichts.
fn compile_sound(e: &Element, label: &str, problems: &mut Vec<String>, notes: &mut Vec<String>) -> Option<Sound> {
    let d0 = &e.data;
    let n_before = problems.len();
    if d0.get("BindEle").map(|v| !v.is_empty()).unwrap_or(false) {
        problems.push(format!("{}: BindEle (Zeit eines anderen Elements) noch nicht nativ", label));
    }
    if !e.loose_ctrls.is_empty() {
        problems.push(format!("{}: CtrlMethods ohne Keypoint noch nicht nativ", label));
    }
    // CurveMove 110: S3g, keypoints_of baut die Pfade (kpeval.rs)
    if problems.len() > n_before {
        return None;
    }
    // "PathNum: n" + n Zeilen "Path: <Datei>" (Dateiversion < 88: eine Path-Zeile ohne PathNum); RandStringContainer::UniqueAdd
    let count = match d0.get("PathNum") {
        Some(v) => text::to_int(v).max(0) as usize,
        None => d0.has("Path") as usize,
    };
    let mut paths: Vec<String> = Vec::new();
    for i in 0..count {
        let v = d0.nth("Path", i).unwrap_or("").trim().to_string();
        if !v.is_empty() && !paths.contains(&v) {
            paths.push(v);
        }
    }
    if paths.is_empty() {
        notes.push(format!("{}: Klang ohne Datei (Path) - spielt nichts", label));
        return None;
    }
    // SoundVer <= 1: "Volume", ab 2: "VolMin" / "VolMax" (0..100)
    let int = |k: &str, def: i64| d0.get(k).map(text::to_int).unwrap_or(def);
    let (mut vmin, mut vmax) = (100i64, 100i64);
    if d0.has("VolMin") || d0.has("VolMax") {
        vmin = int("VolMin", 100);
        vmax = int("VolMax", 100);
    } else if d0.has("Volume") {
        vmin = int("Volume", 100);
        vmax = vmin;
    }
    let (vmin, vmax) = (vmin.clamp(0, 100), vmax.clamp(0, 100));
    let pmin = f(d0, "PitchMin", 0.0).clamp(-12.0, 12.0);
    let pmax = f(d0, "PitchMax", 0.0).clamp(-12.0, 12.0);
    let truthy = |k: &str| d0.get(k).map(text::to_bool).unwrap_or(false);
    let (start, total, endless) = element_times(e);
    let zero = total <= start && !endless;
    Some(Sound {
        flags: bit(endless, EL_ENDLESS) | bit(zero, EL_ZERO_SPAN) | bit(truthy("IsLoop"), SO_LOOP) | bit(truthy("Force2D"), SO_2D),
        start,
        total: if zero { start + 3000.0 } else { total },
        repeat: d0.get("RepeatCount").map(|v| text::to_int(v) as f32).unwrap_or(1.0),
        delay: f(d0, "RepeatDelay", 0.0),
        vol_min: vmin.min(vmax) as f32,
        vol_max: vmin.max(vmax) as f32,
        pitch_min: pmin.min(pmax),
        pitch_max: pmin.max(pmax),
        min_dist: f(d0, "MinDist", 12.0),
        max_dist: f(d0, "MaxDist", 50.0),
        paths,
        keypoints: keypoints_of(e),
    })
}

// ----------------------------------------------------------------------------------------------------------- Container

// Container 200 wie create_id_200.gd / gfx_container_200.gd: Zeiten wie die Lichter (_apply_time_settings), Keypoints mit
// CtrlMethods (kpeval.rs), PlaySpeed, LoopFlag, GfxPath. Ob die Unter-GFX nativ läuft, weiß erst der Paketbau
// (close_programs: sonst fällt die ganze GFX heraus).
fn compile_container(e: &Element, label: &str, problems: &mut Vec<String>, notes: &mut Vec<String>) -> Option<Container> {
    let d0 = &e.data;
    let truthy = |k: &str| d0.get(k).map(text::to_bool).unwrap_or(false);
    if truthy("IsDummy") {
        // zeichnet Angelica nur als Kopien an den Partikeln eines anderen Elements (DummyEle - dort ein Problem)
        notes.push(format!("{}: Dummy-Container - selbst unsichtbar", label));
        return None;
    }
    let n_before = problems.len();
    if !e.loose_ctrls.is_empty() {
        problems.push(format!("{}: CtrlMethods ohne Keypoint noch nicht nativ", label));
    }
    // CurveMove 110: S3g, keypoints_of baut die Pfade (kpeval.rs)
    if problems.len() > n_before {
        return None;
    }
    let path = d0.get("GfxPath").unwrap_or("").trim().to_string();
    if path.is_empty() {
        notes.push(format!("{}: Container ohne GfxPath - zeigt nichts", label));
        return None;
    }
    if e.keypoints.is_empty() {
        notes.push(format!("{}: Container ohne Keypoints - zeigt nichts", label));
        return None;
    }
    if truthy("OutColor") {
        notes.push(format!("{}: OutColor (Tönung der Unter-GFX) wie bei den Knoten nicht umgesetzt", label));
    }
    let (start, mut total, endless) = element_times(e);
    let zero = total <= start && !endless;
    if zero {
        total = start + 3000.0;
    }
    Some(Container {
        flags: bit(endless, EL_ENDLESS) | bit(zero, EL_ZERO_SPAN)
            | bit(d0.has("CanDoFadeOut") && !truthy("CanDoFadeOut"), EL_NO_FADE),
        cflags: bit(truthy("LoopFlag"), CO_LOOP) | bit(truthy("OutColor"), CO_OUT_COLOR),
        start,
        total,
        repeat: d0.get("RepeatCount").map(|v| text::to_int(v) as f32).unwrap_or(1.0),
        delay: f(d0, "RepeatDelay", 0.0),
        play_speed: f(d0, "PlaySpeed", 1.0),
        path,
        keypoints: keypoints_of(e),
        bind: None,
    })
}

// Dummy-Container (gfx_dummy_particles.gd _build "container"): GfxPath, PlaySpeed, DummyUseGScale - Keypoints und Zeiten zählen
// nicht. Ohne GfxPath None (die Partikel zeigen dann nichts).
fn compile_dummy_container(e: &Element) -> Option<Container> {
    let d0 = &e.data;
    let path = d0.get("GfxPath").unwrap_or("").trim().to_string();
    if path.is_empty() {
        return None;
    }
    Some(Container {
        cflags: CO_DUMMY | bit(d0.get("DummyUseGScale").map(text::to_bool).unwrap_or(true), CO_GSCALE),
        play_speed: f(d0, "PlaySpeed", 1.0),
        path,
        ..Default::default()
    })
}

// Container-Verweise schließen (Paketbau über alle Gruppen): eine GFX bleibt nur, wenn jede Unter-GFX ihrer Container (über
// alle Ebenen) auch bleibt - sonst spielte der Manager sie ohne Teile. Wiederholt, bis sich nichts mehr ändert (Ketten, Kreise
// fallen ganz heraus). keep: je GFX (an = im Paket) -> je entfernter GFX (Index, Grund). known (S3e): Pfade aller GFX der
// Spieldaten (auch nicht native) - eine Unter-GFX, die es gar nicht gibt, zeigt wie bei den Knoten nichts und hält den
// Container nicht auf (der Manager legt für sie keine Kind-Instanz an); None = jede Unter-GFX muss im Paket stehen
pub fn close_programs(progs: &[(&str, &Program)], keep: &mut [bool], known: Option<&std::collections::HashSet<u64>>)
    -> Vec<(usize, String)> {
    let mut removed: Vec<(usize, String)> = Vec::new();
    loop {
        let here: std::collections::HashSet<u64> = progs.iter().zip(keep.iter()).filter(|(_, k)| **k)
            .map(|((p, _), _)| crate::pack::path_hash(p)).collect();
        let mut changed = false;
        for (i, (_, prog)) in progs.iter().enumerate() {
            if !keep[i] {
                continue;
            }
            let missing = |path: &str| known.map(|k| !k.contains(&crate::pack::path_hash(path))).unwrap_or(false);
            if let Some(c) = prog.containers.iter().find(|c| {
                let h = crate::pack::path_hash(&c.path);
                !here.contains(&h) && !missing(&c.path)
            }) {
                keep[i] = false;
                removed.push((i, format!("Container: Unter-GFX {} nicht nativ", c.path)));
                changed = true;
            }
        }
        if !changed {
            return removed;
        }
    }
}

// ---------------------------------------------------------------------------------------------------------------- Ring

// Keypoints mit ihren CtrlMethods (CtrlMethodCount je Keypoint, Werte wie particle_entry, 108 mit AlphaOnly) - wie
// create_id_130.gd _build_keypoints / gfx_keypoint_shader.gd pack_data
// Ziel eines BindEle: der letzte Eintrag dieses Namens (A3DGFXEx::AddElement überschreibt m_EleMap[Name])
fn bind_target(gfx: &GfxText, idx: usize) -> Option<usize> {
    let name = gfx.elements[idx].data.get("BindEle").map(|v| v.trim()).filter(|v| !v.is_empty())?;
    gfx.elements.iter().rposition(|x| x.data.get("Name").map(|n| n.trim() == name).unwrap_or(false))
}

// Bahn des Ziels eines gebundenen Elements (S3b, bind.rs): Zeiten wie die Elemente (ohne Dauer: 3000 ms Ersatz), Keypoints
// samt CtrlMethods wie bei Ringen / Lichtern; ist das Ziel selbst gebunden, hängt dessen Ziel als next daran. None = nicht
// gebunden (kein BindEle, Ziel fehlt - dann ist das Element ungebunden wie im Original - oder eine Schleife)
fn bind_track(gfx: &GfxText, idx: usize, label: &str, problems: &mut Vec<String>, notes: &mut Vec<String>)
    -> Option<BindTrack> {
    let name = gfx.elements[idx].data.get("BindEle").map(|v| v.trim().to_string()).filter(|v| !v.is_empty())?;
    let mut chain: Vec<usize> = vec![idx];
    let mut cur = idx;
    let mut tracks: Vec<BindTrack> = Vec::new();
    while let Some(t) = bind_target(gfx, cur) {
        if chain.contains(&t) {
            problems.push(format!("{}: BindEle im Kreis ({}) - so lädt das Original nicht", label, name));
            return None;
        }
        chain.push(t);
        let te = &gfx.elements[t];
        let (start, total0, endless) = element_times(te);
        let zero = total0 <= start && !endless;
        let d0 = &te.data;
        tracks.push(BindTrack {
            flags: bit(endless, EL_ENDLESS) | bit(zero, EL_ZERO_SPAN),
            start,
            total: if zero { start + 3000.0 } else { total0 },
            repeat: d0.get("RepeatCount").map(|v| text::to_int(v) as f32).unwrap_or(0.0),
            delay: d0.get("RepeatDelay").map(|v| text::to_int(v) as f32).unwrap_or(0.0),
            keypoints: keypoints_of(te),
            next: None,
        });
        cur = t;
    }
    if tracks.is_empty() {
        notes.push(format!("{}: BindEle {} fehlt in der GFX - ungebunden wie im Original", label, name));
        return None;
    }
    if tracks.len() > 1 {
        notes.push(format!("{}: BindEle-Kette mit {} Gliedern", label, tracks.len()));
    }
    let mut out: Option<BindTrack> = None;
    while let Some(mut t) = tracks.pop() {
        t.next = out.map(Box::new);
        out = Some(t);
    }
    out
}

fn keypoints_of(e: &Element) -> Vec<KeyPoint> {
    keypoints_ex(e, true)
}

// curves = false: CurveMove 110 auslassen (Blitze: der Pfad in Keypoint 0 formt die Kurve, S3c)
fn keypoints_ex(e: &Element, curves: bool) -> Vec<KeyPoint> {
    keypoints_with(e, &e.all_ctrls(), curves)
}

// Pfad-Keypoints (S3g) eines Decals / Partikel-Emitters: alle Keypoints, wenn einer einen Pfad 110 hat (sonst leer). ctrls wie
// beim Element (Kurven-Emitter 125: nur die der Keypoints, die CtrlMethods ohne Keypoint formen dort die Kurve)
fn path_keypoints(e: &Element, ctrls: &[&Ctrl]) -> Vec<KeyPoint> {
    let kps = keypoints_with(e, ctrls, true);
    if kps.iter().any(|k| k.ctrls.iter().any(|c| c.ty == 110)) {
        kps
    } else {
        Vec::new()
    }
}

// Keypoints mit den CtrlMethods aus ctrls (Zählung über CtrlMethodCount wie create_id_100.gd)
fn keypoints_with(e: &Element, ctrls: &[&Ctrl], curves: bool) -> Vec<KeyPoint> {
    let mut kps: Vec<KeyPoint> = Vec::new();
    let mut ci = 0;
    for kp in &e.keypoints {
        let k = &kp.data;
        let dir = k.get("Direction").map(text::to_vec::<4>).unwrap_or([0.0, 0.0, 0.0, 1.0]);
        let dl = dir.iter().map(|v| v * v).sum::<f32>().sqrt();
        let mut out = KeyPoint {
            span: k.get("TimeSpan").map(text::to_float).unwrap_or(0.0),
            interp: k.get("InterpolateMode").map(text::to_int).unwrap_or(0).max(0) as u32,
            pos: k.get("Position").map(text::to_vec::<3>).unwrap_or([0.0; 3]),
            dir: if dl > 0.000001 { dir.map(|v| v / dl) } else { [0.0, 0.0, 0.0, 1.0] },
            color: text::argb_int(k.get("Color").unwrap_or("-1")),
            scale: k.get("Scale").map(text::to_float).unwrap_or(1.0),
            rad: k.get("Rad_2D").map(text::to_float).unwrap_or(0.0),
            ctrls: Vec::new(),
            curves: Vec::new(),
        };
        let n = k.get("CtrlMethodCount").map(text::to_int).unwrap_or(0).max(0) as usize;
        for _ in 0..n {
            if let Some(c) = ctrls.get(ci) {
                if c.ctype == 110 {
                    if curves {
                        if let Some(en) = curve_entry(c, &mut out.curves) {
                            out.ctrls.push(en);
                        }
                    }
                } else if let Some(en) = particle_entry(c, 0.0, 0.0, false, true) {
                    out.ctrls.push(en);
                }
            }
            ci += 1;
        }
        kps.push(out);
    }
    kps
}

// gfx_curve_path.gd build_quat (_build_matrix(vDir, 0)): Achsen X, Y und Z = Richtung -> Quaternion (x, y, z, w)
pub fn build_quat(d: [f32; 3]) -> [f32; 4] {
    let dv = Vector3::new(d[0], d[1], d[2]);
    if dv.length() < 0.000001 {
        return [0.0, 0.0, 0.0, 1.0];
    }
    let (x, y) = if dv.y.abs() > 0.999 {
        let y = dv.cross(Vector3::RIGHT).normalized();
        (y.cross(dv), y)
    } else {
        let x = Vector3::UP.cross(dv).normalized();
        (x, dv.cross(x))
    };
    match crate::head::ortho(&Basis::from_cols(x, y, dv)) {
        Some(b) => {
            let q = b.get_quaternion();
            [q.x, q.y, q.z, q.w]
        }
        None => [0.0, 0.0, 0.0, 1.0],
    }
}

// CurveMove 110 an einem Keypoint (S3g) wie create_id_130.gd _ctrl_data / gfx_keypoint_eval.gd: Pfad aus Pos (Count Punkte)
// mit gen_path; unter 3 Punkten baut GenPath keinen Pfad und die CtrlMethod tut nichts (None). b = (Platz in curves, Punkte,
// CalcDir, 0), StartTime / EndTime in s wie die übrigen
fn curve_entry(c: &Ctrl, curves: &mut Vec<KpCurve>) -> Option<CtrlEntry> {
    let b = &c.data;
    let count = b.get("Count").map(|v| text::to_int(v).max(0) as usize).unwrap_or(0);
    let verts: Vec<[f32; 3]> = (0..count).map(|j| b.nth("Pos", j).map(text::to_vec::<3>).unwrap_or([0.0; 3])).collect();
    let (points, ratios, dirs) = gen_path(&verts)?;
    let quats = dirs.iter().map(|d| build_quat(*d)).collect();
    let n = points.len();
    curves.push(KpCurve { points, ratios, quats });
    Some(CtrlEntry {
        ty: 110,
        start: f(b, "StartTime", 0.0),
        end: f(b, "EndTime", 0.0),
        b: [(curves.len() - 1) as f32, n as f32, if f(b, "CalcDir", 0.0) > 0.0 { 1.0 } else { 0.0 }, 0.0],
        ..Default::default()
    })
}

// Ring 140 (G8a) wie create_id_140.gd: Form (Radius, Height, Pitch, Sects, OrgAtCenter, NoRadScale / NoHeiScale), Mischen,
// Zeichenrang, Tiefentest, Bildfolge / Kacheln, Zeiten, Keypoints
#[allow(clippy::too_many_arguments)]
fn compile_ring(e: &Element, idx: usize, p: &mut Program, label: &str, problems: &mut Vec<String>, notes: &mut Vec<String>,
    head: &Block) -> Option<Ring> {
    let d0 = &e.data;
    let n_before = problems.len();
    let truthy = |k: &str| d0.get(k).map(text::to_bool).unwrap_or(false);
    // Pixel-Shader (ShaderFile / PSConst): S3f, compile_parsed hängt sie über pixel_shader an (Modus 1 - 6)
    if !e.loose_ctrls.is_empty() || !e.affectors.is_empty() {
        problems.push(format!("{}: Affektoren / CtrlMethods ohne Keypoint noch nicht nativ", label));
    }
    // CurveMove 110: S3g, keypoints_of baut die Pfade (kpeval.rs)
    if problems.len() > n_before {
        return None;
    }
    if truthy("IsDummy") {
        notes.push(format!("{}: IsDummy - nicht gezeichnet", label));
        return None;
    }
    if e.keypoints.is_empty() {
        notes.push(format!("{}: Ring ohne Keypoints - nicht gezeichnet", label));
        return None;
    }
    let (start, total0, endless) = element_times(e);
    let total = if total0 <= start && !endless { start + 3000.0 } else { total0 };
    // Warp: A3DGFXRing kennt im Original keinen (kein DrawToBuffer) - ein Ring mit "Warp: 1" zeichnet normal (gfx_parser.gd
    // warp_fragment)
    let warp = false;
    let dest = d0.get("DestBlend").unwrap_or("");
    let blend_add = (dest == "2" || dest == "4") && !warp;
    let src_one = d0.get("SrcBlend").unwrap_or("5").trim() == "2";
    let layer = d0.get("RenderLayer").map(|v| text::to_int(v) as i32).unwrap_or(0);
    let rank = LAYER_RANK.iter().find(|(l, _)| *l == layer).map(|(_, r)| *r).unwrap_or(0);
    let priority = if warp {
        PRIORITY_MIN
    } else {
        (rank * ORDER_STEP + (idx as i32).clamp(0, ORDER_STEP - 1)).clamp(PRIORITY_MIN + 1, PRIORITY_MAX)
    };
    let tex = match d0.get("TexFile") {
        Some(t) if !t.is_empty() => {
            let t = t.to_string();
            match p.textures.iter().position(|x| *x == t) {
                Some(i) => i as i32,
                None => {
                    p.textures.push(t);
                    (p.textures.len() - 1) as i32
                }
            }
        }
        _ => -1,
    };
    let z_on = d0.get("ZEnable").map(text::to_bool).unwrap_or(true) && !head.get("2DRender").map(text::to_bool).unwrap_or(false);
    let sects = d0.get("Sects").map(text::to_int).unwrap_or(0);
    // Paraboloid 190 (S3i): Ringzahl wie A3DParaboloid::Build, in f32 wie dort (0,6 / 0,1 = 6)
    let shell = e.id == 190;
    let circles = ((f(d0, "height", 0.0) / 0.1f32) as i32).clamp(1, 8) as u32;
    Some(Ring {
        priority,
        tex,
        flags: bit(blend_add, EL_BLEND_ADD)
            | bit(src_one, EL_SRC_ONE)
            | bit(endless, EL_ENDLESS)
            | bit(truthy("TileMode"), EL_TILE)
            | bit(d0.has("CanDoFadeOut") && !truthy("CanDoFadeOut"), EL_NO_FADE)
            | bit(total0 <= start && !endless, EL_ZERO_SPAN)
            | bit(!z_on, EL_NO_ZTEST)
            | bit(warp, EL_WARP),
        rflags: bit(d0.get("OrgAtCenter").map(text::to_bool).unwrap_or(true), RI_ORG_CENTER)
            | bit(truthy("NoRadScale"), RI_NO_RAD_SCALE)
            | bit(truthy("NoHeiScale"), RI_NO_HEI_SCALE)
            | bit(shell, RI_PARABOLOID),
        start,
        total,
        repeat: d0.get("RepeatCount").map(|v| text::to_int(v) as f32).unwrap_or(1.0),
        delay: d0.get("RepeatDelay").map(|v| text::to_int(v) as f32).unwrap_or(0.0),
        radius: if shell { f(d0, "Coeff", 1.0) } else { f(d0, "Radius", 0.0) },
        height: if shell { f(d0, "height", 0.0) } else { f(d0, "Height", 0.0) },
        pitch: f(d0, "Pitch", 0.0),
        sects: if shell { circles * PARABOLOID_SEGS } else if sects <= 0 { 0 } else { sects as u32 },
        tex_row: d0.get("TexRow").map(|v| text::to_int(v) as f32).unwrap_or(1.0),
        tex_col: d0.get("TexCol").map(|v| text::to_int(v) as f32).unwrap_or(1.0),
        tex_interval: d0.get("TexInterval").map(|v| text::to_int(v) as f32).unwrap_or(50.0),
        speed1: d0.nth("TexSpeed", 0).map(text::to_float).unwrap_or(0.0),
        speed2: d0.nth("TexSpeed", 1).map(text::to_float).unwrap_or(0.0),
        keypoints: keypoints_of(e),
        bind: None,
    })
}

// ---------------------------------------------------------------------------------------------------------------- Modelle

// Modell 160 (S3d) wie create_id_160.gd build_model_node: Pfad, Aktion, Loops, Mischen, AlphaCmp, WriteZ, Tiefentest, Zeiten
// wie _apply_time_settings, Keypoints wie bei Ringen / Lichtern (kpeval.rs = gfx_keypoint_eval.gd). Pixel-Shader der .sdr,
// FacingDir und Pfad 110 bleiben Knoten.
fn compile_model(e: &Element, idx: usize, label: &str, problems: &mut Vec<String>, notes: &mut Vec<String>, head: &Block)
    -> Option<Model> {
    let d0 = &e.data;
    let n_before = problems.len();
    let truthy = |k: &str| d0.get(k).map(text::to_bool).unwrap_or(false);
    // Pixel-Shader (ShaderFile / PSConst): S3f Teil 2 - der Modell-Treiber der Knoten zeichnet alle Arten (1 - 9)
    if !e.loose_ctrls.is_empty() || !e.affectors.is_empty() {
        problems.push(format!("{}: Affektoren / CtrlMethods ohne Keypoint noch nicht nativ", label));
    }
    // CurveMove 110: S3g, keypoints_of baut die Pfade (kpeval.rs)
    if problems.len() > n_before {
        return None;
    }
    if truthy("IsDummy") {
        notes.push(format!("{}: IsDummy - nicht gezeichnet", label));
        return None;
    }
    if e.keypoints.is_empty() {
        notes.push(format!("{}: Modell ohne Keypoints - nicht gezeichnet", label));
        return None;
    }
    // ECModel 230 (S3k, A3DGFXECModel wie create_id_230.gd): ganzes Spielmodell aus einer .ecm mit einer kombinierten Aktion
    let ecm = e.id == 230;
    let path = d0.get(if ecm { "ECMPath" } else { "ModelPath" }).map(|v| v.trim().to_string()).unwrap_or_default();
    if ecm && f(d0, "LDType", 0.0) != 0.0 {
        notes.push(format!("{}: LDType (Haut / Modell des Zaubernden) - zeigt wie bei den Knoten die .ecm", label));
    }
    if path.is_empty() {
        notes.push(format!("{}: Modell ohne ModelPath - nicht gezeichnet", label));
        return None;
    }
    let (start, total0, endless) = element_times(e);
    let total = if total0 <= start && !endless { start + 3000.0 } else { total0 };
    let dest = d0.get("DestBlend").unwrap_or("6").trim();
    let z_on = d0.get("ZEnable").map(text::to_bool).unwrap_or(true) && !head.get("2DRender").map(text::to_bool).unwrap_or(false);
    let keypoints = keypoints_of(e);
    let act = d0.get(if ecm { "ECMActName" } else { "ModelActName" }).map(|v| v.trim().to_string()).unwrap_or_default();
    // gfx_model_160.gd _can_fade: Keypoint-Farbe unter 1, 105 mit fallendem Alpha, 107, 108 mit Stufen unter 1
    let fade = keypoints.iter().any(|k| {
        k.color[3] < 0.999
            || k.ctrls.iter().any(|c| match c.ty {
                105 => c.a[3] < 0.0,
                107 => true,
                108 => {
                    let n = (c.b[1] as i32).clamp(0, 5) as usize;
                    c.stages.iter().take(n + 1).any(|s| s[3] < 0.999)
                }
                _ => false,
            })
    });
    Some(Model {
        flags: bit(dest == "2" || dest == "4", EL_BLEND_ADD)
            | bit(d0.get("SrcBlend").unwrap_or("5").trim() == "2", EL_SRC_ONE)
            | bit(endless, EL_ENDLESS)
            | bit(d0.has("CanDoFadeOut") && !truthy("CanDoFadeOut"), EL_NO_FADE)
            | bit(total0 <= start && !endless, EL_ZERO_SPAN)
            | bit(!z_on, EL_NO_ZTEST),
        mflags: bit(truthy("AlphaCmp") && !ecm, MO_ALPHA_CMP)
            | bit(truthy("WriteZ") || ecm, MO_WRITE_Z)
            | bit(fade, MO_FADE)
            | bit(ecm, MO_ECM)
            | bit(!ecm && truthy("FacingDir") && act.is_empty(), MO_FACING),
        index: idx as u32,
        layer: d0.get("RenderLayer").map(|v| text::to_int(v) as i32).unwrap_or(0),
        start,
        total,
        repeat: d0.get("RepeatCount").map(|v| text::to_int(v) as f32).unwrap_or(1.0),
        delay: d0.get("RepeatDelay").map(|v| text::to_float(v)).unwrap_or(0.0),
        loops: d0.get("Loops").map(|v| text::to_int(v) as i32).unwrap_or(1),
        path,
        act,
        keypoints,
        bind: None,
    })
}

// ---------------------------------------------------------------------------------------------------------------- Blitze

// Blitz 150 / 152 (S3c) wie create_id_150.gd / create_id_152.gd auf dem Rahmen der Ringe (compile_ring): Parameter in der
// Reihenfolge der Datei (Width / Alpha je dreimal: Anfang, Ende, Mitte; Amplitude / WaveLen je zweimal: Rauschen, Blitz),
// Kurve aus der CurveMove 110 in Keypoint 0 wie _curve_points (GetInterpPoint(i / Segs), Richtung, CalcVertVec)
#[allow(clippy::too_many_arguments)]
fn compile_lightning(e: &Element, idx: usize, p: &mut Program, label: &str, problems: &mut Vec<String>,
    notes: &mut Vec<String>, head: &Block) -> Option<Lightning> {
    let d0 = &e.data;
    let n_before = problems.len();
    let truthy = |k: &str| d0.get(k).map(text::to_bool).unwrap_or(false);
    // Pixel-Shader (ShaderFile / PSConst): S3f, compile_parsed hängt sie über pixel_shader an (Modus 1 - 6)
    if !e.loose_ctrls.is_empty() || !e.affectors.is_empty() {
        problems.push(format!("{}: Affektoren / CtrlMethods ohne Keypoint noch nicht nativ", label));
    }
    if truthy("WaveMoving") || d0.has("DestNum") || d0.has("Deviation") {
        problems.push(format!("{}: WaveMoving / Amplituden-Kurve / Deviation am Blitz noch nicht nativ", label));
    }
    if problems.len() > n_before {
        return None;
    }
    if truthy("IsDummy") {
        notes.push(format!("{}: IsDummy - nicht gezeichnet", label));
        return None;
    }
    if e.keypoints.is_empty() {
        notes.push(format!("{}: Blitz ohne Keypoints - nicht gezeichnet", label));
        return None;
    }
    let (start, total0, endless) = element_times(e);
    let total = if total0 <= start && !endless { start + 3000.0 } else { total0 };
    // Warp: A3DGFXLightning kennt im Original keinen (kein DrawToBuffer, m_bWarp ohne Wirkung) - ein Blitz mit "Warp: 1"
    // zeichnet normal wie die Knoten (create_id_150.gd)
    let warp = false;
    let dest = d0.get("DestBlend").unwrap_or("");
    let blend_add = (dest == "2" || dest == "4") && !warp;
    let src_one = d0.get("SrcBlend").unwrap_or("5").trim() == "2";
    let layer = d0.get("RenderLayer").map(|v| text::to_int(v) as i32).unwrap_or(0);
    let rank = LAYER_RANK.iter().find(|(l, _)| *l == layer).map(|(_, r)| *r).unwrap_or(0);
    let priority = if warp {
        PRIORITY_MIN
    } else {
        (rank * ORDER_STEP + (idx as i32).clamp(0, ORDER_STEP - 1)).clamp(PRIORITY_MIN + 1, PRIORITY_MAX)
    };
    let tex = match d0.get("TexFile") {
        Some(t) if !t.is_empty() => {
            let t = t.to_string();
            match p.textures.iter().position(|x| *x == t) {
                Some(i) => i as i32,
                None => {
                    p.textures.push(t);
                    (p.textures.len() - 1) as i32
                }
            }
        }
        _ => -1,
    };
    let z_on = d0.get("ZEnable").map(text::to_bool).unwrap_or(true) && !head.get("2DRender").map(text::to_bool).unwrap_or(false);
    let nf = |k: &str, n: usize, def: f32| d0.nth(k, n).map(text::to_float).unwrap_or(def);
    let segs = d0.get("Segs").map(text::to_int).unwrap_or(0).max(0) as u32;
    let mut light_num = d0.get("LightNum").map(text::to_int).unwrap_or(0).max(0) as u32;
    // InitBuf: CurveMove im Keypoint 0 -> gebogen mit genau einem Blitz
    let curve_ctrl = e.keypoints[0].ctrls.iter().find(|c| c.ctype == 110);
    if curve_ctrl.is_some() {
        light_num = 1;
    }
    let mut l = Lightning {
        kind: e.id as u32,
        name: godot_hash(d0.get("Name").unwrap_or("").trim()),
        priority,
        tex,
        flags: bit(blend_add, EL_BLEND_ADD)
            | bit(src_one, EL_SRC_ONE)
            | bit(endless, EL_ENDLESS)
            | bit(truthy("TileMode"), EL_TILE)
            | bit(truthy("UReverse"), EL_U_REV)
            | bit(truthy("VReverse"), EL_V_REV)
            | bit(truthy("UVExchg"), EL_UV_EXCHG)
            | bit(d0.has("CanDoFadeOut") && !truthy("CanDoFadeOut"), EL_NO_FADE)
            | bit(total0 <= start && !endless, EL_ZERO_SPAN)
            | bit(!z_on, EL_NO_ZTEST)
            | bit(warp, EL_WARP),
        lflags: bit(curve_ctrl.is_some(), LT_CURVED)
            | bit(truthy("UseNormal"), LT_USE_NORMAL)
            | bit(truthy("Pos1Enable") || truthy("Pos2Enable"), LT_EXT_POS)
            | bit(truthy("ResetLoopEnd"), LT_RESET_LOOP)
            | bit(d0.get("isappend").map(text::to_bool).unwrap_or(true), LT_APPEND)
            | bit(d0.get("istaildisappear").map(text::to_bool).unwrap_or(true), LT_TAIL_GONE)
            | bit(truthy("tailfadeout"), LT_TAIL_FADE),
        start,
        total,
        repeat: d0.get("RepeatCount").map(|v| text::to_int(v) as f32).unwrap_or(1.0),
        delay: d0.get("RepeatDelay").map(|v| text::to_int(v) as f32).unwrap_or(0.0),
        tex_row: d0.get("TexRow").map(|v| text::to_int(v) as f32).unwrap_or(1.0),
        tex_col: d0.get("TexCol").map(|v| text::to_int(v) as f32).unwrap_or(1.0),
        tex_interval: d0.get("TexInterval").map(|v| text::to_int(v) as f32).unwrap_or(50.0),
        speed1: d0.nth("TexSpeed", 0).map(text::to_float).unwrap_or(0.0),
        speed2: d0.nth("TexSpeed", 1).map(text::to_float).unwrap_or(0.0),
        seed: godot_hash(&format!("Element_{}_0_ID_{}", idx + 1, e.id)) & 0xFFFF,
        buf_len: d0.get("BufLen").map(|v| text::to_int(v) as f32).unwrap_or(256.0),
        noise_amp: nf("Amplitude", 0, 1.0),
        noise_wave: nf("WaveLen", 0, 1.0),
        persistence: f(d0, "Persistence", 0.5),
        octaves: d0.get("OctaveNum").map(|v| text::to_int(v) as f32).unwrap_or(1.0),
        start_pos: d0.get("StartPos").map(text::to_vec::<3>).unwrap_or([0.0; 3]),
        end_pos: d0.get("EndPos").map(text::to_vec::<3>).unwrap_or([0.0; 3]),
        segs,
        light_num,
        wave_len: nf("WaveLen", 1, 1.0),
        interval: d0.get("Interval").map(|v| text::to_int(v) as f32).unwrap_or(100.0),
        amplitude: nf("Amplitude", 1, 0.0),
        normal: d0.get("Normal").map(text::to_vec::<3>).unwrap_or([0.0; 3]),
        filter: d0.get("Filter").map(|v| text::to_int(v).max(0) as u32).unwrap_or(1),
        render_side: d0.get("renderside").map(|v| text::to_int(v).max(0) as u32).unwrap_or(0),
        verts_life: d0.get("vertslife").map(|v| text::to_int(v) as f32).unwrap_or(1000.0),
        kp0_span: e.keypoints[0].data.get("TimeSpan").map(text::to_float).unwrap_or(0.0),
        // gebogen: der Pfad in Keypoint 0 formt die Kurve (S3c, InitBuf liest nur ihn), ihre Punkte liegen fest im Raum der GFX -
        // Pfade in weiteren Keypoints bewegen nichts. Gerade Blitze folgen ihnen (S3k).
        keypoints: keypoints_ex(e, curve_ctrl.is_none()),
        ..Default::default()
    };
    // Breite / Alpha: Anfang, Ende (ohne Zeile = Anfang), Mitte (ohne Zeile = Mittel)
    let w0 = nf("Width", 0, 0.0);
    let w1 = nf("Width", 1, w0);
    let a0 = nf("Alpha", 0, 1.0);
    let a1 = nf("Alpha", 1, a0);
    l.width = [w0, w1, nf("Width", 2, (w0 + w1) * 0.5)];
    l.alpha = [a0, a1, nf("Alpha", 2, (a0 + a1) * 0.5)];
    if !(segs >= 2 && light_num >= 1) {
        notes.push(format!("{}: Blitz mit Segs {} / LightNum {} - InitBuf schlägt fehl, nicht gezeichnet", label, segs, light_num));
        return None;
    }
    if let Some(c) = curve_ctrl {
        let count = c.data.get("Count").map(|v| text::to_int(v).max(0) as usize).unwrap_or(0);
        let verts: Vec<[f32; 3]> = (0..count).map(|j| c.data.nth("Pos", j).map(text::to_vec::<3>).unwrap_or([0.0; 3])).collect();
        let path = gen_path_len(&verts);
        if path.is_none() {
            notes.push(format!("{}: Blitz-Kurve mit weniger als 3 Punkten - alle Punkte am Ursprung", label));
        }
        let n = segs as usize;
        let mut pos: Vec<[f32; 3]> = Vec::with_capacity(n + 1);
        for i in 0..=n {
            pos.push(match &path {
                None => [0.0; 3],
                Some((pts, ratios, _, _)) => interp_point(pts, ratios, i as f64 / n as f64),
            });
        }
        let norm = |v: [f32; 3]| {
            let l2 = v[0] * v[0] + v[1] * v[1] + v[2] * v[2];
            if l2 == 0.0 {
                [0.0; 3]
            } else {
                let len = l2.sqrt();
                [v[0] / len, v[1] / len, v[2] / len]
            }
        };
        let mut dirs: Vec<[f32; 3]> = Vec::with_capacity(n + 1);
        for i in 1..=n {
            dirs.push(norm([pos[i][0] - pos[i - 1][0], pos[i][1] - pos[i - 1][1], pos[i][2] - pos[i - 1][2]]));
        }
        dirs.push(dirs[n - 1]);
        for i in 0..=n {
            let d = dirs[i];
            let v = if d[1].abs() > 0.999 { [0.0, d[2], -d[1]] } else { [d[2], 0.0, -d[0]] }; // d x RIGHT / UP x d
            l.curve.push(pos[i]);
            l.curve.push(d);
            l.curve.push(norm(v));
        }
        l.curve_len = path.map(|x| x.3).unwrap_or(0.0);
    }
    Some(l)
}

// CurvePath.interp_point: Abschnitt zum Anteil ratio (f64 wie GDScript), Ort linear (Vector3.lerp in f32)
fn interp_point(points: &[[f32; 3]], ratios: &[f32], ratio: f64) -> [f32; 3] {
    let n = points.len();
    let mut cur = 0;
    while cur + 1 < n {
        if ratio <= ratios[cur + 1] as f64 {
            break;
        }
        cur += 1;
    }
    if cur + 1 >= n {
        return points[n - 1];
    }
    let f = ((ratio - ratios[cur] as f64) / (ratios[cur + 1] as f64 - ratios[cur] as f64).max(0.000001)) as f32;
    let (a, b) = (points[cur], points[cur + 1]);
    [a[0] + f * (b[0] - a[0]), a[1] + f * (b[1] - a[1]), a[2] + f * (b[2] - a[2])]
}

// ---------------------------------------------------------------------------------------------------------------- Gitter

const GRID_MAX_POINTS: usize = 4096;
const GRID_MAX_ANIM_VERTS: usize = 100; // A3DGfxGridAnimation::nVertsLimit
const GRID_MAX_ANIM_KEYS: usize = 5;

// Gitter 210 wie create_id_210.gd (read_grid, _read_grid_animation) auf dem Rahmen der Ringe (compile_ring)
#[allow(clippy::too_many_arguments)]
fn compile_grid(e: &Element, idx: usize, p: &mut Program, label: &str, problems: &mut Vec<String>, notes: &mut Vec<String>,
    head: &Block) -> Option<Grid> {
    let d0 = &e.data;
    let n_before = problems.len();
    let truthy = |k: &str| d0.get(k).map(text::to_bool).unwrap_or(false);
    // Pixel-Shader (ShaderFile / PSConst): S3f, compile_parsed hängt sie über pixel_shader an (Modus 1 - 6)
    if !e.loose_ctrls.is_empty() || !e.affectors.is_empty() {
        problems.push(format!("{}: Affektoren / CtrlMethods ohne Keypoint noch nicht nativ", label));
    }
    // CurveMove 110: S3g, keypoints_of baut die Pfade (kpeval.rs)
    let w = d0.get("wNumber").map(text::to_int).unwrap_or(0).max(0) as usize;
    let h = d0.get("hNumber").map(text::to_int).unwrap_or(0).max(0) as usize;
    if w * h > GRID_MAX_POINTS {
        problems.push(format!("{}: Gitter mit {} Punkten zu groß", label, w * h));
    }
    if e.id == 211 && f(d0, "fZOffset", 0.0) != 0.0 {
        problems.push(format!("{}: fZOffset am Gitter 211 noch nicht nativ", label)); // in keiner GFX der Spieldaten
    }
    if problems.len() > n_before {
        return None;
    }
    if truthy("IsDummy") {
        notes.push(format!("{}: IsDummy - nicht gezeichnet", label));
        return None;
    }
    if e.keypoints.is_empty() || w < 2 || h < 2 {
        notes.push(format!("{}: Gitter ohne Keypoints oder Felder - nicht gezeichnet", label));
        return None;
    }
    if truthy("MatchGrnd") || truthy("AlwaysOnGround") {
        notes.push(format!("{}: MatchGrnd / AlwaysOnGround wie bei den Knoten nicht umgesetzt", label));
    }
    let (start, total0, endless) = element_times(e);
    let total = if total0 <= start && !endless { start + 3000.0 } else { total0 };
    let warp = truthy("Warp");
    let dest = d0.get("DestBlend").unwrap_or("");
    let blend_add = (dest == "2" || dest == "4") && !warp;
    let src_one = d0.get("SrcBlend").unwrap_or("5").trim() == "2";
    let layer = d0.get("RenderLayer").map(|v| text::to_int(v) as i32).unwrap_or(0);
    let rank = LAYER_RANK.iter().find(|(l, _)| *l == layer).map(|(_, r)| *r).unwrap_or(0);
    let priority = if warp {
        PRIORITY_MIN
    } else {
        (rank * ORDER_STEP + (idx as i32).clamp(0, ORDER_STEP - 1)).clamp(PRIORITY_MIN + 1, PRIORITY_MAX)
    };
    let tex = match d0.get("TexFile") {
        Some(t) if !t.is_empty() => {
            let t = t.to_string();
            match p.textures.iter().position(|x| *x == t) {
                Some(i) => i as i32,
                None => {
                    p.textures.push(t);
                    (p.textures.len() - 1) as i32
                }
            }
        }
        _ => -1,
    };
    let z_on = d0.get("ZEnable").map(text::to_bool).unwrap_or(true) && !head.get("2DRender").map(text::to_bool).unwrap_or(false);
    // Punkte: rohe Zeilen "x y z" (Schlüssel "") und dwColor AARRGGBB; fehlende = Position 0, weiß
    let n = w * h;
    let mut points = Vec::with_capacity(n);
    for i in 0..n {
        let v: Vec<f32> = d0.nth("", i).unwrap_or("").split_whitespace().map(text::to_float).collect();
        let pos = if v.len() >= 3 { [v[0], v[1], v[2]] } else { [0.0; 3] };
        let s = d0.nth("dwColor", i).unwrap_or("ffffffff").trim().to_lowercase();
        let argb = u32::from_str_radix(s.trim_start_matches("0x"), 16).unwrap_or(0xffff_ffff);
        points.push([pos[0], pos[1], pos[2], ((argb >> 16) & 255) as f32, ((argb >> 8) & 255) as f32, (argb & 255) as f32,
            (argb >> 24) as f32]);
    }
    // Grid-Animation (GRID_ANIM_KEY::Load): je Schlüssel Base64 von int Zeit + n * (float x, y, z, A3DCOLOR)
    let mut key_times = Vec::new();
    let mut keys = Vec::new();
    let nk = (d0.get("keyNumber").map(text::to_int).unwrap_or(0).max(0) as usize).min(GRID_MAX_ANIM_KEYS);
    if nk > 0 && n <= GRID_MAX_ANIM_VERTS && !e.grid_lines.is_empty() {
        let all: String = e.grid_lines.iter().map(|l| l.as_str()).collect::<String>();
        let all = all.trim();
        let key_bytes = 4 + 16 * n;
        let key_len = key_bytes.div_ceil(3) * 4;
        let mut ok = true;
        for k in 0..nk {
            let raw = all.get(k * key_len..((k + 1) * key_len).min(all.len())).map(base64).unwrap_or_default();
            if raw.len() < key_bytes {
                ok = false;
                break;
            }
            let f = |o: usize| f32::from_le_bytes([raw[o], raw[o + 1], raw[o + 2], raw[o + 3]]);
            key_times.push(i32::from_le_bytes([raw[0], raw[1], raw[2], raw[3]]) as f32);
            for i in 0..n {
                let o = 4 + 16 * i;
                let argb = u32::from_le_bytes([raw[o + 12], raw[o + 13], raw[o + 14], raw[o + 15]]);
                keys.push([f(o), f(o + 4), f(o + 8), ((argb >> 16) & 255) as f32, ((argb >> 8) & 255) as f32,
                    (argb & 255) as f32, (argb >> 24) as f32]);
            }
        }
        if !ok {
            notes.push(format!("{}: Grid-Animation unvollständig - wie bei den Knoten übersprungen", label));
            key_times.clear();
            keys.clear();
        }
    }
    Some(Grid {
        priority,
        tex,
        flags: bit(blend_add, EL_BLEND_ADD)
            | bit(src_one, EL_SRC_ONE)
            | bit(endless, EL_ENDLESS)
            | bit(truthy("TileMode"), EL_TILE)
            | bit(truthy("UReverse"), EL_U_REV)
            | bit(truthy("VReverse"), EL_V_REV)
            | bit(truthy("UVExchg"), EL_UV_EXCHG)
            | bit(d0.has("CanDoFadeOut") && !truthy("CanDoFadeOut"), EL_NO_FADE)
            | bit(total0 <= start && !endless, EL_ZERO_SPAN)
            | bit(!z_on, EL_NO_ZTEST)
            | bit(warp, EL_WARP),
        gflags: if e.id == 211 {
            GR_SCREEN
        } else {
            bit(truthy("RotFromView"), GR_ROT_FROM_VIEW) | bit(truthy("AffByScl"), GR_AFF_BY_SCL)
        },
        start,
        total,
        repeat: d0.get("RepeatCount").map(|v| text::to_int(v) as f32).unwrap_or(1.0),
        delay: d0.get("RepeatDelay").map(|v| text::to_int(v) as f32).unwrap_or(0.0),
        tex_row: d0.get("TexRow").map(|v| text::to_int(v) as f32).unwrap_or(1.0),
        tex_col: d0.get("TexCol").map(|v| text::to_int(v) as f32).unwrap_or(1.0),
        tex_interval: d0.get("TexInterval").map(|v| text::to_int(v) as f32).unwrap_or(50.0),
        speed1: d0.nth("TexSpeed", 0).map(text::to_float).unwrap_or(0.0),
        speed2: d0.nth("TexSpeed", 1).map(text::to_float).unwrap_or(0.0),
        w: w as u32,
        h: h as u32,
        points,
        key_times,
        keys,
        keypoints: keypoints_of(e),
        bind: None,
    })
}

// Base64 (Standard-Alphabet, = am Ende) -> Bytes; ungültige Zeichen werden übersprungen
fn base64(s: &str) -> Vec<u8> {
    let val = |c: u8| -> Option<u32> {
        match c {
            b'A'..=b'Z' => Some((c - b'A') as u32),
            b'a'..=b'z' => Some((c - b'a' + 26) as u32),
            b'0'..=b'9' => Some((c - b'0' + 52) as u32),
            b'+' => Some(62),
            b'/' => Some(63),
            _ => None,
        }
    };
    let mut out = Vec::with_capacity(s.len() * 3 / 4);
    let (mut acc, mut bits) = (0u32, 0u32);
    for c in s.bytes() {
        if c == b'=' {
            break;
        }
        let Some(v) = val(c) else {
            continue;
        };
        acc = (acc << 6) | v;
        bits += 6;
        if bits >= 8 {
            bits -= 8;
            out.push(((acc >> bits) & 0xff) as u8);
        }
    }
    out
}

// ---------------------------------------------------------------------------------------------------------------- Partikel

// String::hash von Godot (djb2 über die Zeichen) - Random_Seed = hash(Knotenname) & 0xFFFF (create_id_120.gd)
pub fn godot_hash(s: &str) -> u32 {
    let mut h: u32 = 5381;
    for c in s.chars() {
        h = h.wrapping_shl(5).wrapping_add(h).wrapping_add(c as u32);
    }
    h
}

// Quaternion.from_euler (Godot: YXZ, Winkel in Bogenmaß) -> [x, y, z, w]
fn quat_from_euler(e: [f32; 3]) -> [f32; 4] {
    let (s1, c1) = (e[1] * 0.5).sin_cos();
    let (s2, c2) = (e[0] * 0.5).sin_cos();
    let (s3, c3) = (e[2] * 0.5).sin_cos();
    [
        s1 * c2 * s3 + c1 * s2 * c3,
        s1 * c2 * c3 - c1 * s2 * s3,
        -s1 * s2 * c3 + c1 * c2 * s3,
        s1 * s2 * s3 + c1 * c2 * c3,
    ]
}

// _avg_ring_count: Winkel in float32-Schritten bis über 2 pi (wie die C++-Engine)
fn avg_ring_count(alpha_seg: i64) -> i64 {
    let two_pi = std::f32::consts::TAU;
    let delta = two_pi / (alpha_seg.max(1) as f32);
    let mut alpha = 0.0f32;
    let mut count = 0;
    while count < 100000 {
        count += 1;
        alpha += delta;
        if alpha > two_pi {
            break;
        }
    }
    count
}

// Eintrag einer CtrlMethod / eines Affectors wie create_id_120.gd _pack_entry (fehlende Werte 0); None = Typ 0 (entfällt)
fn particle_entry(c: &Ctrl, base: f32, dur: f32, blocked: bool, affector: bool) -> Option<CtrlEntry> {
    let b = &c.data;
    if !b.has("StartTime") {
        return None;
    }
    let g = |k: &str| f(b, k, 0.0);
    let v4 = |k: &str| {
        let v = b.get(k).map(text::to_vec::<3>).unwrap_or([0.0; 3]);
        [v[0], v[1], v[2], 0.0]
    };
    let mut en = CtrlEntry {
        ty: c.ctype as u32,
        blocked,
        start: g("StartTime"),
        end: g("EndTime"),
        base,
        dur,
        vel: g("Vel"),
        acc: g("Acc"),
        ..Default::default()
    };
    match c.ctype {
        100 => en.a = v4("Dir"),
        102 | 103 => {
            en.a = v4("Pos");
            en.b = v4("Axis");
        }
        104 => en.a = v4("Pos"),
        105 => {
            // Text "R, G, B, A" (gfx_ctrl_105.gd liest ihn als A, R, G, B; _pack_entry nimmt .argb) -> RGBA / 255
            let parts: Vec<f32> = b.get("ColorDelta").unwrap_or("").split(',').map(text::to_float).collect();
            if parts.len() >= 4 {
                en.a = [parts[0] / 255.0, parts[1] / 255.0, parts[2] / 255.0, parts[3] / 255.0];
            }
        }
        106 => {
            let key = if b.has("ScaleChage") { "ScaleChage" } else { "ScaleChange" };
            if !b.has(key) {
                return None;
            }
            en.a = v4(key);
        }
        107 | 109 => {
            en.b = [g("Amplitude"), g("WaveLen"), g("Persistence"), b.get("OctaveNum").map(|v| text::to_int(v) as f32).unwrap_or(0.0)];
            if c.ctype == 107 {
                en.a = b.get("BaseColor").map(text::argb_int).unwrap_or([0.0; 4]);
            }
        }
        108 | 111 => {
            let key = if c.ctype == 108 { "Color" } else { "Scale" };
            let mut vals = 0;
            while vals < 6 && b.nth(key, vals).is_some() {
                vals += 1;
            }
            if vals == 0 {
                return None;
            }
            let mut times = 0;
            while times + 1 < vals && b.nth("TimeSpan", times).is_some() {
                times += 1;
            }
            let tv: Vec<f32> = (0..5).map(|k| if k < times { b.nth("TimeSpan", k).map(text::to_float).unwrap_or(0.0) } else { 0.0 }).collect();
            en.a = [tv[0], tv[1], tv[2], tv[3]];
            let alpha_only = if affector && c.ctype == 108 { g("AlphaOnly") } else { 0.0 };
            en.b = [tv[4], b.get("Count").map(|v| text::to_int(v) as f32).unwrap_or(0.0), ((vals - 1).min(times)) as f32, alpha_only];
            for k in 0..6 {
                en.stages[k] = match b.nth(key, k) {
                    Some(v) if k < vals && c.ctype == 108 => text::argb_int(v),
                    Some(v) if k < vals => [text::to_float(v), 0.0, 0.0, 0.0],
                    _ => [0.0; 4],
                };
            }
        }
        _ => {}
    }
    Some(en)
}

fn compile_particle(e: &Element, idx: usize, p: &mut Program, label: &str, problems: &mut Vec<String>, notes: &mut Vec<String>,
    head: &Block) -> Option<Particle> {
    let d0 = &e.data;
    let n_before = problems.len();
    let truthy = |k: &str| d0.get(k).map(text::to_bool).unwrap_or(false);
    // Pixel-Shader (ShaderFile / PSConst): S3f, compile_parsed hängt sie über pixel_shader an (Modus 1 - 6)
    // 125: die CtrlMethods ohne Keypoint gehören dem Emitter-Keypoint (create_id_125.gd _emitter_owned_ctrl_count) - nur die
    // Kurve (110) zählt, die übrigen lassen auch die Knoten weg
    let curve_owner = e.id == 125;
    if !e.loose_ctrls.is_empty() && !curve_owner {
        problems.push(format!("{}: CtrlMethods ohne Keypoint noch nicht nativ", label));
    }
    if truthy("IsDummy") {
        notes.push(format!("{}: IsDummy - nicht gezeichnet", label));
        return None;
    }
    // IsBind 0 (G7): bleiben dort, wo die GFX bei der Emission war - die Lage-Geschichte führt der Effekt-Manager (peval.rs Trail)
    let ctrls: Vec<&Ctrl> = if curve_owner {
        e.keypoints.iter().flat_map(|k| k.ctrls.iter()).collect()
    } else {
        e.all_ctrls()
    };
    // CurveMove 110 am Emitter (S3g): path_keypoints - Ort und Richtung des Emitters dann wie das Original (kpeval.rs). Als
    // Affector kommt er in den Daten nicht vor (die Knoten setzten die Partikel auf den letzten Punkt)
    if e.affectors.iter().any(|c| c.ctype == 110) {
        problems.push(format!("{}: CtrlType 110 (Pfad) als Affector noch nicht nativ", label));
    }
    if e.id == 122 {
        if !d0.has("RefPoint") {
            problems.push(format!("{}: Referenzmodell {} fehlt", label, d0.get("RefModel").unwrap_or("")));
        }
        if truthy("UseNormal") || !d0.get("IsBind").map(text::to_bool).unwrap_or(true) {
            problems.push(format!("{}: UseNormal / IsBind 0 am Flächen-Emitter noch nicht nativ", label)); // kommt nicht vor
        }
    }
    if problems.len() > n_before {
        return None;
    }

    let (start, total0, endless) = element_times(e);
    let total = if total0 <= start && !endless { start + 3000.0 } else { total0 };
    // Warp: immer Alpha-Mischen (gfx_parser.gd warp_fragment: gezeigt wird nur das verschobene Bild)
    let warp = truthy("Warp");
    let dest = d0.get("DestBlend").unwrap_or("");
    let blend_add = (dest == "2" || dest == "4") && !warp;
    let src_one = d0.get("SrcBlend").unwrap_or("5").trim() == "2";
    let layer = d0.get("RenderLayer").map(|v| text::to_int(v) as i32).unwrap_or(0);
    let rank = LAYER_RANK.iter().find(|(l, _)| *l == layer).map(|(_, r)| *r).unwrap_or(0);
    // Warp zuerst (WARP_PRIORITY), die übrigen GFX darüber - sonst deckte er sie mit dem bloßen Hintergrund zu
    let priority = if warp {
        PRIORITY_MIN
    } else {
        (rank * ORDER_STEP + (idx as i32).clamp(0, ORDER_STEP - 1)).clamp(PRIORITY_MIN + 1, PRIORITY_MAX)
    };
    let tex = match d0.get("TexFile") {
        Some(t) if !t.is_empty() => {
            let t = t.to_string();
            match p.textures.iter().position(|x| *x == t) {
                Some(i) => i as i32,
                None => {
                    p.textures.push(t);
                    (p.textures.len() - 1) as i32
                }
            }
        }
        _ => -1,
    };
    // ZEnable des Elements und 2DRender der GFX (gfx_parser.gd z_test_enabled)
    let z_on = d0.get("ZEnable").map(text::to_bool).unwrap_or(true) && !head.get("2DRender").map(text::to_bool).unwrap_or(false);
    let b = |k: &str, def: bool| d0.get(k).map(text::to_bool).unwrap_or(def);
    let fl = |k: &str, def: f32| f(d0, k, def);
    let col = |k: &str| d0.get(k).map(text::argb_int).unwrap_or([1.0; 4]);
    let rate = fl("EmissionRate", 0.0);
    let ttl = fl("TTL", 0.0);
    let quota = d0.get("Quota").map(text::to_int).unwrap_or(-1);
    let mut pool = (ttl * rate) as i64 + 1;
    if quota != -1 && pool > quota {
        pool = quota;
    }
    let alpha_seg = d0.get("AlphaSeg").map(text::to_int).unwrap_or(10);
    let beta_seg = d0.get("BetaSeg").map(text::to_int).unwrap_or(10);
    let ring = avg_ring_count(alpha_seg);
    let cycle = if e.id == 124 { (beta_seg + 1) * ring } else { 2 + (beta_seg.max(1) - 1) * ring };
    let mut d = Particle {
        kind: e.id as u32,
        priority,
        tex,
        flags: bit(blend_add, EL_BLEND_ADD)
            | bit(src_one, EL_SRC_ONE)
            | bit(endless, EL_ENDLESS)
            | bit(d0.nth("NoScale", 0).map(text::to_bool).unwrap_or(false), EL_NO_SCALE_1)
            | bit(d0.nth("NoScale", 1).map(text::to_bool).unwrap_or(false), EL_NO_SCALE_2)
            | bit(truthy("TileMode"), EL_TILE)
            | bit(truthy("UReverse"), EL_U_REV)
            | bit(truthy("VReverse"), EL_V_REV)
            | bit(truthy("UVExchg"), EL_UV_EXCHG)
            | bit(d0.has("CanDoFadeOut") && !truthy("CanDoFadeOut"), EL_NO_FADE)
            | bit(total0 <= start && !endless, EL_ZERO_SPAN)
            | bit(!z_on, EL_NO_ZTEST)
            | bit(warp, EL_WARP),
        pflags: bit(b("IsBind", true), PA_BIND)
            | bit(b("ScaleNoOff", false), PA_SCALE_NO_OFF)
            | bit(b("3DParticle", false), PA_3D)
            | bit(b("Facing", false), PA_FACING)
            | bit(b("IsSurface", false), PA_SURFACE)
            | bit(b("IsDrag", false), PA_DRAG)
            | bit(b("IsUseHSVInterp", false), PA_HSV)
            | bit(b("IsAvgGen", false), PA_AVG_GEN)
            | bit(b("IsUseParUV", false), PA_PAR_UV)
            | bit(b("InitRandomTexture", false), PA_RAND_TEX)
            | PA_EMIT,
        start,
        total,
        repeat: d0.get("RepeatCount").map(|v| text::to_int(v) as f32).unwrap_or(0.0),
        delay: d0.get("RepeatDelay").map(|v| text::to_int(v) as f32).unwrap_or(0.0),
        kp0_dir: [0.0, 0.0, 0.0, 1.0],
        kp0_scale: 1.0,
        kp0_alpha: 1.0,
        // Knotenname wie gfx_parser.gd: "Element_" + String.num(Zähler als Kommazahl, "1.0") + "_ID_" + Art; Godot macht aus dem
        // Punkt im Knotennamen einen Unterstrich
        seed: godot_hash(&format!("Element_{}_0_ID_{}", idx + 1, e.id)) & 0xFFFF,
        pool: pool.clamp(0, MAX_QUOTA) as u32,
        rate,
        ttl,
        quota: quota as f32,
        speed: fl("Speed", 0.0),
        par_acc: fl("ParAcc", 0.0),
        acc: fl("Acc", 0.0),
        acc_dir: d0.get("AccDir").map(text::to_vec::<3>).unwrap_or([0.0, 0.0, -1.0]),
        scale_min: fl("ScaleMin", 1.0),
        scale_max: fl("ScaleMax", 1.0),
        rot_min: fl("RotMin", 0.0),
        rot_max: fl("RotMax", 0.0),
        col_min: col("ColorMin"),
        col_max: col("ColorMax"),
        angle: fl("Angle", 0.0),
        par_ini: d0.get("ParIniDir").map(|v| quat_from_euler(text::to_vec::<3>(v))).unwrap_or([0.0, 0.0, 0.0, 1.0]),
        drag_pow: fl("DragPow", 1.0),
        area: d0.get("AreaSize").map(text::to_vec::<3>).unwrap_or([1.0; 3]),
        alpha_seg: alpha_seg as f32,
        beta_seg: beta_seg as f32,
        avg_ring: ring as f32,
        avg_cycle: cycle as f32,
        width: fl("ParticleWidth", 1.0),
        height: fl("ParticleHeight", 1.0),
        org1: d0.nth("OrgPt", 0).map(text::to_float).unwrap_or(0.5),
        org2: d0.nth("OrgPt", 1).map(text::to_float).unwrap_or(0.5),
        zoff: fl("ZOffset", 0.0),
        tex_row: d0.get("TexRow").map(|v| text::to_int(v) as f32).unwrap_or(1.0),
        tex_col: d0.get("TexCol").map(|v| text::to_int(v) as f32).unwrap_or(1.0),
        tex_interval: d0.get("TexInterval").map(|v| text::to_int(v) as f32).unwrap_or(50.0),
        speed1: d0.nth("TexSpeed", 0).map(text::to_float).unwrap_or(0.0),
        speed2: d0.nth("TexSpeed", 1).map(text::to_float).unwrap_or(0.0),
        ..Default::default()
    };
    if let Some(kp0) = e.keypoints.first() {
        let k = &kp0.data;
        if let Some(v) = k.get("Position") {
            d.kp0_pos = text::to_vec::<3>(v);
            d.pflags |= PA_ORIGIN;
        }
        if let Some(v) = k.get("Direction") {
            d.kp0_dir = text::to_vec::<4>(v);
        }
        if let Some(v) = k.get("Scale") {
            d.kp0_scale = text::to_float(v);
        }
        if let Some(v) = k.get("Rad_2D") {
            d.kp0_rad = text::to_float(v);
        }
        if let Some(v) = k.get("Color") {
            d.kp0_alpha = text::argb_int(v)[3];
        }
    }
    // Beginn / Dauer des Keypoints je CtrlMethod
    let mut kp_of: Vec<(f32, f32)> = Vec::new();
    let mut cur = 0.0f32;
    for kp in &e.keypoints {
        let ts = kp.data.get("TimeSpan").map(text::to_float).unwrap_or(0.0);
        let ts_sec = if ts != -1.0 { ts * 0.001 } else { -1.0 };
        for _ in 0..kp.data.get("CtrlMethodCount").map(text::to_int).unwrap_or(0).max(0) {
            kp_of.push((cur, ts_sec));
        }
        if ts > 0.0 {
            cur += ts_sec;
        }
    }
    for (i, c) in ctrls.iter().enumerate() {
        let (base, dur) = kp_of.get(i).copied().unwrap_or((0.0, -1.0));
        if c.ctype == 102 || c.ctype == 103 {
            if !c.data.has("StartTime") {
                continue;
            }
            let g = |k: &str| f(&c.data, k, 0.0);
            d.orbits.push(OrbitEntry {
                ty: c.ctype as u32,
                start: g("StartTime"),
                end: g("EndTime"),
                base,
                dur,
                vel: g("Vel"),
                acc: g("Acc"),
                pos: c.data.get("Pos").map(text::to_vec::<3>).unwrap_or([0.0; 3]),
                axis: c.data.get("Axis").map(text::to_vec::<3>).unwrap_or([0.0; 3]),
            });
        } else if EMITTER_CTRLS.contains(&c.ctype) {
            if let Some(en) = particle_entry(c, base, dur, false, false) {
                d.ctrls.push(en);
            }
        }
    }
    for a in &e.affectors {
        if (a.ctype == 102 || a.ctype == 103 || a.ctype == 104) && a.data.has("Pos") {
            d.axis_pos = a.data.get("Pos").map(text::to_vec::<3>).unwrap_or([0.0; 3]);
            d.pflags |= PA_AXIS;
        }
        if AFFECTOR_CTRLS.contains(&a.ctype) {
            if let Some(en) = particle_entry(a, 0.0, -1.0, false, true) {
                d.affectors.push(en);
            }
        }
    }
    d.path = path_keypoints(e, &ctrls);
    if curve_owner {
        compile_curve_emitter(e, &mut d, label, notes);
    }
    if e.id == 122 {
        // A3DMultiPlaneEmitter: Stichproben (Ort, Normale) auf den Flächen von RefModel, je Partikel eine zufällige; der Paketbau
        // schreibt sie als Zeilen RefPoint hinter RefModel (Export/client_gfx.gd ref_lines)
        for v in d0.kv.iter().filter(|x| x.key == "RefPoint").map(|x| text::to_vec::<6>(&x.val)) {
            d.curve.push([v[0], v[1], v[2], 0.0]);
            d.curve.push([v[3], v[4], v[5], 0.0]);
        }
    }
    Some(d)
}

// Kurven-Emitter 125 (create_id_125.gd): Kurve aus der CtrlMethod 110 des Emitter-Keypoints; ohne sie emittiert er nicht
// (GetEmissionCount 0), mit weniger als 3 Punkten starten die Partikel am Ursprung
fn compile_curve_emitter(e: &Element, d: &mut Particle, label: &str, notes: &mut Vec<String>) {
    let d0 = &e.data;
    d.radius = f(d0, "Radius", 0.0);
    let seg = d0.get("AvgGenSeg").map(text::to_int).unwrap_or(0);
    d.avg_seg = seg as f32;
    d.avg_steps = avg_step_count(seg) as f32;
    if d0.get("IsAvgGenSeq").map(text::to_bool).unwrap_or(true) {
        d.pflags |= PA_AVG_SEQ;
    }
    let Some(c) = e.loose_ctrls.iter().find(|c| c.ctype == 110) else {
        notes.push(format!("{}: Kurven-Emitter ohne CtrlType 110 - keine Emission", label));
        d.pflags &= !PA_EMIT;
        return;
    };
    let count = c.data.get("Count").map(|v| text::to_int(v).max(0) as usize).unwrap_or(0);
    let verts: Vec<[f32; 3]> = (0..count).map(|j| c.data.nth("Pos", j).map(text::to_vec::<3>).unwrap_or([0.0; 3])).collect();
    match gen_path(&verts) {
        Some((points, ratios, dirs)) => {
            for i in 0..points.len() {
                let (p, r, q) = (points[i], ratios[i], dirs[i]);
                d.curve.push([p[0], p[1], p[2], r]);
                d.curve.push([q[0], q[1], q[2], 0.0]);
            }
        }
        None => notes.push(format!("{}: Kurven-Emitter mit weniger als 3 Punkten - Partikel starten am Ursprung", label)),
    }
}

// A3DGFXCtrlCurveMove::GenPath wie gfx_curve_path.gd gen_path (Vector3 in f32): Bezier-Kontrollpunkte mit Tangente
// (P[i+1] - P[i-1]) / 6, je Abschnitt CURVE_DIV Zwischenpunkte, Anteil der Bogenlänge, normierte Abschnitts-Richtung
pub fn gen_path(verts: &[[f32; 3]]) -> Option<(Vec<[f32; 3]>, Vec<f32>, Vec<[f32; 3]>)> {
    gen_path_len(verts).map(|(p, r, d, _)| (p, r, d))
}

// dasselbe samt Gesamtlänge (total_len)
pub fn gen_path_len(verts: &[[f32; 3]]) -> Option<(Vec<[f32; 3]>, Vec<f32>, Vec<[f32; 3]>, f32)> {
    let n = verts.len();
    if n < 3 {
        return None;
    }
    let sub = |a: [f32; 3], b: [f32; 3]| [a[0] - b[0], a[1] - b[1], a[2] - b[2]];
    let add = |a: [f32; 3], b: [f32; 3]| [a[0] + b[0], a[1] + b[1], a[2] + b[2]];
    let mul = |a: [f32; 3], s: f32| [a[0] * s, a[1] * s, a[2] * s];
    let div = |a: [f32; 3], s: f32| [a[0] / s, a[1] / s, a[2] / s];
    let len = |a: [f32; 3]| (a[0] * a[0] + a[1] * a[1] + a[2] * a[2]).sqrt();
    let buf = 3 * n - 2;
    let mut corner = vec![[0.0f32; 3]; buf];
    corner[0] = verts[0];
    corner[buf - 1] = verts[n - 1];
    for i in 1..n - 1 {
        let diff = div(sub(verts[i + 1], verts[i - 1]), 6.0);
        let base = 2 + (i - 1) * 3;
        corner[base] = sub(verts[i], diff);
        corner[base + 1] = verts[i];
        corner[base + 2] = add(verts[i], diff);
    }
    corner[1] = add(corner[2], div(sub(verts[0], verts[1]), 3.0));
    corner[buf - 2] = add(corner[buf - 3], div(sub(verts[n - 1], verts[n - 2]), 3.0));
    let count = (n - 1) * CURVE_DIV + n;
    let mut points = vec![[0.0f32; 3]; count];
    for i in 0..n - 1 {
        let base = i * 3;
        let insert = i * (CURVE_DIV + 1);
        points[insert] = verts[i];
        for j in 1..=CURVE_DIV {
            // bezier4 mit t in f64 wie GDScript (Skalar), mal Vector3 in f32
            let t = j as f64 / (CURVE_DIV + 1) as f64;
            let rt = 1.0 - t;
            let (k0, k1, k2, k3) = ((rt * rt * rt) as f32, (3.0 * rt * rt * t) as f32, (3.0 * rt * t * t) as f32, (t * t * t) as f32);
            points[insert + j] = add(add(add(mul(corner[base], k0), mul(corner[base + 1], k1)), mul(corner[base + 2], k2)),
                mul(corner[base + 3], k3));
        }
    }
    points[count - 1] = verts[n - 1];
    let mut ratios = vec![0.0f32; count];
    let mut dirs = vec![[0.0f32; 3]; count];
    for i in 1..count {
        let seg = sub(points[i], points[i - 1]);
        let l = len(seg);
        ratios[i] = ratios[i - 1] + l;
        dirs[i - 1] = if l > 0.0 { div(seg, l) } else { [0.0; 3] };
    }
    dirs[count - 1] = dirs[count - 2];
    let total = ratios[count - 1];
    if total > 0.0 {
        for r in ratios.iter_mut().skip(1) {
            *r /= total;
        }
    }
    Some((points, ratios, dirs, total))
}

// IsAvgGenSeq: wie viele Schritte 0, 1/S, 2/S ... (f32) bis über 1 -> Zykluslänge (create_id_125.gd _avg_step_count)
fn avg_step_count(seg_num: i64) -> i64 {
    let step = 1.0f32 / seg_num.max(1) as f32;
    let mut cur = 0.0f32;
    let mut count = 0;
    while count < 100000 {
        count += 1;
        let next = cur + step;
        if next > 1.0 {
            break;
        }
        cur = next;
    }
    count
}
