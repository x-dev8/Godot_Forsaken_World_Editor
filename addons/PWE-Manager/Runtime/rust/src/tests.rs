// Tests ohne Godot: bash ../bauen.sh test (im Container). Mit FWGX_DUMP=<Ordner mit .gfx-Texten, UTF-8> zusätzlich ein
// Lauf über alle Dateien darin (bauen.sh hängt den Ordner ein): keine darf den Leser oder Übersetzer abstürzen lassen,
// jedes Kompilat muss sich unverändert zurücklesen lassen.

use crate::compile::compile;
use crate::eval::{self, Quad};
use crate::pack;
use crate::program::*;
use crate::text;

const SAMPLE: &str = "MOXTVersion: 60
DedaultScale: 2.000000
PlaySpeed: 1.500000
DefaultAlpha: 1.000000
2DRender: 0
GFXELEMENTCOUNT: 2
GFXELEMENTID: 100
Name: Ring
SrcBlend: 5
DestBlend: 2
RepeatCount: 1
RepeatDelay: 0
TexFile: 光效\\环.dds
BindEle: 
TexRow: 2
TexCol: 2
TexInterval: 100
Warp: 0
TileMode: 0
TexSpeed: 0.000000
TexSpeed: 0.000000
UReverse: 0
VReverse: 0
UVExchg: 0
RenderLayer: 0
Width: 1.000000
Height: 0.500000
RotFromView: 0
NoScale: 0
NoScale: 1
OrgPt: 0.500000
OrgPt: 0.250000
MatchSurface: 0
StartTime: 100
KEYPOINTCOUNT: 2
InterpolateMode: 0
TimeSpan: 1000
Position: 0.000000, 1.000000, 0.000000
Color: -16711936
Scale: 1.000000
Direction: 0.000000, 0.000000, 0.000000, 1.000000
Rad_2D: 0.000000
CtrlMethodCount: 2
CtrlType: 101
StartTime: 0.000000
EndTime: -1.000000
Vel: 3.141593
Acc: 0.000000
CtrlType: 108
StartTime: 0.000000
EndTime: -1.000000
Color: -1
Count: 1
AlphaOnly: 0
Color: 16777215
TimeSpan: 500.000000
InterpolateMode: 0
TimeSpan: 500
Position: 0.000000, 0.000000, 0.000000
Color: -1
Scale: 1.000000
Direction: 0.000000, 0.000000, 0.000000, 1.000000
Rad_2D: 0.000000
CtrlMethodCount: 1
CtrlType: 106
StartTime: 0.000000
EndTime: -1.000000
ScaleChage: 2.000000, 0.000000, 3.000000
GFXELEMENTID: 101
Name: Blitz
SrcBlend: 2
DestBlend: 6
RepeatCount: -1
RepeatDelay: 0
TexFile: 光效\\环.dds
Width: 0.500000
Height: 0.500000
StartTime: 0
KEYPOINTCOUNT: 1
InterpolateMode: 0
TimeSpan: -1
Position: 0.000000, 0.000000, 0.000000
Color: -1
Scale: 2.000000
Direction: 0.000000, 0.000000, 0.000000, 1.000000
Rad_2D: 0.000000
CtrlMethodCount: 0
";

// Rechts und Oben der Kamera im Raum der GFX (grid.rs cam_axes) für die Tests
const AXES: [[f32; 3]; 2] = [[1.0, 0.0, 0.0], [0.0, 1.0, 0.0]];

#[test]
fn compiles_sample() {
    let c = compile(SAMPLE);
    assert!(c.problems.is_empty(), "{:?}", c.problems);
    let p = &c.program;
    assert_eq!(p.decals.len(), 2);
    assert_eq!(p.textures, vec!["光效\\环.dds".to_string()]);
    assert_eq!(p.play_speed, 1.5);
    assert_eq!(p.default_scale, 2.0);
    assert_eq!(p.global_loop, 1600.0); // 100 + 1000 + 500, das endlose Element zählt nicht
    let a = &p.decals[0];
    assert_eq!(a.kind, 100);
    assert!(a.has(EL_BLEND_ADD) && !a.has(EL_SRC_ONE) && a.has(EL_NO_SCALE_2) && !a.has(EL_NO_SCALE_1));
    assert_eq!((a.start, a.total), (100.0, 1600.0));
    assert_eq!(a.org2, 0.25);
    assert_eq!(a.kp0_color, [0.0, 1.0, 0.0, 1.0]); // 0xFF00FF00
    assert_eq!(a.ctrls.len(), 3);
    assert_eq!((a.ctrls[0].ty, a.ctrls[0].base, a.ctrls[0].dur), (101, 0.0, 1.0));
    assert_eq!((a.ctrls[2].ty, a.ctrls[2].base, a.ctrls[2].dur), (106, 1.0, 0.5));
    assert_eq!(a.ctrls[1].stages[1], [1.0, 1.0, 1.0, 0.0]); // 0x00FFFFFF
    let b = &p.decals[1];
    assert!(b.has(EL_ENDLESS) && b.has(EL_SRC_ONE) && !b.has(EL_BLEND_ADD));
    assert_eq!(b.priority, 1);
}

// Ende beim Einmal-Abspielen (C1, wie gfx_data_node.gd element_end_ms / end_ms) und CanDoFadeOut
#[test]
fn end_of_once() {
    let c = compile(SAMPLE);
    let p = &c.program;
    assert_eq!(p.decals[0].end_ms(), 1600.0); // Start 100 + 1 Durchlauf zu 1500 ms
    assert_eq!(p.decals[1].end_ms(), f32::INFINITY); // TimeSpan -1
    assert_eq!(p.end_ms(), f32::INFINITY);
    let three = SAMPLE.replacen("RepeatCount: 1\nRepeatDelay: 0", "RepeatCount: 3\nRepeatDelay: 200", 1);
    let only_first = three.replacen("GFXELEMENTCOUNT: 2", "GFXELEMENTCOUNT: 1", 1);
    let only_first = &only_first[..only_first.find("GFXELEMENTID: 101").unwrap()];
    let c3 = compile(only_first);
    assert!(c3.problems.is_empty(), "{:?}", c3.problems);
    assert_eq!(c3.program.end_ms(), 100.0 + 3.0 * 1500.0 + 2.0 * 200.0);
    let zero = only_first.replace("RepeatCount: 3", "RepeatCount: 0");
    assert_eq!(compile(&zero).program.end_ms(), 100.0);
    assert!(!p.decals[0].has(EL_NO_FADE));
    let no_fade = only_first.replacen("MatchSurface: 0", "MatchSurface: 0\nCanDoFadeOut: 0", 1);
    assert!(compile(&no_fade).program.decals[0].has(EL_NO_FADE));
}

#[test]
fn roundtrip_binary() {
    let c = compile(SAMPLE);
    let bytes = pack::single(&c.program);
    assert_eq!(bytes.len() % 8, 0);
    let back = pack::read_single(&bytes).expect("lesbar");
    assert_eq!(back, c.program);
    // falsche Version / abgeschnitten -> Fehler mit Meldung, kein Absturz
    let mut bad = bytes.clone();
    bad[4] = 1;
    let e = pack::read_single(&bad).err().unwrap();
    assert!(e.contains("Formatversion 1"), "{}", e);
    for cut in 0..bytes.len() {
        assert!(pack::read_single(&bytes[..cut]).is_err());
    }
}

#[test]
fn pack_many() {
    let a = compile(SAMPLE).program;
    let b = compile(&SAMPLE.replace("Width: 1.000000", "Width: 3.000000")).program;
    let bytes = pack::write(&[("人物\\技能\\A.gfx", &a), ("人物/技能/b.gfx", &b), ("人物/技能/A.GFX", &b)]);
    let p = pack::Pack::open(bytes.clone()).expect("öffnet");
    assert_eq!(p.count(), 2); // doppelter Pfad (Groß / klein, \ /) zählt einmal
    assert!(p.compiler_matches());
    assert_eq!(p.program_of("人物/技能/a.gfx").unwrap(), a);
    assert_eq!(p.program_of("人物\\技能\\B.GFX").unwrap(), b);
    assert!(p.find("人物/技能/c.gfx").is_none());
    assert_eq!(p.texts_of_kind(pack::TEXT_TEXTURE), vec!["光效\\环.dds".to_string()]); // Textur nur einmal
    // nur Kopf und Verzeichnis im Speicher (R2): dieselben Programme aus den einzeln gelesenen Blöcken
    let n = pack::Pack::head_size(&bytes).unwrap();
    assert!(n < bytes.len());
    let h = pack::Pack::open_head(bytes[..n].to_vec(), bytes.len()).expect("Verzeichnis öffnet");
    assert_eq!((h.count(), h.size(), h.held()), (2, bytes.len(), n));
    for (path, want) in [("人物/技能/a.gfx", &a), ("人物/技能/b.gfx", &b)] {
        let i = h.find(path).unwrap();
        let (at, len) = h.block(i).unwrap();
        assert_eq!(&h.program_block(&bytes[at..at + len]).unwrap(), want);
        assert!(h.program(i).unwrap_err().contains("nicht geladen"));
        assert!(h.program_block(&bytes[at..at + len - 4]).is_err());
    }
    assert!(pack::Pack::open_head(bytes[..n - 1].to_vec(), bytes.len()).is_err());
    assert!(pack::Pack::open_head(bytes[..n].to_vec(), bytes.len() - 1).is_err());
    // jedes Byte verfälscht oder abgeschnitten: Fehler oder gültig, nie ein Absturz
    for i in 0..bytes.len() {
        let mut x = bytes.clone();
        x[i] ^= 0x5a;
        if let Ok(q) = pack::Pack::open(x) {
            for k in 0..q.count() {
                let _ = q.program(k);
            }
        }
        let _ = pack::Pack::open(bytes[..i].to_vec());
    }
}

#[test]
fn evaluates_sample() {
    let c = compile(SAMPLE);
    let p = &c.program;
    let a = &p.decals[0];
    let mut q = Quad::default();
    // vor StartTime unsichtbar
    eval::evaluate(a, 50.0, p.global_loop, [0.0, 0.0, 10.0], &mut q);
    assert!(!q.visible);
    // genau StartTime: Fläche 2 x 1 um OrgPt (0.5, 0.25), Bildfolge 2 x 2 Bild 0
    eval::evaluate(a, 100.0, p.global_loop, [0.0, 0.0, 10.0], &mut q);
    assert!(q.visible);
    assert_eq!(q.pos[0], [-1.0, 1.0 + 0.75 * 1.0, 0.001]); // Versatz Element 1: 1 mm nach +Z
    assert_eq!(q.pos[2], [1.0, 1.0 - 0.25 * 1.0, 0.001]);
    assert_eq!(q.uv[2], [0.5, 0.5]);
    // 250 ms später: Bild 2 (zweite Zeile), Farbe 108 halb von Weiß nach Weiß-ohne-Alpha, Drehung pi/4 * ...
    eval::evaluate(a, 350.0, p.global_loop, [0.0, 0.0, 10.0], &mut q);
    assert_eq!(q.uv[0], [0.0, 0.5]);
    assert!((q.color[3] - 0.5).abs() < 1e-5, "{:?}", q.color);
    // nach dem Durchlauf (RepeatCount 1): unsichtbar
    eval::evaluate(a, 1650.0, p.global_loop, [0.0, 0.0, 10.0], &mut q);
    assert!(!q.visible);
    // 101 dreht sich zur Kamera
    let b = &p.decals[1];
    eval::evaluate(b, 0.0, p.global_loop, [10.0, 0.0, 0.0], &mut q);
    assert!(q.visible);
    for k in 0..4 {
        assert!(q.pos[k][0].abs() < 1e-3, "Fläche steht quer zur Kamera auf der x-Achse: {:?}", q.pos);
    }
    assert_eq!(b.shift, [0.0, 0.0, 0.002]); // Element 2
}

// MatchSurface (C1c, gfx_universal_decal.gd SURFACE): die Fläche liegt in der Ebene XZ, Breite nach rechts, Höhe nach vorn,
// CtrlType 101 dreht auf dem Boden; 101 dreht sich dann nicht zur Kamera
#[test]
fn match_surface() {
    let c = compile(&SAMPLE.replace("MatchSurface: 0", "MatchSurface: 1"));
    assert!(c.problems.is_empty(), "{:?}", c.problems);
    let p = &c.program;
    let a = &p.decals[0];
    assert!(a.has(EL_SURFACE) && !a.has(EL_SURFACE_PARENT_DIR));
    let mut q = Quad::default();
    eval::evaluate(a, 100.0, p.global_loop, [0.0, 0.0, 10.0], &mut q);
    assert_eq!(q.pos[0], [-1.0, 1.0, 0.75 + 0.001]);
    assert_eq!(q.pos[2], [1.0, 1.0, -0.25 + 0.001]);
    eval::evaluate(a, 350.0, p.global_loop, [0.0, 0.0, 10.0], &mut q); // 101: pi/4 gedreht, bleibt auf dem Boden
    for k in 0..4 {
        assert!((q.pos[k][1] - 1.0).abs() < 1e-5, "{:?}", q.pos);
    }
    assert!((q.pos[0][0] - (-1.0f32 * (std::f32::consts::FRAC_PI_4).cos() + 0.75 * (std::f32::consts::FRAC_PI_4).sin())).abs() < 1e-4);
    let b = &p.decals[1];
    let flat = SAMPLE.replace("GFXELEMENTID: 101\nName: Blitz", "GFXELEMENTID: 101\nName: Blitz\nMatchSurface: 1");
    let cb = compile(&flat);
    let b2 = &cb.program.decals[1];
    assert!(!b.has(EL_SURFACE) && b2.has(EL_SURFACE));
    eval::evaluate(b2, 0.0, cb.program.global_loop, [10.0, 0.0, 0.0], &mut q);
    for k in 0..4 {
        assert!(q.pos[k][1].abs() < 1e-5, "liegt trotz Kamera auf der x-Achse: {:?}", q.pos);
    }
}

#[test]
fn text_roundtrip() {
    let g = text::parse(SAMPLE);
    let back = text::write(&g);
    assert_eq!(text::normalized(&back), text::normalized(SAMPLE));
    // ein Gitter-Element mit Rohzeilen und Affektoren bleibt ebenfalls gleich
    let grid = "MOXTVersion: 60\nGFXELEMENTID: 210\nName: G\nGridAnimationLines: 2\n0.1 0.2 0.3\n0.4 0.5 0.6\nAffectorCount: 1\nCtrlType: 105\nColorDelta: 0, 0, 0, -10\nStartTime: 0\nKEYPOINTCOUNT: 1\nInterpolateMode: 0\nTimeSpan: -1\nCtrlMethodCount: 0\n";
    let g = text::parse(grid);
    assert_eq!(g.elements[0].grid_lines.len(), 2);
    assert_eq!(g.elements[0].affectors.len(), 1);
    assert_eq!(text::normalized(&text::write(&g)), text::normalized(grid));
}

#[test]
fn refuses_unsupported() {
    // Warp (G8a): übersetzt, Alpha-Mischen und ganz vorn gezeichnet
    let warp = compile(&SAMPLE.replace("Warp: 0", "Warp: 1").replace("TexFile: 光效\\环.dds\nWidth", "TexFile: 光效\\环.dds\nWarp: 1\nWidth"));
    assert!(warp.problems.is_empty(), "{:?}", warp.problems);
    assert!(warp.program.decals.iter().all(|d| d.has(EL_WARP) && !d.has(EL_BLEND_ADD) && d.priority == -128));
    // Stärke wie A3DDecalEx::DrawToBuffer: 3D-Decal 100 mit Alpha * 0,5, das Decal 101 auf dem Bildschirm (Ecken in UV2)
    let plain = compile(SAMPLE);
    let (mut q0, mut q1) = (Quad::default(), Quad::default());
    for (i, kind, tl) in [(0usize, 100u32, false), (1, 101, true)] {
        let (d0, d1) = (&plain.program.decals[i], &warp.program.decals[i]);
        assert_eq!(d1.kind, kind);
        eval::evaluate(d0, 350.0, plain.program.global_loop, [0.0, 0.0, 10.0], &mut q0);
        eval::evaluate(d1, 350.0, warp.program.global_loop, [0.0, 0.0, 10.0], &mut q1);
        assert!(q0.visible && q1.visible && !q0.warp_tl && q1.warp_tl == tl);
        let k = if tl { 1.0 } else { 0.5 };
        assert!((q1.color[3] - q0.color[3] * k).abs() < 1e-6 && q0.color[3] > 0.0, "{} {:?} {:?}", kind, q0.color, q1.color);
        assert_eq!(q1.wuv, [[0.0, 0.0], [1.0, 0.0], [1.0, 1.0], [0.0, 1.0]]);
        assert_eq!(crate::draw::uv2_of(&q1, 2, 1.0), if tl { [1.0, 1.0] } else { [1.0, q1.t_el] });
    }
    // Partikel: ohne 3DParticle auf dem Bildschirm (Ecken der Fläche in UV2), mit 3DParticle 3D
    let wp = compile(&PARTICLE.replace("Warp: 0", "Warp: 1"));
    assert!(wp.problems.is_empty(), "{:?}", wp.problems);
    let cam = crate::peval::Cam::from(None);
    let world = godot::prelude::Transform3D::IDENTITY;
    for three_d in [false, true] {
        let src = if three_d { PARTICLE.replace("Warp: 0", "Warp: 1").replace("3DParticle: 0", "3DParticle: 1") } else { PARTICLE.replace("Warp: 0", "Warp: 1") };
        let c = compile(&src);
        let d = &c.program.particles[0];
        assert!(d.has(EL_WARP) && d.priority == -128 && d.pa(PA_3D) == three_d);
        let mut n = 0;
        crate::peval::particle_quads(d, 500.0, c.program.global_loop, &world, &cam, 1.0, None, &mut Quad::default(), &mut |qd: &Quad| {
            n += 1;
            assert_eq!(qd.warp_tl, !three_d);
            if !three_d {
                // UV2 läuft über die Fläche: x entlang der Breite (Ecke 0 -> 1), y entlang der Höhe (Ecke 1 -> 2)
                assert_eq!(qd.wuv, [[0.0, 0.0], [1.0, 0.0], [1.0, 1.0], [0.0, 1.0]]);
            }
        });
        assert!(n > 0);
    }
    // S3j: Warp an Bändern ebenso (DestBlend 2 wäre sonst additiv)
    let wr = compile(&RIBBON.replace("Warp: 0", "Warp: 1"));
    assert!(wr.problems.is_empty(), "{:?}", wr.problems);
    assert!(wr.program.ribbons.iter().all(|r| r.has(EL_WARP) && !r.has(EL_BLEND_ADD) && r.priority == -128));
    // Blitze und Ringe kennen im Original keinen Warp (kein DrawToBuffer): "Warp: 1" zeichnet normal wie ohne
    let wl = compile(&LIGHTNING.replacen("Warp: 0", "Warp: 1", 1));
    let nl = compile(LIGHTNING);
    assert!(wl.problems.is_empty(), "{:?}", wl.problems);
    for (a, b) in wl.program.lightnings.iter().zip(nl.program.lightnings.iter()) {
        assert!(!a.has(EL_WARP) && a.flags == b.flags && a.priority == b.priority && a.priority > -128, "{:?} {}", a.flags, a.priority);
    }
    let wring = compile(&LIGHT_RING.replace("Warp: 0", "Warp: 1"));
    let nring = compile(LIGHT_RING);
    assert!(wring.problems.is_empty(), "{:?}", wring.problems);
    let (a, b) = (&wring.program.rings[0], &nring.program.rings[0]);
    assert!(!a.has(EL_WARP) && a.flags == b.flags && a.priority == b.priority && a.has(EL_BLEND_ADD));
    let other = SAMPLE.replace("GFXELEMENTID: 101", "GFXELEMENTID: 151");
    assert!(compile(&other).problems.iter().any(|p| p.contains("151")), "{:?}", compile(&other).problems);
}

