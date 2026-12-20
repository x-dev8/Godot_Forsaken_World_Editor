// Klang 170 im Effekt-Manager (Performance-Fahrplan 4, S3a) - Port von GFX/gfx_sound_170.gd (A3DGFXSound / GFXSOUNDIMP):
//   - erster Tick eines GFX-Durchlaufs: Zufallsdatei (nie dreimal hintereinander dieselbe), Lautstärke VolMin..VolMax (0..100,
//     linear), Tonhöhe PitchMin..PitchMax in Halbtönen (Abspieltempo 2^(p/12)), dann Play(IsLoop)
//   - jede Wiederholung (RepeatCount -> ResumeLoop): dieselbe Datei startet neu
//   - Elementende (IsFinished): StopSound; neuer GFX-Durchlauf oder Zeit zurück: Stop, neue Auswahl
//   - Ort = Keypoint-Position (kpeval.rs) in der Lage der Instanz, solange das Element aktiv ist
// 3D wie DirectSound3D: volle Lautstärke bis MinDist, danach MinDist / Entfernung, ab MaxDist zum Zuhörer stumm (CheckDist).
// Die Spieler (AudioStreamPlayer3D / AudioStreamPlayer für Force2D) gehören dem Manager (Vorrat, Kinder des Managers); die
// Dateien mit dem richtigen Loop-Schalter gibt die Anbindung (fw_gfx.gd prepare -> set_sounds).

use godot::classes::audio_stream_player_3d::{AttenuationModel, DopplerTracking};
use godot::classes::{AudioStream, AudioStreamPlayer, AudioStreamPlayer3D};
use godot::prelude::*;

use crate::kpeval;
use crate::program::{Sound, EL_ENDLESS};

pub const SILENT_DB: f32 = -80.0;

// Wiedergabe-Zustand zur globalen Zeit (gfx_sound_170.gd play_state, gleiche Zeitlogik wie kpeval::element_time):
//   cycle    = GFX-Durchlauf (GlobalLoopTime), Wechsel = Stop + Play
//   repeat   = Wiederholung des Elements, Wechsel = ResumeLoop
//   active   = Element tickt (nach StartTime, nicht in der RepeatDelay-Pause)
//   finished = alle Wiederholungen vorbei (IsFinished -> StopSound)
#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct PlayState {
    pub cycle: i64,
    pub repeat: i64,
    pub active: bool,
    pub finished: bool,
}

pub fn play_state(s: &Sound, active_time: f64, global_loop: f64) -> PlayState {
    let mut st = PlayState { cycle: 0, repeat: -1, active: false, finished: false };
    let f_repeat = s.repeat as f64;
    let mut t_global = active_time;
    if f_repeat >= 0.0 {
        let lt = global_loop.max(0.001);
        st.cycle = (active_time / lt).floor() as i64;
        t_global = active_time % lt;
    }
    let since = t_global - s.start as f64;
    if since < 0.0 {
        return st;
    }
    if s.has(EL_ENDLESS) || s.total <= 0.0 {
        // Unendlicher Keypoint: kein ResumeLoop, der Klang läuft bis zum Ende der GFX
        st.repeat = 0;
        st.active = true;
        return st;
    }
    let active_d = (s.total as f64 - s.start as f64).max(0.001);
    let full = active_d + (s.delay as f64).max(0.0);
    let rep = (since / full).floor() as i64;
    // RepeatCount 0 läuft wie in den Shadern einmal durch
    if f_repeat >= 0.0 && rep >= (s.repeat as i64).max(1) {
        st.finished = true;
        return st;
    }
    st.repeat = rep;
    st.active = since % full <= active_d;
    st
}

// Ort im Raum der GFX, solange das Element aktiv ist (apply_time: m_pBuf->SetPosition(GetParentTM() * kp.m_vPos))
pub fn local_pos(s: &Sound, active_time: f64, global_loop: f64) -> Option<[f64; 3]> {
    if s.keypoints.is_empty() {
        return None;
    }
    let (start, total) = (s.start as f64, s.total as f64);
    let t = kpeval::element_time(active_time, global_loop, start, total, s.repeat as f64, s.delay as f64);
    if !(s.has(EL_ENDLESS) || (t >= start && t <= total)) {
        return None;
    }
    Some(kpeval::evaluate(&s.keypoints, (t - start).max(0.0)).pos)
}

// Zufall für die Auswahl (xorshift64*); keine Bildgleichheit nötig, die Knoten nehmen randi()
#[derive(Clone, Copy, Debug)]
pub struct Rng(pub u64);

