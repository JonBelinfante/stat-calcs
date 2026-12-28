import Aeneas
import StatsCore.RootMaths
import StatsCore.Translated
import StatsCore.Wide

/-!
# Square roots rounded half to even (ACC-2)

The theorems about `stats_core::roots`, translated into `StatsCore/Translated.lean`.
`floor_root_spec` and `rounded_root_spec` cover every input: each says when there is an
answer, what it is, and when there is none. `RoundsRootHalfEven`, in
`StatsCore/RootMaths.lean`, is stated with the real square root, so it is the definition of
correct rounding and not a restatement of the code.
-/

open Aeneas Aeneas.Std Result
open stats_core

set_option exponentiation.threshold 384

namespace StatsCore

/-- Which of the three answers a comparison of two numbers gives. -/
def Compares (against : roots.Against) (left right : ℕ) : Prop :=
  match against with
  | .Under => left < right
  | .Equal => left = right
  | .Over => right < left

/-- The comparison of `divisor * root^2` with `target` is right for every input, including
when the product is too wide to be held. -/
@[step]
theorem square_against_spec (root divisor target : wide.Wide) :
    roots.square_against root divisor target ⦃ against =>
      Compares against (value divisor * value root ^ 2) (value target) ⦄ := by
  unfold roots.square_against
  have fits := value_lt target
  have square : value divisor * value root ^ 2 = value divisor * value root * value root := by
    ring
  step as ⟨ first, first_is ⟩
  cases first with
  | none =>
    simp only [Holds] at first_is
    rw [square]
    simp [Compares]
    have : 0 < value root := Nat.pos_of_ne_zero fun zero => by simp [zero] at first_is
    have := Nat.le_mul_of_pos_right (value divisor * value root) this
    exact (show value target < value divisor * value root * value root by omega)
  | some once =>
    simp only [Holds] at first_is
    step as ⟨ product, product_is ⟩
    rw [first_is, ← square] at product_is
    cases product with
    | none =>
      simp only [WP.spec_ok, Compares, Holds] at product_is ⊢
      omega
    | some whole =>
      simp only [Holds] at product_is
      step as ⟨ under, under_is ⟩
      split
      · step as ⟨ over, over_is ⟩
        split <;> simp only [WP.spec_ok, Compares] <;> simp_all; omega
      · simp only [WP.spec_ok, Compares]
        simp_all

/-- What the search knows between two turns: `root` is not too big, the root rounded down
is within reach of the bits still to be tried, and `bit` is a power of two or nothing. -/
def Searching (target divisor root bit : ℕ) : Prop :=
  divisor * root ^ 2 ≤ target ∧
    target < divisor * (root + if bit = 0 then 1 else 2 * bit) ^ 2 ∧
    (bit = 0 ∨ ∃ m, bit = 2 ^ m ∧ root + 2 * bit ≤ 2 ^ 128)

