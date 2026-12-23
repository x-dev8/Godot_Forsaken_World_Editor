// FwGfxManager: nativer Effekt-Manager einer Welt (Performance-Fahrplan 3, C1; wie A3DGFXExMan des Originals).
// Vorlagen = unveränderliche Kompilate aus den Paketen (FwGfxPack, X1 / X2), je Pfad einmal gelesen, mit den Materialien der
// Anbindung (Runtime/fw_gfx.gd prepare). Instanzen = Zeit, Tempo, Alpha, Bindung, Ende - in festen Plätzen, angesprochen über
// eine Griffnummer (Platz + Generation: ein alter Griff trifft nie eine neue Instanz). Abspielen = Platz nehmen: kein
// instantiate, keine Knoten, kein Netz je GFX. Gezeichnet wird gebündelt (C3, draw.rs Batch): je Material (Shader-Variante,
// Textur, SrcBlend ONE, Zeichenrang - fw_gfx.gd teilt gleiche Materialien über alle GFX) ein dynamisches Netz mit einer
// RenderingServer-Instanz im Szenario der Welt; alle laufenden GFX schreiben ihre Flächen je Bild in Weltkoordinaten hinein,
// zwei Puffer-Aufrufe je Material statt je Element - wie die Render-Slots des Originals. Flächen rechnet eval.rs wie bei
// FwGfxPlayer (gleiche Pixel). Platz in den Bündeln sichert start(); reserve() legt ihn vorab an (Ladebildschirm), sonst
// wächst ein Bündel beim Abspielen (die einzige Speicher-Anforderung).
// Bindung (GFX_BINDING): an die Welt (fester Ort, place() z.B. für Geschosse), an einen Node3D oder an einen Knochen
// eines Skeleton3D, jeweils mit eigener Lage dazu; ist der Knoten weg, endet die GFX (wie ein Kind-Knoten mit seinem Vater),
// ist er unsichtbar (is_visible_in_tree, z.B. eine ausgeblendete Figur), wird sie nicht gezeichnet, läuft aber weiter.
// Ende: einmal abgespielt (set_once: alle Elemente nach ihrer RepeatCount fertig, A3DGFXEx::TickAnimation -> Stop),
// Lebensdauer (set_life: danach Ausblenden), Ausblenden (fade_out: löst die Bindung, die GFX bleibt stehen, läuft weiter und
// wird über ms linear durchsichtig, Elemente mit CanDoFadeOut 0 sind sofort weg - QueueFadeOutGfx) oder stop().
// Je Bild (process, Priorität PROCESS_PRIORITY: nach Figuren und Animationen) rechnet advance() alle Instanzen.
// Lichter 130 (G8a): je Licht-Element und Instanz ein RenderingServer-Licht (Vorrat je Lichtart, kein Knoten), Ort, Richtung,
// Farbe und Energie je Bild aus den Keypoints (kpeval.rs, wie gfx_light_130.gd); gesetzt wird nur, was sich ändert, und nur
// für Lichter, deren Reichweite das Bild berührt (außerhalb wirkt ein Licht auf kein sichtbares Pixel; beim Wiedereintritt
// stimmt es sofort, der Zustand hängt nur an der Uhr). Ein unsichtbarer gebundener Knoten schaltet seine Lichter aus.
// Sichtbarkeit je Instanz (G2, mit G8a nötig: Port Kalaires hat ~390 native Karten-Effekte, die meisten außerhalb des Bildes):
// je Vorlage lernt der Manager, wie weit ihre Flächen höchstens vom Ursprung der GFX reichen (radius, Raum der GFX). Liegt die
// Kugel darum (mal CULL_GROW, plus CULL_MARGIN) außerhalb des Kamera-Kegels, wird die Instanz nicht gerechnet - Flächen und
// Partikel hängen nur an der Uhr, beim Wiedereintritt stimmen sie sofort. Gelernt wird, bis eine Vorlage einen Durchlauf lang
// gerechnet wurde (vorher keine Auslassung); ausgelassene Instanzen rechnen alle CULL_REFRESH s trotzdem einmal (lernt weiter).
// Lage-Geschichte (G7): hat eine Vorlage ungebundene Partikel (IsBind 0), merkt sich jede ihrer Instanzen ihre Lage in der Welt
// (höchstens peval::TRAIL_N Proben über die längste Lebensdauer dieser Partikel, Abstand nach GFX-Zeit); die Partikel nehmen
// die Lage zu ihrer Emission und bleiben so beim Laufen einer Figur oder dem Flug eines Geschosses in der Welt zurück, wie im
// Original (IsParticlePosAbs). Auch ausgelassene Instanzen führen sie weiter.
// GPU-Partikel (G1 - G3, gpu.rs; gpu_particles, Standard an): Partikel-Elemente bekommen von fw_gfx.gd prepare ein Material
// mit dem Partikel-Shader und zeichnen über ein MultiMesh je Material; je Bild schreibt der Manager nur eine Zeile je
// sichtbarem Emitter in die Emitter-Tabelle (dazu die Lage-Geschichte ungebundener Partikel). Die Reichweite einer Vorlage
// (Sichtbarkeit, Hülle der Bündel) lernt er dann aus den Partikel-Orten auf dem Prozessor, nur bis sie gelernt ist.
// Container 200: je Container-Element einer Instanz eine Kind-Instanz mit der Unter-GFX (Vorlage aus den Paketen, wie
// gfx_container_200.gd). Die Eltern-Instanz setzt je Bild ihre Lage (Keypoint: Ort, Richtung * Rad_2D um Z, Scale * DedaultScale
// der Unter-GFX), Zeit (läuft nur, solange der Container aktiv ist; LoopFlag startet sie je Wiederholung neu; mal PlaySpeed von
// Container und Unter-GFX, ohne eigenen GlobalLoop) und Alpha (Keypoint-Alpha * Alpha der GFX darüber, DefaultAlpha der
// Unter-GFX zählt nicht). Gerechnet wird Ebene für Ebene (erst die obersten Instanzen, dann ihre Kinder ...), höchstens
// MAX_NESTING Ebenen tief und ohne Kreis (wie create_id_200.gd beim Aufbau). Kinder haben keinen eigenen Griff nach außen
// (kids() nennt sie für Tests), enden mit der Eltern-Instanz und werden ausgelassen wie jede andere Instanz.
// DummyEle (Partikel mit Dummy-Container, gfx_dummy_particles.gd "container"): das Partikel-Element zeichnet selbst nichts; je
// Platz seines Pools eine Kind-Instanz der Unter-GFX, gezeigt solange der Partikel des Platzes lebt: Lage = Ort und Drehung des
// Partikels (Facing: Flugrichtung aus der Lage 20 ms davor), Maßstab = Partikelgröße * DedaultScale der Unter-GFX (ohne
// DummyUseGScale geteilt durch den Maßstab der GFX), Zeit = Alter * PlaySpeed von Container und Unter-GFX, Alpha = Partikel-
// Alpha * Emitter-Alpha * Alpha der GFX (bis 1) * DefaultAlpha der Unter-GFX (die Kopie ist ein eigener Kopf).
// Decals, Gitter und Ringe der Kopien (G5, copies.rs) zeichnet der Shader: je Kopie nur ihre Lage, je Element eine Zeile für alle
// Kopien aller Instanzen (CopySet). Hat die Unter-GFX sonst nichts, gibt es keine Kind-Instanzen; sonst lassen sie diese aus.
// Kopf-Schalter (S3a, head.rs): an der obersten Instanz NoChangeDir, FaceToViewer, FadeByDist und ShakeCam; an Unter-GFX eines
// Containers nur NoChangeDir (ihr Kopf ist passiv, gfx_container_200.gd); an DummyEle-Kopien NoChangeDir, FaceToViewer und
// FadeByDist (die Kopie tickt als eigener Kopf mit Zeit von Hand - wackelt also nicht).
// Klänge 170 (S3a, sound.rs): je Klang-Element und Instanz ein Zustand; gespielt über einen Vorrat eigener Spieler (Kinder des
// Managers, Bus sound_bus), auch für ausgelassene und unsichtbare Instanzen (wie die Knoten: der Klang hängt an der Uhr).

use std::collections::HashMap;

use godot::classes::rendering_server::{LightBakeMode, LightParam};
use godot::classes::{Animation, AudioStream, AudioStreamPlayer, AudioStreamPlayer3D, Camera3D, INode3D, Material, Mesh, Node, Node3D,
    RenderingServer, Skeleton3D};
use godot::prelude::*;

use crate::copies;
use crate::draw::{Batch, HIDE_ALPHA};
use crate::gfxmodel::{self, ModelSet};
use crate::gpu::{self, DataTex, PBatch, EMIT_ROW, EMIT_ROWS, EMIT_W, PROG_W};
use crate::elmap;
use crate::eval::{self, Quad};
use crate::head::{self, Shake};
use crate::kpeval::{self, KpState, LightState};
use crate::sound::{self, Player, Rng, SoundSlot};
use crate::ring;
use crate::peval::{self, Birth, Cam, Trail, TRAIL_N};
use crate::pack;
use crate::player::element_info;
use crate::program::{Container, Light, Program, CO_DUMMY, CO_ELEMENT, CO_GSCALE, CO_LOOP, PA_BIND, RB_DUMMY, RB_WORLD, GR_ROT_FROM_VIEW, GR_SCREEN, EL_ENDLESS, PA_DUMMY, PA_FACING, EL_NO_FADE, LI_DIRECTIONAL, LI_SPOT, NO_LOOP_MS, PA_3D, PA_BIND_ELE, HEAD_FACE, HEAD_FADE, HEAD_NO_DIR, HEAD_SHAKE, SO_2D};
use crate::FwGfxPack;

const PROCESS_PRIORITY: i32 = 100;

// Kosten des Bilds je Art von Fläche (Messung, set_cost; tests/fps_bench.gd): Zeit und Zahl der Elemente seit cost()
const COST_DECAL: usize = 0;
const COST_RING: usize = 1;
const COST_RIBBON: usize = 2;
const COST_GRID: usize = 3;
const COST_PARTICLE: usize = 4;
const COST_OTHER: usize = 5; // Blitze (Zeilen, Pfade) und was sonst noch auf dem Prozessor läuft
const COST_FLUSH: usize = 6; // Bündel schreiben (Prozessor-Flächen)
const COST_FLUSH_GPU: usize = 7; // Emitter-Tabelle und GPU-Bündel
const COST_STATE: usize = 8; // Zeit, Lage und Alpha aller Instanzen samt ihrer Kinder (Teil A)
const COST_DUMMY: usize = 9; // davon Kopien an Partikeln (drive_dummies)
const COST_AV: usize = 10; // Klänge und Modelle
const COST_N: usize = 11;

#[derive(Default)]
struct Cost {
    on: bool,
    frames: i64,
    ns: [i64; COST_N],
    n: [i64; COST_N],
}

impl Cost {
    fn start(&self) -> Option<std::time::Instant> {
        self.on.then(std::time::Instant::now)
    }
    fn stop(&mut self, t: Option<std::time::Instant>, kind: usize, n: usize) {
        if let Some(t) = t {
            self.ns[kind] += t.elapsed().as_nanos() as i64;
            self.n[kind] += n as i64;
        }
    }
}
const NONE: i64 = -1;
const CULL_REFRESH: f64 = 0.5; // s: ausgelassene Instanz rechnet trotzdem einmal (Reichweite weiter lernen)
const CULL_GROW: f32 = 1.25;
const CULL_MARGIN: f32 = 1.0; // m
const CULL_LEARN_MIN_MS: f64 = 1000.0;
const TRAIL_STEP_MIN_MS: f64 = 8.0; // G7: kürzester Abstand zweier Proben der Lage-Geschichte
const TRAIL_STEP_MAX_MS: f64 = 250.0;
const MAX_NESTING: u8 = 4; // create_id_200.gd MAX_NESTING: tiefere Unter-GFX baut auch der Knoten-Weg nicht
const NO_KID: usize = usize::MAX;

// G5: Band über die Grafikkarte: Bündel, Versatz seines Blocks in der Programm-Textur, Kugel um seine Stücke, Abstand und Anfang
#[derive(Clone, Copy)]
struct RibbonSlot {
    batch: usize,
    off: i32,
    center: Vector3,
    radius: f32,
    step: f32,
    from: f32,
}

// G5: Decals, Gitter und Ringe einer Unter-GFX als Kopien an Partikeln (copies.rs), gemeinsam für alle Instanzen
struct CopySet {
    tpl: usize,                       // Vorlage der Unter-GFX
    need: f32,                        // Tabellen reichen bis zu dieser Zeit einer Kopie (ms)
    elems: Vec<(usize, i32, usize)>,  // je Element: GPU-Bündel, Versatz seines Blocks, Vierecke je Kopie
    owners: Vec<(usize, usize)>,      // ... und welches Element der Vorlage es ist (Art elmap::*, Platz)
    reach: f32,                       // weitester Punkt vom Ursprung einer Kopie
    alone: bool,                      // sonst nichts in der Unter-GFX: keine Kind-Instanzen
    frames: Vec<[f32; 4]>,            // Kopien dieses Bilds (copies.rs frame)
    lo: [f32; 3],
    hi: [f32; 3],
}

// GFX-Player (K2): in der Vorschau ausgeblendete Teile einer Vorlage, je Art (elmap::*) ihr Platz
struct Hidden([Vec<bool>; elmap::KINDS]);

struct Template {
    path: String,
    hidden: Option<Box<Hidden>>, // set_hidden(); im Spiel immer None
    hash: u64,
    prog: Program,
    end_ms: f32,
    materials: Option<Vec<Option<Gd<Material>>>>,
    elem_batch: Vec<Option<usize>>, // Element -> Bündel (nach den Materialien; leer = noch nicht zugeordnet)
    batch_quads: Vec<(usize, usize)>, // (Bündel, Vierecke einer Instanz darin)
    in_use: usize,
    radius: f32,      // G2: weiteste Ecke vom Ursprung der GFX bisher (Raum der GFX), 0 = noch nichts gesehen
    learned_ms: f64,  // längste GFX-Zeit einer Instanz, die bis dahin jedes Bild gerechnet wurde
    learn_need: f64,  // so lange lernen, bevor ausgelassen wird (ein Durchlauf, mindestens CULL_LEARN_MIN_MS)
    trail_step_ms: f64, // G7: Abstand der Proben der Lage-Geschichte, 0 = keine ungebundenen Partikel
    gpu: bool,                    // G3: Partikel über die Grafikkarte (beim Zuordnen der Bündel festgelegt)
    elem_pbatch: Vec<Option<usize>>, // G3: Partikel-Element -> GPU-Bündel
    prog_off: Vec<i32>,           // G3: Partikel-Element -> Versatz seines Blocks in der Programm-Textur
    ring_pbatch: Vec<Option<usize>>, // G5: Ringe -> GPU-Bündel
    ribbon_pbatch: Vec<Option<RibbonSlot>>, // G5: Bänder über die Grafikkarte
    grid_pbatch: Vec<Option<(usize, i32, Vector3, f32)>>, // G5: Gitter -> GPU-Bündel, Versatz seines Blocks, Kugel um seine Punkte
    ltn_pbatch: Vec<Option<usize>>, // G5: Blitze -> GPU-Bündel
    reach_frame: u64,             // G3: Bild, in dem zuletzt eine Instanz die Partikel-Reichweite gemessen hat
    subs: Option<Vec<Option<usize>>>, // Container: Vorlage der Unter-GFX je Container (beim ersten Start gesucht)
    dummy_elems: Vec<(usize, usize)>, // DummyEle: (Partikel-Element, Dummy-Container)
    dummy_reach: f32,      // DummyEle: weiteste Kopie (Partikel-Ort + Reichweite ihrer Unter-GFX) vom Ursprung, Raum der GFX
    dummy_learned_ms: f64, // ... gelernt bis zu dieser GFX-Zeit (wie learned_ms)
    copy_mats: Vec<Option<Gd<Material>>>, // G5: Material je Decal für Kopien an Partikeln (set_copy_materials)
    copy_set: Option<usize>,  // G5: Decals, Gitter und Ringe als Kopien
    copy_failed: bool,        // ... geht nicht (BindEle, Gitter zur Kamera): Kind-Instanzen mit allen Elementen
    rest_quads: Vec<(usize, usize)>, // batch_quads ohne Decals (Kind-Instanz an einem Partikel, deren Decals der Shader zeichnet)
    sound_streams: Vec<Vec<Gd<AudioStream>>>, // S3a: je Klang-Element die Dateien (set_sounds; leer = stumm)
    model_protos: Vec<Option<Gd<Node3D>>>,    // S3d: je Modell-Element der Halter zum Kopieren (set_models; None = kein Modell)
    model_pool: Vec<Vec<Gd<Node3D>>>,         // S3d: je Modell-Element freie Halter (Kinder des Managers, versteckt)
    model_sets: Vec<Option<ModelSet>>,        // G5: je Modell-Element seine Flächen auf der Grafikkarte (set_model_meshes)
}

impl Template {
    // Teil j der Art kind ausgeblendet? Gerechnet wird er nicht, seine Zeit läuft weiter (alles hängt an der Uhr)
    fn off(&self, kind: usize, j: usize) -> bool {
        self.hidden.as_ref().is_some_and(|h| h.0[kind].get(j).copied().unwrap_or(false))
    }
}

enum Bind {
    World,
    Node(Gd<Node3D>, Transform3D),
    Bone(Gd<Skeleton3D>, i32, Transform3D),
}

struct Inst {
    gen: u32,
    live: bool,
    tpl: usize,
    time_ms: f64,
    speed: f64,
    alpha: f64,
    once: bool,
    life: f64,                  // s bis zum Ausblenden, < 0 = ohne Grenze
    life_fade: f64,             // ms Ausblenden nach der Lebensdauer
    fading: Option<(f64, f64)>, // (übrig, gesamt) in ms
    bind: Bind,
    world: Transform3D,
    shown: bool, // beim letzten Rechnen gezeichnet (nicht wegen eines unsichtbaren Knotens versteckt)
    lights: Vec<LightSlot>,
    check_in: f64, // G2: s bis zum nächsten Rechnen trotz Auslassung
    hist: Vec<(f64, Transform3D)>, // G7: Lage in der Welt zur GFX-Zeit (ms), neueste zuerst
    // Unter-GFX eines Containers, der gerade nicht läuft (vor StartTime, Pause, nach dem Ende): ohne Lage-Geschichte - sonst
    // hing ein Band mit Bind 0 beim Start an der alten Lage (gerade Speiche zum Ring, Runenring von Segen des Lebens);
    // A3DTrail beginnt mit dem ersten Stück an der Lage des ersten Takts (m_bFirstSeg)
    idle: bool,
    level: u8,                     // 0 = oberste Instanz, sonst Unter-GFX eines Containers dieser Ebene
    kids: Vec<usize>,              // je Container der Vorlage die Kind-Instanz (NO_KID: keine)
    dkids: Vec<Vec<usize>>,        // DummyEle: je dummy_elems der Vorlage je Pool-Platz die Kind-Instanz (leer: keine nötig)
    dcopy: Vec<Option<usize>>,     // G5: je dummy_elems ihr CopySet
    births: Vec<Vec<(f32, Option<Birth>)>>, // G5: je dummy_elems je Pool-Platz (Emission, Startwerte des Partikels)
    copy: bool,                    // Kind-Instanz an einem Partikel: Decals, Gitter und Ringe zeichnet ihr CopySet
    eff_alpha: f64,                // Alpha dieses Bilds (GFX_Alpha der Elemente)
    eff_fading: bool,              // blendet aus (Elemente mit CanDoFadeOut 0 sind weg)
    // S3k: Endpunkte gerader Blitze vom Spiel (Name des Elements als Hash, 0 Anfang / 1 Ende, Ort in der Welt)
    ltn_ends: Vec<(u32, u8, Vector3)>,
    mute: bool,                    // Unter-GFX eines ausgeblendeten Containers (set_hidden): ihre Klänge schweigen
    tint: [f32; 3],                // S3h: Farbe des Partikels an einer Element-Kopie (Ring, Modell), sonst weiß
    sounds: Vec<SoundSlot>,        // S3a: je Klang-Element der Vorlage
    shake: Option<Box<Shake>>,     // S3a: Kamerawackeln (nur oberste Instanzen mit ShakeCam)
    models: Vec<Option<Gd<Node3D>>>, // S3d: je Modell-Element der Vorlage der Halter (fw_gfx_model.gd)
}

// RenderingServer-Licht einer Instanz (G8a) mit dem zuletzt gesetzten Zustand
struct LightSlot {
    kind: u32,
    light: Rid,
    inst: Rid,
    state: LightState,
    xform: Transform3D, // zuletzt gesetzte Lage in der Welt
    visible: bool,
    fresh: bool, // noch nie gesetzt
}

// Beginn des Einschlags einer GFX in GFX-ms: ihr frühester Blitz (150 / 152), ohne Blitze ihr frühestes sichtbares Element (ohne
// Klänge, Lichter und Unter-GFX), 0 = keines. Naturwut 雷鸣术_击中zi: Blitze ab 75 ms, ihr Staub schon ab 0 (hier statt in
// program.rs: dessen Text steckt in der Prüfsumme der Pakete)
fn first_ms(p: &Program) -> f32 {
    if !p.lightnings.is_empty() {
        return p.lightnings.iter().map(|d| d.start).fold(f32::INFINITY, f32::min).max(0.0);
    }
    let first = p.decals.iter().map(|d| d.start)
        .chain(p.particles.iter().map(|d| d.start))
        .chain(p.rings.iter().map(|d| d.start))
        .chain(p.ribbons.iter().map(|d| d.start))
        .chain(p.grids.iter().map(|d| d.start))
        .chain(p.models.iter().map(|d| d.start))
        .fold(f32::INFINITY, f32::min);
    if first.is_finite() { first.max(0.0) } else { 0.0 }
}

