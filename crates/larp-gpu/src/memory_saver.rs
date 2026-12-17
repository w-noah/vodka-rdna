//! How quickly idle CPU-side graphics allocations are returned (ported from
//! the jaxe fork of this layer, GPL-3.0-or-later).
//!
//! On by itself when the PC has 24 GiB of RAM installed or less (on 32 GiB
//! its short lifetimes evicted copies the card then had no room to take
//! back); `LARP_MEMORY_SAVER=1|0|auto` says it for the run. With it on,
//! loose copies of title memory (`crate::shadow`) are let go after 5 s idle
//! instead of 10 s, and 3 s instead of 5 s when free RAM is under 4 GiB
//! (`crate::host::ram_idle_ms`).

use std::sync::OnceLock;

/// Installed RAM at which the saver is on by itself, in KiB.
const LIMIT_KIB: u64 = 24 * 1024 * 1024;

/// The saver's rule by installed RAM in KiB (0: unknown, off).
fn saver_for_installed_kib(kib: u64) -> bool {
    (1..=LIMIT_KIB).contains(&kib)
}

fn automatic() -> bool {
    use windows_sys::Win32::System::SystemInformation::GetPhysicallyInstalledSystemMemory;
    let mut kib = 0;
    // SAFETY: the call writes one u64 to the local.
    let ok = unsafe { GetPhysicallyInstalledSystemMemory(&mut kib) };
    saver_for_installed_kib(if ok != 0 { kib } else { 0 })
}

fn parse(value: Option<&str>) -> Option<bool> {
    match value?.trim().to_ascii_lowercase().as_str() {
        "1" | "on" | "true" | "yes" => Some(true),
        "0" | "off" | "false" | "no" => Some(false),
        _ => None,
    }
}

/// Whether the memory saver is on for the run.
pub(crate) fn enabled() -> bool {
    static ON: OnceLock<bool> = OnceLock::new();
    *ON.get_or_init(|| {
        let asked = parse(std::env::var("LARP_MEMORY_SAVER").ok().as_deref());
        let on = asked.unwrap_or_else(automatic);
        if on {
            tracing::info!(
                auto = asked.is_none(),
                "memory saver: on (idle system-RAM graphics copies are let go sooner; LARP_MEMORY_SAVER=0 turns it off)"
            );
        }
        on
    })
}

#[cfg(test)]
mod tests {
    use super::{parse, saver_for_installed_kib};

    #[test]
    fn the_saver_is_on_through_24_gib_installed() {
        for (gib, on) in [(0, false), (16, true), (24, true), (32, false), (64, false)] {
            assert_eq!(saver_for_installed_kib(gib * 1024 * 1024), on, "{gib} GiB");
        }
        assert!(saver_for_installed_kib(24 * 1024 * 1024 - 1));
        assert!(!saver_for_installed_kib(24 * 1024 * 1024 + 1));
    }

    #[test]
    fn the_switch_reads_on_off_and_leaves_the_rest_to_the_card() {
        assert_eq!(parse(Some("1")), Some(true));
        assert_eq!(parse(Some(" On ")), Some(true));
        assert_eq!(parse(Some("0")), Some(false));
        assert_eq!(parse(Some("no")), Some(false));
        assert_eq!(parse(Some("auto")), None);
        assert_eq!(parse(None), None);
    }
}
