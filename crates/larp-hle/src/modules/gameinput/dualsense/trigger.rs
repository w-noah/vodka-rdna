//! The PS5 build's trigger effects as the title builds them, and the
//! DualSense's 11 bytes for each.
//!
//! The kinds and their values are the PS5 build's (its effect handler
//! `0x1685c30` in the eboot): kind 2 resets a trigger (mode 0, off), kinds
//! 3, 4, 5, 7, 8 and 9 are `scePadSetTriggerEffect` modes 1 to 6 (feedback,
//! weapon, vibration, multiple-position feedback, slope feedback,
//! multiple-position vibration) with the parameter bytes in that order;
//! kind 6 the PS5 ignores. Target 2 is L2, target 3 R2. The PS5 objects hold
//! the bytes from +0xc, the Xbox build's the same bytes from +0x10.

/// A trigger effect, as the title describes it (the PS5 build's modes).
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub(super) enum Trigger {
    Off,
    /// Resistance from `position` (0-9) on, `strength` 1-8.
    Feedback {
        position: u8,
        strength: u8,
    },
    /// Resistance between `start` (2-7) and `end` (start+1..=8) that gives way.
    Weapon {
        start: u8,
        end: u8,
        strength: u8,
    },
    /// Vibration from `position` (0-9) on.
    Vibration {
        position: u8,
        amplitude: u8,
        frequency: u8,
    },
    /// Resistance per zone, 0-8 each.
    MultiFeedback([u8; 10]),
    /// Vibration per zone, amplitude 0-8 each, at `frequency` Hz.
    MultiVibration {
        frequency: u8,
        amplitudes: [u8; 10],
    },
    /// Resistance rising (or falling) from `start` to `end`.
    Slope {
        start: u8,
        end: u8,
        start_strength: u8,
        end_strength: u8,
    },
}

/// The pad's release of a trigger: no effect.
pub(super) const OFF: [u8; 11] = [0x05, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0];

/// The controller's 11 bytes for `effect`, as the PS5's pad library makes
/// them from a `scePadSetTriggerEffect` mode and its parameters (the forms
/// and checks of Nielk1's TriggerEffectGenerator, which follows that
/// library). `None` when a parameter is out of range: the library rejects
/// such an effect rather than clamping it, so the trigger keeps what it had.
pub(super) fn encode(effect: Trigger) -> Option<[u8; 11]> {
    // Zones with a level 1-8, as a zone mask and 3 bits (level - 1) each.
    let zones = |mode: u8, levels: &[u8; 10], frequency: u8| {
        let (mut active, mut packed) = (0u16, 0u32);
        for (i, &level) in levels.iter().enumerate() {
            if level > 0 {
                active |= 1 << i;
                packed |= u32::from((level - 1) & 7) << (3 * i);
            }
        }
        let mut out = [0u8; 11];
        out[0] = mode;
        out[1..3].copy_from_slice(&active.to_le_bytes());
        out[3..7].copy_from_slice(&packed.to_le_bytes());
        out[9] = frequency;
        out
    };
    let from = |position: u8, level: u8| {
        let mut levels = [0u8; 10];
        for z in levels.iter_mut().skip(usize::from(position)) {
            *z = level;
        }
        levels
    };
    Some(match effect {
        Trigger::Off => OFF,
        Trigger::Feedback { position, strength } => {
            if position > 9 || strength > 8 {
                return None;
            }
            if strength == 0 {
                OFF
            } else {
                zones(0x21, &from(position, strength), 0)
            }
        }
        Trigger::Weapon {
            start,
            end,
            strength,
        } => {
            if !(2..=7).contains(&start) || end > 8 || end <= start || strength > 8 {
                return None;
            }
            if strength == 0 {
                OFF
            } else {
                let mut out = [0u8; 11];
                out[0] = 0x25;
                out[1..3].copy_from_slice(&((1u16 << start) | (1u16 << end)).to_le_bytes());
                out[3] = (strength - 1) & 7;
                out
            }
        }
        Trigger::Vibration {
            position,
            amplitude,
            frequency,
        } => {
            if position > 9 || amplitude > 8 {
                return None;
            }
            if amplitude == 0 || frequency == 0 {
                OFF
            } else {
                zones(0x26, &from(position, amplitude), frequency)
            }
        }
        Trigger::MultiFeedback(levels) => {
            if levels.iter().any(|&l| l > 8) {
                return None;
            }
            if levels.iter().all(|&l| l == 0) {
                OFF
            } else {
                zones(0x21, &levels, 0)
            }
        }
        Trigger::MultiVibration {
            frequency,
            amplitudes,
        } => {
            if frequency == 0 {
                OFF
            } else if amplitudes.iter().any(|&a| a > 8) {
                return None;
            } else if amplitudes.iter().all(|&a| a == 0) {
                OFF
            } else {
                zones(0x26, &amplitudes, frequency)
            }
        }
        Trigger::Slope {
            start,
            end,
            start_strength,
            end_strength,
        } => {
            if start > 8
                || end > 9
                || end <= start
                || !(1..=8).contains(&start_strength)
                || !(1..=8).contains(&end_strength)
            {
                return None;
            }
            let slope = (f32::from(end_strength) - f32::from(start_strength)) / f32::from(end - start);
            let mut levels = [0u8; 10];
            for (x, z) in levels.iter_mut().enumerate().skip(usize::from(start)) {
                let x = x as u8;
                *z = if x <= end {
                    // C#'s Math.Round: to the nearest, halves to even.
                    f64::from(f32::from(start_strength) + slope * f32::from(x - start))
                        .round_ties_even() as u8
                } else {
                    end_strength
                };
            }
            zones(0x21, &levels, 0)
        }
    })
}