#[derive(GodotClass)]
#[class(tool, init, base = Node3D)]
pub struct FwGfxManager {
    base: Base<Node3D>,
    /// Kamera für die Billboards; leer = Kamera des Viewports
    #[var]
    camera: Option<Gd<Camera3D>>,
    /// Partikel auf der Grafikkarte (G3); aus = Rechnung auf dem Prozessor wie bisher (Vergleich). Vor dem ersten Vorbereiten
    /// setzen (fw_gfx.gd prepare liest es für die Materialien)
    #[var]
    #[init(val = true)]
    gpu_particles: bool,
    /// Decals, Gitter und Ringe der Kopien an Partikeln im Shader (G5, copies.rs); aus = Kind-Instanzen wie bisher (Vergleich).
    /// Vor dem ersten Vorbereiten setzen
    #[var]
    #[init(val = true)]
    gpu_copies: bool,
    /// Modelle 160 auf der Grafikkarte (G5, gfxmodel.rs); false = Halter-Knoten wie vorher (nur zum Vergleich, vor prepare setzen)
    #[var]
    #[init(val = true)]
    gpu_models: bool,
    /// Modelle außerhalb des Bilds, die Schatten werfen, werden nur bis zu diesem Abstand zur Kamera (m) gezeichnet
    #[var]
    #[init(val = 120.0)]
    model_shadow_range: f32,
    warm_sets: Vec<(ModelSet, Transform3D)>, // warm_models(): im nächsten advance() gezeichnet
    warm_old: Vec<ModelSet>,    // ... im Bild davor gezeichnet, jetzt frei
    last_models: i64,           // im letzten advance() so gezeichnete Modelle
    last_model_draws: i64,      // ... und ihre Zeichenaufrufe
    copy_sets: Vec<CopySet>,
    last_copies: i64,           // im letzten advance() so gezeichnete Kopien
    cost: Cost,
    packs: Vec<Gd<FwGfxPack>>,
    templates: Vec<Template>,
    by_hash: HashMap<u64, usize>,
    insts: Vec<Inst>,
    free_slots: Vec<usize>,
    batches: Vec<Batch>,
    by_material: HashMap<i64, usize>, // Instanz-ID des Materials -> Bündel
    warm_pending: Vec<(usize, Transform3D)>, // warm(): je Bündel ein Viereck im nächsten advance()
    quad: Quad,
    created: i64,
    finished: i64,
    last_usec: i64,
    last_draws: i64,
    light_pool: Vec<LightSlot>, // freie RenderingServer-Lichter (Lichtart im Slot)
    lights_set: i64,            // im letzten advance() gesetzte Lichter
    lights_made: i64,           // je angelegte RenderingServer-Lichter
    last_culled: i64,           // G2: im letzten advance() ausgelassene Instanzen (außerhalb des Bildes)
    last_drawn: i64,            // ... gerechnete
    trail: Trail,               // G7: Lage-Geschichte der gerade gerechneten Instanz im Raum von jetzt
    prog: Option<DataTex>,      // G1: Programm-Textur
    emit: Option<DataTex>,      // G2: Emitter-Tabelle
    prog_dirty: bool,
    pbatches: Vec<PBatch>,      // G3: je Partikel-Material ein MultiMesh
    pb_by_material: HashMap<i64, usize>,
    pwarm_pending: Vec<(usize, Transform3D)>,
    quad_rid: Option<Rid>,      // Viereck der MultiMeshes
    trail_data: Vec<[f32; 4]>,  // Lage-Geschichten dieses Bilds (hinter den Emitter-Zeilen)
    ltn_paths: gpu::PathCache,  // G5: Punkte der Blitze bis zum nächsten Neubau
    last_pslots: i64,           // im letzten Bild gezeichnete GPU-Partikel-Plätze
    frame: u64,                 // Zähler der advance()-Aufrufe
    max_level: u8,              // tiefste Ebene einer Kind-Instanz bisher
    /// Bus der Klang-Spieler (S3a); im Client legt audio.gd Spieler auf "Master" auf den Effekte-Bus
    #[var]
    #[init(val = StringName::from("Master"))]
    sound_bus: StringName,
    p3_pool: Vec<Gd<AudioStreamPlayer3D>>, // freie Klang-Spieler (Kinder des Managers)
    p2_pool: Vec<Gd<AudioStreamPlayer>>,
    players_made: i64,
    sounds_started: i64,
    models_made: i64,
    #[init(val = Rng(0x9e37_79b9_7f4a_7c15))]
    rng: Rng,
}

#[godot_api]
impl INode3D for FwGfxManager {
    fn ready(&mut self) {
        self.base_mut().set_process_priority(PROCESS_PRIORITY);
    }

    fn process(&mut self, delta: f64) {
        self.advance(delta);
    }

    fn exit_tree(&mut self) {
        self.release();
    }
}

#[godot_api]
impl FwGfxManager {
    /// Paket übersetzter GFX dazunehmen (Vorlagen werden erst beim ersten Gebrauch gelesen)
    #[func]
    fn add_pack(&mut self, pack: Gd<FwGfxPack>) {
        self.packs.push(pack);
    }

    /// GFX in einem der Pakete?
    #[func]
    fn has(&self, path: GString) -> bool {
        let p = path.to_string();
        self.packs.iter().any(|k| k.bind().pack.as_ref().map(|x| x.find(&p).is_some()).unwrap_or(false))
    }

    /// Vorlage hat ihre Materialien (fw_gfx.gd prepare)
    #[func]
    fn is_prepared(&mut self, path: GString) -> bool {
        self.template(&path.to_string()).map(|t| self.templates[t].materials.is_some()).unwrap_or(false)
    }

    /// Je Element, was die Anbindung für das Material braucht (wie FwGfxPlayer.element_info); leer = nicht im Paket
    #[func]
    fn element_infos(&mut self, path: GString) -> VarArray {
        let mut out = VarArray::new();
        if let Some(t) = self.template(&path.to_string()) {
            let p = &self.templates[t].prog;
            for i in 0..p.decals.len() + p.particles.len() + p.rings.len() + p.ribbons.len() + p.grids.len() + p.lightnings.len() {
                out.push(&element_info(p, i).to_variant());
            }
        }
        out
    }

    /// Materialien je Element setzen (gelten für alle Instanzen der Vorlage, auch schon gezeichnete Netze)
    #[func]
    fn set_materials(&mut self, path: GString, materials: VarArray) -> bool {
        let Some(t) = self.template(&path.to_string()) else {
            return false;
        };
        let mats: Vec<Option<Gd<Material>>> = materials.iter_shared().map(|v| v.try_to::<Gd<Material>>().ok()).collect();
        // laufende Instanzen ziehen mit in die neuen Bündel
        let live = self.templates[t].in_use;
        self.add_demand(t, live, false);
        let tpl = &mut self.templates[t];
        tpl.materials = Some(mats);
        tpl.elem_batch.clear();
        tpl.batch_quads.clear();
        tpl.rest_quads.clear();
        if live > 0 && self.ensure_batches(t) {
            self.add_demand(t, live, true);
        }
        self.redo_copies(t);
        true
    }

    /// Platz in den Bündeln für count weitere Instanzen der Vorlage (zu den laufenden) -> Anzahl neu angelegter Netze
    #[func]
    fn reserve(&mut self, path: GString, count: i32) -> i32 {
        let Some(t) = self.template(&path.to_string()) else {
            return 0;
        };
        for n in 0..self.templates[t].dummy_elems.len() {
            self.copies_of(t, n); // Tabellen der Kopien jetzt statt beim ersten Zaubern
        }
        if !self.ensure_batches(t) {
            return 0;
        }
        let mut made = 0;
        for k in 0..self.templates[t].batch_quads.len() {
            let (b, q) = self.templates[t].batch_quads[k];
            let want = self.batches[b].demand + q * count.max(0) as usize;
            if self.batches[b].grow(want) {
                self.created += 1;
                made += 1;
            }
        }
        made
    }

    /// DedaultScale der Datei (die Größe rechnet der Aufrufer in die Lage, wie bei den Knoten-GFX)
    #[func]
    fn default_scale(&mut self, path: GString) -> f64 {
        self.template(&path.to_string()).map(|t| self.templates[t].prog.default_scale as f64).unwrap_or(1.0)
    }

    /// Ende beim Einmal-Abspielen in GFX-ms (vor dem Tempo), INF = endlos
    #[func]
    fn end_ms(&mut self, path: GString) -> f64 {
        self.template(&path.to_string()).map(|t| self.templates[t].end_ms as f64).unwrap_or(0.0)
    }

    /// PlaySpeed der Datei
    #[func]
    fn file_speed(&mut self, path: GString) -> f64 {
        self.template(&path.to_string()).map(|t| self.templates[t].prog.play_speed as f64).unwrap_or(1.0)
    }

    /// Länge eines Durchlaufs in ms bei Tempo 1 (GlobalLoopTime / PlaySpeed der Datei, wie gfx_data_node.gd player_length_ms)
    #[func]
    fn loop_length_ms(&mut self, path: GString) -> f64 {
        let Some(t) = self.template(&path.to_string()) else {
            return 0.0;
        };
        let p = &self.templates[t].prog;
        let lp = if p.global_loop > 0.0 { p.global_loop as f64 } else { 3000.0 };
        let speed = (p.play_speed as f64).abs();
        if speed > 0.000001 { lp / speed } else { lp }
    }

    /// GFX an einem festen Ort der Welt abspielen -> Griff, -1 = nicht im Paket / keine Welt
    #[func]
    fn play(&mut self, path: GString, xform: Transform3D) -> i64 {
        self.start(&path.to_string(), Bind::World, xform)
    }

    /// GFX an einem Knoten (folgt ihm; Lage local relativ zu ihm)
    #[func]
    fn play_on_node(&mut self, path: GString, node: Gd<Node3D>, local: Transform3D) -> i64 {
        let world = if node.is_inside_tree() { node.get_global_transform() * local } else { local };
        self.start(&path.to_string(), Bind::Node(node, local), world)
    }

    /// GFX an einem Knochen (wie BoneAttachment3D; Lage local relativ zum Knochen)
    #[func]
    fn play_on_bone(&mut self, path: GString, skeleton: Gd<Skeleton3D>, bone: i32, local: Transform3D) -> i64 {
        let world = bone_world(&skeleton, bone).map(|b| b * local).unwrap_or(local);
        self.start(&path.to_string(), Bind::Bone(skeleton, bone, local), world)
    }

    /// SetPlaySpeed (zusätzlich zu PlaySpeed der Datei)
    #[func]
    fn set_speed(&mut self, h: i64, speed: f64) {
        if let Some(i) = self.slot(h) {
            self.insts[i].speed = speed;
        }
    }

    /// SetAlpha (zusätzlich zu DefaultAlpha der Datei)
    #[func]
    fn set_alpha(&mut self, h: i64, alpha: f64) {
        if let Some(i) = self.slot(h) {
            self.insts[i].alpha = alpha;
        }
    }

    /// Einmal abspielen: fertig, wenn alle Elemente fertig sind (dann frei)
    #[func]
    fn set_once(&mut self, h: i64, once: bool) {
        if let Some(i) = self.slot(h) {
            self.insts[i].once = once;
        }
    }

    /// Endpunkt eines geraden Blitzes 150 der Instanz vom Spiel (A3DGFXEx::SetParam ID_PARAM_LTN_POS1 / 2, S3k): Name des
    /// Elements als String.hash(), which 0 = Anfang, 1 = Ende, Ort in der Welt; wirkt an Blitzen mit Pos1Enable / Pos2Enable
    #[func]
    fn set_lightning_end(&mut self, h: i64, name_hash: i64, which: i64, pos: Vector3) {
        if let Some(i) = self.slot(h) {
            let key = (name_hash as u32, (which != 0) as u8);
            let ends = &mut self.insts[i].ltn_ends;
            match ends.iter_mut().find(|e| (e.0, e.1) == key) {
                Some(e) => e.2 = pos,
                None => ends.push((key.0, key.1, pos)),
            }
        }
    }

    /// Nach seconds Sekunden ausblenden (fade_ms; 0 = sofort weg); seconds < 0 = ohne Grenze
    #[func]
    fn set_life(&mut self, h: i64, seconds: f64, fade_ms: f64) {
        if let Some(i) = self.slot(h) {
            self.insts[i].life = seconds;
            self.insts[i].life_fade = fade_ms;
        }
    }

    /// Fester Ort in der Welt (löst eine Bindung), z.B. je Bild für ein Geschoss
    #[func]
    fn place(&mut self, h: i64, xform: Transform3D) {
        if let Some(i) = self.slot(h) {
            self.insts[i].bind = Bind::World;
            self.insts[i].world = xform;
        }
    }

    /// Lage in der Welt beim letzten Rechnen
    #[func]
    fn placement(&self, h: i64) -> Transform3D {
        self.slot(h).map(|i| self.insts[i].world).unwrap_or(Transform3D::IDENTITY)
    }

    /// GFX-Zeit in ms (mit PlaySpeed der Datei)
    #[func]
    fn set_time(&mut self, h: i64, ms: f64) {
        if let Some(i) = self.slot(h) {
            self.insts[i].time_ms = ms;
        }
    }

    #[func]
    fn get_time(&self, h: i64) -> f64 {
        self.slot(h).map(|i| self.insts[i].time_ms).unwrap_or(-1.0)
    }

    /// Ausblenden über ms (QueueFadeOutGfx): die Bindung endet, die GFX bleibt stehen und läuft weiter; ms = 0 sofort weg,
    /// ms < 0 mit der Ausblendzeit aus set_life
    #[func]
    fn fade_out(&mut self, h: i64, ms: f64) {
        let Some(i) = self.slot(h) else {
            return;
        };
        let ms = if ms < 0.0 { self.insts[i].life_fade } else { ms };
        if ms <= 0.0 {
            self.stop_slot(i);
            return;
        }
        let inst = &mut self.insts[i];
        if inst.fading.is_none() {
            inst.bind = Bind::World;
            inst.life = -1.0;
            inst.fading = Some((ms, ms));
        }
    }

    /// Blendet die Instanz gerade aus?
    #[func]
    fn is_fading(&self, h: i64) -> bool {
        self.slot(h).map(|i| self.insts[i].fading.is_some()).unwrap_or(false)
    }

    /// Sofort beenden (Netz zurück in den Vorrat)
    #[func]
    fn stop(&mut self, h: i64) {
        if let Some(i) = self.slot(h) {
            self.stop_slot(i);
        }
    }

    /// Läuft die Instanz noch?
    #[func]
    fn alive(&self, h: i64) -> bool {
        self.slot(h).is_some()
    }

    /// Beim letzten Rechnen gezeichnet? (false: beendet oder der gebundene Knoten ist unsichtbar)
    #[func]
    fn is_shown(&self, h: i64) -> bool {
        self.slot(h).map(|i| self.insts[i].shown).unwrap_or(false)
    }

    /// Alle Instanzen um delta s weiter und zeichnen (process macht das je Bild; Tests rufen es selbst)
    #[func]
    fn advance(&mut self, delta: f64) {
        let t0 = std::time::Instant::now();
        let cam = self.camera_position();
        let pcam = Cam::from(self.camera_transform());
        let mut rs = RenderingServer::singleton();
        let frustum = self.frustum();
        let mut lights_set = 0;
        let mut culled = 0;
        let mut drawn = 0;
        for b in self.batches.iter_mut() {
            b.begin();
        }
        for b in self.pbatches.iter_mut() {
            b.begin();
        }
        self.trail_data.clear();
        self.frame += 1;
        let frame = self.frame;
        let mut ended: Vec<usize> = Vec::new();
        // Ebene für Ebene: erst die obersten Instanzen, dann die Unter-GFX ihrer Container (Zustand aus diesem Bild)
        for level in 0..=self.max_level {
            // A: Zustand der obersten Instanzen (Zeit, Lebensdauer, Ausblenden, Ende, Bindung), dann die Kinder setzen
            let c_state = self.cost.start();
            for i in 0..self.insts.len() {
                if !self.insts[i].live || self.insts[i].level != level {
                    continue;
                }
                let t_before = self.insts[i].time_ms;
                if level == 0 && !self.step_top(i, delta, cam) {
                    ended.push(i);
                    continue;
                }
                if level == 0 && self.insts[i].shake.is_some() {
                    self.tick_shake(i, self.insts[i].time_ms - t_before);
                }
                let inst = &mut self.insts[i];
                let step = self.templates[inst.tpl].trail_step_ms;
                if step > 0.0 {
                    if inst.idle {
                        inst.hist.clear(); // Container läuft nicht: Band beginnt beim Start neu (m_bFirstSeg)
                    } else {
                        record(&mut inst.hist, inst.time_ms, inst.world, step);
                    }
                }
                if !self.insts[i].kids.is_empty() {
                    self.drive_kids(i);
                }
                if !self.insts[i].dkids.is_empty() {
                    let c = self.cost.start();
                    let n = self.drive_dummies(i, &frustum);
                    self.cost.stop(c, COST_DUMMY, n);
                }
            }
            for i in ended.drain(..) {
                self.finished += 1;
                self.stop_slot(i);
            }
            self.cost.stop(c_state, COST_STATE, 1);
            // B: rechnen und zeichnen
            for i in 0..self.insts.len() {
                let inst = &mut self.insts[i];
                if !inst.live || inst.level != level {
                    continue;
                }
                let tpl = &self.templates[inst.tpl];
                if !inst.lights.is_empty() {
                    let global_loop = if inst.once { NO_LOOP_MS } else { tpl.prog.global_loop } as f64;
                    lights_set += update_lights(tpl, &mut inst.lights, inst.shown, inst.time_ms, global_loop,
                        &inst.world, &frustum, &mut rs);
                }
                if !inst.shown {
                    continue;
                }
                // G2: außerhalb des Bildes nicht rechnen (Kugel um den Ursprung mit der gelernten Reichweite der Vorlage)
                let scale = max_scale(&inst.world);
                if !frustum.is_empty() && tpl.radius > 0.0 && tpl.learned_ms >= tpl.learn_need {
                    let r = tpl.radius * CULL_GROW * scale + CULL_MARGIN;
                    let c = inst.world.origin;
                    if frustum.iter().any(|p| p.distance_to(c) > r) {
                        inst.check_in -= delta;
                        if inst.check_in > 0.0 {
                            culled += 1;
                            continue;
                        }
                        inst.check_in = CULL_REFRESH;
                    }
                }
                drawn += 1;
                let trail = if tpl.trail_step_ms > 0.0 {
                    relative_trail(&inst.hist, inst.time_ms, &inst.world, &mut self.trail);
                    Some(&self.trail)
                } else {
                    None
                };
                let mut ext = fill(tpl, &mut self.batches, &mut self.cost, &mut self.quad, inst.time_ms, inst.once, inst.eff_alpha,
                    inst.eff_fading, inst.world, cam, &pcam, scale, trail, inst.tint, &inst.ltn_ends, inst.copy);
                if !tpl.ring_pbatch.is_empty() && !inst.copy {
                    let c = self.cost.start();
                    ext = ext.max(ring_rows(tpl, &mut self.pbatches, inst.time_ms, inst.once, inst.eff_alpha, inst.eff_fading,
                        &inst.world, inst.tint, scale));
                    self.cost.stop(c, COST_RING, tpl.ring_pbatch.len());
                }
                if !tpl.grid_pbatch.is_empty() && !inst.copy {
                    let c = self.cost.start();
                    ext = ext.max(grid_rows(tpl, &mut self.pbatches, inst.time_ms, inst.once, inst.eff_alpha, inst.eff_fading,
                        &inst.world, cam, &pcam, scale));
                    self.cost.stop(c, COST_GRID, tpl.grid_pbatch.len());
                }
                if !tpl.ltn_pbatch.is_empty() {
                    let c = self.cost.start();
                    ext = ext.max(ltn_rows(tpl, inst.tpl, &mut self.pbatches, &mut self.trail_data, &mut self.ltn_paths, inst.time_ms,
                        inst.once, inst.eff_alpha, inst.eff_fading, &inst.world, cam, scale, &inst.ltn_ends));
                    self.cost.stop(c, COST_OTHER, tpl.ltn_pbatch.len());
                }
                let mut trail_at = None; // Platz der Lage-Geschichte dieser Instanz in der Emitter-Tabelle
                if !tpl.ribbon_pbatch.is_empty() {
                    let c = self.cost.start();
                    ext = ext.max(ribbon_rows(tpl, &mut self.pbatches, &mut self.trail_data, &mut trail_at, inst.time_ms, inst.once,
                        inst.eff_alpha, inst.eff_fading, &inst.world, trail, scale));
                    self.cost.stop(c, COST_RIBBON, tpl.ribbon_pbatch.len());
                }
                if tpl.gpu && !tpl.prog.particles.is_empty() {
                    // G3: Reichweite der Partikel lernen (nur bis die Vorlage gelernt ist, je Bild an einer Instanz der
                    // Vorlage), dann je Emitter eine Zeile
                    let c = self.cost.start();
                    let learn = tpl.learned_ms < tpl.learn_need && tpl.reach_frame != frame;
                    if learn {
                        ext = ext.max(particle_reach(tpl, inst.time_ms, inst.once, &inst.world, scale, trail));
                    }
                    let reach = (tpl.radius.max(ext).max(1.0) * CULL_GROW) * scale + CULL_MARGIN;
                    emit_rows(tpl, &mut self.pbatches, &mut self.trail_data, &mut trail_at, inst.time_ms, inst.once, inst.eff_alpha,
                        inst.eff_fading, &inst.world, trail, reach);
                    if !tpl.ribbon_pbatch.is_empty() {
                        trail_rows(tpl, &mut self.pbatches, &mut self.trail_data, &mut trail_at, inst.time_ms, inst.once, inst.eff_alpha,
                            inst.eff_fading, &inst.world, trail, scale, reach);
                    }
                    self.cost.stop(c, COST_PARTICLE, tpl.prog.particles.len());
                }
                let (t, now) = (inst.tpl, inst.time_ms);
                let tm = &mut self.templates[t];
                if tm.gpu && tm.learned_ms < tm.learn_need {
                    if tm.reach_frame == frame {
                        continue; // nicht die lernende Instanz dieses Bilds: zählt nicht als ohne Auslassung gerechnet
                    }
                    tm.reach_frame = frame;
                }
                tm.radius = tm.radius.max(ext);
                tm.learned_ms = tm.learned_ms.max(now); // bis hier lief eine Instanz ohne Auslassung (vorher nie ausgelassen)
            }
        }
        let c = self.cost.start();
        self.last_copies = self.flush_copies();
        self.cost.stop(c, COST_DUMMY, 0);
        // S3a: Klänge aller lebenden Instanzen (auch ausgelassener / unsichtbarer, Zeit und Lage aus diesem Bild)
        let listener = self.listener_position();
        let c_av = self.cost.start();
        for i in 0..self.insts.len() {
            if self.insts[i].live && !self.insts[i].sounds.is_empty() {
                self.tick_sounds(i, listener);
            }
        }
        // S3d: Modelle aller lebenden Instanzen (Lage, Farbe, Aktion aus diesem Bild)
        for i in 0..self.insts.len() {
            if self.insts[i].live && !self.insts[i].models.is_empty() {
                self.tick_models(i, cam, &frustum);
            }
        }
        let mut models = 0;
        for set in self.templates.iter_mut().flat_map(|t| t.model_sets.iter_mut().flatten()) {
            models += set.append(&mut self.trail_data) as i64;
        }
        for mut set in std::mem::take(&mut self.warm_old) {
            set.free();
        }
        for (set, xf) in self.warm_sets.iter_mut() {
            for color in [[1.0, 1.0, 1.0, 0.5], [1.0; 4]].iter().take(set.layers.len()) { // beide Ebenen (voll, ausblendend)
                set.push(xf, *color, 0.0, 0.0, cam, &[]);
            }
            models += set.append(&mut self.trail_data) as i64;
        }
        self.last_models = models;
        self.cost.stop(c_av, COST_AV, 1);
        if !self.warm_pending.is_empty() {
            let mut q = Quad::default();
            q.visible = true;
            q.corners = 4;
            q.pos[0] = [-0.05, -0.05, 0.0];
            q.pos[1] = [0.05, -0.05, 0.0];
            q.pos[2] = [0.05, 0.05, 0.0];
            q.pos[3] = [-0.05, 0.05, 0.0];
            for (b, xf) in std::mem::take(&mut self.warm_pending) {
                self.batches[b].push(&q, &xf);
            }
        }
        let mut draws = 0;
        let c = self.cost.start();
        for b in self.batches.iter_mut() {
            draws += b.flush(&mut rs);
        }
        self.cost.stop(c, COST_FLUSH, draws as usize);
        let c = self.cost.start();
        let gpu_draws = self.flush_gpu(&mut rs);
        self.cost.stop(c, COST_FLUSH_GPU, gpu_draws as usize);
        draws += gpu_draws;
        self.cost.frames += self.cost.on as i64;
        self.last_draws = draws;
        self.lights_set = lights_set;
        self.last_culled = culled;
        self.last_drawn = drawn;
        self.last_usec = t0.elapsed().as_micros() as i64;
    }

