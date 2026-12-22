// Übersetzte GFX im Speicher (Performance-Fahrplan 3): was der Übersetzer (compile.rs) aus dem .gfx-Text macht und die
// Laufzeit (eval.rs, player.rs) abspielt. Auf der Platte liegt es im Paket-Format (pack.rs, X1).

pub const HEAD_2D_RENDER: u32 = 1; // 2DRender: ohne Tiefentest
// Kopf-Schalter (Performance-Fahrplan 4, S3a) wie gfx_data_node.gd: wirken an der obersten Instanz; an Unter-GFX eines Containers
// nur NoChangeDir (der Kopf ist dort passiv), an DummyEle-Kopien NoChangeDir, FaceToViewer und FadeByDist (ohne Wackeln)
pub const HEAD_FACE: u32 = 2; // FaceToViewer: +Z jedes Bild zur Kamera, Scale bleibt
pub const HEAD_FADE: u32 = 4; // FadeByDist: Alpha (FadeEnd - Abstand) / (FadeEnd - FadeStart) statt des Alphas von außen
pub const HEAD_NO_DIR: u32 = 8; // NoChangeDir: vom Elternteil nur Lage und Scale, Drehung bleibt die der Welt
pub const HEAD_SHAKE: u32 = 16; // ShakeCam (mit Rauschen CtrlType 112 im Kopf): Kamerawackeln, Werte in Program.head

pub const EL_BLEND_ADD: u32 = 1;
pub const EL_SRC_ONE: u32 = 2;
pub const EL_ENDLESS: u32 = 4;
pub const EL_HAS_W: u32 = 8;
pub const EL_HAS_H: u32 = 16;
pub const EL_ROT_FROM_VIEW: u32 = 32;
pub const EL_NO_SCALE_1: u32 = 64;
pub const EL_NO_SCALE_2: u32 = 128;
pub const EL_TILE: u32 = 256;
pub const EL_U_REV: u32 = 512;
pub const EL_V_REV: u32 = 1024;
pub const EL_UV_EXCHG: u32 = 2048;
pub const EL_NO_FADE: u32 = 4096; // CanDoFadeOut 0: beim Ausblenden sofort weg (A3DGFXEx::SetFadingOut)
pub const EL_ZERO_SPAN: u32 = 8192; // Keypoints ohne Dauer (total ist dann Start + 3000 ms Ersatz, das Ende aber der Start)
pub const EL_SURFACE: u32 = 16384; // MatchSurface: liegt auf dem Boden (Ebene XZ der GFX) statt in der Ebene der Keypoint-Richtung
pub const EL_SURFACE_PARENT_DIR: u32 = 32768; // SurfaceUseParentDir: Drehung auf dem Boden aus der Keypoint-Richtung
pub const EL_NO_ZTEST: u32 = 65536; // ZEnable 0 (Partikel; mit 2DRender der GFX)
pub const EL_WARP: u32 = 131072; // Warp 1 (Hitzeflimmern): Textur verschiebt das Bild dahinter (gfx_parser.gd warp_fragment);
// nur Decals, Gitter 210, Partikel und Bänder wie das Original (Ringe / Blitze zeichnen normal)

// Partikel (120 - 125, C2): Schalter aus der Datei (pflags)
pub const PA_BIND: u32 = 1; // IsBind (fehlt: an)
pub const PA_SCALE_NO_OFF: u32 = 2;
pub const PA_3D: u32 = 4; // 3DParticle
pub const PA_FACING: u32 = 8;
pub const PA_SURFACE: u32 = 16; // IsSurface
pub const PA_DRAG: u32 = 32;
pub const PA_HSV: u32 = 64; // IsUseHSVInterp
pub const PA_AVG_GEN: u32 = 128; // IsAvgGen (123 / 124)
pub const PA_PAR_UV: u32 = 256; // IsUseParUV: Bildfolge je Partikel
pub const PA_RAND_TEX: u32 = 512; // InitRandomTexture
pub const PA_ORIGIN: u32 = 1024; // Keypoint 0 hat Position (Emitter-Ursprung)
pub const PA_AXIS: u32 = 2048; // ein Affector mit Achse (102 - 104) hat Pos: Achs-Versatz ungebundener Partikel
pub const PA_EMIT: u32 = 4096; // Emitter_Enabled
pub const PA_DUMMY: u32 = 8192; // DummyEle: statt Vierecken je Partikel eine Kopie der Unter-GFX des Dummy-Containers (dummy)
pub const PA_AVG_SEQ: u32 = 16384; // IsAvgGenSeq (125, fehlt: an): feste Schritte 1 / AvgGenSeg nacheinander statt zufälliger Stufe
pub const PA_BIND_ELE: u32 = 32768; // BindEle (S3b): Ort / Drehung des Emitters von einem anderen Element (bind.rs, je Bild vom Prozessor)

// Licht 130 (G8a): A3DLIGHTTYPE und Schalter
pub const LI_POINT: u32 = 1;
pub const LI_SPOT: u32 = 2;
pub const LI_DIRECTIONAL: u32 = 3;
pub const LI_ALPHA_ENERGY: u32 = 1 << 20; // Szenenlicht: Energie * Keypoint-Alpha * 2 (ohne InnerUse)

// GlobalLoopTime beim Einmal-Abspielen: kein Neustart (gfx_data_node.gd NO_LOOP_MS)
pub const NO_LOOP_MS: f32 = 1.0e9;

