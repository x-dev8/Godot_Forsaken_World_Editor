// Band 110 (A3DTrail) wie das Original:
//   - Je Tick kommt ein Stück an der Lage des Keypoints dazu (InnerTick -> AddTrailSeg): Mitte (OrgPos1 + OrgPos2) / 2 -+
//     (OrgPos2 - OrgPos1) / 2 * Keypoint-Scale, mal GetTranMatrix(Keypoint) = Richtung * Rad_2D um Z, dann Position. Farbe und
//     Lage kommen aus der ganzen Keypoint-Rechnung (kpeval.rs: alle Keypoints, Farb- / Breiten-Stufen, Bahnen, Pfad 110).
//     BindEle: eigene Lage * Lage des Ziels zur Geburt (bind.rs); war das Ziel da nicht aktiv, kommt kein Stück dazu.
//   - Bind 1: die Stücke hängen an der GFX; Bind 0: ein Stück bleibt in der Welt, wo es entstand (Lage-Geschichte peval.rs Trail).
//   - Ein Stück lebt SegLife ms. Gezeigt wird zwischen jetzt - SegLife und jetzt (FillVertexBuffer): Alpha = Farbe * Rest der
//     Lebensdauer (Kopf 1, Schwanz 0) * GFX, V = derselbe Rest, U von OrgPos1 (0) nach OrgPos2 (1), dann Spiegeln, Bildfolge /
//     Kacheln, Tausch. Nur solange das Band aktiv ist; jede Wiederholung beginnt ohne die alten Stücke (ResumeLoop -> Reset).
//     Ein endloser Keypoint (TimeSpan -1) läuft weiter, die Schleife der GFX setzt das Band nicht zurück.
// Bis 2026-12-22 lief das wie der Universal-Shader der Knoten (gfx_universal_decal.gd TRAIL_*): nur Keypoint 0 mit zwei
// Farb-Stufen (1.698 Bänder in 398 GFX mit falschem oder ohne Farbverlauf, z.B. unsichtbar im Himmelslicht der Priester), beide
// Enden weich statt des gleichmäßigen Verlaufs, endlose Bänder (932) nach 1 ms leer, Form um eine Achse vertauscht.
//
// Die Stücke hängen nur von ihrer Geburtszeit ab, darum liegen sie einmal als Tabelle vor (table: gleiche Abstände, so grob wie
// es die Genauigkeit zulässt; endlose Bahnen über eine Runde, danach wiederholt). Der Effekt-Manager legt sie in die Programm-
// Textur (gpu.rs ribbon_block) und rechnet je Bild nur das Fenster (window) - Lage, Farbe und Textur sein Shader (fw_gfx.gd
// PARTICLE_SHADER ribbon_vertex). ribbon_quads rechnet dasselbe auf dem Prozessor: für den Abspieler, für Bänder ohne Tabelle
// (endlos und nie wiederkehrend, BindEle mit wechselnder Lage) und als Vergleichsrechnung.

use std::sync::Arc;

use crate::eval::{elem_time, Quad};
use crate::kpeval;
use crate::peval::Trail;
use crate::program::*;

type V3 = [f32; 3];

const FINE_S: f32 = 0.01; // feinster Abstand beim Aufbau der Tabelle (schnelle Drehungen: feiner)
const MAX_FINE: usize = 2048; // höchstens so viele Abstände je Band
const TICK_S: f32 = 1.0 / 60.0; // schnelle Drehungen: ein Stück je Bild wie das Original bei 60 Bildern je Sekunde ...
const FAST: f32 = 0.5; // ... ab so viel Drehung je Bild (rad)
const TURN: f32 = 0.1; // rad je Abstand (das Original teilt Drehungen ab 6 Grad)
const JUMP_S: f32 = 0.032; // ein Sprung (Keypoint-Wechsel) darf über einen Abstand bis zu dieser Länge verschmieren
const TRAIL_S: f32 = 0.016; // Bind 0 in Bewegung: Abstand der Stücke höchstens ein Bild
const TRAIL_MAX: f32 = 60.0; // ... und höchstens so viele im gezeigten Stück
const SETTLE_MAX: f32 = 30.0; // s: länger rechnet die Tabelle eines endlosen Bands nicht voraus

