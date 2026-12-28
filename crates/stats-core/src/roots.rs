//! Square roots of ratios of wide integers, rounded half to even (ACC-2).

use crate::wide::Wide;

/// Where `divisor * root^2` lies against a target.
enum Against {
    Under,
    Equal,
    Over,
}

/// Compares `divisor * root^2` with `target`, however large the product is.
fn square_against(root: Wide, divisor: Wide, target: Wide) -> Against {
    // If the first multiplication overflows then `root` is not zero, so the whole product
    // is at least as large and is over every target.
    let product = match divisor.checked_mul(root) {
        Some(once) => once.checked_mul(root),
        None => None,
    };
    match product {
        Some(product) if product.at_most(target) => {
            if target.at_most(product) {
                Against::Equal
            } else {
                Against::Under
            }
        }
        _ => Against::Over,
    }
}

/// Returns the square root of `target / divisor`, rounded down.
///
/// Returns `None` when `divisor` is zero or the result is 2^128 or more. With a divisor of
/// one it is the integer square root.
///
/// ```
/// use stats_core::{roots::floor_root, wide::Wide};
///
/// let one = Wide::from_u128(1);
/// assert_eq!(floor_root(Wide::from_u128(99), one), Some(9));
/// assert_eq!(floor_root(Wide::from_u128(99), Wide::ZERO), None);
/// ```
#[must_use]
pub fn floor_root(target: Wide, divisor: Wide) -> Option<u128> {
    if !matches!(
        square_against(Wide::TWO_POW_128, divisor, target),
        Against::Over
    ) {
        return None;
    }
    // Try the bits of the root from the top down. `bit` halves to zero, so 128 turns.
    let mut root = 0;
    let mut bit: u128 = 1 << 127;
    while bit != 0 {
        let candidate = root + bit;
        let against = square_against(Wide::from_u128(candidate), divisor, target);
        if !matches!(against, Against::Over) {
            root = candidate;
        }
        bit /= 2;
    }
    Some(root)
}

/// Returns the square root of `numerator / denominator`, rounded to the nearest integer,
/// and a root exactly half way between two integers to the even one.
///
/// Returns `None` when `denominator` is zero, four times the numerator is 2^320 or more,
/// or twice the root is 2^128 or more.
///
/// ```
/// use stats_core::{roots::rounded_root, wide::Wide};
///
/// let four = Wide::from_u128(4);
/// // The square root of 25/4 is 2.5, which goes to the even 2.
/// assert_eq!(rounded_root(Wide::from_u128(25), four), Some(2));
/// assert_eq!(rounded_root(Wide::from_u128(26), four), Some(3));
/// ```
#[must_use]
pub fn rounded_root(numerator: Wide, denominator: Wide) -> Option<u128> {
    // The square root of four times the ratio counts the half units in the root.
    match numerator.checked_mul(Wide::from_u128(4)) {
        Some(four) => nearest(floor_root(four, denominator), four, denominator),
        None => None,
    }
}

/// Rounds a root, given as the number of whole half units in it, half to even.
fn nearest(halves: Option<u128>, four: Wide, denominator: Wide) -> Option<u128> {
    match halves {
        Some(halves) if halves % 2 == 0 => Some(halves / 2),
        Some(halves) => {
            let below = halves / 2;
            // An odd count is half way only when the root is exactly that many halves.
            match square_against(Wide::from_u128(halves), denominator, four) {
                Against::Equal => Some(below + below % 2),
                _ => Some(below + 1),
            }
        }
        None => None,
    }
}

#[cfg(test)]
mod tests {
    use super::{floor_root, rounded_root};
    use crate::wide::Wide;

    fn wide(value: u128) -> Wide {
        Wide::from_u128(value)
    }

    fn times(a: Wide, b: Wide) -> Wide {
        a.checked_mul(b).expect("the test's numbers fit")
    }

    #[test]
    fn rounds_small_roots_down_and_to_the_nearest() {
        for denominator in 1..8 {
            for numerator in 0..200 {
                let down = (0..200).find(|t| denominator * (t + 1) * (t + 1) > numerator);
                let near =
                    (0..200).find(|r| denominator * (2 * r + 1) * (2 * r + 1) >= 4 * numerator);
                // At exactly half way the next integer up is taken if it is the even one.
                let near = near.map(|r| {
                    let tie = denominator * (2 * r + 1) * (2 * r + 1) == 4 * numerator;
                    if tie && r % 2 == 1 { r + 1 } else { r }
                });
                let (top, bottom) = (wide(numerator), wide(denominator));
                assert_eq!(floor_root(top, bottom), down, "{numerator}/{denominator}");
                assert_eq!(rounded_root(top, bottom), near, "{numerator}/{denominator}");
            }
        }
    }

    #[test]
    fn rounds_an_exact_half_to_the_even_neighbour() {
        for (halves, expected) in [(1, 0), (3, 2), (5, 2), (7, 4), (9, 4)] {
            let square = wide(halves * halves);
            assert_eq!(rounded_root(square, wide(4)), Some(expected), "{halves}");
        }
    }

    #[test]
    fn takes_roots_of_numbers_wider_than_256_bits() {
        // A perfect correlation at 11 places: 10^22 * d^2 over d * d, with d = 10^34.
        let d = wide(10u128.pow(34));
        let square = times(d, d);
        let scaled = times(square, wide(10u128.pow(22)));
        assert_eq!(rounded_root(scaled, square), Some(10u128.pow(11)));
        assert_eq!(floor_root(scaled, square), Some(10u128.pow(11)));
    }

    #[test]
    fn reaches_the_largest_root_and_refuses_the_next() {
        let largest = wide(u128::MAX);
        let one = wide(1);
        assert_eq!(floor_root(times(largest, largest), one), Some(u128::MAX));
        // 2^256, the square of 2^128.
        let beyond = times(Wide::TWO_POW_128, Wide::TWO_POW_128);
        assert_eq!(floor_root(beyond, one), None);
        // The largest divisor that leaves any room: every step overflows but the last.
        let huge = times(times(largest, largest), wide(1 << 63));
        assert_eq!(floor_root(huge, huge), Some(1));
        assert_eq!(floor_root(wide(5), huge), Some(0));
    }

    #[test]
    fn refuses_a_zero_denominator_and_too_wide_a_numerator() {
        assert_eq!(floor_root(wide(9), Wide::ZERO), None);
        assert_eq!(rounded_root(wide(9), Wide::ZERO), None);
        // Four times 2^318 is 2^320.
        let quarter = times(times(Wide::TWO_POW_128, wide(1 << 127)), wide(1 << 63));
        assert_eq!(rounded_root(quarter, quarter), None);
    }
}