    /// Feste Shader-Menge vorwärmen (C3, Ladebildschirm): je Material (fw_gfx.gd warm_materials, eins je Shader-Variante)
    /// beim nächsten advance() ein kleines Viereck an xform - über ein eigenes Bündel, also mit demselben Netz-Aufbau und
    /// Shader wie jede native GFX: die Grafikkarte übersetzt ihre Pipelines dann jetzt statt beim ersten Zaubern -> Anzahl
    #[func]
    fn warm(&mut self, materials: VarArray, xform: Transform3D) -> i32 {
        let Some(scenario) = self.scenario() else {
            return 0;
        };
        let mut n = 0;
        for v in materials.iter_shared() {
            let Ok(m) = v.try_to::<Gd<Material>>() else {
                continue;
            };
            let b = self.batch_of(&m, scenario);
            self.warm_pending.push((b, xform));
            n += 1;
        }
        n
    }

    /// GPU-Partikel vorwärmen (G3, Ladebildschirm): je Material (fw_gfx.gd warm_particle_materials) beim nächsten advance()
    /// ein Platz ohne lebendes Partikel - die Grafikkarte übersetzt die Pipeline, gezeichnet wird nichts -> Anzahl
    #[func]
    fn warm_particles(&mut self, materials: VarArray, xform: Transform3D) -> i32 {
        let Some(scenario) = self.scenario() else {
            return 0;
        };
        let mut n = 0;
        for v in materials.iter_shared() {
            let Ok(m) = v.try_to::<Gd<Material>>() else {
                continue;
            };
            let b = self.pbatch_of(&m, scenario);
            self.pwarm_pending.push((b, xform));
            n += 1;
        }
        n
    }

    /// Modell-Shader vorwärmen (G5, Ladebildschirm): list wie set_model_meshes (fw_gfx_mesh.gd warm_models), jedes beim nächsten
    /// advance() einmal an xform gezeichnet, danach frei -> Anzahl
    #[func]
    fn warm_models(&mut self, list: VarArray, xform: Transform3D) -> i32 {
        if self.scenario().is_none() {
            return 0;
        }
        let mut n = 0;
        for d in list.iter_shared().filter_map(|v| v.try_to::<VarDictionary>().ok()) {
            if let Some(set) = model_set(&d, -1, Vec::new) {
                self.warm_sets.push((set, xform));
                n += 1;
            }
        }
        n
    }

    /// G3: [GPU-Bündel, im letzten Bild gezeichnete Partikel-Plätze, Texel der Programm-Textur]
    #[func]
    fn gpu_stats(&self) -> PackedInt64Array {
        PackedInt64Array::from(&[self.pbatches.len() as i64, self.last_pslots,
            self.prog.as_ref().map(|p| p.data.len() as i64).unwrap_or(0)])
    }

    /// Messung: Kosten je Art von Fläche mitzählen (beginnt bei 0)
    #[func]
    fn set_cost(&mut self, on: bool) {
        self.cost = Cost { on, ..Default::default() };
    }

    /// Seit set_cost: [Bilder, dann je Art (Decal, Ring, Band, Gitter, Partikel, übrige, Bündel schreiben, GPU-Bündel, Zustand,
    /// davon Kopien an Partikeln, Klänge und Modelle) ns, Zahl]
    #[func]
    fn cost(&self) -> PackedInt64Array {
        let mut v = vec![self.cost.frames];
        for k in 0..COST_N {
            v.push(self.cost.ns[k]);
            v.push(self.cost.n[k]);
        }
        PackedInt64Array::from(v.as_slice())
    }

    /// Alle Instanzen beenden (Netze bleiben im Vorrat)
    #[func]
    fn clear(&mut self) {
        for i in 0..self.insts.len() {
            if self.insts[i].live {
                self.stop_slot(i);
            }
        }
    }

    /// Alles freigeben: Instanzen, Netze und Vorlagen (Weltwechsel, Ende; exit_tree)
    #[func]
    fn release(&mut self) {
        self.clear();
        // Modell-Flächen zuerst: ihre Materialien zeigen auf die Datentextur der Emitter-Tabelle (emit), sonst fragt Godot unter Vulkan
        // beim Freigeben nach einer Textur, die es nicht mehr gibt ("uninitialized RID")
        for tm in self.templates.iter_mut() {
            for mut set in std::mem::take(&mut tm.model_sets).into_iter().flatten() {
                set.free();
            }
        }
        let mut rs = RenderingServer::singleton();
        for l in std::mem::take(&mut self.light_pool) {
            rs.free_rid(l.inst);
            rs.free_rid(l.light);
        }
        for b in self.batches.iter_mut() {
            b.free();
        }
        self.batches.clear();
        self.by_material.clear();
        self.warm_pending.clear();
        for b in self.pbatches.iter_mut() {
            b.free();
        }
        self.pbatches.clear();
        self.pb_by_material.clear();
        self.pwarm_pending.clear();
        for mut set in std::mem::take(&mut self.warm_sets).into_iter().map(|s| s.0).chain(std::mem::take(&mut self.warm_old)) {
            set.free();
        }
        if let Some(q) = self.quad_rid.take() {
            RenderingServer::singleton().free_rid(q);
        }
        if let Some(p) = self.prog.as_mut() {
            p.free();
        }
        self.prog = None;
        if let Some(p) = self.emit.as_mut() {
            p.free();
        }
        self.emit = None;
        for tm in self.templates.iter_mut() {
            for pool in std::mem::take(&mut tm.model_pool) {
                for mut n in pool {
                    if n.is_instance_valid() {
                        n.queue_free();
                    }
                }
            }
            for n in std::mem::take(&mut tm.model_protos).into_iter().flatten() {
                if n.is_instance_valid() && !n.is_inside_tree() {
                    n.free();
                }
            }
        }
        self.templates.clear();
        self.copy_sets.clear();
        self.ltn_paths.clear();
        self.by_hash.clear();
        self.insts.clear();
        self.free_slots.clear();
        self.max_level = 0;
    }

    /// Lichter (G8a) laufender Instanzen: [an (gezeigt), alle]
    #[func]
    fn light_count(&self) -> PackedInt64Array {
        let mut on = 0;
        let mut all = 0;
        for i in self.insts.iter().filter(|i| i.live) {
            for l in &i.lights {
                all += 1;
                on += (l.visible && l.state.on) as i64;
            }
        }
        PackedInt64Array::from(&[on, all])
    }

    /// Im letzten advance() gesetzte Lichter (Reichweite berührt das Bild, Zustand geändert) und je angelegte
    #[func]
    fn light_stats(&self) -> PackedInt64Array {
        PackedInt64Array::from(&[self.lights_set, self.lights_made, self.light_pool.len() as i64])
    }

    /// Zuletzt gesetzter Zustand eines Lichts der Instanz (Tests): {on, transform (Welt), color, energy}; leer = keins
    #[func]
    fn light_info(&self, h: i64, index: i32) -> VarDictionary {
        let mut d = VarDictionary::new();
        let Some(i) = self.slot(h) else {
            return d;
        };
        let inst = &self.insts[i];
        let Some(l) = inst.lights.get(index.max(0) as usize) else {
            return d;
        };
        let st = &l.state;
        d.set("on", st.on && l.visible);
        d.set("transform", inst.world * local_xform(st));
        d.set("color", Color::from_rgb(st.color[0] as f32, st.color[1] as f32, st.color[2] as f32));
        d.set("energy", st.energy);
        d.set("fresh", l.fresh);
        d
    }

    /// Licht-Zustand einer Vorlage zu einer Zeit ohne Instanz (Tests): {on, transform (Raum der GFX), color, energy}
    #[func]
    fn light_probe(&mut self, path: GString, index: i32, time_ms: f64) -> VarDictionary {
        let mut d = VarDictionary::new();
        let Some(t) = self.template(&path.to_string()) else {
            return d;
        };
        let prog = &self.templates[t].prog;
        let Some(l) = prog.lights.get(index.max(0) as usize) else {
            return d;
        };
        let st = kpeval::light_state(l, time_ms, prog.global_loop as f64);
        d.set("on", st.on);
        d.set("transform", local_xform(&st));
        d.set("color", Color::from_rgb(st.color[0] as f32, st.color[1] as f32, st.color[2] as f32));
        d.set("energy", st.energy);
        d
    }

    /// Mitten der Partikel-Vierecke einer Instanz in der Welt zu ihrer jetzigen Zeit, mit ihrer Lage-Geschichte (Tests, G7)
    #[func]
    fn instance_points(&mut self, h: i64) -> PackedVector3Array {
        let mut out = PackedVector3Array::new();
        let Some(i) = self.slot(h) else {
            return out;
        };
        let pcam = Cam::from(self.camera_transform());
        let inst = &self.insts[i];
        let tpl = &self.templates[inst.tpl];
        let has_trail = tpl.trail_step_ms > 0.0;
        if has_trail {
            relative_trail(&inst.hist, inst.time_ms, &inst.world, &mut self.trail);
        }
        let global_loop = if inst.once { NO_LOOP_MS } else { tpl.prog.global_loop };
        let mut q = Quad::default();
        for part in &tpl.prog.particles {
            peval::particle_quads(part, inst.time_ms as f32, global_loop, &inst.world, &pcam, 1.0,
                if has_trail { Some(&self.trail) } else { None }, &mut q, &mut |qd: &Quad| {
                    let mut c = [0.0f32; 3];
                    for k in 0..4 {
                        for a in 0..3 {
                            c[a] += qd.pos[k][a] * 0.25;
                        }
                    }
                    out.push(Vector3::new(c[0], c[1], c[2]));
                });
        }
        // Bänder 110: Ecken in der Welt (mit der Lage-Geschichte)
        let mut q = Quad::default();
        for rb in &tpl.prog.ribbons {
            crate::draw::own_ribbon_quads(rb, inst.time_ms as f32, global_loop, max_scale(&inst.world),
                &crate::grid::cam_axes(&inst.world, &pcam), 1.0, if has_trail { Some(&self.trail) } else { None }, &mut q, &mut |qd: &Quad| {
                    for k in 0..4 {
                        out.push(inst.world * Vector3::new(qd.pos[k][0], qd.pos[k][1], qd.pos[k][2]));
                    }
                });
        }
        out
    }

    /// Container: GfxPath der Unter-GFX je Container der Vorlage (fw_gfx.gd prepare bereitet sie mit vor)
    #[func]
    fn sub_paths(&mut self, path: GString) -> PackedStringArray {
        match self.template(&path.to_string()) {
            Some(t) => self.templates[t].prog.containers.iter().map(|c| GString::from(&c.path)).collect(),
            None => PackedStringArray::new(),
        }
    }

    /// Container: GFX-ms (vor dem Tempo der Datei), ab denen die Unter-GFX jedes Containers einschlägt -
    /// StartTime des Containers + first_ms der Unter-GFX, parallel zu sub_paths; -1 = Dummy oder Unter-GFX fehlt.
    /// attack_fx.gd legt damit die Schadenszahlen auf die Einschläge (Naturwut: beide Blitze sind Unter-GFX der Wolke)
    #[func]
    fn sub_starts(&mut self, path: GString) -> PackedFloat64Array {
        let Some(t) = self.template(&path.to_string()) else {
            return PackedFloat64Array::new();
        };
        let subs: Vec<(String, f32, f32, bool)> = self.templates[t].prog.containers.iter()
            .map(|c| (c.path.clone(), c.start, c.play_speed, c.cflags & CO_DUMMY != 0)).collect();
        subs.into_iter().map(|(sub, start, speed, dummy)| {
            if dummy {
                return -1.0;
            }
            match self.template(&sub) {
                Some(k) => {
                    let p = &self.templates[k].prog;
                    start as f64 + first_ms(p) as f64 / ((speed * p.play_speed) as f64).abs().max(0.01)
                }
                None => -1.0,
            }
        }).collect()
    }

    /// GFX-Player (K2): Teile einer GFX in diesem Manager ausblenden - parts = Paare (Art, Platz) aus FwGfxRuntime.element_map
    /// (elmap.rs), leer = alles zeigen. Gilt sofort für alle Instanzen dieser GFX, auch als Unter-GFX; die Zeit läuft weiter
    #[func]
    fn set_hidden(&mut self, path: GString, parts: PackedInt32Array) {
        let Some(t) = self.template(&path.to_string()) else {
            return;
        };
        let mut h = Hidden(Default::default());
        for pair in parts.as_slice().chunks_exact(2) {
            let (kind, j) = (pair[0] as usize, pair[1] as usize);
            if let Some(list) = h.0.get_mut(kind).filter(|_| pair[1] >= 0) {
                if list.len() <= j {
                    list.resize(j + 1, false);
                }
                list[j] = true;
            }
        }
        self.templates[t].hidden = if parts.is_empty() { None } else { Some(Box::new(h)) };
        for tm in self.templates.iter_mut() {
            tm.learned_ms = 0.0; // was ausgeblendet war, hat die Reichweite nicht gelernt
            tm.dummy_learned_ms = 0.0;
        }
    }

    /// GFX-Player (K2): so viele ms (Zeit dieser GFX, vor dem Tempo) muss die Vorschau vor einer Stelle nachrechnen, damit Bänder
    /// und Partikel, die in der Welt zurückbleiben, dort stimmen: nötig, wo sich etwas bewegt - Unter-GFX in Containern, die GFX
    /// selbst nur mit moving. 0 = das Bild hängt allein an der Zeit
    #[func]
    fn memory_ms(&mut self, path: GString, moving: bool) -> f64 {
        self.template(&path.to_string()).map(|t| self.memory_of(t, moving, 0)).unwrap_or(0.0)
    }

    /// Container: Griffe der Kind-Instanzen je Container (-1 = keine: Unter-GFX fehlt, zu tief oder Kreis) - für Tests
    /// (placement, get_time, is_shown, gfx_alpha, kids); setzen hat keinen Sinn, die Eltern-Instanz überschreibt alles
    #[func]
    fn kids(&self, h: i64) -> PackedInt64Array {
        let mut out = PackedInt64Array::new();
        if let Some(i) = self.slot(h) {
            for &k in &self.insts[i].kids {
                out.push(if k == NO_KID { NONE } else { ((self.insts[k].gen as i64) << 32) | k as i64 });
            }
        }
        out
    }

    /// Unter-GFX, die diese GFX als Kopien an ihren Partikeln zeigt (DummyEle; fw_gfx.gd prepare: Materialien ihrer Decals)
    #[func]
    fn copy_subs(&mut self, path: GString) -> PackedStringArray {
        let mut out = PackedStringArray::new();
        if let Some(t) = self.template(&path.to_string()).filter(|_| self.gpu_copies && self.gpu_particles) {
            let tpl = &self.templates[t];
            for (_, cj) in &tpl.dummy_elems {
                out.push(&GString::from(&tpl.prog.containers[*cj].path));
            }
        }
        out
    }

    /// Decals einer GFX, wie sie als Kopien an Partikeln gezeichnet werden (wie element_infos, im Partikel-Shader); leer = keine
    /// oder schon gesetzt
    #[func]
    fn copy_infos(&mut self, path: GString) -> VarArray {
        let mut out = VarArray::new();
        if let Some(t) = self.template(&path.to_string()) {
            let tpl = &self.templates[t];
            if tpl.copy_mats.is_empty() {
                for i in 0..tpl.prog.decals.len() {
                    let mut d = element_info(&tpl.prog, i);
                    d.set("gpu", true);
                    out.push(&d.to_variant());
                }
            }
        }
        out
    }

    /// Materialien zu copy_infos
    #[func]
    fn set_copy_materials(&mut self, path: GString, materials: VarArray) {
        if let Some(t) = self.template(&path.to_string()) {
            self.templates[t].copy_mats = materials.iter_shared().map(|v| v.try_to::<Gd<Material>>().ok()).collect();
            self.redo_copies(t);
        }
    }

    /// Kopien an Partikeln im Shader (G5): [im letzten advance() gezeichnet, Unter-GFX mit Tabellen, davon ohne Kind-Instanzen]
    #[func]
    fn copy_stats(&self) -> PackedInt64Array {
        PackedInt64Array::from(&[self.last_copies, self.copy_sets.len() as i64, self.copy_sets.iter().filter(|c| c.alone).count() as i64])
    }

    /// DummyEle: Griffe der Kind-Instanzen je Pool-Platz des n-ten Partikel-Elements mit Dummy (Tests)
    #[func]
    fn dummy_kids(&self, h: i64, n: i32) -> PackedInt64Array {
        let mut out = PackedInt64Array::new();
        if let Some(i) = self.slot(h) {
            if let Some(slots) = self.insts[i].dkids.get(n.max(0) as usize) {
                for &k in slots {
                    out.push(((self.insts[k].gen as i64) << 32) | k as i64);
                }
            }
        }
        out
    }

    /// G2: gelernte Reichweite der Vorlage einer Instanz (Raum der GFX; 0 = noch nichts gesehen) - für Tests
    #[func]
    fn instance_reach(&self, h: i64) -> f64 {
        self.slot(h).map(|i| self.templates[self.insts[i].tpl].radius as f64).unwrap_or(0.0)
    }

    /// Alpha der Elemente beim letzten Rechnen (oberste Instanz: Alpha * Ausblenden * DefaultAlpha; Kind: Keypoint-Alpha des
    /// Containers * Alpha darüber)
    #[func]
    fn gfx_alpha(&self, h: i64) -> f64 {
        self.slot(h).map(|i| self.insts[i].eff_alpha).unwrap_or(0.0)
    }

    /// Proben der Lage-Geschichte einer Instanz (G7; 0 = ohne ungebundene Partikel)
    #[func]
    fn trail_samples(&self, h: i64) -> i64 {
        self.slot(h).map(|i| self.insts[i].hist.len() as i64).unwrap_or(0)
    }

    /// G2: im letzten advance() außerhalb des Bildes ausgelassene und gerechnete Instanzen
    #[func]
    fn cull_stats(&self) -> PackedInt64Array {
        PackedInt64Array::from(&[self.last_culled, self.last_drawn])
    }

    /// G2: gelernte Reichweite einer Vorlage (Raum der GFX) und ob schon ausgelassen werden darf
    #[func]
    fn template_reach(&mut self, path: GString) -> VarDictionary {
        let mut d = VarDictionary::new();
        if let Some(t) = self.template(&path.to_string()) {
            let tp = &self.templates[t];
            d.set("radius", tp.radius);
            d.set("learned", tp.learned_ms >= tp.learn_need);
        }
        d
    }

    /// Laufende Instanzen
    #[func]
    fn live_count(&self) -> i64 {
        self.insts.iter().filter(|i| i.live).count() as i64
    }

    /// Bisher angelegte Netze der Bündel (neu oder vergrößert; Test: Abspielen im Rahmen des Vorrats legt keine an)
    #[func]
    fn meshes_created(&self) -> i64 {
        self.created
    }

    /// Platz in allen Bündeln (Vierecke)
    #[func]
    fn pooled_count(&self) -> i64 {
        self.batches.iter().map(|b| b.cap as i64).sum()
    }

    /// Bündel (je Material eins)
    #[func]
    fn batch_count(&self) -> i64 {
        self.batches.len() as i64
    }

