//! Samplers as the host describes them, from the console's sampler
//! description (`CreateSamplerX`), which names the hardware's sampler
//! fields. (Immediate samplers in shader code come decoded with the
//! translation.)

use std::sync::OnceLock;

use windows::Win32::Graphics::Direct3D12::*;

fn mip_bias_offset() -> f32 {
    static AUTO: OnceLock<bool> = OnceLock::new();
    // When `LARP_MIP_BIAS` is explicitly set, `crate::mip_bias::adjust` applies
    // it to all samplers (DLSS/FSR/XeSS); return 0.0 here so DLSS never gets
    // double-biased. When unset, DLSS's automatic `log2(ratio) - 1.0` is only
    // added while the title's secondary bias is left out: that word already
    // holds the title's own upscaler bias, and the two together sampled about
    // two levels too sharp (shimmer and moire).
    let auto = *AUTO.get_or_init(|| {
        std::env::var("LARP_MIP_BIAS")
            .ok()
            .is_none_or(|v| v.trim().is_empty())
            && !secondary_bias_on()
    });
    if !auto {
        return 0.0;
    }
    let Some(ratio) = crate::dlss::render_ratio() else { return 0.0 };
    ratio.log2() - 1.0
}

/// The fields both forms share.
#[derive(Debug, Clone, Copy, PartialEq)]
struct Fields {
    /// Point 0, bilinear 1, anisotropic point 2, anisotropic bilinear 3.
    mag: u32,
    min: u32,
    /// None 0, point 1, linear 2.
    mip: u32,
    /// Plain 0, minimum 1, maximum 2.
    mode: u32,
    /// Host address modes.
    address: [u32; 3],
    anisotropy: u32,
    /// Host comparison function.
    compare: u32,
    min_lod: f32,
    max_lod: f32,
    bias: f32,
    border: [f32; 4],
}

impl Fields {
    fn host(&self, mip_bias_offset: impl FnOnce() -> f32) -> D3D12_SAMPLER_DESC {
        let linear = |f: u32| u32::from(f == 1 || f == 3);
        let aniso = self.mag >= 2 || self.min >= 2;
        // The console compares when the instruction says so, with the
        // sampler's function; the host needs a comparison sampler for that.
        // A sampler given a real test (less ... greater-or-equal) is one;
        // never, always and none are plain samplers.
        const LESS: u32 = 2;
        const GREATER_EQUAL: u32 = 7;
        let compares = (LESS..=GREATER_EQUAL).contains(&self.compare);
        let reduction = match self.mode {
            1 => 2,
            2 => 3,
            _ => u32::from(compares),
        };
        let filter = if aniso {
            0x55
        } else {
            linear(self.min) << 4 | linear(self.mag) << 2 | u32::from(self.mip == 2)
        };
        let mut bias = self.bias;
        if reduction == 0
            && self.compare < LESS
            && self.mip != 0
            && self.min_lod < self.max_lod
            && (aniso || linear(self.min) != 0 || linear(self.mag) != 0)
        {
            let offset = mip_bias_offset();
            if offset != 0.0 {
                bias = (bias + offset).clamp(D3D12_MIP_LOD_BIAS_MIN, D3D12_MIP_LOD_BIAS_MAX);
            }
        }
        D3D12_SAMPLER_DESC {
            Filter: D3D12_FILTER((reduction << 7 | filter) as i32),
            AddressU: D3D12_TEXTURE_ADDRESS_MODE(self.address[0] as i32),
            AddressV: D3D12_TEXTURE_ADDRESS_MODE(self.address[1] as i32),
            AddressW: D3D12_TEXTURE_ADDRESS_MODE(self.address[2] as i32),
            MipLODBias: bias,
            MaxAnisotropy: if aniso {
                raised(self.anisotropy.clamp(1, 16), true, anisotropy_floor())
            } else {
                1
            },
            ComparisonFunc: D3D12_COMPARISON_FUNC(self.compare.max(1) as i32),
            BorderColor: self.border,
            MinLOD: self.min_lod,
            // Without a mip filter the console samples mip 0 only.
            MaxLOD: if self.mip == 0 {
                self.min_lod
            } else {
                self.max_lod
            },
        }
    }
}

/// `LARP_SECONDARY_BIAS=0` (or `off`) leaves out the title's secondary bias
/// (word 12), as before; on unless so set.
fn secondary_bias_on() -> bool {
    static ON: OnceLock<bool> = OnceLock::new();
    *ON.get_or_init(|| {
        let off = std::env::var("LARP_SECONDARY_BIAS")
            .is_ok_and(|v| matches!(v.trim().to_ascii_lowercase().as_str(), "0" | "off" | "false" | "no"));
        if off {
            tracing::info!("samplers: the title's secondary level bias is left out (LARP_SECONDARY_BIAS=0)");
        }
        !off
    })
}

