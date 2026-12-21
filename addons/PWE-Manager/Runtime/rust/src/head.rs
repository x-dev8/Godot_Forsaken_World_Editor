// Kopf-Schalter einer GFX im Effekt-Manager (Performance-Fahrplan 4, S3a) - Port von GFX/gfx_data_node.gd:
//   NoChangeDir   vom Elternteil nur Lage und Scale, die Drehung bleibt die der Welt (apply_no_change_dir)
//   FaceToViewer  +Z jedes Bild zur Kamera, Scale bleibt (_apply_face, _build_matrix)
//   FadeByDist    Alpha (FadeEnd - Abstand) / (FadeEnd - FadeStart) statt des Alphas von außen (actual_alpha)
//   ShakeCam      Kamerawackeln (ShakeCamera mit Rauschen / ShakeCamera2 mit Sinus, ShakeDamp, Abschwächung nach Abstand) als
//                 h_offset / v_offset der Kamera (Anteil entlang der Blickrichtung entfällt), beim Ende zurückgenommen

use godot::classes::Camera3D;
use godot::prelude::*;

use crate::kpeval;
use crate::program::HeadExtra;
use crate::sound::Rng;

const SHAKE_DIR_RAND: u32 = 1;
const SHAKE_DIR_UPDOWN: u32 = 2;
const SHAKE_DIR_CAMERA: u32 = 3;
const SHAKE_DAMP_LINEAR: u32 = 1;
const SHAKE_DAMP_QUADRATIC: u32 = 2;

// Gram-Schmidt wie Godots Basis::orthonormalized - ohne die Prüfung von gdext (orthonormalized / get_quaternion brechen ab,
// sobald die Determinante fast 0 ist, also schon bei Scale 0,02 einer GFX oder eines Modells). None = eine Achse ist 0.
pub fn ortho(b: &Basis) -> Option<Basis> {
    let x = b.col_a();
    let lx = x.length();
    if lx < 1.0e-12 {
        return None;
    }
    let x = x / lx;
    let y = b.col_b() - x * x.dot(b.col_b());
    let ly = y.length();
    if ly < 1.0e-12 {
        return None;
    }
    let y = y / ly;
    let z = b.col_c() - x * x.dot(b.col_c()) - y * y.dot(b.col_c());
    let lz = z.length();
    if lz < 1.0e-12 {
        return None;
    }
    Some(Basis::from_cols(x, y, z / lz))
}

fn ortho_identity(b: &Basis) -> bool {
    let Some(o) = ortho(b) else {
        return false; // Scale 0: Drehung unbestimmt, no_dir setzt nur den Scale
    };
    let id = Basis::IDENTITY;
    [o.col_a() - id.col_a(), o.col_b() - id.col_b(), o.col_c() - id.col_c()]
        .iter().all(|d| d.x.abs() < 1.0e-5 && d.y.abs() < 1.0e-5 && d.z.abs() < 1.0e-5)
}

// NoChangeDir: Drehung aufheben, Lage und Scale bleiben
pub fn no_dir(xf: &mut Transform3D) {
    if !ortho_identity(&xf.basis) {
        let s = xf.basis.get_scale();
        xf.basis = Basis::from_cols(Vector3::new(s.x, 0.0, 0.0), Vector3::new(0.0, s.y, 0.0), Vector3::new(0.0, 0.0, s.z));
    }
}

// FaceToViewer: _build_matrix(Kamera - GFX), Scale bleibt
pub fn face(xf: &mut Transform3D, cam: Vector3) {
    let view = cam - xf.origin;
    if view.length() < 0.000001 {
        return;
    }
    let z = view.normalized();
    let (x, y) = if z.y.abs() > 0.999 {
        let y = z.cross(Vector3::RIGHT).normalized();
        (y.cross(z), y)
    } else {
        let x = Vector3::UP.cross(z).normalized();
        (x, z.cross(x))
    };
    let s = xf.basis.get_scale();
    xf.basis = Basis::from_cols(x * s.x, y * s.y, z * s.z);
}

// FadeByDist: Anteil nach dem Abstand der Kamera
pub fn fade_alpha(h: &HeadExtra, dist: f32) -> f64 {
    let span = h.fade_end - h.fade_start;
    if span.abs() > 0.000001 {
        ((h.fade_end - dist) / span).clamp(0.0, 1.0) as f64
    } else if dist <= h.fade_end {
        1.0
    } else {
        0.0
    }
}

