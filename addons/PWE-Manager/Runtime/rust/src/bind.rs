// BindEle (Performance-Fahrplan 4, S3b) wie das Original (A3DGFXElement::GetCurKeyPoint / TickAnimation): ein gebundenes
// Element nimmt Ort und Richtung vom aktuellen Keypoint seines Ziels - dessen Keypoints samt CtrlMethods zur GFX-Zeit, über
// kpeval.rs - und behält Farbe, Scale und Rad_2D. Solange das Ziel (oder ein Glied einer Kette) nicht aktiv ist, ist das
// gebundene Element aus. Der Knoten-Weg im Editor kennt das nicht (Partikel und Bänder ungebunden, Decals nur halb).
// Zustandslose Elemente rechnen mit der Zeit:
//   Decals, Ringe, Gitter, Lichter, Container  Lage des Ziels jetzt, aus = nicht gezeichnet
//   Bänder 110                                 je Querschnitt die Lage des Ziels zu seiner Geburt (A3DTrail::InnerTick:
//                                              eigene Lage * Lage des Ziels), außerhalb des Ziels an dessen Rand festgehalten
//                                              (Querschnitte fallen dort zusammen = kein neues Stück)
//   Partikel                                   Emitter jetzt an der Lage des Ziels (IsBind 1); ausgestoßen wird nur, solange
//                                              das Ziel aktiv ist (particle_gate: Emissions-Uhr ab Beginn des Ziels, nach
//                                              seinem Ende keine neuen Partikel, die alten laufen aus). IsBind 0: jeder
//                                              Partikel startet an der Lage des Ziels zu seiner Emission (emit_pose; die
//                                              Grafikkarte liest sie aus einer Tabelle, emit_table)

use crate::kpeval;
use crate::program::*;

#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Pose {
    pub pos: [f32; 3],
    pub rot: [f32; 4],
}

// Element-Zeit des Ziels zur GFX-Zeit active (ms) und ob es aktiv ist
fn window(t: &BindTrack, active: f64, global_loop: f64) -> (f64, bool) {
    let (start, total) = (t.start as f64, t.total as f64);
    let cur = kpeval::element_time(active, global_loop, start, total, t.repeat as f64, t.delay as f64);
    (cur, t.flags & EL_ENDLESS != 0 || (cur >= start && cur <= total))
}

// Lage des Ziels zur GFX-Zeit active (ms); None = ein Glied der Kette ist nicht aktiv. hold: statt None am Rand des Fensters
// festhalten (vor dem Beginn die Lage am Beginn, nach dem Ende die am Ende)
pub fn pose(t: &BindTrack, active: f64, global_loop: f64, hold: bool) -> Option<Pose> {
    let (cur, on) = window(t, active, global_loop);
    if !on && !hold {
        return None;
    }
    if let Some(n) = &t.next {
        return pose(n, active, global_loop, hold);
    }
    if t.keypoints.is_empty() {
        return Some(Pose { pos: [0.0; 3], rot: [0.0, 0.0, 0.0, 1.0] });
    }
    let (start, total) = (t.start as f64, t.total as f64);
    let span = if on {
        cur - start
    } else if cur < start {
        0.0
    } else {
        total - start
    };
    let st = kpeval::evaluate(&t.keypoints, span.max(0.0));
    Some(Pose { pos: st.pos.map(|v| v as f32), rot: st.dir.map(|v| v as f32) })
}

// Läuft das Ziel nur einmal (keine Wiederholung, kein endloser Keypoint mit Wiederholung)? Nur dann rechnet particle_gate
// die Emissions-Uhr; bei wiederholten Zielen zählt nur, ob es jetzt aktiv ist.
fn once(t: &BindTrack) -> bool {
    t.repeat >= 0.0 && t.repeat <= 1.0
}

// Partikel mit BindEle zur GFX-Zeit active: (Emitter-Lage, Zeit der Emissions-Uhr in s, wie lange ausgestoßen wurde in s);
// None = nichts zu zeigen (das Ziel hat noch nicht begonnen bzw. war nie zugleich mit dem Element aktiv).
// t_now = Zeit seit StartTime des Partikel-Elements (s). Die Uhr der Partikel (Alter = Uhr - Emissionszeit) läuft erst ab
// dem Beginn des Ziels; nach seinem Ende kommen keine neuen Partikel dazu (Original: TickAnimation false -> kein
// TriggerEmitter), die Lage bleibt die am Ende des Ziels.
pub fn particle_gate(t: &BindTrack, active: f64, global_loop: f64, t_now: f32) -> Option<(Pose, f32, f32)> {
    let (cur, on) = window(t, active, global_loop);
    let p = pose(t, active, global_loop, true)?;
    if !once(t) {
        // wiederholtes Ziel: nur jetzt aktiv oder nicht
        return if on { Some((p, t_now, t_now)) } else { None };
    }
    let since = ((cur - t.start as f64) * 0.001) as f32; // Zeit seit Beginn des Ziels (s), < 0 davor
    if since < 0.0 {
        return None;
    }
    let len = if t.flags & EL_ENDLESS != 0 { f32::INFINITY } else { ((t.total - t.start) * 0.001).max(0.0) };
    let shift = (t_now - since).max(0.0); // so viel später als das Element hat das Ziel begonnen
    let overlap = t_now.min(since) - (since - len).max(0.0); // beide zugleich aktiv bisher
    if overlap <= 0.0 {
        return None;
    }
    Some((p, t_now - shift, overlap))
}