    /// Im letzten advance() gezeichnete Bündel (= Zeichenaufrufe der nativen GFX)
    #[func]
    fn last_draw_count(&self) -> i64 {
        self.last_draws
    }

    /// Von selbst beendete Instanzen (einmal abgespielt, Lebensdauer / Ausblenden um, Knoten weg)
    #[func]
    fn finished_count(&self) -> i64 {
        self.finished
    }

    #[func]
    fn template_count(&self) -> i64 {
        self.templates.len() as i64
    }

    /// Dauer des letzten advance() in µs
    /// Klang-Elemente einer Vorlage (S3a): je Element die Dateien (relativ zu sfx\\); leer = keine / nicht im Paket
    #[func]
    fn sound_paths(&mut self, path: GString) -> VarArray {
        let mut out = VarArray::new();
        if let Some(t) = self.template(&path.to_string()) {
            for so in &self.templates[t].prog.sounds {
                let mut a = PackedStringArray::new();
                for p in &so.paths {
                    a.push(&GString::from(p));
                }
                out.push(&a.to_variant());
            }
        }
        out
    }

    /// Klang-Element -> IsLoop (die Anbindung stellt die Dateien darauf ein)
    #[func]
    fn sound_loops(&mut self, path: GString) -> PackedInt32Array {
        let mut out = PackedInt32Array::new();
        if let Some(t) = self.template(&path.to_string()) {
            for so in &self.templates[t].prog.sounds {
                out.push(so.has(crate::program::SO_LOOP) as i32);
            }
        }
        out
    }

    /// Dateien je Klang-Element setzen (Array je Element mit AudioStream; fehlende Dateien weglassen)
    #[func]
    fn set_sounds(&mut self, path: GString, streams: VarArray) -> bool {
        let Some(t) = self.template(&path.to_string()) else {
            return false;
        };
        let list: Vec<Vec<Gd<AudioStream>>> = streams.iter_shared().map(|v| {
            v.try_to::<VarArray>().map(|a| a.iter_shared().filter_map(|x| x.try_to::<Gd<AudioStream>>().ok()).collect())
                .unwrap_or_default()
        }).collect();
        self.templates[t].sound_streams = list;
        true
    }

    /// Modell-Elemente (S3d) je Element, was die Anbindung für den Halter braucht (fw_gfx.gd _set_models): path, act, loops,
    /// add, src_one, z_test, alpha_cmp, write_z, fade, index, layer
    #[func]
    fn model_infos(&mut self, path: GString) -> VarArray {
        let mut out = VarArray::new();
        if let Some(t) = self.template(&path.to_string()) {
            let prog = &self.templates[t].prog;
            for (j, m) in prog.models.iter().enumerate() {
                let mut d = VarDictionary::new();
                crate::player::put_shader(&mut d, prog, crate::program::BL_MODEL, j); // S3f Teil 2: .sdr am Modell
                d.set("path", &GString::from(&m.path));
                d.set("act", &GString::from(&m.act));
                d.set("ecm", m.mo(crate::program::MO_ECM)); // ECModel 230: path = ECMPath
                d.set("loops", m.loops as i64);
                d.set("add", m.has(crate::program::EL_BLEND_ADD));
                d.set("src_one", m.has(crate::program::EL_SRC_ONE));
                d.set("z_test", !m.has(crate::program::EL_NO_ZTEST));
                d.set("alpha_cmp", m.mo(crate::program::MO_ALPHA_CMP));
                d.set("write_z", m.mo(crate::program::MO_WRITE_Z));
                d.set("fade", m.mo(crate::program::MO_FADE));
                d.set("index", m.index as i64);
                d.set("layer", m.layer as i64);
                d.set("mirror", m.keypoints.first().map(|k| k.scale < 0.0).unwrap_or(false)); // negativer Maßstab: gespiegelt
                out.push(&d.to_variant());
            }
        }
        out
    }

    /// Halter je Modell-Element setzen (Node3D außerhalb des Baums mit fw_gfx_model.gd, null = kein Modell); Kopien je Instanz
    #[func]
    fn set_models(&mut self, path: GString, protos: VarArray) -> bool {
        let Some(t) = self.template(&path.to_string()) else {
            return false;
        };
        let list: Vec<Option<Gd<Node3D>>> = protos.iter_shared().map(|v| v.try_to::<Gd<Node3D>>().ok()).collect();
        let n = list.len();
        for old in std::mem::replace(&mut self.templates[t].model_protos, list).into_iter().flatten() {
            if old.is_instance_valid() && !old.is_inside_tree() {
                old.free();
            }
        }
        self.templates[t].model_pool = (0..n).map(|_| Vec::new()).collect();
        true
    }

    /// Modelle auf der Grafikkarte (G5): je Modell-Element null oder {layers: [[[Fläche, Material, Schatten], ...], ...], times (Zeit
    /// in s je Zeile der Aktion), length (s), bounds (je Zeile Mitte und Radius der Kugel um das Modell), sort, cull, eps, rank (Platz unter den Modellen der GFX)} aus fw_gfx_mesh.gd
    #[func]
    fn set_model_meshes(&mut self, path: GString, list: VarArray) -> bool {
        let Some(t) = self.template(&path.to_string()) else {
            return false;
        };
        let mut sets = Vec::new();
        for (j, v) in list.iter_shared().enumerate() {
            let prog = &self.templates[t].prog;
            let consts = || prog.shaders.iter().find(|s| s.list == crate::program::BL_MODEL && s.index as usize == j)
                .map(|s| s.consts.clone()).unwrap_or_default();
            sets.push(match (v.try_to::<VarDictionary>(), prog.models.get(j)) {
                (Ok(d), Some(m)) => model_set(&d, m.loops, consts),
                _ => None,
            });
        }
        for mut old in std::mem::replace(&mut self.templates[t].model_sets, sets).into_iter().flatten() {
            old.free();
        }
        true
    }

    /// Aktion eines Modells backen (gfxmodel.rs bake): je Bind Knochen, Bind-Pose, Mitte und Radius seines Netzes; parts = je Fläche [Binds, Mitte, Radius] -> {times (s je Zeile), length,
    /// data (je Zeile je Bind 12 Werte), big (größter Betrag darin), bounds
    /// (je Zeile Mitte und Radius der Kugel um das Modell)}, leer = geht nicht
    #[func]
    fn bake_action(skeleton: Gd<Skeleton3D>, animation: Option<Gd<Animation>>, bones: PackedInt32Array, binds: Array<Transform3D>,
                   centers: PackedVector3Array, radii: PackedFloat32Array, parts: VarArray) -> VarDictionary {
        let mut d = VarDictionary::new();
        let n = bones.len();
        if n == 0 || binds.len() != n || centers.len() != n || radii.len() != n || bones.as_slice().iter().any(|b| *b < 0) {
            return d;
        }
        let list: Vec<gfxmodel::Bind> = (0..n).map(|k| gfxmodel::Bind { bone: bones.as_slice()[k] as usize, pose: binds.at(k),
            center: centers.as_slice()[k], radius: radii.as_slice()[k] }).collect();
        let parts: Vec<gfxmodel::Part> = parts.iter_shared().filter_map(|v| v.try_to::<VarArray>().ok()).filter_map(|a| {
            Some(gfxmodel::Part { binds: a.get(0)?.try_to::<PackedInt32Array>().ok()?.as_slice().iter().map(|b| (*b).max(0) as usize).collect(),
                center: a.get(1)?.try_to::<Vector3>().ok()?, radius: a.get(2)?.try_to::<f64>().ok()? as f32 })
        }).collect();
        if let Some(b) = gfxmodel::bake(&skeleton, animation.as_ref(), &list, &parts) {
            d.set("times", &PackedFloat32Array::from(b.times.as_slice()));
            d.set("length", b.length);
            d.set("data", &PackedFloat32Array::from(b.data.as_slice()));
            d.set("big", b.data.iter().fold(0.0f32, |m, v| m.max(v.abs())));
            d.set("bounds", &PackedFloat32Array::from(b.bounds.as_slice()));
        }
        d
    }

    /// Modelle auf der Grafikkarte im letzten advance(): [gezeichnete Modelle, Zeichenaufrufe]
    #[func]
    fn model_stats(&self) -> PackedInt64Array {
        PackedInt64Array::from(&[self.last_models, self.last_model_draws])
    }

    /// Zustand des Modell-Elements j einer Instanz auf der Grafikkarte (Tests): {lage, farbe, zeile, zeilen, laenge, zeit, mitte, radius}, leer =
    /// unsichtbar oder nicht auf der Grafikkarte
    #[func]
    fn model_state(&self, h: i64, j: i32) -> VarDictionary {
        let mut d = VarDictionary::new();
        let Some(i) = self.slot(h) else {
            return d;
        };
        let (t, j) = (self.insts[i].tpl, j.max(0) as usize);
        if let (Some(Some(set)), Some((world, c, action, el))) = (self.templates[t].model_sets.get(j), self.model_now(i, j)) {
            d.set("lage", world);
            d.set("farbe", Color::from_rgba(c[0], c[1], c[2], c[3]));
            d.set("zeile", gfxmodel::action_row(action, set.length, &set.times, set.loops));
            d.set("zeilen", set.times.len() as i64);
            d.set("laenge", set.length);
            d.set("zeit", el);
            let k = (gfxmodel::action_row(action, set.length, &set.times, set.loops).round() as usize).min(set.bounds.len() / 4 - 1) * 4;
            let b = &world.basis;
            d.set("mitte", world * Vector3::new(set.bounds[k], set.bounds[k + 1], set.bounds[k + 2]));
            d.set("radius", set.bounds[k + 3] * b.col_a().length().max(b.col_b().length()).max(b.col_c().length()));
        }
        d
    }

    /// Modell-Halter einer Instanz (Tests): je Modell-Element der Knoten oder null
    #[func]
    fn model_nodes(&self, h: i64) -> VarArray {
        let mut out = VarArray::new();
        if let Some(i) = self.slot(h) {
            for m in &self.insts[i].models {
                match m {
                    Some(n) => out.push(&n.to_variant()),
                    None => out.push(&Variant::nil()),
                }
            }
        }
        out
    }

    /// Angelegte Modell-Halter bisher (Vorrat-Test)
    #[func]
    fn models_made(&self) -> i64 {
        self.models_made
    }

    /// Klänge: [gerade spielende Spieler, je angelegte Spieler, je gestartete Klänge]
    #[func]
    fn sound_stats(&self) -> PackedInt64Array {
        let playing = self.insts.iter().filter(|i| i.live).flat_map(|i| i.sounds.iter())
            .filter(|s| s.player.as_ref().map(|p| p.is_playing()).unwrap_or(false)).count() as i64;
        PackedInt64Array::from(&[playing, self.players_made, self.sounds_started])
    }

    /// Klang-Element index einer Instanz (Tests): {spielt, datei, lautstaerke_db, tempo, ort, wiederholung, aktiv (Spieler belegt)}
    #[func]
    fn sound_info(&self, h: i64, index: i32) -> VarDictionary {
        let mut d = VarDictionary::new();
        let Some(i) = self.slot(h) else {
            return d;
        };
        let Some(so) = self.insts[i].sounds.get(index.max(0) as usize) else {
            return d;
        };
        let (playing, stream, pitch, pos) = match &so.player {
            Some(Player::P3(p)) => (p.is_playing(), p.get_stream(), p.get_pitch_scale(), p.get_global_position()),
            Some(Player::P2(p)) => (p.is_playing(), p.get_stream(), p.get_pitch_scale(), Vector3::ZERO),
            None => (false, None, 1.0, Vector3::ZERO),
        };
        d.set("spielt", playing);
        d.set("datei", &stream.map(|s| s.get_path()).unwrap_or_default());
        d.set("lautstaerke_db", so.vol_db);
        d.set("tempo", pitch);
        d.set("ort", pos);
        d.set("wiederholung", so.repeat);
        d.set("aktiv", so.player.is_some());
        d
    }

    /// Eigener Versatz der Kamera durch das Wackeln einer Instanz (Tests); (0, 0) ohne
    #[func]
    fn shake_offset(&self, h: i64) -> Vector2 {
        self.slot(h).and_then(|i| self.insts[i].shake.as_ref().map(|s| s.offset())).unwrap_or(Vector2::ZERO)
    }

    #[func]
    fn last_update_usec(&self) -> i64 {
        self.last_usec
    }
}

impl FwGfxManager {
    // Vorlage eines Pfads (beim ersten Mal aus dem Paket gelesen)
    fn template(&mut self, path: &str) -> Option<usize> {
        let h = pack::path_hash(path);
        if let Some(t) = self.by_hash.get(&h) {
            return Some(*t);
        }
        let mut prog = None;
        for k in self.packs.iter_mut() {
            if let Ok(p) = k.bind_mut().program_of(path) {
                prog = Some(p);
                break;
            }
        }
        let prog = prog?;
        let dummy_elems: Vec<(usize, usize)> = prog.particles.iter().enumerate()
            .filter(|(_, q)| q.pa(PA_DUMMY) && q.dummy >= 0 && (q.dummy as usize) < prog.containers.len())
            .map(|(j, q)| (j, q.dummy as usize)).collect();
        let end_ms = prog.end_ms();
        let learn_need = (prog.length_ms() as f64).max(CULL_LEARN_MIN_MS);
        // Lage-Geschichte: so lang wie die längste Lebensdauer ungebundener Partikel bzw. SegLife der Bänder mit Bind 0
        let ttl = prog.particles.iter().filter(|q| !q.pa(crate::program::PA_BIND)).map(|q| q.ttl)
            .chain(prog.ribbons.iter().filter(|r| r.rflags & crate::program::RB_WORLD != 0).map(|r| crate::draw::ribbon_history_s(r)))
            .fold(0.0f32, f32::max);
        let trail_step_ms = if ttl > 0.0 {
            (ttl as f64 * 1000.0 / (TRAIL_N - 1) as f64).clamp(TRAIL_STEP_MIN_MS, TRAIL_STEP_MAX_MS)
        } else {
            0.0
        };
        self.templates.push(Template {
            path: path.to_string(), hidden: None, hash: h, prog, end_ms, materials: None, elem_batch: Vec::new(), batch_quads: Vec::new(), in_use: 0,
            radius: 0.0, learned_ms: 0.0, learn_need, trail_step_ms, gpu: false, elem_pbatch: Vec::new(), prog_off: Vec::new(),
            ring_pbatch: Vec::new(), ribbon_pbatch: Vec::new(), grid_pbatch: Vec::new(), ltn_pbatch: Vec::new(),
            reach_frame: u64::MAX, subs: None, dummy_elems, dummy_reach: 0.0, dummy_learned_ms: 0.0, sound_streams: Vec::new(),
            model_protos: Vec::new(), model_pool: Vec::new(), model_sets: Vec::new(), copy_mats: Vec::new(), copy_set: None, copy_failed: false, rest_quads: Vec::new(),
        });
        let t = self.templates.len() - 1;
        self.by_hash.insert(h, t);
        Some(t)
    }

    fn slot(&self, h: i64) -> Option<usize> {
        if h < 0 {
            return None;
        }
        let i = (h & 0xffff_ffff) as usize;
        let gen = (h >> 32) as u32;
        match self.insts.get(i) {
            Some(inst) if inst.live && inst.gen == gen => Some(i),
            _ => None,
        }
    }

    fn scenario(&self) -> Option<Rid> {
        if !self.base().is_inside_tree() {
            return None;
        }
        self.base().get_world_3d().map(|w| w.get_scenario())
    }

    // Elemente der Vorlage ihren Bündeln zuordnen (Bündel je Material, neu im Szenario der Welt) -> false ohne Materialien /
    // außerhalb des Baums
    fn ensure_batches(&mut self, t: usize) -> bool {
        let prog = &self.templates[t].prog;
        if !self.templates[t].elem_batch.is_empty()
            || (prog.decals.is_empty() && prog.particles.is_empty() && prog.rings.is_empty() && prog.ribbons.is_empty()
                && prog.grids.is_empty() && prog.lightnings.is_empty()) {
            return !self.templates[t].elem_batch.is_empty();
        }
        let Some(scenario) = self.scenario() else {
            return false;
        };
        let Some(mats) = self.templates[t].materials.clone() else {
            return false;
        };
        let mut elem_batch = Vec::new();
        let mut quads: Vec<(usize, usize)> = Vec::new();
        let mut rest: Vec<(usize, usize)> = Vec::new(); // ohne Decals
        // G3: Partikel-Elemente über die Grafikkarte - eigenes Bündel (MultiMesh) je Material, Block in der Programm-Textur
        let gpu = self.gpu_particles;
        let nd = self.templates[t].prog.decals.len();
        let np = self.templates[t].prog.particles.len();
        let mut elem_pbatch = Vec::new();
        let mut prog_off = Vec::new();
        if gpu {
            for j in 0..np {
                let Some(Some(m)) = mats.get(nd + j) else {
                    elem_pbatch.push(None);
                    prog_off.push(-1);
                    continue;
                };
                let b = self.pbatch_of(m, scenario);
                let block = gpu::particle_block(&self.templates[t].prog.particles[j]);
                let pt = self.prog.get_or_insert_with(|| DataTex::new(PROG_W));
                let off = pt.data.len();
                pt.data.extend(block);
                self.prog_dirty = true;
                elem_pbatch.push(Some(b));
                prog_off.push(off as i32);
            }
        }
        // G5: Ringe über dieselben Bündel, ohne Block (gpu.rs ring_row)
        let nrings = self.templates[t].prog.rings.len();
        let mut ring_pbatch = Vec::new();
        for j in 0..if gpu { nrings } else { 0 } {
            let m = mats.get(nd + np + j).cloned().flatten();
            ring_pbatch.push(m.map(|m| self.pbatch_of(&m, scenario)));
        }
        // G5: Bänder über dieselben Bündel und Texturen (gpu.rs ribbon_block / trail_block)
        let first_ribbon = nd + np + self.templates[t].prog.rings.len();
        let mut ribbon_pbatch = Vec::new();
        for j in 0..if gpu { self.templates[t].prog.ribbons.len() } else { 0 } {
            let prog = &self.templates[t].prog;
            let r = &prog.ribbons[j];
            let m = mats.get(first_ribbon + j).cloned().flatten();
            let Some(m) = m.filter(|_| crate::draw::ribbon_on_gpu(prog, r)) else {
                ribbon_pbatch.push(None);
                continue;
            };
            let pt = self.prog.get_or_insert_with(|| DataTex::new(PROG_W));
            let made = if r.rflags & RB_DUMMY != 0 {
                let e = r.emitter as usize;
                if prog_off[e] < 0 {
                    // der Emitter zeichnet selbst nichts (DummyEle): sein Block fehlt noch
                    prog_off[e] = pt.data.len() as i32;
                    pt.data.extend(gpu::particle_block(&prog.particles[e]));
                }
                Some(gpu::RibbonBlock {
                    data: gpu::trail_block(r, &prog.particles[e], prog_off[e]),
                    center: Vector3::ZERO,
                    radius: 0.0,
                    step: 0.0,
                    from: 0.0,
                })
            } else {
                gpu::ribbon_block(r, prog.global_loop)
            };
            self.prog_dirty = true;
            let Some(block) = made else {
                ribbon_pbatch.push(None); // zeichnet nie (Ziel von BindEle nie aktiv)
                continue;
            };
            let off = pt.data.len() as i32;
            pt.data.extend(block.data);
            let batch = self.pbatch_of(&m, scenario);
            ribbon_pbatch.push(Some(RibbonSlot { batch, off, center: block.center, radius: block.radius, step: block.step, from: block.from }));
        }
        // G5: Gitter über dieselben Bündel und Texturen (gpu.rs grid_block)
        let ngrid = self.templates[t].prog.grids.len();
        let first_grid = nd + np + self.templates[t].prog.rings.len() + self.templates[t].prog.ribbons.len();
        let mut grid_pbatch = Vec::new();
        for j in 0..if gpu { ngrid } else { 0 } {
            let g = &self.templates[t].prog.grids[j];
            let m = mats.get(first_grid + j).cloned().flatten();
            let Some(m) = m.filter(|_| crate::grid::on_gpu(g)) else {
                grid_pbatch.push(None);
                continue;
            };
            let (block, (c, r)) = (gpu::grid_block(g), gpu::grid_sphere(g));
            let b = self.pbatch_of(&m, scenario);
            let pt = self.prog.get_or_insert_with(|| DataTex::new(PROG_W));
            grid_pbatch.push(Some((b, pt.data.len() as i32, c, r)));
            pt.data.extend(block);
            self.prog_dirty = true;
        }
        // G5: Blitze über dieselben Bündel, ohne Block (gpu.rs ltn_row / ltn_data)
        let first_ltn = first_grid + ngrid;
        let mut ltn_pbatch = Vec::new();
        for j in 0..if gpu { self.templates[t].prog.lightnings.len() } else { 0 } {
            let m = mats.get(first_ltn + j).cloned().flatten().filter(|_| crate::ltn::on_gpu(&self.templates[t].prog.lightnings[j]));
            ltn_pbatch.push(m.map(|m| self.pbatch_of(&m, scenario)));
        }
        // Vierecke je Element und Instanz: Decal 1 (Kreuz 102: 2), Partikel ihr Pool (auf der GPU: keine), Ring seine Segmente
        let per: Vec<usize> = self.templates[t].prog.decals.iter().map(|d| if d.kind == 102 { 2 } else { 1 })
            .chain(self.templates[t].prog.particles.iter().map(|q| if gpu { 0 } else { q.pool as usize }))
            .chain(self.templates[t].prog.rings.iter().map(ring::max_quads))
            .chain(self.templates[t].prog.ribbons.iter().map(|r| {
                let prog = &self.templates[t].prog;
                if gpu && crate::draw::ribbon_on_gpu(prog, r) { 0 } else { crate::draw::ribbon_cap(prog, r) }
            }))
            .chain(self.templates[t].prog.grids.iter().map(crate::grid::max_quads))
            .chain(self.templates[t].prog.lightnings.iter().map(crate::ltn::max_quads))
            .collect();
        for (i, q) in per.into_iter().enumerate() {
            if gpu && i >= nd && i < nd + np {
                elem_batch.push(None); // Partikel: GPU-Bündel
                continue;
            }
            if gpu && i >= nd + np && i < first_ribbon {
                elem_batch.push(None); // Ring im GPU-Bündel
                continue;
            }
            if i >= first_ribbon && i < first_grid && gpu && self.templates[t].prog.ribbons.get(i - first_ribbon)
                .is_some_and(|r| crate::draw::ribbon_on_gpu(&self.templates[t].prog, r)) {
                elem_batch.push(None); // Band im GPU-Bündel
                continue;
            }
            if i >= first_grid && matches!(grid_pbatch.get(i - first_grid), Some(Some(_))) {
                elem_batch.push(None); // Gitter im GPU-Bündel
                continue;
            }
            if gpu && i >= first_ltn && crate::ltn::on_gpu(&self.templates[t].prog.lightnings[i - first_ltn]) {
                elem_batch.push(None); // Blitz im GPU-Bündel
                continue;
            }
            let Some(Some(m)) = mats.get(i) else {
                elem_batch.push(None);
                continue;
            };
            let b = self.batch_of(m, scenario);
            if !self.batches[b].layout_ok() {
                godot_warn!("FwGfxManager {}: unerwarteter Aufbau des Bündel-Netzes, Element {} wird nicht gezeichnet",
                    self.templates[t].path, i + 1);
            }
            elem_batch.push(Some(b));
            for list in [&mut quads, &mut rest].into_iter().take(if i < nd { 1 } else { 2 }) {
                match list.iter_mut().find(|e| e.0 == b) {
                    Some(e) => e.1 += q,
                    None => list.push((b, q)),
                }
            }
        }
        let tpl = &mut self.templates[t];
        tpl.elem_batch = elem_batch;
        tpl.batch_quads = quads;
        tpl.rest_quads = rest;
        tpl.gpu = gpu;
        tpl.elem_pbatch = elem_pbatch;
        tpl.prog_off = prog_off;
        tpl.ring_pbatch = ring_pbatch;
        tpl.ribbon_pbatch = ribbon_pbatch;
        tpl.grid_pbatch = grid_pbatch;
        tpl.ltn_pbatch = ltn_pbatch;
        true
    }

