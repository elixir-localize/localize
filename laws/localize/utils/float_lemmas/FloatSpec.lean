module

public import Elixir.Localize.Utils.FloatLawsTest
public import FloatMath
public import FloatEval
public import Lynx
import Lynx.Runner.Elab

@[expose] public section

/-!
The law `shortest_decimal/2`. The specification's `reads_back?/3`,
`nearest?/3` and `written?/4` compute what the code's `inside?/3`,
`nearest_above?/3`, `nearest_below?/3` and `valid?/2` compute (`reads_back_gen`,
`nearest_gen`, `written_gen`, stated over abstract fields so that the kernel
never unfolds a concrete float), `digits_eval` finds the digits for any
candidate, starting the search above `topPlace` where no coefficient is inside,
and `shortest_holds` is the law.
-/

open Lynx
open Localize.FloatMath

set_option linter.unusedSimpArgs false

namespace Elixir.Localize.Utils.FloatLawsTest

theorem ord_eq_eval (o t : Ordering) :
    Erlang.erlang.«==/2» (ordAtom o) (ordAtom t) = .ok (boolAtom (o == t)) := by
  cases o <;> cases t <;> simp [Erlang.erlang.«==/2», ordAtom, boolAtom] <;> decide

theorem ord_eq_gt (o : Ordering) : Erlang.erlang.«==/2» (ordAtom o) (.atom "gt") = .ok (boolAtom (o == .gt)) :=
  ord_eq_eval o .gt
theorem ord_eq_lt (o : Ordering) : Erlang.erlang.«==/2» (ordAtom o) (.atom "lt") = .ok (boolAtom (o == .lt)) :=
  ord_eq_eval o .lt
theorem ord_eq_eq (o : Ordering) : Erlang.erlang.«==/2» (ordAtom o) (.atom "eq") = .ok (boolAtom (o == .eq)) :=
  ord_eq_eval o .eq

theorem above_spec (o : Ordering) (incl : Bool) : (o == .gt || (o == .eq && incl)) = above o incl := by
  cases o <;> cases incl <;> rfl
theorem below_spec (o : Ordering) (incl : Bool) : (o == .lt || (o == .eq && incl)) = below o incl := by
  cases o <;> cases incl <;> rfl

theorem even_sig (x f : Int) (hf : 0 ≤ f) : decide ((sigOf x f).tmod 2 = 0) = evenOf f := by
  unfold sigOf evenOf
  split
  · rfl
  · rw [Int.tmod_eq_emod_of_nonneg (by omega), Int.tmod_eq_emod_of_nonneg hf]
    have : (4503599627370496 + f) % 2 = f % 2 := by omega
    rw [this]

theorem last_k (x : Int) : lastOf x - 2 = kOf x := by
  unfold lastOf kOf; split <;> omega

def Lof (x f : Int) : Int := 4 * sigOf x f - gOf x f
def Hof (x f : Int) : Int := 4 * sigOf x f + 2

theorem int_eq_eval (a b : Int) :
    Erlang.erlang.«==/2» (.integer a) (.integer b) = .ok (boolAtom (decide (a = b))) := by
  simp [Erlang.erlang.«==/2», ite_bool]