fn add(a: V3, b: V3) -> V3 {
    [a[0] + b[0], a[1] + b[1], a[2] + b[2]]
}
fn mul(a: V3, s: f32) -> V3 {
    [a[0] * s, a[1] * s, a[2] * s]
}
fn cross(a: V3, b: V3) -> V3 {
    [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]]
}
fn mix3(a: V3, b: V3, t: f32) -> V3 {
    [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t]
}
fn mix4(a: [f32; 4], b: [f32; 4], t: f32) -> [f32; 4] {
    [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t]
}
fn qrot(q: [f32; 4], v: V3) -> V3 {
    let u = [q[0], q[1], q[2]];
    add(v, mul(cross(u, add(cross(u, v), mul(v, q[3]))), 2.0))
}
fn qmul(a: [f32; 4], b: [f32; 4]) -> [f32; 4] {
    [
        a[3] * b[0] + a[0] * b[3] + a[1] * b[2] - a[2] * b[1],
        a[3] * b[1] - a[0] * b[2] + a[1] * b[3] + a[2] * b[0],
        a[3] * b[2] + a[0] * b[1] - a[1] * b[0] + a[2] * b[3],
        a[3] * b[3] - a[0] * b[0] - a[1] * b[1] - a[2] * b[2],
    ]
}
fn qnorm(q: [f32; 4]) -> [f32; 4] {
    let l = (q[0] * q[0] + q[1] * q[1] + q[2] * q[2] + q[3] * q[3]).sqrt();
    if l < 1e-6 {
        [0.0, 0.0, 0.0, 1.0]
    } else {
        q.map(|v| v / l)
    }
}
fn gmod(x: f32, y: f32) -> f32 {
    x - y * (x / y).floor()
}

// Ein Stück im Raum der GFX: Ecke an OrgPos1, Ecke an OrgPos2, Farbe
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Piece {
    pub ends: [V3; 2],
    pub color: [f32; 4],
}

impl Piece {
    fn mix(&self, b: &Piece, t: f32) -> Piece {
        Piece {
            ends: [mix3(self.ends[0], b.ends[0], t), mix3(self.ends[1], b.ends[1], t)],
            color: mix4(self.color, b.color, t),
        }
    }
}

// Alle Stücke eines Bands in gleichen Abständen über cover s ab StartTime; danach bleibt das letzte (wrap 0) oder die letzten
// wrap s wiederholen sich (endlose Bahn)
#[derive(Clone, Debug, PartialEq)]
pub struct Table {
    pub cover: f32,
    pub wrap: f32,
    pub from: f32, // davor kam noch kein Stück dazu (Ziel von BindEle noch nicht aktiv)
    pub pieces: Vec<Piece>, // mindestens zwei
}

impl Table {
    pub fn step(&self) -> f32 {
        self.cover / (self.pieces.len() - 1) as f32
    }
    // Stück zur Geburtszeit t (s)
    pub fn at(&self, t: f32) -> Piece {
        let t = if self.wrap > 0.0 && t > self.cover {
            let from = self.cover - self.wrap;
            from + gmod(t - from, self.wrap)
        } else {
            t
        };
        let n = self.pieces.len() - 1;
        let f = (t / self.step()).max(0.0).min(n as f32);
        let i = (f.floor() as usize).min(n - 1);
        self.pieces[i].mix(&self.pieces[i + 1], f - i as f32)
    }
}

fn slerp(a: [f32; 4], b: [f32; 4], t: f32) -> [f32; 4] {
    let dot = (0..4).map(|k| a[k] * b[k]).sum::<f32>();
    let b = if dot < 0.0 { b.map(|v| -v) } else { b };
    let angle = dot.abs().min(1.0).acos();
    if angle < 1e-3 {
        return qnorm(mix4(a, b, t));
    }
    let (wa, wb) = (((1.0 - t) * angle).sin(), (t * angle).sin());
    qnorm([0, 1, 2, 3].map(|k| a[k] * wa + b[k] * wb))
}

