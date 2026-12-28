import Mathlib.Analysis.Real.Sqrt

/-!
# What a correctly rounded square root is (ACC-2)

Statements about numbers only, with none of the code: the definitions that
`StatsCore/Roots.lean` proves the code against, and the steps between them.
-/

namespace StatsCore

/-- `root` is the largest whole number whose square, times `divisor`, does not exceed
`target`: the square root of `target / divisor` rounded down. -/
def IsFloorRoot (target divisor root : ℕ) : Prop :=
  divisor * root^2 ≤ target ∧ target < divisor * (root + 1)^2

/-- `root` is the real square root of `numerator / denominator` rounded half to even: it is
no more than half a unit from it, and if it is exactly half a unit away it is even. -/
def RoundsRootHalfEven (numerator denominator root : ℕ) : Prop :=
  |√(numerator / denominator : ℝ) - root| ≤ 1 / 2 ∧
    (|√(numerator / denominator : ℝ) - root| = 1 / 2 → Even root)

/-- Only one whole number rounds a root half to even, so the definition fixes the
result. -/
theorem RoundsRootHalfEven.unique {n d r p : ℕ} (first : RoundsRootHalfEven n d r)
    (second : RoundsRootHalfEven n d p) : r = p := by
  obtain ⟨near_r, even_r⟩ := first
  obtain ⟨near_p, even_p⟩ := second
  have gap_r := abs_le.mp near_r
  have gap_p := abs_le.mp near_p
  have low : r ≤ p + 1 := by exact_mod_cast (show (r : ℝ) ≤ p + 1 by linarith)
  have high : p ≤ r + 1 := by exact_mod_cast (show (p : ℝ) ≤ r + 1 by linarith)
  rcases (show r = p ∨ r = p + 1 ∨ p = r + 1 by omega) with same | above | below
  · exact same
  all_goals
    have apart : (r : ℝ) = p + 1 ∨ (p : ℝ) = r + 1 := by
      first
        | exact .inl (by exact_mod_cast above)
        | exact .inr (by exact_mod_cast below)
    have half_r : |√(n / d : ℝ) - r| = 1 / 2 := by
      rcases apart with h | h <;> rw [abs_eq (by norm_num)]
      · exact .inr (by linarith)
      · exact .inl (by linarith)
    have half_p : |√(n / d : ℝ) - p| = 1 / 2 := by
      rcases apart with h | h <;> rw [abs_eq (by norm_num)]
      · exact .inl (by linarith)
      · exact .inr (by linarith)
    have := Nat.even_iff.mp (even_r half_r)
    have := Nat.even_iff.mp (even_p half_p)
    omega

/-- The square root rounded down counts the whole half units in the real root, and is all
of it exactly when its square gives the target. -/
theorem half_units {n d t : ℕ} (floor : IsFloorRoot (4 * n) d t) :
    (t : ℝ) ≤ 2 * √(n / d : ℝ) ∧ 2 * √(n / d : ℝ) < t + 1 ∧
      (d * t ^ 2 = 4 * n → 2 * √(n / d : ℝ) = t) ∧
      (d * t ^ 2 ≠ 4 * n → (t : ℝ) < 2 * √(n / d : ℝ)) := by
  obtain ⟨low, high⟩ := floor
  have positive : (0 : ℝ) < d := by
    exact_mod_cast Nat.pos_of_ne_zero fun zero : d = 0 => by simp [zero] at high
  have twice : 2 * √(n / d : ℝ) = √(4 * n / d : ℝ) := by
    rw [mul_div_assoc, Real.sqrt_mul (by norm_num),
      show √(4 : ℝ) = 2 by rw [Real.sqrt_eq_iff_eq_sq] <;> norm_num]
  have square (k : ℕ) : (k : ℝ) ^ 2 * d = ((d * k ^ 2 : ℕ) : ℝ) := by push_cast; ring
  have under : (t : ℝ) ≤ √(4 * n / d : ℝ) := by
    rw [Real.le_sqrt (by positivity) (by positivity), le_div_iff₀ positive, square]
    exact_mod_cast low
  rw [twice]
  refine ⟨under, ?_, fun tie => ?_, fun short => lt_of_le_of_ne under fun same => ?_⟩
  · rw [Real.sqrt_lt (by positivity) (by positivity), div_lt_iff₀ positive,
      show (t : ℝ) + 1 = ((t + 1 : ℕ) : ℝ) by push_cast; ring, square]
    exact_mod_cast high
  · rw [Real.sqrt_eq_iff_eq_sq (by positivity) (by positivity), div_eq_iff positive.ne',
      square]
    exact_mod_cast tie.symm
  · have := (Real.sqrt_eq_iff_eq_sq (by positivity) (by positivity)).mp same.symm
    rw [div_eq_iff positive.ne', square] at this
    exact short (by exact_mod_cast this.symm)

end StatsCore