#[test]
fn dump_all() {
    let Ok(dir) = std::env::var("FWGX_DUMP") else {
        return;
    };
    let mut files = Vec::new();
    let mut stack = vec![std::path::PathBuf::from(&dir)];
    while let Some(d) = stack.pop() {
        for e in std::fs::read_dir(&d).unwrap() {
            let p = e.unwrap().path();
            if p.is_dir() {
                stack.push(p);
            } else if p.extension().map(|x| x.eq_ignore_ascii_case("gfx")).unwrap_or(false) {
                files.push(p);
            }
        }
    }
    if files.is_empty() {
        return; // nur Pakete im Ordner (kopien_bestand)
    }
    let (mut ok, mut decal_ok) = (0, 0);
    let mut q = Quad::default();
    let mut lines = 0usize;
    let mut native: Vec<(String, Program)> = Vec::new();
    for f in &files {
        let t = std::fs::read_to_string(f).unwrap_or_default();
        // verlustfrei: Text -> Modell -> Text gibt jede Zeile unverändert zurück
        let g = text::parse(&t);
        let orig = text::normalized(&t);
        let back = text::normalized(&text::write(&g));
        if orig != back {
            let at = orig.iter().zip(back.iter()).position(|(a, b)| a != b).unwrap_or(orig.len().min(back.len()));
            panic!("Rundreise ungleich: {:?} Zeile {}: {:?} / {:?}", f, at, orig.get(at), back.get(at));
        }
        lines += orig.len();
        let c = compile(&t);
        if c.problems.is_empty() {
            native.push((f.to_string_lossy().into_owned(), c.program.clone()));
            ok += 1;
            if !c.program.decals.is_empty() {
                decal_ok += 1;
            }
            let bytes = pack::single(&c.program);
            let back = pack::read_single(&bytes).unwrap();
            assert_eq!(back, c.program, "{:?}", f);
            for gd in &back.grids {
                for step in 0..20 {
                    let mut k = 0;
                    crate::grid::grid_quads(gd, step as f32 * 97.0, back.global_loop, [1.0, 2.0, 8.0], &AXES, 1.0, &mut q, &mut |qd: &Quad| {
                        k += 1;
                        assert!(qd.pos.iter().take(4).all(|v| v.iter().all(|x| x.is_finite())), "{:?}", f);
                    });
                    assert!(k <= crate::grid::max_quads(gd), "{:?}", f);
                }
            }
            for rb in &back.ribbons {
                let lim = crate::draw::ribbon_cap(&back, rb);
                for step in 0..60 {
                    let mut k = 0;
                    crate::draw::any_ribbon_quads(&back, rb, step as f32 * 37.0, back.global_loop, &AXES, 1.0, &mut q, &mut |qd: &Quad| {
                        k += 1;
                        assert!(qd.pos.iter().take(4).all(|v| v.iter().all(|x| x.is_finite())), "{:?}", f);
                    });
                    assert!(k <= lim, "{:?}: {} Vierecke > {}", f, k, lim);
                }
            }
            for step in 0..20 {
                for d in &back.decals {
                    eval::evaluate(d, step as f32 * 97.0, back.global_loop, [1.0, 2.0, 8.0], &mut q);
                    if q.visible {
                        for k in 0..q.corners {
                            assert!(q.pos[k].iter().all(|v| v.is_finite()), "{:?}", f);
                        }
                    }
                }
            }
        }
    }
    println!("FWGX_DUMP: {} Dateien, {} Zeilen verlustfrei zurück, {} ganz nativ ({} mit Decals)", files.len(), lines, ok, decal_ok);
    // Container: Pfade relativ zum Ordner (wie GfxPath unter gfx\), Verweise schließen
    let root = std::path::PathBuf::from(&dir);
    let rel: Vec<String> = native.iter().map(|(p, _)| std::path::Path::new(p).strip_prefix(&root).map(|r| r.to_string_lossy()
        .into_owned()).unwrap_or_else(|_| p.clone())).collect();
    let refs: Vec<(&str, &Program)> = rel.iter().zip(native.iter()).map(|(r, (_, g))| (r.as_str(), g)).collect();
    let mut keep = vec![true; refs.len()];
    let gone = crate::compile::close_programs(&refs, &mut keep, None);
    let with_c = refs.iter().zip(keep.iter()).filter(|((_, g), k)| **k && !g.containers.is_empty()).count();
    println!("Container: {} ohne native Unter-GFX heraus, {} ganz nativ bleiben (davon {} mit Containern)", gone.len(),
        keep.iter().filter(|k| **k).count(), with_c);
    // DummyEle: Pools der nativen Dummy-Emitter (Kind-Instanzen je Platz)
    let mut pools: Vec<(u32, &str)> = refs.iter().zip(keep.iter()).filter(|(_, k)| **k)
        .flat_map(|((r, g), _)| g.particles.iter().filter(|q| q.pa(PA_DUMMY)).map(move |q| (q.pool, *r))).collect();
    pools.sort();
    let gfx_d = refs.iter().zip(keep.iter()).filter(|((_, g), k)| **k && g.particles.iter().any(|q| q.pa(PA_DUMMY))).count();
    if !pools.is_empty() {
        let q = |f: f32| pools[((pools.len() - 1) as f32 * f) as usize].0;
        println!("DummyEle: {} GFX, {} Emitter, Pool Median {}, 90 % {}, größter {} ({})", gfx_d, pools.len(), q(0.5), q(0.9),
            pools[pools.len() - 1].0, pools[pools.len() - 1].1);
        for (n, r) in pools.iter().rev().take(6) {
            println!("  Pool {} {}", n, r);
        }
    }
    // alle nativen GFX in ein Paket: öffnen, jede per Pfad finden, gleich zurück
    let refs: Vec<(&str, &Program)> = native.iter().map(|(p, g)| (p.as_str(), g)).collect();
    let t0 = std::time::Instant::now();
    let bytes = pack::write(&refs);
    let t_write = t0.elapsed();
    let t0 = std::time::Instant::now();
    let p = pack::Pack::open(bytes.clone()).expect("Paket öffnet");
    let t_open = t0.elapsed();
    let t0 = std::time::Instant::now();
    for (path, prog) in &native {
        assert_eq!(&p.program_of(&path.to_uppercase()).unwrap(), prog, "{}", path);
    }
    let t_all = t0.elapsed();
    println!("Paket: {} GFX, {} Byte, {} Texturen; schreiben {:?}, öffnen {:?}, alle finden + lesen {:?}", p.count(), bytes.len(),
        p.texts_of_kind(pack::TEXT_TEXTURE).len(), t_write, t_open, t_all);
    assert!(files.len() > 0);
}


// Partikel (C2a): Ellipsoid-Emitter mit Affector, gebunden
const PARTICLE: &str = "MOXTVersion: 60
DedaultScale: 1.000000
PlaySpeed: 1.000000
DefaultAlpha: 1.000000
GFXELEMENTCOUNT: 1
GFXELEMENTID: 123
Name: Funken
SrcBlend: 5
DestBlend: 2
RepeatCount: 1
RepeatDelay: 0
TexFile: 光效\\点.dds
TexRow: 1
TexCol: 1
TexInterval: 50
Warp: 0
Quota: -1
ParticleWidth: 0.500000
ParticleHeight: 0.500000
3DParticle: 0
Facing: 0
EmissionRate: 20.000000
Angle: 0.300000
Speed: 2.000000
ParAcc: 0.000000
AccDir: 0.000000, -1.000000, 0.000000
Acc: 1.000000
TTL: 1.000000
ColorMin: -1
ColorMax: -16711936
ScaleMin: 0.500000
ScaleMax: 1.000000
RotMin: 0.000000
RotMax: 1.000000
IsSurface: 0
IsBind: 1
AreaSize: 2.000000, 1.000000, 2.000000
IsAvgGen: 0
AlphaSeg: 10
BetaSeg: 10
AffectorCount: 1
CtrlType: 106
StartTime: 0.000000
EndTime: -1.000000
ScaleChage: -0.500000, 0.100000, 2.000000
StartTime: 0
KEYPOINTCOUNT: 1
InterpolateMode: 0
TimeSpan: 2000
Position: 0.000000, 1.000000, 0.000000
Color: -1
Scale: 1.000000
Direction: 0.000000, 0.000000, 0.000000, 1.000000
Rad_2D: 0.000000
CtrlMethodCount: 0
";

#[test]
fn particles() {
    let c = compile(PARTICLE);
    assert!(c.problems.is_empty(), "{:?}", c.problems);
    let p = &c.program;
    assert_eq!(p.particles.len(), 1);
    let d = &p.particles[0];
    assert_eq!(d.pool, 21); // int(TTL * Rate) + 1
    assert_eq!(d.seed, crate::compile::godot_hash("Element_1_0_ID_123") & 0xFFFF);
    assert!(d.pa(PA_BIND) && d.pa(PA_ORIGIN) && d.has(EL_BLEND_ADD));
    assert_eq!(d.affectors.len(), 1);
    assert_eq!(d.affectors[0].a[0], -0.5);
    // Paket hin und zurück: gleich
    let back = pack::read_single(&pack::single(p)).expect("lesbar");
    assert_eq!(&back, p);
    // nach 0,5 s: 10 Partikel emittiert, alle im Pool, Ecken endlich, Farbe zwischen Min und Max
    let cam = crate::peval::Cam::from(None);
    let mut q = Quad::default();
    let mut n = 0;
    let world = godot::prelude::Transform3D::IDENTITY;
    crate::peval::particle_quads(d, 500.0, p.global_loop, &world, &cam, 1.0, None, &mut q, &mut |qd: &Quad| {
        n += 1;
        for k in 0..4 {
            assert!(qd.pos[k].iter().all(|v| v.is_finite()), "{:?}", qd.pos);
        }
        assert!(qd.color[1] > 0.99 && (qd.color[3] - 1.0).abs() < 0.01 && qd.color[0] <= 1.0, "{:?}", qd.color); // Weiß .. Grün
    });
    assert_eq!(n, 10);
    // ungebunden (G7): übersetzt; mit Lage-Geschichte bleiben die Partikel dort, wo die GFX bei ihrer Emission war
    let unbound = compile(&PARTICLE.replace("IsBind: 1", "IsBind: 0"));
    assert!(unbound.problems.is_empty(), "{:?}", unbound.problems);
    let u = &unbound.program.particles[0];
    assert!(!u.pa(PA_BIND));
    // die GFX lief in den letzten 0,5 s mit 2 m/s entlang +X: Probe vor 0,5 s liegt 1 m hinter ihr (Raum von jetzt)
    let mut trail = crate::peval::Trail::default();
    trail.push(0.5, [0.0, 0.0, 0.0, 1.0], [-1.0, 0.0, 0.0]);
    let mut xs_bound = Vec::new();
    let mut xs_trail = Vec::new();
    crate::peval::for_each_particle(u, 500.0, unbound.program.global_loop, None, &mut |_e, _age, _t, _v, pt| xs_bound.push(pt.pos[0]));
    crate::peval::for_each_particle(u, 500.0, unbound.program.global_loop, Some(&trail), &mut |_e, age, _t, _v, pt| {
        xs_trail.push(pt.pos[0] + 2.0 * age); // zurückgerechnet auf die Lage ohne Bewegung
    });
    assert_eq!(xs_bound.len(), xs_trail.len());
    for (a, b) in xs_bound.iter().zip(xs_trail.iter()) {
        assert!((a - b).abs() < 1e-4, "{} {}", a, b);
    }
}

// Zufall wie im Shader (uint-Hash) und String::hash wie Godot
#[test]
fn particle_hashes() {
    assert_eq!(crate::compile::godot_hash(""), 5381);
    assert_eq!(crate::compile::godot_hash("a"), 5381 * 33 + 97);
}

// G8a: Licht 130, Ring 140, Kamerawackeln ohne Dauer
const LIGHT_RING: &str = "MOXTVersion: 51
DedaultScale: 1.000000
PlaySpeed: 1.000000
DefaultAlpha: 1.000000
ShakeCam: 1
CtrlType: 112
StartTime: 0.000000
EndTime: 0.000000
Amplitude: 1.000000
2DRender: 0
GFXELEMENTCOUNT: 2
GFXELEMENTID: 130
Name: L
RepeatCount: 1
RepeatDelay: 0
LightType: 1
Range: 1.000000
Attenuation0: 0.000000
Attenuation0: 0.100000
Attenuation0: 0.000000
Specular: -16777216
StartTime: 0
KEYPOINTCOUNT: 1
InterpolateMode: 0
TimeSpan: -1
Position: 0.000000, -0.400000, 0.000000
Color: 855617809
Scale: 1.000000
Direction: 0.000000, 0.000000, 0.000000, 1.000000
Rad_2D: 0.000000
CtrlMethodCount: 1
CtrlType: 105
StartTime: 0.000000
EndTime: -1.000000
ColorDelta: 0, 0, 0, 51
GFXELEMENTID: 140
Name: R
SrcBlend: 5
DestBlend: 2
RepeatCount: 1
RepeatDelay: 0
TexFile: 光效\\环.dds
ZEnable: 1
TexRow: 1
TexCol: 1
TexInterval: 50
Warp: 0
TileMode: 0
RenderLayer: 0
Radius: 2.000000
Height: 1.000000
Pitch: 0.000000
Sects: 8
OrgAtCenter: 1
NoRadScale: 0
NoHeiScale: 0
StartTime: 0
KEYPOINTCOUNT: 1
InterpolateMode: 0
TimeSpan: 1000
Position: 0.000000, 0.000000, 0.000000
Color: -1
Scale: 1.000000
Direction: 0.000000, 0.000000, 0.000000, 1.000000
Rad_2D: 0.000000
CtrlMethodCount: 0
";

#[test]
fn lights_and_rings() {
    let c = compile(LIGHT_RING);
    assert!(c.problems.is_empty(), "{:?}", c.problems);
    assert!(c.notes.iter().any(|n| n.contains("wackelt nie")), "{:?}", c.notes);
    let p = &c.program;
    assert_eq!((p.lights.len(), p.rings.len()), (1, 1));
    let l = &p.lights[0];
    // Range 1, Dämpfung (0, 0.1, 0): bei d = 0,5 gleicher Wert und Steigung -> decay 1, Energie 0,5 / 0,05 = 10
    assert!((l.decay - 1.0).abs() < 1e-6 && (l.energy - 10.0).abs() < 1e-4, "{} {}", l.decay, l.energy);
    assert!(l.has(LI_ALPHA_ENERGY) && l.has(EL_ENDLESS) && l.kind == LI_POINT);
    let back = pack::read_single(&pack::single(p)).expect("lesbar");
    assert_eq!(&back, p);
    // Farbe 855617809 = 0x32 FF B1 11 (A R G B); 105 hebt Alpha um 51 / 255 je s
    let st = crate::kpeval::light_state(l, 1000.0, p.global_loop as f64);
    assert!(st.on);
    assert!((st.color[0] - 1.0).abs() < 1e-6 && (st.color[2] - 17.0 / 255.0).abs() < 1e-6);
    assert!((st.energy - 10.0 * (0x32 as f64 / 255.0 + 51.0 / 255.0) * 2.0).abs() < 1e-3, "{}", st.energy);
    assert!((st.origin[1] + 0.4).abs() < 1e-6);
    // Ring: 8 Segmente, unten Radius 2 auf Y -0,5, oben auf +0,5; nach dem Ende (1000 ms) unsichtbar
    let r = &p.rings[0];
    let mut q = Quad::default();
    let mut n = 0;
    crate::ring::ring_quads(r, 500.0, p.global_loop, 1.0, [1.0; 3], &mut q, &mut |qd: &Quad| {
        n += 1;
        let b = qd.pos[0];
        assert!(((b[0] * b[0] + b[2] * b[2]).sqrt() - 2.0).abs() < 1e-5 && (b[1] + 0.5).abs() < 1e-6, "{:?}", b);
        assert!((qd.pos[1][1] - 0.5).abs() < 1e-6 && qd.uv[0][1] == 1.0 && qd.uv[1][1] == 0.0);
    });
    assert_eq!(n, 8);
    // negativer Radius und negative Höhe (场景/传送门/蓝色光束传送.gfx): kein Abbruch, Kegel wie im Original
    let mut neg = r.clone();
    (neg.radius, neg.height, neg.pitch) = (-1.08, -14.0, 0.069813);
    crate::ring::ring_quads(&neg, 500.0, p.global_loop, 1.0, [1.0; 3], &mut q, &mut |qd: &Quad| {
        let len = |v: [f32; 3]| (v[0] * v[0] + v[2] * v[2]).sqrt();
        let d = 7.0 * 0.069813f32.tan();
        assert!((len(qd.pos[0]) - 1.08 - d).abs() < 1e-4 && (len(qd.pos[1]) - 1.08 + d).abs() < 1e-4, "{:?}", qd.pos);
    });
    // Grenze negativ, weil nur der Radius es ist: wie A3DGFXRing.cpp auf die Grenze, ebenfalls kein Abbruch
    (neg.radius, neg.height) = (-1.08, 14.0);
    crate::ring::ring_quads(&neg, 500.0, p.global_loop, 1.0, [1.0; 3], &mut q, &mut |qd: &Quad| {
        assert!(qd.pos.iter().flatten().all(|v| v.is_finite() && v.abs() < 20.0), "{:?}", qd.pos);
    });
    let mut late = 0;
    crate::ring::ring_quads(r, 1500.0, 1.0e9, 1.0, [1.0; 3], &mut q, &mut |_q: &Quad| late += 1);
    assert_eq!(late, 0);
    // jedes Byte des Pakets verfälscht oder abgeschnitten: Fehler oder gültig, nie ein Absturz
    let bytes = pack::single(p);
    for i in 0..bytes.len() {
        let mut x = bytes.clone();
        x[i] ^= 0x5a;
        let _ = pack::read_single(&x);
        let _ = pack::read_single(&bytes[..i]);
    }
}

