// Speicherverwaltung der C-Bibliothek (Performance-Fahrplan 4 R2): Godot, Grafiktreiber und diese Laufzeit teilen sich glibc.
// Beim Laden einer Welt fordern viele Threads kurz viel Speicher an; glibc behält ihn danach (gemessen in Port Kalaires 310 MB
// mit 4 Threads). limit_pools begrenzt die Bereiche, release gibt Freies zurück. Andere Systeme: nichts zu tun.

#[cfg(all(target_os = "linux", target_env = "gnu"))]
mod imp {
    extern "C" {
        fn mallopt(param: i32, value: i32) -> i32;
        fn malloc_trim(pad: usize) -> i32;
    }
    const M_ARENA_MAX: i32 = -8; // malloc.h

    pub fn limit_pools(n: i32) -> bool {
        // SAFETY: beide Aufrufe sind laut glibc aus jedem Thread erlaubt und fassen nur die eigene Verwaltung an
        unsafe { mallopt(M_ARENA_MAX, n) == 1 }
    }
    pub fn release() -> bool {
        unsafe { malloc_trim(0) == 1 }
    }
}

#[cfg(not(all(target_os = "linux", target_env = "gnu")))]
mod imp {
    pub fn limit_pools(_n: i32) -> bool {
        false
    }
    pub fn release() -> bool {
        false
    }
}

pub use imp::{limit_pools, release};