// Ecken an OrgPos1 / OrgPos2 in der Lage (q, pos) mit der Breite scale
fn ends_at(r: &Ribbon, q: [f32; 4], pos: V3, scale: f32) -> [V3; 2] {
    [-0.5f32, 0.5].map(|half| {
        let v = [0, 1, 2].map(|a| (r.org1[a] + r.org2[a]) * 0.5 + (r.org2[a] - r.org1[a]) * half * scale);
        add(qrot(q, v), pos)
    })
}

// Keypoint-Zustand zur Zeit t (s): Drehung samt Rad_2D, dann Rad_2D allein, Ort, Farbe, Breite
fn state(r: &Ribbon, t: f32) -> ([f32; 4], [f32; 4], V3, [f32; 4], f32) {
    let st = kpeval::evaluate(&r.path, t as f64 * 1000.0);
    let (s2, c2) = (0.5 * st.rad as f32).sin_cos();
    let turn = [0.0, 0.0, s2, c2];
    (qmul(qnorm(st.dir.map(|v| v as f32)), turn), turn, st.pos.map(|v| v as f32), st.color.map(|c| c as f32), st.scale as f32)
}

// Dreht das Band so schnell, dass der Takt des Originals sichtbar ist (AddTrailSeg LINE_MODE: zwischen zwei Bildern der Ort gerade,
// die Drehung auf dem kürzesten Weg - 20 Umdrehungen je s sehen dann wie 20 statt 40 aus)? Spline: eine Kurve durch die Bilder,
// so nah an der Bahn wie die stetige Rechnung
fn ticked(r: &Ribbon) -> bool {
    r.rflags & RB_SPLINE == 0 && r.bind.is_none() && fastest(r) * TICK_S > FAST
}

// Stück zur Zeit t (s) aus den zwei Bildern daneben
fn tick_piece(r: &Ribbon, t: f32, tick: f32) -> Piece {
    let k = (t / tick + 1e-3).floor();
    let f = (t / tick - k).max(0.0);
    let (a, b) = (state(r, k * tick), state(r, (k + 1.0) * tick));
    Piece { ends: ends_at(r, slerp(a.0, b.0, f), mix3(a.2, b.2, f), a.4 + (b.4 - a.4) * f), color: mix4(a.3, b.3, f) }
}

// Stück zur Geburtszeit t (s ab StartTime) und ob das Ziel von BindEle da nicht aktiv war; at = GFX-Zeit der Geburt (ms)
fn piece(r: &Ribbon, t: f32, at: f64, global_loop: f32) -> (Piece, bool) {
    let (q, turn, pos, color, scale) = state(r, t);
    let mut ends = ends_at(r, q, pos, scale);
    let mut held = false;
    if let Some(t) = r.bind.as_deref() {
        // GetTranMatrix(kpSelf) * GetTranMatrix(kp): kp hat die Lage des Ziels und das eigene Rad_2D
        let on = crate::bind::pose(t, at, global_loop as f64, false);
        held = on.is_none();
        let p = on.or_else(|| crate::bind::pose(t, at, global_loop as f64, true)).unwrap();
        let q = qmul(qnorm(p.rot), turn);
        ends = ends.map(|e| add(qrot(q, e), p.pos));
    }
    (Piece { ends, color }, held)
}

// Zeit (s), ab der die Farb-Stufen 108 einen endlosen Keypoint für immer ausblenden (durchsichtig, bei additivem Mischen auch
// schwarz): danach zählt seine Lage nicht mehr
fn faded(k: &KeyPoint, additive: bool) -> Option<f32> {
    let c = k.ctrls.iter().rev().find(|c| matches!(c.ty, 105 | 107 | 108))?;
    if c.ty != 108 || c.end >= 0.0 {
        return None;
    }
    let end = c.start + (c.a.iter().sum::<f32>() + c.b[0]).max(0.0) / 1000.0;
    let late = kpeval::evaluate(std::slice::from_ref(k), end as f64 * 1000.0 + 1.0);
    let black = additive && late.color[..3].iter().all(|v| *v <= 0.0);
    ((late.color[3] <= 0.0 || black) && end <= SETTLE_MAX).then_some(end)
}