impl Rng {
    pub fn next_u64(&mut self) -> u64 {
        let mut x = self.0.max(1);
        x ^= x >> 12;
        x ^= x << 25;
        x ^= x >> 27;
        self.0 = x;
        x.wrapping_mul(0x2545_f491_4f6c_dd1d)
    }
    // 0 .. 1
    pub fn unit(&mut self) -> f64 {
        (self.next_u64() >> 11) as f64 / (1u64 << 53) as f64
    }
    // lo ..= hi
    pub fn range_i(&mut self, lo: i64, hi: i64) -> i64 {
        if hi <= lo {
            return lo;
        }
        lo + (self.next_u64() % (hi - lo + 1) as u64) as i64
    }
}

#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Pick {
    pub index: usize,
    pub volume: i64,
    pub pitch: f32,
}

pub enum Player {
    P3(Gd<AudioStreamPlayer3D>),
    P2(Gd<AudioStreamPlayer>),
}

impl Player {
    pub fn stop(&mut self) {
        match self {
            Player::P3(p) => p.stop(),
            Player::P2(p) => p.stop(),
        }
    }
    pub fn is_playing(&self) -> bool {
        match self {
            Player::P3(p) => p.is_playing(),
            Player::P2(p) => p.is_playing(),
        }
    }
}

// Zustand eines Klang-Elements in einer Instanz
pub struct SoundSlot {
    pub cycle: i64,
    pub repeat: i64,
    pub pick: Option<Pick>,
    pub last_time: f64,
    pub player: Option<Player>,
    pub vol_db: f32,
    pub local: Vector3, // zuletzt gesetzter Ort im Raum der GFX (Anfang: Keypoint 0)
    pub last_index: i64, // CheckSoundFileChange
    pub same_count: i32,
    pub started: u64, // Bild des Starts (ein eben gestarteter Spieler meldet noch nicht sicher is_playing)
}

impl SoundSlot {
    pub fn new(s: &Sound) -> Self {
        let p = s.keypoints.first().map(|k| k.pos).unwrap_or([0.0; 3]);
        SoundSlot { cycle: -1, repeat: -1, pick: None, last_time: f64::NEG_INFINITY, player: None, vol_db: 0.0,
            local: Vector3::new(p[0], p[1], p[2]), last_index: -1, same_count: 0, started: 0 }
    }
}

// GetRandSfxFilePath + CheckSoundFileChange: Zufallsdatei, beim dritten Mal in Folge die nächste andere
fn rand_index(slot: &mut SoundSlot, n: usize, rng: &mut Rng) -> Option<usize> {
    if n == 0 {
        return None;
    }
    let mut index = (rng.next_u64() % n as u64) as usize;
    if n > 1 {
        if index as i64 == slot.last_index {
            slot.same_count += 1;
            if slot.same_count >= 2 {
                index = if index == 0 { 1 } else { 0 }; // die erste andere (gfx_sound_170.gd _rand_sound_index)
                slot.last_index = index as i64;
                slot.same_count = 0;
            }
        } else {
            slot.last_index = index as i64;
            slot.same_count = 0;
        }
    }
    Some(index)
}

// ChangeSoundFile + UpdateSoundChange: Datei, Lautstärke (ganzzahlig, inklusive), Tonhöhe
pub fn new_pick(s: &Sound, n: usize, slot: &mut SoundSlot, rng: &mut Rng) -> Option<Pick> {
    let index = rand_index(slot, n, rng)?;
    let (lo, hi) = (s.vol_min as i64, s.vol_max as i64);
    let volume = if lo == hi { lo } else { rng.range_i(lo.min(hi), lo.max(hi)) };
    let pitch = if s.pitch_min == s.pitch_max {
        s.pitch_min
    } else {
        s.pitch_min + (s.pitch_max - s.pitch_min) * rng.unit() as f32
    };
    Some(Pick { index, volume, pitch })
}

// SetRelativeVolume(0..100), linear
pub fn volume_db(volume: i64) -> f32 {
    if volume <= 0 {
        return SILENT_DB;
    }
    (20.0 * (volume as f32 / 100.0).log10()).max(SILENT_DB)
}