// Kamerawackeln einer Instanz (Zustand wie gfx_data_node.gd _shake_*)
#[derive(Default)]
pub struct Shake {
    cam: Option<Gd<Camera3D>>,
    hv: Vector2, // eigener Anteil an h_offset / v_offset der Kamera
    shaking: bool,
    count: u64,
    offset: Vector3,
    s2_time: f64,
    s2_half: f64,
    s2_cycle: i64,
    s2_dir: Vector3,
    s2_last: Vector3,
    last_loop_t: f64,
}

impl Shake {
    // Ein Bild: step_ms GFX-Zeit seit dem letzten Bild (0 = steht), t_ms GFX-Zeit, loop_ms GlobalLoopTime, origin Ort der GFX
    pub fn tick(&mut self, h: &HeadExtra, step_ms: f64, t_ms: f64, loop_ms: f64, origin: Vector3, cam: Option<Gd<Camera3D>>,
        rng: &mut Rng) {
        let loop_t = t_ms % loop_ms.max(0.001);
        // Neuer GFX-Durchlauf: Wackeln beginnt von vorn
        if loop_t < self.last_loop_t {
            self.stop();
        }
        self.last_loop_t = loop_t;
        let Some(cam) = cam.filter(|c| c.is_instance_valid() && c.is_inside_tree()) else {
            self.stop();
            return;
        };
        if step_ms <= 0.0 {
            self.stop(); // angehalten (Playing aus / Zeit von Hand)
            return;
        }
        if self.cam.as_ref().map(|c| *c != cam).unwrap_or(true) {
            self.stop();
            self.cam = Some(cam.clone());
        }
        let ts = loop_t / 1000.0;
        let (start, end) = (h.shake_start as f64, h.shake_end as f64);
        if ts < start || (end >= 0.0 && ts > end) {
            self.stop();
            return;
        }
        let cam_pos = cam.get_global_position();
        let dist = cam_pos.distance_to(origin);
        if h.shake_period == 0.0 {
            self.tick_1(h, loop_t, ts, dist, &cam, rng);
        } else {
            self.tick_2(h, step_ms, ts, dist, &cam, rng);
        }
    }

    // ShakeCamera: abwechselnd neuer Ausschlag (Rauschen * Richtung) und zurück
    fn tick_1(&mut self, h: &HeadExtra, loop_t: f64, ts: f64, dist: f32, cam: &Gd<Camera3D>, rng: &mut Rng) {
        if !self.shaking {
            self.shaking = true;
            self.count = 0;
        }
        if self.count % 2 == 0 {
            let mut off = Vector3::ZERO;
            if dist < h.shake_attenu {
                off = dir(h, cam, rng) * (noise(h, loop_t) * dist_co(h, dist));
            }
            self.offset = damp(h, ts, off);
        } else {
            self.offset = -self.offset;
        }
        self.count += 1;
        let v = self.offset;
        self.add_offset(cam, v);
    }

    // ShakeCamera2: Sinus mit ShakePeriod, je Periode neue Richtung, je halbe Periode gedämpft
    fn tick_2(&mut self, h: &HeadExtra, step_ms: f64, ts: f64, dist: f32, cam: &Gd<Camera3D>, rng: &mut Rng) {
        let period = h.shake_period as f64;
        let mut new_dir = false;
        if !self.shaking {
            self.shaking = true;
            self.s2_time = 0.0;
            self.s2_half = 0.0;
            self.s2_cycle = 0;
            self.s2_last = Vector3::ZERO;
            new_dir = true;
        }
        let cycle = (self.s2_time / period) as i64;
        if cycle != self.s2_cycle {
            self.s2_cycle = cycle;
            new_dir = true;
        }
        if new_dir {
            self.s2_dir = if dist >= h.shake_attenu {
                Vector3::ZERO
            } else {
                dir(h, cam, rng) * (h.shake_amp * dist_co(h, dist))
            };
        }
        self.s2_time += step_ms;
        let half = (period / 2.0).floor();
        if self.s2_half >= half {
            self.s2_half -= half;
            self.s2_dir = damp(h, ts, self.s2_dir);
        }
        self.s2_half += step_ms;
        let cur = self.s2_dir * (std::f64::consts::TAU * self.s2_time / period).sin() as f32;
        let d = cur - self.s2_last;
        self.add_offset(cam, d);
        self.s2_last = cur;
    }

    // AfxSetCamOffset: Versatz addieren (hier auf h_offset / v_offset der Kamera)
    fn add_offset(&mut self, cam: &Gd<Camera3D>, v: Vector3) {
        let b = cam.get_global_basis();
        let hv = Vector2::new(v.dot(b.col_a()), v.dot(b.col_b()));
        let mut c = cam.clone();
        let (ho, vo) = (c.get_h_offset(), c.get_v_offset());
        c.set_h_offset(ho + hv.x);
        c.set_v_offset(vo + hv.y);
        self.hv += hv;
    }