// G5: Zeile eines Rings (gpu.rs ring_row), ausgewertet wie ring_vertex in fw_gfx.gd -> dieselben Vierecke wie ring_quads,
// alle Ecken in der Kugel ring_reach
#[test]
fn ring_row_like_quads() {
    use godot::prelude::{Basis, EulerOrder, Transform3D, Vector3};
    let base = "MOXTVersion: 60\nGFXELEMENTCOUNT: 1\nGFXELEMENTID: 140\nName: R\nSrcBlend: 5\nDestBlend: 2\nRepeatCount: -1\n\
                TexFile: a.dds\nTexRow: 2\nTexCol: 4\nTexInterval: 100\nRadius: 2\nHeight: 3\nPitch: 0.4\nSects: 12\n\
                KEYPOINTCOUNT: 1\nStartTime: 0\nKEYPOINT:\nTimeSpan: -1\nPosition: 1.0, 2.0, 3.0\nColor: -2130723088\n\
                Scale: 1.5\nDirection: 0.1, 0.2, 0.3, 0.9273618\nRad_2D: 0.7\nCTRLMETHODCOUNT: 0\n";
    let r0 = { let mut r = compile(base).program.rings[0].clone(); r.start = 0.0; r };
    let mut tile = r0.clone();
    tile.flags |= EL_TILE;
    tile.speed1 = 0.3;
    tile.speed2 = -0.2;
    let mut center = r0.clone();
    center.rflags |= RI_ORG_CENTER | RI_NO_HEI_SCALE;
    center.sects = 0; // Vorgabe 36
    let mut shell = r0.clone();
    shell.rflags |= RI_PARABOLOID;
    shell.sects = 72;
    let world = Transform3D::new(Basis::from_euler(EulerOrder::XYZ, Vector3::new(0.3, 1.1, -0.4)) * 1.7, Vector3::new(10.0, -4.0, 7.0));
    for (name, r) in [("Kegel", &r0), ("Kacheln", &tile), ("Mitte", &center), ("Paraboloid", &shell)] {
        let st = crate::ring::ring_state(r, 730.0, 1.0e9).expect(name);
        let row = crate::gpu::ring_row(r, &st, 5, 0.5, [0.5, 1.0, 1.0], &world);
        assert_eq!(row[0], [5.0, 0.0, crate::ring::max_quads(r) as f32, crate::gpu::RING_MARK], "{name}");
        let (e1, uvm, e7) = (row[1], row[6], row[7]);
        let corner = |slot: usize, cx: f32, cy: f32| -> (Vector3, [f32; 2]) {
            let (v, uv) = if e7[3] > 0.5 {
                let per = e7[1] as usize;
                let part = ((slot / per) as f32 + 1.0 - cy) / e7[0];
                let ang = ((slot % per + (cx + 0.5) as usize) % per) as f32 * std::f32::consts::TAU / e7[1];
                let z = e1[2] * part;
                let rad = (e1[1] * z).max(0.0).sqrt();
                (Vector3::new(rad * ang.cos(), rad * ang.sin(), z) * e1[3], [0.5 + 0.5 * part * ang.cos(), 0.5 - 0.5 * part * ang.sin()])
            } else {
                let u = (slot as f32 + 1.0 - cy) / e7[0];
                let ang = u * std::f32::consts::TAU;
                let rad = e1[1] + (e1[2] - e1[1]) * cx;
                (Vector3::new(rad * ang.cos(), e1[3] + (e7[1] - e1[3]) * cx, rad * ang.sin()), [u, 1.0 - cx])
            };
            let m = |k: usize| row[k][0] * v.x + row[k][1] * v.y + row[k][2] * v.z + row[k][3];
            (Vector3::new(m(2), m(3), m(4)), [uv[0] * uvm[0] + uvm[1], uv[1] * uvm[2] + uvm[3]])
        };
        let reach = crate::gpu::ring_reach(r, &st) + 0.0001;
        let mid = Vector3::new(st.pos[0] as f32, st.pos[1] as f32, st.pos[2] as f32);
        let mut q = Quad::default();
        let mut slot = 0;
        crate::ring::ring_quads(r, 730.0, 1.0e9, 0.5, [0.5, 1.0, 1.0], &mut q, &mut |qd: &Quad| {
            for (k, c) in [(0.0, 0.0), (1.0, 0.0), (1.0, 1.0), (0.0, 1.0)].iter().enumerate() {
                let (p, uv) = corner(slot, c.0, c.1);
                let l = Vector3::new(qd.pos[k][0], qd.pos[k][1], qd.pos[k][2]);
                assert!((p - world * l).length() < 0.0001, "{name} Segment {slot} Ecke {k}: {p} statt {}", world * l);
                assert!((uv[0] - qd.uv[k][0]).abs() < 0.0001 && (uv[1] - qd.uv[k][1]).abs() < 0.0001, "{name} UV {uv:?} statt {:?}", qd.uv[k]);
                assert!((l - mid).length() <= reach, "{name}: Ecke außerhalb der Kugel");
            }
            for a in 0..4 {
                assert!((row[5][a] - qd.color[a]).abs() < 0.0001, "{name} Farbe");
            }
            slot += 1;
        });
        assert_eq!(slot, crate::ring::max_quads(r), "{name}: Vierecke");
    }
}

// Container 200: zwei Container (einer mit LoopFlag, Wiederholung und PlaySpeed), ein Dummy, ein Container ohne Pfad
const CONTAINER: &str = "MOXTVersion: 60
DedaultScale: 1.000000
PlaySpeed: 1.000000
DefaultAlpha: 1.000000
GFXELEMENTCOUNT: 4
GFXELEMENTID: 200
Name: A
RepeatCount: 2
RepeatDelay: 500
BindEle: 
IsDummy: 0
GfxPath: 场景\\水\\B.gfx
OutColor: 1
LoopFlag: 1
PlaySpeed: 2.000000
StartTime: 100
KEYPOINTCOUNT: 1
InterpolateMode: 0
TimeSpan: 1000
Position: 1.000000, 2.000000, 3.000000
Color: 2147483647
Scale: 3.000000
Direction: 0.000000, 0.000000, 0.000000, 1.000000
Rad_2D: 0.500000
CtrlMethodCount: 0
GFXELEMENTID: 200
Name: B
RepeatCount: 1
RepeatDelay: 0
IsDummy: 0
GfxPath: 场景\\C.gfx
LoopFlag: 0
StartTime: 0
KEYPOINTCOUNT: 1
InterpolateMode: 0
TimeSpan: -1
Position: 0.000000, 0.000000, 0.000000
Color: -1
Scale: 1.000000
Direction: 0.000000, 0.000000, 0.000000, 1.000000
Rad_2D: 0.000000
CtrlMethodCount: 0
GFXELEMENTID: 200
Name: D
IsDummy: 1
GfxPath: x.gfx
StartTime: 0
KEYPOINTCOUNT: 1
InterpolateMode: 0
TimeSpan: -1
Color: -1
Scale: 1.000000
CtrlMethodCount: 0
GFXELEMENTID: 200
Name: E
IsDummy: 0
GfxPath: 
StartTime: 0
KEYPOINTCOUNT: 1
InterpolateMode: 0
TimeSpan: -1
Color: -1
Scale: 1.000000
CtrlMethodCount: 0
";

#[test]
fn containers() {
    let c = compile(CONTAINER);
    assert!(c.problems.is_empty(), "{:?}", c.problems);
    let p = &c.program;
    assert_eq!(p.containers.len(), 2, "Dummy und leerer Pfad zeichnen nichts");
    assert!(c.notes.iter().any(|n| n.contains("Dummy")) && c.notes.iter().any(|n| n.contains("ohne GfxPath")), "{:?}", c.notes);
    assert!(c.notes.iter().any(|n| n.contains("OutColor")));
    let a = &p.containers[0];
    assert_eq!(a.path, "场景\\水\\B.gfx");
    assert!(a.cflags & CO_LOOP != 0 && a.cflags & CO_OUT_COLOR != 0);
    assert_eq!((a.start, a.total, a.repeat, a.delay, a.play_speed), (100.0, 1100.0, 2.0, 500.0, 2.0));
    assert!(p.containers[1].has(EL_ENDLESS));
    assert_eq!(p.end_ms(), f32::INFINITY);
    let back = pack::read_single(&pack::single(p)).expect("lesbar");
    assert_eq!(&back, p);
    // BindEle (S3b): fehlendes Ziel = ungebunden wie im Original, vorhandenes = Bahn des Ziels am Container
    let miss = compile(&CONTAINER.replacen("BindEle: \n", "BindEle: X\n", 1));
    assert!(miss.problems.is_empty() && miss.notes.iter().any(|n| n.contains("fehlt")), "{:?}", miss.notes);
    assert!(miss.program.containers[0].bind.is_none());
    let bound = compile(&CONTAINER.replacen("BindEle: \n", "BindEle: B\n", 1));
    assert!(bound.problems.is_empty(), "{:?}", bound.problems);
    let t = bound.program.containers[0].bind.as_deref().expect("gebunden");
    assert!(t.has_endless() && t.keypoints.len() == 1 && t.next.is_none());
    assert_eq!(&pack::read_single(&pack::single(&bound.program)).expect("lesbar"), &bound.program);
    // Schließen: B und C fehlen -> heraus; mit B (das C braucht) und C bleiben alle
    let sub = compile(&CONTAINER.replace("GfxPath: 场景\\C.gfx", "GfxPath: ")).program; // nur A -> B
    let leaf = compile(SAMPLE).program;
    let list = [("top.gfx", p), ("场景/水/b.GFX", &sub), ("场景\\C.gfx", &leaf)];
    let mut keep = vec![true; 3];
    assert!(crate::compile::close_programs(&list, &mut keep, None).is_empty());
    // B braucht sich selbst (Kreis, bleibt - der Manager bricht ihn wie der Knoten-Weg ab); ohne C fällt top heraus
    let mut keep = vec![true, true, false];
    let gone = crate::compile::close_programs(&list, &mut keep, None);
    assert_eq!(gone.len(), 1);
    assert_eq!(gone[0].0, 0);
    assert!(gone[0].1.contains("C.gfx"));
    // Kette: ohne C fällt erst das, was C braucht, dann was jenes braucht
    let mid = compile(&CONTAINER.replace("GfxPath: 场景\\水\\B.gfx", "GfxPath: 场景\\C.gfx").replace("GfxPath: 场景\\C.gfx\nLoopFlag: 0", "GfxPath: \nLoopFlag: 0")).program;
    let chain = [("top.gfx", &sub), ("场景\\水\\B.gfx", &mid)];
    let mut keep = vec![true, true];
    assert_eq!(crate::compile::close_programs(&chain, &mut keep, None).len(), 2);
}

// DummyEle: Partikel mit Dummy-Container (Kopien der Unter-GFX an den Partikeln); Dummy mit Decal bleibt Knoten
#[test]
fn dummies() {
    let dummy = "GFXELEMENTID: 200
Name: D
IsDummy: 1
DummyUseGScale: 0
GfxPath: 场景\\K.gfx
PlaySpeed: 2.000000
StartTime: 0
KEYPOINTCOUNT: 1
InterpolateMode: 0
TimeSpan: -1
Color: -1
Scale: 1.000000
CtrlMethodCount: 0
";
    let src = PARTICLE.replace("GFXELEMENTCOUNT: 1", "GFXELEMENTCOUNT: 2").replace("IsBind: 1\n", "IsBind: 1\nDummyEle: D\n")
        + dummy;
    let c = compile(&src);
    assert!(c.problems.is_empty(), "{:?}", c.problems);
    let p = &c.program;
    assert_eq!(p.containers.len(), 1);
    let d = &p.containers[0];
    assert!(d.cflags & CO_DUMMY != 0 && d.cflags & CO_GSCALE == 0 && d.play_speed == 2.0 && d.path == "场景\\K.gfx");
    assert!(p.particles[0].pa(PA_DUMMY) && p.particles[0].dummy == 0);
    assert_eq!(p.end_ms(), 2000.0, "Dummy-Container zählen nicht zum Ende");
    assert_eq!(&pack::read_single(&pack::single(p)).expect("lesbar"), p);
    // Dummy vor dem Partikel, ohne Pfad (zeigt nichts), Decal als Dummy (Problem)
    let first = compile(&(PARTICLE.replace("GFXELEMENTCOUNT: 1", "GFXELEMENTCOUNT: 2").replace("MOXTVersion: 60\n", "")
        .replace("IsBind: 1\n", "IsBind: 1\nDummyEle: D\n").replace("GFXELEMENTID: 123", &format!("{}GFXELEMENTID: 123", dummy))));
    assert!(first.problems.is_empty() && first.program.particles[0].dummy == 0, "{:?}", first.problems);
    let empty = compile(&src.replace("GfxPath: 场景\\K.gfx", "GfxPath: "));
    assert!(empty.problems.is_empty() && empty.program.particles[0].dummy == -1 && empty.program.containers.is_empty());
    let decal = compile(&src.replace("GFXELEMENTID: 200\nName: D", "GFXELEMENTID: 100\nName: D\nWidth: 1\nHeight: 1"));
    // S3h: ein Decal kennt kein m_pDummy (nur Partikelsysteme reichen es weiter) - die Partikel zeigen nichts
    assert!(decal.problems.is_empty() && decal.program.particles[0].dummy == -1, "{:?}", decal.problems);
    // Schließen: ohne die Unter-GFX fällt die GFX heraus
    let mut keep = vec![true];
    assert_eq!(crate::compile::close_programs(&[("a.gfx", p)], &mut keep, None).len(), 1);
    // S3e: gibt es die Unter-GFX in den Spieldaten gar nicht, bleibt die GFX (zeigt dort nichts wie die Knoten); gibt es sie,
    // nur eben nicht nativ, fällt sie heraus
    let mut keep = vec![true];
    let known: std::collections::HashSet<u64> = [crate::pack::path_hash("a.gfx")].into_iter().collect();
    assert!(crate::compile::close_programs(&[("a.gfx", p)], &mut keep, Some(&known)).is_empty() && keep[0]);
    let mut keep = vec![true];
    let known: std::collections::HashSet<u64> = [crate::pack::path_hash("a.gfx"), crate::pack::path_hash("场景/k.GFX")].into_iter().collect();
    assert_eq!(crate::compile::close_programs(&[("a.gfx", p)], &mut keep, Some(&known)).len(), 1);
}

// Band 110: bewegt sich mit 100 (2 m/s entlang +Z), SegLife 500 ms; Pfad 110 im zweiten Keypoint (S3g: dann alle Querschnitte
// aus den Keypoints wie das Original)
const RIBBON: &str = "MOXTVersion: 60
DedaultScale: 1.000000
PlaySpeed: 1.000000
DefaultAlpha: 1.000000
GFXELEMENTCOUNT: 1
GFXELEMENTID: 110
Name: Band
SrcBlend: 5
DestBlend: 2
RepeatCount: 1
RepeatDelay: 0
TexFile: 光效\\条.dds
BindEle: 
TexRow: 1
TexCol: 1
TexInterval: 50
Warp: 0
OrgPos1: 0.000000, 0.500000, 0.000000
OrgPos2: 0.000000, -0.500000, 0.000000
SegLife: 500
Bind: 0
StartTime: 0
KEYPOINTCOUNT: 2
InterpolateMode: 0
TimeSpan: 1000
Position: 0.000000, 0.000000, 0.000000
Color: -1
Scale: 1.000000
Direction: 0.000000, 0.000000, 0.000000, 1.000000
Rad_2D: 0.000000
CtrlMethodCount: 1
CtrlType: 100
StartTime: 0.000000
EndTime: -1.000000
Dir: 0.000000, 0.000000, 1.000000
Vel: 2.000000
Acc: 0.000000
InterpolateMode: 0
TimeSpan: 1000
Position: 0.000000, 0.000000, 0.000000
Color: -1
Scale: 1.000000
Direction: 0.000000, 0.000000, 0.000000, 1.000000
Rad_2D: 0.000000
CtrlMethodCount: 1
CtrlType: 110
StartTime: 0.000000
EndTime: -1.000000
CalcDir: 0
Count: 3
Pos: 0.000000, 1.000000, 0.000000
Pos: 0.000000, 2.000000, 0.000000
Pos: 0.000000, 3.000000, 0.000000
";

