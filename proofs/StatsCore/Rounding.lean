import Aeneas
import StatsCore.Translated

/-!
# Rounding half to even (ACC-2)

The theorems about `stats_core::rounding::divide_half_even`, translated into
`StatsCore/Translated.lean`. `divide_half_even_rounds` and `divide_half_even_refuses` cover
every input between them. A theorem of the form `f x ⦃ r => P r ⦄` says that `f x` returns,
without panic or overflow, a value `r` for which `P r` holds.
-/

open Aeneas Aeneas.Std Result
open stats_core

namespace StatsCore

/-- `quotient` is `numerator / divisor` rounded half to even: it is no more than half a unit
from the exact value, and if it is exactly half a unit away it is even. The distance is
written as `2 * |n - q * d| ≤ d`, which needs no division. -/
def RoundsHalfEven (numerator divisor quotient : Int) : Prop :=
  2 * |numerator - quotient * divisor| ≤ divisor ∧
    (2 * |numerator - quotient * divisor| = divisor → Even quotient)

/-- Only one integer rounds a fraction half to even, so the definition fixes the result. -/
theorem RoundsHalfEven.unique {n d q p : Int} (positive : 0 < d)
    (first : RoundsHalfEven n d q) (second : RoundsHalfEven n d p) : q = p := by
  obtain ⟨near_q, even_q⟩ := first
  obtain ⟨near_p, even_p⟩ := second
  have gap_q := abs_cases (n - q * d)
  have gap_p := abs_cases (n - p * d)
  have low : -1 ≤ q - p := by
    by_contra h
    have : (q - p) * d ≤ -2 * d := mul_le_mul_of_nonneg_right (by omega) positive.le
    rw [sub_mul] at this
    omega
  have high : q - p ≤ 1 := by
    by_contra h
    have : 2 * d ≤ (q - p) * d := mul_le_mul_of_nonneg_right (by omega) positive.le
    rw [sub_mul] at this
    omega
  rcases (show q = p ∨ q = p + 1 ∨ p = q + 1 by omega) with same | above | below
  · exact same
  all_goals
    have apart : q * d = p * d + d ∨ p * d = q * d + d := by
      first
        | exact .inl (by rw [above]; ring)
        | exact .inr (by rw [below]; ring)
    have := Int.even_iff.mp (even_q (by omega))
    have := Int.even_iff.mp (even_p (by omega))
    omega

/-- The truncated quotient, moved by `m` steps, is the rounded result when what is left of
the remainder is at most half the divisor, and the moved quotient is even at exactly half. -/
theorem rounds_after {n d q r m : Int} (sum : r + d * q = n) (near : 2 * |r - m * d| ≤ d)
    (tie : 2 * |r - m * d| = d → Even (q + m)) : RoundsHalfEven n d (q + m) := by
  have gap : n - (q + m) * d = r - m * d := by rw [← sum]; ring
  unfold RoundsHalfEven
  rw [gap]
  exact ⟨near, tie⟩

/-- What truncating division leaves: a remainder smaller than the divisor, with the sign of
the numerator. -/
theorem truncated_division {n d : Int} (positive : 0 < d) :
    n.tmod d + d * n.tdiv d = n ∧ -d < n.tmod d ∧ n.tmod d < d :=
  ⟨Int.tmod_add_mul_tdiv _ _, Int.lt_tmod_of_pos _ positive, Int.tmod_lt_of_pos _ positive⟩

/-- With a divisor of at least 2, the truncated quotient of two `i128` values is at least
one step inside the range of `i128`, so a step from it cannot overflow. -/
theorem quotient_room {n d q r : Int} (two : 2 ≤ d) (sum : r + d * q = n) (small : |r| < d)
    (low : I128.min ≤ n) (high : n ≤ I128.max) : I128.min < q - 1 ∧ q + 1 < I128.max := by
  have bounded : |q| ≤ 2 ^ 126 := by
    by_contra big
    have far := mul_le_mul two (show 2 ^ 126 ≤ |q| - 1 by omega) (by norm_num) (by omega)
    have product : d * |q| = |n - r| := by
      rw [show n - r = d * q by omega, abs_mul, abs_of_pos (show 0 < d by omega)]
    have := abs_cases (n - r)
    have := abs_cases r
    rw [mul_sub] at far
    scalar_tac
  have := abs_cases q
  scalar_tac

/-- The function's choice between the truncated quotient and its two neighbours, written
with integers, gives the rounded result. A tie is possible only when the divisor is even,
and then the step is taken when the truncated quotient is odd. -/
theorem decision_rounds {n d q r m : Int} (sum : r + d * q = n) (above : -d < r)
    (below : r < d)
    (choice : (m = 1 ∧ (d / 2 < r ∨ r = d / 2 ∧ d % 2 = 0 ∧ q % 2 = 1)) ∨
      (m = -1 ∧ (r < -(d / 2) ∨ r = -(d / 2) ∧ d % 2 = 0 ∧ q % 2 = 1)) ∨
      (m = 0 ∧ -(d / 2) ≤ r ∧ r ≤ d / 2 ∧
        (d % 2 = 0 → q % 2 = 1 → r ≠ d / 2 ∧ r ≠ -(d / 2)))) :
    RoundsHalfEven n d (q + m) := by
  have size := abs_cases (r - m * d)
  rcases choice with ⟨rfl, up⟩ | ⟨rfl, down⟩ | ⟨rfl, stays⟩
  all_goals
    exact rounds_after sum (by omega) (fun _ => Int.even_iff.mpr (by omega))

