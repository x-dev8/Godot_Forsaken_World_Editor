// GFX-Paket = Format des Kompilats (Performance-Fahrplan 3, X1). Eine Datei hält viele übersetzte GFX (eine Gruppe, z.B.
// alle Fertigkeits-GFX); eine einzelne GFX (Editor-Vorschau, compile_gfx) ist ein Paket mit einem Eintrag.
// Little-Endian, alles in 4-Byte-Wörtern, Abschnitte und GFX-Blöcke auf 8 Byte ausgerichtet:
//   Kopf (12 Wörter)   "FWGX", Formatversion (FORMAT), Prüfsumme des Übersetzers (2 Wörter, COMPILER_ID), Anzahl GFX,
//                      Anzahl Texte, Versatz Textverzeichnis, Versatz Textdaten, Versatz Inhaltsverzeichnis, Versatz Daten,
//                      Größe Daten, Größe der Datei
//   Textverzeichnis    je Text (Versatz in den Textdaten, Länge, Art TEXT_*) - Textur-, Klang-, Modell- und GFX-Pfade nur
//                      einmal im Paket
//   Textdaten          UTF-8 hintereinander
//   Inhaltsverzeichnis je GFX (Pfad-Hash 2 Wörter, Text des Pfads, Versatz im Datenteil, Größe, 0), nach Hash sortiert ->
//                      Suche durch Halbieren; Hash = FNV-1a 64 des Pfads klein und mit "/" (Groß / klein und \ / egal)
//   Daten              je GFX: Kopf (8 Wörter: Elemente, Kopf-Bits, GlobalLoopTime, PlaySpeed, DefaultAlpha, DedaultScale,
//                      Länge eines Durchlaufs, 0), dann je Element ein Block mit gemeinsamem Kopf (EL_HEAD Wörter: Art,
//                      Länge des Blocks in Wörtern, Bits, Zeichenrang, Textur (Text oder -1), StartTime, Ende, RepeatCount,
//                      RepeatDelay, Keypoint 0 (Farbe 4, Richtung 4, Position 3, Scale), Anzahl Controller, Anzahl Bahnen),
//                      dem Block der Art (Decals 100 - 102: DECAL_BODY Wörter) und den Controllern (CTRL_WORDS) / Bahnen
//                      (ORBIT_WORDS) als Typ + Zahlen. Partikel 120 - 124 (Format 3, C2a): eigener Kopf (P_HEAD), Werte
//                      (P_BODY, Format 6 mit Dummy-Container), dann Controller des Emitters, Bahnen und Affectors (CTRL_WORDS). Lichter 130 (Format 4,
//                      G8a): Kopf L_HEAD, je Keypoint KP_WORDS und seine CtrlMethods (CTRL_WORDS). Ringe 140 (Format 4):
//                      Kopf R_HEAD, dann die Keypoints wie bei den Lichtern. Container 200 (Format 5): Kopf C_HEAD mit dem
//                      GfxPath der Unter-GFX als Text (TEXT_GFX), dann die Keypoints. Bänder 110 (Format 7): Kopf B_HEAD,
//                      dann Controller (CTRL_WORDS) und Bahnen (ORBIT_WORDS), Pfade als Block der Art 4. Gitter 210 (Format
//                      8): Kopf G_HEAD, Punkte (7 Wörter), Zeiten der Grid-Animation, ihre Punkte, dann die Keypoints.
//                      Klänge 170 (Format 9, S3a): Kopf S_HEAD, die Pfade der Dateien als Texte (TEXT_SOUND), dann die
//                      Keypoints. Kopf-Werte zu FadeByDist / ShakeCam (Format 9): ein Block der Art 1 (HX_WORDS) vor den
//                      Elementen, nur wenn der Kopf sie braucht (zählt bei der Anzahl der Elemente mit). Kurven-Partikel
//                      125 (Format 10, S3b): im Partikel-Block Radius, AvgGenSeg, Schritte und Anzahl der Kurven-Einträge
//                      (P_BODY), die Einträge (je 4 Wörter) hinter den Affectors. BindEle (Format 11, S3b): je gebundenem
//                      Element ein Block der Art 2 hinter allen Elementen (zählt mit): Liste (BL_*), Platz in der Liste,
//                      Anzahl Glieder, je Glied Bits, Zeiten 4 und die Keypoints (wie bei den Lichtern). Blitze 150 / 152
//                      (Format 12, S3c): Kopf LT_HEAD, Kurvenpunkte (je 3 Wörter: Ort, Richtung, Up), dann die Keypoints.
//                      Modelle 160 (Format 13, S3d): Kopf M_HEAD mit ModelPath (TEXT_MODEL) und ModelActName (TEXT_ACT,
//                      -1 = keine), dann die Keypoints. Pixel-Shader (Format 14, S3f): je Element mit einer .sdr ein Block
//                      der Art 3 hinter den BindEle-Blöcken (zählt mit): Liste (BL_*), Platz, .sdr (TEXT_SDR), ShaderTex
//                      (TEXT_TEXTURE oder -1), Anzahl PSConst, je PSConst Index, Durchläufe, Startwert 4, Anzahl Ziele, je
//                      Ziel Intervall und Wert 4. Pfad-Keypoints (Format 16, S3g; Bänder Format 17): je Decal / Partikel-
//                      Emitter / Band mit einem Pfad 110 ein Block der Art 4 hinter den Pixel-Shadern (zählt mit): Liste
//                      (BL_DECAL / BL_PARTICLE / BL_RIBBON), Platz, dann alle Keypoints wie bei den Lichtern.
// Die Laufzeit liest die Datei einmal ein; open() prüft nur Kopf und Verzeichnisse (keine GFX), eine GFX wird erst beim
// ersten Abspielen aus ihrem festen Block gelesen (program(), kein Text, keine Suche). Eine andere Formatversion lehnt
// open() mit klarer Meldung ab (kein Umbau zur Laufzeit); eine andere Prüfsumme des Übersetzers lädt, meldet aber, dass
// neu exportiert werden sollte. Kaputte oder abgeschnittene Dateien ergeben Fehler, keinen Absturz (Grenzen überall geprüft).

use std::collections::HashMap;

use crate::program::*;

pub const MAGIC: &[u8; 4] = b"FWGX";
pub const FORMAT: u32 = 19; // 1 = einzelne GFX (N2), 2 = nur Decals (X1), 3 = mit Partikeln (C2a), 4 = Lichter / Ringe
                            // (G8a), 5 = Container, 6 = DummyEle, 7 = Bänder, 8 = Gitter, 9 = Klänge / Kopf-Werte (S3a),
                            // 10 = Kurven-Partikel (S3b), 11 = BindEle, 12 = Blitze (S3c), 13 = Modelle (S3d), 14 = Pixel-
                            // Shader (S3f), 15 = Pfade an Keypoints (S3g), 16 = Pfade an Decals /
                            // Partikeln, Bänder noch mit Pfad-Punkten, 18 = Bänder an Partikeln (S3h), 19 =
                            // Bänder mit allen Keypoints statt Keypoint 0 (G5); ältere nicht mehr gelesen

pub const TEXT_PATH: u32 = 0; // Pfad eines Eintrags
pub const TEXT_TEXTURE: u32 = 1;
pub const TEXT_GFX: u32 = 2; // GfxPath eines Containers
pub const TEXT_SOUND: u32 = 3; // Datei eines Klangs (relativ zu sfx\)
pub const TEXT_MODEL: u32 = 4; // ModelPath eines Modells (relativ zu gfx\Models\)
pub const TEXT_ACT: u32 = 5; // ModelActName
pub const TEXT_SDR: u32 = 6; // ShaderFile eines Pixel-Shaders (S3f)
const KIND_HEAD: u32 = 1; // Block mit den Kopf-Werten (HeadExtra)
const KIND_BIND: u32 = 2; // Block mit der Bahn des Ziels eines gebundenen Elements (BindTrack)
const KIND_PS: u32 = 3; // Block mit dem Pixel-Shader eines Elements (PixelShader, S3f)
const KIND_PATH: u32 = 4; // Block mit den Pfad-Keypoints eines Decals / Partikel-Emitters / Bands (path, S3g)
const PATH_HEAD: usize = 5; // Art 4, Länge, Liste, Platz, Anzahl Keypoints (dann die Keypoints)
const PS_HEAD: usize = 7; // Art 3, Länge, Liste, Platz, .sdr, ShaderTex, Anzahl PSConst
const PS_CONST_WORDS: usize = 7; // je PSConst: Index, Durchläufe, Startwert 4, Anzahl Ziele (dann je Ziel 5 Wörter)
const BIND_HEAD: usize = 5; // Art 2, Länge, Liste, Platz, Anzahl Glieder
const LINK_WORDS: usize = 6; // je Glied: Bits, StartTime, Ende, RepeatCount, RepeatDelay, Anzahl Keypoints (dann die Keypoints)