#[test]
fn ribbons() {
    let c = compile(RIBBON);
    assert!(c.problems.is_empty(), "{:?}", c.problems);
    let p = &c.program;
    assert_eq!(p.ribbons.len(), 1);
    let r = &p.ribbons[0];
    assert!(r.rflags & RB_WORLD != 0 && r.has(EL_BLEND_ADD) && r.seg_life == 500.0 && r.total == 2000.0);
    assert_eq!(r.path.len(), 2);
    assert!(r.path[1].ctrls.iter().any(|x| x.ty == 110) && r.path[1].curves.len() == 1);
    assert_eq!(&pack::read_single(&pack::single(p)).expect("lesbar"), p);
    let gl = p.global_loop;
    let quads = |r: &Ribbon, at: f32| -> Vec<Quad> {
        let mut v = Vec::new();
        crate::ribbon::ribbon_quads(r, at, gl, 1.0, None, &mut Quad::default(), &mut |q: &Quad| v.push(q.clone()));
        v
    };
    // nach 800 ms: Stück 300 - 800 ms, Kopf bei z = 1,6, hinten bei z = 0,6; Breite OrgPos1 (0, 0,5, 0) - OrgPos2 entlang Y;
    // Deckkraft und V = Rest der Lebensdauer: Kopf 1, Schwanz 0, dazwischen gleichmäßig; U von OrgPos1 (0) nach OrgPos2 (1)
    let v = quads(r, 800.0);
    assert!(!v.is_empty() && v.len() <= crate::ribbon::max_quads(r, gl), "{}", v.len());
    let (a, b) = (&v[0], v.last().unwrap());
    assert!((a.pos[0][2] - 0.6).abs() < 2e-3 && (b.pos[2][2] - 1.6).abs() < 2e-3, "{:?} {:?}", a.pos, b.pos);
    assert!((a.pos[1][1] - 0.5).abs() < 1e-5 && (a.pos[0][1] + 0.5).abs() < 1e-5, "{:?}", a.pos);
    assert!((b.pos[2][1] - 0.5).abs() < 1e-5 && (b.pos[3][1] + 0.5).abs() < 1e-5, "{:?}", b.pos);
    assert!(a.ccol[0][3].abs() < 1e-5 && a.ccol[1][3].abs() < 1e-5 && (b.ccol[2][3] - 1.0).abs() < 1e-5);
    assert_eq!((a.uv[1], a.uv[0]), ([0.0, 0.0], [1.0, 0.0]));
    assert_eq!((b.uv[2], b.uv[3]), ([0.0, 1.0], [1.0, 1.0]));
    for q in &v {
        for k in 0..4 {
            let left = (q.pos[k][2] - 0.6) / 1.0; // 2 m/s über 0,5 s
            assert!((q.ccol[k][3] - left).abs() < 3e-3 && (q.uv[k][1] - left).abs() < 3e-3, "{:?} {:?}", q.pos[k], q.ccol[k]);
        }
    }
    // am Anfang ist es kurz: kein Stück vor StartTime
    let v = quads(r, 100.0);
    assert!((v[0].pos[0][2]).abs() < 2e-3 && (v.last().unwrap().pos[2][2] - 0.2).abs() < 2e-3);
    assert!((v[0].ccol[0][3] - 0.8).abs() < 1e-3, "{:?}", v[0].ccol);
    // über die ganze Laufzeit nie mehr Vierecke als max_quads, nach dem Ende nichts
    for step in 0..400 {
        let n = quads(r, step as f32 * 5.3).len();
        assert!(n <= crate::ribbon::max_quads(r, gl), "t {} {}", step as f32 * 5.3, n);
    }
    let mut late = 0;
    crate::ribbon::ribbon_quads(r, 2500.0, 1.0e9, 1.0, None, &mut Quad::default(), &mut |_q: &Quad| late += 1);
    assert_eq!(late, 0);
    // zweiter Keypoint: Pfad 110 setzt absolut auf die Punkte (0, 1 - 3, 0) wie das Original
    let v = quads(r, 1900.0);
    let at = |ms: f64| crate::kpeval::evaluate(&r.path, ms).pos[1] as f32;
    let (lo, hi) = (v[0].pos, v.last().unwrap().pos);
    assert!((hi[2][1] - 0.5 - at(1900.0)).abs() < 5e-3 && (lo[1][1] - 0.5 - at(1400.0)).abs() < 5e-3, "{:?} {:?}", lo, hi);
    assert!(at(1900.0) > 2.5 && at(1400.0) > 1.5, "{} {}", at(1400.0), at(1900.0));

    // Tabelle: gleichmäßige Bewegung braucht wenige Stücke, Tabelle = direkte Rechnung; Farb-Stufen 108 (rot -> grün -> aus)
    // und eine schnelle Bahn 102 um X mit Rad_2D
    let first = "CtrlMethodCount: 1\nCtrlType: 100\nStartTime: 0.000000\nEndTime: -1.000000\nDir: 0.000000, 0.000000, 1.000000\n\
        Vel: 2.000000\nAcc: 0.000000\n";
    let orbit = "CtrlType: 102\nStartTime: 0.000000\nEndTime: -1.000000\nPos: 0.000000, 0.000000, 0.000000\n\
        Axis: 1.000000, 0.000000, 0.000000\nVel: 6.283185\nAcc: 0.000000\n";
    let stages = "CtrlType: 108\nStartTime: 0.000000\nEndTime: -1.000000\nColor: -65536\nCount: 2\nAlphaOnly: 0\n\
        Color: -16711936\nTimeSpan: 400.000000\nColor: 0\nTimeSpan: 400.000000\n";
    assert!(RIBBON.contains(first));
    let more = RIBBON.replace(first, &(first.replace("CtrlMethodCount: 1", "CtrlMethodCount: 3") + orbit + stages));
    let c = compile(&more);
    assert!(c.problems.is_empty(), "{:?}", c.problems);
    let m = &c.program.ribbons[0];
    let plain = crate::ribbon::build_table(r, gl).unwrap();
    assert!(plain.wrap == 0.0 && (plain.cover - 2.0).abs() < 1e-6 && plain.pieces.len() <= 65, "{}", plain.pieces.len());
    let t = crate::ribbon::build_table(m, gl).unwrap();
    assert!(t.pieces.len() > plain.pieces.len().min(33), "{}", t.pieces.len());
    for k in 0..100 {
        let s = k as f32 * 0.0096; // vor dem Sprung auf den Pfad bei 1 s (dort verschmiert ein Abstand)
        let st = crate::kpeval::evaluate(&m.path, s as f64 * 1000.0);
        let p = t.at(s);
        let a = s * std::f32::consts::TAU;
        assert!((p.ends[0][1] - 0.5 * a.cos()).abs() < 0.01 && (p.ends[0][2] - 2.0 * s - 0.5 * a.sin()).abs() < 0.01
            || (p.ends[0][2] + p.ends[1][2]).abs() > 0.0, "{} {:?}", s, p);
        let mid = [0, 1, 2].map(|k| (p.ends[0][k] + p.ends[1][k]) * 0.5);
        for k in 0..3 {
            assert!((mid[k] - st.pos[k] as f32).abs() < 0.01, "{} {:?} {:?}", s, mid, st.pos);
        }
        let w: f32 = (0..3).map(|k| (p.ends[0][k] - p.ends[1][k]).powi(2)).sum::<f32>().sqrt();
        assert!((w - 1.0).abs() < 0.01, "{} Breite {}", s, w);
        for k in 0..4 {
            assert!((p.color[k] - st.color[k] as f32).abs() < 0.02, "{} {:?} {:?}", s, p.color, st.color);
        }
    }
    let c0 = t.at(0.0).color;
    let c4 = t.at(0.4).color;
    assert!((c0[0] - 1.0).abs() < 0.01 && c0[1] < 0.01 && (c4[1] - 1.0).abs() < 0.03 && c4[0] < 0.03, "{:?} {:?}", c0, c4);

    // sehr schnelle Drehung 101 (40 Umdrehungen je s): ein Stück je Bild (1/60 s), dazwischen Ort gerade und Drehung auf dem
    // kürzesten Weg wie das Original; mit Spline stetig
    let spin = "CtrlMethodCount: 1\nCtrlType: 101\nStartTime: 0.000000\nEndTime: -1.000000\nVel: 251.327412\nAcc: 0.000000\n";
    let c = compile(&RIBBON.replace(first, spin));
    let sp = &c.program.ribbons[0];
    let t = crate::ribbon::build_table(sp, gl).unwrap();
    let edge = |t: &crate::ribbon::Table, s: f32| {
        let p = t.at(s);
        (p.ends[0][1]).atan2(p.ends[0][0]) - std::f32::consts::FRAC_PI_2 // OrgPos1 liegt auf +Y
    };
    let wrap = |a: f32| (a + std::f32::consts::PI).rem_euclid(std::f32::consts::TAU) - std::f32::consts::PI;
    // 251,3 rad/s = 240 Grad je Bild: von Bild zu Bild 120 Grad zurück
    let third = std::f32::consts::TAU / 3.0;
    assert!((wrap(edge(&t, 1.0 / 60.0) + third)).abs() < 0.05, "{}", edge(&t, 1.0 / 60.0));
    assert!((wrap(edge(&t, 0.5 / 60.0) + 0.5 * third)).abs() < 0.05, "{}", edge(&t, 0.5 / 60.0));
    let c = compile(&RIBBON.replace(first, spin).replace("SegLife: 500", "SegLife: 500\nSpline: 1"));
    let sp = &c.program.ribbons[0];
    assert!(sp.rflags & RB_SPLINE != 0);
    let t = crate::ribbon::build_table(sp, gl).unwrap();
    assert!((wrap(edge(&t, 0.5 / 60.0) - third)).abs() < 0.05, "{}", edge(&t, 0.5 / 60.0));

    // endlos (TimeSpan -1, einziger Keypoint) mit Bahn: läuft weiter, die Tabelle wiederholt eine Runde
    let i = RIBBON.find("InterpolateMode: 0\nTimeSpan: 1000\nPosition").unwrap();
    let second = RIBBON[i + 10..].find("InterpolateMode").unwrap() + i + 10;
    let endless = RIBBON[..second].replace("KEYPOINTCOUNT: 2", "KEYPOINTCOUNT: 1").replace("TimeSpan: 1000", "TimeSpan: -1")
        .replace(first, &("CtrlMethodCount: 1\n".to_string() + orbit)).replace("Position: 0.000000, 0.000000, 0.000000", "Position: 0.000000, 0.000000, 2.000000");
    let c = compile(&endless);
    assert!(c.problems.is_empty(), "{:?}", c.problems);
    let e = &c.program.ribbons[0];
    let t = crate::ribbon::build_table(e, gl).unwrap();
    assert!((t.wrap - 1.0).abs() < 1e-3 && (t.cover - 1.0).abs() < 1e-3 && crate::ribbon::on_gpu(e), "{} {}", t.cover, t.wrap);
    for at in [0.3f32, 1.25, 7.8, 100.1] {
        let st = crate::kpeval::evaluate(&e.path, at as f64 * 1000.0);
        let v = quads(e, at * 1000.0);
        let q = v.last().unwrap();
        for k in 0..3 {
            let mid = (q.pos[2][k] + q.pos[3][k]) * 0.5;
            assert!((mid - st.pos[k] as f32).abs() < 0.02, "{} s: {:?} {:?}", at, q.pos, st.pos);
        }
        assert!((q.ccol[2][3] - 1.0).abs() < 1e-4);
    }
    // endlos und nie wiederkehrend (Bewegung 100 ohne Ende): keine Tabelle, der Prozessor rechnet
    let c = compile(&RIBBON[..second].replace("KEYPOINTCOUNT: 2", "KEYPOINTCOUNT: 1").replace("TimeSpan: 1000", "TimeSpan: -1"));
    let e = &c.program.ribbons[0];
    assert!(crate::ribbon::build_table(e, gl).is_none() && !crate::ribbon::on_gpu(e));
    let v = quads(e, 9000.0);
    assert!((v.last().unwrap().pos[2][2] - 18.0).abs() < 1e-2 && (v[0].pos[0][2] - 17.0).abs() < 1e-2);
}

// Gitter 210: 2 x 2 Punkte, Keypoint hebt um 1 m, Farbe (Punkt * Keypoint) >> 8, Grid-Animation mit zwei Schlüsseln
fn b64(bytes: &[u8]) -> String {
    const A: &[u8] = b"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
    let mut out = String::new();
    for c in bytes.chunks(3) {
        let n = (c[0] as u32) << 16 | (*c.get(1).unwrap_or(&0) as u32) << 8 | *c.get(2).unwrap_or(&0) as u32;
        for k in 0..4 {
            if k <= c.len() {
                out.push(A[(n >> (18 - 6 * k) & 63) as usize] as char);
            } else {
                out.push('=');
            }
        }
    }
    out
}

#[test]
fn grids() {
    let pts = [[0.0f32, 0.0, 0.0], [1.0, 0.0, 0.0], [0.0, -1.0, 0.0], [1.0, -1.0, 0.0]];
    let key = |t: i32, dz: f32| {
        let mut b = t.to_le_bytes().to_vec();
        for p in pts {
            for v in [p[0], p[1], p[2] + dz] {
                b.extend_from_slice(&v.to_le_bytes());
            }
            b.extend_from_slice(&0x80ff_ffffu32.to_le_bytes());
        }
        b64(&b)
    };
    let mut src = String::from("MOXTVersion: 60\nGFXELEMENTCOUNT: 1\nGFXELEMENTID: 210\nName: G\nSrcBlend: 5\nDestBlend: 2\n\
        RepeatCount: 1\nTexFile: 光效\\面.dds\nTexRow: 1\nTexCol: 1\nwNumber: 2\nhNumber: 2\n");
    for p in pts {
        src += &format!("{:.6} {:.6} {:.6}\ndwColor: 80ffffff\n", p[0], p[1], p[2]);
    }
    src += &format!("keyNumber: 2\nGridAnimationLines: 1\n{}\nGridAnimationLines: 1\n{}\nAffByScl: 0\n", key(0, 0.0), key(1000, 2.0));
    src += "StartTime: 0\nKEYPOINTCOUNT: 1\nInterpolateMode: 0\nTimeSpan: 2000\nPosition: 0.000000, 1.000000, 0.000000\n\
        Color: -1\nScale: 1.000000\nDirection: 0.000000, 0.000000, 0.000000, 1.000000\nRad_2D: 0.000000\nCtrlMethodCount: 0\n";
    let c = compile(&src);
    assert!(c.problems.is_empty(), "{:?}", c.problems);
    let p = &c.program;
    let g = &p.grids[0];
    assert_eq!((g.w, g.h, g.key_times.clone()), (2, 2, vec![0.0, 1000.0]));
    assert_eq!(&pack::read_single(&pack::single(p)).expect("lesbar"), p);
    let mut q = Quad::default();
    let mut quads = Vec::new();
    crate::grid::grid_quads(g, 500.0, p.global_loop, [0.0, 0.0, 10.0], &AXES, 1.0, &mut q, &mut |qd: &Quad| {
        quads.push((qd.pos, qd.ccol, qd.uv))
    });
    assert_eq!(quads.len(), 1);
    let (pos, ccol, uv) = quads[0];
    // Ecken b, d, c, a: (1, 1, 1), (1, 0, 1), (0, 0, 1), (0, 1, 1) bei halber Animation (z 0 -> 2)
    let want = [[1.0, 1.0, 1.0], [1.0, 0.0, 1.0], [0.0, 0.0, 1.0], [0.0, 1.0, 1.0]];
    for k in 0..4 {
        for a in 0..3 {
            assert!((pos[k][a] - want[k][a]).abs() < 1e-5, "{:?}", pos);
        }
        // Alpha floor(128 * 255 / 256) / 255
        assert!((ccol[k][3] - (128.0f32 * 255.0 / 256.0).floor() / 255.0).abs() < 1e-6, "{:?}", ccol[k]);
    }
    assert_eq!(uv[3], [0.0, 0.0]);
    assert_eq!(uv[1], [1.0, 1.0]);
    // Keypoint-Alpha unter 5: nichts
    let dark = compile(&src.replace("Color: -1\nScale", "Color: 50331647\nScale"));
    let mut n = 0;
    crate::grid::grid_quads(&dark.program.grids[0], 500.0, 3000.0, [0.0; 3], &AXES, 1.0, &mut q, &mut |_q: &Quad| n += 1);
    assert_eq!(n, 0);
}

// Zeit je Partikel ohne Godot (nur mit FWGX_DUMP): Auswerten allein und mit Vierecken, für einige Partikel-GFX
#[test]
fn particle_cost() {
    let Ok(dir) = std::env::var("FWGX_DUMP") else {
        return;
    };
    for f in ["怪物/宠物/吸血鬼坐骑.gfx", "怪物/通用/烟火小.gfx", "场景/火/篝火.gfx"] {
        let Ok(t) = std::fs::read_to_string(format!("{}/{}", dir, f)) else {
            continue;
        };
        let c = compile(&t);
        if !c.problems.is_empty() {
            continue;
        }
        let p = &c.program;
        let cam = crate::peval::Cam::from(None);
        let world = godot::prelude::Transform3D::IDENTITY;
        let mut q = Quad::default();
        let frames = 2000;
        let t0 = std::time::Instant::now();
        let mut n = 0usize;
        for k in 0..frames {
            for part in &p.particles {
                crate::peval::for_each_particle(part, 3000.0 + k as f32 * 16.0, p.global_loop, None, &mut |_e, _a, _t, _v, pt| {
                    n += 1;
                    std::hint::black_box(pt.pos);
                });
            }
        }
        let eval_ns = t0.elapsed().as_nanos() as f64 / n.max(1) as f64;
        let t1 = std::time::Instant::now();
        let mut m = 0usize;
        for k in 0..frames {
            for part in &p.particles {
                crate::peval::particle_quads(part, 3000.0 + k as f32 * 16.0, p.global_loop, &world, &cam, 1.0, None, &mut q, &mut |qd: &Quad| {
                    m += 1;
                    std::hint::black_box(qd.pos);
                });
            }
        }
        let quad_ns = t1.elapsed().as_nanos() as f64 / m.max(1) as f64;
        let pools: u32 = p.particles.iter().map(|x| x.pool).sum();
        println!("KOSTEN {}: {} Elemente, Pool {}, {:.0} Partikel je Bild; Auswerten {:.0} ns, mit Viereck {:.0} ns je Partikel",
            f, p.particles.len(), pools, n as f64 / frames as f64, eval_ns, quad_ns);
    }
}