#[derive(Clone, Debug, Default, PartialEq)]
pub struct CtrlEntry {
    pub ty: u32,
    pub blocked: bool, // 100 / 104: ein Pfad (110) im selben Keypoint
    pub start: f32,    // s
    pub end: f32,      // s, -1 = offen
    pub base: f32,     // Beginn des Keypoints in s
    pub dur: f32,      // Dauer des Keypoints in s, -1 = endlos
    pub vel: f32,
    pub acc: f32,
    pub a: [f32; 4],
    pub b: [f32; 4],
    pub stages: [[f32; 4]; 6], // 108 Farben / 111 Scale (x)
}

#[derive(Clone, Debug, Default, PartialEq)]
pub struct OrbitEntry {
    pub ty: u32, // 102 (dreht auch die Fläche) / 103
    pub start: f32,
    pub end: f32,
    pub base: f32,
    pub dur: f32,
    pub vel: f32,
    pub acc: f32,
    pub pos: [f32; 3],
    pub axis: [f32; 3],
}

#[derive(Clone, Debug, Default, PartialEq)]
pub struct Decal {
    pub kind: u32,
    pub priority: i32,
    pub tex: i32,
    pub flags: u32,
    pub start: f32, // ms
    pub total: f32, // ms
    pub repeat: f32,
    pub delay: f32,
    pub width: f32,
    pub height: f32,
    pub org1: f32,
    pub org2: f32,
    pub tex_row: f32,
    pub tex_col: f32,
    pub tex_interval: f32,
    pub speed1: f32,
    pub speed2: f32,
    pub kp0_color: [f32; 4],
    pub kp0_dir: [f32; 4],
    pub kp0_pos: [f32; 3],
    pub kp0_scale: f32,
    pub shift: [f32; 3], // Versatz der Fläche (Knoten-Aufbau: Elementnummer * 1 mm entlang der Blickrichtung)
    pub ctrls: Vec<CtrlEntry>,
    pub orbits: Vec<OrbitEntry>,
    pub bind: Option<Box<BindTrack>>, // BindEle (S3b)
    // S3g: alle Keypoints, wenn einer einen Pfad (CurveMove 110) hat - Ort und Richtung dann wie das Original über kpeval.rs
    // (Farbe, Größe und Drehung bleiben bei ctrls / orbits); leer = ohne Pfad
    pub path: Vec<KeyPoint>,
}

impl Decal {
    pub fn has(&self, bit: u32) -> bool {
        self.flags & bit != 0
    }

    // Ende beim Einmal-Abspielen in GFX-ms (A3DGFXKeyPointSet: RepeatCount Durchläufe, RepeatDelay dazwischen; wie
    // gfx_data_node.gd element_end_ms), unendlich bei endlosem Keypoint oder RepeatCount < 0
    pub fn end_ms(&self) -> f32 {
        if self.has(EL_ENDLESS) || self.repeat < 0.0 {
            return f32::INFINITY;
        }
        if self.repeat == 0.0 {
            return self.start;
        }
        let span = if self.has(EL_ZERO_SPAN) { 0.0 } else { self.total - self.start };
        self.start + self.repeat * span + (self.repeat - 1.0) * self.delay.max(0.0)
    }
}

// Partikel-Element (120 Punkt, 121 Quader, 123 Ellipsoid, 124 Zylinder; C2a; 125 Kurve S3b) wie der Universal-Shader der Knoten-Partikel
// (create_id_120.gd: Uniforms + _pack_particle_data) - zustandslos: jeder Platz des Pools rechnet seinen Partikel aus der
// Emissionsnummer, dem Alter und dem 32-Bit-Zufall (seed) wie die GPU
#[derive(Clone, Debug, Default, PartialEq)]
pub struct Particle {
    pub kind: u32,
    pub priority: i32,
    pub tex: i32,
    pub flags: u32,  // EL_* (Mischen, endlos, NoScale, Kacheln, Spiegeln, CanDoFadeOut, ohne Dauer)
    pub pflags: u32, // PA_*
    pub start: f32,  // ms (LocalStartTime)
    pub total: f32,  // ms (LocalTotalTime)
    pub repeat: f32,
    pub delay: f32,
    pub kp0_pos: [f32; 3],
    pub kp0_dir: [f32; 4],
    pub kp0_scale: f32,
    pub kp0_rad: f32,
    pub kp0_alpha: f32,
    pub axis_pos: [f32; 3],
    pub seed: u32, // Random_Seed = hash(Knotenname) & 0xFFFF
    pub pool: u32, // Pool_Size
    pub rate: f32,
    pub ttl: f32,
    pub quota: f32,
    pub speed: f32,
    pub par_acc: f32,
    pub acc: f32,
    pub acc_dir: [f32; 3],
    pub scale_min: f32,
    pub scale_max: f32,
    pub rot_min: f32,
    pub rot_max: f32,
    pub col_min: [f32; 4],
    pub col_max: [f32; 4],
    pub angle: f32,
    pub par_ini: [f32; 4], // ParIniDir als Quaternion
    pub drag_pow: f32,
    pub area: [f32; 3],
    pub alpha_seg: f32,
    pub beta_seg: f32,
    pub avg_ring: f32,
    pub avg_cycle: f32,
    pub width: f32,
    pub height: f32,
    pub org1: f32,
    pub org2: f32,
    pub zoff: f32,
    pub tex_row: f32,
    pub tex_col: f32,
    pub tex_interval: f32,
    pub speed1: f32,
    pub speed2: f32,
    pub ctrls: Vec<CtrlEntry>,     // Emitter (Keypoint-CtrlMethods); 108 / 111: b = [Zeit 5, Count, Stufen, 0]
    pub orbits: Vec<OrbitEntry>,
    pub affectors: Vec<CtrlEntry>, // je Partikel nach Alter; 102 / 103: a = Pos, b = Achse; 108: b[3] = AlphaOnly
    pub dummy: i32, // PA_DUMMY: Index des Dummy-Containers in Program.containers (-1: zeigt nichts)
    // Kurven-Emitter 125 (S3b, create_id_125.gd): Schlauch-Radius, AvgGenSeg, Schritte bis zur Wiederholung (Avg_Step_Count),
    // Kurve aus A3DGFXCtrlCurveMove::GenPath je Punkt 2 Einträge (Ort + Anteil der Bogenlänge, Richtung des Abschnitts + 0)
    pub radius: f32,
    pub avg_seg: f32,
    pub avg_steps: f32,
    pub curve: Vec<[f32; 4]>,
    pub bind: Option<Box<BindTrack>>, // BindEle (S3b)
    // S3g: Keypoints des Emitters, wenn einer einen Pfad (CurveMove 110) hat - Ort und Richtung des Emitters dann wie das
    // Original über kpeval.rs (Prozessor) / path_pose (PARTICLE_SHADER); leer = ohne Pfad
    pub path: Vec<KeyPoint>,
    // BindEle an ungebundenen Partikeln (IsBind 0): Lage des Ziels über die Uhr der Partikel (bind.rs emit_table, je Probe
    // (Ort, 0), Drehung; Abstand bind_dt ms) - aus bind abgeleitet (fill_table), nicht im Paket; Prozessor und Grafikkarte
    // lesen dieselben Proben
    pub bind_dt: f32,
    pub bind_table: Vec<[f32; 4]>,
}