/-- Whether the function takes a step at exactly half: only when the divisor is even and
the truncated quotient is odd. -/
theorem tie_moves_spec (parity quotient : I128) (divisor : Int)
    (parity_is : parity.val = divisor % 2) :
    (if parity = 0#i128 then do
        let rest ← quotient % 2#i128
        ok (rest != 0#i128)
      else ok false)
    ⦃ moves => moves = true ↔ divisor % 2 = 0 ∧ quotient.val % 2 = 1 ⦄ := by
  have odd : quotient.val.tmod 2 = 0 ↔ quotient.val % 2 = 0 :=
    ⟨fun h => Int.emod_eq_zero_of_dvd (Int.dvd_of_tmod_eq_zero h),
      fun h => Int.tmod_eq_zero_of_dvd (Int.dvd_of_emod_eq_zero h)⟩
  split
  · step as ⟨ rest, rest_is ⟩
    have zero : parity.val = 0 := by scalar_tac
    have : rest = 0#i128 ↔ quotient.val % 2 = 0 := by
      rw [← odd, ← show rest.val = quotient.val.tmod 2 by scalar_tac]
      constructor <;> intro h <;> scalar_tac
    simp only [bne_iff_ne, ne_eq, this]
    omega
  · have : parity.val ≠ 0 := by scalar_tac
    simp only [WP.spec_ok, Bool.false_eq_true, false_iff]
    omega

/-- A remainder calls for a step when it is over half the divisor, or is half and a tie
steps. -/
@[step]
theorem calls_for_step_spec (distance half : I128) (tie_steps : Bool) :
    rounding.calls_for_step distance half tie_steps ⦃ calls =>
      calls = true ↔ half.val < distance.val ∨ distance.val = half.val ∧ tie_steps = true ⦄ := by
  unfold rounding.calls_for_step
  split
  · have : half.val < distance.val := by scalar_tac
    simp [this]
  · have : ¬half.val < distance.val := by scalar_tac
    split
    · have : distance.val = half.val := by scalar_tac
      simp [*]
    · have : distance.val ≠ half.val := by scalar_tac
      simp [*]

/-- A divisor of zero or less is refused, with no panic and no overflow (ACC-2). -/
theorem divide_half_even_refuses (numerator divisor : I128) (refused : divisor.val ≤ 0) :
    rounding.divide_half_even numerator divisor ⦃ result => result = none ⦄ := by
  unfold rounding.divide_half_even
  have : divisor ≤ 0#i128 := by scalar_tac
  simp [this]

/-- For every numerator and every divisor above zero, the function does not panic or
overflow, and returns the numerator divided by the divisor, rounded half to even (ACC-2). -/
theorem divide_half_even_rounds (numerator divisor : I128) (positive : 0 < divisor.val) :
    rounding.divide_half_even numerator divisor ⦃ result =>
      ∃ quotient, result = some quotient ∧
        RoundsHalfEven numerator.val divisor.val quotient.val ⦄ := by
  unfold rounding.divide_half_even
  have : ¬divisor ≤ 0#i128 := by scalar_tac
  simp only [this, ↓reduceIte]
  step as ⟨ quotient, quotient_is ⟩
  step as ⟨ remainder, remainder_is ⟩
  step as ⟨ half, half_is ⟩
  step as ⟨ parity, parity_is ⟩
  have half_value : half.val = divisor.val / 2 := by
    rw [half_is, Int.tdiv_eq_ediv_of_nonneg positive.le]
  step with tie_moves_spec parity quotient divisor.val
    (by rw [parity_is, Int.tmod_eq_emod_of_nonneg positive.le]) as ⟨ moves, moves_is ⟩
  have parts := truncated_division (n := numerator.val) positive
  rw [← quotient_is, ← remainder_is] at parts
  obtain ⟨sum, above, below⟩ := parts
  -- `step*` uses this to show that neither step from the quotient overflows.
  have room (far : 2 ≤ divisor.val) :=
    quotient_room far sum (abs_lt.mpr ⟨above, below⟩)
      (show I128.min ≤ numerator.val by scalar_tac) (by scalar_tac)
  have decided (m : Int) (moved : I128) (is : moved.val = quotient.val + m) choice :
      ∃ rounded, some moved = some rounded ∧
        RoundsHalfEven numerator.val divisor.val rounded.val :=
    ⟨moved, rfl, is ▸ decision_rounds (m := m) sum above below choice⟩
  step*
  -- What is left is that each outcome is the rounded one.
  all_goals simp only [b_post, moves_is] at *
  all_goals first
    | exact decided 1 _ (by assumption) (by scalar_tac)
    | (simp only [b1_post] at *; exact decided (-1) _ (by scalar_tac) (by scalar_tac))
    | (simp only [b1_post] at *; exact decided 0 _ (by omega) (by scalar_tac))

end StatsCore