// Zeit (s), nach der sich ein endloser Keypoint nicht mehr ändert, und die Geschwindigkeiten der Bahnen, die nie enden;
// None: ändert sich für immer, ohne wiederzukehren. only = der einzige Keypoint (die Drehzentren sind nicht verschoben)
fn settle(k: &KeyPoint, only: bool, additive: bool) -> Option<(f32, Vec<f32>)> {
    if let Some(end) = faded(k, additive) {
        return Some((end, Vec::new()));
    }
    let mut end = 0.0f32;
    let mut turns: Vec<f32> = Vec::new();
    for c in &k.ctrls {
        if c.end >= 0.0 {
            end = end.max(c.end);
            continue;
        }
        end = end.max(c.start);
        match c.ty {
            100..=104 if c.vel == 0.0 && c.acc == 0.0 => {}
            104 if only && !k.ctrls.iter().any(|x| matches!(x.ty, 100 | 110)) => {
                // zur Mitte hin, bis der Abstand 0 ist; wer schon in der Mitte steht, bleibt dort
                let far = (0..3).map(|a| (k.pos[a] - c.a[a]).powi(2)).sum::<f32>().sqrt();
                if far > 1e-6 {
                    if c.vel >= 0.0 || c.acc > 0.0 {
                        return None;
                    }
                    end = end.max(c.start + far / -c.vel);
                }
            }
            100 | 104 => return None,
            101..=103 => {
                if c.acc != 0.0 {
                    return None;
                }
                turns.push(c.vel.abs());
            }
            105 => {
                // Farbe je Kanal bis 0 oder 1
                let slow = c.a.iter().map(|v| v.abs()).filter(|v| *v > 0.0).fold(f32::MAX, f32::min);
                if slow < f32::MAX {
                    end = end.max(c.start + 1.0 / slow);
                }
            }
            106 => {
                if c.a[0] != 0.0 {
                    end = end.max(c.start + (c.a[1].abs() + c.a[2].abs() + k.scale.abs()) / c.a[0].abs());
                }
            }
            107 | 109 if c.b[0] == 0.0 => {}
            107 | 109 => return None, // Rauschen
            108 | 111 => end = end.max(c.start + (c.a.iter().sum::<f32>() + c.b[0]).max(0.0) / 1000.0),
            _ => {} // Pfad 110: ein endloser Keypoint bleibt am ersten Punkt
        }
    }
    (end <= SETTLE_MAX).then_some((end, turns))
}

// Kleinste gemeinsame Runde mehrerer Drehungen (s), None: keine bis 24 Runden der ersten
fn round_trip(turns: &[f32]) -> Option<f32> {
    let first = 2.0 * std::f32::consts::PI / turns[0];
    (1..=24).map(|k| first * k as f32).find(|t| {
        turns.iter().all(|v| {
            let n = v * t / (2.0 * std::f32::consts::PI);
            (n - n.round()).abs() < 0.002
        })
    })
}

// Dauer der Tabelle: (s, davon am Ende wiederholt), None = keine Tabelle möglich
fn cover(r: &Ribbon) -> Option<(f32, f32)> {
    let mut link = r.bind.as_deref();
    if link.is_some() && (r.has(EL_ENDLESS) || !(r.repeat >= 0.0 && r.repeat <= 1.0)) {
        return None; // das Ziel steht in jedem Durchlauf woanders
    }
    while let Some(t) = link {
        if t.repeat < 0.0 {
            return None;
        }
        link = t.next.as_deref();
    }
    if !r.has(EL_ENDLESS) {
        return Some((duration(r), 0.0));
    }
    let mut before = 0.0f32;
    for k in &r.path {
        if k.span >= 0.0 {
            before += k.span / 1000.0;
            continue;
        }
        let (end, turns) = settle(k, r.path.len() == 1, r.has(EL_BLEND_ADD))?;
        let wrap = if turns.is_empty() { 0.0 } else { round_trip(&turns)? };
        return (wrap <= SETTLE_MAX).then_some(((before + end + wrap).max(0.001), wrap));
    }
    None
}