pub const HEAD_WORDS: usize = 12;
const TOC_WORDS: usize = 6;
const GFX_HEAD: usize = 8;
const EL_HEAD: usize = 23;
const DECAL_BODY: usize = 12;
const CTRL_WORDS: usize = 8 + 4 + 4 + 24;
const ORBIT_WORDS: usize = 7 + 3 + 3;
const P_HEAD: usize = 9; // Partikel: Art, Länge, Bits, Zeichenrang, Textur, StartTime, Ende, RepeatCount, RepeatDelay
const P_BODY: usize = 68; // Partikel-Werte (write_particle) samt Dummy-Container, Anzahl Controller / Bahnen / Affectors, Kurve 125
const L_HEAD: usize = 15; // Licht (G8a): Art 130, Länge, Bits, Lichtart, Zeiten 4, Range, Decay, Energie, Glanz, Kegel 2, Keypoints
const KP_WORDS: usize = 17; // Keypoint: TimeSpan, Interp, Pos 3, Richtung 4, Farbe 4, Scale, Rad_2D, Anzahl CtrlMethods,
                            // Anzahl Pfade (Format 15, S3g: je Pfad Anzahl Punkte, je Punkt Ort 3, Anteil, Ausrichtung 4)
const CURVE_PT_WORDS: usize = 8;
const R_HEAD: usize = 20; // Ring (G8a): Art 140, Länge, Bits, Zeichenrang, Textur, Form-Bits, Zeiten 4, Radius, Height, Pitch,
                          // Sects, Bildfolge 3, TexSpeed 2, Keypoints
const B_HEAD: usize = 24; // Band: Art 110, Länge, Bits, Zeichenrang, Textur, Band-Bits, Zeiten 4, SegLife, OrgPos1 / 2,
                          // Bildfolge 3, TexSpeed 2, Partikel-Element (RB_DUMMY), Anzahl Sonderwerte
const G_HEAD: usize = 18; // Gitter: Art 210, Länge, Bits, Zeichenrang, Textur, Gitter-Bits, Zeiten 4, Bildfolge 3, TexSpeed 2,
                          // w, h, Anzahl Schlüssel
const C_HEAD: usize = 11; // Container: Art 200, Länge, Bits, Container-Bits, GfxPath (Text), Zeiten 4, PlaySpeed, Keypoints
const S_HEAD: usize = 15; // Klang (S3a): Art 170, Länge, Bits, Anzahl Pfade, Zeiten 4, Lautstärke 2, Tonhöhe 2, Abstand 2,
                          // Keypoints; danach die Pfade (je ein Text), dann die Keypoints
const LT_HEAD: usize = 48; // Blitz (S3c): Art, Länge, Bits, Zeichenrang, Textur, Blitz-Bits, Name, Zeiten 4, Bildfolge 3, TexSpeed 2,
                           // Zufall, Segs, LightNum, Filter, renderside, Rauschen 5, StartPos 3, EndPos 3, WaveLen, Interval,
                           // Breite 3, Alpha 3, Amplitude, Normal 3, vertslife, TimeSpan Keypoint 0, Kurvenlänge, Anzahl
                           // Kurven-Einträge
const M_HEAD: usize = 14; // Modell (S3d): Art 160, Länge, Bits, Modell-Bits, Platz, RenderLayer, Zeiten 4, Loops, ModelPath (Text),
                          // ModelActName (Text oder -1), Keypoints
const HX_WORDS: usize = 15; // Kopf-Werte: Art 1, Länge, Fade 2, Wackeln (Richtung, Zeiten 2, Amplitude, WaveLen, Persistence,
                            // Oktaven, Periode, nach Abstand, Abschwächung, Dämpfung)

// Prüfsumme des Übersetzers: aus dem Quelltext von Leser, Übersetzer und Format beim Bau errechnet - ändert sich mit jeder
// Änderung daran von selbst
const fn fnv(mut h: u64, s: &[u8]) -> u64 {
    let mut i = 0;
    while i < s.len() {
        h ^= s[i] as u64;
        h = h.wrapping_mul(0x100000001b3);
        i += 1;
    }
    h
}
pub const COMPILER_ID: u64 = {
    let mut h = 0xcbf29ce484222325u64;
    h = fnv(h, include_bytes!("text.rs"));
    h = fnv(h, include_bytes!("compile.rs"));
    h = fnv(h, include_bytes!("program.rs"));
    h = fnv(h, include_bytes!("pack.rs"));
    h
};

pub fn norm_path(p: &str) -> String {
    p.trim().replace('\\', "/").to_lowercase()
}

pub fn path_hash(p: &str) -> u64 {
    fnv(0xcbf29ce484222325, norm_path(p).as_bytes())
}

// ---------------------------------------------------------------- Schreiben

struct W(Vec<u8>);

impl W {
    fn u(&mut self, v: u32) {
        self.0.extend_from_slice(&v.to_le_bytes());
    }
    fn i(&mut self, v: i32) {
        self.0.extend_from_slice(&v.to_le_bytes());
    }
    fn f(&mut self, v: f32) {
        self.0.extend_from_slice(&v.to_le_bytes());
    }
    fn fs(&mut self, v: &[f32]) {
        for x in v {
            self.f(*x);
        }
    }
    fn align8(&mut self) {
        while self.0.len() % 8 != 0 {
            self.0.push(0);
        }
    }
    fn set_u(&mut self, at: usize, v: u32) {
        self.0[at..at + 4].copy_from_slice(&v.to_le_bytes());
    }
}

struct Strings {
    list: Vec<(String, u32)>,
    index: HashMap<(String, u32), u32>,
}

impl Strings {
    fn add(&mut self, s: &str, kind: u32) -> u32 {
        let key = (s.to_string(), kind);
        if let Some(i) = self.index.get(&key) {
            return *i;
        }
        let i = self.list.len() as u32;
        self.list.push(key.clone());
        self.index.insert(key, i);
        i
    }
}

fn write_ctrl(w: &mut W, c: &CtrlEntry) {
    w.u(c.ty);
    w.u(c.blocked as u32);
    w.fs(&[c.start, c.end, c.base, c.dur, c.vel, c.acc]);
    w.fs(&c.a);
    w.fs(&c.b);
    for s in &c.stages {
        w.fs(s);
    }
}

fn write_orbit(w: &mut W, o: &OrbitEntry) {
    w.u(o.ty);
    w.fs(&[o.start, o.end, o.base, o.dur, o.vel, o.acc]);
    w.fs(&o.pos);
    w.fs(&o.axis);
}

fn write_particle(w: &mut W, p: &Program, d: &Particle, strings: &mut Strings) {
    let start = w.0.len();
    let tex = if d.tex >= 0 {
        p.textures.get(d.tex as usize).map(|t| strings.add(t, TEXT_TEXTURE) as i32).unwrap_or(-1)
    } else {
        -1
    };
    w.u(d.kind);
    w.u(0); // Länge, unten gesetzt
    w.u(d.flags);
    w.i(d.priority);
    w.i(tex);
    w.fs(&[d.start, d.total, d.repeat, d.delay]);
    w.u(d.pflags);
    w.u(d.seed);
    w.u(d.pool);
    w.fs(&d.kp0_pos);
    w.fs(&d.kp0_dir);
    w.fs(&[d.kp0_scale, d.kp0_rad, d.kp0_alpha]);
    w.fs(&d.axis_pos);
    w.fs(&[d.rate, d.ttl, d.quota, d.speed, d.par_acc, d.acc]);
    w.fs(&d.acc_dir);
    w.fs(&[d.scale_min, d.scale_max, d.rot_min, d.rot_max]);
    w.fs(&d.col_min);
    w.fs(&d.col_max);
    w.f(d.angle);
    w.fs(&d.par_ini);
    w.f(d.drag_pow);
    w.fs(&d.area);
    w.fs(&[d.alpha_seg, d.beta_seg, d.avg_ring, d.avg_cycle]);
    w.fs(&[d.width, d.height, d.org1, d.org2, d.zoff]);
    w.fs(&[d.tex_row, d.tex_col, d.tex_interval, d.speed1, d.speed2]);
    w.i(d.dummy);
    w.u(d.ctrls.len() as u32);
    w.u(d.orbits.len() as u32);
    w.u(d.affectors.len() as u32);
    w.fs(&[d.radius, d.avg_seg, d.avg_steps]);
    w.u(d.curve.len() as u32);
    for c in &d.ctrls {
        write_ctrl(w, c);
    }
    for o in &d.orbits {
        write_orbit(w, o);
    }
    for c in &d.affectors {
        write_ctrl(w, c);
    }
    for v in &d.curve {
        w.fs(v);
    }
    let words = (w.0.len() - start) / 4;
    w.set_u(start + 4, words as u32);
}

fn write_keypoints(w: &mut W, kps: &[KeyPoint]) {
    w.u(kps.len() as u32);
    for k in kps {
        w.f(k.span);
        w.u(k.interp);
        w.fs(&k.pos);
        w.fs(&k.dir);
        w.fs(&k.color);
        w.fs(&[k.scale, k.rad]);
        w.u(k.ctrls.len() as u32);
        for c in &k.ctrls {
            write_ctrl(w, c);
        }
        w.u(k.curves.len() as u32);
        for cv in &k.curves {
            w.u(cv.points.len() as u32);
            for j in 0..cv.points.len() {
                w.fs(&cv.points[j]);
                w.f(cv.ratios.get(j).copied().unwrap_or(0.0));
                w.fs(&cv.quats.get(j).copied().unwrap_or([0.0, 0.0, 0.0, 1.0]));
            }
        }
    }
}

