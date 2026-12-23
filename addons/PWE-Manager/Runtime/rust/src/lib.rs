// =====================================================================================================================
// Native Laufzeit des PWE-Managers (Performance-Fahrplan 3, Teil N). Rust mit godot-rust/gdext, als GDExtension
// geladen über ../../fw_gfx.gdextension.
// N2 (Durchstich, nur Decals 100 / 101 / 102): text.rs liest den .gfx-Text, compile.rs übersetzt ihn in ein Kompilat
// (program.rs: Binärformat), eval.rs rechnet ein Decal zu einer Zeit, player.rs (Klasse FwGfxPlayer) spielt es ab.
// N1 (Grundlage): die Klasse FwGfxRuntime mit
//   version()                   Name und Version der Bibliothek (zeigt, dass sie geladen ist)
//   sum_f32(Werte)              Summe eines PackedFloat32Array (Datenübergabe Godot -> Rust)
//   bench_particles(Anzahl, Schritte)
//                               Vergleichsrechnung für den Test: einfache Partikel (Bewegung, Schwerkraft, Abprallen am
//                               Boden) in f64 - dieselbe Rechnung in GDScript ergibt dieselbe Prüfsumme
//   compile_gfx(Text)           .gfx-Text -> {ok, data (Kompilat), problems, notes, elements} (N2)
//   read_gfx(Text)              .gfx-Text -> verlustfreies Modell als Dictionary (E1, Aufbau in model.rs)
//   write_gfx(Modell)           Modell -> .gfx-Text in Original-Syntax (E2); compile_model(Modell) wie compile_gfx
//   build_pack({Pfad: Text})    viele GFX -> ein Paket (X1, Format in pack.rs); Klasse FwGfxPack öffnet Pakete,
//                               FwGfxPackBuilder baut eines Stück für Stück (X2, Leiste EXPORT)
//   bench_eval(Kompilat, Bilder) Zeit der reinen Auswertung (µs), image_diff(a, b, ...) Bildvergleich für die Tests
// C1: FwGfxManager (manager.rs) spielt GFX aus den Paketen ohne Knoten ab - Vorlagen, Instanzen mit Griffnummer, Vorrat
// gezeichneter Netze, Bindung an Knoten / Knochen; Zeichnen geteilt mit FwGfxPlayer (draw.rs).
// Alle Funktionen sind statisch; die Klasse läuft auch im Editor (tool), damit die GFX-Werkbank (E3) sie nutzen kann.
// =====================================================================================================================

use godot::prelude::*;

pub mod bind;
pub mod compile;
pub mod copies;
pub mod draw;
pub mod elmap;
pub mod eval;
pub mod gfxmodel;
pub mod gpu;
pub mod grid;
mod heap;
pub mod head;
pub mod kpeval;
pub mod ltn;
pub mod ltrail;
mod phys;
pub mod manager;
pub mod model;
pub mod peval;
pub mod pack;
pub mod player;
pub mod program;
pub mod ptrail;
pub mod ribbon;
pub mod ring;
pub mod sound;
pub mod text;

struct FwGfx;

// Paket übersetzter GFX (pack.rs) für Godot: open(Bytes) einmal, dann GFX per Pfad (FwGfxPlayer.load_from_pack)
#[derive(GodotClass)]
#[class(tool, init, base = RefCounted)]
pub struct FwGfxPack {
    base: Base<RefCounted>,
    pub pack: Option<pack::Pack>,
    file: Option<Gd<godot::classes::FileAccess>>, // open_file: die GFX-Blöcke kommen einzeln von hier
    error: GString,
}

#[godot_api]
impl FwGfxPack {
    /// Paket öffnen (prüft Kopf und Verzeichnisse, liest noch keine GFX); false: error()
    #[func]
    fn open(&mut self, data: PackedByteArray) -> bool {
        self.file = None;
        self.take(pack::Pack::open(data.as_slice().to_vec()))
    }