// Schnellste Drehung der Bahnen (rad / s)
fn fastest(r: &Ribbon) -> f32 {
    r.path.iter().flat_map(|k| k.ctrls.iter()).filter(|c| (101..=103).contains(&c.ty)).map(|c| c.vel.abs()).fold(0.0, f32::max)
}

// Tabelle bauen: fein rechnen, dann so lange halbieren, wie jedes feine Stück auf der Geraden zwischen den verbleibenden liegt
pub fn build_table(r: &Ribbon, global_loop: f32) -> Option<Table> {
    let (cover, wrap) = cover(r)?;
    let fine = FINE_S.min(TURN / fastest(r).max(0.001));
    let n = ((cover / fine).ceil().max(1.0) as usize).min(MAX_FINE).next_power_of_two();
    // Takt des Originals; eine wiederholte Runde geht darin auf
    let tick = if wrap > 0.0 { wrap / (wrap / TICK_S).round().max(1.0) } else { TICK_S };
    let by_tick = ticked(r);
    let all: Vec<(Piece, bool)> = (0..=n).map(|k| {
        let t = cover * k as f32 / n as f32;
        if by_tick {
            return (tick_piece(r, t, tick), false);
        }
        piece(r, t, r.start as f64 + t as f64 * 1000.0, global_loop)
    }).collect();
    // ohne Ziel (BindEle) kommt kein Stück dazu: das gültige davor, am Anfang das erste danach
    let mut last = all.iter().position(|p| !p.1)?;
    let from = cover * last as f32 / n as f32;
    let all: Vec<Piece> = (0..=n).map(|k| {
        if !all[k].1 {
            last = k;
        }
        Piece { ends: all[last].0.ends, color: all[k].0.color }
    }).collect();
    let mut lo = [f32::MAX; 3];
    let mut hi = [f32::MIN; 3];
    for p in all.iter().flat_map(|p| p.ends) {
        for a in 0..3 {
            lo[a] = lo[a].min(p[a]);
            hi[a] = hi[a].max(p[a]);
        }
    }
    let size = (0..3).map(|a| hi[a] - lo[a]).fold(0.0f32, f32::max);
    let tol = (size * 0.001).max(0.0005);
    let off = |a: &Piece, b: &Piece| -> bool {
        (0..2).any(|e| (0..3).any(|k| (a.ends[e][k] - b.ends[e][k]).abs() > tol))
            || (0..4).any(|k| (a.color[k] - b.color[k]).abs() > 1.5 / 255.0)
    };
    let mut m = 1;
    while m < n {
        let every = n / m;
        let bad = (0..m).filter(|i| {
            let (a, b) = (&all[i * every], &all[(i + 1) * every]);
            (1..every).any(|k| off(&a.mix(b, k as f32 / every as f32), &all[i * every + k]))
        }).count();
        if bad == 0 || (cover / m as f32 <= JUMP_S && bad <= r.path.len()) {
            break;
        }
        m *= 2;
    }
    Some(Table { cover, wrap, from, pieces: all.into_iter().step_by(n / m).collect() })
}

// Tabelle für den Prozessor-Weg: einmal gerechnet, dann behalten
fn table(r: &Ribbon, global_loop: f32) -> Option<&Arc<Table>> {
    r.table.get_or_init(|| build_table(r, global_loop).map(Arc::new)).as_ref()
}

// Über die Grafikkarte (gpu.rs ribbon_block)? Nur mit Tabelle
pub fn on_gpu(r: &Ribbon) -> bool {
    r.rflags & (RB_DUMMY | RB_LTN | RB_PHYS) == 0 && cover(r).is_some()
}