// BindEle (S3b) wie das Original: Ziel 101 ab 200 ms für 1 s, bewegt sich mit 2 m/s entlang +X, um 90 Grad um Z gedreht;
// daran ein Partikel-, ein Decal- und ein Band-Element (eigene Lage 0, 5, 0 wird ersetzt), dazu eine Kette über das Decal
const BIND: &str = "MOXTVersion: 60
DedaultScale: 1.000000
PlaySpeed: 1.000000
DefaultAlpha: 1.000000
GFXELEMENTCOUNT: 5
GFXELEMENTID: 101
Name: Ziel
SrcBlend: 5
DestBlend: 2
RepeatCount: 1
RepeatDelay: 0
TexFile: 光效\\环.dds
Width: 0.500000
Height: 0.500000
StartTime: 200
KEYPOINTCOUNT: 1
InterpolateMode: 0
TimeSpan: 1000
Position: 0.000000, 1.000000, 0.000000
Color: -1
Scale: 1.000000
Direction: 0.000000, 0.000000, 0.707107, 0.707107
Rad_2D: 0.000000
CtrlMethodCount: 1
CtrlType: 100
StartTime: 0.000000
EndTime: -1.000000
Dir: 1.000000, 0.000000, 0.000000
Vel: 2.000000
Acc: 0.000000
GFXELEMENTID: 123
Name: Funken
SrcBlend: 5
DestBlend: 2
RepeatCount: 1
RepeatDelay: 0
TexFile: 光效\\点.dds
BindEle: Ziel
Quota: -1
ParticleWidth: 0.500000
ParticleHeight: 0.500000
3DParticle: 0
Facing: 0
EmissionRate: 20.000000
Angle: 0.300000
Speed: 2.000000
ParAcc: 0.000000
AccDir: 0.000000, -1.000000, 0.000000
Acc: 1.000000
TTL: 1.000000
ColorMin: -1
ColorMax: -1
ScaleMin: 0.500000
ScaleMax: 1.000000
RotMin: 0.000000
RotMax: 1.000000
IsSurface: 0
IsBind: 1
AreaSize: 0.000000, 0.000000, 0.000000
IsAvgGen: 0
AlphaSeg: 10
BetaSeg: 10
AffectorCount: 0
StartTime: 0
KEYPOINTCOUNT: 1
InterpolateMode: 0
TimeSpan: 2000
Position: 0.000000, 5.000000, 0.000000
Color: -1
Scale: 1.000000
Direction: 0.000000, 0.000000, 0.000000, 1.000000
Rad_2D: 0.000000
CtrlMethodCount: 0
GFXELEMENTID: 101
Name: Bild
SrcBlend: 5
DestBlend: 2
RepeatCount: 1
RepeatDelay: 0
TexFile: 光效\\环.dds
BindEle: Ziel
Width: 0.500000
Height: 0.500000
StartTime: 0
KEYPOINTCOUNT: 1
InterpolateMode: 0
TimeSpan: 2000
Position: 0.000000, 5.000000, 0.000000
Color: -1
Scale: 1.000000
Direction: 0.000000, 0.000000, 0.000000, 1.000000
Rad_2D: 0.000000
CtrlMethodCount: 1
CtrlType: 100
StartTime: 0.000000
EndTime: -1.000000
Dir: 0.000000, 1.000000, 0.000000
Vel: 5.000000
Acc: 0.000000
GFXELEMENTID: 110
Name: Band
SrcBlend: 5
DestBlend: 2
RepeatCount: 1
RepeatDelay: 0
TexFile: 光效\\条.dds
BindEle: Ziel
TexRow: 1
TexCol: 1
TexInterval: 50
Warp: 0
OrgPos1: 0.000000, 0.500000, 0.000000
OrgPos2: 0.000000, -0.500000, 0.000000
SegLife: 500
Bind: 1
StartTime: 0
KEYPOINTCOUNT: 1
InterpolateMode: 0
TimeSpan: 2000
Position: 0.000000, 0.000000, 0.000000
Color: -1
Scale: 1.000000
Direction: 0.000000, 0.000000, 0.000000, 1.000000
Rad_2D: 0.000000
CtrlMethodCount: 0
GFXELEMENTID: 101
Name: Kette
SrcBlend: 5
DestBlend: 2
RepeatCount: 1
RepeatDelay: 0
TexFile: 光效\\环.dds
BindEle: Bild
Width: 0.500000
Height: 0.500000
StartTime: 0
KEYPOINTCOUNT: 1
InterpolateMode: 0
TimeSpan: 3000
Position: 0.000000, 0.000000, 0.000000
Color: -1
Scale: 1.000000
Direction: 0.000000, 0.000000, 0.000000, 1.000000
Rad_2D: 0.000000
CtrlMethodCount: 0
";

#[test]
fn bind_ele() {
    let c = compile(BIND);
    assert!(c.problems.is_empty(), "{:?}", c.problems);
    let p = &c.program;
    assert_eq!((p.decals.len(), p.particles.len(), p.ribbons.len()), (3, 1, 1));
    assert!(p.decals[0].bind.is_none());
    let part = &p.particles[0];
    assert!(part.pa(PA_BIND_ELE) && part.bind.is_some());
    let t = p.decals[1].bind.as_deref().expect("Bild gebunden");
    assert_eq!((t.start, t.total, t.keypoints.len(), t.len()), (200.0, 1200.0, 1, 1));
    assert_eq!(p.decals[2].bind.as_deref().map(|t| t.len()), Some(2), "Kette Kette -> Bild -> Ziel");
    assert!(c.notes.iter().any(|n| n.contains("Kette")), "{:?}", c.notes);
    assert_eq!(&pack::read_single(&pack::single(p)).expect("lesbar"), p);
    let gl = p.global_loop;

    // Lage des Ziels: vor 200 ms aus, bei 700 ms 1 m weiter, danach am Ende festgehalten
    assert!(crate::bind::pose(t, 100.0, gl as f64, false).is_none());
    let b = crate::bind::pose(t, 700.0, gl as f64, false).expect("aktiv");
    assert!((b.pos[0] - 1.0).abs() < 1e-4 && (b.pos[1] - 1.0).abs() < 1e-4, "{:?}", b);
    assert!((b.rot[2] - 0.707107).abs() < 1e-4 && (b.rot[3] - 0.707107).abs() < 1e-4, "{:?}", b);
    let held = crate::bind::pose(t, 1500.0, gl as f64, true).expect("festgehalten");
    assert!((held.pos[0] - 2.0).abs() < 1e-4, "{:?}", held);

    // Decal: aus, solange das Ziel aus ist; sonst um den Ort des Ziels (eigene Lage und Bewegung zählen nicht)
    let mut q = Quad::default();
    crate::eval::evaluate(&p.decals[1], 100.0, gl, [0.0, 0.0, 10.0], &mut q);
    assert!(!q.visible);
    crate::eval::evaluate(&p.decals[1], 700.0, gl, [0.0, 0.0, 10.0], &mut q);
    assert!(q.visible);
    let mid = |q: &Quad, k: usize| (0..4).map(|i| q.pos[i][k]).sum::<f32>() / 4.0;
    let sh = p.decals[1].shift;
    assert!((mid(&q, 0) - sh[0] - 1.0).abs() < 1e-3 && (mid(&q, 1) - sh[1] - 1.0).abs() < 1e-3, "{:?}", q.pos);
    // Kette: Ort vom letzten Glied, aus nach dem Ende des Ziels (Kette selbst noch aktiv)
    crate::eval::evaluate(&p.decals[2], 700.0, gl, [0.0, 0.0, 10.0], &mut q);
    assert!(q.visible && (mid(&q, 0) - p.decals[2].shift[0] - 1.0).abs() < 1e-3, "{:?}", q.pos);
    crate::eval::evaluate(&p.decals[2], 1500.0, gl, [0.0, 0.0, 10.0], &mut q);
    assert!(!q.visible);

    // Partikel: Emitter am Ziel, Uhr ab dessen Beginn, nach seinem Ende keine neuen
    assert!(crate::peval::emission(part, 100.0, gl).is_none());
    let (_v, clock, emitted, en) = crate::peval::emission(part, 700.0, gl).expect("emittiert");
    assert!((clock - 0.5).abs() < 1e-5 && emitted == 10.0, "{} {}", clock, emitted);
    assert!((en.pos[0] - 1.0).abs() < 1e-4 && (en.pos[1] - 1.0).abs() < 1e-4, "{:?}", en.pos);
    let (_v, clock, emitted, en) = crate::peval::emission(part, 1500.0, gl).expect("läuft aus");
    assert!((clock - 1.3).abs() < 1e-5 && emitted == 20.0 && (en.pos[0] - 2.0).abs() < 1e-4, "{} {} {:?}", clock, emitted, en.pos);
    let mut ys = Vec::new();
    crate::peval::for_each_particle(part, 700.0, gl, None, &mut |_e, _a, _t, _v, pt| ys.push(pt.pos[1]));
    assert_eq!(ys.len(), 10);
    assert!(ys.iter().all(|y| (y - 1.0).abs() < 2.0), "eigene Höhe 5 zählt nicht: {:?}", ys);
    // ungebundene Partikel (IsBind 0): Start an der Lage des Ziels zu ihrer Emission (Uhr ab Beginn des Ziels: 0,25 s =
    // GFX 450 ms = 0,5 m); die Grafikkarte liest sie aus einer Tabelle hinter dem Programm-Block
    let ub = compile(&BIND.replacen("IsBind: 1", "IsBind: 0", 1));
    assert!(ub.problems.is_empty(), "{:?}", ub.problems);
    let up = &ub.program.particles[0];
    let tt = up.bind.as_deref().expect("gebunden");
    let e = crate::bind::emit_pose(tt, up.start, 0.25);
    assert!((e.pos[0] - 0.5).abs() < 1e-4 && (e.rot[2] - 0.707107).abs() < 1e-4, "{:?}", e);
    let (dt, tab) = crate::bind::emit_table(tt, up);
    assert_eq!((up.bind_dt, &up.bind_table), (dt, &tab), "beim Übersetzen angehängt");
    assert_eq!(&pack::read_single(&pack::single(&ub.program)).expect("lesbar"), &ub.program, "nach dem Lesen wieder da");
    let tp = crate::bind::table_pose(up, 0.25).expect("Tabelle");
    assert!((tp.pos[0] - e.pos[0]).abs() < 1e-4, "{:?} {:?}", tp, e);
    assert_eq!(tab.len(), 61 * 2, "1 s Ziel in 1/60 s");
    assert!((dt - 1000.0 / 60.0).abs() < 1e-3, "{}", dt);
    for k in [0usize, 15, 60] {
        assert!((tab[k * 2][0] - 2.0 * k as f32 * dt / 1000.0).abs() < 1e-4, "{} {:?}", k, tab[k * 2]);
    }
    let blk = crate::gpu::particle_block(up);
    assert_eq!((blk[17][1], blk[17][2]), (61.0, dt));
    assert_eq!(blk.len(), crate::gpu::P_HEAD + 61 * 2, "ohne Controller, Bahnen, Affectors, Kurve: nur die Tabelle");
    assert_eq!(crate::gpu::particle_block(part)[17][1], 0.0, "IsBind 1: keine Tabelle");
    let mut n_ub = 0;
    crate::peval::for_each_particle(up, 700.0, gl, None, &mut |_e, age, t_emit, _v, pt| {
        n_ub += 1;
        // Start an x = 2 * Uhr der Emission, dann höchstens 2 m/s (Speed) plus Fall
        assert!((pt.pos[0] - 2.0 * t_emit).abs() <= 2.0 * age + 1e-3, "{} {} {:?}", t_emit, age, pt.pos);
    });
    assert_eq!(n_ub, 10);

    // Band: jeder Querschnitt am Ort des Ziels zu seiner Geburt; die eigene Breite (ohne Richtung 90 Grad um X: entlang Y)
    // dreht das Ziel um 90 Grad um Z auf X
    let r = &p.ribbons[0];
    let ribbon = |at: f32| {
        let mut q = Quad::default();
        let (mut xs, mut n) = ((f32::MAX, f32::MIN), 0);
        let mut ys = (f32::MAX, f32::MIN);
        crate::ribbon::ribbon_quads(r, at, gl, 1.0, None, &mut q, &mut |qd: &Quad| {
            n += 1;
            for k in 0..4 {
                xs = (xs.0.min(qd.pos[k][0]), xs.1.max(qd.pos[k][0]));
                ys = (ys.0.min(qd.pos[k][1]), ys.1.max(qd.pos[k][1]));
            }
        });
        (n, xs, ys)
    };
    assert_eq!(ribbon(100.0).0, 0, "Ziel noch aus: kein Stück");
    let (n, xs, ys) = ribbon(700.0);
    assert!(n > 0 && (xs.0 + 0.5).abs() < 0.03 && (xs.1 - 1.5).abs() < 0.03, "{} {:?}", n, xs);
    assert!((ys.0 - 1.0).abs() < 1e-3 && (ys.1 - 1.0).abs() < 1e-3, "{:?}", ys);
    let (_n, xs, _ys) = ribbon(500.0); // Stück 0 - 500 ms, davon 0 - 200 ms ohne Ziel (zusammengefallen)
    assert!((xs.0 + 0.5).abs() < 0.03 && (xs.1 - 1.1).abs() < 0.03, "{:?}", xs);
}

// Blitze (S3c): 152 gebogen (Kurve in Keypoint 0, nachwachsend mit Schweif), 150 gerade mit zwei Blitzen im Zickzack
const LIGHTNING: &str = "MOXTVersion: 60
DedaultScale: 1.000000
PlaySpeed: 1.000000
DefaultAlpha: 1.000000
GFXELEMENTCOUNT: 2
GFXELEMENTID: 152
Name: Bogen
SrcBlend: 5
DestBlend: 2
RepeatCount: 1
RepeatDelay: 0
TexFile: 闪电\\Lightning1.dds
ZEnable: 1
TexRow: 1
TexCol: 1
TexInterval: 50
Warp: 0
TileMode: 0
TexSpeed: 0.000000
TexSpeed: 0.000000
UReverse: 0
VReverse: 0
UVExchg: 1
ResetLoopEnd: 1
ShaderFile: 
CanDoFadeOut: 1
BufLen: 256
Amplitude: 2.000000
WaveLen: 1
Persistence: 0.250000
OctaveNum: 5
StartPos: 0.000000, 0.000000, 0.000000
EndPos: 0.000000, 0.000000, 0.000000
Segs: 10
LightNum: 1
WaveLen: 1.000000
Interval: 100
Width: 0.200000
Width: 0.000000
Alpha: 1.000000
Alpha: 0.000000
Width: 0.700000
Alpha: 1.000000
Amplitude: 0.000000
Pos1Enable: 0
Pos2Enable: 0
UseNormal: 1
Normal: 0.000000, 1.000000, 0.000000
Filter: 1
isappend: 1
renderside: 0
istaildisappear: 1
vertslife: 300
tailfadeout: 1
StartTime: 0
KEYPOINTCOUNT: 1
InterpolateMode: 0
TimeSpan: 1100
Position: 0.000000, 0.000000, 0.000000
Color: -1
Scale: 1.000000
Direction: 0.000000, 0.000000, 0.000000, 1.000000
Rad_2D: 0.000000
CtrlMethodCount: 1
CtrlType: 110
StartTime: 0.000000
EndTime: -1.000000
CalcDir: 0
Count: 3
Pos: 0.000000, 0.000000, 0.000000
Pos: 2.000000, 0.000000, 0.000000
Pos: 4.000000, 0.000000, 0.000000
GFXELEMENTID: 150
Name: Gerade
SrcBlend: 5
DestBlend: 2
RepeatCount: 1
RepeatDelay: 0
TexFile: 闪电\\Lightning1.dds
TexRow: 1
TexCol: 1
TexInterval: 50
BufLen: 256
Amplitude: 2.000000
WaveLen: 1
Persistence: 0.250000
OctaveNum: 5
StartPos: 0.000000, 0.000000, 0.000000
EndPos: 0.000000, 3.000000, 0.000000
Segs: 4
LightNum: 2
WaveLen: 1.000000
Interval: 100
Width: 0.100000
Width: 0.100000
Alpha: 1.000000
Alpha: 1.000000
Width: 0.100000
Alpha: 1.000000
Amplitude: 0.500000
Pos1Enable: 0
Pos2Enable: 0
UseNormal: 0
Normal: 0.000000, 0.000000, 0.000000
Filter: 1
StartTime: 0
KEYPOINTCOUNT: 1
InterpolateMode: 0
TimeSpan: 2000
Position: 1.000000, 0.000000, 0.000000
Color: -1
Scale: 1.000000
Direction: 0.000000, 0.000000, 0.000000, 1.000000
Rad_2D: 0.000000
CtrlMethodCount: 0
";

#[test]
fn lightnings() {
    let c = compile(LIGHTNING);
    assert!(c.problems.is_empty(), "{:?}", c.problems);
    let p = &c.program;
    assert_eq!(p.lightnings.len(), 2);
    let (b, g) = (&p.lightnings[0], &p.lightnings[1]);
    assert!(b.lt(LT_CURVED) && b.lt(LT_APPEND) && b.lt(LT_TAIL_GONE) && b.lt(LT_TAIL_FADE) && b.lt(LT_USE_NORMAL));
    assert_eq!((b.segs, b.light_num, b.curve.len()), (10, 1, 11 * 3));
    assert_eq!((b.width, b.alpha, b.amplitude, b.noise_amp), ([0.2, 0.0, 0.7], [1.0, 0.0, 1.0], 0.0, 2.0));
    assert!((b.curve_len - 4.0).abs() < 1e-4, "{}", b.curve_len);
    assert!((b.curve[5 * 3][0] - 2.0).abs() < 1e-4, "Mitte der Kurve bei x = 2: {:?}", b.curve[5 * 3]);
    assert!(!g.lt(LT_CURVED) && g.light_num == 2 && g.curve.is_empty());
    assert_eq!(&pack::read_single(&pack::single(p)).expect("lesbar"), p);
    let gl = p.global_loop;
    let quads = |l: &Lightning, t: f32| {
        let mut q = Quad::default();
        let mut v: Vec<([[f32; 3]; 4], [[f32; 4]; 4])> = Vec::new();
        crate::ltn::lightning_quads(l, t, gl, [0.0, 5.0, 0.0], 1.0, 1.0, None, &mut q, &mut |qd: &Quad| {
            v.push(([qd.pos[0], qd.pos[1], qd.pos[2], qd.pos[3]], qd.ccol))
        });
        v
    };
    // 152: je 100 ms ein neuer Punkt (1100 / 11 Paare), jeder lebt 300 ms -> bei 650 ms 6 entstanden, 3 schon weg: 3 Paare
    // ab Kurvenpunkt 3 (Mitte = Punkt 5 wie A3DGFXLightningEx, Ende = Punkt 5) = 2 Vierecke
    assert!(quads(b, 50.0).is_empty(), "noch kein Punkt");
    let v = quads(b, 650.0);
    assert_eq!(v.len(), 2, "{}", v.len());
    for qd in &v {
        for k in 0..4 {
            assert!(qd.0[k][1].abs() < 1e-4, "Ausschlag 0, Normal nach oben: Band liegt in y = 0 {:?}", qd.0);
            assert!(qd.0[k][0] > 1.19 && qd.0[k][0] < 2.01, "Kurvenpunkte 3 - 5 (x 1,2 - 2,0) {:?}", qd.0);
        }
    }
    // Schweif blendet aus (tailfadeout): Paar 0 (Punkt 3, 250 ms alt) Alpha 1 * (1 - 250 / 300), Paar 1 Mitte 1 * (1 - 150 / 300)
    assert!((v[0].1[1][3] - 1.0 / 6.0).abs() < 1e-4 && (v[0].1[3][3] - 0.5).abs() < 1e-4, "{:?} {:?}", v[0].1, v[1].1);
    assert!(v.len() <= crate::ltn::max_quads(b));
    // 150 gerade: 2 Blitze zu 4 Segmenten = 8 Vierecke, von (1, 0, 0) nach (1, 3, 0) und zurück, Ausschlag bis 0,5 m
    let w = quads(g, 500.0);
    assert_eq!(w.len(), 8);
    for qd in &w {
        for k in 0..4 {
            let pos = qd.0[k];
            assert!(pos[1] > -0.01 && pos[1] < 3.01 && ((pos[0] - 1.0).powi(2) + pos[2] * pos[2]).sqrt() < 2.0 * 0.5 * 5.0 + 0.2,
                "{:?}", pos);
        }
    }
    assert!((w[3].0[2][1] - 3.0).abs() < 1e-4 && (w[7].0[2][1]).abs() < 1e-4, "Zickzack: S -> E -> S");
    // nach dem Ende (einmal abgespielt) nichts
    let mut late = 0;
    crate::ltn::lightning_quads(g, 2500.0, NO_LOOP_MS, [0.0, 5.0, 0.0], 1.0, 1.0, None, &mut Quad::default(), &mut |_q: &Quad| late += 1);
    assert_eq!(late, 0);
}