    /// Paket-Datei öffnen (auch im Daten-Paket des Clients): nur Kopf, Texte und Inhaltsverzeichnis im Speicher, jede GFX wird
    /// gelesen, wenn sie gebraucht wird; false: error()
    #[func]
    fn open_file(&mut self, path: GString) -> bool {
        use godot::classes::{file_access::ModeFlags, FileAccess};
        self.file = None;
        let Some(mut f) = FileAccess::open(&path, ModeFlags::READ) else {
            return self.take(Err(format!("{} lässt sich nicht öffnen", path)));
        };
        let size = f.get_length() as usize;
        let mut head = f.get_buffer((pack::HEAD_WORDS * 4) as i64).to_vec();
        if let Some(n) = pack::Pack::head_size(&head) {
            if n > head.len() && n <= size {
                head.extend_from_slice(f.get_buffer((n - head.len()) as i64).as_slice());
            }
        }
        let ok = self.take(pack::Pack::open_head(head, size));
        if ok {
            self.file = Some(f);
        }
        ok
    }

    /// Byte des Pakets im Speicher (open: alles, open_file: nur das Verzeichnis)
    #[func]
    fn held_bytes(&self) -> i64 {
        self.pack.as_ref().map(|p| p.held() as i64).unwrap_or(0)
    }

    /// Fehler von open() bzw. Hinweis (anderer Übersetzer); "" = alles gut
    #[func]
    fn error(&self) -> GString {
        self.error.clone()
    }

    /// GFX im Paket (ohne die Kopien von Ringen / Modellen an Partikeln, "<GFX>#n")
    #[func]
    fn count(&self) -> i64 {
        self.pack.as_ref().map(|p| (0..p.count()).filter(|i| !compile::is_sub(&p.path(*i))).count() as i64).unwrap_or(0)
    }

    #[func]
    fn compiler_matches(&self) -> bool {
        self.pack.as_ref().map(|p| p.compiler_matches()).unwrap_or(false)
    }

    #[func]
    fn size_bytes(&self) -> i64 {
        self.pack.as_ref().map(|p| p.size() as i64).unwrap_or(0)
    }

    /// GFX mit diesem Pfad im Paket (Groß / klein und \ / egal)?
    #[func]
    fn has(&self, path: GString) -> bool {
        self.pack.as_ref().map(|p| p.find(&path.to_string()).is_some()).unwrap_or(false)
    }

    #[func]
    fn paths(&self) -> PackedStringArray {
        let mut out = PackedStringArray::new();
        if let Some(p) = &self.pack {
            for i in 0..p.count() {
                let path = p.path(i);
                if !compile::is_sub(&path) {
                    out.push(&GString::from(&path));
                }
            }
        }
        out
    }

    /// Alle Klang-Dateien des Pakets (je einmal, relativ zu sfx\\; S3a) - zum Prüfen / Vorladen
    #[func]
    fn sounds(&self) -> PackedStringArray {
        let mut out = PackedStringArray::new();
        if let Some(p) = &self.pack {
            for t in p.texts_of_kind(pack::TEXT_SOUND) {
                out.push(&GString::from(&t));
            }
        }
        out
    }

    /// Alle Texturen des Pakets (je einmal) - zum Vorladen (X5)
    #[func]
    fn textures(&self) -> PackedStringArray {
        let mut out = PackedStringArray::new();
        if let Some(p) = &self.pack {
            for t in p.texts_of_kind(pack::TEXT_TEXTURE) {
                out.push(&GString::from(&t));
            }
        }
        out
    }
}

impl FwGfxPack {
    fn take(&mut self, r: Result<pack::Pack, String>) -> bool {
        match r {
            Ok(p) => {
                self.error = if p.compiler_matches() {
                    GString::new()
                } else {
                    GString::from("Kompilat von einem anderen Stand des Übersetzers - in der Leiste EXPORT neu übersetzen")
                };
                self.pack = Some(p);
                true
            }
            Err(e) => {
                self.error = GString::from(&e);
                self.pack = None;
                false
            }
        }
    }