fn write_ring(w: &mut W, p: &Program, d: &Ring, strings: &mut Strings) {
    let start = w.0.len();
    let tex = if d.tex >= 0 {
        p.textures.get(d.tex as usize).map(|t| strings.add(t, TEXT_TEXTURE) as i32).unwrap_or(-1)
    } else {
        -1
    };
    w.u(140);
    w.u(0); // Länge, unten gesetzt
    w.u(d.flags);
    w.i(d.priority);
    w.i(tex);
    w.u(d.rflags);
    w.fs(&[d.start, d.total, d.repeat, d.delay, d.radius, d.height, d.pitch]);
    w.u(d.sects);
    w.fs(&[d.tex_row, d.tex_col, d.tex_interval, d.speed1, d.speed2]);
    write_keypoints(w, &d.keypoints);
    let words = (w.0.len() - start) / 4;
    w.set_u(start + 4, words as u32);
}

fn write_light(w: &mut W, d: &Light) {
    let start = w.0.len();
    w.u(130);
    w.u(0); // Länge, unten gesetzt
    w.u(d.flags);
    w.u(d.kind);
    w.fs(&[d.start, d.total, d.repeat, d.delay, d.range, d.decay, d.energy, d.specular, d.spot_angle, d.spot_att]);
    write_keypoints(w, &d.keypoints);
    let words = (w.0.len() - start) / 4;
    w.set_u(start + 4, words as u32);
}

fn write_sound(w: &mut W, d: &Sound, strings: &mut Strings) {
    let start = w.0.len();
    w.u(170);
    w.u(0); // Länge, unten gesetzt
    w.u(d.flags);
    w.u(d.paths.len() as u32);
    w.fs(&[d.start, d.total, d.repeat, d.delay, d.vol_min, d.vol_max, d.pitch_min, d.pitch_max, d.min_dist, d.max_dist]);
    // Keypoints-Anzahl steht in write_keypoints vorn - die Pfade davor
    for p in &d.paths {
        w.u(strings.add(p, TEXT_SOUND));
    }
    write_keypoints(w, &d.keypoints);
    let words = (w.0.len() - start) / 4;
    w.set_u(start + 4, words as u32);
}

fn needs_head_block(p: &Program) -> bool {
    p.head_flags & (HEAD_FADE | HEAD_SHAKE) != 0
}

fn write_head(w: &mut W, h: &HeadExtra) {
    w.u(KIND_HEAD);
    w.u(HX_WORDS as u32);
    w.fs(&[h.fade_start, h.fade_end]);
    w.u(h.shake);
    w.fs(&[h.shake_start, h.shake_end, h.shake_amp, h.shake_wave, h.shake_pers, h.shake_oct, h.shake_period]);
    w.u(h.shake_by_dist as u32);
    w.f(h.shake_attenu);
    w.u(h.shake_damp);
}

fn write_container(w: &mut W, d: &Container, strings: &mut Strings) {
    let start = w.0.len();
    w.u(200);
    w.u(0); // Länge, unten gesetzt
    w.u(d.flags);
    w.u(d.cflags);
    w.u(strings.add(&d.path, TEXT_GFX));
    w.fs(&[d.start, d.total, d.repeat, d.delay, d.play_speed]);
    write_keypoints(w, &d.keypoints);
    let words = (w.0.len() - start) / 4;
    w.set_u(start + 4, words as u32);
}

fn write_ribbon(w: &mut W, p: &Program, d: &Ribbon, strings: &mut Strings) {
    let start = w.0.len();
    let tex = if d.tex >= 0 {
        p.textures.get(d.tex as usize).map(|t| strings.add(t, TEXT_TEXTURE) as i32).unwrap_or(-1)
    } else {
        -1
    };
    w.u(110);
    w.u(0); // Länge, unten gesetzt
    w.u(d.flags);
    w.i(d.priority);
    w.i(tex);
    w.u(d.rflags);
    w.fs(&[d.start, d.total, d.repeat, d.delay, d.seg_life]);
    w.fs(&d.org1);
    w.fs(&d.org2);
    w.fs(&[d.tex_row, d.tex_col, d.tex_interval, d.speed1, d.speed2]);
    w.i(d.emitter);
    w.u(d.extra.len() as u32);
    w.fs(&d.extra);
    let words = (w.0.len() - start) / 4;
    w.set_u(start + 4, words as u32);
}

fn write_grid(w: &mut W, p: &Program, d: &Grid, strings: &mut Strings) {
    let start = w.0.len();
    let tex = if d.tex >= 0 {
        p.textures.get(d.tex as usize).map(|t| strings.add(t, TEXT_TEXTURE) as i32).unwrap_or(-1)
    } else {
        -1
    };
    w.u(210);
    w.u(0); // Länge, unten gesetzt
    w.u(d.flags);
    w.i(d.priority);
    w.i(tex);
    w.u(d.gflags);
    w.fs(&[d.start, d.total, d.repeat, d.delay, d.tex_row, d.tex_col, d.tex_interval, d.speed1, d.speed2]);
    w.u(d.w);
    w.u(d.h);
    w.u(d.key_times.len() as u32);
    for v in &d.points {
        w.fs(v);
    }
    w.fs(&d.key_times);
    for v in &d.keys {
        w.fs(v);
    }
    write_keypoints(w, &d.keypoints);
    let words = (w.0.len() - start) / 4;
    w.set_u(start + 4, words as u32);
}

fn write_lightning(w: &mut W, p: &Program, d: &Lightning, strings: &mut Strings) {
    let start = w.0.len();
    let tex = if d.tex >= 0 {
        p.textures.get(d.tex as usize).map(|t| strings.add(t, TEXT_TEXTURE) as i32).unwrap_or(-1)
    } else {
        -1
    };
    w.u(d.kind);
    w.u(0); // Länge, unten gesetzt
    w.u(d.flags);
    w.i(d.priority);
    w.i(tex);
    w.u(d.lflags);
    w.u(d.name);
    w.fs(&[d.start, d.total, d.repeat, d.delay, d.tex_row, d.tex_col, d.tex_interval, d.speed1, d.speed2]);
    w.u(d.seed);
    w.u(d.segs);
    w.u(d.light_num);
    w.u(d.filter);
    w.u(d.render_side);
    w.fs(&[d.buf_len, d.noise_amp, d.noise_wave, d.persistence, d.octaves]);
    w.fs(&d.start_pos);
    w.fs(&d.end_pos);
    w.fs(&[d.wave_len, d.interval]);
    w.fs(&d.width);
    w.fs(&d.alpha);
    w.f(d.amplitude);
    w.fs(&d.normal);
    w.fs(&[d.verts_life, d.kp0_span, d.curve_len]);
    w.u(d.curve.len() as u32);
    for v in &d.curve {
        w.fs(v);
    }
    write_keypoints(w, &d.keypoints);
    let words = (w.0.len() - start) / 4;
    w.set_u(start + 4, words as u32);
}

fn write_model(w: &mut W, d: &Model, strings: &mut Strings) {
    let start = w.0.len();
    w.u(160);
    w.u(0); // Länge, unten gesetzt
    w.u(d.flags);
    w.u(d.mflags);
    w.u(d.index);
    w.i(d.layer);
    w.fs(&[d.start, d.total, d.repeat, d.delay]);
    w.i(d.loops);
    w.u(strings.add(&d.path, TEXT_MODEL));
    w.i(if d.act.is_empty() { -1 } else { strings.add(&d.act, TEXT_ACT) as i32 });
    write_keypoints(w, &d.keypoints);
    let words = (w.0.len() - start) / 4;
    w.set_u(start + 4, words as u32);
}

// Gebundene Elemente (Liste, Platz, Bahn) in der Reihenfolge der Listen
fn binds_of(p: &Program) -> Vec<(u32, usize, &BindTrack)> {
    fn add<'a>(v: &mut Vec<(u32, usize, &'a BindTrack)>, list: u32, b: Vec<Option<&'a BindTrack>>) {
        for (i, t) in b.into_iter().enumerate() {
            if let Some(t) = t {
                v.push((list, i, t));
            }
        }
    }
    let mut v: Vec<(u32, usize, &BindTrack)> = Vec::new();
    add(&mut v, BL_DECAL, p.decals.iter().map(|d| d.bind.as_deref()).collect());
    add(&mut v, BL_PARTICLE, p.particles.iter().map(|d| d.bind.as_deref()).collect());
    add(&mut v, BL_RING, p.rings.iter().map(|d| d.bind.as_deref()).collect());
    add(&mut v, BL_RIBBON, p.ribbons.iter().map(|d| d.bind.as_deref()).collect());
    add(&mut v, BL_GRID, p.grids.iter().map(|d| d.bind.as_deref()).collect());
    add(&mut v, BL_LIGHT, p.lights.iter().map(|d| d.bind.as_deref()).collect());
    add(&mut v, BL_CONTAINER, p.containers.iter().map(|d| d.bind.as_deref()).collect());
    add(&mut v, BL_LIGHTNING, p.lightnings.iter().map(|d| d.bind.as_deref()).collect());
    add(&mut v, BL_MODEL, p.models.iter().map(|d| d.bind.as_deref()).collect());
    v
}