theorem reads_back_gen (t : Term) (sg sig last g c q : Int)
    (h1 : «exact/1» t = .ok (.tuple #[.integer sg, .integer sig, .integer last]))
    (h2 : «lower_gap/1» t = .ok (.integer g)) :
    «reads_back?/3» t (.integer c) (.integer q) =
      .ok (boolAtom (insB (Nq (last - 2) q) (Dq (last - 2) q) (4 * sig - g) (4 * sig + 2)
        (decide (sig.tmod 2 = 0)) c)) := by
  simp only [«reads_back?/3», h1, h2, Erlang.erlang.«rem/2», int_eq_eval,
    Erlang.erlang.«*/2», Erlang.erlang.«-/2», Erlang.erlang.«+/2», order_eval, Except.bind, bind, pure,
    Except.pure, ord_eq_gt, ord_eq_lt, ord_eq_eq, show (2 : Int) ≠ 0 by decide, ↓reduceIte,
    andAlso_bool, orElse_bool, above_spec, below_spec]
  simp only [insB]

theorem reads_back_eval (v : Term.FiniteFloat) (c q : Int) :
    «reads_back?/3» (.float v) (.integer c) (.integer q) =
      .ok (boolAtom (insB (Nq (kOf v.exponent.val) q) (Dq (kOf v.exponent.val) q)
        (Lof v.exponent.val v.fraction.val) (Hof v.exponent.val v.fraction.val) (evenOf v.fraction.val) c)) := by
  unfold Lof Hof
  rw [reads_back_gen _ _ _ _ _ _ _ (exact_eval v) (spec_lower_gap_eval v), last_k,
    even_sig _ _ (by omega)]

theorem nearest_gen (t : Term) (sg sig last c q : Int) (r1 r2 : Bool)
    (h1 : «exact/1» t = .ok (.tuple #[.integer sg, .integer sig, .integer last]))
    (hr1 : «reads_back?/3» t (.integer (c + 1)) (.integer q) = .ok (boolAtom r1))
    (hr2 : «reads_back?/3» t (.integer (c - 1)) (.integer q) = .ok (boolAtom r2)) :
    «nearest?/3» t (.integer c) (.integer q) =
      .ok (boolAtom ((!r1 || prefB (compare ((2 * c + 1) * Nq (last - 2) q) (8 * sig * Dq (last - 2) q)) .gt c) &&
        (!r2 || prefB (compare ((2 * c - 1) * Nq (last - 2) q) (8 * sig * Dq (last - 2) q)) .lt c))) := by
  simp only [«nearest?/3», h1, hr1, hr2, Erlang.erlang.«rem/2», int_eq_eval,
    Erlang.erlang.«*/2», Erlang.erlang.«-/2», Erlang.erlang.«+/2», order_eval, Except.bind, bind, pure,
    Except.pure, ord_eq_gt, ord_eq_lt, ord_eq_eq, show (2 : Int) ≠ 0 by decide, ↓reduceIte]
  unfold prefB
  generalize compare ((2 * c + 1) * _) _ = o1
  generalize compare ((2 * c - 1) * _) _ = o2
  by_cases hc : c.tmod 2 = 0 <;> cases r1 <;> cases r2 <;> cases o1 <;> cases o2 <;>
    simp [boolAtom, hc]

abbrev Kf (v : Term.FiniteFloat) : Int := kOf v.exponent.val
abbrev Sf (v : Term.FiniteFloat) : Int := sigOf v.exponent.val v.fraction.val
abbrev Lf (v : Term.FiniteFloat) : Int := Lof v.exponent.val v.fraction.val
abbrev Hf (v : Term.FiniteFloat) : Int := Hof v.exponent.val v.fraction.val
abbrev Ef (v : Term.FiniteFloat) : Bool := evenOf v.fraction.val

theorem nearest_eval (v : Term.FiniteFloat) (c q : Int) :
    «nearest?/3» (.float v) (.integer c) (.integer q) =
      .ok (boolAtom (aboveB (Nq (Kf v) q) (Dq (Kf v) q) (Sf v) (Lf v) (Hf v) (Ef v) c &&
        belowB (Nq (Kf v) q) (Dq (Kf v) q) (Sf v) (Lf v) (Hf v) (Ef v) c)) := by
  rw [nearest_gen _ _ _ _ c q _ _ (exact_eval v) (reads_back_eval v (c + 1) q) (reads_back_eval v (c - 1) q),
    last_k]
  simp only [aboveB, belowB]

theorem written_gen (t : Term) (s k L H : Int) (incl : Bool) (c q : Int) (hs : s ≠ 0) (hc : 0 < c)
    (hr : ∀ c' q' : Int, «reads_back?/3» t (.integer c') (.integer q') =
      .ok (boolAtom (insB (Nq k q') (Dq k q') L H incl c')))
    (hn : «nearest?/3» t (.integer c) (.integer q) =
      .ok (boolAtom (aboveB (Nq k q) (Dq k q) s L H incl c && belowB (Nq k q) (Dq k q) s L H incl c))) :
    «written?/4» t (.integer s) (.integer c) (.integer q) = .ok (boolAtom (validB s k L H incl c q)) := by
  unfold «written?/4»
  split
  · rename_i h; simp at h; exact absurd h hs
  · have hgt : Erlang.erlang.«>/2» (.integer c) (.integer 0) = .ok (.atom "true") := by
      rw [pos_compare]; simp [boolAtom, hc]
    simp only [Erlang.erlang.«div/2», show (10 : Int) ≠ 0 by decide, ↓reduceIte, Except.bind, bind, pure,
      Except.pure, hgt, Lynx.Except.andAlso_true, hr, Erlang.erlang.«+/2», not_bool, hn, andAlso_bool]
    simp only [validB, Bool.and_assoc]

theorem written_eval (v : Term.FiniteFloat) (c q : Int) (hs : Sf v ≠ 0) (hc : 0 < c) :
    «written?/4» (.float v) (.integer (Sf v)) (.integer c) (.integer q) =
      .ok (boolAtom (validB (Sf v) (Kf v) (Lf v) (Hf v) (Ef v) c q)) :=
  written_gen _ _ _ _ _ _ c q hs hc (reads_back_eval v) (nearest_eval v c q)

theorem digits_eval (s k L H : Int) (incl : Bool) (cand : Term) (hs0 : 0 < s) (hs : s ≤ 2 ^ 53 - 1)
    (hL : 0 < L) (hLH : L + 3 ≤ H) (hH : H = 4 * s + 2) :
    ∃ c q, Elixir.Localize.Utils.Float.«digits/2» (ivTerm s k L H incl) cand =
        .ok (.tuple ⟨[.integer c, .integer q]⟩) ∧ 0 < c ∧ validB s k L H incl c q = true := by
  obtain ⟨b, hb, hv⟩ := valid_any s k L H incl cand
  have hne : s ≠ 0 := by omega
  have unfolded : Elixir.Localize.Utils.Float.«digits/2» (ivTerm s k L H incl) cand =
      if b then .ok cand
      else Elixir.Localize.Utils.Float.«search/2» (ivTerm s k L H incl) (.integer (topPlace k - 1)) := by
    unfold Elixir.Localize.Utils.Float.«digits/2»
    split
    · rename_i h
      simp only [ivTerm, Term.tuple.injEq, Array.mk.injEq, List.cons.injEq, Term.integer.injEq] at h
      exact absurd h.1 hne
    · simp only [hb, Except.bind, bind, pure, Except.pure, guard_bool, top_eval, Erlang.erlang.«-/2»]
  rw [unfolded]
  cases b
  · simp only [Bool.false_eq_true, ↓reduceIte]
    have none : ∀ c, ¬ Ins (Nq k (topPlace k - 1 + 1)) (Dq k (topPlace k - 1 + 1)) L H incl c := by
      rw [Int.sub_add_cancel]
      intro c
      apply none_at_coarse incl _ (Int.mul_pos hL (Dq_pos k _))
      have := top_coarse k s hs (by omega)
      rw [hH]; exact this
    have bottom := has_at_fine incl (Nq_pos k (bottomPlace k)) (bottom_fine k) hLH
    have hbt := bottom_below_top k
    obtain ⟨c, q, he, cpos, cv⟩ := search_spec s k L H incl (by omega) hL (by omega) bottom
      (topPlace k - 1 - bottomPlace k).toNat (topPlace k - 1) (by omega) none
    exact ⟨c, q, he, cpos, cv⟩
  · obtain ⟨c, q, rfl, cpos, cv⟩ := hv rfl
    exact ⟨c, q, rfl, cpos, cv⟩

theorem shortest_spec_gen (t : Term) (fs s last sg c q : Int) (w : Bool)
    (h1 : «exact/1» t = .ok (.tuple #[.integer fs, .integer s, .integer last]))
    (hw : «written?/4» t (.integer s) (.integer c) (.integer q) = .ok (boolAtom w)) :
    «shortest?/2» t (.tuple ⟨[.integer sg, .integer c, .integer q]⟩) = .ok (boolAtom (decide (sg = fs) && w)) := by
  simp only [«shortest?/2», h1, int_eq_eval, Erlang.erlang.«is_integer/1», hw, Except.bind, bind, pure,
    Except.pure, andAlso_bool_left]
  by_cases h : sg = fs <;> simp [h, boolAtom]

theorem written_zero (t : Term) (q : Int) :
    «written?/4» t (.integer 0) (.integer 0) (.integer q) = .ok (boolAtom true) := by
  simp [«written?/4», int_eq_eval, boolAtom]

def signOf (v : Term.FiniteFloat) : Int := if v.negative then -1 else 1

theorem shortest_code (v : Term.FiniteFloat) (cand : Term) (c q : Int)
    (hd : Elixir.Localize.Utils.Float.«digits/2» (ivTerm (Sf v) (Kf v) (Lf v) (Hf v) (Ef v)) cand =
      .ok (.tuple ⟨[.integer c, .integer q]⟩)) :
    Elixir.Localize.Utils.Float.«shortest/2» (.float v) cand =
      .ok (.tuple ⟨[.integer (signOf v), .integer c, .integer q]⟩) := by
  obtain ⟨encoded, built, sign, exponent, fraction⟩ := Lynx.Term.Bitstring.floatSegment_fields v
  have empty : Lynx.Term.Bitstring.matchEnd (Lynx.Term.Bitstring.ofBits []) = true := rfl
  simp only [Sf, Kf, Lf, Hf, Ef, Lof, Hof] at hd
  cases hn : v.negative
  · simp [Elixir.Localize.Utils.Float.«shortest/2», built, sign, exponent, fraction, empty, hn,
      interval_eval, hd, Elixir.Localize.Utils.Float.«sign_of/1», signOf]
  · simp [Elixir.Localize.Utils.Float.«shortest/2», built, sign, exponent, fraction, empty, hn,
      interval_eval, hd, Elixir.Localize.Utils.Float.«sign_of/1», signOf]

theorem digits_zero (k L H : Int) (incl : Bool) (cand : Term) :
    Elixir.Localize.Utils.Float.«digits/2» (ivTerm 0 k L H incl) cand = .ok (.tuple ⟨[.integer 0, .integer 0]⟩) := by
  simp [Elixir.Localize.Utils.Float.«digits/2», ivTerm]

theorem sign_agrees (v : Term.FiniteFloat) : decide (signOf v = 1 - 2 * signBit v) = true := by
  unfold signOf signBit; cases v.negative <;> decide

theorem frac_bound (v : Term.FiniteFloat) : v.fraction.val < 4503599627370496 := by
  have h := v.fraction.isLt
  have e : (2 : Nat) ^ 52 = 4503599627370496 := by decide
  exact Nat.lt_of_lt_of_le h (Nat.le_of_eq e)

theorem ensures_eq (t cand : Term) :
    «shortest_decimal:ensures/2» t cand = (Elixir.Localize.Utils.Float.«shortest/2» t cand >>= «shortest?/2» t) :=
  rfl

theorem ok_bind' (x : Term) (f : Term → Except Exception Term) : (Except.ok x >>= f) = f x := rfl

theorem true_and_true : boolAtom (true && true) = Term.true := rfl

theorem float_holds (v : Term.FiniteFloat) (candidate : Term) :
    «shortest_decimal:ensures/2» (.float v) candidate = .ok Term.true := by
  have hf := frac_bound v
  have e : Sf v = sigOf v.exponent.val v.fraction.val := rfl
  have hs0 : 0 ≤ Sf v := by rw [e]; unfold sigOf; split <;> omega
  have hsb : Sf v ≤ 2 ^ 53 - 1 := by rw [e]; unfold sigOf; split <;> omega
  have hg : 1 ≤ gOf v.exponent.val v.fraction.val ∧ gOf v.exponent.val v.fraction.val ≤ 2 := by
    unfold gOf; split <;> omega
  have eL : Lf v = 4 * Sf v - gOf v.exponent.val v.fraction.val := rfl
  have eH : Hf v = 4 * Sf v + 2 := rfl
  by_cases hs : Sf v = 0
  · have hd : Elixir.Localize.Utils.Float.«digits/2» (ivTerm (Sf v) (Kf v) (Lf v) (Hf v) (Ef v)) candidate =
        .ok (.tuple ⟨[.integer 0, .integer 0]⟩) := by
      rw [hs]; exact digits_zero _ _ _ _ _
    have h1 := exact_eval v
    have hsig : sigOf v.exponent.val v.fraction.val = 0 := hs
    rw [hsig] at h1
    have hsp := shortest_spec_gen _ _ _ _ (signOf v) 0 0 true h1 (written_zero _ 0)
    rw [sign_agrees, true_and_true] at hsp
    rw [ensures_eq, shortest_code v candidate 0 0 hd, ok_bind', hsp]
  · obtain ⟨c, q, hd, cpos, cv⟩ := digits_eval (Sf v) (Kf v) (Lf v) (Hf v) (Ef v) candidate (by omega) hsb
      (by rw [eL]; omega) (by rw [eL, eH]; omega) eH
    have hsp := shortest_spec_gen _ _ _ _ (signOf v) c q _ (exact_eval v) (written_eval v c q hs cpos)
    rw [sign_agrees, cv, true_and_true] at hsp
    rw [ensures_eq, shortest_code v candidate c q hd, ok_bind', hsp]

theorem shortest_holds (float candidate : Term)
    (requires : «shortest_decimal:requires/2» float candidate = .ok Term.true) :
    «shortest_decimal:ensures/2» float candidate = .ok Term.true := by
  cases float
  case float v => exact float_holds v candidate
  all_goals simp [«shortest_decimal:requires/2», Erlang.erlang.«is_float/1»] at requires

end Elixir.Localize.Utils.FloatLawsTest