    // Programm eines Pfads, aus seinem Block gelesen. Kein Zwischenspeicher: der Effekt-Manager hält je Pfad eine Vorlage
    pub fn program_of(&mut self, path: &str) -> Result<program::Program, String> {
        let Some(p) = &self.pack else {
            return Err("kein Paket geöffnet".to_string());
        };
        let i = p.find(path).ok_or_else(|| format!("{} ist nicht im Kompilat", path))?;
        let Some(f) = &mut self.file else {
            return p.program(i);
        };
        let (at, len) = p.block(i).ok_or_else(|| format!("Eintrag {} gibt es nicht", i))?;
        f.seek(at as u64);
        let b = f.get_buffer(len as i64);
        if b.len() != len {
            return Err(format!("{}: Block nicht lesbar", path));
        }
        p.program_block(b.as_slice())
    }
}

// Paket nach und nach bauen (X2, Leiste EXPORT): add() übersetzt eine GFX sofort und behält nur das Kompilat - der Text
// aller 17.424 GFX (210 MB) liegt nie zugleich im Speicher; finish() schreibt das Paket (pack.rs).
#[derive(GodotClass)]
#[class(tool, init, base = RefCounted)]
pub struct FwGfxPackBuilder {
    base: Base<RefCounted>,
    progs: Vec<(String, program::Program)>,
    seen: std::collections::HashSet<u64>,
    known: std::collections::HashSet<u64>, // alle übergebenen GFX, auch nicht native (S3e: fehlende Unter-GFX erkennen)
}

// Container-Verweise aller Bauer schließen (compile.rs close_programs) und die herausgefallenen GFX entfernen -> {Pfad: Grund}
pub fn close_builders(builders: &mut [Gd<FwGfxPackBuilder>]) -> VarDictionary {
    let mut owner: Vec<(usize, usize)> = Vec::new(); // je GFX (Bauer, Index)
    let removed = {
        let guards: Vec<_> = builders.iter().map(|b| b.bind()).collect();
        let mut known: std::collections::HashSet<u64> = std::collections::HashSet::new();
        for g in &guards {
            known.extend(g.known.iter().copied());
        }
        let mut refs: Vec<(&str, &program::Program)> = Vec::new();
        for (k, g) in guards.iter().enumerate() {
            for (i, (p, prog)) in g.progs.iter().enumerate() {
                refs.push((p.as_str(), prog));
                owner.push((k, i));
            }
        }
        let mut keep = vec![true; refs.len()];
        compile::close_programs(&refs, &mut keep, Some(&known))
            .into_iter().map(|(i, why)| (owner[i], refs[i].0.to_string(), why)).collect::<Vec<_>>()
    };
    let mut out = VarDictionary::new();
    let mut drop: Vec<Vec<usize>> = vec![Vec::new(); builders.len()];
    for ((k, i), path, why) in removed {
        drop[k].push(i);
        player::put(&mut out, &path, GString::from(&why));
    }
    for (k, b) in builders.iter_mut().enumerate() {
        if drop[k].is_empty() {
            continue;
        }
        let mut g = b.bind_mut();
        let set: std::collections::HashSet<usize> = drop[k].iter().copied().collect();
        let gone: std::collections::HashSet<String> = drop[k].iter().map(|i| g.progs[*i].0.clone()).collect();
        let old = std::mem::take(&mut g.progs);
        // mit einer GFX fallen auch die Kopien ihrer Elemente heraus ("<GFX>#n")
        g.progs = old.into_iter().enumerate()
            .filter(|(i, (p, _))| !set.contains(i) && !(compile::is_sub(p) && gone.contains(p.split('#').next().unwrap_or(""))))
            .map(|(_, x)| x).collect();
        g.seen = g.progs.iter().map(|(p, _)| pack::path_hash(p)).collect();
    }
    out
}