impl Particle {
    pub fn has(&self, bit: u32) -> bool {
        self.flags & bit != 0
    }
    pub fn pa(&self, bit: u32) -> bool {
        self.pflags & bit != 0
    }
    // Ende beim Einmal-Abspielen wie Decal::end_ms
    pub fn end_ms(&self) -> f32 {
        if self.has(EL_ENDLESS) || self.repeat < 0.0 {
            return f32::INFINITY;
        }
        if self.repeat == 0.0 {
            return self.start;
        }
        let span = if self.has(EL_ZERO_SPAN) { 0.0 } else { self.total - self.start };
        self.start + self.repeat * span + (self.repeat - 1.0) * self.delay.max(0.0)
    }
}

// Ende beim Einmal-Abspielen eines Elements (A3DGFXKeyPointSet: RepeatCount Durchläufe, RepeatDelay dazwischen)
fn el_end_ms(flags: u32, start: f32, total: f32, repeat: f32, delay: f32) -> f32 {
    if flags & EL_ENDLESS != 0 || repeat < 0.0 {
        return f32::INFINITY;
    }
    if repeat == 0.0 {
        return start;
    }
    let span = if flags & EL_ZERO_SPAN != 0 { 0.0 } else { total - start };
    start + repeat * span + (repeat - 1.0) * delay.max(0.0)
}

// Listen eines Programms, an deren Elementen eine BindTrack hängen kann (Paket-Block KIND_BIND)
pub const BL_DECAL: u32 = 0;
pub const BL_PARTICLE: u32 = 1;
pub const BL_RING: u32 = 2;
pub const BL_RIBBON: u32 = 3;
pub const BL_GRID: u32 = 4;
pub const BL_LIGHT: u32 = 5;
pub const BL_CONTAINER: u32 = 6;
pub const BL_LIGHTNING: u32 = 7;
pub const BL_MODEL: u32 = 8;

// BindEle (S3b, A3DGFXElement::GetCurKeyPoint): ein gebundenes Element nimmt Ort und Richtung vom aktuellen Keypoint seines
// Ziels (Farbe, Scale, Rad_2D bleiben seine eigenen) und ist aus, solange das Ziel nicht aktiv ist. Die Bahn des Ziels: seine
// Zeiten und Keypoints samt CtrlMethods (kpeval.rs); next = das Ziel ist selbst gebunden (die Kette nimmt Ort und Richtung
// vom letzten Glied, aktiv nur, wenn alle Glieder aktiv sind).
#[derive(Clone, Debug, Default, PartialEq)]
pub struct BindTrack {
    pub flags: u32, // EL_ENDLESS / EL_ZERO_SPAN des Ziels
    pub start: f32,
    pub total: f32,
    pub repeat: f32,
    pub delay: f32,
    pub keypoints: Vec<KeyPoint>,
    pub next: Option<Box<BindTrack>>,
}

impl BindTrack {
    // Glieder der Kette (1 ohne next)
    pub fn len(&self) -> usize {
        1 + self.next.as_ref().map(|n| n.len()).unwrap_or(0)
    }
    pub fn has_endless(&self) -> bool {
        self.flags & EL_ENDLESS != 0
    }
}

// Keypoint mit seinen CtrlMethods (G8a, für Elemente mit CPU-Treiber wie gfx_keypoint_eval.gd; Werte der CtrlMethods wie
// die Partikel-Einträge, compile.rs particle_entry, 108 mit AlphaOnly)
#[derive(Clone, Debug, Default, PartialEq)]
pub struct KeyPoint {
    pub span: f32, // TimeSpan in ms, < 0 = endlos
    pub interp: u32,
    pub pos: [f32; 3],
    pub dir: [f32; 4],
    pub color: [f32; 4],
    pub scale: f32,
    pub rad: f32,
    pub ctrls: Vec<CtrlEntry>,
    pub curves: Vec<KpCurve>, // CurveMove 110 (S3g): Pfade der CtrlMethods dieses Keypoints (CtrlEntry b.x = Platz hier)
}