// G5: Blitz im Partikel-Shader (fw_gfx.gd ltn_vertex) aus Zeile und Daten = Vierecke des Prozessor-Wegs, alles in der Kugel
#[test]
fn ltn_row_like_quads() {
    use godot::prelude::{Basis, EulerOrder, Transform3D, Vector3};
    let c = compile(LIGHTNING);
    let (bent, straight) = (&c.program.lightnings[0], &c.program.lightnings[1]);
    let gl = c.program.global_loop;
    let mut free = bent.clone(); // zur Kamera, ganze Länge, Band oben
    free.lflags = LT_CURVED;
    free.amplitude = 0.4;
    free.render_side = 1;
    free.flags |= EL_UV_EXCHG | EL_U_REV;
    let mut plain = free.clone();
    plain.kind = 150;
    plain.flags |= EL_TILE | EL_V_REV;
    plain.speed1 = 0.4;
    let world = Transform3D::new(Basis::from_euler(EulerOrder::XYZ, Vector3::new(0.3, 1.1, -0.4)) * 1.7, Vector3::new(10.0, -4.0, 7.0));
    let cam = [0.4f32, 5.0, 2.0];
    let mut paths = crate::gpu::PathCache::default();
    let ends = Some(([0.5, 0.0, 0.2], [2.0, 1.0, -3.0]));
    let mut ext = straight.clone();
    ext.lflags |= LT_EXT_POS;
    for (name, l, ends) in [("152 wachsend", bent, None), ("152", &free, None), ("150 gebogen", &plain, None), ("150 gerade", straight, None),
        ("150 Endpunkte", &ext, ends)] {
        let t = 650.0;
        assert!(crate::ltn::on_gpu(l), "{name}");
        let st = crate::ltn::ltn_state(l, t, gl, 1.7, ends).expect(name);
        let mut data = vec![[9.0f32; 4]; 7];
        let row = crate::gpu::ltn_row(l, &st, 5, data.len(), 0.5, &world);
        let path = paths.get(0, l as *const _ as usize, l, &st);
        crate::gpu::ltn_data(l, &st, path, cam, &mut data);
        let (mid, rad) = crate::gpu::ltn_sphere(l, &st, path);
        let quads = st.pairs - 1;
        assert_eq!(row[0], [5.0, 7.0, quads as f32, crate::gpu::LTN_MARK], "{name}");
        assert_eq!(data.len(), 7 + crate::gpu::LTN_HEAD + st.pairs, "{name}");
        let (r1, uvm, e7) = (row[1], row[6], row[7]);
        let (d0, d1, d2) = (data[7], data[8], data[9]);
        let v3 = |t: [f32; 4]| Vector3::new(t[0], t[1], t[2]);
        let bit = |b: i32| (r1[1] as i32) & b != 0;
        let between = |r: f32, s: f32, m: f32, e: f32| if r < 0.5 { s + (m - s) * r * 2.0 } else { m + (e - m) * (r - 0.5) * 2.0 };
        let corner = |slot: usize, cx: f32, cy: f32| -> (Vector3, [f32; 2], f32) {
            let i = slot + (cy + 0.5) as usize;
            let p = data[10 + i];
            let ratio = i as f32 / row[0][2];
            let along = if bit(1) { ratio } else { p[3] };
            let dir = if bit(1) && i > 0 { v3(p) - v3(data[9 + i]) } else { v3(d2) };
            let face = if bit(2) { v3(d1) } else { v3(p) - v3(d1) };
            let up = dir.cross(face);
            let n = up.length();
            let mut w = if n > 0.000001 { between(along, e7[0], e7[2], e7[1]) * (if cx > 0.5 { d1[3] } else { d2[3] }) / n } else { 0.0 };
            if bit(1) {
                w *= p[3];
            }
            let mut a = between(along, d0[0], d0[2], d0[1]);
            if bit(8) {
                a *= 1.0 - (r1[2] - (d0[3] + i as f32 + 1.0) * r1[3]).clamp(0.0, e7[3]) / e7[3];
            }
            let uv = [ratio * uvm[0] + uvm[1], cx * uvm[2] + uvm[3]];
            let v = v3(p) + up * w;
            let m = |k: usize| row[k][0] * v.x + row[k][1] * v.y + row[k][2] * v.z + row[k][3];
            (Vector3::new(m(2), m(3), m(4)), if bit(4) { [uv[1], uv[0]] } else { uv }, a * row[5][3])
        };
        let mut slot = 0;
        crate::ltn::lightning_quads(l, t, gl, cam, 1.7, 0.5, ends, &mut Quad::default(), &mut |qd: &Quad| {
            for (k, c) in [(0.0, 0.0), (1.0, 0.0), (1.0, 1.0), (0.0, 1.0)].iter().enumerate() {
                let (p, uv, a) = corner(slot, c.0, c.1);
                let q = Vector3::new(qd.pos[k][0], qd.pos[k][1], qd.pos[k][2]);
                assert!((p - world * q).length() < 0.0002, "{name} Viereck {slot} Ecke {k}: {p} statt {}", world * q);
                assert!((uv[0] - qd.uv[k][0]).abs() < 0.0001 && (uv[1] - qd.uv[k][1]).abs() < 0.0001, "{name} UV {uv:?} statt {:?}", qd.uv[k]);
                assert!((a - qd.ccol[k][3]).abs() < 0.0001, "{name} Alpha {a} statt {}", qd.ccol[k][3]);
                assert!((q - mid).length() <= rad + 0.0001, "{name}: Ecke außerhalb der Kugel");
            }
            slot += 1;
        });
        assert_eq!(slot, quads, "{name}: Vierecke");
        assert!(slot <= crate::ltn::max_quads(l), "{name}");
        // derselbe Pfad bis zum nächsten Neubau
        paths.get(0, l as *const _ as usize, l, &st);
    }
    assert_eq!(paths.built, 5, "je Blitz ein Pfad");
}

// Modell 160 (S3d): additiv, AlphaCmp, WriteZ, Aktion mit 2 Durchläufen, blendet über 105 aus, Rad_2D, bewegt sich (100)
const MODEL: &str = "MOXTVersion: 60
DedaultScale: 1.000000
PlaySpeed: 1.000000
DefaultAlpha: 1.000000
GFXELEMENTCOUNT: 1
GFXELEMENTID: 160
Name: Klinge
SrcBlend: 5
DestBlend: 2
RepeatCount: 1
RepeatDelay: 0
RenderLayer: 1
ModelPath: 刀光模型2\\刀光模型2.SMD
ModelActName: 动作1
Loops: 2
AlphaCmp: 1
WriteZ: 1
StartTime: 100
KEYPOINTCOUNT: 1
InterpolateMode: 0
TimeSpan: 1000
Position: 0.000000, 1.000000, 0.000000
Color: -1
Scale: 2.000000
Direction: 0.000000, 0.000000, 0.000000, 1.000000
Rad_2D: 1.570796
CtrlMethodCount: 2
CtrlType: 100
StartTime: 0.000000
EndTime: -1.000000
Dir: 1.000000, 0.000000, 0.000000
Vel: 2.000000
Acc: 0.000000
CtrlType: 105
StartTime: 0.000000
EndTime: -1.000000
ColorDelta: 0, 0, 0, -255
";

#[test]
fn models() {
    let c = compile(MODEL);
    assert!(c.problems.is_empty(), "{:?}", c.problems);
    let p = &c.program;
    assert_eq!(p.models.len(), 1);
    let m = &p.models[0];
    assert_eq!((m.path.as_str(), m.act.as_str(), m.loops, m.index, m.layer), ("刀光模型2\\刀光模型2.SMD", "动作1", 2, 0, 1));
    assert!(m.has(EL_BLEND_ADD) && m.mo(MO_ALPHA_CMP) && m.mo(MO_WRITE_Z) && m.mo(MO_FADE));
    assert_eq!((m.start, m.total), (100.0, 1100.0));
    assert_eq!(&pack::read_single(&pack::single(p)).expect("lesbar"), p);
    // vor StartTime unsichtbar; bei 600 ms: 1 m nach +X, Scale 2, 90 Grad um Z, Alpha 0,5, Aktion 500 ms
    assert!(crate::manager::model_state(m, 50.0, NO_LOOP_MS as f64).is_none());
    let (xf, col, act, span) = crate::manager::model_state(m, 600.0, NO_LOOP_MS as f64).expect("sichtbar");
    assert!((span - (600.0 - m.start as f64)).abs() < 1e-6, "Elementzeit seit StartTime {}", span);
    assert!((xf.origin.x - 1.0).abs() < 1e-4 && (xf.origin.y - 1.0).abs() < 1e-4, "{:?}", xf.origin);
    let x = xf.basis.col_a();
    assert!((x.length() - 2.0).abs() < 1e-4 && (x.y - 2.0).abs() < 1e-3, "X-Achse nach +Y gedreht und doppelt: {:?}", x);
    assert!((col[3] - 0.5).abs() < 0.01 && (act - 500.0).abs() < 1e-6, "{:?} {}", col, act);
    assert!(crate::manager::model_state(m, 1200.0, NO_LOOP_MS as f64).is_none(), "nach dem Ende");
    // S3f Teil 2: Pixel-Shader am Modell nativ, auch die Modell-Arten (高光 Modus 7); FacingDir / Pfad bleiben Knoten
    let dis = compile(&MODEL.replace("WriteZ: 1", "WriteZ: 1\nShaderFile: 溶解.sdr\nShaderTex: 溶解\\a.dds"));
    assert!(dis.problems.is_empty() && dis.program.shaders.len() == 1 && dis.program.shaders[0].list == BL_MODEL, "{:?}", dis.problems);
    let hl = compile(&MODEL.replace("WriteZ: 1", "WriteZ: 1\nShaderFile: 高光.sdr"));
    assert!(hl.problems.is_empty() && hl.program.shaders.len() == 1 && hl.program.shaders[0].tex.is_empty(), "{:?}", hl.problems);
    assert_eq!(&pack::read_single(&pack::single(&hl.program)).expect("lesbar"), &hl.program);
    // FacingDir (S3k): nur ohne eigene Aktion dreht die Bewegung das Modell
    let fc = compile(&MODEL.replace("WriteZ: 1", "WriteZ: 1\nFacingDir: 1"));
    assert!(fc.problems.is_empty() && fc.program.models[0].mo(MO_FACING) == fc.program.models[0].act.is_empty(), "{:?}", fc.problems);
}

// S3e: GFX ohne Elemente (nur Kopf, z.B. 人物/技能/巨人/绝对反制子效果2.gfx) läuft nativ - zeichnet nichts, endet nicht von
// selbst wie die Knoten-Szene
#[test]
fn leere_gfx() {
    let src = "MOXTVersion: 93
IsAngelica3: 0
DedaultScale: 1.500000
PlaySpeed: 1.000000
DefaultAlpha: 1.000000
Raytrace: 0
FaceToViewer: 0
FadeByDist: 0
FadeStart: 0.000000
FadeEnd: 0.000000
Vec: 999999.000000, 999999.000000, 999999.000000
Vec: -999999.000000, -999999.000000, -999999.000000
GFXELEMENTCOUNT: 0
";
    let c = compile(src);
    assert!(c.problems.is_empty(), "{:?}", c.problems);
    let p = &c.program;
    assert!(p.decals.is_empty() && p.particles.is_empty() && p.containers.is_empty());
    assert_eq!(p.end_ms(), f32::INFINITY);
    assert_eq!(p.default_scale, 1.5);
    assert_eq!(&pack::read_single(&pack::single(p)).expect("lesbar"), p);
}

// S3f: Pixel-Shader der .sdr an einem Decal: Modus 1 (溶解) mit ShaderTex und PSConst-Spur kommt ins Programm und übersteht das
// Paket; eine Modell-Art (高光, Modus 7) zeichnen die Knoten am Decal wie ohne .sdr - kein Problem, kein Eintrag
#[test]
fn pixel_shader_decal() {
    let ps = "TexFile: 光效\\环.dds\nShaderFile: 溶解.sdr\nShaderTex: 溶解\\噪声.dds\nPSConstCount: 2\nPSConstIndex: 0\n\
PSConstValue: 0.000000, 0.500000, 0.000000, 0.000000\nPSLoopCount: 2\nPSTargetCount: 2\nPSInterval: 400\n\
PSConstValue: 1.000000, 0.250000, 0.000000, 0.000000\nPSInterval: 600\nPSConstValue: 0.300000, 0.000000, 0.000000, 0.000000\n\
PSConstIndex: 2\nPSConstValue: 1.000000, 0.200000, 0.100000, 1.000000\nPSLoopCount: 0\nPSTargetCount: 0\n";
    let src = SAMPLE.replacen("TexFile: 光效\\环.dds\n", ps, 1);
    let c = compile(&src);
    assert!(c.problems.is_empty(), "{:?}", c.problems);
    let p = &c.program;
    assert_eq!(p.shaders.len(), 1);
    let s = &p.shaders[0];
    assert_eq!((s.list, s.index, s.sdr.as_str(), s.tex.as_str()), (BL_DECAL, 0, "溶解.sdr", "溶解\\噪声.dds"));
    assert_eq!(s.consts.len(), 2);
    assert_eq!((s.consts[0].index, s.consts[0].loops, s.consts[0].value[1]), (0, 2, 0.5));
    assert_eq!(s.consts[0].targets, vec![(400, [1.0, 0.25, 0.0, 0.0]), (600, [0.3, 0.0, 0.0, 0.0])]);
    assert_eq!(s.consts[1].value, [1.0, 0.2, 0.1, 1.0]);
    assert_eq!(&pack::read_single(&pack::single(p)).expect("lesbar"), p);
    let hl = compile(&src.replace("ShaderFile: 溶解.sdr", "ShaderFile: 高光.sdr"));
    assert!(hl.problems.is_empty() && hl.program.shaders.is_empty(), "{:?}", hl.problems);
    assert_eq!(sdr_mode("shaders\\流动.SDR"), 5);
}

// S3g: CurveMove 110 an einem Keypoint (Container A): Pfad aus 3 Punkten (Bezier wie gen_path), die Lage springt absolut auf
// den Pfad (Ratio = Zeit / Keypoint-Dauer 1 s), CalcDir richtet nach dem Pfad aus; übersteht das Paket. Unter 3 Punkten wirkt
// die CtrlMethod nicht.
#[test]
fn keypoint_pfad() {
    let path = "CtrlMethodCount: 1\nCtrlType: 110\nStartTime: 0.000000\nEndTime: -1.000000\nCalcDir: 1\nCount: 3\n\
Pos: 0.000000, 0.000000, 0.000000\nPos: 2.000000, 0.000000, 0.000000\nPos: 4.000000, 0.000000, 0.000000\n";
    let src = CONTAINER.replacen("CtrlMethodCount: 0\n", path, 1);
    let c = compile(&src);
    assert!(c.problems.is_empty(), "{:?}", c.problems);
    let kp = &c.program.containers[0].keypoints[0];
    assert_eq!(kp.ctrls.len(), 1);
    assert_eq!(kp.curves.len(), 1);
    assert_eq!(kp.curves[0].points.len(), 2 * 5 + 3);
    assert_eq!(&pack::read_single(&pack::single(&c.program)).expect("lesbar"), &c.program);
    // halbe Keypoint-Dauer: Mitte des Pfads (x = 2), Richtung +X -> Z-Achse der Ausrichtung zeigt nach +X
    let st = crate::kpeval::evaluate(&c.program.containers[0].keypoints, 500.0);
    assert!((st.pos[0] - 2.0).abs() < 1e-3 && st.pos[1].abs() < 1e-6, "{:?}", st.pos);
    let z = crate::kpeval::qrot(st.dir, [0.0, 0.0, 1.0]);
    assert!((z[0] - 1.0).abs() < 1e-4, "Ausrichtung {:?}", z);
    // Ende: letzter Punkt
    let end = crate::kpeval::evaluate(&c.program.containers[0].keypoints, 999.0);
    assert!((end.pos[0] - 4.0).abs() < 0.02, "{:?}", end.pos);
    // zwei Punkte: kein Pfad, keine Wirkung (Lage bleibt Position des Keypoints)
    let two = compile(&src.replace("Count: 3", "Count: 2"));
    assert!(two.problems.is_empty() && two.program.containers[0].keypoints[0].ctrls.is_empty());
}


// S3g Teil 2: Decal mit Pfad 110 in Keypoint 0 - Ort und Richtung wie das Original (kpeval), Farbe / Drehung weiter aus den
// CtrlMethods; Paket hin und zurück samt Pfad-Block (Art 4)
#[test]
fn decal_pfad() {
    let path = "CtrlMethodCount: 3\nCtrlType: 110\nStartTime: 0.000000\nEndTime: -1.000000\nCalcDir: 1\nCount: 3\n\
Pos: 0.000000, 0.000000, 0.000000\nPos: 2.000000, 0.000000, 0.000000\nPos: 4.000000, 0.000000, 0.000000\nCtrlType: 101";
    let src = SAMPLE.replacen("CtrlMethodCount: 2\nCtrlType: 101", path, 1);
    let c = compile(&src);
    assert!(c.problems.is_empty(), "{:?}", c.problems);
    let d = &c.program.decals[0];
    assert_eq!(d.path.len(), 2, "alle Keypoints");
    assert!(d.path[0].ctrls.iter().any(|x| x.ty == 110) && d.path[0].curves.len() == 1);
    assert!(c.program.decals[1].path.is_empty(), "ohne Pfad: keine Pfad-Keypoints");
    assert_eq!(&pack::read_single(&pack::single(&c.program)).expect("lesbar"), &c.program);
    // halbe Keypoint-Dauer (StartTime 100 + 500 ms): Mitte des Pfads, Ecken wie ein Decal ohne Pfad an diesem Ort / dieser Richtung
    let st = crate::kpeval::evaluate(&d.path, 500.0);
    assert!((st.pos[0] - 2.0).abs() < 1e-3, "{:?}", st.pos);
    let mut plain = d.clone();
    plain.path.clear();
    plain.kp0_pos = st.pos.map(|v| v as f32);
    plain.kp0_dir = st.dir.map(|v| v as f32);
    let (mut a, mut b) = (Quad::default(), Quad::default());
    crate::eval::evaluate(d, 600.0, c.program.global_loop, [0.0, 0.0, 5.0], &mut a);
    crate::eval::evaluate(&plain, 600.0, c.program.global_loop, [0.0, 0.0, 5.0], &mut b);
    assert!(a.visible && b.visible);
    for k in 0..4 {
        for j in 0..3 {
            assert!((a.pos[k][j] - b.pos[k][j]).abs() < 1e-4, "Ecke {}: {:?} {:?}", k, a.pos, b.pos);
        }
    }
    assert_eq!(a.color, b.color);
}