    // G5: CopySet des n-ten Partikel-Elements mit Dummy der Vorlage t: Tabellen der Decals, Gitter und Ringe seiner Unter-GFX, beim
    // ersten Mal gerechnet (oder wenn seine Partikel länger leben als die bisher bekannten). None: die Kind-Instanzen zeichnen
    // alles selbst (nichts davon in der Unter-GFX, nicht vorbereitet, oder es geht nicht)
    fn copies_of(&mut self, t: usize, n: usize) -> Option<usize> {
        if !self.gpu_copies || !self.gpu_particles {
            return None;
        }
        let (pj, cj) = self.templates[t].dummy_elems[n];
        let st = self.subs_of(t)[cj]?;
        if self.templates[st].copy_failed {
            return None;
        }
        let sub_speed = self.templates[st].prog.play_speed;
        let prog = &self.templates[t].prog;
        let need = prog.particles[pj].ttl * 1000.0 * prog.containers[cj].play_speed.abs() * sub_speed.abs();
        if let Some(k) = self.templates[st].copy_set.filter(|&k| self.copy_sets[k].need >= need) {
            return Some(k);
        }
        self.build_copies(st, need)
    }

    // Tabellen der Unter-GFX st für Kopien bis need ms alt
    fn build_copies(&mut self, st: usize, need: f32) -> Option<usize> {
        let p = &self.templates[st].prog;
        if p.decals.is_empty() && p.grids.is_empty() && p.rings.is_empty() {
            self.templates[st].copy_failed = true;
            return None;
        }
        if !self.ensure_batches(st) || self.templates[st].copy_mats.len() != self.templates[st].prog.decals.len() {
            return None; // (noch) ohne Materialien
        }
        let scenario = self.scenario()?;
        let mats = self.templates[st].copy_mats.clone();
        let decal_batch: Vec<Option<usize>> = mats.into_iter().map(|m| m.map(|m| self.pbatch_of(&m, scenario))).collect();
        let tpl = &self.templates[st];
        let p = &tpl.prog;
        let mut flats: Vec<(usize, copies::Flat, (usize, usize))> = Vec::new();
        let made: Result<(), &str> = (|| {
            for (j, (d, b)) in p.decals.iter().zip(decal_batch.iter()).enumerate() {
                let f = copies::decal_block(d, need)?;
                flats.extend(b.map(|b| (b, f, (elmap::DECAL, j))));
            }
            for (j, (r, b)) in p.rings.iter().zip(tpl.ring_pbatch.iter()).enumerate() {
                let f = copies::ring_block(r, need)?;
                flats.extend(b.map(|b| (b, f, (elmap::RING, j))));
            }
            for (j, (g, s)) in p.grids.iter().zip(tpl.grid_pbatch.iter()).enumerate() {
                let f = copies::grid_block(g, s.map(|s| s.1).unwrap_or(0), need)?;
                flats.extend(s.map(|s| (s.0, f, (elmap::GRID, j))));
            }
            Ok(())
        })();
        let alone = p.particles.is_empty() && p.ribbons.is_empty() && p.lightnings.is_empty() && p.models.is_empty() && p.lights.is_empty()
            && p.sounds.is_empty() && p.containers.is_empty();
        if made.is_err() {
            if self.templates[st].copy_set.is_none() {
                self.templates[st].copy_failed = true;
            }
            return None;
        }
        let pt = self.prog.get_or_insert_with(|| DataTex::new(PROG_W));
        let mut elems = Vec::with_capacity(flats.len());
        let mut owners = Vec::with_capacity(flats.len());
        let mut reach = 0.0f32;
        for (b, f, o) in flats {
            owners.push(o);
            elems.push((b, pt.data.len() as i32, f.quads));
            pt.data.extend(f.data);
            reach = reach.max(f.reach);
        }
        self.prog_dirty = true;
        // Reichweite der Vorlage: die Kind-Instanzen lernen sie nur aus dem, was sie selbst zeichnen
        self.templates[st].radius = self.templates[st].radius.max(reach);
        let set = CopySet { tpl: st, need, elems, owners, reach, alone, frames: Vec::new(), lo: [f32::MAX; 3], hi: [f32::MIN; 3] };
        let k = match self.templates[st].copy_set {
            Some(k) => {
                self.copy_sets[k] = set;
                k
            }
            None => {
                self.copy_sets.push(set);
                self.copy_sets.len() - 1
            }
        };
        self.templates[st].copy_set = Some(k);
        Some(k)
    }

    // Neue Materialien einer Unter-GFX: ihre Kopien nehmen sie auch
    fn redo_copies(&mut self, st: usize) {
        self.templates[st].copy_failed = false;
        if let Some(k) = self.templates[st].copy_set {
            let need = self.copy_sets[k].need;
            self.build_copies(st, need);
        }
    }

    // G5: Rahmen aller Kopien dieses Bilds hinter die Emitter-Zeilen, je Element eine Zeile für alle -> Zahl der Kopien
    fn flush_copies(&mut self) -> i64 {
        let mut total = 0;
        for set in self.copy_sets.iter_mut().filter(|s| !s.frames.is_empty()) {
            let n = set.frames.len() / copies::FRAME;
            let off = self.trail_data.len();
            self.trail_data.append(&mut set.frames);
            for (&(b, prog, quads), &(kind, j)) in set.elems.iter().zip(set.owners.iter()) {
                if self.templates[set.tpl].off(kind, j) {
                    continue;
                }
                let pb = &mut self.pbatches[b];
                pb.rows.extend_from_slice(&gpu::copy_row(pb.slots, prog, n, quads, off));
                pb.slots += n * quads;
                pb.grow_box(set.lo, set.hi);
            }
            set.lo = [f32::MAX; 3];
            set.hi = [f32::MIN; 3];
            total += n as i64;
        }
        total
    }

    // G3: GPU-Bündel eines Partikel-Materials (neu im Szenario, mit den Daten-Texturen als Parameter)
    fn pbatch_of(&mut self, m: &Gd<Material>, scenario: Rid) -> usize {
        let key = m.instance_id().to_i64();
        if let Some(b) = self.pb_by_material.get(&key) {
            return *b;
        }
        let quad = *self.quad_rid.get_or_insert_with(gpu::quad_mesh);
        self.pbatches.push(PBatch::new(m.clone(), scenario, quad));
        self.created += 1;
        let b = self.pbatches.len() - 1;
        self.pb_by_material.insert(key, b);
        self.set_data_params(b);
        b
    }

    // G3: Programm-Textur und Emitter-Tabelle als Parameter eines Bündel-Materials
    fn set_data_params(&self, b: usize) {
        let mut rs = RenderingServer::singleton();
        let m = self.pbatches[b].material.get_rid();
        if let Some(t) = self.prog.as_ref().and_then(|p| p.tex.as_ref()) {
            rs.material_set_param(m, "fw_prog", &t.get_rid().to_variant());
        }
        if let Some(t) = self.emit.as_ref().and_then(|p| p.tex.as_ref()) {
            rs.material_set_param(m, "fw_emit", &t.get_rid().to_variant());
        }
    }

    // Bündel eines Materials (neu im Szenario der Welt, wenn es noch keins gibt)
    fn batch_of(&mut self, m: &Gd<Material>, scenario: Rid) -> usize {
        let key = m.instance_id().to_i64();
        if let Some(b) = self.by_material.get(&key) {
            return *b;
        }
        self.batches.push(Batch::new(m.clone(), scenario));
        self.created += 1;
        self.by_material.insert(key, self.batches.len() - 1);
        self.batches.len() - 1
    }

    // Platz für n Instanzen der Vorlage dazu (add) bzw. weg; wächst ein Bündel, zählt das als neues Netz
    fn add_demand(&mut self, t: usize, n: usize, add: bool) {
        self.demand(t, n, add, false);
    }

    // copy: Kind-Instanz an einem Partikel, deren Decals der Shader zeichnet
    fn demand(&mut self, t: usize, n: usize, add: bool, copy: bool) {
        let list = |tpl: &Template| if copy { tpl.rest_quads.len() } else { tpl.batch_quads.len() };
        for k in 0..list(&self.templates[t]) {
            let tpl = &self.templates[t];
            let (b, q) = if copy { tpl.rest_quads[k] } else { tpl.batch_quads[k] };
            let batch = &mut self.batches[b];
            if add {
                batch.demand += q * n;
                if batch.grow(batch.demand) {
                    self.created += 1;
                }
            } else {
                batch.demand = batch.demand.saturating_sub(q * n);
            }
        }
    }

    fn start(&mut self, path: &str, bind: Bind, world: Transform3D) -> i64 {
        let Some(t) = self.template(path) else {
            return NONE;
        };
        if self.scenario().is_none() {
            return NONE;
        }
        let mut chain = Vec::new();
        let i = self.start_slot(t, bind, world, 0, &mut chain, false);
        // gezeichnet wird mit dem nächsten advance() (Priorität PROCESS_PRIORITY: noch in diesem Bild)
        ((self.insts[i].gen as i64) << 32) | i as i64
    }

    // Instanz der Vorlage t in einem freien Platz, mit Kind-Instanzen für ihre Container; chain = Pfade der Unter-GFX darüber
    // (ohne die oberste GFX, wie create_id_200.gd _building)
    // copy: Kind-Instanz an einem Partikel, deren Decals, Gitter und Ringe der Shader zeichnet (CopySet)
    fn start_slot(&mut self, t: usize, bind: Bind, world: Transform3D, level: u8, chain: &mut Vec<u64>, copy: bool) -> usize {
        self.ensure_batches(t); // ohne Materialien (nicht vorbereitet) läuft die Instanz, zeichnet aber nichts
        self.demand(t, 1, true, copy);
        self.templates[t].in_use += 1;
        let i = match self.free_slots.pop() {
            Some(i) => i,
            None => {
                self.insts.push(Inst {
                    gen: 0, live: false, tpl: 0, time_ms: 0.0, speed: 1.0, alpha: 1.0, once: false, life: -1.0,
                    life_fade: 0.0, fading: None, bind: Bind::World, world: Transform3D::IDENTITY, shown: false,
                    lights: Vec::new(), check_in: 0.0, hist: Vec::new(), idle: false, level: 0, kids: Vec::new(), dkids: Vec::new(),
                    dcopy: Vec::new(), births: Vec::new(), copy: false,
                    eff_alpha: 1.0, eff_fading: false, ltn_ends: Vec::new(), mute: false, tint: [1.0; 3], sounds: Vec::new(), shake: None, models: Vec::new(),
                });
                self.insts.len() - 1
            }
        };
        let gen = self.insts[i].gen.wrapping_add(1);
        let shown = level > 0 || bound_visible(&bind);
        let scenario = self.scenario().unwrap_or(Rid::Invalid);
        let defs = self.templates[t].prog.lights.clone();
        let lights: Vec<LightSlot> = defs.iter().map(|l| self.take_light(l, scenario)).collect();
        let prog = &self.templates[t].prog;
        let sounds: Vec<SoundSlot> = prog.sounds.iter().map(SoundSlot::new).collect();
        let shake = if level == 0 && prog.head_flags & HEAD_SHAKE != 0 { Some(Box::new(Shake::default())) } else { None };
        self.insts[i] = Inst {
            gen, live: true, tpl: t, time_ms: 0.0, speed: 1.0, alpha: 1.0, once: level > 0, life: -1.0,
            life_fade: 0.0, fading: None, bind, world, shown, lights,
            check_in: (i % 30) as f64 * CULL_REFRESH / 30.0, // Nachrechnen ausgelassener Instanzen über die Bilder verteilt
            hist: std::mem::take(&mut self.insts[i].hist), // Speicher wiederverwenden
            idle: false,
            level, kids: Vec::new(), dkids: Vec::new(), dcopy: Vec::new(), births: Vec::new(), copy, eff_alpha: 1.0, eff_fading: false, ltn_ends: Vec::new(), mute: false, tint: [1.0; 3], sounds, shake, models: Vec::new(),
        };
        self.insts[i].hist.clear();
        // S3d: Modell-Halter je Modell-Element (aus dem Vorrat der Vorlage, sonst Kopie des Halters von set_models)
        let nm = self.templates[t].prog.models.len();
        if nm > 0 {
            let models: Vec<Option<Gd<Node3D>>> = (0..nm).map(|j| self.take_model(t, j)).collect();
            self.insts[i].models = models;
        }
        // Container: Unter-GFX als Kind-Instanzen (Lage, Zeit, Alpha setzt advance() aus der Eltern-Instanz)
        if !self.templates[t].prog.containers.is_empty() {
            let subs = self.subs_of(t);
            let mut kids = Vec::with_capacity(subs.len());
            let dummy: Vec<bool> = self.templates[t].prog.containers.iter().map(|c| c.cflags & CO_DUMMY != 0).collect();
            for (j, s) in subs.iter().copied().enumerate() {
                match s {
                    Some(st) if !dummy[j] && level < MAX_NESTING && !chain.contains(&self.templates[st].hash) => {
                        chain.push(self.templates[st].hash);
                        let k = self.start_slot(st, Bind::World, world, level + 1, chain, false);
                        chain.pop();
                        self.insts[k].shown = false; // bis die Eltern-Instanz sie zum ersten Mal setzt
                        self.max_level = self.max_level.max(level + 1);
                        kids.push(k);
                    }
                    _ => kids.push(NO_KID),
                }
            }
            self.insts[i].kids = kids;
            // DummyEle: je Pool-Platz eine Kind-Instanz der Unter-GFX des Dummy-Containers - außer der Shader zeichnet sie ganz (G5)
            let mut dk = Vec::new();
            let mut dcopy = Vec::new();
            let mut births = Vec::new();
            for n in 0..self.templates[t].dummy_elems.len() {
                let (pj, cj) = self.templates[t].dummy_elems[n];
                let pool = self.templates[t].prog.particles[pj].pool as usize;
                let mut slots = Vec::new();
                let mut set = None;
                if let Some(st) = subs[cj] {
                    if level < MAX_NESTING && !chain.contains(&self.templates[st].hash) {
                        set = self.copies_of(t, n);
                        if !set.is_some_and(|k| self.copy_sets[k].alone) {
                            chain.push(self.templates[st].hash);
                            for _ in 0..pool {
                                let k = self.start_slot(st, Bind::World, world, level + 1, chain, set.is_some());
                                self.insts[k].shown = false;
                                slots.push(k);
                            }
                            chain.pop();
                            self.max_level = self.max_level.max(level + 1);
                        }
                    }
                }
                births.push(vec![(-1.0, None); if slots.is_empty() && set.is_none() { 0 } else { pool }]);
                dk.push(slots);
                dcopy.push(set);
            }
            self.insts[i].dkids = dk;
            self.insts[i].dcopy = dcopy;
            self.insts[i].births = births;
        }
        i
    }

    fn memory_of(&mut self, t: usize, moving: bool, level: u8) -> f64 {
        let mut ms = if moving { self.templates[t].trail_step_ms * (TRAIL_N - 1) as f64 } else { 0.0 };
        if level < MAX_NESTING {
            for (j, s) in self.subs_of(t).into_iter().enumerate() {
                let c = &self.templates[t].prog.containers[j];
                let Some(st) = s.filter(|_| c.cflags & CO_DUMMY == 0) else {
                    continue;
                };
                let speed = (c.play_speed * self.templates[st].prog.play_speed).abs().max(0.01) as f64;
                ms = ms.max(self.memory_of(st, true, level + 1) / speed);
            }
        }
        ms
    }

    // Vorlagen der Unter-GFX je Container (einmal gesucht; None = in keinem Paket)
    fn subs_of(&mut self, t: usize) -> Vec<Option<usize>> {
        if let Some(s) = &self.templates[t].subs {
            return s.clone();
        }
        let paths: Vec<String> = self.templates[t].prog.containers.iter().map(|c| c.path.clone()).collect();
        let subs: Vec<Option<usize>> = paths.iter().map(|p| self.template(p)).collect();
        self.templates[t].subs = Some(subs.clone());
        subs
    }

    fn stop_slot(&mut self, i: usize) {
        if !self.insts[i].live {
            return;
        }
        for k in std::mem::take(&mut self.insts[i].kids) {
            if k != NO_KID {
                self.stop_slot(k);
            }
        }
        for slots in std::mem::take(&mut self.insts[i].dkids) {
            for k in slots {
                self.stop_slot(k);
            }
        }
        let mut slots = std::mem::take(&mut self.insts[i].sounds);
        for so in slots.iter_mut() {
            self.free_player(so);
        }
        if let Some(mut sh) = self.insts[i].shake.take() {
            sh.stop();
        }
        let t_models = self.insts[i].tpl;
        for (j, m) in std::mem::take(&mut self.insts[i].models).into_iter().enumerate() {
            if let Some(mut n) = m {
                if n.is_instance_valid() {
                    n.set_visible(false);
                    if self.templates[t_models].prog.models.get(j).map(|m| m.mo(crate::program::MO_ECM)).unwrap_or(false) {
                        n.call_deferred("fw_release", &[]); // seine CoGfx und Aktions-Ereignisse beenden
                    }
                    if let Some(pool) = self.templates[t_models].model_pool.get_mut(j) {
                        pool.push(n);
                    }
                }
            }
        }
        let inst = &mut self.insts[i];
        inst.live = false;
        inst.bind = Bind::World;
        let lights = std::mem::take(&mut inst.lights);
        let t = inst.tpl;
        if !lights.is_empty() {
            let mut rs = RenderingServer::singleton();
            for mut l in lights {
                rs.instance_set_visible(l.inst, false);
                l.visible = false;
                self.light_pool.push(l);
            }
        }
        let copy = self.insts[i].copy;
        self.demand(t, 1, false, copy);
        self.templates[t].in_use -= 1;
        self.free_slots.push(i);
    }

    // G3: Emitter-Tabelle zusammensetzen (Kopf, Zeilen nach Bündeln, Lage-Geschichten), hochladen, Bündel zeichnen
    fn flush_gpu(&mut self, rs: &mut Gd<RenderingServer>) -> i64 {
        if self.pbatches.is_empty() && self.last_models == 0 && self.last_model_draws == 0 {
            return 0;
        }
        for (b, xf) in std::mem::take(&mut self.pwarm_pending) {
            let pb = &mut self.pbatches[b];
            // ein toter Platz (letzte Emission -1): der Shader läuft, zeichnet aber nichts
            let o = xf.origin;
            pb.rows.extend_from_slice(&[[pb.slots as f32, 0.0, 1.0, -1.0], [0.0, 0.0, -1.0, 0.0], [1.0, 0.0, 0.0, o.x],
                [0.0, 1.0, 0.0, o.y], [0.0, 0.0, 1.0, o.z], [0.0, 0.0, 0.0, 1.0], [0.0, 0.0, 0.0, 1.0], [0.0, 0.0, 1.0, 0.0]]);
            pb.slots += 1;
            pb.grow_bounds(o, 1.0);
        }
        if self.prog_dirty {
            let pt = self.prog.get_or_insert_with(|| DataTex::new(PROG_W));
            pt.upload(1);
            self.prog_dirty = false;
        }
        let em = self.emit.get_or_insert_with(|| DataTex::new(EMIT_W));
        em.data.clear();
        em.data.push([0.0; 4]);
        let mut first = Vec::with_capacity(self.pbatches.len());
        let mut row = 0usize;
        for b in &self.pbatches {
            first.push(row);
            em.data.extend_from_slice(&b.rows);
            row += b.rows.len() / EMIT_ROW;
        }
        em.data[0][0] = em.data.len() as f32;
        em.data.extend_from_slice(&self.trail_data);
        em.upload(EMIT_ROWS);
        let replaced = em.replaced || self.prog.as_ref().map(|p| p.replaced).unwrap_or(false);
        if replaced {
            for b in 0..self.pbatches.len() {
                self.set_data_params(b);
            }
            if let Some(e) = self.emit.as_mut() {
                e.replaced = false;
            }
            if let Some(p) = self.prog.as_mut() {
                p.replaced = false;
            }
        }
        let mut draws = 0;
        let mut slots = 0;
        for (k, b) in self.pbatches.iter_mut().enumerate() {
            slots += b.slots as i64;
            draws += b.flush(rs, first[k]);
        }
        self.last_pslots = slots;
        // Modelle (G5): ihre Daten liegen hinter den Lage-Geschichten
        let scenario = self.scenario();
        let base = self.emit.as_ref().map(|e| e.data[0][0] as usize).unwrap_or(0);
        let data = self.emit.as_ref().and_then(|e| e.tex.as_ref()).map(|t| t.get_rid());
        let mut md = 0;
        for set in self.templates.iter_mut().flat_map(|t| t.model_sets.iter_mut().flatten()) {
            md += set.flush(rs, scenario, base, data, replaced);
        }
        for (mut set, _) in std::mem::take(&mut self.warm_sets) {
            md += set.flush(rs, scenario, base, data, true);
            self.warm_old.push(set);
        }
        self.last_model_draws = md;
        draws + md
    }