#[godot_api]
impl FwGfxPackBuilder {
    /// .gfx-Text übersetzen und aufnehmen -> leer = im Paket; sonst die Gründe, warum die GFX (noch) nicht nativ läuft.
    /// Ein Pfad, der schon drin ist (Groß / klein und \ / egal), bleibt beim ersten: ["doppelt"].
    #[func]
    fn add(&mut self, path: GString, text: GString) -> PackedStringArray {
        let path = path.to_string();
        self.known.insert(pack::path_hash(&path));
        if self.seen.contains(&pack::path_hash(&path)) {
            let mut d = PackedStringArray::new();
            d.push(&GString::from("doppelt"));
            return d;
        }
        let c = compile::compile(&text.to_string());
        if !c.problems.is_empty() {
            return c.problems.iter().map(GString::from).collect();
        }
        for (p, prog) in compile::with_subs(&path, c) {
            let h = pack::path_hash(&p);
            self.seen.insert(h);
            self.known.insert(h);
            self.progs.push((p, prog));
        }
        PackedStringArray::new()
    }

    /// GFX im Paket bisher
    #[func]
    fn count(&self) -> i64 {
        self.progs.iter().filter(|(p, _)| !compile::is_sub(p)).count() as i64
    }

    /// Container-Verweise über diese Bauer schließen (alle Gruppen eines Exports, vor finish): GFX, deren Unter-GFX in
    /// keinem der Bauer steht (nicht nativ oder fehlt), fallen heraus -> {Pfad: Grund}
    #[func]
    fn close(builders: VarArray) -> VarDictionary {
        let mut list: Vec<Gd<FwGfxPackBuilder>> =
            builders.iter_shared().filter_map(|v| v.try_to::<Gd<FwGfxPackBuilder>>().ok()).collect();
        close_builders(&mut list)
    }

    /// Paket schreiben (Bauer bleibt gefüllt)
    #[func]
    fn finish(&self) -> PackedByteArray {
        let refs: Vec<(&str, &program::Program)> = self.progs.iter().map(|(p, g)| (p.as_str(), g)).collect();
        PackedByteArray::from(pack::write(&refs))
    }
}

#[gdextension]
unsafe impl ExtensionLibrary for FwGfx {}

#[derive(GodotClass)]
#[class(tool, init, base = RefCounted)]
pub struct FwGfxRuntime {
    base: Base<RefCounted>,
}

#[godot_api]
impl FwGfxRuntime {
    /// Speicherverwaltung der C-Bibliothek einstellen (nur glibc, sonst false): höchstens pools Speicherbereiche. glibc legt sonst
    /// für jeden Thread einen an (bis 8 je Kern) und behält, was darin frei wird (Performance-Fahrplan 4 R2)
    #[func]
    fn limit_memory_pools(pools: i64) -> bool {
        heap::limit_pools(pools.clamp(1, 1024) as i32)
    }

    /// Freien Speicher aus allen Bereichen an das System zurückgeben (nur glibc) -> true, wenn etwas frei wurde. Dauert ~50 - 150
    /// ms: hinter dem Ladebildschirm aufrufen
    #[func]
    fn release_free_memory() -> bool {
        heap::release()
    }

    /// .gfx-Text (UTF-8) -> verlustfreies Modell (Dictionary, Aufbau in model.rs): alle Zeilen und Blöcke in der Reihenfolge
    /// der Datei, dazu die Verweise (Texturen, Unter-GFX, Modelle, Klänge ...)
    #[func]
    fn read_gfx(text: GString) -> VarDictionary {
        model::to_dictionary(&text::parse(&text.to_string()))
    }

    /// Modell (Dictionary wie von read_gfx, auch bearbeitet) -> .gfx-Text in Original-Syntax (Windows-Zeilenenden).
    /// "" und eine Warnung, wenn das Dictionary nicht dem Aufbau entspricht.
    #[func]
    fn write_gfx(model: VarDictionary) -> GString {
        match model::from_dictionary(&model) {
            Ok(g) => GString::from(&text::write(&g)),
            Err(e) => {
                godot_warn!("write_gfx: {}", e);
                GString::new()
            }
        }
    }