// path_pose aus PARTICLE_SHADER (fw_gfx.gd) Zeile für Zeile über den Texeln von gpu.rs path_block (Prüfung des Aufbaus)
fn path_pose_texels(t: &[[f32; 4]], b: usize, nk: usize, span_ms: f32) -> ([f32; 3], [f32; 4]) {
    let v3 = |v: [f32; 4]| [v[0], v[1], v[2]];
    let add = |a: [f32; 3], c: [f32; 3]| [a[0] + c[0], a[1] + c[1], a[2] + c[2]];
    let sub = |a: [f32; 3], c: [f32; 3]| [a[0] - c[0], a[1] - c[1], a[2] - c[2]];
    let mul = |a: [f32; 3], s: f32| [a[0] * s, a[1] * s, a[2] * s];
    let mut pos = v3(t[b + 1]);
    let mut dir = t[b + 2];
    let mut axis_off = [0.0f32; 3];
    let mut remaining = span_ms;
    let mut kb = b;
    for i in 0..nk {
        let k0 = t[kb];
        let ts = k0[0];
        let infinite = ts < 0.0;
        let inside = infinite || remaining < ts || i == nk - 1;
        let t_in = if inside { remaining } else { ts };
        let nc = k0[2] as usize;
        let next = kb + 3 + nc * 3;
        assert_eq!(k0[1], 0.0, "Test nur ohne Interp");
        let kp_span = if infinite { 4294967.295 } else { ts / 1000.0 };
        let tt = t_in / 1000.0;
        let mut lin = [0.0f32; 3];
        let mut jump = [0.0f32; 3];
        let mut p_rel = pos;
        for c in 0..nc {
            let cb = kb + 3 + c * 3;
            let (c0, a, bc) = (t[cb], t[cb + 1], t[cb + 2]);
            let (s, e) = (c0[1], c0[2]);
            if tt < s || (e >= 0.0 && s > e) {
                continue;
            }
            let a1 = if e < 0.0 { tt } else { tt.min(e) };
            let dist = c0[3] * (a1 - s) + 0.5 * a[3] * (a1 * a1 - s * s);
            match c0[0] as u32 {
                100 => lin = add(lin, mul(v3(a), dist)),
                110 => {
                    let n = bc[1] as usize;
                    let cb = b + bc[0] as usize;
                    let ratio = a1 / kp_span.max(0.000001);
                    let mut cur = 0;
                    for j in 0..n - 1 {
                        if ratio <= t[cb + (j + 1) * 2][3] {
                            break;
                        }
                        cur = j + 1;
                    }
                    let (np, q) = if cur + 1 >= n {
                        (v3(t[cb + (n - 1) * 2]), t[cb + (n - 1) * 2 + 1])
                    } else {
                        let (pa, pb) = (t[cb + cur * 2], t[cb + cur * 2 + 2]);
                        let f = (ratio - pa[3]) / (pb[3] - pa[3]).max(0.000001);
                        (add(v3(pa), mul(sub(v3(pb), v3(pa)), f)), t[cb + cur * 2 + 1])
                    };
                    jump = add(jump, sub(np, add(p_rel, lin)));
                    p_rel = sub(np, lin);
                    if bc[2] != 0.0 {
                        dir = q; // Test: Punkte auf einer Geraden, slerp zwischen gleichen Ausrichtungen
                    }
                }
                _ => {}
            }
        }
        pos = add(p_rel, lin);
        axis_off = add(axis_off, add(lin, jump));
        if inside {
            break;
        }
        remaining -= ts;
        kb = next;
    }
    let _ = axis_off;
    (pos, dir)
}

// S3g Teil 3: Partikel-Emitter mit Pfad 110 - Emitter wie das Original auf der Kurve (Prozessor), derselbe Ort aus dem
// GPU-Block (path_block / path_pose); 100 vor dem Pfad im selben Keypoint wirkt nicht (Pfad setzt den Ort absolut)
#[test]
fn partikel_pfad() {
    let path = "CtrlMethodCount: 2\nCtrlType: 100\nStartTime: 0.000000\nEndTime: -1.000000\nDir: 0.000000, 1.000000, 0.000000\n\
Vel: 5.000000\nAcc: 0.000000\nCtrlType: 110\nStartTime: 0.000000\nEndTime: -1.000000\nCalcDir: 1\nCount: 3\n\
Pos: 0.000000, 0.000000, 0.000000\nPos: 2.000000, 0.000000, 0.000000\nPos: 4.000000, 0.000000, 0.000000\n";
    let src = PARTICLE.replacen("Rad_2D: 0.000000\nCtrlMethodCount: 0\n", &format!("Rad_2D: 0.000000\n{}", path), 1);
    let c = compile(&src);
    assert!(c.problems.is_empty(), "{:?}", c.problems);
    let d = &c.program.particles[0];
    assert_eq!(d.path.len(), 1);
    assert_eq!(&pack::read_single(&pack::single(&c.program)).expect("lesbar"), &c.program);
    // TimeSpan 2000: nach 1 s Mitte des Pfads, Ausrichtung entlang +X
    let en = crate::peval::emitter_state(d, 1.0);
    assert!((en.pos[0] - 2.0).abs() < 1e-3 && en.pos[1].abs() < 1e-4, "{:?}", en.pos);
    let z = crate::eval::qrot_pub(en.rot, [0.0, 0.0, 1.0]);
    assert!((z[0] - 1.0).abs() < 1e-4, "Ausrichtung {:?}", z);
    // GPU-Block: Kopf 17.w = Keypoints, Block hinter Controllern, Bahnen, Affectors, Kurve 125 und BindEle-Tabelle
    let blk = crate::gpu::particle_block(d);
    assert_eq!(blk[17][3], 1.0);
    let base = crate::gpu::P_HEAD + (d.ctrls.len() + d.affectors.len()) * crate::gpu::P_CTRL + d.orbits.len() * crate::gpu::P_ORBIT
        + d.curve.len() + d.bind_table.len();
    assert_eq!(blk[base], [2000.0, 0.0, 2.0, 0.0], "TimeSpan, Interp, CtrlMethods für den Ort (100, 110)");
    for t in [0.0f32, 0.3, 1.0, 1.7, 2.5] {
        let cpu = crate::peval::emitter_state(d, t);
        let (gp, gq) = path_pose_texels(&blk, base, 1, t * 1000.0);
        for j in 0..3 {
            assert!((cpu.pos[j] - gp[j]).abs() < 1e-3, "t {}: {:?} {:?}", t, cpu.pos, gp);
        }
        let dq: f32 = (0..4).map(|j| cpu.rot[j] * gq[j]).sum::<f32>().abs();
        assert!(dq > 0.9999, "t {}: {:?} {:?}", t, cpu.rot, gq);
    }
    // Kurven-Emitter 125: die CtrlMethod ohne Keypoint bleibt die Form der Kurve, der Pfad am Keypoint bewegt den Emitter
    // (hier ohne den: keine Pfad-Keypoints)
    let ok = compile(PARTICLE);
    assert!(ok.program.particles[0].path.is_empty());
}

// ---------------------------------------------------------------------------------------------------------- S3h - S3k

const PHYS: &str = "MOXTVersion: 60
DedaultScale: 1.000000
PlaySpeed: 1.000000
DefaultAlpha: 1.000000
GFXELEMENTCOUNT: 1
GFXELEMENTID: 220
Name: Steine
SrcBlend: 5
DestBlend: 6
RepeatCount: 1
RepeatDelay: 0
TexFile: 物体\\石块2.dds
ZEnable: 1
PhysDesc: Fluid
PhysParams: 1000, 0.36, 0.012, 0, 0, 0, 0, 0.09, 0.09, 0, 1, 1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 1, 0, 2, 0.25, 0.25, 0.05, 0.05, 0.05, 360, 5, 8, 20, 3, 1
ParHeight: 0.200000
ParWidth: 0.200000
ScaleMax: 1.000000
ScaleMin: 0.300000
RotMax: 360.000000
RotMin: 0.000000
ColorMax: -16229
ColorMin: -5927
IsFaceToView: 1
StartTime: 100
KEYPOINTCOUNT: 1
InterpolateMode: 0
TimeSpan: 2000
Position: 0.000000, 0.000000, 0.000000
Color: -1
Scale: 1.000000
Direction: 0.000000, 0.000000, 0.000000, 1.000000
Rad_2D: 0.000000
CtrlMethodCount: 0
";

fn middles(p: &Program, at: f32, scale: f32) -> Vec<[f32; 3]> {
    let mut out = Vec::new();
    crate::draw::own_ribbon_quads(&p.ribbons[0], at, p.global_loop, scale, &AXES, 1.0, None, &mut Quad::default(), &mut |q: &Quad| {
        assert!(q.pos.iter().take(4).all(|v| v.iter().all(|x| x.is_finite())));
        let mut m = [0.0f32; 3];
        for k in 0..4 {
            for a in 0..3 {
                m[a] += q.pos[k][a] * 0.25;
            }
        }
        out.push(m);
    });
    out
}

#[test]
fn physik_partikel() {
    let c = compile(PHYS);
    assert!(c.problems.is_empty(), "{:?}", c.problems);
    let p = &c.program;
    assert!(p.ribbons.len() == 1 && p.ribbons[0].rflags & RB_PHYS != 0);
    assert_eq!(&pack::read_single(&pack::single(p)).expect("lesbar"), p);
    assert_eq!(crate::draw::ribbon_cap(p, &p.ribbons[0]), 8);
    assert!(middles(p, 50.0, 1.0).is_empty() && middles(p, 2200.0, 1.0).is_empty(), "nur zwischen Start und Ende");
    // 20 / s ab StartTime 100: nach 0,25 s (15 Schritte) fünf, nach 0,5 s alle 8 (Emitter_Max), sie bleiben bis zum Ende
    assert_eq!(middles(p, 100.0 + 250.0, 1.0).len(), 5);
    assert_eq!(middles(p, 100.0 + 500.0, 1.0).len(), 8);
    let late = middles(p, 2050.0, 1.0);
    assert_eq!(late.len(), 8);
    assert!(late.iter().all(|m| m[1] >= 0.0119), "über dem Boden: {:?}", late);
    assert!(late.iter().filter(|m| m[1] < 0.2).count() >= 4, "die meisten liegen: {:?}", late);
    // Maßstab 2: dieselben m in der Welt, also halbe Wege im Raum der GFX (Start in der Pose 1 m über dem Ursprung)
    let (a, b) = (middles(p, 700.0, 1.0), middles(p, 700.0, 2.0));
    for (x, y) in a.iter().zip(b.iter()) {
        for k in 0..3 {
            assert!((x[k] - y[k] * 2.0).abs() < 0.0001, "{:?} {:?}", x, y);
        }
    }
    assert!(compile(&PHYS.replace("PhysParams", "Phys")).problems.iter().any(|x| x.contains("PhysParams")));
}

#[test]
fn blitz_schweif() {
    let src = PHYS.replace("GFXELEMENTID: 220", "GFXELEMENTID: 180").replace("StartTime: 100", "Bind: 1\nSegLife: 400\nAmp: 0.05\nAmp: 0.08\nPos: 0, 0, 0\nPos: 0, 1, 0\nStartTime: 0")
        .replace("CtrlMethodCount: 0", "CtrlMethodCount: 1\nCtrlType: 100\nStartTime: 0\nEndTime: -1\nDir: 0, 0, 1\nVel: 2\nAcc: 0");
    let c = compile(&src);
    assert!(c.problems.is_empty(), "{:?}", c.problems);
    let p = &c.program;
    assert!(p.ribbons[0].rflags & RB_LTN != 0 && p.ribbons[0].extra[..2] == [0.05, 0.08]);
    assert_eq!(&pack::read_single(&pack::single(p)).expect("lesbar"), p);
    let cap = crate::draw::ribbon_cap(p, &p.ribbons[0]);
    let m = middles(p, 1000.0, 1.0);
    assert!(m.len() > 5 && m.len() <= cap, "{} {}", m.len(), cap);
    // Bewegung 2 m/s entlang Z: der Schweif reicht vom Kopf (2 m) höchstens SegLife zurück, quer nur im Ausschlag je Schritt
    assert!((m[0][2] - 2.0).abs() < 0.2 && m.iter().all(|v| v[2] > 1.0 && v[2] < 2.1), "{:?}", m);
    assert_eq!(m, middles(p, 1000.0, 1.0), "gleiches Bild zur gleichen Zeit");
}

#[test]
fn flaechen_emitter() {
    let base = PARTICLE.replace("GFXELEMENTID: 123", "GFXELEMENTID: 122");
    assert!(compile(&base).problems.iter().any(|x| x.contains("Referenzmodell")), "{:?}", compile(&base).problems);
    let src = base.replace("IsBind: 1\n", "IsBind: 1\nRefModel: A\\B.mox\nRefPoint: 1, 2, 3, 0, 1, 0\nRefPoint: 4, 5, 6, 0, 1, 0\nUseNormal: 0\n");
    let c = compile(&src);
    assert!(c.problems.is_empty(), "{:?}", c.problems);
    let p = &c.program;
    assert_eq!(p.particles[0].kind, 122);
    assert_eq!(p.particles[0].curve.len(), 4);
    assert_eq!(p.particles[0].curve[2][..3], [4.0, 5.0, 6.0]);
    assert_eq!(&pack::read_single(&pack::single(p)).expect("lesbar"), p);
}

#[test]
fn ecmodel_230() {
    let src = "MOXTVersion: 60
DedaultScale: 1.000000
GFXELEMENTCOUNT: 1
GFXELEMENTID: 230
Name: Fackel
ECMPath: Models\\A\\火把.ecm
ECMActName: 站立
StartTime: 0
KEYPOINTCOUNT: 1
InterpolateMode: 0
TimeSpan: -1
Position: 0, 1, 0
Color: -1
Scale: 2.000000
Direction: 0, 0, 0, 1
Rad_2D: 0.000000
CtrlMethodCount: 0
";
    let c = compile(src);
    assert!(c.problems.is_empty(), "{:?}", c.problems);
    let m = &c.program.models[0];
    assert!(m.mo(MO_ECM) && m.mo(MO_WRITE_Z) && !m.mo(MO_FACING) && m.path == "Models\\A\\火把.ecm" && m.act == "站立");
    assert_eq!(pack::read_single(&pack::single(&c.program)).expect("lesbar"), c.program);
    let f = compile(&src.replace("GFXELEMENTID: 230", "GFXELEMENTID: 160").replace("ECMPath", "FacingDir: 1\nModelPath").replace("ECMActName: 站立", "ModelActName: "));
    assert!(f.problems.is_empty() && f.program.models[0].mo(MO_FACING), "{:?}", f.problems);
}

// Kopien an Partikeln (G5, copies.rs): größte Abweichung der Tabelle eines Decals von der Rechnung selbst (Farbe, Ort, Breite),
// wann, und ob sein Rauschen je Probe steht (dann nur an den Proben verglichen)
fn table_error(d: &Decal, f: &crate::copies::Flat, need: f32) -> (f32, f32, bool) {
    let (n, stride) = (f.data[0][1] as usize, f.data[0][2] as usize);
    let hold = f.data[0][3] as u32 & crate::copies::CF_HOLD != 0;
    let end = crate::copies::span_of(d.start, d.total, d.flags, need);
    let times: Vec<f32> = if hold { (0..n).map(|i| f.data[crate::copies::HEAD + i * stride + 3][0]).collect() } else {
        (0..(end / 5.0) as usize).map(|i| i as f32 * 5.0).collect()
    };
    let mut worst = (0.0f32, 0.0f32);
    for t in times {
        let st = eval::decal_state(d, t);
        let v = crate::copies::sample(&f.data, t);
        let mut x = (0..4).map(|k| (st.color[k] - v[2][k]).abs()).fold(0.0, f32::max);
        x = (0..3).map(|k| (st.target[k] + st.offset[k] + d.shift[k] - v[0][k]).abs()).fold(x, f32::max);
        if d.has(EL_HAS_W) {
            x = x.max((d.width * 2.0 * d.kp0_scale * st.scale[0] - v[3][1]).abs() / (d.width * d.kp0_scale).abs().max(0.05));
        }
        if x > worst.0 {
            worst = (x, t);
        }
    }
    (worst.0, worst.1, hold)
}

#[test]
fn kopien_tabellen() {
    use crate::copies;
    let p = compile(SAMPLE).program;
    let f = copies::decal_block(&p.decals[0], 5000.0).unwrap();
    assert!(f.data[0][1] > 2.0 && f.data[0][1] < 60.0, "{} Proben", f.data[0][1]);
    assert_eq!(f.quads, 1);
    let e = table_error(&p.decals[0], &f, 5000.0);
    assert!(e.0 < 0.02, "{:?}", e);
    // ohne Verlauf: eine Probe; ohne Ende (Ende = Beginn): der Verlauf geht trotzdem weiter
    assert_eq!(copies::decal_block(&p.decals[1], 5000.0).unwrap().data[0][1], 1.0);
    let ctrl = |t: &str| {
        let cut = SAMPLE.rfind("CtrlMethodCount: 0").unwrap();
        compile(&format!("{}CtrlMethodCount: 1\n{}", &SAMPLE[..cut], t)).program.decals[1].clone()
    };
    let d = ctrl("CtrlType: 105\nStartTime: 1.000000\nEndTime: -1.000000\nColorDelta: 0, 0, 0, -100\n");
    let f = copies::decal_block(&d, 5000.0).unwrap();
    assert!(d.has(EL_ENDLESS) && f.data[0][1] > 2.0);
    assert!((copies::sample(&f.data, 2000.0)[2][3] - (1.0 - 100.0 / 255.0)).abs() < 0.01, "{:?}", copies::sample(&f.data, 2000.0)[2]);
    // Rauschen mit 1 ms Welle: jede Probe ein eigener Wert, nicht gemischt
    let d = ctrl("CtrlType: 109\nStartTime: 0.000000\nEndTime: -1.000000\nBufLen: 256\nAmplitude: 0.500000\nWaveLen: 1\nPersistence: 0.500000\nOctaveNum: 1\n");
    let f = copies::decal_block(&d, 1000.0).unwrap();
    let e = table_error(&d, &f, 1000.0);
    assert!(e.2 && e.0 < 0.001 && f.data[0][1] > 200.0, "{:?} {} Proben", e, f.data[0][1]);
    // Rahmen einer Kopie: Tönung in einem Wert
    let fr = copies::frame(&godot::prelude::Transform3D::IDENTITY, 12.0, 0.5, [1.0, 0.5, 0.0], true);
    assert_eq!(fr[3], [12.0, 0.5, 255.0 * 65536.0 + 128.0 * 256.0, 1.0]);
}

