// Element der Datei -> seine Teile im Kompilat (GFX-Player, K2): welche Decals, Partikel, Ringe ... zu welcher GFXELEMENTID
// gehören, damit die Vorschau ein Element ausblenden kann (FwGfxManager.set_hidden). Der Übersetzer selbst merkt sich das nicht
// (sein Text steckt in der Prüfsumme der Pakete): hier läuft er noch einmal über eine Kopie, in der StartTime jedes Elements
// seine Nummer trägt - an jedem Teil steht sie danach in start. Ausnahmen sind Dummys (DummyEle: Element an den Partikeln eines
// anderen): der Dummy-Container hat keine Zeiten und wird über seinen Partikel gefunden, ein Dummy-Band hängt am Ziel UND an
// seinem Partikel-Element (ist eines von beiden ausgeblendet, fehlt es).

use crate::compile;
use crate::program::{CO_DUMMY, RB_DUMMY};
use crate::text::GfxText;

pub const DECAL: usize = 0;
pub const PARTICLE: usize = 1;
pub const RING: usize = 2;
pub const RIBBON: usize = 3;
pub const GRID: usize = 4;
pub const LIGHT: usize = 5;
pub const CONTAINER: usize = 6;
pub const LIGHTNING: usize = 7;
pub const MODEL: usize = 8;
pub const SOUND: usize = 9;
pub const KINDS: usize = 10;

/// Je Element der Datei seine Teile (Art, Platz in deren Liste); leer = zeichnet nichts
pub fn element_map(gfx: &GfxText) -> Vec<Vec<(usize, usize)>> {
    let n = gfx.elements.len();
    let mut out: Vec<Vec<(usize, usize)>> = vec![Vec::new(); n];
    let mut marked = gfx.clone();
    for (i, e) in marked.elements.iter_mut().enumerate() {
        e.data.set("StartTime", &format!("{}", i + 1));
    }
    let p = compile::compile_parsed(&marked).program;
    let at = |start: f32| -> Option<usize> {
        let i = start.round() as i64 - 1;
        if i >= 0 && (i as usize) < n { Some(i as usize) } else { None }
    };
    let starts: [(usize, Vec<f32>); 9] = [
        (DECAL, p.decals.iter().map(|d| d.start).collect()),
        (PARTICLE, p.particles.iter().map(|d| d.start).collect()),
        (RING, p.rings.iter().map(|d| d.start).collect()),
        (RIBBON, p.ribbons.iter().map(|d| d.start).collect()),
        (GRID, p.grids.iter().map(|d| d.start).collect()),
        (LIGHT, p.lights.iter().map(|d| d.start).collect()),
        (LIGHTNING, p.lightnings.iter().map(|d| d.start).collect()),
        (MODEL, p.models.iter().map(|d| d.start).collect()),
        (SOUND, p.sounds.iter().map(|d| d.start).collect()),
    ];
    for (kind, list) in &starts {
        for (j, s) in list.iter().enumerate() {
            if let Some(i) = at(*s) {
                out[i].push((*kind, j));
            }
        }
    }
    for (j, r) in p.ribbons.iter().enumerate().filter(|(_, r)| r.rflags & RB_DUMMY != 0) {
        if let Some(i) = p.particles.get(r.emitter as usize).and_then(|q| at(q.start)) {
            out[i].push((RIBBON, j));
        }
    }
    for (c, co) in p.containers.iter().enumerate() {
        let owner = if co.cflags & CO_DUMMY == 0 {
            at(co.start)
        } else {
            p.particles.iter().find(|q| q.dummy == c as i32).and_then(|q| at(q.start)).and_then(|i| target(gfx, i))
        };
        if let Some(i) = owner {
            out[i].push((CONTAINER, c));
        }
    }
    out
}

// Element, auf das DummyEle des Elements i zeigt (wie compile.rs dummy_of: das letzte dieses Namens)
fn target(gfx: &GfxText, i: usize) -> Option<usize> {
    let name = gfx.elements[i].data.get("DummyEle")?.trim();
    gfx.elements.iter().rposition(|x| x.data.get("Name").map(|m| m.trim() == name).unwrap_or(false))
}