fn write_bind(w: &mut W, list: u32, index: usize, t: &BindTrack) {
    let start = w.0.len();
    w.u(KIND_BIND);
    w.u(0); // Länge, unten gesetzt
    w.u(list);
    w.u(index as u32);
    w.u(t.len() as u32);
    let mut link = Some(t);
    while let Some(l) = link {
        w.u(l.flags);
        w.fs(&[l.start, l.total, l.repeat, l.delay]);
        write_keypoints(w, &l.keypoints);
        link = l.next.as_deref();
    }
    let words = (w.0.len() - start) / 4;
    w.set_u(start + 4, words as u32);
}

fn write_ps(w: &mut W, d: &PixelShader, strings: &mut Strings) {
    let start = w.0.len();
    w.u(KIND_PS);
    w.u(0); // Länge, unten gesetzt
    w.u(d.list);
    w.u(d.index);
    w.u(strings.add(&d.sdr, TEXT_SDR));
    w.i(if d.tex.is_empty() { -1 } else { strings.add(&d.tex, TEXT_TEXTURE) as i32 });
    w.u(d.consts.len() as u32);
    for c in &d.consts {
        w.i(c.index);
        w.i(c.loops);
        w.fs(&c.value);
        w.u(c.targets.len() as u32);
        for (iv, v) in &c.targets {
            w.i(*iv);
            w.fs(v);
        }
    }
    let words = (w.0.len() - start) / 4;
    w.set_u(start + 4, words as u32);
}

fn write_gfx(w: &mut W, p: &Program, strings: &mut Strings) {
    let binds = binds_of(p);
    w.u((p.decals.len() + p.particles.len() + p.rings.len() + p.lights.len() + p.containers.len() + p.ribbons.len()
        + p.grids.len() + p.lightnings.len() + p.models.len() + p.sounds.len() + needs_head_block(p) as usize + binds.len()
        + p.shaders.len() + paths_of(p).len()) as u32);
    w.u(p.head_flags);
    w.fs(&[p.global_loop, p.play_speed, p.default_alpha, p.default_scale, p.length_ms(), 0.0]);
    if needs_head_block(p) {
        write_head(w, &p.head);
    }
    for d in &p.decals {
        let start = w.0.len();
        let tex = if d.tex >= 0 {
            p.textures.get(d.tex as usize).map(|t| strings.add(t, TEXT_TEXTURE) as i32).unwrap_or(-1)
        } else {
            -1
        };
        w.u(d.kind);
        w.u(0); // Länge, unten gesetzt
        w.u(d.flags);
        w.i(d.priority);
        w.i(tex);
        w.fs(&[d.start, d.total, d.repeat, d.delay]);
        w.fs(&d.kp0_color);
        w.fs(&d.kp0_dir);
        w.fs(&d.kp0_pos);
        w.f(d.kp0_scale);
        w.u(d.ctrls.len() as u32);
        w.u(d.orbits.len() as u32);
        // Block der Art: Decal
        w.fs(&[d.width, d.height, d.org1, d.org2, d.tex_row, d.tex_col, d.tex_interval, d.speed1, d.speed2]);
        w.fs(&d.shift);
        for c in &d.ctrls {
            write_ctrl(w, c);
        }
        for o in &d.orbits {
            write_orbit(w, o);
        }
        let words = (w.0.len() - start) / 4;
        w.set_u(start + 4, words as u32);
    }
    for d in &p.particles {
        write_particle(w, p, d, strings);
    }
    for d in &p.rings {
        write_ring(w, p, d, strings);
    }
    for d in &p.ribbons {
        write_ribbon(w, p, d, strings);
    }
    for d in &p.grids {
        write_grid(w, p, d, strings);
    }
    for d in &p.lightnings {
        write_lightning(w, p, d, strings);
    }
    for d in &p.models {
        write_model(w, d, strings);
    }
    for d in &p.lights {
        write_light(w, d);
    }
    for d in &p.containers {
        write_container(w, d, strings);
    }
    for d in &p.sounds {
        write_sound(w, d, strings);
    }
    for (list, index, t) in binds {
        write_bind(w, list, index, t);
    }
    for d in &p.shaders {
        write_ps(w, d, strings);
    }
    for (list, index, kps) in paths_of(p) {
        let start = w.0.len();
        w.u(KIND_PATH);
        w.u(0); // Länge, unten gesetzt
        w.u(list);
        w.u(index as u32);
        write_keypoints(w, kps);
        let words = (w.0.len() - start) / 4;
        w.set_u(start + 4, words as u32);
    }
}

// Decals / Partikel / Bänder mit Pfad-Keypoints (S3g): (Liste, Platz, Keypoints)
fn paths_of(p: &Program) -> Vec<(u32, usize, &[KeyPoint])> {
    let mut v: Vec<(u32, usize, &[KeyPoint])> = Vec::new();
    for (i, d) in p.decals.iter().enumerate() {
        if !d.path.is_empty() {
            v.push((BL_DECAL, i, &d.path));
        }
    }
    for (i, d) in p.particles.iter().enumerate() {
        if !d.path.is_empty() {
            v.push((BL_PARTICLE, i, &d.path));
        }
    }
    for (i, d) in p.ribbons.iter().enumerate() {
        if !d.path.is_empty() {
            v.push((BL_RIBBON, i, &d.path));
        }
    }
    v
}

// Paket aus (Pfad, Programm); doppelte Pfade (gleich nach norm_path): der erste zählt
pub fn write(entries: &[(&str, &Program)]) -> Vec<u8> {
    let mut strings = Strings { list: Vec::new(), index: HashMap::new() };
    let mut data = W(Vec::new());
    let mut toc: Vec<(u64, u32, u32, u32)> = Vec::new(); // Hash, Text, Versatz, Größe
    let mut seen = std::collections::HashSet::new();
    for (path, p) in entries {
        let h = path_hash(path);
        if !seen.insert(h) {
            continue;
        }
        let name = strings.add(path, TEXT_PATH);
        data.align8();
        let at = data.0.len();
        write_gfx(&mut data, p, &mut strings);
        toc.push((h, name, at as u32, (data.0.len() - at) as u32));
    }
    data.align8();
    toc.sort_by_key(|e| e.0);

    let mut w = W(Vec::with_capacity(data.0.len() + 1024));
    w.0.extend_from_slice(MAGIC);
    w.u(FORMAT);
    w.u(COMPILER_ID as u32);
    w.u((COMPILER_ID >> 32) as u32);
    w.u(toc.len() as u32);
    w.u(strings.list.len() as u32);
    for _ in 6..HEAD_WORDS {
        w.u(0); // Versätze, unten gesetzt
    }
    let text_dir = w.0.len();
    let mut blob: Vec<u8> = Vec::new();
    for (s, kind) in &strings.list {
        w.u(blob.len() as u32);
        w.u(s.len() as u32);
        w.u(*kind);
        blob.extend_from_slice(s.as_bytes());
    }
    w.align8();
    let text_data = w.0.len();
    w.0.extend_from_slice(&blob);
    w.align8();
    let toc_at = w.0.len();
    for (h, name, at, size) in &toc {
        w.u(*h as u32);
        w.u((*h >> 32) as u32);
        w.u(*name);
        w.u(*at);
        w.u(*size);
        w.u(0);
    }
    w.align8();
    let data_at = w.0.len();
    w.0.extend_from_slice(&data.0);
    let total = w.0.len();
    w.set_u(6 * 4, text_dir as u32);
    w.set_u(7 * 4, text_data as u32);
    w.set_u(8 * 4, toc_at as u32);
    w.set_u(9 * 4, data_at as u32);
    w.set_u(10 * 4, data.0.len() as u32);
    w.set_u(11 * 4, total as u32);
    w.0
}

// ---------------------------------------------------------------- Lesen

fn word(b: &[u8], at: usize) -> Result<[u8; 4], String> {
    b.get(at..at + 4).map(|s| [s[0], s[1], s[2], s[3]]).ok_or_else(|| format!("Paket zu kurz (Byte {})", at))
}
fn ru(b: &[u8], at: usize) -> Result<u32, String> {
    Ok(u32::from_le_bytes(word(b, at)?))
}

pub struct Pack {
    bytes: Vec<u8>, // die ganze Datei (open) oder nur Kopf, Texte und Inhaltsverzeichnis (open_head: bis data)
    size: usize,    // Größe der ganzen Datei
    count: usize,
    text_count: usize,
    text_dir: usize,
    text_data: usize,
    toc: usize,
    data: usize,
    data_size: usize,
    pub compiler: u64,
}

impl Pack {
    pub fn open(bytes: Vec<u8>) -> Result<Pack, String> {
        let size = bytes.len();
        Pack::open_head(bytes, size)
    }