    /// Modell -> Kompilat wie compile_gfx (Vorschau bearbeiteter GFX ohne Umweg über den Text)
    #[func]
    fn compile_model(model: VarDictionary) -> VarDictionary {
        match model::from_dictionary(&model) {
            Ok(g) => compiled_dict(compile::compile_parsed(&g)),
            Err(e) => compiled_dict(compile::Compiled { program: Default::default(), problems: vec![format!("Modell: {}", e)],
                notes: vec![], subs: vec![] }),
        }
    }

    /// Je Element des Modells seine Teile im Kompilat als PackedInt32Array aus Paaren (Art, Platz) für FwGfxManager.set_hidden
    /// (GFX-Player, elmap.rs); leer = zeichnet nichts
    #[func]
    fn element_map(model: VarDictionary) -> VarArray {
        let mut out = VarArray::new();
        if let Ok(g) = model::from_dictionary(&model) {
            for parts in elmap::element_map(&g) {
                let mut a = PackedInt32Array::new();
                for (kind, j) in parts {
                    a.push(kind as i32);
                    a.push(j as i32);
                }
                out.push(&a.to_variant());
            }
        }
        out
    }

    /// .gfx-Text (UTF-8) -> Kompilat. ok = alles nativ möglich; sonst problems (die GFX bleibt Knoten-Szene).
    /// notes: was wie bei den Knoten bewusst nicht zählt.
    #[func]
    fn compile_gfx(text: GString) -> VarDictionary {
        compiled_dict(compile::compile(&text.to_string()))
    }

    /// Zeit für frames Auswertungen aller Decals eines Kompilats in µs (ohne Godot), z.B. für Zeitvergleiche
    #[func]
    fn bench_eval(data: PackedByteArray, frames: i64) -> f64 {
        let Ok(p) = pack::read_single(data.as_slice()) else {
            return -1.0;
        };
        let mut q = eval::Quad::default();
        let mut sink = 0.0f32;
        let t0 = std::time::Instant::now();
        for f in 0..frames.max(0) {
            let t = (f as f32) * 16.0;
            for d in &p.decals {
                eval::evaluate(d, t, p.global_loop, [0.0, 2.0, 10.0], &mut q);
                sink += q.pos[0][0] + q.color[3];
            }
        }
        std::hint::black_box(sink);
        t0.elapsed().as_secs_f64() * 1e6
    }

    /// Bildvergleich zweier gleich großer RGBA8-Bilder (Image.get_data): [Mittel der Abweichung in den Effekt-Pixeln (0-255,
    /// größter Kanal), Anteil der Effekt-Pixel mit Abweichung > big, größte Abweichung, Zahl der Effekt-Pixel]. Effekt-Pixel:
    /// in einem der Bilder heller als floor (0-255).
    #[func]
    fn image_diff(a: PackedByteArray, b: PackedByteArray, floor: i64, big: i64) -> PackedFloat64Array {
        let (a, b) = (a.as_slice(), b.as_slice());
        if a.len() != b.len() || a.len() % 4 != 0 {
            return PackedFloat64Array::new();
        }
        let (mut sum, mut over, mut max, mut n) = (0u64, 0u64, 0i64, 0u64);
        for (pa, pb) in a.chunks_exact(4).zip(b.chunks_exact(4)) {
            let la = pa[..3].iter().copied().max().unwrap_or(0) as i64;
            let lb = pb[..3].iter().copied().max().unwrap_or(0) as i64;
            if la <= floor && lb <= floor {
                continue;
            }
            let d = (0..3).map(|k| (pa[k] as i64 - pb[k] as i64).abs()).max().unwrap_or(0);
            n += 1;
            sum += d as u64;
            max = max.max(d);
            if d > big {
                over += 1;
            }
        }
        let mean = if n > 0 { sum as f64 / n as f64 } else { 0.0 };
        let share = if n > 0 { over as f64 / n as f64 } else { 0.0 };
        PackedFloat64Array::from(&[mean, share, max as f64, n as f64])
    }

