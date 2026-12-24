module

public import Elixir.Localize.Utils.FloatLawsTest
public import FloatMath
public import FloatEval
public import Lynx
import Lynx.Runner.Elab

@[expose] public section

/-!
The law `presented_value/3`: `present/3` builds with `Decimal.new/3` a decimal
equal to `coefficient * 10^place` with the given sign, whichever layout it
chooses. `plain_bool` says `plain?/2` returns a boolean, `digit_count/2`
terminating on every integer (`digit_count_any`).
-/

open Lynx
open Localize.FloatMath

set_option linter.unusedSimpArgs false

namespace Elixir.Localize.Utils.FloatLawsTest

theorem ge_eval (x y : Int) : Erlang.erlang.«>=/2» (.integer x) (.integer y) = .ok (boolAtom (decide (y ≤ x))) := by
  by_cases h : y ≤ x <;> simp [Erlang.erlang.«>=/2», isGE_decide, boolAtom, h]

theorem le_eval (x y : Int) : Erlang.erlang.«=</2» (.integer x) (.integer y) = .ok (boolAtom (decide (x ≤ y))) := by
  by_cases h : x ≤ y
  · have : compare x y ≠ .gt := fun e => by have := Int.compare_eq_gt.mp e; omega
    simp [Erlang.erlang.«=</2», boolAtom, h, this]
  · have : compare x y = .gt := Int.compare_eq_gt.mpr (by omega)
    simp [Erlang.erlang.«=</2», boolAtom, h, this]

theorem digit_count_any (n : Nat) : ∀ x k : Int, x.toNat = n →
    ∃ m : Int, Elixir.Localize.Utils.Float.«digit_count/2» (.integer x) (.integer k) = .ok (.integer m) := by
  induction n using Nat.strongRecOn with
  | _ n ih =>
    intro x k hx
    rw [Elixir.Localize.Utils.Float.«digit_count/2».eq_def]
    by_cases big : 10 ≤ x
    · obtain ⟨m, hm⟩ := ih (x.tdiv 10).toNat (by
        rw [Int.tdiv_eq_ediv_of_nonneg (by omega)]; omega) (x.tdiv 10) (k + 1) rfl
      refine ⟨m, ?_⟩
      simp only [ge_eval, boolAtom, big, decide_true, ↓reduceIte, Lynx.Except.guard_eq, Erlang.erlang.«div/2»,
        show (10 : Int) ≠ 0 by decide, Erlang.erlang.«+/2», Except.bind, bind, pure, Except.pure, hm]
      rfl
    · refine ⟨k + 1, ?_⟩
      simp [ge_eval, boolAtom, big, Lynx.Except.guard_eq, Erlang.erlang.«+/2»]

theorem plain_bool (c q : Int) (hq : 0 ≤ q) :
    ∃ b, Elixir.Localize.Utils.Float.«plain?/2» (.integer c) (.integer q) = .ok (boolAtom b) := by
  obtain ⟨m1, h1⟩ := digit_count_any c.toNat c 0 rfl
  have hml : ∃ ml, Elixir.Localize.Utils.Float.«mantissa_length/1» (.integer m1) = .ok (.integer ml) := by
    unfold Elixir.Localize.Utils.Float.«mantissa_length/1»
    split
    · exact ⟨3, rfl⟩
    · exact ⟨m1 + 1, rfl⟩
  obtain ⟨ml, hml⟩ := hml
  obtain ⟨m2, h2⟩ := digit_count_any (q + m1 - 1).toNat (q + m1 - 1) 0 rfl
  obtain ⟨n, rfl⟩ := Int.eq_ofNat_of_zero_le hq
  refine ⟨decide (m1 + n + 2 ≤ ml + 1 + m2) && decide (c * 10 ^ n < 9007199254740992), ?_⟩
  simp only [Elixir.Localize.Utils.Float.«plain?/2», h1, hml, h2, Erlang.erlang.«+/2», Erlang.erlang.«-/2»,
    Except.bind, bind, pure, Except.pure, le_eval, pow_eval, Erlang.erlang.«*/2», lt_eval, andAlso_bool]

def decTerm (s c e : Term) : Term :=
  .map [(.atom "__struct__", .atom "Elixir.Decimal"), (.atom "sign", s), (.atom "coef", c), (.atom "exp", e)]

theorem new3_eval (s c e : Int) (hs : s = 1 ∨ s = -1) (hc : 0 ≤ c) :
    Elixir.Decimal.«new/3» (.integer s) (.integer c) (.integer e) =
      .ok (decTerm (.integer s) (.integer c) (.integer e)) := by
  have hge : (compare c 0).isGE = true := by
    by_cases lt : 0 < c
    · rw [Int.compare_eq_gt.mpr lt]; rfl
    · rw [Int.compare_eq_eq.mpr (by omega)]; rfl
  rcases hs with rfl | rfl <;>
    simp [Elixir.Decimal.«new/3», decTerm, Lynx.Except.andAlso, Lynx.Except.orElse,
      Erlang.erlang.«is_integer/1», Erlang.erlang.«>=/2», Erlang.erlang.«=:=/2», hge, Term.isMember]