    // Oberste Instanz ein Bild weiter: Zeit, Lebensdauer, Ausblenden, Ende, Bindung, Alpha -> false = beendet
    fn step_top(&mut self, i: usize, delta: f64, cam: Option<Vector3>) -> bool {
        let inst = &mut self.insts[i];
        let tpl = &self.templates[inst.tpl];
        inst.time_ms += delta * 1000.0 * tpl.prog.play_speed as f64 * inst.speed;
        let mut fade = 1.0;
        if inst.life >= 0.0 {
            inst.life -= delta;
            if inst.life < 0.0 {
                if inst.life_fade <= 0.0 {
                    return false;
                }
                inst.bind = Bind::World;
                inst.fading = Some((inst.life_fade, inst.life_fade));
                inst.life = -1.0;
            }
        }
        if let Some((left, total)) = inst.fading {
            let left = left - delta * 1000.0;
            if left <= 0.0 {
                return false;
            }
            inst.fading = Some((left, total));
            fade = left / total;
        }
        if inst.once && inst.time_ms >= tpl.end_ms as f64 {
            return false;
        }
        match locate(&inst.bind) {
            Some(Some(w)) => inst.world = w,
            Some(None) => {}
            None => return false, // gebundener Knoten weg
        }
        inst.shown = bound_visible(&inst.bind);
        // Kopf-Schalter (S3a, gfx_data_node.gd tick): NoChangeDir, FaceToViewer, FadeByDist statt des Alphas von außen
        let flags = tpl.prog.head_flags;
        if flags & HEAD_NO_DIR != 0 {
            head::no_dir(&mut inst.world);
        }
        let mut a = inst.alpha;
        if let Some(c) = cam {
            if flags & HEAD_FACE != 0 {
                head::face(&mut inst.world, c);
            }
            if flags & HEAD_FADE != 0 {
                a = head::fade_alpha(&tpl.prog.head, c.distance_to(inst.world.origin));
            }
        }
        inst.eff_alpha = a * fade * tpl.prog.default_alpha as f64;
        inst.eff_fading = inst.fading.is_some();
        true
    }

    // Kamerawackeln einer obersten Instanz (S3a); step_ms = GFX-Zeit seit dem letzten Bild
    fn tick_shake(&mut self, i: usize, step_ms: f64) {
        let cam = self.camera_node();
        let inst = &mut self.insts[i];
        let tpl = &self.templates[inst.tpl];
        if let Some(sh) = inst.shake.as_mut() {
            sh.tick(&tpl.prog.head, step_ms, inst.time_ms, tpl.prog.global_loop as f64, inst.world.origin, cam, &mut self.rng);
        }
    }

    // Klänge einer Instanz ein Bild weiter (gfx_sound_170.gd apply_time / _sync_sound / _update_distance)
    fn tick_sounds(&mut self, i: usize, listener: Option<Vector3>) {
        let t = self.insts[i].tpl;
        let (time, once, world, mute) = (self.insts[i].time_ms, self.insts[i].once, self.insts[i].world, self.insts[i].mute);
        let global_loop = if once { NO_LOOP_MS } else { self.templates[t].prog.global_loop } as f64;
        let mut slots = std::mem::take(&mut self.insts[i].sounds);
        let n = slots.len().min(self.templates[t].prog.sounds.len());
        for j in 0..n {
            let so = &mut slots[j];
            let silent = mute || self.templates[t].off(elmap::SOUND, j);
            if silent {
                self.free_player(so); // wieder eingeblendet: hörbar ab dem nächsten Start
            }
            let (st, lp, streams, max_dist, two_d) = {
                let def = &self.templates[t].prog.sounds[j];
                (sound::play_state(def, time, global_loop), sound::local_pos(def, time, global_loop),
                    self.templates[t].sound_streams.get(j).map(|v| v.len()).unwrap_or(0), def.max_dist, def.has(SO_2D))
            };
            if let Some(p) = lp {
                so.local = Vector3::new(p[0] as f32, p[1] as f32, p[2] as f32);
            }
            let at = world * so.local;
            // Neuer GFX-Durchlauf oder Zeit zurückgesetzt: Stop (Klang freigeben) + Play (neue Auswahl)
            if st.cycle != so.cycle || time < so.last_time {
                self.free_player(so);
                so.cycle = st.cycle;
                so.repeat = -1;
                so.pick = None;
            }
            so.last_time = time;
            if st.finished {
                self.free_player(so);
                continue;
            }
            // In der RepeatDelay-Pause tickt das Element nicht: der Klang läuft weiter, startet aber nicht
            if st.active && st.repeat != so.repeat {
                so.repeat = st.repeat;
                if so.pick.is_none() {
                    so.pick = sound::new_pick(&self.templates[t].prog.sounds[j], streams, so, &mut self.rng);
                }
                self.free_player(so);
                if let Some(pick) = so.pick.filter(|_| !silent) {
                    let mut player = self.take_player(two_d);
                    let stream = self.templates[t].sound_streams[j][pick.index].clone();
                    so.vol_db = sound::start(&mut player, &stream, &pick, &self.templates[t].prog.sounds[j], at);
                    so.player = Some(player);
                    so.started = self.frame;
                    self.sounds_started += 1;
                }
            }
            if let Some(Player::P3(p)) = so.player.as_mut() {
                p.set_global_position(at);
                // CheckDist: ab MaxDist zum Zuhörer stumm
                let muted = listener.map(|l| max_dist > 0.0 && at.distance_to(l) >= max_dist).unwrap_or(false);
                let limit = if muted { sound::SILENT_DB } else { so.vol_db };
                if p.get_max_db() != limit {
                    p.set_max_db(limit);
                }
            }
            // Datei ohne Loop zu Ende: Spieler zurück in den Vorrat (ein Bild nach dem Start, dann meldet er sicher)
            if so.player.as_ref().map(|p| !p.is_playing()).unwrap_or(false) && self.frame > so.started + 1 {
                self.free_player(so);
            }
        }
        self.insts[i].sounds = slots;
    }

    // S3d: Halter für Modell-Element j der Vorlage t - aus dem Vorrat, sonst Kopie des Halters (Kind des Managers, versteckt;
    // der Treiber baut das Modell in seinem _ready)
    fn take_model(&mut self, t: usize, j: usize) -> Option<Gd<Node3D>> {
        while let Some(n) = self.templates[t].model_pool.get_mut(j).and_then(|p| p.pop()) {
            if n.is_instance_valid() {
                return Some(n);
            }
        }
        let proto = self.templates[t].model_protos.get(j).cloned().flatten()?;
        let mut copy = proto.duplicate_node();
        copy.set_visible(false);
        self.base_mut().add_child(&copy.clone().upcast::<Node>());
        self.models_made += 1;
        Some(copy)
    }

    // Modell-Element j einer Instanz in diesem Bild wie gfx_model_160.gd apply_time: (Lage in der Welt, Farbe mal Tönung und Alpha
    // der GFX, Zeit der Aktion ms, Elementzeit ms); None = unsichtbar
    fn model_now(&self, i: usize, j: usize) -> Option<(Transform3D, [f32; 4], f64, f64)> {
        let inst = &self.insts[i];
        let prog = &self.templates[inst.tpl].prog;
        let def = prog.models.get(j)?;
        if !inst.shown || inst.eff_alpha <= HIDE_ALPHA as f64 || (inst.eff_fading && def.has(EL_NO_FADE))
            || self.templates[inst.tpl].off(elmap::MODEL, j) {
            return None;
        }
        let global_loop = if inst.once { NO_LOOP_MS } else { prog.global_loop } as f64;
        let (local, c, action_ms, span) = model_state(def, inst.time_ms, global_loop)?;
        let k = inst.tint;
        Some((inst.world * local, [c[0] * k[0], c[1] * k[1], c[2] * k[2], c[3] * inst.eff_alpha as f32], action_ms, span))
    }

    // Modelle einer Instanz: auf der Grafikkarte (G5) nur ihre Daten ins ModelSet, sonst der Halter-Knoten (S3d: fw_apply)
    fn tick_models(&mut self, i: usize, cam: Option<Vector3>, frustum: &[Plane]) {
        let t = self.insts[i].tpl;
        let near = self.insts[i].world.origin;
        let range = self.model_shadow_range;
        for j in 0..self.templates[t].model_sets.len() {
            if self.templates[t].model_sets[j].is_none() {
                continue;
            }
            let Some((world, color, action, el)) = self.model_now(i, j) else {
                continue;
            };
            if let Some(set) = self.templates[t].model_sets[j].as_mut() {
                // wer Schatten wirft, bleibt außerhalb des Bilds nur in der Nähe
                let cull = set.cull || cam.is_some_and(|c| c.distance_to(near) > range);
                set.push(&world, color, action, el, cam, if cull { frustum } else { &[] });
            }
        }
        if self.insts[i].models.iter().all(|m| m.is_none()) {
            return;
        }
        let world = self.insts[i].world;
        let nodes = std::mem::take(&mut self.insts[i].models);
        for (j, slot) in nodes.iter().enumerate() {
            let Some(n) = slot else {
                continue;
            };
            if !n.is_instance_valid() {
                continue;
            }
            let mut n = n.clone();
            let def = &self.templates[t].prog.models[j];
            let global_loop = if self.insts[i].once { NO_LOOP_MS } else { self.templates[t].prog.global_loop } as f64;
            match (self.model_now(i, j), model_state(def, self.insts[i].time_ms, global_loop)) {
                (Some((_, c, action_ms, span)), Some((local, ..))) => {
                    let color = Color::from_rgba(c[0], c[1], c[2], c[3]);
                    n.call("fw_apply", &[world.to_variant(), local.to_variant(), color.to_variant(), action_ms.to_variant(),
                        span.to_variant()]);
                }
                _ => {
                    if n.is_visible() {
                        n.set_visible(false);
                    }
                }
            }
        }
        self.insts[i].models = nodes;
    }

    fn take_player(&mut self, two_d: bool) -> Player {
        if two_d {
            if let Some(p) = self.p2_pool.pop() {
                return Player::P2(p);
            }
            let p = sound::make_2d(&self.sound_bus);
            self.base_mut().add_child(&p.clone().upcast::<Node>());
            self.players_made += 1;
            Player::P2(p)
        } else {
            if let Some(p) = self.p3_pool.pop() {
                return Player::P3(p);
            }
            let p = sound::make_3d(&self.sound_bus);
            self.base_mut().add_child(&p.clone().upcast::<Node>());
            self.players_made += 1;
            Player::P3(p)
        }
    }

    fn free_player(&mut self, so: &mut SoundSlot) {
        if let Some(mut p) = so.player.take() {
            p.stop();
            match p {
                Player::P3(mut x) => {
                    x.set_stream(Gd::<AudioStream>::null_arg()); // die Datei nicht im Vorrat festhalten
                    self.p3_pool.push(x)
                }
                Player::P2(mut x) => {
                    x.set_stream(Gd::<AudioStream>::null_arg());
                    self.p2_pool.push(x)
                }
            }
        }
    }

    // Zuhörer wie bei AudioStreamPlayer3D: AudioListener3D des Viewports, sonst die Kamera
    fn listener_position(&self) -> Option<Vector3> {
        if let Some(vp) = self.base().get_viewport() {
            if let Some(l) = vp.get_audio_listener_3d() {
                if l.is_inside_tree() {
                    return Some(l.get_global_position());
                }
            }
        }
        self.camera_position()
    }

    // DummyEle: Kopien der Unter-GFX an den lebenden Partikeln (gfx_dummy_particles.gd tick / _tick_instances "container")
    // Außerhalb des Bildes (Kugel mit der gelernten Reichweite der Kopien, erst wenn sie und die Unter-GFX gelernt sind) rechnet
    // sie die Partikel nicht und blendet die Kopien aus - alles hängt nur an der Uhr, beim Wiedereintritt stimmt es sofort.
    // -> Zahl der gezeigten Kopien
    fn drive_dummies(&mut self, i: usize, frustum: &[Plane]) -> usize {
        let cam = self.camera_position();
        let dk = std::mem::take(&mut self.insts[i].dkids);
        let mut births = std::mem::take(&mut self.insts[i].births);
        let dcopy = std::mem::take(&mut self.insts[i].dcopy);
        let mut count = 0;
        let p = &self.insts[i];
        let (t, time, once, world, alpha, shown, fading) = (p.tpl, p.time_ms, p.once, p.world, p.eff_alpha, p.shown, p.eff_fading);
        let mute = p.mute;
        let learned = {
            let tp = &self.templates[t];
            tp.dummy_learned_ms >= tp.learn_need && tp.dummy_reach > 0.0 && dk.iter().all(|slots| slots.first().map(|&k| {
                let st = &self.templates[self.insts[k].tpl];
                st.learned_ms >= st.learn_need && st.radius > 0.0
            }).unwrap_or(true))
        };
        if learned && !frustum.is_empty() {
            let r = self.templates[t].dummy_reach * CULL_GROW * max_scale(&world) + CULL_MARGIN;
            if frustum.iter().any(|pl| pl.distance_to(world.origin) > r) {
                for slots in &dk {
                    for &k in slots {
                        self.insts[k].shown = false;
                    }
                }
                self.insts[i].dkids = dk;
                self.insts[i].births = births;
                self.insts[i].dcopy = dcopy;
                return 0;
            }
        }
        let has_trail = self.templates[t].trail_step_ms > 0.0;
        if has_trail {
            relative_trail(&self.insts[i].hist, time, &world, &mut self.trail);
        }
        let tpl = &self.templates[t];
        let global_loop = if once { NO_LOOP_MS } else { tpl.prog.global_loop };
        let parent_scale = world.basis.col_a().length();
        let insts = &mut self.insts;
        let templates = &self.templates;
        let sets = &mut self.copy_sets;
        let trail = if has_trail { Some(&self.trail) } else { None };
        let mut reach = 0.0f32;
        for (n, slots) in dk.iter().enumerate() {
            let (pj, cj) = tpl.dummy_elems[n];
            let part = &tpl.prog.particles[pj];
            let c = &tpl.prog.containers[cj];
            let off = tpl.off(elmap::PARTICLE, pj) || tpl.off(elmap::CONTAINER, cj);
            for &k in slots {
                insts[k].shown = false;
                insts[k].eff_fading = fading;
                insts[k].mute = mute || off;
            }
            let mut set = dcopy[n].map(|k| &mut sets[k]);
            let st = tpl.subs.as_ref().and_then(|s| s[cj]);
            let Some(st) = st.filter(|_| shown && !off && (!slots.is_empty() || set.is_some()) && !(fading && part.has(EL_NO_FADE))) else {
                continue;
            };
            let set_reach = set.as_ref().map(|s| s.reach).unwrap_or(0.0);
            let sub_radius = templates[st].radius.max(1.0);
            let sub = &templates[st].prog;
            let speed = c.play_speed as f64 * sub.play_speed as f64;
            let (sub_alpha, sub_scale) = (sub.default_alpha as f64, sub.default_scale);
            let (sub_flags, sub_head) = (sub.head_flags, &sub.head);
            let gscale = c.cflags & CO_GSCALE != 0;
            let element = c.cflags & CO_ELEMENT != 0;
            let Some((_, t_now, emitted, en)) = peval::emission(part, time as f32, global_loop) else {
                continue;
            };
            // der Emitter vor 20 ms (Flugrichtung) ist der von jetzt: BindEle (wie peval.rs particle_quads) oder er steht still
            let still = part.pa(PA_BIND_ELE) || crate::ptrail::fixed(part);
            for (slot, born) in births[n].iter_mut().enumerate() {
                let Some((e_idx, age, t_emit)) = peval::slot_particle(part, slot as u32, t_now, emitted) else {
                    continue;
                };
                if born.0 != e_idx || born.1.is_none() {
                    *born = (e_idx, Some(peval::birth(part, e_idx, t_emit)));
                }
                let Some(birth) = &born.1 else {
                    continue;
                };
                let pt = peval::grown(part, birth, age, &en, false, trail);
                let a = (pt.col[3] as f64 * pt.k_alpha as f64 * alpha).clamp(0.0, 1.0) * sub_alpha;
                let v3 = |v: [f32; 3]| Vector3::new(v[0], v[1], v[2]);
                let basis = if part.pa(PA_FACING) {
                    let prev = (age - 0.02).max(0.0);
                    let en_prev = if still { en } else { peval::emitter_state(part, t_emit + prev) };
                    let o = peval::grown(part, birth, prev, &en_prev, true, trail);
                    let md = v3(pt.pos) - v3(o.pos);
                    facing_basis(if md.length() > 0.000001 { md } else { v3(pt.move_dir) })
                } else {
                    let (x, y) = (v3(pt.ax_x), v3(pt.ax_y));
                    if x.length() > 0.000001 && y.length() > 0.000001 {
                        let (nx, ny) = (x.normalized(), y.normalized());
                        Basis::from_cols(nx, ny, nx.cross(ny))
                    } else {
                        Basis::IDENTITY
                    }
                };
                let mut s = pt.size * sub_scale;
                if element {
                    // Ring / Modell (TickDummy matPar): Keypoint-Scale des Emitters nur gebunden oder mit Facing, der Maßstab
                    // der GFX nicht an ungebundenen Partikeln ohne Facing
                    if part.pa(PA_FACING) || part.pa(PA_BIND) {
                        s *= pt.k_scale;
                    } else if parent_scale.abs() > 0.000001 {
                        s /= parent_scale;
                    }
                } else if !gscale && parent_scale.abs() > 0.000001 {
                    s /= parent_scale;
                }
                reach = reach.max(v3(pt.pos).length() + s.abs() * sub_radius);
                let mut at = world * Transform3D::new(Basis::from_cols(basis.col_a() * s, basis.col_b() * s, basis.col_c() * s),
                    v3(pt.pos));
                // Kopf der Kopie (S3a): NoChangeDir, FaceToViewer, FadeByDist ersetzt das Alpha von außen
                let mut a = a;
                if sub_flags & HEAD_NO_DIR != 0 {
                    head::no_dir(&mut at);
                }
                if let Some(c) = cam {
                    if sub_flags & HEAD_FACE != 0 {
                        head::face(&mut at, c);
                    }
                    if sub_flags & HEAD_FADE != 0 {
                        a = head::fade_alpha(sub_head, c.distance_to(at.origin)) * sub_alpha;
                    }
                }
                let tint = if element { [pt.col[0], pt.col[1], pt.col[2]] } else { [1.0; 3] };
                let ms = age as f64 * 1000.0 * speed;
                let on = a > HIDE_ALPHA as f64; // A3DGFXEx::Render: so durchsichtig gar nicht
                count += on as usize;
                if let (Some(set), true) = (&mut set, on) {
                    set.frames.extend_from_slice(&copies::frame(&at, ms as f32, a as f32, tint, fading));
                    copies::grow(&mut set.lo, &mut set.hi, at.origin, set_reach * max_scale(&at) + 0.01);
                }
                if let Some(&k) = slots.get(slot) {
                    let kid = &mut insts[k];
                    kid.world = at;
                    if element {
                        kid.tint = tint;
                    }
                    kid.time_ms = ms;
                    kid.eff_alpha = a;
                    kid.shown = on;
                }
            }
        }
        self.insts[i].dkids = dk;
        self.insts[i].births = births;
        self.insts[i].dcopy = dcopy;
        let tm = &mut self.templates[t];
        tm.dummy_reach = tm.dummy_reach.max(reach);
        tm.dummy_learned_ms = tm.dummy_learned_ms.max(time);
        count
    }

    // Container: Lage, Zeit und Alpha der Kind-Instanzen aus dem Zustand der Instanz i (gfx_container_200.gd apply_time)
    fn drive_kids(&mut self, i: usize) {
        let kids = std::mem::take(&mut self.insts[i].kids);
        let p = &self.insts[i];
        let (t, time, world, alpha, shown, fading, mute) = (p.tpl, p.time_ms, p.world, p.eff_alpha, p.shown, p.eff_fading, p.mute);
        if p.idle {
            // läuft der eigene Container nicht, laufen die Unter-GFX auch nicht (A3DGFXContainer::TickAnimation tickt sie
            // dann nicht) - sonst stünden sie mit der Lage von vorher im Ursprung (Speichen im Runenring)
            for &k in kids.iter().filter(|&&k| k != NO_KID) {
                self.insts[k].shown = false;
                self.insts[k].idle = true;
            }
            self.insts[i].kids = kids;
            return;
        }
        let global_loop = if p.once { NO_LOOP_MS } else { self.templates[t].prog.global_loop } as f64;
        for (j, &k) in kids.iter().enumerate() {
            if k == NO_KID {
                continue;
            }
            let c = &self.templates[t].prog.containers[j];
            let sub = &self.templates[self.insts[k].tpl].prog;
            let off = self.templates[t].off(elmap::CONTAINER, j);
            let kid = &mut self.insts[k];
            kid.eff_fading = fading;
            kid.mute = mute || off;
            if fading && c.has(EL_NO_FADE) {
                kid.shown = false; // CanDoFadeOut 0 (gfx_data_node.gd start_fade_out)
                continue;
            }
            let Some((st, sub_ms)) = container_state(c, time, global_loop) else {
                kid.shown = false; // vor StartTime, in der RepeatDelay-Pause, nach dem Ende
                kid.idle = true;
                continue;
            };
            kid.idle = false;
            let sc = st.scale * sub.default_scale as f64;
            if sc.abs() < 0.000001 {
                kid.shown = false;
                continue;
            }
            kid.world = world * container_xform(&st, sc as f32);
            if sub.head_flags & HEAD_NO_DIR != 0 {
                head::no_dir(&mut kid.world); // NoChangeDir der Unter-GFX: sie folgt nur Lage und Scale
            }
            kid.time_ms = sub_ms * c.play_speed as f64 * sub.play_speed as f64;
            kid.eff_alpha = st.color[3] * alpha;
            kid.shown = shown && !off && kid.eff_alpha > HIDE_ALPHA as f64; // A3DGFXEx::Render: so durchsichtig gar nicht
        }
        self.insts[i].kids = kids;
    }