    // Wie viele Byte vom Anfang der Datei open_head braucht (aus den ersten HEAD_WORDS Wörtern), None = kein Kopf
    pub fn head_size(b: &[u8]) -> Option<usize> {
        (b.len() >= HEAD_WORDS * 4 && &b[0..4] == MAGIC).then(|| ru(b, 9 * 4).unwrap_or(0) as usize)
    }

    // bytes: mindestens alles vor den GFX-Blöcken; size: Größe der ganzen Datei. Die Blöcke reicht dann program_block herein (der
    // Client liest sie einzeln aus dem Daten-Paket, statt 92 MB im Speicher zu halten - Performance-Fahrplan 4 R2)
    pub fn open_head(bytes: Vec<u8>, size: usize) -> Result<Pack, String> {
        let b = &bytes;
        if b.len() < 8 || &b[0..4] != MAGIC {
            return Err("kein GFX-Kompilat (Kennung FWGX fehlt)".to_string());
        }
        let ver = ru(b, 4)?;
        if ver != FORMAT {
            return Err(format!("Kompilat hat Formatversion {}, diese Laufzeit kennt nur {} - GFX in der Leiste EXPORT neu \
                übersetzen", ver, FORMAT));
        }
        if b.len() < HEAD_WORDS * 4 {
            return Err("Kopf des Kompilats abgeschnitten".to_string());
        }
        let r = |i: usize| ru(b, i * 4).map(|v| v as usize);
        let p = Pack {
            compiler: ru(b, 8)? as u64 | (ru(b, 12)? as u64) << 32,
            count: r(4)?,
            text_count: r(5)?,
            text_dir: r(6)?,
            text_data: r(7)?,
            toc: r(8)?,
            data: r(9)?,
            data_size: r(10)?,
            bytes: Vec::new(),
            size,
        };
        if r(11)? != size {
            return Err(format!("Kompilat ist {} Byte groß, laut Kopf {}", size, r(11)?));
        }
        let fits = |at: usize, n: usize| at.checked_add(n).map(|e| e <= b.len()).unwrap_or(false);
        if !fits(p.text_dir, p.text_count.saturating_mul(12)) || !fits(p.toc, p.count.saturating_mul(TOC_WORDS * 4))
            || p.data.checked_add(p.data_size).map(|e| e > size).unwrap_or(true) || p.data > b.len() || p.text_data > b.len() {
            return Err("Verzeichnisse des Kompilats liegen außerhalb der Datei".to_string());
        }
        for i in 0..p.text_count {
            let at = p.text_dir + i * 12;
            let (o, l) = (ru(b, at)? as usize, ru(b, at + 4)? as usize);
            if !fits(p.text_data.saturating_add(o), l) || std::str::from_utf8(&b[p.text_data + o..p.text_data + o + l]).is_err() {
                return Err(format!("Text {} des Kompilats ungültig", i));
            }
        }
        let mut last = 0u64;
        for i in 0..p.count {
            let at = p.toc + i * TOC_WORDS * 4;
            let h = ru(b, at)? as u64 | (ru(b, at + 4)? as u64) << 32;
            let (name, o, s) = (ru(b, at + 8)? as usize, ru(b, at + 12)? as usize, ru(b, at + 16)? as usize);
            if (i > 0 && h < last) || name >= p.text_count || o.checked_add(s).map(|e| e > p.data_size).unwrap_or(true)
                || o % 8 != 0 {
                return Err(format!("Inhaltsverzeichnis des Kompilats ungültig (Eintrag {})", i));
            }
            last = h;
        }
        Ok(Pack { bytes, ..p })
    }

    pub fn count(&self) -> usize {
        self.count
    }

    pub fn compiler_matches(&self) -> bool {
        self.compiler == COMPILER_ID
    }

    pub fn size(&self) -> usize {
        self.size
    }

    // Byte des Pakets, die dieses Verzeichnis im Speicher hält
    pub fn held(&self) -> usize {
        self.bytes.len()
    }

    // Lage eines GFX-Blocks in der Datei: (Versatz, Länge)
    pub fn block(&self, i: usize) -> Option<(usize, usize)> {
        (i < self.count).then(|| (self.data + self.toc_word(i, 3) as usize, self.toc_word(i, 4) as usize))
    }

    // (Versatz, Länge, Art) eines Texts - in open() geprüft
    fn text(&self, i: usize) -> (&str, u32) {
        let at = self.text_dir + i * 12;
        let b = &self.bytes;
        let o = u32::from_le_bytes([b[at], b[at + 1], b[at + 2], b[at + 3]]) as usize;
        let l = u32::from_le_bytes([b[at + 4], b[at + 5], b[at + 6], b[at + 7]]) as usize;
        let k = u32::from_le_bytes([b[at + 8], b[at + 9], b[at + 10], b[at + 11]]);
        (std::str::from_utf8(&b[self.text_data + o..self.text_data + o + l]).unwrap_or(""), k)
    }

    pub fn texts_of_kind(&self, kind: u32) -> Vec<String> {
        (0..self.text_count).map(|i| self.text(i)).filter(|(_, k)| *k == kind).map(|(s, _)| s.to_string()).collect()
    }

    fn toc_word(&self, i: usize, w: usize) -> u32 {
        let at = self.toc + i * TOC_WORDS * 4 + w * 4;
        u32::from_le_bytes([self.bytes[at], self.bytes[at + 1], self.bytes[at + 2], self.bytes[at + 3]])
    }

    pub fn path(&self, i: usize) -> String {
        self.text(self.toc_word(i, 2) as usize).0.to_string()
    }

    // Eintrag eines Pfads (Groß / klein und \ / egal) durch Halbieren im Inhaltsverzeichnis
    pub fn find(&self, path: &str) -> Option<usize> {
        let h = path_hash(path);
        let norm = norm_path(path);
        let (mut lo, mut hi) = (0usize, self.count);
        while lo < hi {
            let mid = (lo + hi) / 2;
            let mh = self.toc_word(mid, 0) as u64 | (self.toc_word(mid, 1) as u64) << 32;
            if mh < h {
                lo = mid + 1;
            } else {
                hi = mid;
            }
        }
        let mut i = lo;
        while i < self.count && (self.toc_word(i, 0) as u64 | (self.toc_word(i, 1) as u64) << 32) == h {
            if norm_path(&self.path(i)) == norm {
                return Some(i);
            }
            i += 1;
        }
        None
    }

    // Programm eines Eintrags aus seinem festen Block (Grenzen geprüft)
    pub fn program(&self, i: usize) -> Result<Program, String> {
        let (at, len) = self.block(i).ok_or_else(|| format!("Eintrag {} gibt es nicht", i))?;
        let b = self.bytes.get(at..at + len).ok_or_else(|| format!("Block {} ist nicht geladen", i))?;
        self.program_block(b)
    }