theorem same_value_le (s : Term) (c e c' q : Int) (h : e ≤ q) :
    «same_value?/4» (decTerm s (.integer c) (.integer e)) s (.integer c') (.integer q) =
      .ok (boolAtom (decide (c = c' * 10 ^ (q - e).toNat))) := by
  obtain ⟨n, hn⟩ : ∃ n : Nat, q - e = n := ⟨(q - e).toNat, by omega⟩
  have hpow := pow_eval 10 n
  simp [«same_value?/4», decTerm, Term.getMapKeys, Term.isMember, Term.mapLookup, Erlang.erlang.«=:=/2», Term.compareExact_self,
    Erlang.erlang.«is_integer/1», Erlang.erlang.«and/2», le_eval, h, boolAtom, Erlang.erlang.«-/2», hn, hpow,
    Erlang.erlang.«*/2», Erlang.erlang.«==/2», Lynx.Except.tryWith]
  done

theorem same_value_gt (s : Term) (c e c' q : Int) (h : q < e) :
    «same_value?/4» (decTerm s (.integer c) (.integer e)) s (.integer c') (.integer q) =
      .ok (boolAtom (decide (c * 10 ^ (e - q).toNat = c'))) := by
  obtain ⟨n, hn⟩ : ∃ n : Nat, e - q = n := ⟨(e - q).toNat, by omega⟩
  have hpow := pow_eval 10 n
  have h' : ¬ e ≤ q := by omega
  simp [«same_value?/4», decTerm, Term.getMapKeys, Term.isMember, Term.mapLookup, Erlang.erlang.«=:=/2», Term.compareExact_self,
    Erlang.erlang.«is_integer/1», Erlang.erlang.«and/2», le_eval, h', boolAtom, Erlang.erlang.«-/2», hn, hpow,
    Erlang.erlang.«*/2», Erlang.erlang.«==/2», Lynx.Except.tryWith]

theorem presented_int (s c q : Int) (hs : s = 1 ∨ s = -1) (hc : 0 ≤ c) :
    «presented_value:ensures/3» (.integer s) (.integer c) (.integer q) = .ok Term.true := by
  unfold «presented_value:ensures/3» Elixir.Localize.Utils.Float.«present/3»
  by_cases h0 : c = 0
  · subst h0
    simp only [new3_eval s 0 (-1) hs (Int.le_refl 0), Except.bind, bind]
    by_cases hq : -1 ≤ q
    · rw [same_value_le _ _ _ _ _ hq]; simp [boolAtom]
    · rw [same_value_gt _ _ _ _ _ (by omega)]; simp [boolAtom]
  · split
    · rename_i h; simp at h; exact absurd h h0
    · by_cases hq : 0 ≤ q
      · obtain ⟨b, hb⟩ := plain_bool c q hq
        obtain ⟨n, rfl⟩ := Int.eq_ofNat_of_zero_le hq
        have hpow := pow_eval 10 (n + 1)
        push_cast at hpow
        have hd : decide (0 ≤ (n : Int)) = true := by simp
        have hm : 0 ≤ c * 10 ^ (n + 1) := Int.mul_nonneg hc (Int.pow_nonneg (by decide))
        simp only [ge_eval, hd, hb, andAlso_bool, Except.bind, bind, pure, Except.pure, guard_bool,
          Erlang.erlang.«+/2», Erlang.erlang.«*/2», Bool.true_and, hpow]
        cases b
        · simp only [Bool.false_eq_true, ↓reduceIte, new3_eval s c n hs hc]
          rw [same_value_le _ _ _ _ _ (Int.le_refl _)]; simp [boolAtom]
        · simp only [↓reduceIte, new3_eval s _ (-1) hs hm]
          rw [same_value_le _ _ _ _ _ (by omega)]
          have : ((n : Int) - -1).toNat = n + 1 := by omega
          simp [boolAtom, this]
      · have hd : decide (0 ≤ q) = false := by simp; omega
        simp only [ge_eval, hd, andAlso_bool_left, Bool.false_eq_true, ↓reduceIte, Except.bind, bind, pure,
          Except.pure, guard_bool, new3_eval s c q hs hc]
        rw [same_value_le _ _ _ _ _ (Int.le_refl _)]; simp [boolAtom]

theorem is_int_int (n : Int) : Erlang.erlang.«is_integer/1» (.integer n) = .ok (boolAtom true) := rfl

theorem is_integer_cases (t : Term) :
    (∃ n, t = .integer n) ∨ Erlang.erlang.«is_integer/1» t = .ok (boolAtom false) := by
  cases t <;> simp [Erlang.erlang.«is_integer/1», boolAtom]

theorem presented_holds (sign coefficient place : Term)
    (requires : «presented_value:requires/3» sign coefficient place = .ok Term.true) :
    «presented_value:ensures/3» sign coefficient place = .ok Term.true := by
  cases sign
  case integer s =>
    by_cases hs : s = 1 ∨ s = -1
    · rcases is_integer_cases coefficient with ⟨c, rfl⟩ | hc
      · rcases is_integer_cases place with ⟨q, rfl⟩ | hq
        · have hc : 0 ≤ c := by
            by_cases hc : 0 ≤ c
            · exact hc
            · simp [«presented_value:requires/3», Term.isMember, Erlang.erlang.«is_integer/1», ge_eval, boolAtom,
                hc, Term.true] at requires
          exact presented_int s c q hs hc
        · by_cases hc : 0 ≤ c <;> rcases hs with rfl | rfl <;>
            simp [«presented_value:requires/3», hq, is_int_int, ge_eval, boolAtom, Term.true, Term.isMember,
              Lynx.Except.andAlso, hc] at requires
      · rcases hs with rfl | rfl <;>
          simp [«presented_value:requires/3», hc, Term.isMember, boolAtom, Term.true, Lynx.Except.andAlso] at requires
    · have h1 : ¬ s = 1 := fun h => hs (Or.inl h)
      have h2 : ¬ s = -1 := fun h => hs (Or.inr h)
      simp [«presented_value:requires/3», Term.isMember, h1, h2, Lynx.Except.andAlso] at requires
  all_goals simp [«presented_value:requires/3», Term.isMember, Lynx.Except.andAlso] at requires

end Elixir.Localize.Utils.FloatLawsTest
