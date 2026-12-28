//! Rounding a quotient, half to even (ACC-2).

/// Returns `numerator / divisor` rounded to the nearest integer, and a value exactly half
/// way between two integers to the even one.
///
/// Returns `None` when `divisor` is zero or negative. It never panics or overflows.
///
/// ```
/// use stats_core::rounding::divide_half_even;
///
/// assert_eq!(divide_half_even(5, 2), Some(2));
/// assert_eq!(divide_half_even(7, 2), Some(4));
/// assert_eq!(divide_half_even(7, 0), None);
/// ```
#[must_use]
pub fn divide_half_even(numerator: i128, divisor: i128) -> Option<i128> {
    if divisor <= 0 {
        return None;
    }
    // Division truncates towards zero, so the remainder has the sign of the numerator.
    let quotient = numerator / divisor;
    let remainder = numerator % divisor;
    let half = divisor / 2;
    // Only an even divisor can tie. The step is then taken if it makes the result even.
    let tie_steps = divisor % 2 == 0 && quotient % 2 != 0;
    if calls_for_step(remainder, half, tie_steps) {
        Some(quotient + 1)
    } else if calls_for_step(-remainder, half, tie_steps) {
        Some(quotient - 1)
    } else {
        Some(quotient)
    }
}

/// Whether a remainder this far towards one side moves the quotient a step that way.
fn calls_for_step(distance: i128, half: i128, tie_steps: bool) -> bool {
    distance > half || (distance == half && tie_steps)
}

#[cfg(test)]
mod tests {
    use super::divide_half_even;

    /// Check each numerator against one divisor.
    fn rounds(divisor: i128, cases: &[(i128, i128)]) {
        for &(numerator, expected) in cases {
            assert_eq!(
                divide_half_even(numerator, divisor),
                Some(expected),
                "{numerator} / {divisor}"
            );
        }
    }

    #[test]
    fn rounds_to_the_nearest_integer() {
        rounds(1, &[(0, 0), (5, 5), (-5, -5)]);
        rounds(3, &[(0, 0), (6, 2), (-6, -2), (7, 2), (-7, -2)]);
        rounds(3, &[(8, 3), (-8, -3), (4, 1), (-4, -1), (5, 2), (-5, -2)]);
        rounds(10, &[(4, 0), (-4, 0), (6, 1), (-6, -1), (14, 1), (16, 2)]);
    }

    #[test]
    fn rounds_an_exact_half_to_the_even_neighbour() {
        rounds(2, &[(1, 0), (3, 2), (5, 2), (7, 4), (9, 4)]);
        rounds(2, &[(-1, 0), (-3, -2), (-5, -2), (-7, -4), (-9, -4)]);
        rounds(10, &[(5, 0), (15, 2), (25, 2), (-15, -2), (-25, -2)]);
    }

    #[test]
    fn handles_the_ends_of_the_range() {
        rounds(1, &[(i128::MAX, i128::MAX), (i128::MIN, i128::MIN)]);
        // MAX is odd, so halving it ties, and the even neighbour is the one above.
        rounds(2, &[(i128::MAX, 1 << 126), (i128::MIN, i128::MIN / 2)]);
        rounds(i128::MAX, &[(i128::MAX, 1), (i128::MIN, -1)]);
        rounds(i128::MAX, &[(i128::MAX / 2, 0), (i128::MAX / 2 + 1, 1)]);
    }

    #[test]
    fn refuses_a_divisor_that_is_not_above_zero() {
        for divisor in [0, -1, -2, i128::MIN] {
            assert_eq!(divide_half_even(7, divisor), None, "{divisor}");
        }
        assert_eq!(divide_half_even(i128::MIN, -1), None);
    }
}