    // Programm aus seinem Block (Lage: block)
    pub fn program_block(&self, b: &[u8]) -> Result<Program, String> {
        let end = b.len();
        if end < GFX_HEAD * 4 {
            return Err("GFX-Block zu kurz".to_string());
        }
        let mut r = R { b, at: 0 };
        let n = r.u()? as usize;
        let mut p = Program { head_flags: r.u()?, ..Default::default() };
        let h: [f32; 6] = r.fa()?;
        p.global_loop = h[0];
        p.play_speed = h[1];
        p.default_alpha = h[2];
        p.default_scale = h[3];
        let mut local: HashMap<i32, i32> = HashMap::new();
        let mut binds: Vec<(u32, usize, BindTrack)> = Vec::new();
        let mut paths: Vec<(u32, usize, Vec<KeyPoint>)> = Vec::new();
        for _ in 0..n {
            let el_start = r.at;
            let kind = r.u()?;
            let words = r.u()? as usize;
            // Pixel-Shader ohne PSConst: 7 Wörter, Pfad-Keypoints: 5 + Keypoints
            let min_words = match kind {
                KIND_PS => PS_HEAD,
                KIND_PATH => PATH_HEAD,
                _ => P_HEAD.min(EL_HEAD),
            };
            if words < min_words || el_start + words * 4 > end {
                return Err(format!("Element-Block mit {} Wörtern passt nicht", words));
            }
            if (120..=125).contains(&kind) {
                let d = self.read_particle(&mut r, kind, words, &mut p, &mut local)?;
                p.particles.push(d);
                continue;
            }
            if kind == 130 {
                p.lights.push(read_light(&mut r, words)?);
                continue;
            }
            if kind == KIND_HEAD {
                p.head = read_head(&mut r, words)?;
                continue;
            }
            if kind == KIND_BIND {
                binds.push(read_bind(&mut r, words)?);
                continue;
            }
            if kind == KIND_PS {
                let d = self.read_ps(&mut r, words)?;
                p.shaders.push(d);
                continue;
            }
            if kind == KIND_PATH {
                let list = r.u()?;
                let index = r.u()? as usize;
                paths.push((list, index, read_keypoints(&mut r, words, PATH_HEAD)?));
                continue;
            }
            if kind == 170 {
                let d = self.read_sound(&mut r, words)?;
                p.sounds.push(d);
                continue;
            }
            if kind == 140 {
                let d = self.read_ring(&mut r, words, &mut p, &mut local)?;
                p.rings.push(d);
                continue;
            }
            if kind == 200 {
                let d = self.read_container(&mut r, words)?;
                p.containers.push(d);
                continue;
            }
            if kind == 110 {
                let d = self.read_ribbon(&mut r, words, &mut p, &mut local)?;
                p.ribbons.push(d);
                continue;
            }
            if kind == 160 {
                let d = self.read_model(&mut r, words)?;
                p.models.push(d);
                continue;
            }
            if kind == 150 || kind == 152 {
                let d = self.read_lightning(&mut r, kind, words, &mut p, &mut local)?;
                p.lightnings.push(d);
                continue;
            }
            if kind == 210 {
                let d = self.read_grid(&mut r, words, &mut p, &mut local)?;
                p.grids.push(d);
                continue;
            }
            if !(100..=102).contains(&kind) || words < EL_HEAD {
                return Err(format!("Element-Art {} kennt diese Laufzeit nicht", kind));
            }
            let mut d = Decal { kind, flags: r.u()?, priority: r.i()?, ..Default::default() };
            let tex = r.i()?;
            if tex >= 0 {
                if tex as usize >= self.text_count {
                    return Err(format!("Textur {} gibt es nicht", tex));
                }
                let next = p.textures.len() as i32;
                let li = *local.entry(tex).or_insert(next);
                if li == next {
                    p.textures.push(self.text(tex as usize).0.to_string());
                }
                d.tex = li;
            } else {
                d.tex = -1;
            }
            let t: [f32; 4] = r.fa()?;
            d.start = t[0];
            d.total = t[1];
            d.repeat = t[2];
            d.delay = t[3];
            d.kp0_color = r.fa()?;
            d.kp0_dir = r.fa()?;
            d.kp0_pos = r.fa()?;
            d.kp0_scale = r.f()?;
            let nc = r.u()? as usize;
            let no = r.u()? as usize;
            if EL_HEAD + DECAL_BODY + nc * CTRL_WORDS + no * ORBIT_WORDS != words {
                return Err("Element-Block hat eine falsche Länge".to_string());
            }
            let body: [f32; 9] = r.fa()?;
            d.width = body[0];
            d.height = body[1];
            d.org1 = body[2];
            d.org2 = body[3];
            d.tex_row = body[4];
            d.tex_col = body[5];
            d.tex_interval = body[6];
            d.speed1 = body[7];
            d.speed2 = body[8];
            d.shift = r.fa()?;
            for _ in 0..nc {
                d.ctrls.push(read_ctrl(&mut r)?);
            }
            for _ in 0..no {
                d.orbits.push(read_orbit(&mut r)?);
            }
            p.decals.push(d);
        }
        for (list, i, t) in binds {
            let b = Some(Box::new(t));
            let slot = match list {
                BL_DECAL => p.decals.get_mut(i).map(|d| &mut d.bind),
                BL_PARTICLE => p.particles.get_mut(i).map(|d| &mut d.bind),
                BL_RING => p.rings.get_mut(i).map(|d| &mut d.bind),
                BL_RIBBON => p.ribbons.get_mut(i).map(|d| &mut d.bind),
                BL_GRID => p.grids.get_mut(i).map(|d| &mut d.bind),
                BL_LIGHT => p.lights.get_mut(i).map(|d| &mut d.bind),
                BL_CONTAINER => p.containers.get_mut(i).map(|d| &mut d.bind),
                BL_LIGHTNING => p.lightnings.get_mut(i).map(|d| &mut d.bind),
                BL_MODEL => p.models.get_mut(i).map(|d| &mut d.bind),
                _ => None,
            };
            match slot {
                Some(s) => *s = b,
                None => return Err(format!("gebundenes Element {} in Liste {} gibt es nicht", i, list)),
            }
            if list == BL_PARTICLE {
                crate::bind::fill_table(&mut p.particles[i]);
            }
        }
        for (list, i, kps) in paths {
            let slot = match list {
                BL_DECAL => p.decals.get_mut(i).map(|d| &mut d.path),
                BL_PARTICLE => p.particles.get_mut(i).map(|d| &mut d.path),
                BL_RIBBON => p.ribbons.get_mut(i).map(|d| &mut d.path),
                _ => None,
            };
            match slot {
                Some(s) => *s = kps,
                None => return Err(format!("Element {} in Liste {} mit Pfad gibt es nicht", i, list)),
            }
        }
        for d in &p.particles {
            if d.pflags & PA_DUMMY != 0 && d.dummy >= 0
                && p.containers.get(d.dummy as usize).map(|c| c.cflags & CO_DUMMY == 0).unwrap_or(true) {
                return Err(format!("Dummy-Container {} gibt es nicht", d.dummy));
            }
        }
        for d in p.ribbons.iter().filter(|d| d.rflags & RB_DUMMY != 0) {
            if d.emitter < 0 || d.emitter as usize >= p.particles.len() {
                return Err(format!("Band an Partikel-Element {}, das es nicht gibt", d.emitter));
            }
        }
        Ok(p)
    }

    fn texture_of(&self, tex: i32, p: &mut Program, local: &mut HashMap<i32, i32>) -> Result<i32, String> {
        if tex < 0 {
            return Ok(-1);
        }
        if tex as usize >= self.text_count {
            return Err(format!("Textur {} gibt es nicht", tex));
        }
        let next = p.textures.len() as i32;
        let li = *local.entry(tex).or_insert(next);
        if li == next {
            p.textures.push(self.text(tex as usize).0.to_string());
        }
        Ok(li)
    }

    fn read_particle(&self, r: &mut R, kind: u32, words: usize, p: &mut Program, local: &mut HashMap<i32, i32>)
        -> Result<Particle, String> {
        let mut d = Particle { kind, flags: r.u()?, priority: r.i()?, ..Default::default() };
        let tex = r.i()?;
        d.tex = self.texture_of(tex, p, local)?;
        let t: [f32; 4] = r.fa()?;
        d.start = t[0];
        d.total = t[1];
        d.repeat = t[2];
        d.delay = t[3];
        d.pflags = r.u()?;
        d.seed = r.u()?;
        d.pool = r.u()?;
        d.kp0_pos = r.fa()?;
        d.kp0_dir = r.fa()?;
        let k: [f32; 3] = r.fa()?;
        d.kp0_scale = k[0];
        d.kp0_rad = k[1];
        d.kp0_alpha = k[2];
        d.axis_pos = r.fa()?;
        let m: [f32; 6] = r.fa()?;
        d.rate = m[0];
        d.ttl = m[1];
        d.quota = m[2];
        d.speed = m[3];
        d.par_acc = m[4];
        d.acc = m[5];
        d.acc_dir = r.fa()?;
        let sr: [f32; 4] = r.fa()?;
        d.scale_min = sr[0];
        d.scale_max = sr[1];
        d.rot_min = sr[2];
        d.rot_max = sr[3];
        d.col_min = r.fa()?;
        d.col_max = r.fa()?;
        d.angle = r.f()?;
        d.par_ini = r.fa()?;
        d.drag_pow = r.f()?;
        d.area = r.fa()?;
        let a: [f32; 4] = r.fa()?;
        d.alpha_seg = a[0];
        d.beta_seg = a[1];
        d.avg_ring = a[2];
        d.avg_cycle = a[3];
        let q: [f32; 5] = r.fa()?;
        d.width = q[0];
        d.height = q[1];
        d.org1 = q[2];
        d.org2 = q[3];
        d.zoff = q[4];
        let u: [f32; 5] = r.fa()?;
        d.tex_row = u[0];
        d.tex_col = u[1];
        d.tex_interval = u[2];
        d.speed1 = u[3];
        d.speed2 = u[4];
        d.dummy = r.i()?;
        let nc = r.u()? as usize;
        let no = r.u()? as usize;
        let na = r.u()? as usize;
        let cv: [f32; 3] = r.fa()?;
        d.radius = cv[0];
        d.avg_seg = cv[1];
        d.avg_steps = cv[2];
        let ncurve = r.u()? as usize;
        if P_HEAD + P_BODY + (nc + na) * CTRL_WORDS + no * ORBIT_WORDS + ncurve * 4 != words {
            return Err("Partikel-Block hat eine falsche Länge".to_string());
        }
        if d.pool > 750 {
            return Err(format!("Partikel-Pool {} zu groß", d.pool));
        }
        for _ in 0..nc {
            d.ctrls.push(read_ctrl(r)?);
        }
        for _ in 0..no {
            d.orbits.push(read_orbit(r)?);
        }
        for _ in 0..na {
            d.affectors.push(read_ctrl(r)?);
        }
        for _ in 0..ncurve {
            d.curve.push(r.fa()?);
        }
        Ok(d)
    }