// Keypoint-Zustand eines gebundenen Elements (Ringe, Gitter, Lichter, Container): Ort und Richtung vom Ziel; false = das Ziel
// ist nicht aktiv (das Element ist aus). Ohne BindEle unverändert true.
pub fn apply(t: Option<&BindTrack>, st: &mut kpeval::KpState, active: f64, global_loop: f64) -> bool {
    let Some(t) = t else {
        return true;
    };
    match pose(t, active, global_loop, false) {
        Some(p) => {
            st.pos = p.pos.map(|v| v as f64);
            st.dir = p.rot.map(|v| v as f64);
            true
        }
        None => false,
    }
}

// IsBind 0 (ungebundene Partikel): GFX-Zeit (ms) der Emission t_emit (s auf der Uhr der Partikel, particle_gate) - bei einem
// einmal laufenden Ziel, das nach dem Element beginnt, läuft die Uhr erst ab dem Beginn des Ziels
pub fn emit_gfx_ms(t: &BindTrack, p_start: f32, t_emit: f32) -> f64 {
    let shift = if once(t) { (t.start - p_start).max(0.0) } else { 0.0 };
    p_start as f64 + shift as f64 + t_emit as f64 * 1000.0
}

// Lage des Ziels zur Emission eines ungebundenen Partikels (außerhalb seines Fensters am Rand festgehalten)
pub fn emit_pose(t: &BindTrack, p_start: f32, t_emit: f32) -> Pose {
    pose(t, emit_gfx_ms(t, p_start, t_emit), NO_LOOP_MS as f64, true)
        .unwrap_or(Pose { pos: [0.0; 3], rot: [0.0, 0.0, 0.0, 1.0] })
}

// Proben je Sekunde wie die Bilder des Originals (TriggerEmitter setzt die Partikel eines Bilds an die Lage dieses Bilds)
pub const EMIT_STEP_MS: f32 = 1000.0 / 60.0;
pub const EMIT_MAX_MS: f32 = 10000.0;

// Tabelle für die Grafikkarte (gpu.rs particle_block, PARTICLE_SHADER bind_emit): Lage des Ziels über die Uhr der Partikel
// in gleichen Schritten ab 0 (je Probe (Ort, 0), Drehung), so lang, wie ausgestoßen werden kann (Fenster des Elements und
// eines einmal laufenden Ziels, höchstens EMIT_MAX_MS; danach hält der Shader die letzte Probe) -> (Abstand ms, Proben)
pub fn emit_table(t: &BindTrack, p: &Particle) -> (f32, Vec<[f32; 4]>) {
    let p_len = if p.has(EL_ENDLESS) { f32::INFINITY } else { (p.total - p.start).max(0.0) };
    let t_len = if once(t) && t.flags & EL_ENDLESS == 0 { (t.total - t.start).max(0.0) } else { f32::INFINITY };
    let len = p_len.min(t_len).min(EMIT_MAX_MS);
    let n = ((len / EMIT_STEP_MS - 0.001).ceil().max(0.0) as usize + 1).max(2);
    let dt = (len / (n - 1) as f32).max(0.001);
    let mut out = Vec::with_capacity(n * 2);
    for k in 0..n {
        let b = emit_pose(t, p.start, k as f32 * dt * 0.001);
        out.push([b.pos[0], b.pos[1], b.pos[2], 0.0]);
        out.push(b.rot);
    }
    (dt, out)
}

// Tabelle an ein Partikel-Element hängen (nach dem Übersetzen und nach dem Lesen aus dem Paket)
pub fn fill_table(p: &mut Particle) {
    match (p.bind.as_deref(), p.pa(PA_BIND)) {
        (Some(t), false) => {
            let (dt, v) = emit_table(t, p);
            p.bind_dt = dt;
            p.bind_table = v;
        }
        _ => {
            p.bind_dt = 0.0;
            p.bind_table.clear();
        }
    }
}

// Lage aus der Tabelle zur Emission t_emit (s) wie PARTICLE_SHADER bind_emit: linear zwischen den Proben, Drehung normiert
// gemischt, außerhalb die erste / letzte Probe; None ohne Tabelle
pub fn table_pose(p: &Particle, t_emit: f32) -> Option<Pose> {
    let n = p.bind_table.len() / 2;
    if n < 2 {
        return None;
    }
    let f = (t_emit * 1000.0 / p.bind_dt.max(0.001)).clamp(0.0, (n - 1) as f32);
    let i = (f.floor() as usize).min(n - 2);
    let w = f - i as f32;
    let (a0, a1) = (p.bind_table[i * 2], p.bind_table[i * 2 + 1]);
    let (b0, mut b1) = (p.bind_table[i * 2 + 2], p.bind_table[i * 2 + 3]);
    if a1[0] * b1[0] + a1[1] * b1[1] + a1[2] * b1[2] + a1[3] * b1[3] < 0.0 {
        b1 = b1.map(|v| -v);
    }
    let pos = [a0[0] + (b0[0] - a0[0]) * w, a0[1] + (b0[1] - a0[1]) * w, a0[2] + (b0[2] - a0[2]) * w];
    let q = [a1[0] + (b1[0] - a1[0]) * w, a1[1] + (b1[1] - a1[1]) * w, a1[2] + (b1[2] - a1[2]) * w, a1[3] + (b1[3] - a1[3]) * w];
    let l = (q[0] * q[0] + q[1] * q[1] + q[2] * q[2] + q[3] * q[3]).sqrt().max(1e-12);
    Some(Pose { pos, rot: q.map(|v| v / l) })
}