// Pfad einer CurveMove 110 am Keypoint (S3g) wie gfx_curve_path.gd gen_path: Punkte der Bezier-Kurve, Anteil der Bogenlänge
// je Punkt (0 .. 1) und die Ausrichtung je Punkt (build_quat der Richtung zum nächsten Punkt, für CalcDir)
#[derive(Clone, Debug, Default, PartialEq)]
pub struct KpCurve {
    pub points: Vec<[f32; 3]>,
    pub ratios: Vec<f32>,
    pub quats: Vec<[f32; 4]>,
}

// Licht 130 (G8a, A3DGFXLight wie create_id_130.gd / gfx_light_130.gd): ein RenderingServer-Licht je Instanz, Ort, Richtung
// und Farbe je Bild aus den Keypoints (kpeval.rs). Dämpfung schon in Godot-Werte umgerechnet (decay, energy).
#[derive(Clone, Debug, Default, PartialEq)]
pub struct Light {
    pub kind: u32,  // LI_POINT / LI_SPOT / LI_DIRECTIONAL
    pub flags: u32, // EL_ENDLESS, EL_ZERO_SPAN, LI_ALPHA_ENERGY
    pub start: f32,
    pub total: f32,
    pub repeat: f32,
    pub delay: f32,
    pub range: f32,
    pub decay: f32,
    pub energy: f32,
    pub specular: f32,
    pub spot_angle: f32, // Grad (halber Kegel)
    pub spot_att: f32,
    pub keypoints: Vec<KeyPoint>,
    pub bind: Option<Box<BindTrack>>, // BindEle (S3b)
}

// Ring 140 (G8a, A3DGFXRing wie create_id_140.gd): Band um die Y-Achse aus Sects Vierecken, Lage / Farbe / Scale aus den
// Keypoints (kpeval.rs, wie gfx_keypoint_shader.gd), Bildfolge bzw. Kacheln wie die Decals. Ein Viereck je Segment.
pub const RI_ORG_CENTER: u32 = 1; // OrgAtCenter: Y von -Height/2 bis +Height/2 (sonst 0 bis Height)
pub const RI_NO_RAD_SCALE: u32 = 2;
pub const RI_NO_HEI_SCALE: u32 = 4;
// Paraboloid 190 (S3i, A3DParaboloid wie create_id_190.gd): Schale entlang +Z statt des Bands - radius = Coeff, height, sects =
// Ringe * PARABOLOID_SEGS; Rad_2D dreht um Z
pub const RI_PARABOLOID: u32 = 8;
pub const PARABOLOID_SEGS: u32 = 24;

#[derive(Clone, Debug, Default, PartialEq)]
pub struct Ring {
    pub priority: i32,
    pub tex: i32,
    pub flags: u32, // EL_* (Mischen, SrcBlend ONE, endlos, Kacheln, CanDoFadeOut, ohne Dauer, ohne Tiefentest; Warp kennt der Ring nicht)
    pub rflags: u32, // RI_*
    pub start: f32,
    pub total: f32,
    pub repeat: f32,
    pub delay: f32,
    pub radius: f32,
    pub height: f32,
    pub pitch: f32,
    pub sects: u32,
    pub tex_row: f32,
    pub tex_col: f32,
    pub tex_interval: f32,
    pub speed1: f32,
    pub speed2: f32,
    pub keypoints: Vec<KeyPoint>,
    pub bind: Option<Box<BindTrack>>, // BindEle (S3b)
}

impl Ring {
    pub fn has(&self, bit: u32) -> bool {
        self.flags & bit != 0
    }
    pub fn end_ms(&self) -> f32 {
        el_end_ms(self.flags, self.start, self.total, self.repeat, self.delay)
    }
}

// Container 200 (A3DGFXContainer wie gfx_container_200.gd): spielt die GFX path (relativ zu gfx\, im Paket) als Unter-GFX an
// der Lage seines Keypoints ab - im Manager eine Kind-Instanz, deren Lage, Zeit und Alpha die Eltern-Instanz je Bild setzt.
// Dummy-Container (nur an Partikeln, DummyEle) und Container ohne Pfad übersetzt compile.rs nicht (zeichnen nichts).
pub const CO_LOOP: u32 = 1; // LoopFlag: Unter-GFX bei jeder Wiederholung neu starten
pub const CO_OUT_COLOR: u32 = 2; // OutColor (Tönung durch die Keypoint-Farbe; wie bei den Knoten nicht umgesetzt)
// Dummy-Container (DummyEle eines Partikel-Elements, gfx_dummy_particles.gd): selbst unsichtbar, keine Keypoints; je Partikel
// eine Kopie der Unter-GFX (Lage / Größe / Flugrichtung des Partikels, Zeit = Alter * PlaySpeed, Alpha = Partikel-Alpha)
pub const CO_DUMMY: u32 = 4;
pub const CO_GSCALE: u32 = 8; // DummyUseGScale: Kopie zusätzlich mit dem Maßstab der GFX
// Kopien eines Elements derselben GFX (Ring, Modell) statt einer Unter-GFX: path ist eine beim Übersetzen angelegte GFX
// "<GFX>#<Elementnummer>" nur mit diesem Element; Lage samt aller Achsen und die Farbe des Partikels gehen an die Kopie
pub const CO_ELEMENT: u32 = 16;