/// The trigger effect of `kind` with the values `v` (the object from +0x10),
/// `None` for a kind that is not a trigger's.
pub(super) fn decode(kind: i32, v: &[u8; 16]) -> Option<Trigger> {
    Some(match kind {
        2 => Trigger::Off,
        3 => Trigger::Feedback {
            position: v[0],
            strength: v[1],
        },
        4 => Trigger::Weapon {
            start: v[0],
            end: v[1],
            strength: v[2],
        },
        5 => Trigger::Vibration {
            position: v[0],
            amplitude: v[1],
            frequency: v[2],
        },
        7 => Trigger::MultiFeedback(v[..10].try_into().unwrap()),
        8 => Trigger::Slope {
            start: v[0],
            end: v[1],
            start_strength: v[2],
            end_strength: v[3],
        },
        9 => Trigger::MultiVibration {
            frequency: v[0],
            amplitudes: v[1..11].try_into().unwrap(),
        },
        _ => return None,
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn trigger_encodings() {
        assert_eq!(encode(Trigger::Off), Some([5, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]));
        // Weapon from 2 to 6 at full strength: the bytes tested on a pad.
        assert_eq!(
            encode(Trigger::Weapon { start: 2, end: 6, strength: 8 }),
            Some([0x25, 0x44, 0x00, 0x07, 0, 0, 0, 0, 0, 0, 0])
        );
        // Vibration from zone 4, amplitude 8, 30 Hz: zones 4-9, 7 in each.
        let v = encode(Trigger::Vibration { position: 4, amplitude: 8, frequency: 30 }).unwrap();
        let force: u32 = (4..10).map(|z| 7u32 << (3 * z)).sum();
        assert_eq!(v[..3], [0x26, 0xf0, 0x03]);
        assert_eq!(u32::from_le_bytes(v[3..7].try_into().unwrap()), force);
        assert_eq!(v[9], 30);
        // Feedback from zone 5 at strength 3.
        let f = encode(Trigger::Feedback { position: 5, strength: 3 }).unwrap();
        assert_eq!(f[0], 0x21);
        assert_eq!(u16::from_le_bytes([f[1], f[2]]), 0b11_1110_0000);
        assert_eq!(
            u32::from_le_bytes(f[3..7].try_into().unwrap()),
            (5..10).map(|z| 2u32 << (3 * z)).sum()
        );
        let m = encode(Trigger::MultiFeedback([0, 0, 0, 0, 0, 0, 2, 3, 2, 2])).unwrap();
        assert_eq!(u16::from_le_bytes([m[1], m[2]]), 0b11_1100_0000);
        assert_eq!(encode(Trigger::MultiFeedback([0; 10])).unwrap()[0], 0x05);
        let mv = encode(Trigger::MultiVibration {
            frequency: 40,
            amplitudes: [0, 0, 0, 0, 0, 0, 0, 2, 8, 0],
        })
        .unwrap();
        assert_eq!(mv[..3], [0x26, 0x80, 0x01]);
        assert_eq!(u32::from_le_bytes(mv[3..7].try_into().unwrap()), (1 << 21) | (7 << 24));
        assert_eq!(mv[9], 40);
        assert_eq!(
            encode(Trigger::MultiVibration { frequency: 0, amplitudes: [8; 10] }).unwrap()[0],
            0x05
        );
    }

    #[test]
    fn out_of_range_effects_are_rejected_not_clamped() {
        assert_eq!(encode(Trigger::Weapon { start: 1, end: 6, strength: 8 }), None);
        assert_eq!(encode(Trigger::Weapon { start: 2, end: 9, strength: 8 }), None);
        assert_eq!(encode(Trigger::Weapon { start: 5, end: 5, strength: 8 }), None);
        assert_eq!(encode(Trigger::Weapon { start: 2, end: 6, strength: 9 }), None);
        assert_eq!(encode(Trigger::Feedback { position: 10, strength: 3 }), None);
        assert_eq!(encode(Trigger::Feedback { position: 3, strength: 9 }), None);
        assert_eq!(
            encode(Trigger::Vibration { position: 0, amplitude: 9, frequency: 30 }),
            None
        );
        assert_eq!(encode(Trigger::MultiFeedback([9, 0, 0, 0, 0, 0, 0, 0, 0, 0])), None);
        assert_eq!(
            encode(Trigger::Slope { start: 0, end: 7, start_strength: 0, end_strength: 8 }),
            None
        );
        // Zero strength (or no frequency) is off, not an error.
        assert_eq!(encode(Trigger::Weapon { start: 2, end: 6, strength: 0 }).unwrap()[0], 0x05);
        assert_eq!(
            encode(Trigger::Vibration { position: 0, amplitude: 4, frequency: 0 }).unwrap()[0],
            0x05
        );
    }

    #[test]
    fn slopes_round_halves_to_even() {
        // 1 to 4 over zones 0-2: 1, 2.5, 4 -> 1, 2, 4 (half to even), then 4.
        let s = encode(Trigger::Slope { start: 0, end: 2, start_strength: 1, end_strength: 4 }).unwrap();
        let packed = u32::from_le_bytes(s[3..7].try_into().unwrap());
        let level = |z: u32| ((packed >> (3 * z)) & 7) + 1;
        assert_eq!((level(0), level(1), level(2), level(3), level(9)), (1, 2, 4, 4, 4));
        // 1 to 8 over zones 0-7 covers every zone.
        let s = encode(Trigger::Slope { start: 0, end: 7, start_strength: 1, end_strength: 8 }).unwrap();
        assert_eq!(u16::from_le_bytes([s[1], s[2]]), 0x3ff);
        assert_eq!(s[3] & 7, 0);
    }

    #[test]
    fn title_kinds_decode() {
        let mut v = [0u8; 16];
        v[..3].copy_from_slice(&[2, 6, 8]);
        assert_eq!(decode(4, &v), Some(Trigger::Weapon { start: 2, end: 6, strength: 8 }));
        let mut mv = [0u8; 16];
        mv[0] = 30;
        mv[8] = 4;
        mv[9] = 8;
        assert_eq!(
            decode(9, &mv),
            Some(Trigger::MultiVibration { frequency: 30, amplitudes: [0, 0, 0, 0, 0, 0, 0, 4, 8, 0] })
        );
        assert_eq!(decode(2, &v), Some(Trigger::Off));
        assert_eq!(decode(0, &v), None);
        assert_eq!(decode(6, &v), None);
    }
}
