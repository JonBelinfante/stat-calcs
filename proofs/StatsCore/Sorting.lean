import Aeneas
import StatsCore.Translated

/-!
# Sorting

The theorems about `stats_core::sorting`, translated into `StatsCore/Translated.lean`.
`sorted_spec` covers every slice: the answer is in ascending order and holds the same
values, each as often.
-/

open Aeneas Aeneas.Std Result
open stats_core

namespace StatsCore

/-- Whether the first value may come before the second. -/
def atMost (a b : I64) : Bool := decide (a.val ≤ b.val)

/-- The values are in ascending order. -/
def Ascending (values : List I64) : Prop := values.Pairwise (fun a b => a.val ≤ b.val)

/-- What the merge loop knows before a turn: it has `it.i` places filled, having taken `i`
values from `low` and `j` from `high`; what is left to merge is the rest of the whole
merge; and `back` puts the filled places in front of whatever follows them. -/
structure Merging (low high out : Slice I64) (it : core.slice.iter.IterMut I64)
    (back : core.slice.iter.IterMut I64 → core.slice.iter.IterMut I64) (i j : ℕ) : Prop where
  slice : it.slice = out
  place : it.i = i + j
  lowTaken : i ≤ low.length
  highTaken : j ≤ high.length
  rest : List.merge (low.val.drop i) (high.val.drop j) atMost =
    (List.merge low.val high.val atMost).drop it.i
  account : ∀ other : core.slice.iter.IterMut I64, other.slice.length = out.length →
    (back other).slice.val =
      (List.merge low.val high.val atMost).take it.i ++ other.slice.val.drop it.i