#[derive(Clone, Debug, Default, PartialEq)]
pub struct Container {
    pub flags: u32,  // EL_ENDLESS, EL_ZERO_SPAN, EL_NO_FADE (beim Ausblenden samt Unter-GFX sofort weg)
    pub cflags: u32, // CO_*
    pub start: f32,
    pub total: f32,
    pub repeat: f32,
    pub delay: f32,
    pub play_speed: f32, // PlaySpeed des Containers (mal PlaySpeed der Unter-GFX)
    pub path: String,    // GfxPath wie in der Datei
    pub keypoints: Vec<KeyPoint>,
    pub bind: Option<Box<BindTrack>>, // BindEle (S3b)
}

// Band 110 (A3DTrail wie create_id_110.gd / gfx_universal_decal.gd TRAIL_*): eine Fläche über die aktive Zeit des Elements,
// je Querschnitt (Geburtszeit) die Lage aus Keypoint 0 und den CtrlMethods (wie die Decals, dazu Pfad 110), Breite zwischen
// OrgPos1 und OrgPos2; gezeigt wird das Stück der letzten SegLife ms (weich ein- und ausgeblendet über FadeLength). Bind 0:
// jeder Querschnitt dort, wo die GFX zu seiner Geburt war (Lage-Geschichte des Managers).
pub const RB_WORLD: u32 = 1; // Bind 0
pub const RB_DUMMY: u32 = 2; // Band an jedem Partikel des Elements emitter (DummyEle, ptrail.rs), selbst nicht gezeichnet
pub const RB_PHYS: u32 = 8; // Physik-Partikel 220 (phys.rs): extra = Werte, path = Keypoints
pub const RB_LTN: u32 = 4; // Blitz-Schweif 180 (ltrail.rs): org1 / org2 = Pos / Pos_2, extra = [Amp, Amp_2, Zufall], path = Keypoints

#[derive(Clone, Debug, Default, PartialEq)]
pub struct Ribbon {
    pub priority: i32,
    pub tex: i32,
    pub flags: u32,  // EL_* (Mischen, SrcBlend ONE, endlos, Kacheln, Spiegeln, Tausch, CanDoFadeOut, Tiefentest, Warp)
    pub rflags: u32, // RB_*
    pub start: f32,  // ms (StartTime = LocalStartTime)
    pub total: f32,  // ms (LocalTotalTime)
    pub repeat: f32,
    pub delay: f32,
    pub seg_life: f32, // ms
    pub fade_len: f32, // Anteil von SegLife
    pub org1: [f32; 3],
    pub org2: [f32; 3],
    pub tex_row: f32,
    pub tex_col: f32,
    pub tex_interval: f32,
    pub speed1: f32,
    pub speed2: f32,
    pub kp0_color: [f32; 4],
    pub kp0_dir: [f32; 4],
    pub kp0_pos: [f32; 3],
    pub kp0_scale: f32,
    pub shift: [f32; 3], // Versatz der Fläche (Elementnummer * 1 mm entlang der Richtung von Keypoint 0)
    pub ctrls: Vec<CtrlEntry>,
    pub orbits: Vec<OrbitEntry>,
    // Pfad 110 (S3g): alle Keypoints, wenn einer einen Pfad hat (sonst leer) - Ort und Richtung jedes Querschnitts dann wie
    // im Original aus kpeval.rs (Bezier-Kurve absolut, CalcDir), Farbe / Breite / Drehung 101 wie bisher
    pub path: Vec<KeyPoint>,
    pub emitter: i32, // RB_DUMMY: Partikel-Element, an dessen Partikeln das Band hängt (sonst 0)
    pub extra: Vec<f32>, // Werte der Sonderformen (RB_LTN, RB_PHYS)
    pub bind: Option<Box<BindTrack>>, // BindEle (S3b)
}

// Gitter 210 (A3DGridDecalEx wie create_id_210.gd auf dem Rahmen von create_id_140.gd): w x h Punkte mit Farbe, je Feld zwei
// Dreiecke; Lage aus dem Keypoint-Zustand (kpeval.rs) wie GetTranMatrix(kp) bzw. zur Kamera gedreht (RotFromView), Farbe
// (Punktfarbe * Keypoint-Farbe) >> 8, Bildfolge / Kacheln, Grid-Animation (bis 5 Schlüssel, höchstens 100 Punkte).
pub const GR_ROT_FROM_VIEW: u32 = 1;
pub const GR_AFF_BY_SCL: u32 = 2; // Keypoint-Scale auch auf die Lage
pub const GR_SCREEN: u32 = 4; // Gitter 211: flach zum Bildschirm (Fill_Verts_2D), nur Ort und Rad_2D des Keypoints

#[derive(Clone, Debug, Default, PartialEq)]
pub struct Grid {
    pub priority: i32,
    pub tex: i32,
    pub flags: u32,  // EL_* (Mischen, SrcBlend ONE, endlos, Kacheln, Spiegeln, Tausch, CanDoFadeOut, Tiefentest, Warp)
    pub gflags: u32, // GR_*
    pub start: f32,
    pub total: f32,
    pub repeat: f32,
    pub delay: f32,
    pub tex_row: f32,
    pub tex_col: f32,
    pub tex_interval: f32,
    pub speed1: f32,
    pub speed2: f32,
    pub w: u32,
    pub h: u32,
    pub points: Vec<[f32; 7]>,  // x, y, z, Farbe r, g, b, a (0..255)
    pub key_times: Vec<f32>,    // Grid-Animation: ms ab StartTime
    pub keys: Vec<[f32; 7]>,    // je Schlüssel w * h Punkte wie points
    pub keypoints: Vec<KeyPoint>,
    pub bind: Option<Box<BindTrack>>, // BindEle (S3b)
}

