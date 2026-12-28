//! Unsigned integers below 2^320, with the few operations the calculators need (DEP-1).
//!
//! Five limbs hold the largest number that section 5 leads to within the limits: the
//! half-way test of a correlation compares numbers of up to 4 x 10^90, or 301 bits
//! (`DESIGN.md`). The code is written out limb by limb, so that it has no loop to prove.

/// The base of the limbs, 2^64.
const BASE: u128 = 1 << 64;
/// The bits of a double-width value that form its low limb.
const LOW: u128 = BASE - 1;

/// An unsigned integer below 2^320, in five 64-bit limbs, least significant first.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Wide {
    l0: u64,
    l1: u64,
    l2: u64,
    l3: u64,
    l4: u64,
}

impl Wide {
    /// Zero.
    pub const ZERO: Self = Self {
        l0: 0,
        l1: 0,
        l2: 0,
        l3: 0,
        l4: 0,
    };

    /// 2^128, the first number too large for `u128`.
    pub(crate) const TWO_POW_128: Self = Self {
        l0: 0,
        l1: 0,
        l2: 1,
        l3: 0,
        l4: 0,
    };

    /// Widens a `u128`.
    #[must_use]
    pub fn from_u128(value: u128) -> Self {
        Self {
            l0: (value & LOW) as u64,
            l1: (value / BASE) as u64,
            l2: 0,
            l3: 0,
            l4: 0,
        }
    }

    /// Returns the product, or `None` if it is 2^320 or more.
    ///
    /// ```
    /// use stats_core::wide::Wide;
    ///
    /// let big = Wide::from_u128(u128::MAX);
    /// let square = big.checked_mul(big);
    /// assert!(square.is_some());
    /// assert_eq!(square.and_then(|fourth| fourth.checked_mul(big)), None);
    /// ```
    #[must_use]
    pub fn checked_mul(self, other: Self) -> Option<Self> {
        // Horner's rule over the limbs of `other`, most significant first.
        let product = horner_step(Some(Self::ZERO), self, other.l4);
        let product = horner_step(product, self, other.l3);
        let product = horner_step(product, self, other.l2);
        let product = horner_step(product, self, other.l1);
        horner_step(product, self, other.l0)
    }

    /// Whether this number is no greater than `other`.
    #[must_use]
    pub fn at_most(self, other: Self) -> bool {
        // It is, exactly when `other - self` needs no borrow out of the top limb.
        let borrow = borrows(other.l0, self.l0, false);
        let borrow = borrows(other.l1, self.l1, borrow);
        let borrow = borrows(other.l2, self.l2, borrow);
        let borrow = borrows(other.l3, self.l3, borrow);
        !borrows(other.l4, self.l4, borrow)
    }
}

/// Whether `from - take`, less one more if a borrow came in, goes below zero.
fn borrows(from: u64, take: u64, borrowed: bool) -> bool {
    if borrowed { from <= take } else { from < take }
}

/// `acc + a * b + carry` as its low and high limbs. It is at most 2^128 - 1.
fn mac(acc: u64, a: u64, b: u64, carry: u64) -> (u64, u64) {
    let total = u128::from(a) * u128::from(b) + u128::from(acc) + u128::from(carry);
    ((total & LOW) as u64, (total / BASE) as u64)
}

/// `acc + a * digit` as its low 320 bits and the limb carried out of them.
fn add_row(acc: Wide, a: Wide, digit: u64) -> (Wide, u64) {
    let (l0, carry) = mac(acc.l0, a.l0, digit, 0);
    let (l1, carry) = mac(acc.l1, a.l1, digit, carry);
    let (l2, carry) = mac(acc.l2, a.l2, digit, carry);
    let (l3, carry) = mac(acc.l3, a.l3, digit, carry);
    let (l4, carry) = mac(acc.l4, a.l4, digit, carry);
    (Wide { l0, l1, l2, l3, l4 }, carry)
}

/// `acc * 2^64 + a * digit`, or `None` if that is 2^320 or more or `acc` is `None`.
fn horner_step(acc: Option<Wide>, a: Wide, digit: u64) -> Option<Wide> {
    // The refusal is passed on by hand: Aeneas has no model of `?` (`DESIGN.md`).
    match acc {
        Some(acc) if acc.l4 == 0 => {
            let shifted = Wide {
                l0: 0,
                l1: acc.l0,
                l2: acc.l1,
                l3: acc.l2,
                l4: acc.l3,
            };
            let (sum, carry) = add_row(shifted, a, digit);
            if carry == 0 { Some(sum) } else { None }
        }
        _ => None,
    }
}

#[cfg(test)]
mod tests {
    use super::Wide;

    const TOP: u64 = u64::MAX;

    fn limbs([l0, l1, l2, l3, l4]: [u64; 5]) -> Wide {
        Wide { l0, l1, l2, l3, l4 }
    }

    /// The number with only the given bit set.
    fn power(bit: usize) -> Wide {
        let mut words = [0; 5];
        words[bit / 64] = 1 << (bit % 64);
        limbs(words)
    }

    #[test]
    fn widens_a_u128_into_two_limbs() {
        assert_eq!(Wide::from_u128(0), Wide::ZERO);
        assert_eq!(Wide::from_u128((7 << 64) + 9), limbs([9, 7, 0, 0, 0]));
        assert_eq!(Wide::from_u128(u128::MAX), limbs([TOP, TOP, 0, 0, 0]));
        assert_eq!(Wide::TWO_POW_128, power(128));
    }

    #[test]
    fn multiplies_with_every_carry() {
        let big = Wide::from_u128(u128::MAX);
        let square = limbs([1, 0, TOP - 1, TOP, 0]);
        assert_eq!(big.checked_mul(big), Some(square));
        let largest = limbs([TOP; 5]);
        assert_eq!(largest.checked_mul(power(0)), Some(largest));
        assert_eq!(power(0).checked_mul(largest), Some(largest));
        assert_eq!(largest.checked_mul(Wide::ZERO), Some(Wide::ZERO));
        let six = Wide::from_u128(6);
        assert_eq!(
            six.checked_mul(Wide::from_u128(7)),
            Some(limbs([42, 0, 0, 0, 0]))
        );
        assert_eq!(power(160).checked_mul(power(159)), Some(power(319)));
    }

    #[test]
    fn refuses_a_product_of_320_bits_or_more() {
        // Each pair first overflows at a different one of the five steps.
        assert_eq!(power(319).checked_mul(power(257)), None);
        for limb in 1..5 {
            assert_eq!(power(256).checked_mul(power(64 * limb)), None, "{limb}");
        }
        assert_eq!(power(160).checked_mul(power(160)), None);
        assert_eq!(limbs([TOP; 5]).checked_mul(Wide::from_u128(2)), None);
    }

    #[test]
    fn compares_from_the_top_limb_down() {
        let base = limbs([5, 5, 5, 5, 5]);
        assert!(base.at_most(base));
        assert!(Wide::ZERO.at_most(base));
        assert!(!base.at_most(Wide::ZERO));
        for limb in 0..5 {
            let mut words = [5; 5];
            words[limb] = 6;
            // Larger in one limb, and smaller in every limb below it.
            words[..limb].fill(4);
            assert!(base.at_most(limbs(words)), "{limb}");
            assert!(!limbs(words).at_most(base), "{limb}");
        }
    }
}