    // Eigenen Versatz zurücknehmen (Ende, neuer Durchlauf, andere Kamera)
    pub fn stop(&mut self) {
        if let Some(mut c) = self.cam.take() {
            if c.is_instance_valid() {
                let (ho, vo) = (c.get_h_offset(), c.get_v_offset());
                c.set_h_offset(ho - self.hv.x);
                c.set_v_offset(vo - self.hv.y);
            }
        }
        self.hv = Vector2::ZERO;
        self.shaking = false;
        self.offset = Vector3::ZERO;
        self.s2_last = Vector3::ZERO;
    }

    pub fn offset(&self) -> Vector2 {
        self.hv
    }
}

// A3DGFXCtrlNoiseBase::GetNoiseVal(GFX-Zeit in ms), Rauschen wie bei CtrlType 107
fn noise(h: &HeadExtra, t_ms: f64) -> f32 {
    let n = kpeval::fbm1d(t_ms / (h.shake_wave as f64).max(1.0), h.shake_oct as i32, h.shake_pers as f64);
    ((n * 2.0 - 1.0) * h.shake_amp as f64) as f32
}

// GenerateDirection
fn dir(h: &HeadExtra, cam: &Gd<Camera3D>, rng: &mut Rng) -> Vector3 {
    match h.shake {
        SHAKE_DIR_RAND => {
            let x = Quaternion::from_axis_angle(Vector3::UP, (rng.unit() * std::f64::consts::TAU) as f32) * Vector3::RIGHT;
            (Quaternion::from_axis_angle(x.normalized(), (rng.unit() * std::f64::consts::TAU) as f32) * Vector3::UP).normalized()
        }
        SHAKE_DIR_UPDOWN => Vector3::UP,
        SHAKE_DIR_CAMERA => -cam.get_global_basis().col_c(),
        _ => Vector3::ZERO,
    }
}

fn dist_co(h: &HeadExtra, dist: f32) -> f32 {
    if h.shake_by_dist {
        1.0 - dist / h.shake_attenu
    } else {
        1.0
    }
}

// ShakeAffector: linear 1 - (t - Start) / Dauer, quadratisch ((Ende - t) / Dauer)²
fn damp(h: &HeadExtra, ts: f64, v: Vector3) -> Vector3 {
    let (start, end) = (h.shake_start as f64, h.shake_end as f64);
    if end <= start || ts < start || ts > end {
        return v;
    }
    match h.shake_damp {
        SHAKE_DAMP_LINEAR => v * (1.0 - (ts - start) / (end - start)) as f32,
        SHAKE_DAMP_QUADRATIC => {
            let r = ((end - ts) / (end - start)) as f32;
            v * r * r
        }
        _ => v,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn fade_wie_knoten() {
        let h = HeadExtra { fade_start: 10.0, fade_end: 30.0, ..Default::default() };
        assert_eq!(fade_alpha(&h, 5.0), 1.0);
        assert_eq!(fade_alpha(&h, 20.0), 0.5);
        assert_eq!(fade_alpha(&h, 40.0), 0.0);
        let g = HeadExtra { fade_start: 30.0, fade_end: 30.0, ..Default::default() };
        assert_eq!(fade_alpha(&g, 29.0), 1.0);
        assert_eq!(fade_alpha(&g, 31.0), 0.0);
    }

    // Kleiner Scale (Determinante unter 1e-5) und Scale 0: kein Abbruch wie in gdext orthonormalized (Spieler-Log 2026-12-21)
    #[test]
    fn no_dir_kleiner_scale() {
        let rot = Basis::from_axis_angle(Vector3::UP, 0.7);
        let mut xf = Transform3D::new(rot * Basis::from_scale(Vector3::new(0.01, 0.01, 0.01)), Vector3::new(1.0, 2.0, 3.0));
        no_dir(&mut xf);
        assert!((xf.basis.col_a() - Vector3::new(0.01, 0.0, 0.0)).length() < 1.0e-6);
        assert!((xf.basis.col_c() - Vector3::new(0.0, 0.0, 0.01)).length() < 1.0e-6);
        assert_eq!(xf.origin, Vector3::new(1.0, 2.0, 3.0));
        let o = ortho(&(rot * Basis::from_scale(Vector3::new(0.01, 0.02, 0.01)))).unwrap();
        assert!((o.get_quaternion().dot(rot.get_quaternion()).abs() - 1.0).abs() < 1.0e-5);
        let mut zero = Transform3D::new(Basis::from_scale(Vector3::ZERO), Vector3::ZERO);
        no_dir(&mut zero);
        assert!(ortho(&zero.basis).is_none());
    }
}