    /// Paket aus vielen GFX übersetzen (X1; die Leiste EXPORT nutzt es in X2): {Pfad: .gfx-Text} -> {data (Paket), count,
    /// skipped: {Pfad: Gründe}} - nur ganz native GFX kommen hinein, die übrigen bleiben Knoten-Szene
    #[func]
    fn build_pack(texts: VarDictionary) -> VarDictionary {
        let mut progs: Vec<(String, program::Program)> = Vec::new();
        let mut skipped = VarDictionary::new();
        let mut known: std::collections::HashSet<u64> = std::collections::HashSet::new();
        for (k, v) in texts.iter_shared() {
            let path = k.to_string();
            known.insert(pack::path_hash(&path));
            let c = compile::compile(&v.to_string());
            if c.problems.is_empty() {
                progs.extend(compile::with_subs(&path, c)); // mit den Kopien an Partikeln ("<Pfad>#n")
            } else {
                player::put(&mut skipped, &path, c.problems.iter().map(GString::from).collect::<PackedStringArray>());
            }
        }
        // Container: nur mit ihren Unter-GFX im selben Paket
        let mut keep = vec![true; progs.len()];
        {
            let refs: Vec<(&str, &program::Program)> = progs.iter().map(|(p, g)| (p.as_str(), g)).collect();
            for (i, why) in compile::close_programs(&refs, &mut keep, Some(&known)) {
                let mut l = PackedStringArray::new();
                l.push(&GString::from(&why));
                player::put(&mut skipped, refs[i].0, l);
            }
        }
        let progs: Vec<(String, program::Program)> = progs.into_iter().zip(keep).filter(|(_, k)| *k).map(|(x, _)| x).collect();
        let refs: Vec<(&str, &program::Program)> = progs.iter().map(|(p, g)| (p.as_str(), g)).collect();
        let mut d = VarDictionary::new();
        player::put(&mut d, "data", PackedByteArray::from(pack::write(&refs)));
        player::put(&mut d, "count", progs.iter().filter(|(p, _)| !compile::is_sub(p)).count() as i64);
        player::put(&mut d, "skipped", skipped);
        d
    }

    /// Prüfsumme des Übersetzers (aus seinem Quelltext beim Bau) und Formatversion der Pakete
    #[func]
    fn compiler_id() -> GString {
        GString::from(&format!("{:016x}", pack::COMPILER_ID))
    }

    #[func]
    fn format_version() -> i64 {
        pack::FORMAT as i64
    }

    /// Name und Version der nativen Laufzeit
    #[func]
    fn version() -> GString {
        GString::from(concat!("fw_gfx ", env!("CARGO_PKG_VERSION"), " (gdext 0.5.6)"))
    }

    /// Kurve wie A3DGFXCtrlCurveMove::GenPath (S3b, compile.rs gen_path; Test gegen gfx_curve_path.gd): {points, ratios, dirs},
    /// leer bei weniger als 3 Punkten
    #[func]
    fn curve_path(verts: PackedVector3Array) -> VarDictionary {
        let mut d = VarDictionary::new();
        let v: Vec<[f32; 3]> = verts.as_slice().iter().map(|p| [p.x, p.y, p.z]).collect();
        if let Some((points, ratios, dirs)) = compile::gen_path(&v) {
            let mut pa = PackedVector3Array::new();
            let mut ra = PackedFloat32Array::new();
            let mut da = PackedVector3Array::new();
            for i in 0..points.len() {
                pa.push(Vector3::new(points[i][0], points[i][1], points[i][2]));
                ra.push(ratios[i]);
                da.push(Vector3::new(dirs[i][0], dirs[i][1], dirs[i][2]));
            }
            d.set("points", &pa);
            d.set("ratios", &ra);
            d.set("dirs", &da);
        }
        d
    }

    /// Summe aller Werte (in f64 gerechnet)
    #[func]
    fn sum_f32(values: PackedFloat32Array) -> f64 {
        values.as_slice().iter().map(|v| *v as f64).sum()
    }

