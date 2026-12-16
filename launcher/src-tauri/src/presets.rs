use serde::Serialize;

use crate::{
    config::LaunchOptions,
    settings::{DEFAULT, SETTINGS, Values},
};

/// Minimum required AMD Adrenalin driver version (matches the verified baseline PC).
pub const MIN_AMD_DRIVER: (u32, u32, u32) = (26, 11, 2);
pub const MIN_AMD_DRIVER_STR: &str = "26.11.2";

/// Hardware-gated graphics quality tiers.
#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord)]
pub enum Tier {
    Low = 0,
    Medium = 1,
    High = 2,
    Ultra = 3,
}

impl Tier {
    pub const ALL: [Tier; 4] = [Tier::Low, Tier::Medium, Tier::High, Tier::Ultra];

    pub const fn id(self) -> &'static str {
        match self {
            Tier::Low => "low",
            Tier::Medium => "medium",
            Tier::High => "high",
            Tier::Ultra => "ultra",
        }
    }

    pub const fn label(self) -> &'static str {
        match self {
            Tier::Low => "Low",
            Tier::Medium => "Medium",
            Tier::High => "High",
            Tier::Ultra => "Ultra",
        }
    }

    pub fn from_id(id: &str) -> Option<Self> {
        match id {
            "low" => Some(Tier::Low),
            "medium" => Some(Tier::Medium),
            "high" => Some(Tier::High),
            "ultra" => Some(Tier::Ultra),
            _ => None,
        }
    }

    /// Safe floor thresholds in GiB (e.g. 16 GB cards report ~15.9 GiB, 32 GB RAM reports ~30.9 GiB).
    pub const fn min_vram_gb(self) -> f64 {
        match self {
            Tier::Low => 0.0,
            Tier::Medium => 7.0,
            Tier::High => 11.0,
            Tier::Ultra => 15.0,
        }
    }

    pub const fn min_ram_gb(self) -> f64 {
        match self {
            Tier::Low => 0.0,
            Tier::Medium => 15.0,
            Tier::High => 15.0,
            Tier::Ultra => 30.0,
        }
    }

    /// Marketing-rounded requirement numbers shown in the UI.
    pub const fn display_min_vram_gb(self) -> u32 {
        match self {
            Tier::Low => 0,
            Tier::Medium => 8,
            Tier::High => 12,
            Tier::Ultra => 16,
        }
    }

    pub const fn display_min_ram_gb(self) -> u32 {
        match self {
            Tier::Low => 0,
            Tier::Medium => 16,
            Tier::High => 16,
            Tier::Ultra => 32,
        }
    }

    pub const fn console(self) -> &'static str {
        match self {
            Tier::Low | Tier::Medium => "series-s",
            Tier::High | Tier::Ultra => "series-x",
        }
    }

    pub const fn resolution(self) -> &'static str {
        match self {
            Tier::Low | Tier::Medium => "1920x1080",
            Tier::High => "2560x1440",
            Tier::Ultra => DEFAULT,
        }
    }

    pub const fn upscaler_mode(self) -> &'static str {
        match self {
            Tier::Low => "performance",
            Tier::Medium => "balanced",
            Tier::High | Tier::Ultra => "quality",
        }
    }

    pub const fn frame_generation(self) -> &'static str {
        match self {
            Tier::Low => "off",
            Tier::Medium | Tier::High | Tier::Ultra => "2x",
        }
    }

    pub const fn texture_detail(self) -> &'static str {
        match self {
            Tier::Low => "2 levels down",
            Tier::Medium | Tier::High | Tier::Ultra => DEFAULT,
        }
    }
}

#[derive(Clone, Debug, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct TierSpec {
    pub id: &'static str,
    pub label: &'static str,
    pub rank: u8,
    pub min_vram_gb: u32,
    pub min_ram_gb: u32,
    pub console: &'static str,
    pub resolution: &'static str,
    pub upscaler_mode: &'static str,
    pub frame_generation: &'static str,
    pub texture_detail: &'static str,
}