impl Grid {
    pub fn has(&self, bit: u32) -> bool {
        self.flags & bit != 0
    }
    pub fn end_ms(&self) -> f32 {
        el_end_ms(self.flags, self.start, self.total, self.repeat, self.delay)
    }
}

impl Ribbon {
    pub fn has(&self, bit: u32) -> bool {
        self.flags & bit != 0
    }
    pub fn end_ms(&self) -> f32 {
        el_end_ms(self.flags, self.start, self.total, self.repeat, self.delay)
    }
}

impl Container {
    pub fn has(&self, bit: u32) -> bool {
        self.flags & bit != 0
    }
    pub fn end_ms(&self) -> f32 {
        el_end_ms(self.flags, self.start, self.total, self.repeat, self.delay)
    }
}

impl Light {
    pub fn has(&self, bit: u32) -> bool {
        self.flags & bit != 0
    }
    pub fn end_ms(&self) -> f32 {
        el_end_ms(self.flags, self.start, self.total, self.repeat, self.delay)
    }
}

// Blitz 150 / 152 (S3c, A3DGFXLightning / A3DGFXLightningEx wie create_id_150.gd / create_id_152.gd auf dem Rahmen der
// Ringe): ein zur Kamera gedrehtes Band aus Punktpaaren entlang eines zitternden Pfads - gebogen (CurveMove 110 in Keypoint 0,
// Punkte der Kurve hier vorberechnet) oder gerade von StartPos nach EndPos (LightNum Blitze im Zickzack); alle Interval ms
// ein neuer Pfad (Rauschen wie der Knoten-Shader). 152 gebogen: Punkte wachsen nach (isappend), der Schweif verschwindet
// (istaildisappear, vertslife) bzw. blendet aus (tailfadeout), Band oben / mittig / unten (renderside).
pub const LT_CURVED: u32 = 1;
pub const LT_USE_NORMAL: u32 = 2;
pub const LT_EXT_POS: u32 = 4; // Pos1Enable / Pos2Enable: StartPos / EndPos ohne Keypoint-Lage (wie die Knoten)
pub const LT_RESET_LOOP: u32 = 8; // ResetLoopEnd
pub const LT_APPEND: u32 = 16; // isappend (152)
pub const LT_TAIL_GONE: u32 = 32; // istaildisappear (152)
pub const LT_TAIL_FADE: u32 = 64; // tailfadeout (152)

#[derive(Clone, Debug, Default, PartialEq)]
pub struct Lightning {
    pub kind: u32, // 150 / 152
    pub name: u32, // Name des Elements als Godot-Hash (Endpunkte vom Spiel: FwGfxManager.set_lightning_end, S3k)
    pub priority: i32,
    pub tex: i32,
    pub flags: u32,  // EL_* (Mischen, SrcBlend ONE, endlos, Kacheln, Spiegeln, Tausch, CanDoFadeOut, ohne Dauer, Tiefentest; Warp kennt der Blitz nicht)
    pub lflags: u32, // LT_*
    pub start: f32,
    pub total: f32,
    pub repeat: f32,
    pub delay: f32,
    pub tex_row: f32,
    pub tex_col: f32,
    pub tex_interval: f32,
    pub speed1: f32,
    pub speed2: f32,
    pub seed: u32,
    // Rauschen (APerlinNoise1D wie der Knoten-Shader angenähert): BufLen, Amplitude, WaveLen, Persistence, OctaveNum
    pub buf_len: f32,
    pub noise_amp: f32,
    pub noise_wave: f32,
    pub persistence: f32,
    pub octaves: f32,
    pub start_pos: [f32; 3],
    pub end_pos: [f32; 3],
    pub segs: u32,
    pub light_num: u32, // gebogen: 1
    pub wave_len: f32,  // zweites WaveLen (Wellen über die Länge)
    pub interval: f32,  // ms, mindestens 50
    pub width: [f32; 3], // Anfang, Ende, Mitte
    pub alpha: [f32; 3],
    pub amplitude: f32, // zweites Amplitude (Ausschlag)
    pub normal: [f32; 3],
    pub filter: u32, // 0 Dreieck, 1 Rechteck, 2 Sinus, 3 Trapez
    pub render_side: u32,
    pub verts_life: f32,
    pub kp0_span: f32, // TimeSpan von Keypoint 0 (152 isappend)
    pub curve_len: f32,
    pub curve: Vec<[f32; 3]>, // gebogen: je Punkt 0..=Segs Ort, Richtung, Up (InitBuf)
    pub keypoints: Vec<KeyPoint>,
    pub bind: Option<Box<BindTrack>>, // BindEle (S3b)
}

impl Lightning {
    pub fn has(&self, bit: u32) -> bool {
        self.flags & bit != 0
    }
    pub fn lt(&self, bit: u32) -> bool {
        self.lflags & bit != 0
    }
    pub fn end_ms(&self) -> f32 {
        el_end_ms(self.flags, self.start, self.total, self.repeat, self.delay)
    }
}