/-- Writing the next value of the merge into the next place keeps the loop's account, and
leaves one place fewer. -/
theorem Merging.step {low high out : Slice I64} {it back i j}
    (before : Merging low high out it back i j) (inside : it.i < out.length)
    (v : I64) (i' j' : ℕ)
    (next : List.merge (low.val.drop i) (high.val.drop j) atMost =
      v :: List.merge (low.val.drop i') (high.val.drop j') atMost)
    (count : i' + j' = i + j + 1) (lowTaken : i' ≤ low.length)
    (highTaken : j' ≤ high.length) :
    Merging low high out { it with i := it.i + 1 }
        (fun other => back { other with slice := other.slice.setAtNat it.i v }) i' j' ∧
      out.length - (it.i + 1) < out.length - it.i := by
  obtain ⟨slice, place, _, _, rest, account⟩ := before
  have head := rest.symm.trans next
  have at_place : (List.merge low.val high.val atMost)[it.i]? = some v := by
    have := congrArg (fun l : List I64 => l[0]?) head
    simpa [List.getElem?_drop] using this
  refine ⟨⟨slice, by simp only; omega, lowTaken, highTaken, ?_, ?_⟩, by omega⟩
  · have := congrArg List.tail head
    simpa [List.tail_drop] using this.symm
  · intro other len
    have room : it.i < other.slice.val.length := by
      have : other.slice.val.length = out.length := len
      omega
    have written : (other.slice.setAtNat it.i v).val = other.slice.val.set it.i v := by
      simp [Slice.setAtNat]
    rw [account _ (by simp [Slice.setAtNat_length, len])]
    simp only [written]
    rw [List.drop_set, ite_eq_right (lt_irrefl _), Nat.sub_self,
      List.drop_eq_getElem_cons room, List.set_cons_zero, List.take_add_one, at_place,
      Option.toList_some, List.append_assoc, List.singleton_append]

/-- A step that has already succeeded gives its value. -/
theorem gives {α : Type} (x : α) : (ok x : Result α) ⦃ r => r = x ⦄ := by simp

/-- While places remain, the iterator hands out the next one, and writing through it sets
that place. -/
theorem next_place (it : core.slice.iter.IterMut I64) (more : it.i < it.slice.len.val) :
    core.slice.iter.IteratorIterMut.next it =
      ok (some (it.slice.val[it.i]'(by simpa using more)), { it with i := it.i + 1 },
        fun other written => match written with
          | none => other
          | some value => { other with slice := other.slice.setAtNat it.i value }) := by
  unfold core.slice.iter.IteratorIterMut.next
  rw [dite_eq_left more]
  dsimp only
  congr 3
  funext other written
  cases written <;> rfl

/-- When no place remains, the iterator says so and writes nothing. -/
theorem next_end (it : core.slice.iter.IterMut I64) (full : ¬ it.i < it.slice.len.val) :
    core.slice.iter.IteratorIterMut.next it = ok (none, it, fun other _ => other) := by
  unfold core.slice.iter.IteratorIterMut.next
  rw [dite_eq_right full]

/-- The merge loop fills the slice with the merge of the two runs, when their lengths add up
to its own, without panic or overflow. -/
theorem merge_loop_spec (low high out : Slice I64)
    (room : low.length + high.length = out.length) :
    sorting.merge_loop ⟨out, 0⟩ (fun it => it) low high 0#usize 0#usize ⦃ done =>
      done.slice.val = List.merge low.val high.val atMost ⦄ := by
  unfold sorting.merge_loop
  apply loop.spec_decr_nat (fun state => out.length - state.1.i)
    (fun state => Merging low high out state.1 state.2.1 state.2.2.1.val state.2.2.2.val)
  swap
  · exact ⟨rfl, by simp, by simp, by simp, by simp, fun other _ => by simp⟩
  rintro ⟨it, back, i, j⟩ before
  dsimp only at before ⊢
  have whole : (List.merge low.val high.val atMost).length = out.length := by
    rw [List.length_merge]; exact room
  unfold sorting.merge_loop.body
  have sliceIs := before.slice
  have place := before.place
  have lowTaken := before.lowTaken
  have highTaken := before.highTaken
  by_cases more : it.i < it.slice.len.val
  · have inside : it.i < out.length := by rw [← sliceIs]; simpa using more
    rw [next_place it more]
    refine WP.spec_bind (gives _) ?_
    rintro _ rfl
    dsimp only
    split
    · rename_i highDone
      have highAll : j.val = high.length := by
        have := congrArg UScalar.val highDone
        simpa using this
      have lowLeft : i.val < low.length := by omega
      step as ⟨ v, v_is ⟩
      step as ⟨ i1, i1_is ⟩
      have next : List.merge (low.val.drop i.val) (high.val.drop j.val) atMost =
          v :: List.merge (low.val.drop i1.val) (high.val.drop j.val) atMost := by
        have empty : high.val.drop j.val = [] := List.drop_of_length_le (le_of_eq highAll.symm)
        rw [empty, List.merge_right, List.merge_right, i1_is, v_is]
        exact List.drop_eq_getElem_cons lowLeft
      exact before.step inside v i1.val j.val next (by omega) (by omega) highTaken
    · rename_i highMore
      have highLeft : j.val < high.length := by
        have : j.val ≠ high.length := fun same => highMore (by scalar_tac)
        omega
      split
      · rename_i lowMore
        have lowLeft : i.val < low.length := by scalar_tac
        step as ⟨ a, a_is ⟩
        step as ⟨ b, b_is ⟩
        have lowHead : low.val.drop i.val = a :: low.val.drop (i.val + 1) := by
          rw [a_is]; exact List.drop_eq_getElem_cons lowLeft
        have highHead : high.val.drop j.val = b :: high.val.drop (j.val + 1) := by
          rw [b_is]; exact List.drop_eq_getElem_cons highLeft
        split
        · rename_i first
          step as ⟨ i1, i1_is ⟩
          have next : List.merge (low.val.drop i.val) (high.val.drop j.val) atMost =
              a :: List.merge (low.val.drop i1.val) (high.val.drop j.val) atMost := by
            rw [i1_is, lowHead, highHead, List.cons_merge_cons_pos]
            exact decide_eq_true (show a.val ≤ b.val by scalar_tac)
          exact before.step inside a i1.val j.val next (by omega) (by omega) highTaken
        · rename_i second
          step as ⟨ j1, j1_is ⟩
          have next : List.merge (low.val.drop i.val) (high.val.drop j.val) atMost =
              b :: List.merge (low.val.drop i.val) (high.val.drop j1.val) atMost := by
            rw [j1_is, lowHead, highHead, List.cons_merge_cons_neg]
            simp only [atMost, decide_eq_true_eq]
            scalar_tac
          exact before.step inside b i.val j1.val next (by omega) lowTaken (by omega)
      · rename_i lowDone
        have lowAll : i.val = low.length := by
          have : ¬ i.val < low.length := fun less => lowDone (by scalar_tac)
          omega
        step as ⟨ v, v_is ⟩
        step as ⟨ j1, j1_is ⟩
        have next : List.merge (low.val.drop i.val) (high.val.drop j.val) atMost =
            v :: List.merge (low.val.drop i.val) (high.val.drop j1.val) atMost := by
          have empty : low.val.drop i.val = [] := List.drop_of_length_le (le_of_eq lowAll.symm)
          rw [empty, List.nil_merge, List.nil_merge, j1_is, v_is]
          exact List.drop_eq_getElem_cons highLeft
        exact before.step inside v i.val j1.val next (by omega) lowTaken (by omega)
  · have full : it.i = out.length := by
      have : ¬ it.i < out.length := by rw [← sliceIs]; simpa using more
      omega
    rw [next_end it more]
    refine WP.spec_bind (gives _) ?_
    rintro _ rfl
    refine (WP.spec_ok (ControlFlow.done (back it))).mpr ?_
    change (back it).slice.val = List.merge low.val high.val atMost
    rw [before.account it (by rw [sliceIs]), full, sliceIs, ← whole, List.take_length, whole]
    simp

/-- `merge` writes the merge of the two runs over the slice, when their lengths add up to
its own, without panic or overflow. -/
theorem merge_spec (low high out : Slice I64) (room : low.length + high.length = out.length) :
    sorting.merge low high out ⦃ filled =>
      filled.val = List.merge low.val high.val atMost ⦄ := by
  unfold sorting.merge core.slice.Slice.iter_mut
  refine WP.spec_bind (gives _) ?_
  rintro _ rfl
  refine WP.spec_bind (merge_loop_spec low high out room) ?_
  intro done done_is
  exact (WP.spec_ok done.slice).mpr done_is

/-- The merge of two runs in ascending order is in ascending order. -/
theorem ascending_merge {low high : List I64} (lowUp : Ascending low) (highUp : Ascending high) :
    Ascending (List.merge low high atMost) := by
  have asBool {values : List I64} (up : Ascending values) :
      values.Pairwise (fun a b => atMost a b) :=
    up.imp (fun below => decide_eq_true below)
  refine (List.pairwise_merge ?_ ?_ low high (asBool lowUp) (asBool highUp)).imp ?_
  · intro a b c ab bc
    simp only [atMost, decide_eq_true_eq] at ab bc ⊢
    omega
  · intro a b
    simp only [atMost, Bool.or_eq_true, decide_eq_true_eq]
    omega
  · intro a b below
    exact of_decide_eq_true below

/-- `sort_into`, given two slices that hold the same values, leaves those values in
ascending order in the second, without panic or overflow. -/
theorem sort_into_spec (source out : Slice I64) (same : source.val = out.val) :
    sorting.sort_into source out ⦃ spare sorted =>
      Ascending sorted.val ∧ sorted.val.Perm out.val ∧ spare.length = source.length ⦄ := by
  induction size : out.length using Nat.strong_induction_on generalizing source out with
  | _ n smaller =>
    have alike : source.length = out.length := congrArg List.length same
    unfold sorting.sort_into
    dsimp only
    split
    · rename_i short
      have few : out.val.length < 2 := by scalar_tac
      refine (WP.spec_ok (source, out)).mpr ⟨?_, .refl _, rfl⟩
      match h : out.val with
      | [] => exact .nil
      | [single] => exact List.pairwise_singleton _ single
      | _ :: _ :: _ => simp [h] at few
    · rename_i long
      have two : 2 ≤ out.length := by scalar_tac
      step as ⟨ middle, middle_is ⟩
      have half : middle.val = out.length / 2 := by scalar_tac
      step as ⟨ sourceLow, sourceHigh, sourceBack, sourceLowSize, sourceHighSize,
        sourceLowIs, sourceHighIs, sourceRejoins ⟩
      step as ⟨ outLow, outHigh, outBack, outLowSize, outHighSize, outLowIs, outHighIs,
        outRejoins ⟩
      -- The recursive calls sort each half of `source`, with that half of `out` as spare.
      step with smaller sourceLow.length (by omega) outLow sourceLow
        (by rw [outLowIs, sourceLowIs, same]) rfl as ⟨ lowSpare, low, lowUp, lowPerm, lowKept ⟩
      step with smaller sourceHigh.length (by omega) outHigh sourceHigh
        (by rw [outHighIs, sourceHighIs, same]) rfl
        as ⟨ highSpare, high, highUp, highPerm, highKept ⟩
      have lowCount : low.length = sourceLow.length := lowPerm.length_eq
      have highCount : high.length = sourceHigh.length := highPerm.length_eq
      have outAgain := outRejoins lowSpare highSpare (by omega) (by omega)
      step with merge_spec low high (outBack (lowSpare, highSpare)) (by omega)
        as ⟨ filled, filledIs ⟩
      refine ⟨?_, ?_, ?_⟩
      · rw [filledIs]; exact ascending_merge lowUp highUp
      · rw [filledIs]
        refine List.Perm.trans (List.merge_perm_append atMost) ((lowPerm.append highPerm).trans ?_)
        rw [sourceLowIs, sourceHighIs, same, List.take_append_drop]
      · exact (sourceRejoins low high (by omega) (by omega)).2

/-- `sorted` returns, for every slice and so for every length up to the 100,000 of section
4.3, its values in ascending order, each as often as it was given, without panic or
overflow. -/
theorem sorted_spec (values : Slice I64) :
    sorting.sorted values ⦃ result =>
      Ascending result.val ∧ result.val.Perm values.val ⦄ := by
  unfold sorting.sorted
  step as ⟨ spare, spareIs ⟩
  dsimp only [lift]
  refine WP.spec_bind (gives _) ?_
  rintro _ rfl
  refine WP.spec_bind (gives _) ?_
  rintro _ rfl
  refine WP.spec_bind (sort_into_spec spare.deref_mut.1 spare.deref_mut.1 rfl) ?_
  rintro ⟨_, filled⟩ ⟨up, perm, _⟩
  refine (WP.spec_ok (spare.deref_mut.2 filled)).mpr ⟨up, ?_⟩
  rw [spareIs]
  exact perm

/-- Only one list is in ascending order and holds a given collection of values, so
`sorted_spec` leaves no choice of answer. -/
theorem ascending_unique {a b : List I64} (aUp : Ascending a) (bUp : Ascending b)
    (same : a.Perm b) : a = b :=
  same.eq_of_pairwise (fun x y _ _ xy yx => by
    have : x.val = y.val := by omega
    scalar_tac) aUp bUp

end StatsCore