/// Says each new pair of the title's two biases with what the host takes for
/// them (the first 16): the upscaler's is the second (`level_bias`).
fn note_bias(first: f32, second: f32, bias: f32) {
    use std::sync::Mutex;
    static SEEN: Mutex<Vec<(u32, u32)>> = Mutex::new(Vec::new());
    let key = (first.to_bits(), second.to_bits());
    let mut seen = SEEN.lock().unwrap_or_else(|e| e.into_inner());
    if seen.len() < 16 && !seen.contains(&key) {
        seen.push(key);
        tracing::info!(first, second, host = bias, "samplers: the title's level bias (its upscaler's is the second)");
    }
}

/// The title's level bias as the host takes it: words 11 and 12 (see
/// [`level_bias`]), the second left out under `LARP_SECONDARY_BIAS=0`.
pub(crate) fn title_bias(words: &[u32; 27]) -> f32 {
    let second = if secondary_bias_on() { f32::from_bits(words[12]) } else { 0.0 };
    level_bias(f32::from_bits(words[11]), second)
}

/// The host's level bias for the console description's two, its LOD bias
/// (word 11) and its secondary LOD bias (word 12): their sum, within what
/// the host takes.
///
/// The console's sampler has both: `LOD_BIAS` (signed 5.8) and
/// `LOD_BIAS_SEC` (signed 1.4), each added to the computed level. The
/// second holds no more than -2 to 1.9375, so a larger one stops there as
/// the hardware's field does. A word that is no number is no bias.
///
/// The second is where the title puts the bias of its upscaler (-1.58 at
/// two thirds, -2 at half). Left out, every texture is sampled as the
/// render size would sample it, not the output's. From SousaTrashBin/larp
/// 6827d49.
///
/// A negative second (the upscaler's) is eased toward `0.0` by
/// [`texture_bias_offset`], never past it, so textures keep the output's
/// sharpness without fine-pattern moire and shimmer.
fn level_bias(first: f32, second: f32) -> f32 {
    let number = |v: f32| if v.is_finite() { v } else { 0.0 };
    let second = number(second).clamp(SECOND.0, SECOND.1);
    let offset = if second < 0.0 { texture_bias_offset(second) } else { 0.0 };
    level_bias_with_offset(first, second, offset)
}

/// `LOD_BIAS_SEC`'s range: six bits, four of them fraction.
const SECOND: (f32, f32) = (-2.0, 31.0 / 16.0);

/// [`level_bias`] with the easing `offset` given.
fn level_bias_with_offset(first: f32, second: f32, offset: f32) -> f32 {
    let number = |v: f32| if v.is_finite() { v } else { 0.0 };
    let second = number(second).clamp(SECOND.0, SECOND.1);
    let second = if second < 0.0 { (second + offset).min(0.0) } else { second };
    let sum = number(first) + second;
    sum.clamp(D3D12_MIP_LOD_BIAS_MIN, D3D12_MIP_LOD_BIAS_MAX)
}

/// `LARP_TEXTURE_BIAS`: how far the upscaler's negative bias is eased toward
/// 0. Unset or `auto`: [`auto_offset`]. A number from 0 to 2: that much; `0`
/// (or `off`) keeps the title's bias as it is. From larp-more-better v0.6.3
/// (`texture_bias`, GPL-3.0-or-later).
fn texture_bias_offset(second: f32) -> f32 {
    static FIXED: OnceLock<Option<f32>> = OnceLock::new();
    let fixed = *FIXED.get_or_init(|| {
        let fixed = parse_texture_bias(std::env::var("LARP_TEXTURE_BIAS").ok().as_deref());
        match fixed {
            Some(v) => tracing::info!("samplers: the upscaler's texture bias is eased by {v} (LARP_TEXTURE_BIAS)"),
            None => tracing::info!("samplers: the upscaler's texture bias is eased automatically (LARP_TEXTURE_BIAS=auto)"),
        }
        fixed
    });
    fixed.unwrap_or_else(|| auto_offset(second))
}

/// `LARP_TEXTURE_BIAS` as read: `None` for auto (unset, empty, `auto` or
/// unreadable), else the offset within 0 to 2.
fn parse_texture_bias(text: Option<&str>) -> Option<f32> {
    let text = text?.trim();
    if matches!(text.to_ascii_lowercase().as_str(), "off" | "false" | "no") {
        return Some(0.0);
    }
    text.parse::<f32>().ok().filter(|v| v.is_finite()).map(|v| v.clamp(0.0, 2.0))
}

/// The least the automatic easing gives: Quality's.
const QUALITY_OFFSET: f32 = 0.58;