    /// Partikel eines übersetzten Partikel-Elements zur GFX-Zeit (Test, C2a): je lebendem Partikel {e_idx, age, pos, size, rad,
    /// col, k_scale, k_alpha} wie gfx_particle_eval.gd particles(); element = Nummer unter den Partikel-Elementen
    #[func]
    fn particle_debug(data: PackedByteArray, element: i64, time_ms: f64) -> VarArray {
        let mut out = VarArray::new();
        let Ok(p) = pack::read_single(data.as_slice()) else {
            return out;
        };
        let Some(part) = p.particles.get(element.max(0) as usize) else {
            return out;
        };
        peval::for_each_particle(part, time_ms as f32, p.global_loop, None, &mut |e_idx, age, _t_emit, _v_time, pt| {
            let mut d = VarDictionary::new();
            player::put(&mut d, "e_idx", e_idx as f64);
            player::put(&mut d, "age", age as f64);
            player::put(&mut d, "pos", Vector3::new(pt.pos[0], pt.pos[1], pt.pos[2]));
            player::put(&mut d, "size", pt.size as f64);
            player::put(&mut d, "rad", pt.rad as f64);
            player::put(&mut d, "col", Vector4::new(pt.col[0], pt.col[1], pt.col[2], pt.col[3]));
            player::put(&mut d, "k_scale", pt.k_scale as f64);
            player::put(&mut d, "k_alpha", pt.k_alpha as f64);
            out.push(&d.to_variant());
        });
        out
    }

    /// Vergleichsrechnung: count Partikel, steps Schritte zu 1/60 s -> Prüfsumme (Summe aller Endpositionen)
    #[func]
    fn bench_particles(count: i64, steps: i64) -> f64 {
        let n = count.max(0) as usize;
        let dt = 1.0 / 60.0;
        let mut px = vec![0.0f64; n];
        let mut py = vec![0.0f64; n];
        let mut vx = vec![0.0f64; n];
        let mut vy = vec![0.0f64; n];
        for i in 0..n {
            let f = i as f64;
            py[i] = 1.0 + (f % 7.0);
            vx[i] = (f % 5.0) - 2.0;
            vy[i] = (f % 3.0) * 2.0;
        }
        for _ in 0..steps.max(0) {
            for i in 0..n {
                vy[i] -= 9.81 * dt;
                px[i] += vx[i] * dt;
                py[i] += vy[i] * dt;
                if py[i] < 0.0 {
                    py[i] = -py[i] * 0.5;
                    vy[i] = -vy[i] * 0.5;
                }
            }
        }
        let mut sum = 0.0;
        for i in 0..n {
            sum += px[i] + py[i];
        }
        sum
    }
}

// Ergebnis des Übersetzers als Dictionary: {ok, data (Kompilat: Paket mit einem Eintrag), problems, notes, elements}
fn compiled_dict(c: compile::Compiled) -> VarDictionary {
    let mut d = VarDictionary::new();
    let ok = c.problems.is_empty();
    player::put(&mut d, "ok", ok);
    player::put(&mut d, "problems", c.problems.iter().map(GString::from).collect::<PackedStringArray>());
    player::put(&mut d, "notes", c.notes.iter().map(GString::from).collect::<PackedStringArray>());
    player::put(&mut d, "elements", (c.program.decals.len() + c.program.particles.len()) as i64);
    // Container 200: Unter-GFX (laufen nur im Manager, als Kind-Instanzen; FwGfxPlayer zeigt sie nicht)
    player::put(&mut d, "subs", c.program.containers.iter().map(|x| GString::from(&x.path)).collect::<PackedStringArray>());
    let data = if ok {
        let list = compile::with_subs("", c); // mit den Kopien von Ringen / Modellen an Partikeln ("#n")
        PackedByteArray::from(pack::write(&list.iter().map(|(p, g)| (p.as_str(), g)).collect::<Vec<_>>()))
    } else {
        PackedByteArray::new()
    };
    player::put(&mut d, "data", data);
    d
}

#[cfg(test)]
mod tests;