// Neuer Spieler (bus: im Client legt audio.gd neue Spieler auf "Master" auf den Effekte-Bus)
pub fn make_3d(bus: &StringName) -> Gd<AudioStreamPlayer3D> {
    let mut p = AudioStreamPlayer3D::new_alloc();
    p.set_attenuation_model(AttenuationModel::INVERSE_DISTANCE);
    p.set_max_distance(0.0); // MaxDist schneidet der Manager ab (ohne Godots lineares Ausblenden)
    p.set_attenuation_filter_cutoff_hz(20500.0); // kein Tiefpass mit der Entfernung
    p.set_doppler_tracking(DopplerTracking::DISABLED);
    p.set_bus(bus);
    p
}

pub fn make_2d(bus: &StringName) -> Gd<AudioStreamPlayer> {
    let mut p = AudioStreamPlayer::new_alloc();
    p.set_bus(bus);
    p
}

// Spieler auf die Auswahl einstellen und starten (gfx_sound_170.gd _configure + play)
pub fn start(player: &mut Player, stream: &Gd<AudioStream>, pick: &Pick, s: &Sound, at: Vector3) -> f32 {
    let db = volume_db(pick.volume);
    let speed = 2.0f32.powf(pick.pitch / 12.0); // SetPlaySpeed(2^(Pitch / 12))
    match player {
        Player::P3(p) => {
            p.set_stream(stream);
            p.set_volume_db(db);
            p.set_pitch_scale(speed);
            p.set_unit_size(s.min_dist.max(0.01)); // SetMinDistance
            p.set_max_db(db); // innerhalb MinDist volle (gewählte) Lautstärke
            p.set_global_position(at);
            p.play();
        }
        Player::P2(p) => {
            p.set_stream(stream);
            p.set_volume_db(db);
            p.set_pitch_scale(speed);
            p.play();
        }
    }
    db
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::program::{KeyPoint, Sound};

    fn snd(start: f32, total: f32, repeat: f32, delay: f32) -> Sound {
        Sound { start, total, repeat, delay, vol_min: 100.0, vol_max: 100.0, paths: vec!["a.wav".into()],
            keypoints: vec![KeyPoint { span: total - start, dir: [0.0, 0.0, 0.0, 1.0], scale: 1.0, ..Default::default() }],
            ..Default::default() }
    }

    #[test]
    fn play_state_wie_knoten() {
        let s = snd(100.0, 600.0, 2.0, 200.0);
        let g = 3000.0;
        assert_eq!(play_state(&s, 50.0, g), PlayState { cycle: 0, repeat: -1, active: false, finished: false });
        assert_eq!(play_state(&s, 150.0, g), PlayState { cycle: 0, repeat: 0, active: true, finished: false });
        // Pause nach 500 ms aktiv: 600 .. 800 ms
        assert_eq!(play_state(&s, 700.0, g), PlayState { cycle: 0, repeat: 0, active: false, finished: false });
        assert_eq!(play_state(&s, 850.0, g), PlayState { cycle: 0, repeat: 1, active: true, finished: false });
        assert_eq!(play_state(&s, 1450.0, g).finished, false); // zweite Pause 1300 .. 1500 ms
        assert_eq!(play_state(&s, 1550.0, g).finished, true);
        // nächster GFX-Durchlauf
        assert_eq!(play_state(&s, 3150.0, g), PlayState { cycle: 1, repeat: 0, active: true, finished: false });
        // RepeatCount 0 läuft einmal
        let s0 = snd(0.0, 500.0, 0.0, 0.0);
        assert!(play_state(&s0, 100.0, g).active);
        assert!(play_state(&s0, 600.0, g).finished);
        // endlos
        let mut se = snd(0.0, 500.0, 1.0, 0.0);
        se.flags |= EL_ENDLESS;
        assert_eq!(play_state(&se, 99999.0, 1.0e9), PlayState { cycle: 0, repeat: 0, active: true, finished: false });
    }

    #[test]
    fn auswahl_nie_dreimal_gleich() {
        let s = snd(0.0, 500.0, 1.0, 0.0);
        let mut slot = SoundSlot::new(&s);
        let mut rng = Rng(7);
        let mut last = usize::MAX;
        let mut run = 0;
        for _ in 0..2000 {
            let p = new_pick(&s, 2, &mut slot, &mut rng).unwrap();
            if p.index == last {
                run += 1;
            } else {
                run = 1;
                last = p.index;
            }
            assert!(run <= 2, "dreimal dieselbe Datei");
        }
        assert_eq!(volume_db(100), 0.0);
        assert_eq!(volume_db(0), SILENT_DB);
        assert!((volume_db(50) + 6.0206).abs() < 0.001);
    }
}