/// The automatic easing for the title's upscaler bias `second`. The title
/// writes `log2(scale) - 1` there, so `-(second + 1)` is how many levels the
/// render size is under the output's: eased one for one up to one level,
/// then gently, and never under [`QUALITY_OFFSET`], so native-resolution
/// anti-aliasing and Ultra Quality sample no sharper than Quality does.
fn auto_offset(second: f32) -> f32 {
    let x = (-(second + 1.0)).max(0.0);
    let v = if x <= 1.0 { x } else { 1.0 + (x - 1.0) * (0.25 / 0.585) };
    ((v * 100.0).round() / 100.0).max(QUALITY_OFFSET)
}

/// The console's sampler description (27 words): flags, magnification,
/// minification, mip and depth filters, filter mode, three address modes,
/// minimum and maximum LOD, LOD bias, secondary bias, anisotropy, its bias
/// and threshold, comparison, border color, then tuning words.
pub(crate) fn console(words: &[u32; 27]) -> D3D12_SAMPLER_DESC {
    let f = |i: usize| f32::from_bits(words[i]);
    Fields {
        mag: words[1],
        min: words[2],
        mip: words[3],
        mode: words[5],
        address: [words[6], words[7], words[8]],
        min_lod: f(9),
        max_lod: f(10),
        bias: {
            let bias = title_bias(words);
            note_bias(f(11), f(12), bias);
            bias
        },
        anisotropy: words[13],
        compare: words[16],
        border: [f(17), f(18), f(19), f(20)],
    }
    .host(mip_bias_offset)
}

#[cfg(test)]
mod tests {
    use super::Fields;

    #[test]
    fn bias_only_changes_mipmapped_texture_filters() {
        let linear = Fields {
            mag: 1,
            min: 1,
            mip: 2,
            mode: 0,
            address: [1; 3],
            anisotropy: 8,
            compare: 1,
            min_lod: 0.0,
            max_lod: 8.0,
            bias: 0.5,
            border: [0.0; 4],
        };
        let offset = || -1.5;
        assert_eq!(linear.host(offset).MipLODBias, -1.0);
        assert_eq!(Fields { min: 3, ..linear }.host(offset).MipLODBias, -1.0);
        for excluded in [
            Fields { compare: 2, ..linear },
            Fields { mode: 1, ..linear },
            Fields { mode: 2, ..linear },
            Fields { mip: 0, ..linear },
            Fields { max_lod: 0.0, ..linear },
            Fields { mag: 0, min: 0, ..linear },
        ] {
            assert_eq!(excluded.host(offset).MipLODBias, linear.bias);
        }
    }

    /// A console description with these two bias words and nothing else.
    fn described(first: f32, second: f32) -> [u32; 27] {
        let mut words = [0u32; 27];
        words[11] = first.to_bits();
        words[12] = second.to_bits();
        words
    }

    #[test]
    fn the_secondary_bias_reaches_the_host_sampler() {
        use super::level_bias_with_offset as with;
        // With no easing: as the title writes its upscaler's bias.
        assert_eq!(with(0.0, -2.0, 0.0), -2.0);
        assert_eq!(with(0.0, -1.585, 0.0), -1.585);
        assert_eq!(with(0.0, 0.0, 0.0), 0.0);
        assert_eq!(with(0.5, 0.0, 0.0), 0.5);
        assert_eq!(with(0.5, -1.5, 0.0), -1.0);
        // A description with no secondary bias is never eased.
        use super::title_bias;
        assert_eq!(title_bias(&described(0.0, 0.0)), 0.0);
        assert_eq!(title_bias(&described(0.5, 0.0)), 0.5);
    }

    #[test]
    fn the_upscalers_bias_is_eased_toward_zero() {
        use super::{QUALITY_OFFSET, auto_offset, level_bias_with_offset as with};
        // Quality (2/3), DLAA (1), Balanced (0.58), Performance (1/2), Ultra Performance (1/3).
        assert_eq!(auto_offset((2.0f32 / 3.0).log2() - 1.0), QUALITY_OFFSET);
        assert_eq!(auto_offset(-1.585), 0.59);
        assert_eq!(auto_offset(-1.0), QUALITY_OFFSET);
        assert_eq!(auto_offset(-1.79), 0.79);
        assert_eq!(auto_offset(-2.0), 1.0);
        assert_eq!(auto_offset(-2.585), 1.25);
        assert!((with(0.0, -1.585, auto_offset(-1.585)) - -0.995).abs() < 1e-5);
        assert_eq!(with(0.0, -2.0, auto_offset(-2.0)), -1.0);
        // Never past 0, and a positive second is left alone.
        assert_eq!(with(0.0, -0.5, 1.25), 0.0);
        assert_eq!(with(0.0, 0.5, 1.0), 0.5);
    }

