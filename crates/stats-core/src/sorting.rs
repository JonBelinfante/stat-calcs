//! Sorting raw integers into ascending order, by merge sort.
//!
//! Aeneas has no model of the standard sorts (`DESIGN.md`), so the core has its own.

/// Returns the values in ascending order, each as often as it was given.
///
/// ```
/// use stats_core::sorting::sorted;
///
/// assert_eq!(sorted(&[3, -1, 3, 0]), [-1, 0, 3, 3]);
/// ```
#[must_use]
pub fn sorted(values: &[i64]) -> Vec<i64> {
    // The two buffers swap roles at each level, so nothing more is allocated.
    let mut spare = values.to_vec();
    let mut out = values.to_vec();
    sort_into(&mut spare, &mut out);
    out
}

/// Sorts into `out`. On entry `source` holds the same values as `out`, in the same order;
/// afterwards only `out` is meaningful.
///
/// The depth of the recursion is the number of halvings: 17 for 100,000 values.
fn sort_into(source: &mut [i64], out: &mut [i64]) {
    if out.len() < 2 {
        return;
    }
    let middle = out.len() / 2;
    let (source_low, source_high) = source.split_at_mut(middle);
    let (out_low, out_high) = out.split_at_mut(middle);
    // Each half of `source` is sorted first, with that half of `out` as its spare.
    sort_into(out_low, source_low);
    sort_into(out_high, source_high);
    merge(source_low, source_high, out);
}

/// Fills `out` from two sorted runs, whose lengths add up to its own, smallest first.
fn merge(low: &[i64], high: &[i64], out: &mut [i64]) {
    let mut from_low = 0;
    let mut from_high = 0;
    // One turn for each place, so the loop ends whatever the two counts do.
    for slot in out.iter_mut() {
        // With `<=`, equal values come from `low`; either choice would sort.
        if from_high == high.len() || (from_low < low.len() && low[from_low] <= high[from_high]) {
            *slot = low[from_low];
            from_low += 1;
        } else {
            *slot = high[from_high];
            from_high += 1;
        }
    }
}

#[cfg(test)]
mod tests {
    use super::sorted;

    /// The values in order, as the standard library has them.
    fn expected(values: &[i64]) -> Vec<i64> {
        let mut copy = values.to_vec();
        copy.sort_unstable();
        copy
    }

    /// Values spread over the limits of section 4.3 in no order, the same on every run.
    fn scattered(count: i64) -> Vec<i64> {
        let limit = 1_000_000_000_000;
        (1..=count)
            .map(|i| (i * 1_236_067_977_499) % (2 * limit) - limit)
            .collect()
    }

    #[test]
    fn sorts_every_short_array_of_small_values() {
        // Every array of 0 to 6 values from -1, 0 and 1: all orders and all repeats.
        for length in 0..7 {
            for code in 0..3i64.pow(length) {
                let values: Vec<i64> = (0..length).map(|at| code / 3i64.pow(at) % 3 - 1).collect();
                assert_eq!(sorted(&values), expected(&values), "{values:?}");
            }
        }
    }

    #[test]
    fn sorts_every_order_of_distinct_values() {
        // 6^6 codes, of which those with no digit twice are the 720 orders.
        for code in 0..6i64.pow(6) {
            let values: Vec<i64> = (0..6).map(|at| code / 6i64.pow(at) % 6).collect();
            if expected(&values) == [0, 1, 2, 3, 4, 5] {
                assert_eq!(sorted(&values), [0, 1, 2, 3, 4, 5], "{values:?}");
            }
        }
    }

    #[test]
    fn sorts_the_ends_of_the_range() {
        let values = [i64::MAX, 0, i64::MIN, -1, i64::MAX, i64::MIN];
        let ordered = [i64::MIN, i64::MIN, -1, 0, i64::MAX, i64::MAX];
        assert_eq!(sorted(&values), ordered);
    }

    #[test]
    fn sorts_the_longest_array_the_limits_allow() {
        let values = scattered(100_000);
        let ordered = expected(&values);
        assert_ne!(values, ordered);
        assert_eq!(sorted(&values), ordered);
        assert_eq!(sorted(&ordered), ordered);
        let reversed: Vec<i64> = ordered.iter().rev().copied().collect();
        assert_eq!(sorted(&reversed), ordered);
    }
}