// Dauer eines endlichen Bands in s
fn duration(r: &Ribbon) -> f32 {
    ((r.total - r.start) * 0.001).max(0.001)
}

fn seg_life(r: &Ribbon) -> f32 {
    (r.seg_life * 0.001).max(0.001)
}

// Abstand der gezeichneten Stücke in s: der der Tabelle (über eine feste Lage hinweg reicht ein Viereck), ohne Tabelle nach
// der Drehung, in Bewegung (Bind 0) höchstens ein Bild
pub fn draw_step(r: &Ribbon, table: Option<f32>, moving: bool) -> f32 {
    let step = table.unwrap_or_else(|| (TURN / fastest(r).max(0.001)).max(0.004).min(0.04));
    if moving {
        step.min(TRAIL_S.max(seg_life(r) / TRAIL_MAX))
    } else {
        step
    }
}

// Abstand der Tabelle zum Zeichnen: eine Tabelle aus zwei gleichen Stücken braucht keine Teilung
pub fn table_step(t: &Table) -> f32 {
    if t.pieces.len() == 2 && t.pieces[0] == t.pieces[1] {
        1.0e6
    } else {
        t.step()
    }
}

// Höchstens so viele Vierecke zeichnet das Band je Bild auf dem Prozessor
pub fn max_quads(r: &Ribbon, global_loop: f32) -> usize {
    let step = draw_step(r, table(r, global_loop).map(|t| table_step(t)), r.rflags & RB_WORLD != 0);
    (seg_life(r) / step).ceil() as usize + 2
}

// Element-Zeit (v_current_time) der Bänder: wie die Decals (eval.rs elem_time); ein endloses läuft mit der GFX-Zeit weiter
pub fn ribbon_time(r: &Ribbon, active: f32, global_loop: f32) -> f32 {
    if r.has(EL_ENDLESS) {
        active
    } else {
        elem_time(r.start, r.total, r.repeat, r.delay, active, global_loop)
    }
}

// Gezeigtes Stück eines Bands zu einer Zeit (s seit StartTime)
pub struct Window {
    pub t_el: f32,  // Elementzeit in ms
    pub tail: f32,  // jetzt - SegLife ...
    pub head: f32,  // ... bis jetzt
    pub lo: f32,    // gezeigt: davon der Teil ab dem ersten Stück
    pub first: usize, // erste Teilung k * step innerhalb (nach lo) ...
    pub inner: usize, // ... und wie viele (vor head)
}

// None: das Band zeigt gerade nichts; from = Geburt des ersten Stücks (Table)
pub fn window(r: &Ribbon, active: f32, global_loop: f32, step: f32, from: f32) -> Option<Window> {
    let v = ribbon_time(r, active, global_loop);
    if v <= r.start || (!r.has(EL_ENDLESS) && v > r.total) {
        return None;
    }
    let head = (v - r.start) * 0.001;
    let tail = head - seg_life(r);
    let lo = tail.max(from);
    if head <= lo {
        return None;
    }
    let eps = step * 0.01;
    let first = ((lo + eps) / step).floor() as usize + 1;
    let last = ((head - eps) / step).floor().max(0.0) as usize;
    Some(Window { t_el: v - r.start, tail, head, lo, first, inner: (last + 1).saturating_sub(first) })
}

// Bildkoordinaten zur Elementzeit elapsed (ms): (u * x + y, v * z + w), u von OrgPos1 nach OrgPos2, v = Rest der Lebensdauer;
// vor UVExchg
pub fn uv_map(r: &Ribbon, elapsed: f32) -> [f32; 4] {
    let cols = r.tex_col.max(1.0);
    let rows = r.tex_row.max(1.0);
    let (us, uo) = if r.has(EL_U_REV) { (-1.0, 1.0) } else { (1.0, 0.0) };
    let (vs, vo) = if r.has(EL_V_REV) { (-1.0, 1.0) } else { (1.0, 0.0) };
    if r.has(EL_TILE) {
        let t = elapsed / 1000.0;
        [us * cols, uo * cols + t * r.speed1, vs * rows, vo * rows + t * r.speed2]
    } else if cols > 1.0 || rows > 1.0 {
        let frame = gmod((elapsed / r.tex_interval.max(1.0)).floor(), cols * rows);
        let (fx, fy) = (gmod(frame, cols), (frame / cols).floor());
        [us / cols, (uo + fx) / cols, vs / rows, (vo + fy) / rows]
    } else {
        [us, uo, vs, vo]
    }
}