    // RenderingServer-Licht für ein Licht-Element (aus dem Vorrat derselben Lichtart oder neu), Werte wie create_id_130.gd
    fn take_light(&mut self, l: &Light, scenario: Rid) -> LightSlot {
        let mut rs = RenderingServer::singleton();
        let slot = match self.light_pool.iter().position(|s| s.kind == l.kind) {
            Some(k) => self.light_pool.swap_remove(k),
            None => {
                let light = match l.kind {
                    LI_SPOT => rs.spot_light_create(),
                    LI_DIRECTIONAL => rs.directional_light_create(),
                    _ => rs.omni_light_create(),
                };
                rs.light_set_shadow(light, false);
                rs.light_set_bake_mode(light, LightBakeMode::DISABLED);
                let inst = rs.instance_create2(light, scenario);
                self.lights_made += 1;
                LightSlot { kind: l.kind, light, inst, state: LightState::default(), xform: Transform3D::IDENTITY, visible: true,
                    fresh: true }
            }
        };
        if l.kind != LI_DIRECTIONAL {
            rs.light_set_param(slot.light, LightParam::RANGE, l.range);
            rs.light_set_param(slot.light, LightParam::ATTENUATION, l.decay);
        }
        if l.kind == LI_SPOT {
            rs.light_set_param(slot.light, LightParam::SPOT_ANGLE, l.spot_angle);
            rs.light_set_param(slot.light, LightParam::SPOT_ATTENUATION, l.spot_att);
        }
        rs.light_set_param(slot.light, LightParam::SPECULAR, l.specular);
        rs.instance_set_visible(slot.inst, false);
        LightSlot { visible: false, fresh: true, state: LightState::default(), ..slot }
    }

    // Ebenen des Kamera-Kegels (Normalen nach außen), leer ohne Kamera
    fn frustum(&self) -> Vec<Plane> {
        let cam = match &self.camera {
            Some(c) if c.is_instance_valid() => Some(c.clone()),
            _ => self.base().get_viewport().and_then(|v| v.get_camera_3d()),
        };
        match cam.filter(|c| c.is_inside_tree()) {
            Some(c) => c.get_frustum().iter_shared().collect(),
            None => Vec::new(),
        }
    }

    fn camera_transform(&self) -> Option<Transform3D> {
        let cam = match &self.camera {
            Some(c) if c.is_instance_valid() => Some(c.clone()),
            _ => self.base().get_viewport().and_then(|v| v.get_camera_3d()),
        };
        cam.filter(|c| c.is_inside_tree()).map(|c| c.get_global_transform())
    }

    fn camera_position(&self) -> Option<Vector3> {
        self.camera_node().map(|c| c.get_global_position())
    }

    fn camera_node(&self) -> Option<Gd<Camera3D>> {
        let cam = match &self.camera {
            Some(c) if c.is_instance_valid() => Some(c.clone()),
            _ => self.base().get_viewport().and_then(|v| v.get_camera_3d()),
        };
        cam.filter(|c| c.is_inside_tree())
    }
}

// Lage einer Bindung: Some(Some(Lage)) neu, Some(None) unverändert (Welt), None = gebundener Knoten weg
fn locate(b: &Bind) -> Option<Option<Transform3D>> {
    match b {
        Bind::World => Some(None),
        Bind::Node(n, local) => {
            if n.is_instance_valid() && n.is_inside_tree() {
                Some(Some(n.get_global_transform() * *local))
            } else {
                None
            }
        }
        Bind::Bone(sk, bone, local) => bone_world(sk, *bone).map(|w| Some(w * *local)),
    }
}

// Gebundener Knoten sichtbar (wie ein Kind-Knoten: unsichtbarer Vater -> unsichtbar)? Welt: immer
fn bound_visible(b: &Bind) -> bool {
    match b {
        Bind::World => true,
        Bind::Node(n, _) => n.is_instance_valid() && n.is_visible_in_tree(),
        Bind::Bone(sk, _, _) => sk.is_instance_valid() && sk.is_visible_in_tree(),
    }
}

fn bone_world(sk: &Gd<Skeleton3D>, bone: i32) -> Option<Transform3D> {
    if !sk.is_instance_valid() || !sk.is_inside_tree() || bone < 0 || bone >= sk.get_bone_count() {
        return None;
    }
    Some(sk.get_global_transform() * sk.get_bone_global_pose(bone))
}

// Flächen einer Instanz in ihre Bündel schreiben (Ecken in Weltkoordinaten)
#[allow(clippy::too_many_arguments)]
// -> weiteste gezeichnete Ecke vom Ursprung der GFX (Raum der GFX; G2)
fn fill(tpl: &Template, batches: &mut [Batch], cost: &mut Cost, quad: &mut Quad, time_ms: f64, once: bool, alpha: f64, fading: bool,
        world: Transform3D, cam: Option<Vector3>, pcam: &Cam, scale: f32, trail: Option<&Trail>, tint: [f32; 3],
        ltn_ends: &[(u32, u8, Vector3)], copy: bool) -> f32 {
    let mut ext = 0.0f32;
    if tpl.elem_batch.is_empty() {
        return ext;
    }
    let gfx_alpha = alpha as f32; // schon mit DefaultAlpha (oberste Instanz) bzw. dem Alpha des Containers
    if gfx_alpha <= HIDE_ALPHA {
        return ext; // A3DGFXEx::Render: so durchsichtig zeichnet die GFX gar nicht
    }
    let local = |p: &[f32; 3]| (p[0] * p[0] + p[1] * p[1] + p[2] * p[2]).sqrt();
    let origin = world.origin;
    let inv_scale = 1.0 / scale.max(0.000001);
    let cam_local = match cam {
        Some(c) => {
            let l = world.affine_inverse() * c;
            [l.x, l.y, l.z]
        }
        None => [0.0, 0.0, 10.0],
    };
    let global_loop = if once { NO_LOOP_MS } else { tpl.prog.global_loop };
    // Kopie an einem Partikel: ihre Decals zeichnet der Shader (CopySet)
    let decals: &[crate::program::Decal] = if copy { &[] } else { &tpl.prog.decals };
    let c0 = if decals.is_empty() { None } else { cost.start() };
    for (e, d) in decals.iter().enumerate() {
        let Some(Some(b)) = tpl.elem_batch.get(e) else {
            continue;
        };
        if (fading && d.has(EL_NO_FADE)) || tpl.off(elmap::DECAL, e) {
            continue;
        }
        eval::evaluate(d, time_ms as f32, global_loop, cam_local, quad);
        if !quad.visible {
            continue;
        }
        quad.color[3] *= gfx_alpha;
        for k in 0..quad.corners {
            ext = ext.max(local(&quad.pos[k]));
        }
        batches[*b].push(quad, &world);
    }
    cost.stop(c0, COST_DECAL, decals.len());
    let c0 = if tpl.elem_batch.iter().skip(tpl.prog.decals.len()).any(|b| b.is_some()) { cost.start() } else { None };
    // Partikel (C2a): Vierecke schon in Weltkoordinaten (mit GPU-Partikeln, G3: emit_rows)
    let nd = tpl.prog.decals.len();
    for (j, part) in tpl.prog.particles.iter().enumerate() {
        if tpl.gpu {
            break;
        }
        let Some(Some(b)) = tpl.elem_batch.get(nd + j) else {
            continue;
        };
        if (fading && part.has(EL_NO_FADE)) || tpl.off(elmap::PARTICLE, j) {
            continue;
        }
        let batch = &mut batches[*b];
        peval::particle_quads(part, time_ms as f32, global_loop, &world, pcam, gfx_alpha, trail, quad, &mut |q: &Quad| {
            for k in 0..4 {
                let d = Vector3::new(q.pos[k][0], q.pos[k][1], q.pos[k][2]) - origin;
                ext = ext.max(d.length() * inv_scale);
            }
            batch.push(q, &Transform3D::IDENTITY);
        });
    }
    // Ringe 140 (G8a): Vierecke im Raum der GFX
    let nr = nd + tpl.prog.particles.len();
    for (j, r) in tpl.prog.rings.iter().enumerate() {
        let Some(Some(b)) = tpl.elem_batch.get(nr + j) else {
            continue;
        };
        if (fading && r.has(EL_NO_FADE)) || tpl.off(elmap::RING, j) {
            continue;
        }
        let batch = &mut batches[*b];
        ring::ring_quads(r, time_ms as f32, global_loop, gfx_alpha, tint, quad, &mut |q: &Quad| {
            for k in 0..4 {
                ext = ext.max(local(&q.pos[k]));
            }
            batch.push(q, &world);
        });
    }
    // Bänder 110: Vierecke im Raum der GFX (Bind 0 mit der Lage-Geschichte)
    let nb = nr + tpl.prog.rings.len();
    let axes = if tpl.prog.grids.is_empty() && tpl.prog.ribbons.is_empty() { [[0.0; 3]; 2] } else { crate::grid::cam_axes(&world, pcam) };
    for (j, rb) in tpl.prog.ribbons.iter().enumerate() {
        let Some(Some(b)) = tpl.elem_batch.get(nb + j) else {
            continue;
        };
        if tpl.off(elmap::RIBBON, j) {
            continue;
        }
        if rb.rflags & RB_DUMMY != 0 {
            // Bänder an den Partikeln eines Elements (S3h): mit ihm sichtbar
            let part = &tpl.prog.particles[rb.emitter as usize];
            if fading && part.has(EL_NO_FADE) {
                continue;
            }
            let batch = &mut batches[*b];
            crate::ptrail::trail_quads(rb, part, time_ms as f32, global_loop, scale, gfx_alpha, trail, quad, &mut |q: &Quad| {
                for k in 0..4 {
                    ext = ext.max(local(&q.pos[k]));
                }
                batch.push(q, &world);
            });
            continue;
        }
        if fading && rb.has(EL_NO_FADE) {
            continue;
        }
        let batch = &mut batches[*b];
        crate::draw::own_ribbon_quads(rb, time_ms as f32, global_loop, scale, &axes, gfx_alpha, trail, quad, &mut |q: &Quad| {
            for k in 0..4 {
                ext = ext.max(local(&q.pos[k]));
            }
            batch.push(q, &world);
        });
    }
    // Gitter 210: Vierecke im Raum der GFX
    let ng = nb + tpl.prog.ribbons.len();
    for (j, gd) in tpl.prog.grids.iter().enumerate() {
        let Some(Some(b)) = tpl.elem_batch.get(ng + j) else {
            continue;
        };
        if (fading && gd.has(EL_NO_FADE)) || tpl.off(elmap::GRID, j) {
            continue;
        }
        let batch = &mut batches[*b];
        crate::grid::grid_quads(gd, time_ms as f32, global_loop, cam_local, &axes, gfx_alpha, quad, &mut |q: &Quad| {
            for k in 0..4 {
                ext = ext.max(local(&q.pos[k]));
            }
            batch.push(q, &world);
        });
    }
    // Blitze 150 / 152 (S3c): Vierecke im Raum der GFX (gerade Blitze: Ausschlag in m der Welt)
    let nl = nb + tpl.prog.ribbons.len() + tpl.prog.grids.len();
    let g_scale = world.basis.col_a().length();
    for (j, lt) in tpl.prog.lightnings.iter().enumerate() {
        let Some(Some(b)) = tpl.elem_batch.get(nl + j) else {
            continue;
        };
        if (fading && lt.has(EL_NO_FADE)) || tpl.off(elmap::LIGHTNING, j) {
            continue;
        }
        let batch = &mut batches[*b];
        let ends = given_ends(lt, ltn_ends, &world);
        crate::ltn::lightning_quads(lt, time_ms as f32, global_loop, cam_local, g_scale, gfx_alpha, ends, quad, &mut |q: &Quad| {
            for k in 0..4 {
                ext = ext.max(local(&q.pos[k]));
            }
            batch.push(q, &world);
        });
    }
    cost.stop(c0, COST_OTHER, 1);
    ext
}

// G3: je aktivem Partikel-Element der Instanz eine Zeile der Emitter-Tabelle in sein Bündel (Aufbau: gpu.rs), dazu einmal
// die Lage-Geschichte; reach = Radius der Hülle in der Welt
#[allow(clippy::too_many_arguments)]
fn emit_rows(tpl: &Template, pbatches: &mut [PBatch], trail_data: &mut Vec<[f32; 4]>, trail_at: &mut Option<(f32, f32)>, time_ms: f64,
             once: bool, alpha: f64, fading: bool, world: &Transform3D, trail: Option<&Trail>, reach: f32) {
    let gfx_alpha = alpha as f32;
    if gfx_alpha <= HIDE_ALPHA {
        return;
    }
    let global_loop = if once { NO_LOOP_MS } else { tpl.prog.global_loop };
    let g_scale = world.basis.col_a().length();
    let rows = world.basis.rows;
    let o = world.origin;
    for (j, part) in tpl.prog.particles.iter().enumerate() {
        let Some(Some(b)) = tpl.elem_pbatch.get(j) else {
            continue;
        };
        if (fading && part.has(EL_NO_FADE)) || tpl.off(elmap::PARTICLE, j) {
            continue;
        }
        let Some((v_time, t_now, emitted, en)) = peval::emission(part, time_ms as f32, global_loop) else {
            continue;
        };
        if emitted < 1.0 {
            continue;
        }
        let (toff, tn) = history(trail.filter(|_| !part.pa(crate::program::PA_BIND)), trail_data, trail_at);
        let pb = &mut pbatches[*b];
        pb.rows.extend_from_slice(&[
            [pb.slots as f32, tpl.prog_off[j] as f32, part.pool as f32, toff],
            [v_time, t_now, emitted - 1.0, gfx_alpha],
            [rows[0].x, rows[0].y, rows[0].z, o.x],
            [rows[1].x, rows[1].y, rows[1].z, o.y],
            [rows[2].x, rows[2].y, rows[2].z, o.z],
            [en.pos[0], en.pos[1], en.pos[2], en.scale],
            en.rot,
            [en.rad, en.alpha, g_scale, tn],
        ]);
        pb.slots += part.pool as usize;
        pb.grow_bounds(o, reach);
    }
}

// Lage-Geschichte der Instanz in der Emitter-Tabelle (je Instanz und Bild höchstens einmal) -> (lokaler Versatz, Proben), ohne
// Geschichte (-1, 0)
fn history(trail: Option<&Trail>, data: &mut Vec<[f32; 4]>, at: &mut Option<(f32, f32)>) -> (f32, f32) {
    let Some(tr) = trail.filter(|t| t.n > 1) else {
        return (-1.0, 0.0);
    };
    *at.get_or_insert_with(|| {
        let first = data.len() as f32;
        for k in 1..tr.n {
            data.push([tr.off[k][0], tr.off[k][1], tr.off[k][2], tr.age[k]]);
            data.push(tr.rot[k]);
        }
        (first, tr.n as f32)
    })
}

// G5: je sichtbarem Band 110 der Instanz eine Zeile in sein Bündel -> weitester Punkt vom Ursprung der GFX (Raum der GFX, Kugel
// um alle Stücke; Bind 0 an jeder Lage der Geschichte innerhalb der SegLife)
#[allow(clippy::too_many_arguments)]
fn ribbon_rows(tpl: &Template, pbatches: &mut [PBatch], trail_data: &mut Vec<[f32; 4]>, trail_at: &mut Option<(f32, f32)>, time_ms: f64,
               once: bool, alpha: f64, fading: bool, world: &Transform3D, trail: Option<&Trail>, scale: f32) -> f32 {
    let gfx_alpha = alpha as f32;
    if gfx_alpha <= HIDE_ALPHA {
        return 0.0;
    }
    let mut ext = 0.0f32;
    let global_loop = if once { NO_LOOP_MS } else { tpl.prog.global_loop };
    for (j, (r, slot)) in tpl.prog.ribbons.iter().zip(tpl.ribbon_pbatch.iter()).enumerate() {
        let Some(RibbonSlot { batch, off, center: c, radius: rad, step, from }) = slot else {
            continue;
        };
        if r.rflags & RB_DUMMY != 0 || (fading && r.has(EL_NO_FADE)) || tpl.off(elmap::RIBBON, j) {
            continue; // Bänder an Partikeln: trail_rows
        }
        let trail = trail.filter(|t| r.rflags & RB_WORLD != 0 && t.n > 1);
        let step = crate::ribbon::draw_step(r, Some(*step), trail.is_some());
        let Some(w) = crate::ribbon::window(r, time_ms as f32, global_loop, step, *from) else {
            continue;
        };
        let hist = history(trail, trail_data, trail_at);
        let pb = &mut pbatches[*batch];
        pb.rows.extend_from_slice(&gpu::ribbon_row(&w, step, crate::ribbon::uv_map(r, w.t_el), pb.slots, *off, gfx_alpha, hist, world));
        pb.slots += w.inner + 1;
        pb.grow_bounds(*world * *c, rad * scale + 0.01);
        ext = ext.max(c.length() + rad);
        if let Some(t) = trail {
            for k in 1..t.n {
                let q = t.rot[k];
                let p = Quaternion::new(q[0], q[1], q[2], q[3]).normalized() * *c + Vector3::new(t.off[k][0], t.off[k][1], t.off[k][2]);
                pb.grow_bounds(*world * p, rad * scale + 0.01);
                ext = ext.max(p.length() + rad);
                if t.age[k] * 1000.0 >= r.seg_life {
                    break;
                }
            }
        }
    }
    ext
}

// G5: je Element mit Bändern an seinen Partikeln eine Zeile; reach = Radius der Hülle in der Welt (particle_reach)
#[allow(clippy::too_many_arguments)]
fn trail_rows(tpl: &Template, pbatches: &mut [PBatch], trail_data: &mut Vec<[f32; 4]>, trail_at: &mut Option<(f32, f32)>, time_ms: f64,
              once: bool, alpha: f64, fading: bool, world: &Transform3D, trail: Option<&Trail>, scale: f32, reach: f32) {
    let gfx_alpha = alpha as f32;
    if gfx_alpha <= HIDE_ALPHA {
        return;
    }
    let global_loop = if once { NO_LOOP_MS } else { tpl.prog.global_loop };
    for (j, (r, slot)) in tpl.prog.ribbons.iter().zip(tpl.ribbon_pbatch.iter()).enumerate() {
        let Some(RibbonSlot { batch: b, off, .. }) = slot.filter(|_| r.rflags & RB_DUMMY != 0) else {
            continue;
        };
        let part = &tpl.prog.particles[r.emitter as usize];
        if (fading && part.has(EL_NO_FADE)) || tpl.off(elmap::RIBBON, j) {
            continue; // mit seinem Emitter sichtbar
        }
        let Some((_, t_now, emitted, en)) = peval::emission(part, time_ms as f32, global_loop) else {
            continue;
        };
        if emitted < 1.0 {
            continue;
        }
        let trail = trail.filter(|t| t.n > 1);
        let hist = history(trail, trail_data, trail_at);
        let fine = trail.is_some() || crate::ptrail::bends(part);
        let quads = (part.pool as usize).min(emitted as usize) * crate::ptrail::pieces(r, part, fine);
        let pb = &mut pbatches[b];
        pb.rows.extend_from_slice(&gpu::trail_row(t_now, emitted, &en, pb.slots, quads, off, gfx_alpha, scale, hist, world));
        pb.slots += quads;
        pb.grow_bounds(world.origin, reach);
    }
}

// G5: je aktivem Ring der Instanz eine Zeile der Emitter-Tabelle (gpu.rs ring_row) -> weitester Punkt vom Ursprung
#[allow(clippy::too_many_arguments)]
fn ring_rows(tpl: &Template, pbatches: &mut [PBatch], time_ms: f64, once: bool, alpha: f64, fading: bool, world: &Transform3D,
             tint: [f32; 3], scale: f32) -> f32 {
    let gfx_alpha = alpha as f32;
    if gfx_alpha <= HIDE_ALPHA {
        return 0.0;
    }
    let mut ext = 0.0f32;
    let global_loop = if once { NO_LOOP_MS } else { tpl.prog.global_loop };
    for (j, (r, b)) in tpl.prog.rings.iter().zip(tpl.ring_pbatch.iter()).enumerate() {
        let Some(b) = b else {
            continue;
        };
        if (fading && r.has(EL_NO_FADE)) || tpl.off(elmap::RING, j) {
            continue;
        }
        let Some(st) = ring::ring_state(r, time_ms as f32, global_loop) else {
            continue;
        };
        let pb = &mut pbatches[*b];
        pb.rows.extend_from_slice(&gpu::ring_row(r, &st, pb.slots, gfx_alpha, tint, world));
        pb.slots += ring::max_quads(r);
        let mid = Vector3::new(st.pos[0] as f32, st.pos[1] as f32, st.pos[2] as f32);
        let rad = gpu::ring_reach(r, &st);
        pb.grow_bounds(*world * mid, rad * scale + 0.01);
        ext = ext.max(mid.length() + rad);
    }
    ext
}