    #[test]
    fn native_and_ultra_quality_sample_no_sharper_than_quality() {
        use super::{auto_offset, level_bias_with_offset as with};
        // The level sampled relative to the output's own.
        let on_screen = |scale: f32| {
            let second = scale.log2() - 1.0;
            with(0.0, second, auto_offset(second)) - scale.log2()
        };
        let quality = on_screen(2.0 / 3.0);
        assert!((quality - -0.42).abs() < 0.01, "{quality}");
        for scale in [1.0, 0.77, 0.7] {
            assert!((on_screen(scale) - quality).abs() < 0.01, "{scale}");
        }
        assert!(on_screen(0.5) > quality);
    }

    #[test]
    fn the_texture_bias_switch_reads_auto_or_an_offset() {
        use super::parse_texture_bias as parse;
        for auto in [None, Some(""), Some("auto"), Some("AUTO"), Some("nonsense")] {
            assert_eq!(parse(auto), None, "{auto:?}");
        }
        assert_eq!(parse(Some("off")), Some(0.0));
        assert_eq!(parse(Some("0")), Some(0.0));
        assert_eq!(parse(Some(" 0.75 ")), Some(0.75));
        assert_eq!(parse(Some("5")), Some(2.0));
        assert_eq!(parse(Some("-1")), Some(0.0));
    }

    #[test]
    fn a_bias_stays_within_what_the_hardware_and_the_host_take() {
        use super::level_bias_with_offset as with;
        // The second stops at its field's ends.
        assert_eq!(with(0.0, -2.585, 0.0), -2.0);
        assert_eq!(with(0.0, 3.0, 0.0), 1.9375);
        // The sum stops at the host's.
        assert_eq!(with(-15.0, -2.0, 0.0), -16.0);
        assert_eq!(with(15.0, 1.0, 0.0), 15.99);
        // A word that is no number is none.
        assert_eq!(with(f32::NAN, -2.0, 0.0), -2.0);
        assert_eq!(with(0.5, f32::INFINITY, 0.0), 0.5);
    }
}

/// `LARP_ANISOTROPY=<2..16>`: samplers the title made anisotropic filter at
/// this level at least (the console build asks for 2x to 8x): sharper ground
/// and road textures at flat angles; other samplers stay as they are. Unset:
/// 16 on an AMD host, the title's levels elsewhere; `0` or `off` keeps the
/// title's levels. From SousaTrashBin/larp a46b0a1 (larp-winner b615502).
pub(crate) fn anisotropy_floor() -> Option<u32> {
    static FLOOR: OnceLock<Option<u32>> = OnceLock::new();
    *FLOOR.get_or_init(|| {
        let text = std::env::var("LARP_ANISOTROPY").ok();
        let floor = match text.as_deref() {
            None => larp_shader::emit::host_is_amd().then_some(16),
            text => parse_floor(text),
        };
        if let Some(n) = floor {
            tracing::info!("samplers: anisotropic ones filter at {n}x at least (LARP_ANISOTROPY)");
        }
        floor
    })
}

fn parse_floor(text: Option<&str>) -> Option<u32> {
    let n: u32 = text?.trim().trim_end_matches(['x', 'X']).parse().ok()?;
    (2..=16).contains(&n).then_some(n)
}

/// The level a sampler filters at on the host: the title's `level`, raised
/// to `floor` when the sampler is anisotropic (its filter says so and its
/// level is over 1).
pub(crate) fn raised(level: u32, anisotropic: bool, floor: Option<u32>) -> u32 {
    match floor {
        Some(n) if anisotropic && level > 1 => level.max(n).min(16),
        _ => level,
    }
}

#[cfg(test)]
mod anisotropy_tests {
    use super::{parse_floor, raised};

    #[test]
    fn the_switch_reads_a_level_from_2_to_16() {
        assert_eq!(parse_floor(None), None);
        assert_eq!(parse_floor(Some("16")), Some(16));
        assert_eq!(parse_floor(Some(" 8x ")), Some(8));
        for bad in ["", "0", "1", "17", "on", "off", "-4"] {
            assert_eq!(parse_floor(Some(bad)), None, "{bad}");
        }
    }

    #[test]
    fn only_anisotropic_samplers_are_raised_and_never_lowered() {
        assert_eq!(raised(4, true, None), 4);
        assert_eq!(raised(4, true, Some(16)), 16);
        assert_eq!(raised(2, true, Some(8)), 8);
        assert_eq!(raised(16, true, Some(8)), 16);
        assert_eq!(raised(1, true, Some(16)), 1);
        assert_eq!(raised(4, false, Some(16)), 4);
    }
}