    fn read_ring(&self, r: &mut R, words: usize, p: &mut Program, local: &mut HashMap<i32, i32>) -> Result<Ring, String> {
        if words < R_HEAD {
            return Err("Ring-Block zu kurz".to_string());
        }
        let mut d = Ring { flags: r.u()?, priority: r.i()?, ..Default::default() };
        let tex = r.i()?;
        d.tex = self.texture_of(tex, p, local)?;
        d.rflags = r.u()?;
        let v: [f32; 7] = r.fa()?;
        d.start = v[0];
        d.total = v[1];
        d.repeat = v[2];
        d.delay = v[3];
        d.radius = v[4];
        d.height = v[5];
        d.pitch = v[6];
        d.sects = r.u()?;
        if d.sects > 4096 {
            return Err(format!("Ring mit {} Segmenten", d.sects));
        }
        let t: [f32; 5] = r.fa()?;
        d.tex_row = t[0];
        d.tex_col = t[1];
        d.tex_interval = t[2];
        d.speed1 = t[3];
        d.speed2 = t[4];
        d.keypoints = read_keypoints(r, words, R_HEAD)?;
        Ok(d)
    }

    fn read_ribbon(&self, r: &mut R, words: usize, p: &mut Program, local: &mut HashMap<i32, i32>) -> Result<Ribbon, String> {
        if words < B_HEAD {
            return Err("Band-Block zu kurz".to_string());
        }
        let mut d = Ribbon { flags: r.u()?, priority: r.i()?, ..Default::default() };
        let tex = r.i()?;
        d.tex = self.texture_of(tex, p, local)?;
        d.rflags = r.u()?;
        let v: [f32; 5] = r.fa()?;
        d.start = v[0];
        d.total = v[1];
        d.repeat = v[2];
        d.delay = v[3];
        d.seg_life = v[4];
        d.org1 = r.fa()?;
        d.org2 = r.fa()?;
        let t: [f32; 5] = r.fa()?;
        d.tex_row = t[0];
        d.tex_col = t[1];
        d.tex_interval = t[2];
        d.speed1 = t[3];
        d.speed2 = t[4];
        d.emitter = r.i()?;
        let nx = r.u()? as usize;
        if B_HEAD + nx != words {
            return Err("Band-Block hat eine falsche Länge".to_string());
        }
        for _ in 0..nx {
            d.extra.push(r.f()?);
        }
        Ok(d)
    }

    fn read_grid(&self, r: &mut R, words: usize, p: &mut Program, local: &mut HashMap<i32, i32>) -> Result<Grid, String> {
        if words < G_HEAD + 1 {
            return Err("Gitter-Block zu kurz".to_string());
        }
        let mut d = Grid { flags: r.u()?, priority: r.i()?, ..Default::default() };
        let tex = r.i()?;
        d.tex = self.texture_of(tex, p, local)?;
        d.gflags = r.u()?;
        let v: [f32; 9] = r.fa()?;
        d.start = v[0];
        d.total = v[1];
        d.repeat = v[2];
        d.delay = v[3];
        d.tex_row = v[4];
        d.tex_col = v[5];
        d.tex_interval = v[6];
        d.speed1 = v[7];
        d.speed2 = v[8];
        d.w = r.u()?;
        d.h = r.u()?;
        let nk = r.u()? as usize;
        let n = d.w as usize * d.h as usize;
        if n > 4096 || nk > 5 {
            return Err(format!("Gitter {} x {} mit {} Schlüsseln", d.w, d.h, nk));
        }
        let head = G_HEAD + n * 7 + nk + nk * n * 7 + 1;
        if head > words {
            return Err("Gitter-Block hat eine falsche Länge".to_string());
        }
        for _ in 0..n {
            d.points.push(r.fa()?);
        }
        for _ in 0..nk {
            d.key_times.push(r.f()?);
        }
        for _ in 0..nk * n {
            d.keys.push(r.fa()?);
        }
        d.keypoints = read_keypoints(r, words, head)?;
        Ok(d)
    }

    fn read_lightning(&self, r: &mut R, kind: u32, words: usize, p: &mut Program, local: &mut HashMap<i32, i32>)
        -> Result<Lightning, String> {
        if words < LT_HEAD + 1 {
            return Err("Blitz-Block zu kurz".to_string());
        }
        let mut d = Lightning { kind, flags: r.u()?, priority: r.i()?, ..Default::default() };
        let tex = r.i()?;
        d.tex = self.texture_of(tex, p, local)?;
        d.lflags = r.u()?;
        d.name = r.u()?;
        let v: [f32; 9] = r.fa()?;
        d.start = v[0];
        d.total = v[1];
        d.repeat = v[2];
        d.delay = v[3];
        d.tex_row = v[4];
        d.tex_col = v[5];
        d.tex_interval = v[6];
        d.speed1 = v[7];
        d.speed2 = v[8];
        d.seed = r.u()?;
        d.segs = r.u()?;
        d.light_num = r.u()?;
        d.filter = r.u()?;
        d.render_side = r.u()?;
        let nz: [f32; 5] = r.fa()?;
        d.buf_len = nz[0];
        d.noise_amp = nz[1];
        d.noise_wave = nz[2];
        d.persistence = nz[3];
        d.octaves = nz[4];
        d.start_pos = r.fa()?;
        d.end_pos = r.fa()?;
        let wi: [f32; 2] = r.fa()?;
        d.wave_len = wi[0];
        d.interval = wi[1];
        d.width = r.fa()?;
        d.alpha = r.fa()?;
        d.amplitude = r.f()?;
        d.normal = r.fa()?;
        let t: [f32; 3] = r.fa()?;
        d.verts_life = t[0];
        d.kp0_span = t[1];
        d.curve_len = t[2];
        let nc = r.u()? as usize;
        if d.segs > 4096 || d.light_num > 4096 || nc > 3 * 4097 {
            return Err(format!("Blitz mit {} Segmenten / {} Blitzen / {} Kurven-Einträgen", d.segs, d.light_num, nc));
        }
        let head = LT_HEAD + nc * 3 + 1;
        if head > words {
            return Err("Blitz-Block hat eine falsche Länge".to_string());
        }
        for _ in 0..nc {
            d.curve.push(r.fa()?);
        }
        d.keypoints = read_keypoints(r, words, head)?;
        Ok(d)
    }

    fn read_model(&self, r: &mut R, words: usize) -> Result<Model, String> {
        if words < M_HEAD {
            return Err("Modell-Block zu kurz".to_string());
        }
        let mut d = Model { flags: r.u()?, mflags: r.u()?, index: r.u()?, layer: r.i()?, ..Default::default() };
        let t: [f32; 4] = r.fa()?;
        d.start = t[0];
        d.total = t[1];
        d.repeat = t[2];
        d.delay = t[3];
        d.loops = r.i()?;
        let path = r.u()? as usize;
        let act = r.i()?;
        if path >= self.text_count || act >= self.text_count as i32 {
            return Err("Text eines Modells gibt es nicht".to_string());
        }
        d.path = self.text(path).0.to_string();
        if act >= 0 {
            d.act = self.text(act as usize).0.to_string();
        }
        d.keypoints = read_keypoints(r, words, M_HEAD)?;
        Ok(d)
    }

    fn read_container(&self, r: &mut R, words: usize) -> Result<Container, String> {
        if words < C_HEAD {
            return Err("Container-Block zu kurz".to_string());
        }
        let mut d = Container { flags: r.u()?, cflags: r.u()?, ..Default::default() };
        let path = r.u()? as usize;
        if path >= self.text_count {
            return Err(format!("GfxPath {} gibt es nicht", path));
        }
        d.path = self.text(path).0.to_string();
        let v: [f32; 5] = r.fa()?;
        d.start = v[0];
        d.total = v[1];
        d.repeat = v[2];
        d.delay = v[3];
        d.play_speed = v[4];
        d.keypoints = read_keypoints(r, words, C_HEAD)?;
        Ok(d)
    }

    // Block KIND_PS -> Pixel-Shader eines Elements (S3f)
    fn read_ps(&self, r: &mut R, words: usize) -> Result<PixelShader, String> {
        if words < PS_HEAD {
            return Err("Pixel-Shader-Block zu kurz".to_string());
        }
        let mut d = PixelShader { list: r.u()?, index: r.u()?, ..Default::default() };
        let sdr = r.u()? as usize;
        let tex = r.i()?;
        if sdr >= self.text_count || (tex >= 0 && tex as usize >= self.text_count) {
            return Err("Text des Pixel-Shaders gibt es nicht".to_string());
        }
        d.sdr = self.text(sdr).0.to_string();
        if tex >= 0 {
            d.tex = self.text(tex as usize).0.to_string();
        }
        let n = r.u()? as usize;
        let mut used = PS_HEAD;
        for _ in 0..n {
            used += PS_CONST_WORDS;
            if used > words {
                return Err("PSConst passen nicht in den Block".to_string());
            }
            let mut c = PsTrack { index: r.i()?, loops: r.i()?, value: r.fa()?, ..Default::default() };
            let nt = r.u()? as usize;
            used += nt * 5;
            if used > words {
                return Err("Ziele der PSConst passen nicht in den Block".to_string());
            }
            for _ in 0..nt {
                let iv = r.i()?;
                c.targets.push((iv, r.fa()?));
            }
            d.consts.push(c);
        }
        if used != words {
            return Err("Pixel-Shader-Block hat eine falsche Länge".to_string());
        }
        Ok(d)
    }