/-- Halving a power of two leaves a range of the same size still to be tried. -/
theorem reach_after_halving {m : ℕ} :
    (if 2 ^ m / 2 = 0 then 1 else 2 * (2 ^ m / 2)) = 2 ^ m := by
  cases m with
  | zero => rfl
  | succ k =>
    have : 2 ^ (k + 1) / 2 = 2 ^ k := by rw [pow_succ]; omega
    have : 0 < 2 ^ k := Nat.two_pow_pos k
    simp [*, pow_succ']

/-- The search ends, without overflow, at the square root rounded down. -/
theorem floor_root_loop_spec (target divisor : wide.Wide) (root bit : U128)
    (start : Searching (value target) (value divisor) root.val bit.val) :
    roots.floor_root_loop target divisor root bit ⦃ found =>
      IsFloorRoot (value target) (value divisor) found.val ⦄ := by
  unfold roots.floor_root_loop
  apply loop.spec_decr_nat (fun state => state.2.val)
    (fun state => Searching (value target) (value divisor) state.1.val state.2.val)
  swap
  · exact start
  rintro ⟨root, bit⟩ ⟨below, above, shape⟩
  unfold roots.floor_root_loop.body
  dsimp only at below above shape ⊢
  split
  · rename_i live
    have nonzero : bit.val ≠ 0 := by
      simp only [bne_iff_ne, ne_eq] at live
      scalar_tac
    obtain ⟨m, power, room⟩ := shape.resolve_left nonzero
    rw [ite_eq_right nonzero] at above
    step as ⟨ candidate, candidate_is ⟩
    step as ⟨ widened, widened_is ⟩
    step as ⟨ against, against_is ⟩
    rw [widened_is] at against_is
    -- The bit is kept unless it takes the square over the target.
    have kept (next half : U128) (is : half.val = bit.val / 2)
        (fits : value divisor * next.val ^ 2 ≤ value target)
        (reach : value target < value divisor * (next.val + bit.val) ^ 2)
        (bounded : next.val + bit.val ≤ 2 ^ 128) :
        Searching (value target) (value divisor) next.val half.val ∧ half.val < bit.val := by
      refine ⟨⟨fits, ?_, ?_⟩, by omega⟩
      · rwa [is, power, reach_after_halving, ← power]
      · cases m with
        | zero => exact .inl (by omega)
        | succ k =>
          have halved : half.val = 2 ^ k := by rw [is, power, pow_succ]; omega
          have : bit.val = 2 * half.val := by rw [halved, power, pow_succ']
          exact .inr ⟨k, halved, by omega⟩
    have whole : candidate.val + bit.val = root.val + 2 * bit.val := by omega
    cases against <;> simp only [Compares] at against_is <;> simp <;>
      step as ⟨ half, half_is ⟩
    · exact kept candidate half half_is (by omega) (by rw [whole]; exact above) (by omega)
    · exact kept candidate half half_is (by omega) (by rw [whole]; exact above) (by omega)
    · exact kept root half half_is below (by rw [← candidate_is]; exact against_is) (by omega)
  · rename_i done
    have zero : bit.val = 0 := by
      simp only [bne_iff_ne, ne_eq, not_not] at done
      scalar_tac
    rw [ite_eq_left zero] at above
    simp only [WP.spec_ok]
    exact ⟨below, above⟩

/-- The integer square root of `target / divisor`, without panic or overflow. There is no
answer exactly when the divisor is zero or the root is 2^128 or more. -/
@[step]
theorem floor_root_spec (target divisor : wide.Wide) :
    roots.floor_root target divisor ⦃ result =>
      match result with
      | some root => IsFloorRoot (value target) (value divisor) root.val
      | none => value divisor * 2 ^ 256 ≤ value target ⦄ := by
  unfold roots.floor_root
  step as ⟨ against, against_is ⟩
  have limit : value wide.Wide.TWO_POW_128 ^ 2 = 2 ^ 256 := by
    simp [wide.Wide.TWO_POW_128, value]
  rw [limit] at against_is
  cases against <;> simp only [Compares] at against_is <;> simp
  · omega
  · omega
  · step as ⟨ bit, bit_is ⟩
    have top : bit.val = 2 ^ 127 := by
      simp_all [Nat.shiftLeft_eq, U128.size, U128.numBits]
    have start : Searching (value target) (value divisor) (0#u128).val bit.val := by
      have whole : (0#u128).val + 2 * bit.val = 2 ^ 128 := by rw [top]; rfl
      refine ⟨by simp, ?_, .inr ⟨127, top, whole.le⟩⟩
      rw [ite_eq_right (by rw [top]; positivity), whole, ← pow_mul]
      exact against_is
    step with floor_root_loop_spec target divisor _ bit start as ⟨ found, found_is ⟩
    exact found_is

/-- From the count of half units, rounding half to even: an even count rounds down, an odd
count rounds up, except that an exact half goes to the even neighbour. -/
theorem nearest_rounds (halves : U128) (four denominator : wide.Wide) (n : ℕ)
    (quadrupled : value four = 4 * n)
    (floor : IsFloorRoot (4 * n) (value denominator) halves.val) :
    roots.nearest (some halves) four denominator ⦃ result =>
      ∃ root, result = some root ∧ RoundsRootHalfEven n (value denominator) root.val ⦄ := by
  unfold roots.nearest
  obtain ⟨low, high, tie, short⟩ := half_units floor
  simp only
  step as ⟨ parity, parity_is ⟩
  split
  · have split_in_two : halves.val = 2 * (halves.val / 2) := by scalar_tac
    step as ⟨ below, below_is ⟩
    rw [← below_is] at split_in_two
    have units : (halves.val : ℝ) = 2 * below.val := by exact_mod_cast split_in_two
    have near : |√(n / value denominator : ℝ) - below.val| < 1 / 2 := by
      rw [abs_lt]; constructor <;> linarith
    exact ⟨below, rfl, near.le, fun half => absurd half near.ne⟩
  · have split_in_two : halves.val = 2 * (halves.val / 2) + 1 := by scalar_tac
    step as ⟨ below, below_is ⟩
    rw [← below_is] at split_in_two
    have units : (halves.val : ℝ) = 2 * below.val + 1 := by exact_mod_cast split_in_two
    step as ⟨ widened, widened_is ⟩
    step as ⟨ against, against_is ⟩
    rw [widened_is, quadrupled] at against_is
    have up (above : (halves.val : ℝ) < 2 * √(n / value denominator : ℝ)) (next : U128)
        (is : next.val = below.val + 1) :
        RoundsRootHalfEven n (value denominator) next.val := by
      have near : |√(n / value denominator : ℝ) - next.val| < 1 / 2 := by
        rw [is, abs_lt]; push_cast; constructor <;> linarith
      exact ⟨near.le, fun half => absurd half near.ne⟩
    cases against <;> simp only [Compares] at against_is
    · step as ⟨ next, next_is ⟩
      exact ⟨next, rfl, up (short (by omega)) next next_is⟩
    · step as ⟨ odd, odd_is ⟩
      step as ⟨ even, even_is ⟩
      have exact_half := tie against_is
      have neighbour : even.val = below.val ∨ even.val = below.val + 1 := by omega
      have half : |√(n / value denominator : ℝ) - even.val| = 1 / 2 := by
        rw [abs_eq (by norm_num)]
        rcases neighbour with h | h <;> rw [h] <;> push_cast
        · exact .inl (by linarith)
        · exact .inr (by linarith)
      exact ⟨even, rfl, half.le, fun _ => Nat.even_iff.mpr (by omega)⟩
    · step as ⟨ next, next_is ⟩
      exact ⟨next, rfl, up (short (by omega)) next next_is⟩

/-- The correctly rounded square root of a ratio (ACC-2), without panic or overflow. When
there is an answer it is the real root rounded half to even. There is none exactly when four
times the numerator needs more than 320 bits, or twice the root is 2^128 or more, which
includes a zero denominator. -/
@[step]
theorem rounded_root_spec (numerator denominator : wide.Wide) :
    roots.rounded_root numerator denominator ⦃ result =>
      match result with
      | some root =>
        RoundsRootHalfEven (value numerator) (value denominator) root.val ∧
          4 * value numerator < 2 ^ 320 ∧
          4 * value numerator < value denominator * 2 ^ 256
      | none => 2 ^ 320 ≤ 4 * value numerator ∨
          value denominator * 2 ^ 256 ≤ 4 * value numerator ⦄ := by
  unfold roots.rounded_root
  step as ⟨ w, w_is ⟩
  step as ⟨ product, product_is ⟩
  have quarter : value numerator * value w = 4 * value numerator := by
    rw [w_is, mul_comm]
  rw [quarter] at product_is
  cases product with
  | none => exact WP.spec_ok _ |>.mpr (.inl product_is)
  | some four =>
    simp only [Holds] at product_is
    step as ⟨ halves, halves_is ⟩
    cases halves with
    | none =>
      simp only [roots.nearest, WP.spec_ok]
      exact .inr (product_is ▸ halves_is)
    | some halves =>
      simp only [product_is] at halves_is
      -- The root rounded down is a `u128`, so twice the real root is below 2^128.
      have narrow : 4 * value numerator < value denominator * 2 ^ 256 := by
        have small : (halves.val + 1) ^ 2 ≤ (2 ^ 128) ^ 2 :=
          Nat.pow_le_pow_left (show halves.val + 1 ≤ 2 ^ 128 by scalar_tac) 2
        rw [← pow_mul] at small
        exact lt_of_lt_of_le halves_is.2 (Nat.mul_le_mul_left _ small)
      have fits : 4 * value numerator < 2 ^ 320 := product_is ▸ value_lt four
      apply WP.spec_mono
        (nearest_rounds halves four denominator _ product_is halves_is)
      rintro result ⟨root, rfl, rounds⟩
      exact ⟨rounds, fits, narrow⟩

/-- With a divisor of one, the rounded-down root is the integer square root. -/
theorem floor_root_of_one (target one : wide.Wide) (unit : value one = 1)
    (small : value target < 2 ^ 256) :
    roots.floor_root target one ⦃ result =>
      ∃ root, result = some root ∧ root.val = Nat.sqrt (value target) ⦄ := by
  apply WP.spec_mono (floor_root_spec target one)
  intro result found
  cases result with
  | none => simp only [unit] at found; omega
  | some root =>
    simp only [IsFloorRoot, unit, one_mul] at found
    exact ⟨root, rfl, Nat.eq_sqrt'.mpr found⟩

/-- A numerator of at most 10^90, over a denominator above zero and at least 10^-30 of it,
always has an answer. The roots that a standard deviation and a correlation ask for within
the limits of section 4.3 are of that size. That the limits keep the two numbers so small is
not proven here (`DESIGN.md`). -/
theorem rounded_root_answers (numerator denominator : wide.Wide)
    (positive : 0 < value denominator) (size : value numerator ≤ 10 ^ 90)
    (ratio : value numerator ≤ 10 ^ 30 * value denominator) :
    roots.rounded_root numerator denominator ⦃ result =>
      ∃ root, result = some root ∧
        RoundsRootHalfEven (value numerator) (value denominator) root.val ⦄ := by
  apply WP.spec_mono (rounded_root_spec numerator denominator)
  intro result found
  cases result with
  | none => omega
  | some root => exact ⟨root, rfl, found.1⟩

end StatsCore