// Bestand der Kopien an Partikeln (DummyEle) über Pakete (nur mit FWGX_DUMP = Ordner mit .fwgx): welche Element-Arten in den
// Kopien stecken, wie viele Kopien und wie viele Flächen je Kopie
#[test]
fn kopien_bestand() {
    let Ok(dir) = std::env::var("FWGX_DUMP") else {
        return;
    };
    let packs: Vec<pack::Pack> = std::fs::read_dir(&dir).unwrap().filter_map(|e| {
        let p = e.unwrap().path();
        p.extension().is_some_and(|x| x == "fwgx").then(|| pack::Pack::open(std::fs::read(&p).unwrap()).unwrap())
    }).collect();
    let find = |path: &str| packs.iter().find_map(|k| k.program_of(path).ok());
    let mut by: std::collections::BTreeMap<String, (usize, usize, usize, String)> = Default::default();
    let (mut gfx, mut emitters, mut missing) = (0, 0, 0);
    let mut extra: std::collections::BTreeMap<&str, usize> = Default::default();
    for k in &packs {
        for i in 0..k.count() {
            let p = k.program(i).unwrap();
            let mut any = false;
            for q in p.particles.iter().filter(|q| q.pa(PA_DUMMY) && q.dummy >= 0) {
                any = true;
                emitters += 1;
                let c = &p.containers[q.dummy as usize];
                let Some(s) = find(&c.path) else {
                    missing += 1;
                    continue;
                };
                let mut kinds: Vec<&str> = Vec::new();
                for (n, name) in [(s.decals.len(), "Decal"), (s.particles.iter().filter(|q| !q.pa(PA_DUMMY)).count(), "Partikel"),
                    (s.rings.len(), "Ring"), (s.ribbons.len(), "Band"), (s.grids.len(), "Gitter"), (s.lightnings.len(), "Blitz"),
                    (s.models.len(), "Modell"), (s.containers.iter().filter(|c| c.cflags & CO_DUMMY == 0).count(), "Container"),
                    (s.particles.iter().filter(|q| q.pa(PA_DUMMY)).count(), "Kopien"), (s.lights.len(), "Licht"), (s.sounds.len(), "Klang")] {
                    if n > 0 {
                        kinds.push(name);
                    }
                }
                let quads = s.decals.len() + s.grids.iter().map(crate::grid::max_quads).sum::<usize>()
                    + s.rings.iter().map(crate::ring::max_quads).sum::<usize>();
                let e = by.entry(kinds.join("+")).or_default();
                e.0 += 1;
                e.1 += q.pool as usize;
                e.2 += quads * q.pool as usize;
                if e.3.is_empty() {
                    e.3 = k.path(i);
                }
                for (on, name) in [(c.cflags & CO_ELEMENT != 0, "Element-Kopie"), (c.cflags & CO_GSCALE != 0, "GScale"),
                    (s.head_flags & HEAD_NO_DIR != 0, "NoChangeDir"), (s.head_flags & HEAD_FACE != 0, "FaceToViewer"),
                    (s.head_flags & HEAD_FADE != 0, "FadeByDist"), (q.pa(PA_BIND_ELE), "BindEle am Emitter"),
                    (q.pa(PA_FACING), "Facing"), (q.pa(PA_BIND), "gebunden"),
                    (s.decals.iter().any(|d| d.bind.is_some()) || s.grids.iter().any(|d| d.bind.is_some()), "BindEle in der Kopie"),
                    (s.decals.iter().any(|d| d.has(EL_ROT_FROM_VIEW)), "Decal RotFromView"),
                    (s.grids.iter().any(|g| g.gflags & (GR_ROT_FROM_VIEW | GR_SCREEN) != 0), "Gitter RotFromView / 211"),
                    (!s.shaders.is_empty(), "Pixel-Shader")] {
                    if on {
                        *extra.entry(name).or_default() += 1;
                    }
                }
            }
            gfx += any as usize;
        }
    }
    println!("KOPIEN: {} GFX, {} Emitter, {} ohne Unter-GFX", gfx, emitters, missing);
    // Tabellen der Kopien (copies.rs): je Unter-GFX einmal, mit der längsten Lebensdauer ihrer Partikel
    let mut need: std::collections::BTreeMap<String, f32> = Default::default();
    for k in &packs {
        for i in 0..k.count() {
            let p = k.program(i).unwrap();
            for q in p.particles.iter().filter(|q| q.pa(PA_DUMMY) && q.dummy >= 0) {
                let c = &p.containers[q.dummy as usize];
                if let Some(s) = find(&c.path) {
                    let e = need.entry(c.path.to_lowercase()).or_default();
                    *e = e.max(q.ttl * 1000.0 * c.play_speed * s.play_speed);
                }
            }
        }
    }
    let mut reasons: std::collections::BTreeMap<&str, (usize, String)> = Default::default();
    let (mut flat, mut texels, mut samples, mut most) = (0usize, 0usize, 0usize, (0usize, String::new()));
    // Verlauf der Tabelle gegen die Rechnung selbst: größte Abweichung von Farbe (und Größe / Ort der Decals)
    let mut wrong: std::collections::BTreeMap<String, (usize, f32, String)> = Default::default();
    let mut holds = 0;
    for (path, ms) in &need {
        let s = find(path).unwrap();
        for (e, d) in s.decals.iter().enumerate() {
            let Ok(f) = crate::copies::decal_block(d, *ms) else { continue };
            let (x, at, hold) = table_error(d, &f, *ms);
            holds += hold as i32;
            if x > 0.05 {
                let tys = d.ctrls.iter().map(|c| c.ty.to_string()).collect::<Vec<_>>().join("+");
                let w = wrong.entry(tys).or_default();
                w.0 += 1;
                if x > w.1 {
                    w.1 = x;
                    w.2 = format!("{} Decal {} bei {} ms, {} Proben", path, e, at, f.data[0][1]);
                }
            }
        }
    }
    println!("KOPIEN falsch: {:#?}; {} mit Rauschen je Probe", wrong, holds);
    let t0 = std::time::Instant::now();
    for (path, ms) in &need {
        let s = find(path).unwrap();
        for r in s.decals.iter().map(|d| crate::copies::decal_block(d, *ms)).chain(s.grids.iter().map(|g| crate::copies::grid_block(g, 0, *ms)))
            .chain(s.rings.iter().map(|r| crate::copies::ring_block(r, *ms))) {
            match r {
                Ok(f) => {
                    flat += 1;
                    texels += f.data.len();
                    let n = f.data[0][1] as usize;
                    samples += n;
                    assert!(f.reach.is_finite() && f.data.iter().all(|t| t.iter().all(|v| v.is_finite())), "{}", path);
                    if n > most.0 {
                        most = (n, path.clone());
                    }
                }
                Err(e) => {
                    let x = reasons.entry(e).or_default();
                    x.0 += 1;
                    x.1 = path.clone();
                }
            }
        }
    }
    println!("KOPIEN Tabellen: {} Unter-GFX, {} Elemente, {} Proben, {} KB, meiste {:?}, gerechnet in {:?}; nicht möglich: {:?}", need.len(), flat,
        samples, texels * 16 / 1024, most, t0.elapsed(), reasons);
    let mut v: Vec<_> = by.into_iter().collect();
    v.sort_by_key(|e| std::cmp::Reverse(e.1.0));
    for (k, e) in v {
        println!("KOPIEN {:5} Emitter {:7} Kopien {:8} Flächen  {:<34} {}", e.0, e.1, e.2, k, e.3);
    }
    println!("KOPIEN {:?}", extra);
}

// Bestand der Modell-Elemente 160 / 230 über Pakete (nur mit FWGX_DUMP = Ordner mit .fwgx)
#[test]
fn modelle_bestand() {
    let Ok(dir) = std::env::var("FWGX_DUMP") else {
        return;
    };
    let packs: Vec<pack::Pack> = std::fs::read_dir(&dir).unwrap().filter_map(|e| {
        let p = e.unwrap().path();
        p.extension().is_some_and(|x| x == "fwgx").then(|| pack::Pack::open(std::fs::read(&p).unwrap()).unwrap())
    }).collect();
    if packs.is_empty() {
        return;
    }
    let mut count: std::collections::BTreeMap<String, usize> = Default::default();
    let mut files: std::collections::BTreeMap<String, (usize, std::collections::BTreeSet<String>)> = Default::default();
    let mut gfx = 0;
    for k in &packs {
        for i in 0..k.count() {
            let p = k.program(i).unwrap();
            gfx += !p.models.is_empty() as usize;
            for (j, m) in p.models.iter().enumerate() {
                let mut hit = |s: String| *count.entry(s).or_default() += 1;
                let art = if m.mo(MO_ECM) { "230" } else { "160" };
                hit(format!("{art} gesamt"));
                if m.mo(MO_ECM) {
                    println!("MODELL ECM {} | {} | {}", k.path(i), m.path, m.act);
                    continue;
                }
                hit(format!("160 {}", if m.act.is_empty() { "ohne Aktion" } else { "mit Aktion" }));
                hit(format!("160 loops {}", m.loops.max(-1).min(2)));
                let sh = p.shaders.iter().any(|s| s.list == BL_MODEL && s.index as usize == j);
                for (on, name) in [(m.mo(MO_FACING), "FacingDir"), (m.bind.is_some(), "BindEle"), (sh, "Pixel-Shader"), (m.has(EL_WARP), "Warp"),
                    (m.has(EL_NO_ZTEST), "ohne Tiefentest"), (m.has(EL_SRC_ONE), "SrcBlend ONE"), (m.keypoints.is_empty(), "ohne Keypoint")] {
                    if on {
                        hit(format!("160 {name}"));
                    }
                }
                hit(format!("160 Art: {}{}{}{}", if m.has(EL_BLEND_ADD) { "additiv" } else { "gemischt" }, if m.mo(MO_WRITE_Z) { " WriteZ" } else { "" },
                    if m.mo(MO_FADE) { " blendet" } else { "" }, if m.mo(MO_ALPHA_CMP) { " AlphaCmp" } else { "" }));
                if let Some(x) = p.shaders.iter().find(|s| s.list == BL_MODEL && s.index as usize == j) {
                    hit(format!("160 sdr {}{}", x.sdr.replace('\\', "/").to_lowercase(), if x.tex.is_empty() { "" } else { " +tex" }));
                }
                let opaque = !m.has(EL_BLEND_ADD) && m.mo(MO_WRITE_Z) && !m.mo(MO_FADE);
                if (0..60).any(|q| crate::kpeval::evaluate(&m.keypoints, q as f64 * 50.0).scale < 0.0) {
                    hit(format!("160 Scale negativ{}", if opaque { " undurchsichtig" } else { "" }));
                }
                let e = files.entry(m.path.replace('\\', "/").to_lowercase()).or_default();
                e.0 += 1;
                e.1.insert(m.act.clone());
            }
        }
    }
    println!("MODELL {} GFX mit Modellen, {} verschiedene Modelle", gfx, files.len());
    for (k, n) in count {
        println!("MODELL {n:6} {k}");
    }
    for (k, e) in files {
        println!("MODELLDATEI\t{}\t{}\t{}", k, e.0, e.1.into_iter().collect::<Vec<_>>().join("|"));
    }
}

// G5: Zeile der Aktion eines Modells (gfx_model_160.gd _apply_action) und c0 - c4 der Pixel-Shader (gfx_parser.gd ps_consts_at)
#[test]
fn modell_aktion_und_konstanten() {
    use crate::gfxmodel::{action_row, eps_at};
    let near = |a: f32, b: f32| assert!((a - b).abs() < 0.001, "{a} statt {b}");
    let times = [0.0, 0.5, 1.5, 1.9999]; // ungleiche Abstände: Zeile 1,25 = 0,75 s
    near(action_row(750.0, 2.0, &times, -1), 1.25);
    near(action_row(2750.0, 2.0, &times, -1), 1.25); // endlos: von vorn
    near(action_row(2750.0, 2.0, &times, 2), 1.25);
    near(action_row(4000.0, 2.0, &times, 2), 3.0); // nach 2 Durchläufen das letzte Bild
    near(action_row(9000.0, 2.0, &times, 0), 3.0); // 0 zählt wie 1
    near(action_row(1999.99, 2.0, &times, -1), 3.0);
    near(action_row(9000.0, 1.0, &[0.0], 1), 0.0); // ruhende Aktion: eine Zeile
    let tr = |index, loops, targets: &[(i32, f32)]| PsTrack { index, value: [1.0; 4], loops, targets: targets.iter().map(|t| (t.0, [t.1; 4])).collect() };
    let e = eps_at(&[tr(0, -1, &[(100, 3.0), (100, 1.0)]), tr(1, 1, &[(100, 3.0)]), tr(2, 0, &[]), tr(3, -1, &[(-100, 5.0), (100, 9.0)]),
        tr(4, 1, &[(0, 10.0)]), tr(7, 1, &[])], 250.0);
    near(e[0][0], 2.0); // 50 ms im zweiten Durchlauf: halb zwischen 1 und 3
    near(e[1][0], 3.0); // fertig: letztes Ziel
    near(e[2][0], 1.0);
    near(e[3][0], 1.0); // negatives Intervall hält den Wert davor
    near(e[4][0], 3.5); // Intervall 0: 10 je Sekunde
}

// GFX-Player (K2, elmap.rs): Element der Datei -> Teile im Kompilat, samt Dummys (Container, Band)
#[test]
fn element_zuordnung() {
    use crate::elmap::{self, element_map};
    let el = |id: i32, name: &str, more: &str| format!("GFXELEMENTID: {id}\nName: {name}\n{more}StartTime: 0\nKEYPOINTCOUNT: 1\n\
        InterpolateMode: 0\nTimeSpan: -1\nPosition: 0, 0, 0\nColor: -1\nScale: 1\nDirection: 0, 0, 0, 1\nRad_2D: 0\nCtrlMethodCount: 0\n");
    let decal = "SrcBlend: 5\nDestBlend: 2\nRepeatCount: 1\nRepeatDelay: 0\nTexFile: x.dds\nWidth: 1\nHeight: 1\n";
    let part = "Quota: 5\nParticleWidth: 1\nParticleHeight: 1\nEmissionRate: 5\nTTL: 1\nAffectorCount: 0\n";
    let src = format!("MOXTVersion: 101\nPlaySpeed: 1\nDefaultAlpha: 1\nDedaultScale: 1\nGFXELEMENTCOUNT: 7\n{}{}{}{}{}{}{}",
        el(123, "a", &format!("TexFile: x.dds\nDummyEle: d\n{part}")), el(100, "b", decal),
        el(200, "d", "GfxPath: sub.gfx\nIsDummy: 1\n"), el(200, "e", "GfxPath: sub2.gfx\n"), el(100, "c", decal),
        el(110, "t", "TexFile: x.dds\nIsDummy: 1\nSegLife: 500\nOrgPos1: 0, 1, 0\nOrgPos2: 0, -1, 0\n"),
        el(123, "g", &format!("TexFile: x.dds\nDummyEle: t\n{part}")));
    let g = text::parse(&src);
    let m = element_map(&g);
    let p = compile(&src).program;
    assert_eq!((p.decals.len(), p.particles.len(), p.containers.len(), p.ribbons.len()), (2, 2, 2, 1));
    assert_eq!(m[0], vec![(elmap::PARTICLE, 0)]);
    assert_eq!(m[1], vec![(elmap::DECAL, 0)]);
    assert_eq!(m[2], vec![(elmap::CONTAINER, 0)]);
    assert_eq!(m[3], vec![(elmap::CONTAINER, 1)]);
    assert_eq!(m[4], vec![(elmap::DECAL, 1)]);
    assert_eq!(m[5], vec![(elmap::RIBBON, 0)]);
    assert_eq!(m[6], vec![(elmap::PARTICLE, 1), (elmap::RIBBON, 0)]);
}

// ... und über alle GFX (FWGX_DUMP): jedes Teil gehört zu einem Element, die Element-Art passt dazu
#[test]
fn element_zuordnung_alle() {
    use crate::elmap::{self, element_map};
    let Ok(dir) = std::env::var("FWGX_DUMP") else {
        return;
    };
    let (mut n, mut leer, mut teile) = (0, 0, 0);
    let mut stack = vec![std::path::PathBuf::from(&dir)];
    while let Some(d) = stack.pop() {
        for e in std::fs::read_dir(&d).unwrap() {
            let f = e.unwrap().path();
            if f.is_dir() {
                stack.push(f);
                continue;
            }
            if !f.extension().map(|x| x.eq_ignore_ascii_case("gfx")).unwrap_or(false) {
                continue;
            }
            let g = text::parse(&std::fs::read_to_string(&f).unwrap_or_default());
            let p = crate::compile::compile_parsed(&g).program;
            let m = element_map(&g);
            let want = [p.decals.len(), p.particles.len(), p.rings.len(), p.ribbons.len(), p.grids.len(), p.lights.len(),
                p.containers.iter().filter(|c| c.cflags & CO_ELEMENT == 0).count(), p.lightnings.len(), p.models.len(), p.sounds.len()];
            let mut got = vec![std::collections::BTreeSet::new(); elmap::KINDS];
            for (e, parts) in g.elements.iter().zip(m.iter()) {
                leer += parts.is_empty() as usize;
                for (kind, j) in parts {
                    teile += 1;
                    got[*kind].insert(*j);
                    let fits: &[i32] = match *kind {
                        elmap::DECAL => &[100, 101, 102],
                        elmap::PARTICLE => &[120, 121, 122, 123, 124, 125],
                        elmap::RING => &[140, 190],
                        elmap::RIBBON => &[110, 180, 220, 120, 121, 122, 123, 124, 125],
                        elmap::GRID => &[210, 211],
                        elmap::LIGHT => &[130],
                        elmap::CONTAINER => &[200, 140, 160, 190],
                        elmap::LIGHTNING => &[150, 152],
                        elmap::MODEL => &[160, 230],
                        _ => &[170],
                    };
                    assert!(fits.contains(&e.id), "{}: Art {} an Element {}", f.display(), kind, e.id);
                }
            }
            for k in 0..elmap::KINDS {
                let have = if k == elmap::CONTAINER { got[k].iter().filter(|j| p.containers[**j].cflags & CO_ELEMENT == 0).count() } else { got[k].len() };
                assert_eq!(have, want[k], "{}: Art {}", f.display(), k);
            }
            n += 1;
        }
    }
    println!("Zuordnung: {n} GFX, {teile} Teile, {leer} Elemente ohne Teil");
}
