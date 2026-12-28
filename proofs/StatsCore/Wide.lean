import Aeneas
import StatsCore.Translated

/-!
# Wide integers (DEP-1)

The theorems about `stats_core::wide`, translated into `StatsCore/Translated.lean`. A
theorem of the form `f x ⦃ r => P r ⦄` says that `f x` returns, without panic or overflow,
a value `r` for which `P r` holds. `checked_mul_spec` and `at_most_spec` cover every input.
-/

open Aeneas Aeneas.Std Result
open stats_core

-- Lean evaluates powers of two only up to 2^256 unless told otherwise.
set_option exponentiation.threshold 384

namespace StatsCore

/-- The natural number that the five limbs stand for. -/
def value (w : wide.Wide) : ℕ :=
  w.l0.val + 2^64 * (w.l1.val + 2^64 * (w.l2.val + 2^64 * (w.l3.val + 2^64 * w.l4.val)))

/-- What an optional result says about an exact answer `n`: the result is `n`, or there is
no result and `n` needs more than 320 bits. -/
def Holds (result : Option wide.Wide) (n : ℕ) : Prop :=
  match result with
  | some w => value w = n
  | none => 2^320 ≤ n

/-- A wide integer is below 2^320. -/
theorem value_lt (w : wide.Wide) : value w < 2^320 := by
  unfold value
  have : w.l0.val < 2^64 := by scalar_tac
  have : w.l1.val < 2^64 := by scalar_tac
  have : w.l2.val < 2^64 := by scalar_tac
  have : w.l3.val < 2^64 := by scalar_tac
  have : w.l4.val < 2^64 := by scalar_tac
  omega

/-- The base of the limbs is 2^64. -/
@[step]
theorem base_spec : wide.BASE ⦃ base => base.val = 2^64 ⦄ := by
  unfold wide.BASE
  step*

/-- The mask of the low limb is 2^64 - 1. -/
@[step]
theorem low_spec : wide.LOW ⦃ low => low.val = 2^64 - 1 ⦄ := by
  unfold wide.LOW
  step*

/-- Widening a limb to 128 bits keeps its value. -/
@[simp, scalar_tac_simps]
theorem widen_val (x : U64) : (core.convert.num.FromU128U64.from x).val = x.val := by
  have : x.bv.toNat < 2^128 := lt_of_lt_of_le x.bv.isLt (by norm_num [UScalarTy.numBits])
  show (x.bv.setWidth 128).toNat = x.bv.toNat
  rw [BitVec.toNat_setWidth, Nat.mod_eq_of_lt this]

/-- The two limbs returned are exactly `acc + a * b + carry`, which never overflows. -/
@[step]
theorem mac_spec (acc a b carry : U64) :
    wide.mac acc a b carry ⦃ r =>
      r.1.val + 2^64 * r.2.val = acc.val + a.val * b.val + carry.val ⦄ := by
  unfold wide.mac
  have : a.val * b.val ≤ (2^64 - 1) * (2^64 - 1) :=
    Nat.mul_le_mul (by scalar_tac) (by scalar_tac)
  have : acc.val < 2^64 := by scalar_tac
  have : carry.val < 2^64 := by scalar_tac
  simp only [lift]
  step*
  have : total.val = acc.val + a.val * b.val + carry.val := by
    rw [total_post, i4_post, i2_post, widen_val, widen_val, widen_val, widen_val]
    omega
  have : total.val < 2^128 := by scalar_tac
  have : i10.val < 2^64 := by rw [i10_post, i9_post]; omega
  simp only [UScalar.val_and, UScalar.cast_val_eq, UScalarTy.numBits, i6_post,
    Nat.and_two_pow_sub_one_eq_mod, i10_post, i9_post]
  omega

/-- One row of a long multiplication is exact: the five limbs and the carry out of them are
`acc + a * digit`. -/
@[step]
theorem add_row_spec (acc a : wide.Wide) (digit : U64) :
    wide.add_row acc a digit ⦃ r =>
      value r.1 + 2^320 * r.2.val = value acc + value a * digit.val ⦄ := by
  unfold wide.add_row
  step*
  simp only [value]
  ring_nf at *
  omega