// Modell 160 (S3d, A3DGFXModel wie create_id_160.gd / gfx_model_160.gd): ein Skin-Modell (gfx\Models\<path>, .smd) samt
// Aktion. Gezeichnet vom Modell-Treiber der Knoten (gfx_model_160.gd: Materialien, Licht, Farbe, Aktion) unter einem Halter je
// Instanz (Runtime/fw_gfx_model.gd); Lage, Farbe, Alpha und Aktionszeit rechnet der Manager je Bild aus den Keypoints.
pub const MO_ALPHA_CMP: u32 = 1; // AlphaCmp: Alpha-Test 84
pub const MO_WRITE_Z: u32 = 2; // WriteZ
pub const MO_FACING: u32 = 8; // FacingDir ohne Aktion: Z-Achse in Bewegungsrichtung (S3k, gfx_model_160.gd _movement_dir)
pub const MO_ECM: u32 = 16; // ECModel 230 (S3k): path = ECMPath (relativ zum Spielordner), act = kombinierte Aktion der .ecm
pub const MO_FADE: u32 = 4; // Keypoint-Farbe kann unter Alpha 1 fallen (gfx_model_160.gd _can_fade: Material im Alpha-Durchgang)

#[derive(Clone, Debug, Default, PartialEq)]
pub struct Model {
    pub flags: u32,  // EL_* (additiv, SrcBlend ONE, endlos, ohne Dauer, CanDoFadeOut, ohne Tiefentest)
    pub mflags: u32, // MO_*
    pub index: u32,  // Platz in der Datei (Zeichenrang wie gfx_parser.gd element_priority über den Namen des Halters)
    pub layer: i32,  // RenderLayer
    pub start: f32,
    pub total: f32,
    pub repeat: f32,
    pub delay: f32,
    pub loops: i32,   // Loops der Aktion, -1 = endlos
    pub path: String, // ModelPath wie in der Datei
    pub act: String,  // ModelActName, leer = keine Aktion
    pub keypoints: Vec<KeyPoint>,
    pub bind: Option<Box<BindTrack>>, // BindEle (S3b)
}

impl Model {
    pub fn has(&self, bit: u32) -> bool {
        self.flags & bit != 0
    }
    pub fn mo(&self, bit: u32) -> bool {
        self.mflags & bit != 0
    }
    pub fn end_ms(&self) -> f32 {
        el_end_ms(self.flags, self.start, self.total, self.repeat, self.delay)
    }
}

// Werte der Kopf-Schalter FadeByDist / ShakeCam (gfx_data_node.gd _read_cfg; Zeiten in s wie im Kopf)
#[derive(Clone, Debug, Default, PartialEq)]
pub struct HeadExtra {
    pub fade_start: f32,
    pub fade_end: f32,
    pub shake: u32, // Richtung: 1 zufällig, 2 auf / ab, 3 entlang der Kamera
    pub shake_start: f32,
    pub shake_end: f32, // < 0 = offen
    pub shake_amp: f32,
    pub shake_wave: f32,
    pub shake_pers: f32,
    pub shake_oct: f32,
    pub shake_period: f32, // ms, 0 = ShakeCamera (Rauschen), sonst ShakeCamera2 (Sinus)
    pub shake_by_dist: bool,
    pub shake_attenu: f32,
    pub shake_damp: u32, // 1 linear, 2 quadratisch
}

// Klang 170 (S3a, A3DGFXSound wie create_id_170.gd / gfx_sound_170.gd): Datei zufällig aus paths (relativ zu sfx\), Lautstärke
// 0..100 und Tonhöhe in Halbtönen zufällig je GFX-Durchlauf, Ort aus den Keypoints; Zeiten wie die Lichter
pub const SO_LOOP: u32 = 1 << 20; // IsLoop: Datei wiederholen, bis das Element endet
pub const SO_2D: u32 = 1 << 21; // Force2D: ohne Raumklang

#[derive(Clone, Debug, Default, PartialEq)]
pub struct Sound {
    pub flags: u32, // EL_ENDLESS, EL_ZERO_SPAN, SO_LOOP, SO_2D
    pub start: f32,
    pub total: f32,
    pub repeat: f32,
    pub delay: f32,
    pub vol_min: f32,
    pub vol_max: f32,
    pub pitch_min: f32,
    pub pitch_max: f32,
    pub min_dist: f32,
    pub max_dist: f32,
    pub paths: Vec<String>,
    pub keypoints: Vec<KeyPoint>,
}

impl Sound {
    pub fn has(&self, bit: u32) -> bool {
        self.flags & bit != 0
    }
    pub fn end_ms(&self) -> f32 {
        el_end_ms(self.flags, self.start, self.total, self.repeat, self.delay)
    }
}

#[derive(Clone, Debug, Default, PartialEq)]
pub struct Program {
    pub global_loop: f32,
    pub play_speed: f32,
    pub default_alpha: f32,
    pub default_scale: f32,
    pub head_flags: u32,
    pub textures: Vec<String>,
    pub decals: Vec<Decal>,
    pub particles: Vec<Particle>,
    pub rings: Vec<Ring>,   // G8a: Elemente nach Decals und Partikeln (Materialien), dann die Lichter
    pub lights: Vec<Light>, // G8a: ohne Material
    pub containers: Vec<Container>, // Container 200: Kind-Instanzen (ohne Material)
    pub ribbons: Vec<Ribbon>,       // Bänder 110: Elemente nach den Ringen (Materialien)
    pub grids: Vec<Grid>,           // Gitter 210: Elemente nach den Bändern (Materialien)
    pub lightnings: Vec<Lightning>, // Blitze 150 / 152 (S3c): Elemente nach den Gittern (Materialien)
    pub models: Vec<Model>,         // Modelle 160 (S3d): Halter-Knoten je Instanz (ohne Material des Managers)
    pub sounds: Vec<Sound>,         // Klang 170 (S3a): ohne Material
    pub head: HeadExtra,            // Werte zu HEAD_FADE / HEAD_SHAKE
    pub shaders: Vec<PixelShader>,  // Pixel-Shader der .sdr je Element (S3f): Auflösen, Fließen ... im Material
}