pub fn tier_specs() -> Vec<TierSpec> {
    Tier::ALL
        .iter()
        .map(|&tier| TierSpec {
            id: tier.id(),
            label: tier.label(),
            rank: tier as u8,
            min_vram_gb: tier.display_min_vram_gb(),
            min_ram_gb: tier.display_min_ram_gb(),
            console: tier.console(),
            resolution: tier.resolution(),
            upscaler_mode: tier.upscaler_mode(),
            frame_generation: tier.frame_generation(),
            texture_detail: tier.texture_detail(),
        })
        .collect()
}

/// Highest graphics tier unlocked by the machine's VRAM and RAM (in GiB).
pub fn max_unlocked_tier(vram_gb: f64, ram_gb: f64) -> Tier {
    if vram_gb >= Tier::Ultra.min_vram_gb() && ram_gb >= Tier::Ultra.min_ram_gb() {
        Tier::Ultra
    } else if vram_gb >= Tier::High.min_vram_gb() && ram_gb >= Tier::High.min_ram_gb() {
        Tier::High
    } else if vram_gb >= Tier::Medium.min_vram_gb() && ram_gb >= Tier::Medium.min_ram_gb() {
        Tier::Medium
    } else {
        Tier::Low
    }
}

/// Resolves the effective tier, clamping to `max` whenever `override_enabled` is false.
pub fn resolve_tier(requested: &str, max: Tier, override_enabled: bool) -> Tier {
    let chosen = Tier::from_id(requested).unwrap_or(max);
    if override_enabled {
        chosen
    } else if chosen > max {
        max
    } else {
        chosen
    }
}

/// Applies a tier's locked graphics & engine launch options onto `launch`.
/// Preserves non-graphics preferences (language, DualSense, auto-minimize, skip-intro, overlay HUD).
pub fn apply_to_launch(tier: Tier, launch: &mut LaunchOptions) {
    launch.graphics_preset = tier.id().to_owned();
    launch.console = tier.console().to_owned();
    launch.resolution = tier.resolution().to_owned();
    launch.rt = "hardware".to_owned();
    launch.async_compute = true;
    launch.allow_tearing = true;
    launch.vsync = false;
    launch.subrender_workers = 8;
    launch.lazy_pipelines = false;
    launch.ultrawide = false;
    launch.weather_fix = false;
    launch.stream_budget = None;
    launch.card_budget = None;
    launch.kept_mips_mb = None;
    launch.mip_bias = None;
    launch.dstorage_cache_gb = None;
    launch.dlss_preset = DEFAULT.to_owned();
    launch.dlss_int8 = "off".to_owned();
    launch.use_mfg_unlocker = false;
}

/// Exact `settings.ini` values enforced for `tier` (every other non-launch setting is reset to `default`).
pub fn enforced_settings(tier: Tier) -> Values {
    let mut values = Values::new();
    for def in SETTINGS.iter().filter(|d| !d.at_launch() && !d.ini_only()) {
        values.insert(def.key.to_owned(), DEFAULT.to_owned());
    }
    values.insert("first_person".into(), "off".into());
    values.insert("frame_rate".into(), "60".into());
    values.insert("upscaler".into(), "fsr".into());
    values.insert("upscaler_mode".into(), tier.upscaler_mode().into());
    values.insert("frame_generation".into(), tier.frame_generation().into());
    // Auto: XeSS where its files are (`process::xess_generates`), else FSR.
    values.insert("frame_generator".into(), DEFAULT.into());
    values.insert("anti_lag".into(), "off".into());
    values.insert("reflex".into(), "off".into());
    values.insert("texture_detail".into(), tier.texture_detail().into());
    values
}