/-- One step of Horner's rule: from an exact `n`, or a refusal of it, to an exact
`2^64 * n + a * digit`, or a refusal because that needs more than 320 bits. -/
@[step]
theorem horner_step_spec (acc : Option wide.Wide) (a : wide.Wide) (digit : U64) (n : ℕ)
    (holds : Holds acc n) :
    wide.horner_step acc a digit ⦃ r => Holds r (2^64 * n + value a * digit.val) ⦄ := by
  unfold wide.horner_step
  split
  · simp only [WP.spec_ok, Holds] at holds ⊢
    omega
  · rename_i limbs
    simp only [Holds] at holds
    subst holds
    split
    · have top : limbs.l4.val = 0 := by scalar_tac
      have shift : value ⟨0#u64, limbs.l0, limbs.l1, limbs.l2, limbs.l3⟩ =
          2^64 * value limbs := by
        simp only [value, top, show (0#u64).val = 0 from rfl]
        omega
      step*
      all_goals simp only [Holds]
      · have : carry.val = 0 := by scalar_tac
        omega
      · have : 1 ≤ carry.val := by scalar_tac
        have := value_lt sum
        omega
    · have : limbs.l4.val ≠ 0 := by scalar_tac
      have : 2^256 ≤ value limbs := by unfold value; omega
      simp only [WP.spec_ok, Holds]
      omega

/-- Multiplication never panics or overflows. It returns the exact product when that is
below 2^320, and nothing otherwise (DEP-1). -/
@[step]
theorem checked_mul_spec (a b : wide.Wide) :
    wide.Wide.checked_mul a b ⦃ r => Holds r (value a * value b) ⦄ := by
  unfold wide.Wide.checked_mul
  have start : Holds (some wide.Wide.ZERO) 0 := by
    simp [Holds, value, wide.Wide.ZERO]
  step with horner_step_spec _ a b.l4 _ start as ⟨ p4, h4 ⟩
  step with horner_step_spec _ a b.l3 _ h4 as ⟨ p3, h3 ⟩
  step with horner_step_spec _ a b.l2 _ h3 as ⟨ p2, h2 ⟩
  step with horner_step_spec _ a b.l1 _ h2 as ⟨ p1, h1 ⟩
  apply WP.spec_mono (horner_step_spec _ a b.l0 _ h1)
  intro result exact_so_far
  have : value a * value b = 2^64 * (2^64 * (2^64 * (2^64 * (2^64 * 0 + value a * b.l4.val) +
      value a * b.l3.val) + value a * b.l2.val) + value a * b.l1.val) + value a * b.l0.val := by
    rw [show value b = b.l0.val + 2^64 * (b.l1.val + 2^64 * (b.l2.val + 2^64 * (b.l3.val +
      2^64 * b.l4.val))) from rfl]
    ring
  rw [this]
  exact exact_so_far

/-- A borrow goes out exactly when `from` is less than `take` plus the borrow that came
in. -/
@[step]
theorem borrows_spec (x y : U64) (borrowed : Bool) :
    wide.borrows x y borrowed ⦃ out => out = true ↔ x.val < y.val + borrowed.toNat ⦄ := by
  unfold wide.borrows
  cases borrowed <;> simp

/-- If a borrow out of the lower limbs says that one number is below another, the borrow out
of the next limb says the same of the two numbers with that limb on top. `place` is the
weight of that limb. -/
theorem borrow_up {low other x y place : ℕ} {borrowed out : Bool}
    (so_far : borrowed = true ↔ low < other) (low_fits : low < place) (other_fits : other < place)
    (next : out = true ↔ x < y + borrowed.toNat) :
    out = true ↔ low + place * x < other + place * y := by
  rw [next]
  have under (h : x < y) : low + place * x < other + place * y := by
    have := Nat.mul_le_mul_left place (show x + 1 ≤ y from h)
    rw [Nat.mul_add] at this
    omega
  have over (h : y < x) : other + place * y < low + place * x := by
    have := Nat.mul_le_mul_left place (show y + 1 ≤ x from h)
    rw [Nat.mul_add] at this
    omega
  rcases Nat.lt_trichotomy x y with less | same | more
  · exact iff_of_true (by omega) (under less)
  · subst same
    cases borrowed <;> simp at so_far ⊢ <;> omega
  · exact iff_of_false (by cases borrowed <;> simp <;> omega) (by have := over more; omega)

/-- The comparison is that of the numbers the limbs stand for, for every input. -/
@[step]
theorem at_most_spec (a other : wide.Wide) :
    wide.Wide.at_most a other ⦃ r => r = true ↔ value a ≤ value other ⦄ := by
  unfold wide.Wide.at_most
  step*
  have : a.l0.val < 2^64 := by scalar_tac
  have : a.l1.val < 2^64 := by scalar_tac
  have : a.l2.val < 2^64 := by scalar_tac
  have : a.l3.val < 2^64 := by scalar_tac
  have : other.l0.val < 2^64 := by scalar_tac
  have : other.l1.val < 2^64 := by scalar_tac
  have : other.l2.val < 2^64 := by scalar_tac
  have : other.l3.val < 2^64 := by scalar_tac
  have first : borrow = true ↔ other.l0.val < a.l0.val := by simpa using borrow_post
  have second := borrow_up (place := 2^64) first (by omega) (by omega) borrow1_post
  have third := borrow_up (place := 2^128) second (by omega) (by omega) borrow2_post
  have fourth := borrow_up (place := 2^192) third (by omega) (by omega) borrow3_post
  have last := borrow_up (place := 2^256) fourth (by omega) (by omega) b_post
  have grouped (w : wide.Wide) : value w = w.l0.val + 2^64 * w.l1.val + 2^128 * w.l2.val +
      2^192 * w.l3.val + 2^256 * w.l4.val := by unfold value; ring
  rw [← grouped, ← grouped] at last
  cases b <;> simp at last ⊢ <;> omega

/-- Widening a `u128` keeps its value. -/
@[step]
theorem from_u128_spec (x : U128) :
    wide.Wide.from_u128 x ⦃ w => value w = x.val ⦄ := by
  unfold wide.Wide.from_u128
  simp only [lift]
  step*
  have : x.val < 2^128 := by scalar_tac
  have : i4.val < 2^64 := by rw [i4_post, i3_post]; omega
  simp only [value, UScalar.val_and, UScalar.cast_val_eq, UScalarTy.numBits, i_post,
    Nat.and_two_pow_sub_one_eq_mod, i4_post, i3_post, show (0#u64).val = 0 from rfl]
  omega

end StatsCore