// Endpunkte eines geraden Blitzes vom Spiel (ID_PARAM_LTN_POS1 / 2): Orte in der Welt -> Raum der GFX, mit Pos1Enable /
// Pos2Enable ohne Keypoint-Lage; None = StartPos / EndPos der Datei
fn given_ends(lt: &crate::program::Lightning, ends: &[(u32, u8, Vector3)], world: &Transform3D) -> Option<([f32; 3], [f32; 3])> {
    if !lt.lt(crate::program::LT_EXT_POS) || !ends.iter().any(|e| e.0 == lt.name) {
        return None;
    }
    let inv = world.affine_inverse();
    let mut out = (lt.start_pos, lt.end_pos);
    for e in ends.iter().filter(|e| e.0 == lt.name) {
        let p = inv * e.2;
        *(if e.1 == 0 { &mut out.0 } else { &mut out.1 }) = [p.x, p.y, p.z];
    }
    Some(out)
}

// G5: je sichtbarem Blitz der Instanz eine Zeile der Emitter-Tabelle und seine Punkte (gpu.rs ltn_row, ltn_data) -> weitester
// Punkt vom Ursprung der GFX (Raum der GFX)
#[allow(clippy::too_many_arguments)]
fn ltn_rows(tpl: &Template, t: usize, pbatches: &mut [PBatch], data: &mut Vec<[f32; 4]>, paths: &mut gpu::PathCache, time_ms: f64,
            once: bool, alpha: f64, fading: bool, world: &Transform3D, cam: Option<Vector3>, scale: f32, ends: &[(u32, u8, Vector3)]) -> f32 {
    let gfx_alpha = alpha as f32;
    if gfx_alpha <= HIDE_ALPHA {
        return 0.0;
    }
    let mut ext = 0.0f32;
    let global_loop = if once { NO_LOOP_MS } else { tpl.prog.global_loop };
    let g_scale = world.basis.col_a().length();
    let mut view: Option<[f32; 3]> = None; // Kamera im Raum der GFX
    for (j, (lt, b)) in tpl.prog.lightnings.iter().zip(tpl.ltn_pbatch.iter()).enumerate() {
        let Some(b) = b else {
            continue;
        };
        if (fading && lt.has(EL_NO_FADE)) || tpl.off(elmap::LIGHTNING, j) {
            continue;
        }
        let Some(st) = crate::ltn::ltn_state(lt, time_ms as f32, global_loop, g_scale, given_ends(lt, ends, world)) else {
            continue;
        };
        let cam_local = *view.get_or_insert_with(|| {
            let l = cam.map(|c| world.affine_inverse() * c).unwrap_or(Vector3::new(0.0, 0.0, 10.0));
            [l.x, l.y, l.z]
        });
        let path = paths.get(t, j, lt, &st);
        let pb = &mut pbatches[*b];
        pb.rows.extend_from_slice(&gpu::ltn_row(lt, &st, pb.slots, data.len(), gfx_alpha, world));
        pb.slots += st.pairs - 1;
        gpu::ltn_data(lt, &st, path, cam_local, data);
        let (mid, rad) = gpu::ltn_sphere(lt, &st, path);
        pb.grow_bounds(*world * mid, rad * scale + 0.01);
        ext = ext.max(mid.length() + rad);
    }
    ext
}

// G5: je sichtbarem Gitter der Instanz eine Zeile in sein Bündel -> weitester Punkt vom Ursprung der GFX (Raum der GFX, Kugel
// um die Punkte statt jeder Ecke)
#[allow(clippy::too_many_arguments)]
fn grid_rows(tpl: &Template, pbatches: &mut [PBatch], time_ms: f64, once: bool, alpha: f64, fading: bool, world: &Transform3D,
             cam: Option<Vector3>, pcam: &Cam, scale: f32) -> f32 {
    let gfx_alpha = alpha as f32;
    if gfx_alpha <= HIDE_ALPHA {
        return 0.0;
    }
    let mut ext = 0.0f32;
    let global_loop = if once { NO_LOOP_MS } else { tpl.prog.global_loop };
    let mut view: Option<([f32; 3], [[f32; 3]; 2])> = None; // Kamera im Raum der GFX: nur für 211 und RotFromView
    for (j, (g, slot)) in tpl.prog.grids.iter().zip(tpl.grid_pbatch.iter()).enumerate() {
        let Some((b, off, c, r)) = slot else {
            continue;
        };
        if (fading && g.has(EL_NO_FADE)) || tpl.off(elmap::GRID, j) {
            continue;
        }
        let (cam_local, axes) = if g.gflags & (GR_SCREEN | GR_ROT_FROM_VIEW) != 0 {
            *view.get_or_insert_with(|| {
                let l = cam.map(|c| world.affine_inverse() * c).unwrap_or(Vector3::new(0.0, 0.0, 10.0));
                ([l.x, l.y, l.z], crate::grid::cam_axes(world, pcam))
            })
        } else {
            ([0.0; 3], [[0.0; 3]; 2])
        };
        let Some(st) = crate::grid::grid_state(g, time_ms as f32, global_loop, cam_local, &axes) else {
            continue;
        };
        let pb = &mut pbatches[*b];
        pb.rows.extend_from_slice(&gpu::grid_row(g, &st, pb.slots, *off, gfx_alpha, world));
        pb.slots += crate::grid::max_quads(g);
        let v3 = |v: [f64; 3]| Vector3::new(v[0] as f32, v[1] as f32, v[2] as f32);
        let (x, y, z) = (v3(st.m[0]), v3(st.m[1]), v3(st.m[2]));
        let mid = v3(st.o) + x * c.x + y * c.y + z * c.z;
        let rad = r * x.length().max(y.length()).max(z.length());
        pb.grow_bounds(*world * mid, rad * scale + 0.01);
        ext = ext.max(mid.length() + rad);
    }
    ext
}

// G3: weiteste Partikel-Ecke vom Ursprung der GFX (Raum der GFX), auf dem Prozessor - nur zum Lernen der Reichweite
fn particle_reach(tpl: &Template, time_ms: f64, once: bool, world: &Transform3D, scale: f32, trail: Option<&Trail>) -> f32 {
    let global_loop = if once { NO_LOOP_MS } else { tpl.prog.global_loop };
    let mut ext = 0.0f32;
    let g = scale.max(0.000001);
    for part in tpl.prog.particles.iter().filter(|q| !q.pa(PA_DUMMY)) {
        let quad = part.width.max(part.height) * if part.pa(PA_3D) { 1.0 } else { world.basis.col_a().length() / g };
        peval::for_each_particle(part, time_ms as f32, global_loop, trail, &mut |_e, _age, _t, _v, pt| {
            let d = (pt.pos[0] * pt.pos[0] + pt.pos[1] * pt.pos[1] + pt.pos[2] * pt.pos[2]).sqrt();
            ext = ext.max(d + quad * pt.size.abs() * pt.k_scale.abs());
        });
    }
    // Bänder an Partikeln (G5): dort waren die Partikel in den letzten SegLife schon, dazu die halbe Breite des Bands (die Scale
    // steckt zweimal darin, ptrail.rs) und das Stück, um das sich die GFX seitdem bewegt hat
    for r in tpl.prog.ribbons.iter().filter(|r| r.rflags & RB_DUMMY != 0) {
        let Some(part) = tpl.prog.particles.get(r.emitter as usize) else {
            continue;
        };
        let len = |v: [f32; 3]| (v[0] * v[0] + v[1] * v[1] + v[2] * v[2]).sqrt();
        let half = len(r.org1).max(len(r.org2));
        let moved = trail.map(|t| (1..t.n).map(|k| len(t.off[k])).fold(0.0f32, f32::max)).unwrap_or(0.0);
        peval::for_each_particle(part, time_ms as f32, global_loop, trail, &mut |_e, _age, _t, _v, pt| {
            let s = pt.size.abs();
            ext = ext.max(len(pt.pos) + half * s * s.max(1.0) * pt.k_scale.abs().max(1.0) + moved);
        });
    }
    ext
}

// G7: Lage in die Geschichte, wenn seit der neuesten Probe step_ms GFX-Zeit vergangen sind (oder die Zeit zurücksprang)
fn record(hist: &mut Vec<(f64, Transform3D)>, now: f64, world: Transform3D, step_ms: f64) {
    match hist.first() {
        Some((t, _)) if now - *t < step_ms && now >= *t => return,
        Some((t, _)) if now < *t => hist.clear(),
        _ => {}
    }
    hist.insert(0, (now, world));
    hist.truncate(TRAIL_N - 1);
}

// G7: Geschichte im Raum von jetzt (inverse(jetzt) * damals: Drehung ohne Maßstab, Versatz) wie gfx_world_trail.gd
fn relative_trail(hist: &[(f64, Transform3D)], now: f64, world: &Transform3D, out: &mut Trail) {
    out.clear();
    if hist.iter().all(|(_, xf)| xf == world) {
        return; // stand die ganze Zeit still: keine Geschichte nötig (wie gebunden)
    }
    let inv = world.affine_inverse();
    for (t, xf) in hist {
        let age = ((now - *t) / 1000.0) as f32;
        if age <= 0.0 {
            continue;
        }
        let d = inv * *xf;
        let q = head::ortho(&d.basis).map(|o| o.get_quaternion()).unwrap_or(Quaternion::IDENTITY);
        if !out.push(age, [q.x, q.y, q.z, q.w], [d.origin.x, d.origin.y, d.origin.z]) {
            break;
        }
    }
}

// Facing der Kopien (gfx_dummy_particles.gd _build_matrix): +Z entlang der Flugrichtung
pub(crate) fn facing_basis(dir: Vector3) -> Basis {
    if dir.length() < 0.000001 {
        return Basis::IDENTITY;
    }
    let z = dir.normalized();
    let (x, y) = if z.y.abs() > 0.999 {
        let y = z.cross(Vector3::RIGHT).normalized();
        (y.cross(z), y)
    } else {
        let x = Vector3::UP.cross(z).normalized();
        (x, z.cross(x))
    };
    Basis::from_cols(x, y, z)
}

// ModelSet aus den Angaben von fw_gfx_mesh.gd (set_model_meshes); consts = PSConst-Spuren, wenn der Shader sie braucht (eps)
fn model_set(d: &VarDictionary, loops: i32, consts: impl Fn() -> Vec<crate::program::PsTrack>) -> Option<ModelSet> {
    let mut layers = Vec::new();
    for l in d.get("layers")?.try_to::<VarArray>().ok()?.iter_shared() {
        let mut layer = gfxmodel::Layer::default();
        for s in l.try_to::<VarArray>().ok()?.iter_shared() {
            let s = s.try_to::<VarArray>().ok()?;
            layer.surfaces.push(gfxmodel::Surface::new(s.get(0)?.try_to::<Gd<Mesh>>().ok()?, s.get(1)?.try_to::<Gd<Material>>().ok()?,
                s.get(2)?.try_to::<bool>().ok()?));
        }
        layers.push(layer);
    }
    if layers.is_empty() {
        return None;
    }
    let flag = |k: &str| d.get(k).and_then(|v| v.try_to::<bool>().ok()).unwrap_or(false);
    let num = |k: &str| d.get(k).and_then(|v| v.try_to::<f64>().ok().or_else(|| v.try_to::<i64>().ok().map(|i| i as f64)));
    let has_eps = flag("eps");
    let floats = |k: &str| d.get(k).and_then(|v| v.try_to::<PackedFloat32Array>().ok()).map(|a| a.to_vec());
    let bounds = floats("bounds")?;
    if bounds.len() < 4 {
        return None;
    }
    Some(ModelSet {
        layers, times: floats("times")?, length: num("length")?, loops, bounds, sort: flag("sort"), cull: flag("cull"), eps: if has_eps { consts() } else { Vec::new() }, has_eps,
        rank: num("rank").unwrap_or(0.0).max(0.0) as usize,
    })
}

// Modell 160 zur GFX-Zeit active (gfx_model_160.gd apply_time / _action_ms): (Lage im Raum der GFX = Scale * GetTranMatrix,
// Keypoint-Farbe, Zeit der Aktion in ms); None = unsichtbar (vor StartTime, in der Pause, nach dem Ende, Scale 0, BindEle-Ziel
// aus)
// -> (Lage im Raum der GFX, Farbe, Aktionszeit ms, Elementzeit seit StartTime ms - Pixel-Shader der .sdr, S3f Teil 2)
pub(crate) fn model_state(m: &crate::program::Model, active: f64, global_loop: f64) -> Option<(Transform3D, [f32; 4], f64, f64)> {
    let (start, total) = (m.start as f64, m.total as f64);
    let t = kpeval::element_time(active, global_loop, start, total, m.repeat as f64, m.delay as f64);
    let endless = m.has(EL_ENDLESS);
    if !(endless || (t >= start && t <= total)) || m.keypoints.is_empty() {
        return None;
    }
    let span = (t - start).max(0.0);
    let mut st = kpeval::evaluate(&m.keypoints, span);
    if !crate::bind::apply(m.bind.as_deref(), &mut st, active, global_loop) {
        return None;
    }
    let s = st.scale as f32;
    if s.abs() < 0.000001 {
        return None;
    }
    let d = st.dir;
    let mut q = Quaternion::new(d[0] as f32, d[1] as f32, d[2] as f32, d[3] as f32);
    if st.rad != 0.0 {
        q = q * Quaternion::from_axis_angle(Vector3::BACK, st.rad as f32);
    }
    // eine Null-Drehung (von Hand eingetippt) hielte sonst alle Effekte an
    let mut basis = Basis::from_quaternion(if q.length_squared() > 0.0 { q.normalized() } else { Quaternion::IDENTITY });
    if m.mo(crate::program::MO_FACING) {
        if let Some(dir) = movement_dir(m, span, st.pos) {
            basis = dir_up_basis(dir, basis.col_b());
        }
    }
    let basis = basis.scaled(Vector3::new(s, s, s));
    let local = Transform3D::new(basis, Vector3::new(st.pos[0] as f32, st.pos[1] as f32, st.pos[2] as f32));
    // _action_ms: aktive Elementzeit seit dem GFX-Start (startet erst mit einem neuen Durchlauf neu, nicht bei RepeatCount)
    let action = if total <= 0.0 {
        (active - start).max(0.0)
    } else {
        let f_repeat = m.repeat as f64;
        let t_global = if f_repeat >= 0.0 { active % global_loop.max(0.001) } else { active };
        let since = t_global - start;
        if since < 0.0 {
            0.0
        } else if endless {
            since
        } else {
            let active_d = (total - start).max(0.001);
            let full = active_d + (m.delay as f64).max(0.0);
            let lp = (since / full).floor();
            if f_repeat >= 0.0 && lp >= f_repeat {
                f_repeat * active_d
            } else {
                lp * active_d + (since % full).min(active_d)
            }
        }
    };
    Some((local, st.color.map(|v| v as f32), action, span))
}

// FacingDir (PrepareRenderSkinModel: m_matTran.GetRow(3) - m_vOldPos, gfx_model_160.gd _movement_dir): Bewegung der letzten
// 20 ms, am Anfang der nächsten; im Stillstand gilt die letzte Bewegung davor
const FACING_SAMPLE_MS: f64 = 20.0;
const FACING_LOOKBACK: usize = 150;
fn movement_dir(m: &crate::program::Model, span: f64, pos: [f64; 3]) -> Option<Vector3> {
    let diff = |a: [f64; 3], b: [f64; 3]| {
        let d = Vector3::new((a[0] - b[0]) as f32, (a[1] - b[1]) as f32, (a[2] - b[2]) as f32);
        if d.length() > 0.000001 { Some(d.normalized()) } else { None }
    };
    let at = |t: f64| kpeval::evaluate(&m.keypoints, t).pos;
    if span < FACING_SAMPLE_MS {
        return diff(at(span + FACING_SAMPLE_MS), pos);
    }
    let (mut now, mut t) = (pos, span);
    for _ in 0..FACING_LOOKBACK {
        if t < FACING_SAMPLE_MS {
            return None;
        }
        t -= FACING_SAMPLE_MS;
        let old = at(t);
        if let Some(d) = diff(now, old) {
            return Some(d);
        }
        now = old;
    }
    None
}

// a3d_TransformMatrix(vDir, vUp): Z = Richtung, X = Up x Z, Y = Z x X
fn dir_up_basis(z: Vector3, up: Vector3) -> Basis {
    let mut x = up.cross(z);
    if x.length() < 0.000001 {
        x = (if z.y.abs() > 0.999 { Vector3::RIGHT } else { Vector3::UP }).cross(z);
    }
    let x = x.normalized();
    Basis::from_cols(x, z.cross(x), z)
}

// Container zur GFX-Zeit active: Keypoint-Zustand und Zeit der Unter-GFX in Container-ms (vor PlaySpeed); None = inaktiv
fn container_state(c: &Container, active: f64, global_loop: f64) -> Option<(KpState, f64)> {
    let (start, total) = (c.start as f64, c.total as f64);
    let t = kpeval::element_time(active, global_loop, start, total, c.repeat as f64, c.delay as f64);
    if !(c.has(EL_ENDLESS) || (t >= start && t <= total)) {
        return None;
    }
    let mut st = kpeval::evaluate(&c.keypoints, (t - start).max(0.0));
    // BindEle: Ort und Richtung vom Ziel; ist es aus, bleibt die Unter-GFX an seiner letzten Lage stehen (A3DGFXContainer::
    // TickAnimation zeichnet sie dann weiter, ohne sie zu bewegen)
    if let Some(b) = c.bind.as_deref().and_then(|tr| crate::bind::pose(tr, active, global_loop, true)) {
        st.pos = b.pos.map(|v| v as f64);
        st.dir = b.rot.map(|v| v as f64);
    }
    Some((st, sub_gfx_ms(c, active, global_loop)))
}

// Zeit der Unter-GFX (gfx_container_200.gd sub_gfx_ms): tickt nur, solange der Container aktiv ist; LoopFlag (ResumeLoop)
// startet sie bei jeder Wiederholung neu, sonst läuft sie über die Wiederholungen weiter
fn sub_gfx_ms(c: &Container, active: f64, global_loop: f64) -> f64 {
    let (start, total) = (c.start as f64, c.total as f64);
    if total <= 0.0 {
        return (active - start).max(0.0);
    }
    let repeat = c.repeat as f64;
    let t_global = if repeat >= 0.0 { active % global_loop.max(0.001) } else { active };
    let since = t_global - start;
    if since < 0.0 {
        return 0.0;
    }
    if c.has(EL_ENDLESS) {
        return since;
    }
    let active_d = (total - start).max(0.001);
    let full = active_d + (c.delay as f64).max(0.0);
    let lp = (since / full).floor();
    let in_loop = (since % full).min(active_d);
    let restart = c.cflags & CO_LOOP != 0;
    if repeat >= 0.0 && lp >= repeat {
        return if restart { active_d } else { repeat * active_d };
    }
    if restart {
        in_loop
    } else {
        lp * active_d + in_loop
    }
}

// Lage der Unter-GFX im Raum der GFX: GetTranMatrix(kp) - Ort, Richtung * Rad_2D um Z, Scale
fn container_xform(st: &KpState, scale: f32) -> Transform3D {
    let mut q = Quaternion::new(st.dir[0] as f32, st.dir[1] as f32, st.dir[2] as f32, st.dir[3] as f32);
    q = if q.length_squared() > 0.0 { q.normalized() } else { Quaternion::IDENTITY };
    if st.rad != 0.0 {
        q = q * Quaternion::from_axis_angle(Vector3::BACK, st.rad as f32);
    }
    let b = Basis::from_quaternion(q);
    Transform3D::new(Basis::from_cols(b.col_a() * scale, b.col_b() * scale, b.col_c() * scale),
        Vector3::new(st.pos[0] as f32, st.pos[1] as f32, st.pos[2] as f32))
}

// Größter Maßstab einer Lage (Länge der Achsen)
fn max_scale(xf: &Transform3D) -> f32 {
    let b = &xf.basis;
    b.col_a().length().max(b.col_b().length()).max(b.col_c().length())
}

// Lage eines Lichts im Raum der GFX
fn local_xform(st: &LightState) -> Transform3D {
    let c = |v: [f64; 3]| Vector3::new(v[0] as f32, v[1] as f32, v[2] as f32);
    Transform3D::new(Basis::from_cols(c(st.basis[0]), c(st.basis[1]), c(st.basis[2])), c(st.origin))
}

// Lichter einer Instanz rechnen und setzen (nur Änderungen; Reichweite außerhalb des Bildes: ruht) -> gesetzte
#[allow(clippy::too_many_arguments)]
fn update_lights(tpl: &Template, slots: &mut [LightSlot], shown: bool, time_ms: f64, global_loop: f64, world: &Transform3D,
                 frustum: &[Plane], rs: &mut Gd<RenderingServer>) -> i64 {
    let mut n = 0;
    for (j, (l, s)) in tpl.prog.lights.iter().zip(slots.iter_mut()).enumerate() {
        if !shown || tpl.off(elmap::LIGHT, j) {
            if s.visible {
                rs.instance_set_visible(s.inst, false);
                s.visible = false;
            }
            continue;
        }
        let st = kpeval::light_state(l, time_ms, global_loop);
        if !st.on {
            if s.visible {
                rs.instance_set_visible(s.inst, false);
                s.visible = false;
            }
            s.state.on = false;
            continue;
        }
        let xf = *world * local_xform(&st);
        if l.kind != LI_DIRECTIONAL && !s.fresh && !frustum.is_empty() {
            let b = &world.basis;
            let sc = b.col_a().length().max(b.col_b().length()).max(b.col_c().length());
            let r = l.range * sc + 1.0;
            if frustum.iter().any(|p| p.distance_to(xf.origin) > r) {
                continue; // wirkt auf kein Pixel im Bild
            }
        }
        let old = s.state;
        if s.fresh || s.xform != xf {
            rs.instance_set_transform(s.inst, xf);
            s.xform = xf;
        }
        if s.fresh || old.color != st.color {
            rs.light_set_color(s.light, Color::from_rgb(st.color[0] as f32, st.color[1] as f32, st.color[2] as f32));
        }
        if s.fresh || old.energy != st.energy {
            rs.light_set_param(s.light, LightParam::ENERGY, st.energy as f32);
        }
        if !s.visible {
            rs.instance_set_visible(s.inst, true);
            s.visible = true;
        }
        s.state = st;
        s.fresh = false;
        n += 1;
    }
    n
}