// Pixel-Shader eines Elements (S3f, ShaderFile *.sdr mit Modus 1 - 6 wie gfx_parser.gd DISSOLVE_SHADERS): das Element (Liste
// BL_*, Platz darin), die .sdr, ShaderTex und die PSConst-Spuren - Runtime/fw_gfx.gd baut daraus mit gfx_parser.gd
// apply_dissolve dieselben Werte wie die Knoten; die Elementzeit kommt je Ecke (UV2.y) bzw. im Partikel-Shader dazu
#[derive(Clone, Debug, Default, PartialEq)]
pub struct PixelShader {
    pub list: u32,
    pub index: u32,
    pub sdr: String,
    pub tex: String,
    pub consts: Vec<PsTrack>,
}

// Eine PSConst: PSConstIndex, PSConstValue (Startwert), PSLoopCount, Ziele (PSInterval ms, PSConstValue)
#[derive(Clone, Debug, Default, PartialEq)]
pub struct PsTrack {
    pub index: i32,
    pub value: [f32; 4],
    pub loops: i32,
    pub targets: Vec<(i32, [f32; 4])>,
}

// Modus einer .sdr wie gfx_parser.gd DISSOLVE_SHADERS (Dateiname klein): 0 = unbekannt, 1 - 6 an allen Elementen, ab 7 nur an
// Modellen (andere Elemente zeichnen dann wie ohne .sdr)
pub fn sdr_mode(shader_file: &str) -> i32 {
    let name = shader_file.trim().replace('\\', "/");
    let name = name.rsplit('/').next().unwrap_or("").to_lowercase();
    match name.as_str() {
        "溶解.sdr" | "溶解2.sdr" => 1,
        "溶解边缘半透.sdr" => 2,
        "溶解边缘颜色.sdr" => 3,
        "燃烧.sdr" => 4,
        "流动.sdr" => 5,
        "流动叠加.sdr" => 6,
        "高光.sdr" | "137.sdr" | "波光.sdr" | "魔殿流沙.sdr" | "fur2.sdr" | "波光2.sdr" => 7,
        "fur.sdr" => 8,
        "streamlight.sdr" => 9,
        _ => 0,
    }
}

impl Program {
    // Ende beim Einmal-Abspielen: das späteste Element (gfx_data_node.gd end_ms; ohne Elemente unendlich)
    pub fn end_ms(&self) -> f32 {
        let mut end = -1.0f32;
        for d in &self.decals {
            end = end.max(d.end_ms());
        }
        for d in &self.particles {
            end = end.max(d.end_ms());
        }
        for d in &self.rings {
            end = end.max(d.end_ms());
        }
        for d in self.ribbons.iter().filter(|r| r.rflags & RB_DUMMY == 0) {
            end = end.max(d.end_ms());
        }
        for d in &self.grids {
            end = end.max(d.end_ms());
        }
        for d in &self.lightnings {
            end = end.max(d.end_ms());
        }
        for d in &self.models {
            end = end.max(d.end_ms());
        }
        for d in &self.lights {
            end = end.max(d.end_ms());
        }
        for d in &self.sounds {
            end = end.max(d.end_ms());
        }
        for d in self.containers.iter().filter(|c| c.cflags & CO_DUMMY == 0) {
            end = end.max(d.end_ms());
        }
        if end >= 0.0 {
            end
        } else {
            f32::INFINITY
        }
    }

    // Ende eines Durchlaufs in GFX-ms (spätestes Ende der nicht endlosen Elemente, sonst GlobalLoopTime)
    pub fn length_ms(&self) -> f32 {
        let mut end = 0.0f32;
        for d in &self.decals {
            if !d.has(EL_ENDLESS) {
                end = end.max(d.total);
            }
        }
        for d in &self.particles {
            if !d.has(EL_ENDLESS) {
                end = end.max(d.total);
            }
        }
        for d in &self.rings {
            if !d.has(EL_ENDLESS) {
                end = end.max(d.total);
            }
        }
        for d in self.ribbons.iter().filter(|r| r.rflags & RB_DUMMY == 0) {
            if !d.has(EL_ENDLESS) {
                end = end.max(d.total);
            }
        }
        for d in &self.grids {
            if !d.has(EL_ENDLESS) {
                end = end.max(d.total);
            }
        }
        for d in &self.lightnings {
            if !d.has(EL_ENDLESS) {
                end = end.max(d.total);
            }
        }
        for d in &self.models {
            if !d.has(EL_ENDLESS) {
                end = end.max(d.total);
            }
        }
        for d in &self.lights {
            if !d.has(EL_ENDLESS) {
                end = end.max(d.total);
            }
        }
        for d in &self.sounds {
            if !d.has(EL_ENDLESS) {
                end = end.max(d.total);
            }
        }
        for d in self.containers.iter().filter(|c| c.cflags & CO_DUMMY == 0) {
            if !d.has(EL_ENDLESS) {
                end = end.max(d.total);
            }
        }
        if end > 0.0 {
            end
        } else {
            self.global_loop
        }
    }
}