    fn read_sound(&self, r: &mut R, words: usize) -> Result<Sound, String> {
        if words < S_HEAD {
            return Err("Klang-Block zu kurz".to_string());
        }
        let mut d = Sound { flags: r.u()?, ..Default::default() };
        let n = r.u()? as usize;
        if S_HEAD + n > words {
            return Err("Pfade des Klangs passen nicht in den Block".to_string());
        }
        let v: [f32; 10] = r.fa()?;
        d.start = v[0];
        d.total = v[1];
        d.repeat = v[2];
        d.delay = v[3];
        d.vol_min = v[4];
        d.vol_max = v[5];
        d.pitch_min = v[6];
        d.pitch_max = v[7];
        d.min_dist = v[8];
        d.max_dist = v[9];
        for _ in 0..n {
            let t = r.u()? as usize;
            if t >= self.text_count {
                return Err(format!("Klang-Datei {} gibt es nicht", t));
            }
            d.paths.push(self.text(t).0.to_string());
        }
        d.keypoints = read_keypoints(r, words, S_HEAD + n)?;
        Ok(d)
    }

    pub fn program_of(&self, path: &str) -> Result<Program, String> {
        match self.find(path) {
            Some(i) => self.program(i),
            None => Err(format!("{} ist nicht im Kompilat", path)),
        }
    }
}

struct R<'a> {
    b: &'a [u8],
    at: usize,
}

impl<'a> R<'a> {
    fn w(&mut self) -> Result<[u8; 4], String> {
        let x = word(self.b, self.at)?;
        self.at += 4;
        Ok(x)
    }
    fn u(&mut self) -> Result<u32, String> {
        Ok(u32::from_le_bytes(self.w()?))
    }
    fn i(&mut self) -> Result<i32, String> {
        Ok(i32::from_le_bytes(self.w()?))
    }
    fn f(&mut self) -> Result<f32, String> {
        Ok(f32::from_le_bytes(self.w()?))
    }
    fn fa<const N: usize>(&mut self) -> Result<[f32; N], String> {
        let mut a = [0.0f32; N];
        for x in a.iter_mut() {
            *x = self.f()?;
        }
        Ok(a)
    }
}

// Einzelne GFX als Paket mit einem Eintrag (Pfad "") und zurück
pub fn single(p: &Program) -> Vec<u8> {
    write(&[("", p)])
}

pub fn read_single(bytes: &[u8]) -> Result<Program, String> {
    let pack = Pack::open(bytes.to_vec())?;
    // Kopien an Partikeln ("#n") stehen als eigene Einträge daneben
    match (0..pack.count()).find(|i| !crate::compile::is_sub(&pack.path(*i))) {
        Some(i) => pack.program(i),
        None => Err("Kompilat ist leer".to_string()),
    }
}

// Keypoints am Ende eines Blocks mit head Wörtern Kopf (Anzahl als letztes Wort des Kopfs); Länge geprüft
fn read_keypoints(r: &mut R, words: usize, head: usize) -> Result<Vec<KeyPoint>, String> {
    let mut used = head;
    let out = read_kps(r, words, &mut used)?;
    if used != words {
        return Err("Block mit Keypoints hat eine falsche Länge".to_string());
    }
    Ok(out)
}

// Keypoints ab der Anzahl; used zählt die Wörter des Blocks mit (Kopf vorher eingerechnet, Anzahl in KP_WORDS enthalten)
fn read_kps(r: &mut R, words: usize, used: &mut usize) -> Result<Vec<KeyPoint>, String> {
    let nk = r.u()? as usize;
    let mut out = Vec::new();
    for _ in 0..nk {
        *used += KP_WORDS;
        if *used > words {
            return Err("Keypoints passen nicht in den Block".to_string());
        }
        let mut k = KeyPoint { span: r.f()?, interp: r.u()?, ..Default::default() };
        k.pos = r.fa()?;
        k.dir = r.fa()?;
        k.color = r.fa()?;
        let sr: [f32; 2] = r.fa()?;
        k.scale = sr[0];
        k.rad = sr[1];
        let nc = r.u()? as usize;
        *used += nc * CTRL_WORDS;
        if *used > words {
            return Err("Keypoints passen nicht in den Block".to_string());
        }
        for _ in 0..nc {
            k.ctrls.push(read_ctrl(r)?);
        }
        let ncv = r.u()? as usize;
        for _ in 0..ncv {
            *used += 1;
            if *used > words {
                return Err("Pfade der Keypoints passen nicht in den Block".to_string());
            }
            let np = r.u()? as usize;
            *used += np * CURVE_PT_WORDS;
            if *used > words {
                return Err("Pfad-Punkte passen nicht in den Block".to_string());
            }
            let mut cv = KpCurve::default();
            for _ in 0..np {
                cv.points.push(r.fa()?);
                cv.ratios.push(r.f()?);
                cv.quats.push(r.fa()?);
            }
            k.curves.push(cv);
        }
        out.push(k);
    }
    Ok(out)
}

fn read_head(r: &mut R, words: usize) -> Result<HeadExtra, String> {
    if words != HX_WORDS {
        return Err("Block der Kopf-Werte hat eine falsche Länge".to_string());
    }
    let mut h = HeadExtra::default();
    let fd: [f32; 2] = r.fa()?;
    h.fade_start = fd[0];
    h.fade_end = fd[1];
    h.shake = r.u()?;
    let v: [f32; 7] = r.fa()?;
    h.shake_start = v[0];
    h.shake_end = v[1];
    h.shake_amp = v[2];
    h.shake_wave = v[3];
    h.shake_pers = v[4];
    h.shake_oct = v[5];
    h.shake_period = v[6];
    h.shake_by_dist = r.u()? != 0;
    h.shake_attenu = r.f()?;
    h.shake_damp = r.u()?;
    Ok(h)
}

// Block KIND_BIND -> (Liste, Platz, Bahn mit ihren Gliedern)
fn read_bind(r: &mut R, words: usize) -> Result<(u32, usize, BindTrack), String> {
    if words < BIND_HEAD + LINK_WORDS {
        return Err("BindEle-Block zu kurz".to_string());
    }
    let list = r.u()?;
    let index = r.u()? as usize;
    let n = r.u()? as usize;
    if n == 0 || n > 64 {
        return Err(format!("BindEle-Block mit {} Gliedern", n));
    }
    let mut used = BIND_HEAD;
    let mut links: Vec<BindTrack> = Vec::with_capacity(n);
    for _ in 0..n {
        used += LINK_WORDS;
        if used > words {
            return Err("BindEle-Glieder passen nicht in den Block".to_string());
        }
        let flags = r.u()?;
        let t: [f32; 4] = r.fa()?;
        let keypoints = read_kps(r, words, &mut used)?;
        links.push(BindTrack { flags, start: t[0], total: t[1], repeat: t[2], delay: t[3], keypoints, next: None });
    }
    if used != words {
        return Err("BindEle-Block hat eine falsche Länge".to_string());
    }
    let mut out: Option<BindTrack> = None;
    while let Some(mut l) = links.pop() {
        l.next = out.map(Box::new);
        out = Some(l);
    }
    Ok((list, index, out.unwrap()))
}

fn read_light(r: &mut R, words: usize) -> Result<Light, String> {
    if words < L_HEAD {
        return Err("Licht-Block zu kurz".to_string());
    }
    let mut d = Light { flags: r.u()?, kind: r.u()?, ..Default::default() };
    let v: [f32; 10] = r.fa()?;
    d.start = v[0];
    d.total = v[1];
    d.repeat = v[2];
    d.delay = v[3];
    d.range = v[4];
    d.decay = v[5];
    d.energy = v[6];
    d.specular = v[7];
    d.spot_angle = v[8];
    d.spot_att = v[9];
    d.keypoints = read_keypoints(r, words, L_HEAD)?;
    Ok(d)
}

fn read_ctrl(r: &mut R) -> Result<CtrlEntry, String> {
    let mut c = CtrlEntry { ty: r.u()?, blocked: r.u()? != 0, ..Default::default() };
    let t: [f32; 6] = r.fa()?;
    c.start = t[0];
    c.end = t[1];
    c.base = t[2];
    c.dur = t[3];
    c.vel = t[4];
    c.acc = t[5];
    c.a = r.fa()?;
    c.b = r.fa()?;
    for s in c.stages.iter_mut() {
        *s = r.fa()?;
    }
    Ok(c)
}

fn read_orbit(r: &mut R) -> Result<OrbitEntry, String> {
    let mut o = OrbitEntry { ty: r.u()?, ..Default::default() };
    let t: [f32; 6] = r.fa()?;
    o.start = t[0];
    o.end = t[1];
    o.base = t[2];
    o.dur = t[3];
    o.vel = t[4];
    o.acc = t[5];
    o.pos = r.fa()?;
    o.axis = r.fa()?;
    Ok(o)
}