// Vierecke des Bands zur GFX-Zeit active (ms) im Raum der GFX; trail = Lage-Geschichte (Bind 0), gfx_alpha schon mit
// DefaultAlpha. out bekommt jedes Viereck (Farbe je Ecke).
pub fn ribbon_quads(r: &Ribbon, active: f32, global_loop: f32, gfx_alpha: f32, trail: Option<&Trail>, q: &mut Quad,
                    out: &mut dyn FnMut(&Quad)) {
    q.warp_tl = false; // 3D-Warp (A3DTrail::DrawToBuffer: Alpha), nie auf dem Bildschirm
    let trail = trail.filter(|t| r.rflags & RB_WORLD != 0 && t.n > 1);
    let table = table(r, global_loop);
    let step = draw_step(r, table.map(|t| table_step(t)), trail.is_some());
    let Some(win) = window(r, active, global_loop, step, table.map_or(0.0, |t| t.from)) else {
        return;
    };
    q.t_el = win.t_el; // S3f: Elementzeit (Pixel-Shader)
    let seg = seg_life(r);
    let m = uv_map(r, win.t_el);
    // Stücke an den Teilungen; ohne Ziel (BindEle) an der Stelle des gültigen davor bzw. des ersten danach
    let mut pieces: Vec<(Piece, f32)> = Vec::with_capacity(win.inner + 2);
    let mut held: Vec<bool> = Vec::new();
    for k in 0..win.inner + 2 {
        let s = if k == 0 { win.lo } else if k > win.inner { win.head } else { (win.first + k - 1) as f32 * step };
        let (mut p, off) = match table {
            Some(t) => (t.at(s), false),
            None => piece(r, s, active as f64 - (win.head - s) as f64 * 1000.0, global_loop),
        };
        if let Some(t) = trail {
            let (rot, shift) = t.at((win.head - s).max(0.0));
            p.ends = p.ends.map(|e| add(qrot(rot, e), shift));
        }
        held.push(off);
        pieces.push((p, s));
    }
    if let Some(mut last) = held.iter().position(|h| !h) {
        for k in 0..pieces.len() {
            if held[k] {
                pieces[k].0.ends = pieces[last].0.ends;
            } else {
                last = k;
            }
        }
    } else {
        return; // das Ziel war im ganzen Stück nicht aktiv
    }
    let corner = |p: &(Piece, f32), side: usize| -> (V3, [f32; 4], [f32; 2]) {
        let portion = ((p.1 - win.tail) / seg).max(0.0).min(1.0);
        let c = p.0.color;
        let uv = [side as f32 * m[0] + m[1], portion * m[2] + m[3]];
        (p.0.ends[side], [c[0], c[1], c[2], c[3] * portion * gfx_alpha], if r.has(EL_UV_EXCHG) { [uv[1], uv[0]] } else { uv })
    };
    q.visible = true;
    q.corners = 4;
    q.per_corner = true;
    for w in pieces.windows(2) {
        // Streifen wie A3DPT_TRIANGLESTRIP: Diagonale OrgPos2 alt - OrgPos1 neu
        for (k, (p, side)) in [(&w[0], 1), (&w[0], 0), (&w[1], 0), (&w[1], 1)].into_iter().enumerate() {
            (q.pos[k], q.ccol[k], q.uv[k]) = corner(p, side);
        }
        q.color = q.ccol[0];
        out(q);
    }
    q.per_corner = false;
}