/// Parses an AMD Adrenalin version string such as `"26.11.2"` or `"26.11.2.1"` into `(major, minor, patch)`.
pub fn parse_amd_driver_version(raw: &str) -> Option<(u32, u32, u32)> {
    let trimmed = raw.trim();
    if trimmed.is_empty() {
        return None;
    }
    let mut nums = trimmed
        .split('.')
        .map(|part| {
            let digits: String = part.chars().take_while(|c| c.is_ascii_digit()).collect();
            digits.parse::<u32>().ok()
        });
    let major = nums.next()??;
    let minor = nums.next()??;
    let patch = nums.next().flatten().unwrap_or(0);
    Some((major, minor, patch))
}

pub fn amd_driver_meets_minimum(raw: &str) -> bool {
    parse_amd_driver_version(raw).is_some_and(|ver| ver >= MIN_AMD_DRIVER)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn tier_thresholds_match_real_hardware_reports() {
        // 24 GB RX 7900 XTX + 32 GB RAM (reports ~30.88 GiB)
        assert_eq!(max_unlocked_tier(23.9, 30.88), Tier::Ultra);
        // 16 GB card + 32 GB RAM
        assert_eq!(max_unlocked_tier(15.9, 31.5), Tier::Ultra);
        // 16 GB card + 16 GB RAM -> cannot unlock Ultra, unlocks High
        assert_eq!(max_unlocked_tier(15.9, 15.8), Tier::High);
        // 12 GB card + 16 GB RAM -> High
        assert_eq!(max_unlocked_tier(11.9, 15.8), Tier::High);
        // 8 GB card + 16 GB RAM -> Medium
        assert_eq!(max_unlocked_tier(7.9, 15.8), Tier::Medium);
        // 8 GB card + 8 GB RAM -> Low
        assert_eq!(max_unlocked_tier(7.9, 7.8), Tier::Low);
        // 6 GB card + 32 GB RAM -> Low
        assert_eq!(max_unlocked_tier(5.9, 31.5), Tier::Low);
    }

    #[test]
    fn resolve_tier_clamps_without_override_and_allows_with_override() {
        assert_eq!(resolve_tier("ultra", Tier::Medium, false), Tier::Medium);
        assert_eq!(resolve_tier("low", Tier::Medium, false), Tier::Low);
        assert_eq!(resolve_tier("ultra", Tier::Medium, true), Tier::Ultra);
        assert_eq!(resolve_tier("", Tier::High, false), Tier::High);
    }

    #[test]
    fn amd_driver_version_comparison() {
        assert_eq!(parse_amd_driver_version("26.11.2"), Some((26, 11, 2)));
        assert_eq!(parse_amd_driver_version("26.11"), Some((26, 11, 0)));
        assert!(amd_driver_meets_minimum("26.11.2"));
        assert!(amd_driver_meets_minimum("26.12.1"));
        assert!(amd_driver_meets_minimum("27.1.1"));
        assert!(!amd_driver_meets_minimum("26.11.1"));
        assert!(!amd_driver_meets_minimum("26.10.2"));
        assert!(!amd_driver_meets_minimum("25.12.1"));
        assert!(!amd_driver_meets_minimum(""));
    }

    #[test]
    fn enforced_settings_match_baseline_for_ultra() {
        let vals = enforced_settings(Tier::Ultra);
        assert_eq!(vals.get("frame_rate").map(String::as_str), Some("60"));
        assert_eq!(vals.get("upscaler").map(String::as_str), Some("fsr"));
        assert_eq!(vals.get("upscaler_mode").map(String::as_str), Some("quality"));
        assert_eq!(vals.get("frame_generation").map(String::as_str), Some("2x"));
        assert_eq!(vals.get("frame_generator").map(String::as_str), Some(DEFAULT));
        assert_eq!(vals.get("anti_lag").map(String::as_str), Some("off"));
        assert_eq!(vals.get("reflex").map(String::as_str), Some("off"));
        assert_eq!(vals.get("texture_detail").map(String::as_str), Some("default"));
    }
}
